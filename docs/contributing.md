# 贡献指南 / 架构说明

本文面向想要修改或扩展这套配置的人（包括未来的作者自己）。
先读架构，再读风格约定与踩坑清单——**坑清单是真实踩过的坑**，改代码前务必过一遍。

## 目录结构与加载顺序

```
init.lua                 入口：leader键 → options → neovide → mappings → config.lazy
                         → colorscheme → autocmd（严格按此顺序，leader 必须最先）
lua/
  config/lazy.lua        lazy.nvim 唯一引导点（bootstrap + setup + 性能项）
  config/lsp.lua         全部 LSP server 配置（vim.lsp.config/enable）
  options.lua            vim.opt 集中地 + filetype 补充规则
  mappings.lua           全部键位 + :q/:wq 改写命令
  autocmd.lua            全局 autocmd（yank高亮/空buffer清理/会话钩子/补窗兜底/浮窗自动关闭）
  neovide.lua            Neovide 专属设置
  utils/
    layout.lua           窗口布局接口：受管窗口捕获 + 编辑窗结构化恢复 + 浮窗自动关闭
    session.lua          会话管理器（编排 persistence.nvim，见 docs/session-system.md）
    term.lua             终端开关的布局编排（树推最左全高）
    welcome.lua          欢迎页"进入编辑模式"助手
  plugins/*.lua          插件 spec，按领域分文件：core/theme/ui/editor/others/
                         lsp/debug/utils/welcome —— lazy 按 import 自动扫描
```

**依赖方向**：`plugins/* → utils/* → (persistence 等存储层)`。禁止反向：
utils 不许 require plugins；插件 spec 内不写业务逻辑（超过 ~15 行的配置函数
应抽到 utils/ 或 lua/config/）。

## 各模块职责边界

| 模块 | 唯一职责 | 不做的事 |
|---|---|---|
| utils/layout.lua | 窗口几何：受管窗口(树/终端)状态捕获、编辑窗结构化落位、浮窗失焦关闭 | 不管 buffer 生死 |
| utils/session.lua | 会话生命周期：切换/新建/删除/LRU/脏判定 | 不碰窗口几何（只调 layout 的接口） |
| autocmd.lua | 事件接线 | 不写业务逻辑，handler 应薄 |

新增功能前先问：这属于哪一层？如果要在两处做相似的事（如两次布局调整），
先抽到对应 utils 再调用。

## 代码风格

- **缩进一律 Tab**（与编辑器全局设置一致），Lua 无分号结尾
- 注释用中文，解释「为什么」而非「是什么」；历史决策写进注释防止后人重蹈
- 用户可见文案（confirm/notify）用英文短句（终端字体兼容性）
- 插件 spec 统一 `lazy = true` + 明确触发条件；`lazy = false` 必须注释理由
- 新增用户命令必须挂 which-key 分组或 desc

## 踩坑清单（全部真实踩过）

1. **feedkeys 预置按键在 defer_fn 里不可靠**：headless 下 confirm 读不到
   typeahead。测试交互逻辑请用 `_confirm_stub` 测试缝（session.lua），
   不要用 feedkeys。
2. **ERROR 级 vim.notify 在经 vim.cmd 执行的用户命令里会上抛异常**：
   交互式使用没问题（显示红字），但 Lua 测试要用 pcall 包住。
3. **mksession 只存名单不存内容**：任何"会话恢复后内容不对"的问题都源于此。
   未写入磁盘的文本跨进程必然消失，这是物理极限；围绕它设计 UX
   （审阅流、幻影清理）而不是试图绕过。
4. **BufWinLeave 兜底补窗有竞态**：窗口关闭的布局重排不是同步完成的，
   判定必须延迟（当前 80ms）；批量清场期间必须置
   `layout.suppress_fallback = true`。
5. **neo-tree buffer 是 unlisted**，但会被 mksession 当窗口内容保存 →
   会话恢复时与自己重建的重名（E95）。所以 SavePre 必须先关树。
6. **dashboard 的画布是 unlisted 异步填充 buffer**：任何"扫描并删除空
   buffer"的逻辑都要跳过【正在窗口中显示】的 buffer。
7. **cnoreabbrev 改写命令词必须精确匹配整条 cmdline**（getcmdline()==pattern），
   否则会误伤 :qa/:Q 这类前缀兄弟命令。
8. **vim.cmd 直连执行不经过缩写展开**——缩写只对真实键入生效，
   测试缩写行为必须走 feedkeys 或直接调用目标用户命令。
9. **nvim-treesitter main 分支不支持懒加载**，且没有 get_installed API
   （0.12 移除）——parser 存在性检测用文件系统 stat。
10. **ERROR 级通知分区**：询问类交互（confirm/select）走终端内界面；
    日志/警告/结果走 fidget 弹窗。别颠倒。
11. **改完布局相关代码必跑三连测**：开终端→关文件窗→删buffer，
    观察树宽是否保持、右列结构是否维持（历史上同一处竞态修了两次）。

## 验证清单（提交布局/会话相关改动前）

```bash
# 启动零报错
timeout 90 nvim --headless "+lua vim.defer_fn(function() vim.cmd('qa!') end, 6000)"
# 打开文件不丢焦点、裸启动出欢迎页、目录参数开树 —— 三种启动方式各试一次
# 开关终端 ×2、:q 最后编辑窗、<leader>bd 有/无修改各一遍
# :checkhealth vim.lsp vim.treesitter 无 ERROR
```

## 提交规范

单提交单一主题；feat/fix/refactor 前缀；破坏性变更加 `!` 并在正文首行说明迁移方式。
