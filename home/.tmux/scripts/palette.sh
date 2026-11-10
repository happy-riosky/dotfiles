#!/usr/bin/env bash
# palette.sh - prefix+C-k 二级命令面板（弹窗总注释见 .tmux.conf）：
#   gh-dash  经 ~/.config/gh-dash/favorite-repos.txt 选常用仓库，以
#            GH_REPO=owner/repo 注入嵌套会话启动 gd——gd 视其为显式
#            repo 上下文（smart filtering 收敛所有 section 到该仓库，
#            gh-dash 原生 GH_REPO 优先级，无需本地 clone，repo 列隐
#            藏），最终面板与 prefix+C-d 同款。
#   lazygit  读 lazygit state.yml 的 recentrepos（上游无收藏仓库功能，
#            #3813/#4017 仍 open）——CONFIG_DIR 重定向（darwin.sh）后
#            活跃于 ~/.config/lazygit/，macOS 遗留 Library 路径兜底；
#            小写去重（大小写不敏感 FS 下同一路径）+ 滤掉已消失路径，
#            以 -c 选定路径启动，LG_CONFIG_FILE 组装同 prefix+C-l。
# 任一级 ESC/C-c 或来源缺失/为空均静默退出（exit 0）。tinty 主题经
# gd / LG_CONFIG_FILE 自动继承。未来扩展：第一级列表加一行 + case 加
# 一分支。
set -euo pipefail

cmd="$(printf 'gh-dash\nlazygit\n' | fzf --reverse --header 'Command')" || exit 0
case "$cmd" in
  gh-dash)
    repos="${XDG_CONFIG_HOME:-$HOME/.config}/gh-dash/favorite-repos.txt"
    # 过滤整行/行内 # 注释、首尾空白与空行；清单缺失/为空静默退出
    repo_list="$(sed -E -e 's/#.*$//' -e 's/^[[:space:]]+//' \
      -e 's/[[:space:]]+$//' -e '/^$/d' "$repos" 2>/dev/null || true)"
    [ -n "$repo_list" ] || exit 0
    repo="$(printf '%s\n' "$repo_list" \
      | fzf --reverse --header 'gh-dash: repo')" || exit 0
    exec tmux new-session -e "GH_REPO=$repo" gd \
      \; set status off \; set destroy-unattached on
    ;;
  lazygit)
    state="${CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/lazygit}/state.yml"
    if [ ! -r "$state" ] && [ -r "$HOME/Library/Application Support/lazygit/state.yml" ]; then
      state="$HOME/Library/Application Support/lazygit/state.yml"
    fi
    [ -r "$state" ] || exit 0
    # 提取 recentrepos 列表（行首非空白的顶层键即终止）
    repo_list="$(awk '/^recentrepos:/{f=1;next} f&&/^[^[:space:]]/{f=0} f&&/^[[:space:]]*-/{sub(/^[[:space:]]*-[[:space:]]*/,"");print}' "$state" \
      | awk '!seen[tolower($0)]++' \
      | while IFS= read -r p; do
          if [ -d "$p" ]; then printf '%s\n' "$p"; fi
        done)"
    [ -n "$repo_list" ] || exit 0
    repo="$(printf '%s\n' "$repo_list" \
      | fzf --reverse --header 'lazygit: repo')" || exit 0
    cfg="$HOME/.config/lazygit/config.yml"
    t="$HOME/.config/lazygit/tinty.yml"
    [ -f "$t" ] && cfg="$cfg,$t"
    exec tmux new-session -c "$repo" -e "LG_CONFIG_FILE=$cfg" lazygit \
      \; set status off \; set destroy-unattached on
    ;;
esac
