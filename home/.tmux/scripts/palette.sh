#!/usr/bin/env bash
# palette.sh - prefix+C-k 命令面板（弹窗总注释见 .tmux.conf）：
# 一级列出 gh-dash / lazygit / yazi / neovim 的直达目标，按面板最近选择排序；
# 普通命令入口仍提供各类型的完整二级列表。历史存于 XDG state，不入库。
#   gh-dash  与 lazygit/yazi 共用 recentrepos；在选定仓库 cwd 启动 gd，
#            gh-dash 原生 cwd remote 检测即跟随该仓库（同 prefix+C-d）。
#   lazygit  读 lazygit state.yml 的 recentrepos（上游无收藏仓库功能，
#            #3813/#4017 仍 open）——CONFIG_DIR 重定向（darwin.sh）后
#            活跃于 ~/.config/lazygit/，macOS 遗留 Library 路径兜底；
#            小写去重（大小写不敏感 FS 下同一路径）+ 滤掉已消失路径，
#            以 -c 选定路径启动，LG_CONFIG_FILE 组装同 prefix+C-l。
#   yazi     共用 recentrepos，在选定仓库 cwd 直跑裸 yazi（同 prefix+C-y）。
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

history="${XDG_STATE_HOME:-$HOME/.local/state}/tmux/palette.tsv"

lazygit_repos() {
  local state="${CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/lazygit}/state.yml"
  if [ ! -r "$state" ] && [ -r "$HOME/Library/Application Support/lazygit/state.yml" ]; then
    state="$HOME/Library/Application Support/lazygit/state.yml"
  fi
  [ -r "$state" ] || return 0
  awk '/^recentrepos:/{f=1;next} f&&/^[^[:space:]]/{f=0} f&&/^[[:space:]]*-/{sub(/^[[:space:]]*-[[:space:]]*/,"");print}' "$state" \
    | awk '!seen[tolower($0)]++' \
    | while IFS= read -r p; do
        if [ -d "$p" ]; then printf '%s\n' "$p"; fi
      done
}

neovim_projects() {
  local hist="$HOME/.local/share/nvim/project_nvim/project_history.json"
  [ -r "$hist" ] || return 0
  # write_history 写紧凑 JSON，import/export 写多行 pretty；按出现次数提取
  grep -o '"path"[[:space:]]*:[[:space:]]*"[^"]*"' "$hist" \
    | sed 's/^"[^"]*"[[:space:]]*:[[:space:]]*"\([^"]*\)"$/\1/' \
    | awk '!seen[tolower($0)]++' \
    | while IFS= read -r p; do
        if [ -d "$p" ]; then printf '%s\n' "$p"; fi
      done
}

append_candidates() {
  local kind="$1" list="$2" target
  [ -n "$list" ] || return 0
  while IFS= read -r target; do
    printf '%s:%s\t%s\t%s\n' "$kind" "$target" "$kind" "$target"
  done <<< "$list"
}

remember() {
  local kind="$1" target="$2" label="$1:$2" tmp
  mkdir -p "${history%/*}"
  tmp="$(mktemp "${history}.tmp.XXXXXX")"
  printf '%s\t%s\t%s\n' "$label" "$kind" "$target" > "$tmp"
  if [ -r "$history" ]; then
    awk -F '\t' -v label="$label" '$1 != label' "$history" >> "$tmp"
  fi
  mv "$tmp" "$history"
}

launch() {
  local kind="$1" target="$2" repo proj cfg t
  remember "$kind" "$target"
  case "$kind" in
    gh-dash)
      repo="$target"
      if [ "$direct" = 1 ]; then
        cd "$repo"
        exec gd
      fi
      exec tmux new-session -c "$repo" gd \
        \; set status off \; set destroy-unattached on
      ;;
    lazygit)
      repo="$target"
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
    yazi)
      repo="$target"
      if [ "$direct" = 1 ]; then
        cd "$repo"
        exec yazi
      fi
      exec tmux new-session -c "$repo" yazi \
        \; set status off \; set destroy-unattached on
      ;;
    neovim)
      proj="$target"
      if [ "$direct" = 1 ]; then
        cd "$proj"
        exec nvim .
      fi
      exec tmux new-session -c "$proj" nvim . \
        \; set status off \; set destroy-unattached on
      ;;
  esac
}

repo_list="$(lazygit_repos)"
candidates="$(
  {
    append_candidates gh-dash "$repo_list"
    append_candidates lazygit "$repo_list"
    append_candidates yazi "$repo_list"
    append_candidates neovim "$(neovim_projects)"
  } | awk -F '\t' '!seen[$1]++'
)"
ordered="$candidates"
if [ -n "$candidates" ] && [ -r "$history" ]; then
  ordered="$(awk -F '\t' '
    NR == FNR { if (!seen[$1]++) order[++n] = $1; next }
    { row[$1] = $0; source[++m] = $1 }
    END {
      for (i = 1; i <= n; i++) if (order[i] in row) print row[order[i]]
      for (i = 1; i <= m; i++) if (!(source[i] in seen)) print row[source[i]]
    }
  ' "$history" <(printf '%s\n' "$candidates"))"
fi

selection="$(
  {
    [ -z "$ordered" ] || printf '%s\n' "$ordered"
    printf 'gh-dash\tgh-dash\t\nlazygit\tlazygit\t\nyazi\tyazi\t\nneovim\tneovim\t\n'
  } | fzf --delimiter=$'\t' --with-nth=1 --cycle --reverse --header 'Command or target'
)" || exit 0
IFS=$'\t' read -r _ kind target <<< "$selection"

if [ -z "$target" ]; then
  case "$kind" in
    gh-dash)
      targets="$repo_list"
      header='gh-dash: repo'
      ;;
    lazygit)
      targets="$repo_list"
      header='lazygit: repo'
      ;;
    yazi)
      targets="$repo_list"
      header='yazi: repo'
      ;;
    neovim)
      targets="$(neovim_projects)"
      header='neovim: project'
      ;;
  esac
  [ -n "$targets" ] || exit 0
  target="$(printf '%s\n' "$targets" | fzf --cycle --reverse --header "$header")" || exit 0
fi

launch "$kind" "$target"
