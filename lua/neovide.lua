if vim.g.neovide then
	vim.o.guifont = "Maple Mono NF CN:h10"
	vim.g.neovide_opacity = 0.56
	vim.g.neovide_normal_opacity = 0.5
	vim.g.neovide_remember_window_size = true
	vim.g.neovide_cursor_vfx_mode = "pixiedust"
	vim.g.neovide_cursor_vfx_particle_density = 0.8
	vim.g.neovide_floating_blur_amount_x = 2.0
	vim.g.neovide_floating_blur_amount_y = 2.0
	vim.g.neovide_floating_corner_radius = 1.0

	-- 背景图：路径必须用正斜杠，且仅在文件存在时生效
	-- （旧配置使用 "\\home\\..." 反斜杠路径，在 Linux 上永远无效）
	local bg_image = "/home/Ternary_Operator/Data/Theme/星尘-highquality.jpg"
	if vim.fn.filereadable(bg_image) == 1 then
		vim.g.neovide_background_image = bg_image
	end
end
