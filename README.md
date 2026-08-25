# tosnvim

一套面向 **C/C++ 多语言开发者** 的 Neovim / Neovide 配置，运行于 **Neovim 0.12+**。
以「原生 API 优先、严格懒加载、启动 < 100ms」为原则构建，内置一个自研的
**多会话管理器**（`utils/session.lua`）作为核心亮点。

> ## 🤖 AI 声明
> 本配置由 **AI（代码助手）编写**，但在长期迭代过程中**全部功能均经过人工逐项测试与日常实际使用**。
> 如果你在部署或使用中遇到问题，欢迎到仓库提 Issue —— 作者看到会处理。

---

## 特性一览

| 领域 | 说明 |
|---|---|
| 启动性能 | UI 就绪 ~60ms；全部插件严格懒加载（唯一例外：treesitter parser 管理器） |
| 语法解析 | nvim-treesitter `main` 分支 + Neovim 0.12 内建高亮/折叠，26 个 parser 自动补装 |
| LSP | 原生 `vim.lsp.config/enable`（0.11+ 标准）；Mason 仅作安装器，**系统已装的自动跳过** |
| 补全 | nvim-cmp + LuaSnip；源优先级 LSP > 片段 > 路径 > buffer；命令行补全齐备 |
| 会话系统 | 多会话切换 / 智能cd 路由 / 删除审阅流 / LRU 上限驱逐 / 状态栏指示（见 [docs/session-system.md](docs/session-system.md)） |
| 调试 | GDB ≥14 原生 DAP，零额外安装；codelldb 可选自动启用（见 [docs/debugging.md](docs/debugging.md)） |
| 界面 | tokyonight + bufferline/lualine/neo-tree/toggleterm/fidget/trouble/dashboard 欢迎页 |

## 部署

> ⚠️ 会覆盖同名配置文件，请先备份。

```bash
# 1. 备份并移除旧配置
mv ~/.config/nvim ~/.config/nvim.bak.$(date +%s)

# 2. 克隆本仓库到配置目录
git clone git@github.com:ternaryop8479/tosnvim.git ~/.config/nvim

# 3. 启动 nvim（或 Neovide）
#    - lazy.nvim 自动 bootstrap 并安装全部插件
#    - treesitter parsers 自动编译安装
#    - Mason 按需补齐缺失的 LSP server（系统已有的不会重复装）
```

可选优化：网络不佳时可在启动安装前导出代理
（`export ALL_PROXY=socks5://127.0.0.1:40000`），仅影响首次插件/pull 下载。

## 文档索引

| 文档 | 内容 |
|---|---|
| [docs/keybindings.md](docs/keybindings.md) | 全部快捷键速查表 |
| [docs/session-system.md](docs/session-system.md) | 自研多会话管理器：概念、命令、cd 路由、脏判定语义 |
| [docs/debugging.md](docs/debugging.md) | DAP 调试：GDB/codelldb、键位、工作流示例 |
| [docs/treesitter-and-lsp.md](docs/treesitter-and-lsp.md) | 语法解析 + LSP + 补全体系：架构、扩方法、常见问题 |
| [docs/plugins.md](docs/plugins.md) | 插件清单与加载策略 |
| [docs/contributing.md](docs/contributing.md) | 架构讲解、模块边界、代码风格、已知坑清单 |

## 环境

- 已验证：Arch Linux · Neovim **0.12.4** · Neovide
- 最低要求：Neovim **0.12**（treesitter main 分支硬性要求）
- 外部依赖：`git`、`gcc`（parser 编译）、`tree-sitter-cli >= 0.26`、`curl`、`tar`；
  调试需 `gdb >= 14`

### 平台支持矩阵

| 平台 | 状态 | 说明 |
|---|---|---|
| Linux (X11/Wayland) | ✅ 完全支持 | 开发与测试环境；剪贴板需 xclip 或 wl-copy |
| macOS | ✅ 理论可用 | 剪贴板原生；部分 `<A-*>` 键位可能被 Option 键输入法干扰，按需调整 mappings.lua |
| Windows 原生 | ⚠️ 实验性 | 会话/LSP/补全已做路径兼容；调试建议装 codelldb（GDB DAP 在 Windows 不可用）；Mason 部分包无 Windows 构建 |
| WSL | 未验证 | 理论等同 Linux，图形侧依赖 Neovide 的 WSL 支持 |


## License

暂未附带开源协议（待定）。在协议明确前，仓库内容仅供个人参考使用。
