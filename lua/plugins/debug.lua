-- 调试支持（DAP）
-- nvim-dap 本身没有 setup() 函数；适配器与 UI 在此统一配置。
--
-- 调试适配器选择：
-- - 主力：系统 GDB 原生 DAP（GDB >= 14 支持 `gdb -i dap`），零额外安装
-- - 可选：若日后经 Mason 安装了 codelldb（:MasonInstall codelldb），
--   会自动注册并优先于 GDB 使用（功能更丰富：反汇编/条件断点 UI 等）

return {
	{
		"mfussenegger/nvim-dap",
		lazy = true,
		keys = {
			{ "<F5>", function()
				require("dap").continue()
			end, desc = "DAP start/continue" },
			{ "<F9>", function()
				require("dap").toggle_breakpoint()
			end, desc = "Toggle breakpoint" },
			{ "<F10>", function()
				require("dap").step_over()
			end, desc = "DAP step over" },
			{ "<F11>", function()
				require("dap").step_into()
			end, desc = "DAP step into" },
			{ "<S-F11>", function()
				require("dap").step_out()
			end, desc = "DAP step out" },
			{ "<leader>dq", function()
				local dap = require("dap")
				pcall(function() dap.terminate() end)
				pcall(function() require("dapui").close() end)
				vim.notify("[dap] terminated", vim.log.levels.INFO)
			end, desc = "DAP quit (terminate + close UI)" },
			{ "<leader>du", function()
				require("dapui").toggle()
			end, desc = "Toggle DAP UI" },
		},
		dependencies = {
			"rcarriga/nvim-dap-ui",
			"theHamsta/nvim-dap-virtual-text",
		},
		config = function()
			local dap = require("dap")

			local function pick_program()
				-- 规范化到不含尾部分隔符的绝对目录，跨平台安全拼接
				local cwd = vim.fn.fnamemodify(vim.fn.getcwd(), ":p:h")
				return vim.fn.input("Path to executable: ", cwd .. "/", "file")
			end

			-- 可选：codelldb 已安装时优先使用
			local codelldb = vim.fn.stdpath("data") .. "/mason/bin/codelldb"
			if vim.uv.fs_stat(codelldb) then
				dap.adapters.codelldb = {
					type = "server",
					port = "${port}",
					executable = {
						command = codelldb,
						args = { "--port", "${port}" },
					},
				}
				local codelldb_launch = {
					name = "Launch executable (codelldb)",
					type = "codelldb",
					request = "launch",
					program = pick_program,
					cwd = "${workspaceFolder}",
					stopOnEntry = false,
				}
				dap.configurations.c = { codelldb_launch }
				dap.configurations.cpp = { codelldb_launch }
			else
				-- 主力：GDB 原生 DAP 适配器（GDB >= 14）
				dap.adapters.gdb = {
					type = "executable",
					command = "gdb",
					args = { "-i", "dap", "--quiet" },
				}
				local gdb_launch = {
					name = "Launch executable (GDB)",
					type = "gdb",
					request = "launch",
					program = pick_program,
					cwd = "${workspaceFolder}",
					args = {},
				}
				dap.configurations.c = { gdb_launch }
				dap.configurations.cpp = { gdb_launch }
			end

			-- 调试会话开始/结束时自动开合 dap-ui
			local dapui = require("dapui")
			dap.listeners.after.event_initialized["dapui"] = function()
				dapui.open()
			end
			dap.listeners.before.event_terminated["dapui"] = function()
				dapui.close()
			end
			dap.listeners.before.event_exited["dapui"] = function()
				dapui.close()
			end
		end,
	},
	{
		"rcarriga/nvim-dap-ui",
		lazy = true,
		dependencies = {
			"mfussenegger/nvim-dap",
			"nvim-neotest/nvim-nio", -- dap-ui 必需依赖
		},
		config = function()
			require("dapui").setup({
				-- 全部面板放【右列】垂直堆叠：不与左侧目录树争抢宽度，
				-- 调试结束后左列布局零扰动（文件窗口宽度不受影响）
				layouts = {
					{
						elements = { "scopes", "stack", "watches", "breakpoints", "repl" },
						size = 45,
						position = "right",
					},
				},
			})
		end,
	},
	{
		"theHamsta/nvim-dap-virtual-text",
		lazy = true,
		dependencies = { "mfussenegger/nvim-dap" },
		opts = {},
	},
}
