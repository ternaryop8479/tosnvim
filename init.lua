-- 入口文件：保持精简，各职责拆分到独立模块
-- 注意：leader 键必须先于任何插件加载设置

vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

-- 基础选项
require("options")

-- Neovide 专用设置
require("neovide")

-- 按键映射（仅不依赖插件的基础映射）
require("mappings")

-- 插件管理（唯一引导点，见 config/lazy.lua）
require("config.lazy")

-- 配色（tokyonight 由 theme.lua 声明，此时已可用）
vim.cmd.colorscheme("tokyonight-storm")

-- 全局 autocmd
require("autocmd")
