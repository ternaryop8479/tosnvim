return {
	{
		"akinsho/bufferline.nvim",
		lazy = true,
		event = "BufAdd",
		dependencies = { "nvim-tree/nvim-web-devicons" },
		config = function()
			require("bufferline").setup({
				options = {
					separator_style = "slant",
					themeable = true,
					offsets = {
						{
							filetype = "neo-tree",
							text = "Neo Tree",
							text_align = "left",
							separator = true,
						},
					},
				},
				-- 高亮配色交给 colorscheme（tokyonight 内建 bufferline 集成），
				-- 移除了旧配置中约 100 行手抄主题色值
			})
		end,
	},
	{
		"nvim-neo-tree/neo-tree.nvim",
		-- 启动即加载：VimEnter 时自动展开文件树
		lazy = false,
		dependencies = {
			"nvim-lua/plenary.nvim",
			"MunifTanjim/nui.nvim",
			"nvim-tree/nvim-web-devicons",
			"mrbjarksen/neo-tree-diagnostics.nvim",
		},
		init = function()
			-- 三种启动场景：
			--   nvim            → 欢迎页接管（见 welcome.lua），进入编辑态后自动展开树
			--   nvim <目录>     → 直接展开目录树
			--   nvim <文件>     → 不干扰，聚焦目标文件
			local opened = false
			vim.api.nvim_create_autocmd({ "VimEnter", "BufReadPost", "BufNewFile" }, {
				pattern = "*",
				callback = function(args)
					if args.event == "VimEnter" then
						if vim.fn.isdirectory(args.file) == 1 then
							vim.schedule(function()
								pcall(vim.cmd.Neotree, "show")
							end)
						end
						return
					end
					if opened or vim.fn.argc() > 0 then
						return
					end
					if vim.bo[args.buf].buftype == "" then
						opened = true
						vim.schedule(function()
							pcall(vim.cmd.Neotree, "show")
						end)
					end
				end,
			})
		end,
		config = function()
			require("neo-tree").setup({
				-- 注意：不设 close_if_last_window —— 关闭最后一个文件窗口后
				-- 目录树保留，编辑器存活（:q 语义 = 关窗口）
				window = {
					width = function()
						return math.floor(vim.o.columns * 0.24) -- 24% 屏幕宽度
					end,
				},
			})
		end,
	},
	{
		"nvim-lualine/lualine.nvim",
		lazy = true,
		event = "VeryLazy",
		config = function()
			require("lualine").setup({
				options = {
					globalstatus = true,
				},
				sections = {
					lualine_a = { "mode" },
					lualine_b = { "branch", "diff" },
					lualine_c = { "filename" },
					lualine_x = { "diagnostics" },
					lualine_y = { function()
						return require("utils.session").statusline()
					end },
					lualine_z = { "location" },
				},
				extensions = { "neo-tree", "toggleterm", "fugitive" },
			})
		end,
	},
	{
		"akinsho/toggleterm.nvim",
		lazy = true,
		cmd = "ToggleTerm",
		config = function()
			require("toggleterm").setup({
				-- 水平分屏（占底部约 35% 高）；open_term 会在打开后把目录树
				-- 推到最左全高，形成「树左 | 右侧上文件、下终端」的布局
				size = function()
					return math.floor(vim.o.lines * 0.35)
				end,
				direction = "horizontal",
			})
		end,
	},

	-- LSP 进度与通知（轻量方案，不接管 cmdline/messages）
	-- override_vim_notify：让 vim.notify 的警告/ERROR 也走右下角小弹窗
	-- （neocmake 初始化进度那类提示就是它渲染的，此处统一加边框美化）
	{
		"j-hui/fidget.nvim",
		lazy = true,
		event = "VeryLazy", -- 尽早接管 vim.notify
		opts = {
			notification = {
				override_vim_notify = true,
				window = {
					border = "rounded",
					winblend = 0,
					x_padding = 1,
					y_padding = 1,
				},
			},
		},
	},

	-- 诊断 / 引用列表侧栏
	{
		"folke/trouble.nvim",
		lazy = true,
		cmd = "Trouble",
		opts = {},
		keys = {
			{ "<leader>xX", "<cmd>Trouble diagnostics toggle<cr>", desc = "Diagnostics (workspace)" },
			{ "<leader>xx", "<cmd>Trouble diagnostics toggle filter.buf=0<cr>", desc = "Diagnostics (buffer)" },
			{ "<leader>xl", "<cmd>Trouble loclist toggle<cr>", desc = "Loclist" },
			{ "<leader>xq", "<cmd>Trouble qflist toggle<cr>", desc = "Quickfix" },
		},
	},
}
