# Termchess

独立的终端国际象棋。你可以跟本地 Stockfish 下，也可以和 tmux 另一个窗格里的会话 agent 对弈。不需要装 OpenCode 插件。

## 运行

需要 Python 3.11+ 和 [uv](https://docs.astral.sh/uv/)。从 dotfiles 仓库根目录手动安装：

```sh
uv tool install ./manual/termchess
```

也可以不安装到 PATH：用 `uv run --project /path/to/dotfiles/manual/termchess termchess` 替换下面的 `termchess`。

### 跟本地电脑下

安装 Stockfish（macOS：`brew install stockfish`；Debian/Ubuntu：`sudo apt install stockfish`）。如果它不在 `PATH`，用 `TERMCHESS_STOCKFISH` 指定可执行文件的绝对路径，例如 `/usr/games/stockfish`。

```sh
termchess tui --opponent engine --difficulty beginner
termchess tui --opponent engine --side black
```

默认执白。加 `--side black` 后，Stockfish 执白先走，棋盘从黑方视角显示。所选颜色随对局保存；旧存档仍默认执白。三个档位使用不同的 Stockfish 技能等级和搜索时间，不对应固定 Elo。

### 键位

默认在普通模式：`h`/`j`/`k`/`l`（或方向键）移动棋盘光标，`n` 循环跳到下一枚己方棋子，`[ ]` 标出当前位置。按 `Enter` 后，选中的棋子会有整格底色，再按 `Enter` 确认落点。升变时按提示补上 `q`、`r`、`b` 或 `n`。`Esc` 清除选择。

也可以按 `i` 在棋谱末尾输入走法（如 `e4`、`Nf3`、`O-O`、`e2e4` 或 `h8=Q`），`Enter` 提交，`Esc` 回到普通模式。隐藏棋谱时，输入改在棋盘下方；窗格太矮时，会临时覆盖最后一行，不挪动棋盘。非法走法会保留输入，方便修改。普通模式下，`d` 切换难度，`r` 重试失败的电脑应手，`q` 退出。

按 `t` 循环切换棋盘配色：胡桃木（Walnut）→ 松绿（Sage）→ 蓝灰（Slate）。每次启动默认用胡桃木；配色不写入存档。

按 `z` 循环切换默认布局 → 隐藏历史 → 只显示棋盘 → 默认布局。快捷键不再常驻显示，按 `?` 查看命令列表，再按 `?` 或 `Esc` 关闭。

棋盘和走棋历史一起居中；宽窗格的历史在右侧，窄窗格则放到棋盘下方。历史按回合显示白方、黑方的棋谱，默认跟随最新一手；普通模式下用 `[` / `]` 翻看更早或更新的记录。

### 跟会话 agent 下

在 tmux 一个窗格开棋盘，另一个窗格开你的 agent：

```sh
termchess tui --opponent agent
```

把棋盘顶部的 12 位对局 ID 填进下面的提示词。移动后切到 agent 说「轮到你了」。游戏不会自动向会话发消息。两个窗格需要访问同一个用户的本地存档。旧存档不用迁移，原来的 `g_` 写法仍可用。

> 我们在下国际象棋，只操作对局 `GAME_ID`。只有我明确让你走时，才运行 `termchess status --game GAME_ID --json` 并准备落子。`player_side` 是我的颜色，你执另一方。以返回的局面为准，不要用聊天记录推算。若 `opponent` 不是 `agent`、`turn` 等于 `player_side`，或 `result` 非空，就不要落子。
>
> 从 `legal_moves` 选一步，用 `termchess move --game GAME_ID --side SIDE --expect-revision REV MOVE` 提交，其中 `SIDE` 是刚读到的 `turn`，`REV` 是 `revision`，`MOVE` 是该步的 SAN 或 UCI。CLI 返回成功才算落子。若提示 `stale_revision`，先重新读取状态，不要重复提交。落子后用一两句话说明意图；我只是提问时不要走棋。
>
> 如果难度不是 `free`，可以先用 `termchess suggest --game GAME_ID` 获取对应档位的 Stockfish 建议；它不会落子。确认建议的 `revision` 与准备落子的局面一致。没有引擎时可以自由选招，但不要声称下到了固定档位。

### 续局和字体

```sh
termchess list                 # 查看存档，最近创建的在前
termchess list --json          # 给脚本或 agent 使用
termchess tui --resume         # 打开存档选择器
termchess tui --game GAME_ID
termchess tui --game GAME_ID --unicode
```

在选择器里用 `j` / `k` 或方向键上下移动，`Enter` 打开，`q` 或 `Esc` 取消。普通 `termchess tui` 仍然是新建对局。

默认用 `nf-md-chess_*` 字形，同款棋子以不同前景色区分白黑。建议把终端字体设为 Nerd Font Mono；显示方框或错位时用 `--unicode`。棋盘高亮上一步和被将军的王。

棋盘以外的界面启动时读取 Tinty 的当前配色与 dotfiles 的强调色；未配置时用 Catppuccin Frappé。切换 Tinty 主题后重新打开游戏即可，不会更改 Tinty 配置。

SQLite 存档位于 `${XDG_STATE_HOME:-$HOME/.local/state}/termchess/games.sqlite3`。关闭 TUI 不会丢棋；电脑只在 TUI 打开时应手。每局有独立 ID、难度和版本号，写入时校验版本。对局 ID 用于隔离，不是访问凭证；请只让受信任的本地 agent 使用 CLI。

CLI 还支持 `new`（只创建存档，不开界面）、`status`（不加 `--json` 时显示文本棋盘）和 `difficulty`（需 `--expect-revision`）。首版支持将死和自动和棋，不提供悔棋、棋钟或主动申报和棋。

## 测试

在 `manual/termchess/` 下运行：

```sh
uv run python -m unittest discover -s tests
uv run --with coverage coverage run -m unittest discover -s tests
uv run --with coverage coverage report --fail-under=80
```

测试用临时存档和模拟 UCI 进程，不需要安装 Stockfish。覆盖同局并发落子、跨局隔离、易位与升变存档重放、将死、窄窗格刷新，以及电脑应手和续局。
