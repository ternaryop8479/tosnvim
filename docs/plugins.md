# 插件清单

加载策略列含义：
**启动**=随配置加载 · **VeryLazy/事件**=UI就绪后或特定事件 · **cmd/keys/ft**=按需触发

## 核心 / 管理

| 插件 | 作用 | 加载 |
|---|---|---|
| folke/lazy.nvim | 插件管理器 | 启动 |
| nvim-treesitter (`main`) | parser 安装器（高亮由 0.12 内建） | 启动（不支持懒加载） |

## 界面

| 插件 | 作用 | 加载 |
|---|---|---|
| folke/tokyonight.nvim | 配色（storm 变体） | 启动 |
| akinsho/bufferline.nvim | 顶部 buffer 标签栏，配色交给主题 | BufAdd |
| nvim-neo-tree/neo-tree.nvim | 文件树（含 diagnostics 源）；裸启动由欢迎页接管首屏 | 启动 |
| nvim-lualine/lualine.nvim | 状态栏（含会话指示组件） | VeryLazy |
|akinsho/toggleterm.nvim | 底部终端 | cmd ToggleTerm |
| j-hui/fidget.nvim | LSP 进度 + **全部 vim.notify 通知**（右下角圆角弹窗） | VeryLazy |
| folke/trouble.nvim | 诊断/引用侧栏 | cmd Trouble |
| nvimdev/dashboard-nvim | 裸 `nvim` 的欢迎页（头图/按钮/页脚均可自定义，见文件头注释） | VimEnter |

## 编辑

| 插件 | 作用 | 加载 |
|---|---|---|
| kylechui/nvim-surround | cs/ds/ys 环绕操作 | VeryLazy |
| windwp/nvim-autopairs | 自动配对 + cmp 确认联动 | InsertEnter |
| lukas-reineke/indent-blankline.nvim | 缩进参考线 | BufReadPost |
| folke/todo-comments.nvim | TODO/FIXME 高亮 | VeryLazy |
| folke/flash.nvim | `s` 多键跳转 | VeryLazy |

## 补全 / LSP / 语法

见 [treesitter-and-lsp.md](treesitter-and-lsp.md)。

| 插件 | 作用 |
|---|---|
| hrsh7th/nvim-cmp (+cmp-nvim-lsp/buffer/path/cmdline) | 补全引擎与四类源 |
| L3MON4D3/LuaSnip + rafamadriz/friendly-snippets | 片段引擎与片段库 |
| neovim/nvim-lspconfig | server 配置集合（供 vim.lsp.config 读取） |
| mason-org/mason.nvim + mason-lspconfig.nvim | 工具安装器（智能跳过系统预装） |
| hrsh7th/cmp-nvim-lsp | LSP capabilities 注入 |

## 会话

| 插件 | 作用 | 加载 |
|---|---|---|
| folke/persistence.nvim | mksession 存储层（编排逻辑全部在自研 utils/session.lua） | BufReadPre |
| folke/persistence 已被 utils/session.lua 全权编排 | 切换/新建/删除/LRU 见 [session-system.md](session-system.md) | — |

## Git

| 插件 | 作用 | 加载 |
|---|---|---|
| lewis6991/gitsigns.nvim | 行级 hunk 标记与操作 | VeryLazy |
| tpope/vim-fugitive | 完整 Git 客户端（`:Git` 等） | cmd Git/Gstatus |

## 查找 / 其他

| 插件 | 作用 | 加载 |
|---|---|---|
| folke/which-key.nvim | 键位提示面板 + leader 分组 | VeryLazy |
| nvim-telescope/telescope.nvim + fzf-native | 模糊查找（fzf 原生排序器） | cmd Telescope |
| MeanderingProgrammer/render-markdown.nvim | markdown 所见即所得渲染 | ft markdown |
| mfussenegger/nvim-dap 系列 | 调试三件套（详见 [debugging.md](debugging.md)） | keys F5/F9/F10/F11/S-F11/leader-du |

## 已移除的历史插件（原因备忘）

lspkind（死代码）· clangd_extensions（未使用）· hex.nvim · jghauser/mkdir.nvim
（功能被工作流取代）· mini.nvim 套件（仅为图标，过重）· williamboman/* 旧仓库地址
（迁至 mason-org）· tpope/vim-surround（停更，换 kylechui 维护版）
