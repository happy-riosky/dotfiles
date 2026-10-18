#!/bin/sh
# uptime.sh - tmux 状态栏 uptime 段内容（纯文本，无颜色）
# 由 .tmux.conf 的 '@tmux_power_right_x "#(~/.tmux/scripts/uptime.sh)"' 调用，
# 色块由 tmux-power 段包装器渲染。
# 格式降级链: "5d 3h"（>=1d，分钟丢弃）-> "23h 15m"（>=1h）-> "42m"。
# Linux/Termux/WSL 读 /proc/uptime；macOS 用 date+%s 减 sysctl -n
# kern.boottime 的 sec 字段；都失败输出 "?"。
# 测试钩子: TMUX_UPTIME_PROC / TMUX_UPTIME_BOOTTIME。
set -eu

uptime_secs() {
	proc=${TMUX_UPTIME_PROC:-/proc/uptime}
	if [ -r "$proc" ]; then
		up=''
		read -r up _ <"$proc" || up=''
		up=${up%%.*}
		if is_num "$up"; then
			printf '%s' "$up"
			return 0
		fi
	fi

	boot=''
	# 注意锚定 '^{':贪婪 '.*sec = ' 会误吞 'usec = 0'(boottime 只有单行)
	if [ -n "${TMUX_UPTIME_BOOTTIME:-}" ] && [ -r "$TMUX_UPTIME_BOOTTIME" ]; then
		boot=$(sed -n 's/^[[:space:]]*{ sec = \([0-9][0-9]*\),.*/\1/p' \
			"$TMUX_UPTIME_BOOTTIME" | head -n 1)
	elif command -v sysctl >/dev/null 2>&1; then
		boot=$(sysctl -n kern.boottime 2>/dev/null \
			| sed -n 's/^[[:space:]]*{ sec = \([0-9][0-9]*\),.*/\1/p' | head -n 1) || boot=''
	fi

	now=$(date +%s) || now=''
	if is_num "$boot" && is_num "$now" && [ "$now" -gt "$boot" ]; then
		printf '%s' "$((now - boot))"
		return 0
	fi
	return 1
}

is_num() {
	case $1 in ''|*[!0-9]*) return 1 ;; esac
	return 0
}

if up=$(uptime_secs); then
	if [ "$up" -ge 86400 ]; then
		printf '%dd %dh' $((up / 86400)) $((up % 86400 / 3600))
	elif [ "$up" -ge 3600 ]; then
		printf '%dh %dm' $((up / 3600)) $((up % 3600 / 60))
	else
		printf '%dm' $((up / 60))
	fi
else
	printf '?'
fi
