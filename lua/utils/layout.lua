-- 窗口布局辅助接口
--
-- 设计目标：把「目录树 / 终端」这类受管窗口与普通编辑窗口区分开，
-- 提供「记录特殊窗口状态 → 结构化恢复编辑窗口」的小型接口，
-- 供开关终端、开关 buffer 等操作复用，避免各处自行拼布局导致错位。
--
-- 使用约定：
--   1. 在任何会改变布局的操作【之前】调用 M.capture_specials()
--      （必须同步调用，延迟后拿到的是重排后的错误尺寸）
--   2. 操作完成后调用 M.ensure_edit_window(specials) 恢复/补齐编辑窗口
--
-- 受管窗口清单：这些窗口不参与"编辑窗口"判定，恢复时按各自规则归位。
-- 受管窗口的判定统一走 buftype/filetype 检查，见各函数。

local M = {}

-- 布局抑制开关：会话切换等批量清场操作期间置 true，
-- 让 BufWinLeave 兜底补窗逻辑暂时闭嘴（否则会往正在清空的现场里塞窗口）
M.suppress_fallback = false

-- ===== 可收起组件登记 =====
-- 会话保存 / 切换清场前需要统一收起的界面组件。
-- 这些组件的窗口若留在现场，会被 mksession 当作普通窗口写进会话，
-- 轻则恢复出空壳窗口，重则重名冲突（neo-tree E95 事件的根源）。
--
-- value 语义：
--   nil      → 直接关闭该组件的可见窗口
--   function → 调用自定义收起逻辑（组件有状态化 API 时使用）
-- 新增浮窗类组件时在此登记即可，无需改动任何调用方。
M.closable = {
	["neo-tree"] = function()
		pcall(vim.cmd.Neotree, "close")
	end,
	["dapui"] = function()
		if package.loaded["dapui"] then -- 未加载时不强制拉起 DAP 栈
			pcall(function()
				require("dapui").close()
			end)
		end
	end,
	["trouble"] = function()
		if package.loaded["trouble"] then
			pcall(function()
				require("trouble").close()
			end)
		end
	end,
	["toggleterm"] = nil, -- 直接关窗即可
}

--- 收起所有【已登记且当前可见】的组件窗口。
--- 函数收起器执行后复查：若同名窗口仍在（组件未加载/收起失败），
--- 回退为直接关闭窗口，保证现场干净。
function M.close_closables()
	local fts = vim.tbl_keys(M.closable)
	table.sort(fts) -- 稳定顺序
	for _, ft in ipairs(fts) do
		local win = M.find_win_by_ft(ft)
		if win then
			local closer = M.closable[ft]
			if type(closer) == "function" then
				closer()
			end
			-- 复查：函数收起后窗口可能仍在（未加载/收起失败）
			win = M.find_win_by_ft(ft)
			if win then
				pcall(vim.api.nvim_win_close, win, true)
			end
		end
	end
end

--- 查找第一个具有指定 filetype 的窗口，返回 winid 或 nil
function M.find_win_by_ft(ft)
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		local buf = vim.api.nvim_win_get_buf(win)
		if vim.bo[buf].filetype == ft then
			return win
		end
	end
	return nil
end

---@return boolean 是否存在普通编辑窗口（buftype 为空的可编辑缓冲区）
function M.has_edit_window()
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		local b = vim.api.nvim_win_get_buf(win)
		if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buftype == "" then
			return true
		end
	end
	return false
end

--- 记录受管窗口的当前状态（同步！须在布局改动前调用）
---@return table specials { tree = {win, width} | nil, term = winid | nil }
function M.capture_specials()
	local s = {}
	local tree = M.find_win_by_ft("neo-tree")
	if tree then
		s.tree = { win = tree, width = vim.api.nvim_win_get_width(tree) }
	end
	s.term = M.find_win_by_ft("toggleterm")
	return s
end

--- 找到最近使用过的「隐藏」普通 buffer（listed 但当前无窗口显示）
---@param exclude integer|nil 排除的 buffer（如刚刚被关闭的那个）
---@return integer|nil bufnr
function M.find_recent_hidden_buffer(exclude)
	local displayed = {}
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		displayed[vim.api.nvim_win_get_buf(win)] = true
	end
	local best, best_tick = nil, -1
	for _, info in ipairs(vim.fn.getbufinfo()) do
		if
			info.bufnr
			and info.bufnr ~= exclude
			and not displayed[info.bufnr]
			and info.listed == 1
			and vim.fn.bufname(info.bufnr) ~= "" -- 排除无名草稿（可能是修改中的临时内容）
		then
			local bt = vim.bo[info.bufnr].buftype
			if bt == "" and (info.lastused or 0) > best_tick then
				best, best_tick = info.bufnr, (info.lastused or 0)
			end
		end
	end
	return best
end

--- 结构化地补齐编辑窗口（若无）：
--- - 终端在：新窗开在终端正上方（同一右列，保持上下堆叠）
--- - 仅目录树在：新窗开在树右侧（splitright），并恢复树的原宽度
--- - 都不在：普通分屏补窗
--- 补窗时优先恢复最近使用的隐藏文件 buffer（不含刚关闭的这个）；
--- 确实没有才显示空白 buffer。这样"退出空 buffer 窗口 / 关闭唯一可见文件"
--- 时不会凭空弹出一个新的空窗口或原样复活刚关的文件。
---@param specials table M.capture_specials() 的返回值
---@param exclude_bufnr integer|nil 刚被关闭的 buffer，候选时排除
function M.ensure_edit_window(specials, exclude_bufnr)
	if M.has_edit_window() then
		return
	end
	specials = specials or {}
	local hidden = M.find_recent_hidden_buffer(exclude_bufnr)

	if specials.term and vim.api.nvim_win_is_valid(specials.term) then
		vim.api.nvim_set_current_win(specials.term)
		pcall(vim.cmd, "leftabove new") -- 新窗落在终端正上方，保持右列上下结构
	elseif specials.tree and vim.api.nvim_win_is_valid(specials.tree.win) then
		vim.api.nvim_set_current_win(specials.tree.win)
		pcall(vim.cmd, "vnew") -- splitright=true：新窗开在树右侧
		local width = specials.tree.width or math.floor(vim.o.columns * 0.24)
		pcall(vim.api.nvim_win_set_width, specials.tree.win, width)
	else
		pcall(vim.cmd, "new") -- 普通水平分屏补窗（不覆盖 qf/浮窗等特殊窗口内容）
	end

	if hidden then
		pcall(vim.cmd, "buffer " .. hidden)
	end
end

--- 清理「幻影 buffer」：有名、普通类型、内容为空、且磁盘上不存在对应文件。
--- 成因：mksession 只保存 buffer 名单不保存内容；若某个未写入过的新建文件
--- （如 :new a 后没保存）被存进会话，下次恢复就会出现一个空壳。
--- 在会话保存前与恢复后各调用一次，双向杜绝。
function M.wipe_phantom_buffers()
	for _, info in ipairs(vim.fn.getbufinfo()) do
		local b = info.bufnr
		if info.listed == 1 and vim.api.nvim_buf_is_loaded(b) and vim.bo[b].buftype == "" then
			local name = vim.fn.bufname(b)
			if name ~= "" and vim.fn.filereadable(vim.fs.normalize(name)) == 0 then
				-- 内容为空且未被修改才算幻影；
				-- modified 的保护用户可能正在编辑（哪怕是清空后的草稿）
				if not vim.bo[b].modified and vim.api.nvim_buf_line_count(b) <= 1 then
					pcall(vim.cmd, "bdelete! " .. b)
				end
			end
		end
	end
end

-- ===== 浮窗失焦自动关闭 =====
-- 带操作界面的浮窗（Lazy/Mason 等）在焦点移走后自动收起。
-- 手动列表制：telescope/cmp 这类本身就依赖浮窗聚焦的组件绝不加入。
M.float_auto_close_filetypes = { "lazy", "mason" }

--- 注册失焦自动关闭 autocmd（幂等，启动时调用一次即可）
function M.setup_float_autoclose()
	local group = vim.api.nvim_create_augroup("layout-float-autoclose", { clear = true })
	local closing = false
	vim.api.nvim_create_autocmd("WinEnter", {
		group = group,
		pattern = "*",
		callback = function()
			if closing then
				return
			end
			local cur = vim.api.nvim_get_current_win()
			for _, win in ipairs(vim.api.nvim_list_wins()) do
				if win ~= cur then
					local buf = vim.api.nvim_win_get_buf(win)
					local cfg = vim.api.nvim_win_get_config(win)
					if
						cfg.relative ~= ""
						and vim.list_contains(M.float_auto_close_filetypes, vim.bo[buf].filetype)
					then
						closing = true
						vim.schedule(function()
							pcall(vim.api.nvim_win_close, win, true)
							closing = false
						end)
					end
				end
			end
		end,
	})
end

return M
