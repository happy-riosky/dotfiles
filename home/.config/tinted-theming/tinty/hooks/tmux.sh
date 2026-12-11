#!/usr/bin/env bash
# tinty hook：按 apply/init 的 scheme 渲染 tmux 状态栏色槽到 <data>/
# tmux-power-colors.conf（运行时产物，@tmux_power_* 用户选项），.tmux.conf
# 启动时 source（-q 容忍缺失），本 hook 对运行中 server 热加载：source 后
# 重跑 vendored ~/.tmux/scripts/tmux-power.tmux 重建状态栏，再重跑
# tmux-battery 重插值电池令牌（TPM 同款可执行调用，重建会打回原始令牌，
# 漏插值则段静默消失）。
# 设计：中性海拔 + accent 锚点（与 vim lightline tinty 配色同构，槽位由
# <config>/tinted-theming/tinty/accent-slot 配置、默认 base0A 黄，见
# docs/theming.md「accent 槽位」）——
#   theme = 纯 accent 色（左=会话块 / 右=时刻块，镜像锚点）
#   g0    = base00（状态栏底色 + 锚点块字色）
#   g1..3 = base01/02/03（内侧渐变段，字色=theme）
#   g4    = base05（状态栏前景）
# 海拔槽由 scheme 设计师调好，深浅 scheme 天然和谐；不做混色。
# prefix 反色指示由 vendored tmux-power 的 [PATCH] 段实现（最左块反色）。
# 另把 tmux 内置 theme 色名（themeblack…thememagenta）映射到 base16 槽：
# tmux 3.8 的树模式（choose-tree 列表/预览/info/帮助）与 copy-mode 高亮、
# scrollbar 等自绘 UI 用这些色名，默认按 light-theme-*/dark-theme-* 解析为
# 固定 256 色近似，不经过终端调色板、不随 tinty。明暗两套写同值：客户端
# 明暗探测（OSC 11）会被 tmux 缓存而滞后（同 docs/theming.md「gh-dash」），
# 同值即不依赖探测，唯一真源是当前 scheme。槽位语义：
#   black→base00  white→base07  light-grey→base04  dark-grey→base02
#   green→base0B  yellow→base0A  red→base08  blue→base0D  cyan→base0C
#   magenta→base0E
# 旧 tmux 无这些 server option 时 -q 静默 no-op。
# 缺 env 即静默退出保留旧产物。成功零输出；槽位语义见 docs/theming.md。
set -euo pipefail

data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/tinted-theming/tinty"
out="$data_dir/tmux-power-colors.conf"

# accent 槽位：08..0F，默认 0A；读 config 目录（tinty apply 会清空数据
# 目录根下普通文件）
accent_slot="0A"
accent_file="${XDG_CONFIG_HOME:-$HOME/.config}/tinted-theming/tinty/accent-slot"
if [ -r "$accent_file" ]; then
	candidate="$(tr -d '[:space:]' < "$accent_file" | tr 'a-f' 'A-F')"
	case "$candidate" in
		08|09|0A|0B|0C|0D|0E|0F) accent_slot="$candidate" ;;
	esac
fi

comp() {
	local name="TINTY_SCHEME_PALETTE_BASE$1_RGB_$2"
	local v="${!name:-}"
	case "$v" in '' | *[!0-9]*) return 1 ;; esac
	[ "$v" -le 255 ] || return 1
	printf '%d' "$v"
}

rgb() {
	local r g b
	r="$(comp "$1" R)" || return 1
	g="$(comp "$1" G)" || return 1
	b="$(comp "$1" B)" || return 1
	printf '%d %d %d' "$r" "$g" "$b"
}

hex() {
	printf '#%02x%02x%02x' "$1" "$2" "$3"
}

# base16 槽 → "#rrggbb"（校验范围，缺槽位返回非零）
slot_hex() {
	local v r g b
	v="$(rgb "$1")" || return 1
	read -r r g b <<<"$v"
	hex "$r" "$g" "$b"
}

[ -n "${TINTY_SCHEME_ID:-}" ] || exit 0
p00="$(rgb 00)" || exit 0
p01="$(rgb 01)" || exit 0
p02="$(rgb 02)" || exit 0
p03="$(rgb 03)" || exit 0
p05="$(rgb 05)" || exit 0
pac="$(rgb "$accent_slot")" || exit 0

read -r bg_r bg_g bg_b <<<"$p00"
read -r e1_r e1_g e1_b <<<"$p01"
read -r e2_r e2_g e2_b <<<"$p02"
read -r e3_r e3_g e3_b <<<"$p03"
read -r fg_r fg_g fg_b <<<"$p05"
read -r ac_r ac_g ac_b <<<"$pac"

# tmux 内置 theme 色名 → base16 槽（明细见文件头）。先全部取色再拼装：
# 缺槽位视为 env 异常，整段退出，不写半截产物。
theme_map=(
	black:00 white:07 light-grey:04 dark-grey:02 green:0B
	yellow:0A red:08 blue:0D cyan:0C magenta:0E
)
theme_conf=
for entry in "${theme_map[@]}"; do
	name="${entry%%:*}"
	value="$(slot_hex "${entry##*:}")" || exit 0
	theme_conf+="set -s -q light-theme-${name} \"${value}\""$'\n'
	theme_conf+="set -s -q dark-theme-${name} \"${value}\""$'\n'
done

mkdir -p "$data_dir"
{
	printf '%s\n' "# _tinty_scheme: $TINTY_SCHEME_ID"
	printf '%s\n' '# 由 ~/.config/tinted-theming/tinty/hooks/tmux.sh 渲染（tinty'
	printf '%s\n' '# apply/init 自动重写）；@tmux_power_* 供 vendored'
	printf '%s\n' '# ~/.tmux/scripts/tmux-power.tmux 引用；theme* 色名映射为 tmux'
	printf '%s\n' '# server option（树模式/copy-mode 等自绘 UI）；槽位映射见'
	printf '%s\n' '# docs/theming.md。'
	printf 'set -g @tmux_power_theme "%s"\n' "$(hex "$ac_r" "$ac_g" "$ac_b")"
	printf 'set -g @tmux_power_g0 "%s"\n' "$(hex "$bg_r" "$bg_g" "$bg_b")"
	printf 'set -g @tmux_power_g1 "%s"\n' "$(hex "$e1_r" "$e1_g" "$e1_b")"
	printf 'set -g @tmux_power_g2 "%s"\n' "$(hex "$e2_r" "$e2_g" "$e2_b")"
	printf 'set -g @tmux_power_g3 "%s"\n' "$(hex "$e3_r" "$e3_g" "$e3_b")"
	printf 'set -g @tmux_power_g4 "%s"\n' "$(hex "$fg_r" "$fg_g" "$fg_b")"
	printf '%s' "$theme_conf"
} >"$out"

# 旧状态栏配色产物清理（历史残留，新体系弃用）
rm -f "$data_dir/tmux-status-colors.conf"

# 热加载运行中 server：先 source 更新 @tmux_power_* 选项，再重跑 vendor
# 插件按新选项重建状态栏，随后重跑 tmux-battery 重插值电池令牌——重建会
# 把状态串打回原始令牌，不重插值则电池段静默消失（实测）。顺序须与
# .tmux.conf 启动路径同序（tmux-power 先于 TPM 插件）。二者共享同一环境
# （pane 内 $TMUX / 默认 socket），解析到同一 server。无 server 时
# tmux run 报错即整段跳过，启动路径由 .tmux.conf source 兜底。
if tmux run 2>/dev/null; then
	tmux source-file "$out" 2>/dev/null || true
	if [ -x "$HOME/.tmux/scripts/tmux-power.tmux" ]; then
		"$HOME/.tmux/scripts/tmux-power.tmux" >/dev/null 2>&1 || true
	fi
	if [ -x "$HOME/.tmux/plugins/tmux-battery/battery.tmux" ]; then
		"$HOME/.tmux/plugins/tmux-battery/battery.tmux" >/dev/null 2>&1 || true
	fi
fi

# 刷新 server 全局调色板环境（BASE16_THEME / FZF_DEFAULT_OPTS）：popup/
# run-shell 等非交互派生进程不加载 .zshrc，只能继承 server env，陈旧值会
# 让其内 fzf/base16 消费方停在旧 scheme（实测两者均冻结在 server 启动值）。
# 必须在干净子 bash 里 source：本脚本的 set -u 会被 tinted-shell 脚本里
# 未守卫的 $ITERM_SESSION_ID 等展开触发 unbound variable 致命错误（|| true
# 接不住，交互 shell 无 set -u 故无恙）；子进程内 TTY 指向不可写路径屏蔽
# OSC 输出，只取 env 副作用后回传。tmux CLI 同上面 source-file 裸调（默认
# socket，命中即刷新）。缺产物/子进程失败静默跳过（保留旧 env）。
if command -v tmux >/dev/null 2>&1 && \
   [ -r "$data_dir/tinted-shell-scripts-file.sh" ] && \
   [ -r "$data_dir/tinted-fzf-sh-file.sh" ]; then
	fresh="$(bash -c '
		unset FZF_DEFAULT_OPTS BASE16_THEME
		TTY=/nonexistent-tty-env-only
		. "$1"
		. "$2"
		printf "%s\n%s" "${BASE16_THEME:-}" "${FZF_DEFAULT_OPTS# }"
	' hook-palette-env "$data_dir/tinted-shell-scripts-file.sh" \
		"$data_dir/tinted-fzf-sh-file.sh" 2>/dev/null)" || fresh=
	if [ -n "$fresh" ]; then
		tmux set-environment -g BASE16_THEME "${fresh%%$'\n'*}" || true
		tmux set-environment -g FZF_DEFAULT_OPTS "${fresh#*$'\n'}" || true
	fi
fi
