local map = vim.keymap.set
local term_utils = require("utils.term")

-- 基础模式切换
map("n", ";", ":", { desc = "CMD enter command mode" })
map("i", "jk", "<ESC>")

-- 保存
map({ "n", "i", "v" }, "<C-s>", "<cmd> w <cr>", { desc = "Save current file" })

-- 全选（仅 normal/visual；insert 会劫持原生补全，terminal 下行为错误）
map({ "n", "v" }, "<C-a>", "ggVG", { desc = "Select all", remap = true })

-- 注释：Neovim 0.10+ 内建 gc/gcc 操作符，无需插件
map("n", "<C-c>", "gcc", { desc = "Comment toggle line", remap = true })
map("i", "<C-c>", "<Esc>gcc^i", { desc = "Comment toggle line", remap = true })
map("v", "<C-c>", "gc", { desc = "Comment toggle selection", remap = true })

-- 终端开关（终端打开时目录树保持不动）
map({ "n", "i", "v", "t" }, "<A-t>", term_utils.open_term, { desc = "Toggle terminal" })

-- visual 模式缩进并保持选区
map("v", "<Tab>", ">gv", { noremap = true, silent = true })
map("v", "<S-Tab>", "<gv", { noremap = true, silent = true })

-- ===== buffer 切换与关闭 =====
-- C-i(=Tab)/C-o 作为 buffer 前后切换对：
-- （原生 C-o 的 jumplist 跳转会顺带打开历史文件，不符合直觉；
--   jumplist 移到 gb/gB —— noremap 的右侧绕过所有映射直达内建命令）
map("n", "<Tab>", "<cmd>bnext<cr>", { desc = "Next buffer" })
map("n", "<S-Tab>", "<cmd>bprevious<cr>", { desc = "Previous buffer" })
map("n", "<C-i>", "<cmd>bnext<cr>", { desc = "Next buffer" })
map("n", "<C-o>", "<cmd>bprevious<cr>", { desc = "Previous buffer" })
map("n", "<S-h>", "<cmd>bprevious<cr>", { desc = "Previous buffer" })
map("n", "<S-l>", "<cmd>bnext<cr>", { desc = "Next buffer" })
-- （jumplist 原生 C-o/C-i 已让位给 buffer 切换；经评估不再单独保留 gb/gB 入口）

-- 智能关闭 buffer：
--   未修改   → 直接关闭
--   有修改   → discard_if_modified=true 时直接丢弃；否则弹窗三选 Save / Discard / Cancel
-- 先决策、后跳转删除：Cancel 时视口不发生任何移动
---@return boolean 是否已关闭
local function close_buffer_smart(discard_if_modified)
	local cur = vim.api.nvim_get_current_buf()

	local will_force = false
	if vim.bo[cur].modified then
		if discard_if_modified then
			will_force = true
		else
			local choice = vim.fn.confirm("Buffer has unsaved changes:", "&Save\n&Discard\n&Cancel", 3)
			if choice == 3 then
				return false -- 取消：视口原地不动
			elseif choice == 1 then
				vim.cmd("write") -- 写失败时显式报错（无名 buffer 等）
				if vim.bo[cur].modified then
					return false -- 保护内容，中止关闭
				end
			else
				will_force = true
			end
		end
	end

	-- 决策完毕：先跳到相邻的普通文件 buffer（窗口尺寸不被目录树/终端吃掉），再删除
	local others = vim.tbl_filter(function(b)
		return vim.api.nvim_buf_is_valid(b)
			and vim.bo[b].buflisted
			and vim.bo[b].buftype == "" -- 只认普通文件 buffer，排除目录树/终端
			and b ~= cur
	end, vim.api.nvim_list_bufs())
	if #others > 0 then
		vim.cmd("bprevious")
	end
	vim.cmd(will_force and ("bdelete! " .. cur) or ("bdelete " .. cur))
	return true
end
map("n", "<leader>bd", function()
	close_buffer_smart(false)
end, { desc = "Close buffer (smart)" })
map("n", "<leader>qq", "<cmd>confirm qa<cr>", { desc = "Quit Neovim" })

-- ===== :q 语义重构 =====
-- 原生 :q 只关窗口、buffer 留在列表里变成隐藏——体感是"切换"而非"关闭"。
-- 通过 cnoreabbrev 把 :q/:q!/:wq/:wq! 精确改写到用户命令（:qa/:Q 等不受影响）：
--   有目录树/终端在        → 等价智能关 buffer（未保存弹三选）
--   无特殊窗口且仅一编辑窗 → 保持原生退出语义（真·退出）
local layout = require("utils.layout")

local function smart_quit(bang)
	local buf = vim.api.nvim_get_current_buf()
	if vim.bo[buf].buftype ~= "" then
		-- 特殊窗口（树/终端等）：关窗；若是最后一个窗口则落一个缓冲编辑窗
		-- （直接 close 会 E444 "Cannot close last window"）
		if #vim.api.nvim_list_wins() <= 1 then
			layout.ensure_edit_window(layout.capture_specials())
		else
			pcall(vim.cmd, "close")
		end
		return
	end
	local has_specials = layout.find_win_by_ft("neo-tree") ~= nil
		or layout.find_win_by_ft("toggleterm") ~= nil
	local edit_wins = 0
	for _, w in ipairs(vim.api.nvim_list_wins()) do
		if vim.bo[vim.api.nvim_win_get_buf(w)].buftype == "" then
			edit_wins = edit_wins + 1
		end
	end
	if not has_specials and edit_wins <= 1 then
		-- 场景外（无树无终端的裸编辑窗）：保持原生退出语义
		vim.cmd("quit" .. (bang and "!" or ""))
		return
	end

	-- 该 buffer 同时显示在多个窗口时：原生语义 = 仅关当前窗，buffer 留给其他视图
	local wins_on_buf = 0
	for _, w in ipairs(vim.api.nvim_list_wins()) do
		if vim.api.nvim_win_get_buf(w) == buf then
			wins_on_buf = wins_on_buf + 1
		end
	end
	if wins_on_buf > 1 then
		if vim.bo[buf].modified and not bang then
			local c = vim.fn.confirm("Buffer has unsaved changes:", "&Save\n&Discard\n&Cancel", 1)
			if c == 3 then
				return
			elseif c == 1 then
				vim.cmd("write")
			end
		end
		pcall(vim.cmd, "close")
		return
	end

	close_buffer_smart(bang)
end

vim.api.nvim_create_user_command("SmartQuit", function(o)
	smart_quit(o.bang)
end, { bang = true, desc = ":q that actually closes the buffer" })

vim.api.nvim_create_user_command("SmartWriteQuit", function(o)
	local ok = pcall(vim.cmd, "write") -- 写失败（如无名 buffer）则中止，错误已展示
	if ok then
		smart_quit(o.bang)
	end
end, { bang = true, desc = ":wq that actually closes the buffer" })

-- 仅当命令行内容与命令词完全一致时才改写，避免影响 :qa/:qall/:Q 等
local function abbrev_exact(from, to)
	vim.cmd(("cnoreabbrev <expr> %s getcmdtype() == ':' && getcmdline() == '%s' ? '%s' : '%s'"):format(
		from,
		from,
		to,
		from
	))
end
abbrev_exact("q", "SmartQuit")
abbrev_exact("q!", "SmartQuit!")
abbrev_exact("quit", "SmartQuit")
abbrev_exact("quit!", "SmartQuit!")
abbrev_exact("wq", "SmartWriteQuit")
abbrev_exact("wq!", "SmartWriteQuit!")

-- ===== 会话管理 =====
map("n", "<leader>ss", "<cmd>SessionSwitch<cr>", { desc = "Switch session" })
map("n", "<leader>sg", ":SessionCd ", { desc = "Move session root (input dir)" })
map("n", "<leader>sl", "<cmd>SessionList<cr>", { desc = "List sessions" })
map("n", "<leader>sn", "<cmd>SessionNew<cr>", { desc = "New session" })
map("n", "<leader>sd", "<cmd>SessionDelete<cr>", { desc = "Delete current session" })
map("n", "<leader>sD", "<cmd>SessionDelete!<cr>", { desc = "Delete other session" })

-- ===== 窗口导航 =====
local win_nav = { h = "h", j = "j", k = "k", l = "l" }
for key, dir in pairs(win_nav) do
	map("n", "<C-" .. key .. ">", "<cmd>wincmd " .. dir .. "<cr>", { desc = "Window: go " .. dir })
	-- 终端模式下按键直通子进程，先回 normal 再跳转
	map("t", "<C-" .. key .. ">", "<C-\\><C-n><C-w>" .. dir, { desc = "Terminal: window go " .. dir })
end
-- 终端模式退出到 normal（双击 Esc，避免与 TUI 程序的 Esc 冲突）
map("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Exit terminal mode" })

-- ===== 翻页 =====
-- 原生 <C-d>/<C-u> 即半页下/上；此处追加 zz 让光标行在翻页后保持屏幕居中，
-- 避免视线位置跳动
map("n", "<C-d>", "<C-d>zz", { desc = "Half page down (centered)" })
map("n", "<C-u>", "<C-u>zz", { desc = "Half page up (centered)" })

-- ===== 诊断导航 =====
map("n", "[d", function()
	vim.diagnostic.jump({ count = -1, float = true })
end, { desc = "Previous diagnostic" })
map("n", "]d", function()
	vim.diagnostic.jump({ count = 1, float = true })
end, { desc = "Next diagnostic" })

-- ===== 文件树 =====
map("n", "<leader>e", function()
	vim.cmd("Neotree toggle")
end, { desc = "Toggle file tree" })
-- 重命名：仅 normal 模式（依赖 neo-tree 聚焦时的 F2）
map("n", "<F2>", "r", { desc = "Rename file in file tree", remap = true })

-- ===== Telescope =====
-- 当前缓冲区模糊搜索 / 项目全局搜索（保留原 <C-f> / <A-f> 习惯）
map({ "n", "i", "v" }, "<C-f>", function()
	if vim.bo.filetype == "TelescopePrompt" then
		vim.cmd("q!")
	else
		vim.cmd("Telescope current_buffer_fuzzy_find")
	end
end, { desc = "Search in current buffer" })
map({ "n", "i", "v" }, "<A-f>", function()
	if vim.bo.filetype == "TelescopePrompt" then
		vim.cmd("q!")
	else
		vim.cmd("Telescope live_grep")
	end
end, { desc = "Search across project" })
map("n", "<leader>ff", "<cmd>Telescope find_files<cr>", { desc = "Find files" })
map("n", "<leader>fg", "<cmd>Telescope live_grep<cr>", { desc = "Grep project" })
map("n", "<leader>fb", "<cmd>Telescope buffers<cr>", { desc = "Find buffers" })
map("n", "<leader>fh", "<cmd>Telescope help_tags<cr>", { desc = "Help tags" })
map("n", "<leader>fr", "<cmd>Telescope resume<cr>", { desc = "Resume last picker" })

-- Git 浮窗操作（Lazy/Mason 弹窗式体验）
map("n", "<leader>gs", "<cmd>Telescope git_status<cr>", { desc = "Git status (float)" })
map("n", "<leader>gl", "<cmd>Telescope git_commits<cr>", { desc = "Git log (float)" })
map("n", "<leader>gb", "<cmd>Telescope git_branches<cr>", { desc = "Git branches (float)" })

-- ===== LSP =====
-- 格式化：恢复 <leader>f 习惯键位（与 <leader>ff 等查找键共存——
-- 停顿 timeoutlen 即格式化，快速连打 ff 则是 find_files）；<leader>lf 保留为别名
map({ "n", "v" }, "<leader>f", vim.lsp.buf.format, { desc = "Format buffer" })
map({ "n", "v" }, "<leader>lf", vim.lsp.buf.format, { desc = "LSP format buffer" })
map("n", "<leader>lr", vim.lsp.buf.references, { desc = "LSP references" })
map("n", "<leader>rn", vim.lsp.buf.rename, { desc = "LSP rename symbol" })
map("n", "gh", vim.lsp.buf.hover, { desc = "LSP hover" })                    -- 等同于 K
map("n", "ge", vim.diagnostic.open_float, { desc = "Show diagnostic float" }) -- 唤出诊断信息
map({ "n", "i", "v" }, "<A-.>", vim.lsp.buf.code_action, {
	desc = "LSP code action", -- Ctrl-. 终端兼容性差，故用 Alt-.
})
map({ "n", "i", "v" }, "<F12>", vim.lsp.buf.definition, { desc = "LSP goto definition" }) -- 等同于 gd
