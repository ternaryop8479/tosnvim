-- 补全 / LSP / Treesitter
-- 架构说明：
-- - 补全：nvim-cmp + LuaSnip（含 friendly-snippets 真正加载）
-- - LSP：原生 vim.lsp.config/enable（服务端配置见 lua/config/lsp.lua），
--         mason 仅负责安装，mason-lspconfig 仅负责 ensure_installed
-- - 语法解析：nvim-treesitter main 分支重写版（parser 安装器），
--             高亮由 Neovim 0.12 内建 vim.treesitter.start() 提供

return {
	-- ===== 片段引擎 =====
	{
		"L3MON4D3/LuaSnip",
		build = "make install_jsregexp",
		lazy = true,
		event = "InsertEnter",
		dependencies = { "rafamadriz/friendly-snippets" },
		config = function()
			local ls = require("luasnip")
			ls.setup({
				history = true,
				delete_check_events = "TextChanged",
			})
			-- 旧配置从未调用此行，friendly-snippets 实际从未生效
			require("luasnip.loaders.from_vscode").lazy_load()
		end,
	},

	-- ===== 自动补全 =====
	{
		"hrsh7th/nvim-cmp",
		lazy = true,
		event = "InsertEnter",
		dependencies = {
			"L3MON4D3/LuaSnip",
			"hrsh7th/cmp-nvim-lsp",
			"hrsh7th/cmp-buffer",
			"hrsh7th/cmp-path",
			"hrsh7th/cmp-cmdline",
		},
		config = function()
			local cmp = require("cmp")
			local ls = require("luasnip")

			local kind_icons = {
				Text = "󰉿", Method = "󰆧", Function = "󰊕", Constructor = "",
				Field = "󰜢", Variable = "󰀫", Class = "󰠗", Interface = "",
				Module = "", Property = "󰜢", Unit = "󰑭", Value = "󰎠",
				Enum = "", Keyword = "󰌋", Snippet = "", Color = "󰏘",
				File = "󰈙", Reference = "󰈇", Folder = "󰉋", EnumMember = "",
				Constant = "󰏿", Struct = "󰙅", Event = "", Operator = "󰆕",
				TypeParameter = "",
			}
			local source_menu = {
				nvim_lsp = "[LSP]", luasnip = "[Snip]", buffer = "[Buf]",
				path = "[Path]", cmdline = "[Cmd]",
			}

			cmp.setup({
				-- 源优先级：LSP > 片段 > 路径 > buffer 词
				sources = cmp.config.sources({
					{ name = "nvim_lsp", priority = 100 },
					{ name = "luasnip", priority = 90 },
				}, {
					{ name = "path", priority = 60 },
					{ name = "buffer", priority = 20 },
				}),
				window = {
					completion = cmp.config.window.bordered(),
					documentation = cmp.config.window.bordered(),
				},
				formatting = {
					format = function(entry, item)
						item.kind = (kind_icons[item.kind] or "") .. " " .. item.kind
						item.menu = source_menu[entry.source.name]
						return item
					end,
				},
				mapping = cmp.mapping.preset.insert({
					["<C-j>"] = cmp.mapping.select_next_item({ behavior = cmp.SelectBehavior.Insert }),
					["<C-k>"] = cmp.mapping.select_prev_item({ behavior = cmp.SelectBehavior.Insert }),
					-- Tab：确认补全 / 跳转片段占位符；S-Tab 反向跳转
					["<Tab>"] = cmp.mapping(function(fallback)
						if cmp.visible() then
							cmp.confirm({ select = true })
						elseif ls.expand_or_locally_jumpable() then
							ls.expand_or_jump()
						else
							fallback()
						end
					end, { "i", "s" }),
					["<S-Tab>"] = cmp.mapping(function(fallback)
						if cmp.visible() then
							cmp.select_prev_item()
						elseif ls.locally_jumpable(-1) then
							ls.jump(-1)
						else
							fallback()
						end
					end, { "i", "s" }),
					["<C-b>"] = cmp.mapping.scroll_docs(-4),
					["<C-f>"] = cmp.mapping.scroll_docs(4),
					["<C-Space>"] = cmp.mapping.complete(),
					["<C-e>"] = cmp.mapping.abort(),
				}),
				snippet = {
					expand = function(args)
						ls.lsp_expand(args.body)
					end,
				},
			})

			-- 命令行补全：cmp-cmdline 必须单独配置才生效
			cmp.setup.cmdline({ "/", "?" }, {
				mapping = cmp.mapping.preset.cmdline(),
				sources = { { name = "buffer" } },
			})
			cmp.setup.cmdline(":", {
				mapping = cmp.mapping.preset.cmdline(),
				sources = cmp.config.sources({
					{ name = "path" },
				}, {
					{ name = "cmdline" },
				}),
			})
		end,
	},

	-- ===== LSP 安装（mason v2：仅作为工具安装器）=====
	{
		"mason-org/mason.nvim",
		lazy = true,
		event = "BufReadPre",
		opts = { ui = { border = "rounded" } },
	},
	{
		"mason-org/mason-lspconfig.nvim",
		lazy = true,
		event = "BufReadPre",
		dependencies = {
			"mason-org/mason.nvim",
			"neovim/nvim-lspconfig",
		},
		config = function()
			-- 智能安装：先检测系统/已有环境是否提供可执行文件，缺失的才交给 mason
			local function server_exec(name)
				local ok, cfg = pcall(function()
					return vim.lsp.config[name]
				end)
				if not ok or type(cfg) ~= "table" then
					return nil
				end
				-- cmd 可能是字符串表，也可能是动态函数（如 jdtls）——后者无法静态检测
				if type(cfg.cmd) == "table" and type(cfg.cmd[1]) == "string" then
					return cfg.cmd[1]
				end
				return nil
			end

			local wanted = {
				"lua_ls", -- Lua
				"pyright", -- Python
				"jdtls", -- Java
				"neocmake", -- CMake
				"lemminx", -- XML（旧注释误写为 Makefile）
				"html", -- HTML
				"cssls", -- CSS
				"rust_analyzer", -- Rust
				"marksman", -- Markdown
			}

			local missing = {}
			for _, server in ipairs(wanted) do
				local exe = server_exec(server)
				if exe == nil or vim.fn.executable(exe) == 0 then
					missing[#missing + 1] = server
				end
			end

			require("mason-lspconfig").setup({
				ensure_installed = missing,
				-- 服务端启用统一由 lua/config/lsp.lua 的 vim.lsp.enable 管理
				-- （automatic_enable 无法识别系统级安装的 clangd）
				automatic_enable = false,
			})
		end,
	},

	-- ===== LSP 配置入口 =====
	{
		"neovim/nvim-lspconfig",
		lazy = true,
		event = "BufReadPre",
		dependencies = {
			"hrsh7th/cmp-nvim-lsp", -- capabilities 注入需要其模块先行可用
		},
		config = function()
			require("config.lsp").setup()
		end,
	},

	-- ===== Treesitter parser 管理（main 分支重写版，不支持懒加载）=====
	-- 高亮由 0.12 内建提供；旧 master 分支已归档，80 行 query 兼容补丁随之移除。
	{
		"nvim-treesitter/nvim-treesitter",
		branch = "main",
		lazy = false,
		build = ":TSUpdate",
		config = function()
			local nts = require("nvim-treesitter")

			-- jsonc 无独立 parser，复用 json
			vim.treesitter.language.register("json", { "jsonc" })

			-- 期望的 parser 清单；缺失时自动补装（install 幂等且异步）
			local wanted = {
				"bash", "c", "cpp", "cmake", "css", "diff", "html", "java",
				"javascript", "json", "lua", "luadoc", "markdown",
				"markdown_inline", "python", "query", "rust", "tsx", "typescript",
				"vim", "vimdoc", "xml", "yaml",
			}
			local optional = { "latex", "glsl" } -- 注册表中不可用时静默跳过

			local parser_dir = vim.fn.stdpath("data") .. "/site/parser"
			local function have_parser(lang)
				return vim.uv.fs_stat(parser_dir .. "/" .. lang .. ".so") ~= nil
			end

			local missing = {}
			for _, lang in ipairs(wanted) do
				if not have_parser(lang) then
					missing[#missing + 1] = lang
				end
			end
			if #missing > 0 then
				nts.install(missing)
			end
			for _, lang in ipairs(optional) do
				if not have_parser(lang) then
					pcall(nts.install, { lang })
				end
			end

			-- 高亮启动：有对应 parser 的 filetype 自动启用（跳过超大文件）
			local group = vim.api.nvim_create_augroup("treesitter-highlight", { clear = true })
			vim.api.nvim_create_autocmd("FileType", {
				group = group,
				pattern = "*",
				callback = function(args)
					local name = vim.api.nvim_buf_get_name(args.buf)
					if name ~= "" and vim.fn.getfsize(name) > 1024 * 1024 then
						return
					end
					pcall(vim.treesitter.start, args.buf)
				end,
			})
		end,
	},
}
