local layout = require("utils.layout")

local M = {}

--- <A-t>：终端开关
--- - 打开时：底部弹出终端，焦点进入终端并自动切到 insert 模式；
---   若目录树开着，把它推到最左全高 —— 形成
---   「目录树(左,全高) | 文件(右上) + 终端(右下)」的布局，
---   终端不会横跨树下方把树挤矮
--- - 关闭时：焦点自然回落
function M.open_term()
	local term_visible_before = layout.find_win_by_ft("toggleterm") ~= nil

	-- 记住目录树当前宽度：wincmd H 会把它重置为约半屏，之后需要恢复
	local tree_win_before = layout.find_win_by_ft("neo-tree")
	local tree_width_before = tree_win_before and vim.api.nvim_win_get_width(tree_win_before) or nil

	vim.cmd.ToggleTerm()

	if not term_visible_before then
		-- 终端刚打开：调整布局并聚焦终端
		vim.schedule(function()
			local tw = layout.find_win_by_ft("toggleterm")
			if not tw then
				return
			end
			-- 目录树让出底部：移动到最左侧并占满全高，然后恢复原有宽度
			local tree_win = layout.find_win_by_ft("neo-tree")
			if tree_win then
				vim.api.nvim_set_current_win(tree_win)
				pcall(vim.cmd, "wincmd H") -- H = 移到最左，占满全高
				local width = tree_width_before or math.floor(vim.o.columns * 0.24)
				pcall(vim.api.nvim_win_set_width, tree_win, width)
			end
			tw = layout.find_win_by_ft("toggleterm")
			if tw then
				vim.api.nvim_set_current_win(tw)
				if vim.fn.mode() ~= "t" then
					vim.cmd.startinsert()
				end
			end
		end)
	end
end

return M
