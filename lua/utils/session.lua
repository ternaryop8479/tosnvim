-- 会话管理器：在 persistence.nvim（存储层）之上提供
-- 「多会话切换 / 智能cd / 删除流程 / LRU 驱逐」的编排层。
--
-- 设计约定：
-- - persistence 只当存储层用（current/list/save/fire），本模块是唯一编排者
-- - 脏判定（决定会话是否落盘）：本生命周期内发生过 BufWritePost /
--   TextChanged(I) 任一事件，或当前存在 modified 的普通 buffer。
--   语义：「从未修改过」的纯浏览/空会话不落盘；「曾经修改过」的会话
--   无论之后状态如何一律保留（配合 SavePost 的 pre_exists 保护，
--   恢复来的旧会话即使本次未编辑也不会丢）
-- - 所有加载路径必须经过本模块（维护 active_root），否则退出保存的门控会失效

local uv = vim.uv or vim.loop

local P = require("persistence")
local layout = require("utils.layout")

local M = {}

M.state = {
	active_root = nil, -- 当前会话的根目录（nil = 尚未处于任何会话）
	dirty = false, -- 本会话内是否发生过写盘
}

-- 测试钩子：注入后替代 vim.fn.confirm，使交互决策可确定性验证。
-- 签名与 confirm 一致；生产环境保持 nil 即可。
M._confirm_stub = nil

--- 统一的确认入口
local function ask(prompt, choices, default)
	if M._confirm_stub then
		return M._confirm_stub(prompt, choices, default)
	end
	return vim.fn.confirm(prompt, choices, default)
end

local settings_path = vim.fn.stdpath("state") .. "/nvim-session.json"

-- ===== 设置持久化（目前仅 max_sessions）=====

local function load_settings()
	local f = io.open(settings_path, "r")
	if not f then
		return {}
	end
	local ok, data = pcall(vim.json.decode, f:read("*a"))
	f:close()
	return (ok and type(data) == "table") and data or {}
end

local function save_settings(tbl)
	local f = io.open(settings_path, "w")
	if f then
		f:write(vim.json.encode(tbl))
		f:close()
	end
end

-- ===== 基础工具 =====

--- 编码目录为 persistence 会话文件名主体（与 persistence.current 的规则一致）
local function encode_dir(dir)
	return dir:gsub("[\\/:]+", "%%")
end

--- 解码会话文件路径 -> {dir=..., branch=..., file=...}；非会话命名返回 nil
local function decode_session(file)
	local dir_root = require("persistence.config").options.dir
	local name = file:sub(#dir_root + 1, -5)
	local parts = vim.split(name, "%%", { plain = true })
	if not parts[1] then
		return nil
	end
	return {
		dir = parts[1]:gsub("%%", "/"),
		branch = parts[2], -- 分支后缀可能不存在（main/master 不入名）
		file = file,
	}
end

--- 某目录下的全部会话（含同目录多会话/多分支变体），按 mtime 降序（最新在前）
local function sessions_for_dir(dir)
	local out = {}
	for _, s in ipairs(M.list()) do
		if s.dir == dir then
			out[#out + 1] = s
		end
	end
	table.sort(out, function(a, b)
		return (a.mtime and a.mtime.sec or 0) > (b.mtime and b.mtime.sec or 0)
	end)
	return out
end

--- 直接由目录计算会话文件路径（不经 chdir；含分支后缀逻辑）
local function session_path_for(dir)
	local enc = encode_dir(dir)
	local branch = nil
	if vim.fn.isdirectory(dir .. "/.git") == 1 or uv.fs_stat(dir .. "/.git") then
		local out = vim.fn.systemlist({ "git", "-C", dir, "branch", "--show-current" })
		if vim.v.shell_error == 0 and out[1] and out[1] ~= "" and out[1] ~= "main" and out[1] ~= "master" then
			branch = out[1]:gsub("[\\/:]+", "%%")
		end
	end
	local P_cfg = require("persistence.config").options
	local name = enc .. (branch and ("%%" .. branch) or "")
	return P_cfg.dir .. name .. ".vim"
end

--- 规范化目录（展开 ~、解析相对路径）
function M.normalize(dir)
	dir = vim.fn.fnamemodify(dir, ":p")
	return vim.fs.normalize(dir):gsub("/+$", "")
end

--- 当前是否有未落盘的实质内容
function M.is_dirty()
	if M.state.dirty then
		return true
	end
	for _, b in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted and vim.bo[b].buftype == "" and vim.bo[b].modified then
			return true
		end
	end
	return false
end

--- 全部会话列表（按 mtime 升序 => index 即稳定序号）
---@return {index, dir, file, mtime}[]
function M.list()
	local files = P.list() -- mtime 降序
	local out = {}
	for i, file in ipairs(files) do
		local dec = decode_session(file)
		if dec then
			out[#out + 1] = {
				index = #files - i + 1, -- 反转 => 升序编号
				dir = dec.dir,
				branch = dec.branch,
				file = file,
				mtime = (uv.fs_stat(file) or {}).mtime,
			}
		end
	end
	-- 升序排列（老会话在前）
	table.sort(out, function(a, b)
		return (a.mtime and a.mtime.sec or 0) < (b.mtime and b.mtime.sec or 0)
	end)
	-- 重排序号保证连续
	for i, item in ipairs(out) do
		item.index = i
	end
	return out
end

-- ===== 脏门控的保存（供 SavePre/SavePost 与切换流程共用）=====
-- SavePre: 若有活动会话则 chdir 回根目录（保证 cd! 临时目录不会写进会话），
--          并记录目标文件此前是否存在
-- SavePost: 若本次保存不该发生（非脏），删除刚生成的文件；
--          文件原本就存在时保留旧内容不动
M._save_skip = false
M._save_path = nil
M._save_pre_exists = false

function M.on_save_pre()
	local active = M.state.active_root
	if active then
		pcall(vim.cmd.cd, active) -- mksession 记录的是当前 cwd，必须回到根再写
	end
	M._save_skip = not (active and M.is_dirty())
	M._save_path = P.current() -- 无论是否跳过，都记录本次将要写出的路径
	M._save_pre_exists = vim.fn.filereadable(M._save_path) == 1
end

function M.on_save_post()
	-- 跳过保存时，若本次写出的文件是新建的（此前不存在），删掉以杜绝幻影；
	-- 文件原本就存在则保留旧内容不动
	if M._save_skip and not M._save_pre_exists and M._save_path then
		pcall(os.remove, M._save_path)
	end
	M._save_skip = false
	M._save_path = nil
end

--- 显式保存当前会话（仅在脏时真正写盘）
local function save_current_if_dirty()
	if not (M.state.active_root and M.is_dirty()) then
		return
	end
	pcall(vim.cmd.cd, M.state.active_root)
	P.save()
	P.fire("SavePost")
	M.state.dirty = false
end

-- ===== 清场与恢复 =====

--- 逐个审阅未保存 buffer：依次打开展示内容，询问 Save / Discard / Cancel。
---@param verb string 操作描述，如 "switching sessions" / "deleting this session"
---@return boolean true=继续执行操作；false=用户取消
local function review_unsaved_buffers(verb)
	local infos = vim.fn.getbufinfo({ bufmodified = 1 })
	table.sort(infos, function(a, b)
		return (a.lastused or 0) > (b.lastused or 0)
	end)
	for _, info in ipairs(infos) do
		local b = info.bufnr
		if vim.api.nvim_buf_is_valid(b) and info.listed == 1 and vim.bo[b].buftype == "" and vim.bo[b].modified then
			vim.api.nvim_set_current_buf(b) -- 打开展示内容再决定
			vim.cmd("redraw")
			local c = ask(
				("Save %q before %s?"):format(vim.fn.bufname(b), verb),
				"&Save\n&Discard\n&Cancel",
				1
			)
			if c == 3 then
				vim.notify("[session] cancelled", vim.log.levels.INFO)
				return false
			elseif c == 1 then
				vim.cmd("write")
				-- 写失败（无名/只读路径）时绝不能继续：后续 teardown 会强制删除 buffer
				if vim.bo[b].modified then
					vim.notify(
						("[session] failed to save %q — operation aborted to protect your changes"):format(vim.fn.bufname(b)),
						vim.log.levels.ERROR
					)
					return false
				end
			end
			-- Discard：不写盘，稍后统一强制清除
		end
	end
	return true
end

--- 关闭普通 buffer 与终端窗口（切换/删除前的现场清理）。
--- 前置条件：未保存修改已经过 review_unsaved_buffers() 处理完毕。
local function teardown()
	layout.suppress_fallback = true
	-- 终端窗口先关（其 buffer 为特殊类型，随窗关闭）
	for _, ft in ipairs({ "toggleterm" }) do
		local win
		repeat
			win = layout.find_win_by_ft(ft)
			if win then
				pcall(vim.api.nvim_win_close, win, true)
			end
		until not win
	end
	-- 清空全部普通 buffer（Discard 的在此强制清除）
	for _, b in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted and vim.bo[b].buftype == "" then
			pcall(vim.cmd, "bdelete! " .. b)
		end
	end
	vim.defer_fn(function()
		layout.suppress_fallback = false
	end, 200)
end

--- 打开/切换到目录对应的会话。
--- 同目录存在多个会话（如 git 分支变体）时，总是取 mtime 最新的一份；
--- 文件不存在则为全新工作区。
--- 存在未落盘修改时逐文件审阅（Save/Discard/Cancel），取消则中止切换。
---@param dir string 目标根目录
---@param opts? {silent?: boolean}
function M.open(dir, opts)
	dir = M.normalize(dir)
	opts = opts or {}

	-- 已在该会话中：无事可做
	if M.state.active_root == dir then
		if not opts.silent then
			vim.notify(("[session] already in %s"):format(dir), vim.log.levels.INFO)
		end
		return
	end

	if not review_unsaved_buffers("switching sessions") then
		return
	end

	save_current_if_dirty()
	teardown()

	local candidates = sessions_for_dir(dir)
	local target = candidates[1] and candidates[1].file or nil
	P.fire("LoadPre")
	if target then
		vim.cmd("silent! source " .. vim.fn.fnameescape(target))
	else
		pcall(vim.cmd.cd, dir)
	end
	P.fire("LoadPost")

	M.state.active_root = dir
	M.state.dirty = false
	M.evict()

	if not opts.silent then
		vim.notify(("[session] %s %s"):format(target and "switched to" or "new session at", dir), vim.log.levels.INFO)
	end
end

--- 恢复最近一次使用的会话（欢迎页按钮入口）
function M.switch_last()
	local list = M.list()
	if #list == 0 then
		vim.notify("[session] no sessions yet", vim.log.levels.WARN)
		return
	end
	local newest = list[#list]
	M.open(newest.dir)
end

-- ===== 删除 =====

--- 删除当前会话。
--- 有未保存修改时进入审阅流程（逐个打开展示，Save/Discard，可随时取消）。
--- 删除后在【同一目录】落一个缓冲会话：目录树保持侧栏、右侧是全新编辑窗，
--- 会话从未保存 ⇒ 不产生任何文件。
function M.delete_current()
	if not M.state.active_root then
		vim.notify("[session] no active session", vim.log.levels.WARN)
		return
	end

	local old_root = M.state.active_root
	local specials = layout.capture_specials() -- 树宽等状态要在清场前记录

	if not review_unsaved_buffers("deleting this session") then
		return
	end

	local path = session_path_for(old_root)
	if vim.fn.filereadable(path) == 1 then
		os.remove(path) -- 只删当前激活的这一份；同目录其他分支变体是独立会话，不受影响
	end

	teardown()

	-- 落一个缓冲会话：根目录不变、从未保存 ⇒ 不产生文件
	pcall(vim.cmd.cd, old_root)
	layout.ensure_edit_window(specials)
	M.state.active_root = old_root
	M.state.dirty = false
	vim.notify(("[session] deleted; fresh buffer session at %s"):format(old_root), vim.log.levels.INFO)
end

--- 通过选择器删除其他会话
function M.delete_by_picker()
	local items = vim.tbl_filter(function(s)
		return s.dir ~= M.state.active_root
	end, M.list())
	if #items == 0 then
		vim.notify("[session] no other sessions", vim.log.levels.WARN)
		return
	end
	vim.ui.select(items, {
		prompt = "Delete session: ",
		format_item = format_item,
	}, function(item)
		if item then
			local c = ask(("Delete session S%d (%s)?"):format(item.index, item.dir), "&Yes\n&No", 2)
			if c == 1 then
				os.remove(item.file)
				vim.notify(("[session] deleted S%d (%s)"):format(item.index, item.dir), vim.log.levels.INFO)
			end
		end
	end)
end

-- ===== cd 家族 =====

--- :cd 智能路由：
---   目标有会话        → 切换过去
---   目标是 git 仓库根 → 新建会话并切入
---   其余              → 临时换目录（cd! 语义，重启后回到会话根）
function M.smart_cd(dir)
	dir = M.normalize(dir)
	if vim.fn.isdirectory(dir) == 0 then
		vim.notify(("[session] not a directory: %s"):format(dir), vim.log.levels.ERROR)
		return
	end
	-- 目标已有会话？
	for _, s in ipairs(M.list()) do
		if s.dir == dir then
			M.open(dir)
			return
		end
	end
	-- git 仓库根 → 新建会话
	local top = vim.fn.systemlist({ "git", "-C", dir, "rev-parse", "--show-toplevel" })
	if vim.v.shell_error == 0 and top[1] and M.normalize(top[1]) == dir then
		M.open(dir)
		return
	end
	M.cd_keep(dir)
end

--- 仅临时换目录：会话保持原根，重启后仍回到会话根
function M.cd_keep(dir)
	vim.cmd.cd(dir)
	vim.notify(("[session] temp cwd -> %s (session root unchanged)"):format(M.normalize(dir)), vim.log.levels.INFO)
end

--- :cdw 会话搬家：旧会话文件改名到新根，buffer 原样保留
function M.cd_move(dir)
	dir = M.normalize(dir)
	if vim.fn.isdirectory(dir) == 0 then
		vim.notify(("[session] not a directory: %s"):format(dir), vim.log.levels.ERROR)
		return
	end
	local old_root = M.state.active_root
	if old_root and old_root ~= dir then
		local old_path = session_path_for(old_root)
		if vim.fn.filereadable(old_path) == 1 then
			os.rename(old_path, session_path_for(dir)) -- POSIX rename 天然覆盖同名目标
		end
	end
	vim.cmd.cd(dir)
	local adopted = old_root == nil
	M.state.active_root = dir
	vim.notify(
		adopted and ("[session] adopted new root: %s"):format(dir) or ("[session] moved to %s (buffers kept)"):format(dir),
		vim.log.levels.INFO
	)
end

-- ===== 数量上限与 LRU 驱逐 =====

function M.get_max()
	return load_settings().max_sessions
end

--- 设置会话数量上限；n<=0 或省略表示不限制。设置立即生效并触发驱逐检查
function M.set_max(n)
	local settings = load_settings()
	if n and n > 0 then
		settings.max_sessions = n
		vim.notify(("[session] max_sessions = %d"):format(n), vim.log.levels.INFO)
	else
		settings.max_sessions = nil
		vim.notify("[session] max_sessions = unlimited", vim.log.levels.INFO)
	end
	save_settings(settings)
	M.evict()
end

--- LRU 驱逐：超出上限时从最老的开始删除（活动会话豁免），逐个告警
function M.evict()
	local max = M.get_max()
	if not max or max <= 0 then
		return
	end
	local list = M.list()
	if #list <= max then
		return
	end
	local active_file = M.state.active_root and session_path_for(M.state.active_root) or nil
	local excess = #list - max
	-- 从最老开始（列表升序），跳过活动会话
	for _, s in ipairs(list) do
		if excess <= 0 then
			break
		end
		if s.file ~= active_file then
			os.remove(s.file)
			vim.notify(("Session%d is aborted: (%s)"):format(s.index, s.dir), vim.log.levels.WARN)
			excess = excess - 1
		end
	end
end

-- ===== 状态栏 =====

--- lualine 组件取值：S<序号>:<短名>；无活动会话返回空串
function M.statusline()
	local root = M.state.active_root
	if not root then
		return ""
	end
	local idx = nil
	for _, s in ipairs(M.list()) do
		if s.dir == root then
			idx = s.index
			break
		end
	end
	local name = vim.fs.basename(root)
	if idx then
		return ("󰆏 S%d:%s"):format(idx, name)
	end
	return ("󰆏 %s"):format(name) -- 尚未落盘的新会话没有序号
end

--- 选择器条目格式：S<序号> <目录>[ ⟨分支⟩]
local function format_item(it)
	return ("S%d %s%s"):format(it.index, it.dir, it.branch and ("  ⟨" .. it.branch .. "⟩") or "")
end

--- 会话选择器（:Sessions 与键位共用）
function M.pick()
	local items = M.list()
	if #items == 0 then
		vim.notify("[session] no sessions yet", vim.log.levels.WARN)
		return
	end
	vim.ui.select(items, {
		prompt = "Switch to session: ",
		format_item = format_item,
	}, function(item)
		if item then
			M.open(item.dir)
		end
	end)
end

-- ===== 命令注册 =====

function M.setup()
	-- 脏追踪（语义：只要本生命周期内发生过任何文本修改或写盘，会话就算"被使用过"）
	-- - BufWritePost：写盘
	-- - TextChanged(I)：任何文本变更（包括后来被 undo 回退的——修改过就是修改过，
	--   这类会话退出时一律保留，不会被当成"只读/空会话"丢弃）
	local grp = vim.api.nvim_create_augroup("session-manager", { clear = true })
	vim.api.nvim_create_autocmd({ "BufWritePost", "TextChanged", "TextChangedI" }, {
		group = grp,
		pattern = "*",
		callback = function()
			M.state.dirty = true
		end,
	})

	vim.api.nvim_create_user_command("Sessions", function()
		M.pick()
	end, { desc = "Pick and switch to a session" })

	vim.api.nvim_create_user_command("SessionNew", function(o)
		local dir = o.args ~= "" and o.args or vim.fn.input("New session directory: ", vim.fn.getcwd() .. "/", "dir")
		if dir == "" then
			return
		end
		local d = M.normalize(vim.fn.expand(dir))
		-- 同目录(+分支变体)只允许一个会话；重复创建直接报错，切换请走 :Sessions/:cd
		local existing = sessions_for_dir(d)
		if #existing > 0 then
			vim.notify(
				("[session] already exists for %s (%s) — use :Sessions or :cd to switch"):format(d, format_item(existing[1])),
				vim.log.levels.ERROR
			)
			return
		end
		M.open(d)
	end, { nargs = "?", complete = "dir", desc = "Create/enter a session for a directory" })

	vim.api.nvim_create_user_command("SessionDelete", function(o)
		if o.bang then
			M.delete_by_picker()
			return
		end
		if o.args == "" then
			M.delete_current()
		else
			local want = M.normalize(vim.fn.expand(o.args))
			for _, s in ipairs(M.list()) do
				if s.dir == want then
					local c = ask(("Delete session S%d (%s)?"):format(s.index, s.dir), "&Yes\n&No", 2)
					if c == 1 then
						os.remove(s.file)
						vim.notify(("[session] deleted S%d (%s)"):format(s.index, s.dir), vim.log.levels.INFO)
					end
					return
				end
			end
			vim.notify(("[session] no session for %s"):format(want), vim.log.levels.WARN)
		end
	end, { nargs = "?", bang = true, complete = function(_, line)
		return vim.tbl_map(function(s)
			return s.dir
		end, M.list())
	end, desc = "Delete current (no arg), other by name (arg) or via picker (!)" })

	vim.api.nvim_create_user_command("SessionMax", function(o)
		if o.args == "" then
			local m = M.get_max()
			vim.notify("[session] max_sessions = " .. (m or "unlimited"), vim.log.levels.INFO)
		else
			M.set_max(tonumber(o.args))
		end
	end, { nargs = "?", desc = "Show/set max session count (persisted)" })

	-- :cd / :cdw 精确改写（:cd! 保持原生）
	local function abbrev_exact(from, to)
		vim.cmd(("cnoreabbrev <expr> %s getcmdtype() == ':' && getcmdline() == '%s' ? '%s' : '%s'"):format(
			from,
			from,
			to,
			from
		))
	end
	vim.api.nvim_create_user_command("SmartCd", function(o)
		if o.args == "" then
			vim.cmd.cd() -- 裸 :cd 维持原生（回 $HOME）
		else
			M.smart_cd(vim.fn.expand(o.args))
		end
	end, { nargs = "?", complete = "dir", desc = ":cd with session awareness" })

	vim.api.nvim_create_user_command("SmartCdMove", function(o)
		if o.args == "" then
			vim.notify("[session] :cdw requires a directory", vim.log.levels.WARN)
		else
			M.cd_move(vim.fn.expand(o.args))
		end
	end, { nargs = 1, complete = "dir", desc = ":cdw move current session root" })

	abbrev_exact("cd", "SmartCd")
	abbrev_exact("cdw", "SmartCdMove")

	M.evict()
end

return M
