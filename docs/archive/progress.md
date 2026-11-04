# Dotfiles 历史记录归档

> 只读历史：progress/todo 记录机制已于 2026-11-04 停用，本文不再更新。历史
> 记录中提及的文件可能此后已被删除或重命名（如 `nvim-discovery.md`），均以
> 记录当时的状态为准。

## 重构收尾记录（2026-08 … 2026-09-16）

这份文档记录迁移计划完成后的验证、真实设备反馈和后续优化。迁移计划已归档到
[`MIGRATION_PLAN.md`](./MIGRATION_PLAN.md)，OpenCode 配置说明见
[`opencode.md`](../opencode.md)。

### 1. 当前状态

截至 2026-08-13，重构的主要目标已经完成：

- `full`、`server` 和 `termux` 三个安装入口存在。
- 普通配置通过 Stow 或等价的叶子软链接管理。
- `scripts/link` 会拒绝覆盖未由当前仓库管理的目标文件。
- `--dry-run` 不创建目录或链接，只输出计划操作。
- shell 加载顺序为 `core -> platform -> profile -> host -> local`。
- macOS Preferences 保持为真实文件，Karabiner 单独管理。
- 仓库不再依赖旧的 `backup/` 运行链接，Mackup 已移除。

### 2. 已完成验证

#### 自动化和模拟环境

2026-08-12 已完成：

- 使用 Multipass Ubuntu 24.04 VM 验证 `server` profile。
- 验证 `server` 的 dry-run、重复安装、`doctor`、Git/SSH/tmux/Vim、shell 静默和安全卸载。
- 使用临时 HOME 和 `DOTFILES_PLATFORM=termux` 验证 `termux` profile。
- 验证重复安装和卸载不会删除未知用户文件。
- 验证 shell 的交互、login 和非交互启动路径。

#### 真实 Termux 反馈

Termux 实测命令：

```bash
./install termux --dry-run
```

首次执行时发现已有真实文件：

```text
~/.config/lazygit/config.yml
```

安装器按设计中止，并报告：

```text
link: target exists and is not managed: .../.config/lazygit/config.yml
```

这是防覆盖保护，不是安装失败。对于刚安装且不需要保留的 LazyGit 配置，可以只删除该文件后重新执行安装：

```bash
rm "$HOME/.config/lazygit/config.yml"
./install termux --dry-run
./install termux
```

#### Dry-run 输出检查

旧版 Termux dry-run 曾列出 `.config/dotfiles/` 下的共享 shell、全部平台和全部 profile 脚本。`LINK` 和 `MKDIR` 只表示计划操作；当前结构已不再创建这些链接。

#### 真实 macOS 验证（2026-08-13）

- 日期：2026-08-13
- 环境：darwin
- 操作：
  - 验证 Karabiner UI 修改会产生 Git diff。
  - 对 Rectangle 和一个非关键 Preferences domain 做恢复测试。
- 结果：通过
- 证据：
  - Karabiner：`~/.config/karabiner` 目录链接，UI 修改后 `git status` 可见 diff。
  - `scripts/hotkeys-restore.sh --yes`：确认提示、备份目录生成、恢复后 `defaults read com.knollsoft.Rectangle` 回到黄金值。
  - `scripts/prefs-restore.sh --yes`：逐 domain 输出 `OK`；`chmod 000` 模拟写入失败时回滚备份并以非零退出。
  - 失败回滚用非 TCC 保护 domain 验证，未触及 `com.apple.Music`。
- 后续：A3 真实 Linux server、A4 真实 Termux 验证待做。

#### 真实 Termux 验证（2026-08-14）

- 日期：2026-08-14
- 环境：termux（真实设备）
- 操作：按 `docs/termux.md`（整理自验收清单）完整走完安装与验证流程。
- 结果：通过
- 证据：
  - `packages termux` 安装清单包成功；`install termux` 建链并幂等；`plugins` 克隆并校验全部插件。
  - `doctor passed`（Git 身份按设计手动写入 `~/.config/git/config.local`）。
  - Bash/Zsh 均可用 `j` 跳转、`lg` alias 生效；tmux/Vim/SSH 正常。
  - p10k 主题在 powerlevel10k 加入清单后正常生效。
- 过程中修复的三个真实问题：
  - autojump hook 被拼接（`autojump_chpwdautojump_chpwd`）：Termux 系统 profile 与
    旧版 loader 重复加载所致，已改为 loader 不再 source 系统 profile
    （`58efd0c`）。
  - `zsh-vi-mode` 报 `zvm_cursor_style` 正则错误：Termux zsh 无法编译上游正则，
    新增 `scripts/termux-zvm-fix` 补丁脚本（`30c47ec`）。
  - p10k 不生效：powerlevel10k 缺失于插件清单，已补（`ceff35e`）。
- 后续：A3 真实 Linux server 待做；doctor 在 Termux 上依赖 `/bin/bash` 的问题待确认。

#### Linux server 验收（2026-08-17）

- 日期：2026-08-17
- 环境：Ubuntu 26.04 LTS（Multipass VM，`server` profile）
- 操作：按 [`linux.md`](../linux.md) 完成包安装、建链、插件和 shell/工具验证。
- 结果：通过
- 证据：
  - `packages server` 的 dry-run、实际安装和失败后逐包重试正常。
  - `install server` dry-run、正式建链和重复执行幂等性正常。
  - tmux、Vim、SSH、Bash、Zsh、autojump、tldr 和 `doctor` 验证通过。
  - 私有 Git 身份和 SSH host 配置保持在公开仓库之外。
- 过程中修复的问题：
  - Ubuntu 26.04 不提供 `tldr` 包，改用提供同名命令的 `tealdeer`；APT 整批失败后
    自动逐包重试，避免一个不可用包阻断其他包（`910d224`）。
  - Multipass 默认用户密码锁定，默认 shell 需用 `sudo chsh -s ... "$USER"` 修改。
  - 5 GiB 根磁盘在安装 server 工具时耗尽；指南现要求预留 10–12 GiB，并记录 APT
    清理、磁盘扩容及 dpkg 恢复流程（`d4bdac2`）。
- 后续：Linux `server` profile 验收完成。

### 3. 收尾待办清单

迁移计划已归档，剩余事项在此跟踪：

#### A. 真实环境验收

- [x] macOS：验证 Karabiner UI 修改会产生 Git diff。
- [x] macOS：对 Rectangle 和一个非关键 Preferences domain 做恢复测试（覆盖确认、备份、失败回滚）。
- [x] Linux server：在 Ubuntu 26.04 Multipass VM 验证包安装、Bash、Git、tmux、Vim 和 SSH（2026-08-17）。
- [x] Termux：真实设备完成完整安装与验证（2026-08-14，见第 2 节记录与 `docs/termux.md`）。

#### B. 收尾清理

- [ ] 稳定运行一段时间后删除 `legacy/backup` 和残留 `.mackup*`。
- [ ] 决定是否清理仓库历史中的已知 SSH host/IP（隐私暴露，非重构前置）。
- [ ] Otty 配置已退管（2026-09-16，见第 6 节记录）：Otty 保存配置用原子写
      （temp+rename），rename 不跟随软链，会把叶子软链顶回实体文件；若未来需要
      版本化，改用 `platforms/darwin/managed/` 黄金文件 + export/restore 模式
      （参照 macOS Preferences），不要软链。

#### D. 包管理

- [x] 填充 `package-lists/{brew-formulae,brew-casks,apt,termux}.txt`。
- [x] 新增显式 `scripts/packages {full|server|termux} [--dry-run]` 入口；`install`
  继续只 link，不隐式提权或联网。清单先完整校验；APT 整批失败后逐包重试。

#### E. plugins 收尾

- [x] 在真实 Termux 验证 `scripts/plugins`（dry-run 与实际克隆 tmux/vim/zsh 插件，2026-08-14）。
- [x] 自动验证所有清单先预检，未知目标不覆盖，既有/新克隆检出均校验 origin 和 `git fsck`。
- [x] 删除无引用的空目录 `plugin-manifests/`。

#### F. Neovim AI 补全

- [ ] 接入 GitHub Copilot ghost text（已有订阅）：`vim.pack.add { gh 'github/copilot.vim' }`
      + `:Copilot setup`（需 Node.js），Tab 接受建议；与 blink `preset = 'default'`
      （`<C-y>` 接受）无按键冲突。
- [ ] 可选：从 stash 恢复 minuet/DeepSeek FIM 作手动后备（`<A-y>` 触发；恢复时需把
      minuet 移出 blink `default` sources，避免与 Copilot 双自动请求、双成本）。

#### Debian/Ubuntu 验收

2026-08-17 已在 Ubuntu 26.04 Multipass VM 按 [`linux.md`](../linux.md) 完整验收
`server` profile 并通过，过程和问题修复见第 2 节记录。Debian/Ubuntu 清单不安装
LazyGit；若主机已有同名未受管配置或插件目标，安装器仍应明确中止并保留原文件。

#### 真实 Termux 验收

完整安装与验证步骤已整理为使用指南：[`termux.md`](../termux.md)。2026-08-15 已在
真实设备按该流程验收通过（见第 2 节记录）。

#### 已知 Termux 问题：zsh-vi-mode 光标样式

Termux 的 zsh 无法编译 `zsh-vi-mode` 中 `zvm_cursor_style` 的恢复正则，报错：

```text
zvm_cursor_style:34: failed to compile regex: trailing backslash (\)
```

仅设置 `ZVM_CURSOR_STYLE_ENABLED=false` 不够：`zvm_zle-line-finish` 每次执行命令时
仍会无条件调用该函数。修复由显式脚本完成（写入
`~/.oh-my-zsh/custom/zz-zvm-termux.zsh`，oh-my-zsh 在插件之后加载 custom，因此覆盖生效）：

```bash
./scripts/termux-zvm-fix --dry-run
./scripts/termux-zvm-fix
exec zsh -l
```

验证：启动无报错，`zvm_version` 正常输出，`Esc` 后 `0`/`w`/`b` 移动、`i` 返回插入
均可用；光标形状不随模式变化是已知妥协。若曾手动创建过内容不同的补丁文件，先删除
再运行脚本。

### 4. 结构问题和优化方向

#### 4.1 直接从仓库加载 shell 脚本

系统会自动读取 `~/.zshenv`，交互式 Bash 通常会读取 `~/.bashrc`；系统不会自动搜索
`~/.config/dotfiles/`。目标结构将从公共 shell 结构中移除该目录。

当前调用链为：

```text
~/.zshenv
  -> ~/dotfiles/scripts/shell/load.zsh
  -> ~/dotfiles/scripts/shell/core.sh
  -> ~/dotfiles/scripts/shell/platform/<platform>.sh
  -> ~/dotfiles/scripts/shell/profiles/<profile>.sh
```

公共 shell 启动文件直接依赖 `${DOTFILES_ROOT:-$HOME/dotfiles}`。这明确表达了个人 dotfiles 的实际运行方式，避免额外软链接。

#### 4.2 私有覆盖文件

host/local 覆盖文件不再放在 `~/.config/dotfiles/`，而是使用 shell 启动文件旁的明确名称：

```text
~/.zshenv.host
~/.zshenv.local
~/.bashrc.host
~/.bashrc.local
```

它们仍然只由 dotfiles loader 主动加载，系统不会自动搜索这些文件。

#### 4.3 结果

file tree refactor 的目标是采用直接加载方案：`~/.config/dotfiles` 不再由安装器创建，平台和 profile 脚本也不会作为 HOME 链接出现。

### 5. 每次优化后的最小验证

修改链接或 shell 加载结构后，至少执行：

```bash
./install "$PROFILE" --dry-run
./scripts/doctor
bash -n install scripts/link scripts/unlink scripts/doctor
git diff --check
./tests/packages.sh
./tests/plugins.sh
```

在可用环境中补充：

```bash
zsh -n home/.zshenv home/.zshrc scripts/shell/load.zsh
./tests/shell.sh
./tests/link.sh
```

并在临时 HOME 中验证三件事：

1. dry-run 不创建文件。
2. 首次安装创建预期链接，重复安装幂等。
3. 未管理的真实文件会阻止安装，`unlink` 不删除该文件。

### 6. 追加记录（2026-09-08 … 2026-09-16）

#### Otty Latte 配置纳入（2026-09-08）

- 日期：2026-09-08
- 环境：darwin（真实设备，`full` profile）
- 操作：将 Otty 主配置和 Catppuccin Latte 主题纳入
  `platforms/darwin/home/.config/otty/`，本机对应文件改为叶子软链接；固定使用 Latte，
  不随系统深色模式切换。其他主题、字体和运行时文件保持在仓库外。
- 备份：原文件分别保留为 `~/.config/otty/config.toml.pre-dotfiles-20260908.bak`
  和 `~/.config/otty/themes/catppuccin-latte.ottytheme.pre-dotfiles-20260908.bak`。
- 结果：通过。
- 证据：`./install full --dry-run`、`scripts/doctor`、Bash/Zsh 语法检查、
  `git diff --check`、link/packages/plugins/termux/vim 测试通过；Otty 的
  `config validate` 和 `config reload` 成功，重载后两个软链接仍在。
- 测试说明：`tests/shell.sh` 在未设置 `DOTFILES_ROOT` 时因临时 HOME 缺少
  `dotfiles/` 目录失败；显式设置 `DOTFILES_ROOT="$PWD"` 后通过。
- 后续：无 Otty 配置迁移遗留项。

#### Neovim 配置纳入（2026-09-14）

- 日期：2026-09-14
- 环境：darwin（真实设备，`full` profile），Neovim 0.12.5。
- 操作：将 Kickstart 配置纳入 `home/.config/nvim/`（Diffview 定制、Lua 模块、
  帮助正文、插件锁文件；上游 Git/CI 元数据不入库，MIT 声明保存在
  `docs/third-party/kickstart-MIT.md`），本机文件改为叶子软链接；主题定为官方
  `catppuccin-frappe`（无自定义高亮），启用 Nerd Font（kitty 字体行单独提交），
  neo-tree 改 `reveal` 定位当前文件。原配置备份在
  `~/.config/nvim.backup-20260910-140650/`。使用说明见 [`neovim.md`](../neovim.md)。
- 锁文件：清除未引用的 `tokyonight.nvim` 残留条目，其余为机器实际锁定版本。
- 结果：通过。`nvim --headless +qa` 退出 0；StyLua、Bash/Zsh 语法检查、
  `git diff --check`、link/shell/packages/plugins/termux/tmux/vim 测试通过；
  配置目录无 `latte/yellow` 残留。不维护主题测试文件。
- 后续：`./install full --dry-run` 与 `scripts/doctor` 仍被既有
  `~/.config/otty/config.toml` 未受管目标阻挡，留待单独处理；Vim 侧保留
  Latte Yellow，两编辑器不再视觉统一。

#### autojump 替换为 zoxide（2026-09-15）

- 日期：2026-09-15
- 环境：darwin（真实设备，`full` profile），zoxide 0.10.0。
- 操作：三个包清单删 `autojump`、加 `zoxide`；`load.zsh`/`load.bash` 在
  platform/profile 之后、host/local 之前各自 `eval "$(zoxide init zsh|bash)"`
  （`command -v` 守卫；不放 core.sh 是因为 brew prefix 的 PATH 在
  `platform/darwin.sh` 才就绪）；删除 darwin.sh/linux.sh 的 autojump source。
  命令名用默认 `z`/`zi`，不迁移 autojump 历史数据。
- 测试：`tests/packages.sh` manifest 检查改 zoxide；`tests/termux.sh` 的
  系统 profile fixture 改中性 sentinel 名；`tests/shell.sh` 新增
  `test_zoxide_init`（假 zoxide 验证 zsh/bash loader 均会 eval）。
- 结果：通过。
- 证据：link/shell/packages/plugins/termux 测试与 Bash/Zsh 语法检查、
  `git diff --check` 通过；真机 `packages full --dry-run` 计划含 zoxide、
  无 autojump；交互式 zsh/bash 中 `z`/`zi` 均为函数，临时 XDG 数据目录下
  `z dotfiles` 跳转成功。`./install full --dry-run` 与 `scripts/doctor`
  仍被上述 otty 未受管目标阻挡（既有问题，与本次无关）。
- 后续：各机器手动 `brew uninstall autojump` / `apt remove autojump` /
  `pkg uninstall autojump` 并运行 `./scripts/packages <profile>` 安装
  zoxide；可选删除 `~/.local/share/autojump/`。

#### Otty 配置退管（2026-09-16）

- 日期：2026-09-16
- 环境：darwin（真实设备，`full` profile），Otty 终端（io.appmakes.otty）。
- 背景：2026-09-08 曾将 Otty 主配置与 Catppuccin Latte 主题纳入
  `platforms/darwin/home/.config/otty/`，本机文件改为叶子软链，当时
  `config validate/reload` 通过且软链完好。其后 Otty 保存配置（窗口尺寸等状态）
  时以原子写落盘——写临时文件后 rename 覆盖，rename 不跟随软链——软链被实体
  文件顶回，仓库副本静默过期：`config.toml` 漂移为 `details-panel-width = 334`、
  `sidebar-width = 360`（仓库旧值 `499`/`250`），09-14 与 09-15 的
  `install --dry-run`/`doctor` 两次被"未受管目标"阻挡。
- 操作：确认原因后退管。HOME 的 `config.toml` 与
  `themes/catppuccin-latte.ottytheme` 恢复为实体文件（取当时最新值，无数据
  丢失），删除 `platforms/darwin/home/.config/otty/`；既有 `.bak` 备份保留。
- 结果：通过。
- 证据：HOME 两文件为实体文件且含最新值（`details-panel-width = 334`）；
  退管后 `./install full --dry-run` 与 `scripts/doctor` 不再被 otty 阻挡，
  临时 HOME 的 `tests/link.sh` 通过。
- 后续：遗留问题挂第 3 节 B；Otty 侧设置（如 `auto-theme-dark-mode`、
  theme/theme-dark）属机器本地配置，直接改 HOME 实体文件，不入仓库。

#### Neovim AI 补全试验（2026-09-16）

- 日期：2026-09-16
- 环境：darwin（真实设备，`full` profile），Neovim 0.12.5，minuet-ai 0.10.x。
- 操作：试验 DeepSeek FIM 补全：minuet-ai.nvim 以 blink.cmp 源接入
  （`openai_fim_compatible` @ `api.deepseek.com/beta/completions`，
  `deepseek-v4-flash`，key 走 `~/.zshenv.local` 的 `DEEPSEEK_API_KEY`，不入库）。
  功能调通后诊断延迟：blink 菜单模式须等整段生成完成才渲染（FIM 后端在 curl
  退出后一次性回调），叠加通用模型长补全（max_tokens=256）生成时间。调优
  （n_completions=1、throttle=1000、debounce=400、context_window=4000、
  blink timeout_ms=3000）后仍约 2s；API 直连实测 0.9s@64token，端点本身不慢，
  差距来自专用小模型+流式渲染的 Copilot/Cursor 架构。
- 结果：功能通过、延迟不达标，相关变更（init.lua、neovim.md、
  nvim-pack-lock.json）已整体 stash，条目名
  "wip(nvim): DeepSeek FIM completion via minuet (latency unsatisfactory)"。
- 后续：见第 3 节 F；恢复前先 `git stash list` 确认 ref（另有一个 obsidian stash）。

## 操作记录（2026-09-16 … 2026-09-30）

### 收尾清理完成（2026-09-16）

- 日期：2026-09-16
- 环境：darwin（真实设备，`full` profile）
- 操作：完成收尾清理前两项。其一，`legacy/backup`（36M）整体迁至
  `~/backup/legacy-backup-20260916` 后删除 `legacy/`，并移除 `.gitignore` 与
  AGENTS.md 的 legacy 条目；`.mackup*` 确认已无残留（`fdb85c9`）。其二，评估
  公开仓库历史隐私清理：历史 `backup/.ssh/config` 含公网 IP `8.130.76.0`
  （已下线）与内网 IP `10.219.88.147`；`backup/.gitconfig` 与全部 commit
  元数据含 QQ 邮箱（135+21 个）。
- 评估证据：全历史敏感词扫描（password/token/api_key/secret/BEGIN）零凭据
  命中；`.docker/config.json` 空 auth；`.wget-hsts` 仅公共域名；历史其余为
  过时 mackup 结构与偏好黄金文件；QQ 邮箱在 GitHub commit 元数据本就公开。
- 结果：决定不做历史重写——无凭据泄露、唯一公网 IP 已下线，收益小于 force
  push 与多机重 clone 的成本；commit 时间线本就不受影响，亦无必要。
- 后续（可选）：GitHub 默认分支仍为旧 `darwin`（mackup 结构，main 的祖先），
  建议网页切默认分支到 `main` 后删除 `darwin`；stash 补丁双备份在
  `~/backup/stash/`，恢复方式见 Neovim AI 补全待办。

### lazygit × Neovim 联动（2026-09-17）

- 日期：2026-09-17
- 环境：darwin（真实设备，`full` profile），lazygit 0.64.1，Neovim 0.12.5。
- 操作：lazygit 共享配置加 `os.editPreset: nvim-remote`（`e` 在父 Neovim 新
  tab 回开、staging 面板跳行），修复 customCommands 主机路径并给剪贴板命令加
  pbcopy/wl-copy/xclip 级联守卫；新增 nvim 浮窗插件
  `lua/custom/plugins/lazygit.lua`（`<leader>gg`，仓库根 cwd，`q`/TermClose
  关窗，缺二进制仅警告）；新增 `home/.config/lazygit/frappe.yml` 片段，浮窗内
  经 `LG_CONFIG_FILE` 多文件合并切换 catppuccin frappe 深色（delta 去
  `--light`），终端裸跑仍 Latte；`tests/shell.sh` 将
  `home/.config/{lazygit,nvim}` 纳入主机路径扫描。
- 结果：通过（`6d38d87`、`9593629`、`3b25917`）。
- 证据：`install full --dry-run` / `scripts/link` / `scripts/doctor` 与
  link/shell/packages/plugins/termux/vim 六套集成测试全过；`nvim --headless`
  断言 `:LazyGit`/`:LazyGitConfig` 注册且片段已链接。
- 后续：浮窗内 `e` 回开链路与 frappe 配色需真实终端交互确认；diffview.nvim
  移除见 todo.md 第 1 节。

### 提交历史整理与 WSL 支持（2026-09-29）

- 日期：2026-09-29
- 环境：wsl（Ubuntu resolute，`server` profile，真实仓库）。
- 操作：拆分误入的 tmp 提交 `6bf6452` 为规范提交——karabiner 禁 miryoku
  （GUI 重排噪音大、语义变更仅 6 条规则 `enabled:false`）、ollama 提交
  脚本 + lazygit 终端流、opencode glm-5.3（后 amend 并入工作区的
  opencode.json/tui.json）；一笔 `feat(wsl)` 落地 WSL 平台支持（12 个
  平台文件 + manual/windows-terminal 黄金副本）；`chore(packages)` 补
  审计缺口（apt += eza/lazygit/neovim/git-delta/glow/jq/nodejs；
  brew += fd/git-delta/jq）。Neovim 相关改动**搁置工作区未提交**：
  init.lua、nvim-pack-lock.json、toggleterm.lua、neovim.md、
  nvim-markdown.md、nvim-discovery.md 共 6 项；lock 中 minuet 条目为
  stash 实验残留（init.lua 无引用），定稿时移除或 `vim.pack.update()`
  清理。机器侧补建 `~/.config/git/config.local`（git 身份，私有不入库）。
- 结果：通过（一项环境相关的例外见下）。
- 证据：拆分后工作区与 `6bf6452` 逐字节一致（tracked diff 为空 +
  untracked 比对）；`bash -n`/`zsh -n`、`git diff --check`、
  `tests/{shell,packages,plugins,termux,vim}.sh` 全过；`tests/link.sh`
  默认后端在本机失败——stow 2.4.1 在场自动选 stow 后端、生成相对链接，
  与断言的 direct 绝对链接不符（既有问题，非本次提交引入，
  `DOTFILES_LINK_BACKEND=direct tests/link.sh` 通过，已记第 1 节待办）；
  `DOTFILES_LINK_BACKEND=direct ./install server --dry-run` exit 0、
  `scripts/doctor` 全绿（wsl:server 实测）。
- 后续：历史已重写（tmp 拆分），其他机器 `git fetch && git reset --hard
  origin/main` 对齐（先确认无本地改动）；gh-dash / bat-fd / stow 待办见
  第 1 节审计；brew 新增三包待 macOS 实机验证。

### minuet 残留清理（2026-09-30）

- 日期：2026-09-30
- 环境：wsl（Ubuntu，`server` profile，真实仓库），Neovim 0.12.5。
- 操作：排查 `nvim-pack-lock.json` 中自动回归的 `minuet-ai.nvim` 条目。成因：
  9-16 的 stash 实验只回退 git 跟踪文件，`~/.local/share/nvim/site/pack/core/opt/`
  下的克隆未删，而 vim.pack 启动时的 lock-repair 机制按磁盘克隆的 HEAD/origin
  自动补写缺失条目（runtime `lua/vim/pack.lua` 的 `lock_sync`/`lock_repair`），
  故每次回退 lock 都会被写回。执行 `:lua vim.pack.del({ 'minuet-ai.nvim' })`
  同时删除克隆与条目；`docs/neovim.md` 维护节补充卸载规则，本文件
  Diffview 待办的 `vim.pack.update()` 错误指引同步修正为 `vim.pack.del`。
- 结果：通过。lock 与 HEAD 逐字节一致，无需提交；`git diff --check` 干净。
- 证据：nvim 输出 "vim.pack: Removed plugin 'minuet-ai.nvim'"；`git status`
  中 lock 不再出现；插件目录已不存在。
- 后续：无（卸载规则已入 docs/neovim.md；其他机器如遇同款残留，各自执行
  `vim.pack.del` 即可）。

## 操作记录（2026-10-07 … 2026-10-18）

```text
日期：2026-10-07
环境：darwin
操作：rmpc/MPD 入库：platforms/darwin/home/.mpdconf（osx 输出、
      ~/.local/state/mpd 运行时数据）与 platforms/darwin/home/.config/rmpc/
      config.ron（lyrics_dir=~/Music）leaf-link 管理；brew-formulae.txt 加
      mpd/rmpc；aliases.sh 加 mpu；下载 .lrc 批量补 [ti:]/[ar:] 头；新增
      docs/rmpc.md 并在 README/AGENTS 加引用。
结果：通过
证据：rmpc lyricsindex 18/18 匹配（title/artist 非空）、rmpc listall
      19 曲、scripts/doctor 与 tests/link|shell|packages 全绿。
后续：rmpc TUI 原子重写会吃掉 ~/.config/rmpc/config.ron 叶子链接
      （2026-10-07 已复现一次，./install full 恢复；同备忘节 Otty 原子写
      问题），恢复法见 docs/rmpc.md 排障节。
```

```text
日期：2026-10-08
环境：darwin
操作：yazi 原地重启入库：keymap.toml 绑 R → quit --code=99（默认键位无
      单键 R；进程无法自行重启，见 sxyazi/yazi#1757，须由外层拉起），
      aliases.sh 的 y() 改哨兵循环——退出码 99 时重刷 tinty/generate 并经
      --cwd-file 回到最后浏览目录重新拉起（重启后原显式参数丢弃；正常
      退出仍不改 shell cwd）；theming.md yazi 节与排障同步。
结果：通过
证据：tests/shell.sh 新增 test_yazi_restart_wrapper（zsh+bash：99 重启、
      cwd 恢复、generate 每次启动前重跑、退出码透传、无 cwd 文件时保留
      原参数）；隔离 tmux server 真机 smoke：R 后进程参数为
      `yazi ~/dotfiles --cwd-file=…`，R→q 往返 YRC:0；全套件（link/shell/
      packages/plugins/termux/tmux/vim）与 install --dry-run、doctor 绿。
后续：yazi 26.9.1 在 tmux pane 内启动后前数秒吞键（裸 yazi 同样复现，
      与本改动无关，输入就绪后一切正常）；macOS mktemp -t 不展开 XXXXXX
      （BSD 前缀语义），cwd 临时文件名含字面 XXXXXX 但唯一，无功能影响。
```

```text
日期：2026-10-10
环境：darwin
操作：chat-popup 六项增强（.local/chat-popup.md）：Human prompt 染
      tinty 蓝（ANSI 34=color4=base0D，随 tinty apply 自动跟随，无 tinty
      降级终端蓝；\001/\002 防 readline 折行错乱）；AI 前缀染 ANSI 33=
      color3=base0A 黄锚点（仅显示侧 printf，convo 转写保持纯文本协议，
      普通 printf 无需 \001/\002）；PgUp copy-mode 绑定曾实现后按需移除
      （tmux 3.x key table server 全局、key 名须 PPage、PageUp rc=0 静默
      无效，实测 3.5a——留档备查；弹窗内滚轮/prefix+[ 原生翻滚 scrollback
      已覆盖需求，脚本回归零 tmux 耦合）；Ctrl-D EOF 直接退出（免
      尾部复制提示，/q 保留）；read -e 输入历史（启动 history -c 防 ↑
      翻出 shell 历史、unset HISTFILE 防退出写回 bash_history，聊天不留
      本地痕迹；连续重复去重；非交互 tty 直跑自动 re-exec bash -i）；
      /tr 自动 zh↔en 与 /po 同语言润色（均一次性 aichat，按普通回复格式
      打印并更新 resp 供 /y 复制，不进 convo 转写）。banner 热键清单外移 /h 帮助命令（banner 只
      留 "(/h for help)"）。尾部复制键改读 stdin（弹窗内等价、headless
      可测）。新增 tests/chat-popup.sh（stub aichat/pbcopy + 隔离 tmux
      server 绑定断言——随 PgUp 移除一并删除；prompt 着色与 ↑/C-r 历史需
      真 tty，经 BSD script
      pty 烟测覆盖）。
结果：通过
证据：bash tests/chat-popup.sh 绿（对话/复制/转写/EOF 直退//tr //po
      prompt+convo 纯净/AI 前缀 ESC[33m 字节断言/usage//h 帮助与 banner
      外移）；
      全套件 link/shell/
      packages/plugins/termux/tmux/tmux-zen 与 install full --dry-run +
      doctor 绿；pty 烟测：prompt 含 ESC[34m 且无 \001 泄漏、↑ 召回重发、
      Ctrl-D 无尾提示直退。
后续：候选——经 ~/.config 配置自定义 /xx 一次性命令（prompt 替换类，
      /tr /po 同款机制），需要时再设计。
```

```text
日期：2026-10-11
环境：wsl（Ubuntu，复用 server profile）
操作：gh + gh-dash 安装与使用文档化。gh 二进制手动装到 ~/.local/bin/gh
      （预编译 tarball → ~/.local/opt/，软链），gh-dash 经
      `gh extension install dlvhdr/gh-dash` 安装（v4.26.1）。docs/gh-dash.md
      改名为 docs/gh.md 并重写（gh CLI + gh-dash）；docs/wsl.md 第 3/6 节补
      gh/gh-dash 例外工具条目；
      关闭 Server 工具链审计的 gh-dash 供应机制待办（采用「例外工具表记手动
      安装」方案，不做 plugin-lists/gh.txt + scripts/plugins --app gh）。
结果：通过
证据：gh version 2.102.0 (2026-09-30)；gh extension list 输出
      `gh dash dlvhdr/gh-dash v4.26.1`；which -a gh 仅 ~/.local/bin/gh
      （先前 ~/.opencode/bin/gh 冗余软链已删）。
后续：macOS 侧 gh 走 brew（brew-formulae.txt 已有），gh-dash 扩展需在 macOS
      实机 `gh extension install dlvhdr/gh-dash` 后经 gd 验证。
```

```text
日期：2026-10-12
环境：darwin
操作：Telescope 项目切换接入：新增 lua/custom/plugins/project.lua
      （DrKJeff16/project.nvim 维护 fork，vim.pack 自动安装，lock 入库），
      <leader>sp → :Telescope projects；<CR>/w 仅切 cwd（无 session
      集成），picker 内 f/s/r/b/d/n 找文件/grep/最近/浏览/删除/重命名；
      docs/neovim.md 增插件列表与「项目切换」节。
结果：通过
证据：nvim --headless 启动零报错并自动安装 project.nvim；
      :checkhealth project 全绿（setup OK、git 检测、历史文件创建，
      dotfiles 已入史）；<leader>sp 映射在位；lock diff 仅新增
      project.nvim 条目；install --dry-run 与 doctor 绿。
后续：无。
```

```text
日期：2026-10-13
环境：darwin
操作：prefix+O ocv→opencode 兜底：home/.tmux.conf 改为 run-shell 先探测
      （zsh -c "command -v ocv || command -v opencode"，非交互 .zshenv 亦
      组装 nvm/Homebrew PATH），有则 new-window 经 zsh -c exec 绝对路径
      （ocv launcher 为 #!/usr/bin/env node 需 node 上 PATH），都缺则零
      副作用不开窗；弃 zsh -ic（无 tty 污染 stderr "zle"）。tests/tmux.sh
      增 test_prefix_o_fallback_chain 契约。
结果：通过
证据：tests/tmux.sh 与 tmux-zen.sh 绿、git diff --check 干净；隔离
      server e2e：真 HOME 按键路径开新窗（cmd=node、cwd=目标 pane 路径），
      HOME+PATH 双清环境零开窗（仅剩初始 1 窗），仅 opencode 时探测返回
      /opt/homebrew/bin/opencode（exec 路径与 ocv 分支同一机制）。
后续：无。
```

```text
日期：2026-10-13
环境：darwin
操作：接入 opencode-claude-code-bridge@latest：home/.config/opencode/
      opencode.json 增顶层 plugin 数组（与 tui.json 的 tinty-theme 数组按
      官方语义合并，不互覆盖）；AGENTS.md OMO/OpenCode 节与 docs/opencode.md
      新增「Claude Code bridge 插件」说明（MCP 导入/skill 桥接/TUI 斜杠
      命令、mcp:false 选项、调试开关、ecc repair 不受影响）。
结果：通过
证据：python3 -m json.tool 经 ~/.config/opencode/opencode.json 软链校验
      通过；./install full --dry-run 与 scripts/doctor 全绿（opencode.json
      链接在位）；git diff --check 干净。
后续：重启 OpenCode 后在 TUI 斜杠面板确认 /lark-doc 等 skill 命令可补全
      （可加 OPENCODE_CLAUDE_CODE_BRIDGE_DEBUG=1 看 injected wrappers）。
```

```text
日期：2026-10-13
环境：darwin
操作：opencode.json 的 permission.external_directory 增
      "~/.claude/skills/**": "allow"——skill 兼容根 ~/.claude/skills 未
      放行，agent 读该根加载的 skill 会命中 "*": "ask" 触发授权弹窗；
      docs/opencode.md bridge 节补权限说明。
结果：通过
证据：python3 -m json.tool 校验通过；install full --dry-run 与
      scripts/doctor 绿；git diff --check 干净。
后续：重启 OpenCode 生效。
```

```text
日期：2026-10-14
环境：darwin
操作：tests/chat-popup.sh 补两条变异实验证实的覆盖缺口：(1) /q 尾部
      y/Y 复制路径（此前尾部按键只发过 n，chat-popup.sh 内联复制分支
      0% 覆盖）——断言 close... (copied) 标记与 pbcopy 字节，空回复时
      静默；(2) aichat 失败路径——stub 遇 prompt 含 boom 即 exit 1，
      覆盖主循环与 oneshot 的 [error] 输出及 set -e 下循环存活。
结果：通过
证据：bash -n + bash tests/chat-popup.sh 全绿；变异复核：尾部 == y 改
      == x、两处 [error] %s 改 BOOM %s 均由原「存活」转为「被抓」；
      git diff --check 干净（shellcheck 未装）。
后续：banner head -n 4 启发式检查（Nit）可换 banner 逐字节前缀精确
      断言；错误路径的 resp 残留语义（/y 复制到错误文本）仍未钉。
```

```text
日期：2026-10-14
环境：darwin
操作：chat-popup 更名 askai：脚本与测试 git mv（home/.tmux/scripts/
      askai.sh、tests/askai.sh，历史保留），banner 改「askai  model:」，
      .tmux.conf C-g 绑定路径与 AGENTS.md 验证链同步；历史 progress
      记录按归档规则不改写；~/.tmux/scripts/ 旧悬挂链接清除、新链接
      就位。
结果：通过
证据：bash tests/askai.sh 绿（banner 新字面量断言）；install full
      --dry-run 与 doctor 绿（askai.sh 链接 OK）；git diff --check
      干净；home/tests/AGENTS.md/docs 无 chat-popup 残留引用。
后续：运行中 tmux server 需 prefix+: source-file ~/.tmux.conf 或重启
      后新路径生效。
```

```text
日期：2026-10-14
环境：darwin
操作：ymdl 入库（YouTube/Bilibili 音频下载，rmpc 曲库配套）：新建
      manual/rmpc/ymdl bash wrapper（yt-dlp -f bestaudio/best -x 原始
      音质不重编码，--embed-metadata/--embed-thumbnail，输出模板逗号
      交替字段 %(playlist_title,channel,uploader,title)s 等注意：| 是
      默认字面量不是交替；--trim-filenames 按"整路径"计数且会截断，
      已弃用；--download-archive ~/.local/state/ymdl/ 需先 mkdir 父
      目录；失败下载的孤立封面自动清理），来源分流
      ~/Music/stream-rip/{youtube,bilibili}/，收尾 rmpc update，
      YMDL_COOKIES_FROM_BROWSER 透传会员 cookies；brew-formulae.txt
      加 yt-dlp；manual/rmpc/README.md 重构为 nemdl+ymdl 双下载器
      （含 Bilibili PCDN 海外代理不可达排障）；docs/rmpc.md 日常工作流
      加下载入口指引。
结果：部分通过
证据：YouTube e2e 绿：opus 入库 ~/Music/stream-rip/youtube/Rick
      Astley/、tags/封面内嵌、archive 增量（重跑 skip）、rmpc listall
      可见；bash -n + tests/packages.sh + install full --dry-run +
      doctor 全绿。Bilibili：提取/模板/封面全对，音频流被 mcdn PCDN
      （仅 CN 可达）+ 本机 clash 日本出口阻断（TLS SSL_ERROR_SYSCALL，
      curl 直连/代理均复现，upos CDN 可达），排障与对策记 README。
后续：Bilibili 音频流待网络侧修复后复验（clash 把 bilivideo.cn 改
      DIRECT 或等 B 站改发可达 CDN）；无 .lrc 抓取（两站无歌词源），
      歌词仍走 docs/rmpc.md 手动流程。
```

```text
日期：2026-10-15
环境：darwin
操作：① ymdl 失败诊断升级：BV14J8F6sEqN 复现 mcdn PCDN 阻断
      （音频流仅发 xy*.mcdn.bilivideo.cn:8082，元数据/封面正常），
      wrapper 增加 SSL 特征检测（UNEXPECTED_EOF_WHILE_READING/
      SSL_ERROR_SYSCALL + bilibili 来源），命中即打印指向 README
      已知问题的对策提示，孤立封面清理照常。② link 抗 Finder 噪音：
      用户浏览仓库后 home/ 出现 .DS_Store，source_entries 把
      ~/.DS_Store 当受管目标触发 check_target_conflicts 中止；
      lib-dotfiles.sh source_entries 按basename 跳过任意深度的
      .DS_Store，仓库内现存 7 个已删，tests/link.sh 新增
      test_ds_store_is_ignored（顶层+嵌套+用户已有 ~/.DS_Store
      三态断言）。
结果：通过
证据：诊断输出（mcdn host + 10×SSL EOF）；ymdl 对 BV14J8F6sEqN
      打印对策提示；tests/link.sh 含新用例全绿；全套件（link/shell/
      packages/plugins/termux/tmux/tmux-zen/askai）+ install full
      --dry-run + doctor + git diff --check 全绿。
后续：PCDN 阻断本体属网络侧（clash 日本出口 + CN-only PCDN 节点），
      待用户在 clash 加 bilivideo.cn DIRECT 规则或 B 站改发 upos
      CDN 后复验；YouTube 路径不受影响。
```

```text
日期：2026-10-15
环境：darwin
操作：tmux 窗口换号/位移键位。① prefix+. 重定义：目标号被占不报错、不
      交换——先 park 到 :999（renumber-windows 收敛到末尾）再
      move-window -b 插到目标窗口之前，精确落位 n、其余窗口顺位补号
      （-b 是"紧邻目标之前"语义，左侧邻位是 no-op、左侧远处只贴前一格，
      park 保证恒从右侧插入；3.5a 隔离 server 逐条实测）；号空缺（超界）
      则直接 move-window 收敛到末尾；焦点随窗口走。② prefix+S-Left/
      S-Right：当前窗口左/右移一位，swap -d 让焦点随窗口走（无 -d 焦点
      留在原槽位，实测确认），首/末窗口守卫防 -1/+1 环绕（实测会环绕）；
      run 绑定参数触发时做格式展开，#{window_index} 必须 ## 双写留给
      内层 tmux 逐窗口展开。③ tests/tmux.sh 加两条静态契约
      （test_prefix_dot_renumber_binding / test_relative_shift_bindings）；
      新增 tests/tmux-window-move.sh 运行时测试（zen 模式：隔离 server，
      从 conf 提取真实绑定串驱动，断言占位落位/顺位补号/超界收敛/自指
      稳定/焦点跟随/边界不环绕）；AGENTS.md 验证清单加该测试。
结果：通过
证据：bash tests/tmux-window-move.sh / tmux.sh / tmux-zen.sh 绿；全套件
      （link/shell/packages/plugins/termux/tmux/tmux-zen/tmux-window-move/
      askai）+ install full --dry-run + doctor + git diff --check 全绿；
      活跃 server source-file 重载后 list-keys 确认三键就位。
后续：无
```

```text
日期：2026-10-15
环境：darwin
操作：修复 prefix+. 换号键 "can't find window: %%"。根因：command-prompt
      模板占位符语义——%% 只替换首个出现、%1 才全替换（man 原文），原
      模板三处 %% 仅 grep 里那处拿到数字，两处 move-window 收到字面 %%。
      测试漏网原因：提取路径自行替换占位符，绕过了 command-prompt 替换
      层。修复：① 模板三处 %% → %1（conf 注释记录该语义）；②
      tests/tmux.sh 静态契约加禁用 %% / 至少两处 %1 守卫；③
      tests/tmux-window-move.sh 新增 pty 端到端（script(1) 附着真实客户端
      按键驱动 prefix+. → 提示符 → 提交，断言拼接落位）：pty 驱动三个
      实测陷阱——先到的字节被 canonical 行规程吃 \r、与 prefix 同批的
      正文被提示符接管输入时丢弃（须分批 0.3s 间隔）、按键丢失 attach
      不退（后台 + 10s 看门狗）；script 语法 BSD/util-linux 探测，缺失
      跳过。用旧 %% 模板回归验证 e2e 确实失败（布局不变）。
结果：通过
证据：bash tests/tmux-window-move.sh（含 e2e）/ tmux.sh 绿；旧 %% 模板
      下 e2e 场景布局不变（bug 复现）；全套件 + git diff --check 绿；
      活跃 server 重载后 list-keys 确认模板已是 %1。
后续：无
```

```text
日期：2026-10-15
环境：darwin
操作：按用户要求移除 tests/tmux-window-move.sh（提取式运行时断言与 pty
      端到端覆盖随之放弃——command-prompt %1 替换链路失去 e2e 守卫，静态
      契约（tests/tmux.sh 禁 %%、要求 %1）仍在）。AGENTS.md 验证清单与
      .tmux.conf 注释中的引用同步回退。
结果：通过
证据：bash tests/tmux.sh / tmux-zen.sh 绿；AGENTS.md、.tmux.conf 无残留
      tmux-window-move 引用（progress.md 历史记录除外）。
 后续：无
```

```text
日期：2026-10-15
环境：darwin
操作：① treesitter 安装清单加 jsdoc parser；用户查询扩展注入——
      queries/ecma/injections.scm（// 与 /* */ 注释含 @tag 时注入
      jsdoc）、queries/html_tags/injections.scm（<!-- --> 同理，vue/
      html 经 html_tags 继承一并覆盖）。
      ② queries/jsdoc/highlights.scm 整体替换 runtime 查询（无 extends
      即接管）：tag_name → @keyword.jsdoc，init.lua 按主题 Statement
      色定义为非粗（去除 Keyword→Statement 的 bold 泄漏），FocusGained
      随 tinty 换主题重放。
      ③ todo-comments：TSDIRECTIVE（alt=ts-expect-error 等，canonical
      名做组名）整词补齐 @ts-* 高亮——\v 正则关键词含裸 @ 会炸且
      pcall 吞错、wide 风格 finish+1 行尾越界毁全 buffer，故 alt 不带
      @ + 模式自带 [@] 前缀组 + keyword=bg 精确 span；TodoBgTSDIRECTIVE
      在延迟 colors() 前重定义为前景红，豁免大写关键词的色块风格。
结果：通过
证据：headless nvim 实测 6 种注释形态（/** */、//、/* */、<!-- -->、
      @param、@ts-expect-error）capture=keyword.jsdoc 无旧捕获泄漏；
      todo extmark 精确 span（TODO 青绿底块加粗、@ts-* 前景红非粗、
      行尾关键词不越界）；install full --dry-run + doctor 通过。
后续：queries/jsdoc/highlights.scm 为 runtime 查询的 fork，插件升级时
      需人工比对同步；本记录待与 rmpc/.DS_Store 流的 progress.md 改动
      一并提交。
```

```text
日期：2026-10-15
环境：darwin
操作：opencode TUI 时间戳显示落地：自研本地插件
      home/.config/opencode/tui-plugins/timestamps.tsx（id
      riosky.timestamps）注册 sidebar_content（操作时间线，新到旧，
      user/thinking/response/tool 纯文字标签，主题色区分，默认折叠，
      maxRows 15）与 session_prompt_right（dim "user · ai" 时间对）两个
      slot；时钟当天 HH:MM:SS、跨天 MM-DD HH:MM；message.updated /
      message.part.updated 事件 + 5s 自愈轮询驱动重渲染。
      先用第三方 spec（github:gmammolo/opencode-timestamps、
      @aii4all/opencode-show-timestamps）验证可行性后弃用：@latest/
      github: spec 每次启动走 npm/git 网络解析，慢路由卡启动（用户实测
      launch 挂起）；github: 能装不能载（加载 pass 解析不出入口）；
      aii4all 的 pkg/tui 子路径 spec 是非法包名，安装静默失败。已清
      ~/.cache/opencode/packages 对应目录与 plugin-meta.json 残留条目。
      TSX 运行时依赖一次性装进 ~/.config/opencode/node_modules
      （solid-js/@opentui/core/@opentui/solid，运行时产物不入库）。
      AGENTS.md OMO 节、docs/opencode.md「时间戳显示插件」同步改写
      （含远程 spec 教训）。插件加载确认后修 prompt 对配色：opentui
      <text> 无 dim prop（静默忽略落回默认白），改用
      api.theme.current.textMuted（与输入框 footer provider 标签同色，
      参照 v1.18.26 prompt/index.tsx fadeColor(textMuted, 1) 的稳态）。
结果：通过
证据：python3 -m json.tool 校验 tui.json 通过；./install full
      --dry-run 与 scripts/doctor 全绿（timestamps.tsx 叶子链接由
      link 建立）；npm install 102 包成功；plugin-meta.json 残留
      aii4all 条目已 prune。重启后 plugin-meta 出现 riosky.timestamps
      条目、侧栏 Timestamps 区块与 prompt 时间对可见。
后续：次日正式启用前按用户要求 git stash 整体存档（wip(opencode):
      riosky.timestamps TUI plugin）：tui.json 撤下 spec、HOME 侧叶子链接
      已摘、plugin-meta 再 prune riosky.timestamps 条目；node_modules
      依赖保留在 ~/.config/opencode。恢复 = stash pop + scripts.link +
      tui.json plugin 数组重加 ["./tui-plugins/timestamps.tsx",
      {"maxRows": 15}]。AGENTS.md 精简改版后不再记应用细节；应用文档按
      用户要求不写（仅 docs/todo.md 备忘几行）；opencode 原生支持全消息
      时间戳（issue #41589）后可考虑退役。
```

```text
日期：2026-10-16
环境：darwin
操作：Neovim 片段补全启用：uncomment init.lua LuaSnip 节预留的
      friendly-snippets 两行（vim.pack.add + from_vscode.lazy_load）。
      其 global.json 跨 filetype 提供 date（YYYY-MM-DD）/datetime/time 等
      日期片段（$CURRENT_* 变量展开时取值），blink 菜单 <C-y> 展开即插入
      今日日期；经评估未新增自定义片段模块（内置 date 前缀已满足需求）。
      docs/neovim.md 增「片段（friendly-snippets）」一节。
结果：通过
证据：nvim --headless 首启克隆 friendly-snippets（首次尝试 transient
      git config 锁失败且目录自清，重试成功）；nvim-pack-lock.json 新增
      friendly-snippets 条目（rev b4d01b0，git diff 仅此一条）；headless
      校验 setf markdown 后 get_snippets('all') 含 trig=date，
      snip_expand 输出与 os.date('%Y-%m-%d') 同值（2026-10-16）、markdown
      片段 76 个；scripts/doctor 通过；git diff --check 干净；
      tests/{link,shell,packages,plugins,termux}.sh 与 tmux/tmux-zen/
      askai 测试全绿。
后续：server/Termux 机器各自首启 nvim 时克隆该插件（安装状态按机器隔离）；
      若上游 global.json 的 date 格式变化，再考虑自定义 LuaSnip 片段覆盖。
```

```text
日期：2026-10-16
环境：darwin
操作：swansay/swanthink 入库：aliases.sh 新增两个 command -v 守卫别名，
      经 -f 直接指向 $DOTFILES_ROOT/manual/cowsay/swan.cow（manual/ 不
      参与 link/unlink/doctor），不拷贝、不设 COWPATH；manual/cowsay/
      README.md 重写——移除 ~/.cows + COWPATH 方案，改为别名即用，并记录
      为何不装进 cowsay 默认 cow 目录（/opt/homebrew/share/cowsay/cows/
      是 Cellar 符号链接，拷入文件随 brew upgrade/reinstall 丢失）。
结果：通过
证据：cowsay/cowthink -f manual/cowsay/swan.cow 直渲正常；zsh/bash 经
      load.{zsh,bash} source 后 swansay 输出天鹅气泡；zsh -n aliases.sh；
      git diff --check 干净；tests/shell.sh（含 scripts/shell 主机路径
      grep）全绿。
后续：无。
```

```text
日期：2026-10-16
环境：darwin
操作：swanhonk 入库：新增 manual/cowsay/swanhonk.cow（swan.cow 自制变体，
      闭合喙 _ 张开为 <<，朝气泡 honk 姿态，仍纯 / 线条零转义）；
      aliases.sh 增 swanhonk 别名（-f 直指仓库文件，守卫/注释同步三个
      别名）；manual/cowsay/README.md 改为双 cowfile 文档（新增变体说明、
      swanhonk 用法与预览，修正 swansay 预览缩进）。
结果：通过
证据：cowsay -f manual/cowsay/swanhonk.cow "HONK!" 渲染 <<o) 喙形正常，
      输出与 README 预览一致（三个别名逐一比对）；zsh -n aliases.sh；
      git diff --check 干净；tests/shell.sh 全绿。
后续：无。
```

```text
日期：2026-10-18
环境：darwin
操作：状态栏迁移到 tmux-power（vendored，旧 @tp_* 体系完全解耦）：
      vendored
      ~/.tmux/scripts/tmux-power.tmux（wfxr/tmux-power @ d69c4d7，正文
      逐字，MIT 原文入 docs/third-party/tmux-power-MIT.md，README 第三方
      索引同步），不走 TPM——.tmux.conf 在 TPM 之前 run 加载（须先于
      tmux-battery 的令牌插值）；删除旧状态栏 conf 两个与 status-line.sh；新增 uptime.sh（纯文本段，移植原 uptime 逻辑，
      TMUX_UPTIME_PROC/BOOTTIME 钩子保留）；hooks/tmux.sh 改渲染
      tmux-power-colors.conf（@tmux_power_theme+g0..g4 = base0A/00..03/
      05，热加载链 = source → 重跑 tmux-power → battery → prefix-
      highlight 重插值，并 rm 旧 tmux-status-colors.conf）；布局段左 =
      #S+pane_current_command、右 = 电池令牌/uptime/日期/时刻（宽度门控
      移除，status-right-length 左截断兜底）；加 tmux-plugins/
      tmux-prefix-highlight（plugin-lists 同步）；.tmux.conf frappe 常量
      兜底 + if-shell source tinty 产物；docs/theming.md 重写 tmux 三节
      （接线/色槽与布局/vendor 维护）与排障、布局表、README。
结果：通过
证据：全套件 link/shell/packages/plugins/termux/tmux/tmux-zen/askai/vim
      绿；install full --dry-run + doctor 绿（实链后复跑）；bash -n/sh -n
      新脚本；vendored 正文 diff 零差异；实机 tinty apply latte↔frappe
      热变色实测（@tmux_power_theme #df8e1d↔#e5c890，status-left/right/
      window-format 全部重建，电池与 prefix 令牌插值在位）；旧
      tmux-status-colors.conf 被 hook 清理；本机 stale checkout
      ~/.tmux/plugins/tmux-power 与 ~/.tmux/colors 链接已清。
后续：浅色 scheme 锚点块为近白字黄底（对比 ~2.3:1，接受原生设计）；若
      不接受，vendor 文件已自管，可自行加 @tmux_power_accent_fg 补丁
      （luma 规则参考 delta hook，见 docs/theming.md）。
```

```text
日期：2026-10-18
环境：darwin
操作：prefix 指示改回「最左 tab 变暗」：移除 tmux-prefix-highlight
      （.tmux.conf @plugin、plugin-lists/tmux.txt、hooks/tmux.sh 热加载
      链与本机 clone 全删）；vendored tmux-power.tmux 打第一处正文补丁
      [PATCH]——build_left_status 首个非空左段（会话块）在 client_prefix
      时反色为前景块（bg=$G4 fg=$G0 bold），段后箭头 fg 同拍翻 $G4
      （否则 prefix 时变色块旁留下 prev_bg 错色楔子），prev_first 逻辑
      覆盖单段收尾箭头与首段为空顺延场景；文件头「与上游差异」改记补丁
      与重打流程，theming.md 的 prefix 条目与 vendor 维护节同步。
结果：通过
证据：全套件 link/shell/packages/plugins/termux/tmux/tmux-zen/askai/vim
      绿、doctor 绿、git diff --check 干净、bash -n 两个脚本；实机
      status-left 首块与箭头均含 #{?client_prefix,...} 条件且
      prefix_highlight 零残留（live server 上陈旧
      @tmux_power_prefix_highlight_pos 需 tmux set -gu 清掉，set -u
      不带 -g 对 user option 无效——实测）；tinty apply 热加载后条件块
      仍位、电池令牌在位（链 = source → tmux-power → battery）。
后续：无。
```

```text
日期：2026-10-18
环境：darwin
操作：修复 prefix 反色条件块泄漏字面文本：tmux 的 #{?...} 分支以逗号
      分隔且不跟踪 #[...] 嵌套，分支内带逗号的样式码（#[fg=x,bg=y,bold]）
      会从首个逗号截断、把 "bg=#4c4f69,bold]," 泄漏为可见文本（3.5a 实测
      display -p 探针复现）；vendored tmux-power 的 [PATCH] 段改为经
      style_codes 辅助把逗号样式拆成无逗号独立码（#[fg=x]#[bg=y]#[bold]），
      箭头条件分支同款处理，文件头补丁说明改记 2 处 [PATCH] 与逗号约束；
      theming.md prefix 条目补约束说明；tests/tmux.sh 新增
      test_no_comma_style_inside_conditional 回归（扫描 vendor 文件含
      client_prefix 行不得出现逗号样式码）。
结果：通过
证据：display -p 实测：带逗号分支输出泄漏片段 bg=#4c4f69,bold]A，无逗号
      分支输出干净样式码+内容；实机 reload 后 status-left 两个条件分支
      均为独立码、leak check 0；tinty apply 热加载后仍干净；全套件
      link/shell/packages/plugins/termux/tmux/tmux-zen/askai/vim 绿、
      doctor 绿、git diff --check 干净。
后续：无。
```

```text
日期：2026-10-18
环境：darwin
操作：窗口 tab 并入右侧海拔语言：vendored tmux-power 第 3 处 [PATCH]——
      configure_ui_styles 的 window-status-format 改 inactive=G1（同
      w/x 段）、window-status-current-format 改 active=G2（同 y 段），
      字色随这些段的 theme 色，入/出箭头 fg 同步；文件头补丁说明、
      theming.md 槽位映射与维护节同步。
结果：通过
证据：实机 reload 与 tinty apply 后 window-status-format
      =bg=#2e383c(G1)、current=bg=#414b50(G2) 均随调色板；tests/tmux、
      tmux-zen、doctor 绿，git diff --check 干净。
后续：无。
```

```text
日期：2026-10-18
环境：darwin
操作：vendored tmux-power 与上游对齐：diff 上游 d69c4d7 后发现正文混有
      4 处偏好编辑（arrow icons E0B0/E0B2→E0B8/E0BA、left_a/left_b、
      right_x/y/z 段默认、right_z_style bold——部分是 vendor 前在
      ~/.tmux/plugins 检出里的本地改动被带入）；以 raw 上游重建正文，
      只重打 3 处 [PATCH]，偏好全部上移到 .tmux.conf 选项层
      （@tmux_power_{right,left}_arrow_icon、@tmux_power_right_z_style
      bold，其余段默认本就被 conf 覆盖）；文件头与 theming.md 补规则
      「偏好一律走 @tmux_power_* 选项，正文只允许 [PATCH]」。
结果：通过
证据：对齐 diff 仅剩头部 + 3 个 [PATCH] 区域（3,25d2/115,127d91/
      129,130c93,94/144,148c108/150d109/152,157c111/163,169c117/
      208,212c156,157）；字形字节 od 校验 E0B8/E0BA；实机 reload 与
      tinty apply 后箭头/时刻 bold/prefix 反色/窗口 tab 均不变；全套件
      link/shell/packages/plugins/termux/tmux/tmux-zen/askai/vim 绿、
      doctor 绿、git diff --check 干净。
后续：教训——perl -0pi 插非 ASCII 会双重编码损坏整个文件（已用
      git show HEAD 重建 + 重放编辑恢复，字形改用 python3 显式 UTF-8
      插入）；插字形类行一律避免 perl in-place。
```

```text
日期：2026-10-18
环境：darwin
操作：状态栏布局微调：电池段移到 left_b（会话块右侧），right_w 清空，
      right 侧剩 uptime/日期/时刻；窗口 tab 去粗体
      （@tmux_power_window_{current,last,activity}_style 显式空）；
      .tmux.conf 布局注释与 theming.md 布局段描述同步。
结果：通过
证据：tmux source-file 后 status-left 含电池 #() 插值、status-right
      无电池段；git diff --check 干净；tests/tmux、tmux-zen 绿。
后续：无。
```

```text
日期：2026-10-18
环境：darwin
操作：窗口 tab 去活动标志：vendored tmux-power configure_ui_styles 的
      window-status(-current)-format 中 #F 全量标志缩为
      #{?window_bell_flag,!,}#{?window_zoomed_flag,Z,}（去当前窗口 *，
      保留 bell ! 与 zoomed Z；active 已由背景海拔区分），[PATCH]
      注释与文件头补丁说明同步。
结果：通过
证据：throwaway server（-f /dev/null）双 pane resize-pane -Z 后
      window_flags=*Z、#{?window_zoomed_flag,Z,} 渲染 Z；实机重跑
      tmux-power 后两格式均含条件标志、无 #F；tests/tmux、tmux-zen
      绿，git diff --check 干净。
后续：无。
```

## 操作记录（2026-10-21 … 2026-11-04）

```text
日期：2026-10-21
环境：darwin
操作：ymdl Bilibili 收藏夹/歌单（medialist）支持验证与补齐：调研确认
      yt-dlp 2026.08.19 原生支持 bilibili.com/medialist/detail/ml*（
      BilibiliFavoritesList 提取器，目录取 API 返回的收藏夹真实标题，
      落盘 bilibili/<收藏夹>/上传者 - 标题），ymdl 现状即可下载；补两处
      缺口——失败诊断新增第二类识别（private favorites list|login to
      access|premium member 等 → 提示 YMDL_COOKIES_FROM_BROWSER 透传
      cookies），README 补 URL 形态示例（medialist 收藏夹）。
结果：通过
证据：bash -n ymdl 绿；ymdl --dry-run ml2487993690 枚举 21 items；
      等价参数 + --playlist-items 1 真实下载落盘
      ~/Music/stream-rip/bilibili/★Playlist/太空赫兹 - 1991 莫斯科郊外
      ….m4a（35MiB/38.5min AAC），ffprobe 确认 title/artist tags 与
      mjpeg 封面内嵌、无孤立 jpg，archive 记录 bilibili BV198411e7iP
      （后续整单重跑自动跳过该条）。
后续：用户可整单 ymdl <medialist url> 增量拉齐剩余 20 条（含 PCDN
      风险条目按 README「已知问题」对策处理）。
```

```text
日期：2026-10-24
环境：darwin
操作：accent 锚点槽位可配置：单一真源
      <config>/tinted-theming/tinty/accent-slot（08..0F，缺省 0A 黄、产物
      逐字节回归），theme 函数（aliases.sh，alias→函数）提供 theme current
      / theme accent <槽位|别名>；generate/tmux hook/lightline/opencode
      插件接入 {{accent}}，切换 = 写槽位 → tinty apply 当前 scheme → 刷
      generate。catppuccin 语义黄（语法/warning/图标）与无 tinty 兜底不跟。
结果：通过
证据：新增 tests/tinty.sh 并注册进 AGENTS.md（generate/hook/插件断言 +
      显式 0A 与缺失逐字节一致）；tests/shell.sh test_theme_accent；
      tests/vim.sh 独立 HOME 三态；评审修复 prune 前缀误伤（tango vs
      tango-adapted，变异验证）；全套件绿；真机 everforest 切 base0b
      各锚点面落 #a7c080。
后续：关键教训——tinty apply 会清空数据目录根下普通文件，accent-slot
      初版放 <data>/ 被 apply 删除，改放 config 目录；已用中 shell 需重启
      拿新 theme 函数，运行中 opencode 需重启加载新插件。
```

```text
日期：2026-10-24
环境：darwin
操作：内置键盘 Karabiner 对齐 vial keymap.toml + 键盘键位体系归位
      manual/keyboards/。① gen.py 数据源 miryoku-refactor.vil（git rm）
      → keymap.toml，翻译升级：OSM→sticky_modifier、KC_MS_*/WH_*/
      BTN*→mouse_key/pointing_button（L4 完整鼠标层）、L5 媒体层有意
      不复刻；内置专属 BUILTIN_OVERRIDES（L2 W/T=⌃←/⌃→ Space 切换）、
      kitty 补链收窄为 APP_OVERRIDES（仅 L2 E/R→⌃⌥p/n 供 tmux 切窗）；
      删手写 homerow combos（生成 sticky 版取代）与 a/l→⌘ 规则
      （base 层 ⌘ 仅经层获得，与 Vial 一致）。② manual/vial 删嵌套
      .git 纳入受管（历史在 github.com/happy-riosky/vial），移除
      archive/plans/reference/record.md/vial .gitignore，忽略规则上移
      根 .gitignore，.vil 迁 outputs/；sync-vil.py 库函数内联 build.py
      后删除；rollback-manifest.txt 删除（git show 279b8f4 可取）；
      rules.sh/gen.py 路径深度 2→3；docs/README.md 补「键盘键位」索引。
结果：通过
证据：gen.py 重跑 asset 零变化、karabiner lint ok、rules.sh 6/6；
      vial build.py 三键盘与 TOML 一致、flash --list 正常、
      py_compile 绿；install --dry-run/doctor/git diff --check/
      tests/link|shell 全绿。
后续：实机手感：L4 mouse_key 速度常量（MOUSE_MOVE/WHEEL）与 sticky
      修饰适应；Devices 保持 Logitech 鼠标启用（sticky 需鼠标点击释放）。
```

```text
日期：2026-10-26
环境：darwin
操作：tinty-theme.js 的 secondary 钉回 base0A（不跟 accent 槽）。起因：
      theme accent 切换后 build agent 徽标变色——agent 徽标两条路（config
      "secondary" 引用、categorical 首位取 secondary hue）都落在 secondary
      键。钉黄后标识面（build 徽标/附件徽标块）恒 scheme 黄，交互面
      （accent/markdown/plan 徽标）照跟。用户 config 不动。
结果：通过
证据：tests/tinty.sh 新增 test_opencode_build_theme；全套件绿；一次性
      清理 ~/.config/opencode/themes/tinty-*.json 约 100 个（1.18.26 开机
      discover 预载磁盘主题，同 name 内容更新有启动竞态，删后全新注册）。
后续：重启 opencode 生效；theme accent 切换时验证 build 恒黄、plan 跟随。
```

```text
日期：2026-10-26
环境：darwin
操作：markdown callout 块编辑落地：新增 lua/custom/plugins/markdown.lua
      （纯 Lua 零依赖，所有 markdown buffer 生效），visual <leader>mc 单入口
      ——非 callout 选区弹 15 类型选择器（vim.ui.select → 已配置的
      telescope-ui-select），首行上提为 [!type] 后标题 + 其余行 "> " 前缀
      （空行变 ">"，空首行退化无标题且空行保留为正文行、往返不丢行）；
      已是 callout 时变 remove（剥前缀，标题降级回正文首行）/改类型（仅重写
      [!old]→[!new]，保留标题），wrap→unwrap 往返无损；变换后重选新范围可
      连续操作，单次 set_lines = 单次 undo。标题策略经调研定案：渲染侧行为
      确认为 render-markdown 上游默认（本仓库仅配 checkbox；stub 行 =
      quote.lua 的 rendered 串），custom_handlers 按语言 key 无法局部覆盖、
      extmark 不能删行，"GitHub 无标题源码 + 渲染上提首行"不可行；改为
      生成侧首行上提，nvim/Obsidian 原生以类型色渲染图标+标题，GitHub 把
      marker 行尾随文本折进正文（内容不丢，查证 mdformat-gfm-alerts /
      MarkdownTools），三方最优交集。init.lua which-key spec 加 <leader>m
      组（v 模式，原空闲）；文档：nvim-markdown.md 加「三、Callout 块编辑」
      节（原三四顺延为四五）+ README/neovim.md 索引行同步；nvim 配置为逐
      文件软链接，新文件经 ./install full 落链接。
结果：通过
证据：nvim --headless --clean -l 冒烟脚本全绿（wrap 首行上提/空首行退化
      且保留空行/单行选区、unwrap 纯函数、transform 三 action 的 buffer
      e2e 及 wrap→retype→unwrap 往返还原原始三行、无标题 unwrap 不产生
      空首行）；真实配置 headless：markdown buffer x 模式 <leader>mc bufmap
      在位（desc 断言）+ markdown-callout augroup 恰 1 条；
      nvim-pack-lock.json 零变化（无新插件）；install full --dry-run 与
      实链、doctor 绿；git diff --check 干净；全套件 link/shell/packages/
      plugins/termux/tmux/tmux-zen/askai/tinty/vim 绿。
后续：stylua 本机未装（brew install stylua 后可跑 --check 复核格式，
      本次按 .stylua.toml 手工对齐）；interactive 选择器路径（telescope
      浮窗）未自动化覆盖，依赖真实 UI 手测。
```

```text
日期：2026-10-26
环境：darwin
操作：aerospace 键位重排落地：alt-shift-n/p 接管 move-node-to-monitor
      （原 ctrl-cmd-n/p）、alt-shift-down 送窗口进空工作区、alt-shift-up
      osascript 开托盘菜单、alt-f=fullscreen 与 alt-shift-f=floating 互换、
      删 G/N/P 工作区并恢复 I/U（附缺失字母注释）、删
      workspace-to-monitor-force-assignment 改走官方手动流；新增
      docs/aerospace.md 使用指南（基础键位/自定义配置/跨显示器章节）并挂
      README/macos.md 索引。
结果：通过
证据：aerospace reload-config 无报错；config --get 逐键验证；
      list-workspaces 确认 G/N/P 消失、I/U 创建；git diff --check 干净
后续：alt-shift-up 托盘菜单点击依赖 AeroSpace 的辅助功能权限（未勾选时
      静默失败）；force-assignment 回退数组方案备而未用在 aerospace.md
```

```text
日期：2026-10-26
环境：darwin
操作：yazi Tab spot 表通用化并加 Realpath 行：line-count.yazi 重命名/
      重写为 file-info.yazi（Base 节加 Size 人读行、symlink 加 Realpath
      行——link_to 相对目标按符号链接父目录拼接并词法归一（一层解析，
      非 realpath 递归），Cha.is_orphan 标 "(broken)" 红色；wc Counts 节
      改为插件内按 mime 门控（text/* 与 json/ndjson/js/ini，集合与原
      spotter 注册一致），wc 路径参数由未入档的 file.path 改 file.url）；
      yazi.toml 两规则并为 mime="*" 接管全部文件的 Tab spot 表。
结果：通过
证据：tests/yazi.lua 经 nvim -l 全绿（新增：绝对/相对/归一 realpath、
      broken 标记、非文本无 Counts 且 wc 不跑、目录无 Size、人读 Size）；
      install full --dry-run、scripts/doctor、git diff --check 干净。
后续：链式符号链接只解析一层（link_to），如需递归 realpath 再议；
      catch-all 覆盖内置 spotter（无内置 mime 专属 spotter 受影响）。
```

```text
日期：2026-10-28
环境：darwin
操作：yazi shift-o（open --interactive）下拉加 Browser 项：
      yazi.toml 新 opener browser（for = "macos"，run 调
      home/.config/yazi/scripts/open-browser.sh %s）并挂入 text/* 与
      url="*" 两规则的 use 列表（HTML 归 text/*，PDF 等未匹配归
      catch-all；image/*、folder 不加）。脚本经 NSWorkspace
      URLForApplicationToOpenURL("https:")（AppKit，非 Foundation）
      解析默认浏览器 bundle id 后 open -b 打开——裸 open 走文件类型
      关联而非默认浏览器。
结果：通过
证据：JXA 解析返回 com.microsoft.edgemac；脚本真机打开 plain.html
      与含空格文件名（exit 0，Edge file:// 标签页）；tomllib 解析
      yazi.toml 通过；install --dry-run、doctor（open-browser.sh
      新链接 OK）与全套件（link/shell/packages/plugins/termux/
      tmux/tmux-zen/askai/tinty/vim/yazi.lua）+ git diff --check 绿。
后续：WSL/Termux 下拉不出现该项（for = macos）；SVG 属 image/* 无
      此项，需要再挂。
```

```text
日期：2026-11-02
环境：darwin
操作：zen 模式边框亮两条修复：status_bg 改为按 tmux 3.5a status.c 语义
      取状态栏有效 bg——legacy status-bg（弃用项）非 default 时覆盖
      status-style 的 bg，default/terminal 才落到 style 解析。根因：
      vendored tmux-power（tinty 驱动）只设 status-bg（live 实测
      #fdf6e3），status-style 停在默认 bg=green，旧逻辑只读 style 把
      无缝边框染成 fg=green,bg=green 两条绿条，且 @zen-painted-bg 缓存
      green 使 retheme 比对相等永不纠正。附带：seamless_paint 与
      retheme 重染路径对 bg=terminal 同样跳过（terminal 作 fg 渲染为
      终端默认前景会亮线）；头注释同步更新。
结果：通过
证据：tests/tmux-zen.sh 新增回归（set -g status-bg '#aabbcc' →
      retheme force 断言染 #aabbcc 且缓存跟随；set -u 回退断言染
      status-style #232634）；bash tests/tmux-zen.sh 与 tests/tmux.sh
      全绿；live 只读探测 status_bg 输出 #fdf6e3（修复前为 green）；
      bash -n、git diff --check 干净。
后续：无（用户真机 prefix+Z 验证无缝观感即可）。
```

```text
日期：2026-11-03
环境：darwin
操作：yazi md 预览 frontmatter 长行右缘截断修复：根因是
      piper.yazi M.format 文本分支的 ui.Text 未调 :wrap()——
      [preview] wrap 只作用于内置预览器（code.lua 走核心
      ya.preview_code），自定义插件经 ya.preview_widget 渲染的
      widget 不继承；bat 不折行（--terminal-width 无效），glow 正文
      恰因 -w=$w 预折才正常，「长行消失在右缘」即无 wrap 截断（bat
      0.25 输出实际带尾换行，xxd 验证，非 newline bug）。补丁：
      :area(job.area) 后追加 :wrap(ui.Wrap.YES)（与 fail() 错误路径
      同款，显示宽度感知，CJK 安全）；piper README 由「逐字节取自
      上游」改为记录该本地补丁及重 pin 时的重打说明（上游 main
      2026-11-03 仍无此行为）。
结果：通过
证据：tests/yazi.lua 新增 piper M.format 断言（recording chainable：
      area 后 wrap(ui.Wrap.YES)、tab 按 rt.preview.tab_size 展开），
      nvim -l tests/yazi.lua 绿；install --dry-run、doctor 与全套件
      （link/shell/packages/plugins/termux/tmux/tmux-zen/askai/tinty）
      + git diff --check 绿。
后续：用户真机 `y` 预览长标题（含 CJK）md 验证折行；上游若支持
      wrap 参数后可弃补丁回归纯 pin。
```

```text
日期：2026-11-04
环境：darwin
操作：上条 piper 本地 wrap 补丁弃用，改走官方零补丁路径：md-preview.sh
      的 bat 调用加 --wrap=character（0.24+ 官方折行，按 $w 显示宽度，
      CJK 安全，实测 40 列下每折行恰 40 cell），与 glow -w=$w 同为
      输出端折行；piper main.lua 恢复与 pin 58c4f4e2 逐字节一致
      （README 复原并留注：自定义预览 widget 不继承 [preview] wrap，
      上游 piper 截至 2026-11-04 无 wrap 支持、yazi 稳定 26.9.1 与
      nightly Unreleased 亦无相关变更）；tests/yazi.lua 撤 piper
      用例。
结果：通过
证据：CLICOLOR_FORCE=1 md-preview.sh 60 下长 CJK title 折行后逐行
      显示宽度 ≤ 60（python 剥 ANSI 后按 east_asian_width 计量）；
      md-preview.sh 与上游 pin 字节一致（git diff 空）；nvim -l
      tests/yazi.lua、bash -n、shellcheck、install --dry-run、
      doctor 与全套件（link/shell/packages/plugins/termux/tmux/
      tmux-zen/askai/tinty/vim）+ git diff --check 绿。
后续：用户真机 `y` 重启预览验证；bat 依赖 ≥ 0.24，server/Debian apt
      若引旧版 bat（如 0.22）需 feature 守卫或新源（见 todo.md bat 条）。
```

```text
日期：2026-11-04（二）
环境：darwin
操作：yazi Tab spot 表 Realpath 长值折行：ui.Table 单元格无 wrap（wrap
      仅 ui.Text 预览 widget 特性，上游 preset spotter 同为定宽
      w=60/Length(14)+Fill(1) 且只放短值故未暴露）。file-info.yazi
      （本地自有插件）加 dwidth/wrap_value（纯 Lua UTF-8 解码 + 东亚
      宽字符计 2 cell；贪心填满 46 cell 值列，优先在行后半段的 "/"
      后断行保持路径分段，超长段按字符边界硬切），Realpath 行改为
      多行输出：首行带标签、续行空标签，orphan 红样式逐行施加；
      表几何常量化（TABLE_W/LABEL_W）与 M:spot 的 ui.Pos/widths 同步。
结果：通过
证据：tests/yazi.lua 新增：ASCII 长路径断言在
      "/very-long-path/segment-two/segment-three/" 处断行、CJK
      「/」+30 宽字符按 45+16 cell 两行、broken 标记随末段折行；
      相对路径归一用例改为续行拼回断言（原全串单行断言因 51 cell
      合法折行而更新）；nvim -l tests/yazi.lua 绿；install
      --dry-run、doctor 与全套件 + git diff --check 绿。
后续：用户真机 Tab 长目标 symlink 验证（如指向仓库内深路径的链接）；
      终端窄于 60 时 yazi 收紧表宽但断行仍按 46 计（与上游 preset
      同一固定几何假设），可接受。
```

## 活跃待办快照（原 docs/todo.md，停用于 2026-11-04）

### 1. 活跃待办

#### Neovim AI 补全

- [ ] 接入 GitHub Copilot ghost text（已有订阅）：`vim.pack.add { gh 'github/copilot.vim' }`
      + `:Copilot setup`（需 Node.js），Tab 接受建议；与 blink `preset = 'default'`
      （`<C-y>` 接受）无按键冲突。
- [ ] 可选：从 stash 恢复 minuet/DeepSeek FIM 作手动后备（`<A-y>` 触发；恢复时需把
      minuet 移出 blink `default` sources，避免与 Copilot 双自动请求、双成本）。
      注：本机磁盘克隆残留已清（2026-09-30，见
      [`archive/operations.md`](./archive/operations.md)）；恢复 stash 后 vim.pack
      会按 lock 条目自动重装。

#### Termux

- [ ] 确认 doctor 在 Termux 上依赖 `/bin/bash` 的问题（2026-08-14 记录，见
      `archive/progress.md` 的真实 Termux 验证节）。

#### Neovim Diffview 移除

- [ ] lazygit 浮窗（`3b25917`）已覆盖 diff/stage/历史工作流，移除 diffview.nvim：
      删 `init.lua` 中 diffview 的 `vim.pack.add` 行（plenary 保留，neo-tree 仍
      依赖）与 `<leader>gd/gs/gf/gh` 映射、catppuccin 的 `diffview = true`
      集成项；同步更新 `docs/neovim.md`（受管文件与主题节）；随后
      `:lua vim.pack.del({ 'diffview.nvim' })` 卸载磁盘克隆并清理
      `nvim-pack-lock.json`（`vim.pack.update()` 只更新已装插件，不会移除条目）。

#### Server 工具链审计（2026-09-29）

- [ ] bat/fd-find 适配：Debian/Ubuntu 命令名为 `batcat`/`fdfind`，`fr`/`fp`
      alias 与 yazi `md-preview.sh` 依赖 bat。候选：apt 加包 + aliases
      fallback 适配 vs 保持可选缺失。
- [ ] Stow 后端隐患：apt.txt 装 stow 后 `scripts/link` 自动选 stow 后端，
      与 direct 后端创建的绝对路径链接冲突（本机 `./install server
      --dry-run` 即 abort，"existing target is not owned by stow"），
      `tests/link.sh` 的绝对路径断言同样假设 direct。候选：apt.txt 移除
      stow / server 强制 direct / 整体迁移 stow；过渡期本机用
      `DOTFILES_LINK_BACKEND=direct` 覆盖。
- [ ] ollama 文档化：`ai-git-commit-message` 的可选后端
      （`OLLAMA_COMMIT_MODEL`，需本机 ollama 服务）。
- [ ] brew 侧已补 `fd`/`git-delta`/`jq`（18131f9），待 macOS 实机
      `brew install` 验证。

### 2. 备忘

- opencode 时间戳 TUI 插件已整体 stash（2026-10-16，`wip(opencode):
  riosky.timestamps TUI plugin`）：侧栏操作时间线 + 输入框旁 user/ai 时间对。
  恢复：`git stash pop` → `./scripts/link` → `tui.json` plugin 数组重加
  `["./tui-plugins/timestamps.tsx", {"maxRows": 15}]`（TSX 依赖已装在
  `~/.config/opencode/node_modules`；教训：远程 spec 每次启动走网络解析会卡
  启动，只用本地 file spec）。原生全消息时间戳跟踪：opencode#41589。
- Otty：已退管（2026-09-16）；其保存配置用原子写（temp+rename），rename 不跟随
  软链，会把叶子软链顶回实体文件。若未来需要版本化，改用
  `platforms/darwin/managed/` 黄金文件 + export/restore 模式（参照 macOS
  Preferences），不要软链。
- kitty 标题栏切主题闪青/白（macOS 26 Liquid Glass + kitty 标题栏色 hack，
  2026-10-06）：纯瞬态、最终态正确，暂不处理；完整根因与源码依据见
  `docs/theming.md` 排障节，日后有兴趣可据此报上游 issue。
