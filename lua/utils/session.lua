-- 会话管理器
--
-- 存储格式（跨平台，无路径字符串解析）：
--   state/sessions/index.json   名册：{ sessions = [ {id, dir, branch, file} ] }
--   state/sessions/<id>.vim     mksession 内容文件（新会话用随机 id 命名）
-- 旧版（%编码文件名）会话在 setup 时自动迁移进名册，原文件名保留。
--
-- 职责边界：
-- - 本模块全权负责 mksession 的写盘时机与目标（脏门控 + 退出落盘）
-- - 目录关系是索引里的数据，不是文件名 —— 任意 OS 怪路径都安全
-- - 窗口几何相关一律调用 utils/layout 的接口

local uv = vim.uv or vim.loop

local layout = require("utils.layout")

local M = {}

M.state = {
	active_root = nil, -- 当前会话的根目录（nil = 尚未处于任何会话）
	dirty = false, -- 本生命周期内是否发生过文本修改/写盘
}

-- 抑制 DirChanged 提示（会话切换/退出落盘自身引发的 chdir 不算"用户换目录"）
M._quiet = false

-- 测试钩子：注入后替代 confirm，使交互决策可确定性验证
M._confirm_stub = nil

--- 统一的确认入口
local function ask(prompt, choices, default)
	if M._confirm_stub then
		return M._confirm_stub(prompt, choices, default)
	end
	return vim.fn.confirm(prompt, choices, default)
end

-- ===== 平台无关的路径比较 =====

---@return boolean 两目录指向同一位置（Windows 下忽略大小写）
function M.same_path(a, b)
	a, b = vim.fs.normalize(a), vim.fs.normalize(b)
	if jit.os == "Windows" then
		a, b = a:lower(), b:lower()
	end
	return a == b
end

--- 规范化目录：展开为绝对路径（含 ~）并去掉尾部分隔符
function M.normalize(dir)
	dir = vim.fn.fnamemodify(dir, ":p")
	return (vim.fs.normalize(dir):gsub("/+$", ""))
end

-- ===== 索引（名册）=====

local sessions_dir = vim.fn.stdpath("state") .. "/sessions/"
local index_path = sessions_dir .. "index.json"
local _index = nil

local function load_index()
	if _index then
		return _index
	end
	vim.fn.mkdir(sessions_dir, "p")
	local f = io.open(index_path, "r")
	if f then
		local ok, data = pcall(vim.json.decode, f:read("*a"))
		f:close()
		_index = (ok and type(data) == "table" and type(data.sessions) == "table") and data or { sessions = {} }
	else
		_index = { sessions = {} }
	end
	return _index
end

local function save_index()
	local f = io.open(index_path, "w")
	if f then
		f:write(vim.json.encode(_index))
		f:close()
	end
end

local function new_id()
	local id
	repeat
		id = string.format("%08x", math.random(0, 0x7fffffff))
	until not vim.uv.fs_stat(sessions_dir .. id .. ".vim")
	return id
end

--- 为根目录创建名册条目（记录当时分支标签，仅供展示）
local function create_entry(dir)
	local e = {
		id = new_id(),
		dir = dir,
		branch = nil,
		file = sessions_dir .. new_id() .. ".vim",
	}
	if uv.fs_stat(dir .. "/.git") then
		local out = vim.fn.systemlist({ "git", "-C", dir, "branch", "--show-current" })
		if vim.v.shell_error == 0 and out[1] and out[1] ~= "" and out[1] ~= "main" and out[1] ~= "master" then
			e.branch = out[1]
		end
	end
	table.insert(load_index().sessions, e)
	save_index()
	return e
end

--- 某目录下的全部条目（按内容文件 mtime 降序，最新在前）
local function entries_for_dir(dir)
	local out = {}
	for _, e in ipairs(load_index().sessions) do
		if M.same_path(e.dir, dir) and uv.fs_stat(e.file) then
			out[#out + 1] = e
		end
	end
	table.sort(out, function(a, b)
		local ma = (uv.fs_stat(a.file) or {}).mtime or { sec = 0 }
		local mb = (uv.fs_stat(b.file) or {}).mtime or { sec = 0 }
		return ma.sec > mb.sec
	end)
	return out
end

local function entry_for_active()
	local root = M.state.active_root
	if not root then
		return nil
	end
	local list = entries_for_dir(root) -- 最新优先
	return list[1]
end

--- 公开：目录 → 最新条目（供命令补全等复用）
function M.newest_entry_for_dir(dir)
	local list = entries_for_dir(M.normalize(dir))
	return list[1]
end

-- ===== 脏判定 =====

---@return boolean 是否有未落盘的实质内容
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

-- ===== 列表 / 展示 =====

---@return {index, dir, branch, file, mtime}[] 按 mtime 升序（老→新），index 稳定
function M.list()
	local out = {}
	for _, e in ipairs(load_index().sessions) do
		local st = uv.fs_stat(e.file)
		if st then
			out[#out + 1] = { dir = e.dir, branch = e.branch, file = e.file, mtime = st.mtime }
		end
	end
	table.sort(out, function(a, b)
		return a.mtime.sec < b.mtime.sec
	end)
	for i, item in ipairs(out) do
		item.index = i
	end
	return out
end

--- 选择器条目格式：S<序号> <目录>[ ⟨分支⟩]
local function format_item(it)
	return ("S%d %s%s"):format(it.index, it.dir, it.branch and ("  ⟨" .. it.branch .. "⟩") or "")
end

-- ===== 写盘 =====

local function write_session(entry)
	vim.cmd("mks! " .. vim.fn.fnameescape(entry.file))
end

--- 把当前活动会话按需落盘（非脏直接跳过；缓冲会话首次落盘时创建条目）
local function persist_active_if_dirty()
	local root = M.state.active_root
	if not (root and M.is_dirty()) then
		return
	end
	M.fire_save_pre()
	local entry = entry_for_active() or create_entry(root)
	entry.dir = M.normalize(root) -- cdw/缓冲期可能已变更
	write_session(entry)
	M.state.dirty = false
	M.fire_save_post()
end

-- 兼容钩子（autocmd.lua 通过 User PersistenceSavePre/Post 触发）：
-- chdir 回会话根（mksession 记录的是 cwd）+ 记录文件存在性
function M.on_save_pre()
	local e = entry_for_active()
	if e then
		pcall(vim.cmd.cd, e.dir)
	end
end

function M.on_save_post() end -- 写盘完全被脏门控把守，无残留需清理

--- 包装 User 事件，保持既有钩子链兼容
function M.fire_save_pre()
	vim.api.nvim_exec_autocmds("User", { pattern = "PersistenceSavePre" })
end
function M.fire_save_post()
	vim.api.nvim_exec_autocmds("User", { pattern = "PersistenceSavePost" })
end
function M.fire_load_pre()
	vim.api.nvim_exec_autocmds("User", { pattern = "PersistenceLoadPre" })
end
function M.fire_load_post()
	vim.api.nvim_exec_autocmds("User", { pattern = "PersistenceLoadPost" })
end

-- ===== 清场 =====

--- 清场：收起登记组件（终端/目录树/dap-ui/trouble）并清空普通 buffer。
--- 前置：未保存修改已经过审阅处理。
local function teardown()
	layout.suppress_fallback = true
	layout.close_closables()
	for _, b in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted and vim.bo[b].buftype == "" then
			pcall(vim.cmd, "bdelete! " .. b)
		end
	end
	vim.defer_fn(function()
		layout.suppress_fallback = false
	end, 200)
end

--- 逐个审阅未保存 buffer：打开展示 → Save / Discard / Cancel
---@param verb string 操作描述
---@return boolean false=用户取消
local function review_unsaved_buffers(verb)
	local infos = vim.fn.getbufinfo({ bufmodified = 1 })
	table.sort(infos, function(a, b)
		return (a.lastused or 0) > (b.lastused or 0)
	end)
	for _, info in ipairs(infos) do
		local b = info.bufnr
		if vim.api.nvim_buf_is_valid(b) and info.listed == 1 and vim.bo[b].buftype == "" and vim.bo[b].modified then
			vim.api.nvim_set_current_buf(b)
			vim.cmd("redraw")
			local c = ask(("Save %q before %s?"):format(vim.fn.bufname(b), verb), "&Save\n&Discard\n&Cancel", 1)
			if c == 3 then
				vim.notify("[session] cancelled", vim.log.levels.INFO)
				return false
			elseif c == 1 then
				vim.cmd("write")
				if vim.bo[b].modified then
					vim.notify(
						("[session] failed to save %q — operation aborted to protect your changes"):format(vim.fn.bufname(b)),
						vim.log.levels.ERROR
					)
					return false
				end
			end
		end
	end
	return true
end

-- ===== 打开 / 切换 =====

--- 打开/切换到目录对应的会话（同目录多份取最新；不存在则为全新工作区）。
--- 未落盘修改逐文件审阅，可随时取消。
function M.open(dir, opts)
	dir = M.normalize(dir)
	opts = opts or {}

	if M.state.active_root and M.same_path(M.state.active_root, dir) then
		if not opts.silent then
			vim.notify(("[session] already in %s"):format(dir), vim.log.levels.INFO)
		end
		return
	end

	if not review_unsaved_buffers("switching sessions") then
		return
	end

	M._quiet = true -- 切换引发的 chdir 不触发 DirChanged 提示
	persist_active_if_dirty()

	M._loading = true -- source 会话的批量增删不触发脏追踪
	teardown()
	local candidates = entries_for_dir(dir)
	local target = candidates[1]
	M.fire_load_pre()
	if target then
		vim.cmd("silent! source " .. vim.fn.fnameescape(target.file))
	else
		pcall(vim.cmd.cd, dir)
	end
	M.fire_load_post()

	M.state.active_root = dir
	M.state.dirty = false
	vim.defer_fn(function()
		layout.suppress_fallback = false
		M._loading = false
	end, 250)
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
	M.open(list[#list].dir)
end

-- ===== 删除 =====

--- 删除当前会话：审阅流 → 移除条目与文件 → 同目录落地缓冲会话
function M.delete_current()
	if not M.state.active_root then
		vim.notify("[session] no active session", vim.log.levels.WARN)
		return
	end

	local old_root = M.state.active_root
	local specials = layout.capture_specials()

	if not review_unsaved_buffers("deleting this session") then
		return
	end

	local entry = M.newest_entry_for_dir(old_root)
	if entry then
		os.remove(entry.file)
		local idx = load_index().sessions
		for i = #idx, 1, -1 do
			if idx[i].file == entry.file then
				table.remove(idx, i)
			end
		end
		save_index()
	end

	teardown()

	-- 缓冲会话：同目录、从未保存 ⇒ 不产生任何文件
	pcall(vim.cmd.cd, old_root)
	layout.ensure_edit_window(specials)
	pcall(vim.cmd.Neotree, "show") -- teardown 收起了树，落地后请回
	M.state.active_root = old_root
	M.state.dirty = false
	vim.notify(("[session] deleted; fresh buffer session at %s"):format(old_root), vim.log.levels.INFO)
end

--- 选择器删除其他会话
function M.delete_by_picker()
	local items = vim.tbl_filter(function(s)
		return not (M.state.active_root and M.same_path(s.dir, M.state.active_root))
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
				local idx = load_index().sessions
				for i = #idx, 1, -1 do
					if idx[i].file == item.file then
						table.remove(idx, i)
					end
				end
				save_index()
				vim.notify(("[session] deleted S%d (%s)"):format(item.index, item.dir), vim.log.levels.INFO)
			end
		end
	end)
end

-- ===== cd 家族 =====
-- 设计决定：:cd 回归原生语义（仅换工作目录），与会话系统完全解耦。
-- 会话的加载只有显式入口：:SessionSwitch（可带目录参数）/ 欢迎页按钮。

--- 移动当前会话的根目录（原 :cdw 语义）：名册字段更新，buffer 与内容文件不动。
--- 无活动会话时为「收养」语义：在目标目录建立新条目并激活。
--- 目标目录已拥有会话时拒绝执行，避免两条目指向同一根。
function M.cd_move(dir)
	dir = M.normalize(dir)
	if vim.fn.isdirectory(dir) == 0 then
		vim.notify(("[session] not a directory: %s"):format(dir), vim.log.levels.ERROR)
		return
	end
	local old_root = M.state.active_root
	local adopted = old_root == nil
	if not adopted and M.same_path(old_root, dir) then
		vim.cmd.cd(dir) -- 同根：仅换目录
		return
	end
	-- 目标目录已拥有会话时拒绝，避免两条目指向同一根
	if #entries_for_dir(dir) > 0 then
		vim.notify(
			("[session] %s already owns a session — switch with :SessionSwitch instead"):format(dir),
			vim.log.levels.ERROR
		)
		return
	end

	local entry
	if adopted then
		entry = create_entry(dir)
	else
		-- 活动会话可能仍是「缓冲会话」（尚未落过盘）——此时在新根补建条目
		entry = M.newest_entry_for_dir(old_root) or create_entry(dir)
		entry.dir = dir
	end
	-- 内容文件缺失（缓冲会话）时立即落一份快照，
	-- 否则条目会因 fs_stat 过滤而对列表/路由不可见
	if not uv.fs_stat(entry.file) then
		write_session(entry)
	end
	save_index()

	vim.cmd.cd(dir)
	M.state.active_root = dir
	vim.notify(
		adopted and ("[session] adopted new root: %s"):format(dir) or ("[session] moved to %s (buffers kept)"):format(dir),
		vim.log.levels.INFO
	)
end

--- 列出全部会话（非交互，单条通知）
function M.list_notify()
	local items = M.list()
	if #items == 0 then
		vim.notify("[session] no sessions yet", vim.log.levels.WARN)
		return
	end
	local lines = {}
	for _, it in ipairs(items) do
		lines[#lines + 1] = format_item(it)
	end
	vim.notify("Sessions:\n" .. table.concat(lines, "\n"), vim.log.levels.INFO)
end

--- 目录变更时的会话发现提示：落在有会话的目录时告知可 :SessionSwitch . 加载
local function setup_dirchanged_notice(grp)
	vim.api.nvim_create_autocmd("DirChanged", {
		group = grp,
		pattern = "*",
		callback = function()
			-- 会话切换/退出落盘自身引发的 chdir 不提示
			if M._quiet then
				return
			end
			local dir = M.normalize(vim.fn.getcwd())
			local best = nil -- list 升序遍历，最终留下最新的匹配
			for _, s in ipairs(M.list()) do
				if M.same_path(s.dir, dir) then
					best = s
				end
			end
			if best then
				vim.notify(("[session] found %s here — :SessionSwitch . to load"):format(format_item(best)), vim.log.levels.INFO)
			end
		end,
	})
end

-- ===== 上限与 LRU 驱逐 =====

local settings_path = vim.fn.stdpath("state") .. "/nvim-session.json"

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

function M.get_max()
	return load_settings().max_sessions
end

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

--- LRU 驱逐：超出上限从最老开始删除（活动会话豁免），逐个告警
function M.evict()
	local max = M.get_max()
	if not max or max <= 0 then
		return
	end
	local list = M.list()
	if #list <= max then
		return
	end
	local excess = #list - max
	for _, s in ipairs(list) do -- 升序 = 最老在前
		if excess <= 0 then
			break
		end
		if not (M.state.active_root and M.same_path(s.dir, M.state.active_root)) then
			os.remove(s.file)
			local idx = load_index().sessions
			for i = #idx, 1, -1 do
				if idx[i].file == s.file then
					table.remove(idx, i)
				end
			end
			vim.notify(("Session%d is aborted: (%s)"):format(s.index, s.dir), vim.log.levels.WARN)
			excess = excess - 1
		end
	end
	save_index()
end

-- ===== 状态栏 =====

function M.statusline()
	local root = M.state.active_root
	if not root then
		return ""
	end
	local idx, name = nil, vim.fs.basename(root)
	for _, s in ipairs(M.list()) do
		if M.same_path(s.dir, root) then
			idx = s.index
			name = vim.fs.basename(root)
			break
		end
	end
	if idx then
		return ("󰆏 S%d:%s"):format(idx, name)
	end
	return ("󰆏 %s"):format(name)
end

-- ===== 迁移与注册 =====

--- 旧版 %编码 文件名的尽力解码（仅一次性迁移使用）
local function legacy_decode(file)
	local name = vim.fs.basename(file):match("^(.*)%.vim$")
	if not name or not name:find("%%") then
		return nil -- 新体系 id 命名或无法识别
	end
	local parts = vim.split(name, "%%", { plain = true })
	local dir = parts[1]:gsub("%%", "/")
	if jit.os == "Windows" then
		dir = dir:gsub("^(%w)/", "%1:/")
	end
	return { dir = dir, branch = parts[2] }
end

--- 把旧格式会话导入名册（幂等：已在名册中的文件跳过）
local function import_legacy()
	local changed = false
	for _, file in ipairs(vim.fn.glob(sessions_dir .. "*.vim", true, true)) do
		local known = false
		for _, e in ipairs(load_index().sessions) do
			if e.file == file then
				known = true
				break
			end
		end
		if known then
			goto continue
		end
		local dec = legacy_decode(file)
		if dec then
			table.insert(_index.sessions, { id = new_id(), dir = dec.dir, branch = dec.branch, file = file })
			changed = true
		end
		::continue::
	end
	if changed then
		save_index()
	end
end

function M.pick()
	local items = M.list()
	if #items == 0 then
		vim.notify("[session] no sessions yet", vim.log.levels.WARN)
		return
	end
	vim.ui.select(items, { prompt = "Switch to session: ", format_item = format_item }, function(item)
		if item then
			M.open(item.dir)
		end
	end)
end

function M.setup()
	math.randomseed(os.time() + (uv.getpid() or 0))
	load_index()
	import_legacy()

	local grp = vim.api.nvim_create_augroup("session-manager", { clear = true })

	-- 脏追踪（语义：会话的「内容」或「结构」发生变化即算被使用过）
	-- - BufWritePost：写盘
	-- - TextChanged(I)：任何文本修改（含后续 undo 的——修改过就是修改过）
	-- - BufDelete：从会话名单中移除 buffer（如 <leader>bq 关闭）。
	--   若不追踪，退出时跳过落盘会把磁盘上的旧名单原样留下，
	--   已关闭的文件下次恢复时"复活"
	vim.api.nvim_create_autocmd({ "BufWritePost", "TextChanged", "TextChangedI", "BufDelete" }, {
		group = grp,
		pattern = "*",
		callback = function()
			if M._loading then
				return -- 会话恢复引发的批量增删不是用户操作
			end
			M.state.dirty = true
		end,
	})

	-- 退出落盘（非脏不产生任何文件；替代旧 persistence 的无条件保存）
	vim.api.nvim_create_autocmd("VimLeavePre", {
		group = grp,
		pattern = "*",
		callback = function()
			M.persist_on_exit()
		end,
	})

	-- 目录变更提示：落在有会话的目录时告知可 :SessionSwitch . 加载
	setup_dirchanged_notice(grp)

	-- ===== 命令（统一 Session 前缀）=====
	vim.api.nvim_create_user_command("SessionSwitch", function(o)
		if o.args == "" then
			M.pick()
			return
		end
		local d = M.normalize(vim.fn.expand(o.args))
		if not M.newest_entry_for_dir(d) then
			vim.notify(("[session] no session for %s"):format(d), vim.log.levels.WARN)
			return
		end
		M.open(d)
	end, { nargs = "?", complete = function(_, line)
		return vim.tbl_map(function(s)
			return s.dir
		end, M.list())
	end, desc = "Pick a session (no arg) or switch to a directory's session" })

	vim.api.nvim_create_user_command("SessionCd", function(o)
		if o.args == "" then
			vim.notify("[session] :SessionCd requires a directory", vim.log.levels.WARN)
			return
		end
		M.cd_move(vim.fn.expand(o.args))
	end, { nargs = 1, complete = "dir", desc = "Move current session root (former :cdw)" })

	vim.api.nvim_create_user_command("SessionList", function()
		M.list_notify()
	end, { desc = "List all sessions (notification)" })

	vim.api.nvim_create_user_command("SessionNew", function(o)
		local dir = o.args ~= "" and o.args or vim.fn.input("New session directory: ", vim.fn.getcwd() .. "/", "dir")
		if dir == "" then
			return
		end
		local d = M.normalize(vim.fn.expand(dir))
		if vim.fn.isdirectory(d) == 0 then
			vim.notify(("[session] not a directory: %s"):format(d), vim.log.levels.ERROR)
			return
		end
		local existing = entries_for_dir(d)
		if #existing > 0 then
			local label = d .. (existing[1].branch and (" ⟨" .. existing[1].branch .. "⟩") or "")
			vim.notify(
				("[session] already exists for %s — use :SessionSwitch"):format(label),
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
			local hit = M.newest_entry_for_dir(want)
			if hit then
				local c = ask(("Delete session (%s)?"):format(hit.dir), "&Yes\n&No", 2)
				if c == 1 then
					os.remove(hit.file)
					local idx = load_index().sessions
					for i = #idx, 1, -1 do
						if idx[i].file == hit.file then
							table.remove(idx, i)
						end
					end
					save_index()
					vim.notify(("[session] deleted (%s)"):format(hit.dir), vim.log.levels.INFO)
				end
			else
				vim.notify(("[session] no session for %s"):format(want), vim.log.levels.WARN)
			end
		end
	end, { nargs = "?", bang = true, complete = function(_, line)
		return vim.tbl_map(function(s)
			return s.dir
		end, M.list())
	end, desc = "Delete current (no arg), by dir (arg) or via picker (!)" })

	vim.api.nvim_create_user_command("SessionMax", function(o)
		if o.args == "" then
			vim.notify("[session] max_sessions = " .. (M.get_max() or "unlimited"), vim.log.levels.INFO)
		else
			M.set_max(tonumber(o.args))
		end
	end, { nargs = "?", desc = "Show/set max session count (persisted)" })

	M.evict()
end

--- 退出落盘入口（VimLeavePre）：先走既有 SavePre 钩子链（关树/清幻影/chdir 根），再按脏门控写盘
function M.persist_on_exit()
	if not (M.state.active_root and M.is_dirty()) then
		return -- 非脏：什么都不写，纯浏览自动丢弃
	end
	M._quiet = true -- 落盘的 chdir 不触发目录提示
	M.fire_save_pre() -- 关树 / 清幻影 / chdir 回会话根
	local root = M.normalize(M.state.active_root)
	local entry = M.newest_entry_for_dir(root) or create_entry(root)
	write_session(entry)
	M.state.dirty = false
	M.fire_save_post()
	M._quiet = false
end

return M
