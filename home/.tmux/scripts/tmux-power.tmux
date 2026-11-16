#!/usr/bin/env bash
#===============================================================================
# VENDORED: wfxr/tmux-power @ d69c4d7 (2026-03-31, "docs(readme): add plugin
# ordering tip)")  https://github.com/wfxr/tmux-power
# License: MIT（全文见 docs/third-party/tmux-power-MIT.md）
# 规则：偏好一律走 .tmux.conf 的 @tmux_power_* 选项，正文只允许 [PATCH]
# 标记段——保证 diff 上游时除本头与 [PATCH] 外零差异。
# 与上游差异（正文 [PATCH] 标记处，共 4 处）：
#   style_codes 辅助 + build_left_status：首个非空左段（会话块）在
#   client_prefix 时反色为前景块（bg=$G4 fg=$G0），段后箭头 fg 同拍翻
#   $G4——否则箭头仍画 prev_bg 色，prefix 时在变色块旁留下错色楔子。
#   prev_first 逻辑覆盖单段收尾箭头与首段为空（首可见块顺延）场景。
#   约束：#{?...} 分支以逗号分隔且不跟踪 #[...] 嵌套，分支内样式码必须
#   经 style_codes 拆成无逗号独立码（#[fg=x,bg=y] 会从首个逗号截断、
#   泄漏字面文本，3.5a 实测）。
#   configure_ui_styles：窗口 tab 并入右侧海拔语言——inactive 用 w/x 段
#   的 G1、active 用 y 段的 G2（字色同这些段的 theme 色；上游原为
#   G2 / TC 黄锚点）。#F 全量窗口标志缩为 bell(!)/zoomed(Z) 条件标志，
#   去掉当前窗口 *（active 已由背景海拔区分）。
#   configure_ui_styles：message-style 反转 accent 条 g0 字并补 fill=
#   （3.8 prompt/message 需显式 fill= 才清底，否则 : 叠画状态栏）+
#   接管 prompt-cursor-*（block/$G0）；fill= 3.4 引入，3.3a 门控跳过。
#   设计讨论见 docs/theming.md。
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

# [PATCH] 逗号样式列表拆为独立 #[...] 码。tmux 的 #{?...} 分支以逗号分
# 隔且不跟踪 #[...] 嵌套：分支内含逗号的样式码（#[fg=x,bg=y,bold]）会
# 在解析时从第一个逗号处截断、泄漏字面文本（3.5a 实测）。条件分支外
# 不受影响。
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
            # [PATCH] prefix 按下：最左块反色为前景块（bg=$G4 fg=$G0），
            # 块后箭头 fg 同拍翻 $G4（prev_first）；分支内样式一律经
            # style_codes 拆成无逗号独立码（见文件头补丁说明）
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
    # [PATCH] 窗口 tab 并入右侧海拔语言：inactive 用 w/x 段的 G1、active
    # 用 y 段的 G2（字色同这些段的 theme 色；上游原为 G2/TC 黄锚点）；
    # #F 全量标志缩为 bell(!)/zoomed(Z) 两个条件标志（去当前窗口 *），
    # 见文件头补丁说明
    tmux_set window-status-format         "#[fg=$G0,bg=$G1]$right_arrow_icon#[fg=$TC,bg=$G1] #I:#W#{?window_bell_flag,!,}#{?window_zoomed_flag,Z,} #[fg=$G1,bg=$G0]$right_arrow_icon"
    tmux_set window-status-current-format "#[fg=$G0,bg=$G2]$right_arrow_icon#[fg=$TC,bg=$G2,$window_current_style] #I:#W#{?window_bell_flag,!,}#{?window_zoomed_flag,Z,} #[fg=$G2,bg=$G0,none]$right_arrow_icon"

    tmux_set window-status-style          "fg=$TC,bg=$G0,none"
    tmux_set window-status-last-style     "fg=$TC,bg=$G0,$window_last_style"
    tmux_set window-status-activity-style "fg=$TC,bg=$G0,$window_activity_style"
    tmux_set window-status-bell-style     "fg=$TC,bg=$G0,$window_bell_style"
    tmux_set window-status-separator ""

    # [PATCH] tmux 3.8 主题默认值泄漏修复（3.5a 时代两处均为中性默认）：
    # ① window-status-current-style 3.8 默认 underscore——current-format
    #   内联样式只覆盖 fg/bg，基样式的下划线属性叠透到活动 tab 文字，置
    #   none 还原（字重仍由内联 $window_current_style 控制）；
    # ② popup-style/popup-border-style 3.8 默认 bg=themedarkgrey 等内置
    #   theme 色名，脱离 tinty——显式接管为 base00 底/base05 字/base03
    #   边（与 pane 边框同源），随 @tmux_power_* 色槽热切换；
    # ③ 内置 mode/menu 类窗口同款泄漏：choose-tree（prefix s/w）的
    #   tree-mode-border-style、右键菜单的 menu-style/menu-border-style/
    #   menu-selected-style、prefix+q 的 display-panes-border-style 默认
    #   均为 themedarkgrey 内置色——统一接管为 popup 同款（边框 fg=$G3
    #   bg=$G0、菜单底 $G0/$G4、选中行同 mode-style 的 accent 反白）。
    #   copy-mode 搜索高亮/scrollbar/preview 等语义色保持 theme 默认。
    # ④ fill-character（3.4+）：is_inside（pane 未覆盖的窗口区，即单
    #   pane 浮起后的底）默认 bg=themedarkgrey 内置色，同款泄漏——接
    #   管 $G3（较 $G0 底深三档，浮窗分层更明显）；is_outside（窗口
    #   外）$G3 ~ 纹理一并 tinty 化。
    # set-option -gq 容忍老平台未知选项（popup <3.3、fill-character
    # <3.4 均静默跳过）。
    tmux_set window-status-current-style "fg=$TC,bg=$G2,none"
    tmux_set popup-style        "fg=$G4,bg=$G0"
    tmux_set popup-border-style "fg=$G3,bg=$G0"
    tmux_set tree-mode-border-style       "fg=$G3,bg=$G0"
    tmux_set menu-style                  "fg=$G4,bg=$G0"
    tmux_set menu-border-style           "fg=$G3,bg=$G0"
    tmux_set menu-selected-style         "fg=$G4,bg=$TC"
    tmux_set display-panes-border-style  "fg=$G3,bg=$G0"
    tmux_set fill-character "#{?is_inside,#[bg=$G3] ,#[fg=$G3]#[acs]~}"

    tmux_set pane-border-style "fg=$G3,bg=default"
    tmux_set pane-active-border-style "fg=$TC,bg=default"

    tmux_set display-panes-colour "$G3"
    tmux_set display-panes-active-colour "$TC"

    tmux_set clock-mode-colour "$TC"
    tmux_set clock-mode-style 24

    tmux_set message-style "fg=$TC,bg=$G0"
    tmux_set message-command-style "fg=$TC,bg=$G0"

    # [PATCH] ④ 3.8 prompt/message 需 style 显式带 fill= 才清底（prompt.c
    # sy.fill!=8 → clearcharacter），≤3.5a 无条件整行填充——升级后 : 提
    # 示叠画状态栏、纯色条消失。补 fill=$TC 并反转配色：accent 条
    # （$TC = tinty accent 槽）g0 字（$G0），随 tinty 热切，同高亮块语
    # 言。fill= 3.4 引入；3.3a 不识别整条值会被 -gq 静默丢弃→落回出厂
    # bg=green，故门控（awk 数值比较，3.10 不误判为 3.1）。prompt-
    # cursor-*（3.8 新选项，老平台 -q 容忍）block + $G0 在 accent 条可见。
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
