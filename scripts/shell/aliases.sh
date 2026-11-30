# yazi：启动前按当前 tinty scheme 生成/刷新 flavor 与 glow 样式（yazi 无
# theme 热重载，见 docs/theming.md）；theme.toml 的 [flavor] dark/light 同指
# tinty，明暗探测失效化。刷新失败仅告警，裸启动（沿用上次生成或内建主题）。
# keymap 的 R 绑 quit --code=99：本包装以哨兵循环原地重启——重启前重刷生成
# 器，并经 --cwd-file 回到最后浏览目录（重启后原显式参数如 --debug 丢弃，
# 只留目录）；正常退出不改 shell cwd（刻意无 cd-on-quit）。裸 yazi 退出码
# 99 无副作用。进程无法自行重启，须由本外层循环重新拉起。
command -v yazi >/dev/null 2>&1 && y() {
	local tmp cwd rc
	tmp="$(mktemp -t yazi-cwd.XXXXXX 2>/dev/null)" || tmp=
	while true; do
		if [ -n "${DOTFILES_ROOT:-}" ] && [ -f "$DOTFILES_ROOT/scripts/tinty/generate" ]; then
			bash "$DOTFILES_ROOT/scripts/tinty/generate" >/dev/null 2>&1 || \
				printf 'y: tinty/generate refresh failed; keeping the previously generated theme\n' >&2
		fi
		if [ -n "$tmp" ]; then
			command yazi "$@" --cwd-file="$tmp"
		else
			command yazi "$@"
		fi
		rc=$?
		[ "$rc" -eq 99 ] || break
		cwd="$(command cat -- "$tmp" 2>/dev/null)" || cwd=
		[ -n "$cwd" ] && set -- "$cwd"
	done
	[ -n "$tmp" ] && rm -f -- "$tmp"
	return "$rc"
}
command -v nvim >/dev/null 2>&1 && alias v='nvim'
command -v fd >/dev/null 2>&1 && command -v fzf >/dev/null 2>&1 && command -v pbcopy >/dev/null 2>&1 && \
  alias fp='fd --type f | fzf | pbcopy'
# fr：fd + fzf 预览；tmux 内 OSC 11 背景探测不可靠，darwin 下 bat 主题
# 随 macOS 外观切换（浅 OneHalfLight / 深 OneHalfDark）；显式导出
# BAT_THEME 时不覆盖；非 darwin 原样透传
command -v fd >/dev/null 2>&1 && command -v fzf >/dev/null 2>&1 && command -v bat >/dev/null 2>&1 && fr() {
	if [ "$DOTFILES_PLATFORM" = darwin ] && [ -z "${BAT_THEME:-}" ]; then
		local theme=OneHalfLight
		if [ "$(defaults read -g AppleInterfaceStyle 2>/dev/null)" = "Dark" ]; then
			theme=OneHalfDark
		fi
		fd --type f | fzf --preview "bat --color=always --style=numbers --theme=$theme {}"
	else
		fd --type f | fzf --preview 'bat --color=always --style=numbers {}'
	fi
}
# glow markdown 阅读器：样式跟随 tinty——启动前刷新生成器产物
# ~/.config/tinted-theming/tinty-glow.json，且仅当其 _tinty_scheme 标记与
# tinty current_scheme 一致时使用（-s 显式传绝对路径——glow 的 -s 只认内建
# 样式名或 JSON 文件绝对路径，不支持 ~ 展开与命名样式查找；GLAMOUR_STYLE
# 同时覆盖 TUI 模式）；标记不匹配（切换 scheme 后生成失败/残留过期文件）则
# 回退内建样式，绝不渲染过期深浅。显式传 -s/--style 时不覆盖；无 tinty
# 生成物时 darwin 改读 macOS 外观设置选内建 dark/light，其余平台原样透传。
command -v glow >/dev/null 2>&1 && glow() {
	local style_file="${XDG_CONFIG_HOME:-$HOME/.config}/tinted-theming/tinty-glow.json"
	local scheme_file="${XDG_DATA_HOME:-$HOME/.local/share}/tinted-theming/tinty/current_scheme"
	if [ -n "${DOTFILES_ROOT:-}" ] && [ -f "$DOTFILES_ROOT/scripts/tinty/generate" ]; then
		bash "$DOTFILES_ROOT/scripts/tinty/generate" >/dev/null 2>&1 || true
	fi
	local arg explicit=
	for arg in "$@"; do
		case "$arg" in
			-s*|--style*) explicit=1 ;;
		esac
	done
	if [ -n "$explicit" ]; then
		command glow "$@"
	elif [ -r "$style_file" ] && [ -r "$scheme_file" ] && \
		grep -q "\"_tinty_scheme\": \"$(tr -d '[:space:]' < "$scheme_file")\"" "$style_file"; then
		GLAMOUR_STYLE="$style_file" command glow -s "$style_file" "$@"
	elif [ "$DOTFILES_PLATFORM" = darwin ]; then
		local style=light
		if [ "$(defaults read -g AppleInterfaceStyle 2>/dev/null)" = "Dark" ]; then
			style=dark
		fi
		command glow -s "$style" "$@"
	else
		command glow "$@"
	fi
}
command -v glow >/dev/null 2>&1 && alias gl='glow'
# gd：由受管脚本 ~/.local/bin/gd 提供（repo 上下文感知的 gh dash 启动器）
# eza 系列：zsh 侧此处定义会被 oh-my-zsh 覆盖，由 .zshrc 内联块在
# oh-my-zsh 之后重定义回 eza；此处主要供 bash 生效
command -v eza >/dev/null 2>&1 && alias ls='eza'
command -v eza >/dev/null 2>&1 && alias ll='eza -l'
command -v eza >/dev/null 2>&1 && alias la='eza -la'
command -v eza >/dev/null 2>&1 && alias lt='eza -la --tree --level=4'
# lazygit：UI 主题跟随 tinty——启动前刷新运行时产物，优先叠加生成的
# ~/.config/lazygit/tinty.yml（当前 scheme 渲染，_tinty_scheme 标记须与
# current_scheme 一致，防切换后陈旧深浅错配）；标记不符/生成失败时按
# tinty variant 回退 frappe.yml(dark)/latte-theme.yml(light) overlay；无
# tinty 时统一叠 frappe.yml（对齐 nvim :LazyGit 的 frappe 兜底）；overlay
# 或 base 不可读时才裸启动（内建主题）。delta 明暗由 tinty 的 git config 决定。
command -v lazygit >/dev/null 2>&1 && lg() {
	local dir="${XDG_CONFIG_HOME:-$HOME/.config}/lazygit"
	local base="$dir/config.yml" overlay=""
	if [ -n "${DOTFILES_ROOT:-}" ] && [ -f "$DOTFILES_ROOT/scripts/tinty/generate" ]; then
		bash "$DOTFILES_ROOT/scripts/tinty/generate" >/dev/null 2>&1 || true
	fi
	local scheme_file="${XDG_DATA_HOME:-$HOME/.local/share}/tinted-theming/tinty/current_scheme"
	if [ -r "$dir/tinty.yml" ] && [ -r "$scheme_file" ] && \
		grep -q "# _tinty_scheme: $(tr -d '[:space:]' < "$scheme_file")" "$dir/tinty.yml"; then
		overlay="$dir/tinty.yml"
	elif command -v tinty >/dev/null 2>&1; then
		case "$(command tinty current variant 2>/dev/null)" in
			dark) overlay="$dir/frappe.yml" ;;
			light) overlay="$dir/latte-theme.yml" ;;
		esac
	else
		overlay="$dir/frappe.yml"
	fi
	if [ -n "$overlay" ] && [ -r "$base" ] && [ -r "$overlay" ]; then
		LG_CONFIG_FILE="$base,$overlay" command lazygit "$@"
	else
		command lazygit "$@"
	fi
}
# tinty (tinted-theming)：bat 跟随终端 16 色调色板（tinted-shell 已重定义，
# base16-256 为 bat 内置主题）；fr 预览里显式 --theme 仍优先生效。
command -v bat >/dev/null 2>&1 && command -v tinty >/dev/null 2>&1 && \
	alias bat='bat --theme=base16-256'
# theme：fzf 挑选 scheme 应用（zsh 侧 tinty 为包装函数，apply 后调色板即时
# 生效）；`theme current` 查看当前 scheme 与 accent；`theme accent [槽位]`
# 查看/切换 accent 锚点（单一真源 <tinty-config>/tinty/accent-slot，缺省
# 0A 黄；设计边界见 docs/theming.md）。槽位接受别名
# （red/orange/yellow/green/cyan/blue/magenta/brown）或 0A/base0E。
command -v tinty >/dev/null 2>&1 && theme() {
	local tinty_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/tinted-theming/tinty"
	if [ "$#" -gt 0 ] && [ "$1" != "accent" ] && [ "$1" != "current" ]; then
		printf 'usage: theme              # select and apply a scheme with fzf\n       theme current      # show the current scheme and accent\n       theme accent [slot] # show or set the accent slot\n' >&2
		return 2
	fi
	if [ "$#" -eq 0 ]; then
		if ! command -v fzf >/dev/null 2>&1; then
			printf 'theme: fzf is required to select a scheme; theme current and theme accent are still available\n' >&2
			return 2
		fi
		tinty apply "$(tinty list | fzf)"
		return
	fi
	local sub="$1"
	shift
	local slot="0A" name
	[ -r "$tinty_cfg/accent-slot" ] && \
		slot="$(tr -d '[:space:]' < "$tinty_cfg/accent-slot" | tr 'a-f' 'A-F')"
	case "$slot" in
		08) name=red ;; 09) name=orange ;; 0A) name=yellow ;;
		0B) name=green ;; 0C) name=cyan ;; 0D) name=blue ;;
		0E) name=magenta ;; 0F) name=brown ;;
		*) name='?' ;;
	esac
	if [ "$sub" = "current" ]; then
		if [ "$#" -ne 0 ]; then
			printf 'usage: theme current\n' >&2
			return 2
		fi
		printf 'scheme: %s\n' "$(tinty current 2>/dev/null || printf 'not applied')"
		printf 'accent: %s (%s)\n' "$slot" "$name"
		return 0
	fi
	local arg current
	if [ "$#" -eq 0 ]; then
		printf 'accent: %s (%s)  scheme: %s\n' "$slot" "$name" \
			"$(tinty current 2>/dev/null || printf 'not applied')"
		printf 'Available: red=08 orange=09 yellow=0A green=0B cyan=0C blue=0D magenta=0E brown=0F\n'
		return 0
	elif [ "$#" -ne 1 ]; then
		printf 'usage: theme accent [slot]\n' >&2
		return 2
	fi
	arg="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
	case "$arg" in
		red) slot=08 ;; orange) slot=09 ;; yellow) slot=0A ;;
		green) slot=0B ;; cyan) slot=0C ;; blue) slot=0D ;;
		magenta) slot=0E ;; brown) slot=0F ;;
		base0[89a-f]|0[89a-f]) slot="$(printf '%s' "$arg" | sed 's/^base//' | tr 'a-f' 'A-F')" ;;
		*)
			printf 'theme accent: unknown slot %s (available: red orange yellow green cyan blue magenta brown or 08..0F)\n' "$1" >&2
			return 2
			;;
	esac
	mkdir -p "$tinty_cfg"
	printf '%s\n' "$slot" > "$tinty_cfg/accent-slot"
	current="$(tinty current 2>/dev/null || true)"
	if [ -n "$current" ]; then
		tinty apply "$current"
	else
		printf 'theme accent: no scheme is applied; skipping hook re-rendering\n' >&2
	fi
	if [ -n "${DOTFILES_ROOT:-}" ] && [ -f "$DOTFILES_ROOT/scripts/tinty/generate" ]; then
		bash "$DOTFILES_ROOT/scripts/tinty/generate" >/dev/null 2>&1 || \
			printf 'theme accent: tinty/generate refresh failed; keeping the previously generated theme\n' >&2
	fi
	printf 'accent -> %s (tmux: immediate; lazygit/glow/gh-dash/yazi: on next launch; opencode: in background; vim: on focus)\n' "$slot"
}
# mpu：往 ~/Music 加了文件后手动触发 MPD 库扫描（macOS 无 inotify，
# mpd.conf 的 auto_update 不生效，rmpc update 走 MPD update 命令）
command -v rmpc >/dev/null 2>&1 && \
	alias mpu='rmpc update'
# swansay/swanthink/swanhonk：天鹅 cowfile（manual/cowsay/{swan,swanhonk}.cow，
# manual/ 不参与 link/unlink/doctor）经 -f 绝对路径直接调用——不装进 cowsay
# 默认 cow 目录（macOS brew 的 /opt/homebrew/share/cowsay/cows/ 是 Cellar 符号
# 链接，拷入的文件随 upgrade/reinstall 丢失），也无需 COWPATH。$DOTFILES_ROOT
# 由 load.{zsh,bash} 导出；别名体单引号包裹，调用时才展开。
command -v cowsay >/dev/null 2>&1 && \
	alias swansay='cowsay -f "$DOTFILES_ROOT/manual/cowsay/swan.cow"'
command -v cowthink >/dev/null 2>&1 && \
	alias swanthink='cowthink -f "$DOTFILES_ROOT/manual/cowsay/swan.cow"'
command -v cowsay >/dev/null 2>&1 && \
	alias swanhonk='cowsay -f "$DOTFILES_ROOT/manual/cowsay/swanhonk.cow"'
# oi：从唯一官方 server 跨项目挑选会话，默认用 OCV Vim 客户端打开；
# `oi opencode` 改用官方 TUI；`oi -c` / `oi --current` 只列当前目录。
# v2 已移除 `opencode db`，改用公开 API 分页；--session 会从会话自身恢复项目位置。
# 取消返回 130。
command -v fzf >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 && oi() {
	local app= directory= json rows page_rows next id arg
	command -v opencode >/dev/null 2>&1 || return 127
	for arg in "$@"; do
		case "$arg" in
			-c|--current) directory=$PWD ;;
			ocv|ocv-client|opencode) app=$arg ;;
			*) printf 'usage: oi [-c|--current] [ocv|opencode]\n' >&2; return 2 ;;
		esac
	done
	if [ -z "$app" ]; then
		if command -v ocv-client >/dev/null 2>&1 && command -v ocv >/dev/null 2>&1; then app=ocv-client; else app=opencode; fi
	fi
	case "$app" in
		ocv) app=ocv-client ;;
		ocv-client|opencode) ;;
	esac
	if [ "$app" = ocv-client ]; then
		command -v ocv-client >/dev/null 2>&1 && command -v ocv >/dev/null 2>&1 || return 127
	fi
	local -a params
	params=(--param limit=100)
	[ -z "$directory" ] || params+=(--param "directory=$directory")
	json="$(opencode api session.list "${params[@]}" 2>/dev/null)" || return
	while :; do
		page_rows="$(printf '%s' "$json" | jq -r '
			.data[]? | [.id, (.title // "(Untitled)"), (.location.directory // ""),
			(((.time.updated // 0) / 1000) | strflocaltime("%Y-%m-%d %H:%M"))] | @tsv')" || return
		if [ -n "$page_rows" ]; then rows="${rows:+$rows$'\n'}$page_rows"; fi
		next="$(printf '%s' "$json" | jq -r '.cursor.next // empty')" || return
		[ -n "$next" ] || break
		json="$(opencode api session.list "${params[@]}" --param cursor="$next" 2>/dev/null)" || return
	done
	[ -n "$rows" ] || { printf 'oi: no %s sessions\n' "$app" >&2; return 1; }
	local sel
	sel="$(printf '%s\n' "$rows" | fzf --delimiter='\t' --with-nth=2,3,4 --header="$app sessions (shared server)" || true)"
	[ -n "$sel" ] || return 130
	id="$(printf '%s' "$sel" | cut -f1)"
	"$app" --session "$id"
}
DOTFILES_LOAD_TRACE="${DOTFILES_LOAD_TRACE}:aliases"
