# Tinty 主题管理（tinted-theming）

[tinty](https://github.com/tinted-theming/tinty) 统一管理 base16/base24 配色，
一条命令同时切换 kitty、Herdr GUI、zsh（含 fzf）、tmux、nvim/vim、git-delta 的主题；
opencode/ocv 由 v2 TUI 插件跟随，lazygit/yazi/glow/gh-dash 经
`scripts/tinty/generate` 与启动器跟随。

## 布局：受管 vs 运行时

| 路径 | 性质 |
|---|---|
| `home/.config/tinted-theming/tinty/config.toml` | 受管 leaf link（本仓库） |
| `home/.config/tinted-theming/tinty/hooks/{delta,tmux,otty}.sh` | 受管（tinty hooks：按 apply 的 scheme 渲染 delta 样式 hex / tmux-power 状态栏配色 / otty 用户主题） |
| `home/.config/tinted-theming/tinty/hooks/herdr-app.sh` | 受管（最后一个 tinty 全局 hook：原子渲染 Herdr GUI 原生主题） |
| `~/.config/tinted-theming/tinty/accent-slot` | accent 锚点槽位（机器本地，`theme accent` 写入；tinty 不读写此目录，故不受 apply 清理影响），**不入库** |
| `home/.tmux/scripts/tmux-power.tmux`、`home/.tmux/scripts/uptime.sh` | 受管（vendored wfxr/tmux-power @ d69c4d7，MIT，许可见 `docs/third-party/tmux-power-MIT.md` / uptime 段纯文本发射器） |
| `home/.config/lazygit/{config,frappe,latte-theme}.yml` | 受管（lazygit 基础+overlay） |
| `home/.config/gh-dash/config.yml`、`home/.local/bin/gd` | 受管（gh-dash 主题中立基础配置 / tinty 感知启动器） |
| `home/.config/opencode/tui-plugins/tinty-theme/{tui,theme}.js`、`home/.config/opencode/themes/catppuccin-frappe-yellow.json` | 受管（v2 实时跟随插件 / 无 tinty 回退源） |
| `home/.vim/autoload/lightline/colorscheme/tinty.vim` | 受管（vim lightline 动态配色：tinty 调色板 / frappe 兜底双态） |
| `~/.config/opencode/themes/tinty-current.json` | tinty-theme 插件生成的固定名 v2 主题，两端共享并热加载，**不入库** |
| `scripts/tinty/{generate,yazi-flavor.template,yazi-tmtheme.template,glow.template,lazygit.template,gh-dash.template}` | 受管（运行时主题产物生成器与模板：yazi flavor / glow 样式 / lazygit overlay / gh-dash overlay） |
| `~/.config/yazi/flavors/tinty-{dark,light}.yazi/`、`~/.config/tinted-theming/tinty-glow.json`、`~/.config/lazygit/tinty.yml`、`~/.config/gh-dash/tinty{,-context}.yml` | 生成器输出，**不入库** |
| `platforms/darwin/home/.config/git/config` | 受管（delta pager + 主题 include，仅 macOS） |
| `home/.config/kitty/kitty.conf` 末尾 `include current-theme.conf` | 受管配置引用运行时文件 |
| `~/.config/kitty/current-theme.conf` | tinty hook 生成，**不入库** |
| `~/.config/herdr-app/themes/tinty.json` | `hooks/herdr-app.sh` 生成的固定名 Herdr GUI 主题，GUI 文件监听热更新，**不入库** |
| `~/.local/share/tinted-theming/tinty/delta-scheme-colors.gitconfig` | `hooks/delta.sh` 渲染的 delta 样式（受管 git config include），**不入库** |
| `~/.local/share/tinted-theming/tinty/tmux-power-colors.conf` | `hooks/tmux.sh` 渲染的 tmux-power 色槽（`.tmux.conf` 启动 source），**不入库** |
| `~/.config/otty/themes/tinty-<scheme>.ottytheme` | `hooks/otty.sh` 渲染的 Otty 用户主题（每 scheme 一个，旧 scheme 自动清理），**不入库** |
| `~/.local/share/tinted-theming/tinty/` | tinty 运行时（模板仓库、`current_scheme`、生成的主题文件），**不入库** |

## 安装与日常

```bash
./scripts/packages full    # 或 brew install tinted-theming/tinted/tinty
./install full             # 链接 config.toml 与 darwin git config
tinty sync                 # 首次同步：克隆 schemes 与各 [[items]] 模板仓库
tinty apply base16-catppuccin-frappe
```

| 命令 | 作用 |
|---|---|
| `tinty apply <scheme>` / `tinty cycle` | 切换 / 在 ring 中轮换（默认 frappe(深) ↔ latte(浅)）；kitty/tmux/Herdr GUI 热更新，nvim/vim 聚焦时跟随 |
| `tinty list` / `tinty info <scheme>` / `tinty gallery` | 列出 400+ scheme / 查配色明细 / 浏览器预览可直接 Apply |
| `theme` | fzf 挑选并应用（`aliases.sh` 提供，需 tinty+fzf） |
| `theme accent [槽位]` | 查看 / 切换 accent 锚点槽位（见下节，需 tinty） |
| `theme current` | 查看当前 scheme 与 accent 槽位（需 tinty） |
| `tinty sync` / `tinty update` | `config.toml` 变更后同步 / 更新 schemes 与模板 |

特殊主题速查（纯黑背景 / 纯灰度 / 纯白背景 / 复古仿真）见
[tinty-themes.md](tinty-themes.md)。

日常切换**不需要改仓库**：当前 scheme 记在运行时 `current_scheme`，`tinty
init`（每个交互式 zsh 启动）恢复。定居某个主题后，再更新 `config.toml` 的
`default-scheme` / `[[rings]]` 并提交。

## accent 槽位（锚点/强调色）

「锚点/强调」色（tmux 状态栏块、vim lightline accent、lazygit 活动边框、
opencode accent、yazi 选中标记）的单一真源是
`~/.config/tinted-theming/tinty/accent-slot`（一行槽位号，08..0F），
**缺失/非法回退 `0A`（黄），与历史逐字节一致**；机器本地，不入库。刻意
不放 tinty 数据目录——`tinty apply` 会清空数据目录根下的普通文件
（2026-10-24 实测）。

- **切换**：`theme accent blue`（别名 `red=08 orange=09 yellow=0A
  green=0B cyan=0C blue=0D magenta=0E brown=0F`，或直接两位十六进制
  `0E` / `base0e`，大小写不敏感）；`theme accent` 无参查看当前；
  `theme current` 查看当前 scheme 与 accent。
- **机制**：写槽位 → `tinty apply "$(tinty current)"`（tinty 对同 scheme
  重复 apply 无短路、必重跑全部 hooks 并注入调色板 env）→ 刷新
  `scripts/tinty/generate` 产物。
- **跟随面**：tmux 状态栏即时（hook 热加载）；opencode/ocv ≤3s（插件轮询，
  固定 `tinty-current.json` 内容变化后由 v2 热加载；`secondary` 键除外，
  见 opencode 节）；
  vim lightline 聚焦时（FocusGained 重读）；
  lazygit/glow/gh-dash 下次经 `lg`/`gl`/`gd` 启动刷新；yazi 下次 `y` 启动
  或按 `R` 原地重启。
- **刻意不跟**（catppuccin 语义黄，scheme 原生）：nvim/vim base16 语法
  高亮、glow 内联码/类名、gh-dash warning、yazi 文件图标/perm_read/
  title_warn、终端 16 色调色板（zsh/fzf/kitty/bat/otty 走 scheme 的
  ANSI 色，与锚点无关）、Herdr GUI `colors.accent`（恒 base0A，见下文）、
  opencode `secondary` 键（build 徽标等标识面，见 opencode 节）。
- **无 tinty 兜底保持黄**：`.tmux.conf` `#e5c890`、lightline 常量、
  lazygit `frappe.yml`、opencode `catppuccin-frappe-yellow` 均不读
  accent-slot。

## 各应用如何接线

- **kitty**：item 把主题复制到 `~/.config/kitty/current-theme.conf`
  （`kitty.conf` 末尾 include）。刷色必须 `kitten @ set-colors --all
  --configured`——reload/SIGUSR1 只热应用 fg/bg/ANSI 调色板，**不重应用
  cursor/tab bar 等 UI 色**（0.48 实测）；为此 kitty.conf 开
  `allow_remote_control socket-only` + `listen_on unix:kitty`（这两项
  reload 不生效，改动后需冷启动）。socket 路径两路解析：`KITTY_LISTEN_ON`
  env（kitty 直接子进程才有，tmux pane 里被剥离）+ 扫描
  `${TMPDIR}kitty-*`（config 相对 listen_on 按临时目录解析并追加 PID），
  多实例 kitty 全部套用。kitten 调用必须 `</dev/null`：stdin 为 TTY
  （hook 继承 pane 终端）且 socket 不可达时，kitten 走 DCS `@kitty-cmd`
  终端回退并等待终端回应——tmux 不应答此握手，硬等 **10s i/o timeout**
  （kitty 0.49.2 实测：`tinty apply` 卡在 `Child::wait/__wait4`，且 tinty
  串行执行 item hooks，后续 hook 全被堵住）；关闭 stdin 后毫秒级快速
  失败。全部 socket 失败时 hook 回退 SIGUSR1 半量重载，回 kitty 直接跑
  一次 `theme` 即全量追平。macOS 标题栏不在 set-colors 词汇表内，靠
  include 之后的 `macos_titlebar_color background` 跟随背景（顺序颠倒
  会被主题文件的显式 hex 覆盖）。
- **otty**：无上游 tinty 模板，且 Otty 保存配置为原子写（temp+rename
  不跟随软链），受管软链会被顶回（2026-09-16 退管），故不经 link 管理——`hooks/otty.sh` 把
  当前 scheme 渲染为 `~/.config/otty/themes/tinty-<scheme>.ottytheme`
  （16 色 base16 标准映射，与 kitty 同源；base00 加权亮度判
  `[meta] mode`；旧 scheme 文件自动清理）。`config reload` **不重读
  同名主题文件的内容、也不对已存在窗口重应用主题**——hook 经 otty-cli
  把 `theme`/`theme-dark` set 到当前 slug，键值变化使 reload 后
  **新建窗口/标签即时拿到新配色**；旧窗口需关闭重开，app 重启必然正确
  （持久层不依赖 IPC：无 CLI / 未运行时只写文件与下次 set 补做）。
  已穷尽 1.5.4 全部外部途径（`config set --reload`、`theme import
  --activate`、`--transient` 未实现、auto-theme toggle、分布式通知）
  均不重应用旧窗口；引擎本身支持（系统外观切换实时刷色），官方文档
  已承诺 `otty theme set` 命令（1.5.4 未含）——发布后 hook 改用之并
  重新验证。**旧窗口过渡工作流（实测）**：`tinty apply` 后在 Otty 内
  ⌘⇧P（或 View → Themes / Settings → Appearance）选中 `tinty <scheme>`
  用户主题——app 内选择器走引擎活体路径，全窗口实时变色（带 fade）；
  若对已激活同名主题选择无动作，先选其他主题再选回。内联
  `palette-*`/`foreground`/`background` 快照色优先于
  主题文件，首次接入需 `config unset` 清除（Otty 颜色 UI 日后也会写回
  内联覆盖，需重清）。`~/.config/otty` 缺失（server/termux）整段跳过。
- **zsh**：`.zshrc` 的 `dotfiles_tinty` 包装函数在 apply/init 后 source
  数据目录新生成的 `*.sh`（tinted-shell 16 色 + fzf 配色；hook 只影响
  子进程）；nvim `:terminal` 里以 `$NVIM` 判定、经不可写 TTY 静默 source
  （防 `Ptmux` 包装被渲染成乱码；非交互子命令屏蔽 stdin 防 hook 写屏；
  `tests/shell.sh` 的 `test_tinty_nvim_guard` 守护）。**启动只 source 磁盘
  产物、不跑 `tinty init`**——每个 shell 各自 init 会与 `cycle/apply` 竞态，
  迟到的 init 把旧 scheme 覆写回全局（曾实测连环闪变）；`*.sh` 全缺失才
  init 一次引导。副作用：zsh 补全不可用，需要时 `command tinty`。
- **tmux**：状态栏布局与配色由 vendored `~/.tmux/scripts/tmux-power.tmux`
  接管（wfxr/tmux-power @ d69c4d7，MIT；不走 TPM，`.tmux.conf` 在 TPM
  之前 `run` 加载、必须排在 tmux-battery 之前——后者对 status-right 做
  电池令牌插值）。`.tmux.conf` 先无条件设 frappe 常量打底（消灭内建绿色
  状态栏的启动一闪，覆盖 server/Termux/首次 apply 前），tinty hook 渲染的
  `tmux-power-colors.conf` 存在则 source 覆盖；apply 时 hook 对运行中
  server 热加载：source 更新 `@tmux_power_*` → 重跑 tmux-power 重建
  状态栏 → 重跑 battery.tmux 重插值。同一 hook 顺带把
  `BASE16_THEME`/`FZF_DEFAULT_OPTS` 清源后经 `set-environment -g` 刷入
  server 全局环境——display-popup/run-shell 等非交互派生进程不加载
  `.zshrc`、只能继承 server env（`prefix+T` 主题弹窗的 fzf 配色即依赖
  此；apply 发生在 tmux 外时跳过）。tinted-tmux item 保留但仅剩全量
  base16 刷新职责（pane/message/mode 等通用面，与 tmux-power 同源无
  冲突）；item 刻意排在 kitty 之前：tinty 串行执行 item hooks，kitty
  hook 的失败路径（socket 缺失时的 DCS 超时/快速失败）不应拖住 statusline。
- **tmux-power 色槽与布局**：hook `hooks/tmux.sh`（delta.sh 同款 env
  契约）渲染 `<data>/tmux-power-colors.conf`（`@tmux_power_theme` +
  `g0..g4` + `_tinty_scheme` 标记），apply/init 时热加载，`.tmux.conf`
  启动 source。槽位 = 中性海拔 + accent 锚点（与 vim lightline tinty 配色
  同构；槽位由 `<config>/tinted-theming/tinty/accent-slot` 配置、默认
  base0A 黄，见「accent 槽位」节）：theme = 纯 accent 色（左=会话块 /
  右=时刻块，镜像锚点），g0..g3 = base00/01/02/03（状态栏底色 → 内侧渐变段），g4 = base05
  （状态栏前景）。窗口 tab 并入同一海拔语言（vendored [PATCH]）：inactive
  用 w/x 段的 g1、active 用 y 段的 g2（字色同这些段的 theme 色，
  current/last/activity 粗体经 `@tmux_power_window_*_style ''` 显式清空）；
  标志只留 bell `!` / zoomed `Z` 条件标志（`#F` 的当前窗口 `*` 去掉，
  active 已由背景海拔区分）。
  注意：锚点块字色由插件硬编码为 g0（base00），浅色
  scheme（latte）下是近白字黄底、对比 ~2.3:1——刻意接受原生设计；若
  不可接受，vendor 文件已自管，可自行加 `@tmux_power_accent_fg` 补丁
  （luma 规则参考 git-delta hook）。布局段：左 = `#S`（锚点）+
  `#{battery_percentage}#{battery_icon_status}`（tmux-battery 令牌，
  加载时插值）；右 = `#(~/.tmux/scripts/uptime.sh)` → `%F` →
  `%H:%M`（锚点）。宽度门控已
  移除（tmux 格式层比较不可靠，经验见 `docs/archive/`）：窄屏由
  status-right-length 从左截断，时刻锚点恒
  保留。uptime.sh 是纯文本发射器（/proc/uptime 或 sysctl kern.boottime，
  测试钩子 `TMUX_UPTIME_PROC/BOOTTIME`），颜色由段包装器渲染。prefix
  按下 = 最左会话块反色为前景块（bg=g4 亮灰 + fg=g0 深字 + bold；由
  vendored 文件 [PATCH] 段
  实现，块与段后箭头同拍翻转——箭头 fg 同步翻 g4，否则 prefix 时在变色
  块旁留下 prev_bg 错色楔子）。注意：tmux 的 `#{?...}` 分支以逗号分隔
  且不跟踪 `#[...]` 嵌套，分支内样式码必须拆成无逗号独立码（
  `#[fg=x]#[bg=y]#[bold]`）——带逗号会在渲染时从首个逗号截断、泄漏
  字面文本（3.5a 实测，回归测试见 tests/tmux.sh）。电池图标经
  `@batt_icon_status_*`
  选项定制。箭头字形走选项：`@tmux_power_{right,left}_arrow_icon` 设为
  斜切 U+E0B8/E0BA（上游默认 U+E0B0/E0B2），时刻块
  粗体由 `@tmux_power_right_z_style bold` 显式设（上游默认空）——偏好
  一律选项化，vendored 正文不掺偏好。需
  Nerd Font（nvim 等已强制，见 docs/neovim.md）。
- **vendored tmux-power 维护**：正文除文件头与 [PATCH] 标记段（
  `build_left_status` 的 prefix 反色、`configure_ui_styles` 的窗口 tab
  海拔、3.8 主题默认值接管（popup/menu 类及 fill-character——后者管
  单 pane 浮起后的窗口底，接管为 g3 深三档）、prompt/message `fill=`
  +`prompt-cursor-*` 还原（accent 条 g0 字；3.8 需显式 `fill=` 才清
  底，3.3a 门控跳过）外与上游 d69c4d7
  逐字一致——规则：**偏好一律走 .tmux.conf 的
  `@tmux_power_*` 选项，正文只允许 [PATCH] 标记段**；更新 =
  clone/fetch 上游 → diff → 同步正文与文件头 commit 标注，并**重打
  [PATCH] 段**（语义见文件头注释与本节 prefix 条目）。不锁 plugin-lists
  （本仓库对 TPM 插件「不锁 commit」哲学不适用于 vendor 文件——它是
  状态栏引擎，锁死行为才是特性）。
- **lazygit**：基础 `config.yml` 主题中立（delta 明暗完全跟随 tinty）。
  `lg`（aliases.sh）启动前刷新 `~/.config/lazygit/tinty.yml`（generate 按
  当前 scheme 渲染，`_tinty_scheme` 标记须与 `current_scheme` 一致，防
  切换后陈旧深浅错配）；不符按 `tinty current variant` 回退
  `frappe.yml`(dark)/`latte-theme.yml`(light)，无 tinty 时统一
  `frappe.yml`（对齐 `:LazyGit` 兜底）；不经 `lg` 的裸 lazygit 用内建主题。
  tmux `prefix+C-l` 弹窗走简化路径：仅按存在性叠加 `tinty.yml`（lazygit
  对缺失文件硬报错），不刷新不校验标记——theme 切换后维持旧 scheme，
  直到下次 `lg()`/`gd()` 启动刷新（env 经 `new-session -e` 注入会话）。
  macOS 经 `platform/darwin.sh` 的 `CONFIG_DIR` 统一到 `~/.config/lazygit`
  （App Support 下无重复副本）。
- **gh-dash**：`gd`（受管启动器）启动前刷新 `~/.config/gh-dash/tinty.yml`
  （标记校验同上）；GitHub repo 内改用文本拼接的 `tinty-context.yml`
  （`--config` 是单槽 override、`include:` 目标缺失会硬报错，故不走
  include）；槽位语义对齐上游 catppuccin/gh-dash（强调槽 c_emph，浅色
  退 base05）。PR/issue 正文明暗由 OSC 11 探测，tmux 内由 gd 发 pane 级
  SET/复位修正。机制与实测详见 `docs/gh.md`。
- **yazi**：`[flavor] dark/light` 同指生成的 `tinty-{dark,light}`（明暗
  探测无关化）；`y` 启动前刷新。
  无热重载：`y` 包装内按 `R` 原地重启（`quit --code=99` 哨兵循环——进程
  无法自行重启，由包装函数重新拉起；重启前重刷生成器、经 `--cwd-file`
  回到最后浏览目录、原显式参数丢弃；正常退出不改 shell cwd；裸 `yazi`
  退出码 99 无副作用）；markdown 预览同链路（glow 用生成样式、bat 用内建
  `base16-256`）。无 tinty 时生成器以仓库 catppuccin-frappe-lavender
  flavor 兜底。
- **glow**：`gl`/`glow` 启动前刷新 `~/.config/tinted-theming/tinty-glow.json`
  并做同款标记校验，**绝不渲染过期深浅**（样式刻意少即是多，无彩色
  背景块，防深浅错配刺眼）；glow 的 `-s` 只认内建样式名或 JSON 绝对路径
  （不支持 `~` 展开与命名查找），显式 `-s` 不覆盖。无生成物时 darwin 按
  macOS 外观选内建 dark/light、其余平台透传。
- **opencode/ocv**：`tui-plugins/tinty-theme/` 是 v2 TUI 插件，两端共享
  `~/.config/opencode/cli.json` 声明加载。它读
  `current_scheme` 与 accent 槽位，每 3s 更新各自的
  `themes/tinty-current.json`；v2 文件 watcher 热加载固定主题名，dark/light
  同值，tmux 内也正确。v1 的 `theme.install/set` 已移除，scheme/accent
  变化不再靠更换主题名；旧 per-scheme/accent 文件会顺带清理。
  accent 槽只灌 `accent`/`markdownEmph`/`markdownBlockQuote`（交互强调面：
  question/permission 边框与 Confirm、prompt 提示符、plan 徽标）；
  **`secondary` 恒钉 scheme 黄 base0A**，保持 build 徽标等标识面恒黄。
  无 tinty 时复制 `catppuccin-frappe-yellow` 为运行时 `tinty-current`
  回退（frappe 单色：双槽同值，黄 `#f9e2af` 保留），不覆写受管源文件。
  diff 槽位全部**预混为不透明色**（对齐上游生成器 `tint(bg, accent, alpha)` 的做法）：正文 =
  accent 混 base00；行号列底/上下文行 = base01；+/- 行号槽 = accent 混
  base01（上游式微深 gutter）。浓度按 scheme 明暗自适应（base00 加权
  亮度 ≥128 判浅色）：暗色 60%、浅色 15%——浅色 accent 本是为白底设计
  的中等深色，浓混进近白的 base00 会吃掉深色正文的对比度；delta hook
  同规则同浓度。绝不传原始 `#rrggbbaa`——渲染器对文字格与空白格走不同
  的 alpha 解析路径（空白格还会与 backdrop 兜底色混合，该值随视图/终端
  漂移），同一行会被劈成深浅两截。
- **nvim/vim**：同构接线——source 生成的 `base16-vim-colors-file.vim`
  （暴露 `g:tinted_gui*` 调色板）+ FocusGained 跟随切换；无 tinty 回退
  catppuccin-frappe。`:LazyGit` 浮窗 winhighlight 链
  NormalFloat/FloatBorder→Normal（对齐 toggleterm 同款映射，规避 base16
  模板给 NormalFloat 的 base01 底色——lazygit 不刷窗口底色会整窗露出）。
  vim 的 lightline 用 `tinty` colorscheme（受管
  `tinty.vim`）动态取当前 scheme 的 accent 槽（`~/.config/tinted-theming/
  tinty/accent-slot` 配置、默认 gui0A 黄）作 accent，无 tinty 时内置
  frappe 常量兜底。
- **git-delta**：darwin 的 `~/.config/git/config`（受管）设
  `core.pager=delta` 并 include 两个运行时产物：tinted-delta item 生成的
  `tinted-delta-configs-file.gitconfig`（syntax-theme + light），及
  `hooks/delta.sh`（tinty hook，读 `TINTY_SCHEME_PALETTE_BASE*_RGB_*` env）
  按 apply 的 scheme 渲染的 `delta-scheme-colors.gitconfig`（首行
  `_tinty_scheme` 标记）。槽位（全部预混不透明，浓度与 opencode 同步、
  按 base00 加权亮度自适应：暗色正文 60%/emph 75%、浅色 15%/emph 30%，
  亮度 ≥128 判浅色）：加减行正文 = syntax 前景 + base08/base0B 向
  base00 混；行号 = 纯前景（minus·left=base08、
  plus·right=base0B、zero=base04），**刻意无底色格**——行号底色只能经
  left/right/minus/plus 样式落地，而 left/right 会连带染色 `⋮`/`│`/`⋯`
  分界符（opencode 侧行号槽保留 tint，两工具此槽位刻意不同）；
  hunk 头 = base0D；blame 梯度 = base00/01/02；上下文行刻意
  不覆盖（delta 原生，与 opencode 的 base01 横带不同）。无 tinty 时
  include 缺失即忽略，delta 回原生默认（无静态兜底）。
- **bat**：有 tinty 时 alias `bat --theme=base16-256`（跟随终端 16 色
  调色板）；`fr` 预览里显式 `--theme` 仍优先生效。

## Herdr GUI（herdr-app）

这里接的是 `~/Applications/Herdr.app` 的 **GUI 原生主题**，不是 Herdr TUI，
也不读取 kitty、Ghostty 或宿主终端 ANSI。`tinty apply/cycle/init` 先完成
items 与 delta/otty/tmux 全局 hooks，最后运行 `hooks/herdr-app.sh`：读取 tinty
注入的 `TINTY_SCHEME_PALETTE_BASE<XX>_RGB_{R,G,B}`，在
`${HERDR_APP_HOME:-~/.config/herdr-app}/themes/` 内写临时文件并原子 rename
为固定名 `tinty.json`。运行中的 GUI 通过原生文件监听重读同名主题，约一秒内
更新终端 ANSI、sidebar、tabs、边框和状态色；GUI 未运行时只更新文件，下一次
启动读取，绝不自动启动应用。app home 或 tinty env 缺失、RGB 非法时静默保留
旧文件，无 tinty 时不生成静态兜底。

主题只含 GUI 接受的字段，槽位固定如下（base16/base24 共用 base00..base0F）：

| JSON 字段 | tinty 槽位 |
|---|---|
| `background` / `foreground` / `selection` / `cursor` | base00 / base05 / base02 / base05 |
| `colors.accent` | base0A（黄，**不跟随 `accent-slot`**） |
| `ansi[0..7]` | base00、08、0B、0A、0D、0E、0C、05 |
| `ansi[8..15]` | base03、08、0B、0A、0D、0E、0C、07 |

Herdr 从背景自动派生 `chrome`、`canvas`、`surface`、`border` 等面板色；这里
只覆盖 accent，不另写面板 hex。未显式覆盖的 agent 状态色由 GUI 从 ANSI 派生：
working=yellow、blocked=red、done=blue，idle/unknown 为派生灰色，故也随 scheme
变化。

首次部署并生成文件后，需由用户在 Settings → Look 主动选择一次 `tinty`，或执行：

```bash
herdr-app do app.theme '{"name":"tinty"}'
```

hook 本身**绝不执行主题选择**。选择按当前 layout 持久化，优先级为主题选择
→ layout 自带外观 → `settings.json` 默认值；切到未选过 tinty 的 layout 时可能
看到其自带主题，需要时在该 layout 再主动选一次。不要直接编辑内置 layout/mod
或 `layouts/.state/`，dotfiles 也不合并、重写 `settings.json`。用户在 GUI 内另选
graphite/paper 等主题后，后续 apply 仍只更新磁盘上的 `tinty.json`，不会强制切回。

主题切换不重启 Herdr 窗口、`herdr-core` 或已有 terminal/agent，也不调用 `hc`；
GUI 与 Core 的进程和 terminal 内容均不属于这条配色链路。

## 服务器 / Termux

未装 tinty 时所有接线静默降级，兜底为**单一 frappe 观感**：kitty/tmux 的
include/source 缺失即忽略、git include 缺失即忽略（delta 用原生默认）、
nvim/vim/opencode/lazygit 回退 catppuccin-frappe、zsh 守卫跳过。黄 accent 各处保留（tmux `#e5c890` /
opencode `#f9e2af` / lazygit·vim `#e5c890`，均不读 accent-slot）；`latte-theme.yml` 属 tinty
在场时的 variant 陈旧保护，不是无 tinty 兜底；无受管资产的应用
（glow/gh-dash/kitty/bat/zsh）用内建默认。如需在 Debian/Termux 使用，手动
`cargo install tinty`（需 Rust 工具链），配置与数据路径完全一致；accent-slot
是机器本地文件，新机器缺省回黄。

## 排障

```bash
tinty config --config-path    # 确认读取的是受管 config.toml
tinty config --data-dir-path  # 运行时目录；ls 查看生成的主题文件名
```

- 改 `config.toml` 不生效 → 先 `tinty sync`。
- Herdr GUI 没变色 → 先查 `herdr-app status` 的主题/settings 错误；从未启用时
  主动执行一次 `herdr-app do app.theme '{"name":"tinty"}'`。仅某个 layout 不变时
  检查该 layout 的主题选择（选择按 layout 保存）；GUI 关闭时 apply 只更新文件，
  不打开窗口，属预期。GUI 内已另选其他主题时也不会被 tinty 强制切回；重新选择
  `tinty` 即读取最新文件。
- 主题连环闪变/被切回旧 scheme → 启动已只 source 磁盘产物；检查是否有
  东西在并发跑 `tinty init/apply`。
- kitty 没变色/光标与 tab bar 停在旧 scheme → set-colors 未走通：冷启动
  kitty（`listen_on` 等 reload 不生效，`echo $KITTY_LISTEN_ON` 应有值），
  或 kitty 内跑 `theme`/手动 `kitten @ set-colors --all --configured` 追平。
- tmux 没变色 → hook 只热加载存活的 server（source 配色文件 → 重跑
  tmux-power → 重跑 battery.tmux）；新 server 由 `.tmux.conf` 加载；
  手动追平：`tmux source-file <数据目录>/tmux-power-colors.conf &&
  ~/.tmux/scripts/tmux-power.tmux`；旧 @tp_* 残留可删
  `<数据目录>/tmux-status-colors.conf`（hook 每次 apply 自动清理）。
- zsh 没生效 → 新开 shell 或 `tinty init`（须经包装函数）。
- vim/lightline 没跟随 → 跟随靠 FocusGained（tmux 需 `focus-events on`，
  tmux-sensible 默认开）；SSH 裸终端无焦点事件，重开 vim 即刷新。
- lazygit 主题不对 → `tinty current variant` 确认明暗；无 tinty 统一
  frappe；裸 `lazygit` 用内建主题。
- gh dash 没跟随/正文错深浅 → 确认经 `gd` 启动；`_tinty_scheme` 标记与
  `current_scheme` 一致（不符重跑 `scripts/tinty/generate`）；详见
  `docs/gh.md`。
- glow 没跟随 → 同款标记校验；显式传 `-s` 不受包装影响；`gl` 新逻辑需
  新 shell；yazi 内预览按 `R` 原地重启（经 `y` 启动才生效）或重开 `y`。
- delta 没跟随 scheme → 确认 `tinty apply` 触发过 hook（config.toml 的
  `hooks` 改动即时生效，无需 sync）；查 `<data>/delta-scheme-colors.gitconfig`
  首行 `_tinty_scheme` 标记是否为当前 scheme；无 tinty 时 include 缺失被
  忽略，delta 用原生默认，属预期。
- otty 没跟随 → 已存在窗口**不**经 CLI 实时跟随（1.5.4 外部途径穷尽）：
  新窗口/标签即时生效；旧窗口在 Otty 内 ⌘⇧P 选中当前 `tinty <scheme>`
  主题即全窗口实时变色（过渡工作流），或关闭重开、重启 app。仍不对时查
  `otty-cli config get theme` 是否为当前 slug（`tinty-<scheme>`）、
  `~/.config/otty/themes/` 对应文件首行 `_tinty_scheme` 标记是否为
  当前 scheme；`config show` 确认无内联 `palette-*`/`foreground`/
  `background` 覆盖（颜色 UI 会写回内联，重新 `config unset` 清除）。
- `theme accent` 后某应用没跟 → 按刷新时序排查：tmux 即时（hook 热加载，
  手动 `tmux source-file <数据目录>/tmux-power-colors.conf && ~/.tmux/scripts/tmux-power.tmux`）；
  opencode ≤3s 轮询；vim/lightline 需聚焦（SSH 裸终端重开 vim）；lazygit/
  glow/gh-dash 须重启（`lg`/`gl`/`gd` 启动时刷新）；yazi 按 `R` 原地重启。
  `tinty current` 为空时切换命令跳过了 hooks 重渲染，下次 `tinty apply` 补上。
- 非全屏切主题时标题栏先闪青/白再落主题色 → 已知无害瞬态，非配置问题。
  kitty 的 `macos_titlebar_color background` 靠"透明标题栏 + 垫底 NSView"
  hack 实现（`glfw/cocoa_window.m` 的 `glfwCocoaSetWindowChrome`）：每次
  `set-colors` 都按新背景 luma 翻 `NSWindow.appearance`、把
  `window.background` 重置为系统动态色（且 `setBackgroundColor` 先于
  `setAppearance`，动态色先按旧外观解析，亮→暗切换偶发闪白），再拆掉重建
  垫底视图；macOS 26 Liquid Glass 会用系统强调色（默认蓝→观感青）染玻璃、
  appearance 切换带动画，中间态肉眼可见。全屏标题栏隐藏故无此现象。
  v0.49.2（2026-10 最新）无修复；合理修法是垫底视图复用、只改
  `layer.backgroundColor` 使颜色变化原子提交。缓解可选：系统设置→外观→
  颜色改石墨灰、关 wallpaper tinting。验证：手动 `kitten @ set-colors
  --all --configured ~/.config/kitty/current-theme.conf` + 慢速录屏。
