-- 全局 autocmd

local group = vim.api.nvim_create_augroup("user-autocmds", { clear = true })

-- yank 高亮反馈
vim.api.nvim_create_autocmd("TextYankPost", {
	group = group,
	pattern = "*",
	callback = function()
		vim.hl.on_yank({ timeout = 200 })
	end,
})

-- ===== 智能空缓冲区管理 =====
-- 判定"默认空白缓冲区"：无名、未修改、buftype 普通、内容全空
local function is_empty_scratch(bufnr)
	if not vim.api.nvim_buf_is_valid(bufnr) then
		return false
	end
	if vim.bo[bufnr].buftype ~= "" then -- 排除 neo-tree/终端/浮窗等特殊 buffer
		return false
	end
	if vim.bo[bufnr].modified or vim.bo[bufnr].buflisted == false then
		return false
	end
	if vim.fn.bufname(bufnr) ~= "" then
		return false
	end
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
	for _, line in ipairs(lines) do
		if line ~= "" then
			return false
		end
	end
	return #lines <= 1 -- 空文件或仅一个空行
end

-- 打开真实 buffer 时，清理残留的空白 scratch（避免 [No Name] 越积越多）
-- 注意：
-- - 正在窗口中显示的 buffer 不清理（例如欢迎页的渲染画布）
-- - 关闭最后一个文件 buffer 时，Neovim 原生行为会自动补一个空白 buffer，无需干预
local function buf_displayed(bufnr)
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		if vim.api.nvim_win_get_buf(win) == bufnr then
			return true
		end
	end
	return false
end

vim.api.nvim_create_autocmd("BufAdd", {
	group = group,
	pattern = "*",
	callback = function()
		vim.schedule(function()
			local cur = vim.api.nvim_get_current_buf()
			for _, b in ipairs(vim.api.nvim_list_bufs()) do
				if b ~= cur and not buf_displayed(b) and is_empty_scratch(b) then
					pcall(vim.cmd, "bdelete! " .. b)
				end
			end
		end)
	end,
})

-- ===== 会话持久化与特殊窗口 =====
local layout = require("utils.layout")
require("utils.session").setup() -- 会话管理器（命令/缩写/脏追踪/LRU）

-- 会话保存门控：非脏不落盘；cd! 临时目录不会写进会话文件
-- 会话保存前：收起全部登记组件（树/终端/dap-ui/trouble）+ 清理幻影 buffer。
-- 组件不收起就会被 mksession 当作普通窗口写进会话
-- （neo-tree E95 重名、"树变成标签页" 皆源于此）
vim.api.nvim_create_autocmd("User", {
	group = group,
	pattern = "PersistenceSavePre",
	callback = function()
		layout.close_closables()
		layout.wipe_phantom_buffers()
		require("utils.session").on_save_pre()
	end,
})
vim.api.nvim_create_autocmd("User", {
	group = group,
	pattern = "PersistenceSavePost",
	callback = function()
		require("utils.session").on_save_post()
	end,
})
vim.api.nvim_create_autocmd("User", {
	group = group,
	pattern = "PersistenceLoadPost",
	callback = function()
		-- 清掉会话恢复带回的陈旧跳转记录，避免 C-o/gb 在文件间"穿越"时
		-- 打开一堆从未主动打开过的文件
		pcall(vim.cmd, "clearjumps")
		layout.wipe_phantom_buffers()
		vim.schedule(function()
			pcall(vim.cmd.Neotree, "show")
		end)
	end,
})

-- ===== 浮窗失焦自动关闭 =====
-- 带操作界面的浮窗（Lazy/Mason 等）在焦点移走后自动收起
-- 清单与实现见 utils/layout.lua 的 float_auto_close_filetypes / setup_float_autoclose()
layout.setup_float_autoclose()

-- ===== 编辑窗口兜底 =====
-- 关闭最后一个普通编辑窗口（如 :q / 关闭标签）后，结构化地补回编辑窗口：
-- 有终端 → 新窗开在终端正上方；仅树 → 开在树右侧并保持树宽。
-- （逻辑封装于 utils/layout.lua，供其他开关类操作复用）

vim.api.nvim_create_autocmd("BufWinLeave", {
	group = group,
	pattern = "*",
	callback = function(args)
		if layout.suppress_fallback then
			return -- 会话切换等批量清场期间不补窗
		end
		if vim.v.exiting ~= vim.v.null and tostring(vim.v.exiting) ~= "" then
			return -- 退出过程中不干预
		end
		if vim.bo[args.buf].buftype ~= "" then
			return -- 只有普通文件窗口的离开才可能触发
		end
		-- 同步记录受管窗口状态（此刻布局尚未重排）
		local specials = layout.capture_specials()
		-- 延迟检查：等待窗口关闭的布局变化完成（立即 schedule 会读到尚未移除的窗口，
		-- 导致误判"仍有编辑窗口"而跳过补窗）
		vim.defer_fn(function()
			if #vim.api.nvim_list_wins() == 0 then
				return
			end
			layout.ensure_edit_window(specials, args.buf)
		end, 80)
	end,
})
