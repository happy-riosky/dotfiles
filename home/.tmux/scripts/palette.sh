#!/usr/bin/env bash
# palette.sh - prefix+C-k 命令面板（弹窗总注释见 .tmux.conf）：
# 一级合并 lazygit recentrepos 与 project.nvim 项目目录并去重：pinned 目录
# 固定置顶（fzf 内 ctrl-p 切换，--toggle-pin 维护 XDG state 的 palette-pins，
# ctrl-p 的 reload 复用 --list 渲染，与主流程严格同序），其余按目录最近使用
# 排序。Enter 在二级选择 gh-dash / lazygit / yazi / neovim；一级按 ctrl-g /
# ctrl-d / ctrl-y / ctrl-v 分别直达 lazygit / gh-dash / yazi / neovim。
# 历史与 pins 均存于 XDG state，不入库；旧“命令:目录”记录按目录归并。
#   gh-dash  在选定目录 cwd 启动 gd，gh-dash 原生 cwd remote 检测即跟随该
#            目录（同 prefix+C-d）。
#   lazygit  recentrepos 是一级目录来源之一（上游无收藏仓库功能，
#            #3813/#4017 仍 open）——CONFIG_DIR 重定向（darwin.sh）后
#            活跃于 ~/.config/lazygit/，macOS 遗留 Library 路径兜底；
#            小写去重（大小写不敏感 FS 下同一路径）+ 滤掉已消失路径，
#            以 -c 选定路径启动，LG_CONFIG_FILE 组装同 prefix+C-l。
#   yazi     在选定目录 cwd 直跑裸 yazi（同 prefix+C-y）。
#   neovim   project.nvim 历史（~/.local/share/nvim/project_nvim/
#            project_history.json，即 <leader>sp 的数据源）是另一个目录来源；
#            machine-generated 每行一条 "path"，sed 稳提，滤失效路径。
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
pins="${XDG_STATE_HOME:-$HOME/.local/state}/tmux/palette-pins"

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

toggle_pin() {
  local label="${1:-}" target tmp
  [ -n "$label" ] || return 0
  target="$label"
  case "$target" in
    gh-dash:*|lazygit:*|yazi:*|neovim:*) target="${target#*:}" ;;
  esac
  mkdir -p "${pins%/*}"
  tmp="$(mktemp "${pins}.tmp.XXXXXX")"
  if [ -r "$pins" ]; then
    # 读取时归并旧命令级 pin；切换任一目录取代所有旧别名并迁移为裸路径。
    awk -v target="$target" '
      function directory(value) {
        if (value ~ /^(gh-dash|lazygit|yazi|neovim):/) sub(/^[^:]*:/, "", value)
        return value
      }
      BEGIN { key = tolower(target) }
      {
        pin = directory($0)
        if (tolower(pin) == key) { found = 1; next }
        if (pin != "" && !seen[tolower(pin)]++) print pin
      }
      END { if (!found) print target }
    ' "$pins" > "$tmp"
  else
    printf '%s\n' "$target" > "$tmp"
  fi
  mv "$tmp" "$pins"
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

# 一级菜单渲染：pinned 目录（pins 文件序，滤掉来源已消失的项）> 目录 MRU
# > 其余候选。第 2 字段为显示文本（pinned 加 [*]）。--list 与主流程共用此
# 函数——ctrl-p reload 不得出现与首次渲染不同的顺序。
render_menu() {
  local rows ordered
  rows="$({ lazygit_repos; neovim_projects; } | awk 'NF && !seen[tolower($0)]++')"
  [ -n "$rows" ] || return 0
  ordered="$rows"
  if [ -n "$rows" ] && [ -r "$history" ]; then
    # 历史仍记录“命令:目录 / 命令 / 目录”，但一级只按第 3 列目录归并排序；
    # FILENAME 判断兼容空历史（NR==FNR 会把后续候选误判为历史）。
    ordered="$(awk -F '\t' '
      FILENAME == ARGV[1] {
        key = tolower($3)
        if ($3 != "" && !seen[key]++) order[++n] = key
        next
      }
      { key = tolower($1); row[key] = $0; source[++m] = key }
      END {
        for (i = 1; i <= n; i++) if (order[i] in row) print row[order[i]]
        for (i = 1; i <= m; i++) if (!(source[i] in seen)) print row[source[i]]
      }
    ' "$history" <(printf '%s\n' "$rows"))"
  fi
  if [ -r "$pins" ]; then
    # FILENAME 判断而非 NR==FNR：pins 为空文件时后者会把后续记录全吞掉。
    awk '
      function directory(value) {
        if (value ~ /^(gh-dash|lazygit|yazi|neovim):/) sub(/^[^:]*:/, "", value)
        return value
      }
      FILENAME == ARGV[1] {
        pin = directory($0); key = tolower(pin)
        if (pin != "" && !seen[key]++) pinned_order[++n] = key
        next
      }
      { key = tolower($1); row[key] = $0; source[++m] = key }
      END {
        for (i = 1; i <= n; i++)
          if (pinned_order[i] in row) {
            print row[pinned_order[i]] "\t" row[pinned_order[i]] " [*]"
            pinned[pinned_order[i]] = 1
          }
        for (i = 1; i <= m; i++)
          if (!(source[i] in pinned)) print row[source[i]] "\t" row[source[i]]
      }
    ' "$pins" <(printf '%s\n' "$ordered")
  else
    awk '{ print $0 "\t" $0 }' <<< "$ordered"
  fi
}

case "${1:-}" in
  --list) render_menu; exit 0 ;;
  --toggle-pin) toggle_pin "${2:-}"; exit 0 ;;
esac

menu="$(render_menu)"
[ -n "$menu" ] || exit 0
selection="$(
  printf '%s\n' "$menu" | fzf --delimiter=$'\t' --with-nth=2 --cycle --reverse \
    --expect=ctrl-g,ctrl-d,ctrl-y,ctrl-v \
    --header 'Directory (enter: command, ctrl-p: pin; C-g: lazygit, C-d: gh-dash, C-y: yazi, C-v: neovim)' \
    --bind "ctrl-p:execute-silent('$0' --toggle-pin {1})+reload('$0' --list)"
)" || exit 0
# --expect 首行是按键（Enter 为空），第二行才是所选目录。
key="$(printf '%s\n' "$selection" | sed -n '1p')"
row="$(printf '%s\n' "$selection" | sed -n '2p')"
target="$(printf '%s' "$row" | cut -f1)"
[ -n "$target" ] || exit 0

case "$key" in
  ctrl-g) kind=lazygit ;;
  ctrl-d) kind=gh-dash ;;
  ctrl-y) kind=yazi ;;
  ctrl-v) kind=neovim ;;
  '')
    kind="$(printf 'gh-dash\nlazygit\nyazi\nneovim\n' | fzf --cycle --reverse \
      --header "$target: command")" || exit 0
    ;;
  *) exit 0 ;;
esac

launch "$kind" "$target"
