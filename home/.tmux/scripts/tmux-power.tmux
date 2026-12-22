#!/usr/bin/env bash
#===============================================================================
# VENDORED: wfxr/tmux-power @ d69c4d7 (2026-03-31, "docs(readme): add plugin
# ordering tip)")  https://github.com/wfxr/tmux-power
# License: MIT（全文见 docs/third-party/tmux-power-MIT.md）
# 规则：偏好一律走 .tmux.conf 的 @tmux_power_* 选项，正文只允许 [PATCH]
# 标记段——保证 diff 上游时除本头与 [PATCH] 外零差异。
# 设计讨论见 docs/theming.md。
# 不入 plugin-lists/TPM：由 .tmux.conf 在 TPM 之前 run 加载，tinty hook
# （hooks/tmux.sh）热加载时直接重跑本文件（TPM 同款可执行调用）。
# 上游更新：git fetch 后 diff tmux-power.tmux——除本头与 [PATCH] 段外应零
# 差异；同步正文时须重打该补丁（流程见 docs/theming.md）。
#===============================================================================
#   Author: Wenxuan
#    Email: wenxuangm@gmail.com
#  Created: 2018-04-05 17:37
#===============================================================================

# Defaults and user overrides

set_defaults() {
    right_arrow_icon=''
    left_arrow_icon=''
    prefix_highlight_pos=''

    # Section contents (left: outer→inner, right: inner→outer)
    left_a=' #{USER}@#h'
    left_b=' #S'
    left_c=''
    left_d=''
    right_w=''
    right_x=''
    right_y=' %T'
    right_z=' %F'

    # Section styles (spliced directly into tmux format strings)
    left_a_style='bold'
    left_b_style=''
    left_c_style=''
    left_d_style=''
    right_w_style=''
    right_x_style=''
    right_y_style=''
    right_z_style=''
    window_current_style='bold'
    window_last_style='bold'
    window_activity_style='bold'
    window_bell_style='bold'
    prefix_highlight_style='bold'
    theme='gold'
    g0='#262626'
    g1='#303030'
    g2='#3a3a3a'
    g3='#444444'
    g4='#626262'
    status_interval='1'
}

# Theme resolution

resolve_theme_colors() {
    TC="$theme"
    case $TC in
        gold)       TC='#ffb86c' ;;
        redwine)    TC='#b34a47' ;;
        moon)       TC='#00abab' ;;
        forest)     TC='#228b22' ;;
        violet)     TC='#9370db' ;;
        snow)       TC='#fffafa' ;;
        coral)      TC='#ff7f50' ;;
        sky)        TC='#87ceeb' ;;
        everforest) TC='#a7c080' ;;
    esac

    G0="$g0"
    G1="$g1"
    G2="$g2"
    G3="$g3"
    G4="$g4"
}

# Status bar assembly

configure_status_bar() {
    tmux_set status-interval "$status_interval"
    tmux_set status on

    tmux_set status-bg "$G0"
    tmux_set status-fg "$G4"
    tmux_set status-attr none

    tmux_set @prefix_highlight_show_copy_mode 'on'
    tmux_set @prefix_highlight_copy_mode_attr "fg=$TC,bg=$G0,$prefix_highlight_style"
    tmux_set @prefix_highlight_output_prefix "#[fg=$TC]#[bg=$G0]$left_arrow_icon#[bg=$TC]#[fg=$G0]"
    tmux_set @prefix_highlight_output_suffix "#[fg=$TC]#[bg=$G0]$right_arrow_icon"

    tmux_set status-left-bg "$G0"
    tmux_set status-left-length 150
    tmux_set status-right-bg "$G0"
    tmux_set status-right-length 150
}

# [PATCH]
style_codes() {
    local -a codes
    local code
    IFS=',' read -ra codes <<<"${1#,}"
    for code in "${codes[@]}"; do
        [[ -n "$code" ]] && printf '#[%s]' "$code"
    done
}

build_left_status() {
    local LS="" prev_bg="$G0" first=true prev_first=false
    local content bg fg style sc i
    local -a left_bgs=("$TC" "$G2" "$G1" "$G1")
    local -a left_fgs=("$G0" "$TC" "$TC" "$TC")
    local -a left_contents=("$left_a" "$left_b" "$left_c" "$left_d")
    local -a left_styles_arr=("$left_a_style" "$left_b_style" "$left_c_style" "$left_d_style")

    for i in "${!left_contents[@]}"; do
        content="${left_contents[$i]}"
        [[ -z "$content" ]] && continue
        bg="${left_bgs[$i]}"
        fg="${left_fgs[$i]}"
        style="${left_styles_arr[$i]:+,${left_styles_arr[$i]}}"

        if "$first"; then
            # [PATCH]
            sc="$(style_codes "$style")"
            LS="#{?client_prefix,#[fg=$G0]#[bg=$G4]$sc,#[fg=$fg]#[bg=$bg]$sc} $content "
            first=false
            prev_first=true
        else
            if "$prev_first"; then
                LS+="#{?client_prefix,#[fg=$G4]#[bg=$bg]#[none],#[fg=$prev_bg]#[bg=$bg]#[none]}$right_arrow_icon"
                prev_first=false
            else
                LS+="#[fg=$prev_bg,bg=$bg,none]$right_arrow_icon"
            fi
            LS+="#[fg=$fg,bg=$bg${style}] $content "
        fi
        prev_bg="$bg"
    done

    if [[ -n "$LS" ]]; then
        if "$prev_first"; then
            LS+="#{?client_prefix,#[fg=$G4]#[bg=$G0]#[none],#[fg=$prev_bg]#[bg=$G0]#[none]}$right_arrow_icon"
        else
            LS+="#[fg=$prev_bg,bg=$G0,none]$right_arrow_icon"
        fi
    fi

    if [[ $prefix_highlight_pos == 'L' || $prefix_highlight_pos == 'LR' ]]; then
        LS="$LS#{prefix_highlight}"
    fi

    tmux_set status-left "$LS"
}

build_right_status() {
    local RS="" prev_bg="$G0"
    local content bg fg style i
    local -a right_bgs=("$G1" "$G1" "$G2" "$TC")
    local -a right_fgs=("$TC" "$TC" "$TC" "$G0")
    local -a right_contents=("$right_w" "$right_x" "$right_y" "$right_z")
    local -a right_styles_arr=("$right_w_style" "$right_x_style" "$right_y_style" "$right_z_style")

    for i in "${!right_contents[@]}"; do
        content="${right_contents[$i]}"
        [[ -z "$content" ]] && continue
        bg="${right_bgs[$i]}"
        fg="${right_fgs[$i]}"
        style="${right_styles_arr[$i]:+,${right_styles_arr[$i]}}"

        RS+="#[fg=$bg,bg=$prev_bg,none]$left_arrow_icon"
        RS+="#[fg=$fg,bg=$bg${style}] $content "
        prev_bg="$bg"
    done

    if [[ $prefix_highlight_pos == 'R' || $prefix_highlight_pos == 'LR' ]]; then
        RS="#{prefix_highlight}$RS"
    fi

    tmux_set status-right "$RS"
}

# Window, pane, and message styles

configure_ui_styles() {
    # [PATCH]
    tmux_set window-status-format         "#[fg=$G0,bg=$G1]$right_arrow_icon#[fg=$TC,bg=$G1] #I:#W#{?window_bell_flag,!,}#{?window_zoomed_flag,Z,} #[fg=$G1,bg=$G0]$right_arrow_icon"
    tmux_set window-status-current-format "#[fg=$G0,bg=$G2]$right_arrow_icon#[fg=$TC,bg=$G2,$window_current_style] #I:#W#{?window_bell_flag,!,}#{?window_zoomed_flag,Z,} #[fg=$G2,bg=$G0,none]$right_arrow_icon"

    tmux_set window-status-style          "fg=$TC,bg=$G0,none"
    tmux_set window-status-last-style     "fg=$TC,bg=$G0,$window_last_style"
    tmux_set window-status-activity-style "fg=$TC,bg=$G0,$window_activity_style"
    tmux_set window-status-bell-style     "fg=$TC,bg=$G0,$window_bell_style"
    tmux_set window-status-separator ""

    # [PATCH]
    tmux_set window-status-current-style "fg=$TC,bg=$G2,none"
    tmux_set popup-style        "fg=$G4,bg=$G0"
    tmux_set popup-border-style "fg=$G3,bg=$G0"
    tmux_set tree-mode-border-style       "fg=$G3,bg=$G0"
    tmux_set menu-style                  "fg=$G4,bg=$G0"
    tmux_set menu-border-style           "fg=$G3,bg=$G0"
    tmux_set menu-selected-style         "fg=$G4,bg=$TC"
    tmux_set display-panes-border-style  "fg=$G3,bg=$G0"
    tmux_set fill-character "#{?is_inside,#[bg=$G3] ,#[fg=$G3]#[acs]~}"

    # [PATCH]
    tmux_set pane-border-style "fg=$G2,bg=default"
    tmux_set pane-active-border-style "fg=$TC,bg=default,bold"

    tmux_set display-panes-colour "$G3"
    tmux_set display-panes-active-colour "$TC"

    tmux_set clock-mode-colour "$TC"
    tmux_set clock-mode-style 24

    tmux_set message-style "fg=$TC,bg=$G0"
    tmux_set message-command-style "fg=$TC,bg=$G0"

    # [PATCH]
    if awk -v v="$(tmux -V 2>/dev/null | awk '{print $2}')" \
        'BEGIN{split(v,a,".");exit !((a[1]+0>3)||(a[1]+0==3&&a[2]+0>=4))}'
    then
        tmux_set message-style "fg=$G0,bg=$TC,fill=$TC"
        tmux_set message-command-style "fg=$G0,bg=$TC,fill=$TC"
    fi
    tmux_set prompt-cursor-colour "$G0"
    tmux_set prompt-cursor-style block
    tmux_set prompt-command-cursor-colour "$G0"
    tmux_set prompt-command-cursor-style block
    tmux_set mode-style "bg=$TC,fg=$G4"
}

# Batch write: accumulate set-option commands, flush at end
_tmux_set_cmds=""

# $1: option
# $2: value
tmux_set() {
    local _escaped _value="$2"

    if [[ $_value == *"'"* ]]; then
        _escaped="${_value//\\/\\\\}"   # `a\b` -> `a\\b` so literal backslashes survive tmux double quotes
        _escaped="${_escaped//\$/\\\$}" # `$PWD` -> `\$PWD` so shell variables stay literal in tmux command formats
        _escaped="${_escaped//\"/\\\"}" # `"hi"` -> `\"hi\"` so embedded double quotes do not end the tmux string
        _escaped="${_escaped//\`/\\\`}" # keep backticks literal so tmux does not treat them as command substitution
        _tmux_set_cmds+="set-option -gq \"$1\" \"$_escaped\""$'\n'
    else
        _tmux_set_cmds+="set-option -gq \"$1\" '$_value'"$'\n'
    fi
}

# Flush all accumulated set-option commands at once (single fork)
tmux_flush() {
    [[ -z "$_tmux_set_cmds" ]] && return
    # tmux 3.0+ supports reading from stdin via 'source-file -'
    if ! tmux source-file - <<<"$_tmux_set_cmds" 2>/dev/null; then
        local _tmpfile
        _tmpfile="$(mktemp)"
        printf '%s' "$_tmux_set_cmds" >"$_tmpfile"
        tmux source-file "$_tmpfile"
        rm -f "$_tmpfile"
    fi
}

# Batch-read all @tmux_power_* options in one tmux call, but escape shell-active
# characters before feeding the assignments back to eval. tmux show -g serializes
# values with shell-style quoting (including single-quoted forms), so the awk
# pass only escapes $ and ` outside single quotes to preserve tmux/status-format
# literals like #{user}, #(cmd), and $(...) without giving up the PR #62 fast path.
load_tmux_options() {
    eval "$(
        tmux show -g | awk '
            BEGIN {
                sq = sprintf("%c", 39)
                dq = "\""
                bt = sprintf("%c", 96)
                bs = "\\"
            }

            /^@tmux_power_[A-Za-z_][A-Za-z0-9_]* / {
                line = $0
                sub(/^@tmux_power_/, "", line)

                key = line
                sub(/ .*/, "", key)
                sub(/^[^ ]+ /, "", line)

                rhs = line
                n = length(rhs)
                out = ""
                in_sq = 0
                in_dq = 0

                for (i = 1; i <= n; i++) {
                    ch = substr(rhs, i, 1)

                    if (in_sq) {
                        out = out ch
                        if (ch == sq)
                            in_sq = 0
                        continue
                    }

                    # tmux show -g may serialize a literal $ as \$, \\$,
                    # \\\\\\$, etc. depending on the version. Collapse any
                    # run of 1+ backslashes before $ or ` into exactly one.
                    if (ch == bs) {
                        j = i
                        while (j < n && substr(rhs, j + 1, 1) == bs)
                            j++

                        if (j < n) {
                            next_ch = substr(rhs, j + 1, 1)
                            if (next_ch == "$" || next_ch == bt) {
                                out = out bs next_ch
                                i = j + 1
                                continue
                            }
                        }
                    }

                    if (ch == bs) {
                        out = out ch
                        i++
                        if (i <= n)
                            out = out substr(rhs, i, 1)
                        continue
                    }

                    if (ch == sq && !in_dq) {
                        in_sq = 1
                        out = out ch
                        continue
                    }

                    if (ch == dq) {
                        in_dq = !in_dq
                        out = out ch
                        continue
                    }

                    if (ch == "$" || ch == bt)
                        out = out bs ch
                    else
                        out = out ch
                }

                print key "=" out
            }
        '
    )"
}

main() {
    set_defaults
    load_tmux_options
    resolve_theme_colors
    configure_status_bar
    build_left_status
    build_right_status
    configure_ui_styles
    tmux_flush
}

main "$@"
