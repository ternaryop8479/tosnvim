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
	{
		"jghauser/mkdir.nvim",
		-- 保存时自动创建不存在的父目录。
		-- 用 VeryLazy 而非 BufNewFile 触发：编辑深层新路径时 :edit 本身就会
		-- 失败（父目录不存在），BufNewFile 根本来不及加载插件
		lazy = true,
		event = "VeryLazy",
	},
}
