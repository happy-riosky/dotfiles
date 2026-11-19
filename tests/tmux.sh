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
  grep -q '^bind O run ' "$conf" || \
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
    'S+   /Users/test/.cache/ocv/bin/.ocv'; do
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
  grep -q '^bind \. command-prompt' "$conf" || \
    fail 'prefix+. must stay a command-prompt binding'
  line="$(grep '^bind \. ' "$conf")"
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

# prefix+C-k 命令面板契约：经受管 palette.sh 启动；gh-dash 在选定仓库 cwd
# 交给 gd 原生解析 remote，yazi/lazygit 同享 recentrepos；收尾必须
# destroy-unattached（防 prefix+d 泄漏游离会话）。tmux >= 3.8 双绑定：非模态
# floating pane 传 --direct 直接 exec 应用（无嵌套会话）；display-popup
# 绑定保留为 <3.8 平台 fallback。
test_palette_binding() {
  local conf="$ROOT/home/.tmux.conf" script="$ROOT/home/.tmux/scripts/palette.sh"
  grep -q '^bind C-k display-popup' "$conf" || \
    fail 'prefix+C-k legacy display-popup binding missing (<3.8 fallback)'
  grep -qE 'bind C-k new-pane .*palette\.sh --direct' "$conf" || \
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
}

# 3.8 浮窗层契约：六个内容型绑定逐键有 new-pane 门控 + <3.8
# display-popup fallback；C-l 组装 LG_CONFIG_FILE；C-p（ipython）已移除。
test_floating_pane_bindings() {
  local conf="$ROOT/home/.tmux.conf" key marker
  for spec in 'C-l lazygit' 'C-y yazi' 'C-g askai' 'C-t zsh' 'C-d gd' \
    'C-f rmpc'; do
    key=${spec%% *}; marker=${spec#* }
    grep -q "^bind $key display-popup" "$conf" || \
      fail "prefix+$key legacy display-popup binding missing (<3.8 fallback)"
    grep -qE "bind $key new-pane .*$marker" "$conf" || \
      fail "prefix+$key 3.8+ floating pane binding missing"
  done
  grep -qE 'bind C-l new-pane .*LG_CONFIG_FILE' "$conf" || \
    fail 'prefix+C-l floating pane must assemble LG_CONFIG_FILE'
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

# palette neovim 提取契约：project.nvim 的 write_history 写单行紧凑 JSON
# （vim.json.encode 无 indent），import/export 路径写多行 pretty——两种
# 布局都必须提出全部条目（按行 sed 在紧凑格式贪婪只命中末条）。端到端驱动真实 palette.sh：假 fzf（tail -1 自动选
# 末项 = neovim / 末项目）+ 假 tmux 捕获参数；--direct 模式另以假 nvim
# 桩断言 exec 落位（cwd = 选定项目根）。
test_palette_neovim_extraction() {
  local tmp fmt hist
  tmp="$(mktemp -d)"
  hist=".local/share/nvim/project_nvim/project_history.json"
  mkdir -p "$tmp/home/.local/share/nvim/project_nvim" "$tmp/bin"
  printf '#!/usr/bin/env bash\nin="$(cat)"; printf "%%s\\n" "$in" >> "%s/fzf.stdin"; printf "%%s\\n" "$in" | tail -1\n' "$tmp" > "$tmp/bin/fzf"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "%s/tmux.args"\n' "$tmp" > "$tmp/bin/tmux"
  printf '#!/usr/bin/env bash\npwd > "%s/nvim.cwd"; printf "%%s\\n" "$@" > "%s/nvim.args"\n' "$tmp" "$tmp" > "$tmp/bin/nvim"
  chmod +x "$tmp/bin/fzf" "$tmp/bin/tmux" "$tmp/bin/nvim"
  printf '[{"name":"a","path":"%s"},{"name":"b","path":"%s"}]' "$ROOT" "$ROOT/home" \
    > "$tmp/home/$hist"
  printf '[\n {\n  "path": "%s",\n  "name": "a"\n },\n {\n  "path": "%s",\n  "name": "b"\n }\n]' \
    "$ROOT" "$ROOT/home" > "$tmp/pretty.json"
  for fmt in compact pretty; do
    [ "$fmt" = pretty ] && cp "$tmp/pretty.json" "$tmp/home/$hist"
    rm -f "$tmp/tmux.args" "$tmp/fzf.stdin"
    if ! HOME="$tmp/home" CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
      bash "$ROOT/home/.tmux/scripts/palette.sh"; then
      fail "palette.sh neovim branch exited nonzero on $fmt fixture"
    fi
    [ -f "$tmp/tmux.args" ] || \
      fail "palette.sh neovim branch never launched tmux on $fmt fixture"
    grep -qxF "$ROOT" "$tmp/fzf.stdin" || \
      fail "palette.sh neovim extraction incomplete on $fmt fixture (first project missing)"
    grep -qxF "$ROOT/home" "$tmp/fzf.stdin" || \
      fail "palette.sh neovim extraction incomplete on $fmt fixture (second project missing)"
    grep -qF -- "-c" "$tmp/tmux.args" || \
      fail "palette.sh neovim branch missing -c on $fmt fixture"
    grep -qF "$ROOT/home" "$tmp/tmux.args" || \
      fail "palette.sh neovim branch launched the wrong project on $fmt fixture"
    # --direct：不经 tmux，exec nvim 于选定项目根（tail -1 = 第二项）
    rm -f "$tmp/nvim.cwd" "$tmp/nvim.args" "$tmp/fzf.stdin"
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

# palette 一级直达 + 跨命令 MRU：直达只跑一级 fzf；普通入口的二级选择也
# 写入历史并在下次提升；取消不得改历史。
test_palette_mru_direct() {
  local tmp hist selection first second fzf_calls
  tmp="$(mktemp -d)"
  hist="$tmp/state/tmux/palette.tsv"
  mkdir -p "$tmp/home/.config/lazygit" \
    "$tmp/home/.local/share/nvim/project_nvim" "$tmp/bin"
  printf 'recentrepos:\n    - %s\n    - %s\n' "$ROOT" "$ROOT/home" \
    > "$tmp/home/.config/lazygit/state.yml"
  printf '[{"path":"%s"},{"path":"%s"}]' "$ROOT" "$ROOT/home" \
    > "$tmp/home/.local/share/nvim/project_nvim/project_history.json"
  cat > "$tmp/bin/fzf" <<EOF
#!/usr/bin/env bash
count=0
[ ! -f "$tmp/fzf.count" ] || count="\$(cat "$tmp/fzf.count")"
count=\$((count + 1))
printf '%s\n' "\$count" > "$tmp/fzf.count"
in="\$(cat)"
printf '%s\n' "\$in" > "$tmp/fzf.stdin.\$count"
[ "\${FZF_CANCEL:-0}" != 1 ] || exit 1
if [ -n "\${FZF_SELECTION:-}" ]; then
  selected="\$(printf '%s\n' "\$in" | awk -F '\\t' -v selected="\$FZF_SELECTION" '\$1 == selected')"
  if [ -n "\$selected" ]; then
    printf '%s\n' "\$selected"
    exit 0
  fi
fi
printf '%s\n' "\$in" | tail -1
EOF
  printf '#!/usr/bin/env bash\nprintf "%%s\n" "$@" > "%s/tmux.args"\n' "$tmp" > "$tmp/bin/tmux"
  printf '#!/usr/bin/env bash\npwd > "%s/yazi.cwd"\n' "$tmp" > "$tmp/bin/yazi"
  printf '#!/usr/bin/env bash\npwd > "%s/gd.cwd"; env | grep -q "^GH_REPO=" && : > "%s/gd.env" || true\n' \
    "$tmp" "$tmp" > "$tmp/bin/gd"
  chmod +x "$tmp/bin/fzf" "$tmp/bin/tmux" "$tmp/bin/yazi" "$tmp/bin/gd"

  selection="neovim:$ROOT/home"
  HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
    FZF_SELECTION="$selection" bash "$ROOT/home/.tmux/scripts/palette.sh"
  [ "$(cat "$tmp/fzf.count")" = 1 ] || fail 'palette direct target opened a second fzf'
  grep -qF -- "-c" "$tmp/tmux.args" || fail 'palette direct neovim missing -c'
  grep -qF "$ROOT/home" "$tmp/tmux.args" || fail 'palette direct neovim launched wrong project'

  selection="lazygit:$ROOT"
  HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
    FZF_SELECTION="$selection" bash "$ROOT/home/.tmux/scripts/palette.sh"
  [ "$(head -1 "$hist" | cut -f1)" = "lazygit:$ROOT" ] || \
    fail 'palette history was not updated for direct selection'

  cp "$hist" "$tmp/history.before"
  HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
    FZF_CANCEL=1 bash "$ROOT/home/.tmux/scripts/palette.sh"
  cp "$tmp/fzf.stdin.$(cat "$tmp/fzf.count")" "$tmp/menu"
  first="$(awk -F '\t' 'NR == 1 {print $1}' "$tmp/menu")"
  second="$(awk -F '\t' 'NR == 2 {print $1}' "$tmp/menu")"
  [ "$first" = "lazygit:$ROOT" ] || fail 'palette most recent target is not first'
  [ "$second" = "neovim:$ROOT/home" ] || fail 'palette MRU order is not preserved'
  grep -q "^gh-dash:$ROOT"$'\t' "$tmp/menu" || fail 'palette gh-dash did not reuse lazygit repos'
  grep -q "^yazi:$ROOT"$'\t' "$tmp/menu" || fail 'palette yazi did not reuse lazygit repos'
  cmp -s "$hist" "$tmp/history.before" || fail 'palette cancel modified history'

  fzf_calls="$(cat "$tmp/fzf.count")"
  HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
    FZF_SELECTION='neovim' bash "$ROOT/home/.tmux/scripts/palette.sh"
  [ "$(cat "$tmp/fzf.count")" = $((fzf_calls + 2)) ] || \
    fail 'palette command entry must open its second fzf'
  [ "$(head -1 "$hist" | cut -f1)" = "neovim:$ROOT/home" ] || \
    fail 'palette second-level selection was not promoted in history'

  HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
    FZF_SELECTION="yazi:$ROOT/home" bash "$ROOT/home/.tmux/scripts/palette.sh" --direct
  [ "$(cat "$tmp/yazi.cwd")" = "$ROOT/home" ] || fail 'palette --direct yazi cwd wrong'
  HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" CONFIG_DIR="$tmp/home/.config/lazygit" PATH="$tmp/bin:$PATH" \
    FZF_SELECTION="gh-dash:$ROOT/home" bash "$ROOT/home/.tmux/scripts/palette.sh" --direct
  [ "$(cat "$tmp/gd.cwd")" = "$ROOT/home" ] || fail 'palette --direct gh-dash cwd wrong'
  [ ! -e "$tmp/gd.env" ] || fail 'palette gh-dash must not inject GH_REPO'
  rm -rf "$tmp"
}

# prefix+S-Left/S-Right 契约：swap 必须 -d（焦点随窗口走，否则留在原槽
# 位）；首/末窗口守卫防 swap -1/+1 环绕；#{window_index} 必须 ## 双写——
# run 绑定参数触发时做格式展开，单写会被外层吞成当前窗口常量。
test_relative_shift_bindings() {
  local conf="$ROOT/home/.tmux.conf"
  grep -q '^bind S-Left run ' "$conf" || fail 'prefix+S-Left shift binding missing'
  grep -q '^bind S-Right run ' "$conf" || fail 'prefix+S-Right shift binding missing'
  grep -qF 'tmux swap-window -d -t -1' "$conf" || \
    fail 'S-Left must swap with -d (focus follows the window)'
  grep -qF 'tmux swap-window -d -t +1' "$conf" || \
    fail 'S-Right must swap with -d (focus follows the window)'
  grep -qF '"##{window_index}"' "$conf" || \
    fail 'shift bindings must double-escape #{window_index} (##) for inner tmux'
}

# zen 生命周期契约测试已拆至 tests/tmux-zen.sh（需 tmux 运行时，缺失时跳过）。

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

test_no_percent_before_hash_expansion
test_server_path_fix_precedes_tpm
test_update_environment_keeps_term_vars
test_prefix_o_fallback_chain
test_opencode_v2_session_title
test_opencode_v2_page_keys
test_palette_binding
test_floating_pane_bindings
test_palette_neovim_extraction
test_palette_mru_direct
test_prefix_dot_renumber_binding
test_relative_shift_bindings
test_no_comma_style_inside_conditional
printf 'tmux integration tests passed\n'
