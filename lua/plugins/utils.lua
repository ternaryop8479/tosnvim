return {
	{
		"MeanderingProgrammer/render-markdown.nvim",
		lazy = true,
		ft = { "markdown" },
		dependencies = {
			"nvim-treesitter/nvim-treesitter",
			-- 图标使用已有的 nvim-web-devicons（旧配置为此拉取了整个 mini.nvim 套件，过重）
			"nvim-tree/nvim-web-devicons",
		},
		opts = {
			completions = { lsp = { enabled = true } },
		},
	},
}
