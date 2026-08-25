# 会话管理系统（utils/session.lua）

本配置的亮点模块，**自研实现、零第三方依赖**（不依赖 persistence.nvim）。
mksession 文件的读写时机、多会话名册、cd 路由、删除审阅、LRU 驱逐全部在此模块内。

## 核心概念

### 存储格式（跨平台设计）

```
~/.local/state/nvim/sessions/
  index.json        名册：{ "sessions": [ {id, dir, branch, file}, ... ] }
  <随机id>.vim      mksession 内容文件
```

- 目录关系是**索引里的数据字段**，不是文件名 —— 任何操作系统的路径怪癖都安全
  （无 `%` 编码解析、Windows 盘符大小写已折叠比较）
- 内容：mksession 产物 = **buffer 名单 + 窗口布局 + cwd**。
  ⚠️ 不包含未保存文本——未写入的内容永远只存在于当前编辑器内存中
- 同一目录可以存在多个会话条目；`cd` 路由始终取 mtime 最新的一份

### active_root 与脏判定

| 状态 | 含义 |
|---|---|
| `active_root` | 当前会话登记的根目录；nil 表示尚未处于任何会话 |
| 脏 | 本生命周期内发生过 **BufWritePost / TextChanged(I)** 任一事件，
或当前存在 modified buffer |

脏判定决定退出/切换时是否落盘：

- **纯浏览（只打开、没编辑过）→ 永不落盘 → 自动丢弃**
- 曾经编辑过 → 一律保留。即使后来全部 undo 回到"无修改"（TextChanged 追踪），
  或编辑器重启过（恢复来的旧条目即使本次没动也原样保留）

## 命令与键位

| 命令/键 | 作用 |
|---|---|
| `<leader>Ss` / `:SessionSwitch [dir]` | 切换会话：无参=选择器；带目录=直接切到该目录的会话 |
| `<leader>Sg` / `:SessionCd <dir>` | **移动当前会话根目录**（原 :cdw 语义；目标已有会话则拒绝） |
| `<leader>Sl` / `:SessionList` | 非交互通知列出全部会话 |
| `<leader>Sn` / `:SessionNew [dir]` | 新建会话（同目录+分支已存在则**报错**） |
| `<leader>Sd` / `:SessionDelete` | 删除**当前**会话（含未保存审阅流，见下） |
| `<leader>SD` / `:SessionDelete!` | 选择器删除其他会话 |
| `:SessionDelete <dir>` | 按目录名删除指定会话 |
| `:SessionMax [n]` | 查看/设置会话数量上限（持久化到 state/nvim-session.json；0=不限） |
| 状态栏右侧 | `󰆏 S<序号>:<短名>`，序号按 mtime 升序稳定编号 |

## 与 :cd 的关系（重要）

`:cd` 是**纯切换工作目录**，与会话系统完全解耦：

- 落在存在会话的目录时，仅弹 INFO 提示告知（如
  `[session] found S1 /path here — :SessionSwitch . to load`），不会自动切换
- 要加载该目录的会话：`:SessionSwitch .`（或带完整路径）
- 要把**当前**会话搬到该目录：`:SessionCd <dir>`
- `:cdw` / `:cd!` 特殊语义已废除；临时浏览后编辑的内容属于
  "无主 buffer"，退出即失（审阅流只保护活动会话内的修改）

## 切换流程（open）

```
review_unsaved_buffers("switching")   -- 有未保存内容：逐个打开该 buffer 展示，
                                      -- 询问 Save/Discard/Cancel（Cancel 中止切换）
save_current_if_dirty()               -- 旧会话按需落盘（非脏直接跳过）
teardown()                            -- 关终端窗口、清空普通 buffer（抑制补窗逻辑）
source 目标会话文件                    -- 或全新工作区
LoadPost 钩子                          -- 清 jumplist / 清幻影 / 重开目录树
active_root = 目标; evict()
```

## 删除当前会话（delete_current）

1. 有 modified buffer 时进入**审阅流**：按 lastused 从近到远，
   逐个【打开 buffer 让你看到内容】→ 询问 Save / Discard；
   随时可 Cancel 中止整个删除
2. 移除会话文件（只删当前激活的一份，分支变体互不影响）
3. 在**同一目录**落地一个「缓冲会话」：目录树保持侧栏、右侧是全新空编辑窗。
   缓冲会话从未保存 ⇒ 不产生任何文件

## LRU 上限驱逐

`:SessionMax 5` 设置上限后，任何时刻数量超出即从最老开始驱逐
（活动会话永久豁免），每驱逐一个弹警告：

```
Session2 is aborted: (/home/user/some-project)
```

上限持久化存储，重启依然生效。

## 已知边界（设计取舍）

- 未保存文本跨重启必然丢失（mksession 机制决定的物理极限）；
  切换时的逐文件审阅就是为此设的最后防线
- git 目录下 `:cd` 取最新是纯 mtime 策略，不感知当前检出分支
- `:cdw` 只改名册字段；若目标目录 git 分支不同，状态栏的分支标签会在下次落盘时刷新
