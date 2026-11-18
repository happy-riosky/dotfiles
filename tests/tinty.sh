#!/usr/bin/env bash
# tinty 接线测试：scripts/tinty/generate 的 accent 槽位渲染与回归基线、
# hooks/tmux.sh 的 accent 槽位动态取色。全部使用临时 XDG 目录与伪造
# scheme 调色板，不触碰本机 tinty 数据。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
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
  local flavor lazygit ghdash glow

  # 无 accent-slot：锚点槽渲染 base0A 值（历史行为）
  fake_scheme "$TMP_ROOT/xdg-data-default"
  run_generate "$TMP_ROOT/xdg-data-default" "$TMP_ROOT/xdg-cfg-default"
  flavor="$TMP_ROOT/xdg-cfg-default/yazi/flavors/tinty-dark.yazi/flavor.toml"
  lazygit="$TMP_ROOT/xdg-cfg-default/lazygit/tinty.yml"
  ghdash="$TMP_ROOT/xdg-cfg-default/gh-dash/tinty.yml"
  glow="$TMP_ROOT/xdg-cfg-default/tinted-theming/tinty-glow.json"
  grep -q 'marker_selected = { fg = "#20000a", bg = "#20000a" }' "$flavor" || \
    fail 'generate: marker_selected did not render base0A accent'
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
  local line slot r g b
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

test_generate_accent
test_tmux_hook_accent
test_opencode_prune
test_opencode_build_theme
printf 'tinty integration tests passed\n'
