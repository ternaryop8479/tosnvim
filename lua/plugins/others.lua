return {
	{
		"folke/which-key.nvim",
		event = "VeryLazy",
		opts = {
			preset = "modern",
			spec = {
				{ "<leader>b", group = "+buffer" },
				{ "<leader>e", desc = "Toggle file tree" },
				{ "<leader>f", group = "+find" },
				{ "<leader>g", group = "+git" },
				{ "<leader>l", group = "+lsp" },
				{ "<leader>S", group = "+session" },
				{ "<leader>x", group = "+diagnostics" },
				{ "<leader>qq", desc = "Quit Neovim" },
			},
		},
		keys = {
			{
				"<leader>?",
				function()
					require("which-key").show({ global = false })
				end,
				desc = "Buffer Local Keymaps (which-key)",
			},
		},
	},

	-- Git 行级标记与 hunk 操作
	{
		"lewis6991/gitsigns.nvim",
		lazy = true,
		event = "VeryLazy",
		opts = {
			on_attach = function(bufnr)
				local gs = package.loaded.gitsigns
				local map = function(mode, l, r, desc)
					vim.keymap.set(mode, l, r, { buffer = bufnr, desc = "Git: " .. desc })
				end
				map("n", "]h", gs.next_hunk, "next hunk")
				map("n", "[h", gs.prev_hunk, "prev hunk")
				map({ "n", "v" }, "<leader>hs", gs.stage_hunk, "stage hunk")
				map({ "n", "v" }, "<leader>hr", gs.reset_hunk, "reset hunk")
				map("n", "<leader>hp", gs.preview_hunk, "preview hunk")
				map("n", "<leader>hb", function()
					gs.blame_line({ full = true })
				end, "blame line")
			end,
		},
	},

	-- Git 客户端
	{
		"tpope/vim-fugitive",
		lazy = true,
		cmd = { "Git", "Gstatus" },
	},

	-- 模糊查找器（cmd 触发加载；fzf-native 提供高性能排序器）
	{
		"nvim-telescope/telescope.nvim",
		lazy = true,
		cmd = "Telescope",
		dependencies = {
			"nvim-lua/plenary.nvim",
			{
				"nvim-telescope/telescope-fzf-native.nvim",
				build = "make",
			},
		},
		config = function()
			require("telescope").setup({})
			require("telescope").load_extension("fzf")
		end,
	},

	-- 多键快速跳转（s 跳转；visual 模式的 S 留给 surround）
	{
		"folke/flash.nvim",
		lazy = true,
		event = "VeryLazy",
		opts = {},
		keys = {
			{ "s", mode = { "n", "x", "o" }, function()
				require("flash").jump()
			end, desc = "Flash jump" },
			{ "r", mode = "o", function()
				require("flash").remote()
			end, desc = "Flash remote" },
			{ "R", mode = { "o", "x" }, function()
				require("flash").treesitter_search()
			end, desc = "Flash treesitter search" },
		},
	},

	-- 会话存储层：切换/新建/删除/LRU 等编排逻辑见 utils/session.lua，
	-- 键位在 mappings.lua 的 <leader>S 组
	{
		"folke/persistence.nvim",
		lazy = true,
		event = "BufReadPre",
		opts = {},
	},
}
