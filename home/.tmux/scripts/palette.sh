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
#   neovim   读 project.nvim 历史（~/.local/share/nvim/project_nvim/
#            project_history.json，即 <leader>sp 的数据源；machine-
#            generated 每行一条 "path"，sed 稳提），滤失效路径后选项目，
#            nvim . 于项目根启动——oil 默认接管目录 buffer 即文件浏览器。
#            无 q 快退注入（sisyphus 的 q 是笔记场景特化）；主题自动跟
#            随终端，无需环境注入。
# 任一级 ESC/C-c 或来源缺失/为空均静默退出（exit 0）。tinty 主题经
# gd / LG_CONFIG_FILE 自动继承。
#
# --direct：tmux >= 3.8 floating pane 启动时传入——浮窗即真 pane，直接
# exec 应用免嵌套会话（不带 -O：modal 不可 join/break 转平铺，见
# .tmux.conf 注释）；无参数（老版本 popup 容器）保持嵌套会话路径。
set -euo pipefail

direct=0
if [ "${1:-}" = "--direct" ]; then
  direct=1
fi

cmd="$(printf 'gh-dash\nlazygit\nneovim\n' | fzf --reverse --header 'Command')" || exit 0
case "$cmd" in
  gh-dash)
    repos="${XDG_CONFIG_HOME:-$HOME/.config}/gh-dash/favorite-repos.txt"
    # 过滤整行/行内 # 注释、首尾空白与空行；清单缺失/为空静默退出
    repo_list="$(sed -E -e 's/#.*$//' -e 's/^[[:space:]]+//' \
      -e 's/[[:space:]]+$//' -e '/^$/d' "$repos" 2>/dev/null || true)"
    [ -n "$repo_list" ] || exit 0
    repo="$(printf '%s\n' "$repo_list" \
      | fzf --reverse --header 'gh-dash: repo')" || exit 0
    if [ "$direct" = 1 ]; then
      exec env GH_REPO="$repo" gd
    fi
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
    if [ "$direct" = 1 ]; then
      cd "$repo"
      exec env LG_CONFIG_FILE="$cfg" lazygit
    fi
    exec tmux new-session -c "$repo" -e "LG_CONFIG_FILE=$cfg" lazygit \
      \; set status off \; set destroy-unattached on
    ;;
  neovim)
    hist="$HOME/.local/share/nvim/project_nvim/project_history.json"
    [ -r "$hist" ] || exit 0
    # 提 "path" 值：write_history 写单行紧凑 JSON（vim.json.encode 无
    # indent），import/export 路径写多行 pretty——grep -o 按出现次数匹配，
    # 两种布局皆正确（按行 sed 在紧凑格式下贪婪命中末条，见 tests/tmux.sh）
    proj_list="$(grep -o '"path"[[:space:]]*:[[:space:]]*"[^"]*"' "$hist" \
      | sed 's/^"[^"]*"[[:space:]]*:[[:space:]]*"\([^"]*\)"$/\1/' \
      | awk '!seen[tolower($0)]++' \
      | while IFS= read -r p; do
          if [ -d "$p" ]; then printf '%s\n' "$p"; fi
        done)"
    [ -n "$proj_list" ] || exit 0
    proj="$(printf '%s\n' "$proj_list" \
      | fzf --reverse --header 'neovim: project')" || exit 0
    if [ "$direct" = 1 ]; then
      cd "$proj"
      exec nvim .
    fi
    exec tmux new-session -c "$proj" nvim . \
      \; set status off \; set destroy-unattached on
    ;;
esac
