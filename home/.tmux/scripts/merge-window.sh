#!/usr/bin/env bash
set -euo pipefail

socket=$1 session=$2 source=$3 direction=$4
tmux_at() { tmux -S "$socket" "$@"; }

# list-windows follows tab order, even when the indices have gaps.
destination=$(tmux_at list-windows -t "$session" -F '#{window_id}' |
  awk -v source="$source" -v direction="$direction" '
    direction == "left" && $0 == source { print previous }
    direction == "right" && previous == source { print }
    { previous = $0 }
  ')
[ -n "$destination" ] || exit 0

panes=$(tmux_at list-panes -t "$source" -F '#{pane_id}')
while IFS= read -r pane; do
  # Reserve only a small strip for each join, then tile the combined window.
  tmux_at join-pane -dfv -l 2 -s "$pane" -t "$session:$destination"
done <<< "$panes"
tmux_at select-layout -t "$session:$destination" tiled
tmux_at select-window -t "$session:$destination"
