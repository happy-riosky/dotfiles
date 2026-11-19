# gh-dash 运行时陷阱

本仓库的启动器、面板和自定义命令分别由 `home/.local/bin/gd`、
`home/.tmux/scripts/palette.sh` 与 `home/.config/gh-dash/config.yml` 持有。
安装、认证和通用命令以 [gh 官方文档](https://cli.github.com/manual/) 与
[gh-dash 文档](https://gh-dash.dev/) 为准。

## 自定义命令中的 pager 闪退

TUI 执行自定义命令时，子进程 stdout 可能是管道而非终端。less 检测不到终端后会
退化为直接输出，表现为内容一闪而过；环境中 `LESS` 含有 `F` 时，不足一屏还会
立即退出。

需要交互 pager 时同时处理两点：把 stdout 明确接到 `/dev/tty`，并为该命令清空
或重设 `LESS`。实际命令见受管 `config.yml`。诊断时先检查 fd 是否为 TTY，不要只
凭 shell 脚本在普通终端中可运行就推断 TUI 内也相同。

## tmux 中的 OSC 11 明暗探测

PR/issue 正文的渲染器可能通过 OSC 11 查询终端背景。tmux 会用缓存的 client
背景代答，终端实际背景已经改变后，查询结果仍可能是旧值，导致深色终端中出现
暗色正文。

`gd` 的 pane 级 SET/复位用于修正这条链路；该手法只能用于 tmux 内，直接向真实
终端发送 SET 会修改窗口背景。其他依赖 OSC 11 的 TUI 出现同类问题时，应先区分
UI 主题色与正文渲染器的背景探测。

## 复现原则

macOS `script(1)` 创建的 pty 可能没有终端尺寸；`stty -a` 显示零行零列时，
`less` 的单屏判断等结果不能与真实终端直接比较。复现时应显式对齐 `COLUMNS`、
`LINES`，并分别记录 stdout 是否为 TTY、环境变量和实际退出时机。

上游实现参考：

- [gh-dash 自定义键位](https://gh-dash.dev/configuration/keybindings/custom)
- [Bubble Tea](https://github.com/charmbracelet/bubbletea)
