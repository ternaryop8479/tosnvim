if vim.g.neovide then
	vim.o.guifont = "Maple Mono NF CN:h10" -- 未安装该字体会回退系统默认
	vim.g.neovide_opacity = 0.56
	vim.g.neovide_normal_opacity = 0.5
	vim.g.neovide_remember_window_size = true
	vim.g.neovide_cursor_vfx_mode = "pixiedust"
	vim.g.neovide_cursor_vfx_particle_density = 0.8
	vim.g.neovide_floating_blur_amount_x = 2.0
	vim.g.neovide_floating_blur_amount_y = 2.0
	vim.g.neovide_floating_corner_radius = 1.0
end
