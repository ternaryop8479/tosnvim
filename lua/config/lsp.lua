-- LSP 配置：原生 vim.lsp.config / vim.lsp.enable API
-- 替代已废弃的 require("lspconfig") legacy 层（Neovim 0.11+ 标准）

local M = {}

-- 补全能力注入（cmp-nvim-lsp）
local capabilities = require("cmp_nvim_lsp").default_capabilities()

vim.lsp.config("*", {
	capabilities = capabilities,
})

-- C/C++（系统安装的 clangd）
vim.lsp.config("clangd", {
	cmd = { "clangd" },
})

-- Lua（面向 Neovim 配置开发）
vim.lsp.config("lua_ls", {
	settings = {
		Lua = {
			runtime = { version = "LuaJIT" },
			diagnostics = { globals = { "vim" } },
			workspace = {
				checkThirdParty = false,
				library = { vim.env.VIMRUNTIME },
			},
			telemetry = { enable = false },
		},
	},
})

-- GLSL（Mason 安装；显式声明以兼容无内建配置的情况）
vim.lsp.config("glsl_analyzer", {
	cmd = { "glsl_analyzer" },
	filetypes = { "glsl" },
})

M.servers = {
	"clangd", -- C/C++
	"lua_ls", -- Lua
	"pyright", -- Python
	"jdtls", -- Java
	"neocmake", -- CMake
	"lemminx", -- XML
	"html", -- HTML
	"cssls", -- CSS
	"rust_analyzer", -- Rust
	"marksman", -- Markdown
	"glsl_analyzer", -- GLSL
}

function M.setup()
	vim.diagnostic.config({
		virtual_text = {
			source = "if_many",
			prefix = "●",
			spacing = 4;
		},
		signs = true,
		underline = true,
		update_in_insert = false,
		severity_sort = true,
	})
	-- enable 是廉价的注册操作：按 filetype 在 buffer 打开时惰性附着，
	-- 未安装的服务器不会报错，只是暂不附着
	vim.lsp.enable(M.servers)
end

return M
