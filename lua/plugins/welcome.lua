-- 欢迎页（dashboard-nvim）
-- ════════════════ 自定义指南 ════════════════
--   header : 开头 ASCII 字符画，逐行字符串，随便替换
--   center : 动作按钮列表 { icon, desc, key, action }，增删改条目即可
--   footer : 页脚函数，返回字符串数组
-- ═════════════════════════════════════════════

return {
	"nvimdev/dashboard-nvim",
	lazy = true,
	event = "VimEnter",
	dependencies = {
		"nvim-tree/nvim-web-devicons",
		"folke/persistence.nvim",
	},
	config = function()
		-- 仅在无文件参数启动时启用（nvim file.xxx 打开文件时不显示欢迎页）
		if vim.fn.argc() > 0 then
			return
		end

		-- ★ 自定义区 1：ASCII 头图
		local header_art = {
			"",
			" ███╗   ██╗███████╗ ██████╗ ██╗   ██╗██╗███╗   ███╗",
			" ████╗  ██║██╔════╝██╔═══██╗██║   ██║██║████╗ ████║",
			" ██╔██╗ ██║█████╗  ██║   ██║██║   ██║██║██╔████╔██║",
			" ██║╚██╗██║██╔══╝  ██║   ██║╚██╗ ██╔╝██║██║╚██╔╝██║",
			" ██║ ╚████║███████╗╚██████╔╝ ╚████╔╝ ██║██║ ╚═╝ ██║",
			" ╚═╝  ╚═══╝╚══════╝ ╚═════╝   ╚═══╝  ╚═╝╚═╝     ╚═╝",
			"",
		}

		-- ★ 自定义区 2：动作按钮
		local center_items = {			{
				icon = " ",
				desc = "Find File          ",
				key = "f",
				action = "Telescope find_files",
			},
			{
				icon = " ",
				desc = "Grep Project       ",
				key = "g",
				action = "Telescope live_grep",
			},
			{
				icon = " ",
				desc = "New Buffer         ",
				key = "e",
				action = "lua require('utils.welcome').enter_edit()",
			},
			{
				icon = " ",
				desc = "Recent Files       ",
				key = "r",
				action = "Telescope oldfiles",
			},
					{
						icon = " ",
						desc = "Restore Session    ",
						key = "s",
						action = "lua require('utils.session').switch_last()",
					},
					{
						icon = " ",
						desc = "Select Session     ",
						key = "S",
						action = "lua require('utils.session').pick()",
					},
			{
				icon = " ",
				desc = "Quit               ",
				key = "q",
				action = "confirm qa",
			},
		}

		require("dashboard").setup({
			theme = "doom",
			hide = {
				statusline = false,
				tabline = false,
			},
			config = {
				vertical_center = true, -- 头图与选项整体上下居中（主题内建）
				header = header_art,
				center = center_items,
				-- ★ 自定义区 3：页脚
				footer = function()
					local ok, stats = pcall(function()
						return require("lazy").stats()
					end)
					if ok and stats and stats.count and stats.count > 0 then
						return {
							"",
							" ⚡ " .. tostring(stats.loaded or "?") .. "/" .. tostring(stats.count) .. " plugins",
						}
					end
					return { "", "" }
				end,
			},
		})
	end,
}
