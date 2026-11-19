#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TINTY="$ROOT/home/.vim/autoload/lightline/colorscheme/tinty.vim"
LIGHTLINE="$HOME/.vim/pack/vendor/start/lightline.vim"

[[ -f "$TINTY" ]] || {
  printf 'FAIL: missing tinty Lightline colorscheme: %s\n' "$TINTY" >&2
  exit 1
}
[[ -d "$LIGHTLINE" ]] || {
  printf 'FAIL: missing Lightline plugin: %s\n' "$LIGHTLINE" >&2
  exit 1
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 每个用例用独立 HOME 隔离，不受本机实际 accent 配置影响。
run_vim() {
  local script="$1" home="$2"
  HOME="$home" vim -Nu NONE -i NONE -n -es \
    "+set runtimepath^=$ROOT/home/.vim" \
    "+set runtimepath^=$LIGHTLINE" \
    -S "$script"
}

# 0A/0E 均配奇异 hex 防兜底值撞色，供默认槽/自定义槽两态共用。
PALETTE_PROLOGUE="$(cat <<'SCRIPT'
let g:tinted_gui00 = '#303446'
let g:tinted_gui02 = '#414559'
let g:tinted_gui03 = '#51576d'
let g:tinted_gui05 = '#c6d0f5'
let g:tinted_gui08 = '#e78284'
let g:tinted_gui0A = '#acacac'
let g:tinted_gui0C = '#81c8be'
let g:tinted_gui0E = '#beefee'
let g:tinted_cterm00 = 236
let g:tinted_cterm02 = 238
let g:tinted_cterm03 = 61
let g:tinted_cterm05 = 189
let g:tinted_cterm08 = 210
let g:tinted_cterm0A = 222
let g:tinted_cterm0C = 152
let g:tinted_cterm0E = 153
SCRIPT
)"

home1="$TMP/home-default"
mkdir -p "$home1"
cat > "$TMP/dynamic.vim" <<SCRIPT
$PALETTE_PROLOGUE
runtime autoload/lightline/colorscheme/tinty.vim
if !exists('g:lightline#colorscheme#tinty#palette') | cquit | endif
if match(string(g:lightline#colorscheme#tinty#palette), '#acacac') < 0 | cquit | endif
if match(string(g:lightline#colorscheme#tinty#palette), '#beefee') >= 0 | cquit | endif
qa!
SCRIPT
run_vim "$TMP/dynamic.vim" "$home1"

home2="$TMP/home-accent"
mkdir -p "$home2/.config/tinted-theming/tinty"
printf '0E\n' > "$home2/.config/tinted-theming/tinty/accent-slot"
cat > "$TMP/dynamic-accent.vim" <<SCRIPT
$PALETTE_PROLOGUE
runtime autoload/lightline/colorscheme/tinty.vim
if !exists('g:lightline#colorscheme#tinty#palette') | cquit | endif
if match(string(g:lightline#colorscheme#tinty#palette), '#beefee') < 0 | cquit | endif
if match(string(g:lightline#colorscheme#tinty#palette), '#acacac') >= 0 | cquit | endif
qa!
SCRIPT
run_vim "$TMP/dynamic-accent.vim" "$home2"

cat > "$TMP/fallback.vim" <<'SCRIPT'
runtime autoload/lightline/colorscheme/tinty.vim
if !exists('g:lightline#colorscheme#tinty#palette') | cquit | endif
if match(string(g:lightline#colorscheme#tinty#palette), '#e5c890') < 0 | cquit | endif
qa!
SCRIPT
run_vim "$TMP/fallback.vim" "$home2"

printf 'vim integration tests passed\n'
