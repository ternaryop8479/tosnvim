local M = {}

--- 从欢迎页进入编辑模式：新建空白缓冲区并展开目录树（不抢焦点）
function M.enter_edit()
	vim.cmd("enew")
	pcall(vim.cmd.Neotree, "show")
end

return M
