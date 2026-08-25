# 调试（DAP）

基于 `mfussenegger/nvim-dap` + `nvim-dap-ui` + `nvim-dap-virtual-text`。

## 适配器选择

| 适配器 | 条件 | 说明 |
|---|---|---|
| **GDB 原生 DAP** | 系统装有 `gdb >= 14` | 默认方案，零额外安装。启动时自动检测 |
| codelldb（可选） | `~/.local/share/nvim/mason/bin/codelldb` 存在 | 功能更丰富；`MasonInstall codelldb` 后重启即自动切换并优先使用 |

两者都注册了 `c` 与 `cpp` 的 launch 配置，启动时会提示输入可执行文件路径
（默认补全当前工作目录）。

## 键位

| 键 | 作用 |
|---|---|
| `F5` | 启动调试 / 继续运行 |
| `F9` | 切换断点 |
| `F10` | 单步跳过（step over） |
| `F11` | 单步进入（step into） |
| `<S-F11>` | 单步跳出（step out） |
| `<leader>du` | 开关 DAP UI |

调试会话开始时 dap-ui 自动展开（scopes/watch/repl/stack），结束时自动收起。
当前行内联变量值由 nvim-dap-virtual-text 提供。

## 典型工作流（C/C++）

```bash
# 1. 编译带调试符号的二进制
gcc -g -O0 -o demo main.c

# 2. nvim 打开源码，光标放到目标行按 F9 下断点
# 3. F5 启动 → 输入可执行文件路径（默认 cwd/）
# 4. 命中断点后：F10/F11 步进，dap-ui 查看 scopes，
#    鼠标/光标下的变量以虚拟文本内联显示
```

## 注意事项

- GDB 原生 DAP 是 gdb-14 引入的新协议实现，断点/步进/求值等核心功能完备；
  需要反汇编视图、复杂条件断点 UI 时再考虑装 codelldb
- 首次 F5 若弹出 "Path to executable:" 直接输入或补全回车即可；
  取消输入会中止本次启动
- 终端模式下按键直通子进程：调试中想跳窗口用
  `<C-h/j/k/l>`（已做终端模式映射），退出终端模式用 `<Esc><Esc>`
