#!/usr/bin/env bash
# tinty 接线测试：scripts/tinty/generate 的 accent 槽位渲染与回归基线、
# hooks/tmux.sh 的 accent 槽位动态取色、hooks/herdr-app.sh 的固定主题渲染
# 与原子写边界。全部使用临时 XDG 目录与伪造 scheme 调色板，不触碰本机
# tinty 数据。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HERDR_HOOK="$ROOT/home/.config/tinted-theming/tinty/hooks/herdr-app.sh"
TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# 伪造 scheme：16 槽齐全，值取 "#XX0000" 段易辨认（0A/0E 尾缀防撞色）
fake_scheme() {
  local xdg="$1"
  mkdir -p "$xdg/tinted-theming/tinty/repos/schemes/base16"
  cat > "$xdg/tinted-theming/tinty/repos/schemes/base16/fake-scheme.yaml" <<'YAML'
system: base16
name: fake
slug: fake-scheme
palette:
  base00: "#100000"
  base01: "#110000"
  base02: "#120000"
  base03: "#130000"
  base04: "#140000"
  base05: "#150000"
  base06: "#160000"
  base07: "#170000"
  base08: "#180000"
  base09: "#190000"
  base0A: "#20000a"
  base0B: "#210000"
  base0C: "#220000"
  base0D: "#230000"
  base0E: "#24000e"
  base0F: "#250000"
YAML
  printf 'base16-fake-scheme\n' > "$xdg/tinted-theming/tinty/current_scheme"
}

run_generate() {
  local xdg_data="$1" xdg_config="$2"
  XDG_DATA_HOME="$xdg_data" XDG_CONFIG_HOME="$xdg_config" \
    bash "$ROOT/scripts/tinty/generate" >/dev/null 2>&1
}

test_generate_accent() {
  local flavor lazygit ghdash glow palette

  # 无 accent-slot：锚点槽渲染 base0A 值（历史行为）
  fake_scheme "$TMP_ROOT/xdg-data-default"
  run_generate "$TMP_ROOT/xdg-data-default" "$TMP_ROOT/xdg-cfg-default"
  flavor="$TMP_ROOT/xdg-cfg-default/yazi/flavors/tinty-dark.yazi/flavor.toml"
  lazygit="$TMP_ROOT/xdg-cfg-default/lazygit/tinty.yml"
  ghdash="$TMP_ROOT/xdg-cfg-default/gh-dash/tinty.yml"
  glow="$TMP_ROOT/xdg-cfg-default/tinted-theming/tinty-glow.json"
  grep -q 'marker_selected = { fg = "#20000a", bg = "#20000a" }' "$flavor" || \
    fail 'generate: marker_selected did not render base0A accent'
  palette="$TMP_ROOT/xdg-cfg-default/yazi/mermaid-palette.json"
  grep -q '"request": "#210000"' "$palette" && grep -q '"response": "#190000"' "$palette" || \
    fail 'generate: Mermaid palette must use base0B for requests and base09 for responses'
  grep -A1 "activeBorderColor:" "$lazygit" | grep -q "'#20000a'" || \
    fail 'generate: lazygit activeBorder did not render base0A accent'
  grep -q "warning: '{{base0A}}'" "$ghdash" && fail 'generate: gh-dash placeholder unsubstituted'
  grep -q "warning: '#20000a'" "$ghdash" || \
    fail 'generate: gh-dash warning must keep semantic base0A'
  if grep -rqE '\{\{(base[0-9A-Fa-f]{2}|scheme_id|c_emph|accent)\}\}' "$TMP_ROOT/xdg-cfg-default"; then
    fail 'generate: unsubstituted generator placeholders remain'
  fi

  # accent-slot = 0E（config 目录）：锚点槽跟 0E，catppuccin 语义槽保持 base0A
  fake_scheme "$TMP_ROOT/xdg-data-accent"
  mkdir -p "$TMP_ROOT/xdg-cfg-accent/tinted-theming/tinty"
  printf '0E\n' > "$TMP_ROOT/xdg-cfg-accent/tinted-theming/tinty/accent-slot"
  run_generate "$TMP_ROOT/xdg-data-accent" "$TMP_ROOT/xdg-cfg-accent"
  flavor="$TMP_ROOT/xdg-cfg-accent/yazi/flavors/tinty-dark.yazi/flavor.toml"
  lazygit="$TMP_ROOT/xdg-cfg-accent/lazygit/tinty.yml"
  ghdash="$TMP_ROOT/xdg-cfg-accent/gh-dash/tinty.yml"
  grep -q 'marker_selected = { fg = "#24000e", bg = "#24000e" }' "$flavor" || \
    fail 'generate: marker_selected did not render 0E accent'
  grep -A1 "searchingActiveBorderColor:" "$lazygit" | grep -q "'#24000e'" || \
    fail 'generate: lazygit searchingActiveBorder did not render 0E accent'
  grep -q "warning: '#20000a'" "$ghdash" || \
    fail 'generate: gh-dash warning must stay semantic base0A with 0E accent'
  # 语义面抽查：glow 内联码仍 base0A
  grep -q '"color": "#20000a"' "$TMP_ROOT/xdg-cfg-accent/tinted-theming/tinty-glow.json" || \
    fail 'generate: glow inline code must stay semantic base0A'
  if grep -rqE '\{\{(base[0-9A-Fa-f]{2}|scheme_id|c_emph|accent)\}\}' "$TMP_ROOT/xdg-cfg-accent"; then
    fail 'generate: unsubstituted generator placeholders remain (accent)'
  fi

  # 回归基线：accent-slot 显式 "0A" 与缺失时产物逐字节一致（accent-slot
  # 在 config 目录与生成产物同树，比对前移除输入文件本身）
  fake_scheme "$TMP_ROOT/xdg-data-explicit"
  mkdir -p "$TMP_ROOT/xdg-cfg-explicit/tinted-theming/tinty"
  printf '0A\n' > "$TMP_ROOT/xdg-cfg-explicit/tinted-theming/tinty/accent-slot"
  run_generate "$TMP_ROOT/xdg-data-explicit" "$TMP_ROOT/xdg-cfg-explicit"
  rm -rf "$TMP_ROOT/xdg-cfg-explicit/tinted-theming/tinty"
  diff -r "$TMP_ROOT/xdg-cfg-default" "$TMP_ROOT/xdg-cfg-explicit" >/dev/null || \
    fail 'generate: explicit 0A accent differs from missing accent-slot baseline'

  # 非法 accent-slot：回退 0A（仅告警不中断）
  fake_scheme "$TMP_ROOT/xdg-data-bogus"
  mkdir -p "$TMP_ROOT/xdg-cfg-bogus/tinted-theming/tinty"
  printf 'zz\n' > "$TMP_ROOT/xdg-cfg-bogus/tinted-theming/tinty/accent-slot"
  run_generate "$TMP_ROOT/xdg-data-bogus" "$TMP_ROOT/xdg-cfg-bogus"
  rm -rf "$TMP_ROOT/xdg-cfg-bogus/tinted-theming/tinty"
  diff -r "$TMP_ROOT/xdg-cfg-default" "$TMP_ROOT/xdg-cfg-bogus" >/dev/null || \
    fail 'generate: bogus accent-slot did not fall back to 0A'
}

test_tmux_hook_accent() {
  local bin="$TMP_ROOT/fake-bin" xdg="$TMP_ROOT/tmux-xdg" cfg="$TMP_ROOT/tmux-cfg" out
  local -a env_args=()
  local line slot r g b pair name value
  # 假 tmux：热加载探测失败即跳过，绝不触碰本机运行中的 server
  mkdir -p "$bin"
  printf '#!/usr/bin/env sh\nexit 1\n' > "$bin/tmux"
  chmod +x "$bin/tmux"

  # 直接构造 tinty hook env（与 fake_scheme 的 yaml 同值）：
  # TINTY_SCHEME_PALETTE_BASE<XX>_RGB_{R,G,B}
  env_args=("TINTY_SCHEME_ID=base16-fake-scheme")
  for line in \
    '00 100000' '01 110000' '02 120000' '03 130000' '04 140000' \
    '05 150000' '06 160000' '07 170000' '08 180000' '09 190000' \
    '0A 20000a' '0B 210000' '0C 220000' '0D 230000' '0E 24000e' '0F 250000'
  do
    slot="${line%% *}"
    r=$((16#${line:3:2})) g=$((16#${line:5:2})) b=$((16#${line:7:2}))
    env_args+=("TINTY_SCHEME_PALETTE_BASE${slot}_RGB_R=$r" \
      "TINTY_SCHEME_PALETTE_BASE${slot}_RGB_G=$g" \
      "TINTY_SCHEME_PALETTE_BASE${slot}_RGB_B=$b")
  done
  [ "${#env_args[@]}" -eq 49 ] || fail 'tmux hook test: env construction incomplete'

  # accent-slot = 0e（小写，config 目录）：theme 槽取 base0E，海拔槽不受影响
  mkdir -p "$xdg/tinted-theming/tinty" "$cfg/tinted-theming/tinty"
  printf '0e\n' > "$cfg/tinted-theming/tinty/accent-slot"
  PATH="$bin:/usr/bin:/bin" XDG_DATA_HOME="$xdg" XDG_CONFIG_HOME="$cfg" env "${env_args[@]}" \
    bash "$ROOT/home/.config/tinted-theming/tinty/hooks/tmux.sh"
  out="$xdg/tinted-theming/tinty/tmux-power-colors.conf"
  [ -f "$out" ] || fail 'tmux hook: output not written'
  grep -q 'set -g @tmux_power_theme "#24000e"' "$out" || \
    fail 'tmux hook: theme slot did not follow 0e accent'
  grep -q 'set -g @tmux_power_g0 "#100000"' "$out" || fail 'tmux hook: g0 slot drifted'
  grep -q 'set -g @tmux_power_g4 "#150000"' "$out" || fail 'tmux hook: g4 slot drifted'
  # tmux 内置 theme 色名映射：light/dark 两套同值，槽位语义固定（见 hook 文件头）
  for pair in black:100000 white:170000 light-grey:140000 dark-grey:120000 \
    green:210000 yellow:20000a red:180000 blue:230000 cyan:220000 \
    magenta:24000e
  do
    name="${pair%%:*}"
    value="${pair##*:}"
    grep -qxF "set -s -q light-theme-$name \"#$value\"" "$out" || \
      fail "tmux hook: light-theme-$name mapping missing or wrong"
    grep -qxF "set -s -q dark-theme-$name \"#$value\"" "$out" || \
      fail "tmux hook: dark-theme-$name mapping missing or wrong"
  done

  # 无 accent-slot：theme 槽回 base0A（历史行为）
  rm -f "$cfg/tinted-theming/tinty/accent-slot"
  PATH="$bin:/usr/bin:/bin" XDG_DATA_HOME="$xdg" XDG_CONFIG_HOME="$cfg" env "${env_args[@]}" \
    bash "$ROOT/home/.config/tinted-theming/tinty/hooks/tmux.sh"
  grep -q 'set -g @tmux_power_theme "#20000a"' "$out" || \
    fail 'tmux hook: theme slot did not fall back to 0A'

  # 缺 env（未从 tinty 派生）：静默退出不改写旧产物
  rm -f "$out"
  PATH="$bin:/usr/bin:/bin" XDG_DATA_HOME="$xdg" XDG_CONFIG_HOME="$cfg" \
    bash "$ROOT/home/.config/tinted-theming/tinty/hooks/tmux.sh"
  [ ! -e "$out" ] || fail 'tmux hook: wrote output without tinty env'
}

test_herdr_wiring() {
  local config="$ROOT/home/.config/tinted-theming/tinty/config.toml"
  local kitty_hook

  [ -f "$HERDR_HOOK" ] || fail 'Herdr GUI hook is missing'
  awk '
    /^hooks = \[/ { in_hooks = 1; next }
    in_hooks && /^\]/ { exit }
    in_hooks && /bash .*hooks\// { last = $0 }
    END { if (last !~ /hooks\/herdr-app\.sh/) exit 1 }
  ' "$config" || fail 'Herdr GUI hook must be the last global tinty hook'
  kitty_hook="$(awk '
    /^name = "kitty"$/ { in_kitty = 1 }
    in_kitty && /^hook = / { print; exit }
  ' "$config")"
  [ -n "$kitty_hook" ] || fail 'test setup: kitty hook not found'
  if printf '%s\n' "$kitty_hook" | grep -qi 'herdr'; then
    fail 'kitty item must not reference Herdr'
  fi
  if grep -Eiq 'SIGWINCH|pgrep|pkill|kill|herdr-core|app\.theme|server[[:space:]]+(reload|restart|stop)|(^|[^[:alnum:]_])(hc|ps)([^[:alnum:]_]|$)' "$HERDR_HOOK"; then
    fail 'Herdr GUI hook contains process, theme-selection, or Core control'
  fi
}

make_herdr_env() {
  local line slot r g b
  HERDR_ENV=("TINTY_SCHEME_ID=base16-fake-scheme")
  for line in \
    '00 100000' '01 110000' '02 120000' '03 130000' '04 140000' \
    '05 150000' '06 160000' '07 170000' '08 180000' '09 190000' \
    '0A 20000a' '0B 210000' '0C 220000' '0D 230000' '0E 24000e' '0F 250000'
  do
    slot="${line%% *}"
    r=$((16#${line:3:2})) g=$((16#${line:5:2})) b=$((16#${line:7:2}))
    HERDR_ENV+=("TINTY_SCHEME_PALETTE_BASE${slot}_RGB_R=$r" \
      "TINTY_SCHEME_PALETTE_BASE${slot}_RGB_G=$g" \
      "TINTY_SCHEME_PALETTE_BASE${slot}_RGB_B=$b")
  done
  [ "${#HERDR_ENV[@]}" -eq 49 ] || fail 'Herdr test: env construction incomplete'
}

run_herdr_hook() {
  local app_home="$1"
  shift
  HERDR_STATUS=0
  env -i PATH='/usr/bin:/bin' HOME="$TMP_ROOT/herdr-user-home" \
    HERDR_APP_HOME="$app_home" XDG_CONFIG_HOME="$TMP_ROOT/herdr-xdg-config" \
    "$@" bash "$HERDR_HOOK" >"$TMP_ROOT/herdr.stdout" 2>"$TMP_ROOT/herdr.stderr" || \
    HERDR_STATUS=$?
}

assert_herdr_silent_success() {
  [ "$HERDR_STATUS" -eq 0 ] || fail 'Herdr GUI hook exited nonzero'
  [ ! -s "$TMP_ROOT/herdr.stdout" ] || fail 'Herdr GUI hook wrote stdout'
  [ ! -s "$TMP_ROOT/herdr.stderr" ] || fail 'Herdr GUI hook wrote stderr'
}

assert_only_herdr_theme() {
  local entries
  entries="$(find "$1/themes" -mindepth 1 -maxdepth 1 -print)"
  [ "$entries" = "$1/themes/tinty.json" ] || \
    fail 'Herdr GUI hook left temporary or per-scheme theme files'
}

test_herdr_render_and_idempotence() {
  local app="$TMP_ROOT/herdr-render" first="$TMP_ROOT/herdr-first.json"
  local i
  mkdir -p "$app" "$TMP_ROOT/herdr-xdg-config/tinted-theming/tinty"
  printf '0E\n' > "$TMP_ROOT/herdr-xdg-config/tinted-theming/tinty/accent-slot"
  make_herdr_env

  run_herdr_hook "$app" "${HERDR_ENV[@]}"
  assert_herdr_silent_success
  [ -f "$app/themes/tinty.json" ] && [ ! -L "$app/themes/tinty.json" ] || \
    fail 'Herdr GUI hook did not create a regular fixed-name theme'
  python3 - "$app/themes/tinty.json" <<'PY' || fail 'Herdr GUI theme JSON or slot mapping is invalid'
import json
import re
import sys

with open(sys.argv[1], encoding="utf-8") as f:
    theme = json.load(f)
assert set(theme) == {"background", "foreground", "selection", "cursor", "ansi", "colors"}
assert set(theme["colors"]) == {"accent"}
assert len(theme["ansi"]) == 16
colors = [theme[k] for k in ("background", "foreground", "selection", "cursor")]
colors += theme["ansi"] + [theme["colors"]["accent"]]
assert all(re.fullmatch(r"#[0-9a-fA-F]{6}", c) for c in colors)
p = {
    "00": "#100000", "02": "#120000", "03": "#130000",
    "05": "#150000", "07": "#170000", "08": "#180000",
    "0A": "#20000a", "0B": "#210000", "0C": "#220000",
    "0D": "#230000", "0E": "#24000e",
}
assert theme["background"] == p["00"]
assert theme["foreground"] == p["05"]
assert theme["selection"] == p["02"]
assert theme["cursor"] == p["05"]
assert theme["colors"]["accent"] == p["0A"], "accent must ignore accent-slot"
expected_ansi = [
    p["00"], p["08"], p["0B"], p["0A"], p["0D"], p["0E"], p["0C"], p["05"],
    p["03"], p["08"], p["0B"], p["0A"], p["0D"], p["0E"], p["0C"], p["07"],
]
assert theme["ansi"] == expected_ansi
PY
  assert_only_herdr_theme "$app"
  cp "$app/themes/tinty.json" "$first"
  run_herdr_hook "$app" "${HERDR_ENV[@]}"
  assert_herdr_silent_success
  cmp -s "$first" "$app/themes/tinty.json" || fail 'Herdr GUI theme is not idempotent'

  for i in "${!HERDR_ENV[@]}"; do
    case "${HERDR_ENV[$i]}" in
      TINTY_SCHEME_ID=*) HERDR_ENV[$i]='TINTY_SCHEME_ID=base24-fake-scheme' ;;
      TINTY_SCHEME_PALETTE_BASE0A_RGB_R=*) HERDR_ENV[$i]='TINTY_SCHEME_PALETTE_BASE0A_RGB_R=47' ;;
      TINTY_SCHEME_PALETTE_BASE0A_RGB_G=*) HERDR_ENV[$i]='TINTY_SCHEME_PALETTE_BASE0A_RGB_G=255' ;;
    esac
  done
  run_herdr_hook "$app" "${HERDR_ENV[@]}"
  assert_herdr_silent_success
  ! cmp -s "$first" "$app/themes/tinty.json" || fail 'Herdr GUI theme did not follow new palette env'
  python3 - "$app/themes/tinty.json" <<'PY' || fail 'Herdr GUI fixed accent did not update from base0A'
import json
import sys
with open(sys.argv[1], encoding="utf-8") as f:
    theme = json.load(f)
assert theme["colors"]["accent"] == "#2fff0a"
assert theme["ansi"][3] == "#2fff0a"
assert theme["ansi"][11] == "#2fff0a"
PY
  assert_only_herdr_theme "$app"
}

test_herdr_degradation_preserves_theme() {
  local missing="$TMP_ROOT/herdr-missing" app="$TMP_ROOT/herdr-degraded"
  local old="$TMP_ROOT/herdr-old.json" i
  make_herdr_env
  run_herdr_hook "$missing" "${HERDR_ENV[@]}"
  assert_herdr_silent_success
  [ ! -e "$missing" ] || fail 'Herdr GUI hook created a missing app home'

  mkdir -p "$app/themes"
  printf 'previous complete theme\n' > "$app/themes/tinty.json"
  cp "$app/themes/tinty.json" "$old"
  run_herdr_hook "$app" 'TINTY_SCHEME_ID=base16-fake-scheme'
  assert_herdr_silent_success
  cmp -s "$old" "$app/themes/tinty.json" || fail 'Herdr GUI hook replaced theme with incomplete env'
  run_herdr_hook "$app" "${HERDR_ENV[@]:1}"
  assert_herdr_silent_success
  cmp -s "$old" "$app/themes/tinty.json" || fail 'Herdr GUI hook replaced theme without scheme id'

  for i in "${!HERDR_ENV[@]}"; do
    case "${HERDR_ENV[$i]}" in
      TINTY_SCHEME_PALETTE_BASE0A_RGB_R=*) HERDR_ENV[$i]='TINTY_SCHEME_PALETTE_BASE0A_RGB_R=256' ;;
    esac
  done
  run_herdr_hook "$app" "${HERDR_ENV[@]}"
  assert_herdr_silent_success
  cmp -s "$old" "$app/themes/tinty.json" || fail 'Herdr GUI hook replaced theme with invalid RGB'
  assert_only_herdr_theme "$app"
}

test_herdr_atomic_failure() {
  local app="$TMP_ROOT/herdr-unwritable" old="$TMP_ROOT/herdr-unwritable-old.json"
  make_herdr_env
  mkdir -p "$app/themes"
  printf 'previous complete theme\n' > "$app/themes/tinty.json"
  cp "$app/themes/tinty.json" "$old"
  chmod 555 "$app/themes"
  run_herdr_hook "$app" "${HERDR_ENV[@]}"
  chmod 755 "$app/themes"
  cmp -s "$old" "$app/themes/tinty.json" || fail 'Herdr GUI write failure truncated the old theme'
  assert_only_herdr_theme "$app"
}

test_herdr_preserves_user_config() {
  local app="$TMP_ROOT/herdr-user-config" snapshot="$TMP_ROOT/herdr-user-snapshot"
  make_herdr_env
  mkdir -p "$app/layouts/.state" "$app/themes" "$snapshot/layouts/.state" "$snapshot/themes"
  printf '{"theme":"paper"}\n' > "$app/settings.json"
  printf '{"theme":{"dark":"graphite"}}\n' > "$app/layouts/.state/main.json"
  printf '{"background":"#010203"}\n' > "$app/themes/other.json"
  cp "$app/settings.json" "$snapshot/settings.json"
  cp "$app/layouts/.state/main.json" "$snapshot/layouts/.state/main.json"
  cp "$app/themes/other.json" "$snapshot/themes/other.json"

  run_herdr_hook "$app" "${HERDR_ENV[@]}"
  assert_herdr_silent_success
  cmp -s "$snapshot/settings.json" "$app/settings.json" || fail 'Herdr GUI hook changed settings.json'
  cmp -s "$snapshot/layouts/.state/main.json" "$app/layouts/.state/main.json" || \
    fail 'Herdr GUI hook changed layout state'
  cmp -s "$snapshot/themes/other.json" "$app/themes/other.json" || \
    fail 'Herdr GUI hook changed an unrelated theme'
  [ ! -e "$app/settings.error" ] || fail 'Herdr GUI hook created settings.error'
}

test_opencode_theme_refresh() {
  # v2 只在启动及 SIGUSR2 时重新扫描自定义主题。首次应用与本客户端的
  # 配色变化必须触发本进程刷新；相同配色的轮询不得重复触发。
  command -v node >/dev/null 2>&1 || return 0
  local data="$TMP_ROOT/opencode-data" config="$TMP_ROOT/opencode-config"
  local active="$TMP_ROOT/opencode-active"
  fake_scheme "$data"
  mkdir -p "$active" "$config/tinted-theming/tinty"
  XDG_DATA_HOME="$data" XDG_CONFIG_HOME="$config" OPENCODE_CONFIG_DIR="$active" \
    node --input-type=module -e '
import fs from "node:fs"
import { applyTheme } from "'"$(pwd)"'/home/.config/opencode/tui-plugins/tinty-theme/theme.js"

let refreshes = 0
const onRefresh = () => { refreshes++ }
process.on("SIGUSR2", onRefresh)
try {
  const state = {}
  if (!applyTheme("opencode", state)) throw new Error("initial theme was not generated")
  if (refreshes !== 1) throw new Error(`initial apply emitted ${refreshes} refreshes, want 1`)

  applyTheme("opencode", state)
  if (refreshes !== 1) throw new Error("unchanged theme triggered another refresh")

  // 另一个已经运行的客户端仍记得旧 accent。即使本客户端先写好了
  // 共享文件，它自己的下一次轮询也必须刷新，不能因文件相同而跳过。
  const peer = { applied: state.applied }
  fs.writeFileSync(`${process.env.XDG_CONFIG_HOME}/tinted-theming/tinty/accent-slot`, "0e\n")
  applyTheme("opencode", state)
  if (refreshes !== 2) throw new Error(`accent change emitted ${refreshes} total refreshes, want 2`)
  applyTheme("opencode", peer)
  if (refreshes !== 3) throw new Error(`peer after shared write emitted ${refreshes} total refreshes, want 3`)
  applyTheme("opencode", peer)
  if (refreshes !== 3) throw new Error("unchanged peer theme triggered another refresh")

  const file = `${process.env.OPENCODE_CONFIG_DIR}/themes/tinty-current.json`
  const theme = JSON.parse(fs.readFileSync(file, "utf8"))
  if (theme.theme.accent.dark !== "#24000e" || theme.theme.accent.light !== "#24000e") {
    throw new Error("generated theme did not follow the changed accent")
  }
} finally {
  process.off("SIGUSR2", onRefresh)
}
' || fail 'tinty theme does not notify every v2 client when its scheme changes'
}

test_opencode_prune() {
  # tinty-theme.js 的 stale 主题文件判定：legacy 名与同 scheme 其他 accent
  # 判 stale；同前缀延伸的 scheme（tango vs tango-adapted，上游真实存在的
  # 碰撞对）与当前 accent 不判 stale
  command -v node >/dev/null 2>&1 || return 0
  node --input-type=module -e '
import { isStaleThemeFile } from "'"$(pwd)"'/home/.config/opencode/tui-plugins/tinty-theme/theme.js"
const base = "tinty-base16-tango"
const cur = "tinty-base16-tango-a0e.json"
const stale = (f) => isStaleThemeFile(base, cur, f)
const cases = [
  ["tinty-base16-tango.json", true, "legacy pre-accent name"],
  ["tinty-base16-tango-a0a.json", true, "other accent of same scheme"],
  ["tinty-base16-tango-a0e.json", false, "current accent"],
  ["tinty-base16-tango-adapted-a0e.json", false, "sibling scheme (real collision pair)"],
  ["tinty-base16-tango-adapted.json", false, "sibling legacy name"],
  ["tinty-base16-tango-a0e-extra.json", false, "accent-like tail but not a slot"],
  ["tinty-base16-tangi-a0a.json", false, "different scheme"],
  ["tinty-base16-tango-a0e", false, "not a .json file"],
]
for (const [f, want, why] of cases) {
  if (stale(f) !== want) {
    console.error(`isStaleThemeFile(${f}) = ${stale(f)}, want ${want} (${why})`)
    process.exit(1)
  }
}
' || fail 'tinty theme prune predicate is wrong'
}

test_opencode_build_theme() {
  # buildTheme 的 accent 槽位语义：secondary 恒 scheme 黄（base0a——build
  # 徽标双路径钉黄），accent/markdownEmph 跟 accent 槽，syntaxType 恒 base0a
  command -v node >/dev/null 2>&1 || return 0
  node --input-type=module -e '
import { buildTheme } from "'"$(pwd)"'/home/.config/opencode/tui-plugins/tinty-theme/theme.js"
const pal = {}
for (let i = 0; i < 16; i++) pal["base" + i.toString(16).padStart(2, "0")] = "#" + i.toString(16).padStart(2, "0") + "0000"
const t = buildTheme(pal, "0e").theme
const eq = (got, want, why) => {
  if (got.dark !== want || got.light !== want) {
    console.error(`${why}: ${got.dark}/${got.light}, want ${want}`)
    process.exit(1)
  }
}
eq(t.secondary, pal.base0a, "secondary must stay pinned to base0a")
eq(t.accent, pal.base0e, "accent must follow the accent slot")
eq(t.markdownEmph, pal.base0e, "markdownEmph must follow the accent slot")
eq(t.markdownBlockQuote, pal.base0e, "markdownBlockQuote must follow the accent slot")
eq(t.syntaxType, pal.base0a, "syntaxType must stay native base0a")
const d = buildTheme(pal).theme
eq(d.secondary, pal.base0a, "default secondary is base0a")
eq(d.accent, pal.base0a, "default accent is base0a")
' || fail 'tinty theme buildTheme accent semantics are wrong'
}

test_herdr_wiring
test_herdr_render_and_idempotence
test_herdr_degradation_preserves_theme
test_herdr_atomic_failure
test_herdr_preserves_user_config
test_generate_accent
test_tmux_hook_accent
test_opencode_theme_refresh
test_opencode_prune
test_opencode_build_theme
printf 'tinty integration tests passed\n'
