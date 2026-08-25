# 快捷键速查表

Leader = `空格`，LocalLeader = `\`。
带 ⚠️ 的条目覆盖了原生行为，覆盖内容在说明中注明。

## 基础

| 键位 | 模式 | 作用 |
|---|---|---|
| `;` | normal | 进入命令行（替代 `:`） |
| `jk` | insert | 返回 normal |
| `<C-s>` | n/i/v | 保存 |
| `<C-a>` | n/v | 全选 |
| `<C-c>` | n/i/v | 注释切换（Neovim 内建 `gcc`/`gc`，无插件） |

## buffer / 窗口 / 终端

| 键位 | 模式 | 作用 |
|---|---|---|
| `Tab` / `S-Tab` ≡ `<C-i>`/`<C-o>` | normal | 下一个 / 上一个 buffer。⚠️ 覆盖 jumplist 前跳 `<C-i>`（与 Tab 同键） |
| `S-h` / `S-l` | normal | 同上的别名 |
| `<leader>bd` | normal | 智能 关闭当前 buffer：未修改直接关；有修改弹 Save/Discard/Cancel；先跳相邻 buffer 保证窗口尺寸稳定 |
| `<leader>qq` | normal | 退出 Neovim（`:confirm qa`） |
| `<C-h/j/k/l>` | normal | 窗口间跳转 |
| `<C-h/j/k/l>` | terminal | 同上（自动先退出终端模式） |
| `<Esc><Esc>` | terminal | 退出终端模式回 normal |
| `<A-t>` | 全模式 | 开关底部终端：打开后树保持左侧全高，右侧为「文件(上)+终端(下)」，焦点自动进终端 insert |

> `:q` / `:wq` 已被改写为「真正关闭 buffer」的语义，见
> [session-system.md](session-system.md#q-系列命令)。

## 文件树 / 搜索

| 键位 | 模式 | 作用 |
|---|---|---|
| `<leader>e` | normal | 开关 neo-tree |
| `F2` | normal(neo-tree聚焦) | 重命名 |
| `<C-f>` | n/i/v | 当前 buffer 模糊搜索 |
| `<A-f>` | n/i/v | 项目全局 grep |
| `<leader>ff` / `fg` / `fb` / `fh` / `fr` | normal | find_files / live_grep / buffers / help_tags / resume |

## Git（浮窗）

| 键位 | 作用 |
|---|---|
| `<leader>gs` | git status（可编辑 diff 浮窗） |
| `<leader>gl` | git log（提交列表） |
| `<leader>gb` | 分支列表 |
| `]h` / `[h` | 下一个 / 上一个 hunk（gitsigns） |
| `<leader>hs` / `hr` / `hp` / `hb` | stage hunk / reset hunk / 预览 / 行 blame |

## LSP / 诊断

| 键位 | 模式 | 作用 |
|---|---|---|
| `gh` | normal | hover（等同 K） |
| `ge` | normal | 诊断浮窗 |
| `[d` / `]d` | normal | 上/下一个诊断 |
| `<A-.>` | n/i/v | code action |
| `F12` | n/i/v | 跳转定义（等同 gd） |
| `<leader>f` ⚠️ / `<leader>lf` | n/v | 格式化（LSP）。⚠️ 与 find 组共存：停顿=格式化，快速连打 `ff` =找文件 |
| `<leader>rn` / `<leader>lr` | normal | 重命名符号 / 引用列表 |
| `<leader>xX` / `xx` / `xl` / `xq` | normal | trouble：工作区诊断 / buffer诊断 / loclist / quickfix |

## 会话管理

详见 [session-system.md](session-system.md)。`:cd` 为纯切换目录；
落在有会话的目录时会收到提示，`:SessionSwitch .` / `:SessionCd <dir>` 处理。

| 键位 | 作用 |
|---|---|
| `<leader>Ss` / `:SessionSwitch` | 选择并切换会话 |
| `<leader>Sg` / `:SessionGoto [dir]` | 加载当前/指定目录的会话 |
| `<leader>Sn` / `:SessionNew [dir]` | 新建会话 |
| `<leader>Sd` / `:SessionDelete` | 删除当前会话（含未保存审阅流） |
| `<leader>SD` / `:SessionDelete!` | 删除其他会话（选择器） |
| `:SessionMax [n]` | 查看/设置数量上限 |

## 跳转（flash.nvim）

| 键位 | 模式 | 作用 |
|---|---|---|
| `s` | n/x/o | flash 多键跳转 |
| `r` | operator-pending | remote（operator 作用到跳转目标） |
| `R` | o/x | treesitter 结构搜索 |

## 翻页 / 杂项

| 键位 | 模式 | 作用 |
|---|---|---|
| `<C-d>` / `<C-u>` | normal | 半页下/上（翻页后光标行自动居中） |
| `<leader>?` | normal | which-key：列出本 buffer 全部键位 |

## 补全窗口内

| 键位 | 作用 |
|---|---|
| `<Tab>` | 有菜单→确认；在片段占位符中→跳下一占位符 |
| `<S-Tab>` | 反向跳占位符 |
| `<C-j>` / `<C-k>` | 选下一项 / 上一项 |
| `<C-b>` / `<C-f>` | 文档上/下翻页 |
| `<C-Space>` | 手动触发补全 |
| `<C-e>` | 关闭补全 |

命令行 `/`、`?`、`:` 亦有独立补全（buffer / path+命令）。
