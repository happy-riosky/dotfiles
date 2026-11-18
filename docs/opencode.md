# OpenCode v2、OCV 与 ECC 配置

## 当前架构

本机运行两个 v2 客户端，但只有官方 server 持有数据：

| 命令 | 安装渠道 / 入口 | 已验证版本 | 用途 |
|---|---|---|---|
| `opencode`（alias `oc`） | `anomalyco/tap/opencode-v2` | `2.3.2` | 官方客户端和后台服务 |
| `ocv` | alias 到 `ocv-client` | `2.1.4-ocv.4.15` | 连接官方服务的 Vim 客户端 |
| `command ocv` | `npm i -g @leohenon/ocv@ocv-v2` | 同上 | 原始程序，用于升级和维护 |

`ocv-client` 是 `home/.local/bin/ocv-client` 提供的启动器：启动或复用官方
service，读取其密码到 `OPENCODE_PASSWORD`，并将 `OPENCODE_CONFIG_DIR`
指向同一个官方配置目录，再执行 `ocv --server <url> ...`。密码只通过进程
环境传递，不写入仓库。

因此会话、凭据、provider、权限、agents、后台任务和 server 插件都以官方
OpenCode 为唯一数据源。**不直接共享 SQLite 文件，也不运行第二个 OCV
server。** OCV 只保留 Vim 和本地 TUI 设置。

OCV 的 npm `latest` 仍可能指向 v1，升级必须使用 `ocv-v2`。两个 Homebrew
formula `opencode` 与 `opencode-v2` 都安装同名二进制，不能同时链接。

## 配置目录

| 路径 | 用途 | 管理方 |
|---|---|---|
| `~/.config/opencode/opencode.json` | provider、模型、权限和 agent 默认值 | dotfiles |
| `~/.config/opencode/cli.json` | 两端共享的主题、keybinds、TUI 插件及 OCV Vim 扩展 | dotfiles |
| `~/.config/opencode/AGENTS.md` | 全局指令 | dotfiles |
| `~/.config/opencode/agents/`、`commands/`、`skills/` | personal-harness 与 Claude skills | 本机 |
| `~/.config/opencode/plugins/` | 官方 server 插件，包括通知和本机 Otty | dotfiles + 本机 |
| `~/.config/opencode/tui-plugins/tinty-theme/` | 共享 v2 TUI tinty 插件 | dotfiles |
| `~/.config/opencode/themes/` | 受管回退主题和运行时生成主题 | dotfiles + 本机 |
| `~/.opencode/` | ECC agents、commands、skills、配置和安装状态 | ECC |

两个配置目录都是本机目录，仓库以 leaf link 管理其中文件。两端只保留这一份 `cli.json`。官方 v2 忽略不认识的 OCV 字段，OCV 则读取
`vim`、`vim_modal_input`、`vim_system_clipboard_register` 和 `vim.normal`。
原 `~/.config/ocv/` 已移入私有升级备份，不再是活动配置目录，也未用目录
symlink 替代。

当前共享 `cli.json` 设置 `tabs.mode: "off"`，关闭两端的顶部会话标签栏；
`/sessions` 和 `oi` 不受影响。

## 数据与服务

活动数据仅使用：

- `~/.local/share/opencode/`、`~/.local/state/opencode/`、
  `~/.cache/opencode/`。
- 数据库 `~/.local/share/opencode/opencode.db`。
- 官方 background service 及其统一认证。

OCV 自己的 `~/.local/{share,state}/ocv/`、`~/.cache/ocv/` 和
`opencode-ocv.db` 仅作为迁移回滚数据保留，不参与日常使用。旧
`~/.config/ocv/`（包括 service 配置）也已归档。重构后已停用 OCV service：

```bash
ocv service stop
ocv service set disabled true
```

`ocv-client` 的维护旁路使 `ocv --version`、`ocv upgrade`、`ocv service` 等
命令直接操作原始 OCV，而不会启动官方数据服务。其他命令默认连接官方服务。

版本不同时 OCV 会明确输出 warning，例如官方 server 2.3.2 与 OCV client
2.1.4。这是有意保留的兼容性提示，不应通过屏蔽 stderr 隐藏。

## v2 配置变化

- CLI 设置从 `tui.json` 迁到 `cli.json`，官方 schema 为
  `https://opencode.ai/v2/cli.json`。
- 主题配置是 `theme: { name, mode }`；keybind 使用点号名称，例如
  `input.newline`、`session.pin.toggle`。
- 本仓库保留 `tui.json` 仅用于 v1 回滚，v2 不读取它。
- `opencode.json` 中 v1 风格 `provider`、`agent` 和字符串模型字段仍会被
  v2 规范化，因此 ECC 原始文件可继续由 `ocor` 安全修改。
- `opencode debug config` 显示配置来源及规范化结果；`debug agents` 替代
  v1 的 `debug agent build`。

实测官方 v2 仍读取 `~/.opencode/opencode.json` 和其中的 agents、commands、
skills。ECC 配置后加载，数组字段可能整体替换而非拼接；因此本仓库 server
插件优先使用目录发现，不依赖跨配置文件的 `plugins` 数组合并。

## 插件

### 官方 server：通知、Otty 与模型发现

`plugins/notify/index.js` 使用 `@opencode/plugin` 的 `Plugin.define`、
`ctx.event.subscribe` 和 v2 `event.data`，处理回合结束、权限询问和 question
工具。受管 `plugins/notify.js -> notify/index.js` 是官方自动发现入口：v2 的
目录安全校验会拒绝“真实目录中逃逸到仓库的 leaf symlink”，文件入口则不受
该目录 containment 限制。

本机 Otty shim 同样使用 v2 事件订阅。它们含应用安装路径，只保留在
`~/.config/opencode/plugins/`，不进入公开仓库。

ECC 的 `opencode-models-discovery` 固定为 `2.2.0`，由官方 2.3.2 server
执行。先前为 OCV 2.1.4 server 添加的静态 Kimi provider 补丁已删除；统一
server 后不再需要，凭据也不再向 OCV 单独导入。

### 本地 TUI：tinty

两端通过同一个 `cli.json` 声明共享插件：

```json
"plugins": ["./tui-plugins/tinty-theme"]
```

插件每 3 秒读取 tinty scheme/accent，更新 `OPENCODE_CONFIG_DIR` 指向的
`themes/tinty-current.json`；未设置该变量时才按客户端产品名选择默认目录。v2 监听主题文件并热加载，不再使用 v1 的
`theme.install/set`。无 tinty 时复制 `catppuccin-frappe-yellow` 作为运行时
回退，不覆写受管文件。详见 `docs/theming.md`。

### 暂不兼容的 v1 插件

- `opencode-claude-code-bridge@0.2.1` 只有 v1 API，已从自动加载配置移除。
  Claude 原生 skills 目录仍由 v2 发现，但 bridge 的插件捆绑 skill symlink
  和斜杠 shim 不再刷新；有兼容版本后再恢复。
- ECC 的 `ecc-hooks.ts` 仍是 v1 API。本机将入口改名为
  `~/.opencode/plugins/ecc-hooks.v1-disabled`，避免启动时报插件失败；
  agents/commands/skills 不受影响。ECC 更新或 repair 可能恢复它。

## ECC 模型覆写

ECC 原始 `~/.opencode/opencode.json` 固定 provider/model 字符串，且晚于共享
全局配置加载。`ocor` 只原位修改其中的 `model`、`small_model` 和
`agent.*.model`，官方 v2 server 启动时再规范化。

```bash
cd ~/dotfiles
bash manual/opencode-overrides/apply.sh link
ocor show
ocor set zhipuai-coding-plan/glm-5.3
ocor set-small zhipuai-coding-plan/glm-5.3
ocor set-agent planner zhipuai-coding-plan/glm-5.3
ocor models
```

规则保存在 `manual/opencode-overrides/overrides.json`：

- `set` 设置顶层模型和 ECC agents 的通配默认模型。
- `set-small` 单独设置 `small_model`。
- `set-agent` 设置单个 agent，优先于通配规则。

`ecc repair`、`ecc auto-update` 或重装 ECC 后需重新合并模型发现插件版本、
按需重新禁用 v1 hook，再运行 `ocor`。`ecc doctor` 对模型文件报告 drift
属预期。

## 会话选择与验证

`oi` 始终从官方 `api session.list` 分页查询同一数据源：

```bash
oi                 # 用 OCV Vim 客户端打开
oi ocv             # 同上
oi opencode        # 用官方 TUI 打开
```

tmux `prefix+O` 同样优先 `ocv-client`，真实 OCV 或 wrapper 缺失时回退官方
`opencode`。所有入口共享相同 session ID 和历史。

常用检查：

```bash
opencode --version
ocv --version
opencode service status
opencode debug paths
opencode debug config
opencode debug agents
opencode plugin list
opencode auth list
ocv-client models
```

`ocv-client debug paths` 的 config 应指向官方配置目录；会话数据源以官方
`opencode debug paths` 和 server URL 为准。不要再对原始 OCV 运行 service
查询来确认日常状态，因为这可能重建已归档的 OCV service 配置。

修改官方 server 配置后执行 `opencode reload`，必要时
`opencode service restart`。修改 OCV 的 `cli.json` 后完全重启 OCV 客户端。
实际请求和 TUI 启动都应验证，不能只看 `--version`。

升级前的私有备份位于 `~/.local/state/dotfiles-backups/opencode-v2-*`，
包含配置、状态和一致性 SQLite 备份；不得提交到仓库。

## 回滚

保留 OCV 数据库期间，可撤销 `ocv-client` 入口改动，从私有备份恢复旧
`~/.config/ocv/`（含 service 配置），再运行：

```bash
ocv service set disabled false
ocv service start
```

恢复前先在当前官方 server 导出需要保留的新会话；不要在两个 server 间直接
复制正在使用的数据库。

## 核对依据

- [OpenCode v2 CLI 插件](https://opencode.ai/docs/cli/plugins/)
- [OpenCode v2 插件迁移](https://opencode.ai/docs/build/plugins/migrate-v1/)
- [OpenCode Vim](https://github.com/leohenon/opencode-vim)
- [opencode-models-discovery](https://github.com/yuhp/opencode-models-discovery)
