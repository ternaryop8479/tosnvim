-- 编辑增强类插件

return {
	-- Surround 操作（cs/ds/ys；tpope/vim-surround 已停更多年，换维护中的 Lua 版，键位兼容）
	{
		"kylechui/nvim-surround",
		lazy = true,
		event = "VeryLazy",
		opts = {},
	},

	-- 自动配对（含 cmp confirm 时的配对补全）
	{
		"windwp/nvim-autopairs",
		lazy = true,
		event = "InsertEnter",
		dependencies = { "hrsh7th/nvim-cmp" },
		config = function()
			require("nvim-autopairs").setup({})
			local cmp = require("cmp")
			local cmp_autopairs = require("nvim-autopairs.completion.cmp")
			cmp.event:on("confirm_done", cmp_autopairs.on_confirm_done())
		end,
	},

	-- 缩进参考线
	{
		"lukas-reineke/indent-blankline.nvim",
		lazy = true,
		event = "BufReadPost",
		config = function()
			require("ibl").setup()
		end,
	},

	-- TODO/FIXME 高亮
	{
		"folke/todo-comments.nvim",
		lazy = true,
		event = "VeryLazy",
		dependencies = { "nvim-lua/plenary.nvim" },
	},
}
