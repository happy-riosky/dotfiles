#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# A literal '%' directly before a '#{}' or '#(...)' expansion is consumed by
# strftime on Linux/Termux before tmux can expand the command. The unexpanded
# plugin path then leaks into the status bar as plain text (seen on Termux:
# "16%(/data/data/com.termux/files/home/.tmux/plugin...").
# Escape a literal '%' as '%%' instead; strip escaped pairs before matching.
test_no_percent_before_hash_expansion() {
  local conf
  while IFS= read -r conf; do
    if sed 's/%%/@@/g' "$conf" | grep -nE '%#\{|%#\('; then
      fail "literal '%' before a '#' expansion in $conf (strftime hazard)"
    fi
  done < <(find "$ROOT/home/.tmux.conf" "$ROOT/home/.tmux" \
    -name '*.tmux.conf' -type f 2>/dev/null)
}

# Plugins executed by TPM run via run-shell with the tmux SERVER's PATH,
# captured at server start -- it may lack ~/.local/bin.
# .tmux.conf must prepend user-local bins to the global environment BEFORE
# TPM is initialized, so plugin detection and source-file reloads both work.
test_server_path_fix_precedes_tpm() {
  local conf="$ROOT/home/.tmux.conf"
  grep -q "tmux set-environment -g PATH" "$conf" || \
    fail '.tmux.conf does not fix the server PATH for plugins'
  [[ "$(grep -n "run '~/.tmux/plugins/tpm/tpm'" "$conf" | cut -d: -f1)" -gt \
     "$(grep -n 'tmux set-environment -g PATH' "$conf" | cut -d: -f1)" ]] || \
    fail '.tmux.conf initializes TPM before fixing the server PATH'
}

# yazi requires TERM and TERM_PROGRAM to be refreshed from the attaching
# client (https://yazi-rs.github.io/docs/image-preview). The update-environment
# override replaces tmux's default wholesale, so it must carry them explicitly.
test_update_environment_keeps_term_vars() {
  local conf="$ROOT/home/.tmux.conf"
  local vars v has_term=0 has_tp=0
  vars=$(sed -n 's/^set -g update-environment "\(.*\)"$/\1/p' "$conf")
  [ -n "$vars" ] || fail 'update-environment override not found in .tmux.conf'
  for v in $vars; do
    [ "$v" = "TERM" ] && has_term=1
    [ "$v" = "TERM_PROGRAM" ] && has_tp=1
  done
  [ "$has_term" = 1 ] || fail 'update-environment is missing TERM (yazi requirement)'
  [ "$has_tp" = 1 ] || fail 'update-environment is missing TERM_PROGRAM (yazi requirement)'
}

# prefix+O 契约：ocv-client+真实 ocv 优先、opencode 兜底；都缺则不开窗。
test_prefix_o_fallback_chain() {
  local conf="$ROOT/home/.tmux.conf"
  grep -qE "^bind( -N '[^']*')? O run " "$conf" || \
    fail 'prefix+O must be a guarded run-shell binding'
  grep -q 'command -v ocv-client' "$conf" && grep -q 'command -v ocv ' "$conf" || \
    fail 'prefix+O does not require both OCV wrapper and binary'
  grep -q 'else command -v opencode' "$conf" || \
    fail 'prefix+O does not fall back to official opencode'
  grep -qF '[ -n "$app" ] && tmux new-window' "$conf" || \
    fail 'prefix+O missing empty-guard: neither binary must open a window'
}

# V2 OCV titles use "OCV | ..." while official OpenCode uses "OC | ...".
# Both must take the session-title branch instead of falling back to node.
test_opencode_v2_session_title() {
  local conf="$ROOT/home/.tmux.conf"
  grep -qF '#{m:OC* | *,#{pane_title}}' "$conf" || \
    fail 'automatic-rename-format must recognize both OC and OCV session titles'
}

# tmux strips backslashes while defining and expanding is_page. A path prefix
# relying on \S\/ therefore disappears; use a backslash-free prefix so a V2
# binary reported by ps as /full/path/to/opencode still receives PgUp.
test_opencode_v2_page_keys() {
  local conf="$ROOT/home/.tmux.conf" page_re expanded_re comm
  page_re="$(sed -n '/^is_page=/,/^bind -n PPage/ {
    s/^  grep -iqE '\''\(.*\)'\''"$/\1/p
  }' "$conf")"
  [ -n "$page_re" ] || fail 'could not extract is_page regex'
  expanded_re="$(printf '%s\n' "$page_re" | sed 's/\\//g')"
  for comm in \
    'S+   /Users/test/.nvm/opencode/bin/opencode' \
    'S+   /Users/test/.cache/ocv/bin/.ocv' \
    'S+   /usr/bin/python3' \
    'S+   /opt/venv/bin/python3.11'; do
    printf '%s\n' "$comm" | grep -qE "$expanded_re" || \
      fail "is_page loses OpenCode after tmux expansion: $comm"
  done
}

# prefix+. 换号契约：dense 编号下 stock 裸 move-window 必报 index in use，
# 被占号必须 park 到 :999 再 -b 插入落位；空缺号才直接 move。占位符必须
# %1——command-prompt 只替换首个 %%（man 语义），%1 才全替换；模板多处
# %% 会让后续 move-window 收到字面 %%（实测翻车），故禁用 %%。
test_prefix_dot_renumber_binding() {
  local conf="$ROOT/home/.tmux.conf" line
  grep -qE "^bind( -N '[^']*')? \. command-prompt" "$conf" || \
    fail 'prefix+. must stay a command-prompt binding'
  line="$(grep -E "^bind( -N '[^']*')? \. " "$conf")"
  case "$line" in *%%*) \
    fail 'prefix+. template must not use %% (only first occurrence is substituted)' ;; \
  esac
  case "$line" in *%1*%1*) ;; *) \
    fail 'prefix+. template needs %1 (all-occurrence substitution) at least twice' ;; \
  esac
  grep -qF 'grep -q ^%1:' "$conf" || \
    fail 'prefix+. must probe target-index occupancy before choosing branch'
  grep -qF 'move-window -t :999; move-window -b -t :%1' "$conf" || \
    fail 'prefix+. occupied branch must park at :999 then insert with -b'
}

# prefix+< 搬窗菜单契约：子菜单由 move-window.sh 生成，目标一律 `<sid>:`（下一个
# 空号，避免 index in use）。stay 必须门控 session_windows>1——搬走唯一窗口会
# 销毁源 session、杀掉附着客户端；follow 先 switch-client 再 move-window，顺序
# 反了客户端随源 session 销毁退出，故单窗口可整窗逃生。
# 菜单项命令以单个 argv 传给 display-menu，分号不转义才是分隔符（写 \; 会变成
# 字面分号、整条命令静默失效，实测），故断言命令里没有 \;。
test_move_window_menu() (
  local conf="$ROOT/home/.tmux.conf" script="$ROOT/home/.tmux/scripts/move-window.sh"
  grep -qF "Swap Left' l { swap-window -d -t :-1 }" "$conf" || \
    fail 'Swap Left must use -d so focus follows the window'
  grep -qF "Swap Right' r { swap-window -d -t :+1 }" "$conf" || \
    fail 'Swap Right must use -d so focus follows the window'
  grep -qF "Swap Marked' s { swap-window -d }" "$conf" || \
    fail 'Swap Marked must use -d so focus follows the window'
  grep -qF "#{?#{>:#{session_windows},1},,-}Move to Session' M {" "$conf" || \
    fail 'Move to Session menu item must be guarded by session_windows>1'
  grep -qF "'Move + Follow' F {" "$conf" || \
    fail 'Move + Follow menu item missing'
  grep -qF 'move-window.sh ##{q:socket_path} ##{q:client_name} ##{q:window_id} ##{q:session_id} stay' "$conf" || \
    fail 'Move to Session must call move-window.sh in stay mode with the client'
  grep -qF 'move-window.sh ##{q:socket_path} ##{q:client_name} ##{q:window_id} ##{q:session_id} follow' "$conf" || \
    fail 'Move + Follow must call move-window.sh in follow mode with the client'
  bash "$script" >/dev/null 2>&1 && \
    fail 'move-window.sh must reject missing arguments'
  command -v tmux >/dev/null || { echo 'SKIP: move window menu test requires tmux'; return; }

  local socket="dotfiles-move-test-$$" solo_socket="dotfiles-move-solo-$$"
  local src dst third win odd only_sid only_win out cmds
  test_tmux() { tmux -L "$socket" -f /dev/null "$@"; }
  test_solo() { tmux -L "$solo_socket" -f /dev/null "$@"; }
  trap 'test_tmux kill-server >/dev/null 2>&1 || true; test_solo kill-server >/dev/null 2>&1 || true' EXIT
  src=$(test_tmux new-session -dP -F '#{session_id}' -s src -x 100 -y 30 'sleep 60')
  dst=$(test_tmux new-session -dP -F '#{session_id}' -s dst -x 100 -y 30 'sleep 60')
  # `|` 合法的 session 名：标签/命令字段必须用 tab 分隔才不被名字污染。
  odd=$(test_tmux new-session -dP -F '#{session_id}' -s 'we|ird' -x 100 -y 30 'sleep 60')
  win=$(test_tmux new-window -dP -F '#{window_id}' -t src:1 'sleep 60')
  run_menu() { bash "$script" "$(test_tmux display -p '#{socket_path}')" tty "$win" "$src" "$@"; }

  out=$(run_menu stay --print)
  [ "$(printf '%s\n' "$out" | cut -f1 | tr '\n' ' ')" = '1 2 n ' ] || \
    fail 'move menu must number the other sessions 1..n and add n for New Session'
  [ "$(printf '%s\n' "$out" | cut -f2 | LC_ALL=C sort | tr '\n' ' ')" = 'New Session dst we|ird ' ] || \
    fail 'move menu labels must keep session names intact (tab-separated fields)'
  cmds=$(printf '%s\n' "$out" | cut -f3)
  grep -qxF "move-window -s '$win' -t '$dst:'" <<< "$cmds" || \
    fail 'move menu must target the session next free index (trailing colon)'
  grep -qxF "move-window -s '$win' -t '$odd:'" <<< "$cmds" || \
    fail 'move menu must list every other session'
  new_cmd=$(printf '%s\n' "$out" | awk -F '\t' '$1 == "n" { print $3 }')
  grep -q '^command-prompt ' <<< "$new_cmd" || \
    fail 'New Session item must open a command-prompt'
  grep -qF "@move-new-name '%%'" <<< "$new_cmd" || \
    fail 'New Session prompt must pass input through the single-quote-escaped option'
  grep -qF "$script" <<< "$new_cmd" || \
    fail 'New Session callback must invoke move-window.sh new'
  printf '%s\n' "$out" | grep -v '^n	' | grep -qF "$src" && \
    fail 'move menu must not offer the source session'

  out=$(run_menu follow --print)
  cmds=$(printf '%s\n' "$out" | cut -f3)
  grep -qxF "switch-client -c 'tty' -t '$dst' ; move-window -s '$win' -t '$dst:'" <<< "$cmds" || \
    fail 'follow mode must switch the client before moving (unescaped ; separator)'
  case "$out" in *'\;'*) fail 'menu command must not escape the ; separator' ;; esac

  test_tmux move-window -s "$win" -t "$dst:"
  test_tmux list-windows -t "$dst" -F '#{window_index} #{window_id}' | grep -qx "1 $win" || \
    fail 'move-window must land the window on the destination next free index'
  test_tmux list-windows -t "$src" -F '#{window_id}' | grep -qx "$win" && \
    fail 'move-window must remove the window from the source session'

  test_tmux set-option -w -t "$win" @move-new-name 'new|sess'
  run_menu stay new
  fresh_sid=$(test_tmux list-sessions -F '#{session_id} #{session_name}' |
    awk '$2 == "new|sess" { print $1 }')
  [ -n "$fresh_sid" ] || fail 'New Session must create the named session'
  [ "$(test_tmux list-windows -t "$fresh_sid" -F '#{window_index}:#{window_id}:#{window_active}')" = \
    "0:$win:1" ] || fail 'New Session must hold only the moved window'
  test_tmux list-windows -t "$dst" -F '#{window_id}' | grep -qx "$win" && \
    fail 'New Session must remove the window from its source session'
  [ -z "$(test_tmux show-options -w -v -t "$win" @move-new-name 2>/dev/null || true)" ] || \
    fail 'New Session must clear the temporary window option'

  only_sid=$(test_solo new-session -dP -F '#{session_id}' -s only -x 100 -y 30 'sleep 60')
  only_win=$(test_solo display -p -t "$only_sid:" '#{window_id}')
  if ! out=$(bash "$script" "$(test_solo display -p '#{socket_path}')" tty \
    "$only_win" "$only_sid" stay --print); then
    fail 'move-window.sh must exit 0 when there is no other session'
  fi
  [ "$(printf '%s\n' "$out" | cut -f1)" = n ] || \
    fail 'move menu without another session must still offer New Session'
)

test_merge_window() (
  local script="$ROOT/home/.tmux/scripts/merge-window.sh"
  grep -qF "Merge Left' L {" "$ROOT/home/.tmux.conf" && \
    grep -qF "Merge Right' R {" "$ROOT/home/.tmux.conf" && \
    grep -qF 'Respawn P {' "$ROOT/home/.tmux.conf" || \
    fail 'prefix+< menu must bind Merge Left/Right to L/R and Respawn to P'
  command -v tmux >/dev/null || { echo 'SKIP: merge window integration test requires tmux'; return; }

  local socket="dotfiles-merge-test-$$" session left source right before
  test_tmux() { tmux -L "$socket" -f /dev/null "$@"; }
  trap 'test_tmux kill-server >/dev/null 2>&1 || true' EXIT
  session=$(test_tmux new-session -dP -F '#{session_id}' -s merge -x 100 -y 30 'sleep 60')
  left=$(test_tmux display-message -pt "$session:" '#{window_id}')
  source=$(test_tmux new-window -dP -F '#{window_id}' -t "$session:5" 'sleep 60')
  right=$(test_tmux new-window -dP -F '#{window_id}' -t "$session:9" 'sleep 60')
  test_tmux split-window -d -t "$source" 'sleep 60'
  test_tmux set-option -t "$session" renumber-windows on
  test_tmux select-window -t "$source"
  before=$({ test_tmux list-panes -t "$left" -F '#{pane_id}:#{pane_pid}';
             test_tmux list-panes -t "$source" -F '#{pane_id}:#{pane_pid}'; } | sort)
  run_merge() {
    bash "$script" "$(test_tmux display-message -p '#{socket_path}')" "$session" "$@"
  }

  run_merge "$source" left || fail 'merge into previous window failed'
  [ "$(test_tmux list-panes -t "$left" -F '#{pane_id}:#{pane_pid}' | sort)" = "$before" ] || \
    fail 'merge must preserve all pane IDs and processes'
  [ "$(test_tmux list-windows -t "$session" -F '#{window_id}')" = "$(printf '%s\n' "$left" "$right")" ] || \
    fail 'merge must remove only the emptied source window'
  [ "$(test_tmux display-message -pt "$session:" '#{window_id}')" = "$left" ] || \
    fail 'merge must select the destination window'
  run_merge "$left" left || fail 'merging left at the first window should be a no-op'
  run_merge "$right" right || fail 'merging right at the last window should be a no-op'
  [ "$(test_tmux list-panes -t "$left" -F '#{pane_id}:#{pane_pid}' | sort)" = "$before" ] || \
    fail 'merge must not wrap around'

  before=$( { printf '%s\n' "$before"; test_tmux list-panes -t "$right" -F '#{pane_id}:#{pane_pid}'; } | sort)
  run_merge "$left" right || fail 'merge into next window failed'
  [ "$(test_tmux list-panes -t "$right" -F '#{pane_id}:#{pane_pid}' | sort)" = "$before" ] || \
    fail 'merge right must preserve all pane IDs and processes'
  [ "$(test_tmux list-windows -t "$session" -F '#{window_id}')" = "$right" ] || \
    fail 'merge right must remove the emptied source window'
)

# prefix+C-k 命令面板契约：经受管 palette.sh 启动；gh-dash 在选定仓库 cwd
# 交给 gd 原生解析 remote，yazi/lazygit 同享 recentrepos；收尾必须
# destroy-unattached（防 prefix+d 泄漏游离会话）。tmux >= 3.8 双绑定：非模态
# floating pane 传 --direct 直接 exec 应用（无嵌套会话）；display-popup
# 绑定保留为 <3.8 平台 fallback。
test_palette_binding() {
  local conf="$ROOT/home/.tmux.conf" script="$ROOT/home/.tmux/scripts/palette.sh"
  grep -qE "^bind( -N '[^']*')? C-k display-popup" "$conf" || \
    fail 'prefix+C-k legacy display-popup binding missing (<3.8 fallback)'
  grep -qE "bind( -N '[^']*')? C-k new-pane .*palette\.sh --direct" "$conf" || \
    fail 'prefix+C-k 3.8+ floating pane binding missing'
  grep -qF "~/.tmux/scripts/palette.sh" "$conf" || \
    fail 'prefix+C-k must launch the managed palette script'
  grep -qF 'new-session -c "$repo" gd' "$script" || \
    fail 'palette.sh gh-dash branch must launch gd at the selected repo'
  grep -qF 'new-session -c "$repo" -e "LG_CONFIG_FILE=$cfg" lazygit' "$script" || \
    fail 'palette.sh lazygit branch must launch lazygit at the selected repo with LG_CONFIG_FILE'
  grep -qF 'new-session -c "$repo" yazi' "$script" || \
    fail 'palette.sh yazi branch must launch yazi at the selected repo'
  grep -qF 'new-session -c "$proj" nvim .' "$script" || \
    fail 'palette.sh neovim branch must launch nvim at the selected project'
  grep -qF 'set destroy-unattached on' "$script" || \
    fail 'palette.sh must end in a destroy-unattached nested session'
  grep -qF 'exec gd' "$script" || \
    fail 'palette.sh --direct must exec gd at the selected repo'
  grep -qF 'exec env LG_CONFIG_FILE="$cfg" lazygit' "$script" || \
    fail 'palette.sh --direct must exec lazygit with LG_CONFIG_FILE'
  grep -qF 'exec yazi' "$script" || \
    fail 'palette.sh --direct must exec yazi at the selected repo'
  grep -qF 'exec nvim .' "$script" || \
    fail 'palette.sh --direct must exec nvim at the selected project'
  ! grep -q 'GH_REPO' "$script" || \
    fail 'palette.sh gh-dash branch must use cwd remote detection, not GH_REPO'
  [ "$(grep -c 'fzf .*--cycle' "$script")" = 2 ] || \
    fail 'palette.sh both fzf levels must wrap from first to last with arrowUp'
  grep -qF -- '--with-nth=2' "$script" || \
    fail 'palette.sh first level must render the directory display field (pin marker) via field 2'
  grep -qF -- '--expect=ctrl-g,ctrl-d,ctrl-y,ctrl-v' "$script" || \
    fail 'palette.sh first level must expose all four direct command keys'
  grep -qF "ctrl-p:execute-silent('\$0' --toggle-pin {1})" "$script" || \
    fail 'palette.sh must bind ctrl-p to pin toggling'
  grep -qF "+reload('\$0' --list)" "$script" || \
    fail 'palette.sh ctrl-p reload must reuse palette.sh --list'
}

# 3.8 浮窗层契约：八个内容型绑定逐键有 new-pane 门控 + <3.8
# display-popup fallback；C-l 组装 LG_CONFIG_FILE；C-p（ipython）已移除。
test_floating_pane_bindings() {
  local conf="$ROOT/home/.tmux.conf" key marker
  for spec in 'C-l lazygit' 'C-y yazi' 'C-g askai' 'C-t zsh' 'C-d gd' \
    'C-f rmpc' 'C-s sisyphus.sh --direct' 'C-v nvim'; do
    key=${spec%% *}; marker=${spec#* }
    grep -qE "^bind( -N '[^']*')? $key display-popup" "$conf" || \
      fail "prefix+$key legacy display-popup binding missing (<3.8 fallback)"
    grep -qE "bind( -N '[^']*')? $key new-pane .*$marker" "$conf" || \
      fail "prefix+$key 3.8+ floating pane binding missing"
  done
  grep -qE "bind( -N '[^']*')? C-l new-pane .*LG_CONFIG_FILE" "$conf" || \
    fail 'prefix+C-l floating pane must assemble LG_CONFIG_FILE'
  grep -qF 'cfg=\$HOME/.config/lazygit/config.yml; t=\$HOME/.config/lazygit/tinty.yml; [ -f \$t ] && cfg=\$cfg,\$t; exec env LG_CONFIG_FILE=\$cfg lazygit' "$conf" || \
    fail 'prefix+C-l floating pane must escape shell vars from tmux load-time expansion'
  grep -qE "bind( -N '[^']*')? C-v new-pane -x 90% -y 90% -X 5% -Y 5% -c '#{pane_current_path}'" "$conf" || \
    fail 'prefix+C-v floating pane must preserve geometry and pane cwd'
  grep -qE "bind( -N '[^']*')? C-v new-pane .*command -v nvim .*exec nvim -c .*nnoremap q :qa<CR>.*Telescope find_files" "$conf" || \
    fail 'prefix+C-v floating pane must preserve guarded direct nvim search startup'
  ! grep 'C-v new-pane' "$conf" | grep -q 'new-session' || \
    fail 'prefix+C-v floating pane must not start a nested tmux session'
  grep -qF 'join-pane -h -t !' "$conf" || \
    fail 'prefix+V horizontal join missing'
  grep -qF 'join-pane -v -t !' "$conf" || \
    fail 'prefix+S vertical join missing'
  grep -qF '#{e|>:#{window_panes},1}' "$conf" || \
    fail 'prefix+V/S single-pane fallback guard missing'
  grep -qF "break-pane -W -x 80% -y 80% -X 10% -Y 10%" "$conf" || \
    fail 'prefix+V/S float default size/position missing'
  grep -qF "fill-character \"#{?is_inside,#[bg=\$G3] " \
    "$ROOT/home/.tmux/scripts/tmux-power.tmux" || \
    fail 'floating backdrop fill-character takeover missing'
  ! grep -q 'bind C-p' "$conf" || \
    fail 'prefix+C-p ipython binding should be removed'
}

test_sisyphus_direct() {
  local tmp vault
  tmp="$(mktemp -d)"
  vault="$tmp/home/Documents/Obsidian/sisyphus"
  mkdir -p "$vault" "$tmp/bin"
  : > "$vault/sisyphus.md"
  printf '#!/usr/bin/env bash\npwd > "%s/nvim.cwd"; printf "%%s\n" "$@" > "%s/nvim.args"\n' \
    "$tmp" "$tmp" > "$tmp/bin/nvim"
  printf '#!/usr/bin/env bash\nprintf "%%s\n" "$@" > "%s/tmux.args"\n' \
    "$tmp" > "$tmp/bin/tmux"
  chmod +x "$tmp/bin/nvim" "$tmp/bin/tmux"
  HOME="$tmp/home" PATH="$tmp/bin:$PATH" \
    bash "$ROOT/home/.tmux/scripts/sisyphus.sh" --direct
  [ ! -e "$tmp/tmux.args" ] || fail 'sisyphus --direct must not start a nested tmux session'
  [ "$(cat "$tmp/nvim.cwd")" = "$vault" ] || fail 'sisyphus --direct launched nvim outside the vault'
  grep -qxF -- '-c' "$tmp/nvim.args" || fail 'sisyphus --direct lost nvim -c'
  grep -qxF 'nnoremap q :wqa<CR>' "$tmp/nvim.args" || fail 'sisyphus --direct lost q mapping'
  grep -qxF "$vault/sisyphus.md" "$tmp/nvim.args" || fail 'sisyphus --direct opened the wrong note'
  rm -rf "$tmp"
}

# palette neovim 提取契约：project.nvim 的 write_history 写单行紧凑 JSON
# （vim.json.encode 无 indent），import/export 路径写多行 pretty——两种
# 布局都必须提出全部条目（按行 sed 在紧凑格式贪婪只命中末条）。端到端驱动真实 palette.sh：假 fzf（ctrl-v 直达末项目录）+ 假 tmux 捕获参数；
# --direct 模式另以假 nvim 桩断言 exec 落位（cwd = 选定项目根）。
test_palette_neovim_extraction() {
  local tmp fmt hist
  tmp="$(mktemp -d)"
  hist=".local/share/nvim/project_nvim/project_history.json"
  mkdir -p "$tmp/home/.local/share/nvim/project_nvim" "$tmp/bin"
  printf '#!/usr/bin/env bash\nin="$(cat)"; printf "%%s\\n" "$in" >> "%s/fzf.stdin"; printf "ctrl-v\\n"; printf "%%s\\n" "$in" | tail -1\n' "$tmp" > "$tmp/bin/fzf"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "%s/tmux.args"\n' "$tmp" > "$tmp/bin/tmux"
  printf '#!/usr/bin/env bash\npwd > "%s/nvim.cwd"; printf "%%s\\n" "$@" > "%s/nvim.args"\n' "$tmp" "$tmp" > "$tmp/bin/nvim"
  chmod +x "$tmp/bin/fzf" "$tmp/bin/tmux" "$tmp/bin/nvim"
  printf '[{"name":"a","path":"%s"},{"name":"b","path":"%s"}]' "$ROOT" "$ROOT/home" \
    > "$tmp/home/$hist"
  printf '[\n {\n  "path": "%s",\n  "name": "a"\n },\n {\n  "path": "%s",\n  "name": "b"\n }\n]' \
    "$ROOT" "$ROOT/home" > "$tmp/pretty.json"
  for fmt in compact pretty; do
    [ "$fmt" = pretty ] && cp "$tmp/pretty.json" "$tmp/home/$hist"
    rm -f "$tmp/tmux.args" "$tmp/fzf.stdin" \
      "$tmp/home/.local/state/tmux/palette.tsv"
    if ! HOME="$tmp/home" CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
      bash "$ROOT/home/.tmux/scripts/palette.sh"; then
      fail "palette.sh neovim branch exited nonzero on $fmt fixture"
    fi
    [ -f "$tmp/tmux.args" ] || \
      fail "palette.sh neovim branch never launched tmux on $fmt fixture"
    grep -qF "$ROOT"$'\t' "$tmp/fzf.stdin" || \
      fail "palette.sh neovim extraction incomplete on $fmt fixture (first project missing)"
    grep -qF "$ROOT/home"$'\t' "$tmp/fzf.stdin" || \
      fail "palette.sh neovim extraction incomplete on $fmt fixture (second project missing)"
    grep -qF -- "-c" "$tmp/tmux.args" || \
      fail "palette.sh neovim branch missing -c on $fmt fixture"
    grep -qF "$ROOT/home" "$tmp/tmux.args" || \
      fail "palette.sh neovim branch launched the wrong project on $fmt fixture"
    # --direct：不经 tmux，exec nvim 于选定项目根（tail -1 = 第二项）
    rm -f "$tmp/nvim.cwd" "$tmp/nvim.args" "$tmp/fzf.stdin" \
      "$tmp/home/.local/state/tmux/palette.tsv"
    if ! HOME="$tmp/home" CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
      bash "$ROOT/home/.tmux/scripts/palette.sh" --direct; then
      fail "palette.sh --direct neovim branch exited nonzero on $fmt fixture"
    fi
    [ -f "$tmp/nvim.cwd" ] || \
      fail "palette.sh --direct never exec'd nvim on $fmt fixture"
    [ "$(cat "$tmp/nvim.cwd")" = "$ROOT/home" ] || \
      fail "palette.sh --direct nvim cwd wrong on $fmt fixture"
    grep -qxF '.' "$tmp/nvim.args" || \
      fail "palette.sh --direct nvim args wrong on $fmt fixture"
  done
  rm -rf "$tmp"
}

# 无目录来源必须静默退出；可读取但为空的历史不得吞掉一级目录。
test_palette_empty_state() {
  local tmp
  tmp="$(mktemp -d)"
  mkdir -p "$tmp/home/.config/lazygit" "$tmp/state/tmux" "$tmp/bin"
  : > "$tmp/home/.config/lazygit/state.yml"
  : > "$tmp/state/tmux/palette.tsv"
  cat > "$tmp/bin/fzf" <<EOF
#!/usr/bin/env bash
: > "$tmp/fzf.called"
cat
exit 1
EOF
  chmod +x "$tmp/bin/fzf"

  run_palette() {
    HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" \
      CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
      bash "$ROOT/home/.tmux/scripts/palette.sh" "$@"
  }

  run_palette --list > "$tmp/list.out"
  [ ! -s "$tmp/list.out" ] || fail 'palette --list emitted a row without directory sources'
  run_palette
  [ ! -e "$tmp/fzf.called" ] || fail 'palette opened fzf without directory sources'

  printf 'recentrepos:\n    - %s\n    - %s\n' "$ROOT" "$ROOT/home" \
    > "$tmp/home/.config/lazygit/state.yml"
  run_palette --list > "$tmp/list.out"
  [ "$(wc -l < "$tmp/list.out" | tr -d ' ')" = 2 ] || \
    fail 'palette empty history swallowed directory candidates'
  [ "$(sed -n 1p "$tmp/list.out" | cut -f1)" = "$ROOT" ] || \
    fail 'palette empty history changed source order'
  rm -rf "$tmp"
}

# palette 目录优先契约：一级合并目录来源并去重；Enter 经二级命令菜单，
# 四个快捷键直达且只跑一级 fzf；目录 MRU 跨命令生效，任一级取消不得改历史。
test_palette_directory_flow() {
  local tmp hist key kind app spec
  tmp="$(mktemp -d)"
  hist="$tmp/state/tmux/palette.tsv"
  mkdir -p "$tmp/home/.config/lazygit" \
    "$tmp/home/.local/share/nvim/project_nvim" "$tmp/bin"
  printf 'recentrepos:\n    - %s\n    - %s\n' "$ROOT" "$ROOT/home" \
    > "$tmp/home/.config/lazygit/state.yml"
  # 与 recentrepos 故意完全重复：一级仍只能出现两个目录。
  printf '[{"path":"%s"},{"path":"%s"}]' "$ROOT" "$ROOT/home" \
    > "$tmp/home/.local/share/nvim/project_nvim/project_history.json"
  cat > "$tmp/bin/fzf" <<EOF
#!/usr/bin/env bash
expect=0
for arg in "\$@"; do
  case "\$arg" in --expect=*) expect=1 ;; esac
done
count=0
[ ! -f "$tmp/fzf.count" ] || count="\$(cat "$tmp/fzf.count")"
count=\$((count + 1))
printf '%s\n' "\$count" > "$tmp/fzf.count"
in="\$(cat)"
printf '%s\n' "\$in" > "$tmp/fzf.stdin.\$count"
[ "\${FZF_CANCEL:-0}" != 1 ] || exit 1
[ "\${FZF_CANCEL_AT:-0}" != "\$count" ] || exit 1
selection="\${FZF_SELECTION:-}"
if [ "\$count" = 1 ] && [ -n "\${FZF_FIRST_SELECTION:-}" ]; then
  selection="\$FZF_FIRST_SELECTION"
elif [ "\$count" = 2 ] && [ -n "\${FZF_SECOND_SELECTION:-}" ]; then
  selection="\$FZF_SECOND_SELECTION"
fi
selected=""
if [ -n "\$selection" ]; then
  selected="\$(printf '%s\n' "\$in" | awk -F '\\t' -v selected="\$selection" '\$1 == selected || \$2 == selected || \$0 == selected { print; exit }')"
fi
[ -n "\$selected" ] || selected="\$(printf '%s\n' "\$in" | tail -1)"
[ "\$expect" = 0 ] || printf '%s\n' "\${FZF_KEY:-}"
printf '%s\n' "\$selected"
EOF
  printf '#!/usr/bin/env bash\npwd > "%s/lazygit.cwd"\n' "$tmp" > "$tmp/bin/lazygit"
  printf '#!/usr/bin/env bash\npwd > "%s/yazi.cwd"\n' "$tmp" > "$tmp/bin/yazi"
  printf '#!/usr/bin/env bash\npwd > "%s/gd.cwd"; env | grep -q "^GH_REPO=" && : > "%s/gd.env" || true\n' \
    "$tmp" "$tmp" > "$tmp/bin/gd"
  printf '#!/usr/bin/env bash\npwd > "%s/nvim.cwd"; printf "%%s\\n" "$@" > "%s/nvim.args"\n' \
    "$tmp" "$tmp" > "$tmp/bin/nvim"
  chmod +x "$tmp/bin/fzf" "$tmp/bin/lazygit" "$tmp/bin/yazi" "$tmp/bin/gd" "$tmp/bin/nvim"

  run_palette() {
    HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" \
      CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
      bash "$ROOT/home/.tmux/scripts/palette.sh" "$@"
  }

  # Enter：目录 -> 四个命令 -> 启动；第二个 fzf 不得再夹带其他入口。
  FZF_FIRST_SELECTION="$ROOT" FZF_SECOND_SELECTION=neovim run_palette --direct
  [ "$(cat "$tmp/fzf.count")" = 2 ] || fail 'palette Enter did not open exactly two fzf levels'
  [ "$(cat "$tmp/fzf.stdin.2")" = $'gh-dash\nlazygit\nyazi\nneovim' ] || \
    fail 'palette second level must contain exactly the four commands'
  [ "$(cat "$tmp/nvim.cwd")" = "$ROOT" ] || fail 'palette second-level neovim cwd wrong'
  [ "$(head -1 "$hist" | cut -f1)" = "neovim:$ROOT" ] || \
    fail 'palette second-level selection did not update history'

  # 快捷键：当前目录直接交给对应命令，绝不进入二级 fzf。
  for spec in 'ctrl-g lazygit' 'ctrl-d gh-dash' 'ctrl-y yazi' 'ctrl-v neovim'; do
    key=${spec%% *}
    kind=${spec#* }
    app="$kind"
    [ "$kind" != gh-dash ] || app=gd
    [ "$kind" != neovim ] || app=nvim
    rm -f "$tmp/fzf.count" "$tmp/$app.cwd"
    FZF_KEY="$key" FZF_FIRST_SELECTION="$ROOT/home" run_palette --direct
    [ "$(cat "$tmp/fzf.count")" = 1 ] || fail "palette $key opened a second fzf"
    [ "$(cat "$tmp/$app.cwd")" = "$ROOT/home" ] || fail "palette $key launched $kind in the wrong directory"
  done
  grep -qxF '.' "$tmp/nvim.args" || fail 'palette ctrl-v must open nvim with .'
  [ ! -e "$tmp/gd.env" ] || fail 'palette gh-dash must not inject GH_REPO'

  # 两个来源的重复目录只出现一次；最近使用的目录置顶，取消不改历史。
  cp "$hist" "$tmp/history.before"
  rm -f "$tmp/fzf.count"
  FZF_CANCEL=1 run_palette
  cp "$tmp/fzf.stdin.1" "$tmp/menu"
  [ "$(wc -l < "$tmp/menu" | tr -d ' ')" = 2 ] || fail 'palette first level did not deduplicate directories'
  [ "$(sed -n 1p "$tmp/menu" | cut -f1)" = "$ROOT/home" ] || \
    fail 'palette most recently used directory is not first'
  [ "$(sed -n 2p "$tmp/menu" | cut -f1)" = "$ROOT" ] || \
    fail 'palette directory MRU order is not preserved'
  cmp -s "$hist" "$tmp/history.before" || fail 'palette first-level cancel modified history'

  cp "$hist" "$tmp/history.before"
  rm -f "$tmp/fzf.count" "$tmp/lazygit.cwd"
  FZF_FIRST_SELECTION="$ROOT" FZF_CANCEL_AT=2 run_palette --direct
  [ "$(cat "$tmp/fzf.count")" = 2 ] || fail 'palette second-level cancel did not reach the command menu'
  [ ! -e "$tmp/lazygit.cwd" ] || fail 'palette second-level cancel launched a command'
  cmp -s "$hist" "$tmp/history.before" || fail 'palette second-level cancel modified history'
  rm -rf "$tmp"
}

# palette pin 契约：目录级 --toggle-pin 幂等切换；旧“命令:目录”pin 读取时
# 归并为目录，再次切换时迁移为裸路径。pinned 固定一级顶部且带 [*]，其余项
# 保持 MRU；--list 输出必须与主流程 fzf stdin 逐字节一致。
test_palette_pins() {
  local tmp hist
  tmp="$(mktemp -d)"
  hist="$tmp/state/tmux/palette.tsv"
  mkdir -p "$tmp/home/.config/lazygit" "$tmp/state/tmux" "$tmp/bin"
  printf 'recentrepos:\n    - %s\n    - %s\n' "$ROOT" "$ROOT/home" \
    > "$tmp/home/.config/lazygit/state.yml"
  printf 'lazygit:%s\tlazygit\t%s\n' "$ROOT" "$ROOT" > "$hist"
  cat > "$tmp/bin/fzf" <<EOF
#!/usr/bin/env bash
cat > "$tmp/fzf.stdin"
exit 1
EOF
  chmod +x "$tmp/bin/fzf"

  run_palette() {
    HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" \
      CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
      bash "$ROOT/home/.tmux/scripts/palette.sh" "$@"
  }

  run_palette
  [ "$(head -1 "$tmp/fzf.stdin" | cut -f1)" = "$ROOT" ] || \
    fail 'palette directory MRU baseline broken before pin'

  # 旧命令级 pin 在一级仍生效；用裸目录路径取消时一并清理旧别名。
  printf 'yazi:%s\n' "$ROOT/home" > "$tmp/state/tmux/palette-pins"
  run_palette
  [ "$(head -1 "$tmp/fzf.stdin" | cut -f1)" = "$ROOT/home" ] || \
    fail 'legacy command pin was not normalized to its directory'
  run_palette --toggle-pin "$ROOT/home"
  [ ! -s "$tmp/state/tmux/palette-pins" ] || \
    fail 'palette directory unpin did not remove legacy command pin'

  run_palette --toggle-pin "$ROOT/home"
  [ "$(cat "$tmp/state/tmux/palette-pins")" = "$ROOT/home" ] || \
    fail 'palette --toggle-pin did not write a directory pin'

  run_palette
  [ "$(head -1 "$tmp/fzf.stdin" | cut -f1)" = "$ROOT/home" ] || \
    fail 'pinned directory is not first'
  [ "$(head -1 "$tmp/fzf.stdin" | cut -f2)" = "$ROOT/home [*]" ] || \
    fail 'pinned directory is missing the [*] marker'
  [ "$(sed -n 2p "$tmp/fzf.stdin" | cut -f1)" = "$ROOT" ] || \
    fail 'MRU order after pinned directories is not preserved'

  run_palette --list > "$tmp/list.out"
  cmp -s "$tmp/list.out" "$tmp/fzf.stdin" || \
    fail 'palette --list output differs from the main menu'

  run_palette --toggle-pin "$ROOT/home"
  [ ! -s "$tmp/state/tmux/palette-pins" ] || \
    fail 'palette --toggle-pin did not unpin directory'
  run_palette
  [ "$(head -1 "$tmp/fzf.stdin" | cut -f1)" = "$ROOT" ] || \
    fail 'unpin did not restore directory MRU order'
  rm -rf "$tmp"
}

# prefix+S-Left/S-Right 契约：swap 必须 -d（焦点随窗口走，否则留在原槽
# 位）；首/末窗口守卫防 swap -1/+1 环绕；#{window_index} 必须 ## 双写——
# run 绑定参数触发时做格式展开，单写会被外层吞成当前窗口常量。
test_relative_shift_bindings() {
  local conf="$ROOT/home/.tmux.conf"
  grep -qE "^bind( -N '[^']*')? S-Left run " "$conf" || fail 'prefix+S-Left shift binding missing'
  grep -qE "^bind( -N '[^']*')? S-Right run " "$conf" || fail 'prefix+S-Right shift binding missing'
  grep -qF 'tmux swap-window -d -t -1' "$conf" || \
    fail 'S-Left must swap with -d (focus follows the window)'
  grep -qF 'tmux swap-window -d -t +1' "$conf" || \
    fail 'S-Right must swap with -d (focus follows the window)'
  grep -qF '"##{window_index}"' "$conf" || \
    fail 'shift bindings must double-escape #{window_index} (##) for inner tmux'
}

# zen 生命周期契约测试已拆至 tests/tmux-zen.sh（需 tmux 运行时，缺失时跳过）。

# prefix+C-w 布局选择契约：经受管 layout.sh 的 popup 启动；即焚 switcher
# 类（同 T）不做 3.8 new-pane 双绑定——select-layout 必须作用于外层
# 窗口；列表覆盖 stock M-1..M-7 全部七个布局；选择后显式 -t 弹窗内
# runtime 解析的当前窗口。
test_layout_picker_binding() {
  local conf="$ROOT/home/.tmux.conf" script="$ROOT/home/.tmux/scripts/layout.sh" name
  grep -qE "^bind( -N '[^']*')? C-w display-popup" "$conf" || \
    fail 'prefix+C-w layout popup binding missing'
  grep -qF "~/.tmux/scripts/layout.sh" "$conf" || \
    fail 'prefix+C-w must launch the managed layout script'
  ! grep -qE 'bind( -N .[^ ]* .*)? C-w new-pane' "$conf" || \
    fail 'prefix+C-w must stay a popup switcher (no 3.8 floating pane binding)'
  if grep -A2 -E "^bind( -N '[^']*')? C-w display-popup" "$conf" | grep -qE '^ *-[wh] '; then
    fail 'layout popup must inherit the stock popup size'
  fi
  for name in even-horizontal even-vertical main-horizontal main-vertical \
    tiled main-horizontal-mirrored main-vertical-mirrored; do
    grep -q "$name" "$script" || fail "layout.sh is missing the $name entry"
  done
  grep -qF 'zen.sh' "$script" || \
    fail 'layout.sh must launch zen.sh for the zen layout entry'
  grep -qF 'focus-zen' "$script" || \
    fail 'layout.sh is missing the focus-zen entry'
  grep -qF "display-message -p '#{window_id}'" "$script" || \
    fail 'layout.sh must resolve the current window at popup runtime'
  grep -qF 'select-layout -t "$win"' "$script" || \
    fail 'layout.sh must select-layout with the explicit -t window'
  grep -qF 'command -v fzf' "$script" || \
    fail 'layout.sh must guard fzf availability'
  grep -qF 'noinfo' "$script" || \
    fail 'layout picker must hide the preview scroll-offset info (noinfo)'
  grep -qF '#{window_panes}' "$script" || \
    fail 'layout preview must read the live pane count'
  grep -qF 'main-pane-height' "$script" || \
    fail 'layout preview must read main-pane-height (non-even main-* sizing)'
  grep -qF 'main-pane-width' "$script" || \
    fail 'layout preview must read main-pane-width (non-even main-* sizing)'
}

# 布局选择行为契约：fake fzf/tmux 桩驱动真实 layout.sh——fzf 输出所选行
# （裸布局名），Enter 应用所选布局到 display-message 解析出的窗口；
# fzf 取消（130）静默退出、只留窗口探测不得触碰布局；--preview 按
# FZF_PREVIEW_LINES/COLUMNS 把示意图铺满窗格（行数贴合、顶边横贯全宽），
# 各布局互异。
test_layout_picker_flow() {
  local tmp
  tmp="$(mktemp -d)"
  mkdir -p "$tmp/bin"
  cat > "$tmp/bin/fzf" <<EOF
#!/usr/bin/env bash
cat > "$tmp/fzf.stdin"
[ "\${FZF_FAIL:-0}" = 1 ] && exit 130
printf '%s\n' "\${FZF_SELECTION:-}"
EOF
  cat > "$tmp/bin/tmux" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$tmp/tmux.args"
case "\$*" in
  "display-message -p #{window_id}") printf '@7\n' ;;
esac
EOF
  chmod +x "$tmp/bin/fzf" "$tmp/bin/tmux"

  FZF_SELECTION=tiled \
    PATH="$tmp/bin:$PATH" bash "$ROOT/home/.tmux/scripts/layout.sh"
  [ "$(tail -n 1 "$tmp/tmux.args")" = 'select-layout -t @7 tiled' ] || \
    fail 'layout.sh did not apply the selected layout to the resolved window'
  for name in even-horizontal even-vertical main-horizontal main-vertical \
    tiled main-horizontal-mirrored main-vertical-mirrored zen focus-zen; do
    grep -q "$name" "$tmp/fzf.stdin" || fail "layout picker list lost $name"
  done

  # zen 选项不是 tmux 内置布局：不得 select-layout，必须经 zen.sh 在当前
  # 解析出的窗口上进入 zen（fake tmux 记录到 @zen-active 探测即证）。
  rm -f "$tmp/tmux.args"
  FZF_SELECTION=zen PATH="$tmp/bin:$PATH" bash "$ROOT/home/.tmux/scripts/layout.sh"
  ! grep -q '^select-layout ' "$tmp/tmux.args" || \
    fail 'zen layout must not be applied via select-layout'
  grep -q '^show -w -v -t @7 @zen-active$' "$tmp/tmux.args" || \
    fail 'zen layout entry must invoke zen.sh on the resolved window'

  rm -f "$tmp/tmux.args"
  FZF_SELECTION=focus-zen PATH="$tmp/bin:$PATH" bash "$ROOT/home/.tmux/scripts/layout.sh"
  ! grep -q '^select-layout ' "$tmp/tmux.args" || \
    fail 'focus-zen layout must not be applied via select-layout'
  grep -q '^show -w -v -t @7 @zen-active$' "$tmp/tmux.args" || \
    fail 'focus-zen layout entry must invoke zen.sh on the resolved window'

  rm -f "$tmp/tmux.args"
  FZF_FAIL=1 PATH="$tmp/bin:$PATH" bash "$ROOT/home/.tmux/scripts/layout.sh"
  [ "$(wc -l < "$tmp/tmux.args" | tr -d ' ')" = 1 ] || \
    fail 'layout picker cancel must leave only the window probe (no select-layout)'

  local tiled_preview mv_preview zen_preview fzen_preview
  tiled_preview="$(FZF_PREVIEW_LINES=12 FZF_PREVIEW_COLUMNS=40 \
    PATH="$tmp/bin:$PATH" bash "$ROOT/home/.tmux/scripts/layout.sh" --preview tiled)"
  mv_preview="$(FZF_PREVIEW_LINES=12 FZF_PREVIEW_COLUMNS=40 \
    PATH="$tmp/bin:$PATH" bash "$ROOT/home/.tmux/scripts/layout.sh" --preview main-vertical)"
  zen_preview="$(FZF_PREVIEW_LINES=12 FZF_PREVIEW_COLUMNS=40 \
    PATH="$tmp/bin:$PATH" bash "$ROOT/home/.tmux/scripts/layout.sh" --preview zen)"
  fzen_preview="$(FZF_PREVIEW_LINES=12 FZF_PREVIEW_COLUMNS=40 \
    PATH="$tmp/bin:$PATH" bash "$ROOT/home/.tmux/scripts/layout.sh" --preview focus-zen)"
  [ "$(printf '%s\n' "$tiled_preview" | wc -l | tr -d ' ')" = 12 ] || \
    fail 'layout preview did not fill the preview pane height'
  grep -q '^┌.*┐$' <<<"$tiled_preview" || \
    fail 'layout preview top border does not span the preview pane width'
  grep -q '┼' <<<"$tiled_preview" || \
    fail 'tiled preview lost its crossing junction'
  [ "$tiled_preview" != "$mv_preview" ] || \
    fail 'layout previews are identical across layouts'
  grep -q 4 <<<"$tiled_preview" || \
    fail 'tiled preview diagram lost pane numbers'
  [ "$(printf '%s\n' "$zen_preview" | wc -l | tr -d ' ')" = 12 ] || \
    fail 'zen preview did not fill the preview pane height'
  grep -q '^┌.*┐$' <<<"$zen_preview" || \
    fail 'zen preview top border does not span the preview pane width'
  [ "$zen_preview" != "$tiled_preview" ] && [ "$zen_preview" != "$mv_preview" ] || \
    fail 'zen preview must be distinct from standard layouts'
  grep -q '┤' <<<"$zen_preview" || \
    fail 'zen preview lost side-column stacking borders'
  grep -q 4 <<<"$zen_preview" || \
    fail 'zen preview diagram lost side pane numbers'
  [ "$(printf '%s\n' "$fzen_preview" | wc -l | tr -d ' ')" = 12 ] || \
    fail 'focus-zen preview did not fill the preview pane height'
  [ "$(grep -oi filler <<<"$fzen_preview" | wc -l | tr -d ' ')" = 2 ] || \
    fail 'focus-zen preview must show both side fillers'
  [ "$fzen_preview" != "$zen_preview" ] || \
    fail 'focus-zen preview must differ from zen preview'

  # 不均分程度跟随 tmux 实况：main-pane-height=15 / 窗口高 20 → 主 pane
  # 占 75%，20 行示意图的分隔线落在第 16 行。
  mkdir -p "$tmp/bin2"
  cat > "$tmp/bin2/tmux" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *window_panes*) printf '3\n' ;;
  *window_width*x*window_height*) printf '20x20\n' ;;
  *main-pane-height*) printf '15\n' ;;
  *main-pane-width*) printf '10\n' ;;
  *other-pane-height*|*other-pane-width*) printf '0\n' ;;
  *tiled-layout-max-columns*) printf '0\n' ;;
esac
EOF
  chmod +x "$tmp/bin2/tmux"
  local mh_preview
  mh_preview="$(FZF_PREVIEW_LINES=20 FZF_PREVIEW_COLUMNS=40 \
    PATH="$tmp/bin2:$PATH" bash "$ROOT/home/.tmux/scripts/layout.sh" --preview main-horizontal)"
  case "$(printf '%s\n' "$mh_preview" | sed -n 16p)" in
    '├'*) ;;
    *) fail 'main-horizontal preview must size the main pane from main-pane-height (15/20)' ;;
  esac

  # zen 空侧标注 filler：2 pane（左 2 / 中 1 / 右 filler）与 1 pane（中 1 /
  # 两侧 filler）都画实际三列形状。
  mkdir -p "$tmp/bin3"
  cat > "$tmp/bin3/tmux" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *window_panes*) printf '%s\n' "${ZEN_TEST_PANES:-2}" ;;
  *window_width*x*window_height*) printf '200x50\n' ;;
  *@zen-width*) printf '120\n' ;;
esac
EOF
  chmod +x "$tmp/bin3/tmux"
  local zen2_preview zen1_preview
  zen2_preview="$(FZF_PREVIEW_LINES=12 FZF_PREVIEW_COLUMNS=40 \
    PATH="$tmp/bin3:$PATH" bash "$ROOT/home/.tmux/scripts/layout.sh" --preview zen)"
  grep -qi filler <<<"$zen2_preview" || \
    fail 'zen preview must label the empty-side filler'
  grep -q 2 <<<"$zen2_preview" || \
    fail 'zen preview lost the left sibling pane'
  zen1_preview="$(ZEN_TEST_PANES=1 FZF_PREVIEW_LINES=12 FZF_PREVIEW_COLUMNS=40 \
    PATH="$tmp/bin3:$PATH" bash "$ROOT/home/.tmux/scripts/layout.sh" --preview zen)"
  [ "$(grep -oi filler <<<"$zen1_preview" | wc -l | tr -d ' ')" = 2 ] || \
    fail 'zen single-pane preview must show both side fillers'
  rm -rf "$tmp"
}

# prefix+C-j 会话/窗口树契约：>=3.8 把 prefix+w 的 choose-tree 界面镶进
# new-pane 浮窗（不用 -Z，避免 zoom 回平铺；-h 隐藏浮窗自身预览，-k 退出
# 销毁空浮窗）；<3.8 落回整窗 choose-tree -Zw。
test_session_tree_binding() {
  local conf="$ROOT/home/.tmux.conf"
  grep -qE "^bind( -N '[^']*')? C-j choose-tree -Zw$" "$conf" || \
    fail 'prefix+C-j fallback must use stock choose-tree -Zw'
  grep -qF "bind -N 'Session select' C-j new-pane -x 90% -y 85% -X 5% -Y 8% -E" "$conf" || \
    fail 'prefix+C-j >=3.8 must embed choose-tree in a 90%x85% floating pane'
  grep -qF 'choose-tree -w -h -k' "$conf" || \
    fail 'prefix+C-j floating tree must hide mode pane and kill empty pane on exit'
  ! grep -qE "bind -N 'Session select' C-j new-pane.*choose-tree -[^ ]*Z" "$conf" || \
    fail 'prefix+C-j floating tree must not use choose-tree -Z (unfloats pane)'
  grep -qF 'set -as terminal-overrides ",xterm-kitty:U8=0:acsc=+q"' "$conf" || \
    fail 'xterm-kitty must render choose-tree ACS arrow as horizontal line (joined branches)'
}

# tmux 的 #{?...} 分支以逗号分隔且不跟踪 #[...] 嵌套：分支内带逗号的
# 样式码（#[fg=x,bg=y,bold]）会从首个逗号截断、泄漏字面文本（3.5a 实测，
# vendored 文件头补丁说明）。生成条件分支的行不得含逗号样式码——条件外
# 的逗号样式码不受影响，故只扫描含 client_prefix 的行。
test_no_comma_style_inside_conditional() {
  local vend="$ROOT/home/.tmux/scripts/tmux-power.tmux"
  if grep -E 'client_prefix' "$vend" | grep -E '#\[[^]]*,[^]]*\]'; then
    fail 'comma style code inside #{?client_prefix} branch (tmux leaks literal text)'
  fi
}

# prefix+f action 分发契约：普通 hint 打开 ses_* 会话或 PNG 预览，其他文本静默；
# ctrl+hint 对 PNG 只保留插件预复制，对其他已存在文件/目录弹打开方式菜单，
# Neovim 走 floating pane（旧 tmux 回退新窗口），其他文本沿用插件默认
# :open:；root 绑定手动传 pane/client，prefix+u / prefix+F 不受影响。
test_fingers_action_binding() {
  local conf="$ROOT/home/.tmux.conf" script="$ROOT/home/.local/bin/fingers-action"
  [ -x "$script" ] || fail 'fingers-action must be an executable managed script'
  grep -qF "set -g @fingers-main-action 'fingers-action'" "$conf" || \
    fail '@fingers-main-action must dispatch to fingers-action'
  grep -qF 'set -g @fingers-enable-bindings 0' "$conf" || \
    fail '@fingers-enable-bindings must be disabled for manual pane/client bindings'
  grep -qE "bind( -N '[^']*')? f run -b \"#\{@fingers-cli\} start #\{pane_id\} --main-action 'fingers-action #\{pane_id\} #\{client_name\}' --ctrl-action 'fingers-action --ctrl #\{pane_id\} #\{client_name\}'\"" "$conf" || \
    fail 'prefix+f must pass pane_id and client_name to fingers-action for main and ctrl actions'
  grep -qE "bind( -N '[^']*')? J run -b \"#\{@fingers-cli\} start --mode jump #\{pane_id\}\"" "$conf" || \
    fail 'prefix+J jump binding must be preserved with manual root bindings'
  grep -qF -- '--patterns url --main-action :open:' "$conf" || \
    fail 'prefix+u URL opener binding must stay unchanged'
  grep -qF -- '--patterns filename --main-action :copy:' "$conf" || \
    fail 'prefix+F filename copy binding must stay unchanged'
  ! grep -q '^set -g @fingers-ctrl-action' "$conf" || \
    fail 'global @fingers-ctrl-action must stay unset (plugin default :open:); ctrl override belongs in the f binding'
}

test_fingers_action_dispatch() {
  local tmp script file dir enc denc commands cmd png match
  local -a preview_args
  tmp="$(mktemp -d)"
  script="$ROOT/home/.local/bin/fingers-action"
  mkdir -p "$tmp/bin" "$tmp/home/.config/yazi/scripts" "$tmp/work/dir with space"
  cat > "$tmp/bin/tmux" <<EOF
#!/usr/bin/env bash
if [ "\${1:-}" = new-pane ] && [ -e "$tmp/fail-new-pane" ]; then
  exit 1
fi
{
  printf 'CALL'
  for arg in "\$@"; do printf '\\t%s' "\$arg"; done
  printf '\\n'
} >> "$tmp/tmux.log"
case "\${1:-}" in
  display-message)
    case "\${*: -1}" in
      '#{client_termname}') printf 'xterm-kitty\\n' ;;
      *) printf '\$0\\n' ;;
    esac ;;
  new-pane|new-window) printf '%s\\0' "\$@" > "$tmp/preview.args" ;;
esac
EOF
  printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/bin/ocv-client"
  cp "$tmp/bin/ocv-client" "$tmp/bin/ocv"
  cat > "$tmp/bin/nvim" <<EOF
#!/usr/bin/env bash
pwd > "$tmp/nvim.cwd"
printf '%s\\n' "\$@" > "$tmp/nvim.args"
EOF
  cat > "$tmp/bin/chafa" <<EOF
#!/usr/bin/env bash
printf '%s\\n' "\$@" > "$tmp/chafa.args"
EOF
  cat > "$tmp/bin/uname" <<'EOF'
#!/usr/bin/env bash
printf 'Darwin\n'
EOF
  cat > "$tmp/bin/open" <<EOF
#!/usr/bin/env bash
printf 'OPEN:%s\\n' "\$*" >> "$tmp/opener.log"
EOF
  cp "$tmp/bin/open" "$tmp/bin/xdg-open"
  cp "$tmp/bin/open" "$tmp/bin/cygstart"
  cp "$tmp/bin/open" "$tmp/bin/termux-open"
  cat > "$tmp/home/.config/yazi/scripts/open-browser.sh" <<EOF
#!/usr/bin/env bash
printf 'BROWSER:%s\\n' "\$*" >> "$tmp/opener.log"
EOF
  chmod +x "$tmp/bin/"* "$tmp/home/.config/yazi/scripts/open-browser.sh"

  run_fingers_action() {
    (cd "$tmp/work" && PATH="$tmp/bin:$PATH" HOME="$tmp/home" bash "$script" "$@")
  }

  # ses_*：普通 hint 在当前 pane 直接 respawn 打开会话，不新开窗口、不弹菜单
  : > "$tmp/tmux.log"
  printf 'ses_12345678' | run_fingers_action '%3' '/dev/ttys000'
  grep -q '^CALL.*respawn-pane' "$tmp/tmux.log" || \
    fail 'fingers-action did not respawn the current pane for ses_*'
  grep -qF $'\t-k\t-t\t%3\t' "$tmp/tmux.log" || \
    fail 'ses_* respawn must target the hint pane with -k'
  ! grep -q '^CALL.*new-window' "$tmp/tmux.log" || \
    fail 'ses_* must open in the current pane, not a new window'
  grep -qF -- '--session' "$tmp/tmux.log" || \
    fail 'ses_* launch lost --session'
  grep -qF 'ses_12345678' "$tmp/tmux.log" || \
    fail 'ses_* launch lost the session id'
  grep -qF 'ocv-client' "$tmp/tmux.log" || \
    fail 'ses_* launch did not prefer ocv-client'
  ! grep -q 'display-menu' "$tmp/tmux.log" || \
    fail 'ses_* must not open the file menu'

  # 普通 hint 下普通文本/其他 ID/不存在的路径：静默，无外部动作
  : > "$tmp/tmux.log"
  printf 'plain text' | run_fingers_action '%3' '/dev/ttys000'
  printf 'msg_12345678' | run_fingers_action '%3' '/dev/ttys000'
  printf '/no/such/path' | run_fingers_action '%3' '/dev/ttys000'
  [ ! -s "$tmp/tmux.log" ] || \
    fail 'plain text and missing paths must not launch any action on plain hint'

  : > "$tmp/opener.log"
  for match in 'shot.png' "dir with space/a'b;c#.PNG" '~/shot.png' "$tmp/work/shot.png"; do
    case "$match" in
      '~/'*) png="$tmp/home/${match#\~/}" ;;
      /*) png=$match ;;
      *) png="$tmp/work/$match" ;;
    esac
    : > "$png"
    : > "$tmp/tmux.log"
    printf '%s' "$match" | run_fingers_action --ctrl '%3' '/dev/ttys000'
    [ ! -s "$tmp/tmux.log" ] && [ ! -s "$tmp/opener.log" ] || \
      fail 'ctrl+hint on PNG must only retain the copied path'

    printf '%s' "$match" | run_fingers_action '%3' '/dev/ttys000'
    grep -qF $'\tnew-pane\t-t\t%3\t-x\t45%\t-y\t45%\t-X\t28%\t-Y\t28%' "$tmp/tmux.log" || \
      fail 'plain PNG hint did not open a centered 45% floating pane in the hint window'
    ! grep -q 'new-window' "$tmp/tmux.log" || fail 'PNG must not open a window when floating panes are available'
    preview_args=()
    while IFS= read -r -d '' cmd; do preview_args+=("$cmd"); done < "$tmp/preview.args"
    printf '\n' | PATH="$tmp/bin:$PATH" "${preview_args[@]:13}" > /dev/null || fail 'PNG preview command failed'
    printf '%s\n' '--passthrough' 'tmux' '--animate' 'off' '--format' 'kitty' '--' "$png" > "$tmp/expected-chafa.args"
    cmp -s "$tmp/chafa.args" "$tmp/expected-chafa.args" || fail 'Chafa did not receive the PNG as one safe argv'
  done

  : > "$tmp/tmux.log"
  : > "$tmp/fail-new-pane"
  printf 'shot.png' | run_fingers_action '%3' '/dev/ttys000'
  rm -f "$tmp/fail-new-pane"
  grep -qF $'\tnew-window\t-c\t' "$tmp/tmux.log" || fail 'PNG preview must fall back on older tmux'

  : > "$tmp/tmux.log"
  printf 'missing.png' | run_fingers_action '%3' '/dev/ttys000'
  printf 'missing.png' | run_fingers_action --ctrl '%3' '/dev/ttys000'
  [ ! -s "$tmp/tmux.log" ] && [ ! -s "$tmp/opener.log" ] || \
    fail 'missing PNG must remain copy-only'

  # 文件：普通 hint 只复制不处理；ctrl+hint 才弹菜单
  file="$tmp/work/dir with space/a'b;c#.txt"
  : > "$file"
  enc=$(jq -rn --arg v "$file" '$v | @base64')
  : > "$tmp/tmux.log"
  printf '%s' "$file" | run_fingers_action '%3' '/dev/ttys000'
  [ ! -s "$tmp/tmux.log" ] || \
    fail 'plain hint on an existing file must not open any menu/action'
  : > "$tmp/tmux.log"
  printf '%s' "$file" | run_fingers_action --ctrl '%3' '/dev/ttys000'
  grep -q '^CALL.*display-menu' "$tmp/tmux.log" || \
    fail 'ctrl+hint on existing file did not open display-menu'
  grep -qF $'\tNeovim\tn\t' "$tmp/tmux.log" || fail 'file menu missing Neovim item'
  grep -qF $'\tBrowser\tb\t' "$tmp/tmux.log" || fail 'file menu missing Browser item'
  grep -qF $'\tOpen\to\t' "$tmp/tmux.log" || fail 'file menu missing Open item'
  grep -qF -- "--act nvim $enc" "$tmp/tmux.log" || \
    fail 'Neovim menu callback must carry base64-encoded target'
  commands=$(grep -o "run-shell -b '[^']*'" "$tmp/tmux.log" || true)
  case "$commands" in
    *"$file"*) fail 'menu callback must not embed raw target path' ;;
  esac

  # Neovim 回调：floating pane 打开，cwd 切到文件父目录，特殊字符文件名作为
  # 单个参数传递
  : > "$tmp/tmux.log"
  run_fingers_action --act nvim "$enc" '%3'
  grep -q '^CALL.*new-pane' "$tmp/tmux.log" || \
    fail 'Neovim menu callback did not launch a floating pane'
  grep -qF $'\t-x\t90%\t-y\t90%\t-X\t5%\t-Y\t5%\t' "$tmp/tmux.log" || \
    fail 'Neovim callback floating pane geometry missing'
  ! grep -q '^CALL.*new-window' "$tmp/tmux.log" || \
    fail 'Neovim menu callback must use floating pane, not a new window'
  cmd=$(grep '^CALL.*new-pane' "$tmp/tmux.log" | awk -F '\t' '{print $NF}')
  (cd "$tmp/work/dir with space" && PATH="$tmp/bin:$PATH" sh -c "$cmd") || \
    fail 'Neovim callback command failed to execute'
  [ "$(cat "$tmp/nvim.cwd")" = "$tmp/work/dir with space" ] || \
    fail 'Neovim callback launched outside the file directory'
  printf '%s\n' '--' "a'b;c#.txt" > "$tmp/expected-nvim.args"
  cmp -s "$tmp/nvim.args" "$tmp/expected-nvim.args" || \
    fail 'Neovim callback did not pass the filename as one safe argv'

  # 目录：普通 hint 静默；ctrl+hint 菜单只有 Neovim/Open；Neovim 使用
  # nvim .，cwd 为目标目录
  dir="$tmp/work/dir with space"
  denc=$(jq -rn --arg v "$dir" '$v | @base64')
  : > "$tmp/tmux.log"
  printf '%s' "$dir" | run_fingers_action '%3' '/dev/ttys000'
  [ ! -s "$tmp/tmux.log" ] || \
    fail 'plain hint on an existing directory must not open any menu/action'
  : > "$tmp/tmux.log"
  printf '%s' "$dir" | run_fingers_action --ctrl '%3' '/dev/ttys000'
  grep -q '^CALL.*display-menu' "$tmp/tmux.log" || \
    fail 'ctrl+hint on existing directory did not open display-menu'
  grep -qF $'\tNeovim\tn\t' "$tmp/tmux.log" || fail 'directory menu missing Neovim item'
  grep -qF $'\tOpen\to\t' "$tmp/tmux.log" || fail 'directory menu missing Open item'
  ! grep -qF 'Browser' "$tmp/tmux.log" || fail 'directory menu must not offer Browser'
  : > "$tmp/tmux.log"
  run_fingers_action --act nvim "$denc" '%3'
  cmd=$(grep '^CALL.*new-pane' "$tmp/tmux.log" | awk -F '\t' '{print $NF}')
  grep -qF 'exec nvim -- .' <<< "$cmd" || fail 'directory Neovim callback must open nvim .'
  grep -qF -- "-c	$dir" "$tmp/tmux.log" || \
    fail 'directory Neovim callback must start in the selected directory'
  : > "$tmp/tmux.log"
  : > "$tmp/fail-new-pane"
  run_fingers_action --act nvim "$denc" '%3'
  rm -f "$tmp/fail-new-pane"
  grep -q '^CALL.*new-window' "$tmp/tmux.log" || \
    fail 'Neovim callback must fall back to a new window when new-pane is unavailable'

  # ~/ 路径在 ctrl+hint 下也解析到 $HOME 并弹菜单
  : > "$tmp/home/home file.txt"
  : > "$tmp/tmux.log"
  printf '%s' '~/home file.txt' | run_fingers_action --ctrl '%3' '/dev/ttys000'
  grep -q '^CALL.*display-menu' "$tmp/tmux.log" || \
    fail 'ctrl+hint did not resolve ~/ path against HOME'

  # ctrl+hint 其他文本（含 ses_*，不触发 ocv）：回退默认 :open: 系统打开
  : > "$tmp/tmux.log"
  : > "$tmp/opener.log"
  printf 'plain text' | run_fingers_action --ctrl '%3' '/dev/ttys000'
  printf 'ses_12345678' | run_fingers_action --ctrl '%3' '/dev/ttys000'
  grep -qF 'OPEN:plain text' "$tmp/opener.log" || \
    fail 'ctrl+hint fallback did not use default system opener'
  grep -qF 'OPEN:ses_12345678' "$tmp/opener.log" || \
    fail 'ctrl+hint on ses_* must fall back to default opener, not ocv'
  [ ! -s "$tmp/tmux.log" ] || \
    fail 'ctrl+hint fallback must not call tmux (menu/pane/respawn)'

  # Browser/Open 回调：分别走 yazi 默认浏览器 helper 与系统 opener
  : > "$tmp/opener.log"
  run_fingers_action --act open "$enc" '%3'
  run_fingers_action --act browser "$enc" '%3'
  grep -qF "OPEN:$file" "$tmp/opener.log" || fail 'Open callback did not pass target to system opener'
  grep -qF "BROWSER:$file" "$tmp/opener.log" || fail 'Browser callback did not use default browser helper'
  rm -rf "$tmp"
}

test_no_percent_before_hash_expansion
test_fingers_action_binding
test_fingers_action_dispatch
test_server_path_fix_precedes_tpm
test_update_environment_keeps_term_vars
test_prefix_o_fallback_chain
test_opencode_v2_session_title
test_opencode_v2_page_keys
test_palette_binding
test_floating_pane_bindings
test_sisyphus_direct
test_palette_neovim_extraction
test_palette_empty_state
test_palette_directory_flow
test_palette_pins
test_prefix_dot_renumber_binding
test_move_window_menu
test_merge_window
test_relative_shift_bindings
test_layout_picker_binding
test_layout_picker_flow
test_session_tree_binding
test_no_comma_style_inside_conditional
printf 'tmux integration tests passed\n'
