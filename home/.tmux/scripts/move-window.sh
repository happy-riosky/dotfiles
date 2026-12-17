#!/usr/bin/env bash
# move-window.sh - prefix+< 菜单的「把窗口搬到另一个 session」子菜单
#
# usage: move-window.sh <socket> <client> <window_id> <session_id> <stay|follow> [--print]
#
# key 1..9 选目标 session（菜单键位是单字符，超过 9 个 session 截断）。目标一律
# 写成 session ID 加尾冒号：`<sid>:` = 该 session 下一个空号，避免 stock 裸
# `-t <session>` 撞上目标 session 当前窗口的 index（index in use）。
#
# 两种模式在「源 session 只剩一个窗口」时行为不同（实测：搬空源 session 会
# 销毁它，仍附着其上的客户端随之退出）：
#   stay   - 搬完客户端留在原 session，故调用方必须用 session_windows>1 门控；
#   follow - 先 switch-client 再 move-window。顺序不可换：切换在前，客户端
#            已在目标 session 下，源 session 销毁不再波及它；因此单窗口
#            session 也能连窗带客户端一起搬走。
#
# 所有参数用 ID 传递，session 名只作菜单标签（标签走 format 展开，`#` 转义
# 成 `##`）。--print 只输出 key<TAB>label<TAB>command，供 tests/tmux.sh
# 断言，不弹菜单。

set -euo pipefail

usage() {
  printf 'usage: %s <socket> <client> <window_id> <session_id> <stay|follow> [--print]\n' \
    "${0##*/}" >&2
  exit 2
}

[ "$#" -ge 5 ] || usage
socket=$1 client=$2 window=$3 session=$4 mode=$5
shift 5
case "$mode" in stay | follow) ;; *) usage ;; esac
print=0
[ "${1:-}" = --print ] && print=1

tmux_at() { tmux -S "$socket" "$@"; }

# 每行 key<TAB>label<TAB>command；跳过源 session 自身。tab 分隔是因为
# session 名允许 `|`，用它会把名字漏进命令字段。
menu_items() {
  local key=0 sid name label command
  while IFS= read -r sid; do
    [ "$sid" = "$session" ] && continue
    key=$((key + 1))
    [ "$key" -le 9 ] || break
    name=$(tmux_at display-message -p -t "$sid" '#{session_name}')
    if [ "$mode" = follow ]; then
      # 菜单项命令以单个 argv 传给 display-menu，分号不转义才是命令分隔符
      # （写 \; 会变成字面分号，整条命令解析失败、静默不执行，实测）。
      command="switch-client -c '$client' -t '$sid' ; move-window -s '$window' -t '$sid:'"
    else
      command="move-window -s '$window' -t '$sid:'"
    fi
    label=${name//#/##}
    printf '%s\t%s\t%s\n' "$key" "$label" "$command"
  done < <(tmux_at list-sessions -F '#{session_id}')
}

if [ "$print" = 1 ]; then
  menu_items
  exit 0
fi

items=$(menu_items)
if [ -z "$items" ]; then
  tmux_at display-message -c "$client" 'no other session'
  exit 0
fi

title=$(tmux_at display-message -p -t "$window" 'Move #{window_index}:#{window_name} to:')
title=${title//#/##}

args=(-T "$title" -x W -y W)
while IFS=$'\t' read -r key label command; do
  args+=("$key: $label" "$key" "$command")
done <<< "$items"
tmux_at display-menu -c "$client" "${args[@]}"
