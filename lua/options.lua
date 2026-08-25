local opt = vim.opt

-- 行号与界面
opt.number = true
opt.numberwidth = 5
opt.signcolumn = "yes" -- 固定宽度，避免诊断图标出现时布局抖动（原为 auto）
opt.cursorline = true
opt.termguicolors = true
opt.winborder = "rounded" -- 全局浮窗圆角（LSP hover、诊断浮窗等）

-- 剪贴板：Linux 需要剪贴板工具（xclip/wl-copy）才启用系统剪贴板集成，
-- 否则 yank/paste 会报错；Windows/macOS 原生支持直接启用
if jit.os ~= "Linux" or vim.fn.executable("xclip") == 1 or vim.fn.executable("wl-copy") == 1 then
	opt.clipboard = "unnamedplus"
end

-- 滚动、换行与分屏方向
opt.scrolloff = 4
opt.wrap = false
opt.splitbelow = true -- 水平分割在下方打开
opt.splitright = true -- 垂直分割在右侧打开

-- 缩进：全局使用 Tab（tabstop = shiftwidth = 4）
opt.tabstop = 4
opt.shiftwidth = 4
opt.softtabstop = 4
opt.expandtab = false
opt.smarttab = true
opt.autoindent = true
opt.smartindent = true

-- 搜索
opt.ignorecase = true -- 默认忽略大小写
opt.smartcase = true -- 但模式含大写字母时精确匹配
opt.hlsearch = true
opt.incsearch = true

-- 性能与响应
opt.updatetime = 200 -- 更快的诊断刷新（默认 4000ms）
opt.timeoutlen = 400 -- 组合键等待时长（影响 which-key 弹出延迟）

-- 补全菜单
opt.completeopt = { "menu", "menuone", "noselect" }
opt.pumheight = 12

-- 确认与撤销
opt.confirm = true -- 关闭未保存 buffer 时询问而非报错
opt.undofile = true -- 持久化撤销历史
opt.undodir = vim.fn.stdpath("state") .. "/undo"
vim.fn.mkdir(vim.o.undodir, "p")

-- 会话内容：不保存终端；不保存「blank」（未命名空 buffer）——
-- 否则 :new 产生的临时草稿窗会在重启后变成幽灵标签页
opt.sessionoptions = { "buffers", "curdir", "folds", "tabpages", "winsize" }

-- 折叠：基于 treesitter 表达式，默认全部展开
opt.foldmethod = "expr"
opt.foldexpr = "v:lua.vim.treesitter.foldexpr()"
opt.foldlevelstart = 99

-- 文件类型检测补充
-- （checkhealth 曾报这些扩展名无法识别，导致 LSP 与高亮失效）
vim.filetype.add({
	extension = {
		glsl = "glsl",
		vert = "glsl",
		tesc = "glsl",
		tese = "glsl",
		frag = "glsl",
		geom = "glsl",
		comp = "glsl",
	},
})
