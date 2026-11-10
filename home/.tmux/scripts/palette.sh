#!/usr/bin/env bash
# palette.sh - prefix+C-k 二级命令面板：第一级选命令（现仅 gh-dash），
# 第二级经 ~/.config/gh-dash/favorite-repos.txt 选常用仓库，以
# GH_REPO=owner/repo 注入嵌套会话启动 gd（弹窗总注释见 .tmux.conf）。
# gd 将 GH_REPO 视为显式 repo 上下文：smart filtering 收敛所有 PR/issue
# section 到该仓库（gh-dash 原生 GH_REPO 优先级，无需本地 clone）并叠
# repo-context overlay 隐藏 repo 列；tinty 主题与 OSC 11 接线经 gd 自动
# 继承，最终面板与 prefix+C-d 同款。任一级 ESC/C-c 或清单缺失/为空均
# 静默退出（exit 0）。未来扩展：第一级列表加一行 + case 加一分支。
set -euo pipefail

repos="${XDG_CONFIG_HOME:-$HOME/.config}/gh-dash/favorite-repos.txt"

cmd="$(printf 'gh-dash\n' | fzf --reverse --header 'Command')" || exit 0
case "$cmd" in
  gh-dash)
    # 过滤整行/行内 # 注释、首尾空白与空行；清单缺失/为空静默退出
    repo_list="$(sed -E -e 's/#.*$//' -e 's/^[[:space:]]+//' \
      -e 's/[[:space:]]+$//' -e '/^$/d' "$repos" 2>/dev/null || true)"
    [ -n "$repo_list" ] || exit 0
    repo="$(printf '%s\n' "$repo_list" \
      | fzf --reverse --header 'gh-dash: repo')" || exit 0
    exec tmux new-session -e "GH_REPO=$repo" gd \
      \; set status off \; set destroy-unattached on
    ;;
esac
