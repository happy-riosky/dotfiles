#!/usr/bin/env bash
# Render the active tinty palette as Herdr GUI's fixed-name native theme.
# Missing or invalid tinty input leaves the previous theme untouched.
set -euo pipefail

app_home="${HERDR_APP_HOME:-$HOME/.config/herdr-app}"
themes_dir="$app_home/themes"
out="$themes_dir/tinty.json"

[ -d "$app_home" ] || exit 0
[ -n "${TINTY_SCHEME_ID:-}" ] || exit 0

comp() {
	local name="TINTY_SCHEME_PALETTE_BASE$1_RGB_$2"
	local value="${!name:-}"
	case "$value" in '' | *[!0-9]*) return 1 ;; esac
	[ "$value" -le 255 ] || return 1
	printf '%d' "$((10#$value))"
}

hex() {
	local r g b
	r="$(comp "$1" R)" || return 1
	g="$(comp "$1" G)" || return 1
	b="$(comp "$1" B)" || return 1
	printf '#%02x%02x%02x' "$r" "$g" "$b"
}

c00="$(hex 00)" || exit 0
c02="$(hex 02)" || exit 0
c03="$(hex 03)" || exit 0
c05="$(hex 05)" || exit 0
c07="$(hex 07)" || exit 0
c08="$(hex 08)" || exit 0
c0a="$(hex 0A)" || exit 0
c0b="$(hex 0B)" || exit 0
c0c="$(hex 0C)" || exit 0
c0d="$(hex 0D)" || exit 0
c0e="$(hex 0E)" || exit 0

mkdir -p "$themes_dir"
tmp=''
trap '[ -z "$tmp" ] || rm -f "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
tmp="$(mktemp "$themes_dir/.tinty.json.XXXXXX")"
{
	printf '{\n'
	printf '  "background": "%s",\n' "$c00"
	printf '  "foreground": "%s",\n' "$c05"
	printf '  "selection": "%s",\n' "$c02"
	printf '  "cursor": "%s",\n' "$c05"
	printf '  "ansi": [\n'
	printf '    "%s",\n' "$c00" "$c08" "$c0b" "$c0a" "$c0d" "$c0e" "$c0c" "$c05"
	printf '    "%s",\n' "$c03" "$c08" "$c0b" "$c0a" "$c0d" "$c0e" "$c0c"
	printf '    "%s"\n' "$c07"
	printf '  ],\n'
	printf '  "colors": {\n'
	printf '    "accent": "%s"\n' "$c0a"
	printf '  }\n'
	printf '}\n'
} >"$tmp"
mv -f "$tmp" "$out"
tmp=''
trap - EXIT HUP INT TERM
