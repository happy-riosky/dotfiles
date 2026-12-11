# Tinty 主题管理：决策与外部限制

具体 scheme、路径、hook、生成模板和各应用接线均由实现持有，本文不复制：
`home/.config/tinted-theming/tinty/config.toml`、
`home/.config/tinted-theming/tinty/hooks/`、`scripts/tinty/generate`、
`scripts/shell/aliases.sh`、`home/.zshrc`、`home/.config/nvim/init.lua` 和
`home/.config/opencode/tui-plugins/tinty-theme/`。

## 为什么运行时产物不入库

主题产物由本机当前 scheme、accent 和工具运行状态生成。提交它们会把某台机器的
瞬时状态变成其他机器的默认值，也容易让过期明暗配色覆盖真实配置。因此仓库只
管理生成器、模板和静态回退；当前产物及状态保留在本机。

## 为什么 accent 状态独立于 tinty 数据目录

`tinty apply` 会清理数据目录根下的普通文件。accent 状态若放在那里，重新应用
主题就可能删除用户状态，所以它由 shell 包装函数单独保存。实际位置、合法值和
回退规则见 `scripts/shell/aliases.sh`，读取方见各 hook 或应用配置。

## 为什么不从每个交互 shell 全量恢复主题

多个 shell 并发执行全量 init/apply 时，较晚完成的旧操作可能覆盖用户刚刚选择的
全局 scheme。启动实现和首次引导守卫见 `home/.zshrc`；排障时应先排查并发的
init/apply，而不是再增加一个启动恢复入口。

## 外部应用限制

### kitty

普通 reload 或信号重载不一定重新应用 cursor、tab bar 等全部 UI 色，因此不能只
凭前景和 ANSI 色变化判断刷新完整。远端控制、socket 不可达及 stdin 回退的处理
以 tinty 配置中的 kitty hook 为准。

### tmux 内置 theme 色名

tinted-tmux 与 vendored tmux-power 只覆盖状态栏、pane 边框、mode 等常规选项；
tmux 3.8 的树模式（choose-tree 列表项、预览标签、info/帮助视图）以及 copy-mode
高亮、pane scrollbar 等自绘 UI 仍使用内置色名（`themeblack`…`thememagenta`），
默认解析为固定的 256 色近似而非终端调色板。tinty 的 tmux hook 因此把这些色名
映射到 base16 槽位；明暗两套 server option 写同值，避免依赖会被 tmux 缓存的
客户端明暗探测（见下文 gh-dash 的 OSC 11 缓存问题）。旧 tmux 没有这些选项时
为静默 no-op。

### gh-dash

PR/issue 正文的明暗由终端背景探测决定，不由 UI 主题色决定。tmux 对 OSC 11
的缓存代答会使探测结果过期，详见 [gh.md](gh.md)。

### Herdr GUI

GUI 主题选择按 layout 持久化；更新磁盘上的主题文件不会强制切换用户另选的
主题，也不会替换其他 layout 的选择。hook 只负责生成主题，不应自动启动应用、
重启 Core 或改写 GUI 设置。实现见 `hooks/herdr-app.sh`。

### 编辑器与启动器

编辑器的焦点事件、终端内工具启动时机以及哪些工具没有热重载，均由相应配置和
包装函数表达。排障时直接检查这些 owner，不在本文维护第二份刷新时序表。
