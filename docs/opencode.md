# OpenCode、OCV 与 ECC：决策与维护风险

## 为什么只使用官方 server

会话、凭据、provider、权限和后台任务必须只有一个数据 owner。OCV 作为客户端
连接官方 OpenCode server，而不是运行第二个 server 或共享 SQLite 文件；这样避免
两套认证、插件生命周期和数据库写入相互漂移。

连接、密码传递和维护旁路由 `home/.local/bin/ocv-client` 实现。OCV 的 Vim 与本地
TUI 设置仍属于客户端，不意味着它需要独立的数据服务。

## 配置与维护入口

- 官方配置由 `home/.config/opencode/` 中的文件持有；客户端配置只使用 V2 的
  `cli.json`，V1 的 `tui.json` 已移除，不再保留迁移源。
- `cli.json` 由 OpenCode 以 temp + rename 原子重写，软链会被顶回实体文件；
  黄金副本放在 [`manual/opencode-cli/`](../manual/opencode-cli/README.md)，
  改动后手工同步。文件丢失时用副本恢复，不依赖自动迁移。
- tinty 跟随机制由 `tui-plugins/tinty-theme/` 持有，设计边界见
  [theming.md](theming.md)。
- ECC 模型覆写规则与操作步骤由
  [`manual/opencode-overrides/README.md`](../manual/opencode-overrides/README.md) 持有。
- 本机私有插件和升级备份不进入公开仓库。

独立的 `session-timeline` 插件在终端侧边栏追加当前会话的 **Timeline**，不依赖
`sidebar-header`。它按本地日期分组，
以 `HH:mm:ss` 显示用户消息和助手文字回复的创建时刻，不单列工具调用。
每条消息第一行显示时刻和角色，Agent 运行时额外显示持续更新的相对时间（如 `1h3m ago`）。
运行中，**Timeline** 标题旁显示从最近一次用户输入算起的本轮用时；空闲时显示整个会话的总用时。
第二行显示内容；超出侧边栏宽度时省略中间部分。
时间线占用侧边栏剩余高度，默认定位到最新消息，滚动可查看更早的条目。若侧边栏未显示，用 `Ctrl+X` → `b` 切换，
或在 `cli.json` 设 `session.sidebar` 为 `auto`，让终端够宽时自动显示。
在 `Ctrl+P` 的 **Timeline settings** 可开关侧栏时间线（默认开启），不影响详览弹窗。

输入 `/timeline-full` 或在命令面板选择 **Show full session timeline** 可打开详览弹窗。
标题下显示会话开启时间和总时长；运行时也显示本轮用时。
正文保留换行并自动折行；在顶部继续向上滚动可加载更早的消息。`t` 切换时差（默认关闭，
记住上次选择，不影响侧边栏），`Esc` 关闭。OpenCode 原生 `/timeline` 不变。

输入 `/shell-times` 或在命令面板选择 **Show shell timings**，可打开当前会话的
Shell 耗时弹窗。每条记录显示本地启动时间（`HH:mm:ss`）；
可用方向键、`j`/`k`、`Page Up`/`Page Down`、`Home`/`End` 滚动，按 `Esc` 关闭。
完整命令保留原有换行，长行自动折行。运行中的耗时每秒更新；结束后固定，并显示退出码、
超时或终止状态。最近 50 条已结束记录保留在当前 TUI 客户端内存中，不补录历史，也不改动原生 Shell 标签页。

## 不要隐藏兼容性警告

客户端与 server 的版本差异警告是实际兼容性信号。排障和脚本封装不应通过屏蔽
stderr 来消除它；实际启动和请求验证也不能只用版本命令代替。

## 维护与回滚风险

日常状态检查应走官方 server。对已停用的原始 OCV 随意执行 service 查询或启动
命令，可能重新创建已归档的 service 配置；需要维护原始客户端时使用
`ocv-client` 提供的维护旁路。

回滚前先导出当前 server 中需要保留的会话。不要直接复制正在使用的数据库，也不要
为了回滚同时运行两个持有同一数据的 server。私有备份保留在本机状态目录，不提交。

## 上游参考

- [OpenCode CLI 插件](https://opencode.ai/docs/cli/plugins/)
- [OpenCode 插件迁移](https://opencode.ai/docs/build/plugins/migrate-v1/)
- [OpenCode Vim](https://github.com/leohenon/opencode-vim)
