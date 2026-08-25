# 语法解析 · LSP · 补全体系

三个子系统协同工作，边界清晰：

```
nvim-treesitter (main 分支)   →  只负责 parser 安装/更新
Neovim 0.12 内建              →  高亮 / 折叠 / 注入（vim.treesitter.start）
mason.nvim                    →  LSP server 二进制安装器（仅此而已）
mason-lspconfig               →  ensure_installed：缺什么装什么
lua/config/lsp.lua            →  vim.lsp.config/enable —— 全部服务端配置
nvim-cmp + LuaSnip            →  补全与片段
```

## 语法解析

- parser 清单在 `plugins/lsp.lua` 的 `wanted` 表；启动时检测
  `stdpath("data")/site/parser/<lang>.so` 缺失则自动补装（幂等）
- 手动补充：`:TSInstall <lang>`（需网络）
- **高亮启用方式**（main 分支没有 `highlight={enable=true}`）：
  FileType autocmd 内对存在 parser 的 buffer 调用 `vim.treesitter.start()`，
  见 lsp.lua 的 `treesitter-highlight` autocmd 组；超过 1MB 的文件自动跳过
- 折叠：全局 `foldmethod=expr` + treesitter foldexpr，默认全部展开（`zR`/`zr` 操作）
- jsonc 复用 json parser；glsl 系列扩展名（vert/frag/geom/...）已注册 filetype

## LSP

### 架构

- 服务端配置集中在 **`lua/config/lsp.lua`**：
  - `vim.lsp.config("*", { capabilities })` 注入 cmp 补全能力
  - 每个需要个性化配置的 server 一段 `vim.lsp.config(name, {...})`
  - `M.servers` 列表 + `vim.lsp.enable(M.servers)` 一次性启用
    （enable 是廉价注册：按 filetype 在 buffer 打开时才真正拉起进程）

### 新增一个 LSP 的步骤

1. Mason 包名加入 `plugins/lsp.lua` 中 mason-lspconfig 的 `wanted` 列表
   （系统已装对应可执行文件的会自动跳过安装）
2. 若需个性化配置 → 在 `config/lsp.lua` 加一段 `vim.lsp.config(...)`
3. 把 server 名加进 `M.servers`

无需任何 handler/handler-magic。

### 已启用服务端

clangd(C/C++) · lua_ls · pyright · jdtls(Java) · neocmake · lemminx(XML) ·
html · cssls · rust_analyzer · marksman(Markdown) · glsl_analyzer

## 补全

| 项 | 值 |
|---|---|
| 源优先级 | nvim_lsp(100) > luasnip(90) > path(60) > buffer(20) |
| 片段 | friendly-snippets（经 `from_vscode.lazy_load()` 真正加载） |
| 键位 | Tab 确认/跳占位符、S-Tab 反向、C-j/C-k 选择、C-Space 触发、C-e 关闭 |
| 命令行 | `/`?` 搜 buffer；`:` 提供 path + 命令补全 |
| 外观 | completion/documentation 双浮窗带圆角边框 |
| 配对 | autopairs 在 confirm 时自动补右括号 |

## 排错速查

| 现象 | 处置 |
|---|---|
| 某语言无高亮 | `:checkhealth vim.treesitter` 看 parser 是否装上；没有就 `:TSInstall <lang>` |
| LSP 未附着 | `:checkhealth vim.lsp` + 确认二进制在 PATH 或 Mason bin；
  新 server 记得同时加入 wanted 与 M.servers |
| 补全菜单不出现 | `<C-Space>` 强制触发；仍无 → 该 filetype 无 LSP 附着，先查上一条 |
| Mason 反复重装已有工具 | 不会——ensure_installed 前有系统预装检测 |
