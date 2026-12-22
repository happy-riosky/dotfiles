#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# 3.8+ JSON 布局串编码 "a"（活动 pane）与 "l"（上一活动 pane 历史偏移，
# 可大于 1），焦点历史不同即字串不等；还原契约是几何与 pane 顺序（顺序
# 另有断言），比对前剥除焦点标记。旧逗号格式无此文本，剥除为空操作，跨
# 版本可移植。
norm_layout() { printf '%s' "$1" | sed -e 's/"a":true,//g' -e 's/"l":[0-9]*,//g'; }

# 使用隔离 server，不得触碰真实会话。焦点类钩子无附着客户端不触发，
# 只断言装配不断言行为。需 tmux 运行时，缺失时跳过。
test_zen_lifecycle() {
  command -v tmux >/dev/null 2>&1 || { printf 'skip: tmux not found\n'; return 0; }
  local zsock="zentest-$$" ZEN="$ROOT/home/.tmux/scripts/zen.sh"
  local main win left right lw rw resid tail_p pre_layout post_layout v n
  s() { tmux -L "$zsock" "$@"; }
  z() { ZEN_TMUX="tmux -L $zsock" bash "$ZEN" "$@"; }
  wopt() { s show -w -v -t "$1" "$2" 2>/dev/null || true; }
  trap "tmux -L $zsock kill-server 2>/dev/null || true" EXIT

  s -f /dev/null new-session -d -x 200 -y 50 -n main || fail 'zen: test server boot'
  s set -g status-style 'fg=#eff1f5,bg=#303446'
  s set -g pane-border-style 'fg=#6c7086'
  main=$(s list-panes -t 0 -F '#{pane_id}' | head -n1)
  win=$(s display-message -pt "$main" '#{window_id}')

  z focus "$win" || fail 'zen: focus on'
  [ "$(s show -w -v -t "$win" @zen-focus)" = 1 ] || fail 'zen: @zen-focus set'
  [ "$(s list-panes -t "$win" -F '#{pane_id}' | grep -c .)" = 3 ] || fail 'zen: 3 panes'
  [ "$(s display-message -pt "$main" '#{pane_width}')" = 120 ] || fail 'zen: width pinned'
  left=$(s show -w -v -t "$win" @zen-left); right=$(s show -w -v -t "$win" @zen-right)
  [ "$(s display-message -pt "$left" '#{pane_left}')" = 0 ] || fail 'zen: left filler at col 0'
  lw=$(s display-message -pt "$left" '#{pane_width}')
  rw=$(s display-message -pt "$right" '#{pane_width}')
  [ "$lw" = 39 ] && [ "$rw" = 39 ] || fail 'zen: symmetric fillers 39/39'
  [ "$(s show -w -v -t "$win" pane-border-style)" = 'fg=#303446,bg=#303446' ] || fail 'zen: border painted'
  [ "$(s show -w -v -t "$win" focus-events)" = on ] || fail 'zen: focus-events local on'
  s show-hooks -p -t "$left" | grep -q "pane-focus-in.*select-pane -t .$main" || fail 'zen: filler focus hook'
  s show-hooks -w -t "$win" | grep -q window-resized || fail 'zen: window-resized hook'
  s show-hooks -g | grep -q 'after-set-option\[90\]' || fail 'zen: global retheme hook'
  [ "$(s show -g -v @zen-painted-bg)" = '#303446' ] || fail 'zen: bg cache'
  [ "$(s show -g -v pane-border-style)" = 'fg=#6c7086' ] || fail 'zen: global border leaked'

  # 主题热切换 → 钩子驱动重染（run-shell 异步，留 spawn 窗口）
  s set -g status-style 'fg=#eff1f5,bg=#232634'
  sleep 0.8
  [ "$(s show -w -v -t "$win" pane-border-style)" = 'fg=#232634,bg=#232634' ] || fail 'zen: retheme repaint on theme change'
  [ "$(s show -g -v @zen-painted-bg)" = '#232634' ] || fail 'zen: retheme cache update'

  # 弃用 status-bg 回归（tmux 3.5a status.c 语义）：legacy status-bg 非
  # default 时覆盖 status-style 的 bg——vendored tmux-power 只设 status-bg
  # （style 停留默认 bg=green），无缝着色会染成 green 亮出两条边框
  s set -g status-bg '#aabbcc'
  z retheme force || fail 'zen: retheme force (status-bg set)'
  [ "$(s show -w -v -t "$win" pane-border-style)" = 'fg=#aabbcc,bg=#aabbcc' ] || fail 'zen: legacy status-bg wins over status-style'
  [ "$(s show -g -v @zen-painted-bg)" = '#aabbcc' ] || fail 'zen: cache follows status-bg'
  s set -g -u status-bg
  z retheme force || fail 'zen: retheme force (status-bg unset)'
  [ "$(s show -w -v -t "$win" pane-border-style)" = 'fg=#232634,bg=#232634' ] || fail 'zen: falls back to status-style bg'
  [ "$(s show -g -v @zen-painted-bg)" = '#232634' ] || fail 'zen: cache restored from style bg'

  # 残留自愈：非 zen 窗口的 zen 着色签名被回收，用户异值配对不受影响
  resid=$(s new-window -d -n resid -P -F '#{window_id}')
  s set -w -t "$resid" pane-border-style 'fg=#303446,bg=#303446'
  s set -w -t "$resid" pane-active-border-style 'fg=#303446,bg=#303446'
  z retheme force || fail 'zen: retheme force'
  v=$(s show -w -v -t "$resid" pane-border-style 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: residue signature healed'
  s set -w -t "$resid" pane-border-style 'fg=#123456,bg=#123456'
  s set -w -t "$resid" pane-active-border-style 'fg=#654321,bg=#654321'
  z retheme force
  [ "$(s show -w -v -t "$resid" pane-border-style)" = 'fg=#123456,bg=#123456' ] || fail 'zen: heal false positive on user styles'
  s kill-window -t "$resid"

  s resize-window -t "$win" -x 240
  sleep 0.8
  [ "$(s display-message -pt "$main" '#{pane_width}')" = 120 ] || fail 'zen: rebalance keeps main width'
  lw=$(s display-message -pt "$left" '#{pane_width}')
  rw=$(s display-message -pt "$right" '#{pane_width}')
  [ "$lw" = 59 ] && [ "$rw" = 59 ] || fail 'zen: rebalance symmetric 59/59'

  # 等待在途 retheme 进程收敛。
  z off "$main" || fail 'zen: off'
  sleep 0.8
  [ "$(s list-panes -t "$win" -F '#{pane_id}' | grep -c .)" = 1 ] || fail 'zen: off pane count'
  v=$(s show -w -v -t "$win" pane-border-style 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: off border restored'
  v=$(s show -w -v -t "$win" focus-events 2>/dev/null || true)
  { [ -z "$v" ] || [ "$v" = off ]; } || fail 'zen: off focus-events restored'
  [ "$(s show -g -v focus-events)" = off ] || fail 'zen: off global focus-events restored'
  v=$(s show -g -v @zen-painted-bg 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: off cache removed'
  if s show-hooks -g 2>/dev/null | grep -q 'after-set-option\[90\]'; then
    fail 'zen: off hook removed'
  fi

  # off 后全量 retheme 不得复活缓存（在途 retheme 收敛回归）
  z retheme force
  v=$(s show -g -v @zen-painted-bg 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: retheme resurrects cache after off'

  # 普通 zen（prefix+Z）单 pane：保留可见边框，不染无缝色、不装 retheme 钩子
  z on "$win" || fail 'zen: normal single on'
  [ "$(s list-panes -t "$win" -F '#{pane_id}' | grep -c .)" = 3 ] || fail 'zen: normal single 3 panes'
  [ "$(s display-message -pt "$main" '#{pane_width}')" = 120 ] || fail 'zen: normal single width pinned'
  v=$(s show -w -v -t "$win" @zen-focus 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: normal single must not set @zen-focus'
  v=$(s show -w -v -t "$win" pane-border-style 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: normal single keeps pane border visible'
  if s show-hooks -g 2>/dev/null | grep -q 'after-set-option\[90\]'; then
    fail 'zen: normal single must not install retheme hook'
  fi
  v=$(s show -g -v @zen-painted-bg 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: normal single must not write bg cache'
  z off "$main" || fail 'zen: normal single off'
  [ "$(s list-panes -t "$win" -F '#{pane_id}' | grep -c .)" = 1 ] || fail 'zen: normal single off pane count'
  v=$(s show -w -v -t "$win" pane-border-style 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: normal single off border untouched'

  tail_p=$(s split-window -h -t "$main" -l 60 -P -F '#{pane_id}' 'tail -f /dev/null')
  s resize-window -t "$win" -x 200
  pre_layout=$(s display-message -pt "$main" '#{window_layout}')
  pre_order=$(s list-panes -t "$win" -F '#{pane_id}' | tr '\n' ' ')
  nwin_pre=$(s list-windows -F '#{window_id}' | grep -c .)
  z on "$main" || fail 'zen: multi on'
  left=$(wopt "$win" @zen-left)
  right=$(wopt "$win" @zen-right)
  [ -z "$left" ] || fail 'zen: user pane not in @zen-left'
  [ -n "$right" ] || fail 'zen: empty right side gets filler'
  [ "$(s show -p -v -t "$main" remain-on-exit)" = on ] || fail 'zen: remain-on-exit on main'
  s show-hooks -p -t "$main" | grep -q "pane-died.*main-died $win" || fail 'zen: pane-died hook installed'
  [ "$(s list-panes -t "$win" -F '#{pane_id}' | grep -c .)" = 3 ] || fail 'zen: multi pane count'
  [ "$(s show -w -v -t "$win" @zen-multi)" = 1 ] || fail 'zen: @zen-multi set'
  v=$(s show -w -v -t "$win" pane-border-style 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: multi normal keeps pane border visible'
  v=$(s show -w -v -t "$win" @zen-focus 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: multi normal must not set @zen-focus'
  if s show-hooks -g 2>/dev/null | grep -q 'after-set-option\[90\]'; then
    fail 'zen: multi normal must not install retheme hook'
  fi
  [ "$(wopt "$win" @zen-left-col)" = "$tail_p" ] || fail 'zen: left column anchors user pane'
  [ "$(wopt "$win" @zen-right-col)" = "$right" ] || fail 'zen: right column anchors filler'
  [ "$(s display-message -pt "$main" '#{pane_width}')" = 120 ] || fail 'zen: multi main width'
  [ "$(s display-message -pt "$main" '#{pane_left}')" = 40 ] || fail 'zen: multi main centered'
  tw=$(s display-message -pt "$tail_p" '#{pane_left}')
  [ "$tw" = 0 ] || fail "zen: sibling left side (left=$tw)"
  tw=$(s display-message -pt "$tail_p" '#{pane_width}')
  [ "$tw" = 39 ] || fail "zen: left side width 39 (width=$tw)"
  rw=$(s display-message -pt "$right" '#{pane_width}')
  rl=$(s display-message -pt "$right" '#{pane_left}')
  [ "$rw" = 39 ] && [ "$rl" = 161 ] || fail "zen: right filler at col 161 width 39 (l=$rl w=$rw)"
  s show-hooks -p -t "$right" | grep -q "pane-focus-in.*select-pane -t .$main" || fail 'zen: filler focus hook'
  if s show-hooks -p -t "$tail_p" 2>/dev/null | grep -q "pane-focus-in.*select-pane -t .$main"; then
    fail 'zen: user side pane must not get focus hook'
  fi
  [ "$(s list-windows -F '#{window_id}' | grep -c .)" = "$nwin_pre" ] || fail 'zen: park window cleaned up'
  v=$(s show -w -v -t "$win" @zen-park 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: multi on clears @zen-park handle'
  extra=$(s split-window -h -t "$main" -l 30 -P -F '#{pane_id}' 'tail -f /dev/null')
  el=$(s display-message -pt "$extra" '#{pane_left}')
  [ "$el" -ge 40 ] || fail "zen: split during zen inside column (left=$el)"
  s kill-pane -t "$extra"
  s resize-window -t "$win" -x 240
  sleep 0.8
  lw=$(s display-message -pt "$tail_p" '#{pane_width}')
  rw=$(s display-message -pt "$right" '#{pane_width}')
  [ "$lw" = 59 ] && [ "$rw" = 59 ] || fail 'zen: multi rebalance 59/59'
  [ "$(s display-message -pt "$main" '#{pane_width}')" = 120 ] || fail 'zen: multi rebalance main width'
  [ "$(s display-message -pt "$main" '#{pane_left}')" = 60 ] || fail 'zen: multi rebalance centers main'
  [ "$(s display-message -pt "$tail_p" '#{pane_left}')" = 0 ] || fail 'zen: multi rebalance left edge'
  [ "$(s display-message -pt "$right" '#{pane_left}')" = 181 ] || fail 'zen: multi rebalance right edge'
  s resize-window -t "$win" -x 200
  sleep 0.8
  z off "$main" || fail 'zen: multi off'
  post_layout=$(norm_layout "$(s display-message -pt "$main" '#{window_layout}')")
  [ "$post_layout" = "$(norm_layout "$pre_layout")" ] || fail 'zen: multi layout restored'
  post_order=$(s list-panes -t "$win" -F '#{pane_id}' | tr '\n' ' ')
  [ "$post_order" = "$pre_order" ] || fail "zen: multi pane order restored (pre=[$pre_order] post=[$post_order])"
  [ -z "$(wopt "$win" @zen-left-col)" ] || fail 'zen: off clears @zen-left-col'
  [ -z "$(wopt "$win" @zen-right-col)" ] || fail 'zen: off clears @zen-right-col'
  v=$(s show -p -v -t "$main" remain-on-exit 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: off restores remain-on-exit'
  if s show-hooks -p -t "$main" 2>/dev/null | grep -q pane-died; then
    fail 'zen: off strips pane-died hook'
  fi

  # park 恢复：模拟 on 在寄存后折损（pane 未 fold back、@zen-park 残留）
  z on "$main" || fail 'zen: recovery on'
  recov=$(s break-pane -d -s "$tail_p" -P -F '#{window_id}')
  s set -w -t "$win" @zen-park "$recov"
  z off "$main" || fail 'zen: recovery off'
  [ "$(s list-panes -t "$win" -F '#{pane_id}' | grep -c .)" = 2 ] || fail 'zen: park recovery rejoined pane'
  [ "$(norm_layout "$(s display-message -pt "$main" '#{window_layout}')")" = "$(norm_layout "$pre_layout")" ] || fail 'zen: park recovery layout'
  [ "$(s list-windows -F '#{window_id}' | grep -c .)" = "$nwin_pre" ] || fail 'zen: park recovery window cleaned'

  # 多 pane 左右分列：聚焦 pane 居中，其余按原 index 顺序交替分左右并纵
  # 向均分（无空侧不补 filler）；退出恢复快照布局、顺序与活动 pane。
  swin=$(s new-window -d -n sides -P -F '#{window_id}' 'sleep 999')
  s resize-window -t "$swin" -x 200 -y 50
  smain=$(s display-message -pt "$swin" -F '#{pane_id}')
  sp1=$(s split-window -h -l 50 -P -F '#{pane_id}' -t "$smain" 'sleep 999')
  sp2=$(s split-window -v -l 20 -P -F '#{pane_id}' -t "$smain" 'sleep 999')
  sp3=$(s split-window -v -l 10 -P -F '#{pane_id}' -t "$sp1" 'sleep 999')
  sp4=$(s split-window -h -l 30 -P -F '#{pane_id}' -t "$smain" 'sleep 999')
  s select-pane -t "$sp3"
  spre_layout=$(s display-message -pt "$sp3" '#{window_layout}')
  spre_order=$(s list-panes -t "$swin" -F '#{pane_id}' | tr '\n' ' ')
  left_expect=
  right_expect=
  idx=0
  for p in $spre_order; do
    [ "$p" = "$sp3" ] && continue
    if [ $((idx % 2)) -eq 0 ]; then
      left_expect="$left_expect $p"
    else
      right_expect="$right_expect $p"
    fi
    idx=$((idx + 1))
  done
  nwin_sides=$(s list-windows -F '#{window_id}' | grep -c .)
  z on "$sp3" || fail 'zen: sides on'
  [ "$(s list-panes -t "$swin" -F '#{pane_id}' | grep -c .)" = 5 ] || fail 'zen: sides pane count unchanged'
  [ "$(s list-windows -F '#{window_id}' | grep -c .)" = "$nwin_sides" ] || fail 'zen: sides no park window left'
  [ -z "$(wopt "$swin" @zen-left)" ] && [ -z "$(wopt "$swin" @zen-right)" ] || fail 'zen: sides no filler'
  [ "$(s display-message -pt "$sp3" '#{pane_width}')" = 120 ] || fail 'zen: sides main width'
  [ "$(s display-message -pt "$sp3" '#{pane_left}')" = 40 ] || fail 'zen: sides main centered'
  [ "$(wopt "$swin" @zen-left-col)" = "$(printf '%s\n' $left_expect | head -n1)" ] || fail 'zen: sides left anchor'
  [ "$(wopt "$swin" @zen-right-col)" = "$(printf '%s\n' $right_expect | head -n1)" ] || fail 'zen: sides right anchor'
  prev_top=-1
  for p in $left_expect; do
    [ "$(s display-message -pt "$p" '#{pane_left}')" = 0 ] || fail 'zen: left column at col 0'
    [ "$(s display-message -pt "$p" '#{pane_width}')" = 39 ] || fail 'zen: left column width'
    top=$(s display-message -pt "$p" '#{pane_top}')
    [ "$top" -gt "$prev_top" ] || fail 'zen: left column order preserved'
    prev_top=$top
    h=$(s display-message -pt "$p" '#{pane_height}')
    [ "$h" = 25 ] || [ "$h" = 24 ] || fail "zen: left column heights balanced (h=$h)"
    if s show-hooks -p -t "$p" 2>/dev/null | grep -q "pane-focus-in.*select-pane -t .$sp3"; then
      fail 'zen: sides user pane must not get focus hook'
    fi
  done
  prev_top=-1
  for p in $right_expect; do
    [ "$(s display-message -pt "$p" '#{pane_left}')" = 161 ] || fail 'zen: right column at col 161'
    [ "$(s display-message -pt "$p" '#{pane_width}')" = 39 ] || fail 'zen: right column width'
    top=$(s display-message -pt "$p" '#{pane_top}')
    [ "$top" -gt "$prev_top" ] || fail 'zen: right column order preserved'
    prev_top=$top
    h=$(s display-message -pt "$p" '#{pane_height}')
    [ "$h" = 25 ] || [ "$h" = 24 ] || fail "zen: right column heights balanced (h=$h)"
  done
  s resize-window -t "$swin" -x 240
  sleep 0.8
  [ "$(s display-message -pt "$sp3" '#{pane_width}')" = 120 ] || fail 'zen: sides rebalance main width'
  [ "$(s display-message -pt "$sp3" '#{pane_left}')" = 60 ] || fail 'zen: sides rebalance centered'
  for p in $left_expect; do
    [ "$(s display-message -pt "$p" '#{pane_left}')" = 0 ] && \
      [ "$(s display-message -pt "$p" '#{pane_width}')" = 59 ] || fail 'zen: sides rebalance left column'
  done
  for p in $right_expect; do
    [ "$(s display-message -pt "$p" '#{pane_left}')" = 181 ] && \
      [ "$(s display-message -pt "$p" '#{pane_width}')" = 59 ] || fail 'zen: sides rebalance right column'
  done
  s resize-window -t "$swin" -x 200
  sleep 0.8
  z off "$sp3" || fail 'zen: sides off'
  [ "$(norm_layout "$(s display-message -pt "$sp3" '#{window_layout}')")" = "$(norm_layout "$spre_layout")" ] || fail 'zen: sides layout restored'
  [ "$(s list-panes -t "$swin" -F '#{pane_id}' | tr '\n' ' ')" = "$spre_order" ] || fail 'zen: sides pane order restored'
  [ "$(s display-message -pt "$sp3" '#{pane_active}')" = 1 ] || fail 'zen: sides focus restored'
  [ -z "$(wopt "$swin" @zen-left-col)" ] && [ -z "$(wopt "$swin" @zen-right-col)" ] || fail 'zen: sides options cleaned'

  # focus-zen（prefix+a / toggle-focus）多 pane：只留主 pane + 两侧 filler，
  # 其余有内容 pane 寄存 park、边框无缝隐藏；退出还原布局/顺序/焦点与 park。
  nwin_focus=$(s list-windows -F '#{window_id}' | grep -c .)
  z toggle-focus "$sp3" || fail 'zen: focus multi on'
  [ "$(wopt "$swin" @zen-focus)" = 1 ] || fail 'zen: focus multi @zen-focus set'
  [ "$(s list-panes -t "$swin" -F '#{pane_id}' | grep -c .)" = 3 ] || fail 'zen: focus multi keeps only main+fillers'
  fleft=$(wopt "$swin" @zen-left)
  fright=$(wopt "$swin" @zen-right)
  [ -n "$fleft" ] && [ -n "$fright" ] || fail 'zen: focus multi both sides get fillers'
  case " $spre_order " in
    *" $fleft "*|*" $fright "*) fail 'zen: focus multi filler must not be a user pane' ;;
  esac
  [ "$(wopt "$swin" @zen-left-col)" = "$fleft" ] || fail 'zen: focus multi left anchor is filler'
  [ "$(wopt "$swin" @zen-right-col)" = "$fright" ] || fail 'zen: focus multi right anchor is filler'
  fpark=$(wopt "$swin" @zen-park)
  [ -n "$fpark" ] || fail 'zen: focus multi keeps @zen-park'
  [ "$(s list-windows -F '#{window_id}' | grep -c .)" = "$((nwin_focus + 1))" ] || fail 'zen: focus multi park window present'
  [ "$(s list-panes -t "$fpark" -F '#{pane_id}' | grep -c .)" = 4 ] || fail 'zen: focus multi parks all other user panes'
  [ "$(s show -w -v -t "$swin" pane-border-style)" = 'fg=#232634,bg=#232634' ] || fail 'zen: focus multi hides border'
  [ "$(s display-message -pt "$sp3" '#{pane_width}')" = 120 ] || fail 'zen: focus multi main width'
  [ "$(s display-message -pt "$sp3" '#{pane_left}')" = 40 ] || fail 'zen: focus multi main centered'
  [ "$(s display-message -pt "$fleft" '#{pane_left}')" = 0 ] && \
    [ "$(s display-message -pt "$fleft" '#{pane_width}')" = 39 ] || fail 'zen: focus multi left filler geometry'
  [ "$(s display-message -pt "$fright" '#{pane_left}')" = 161 ] && \
    [ "$(s display-message -pt "$fright" '#{pane_width}')" = 39 ] || fail 'zen: focus multi right filler geometry'
  s resize-window -t "$swin" -x 240
  sleep 0.8
  [ "$(s display-message -pt "$sp3" '#{pane_width}')" = 120 ] || fail 'zen: focus multi rebalance main width'
  [ "$(s display-message -pt "$sp3" '#{pane_left}')" = 60 ] || fail 'zen: focus multi rebalance centered'
  [ "$(s display-message -pt "$fleft" '#{pane_width}')" = 59 ] && \
    [ "$(s display-message -pt "$fright" '#{pane_width}')" = 59 ] || fail 'zen: focus multi rebalance fillers'
  s resize-window -t "$swin" -x 200
  sleep 0.8
  z toggle-focus "$sp3" || fail 'zen: focus multi off'
  [ "$(norm_layout "$(s display-message -pt "$sp3" '#{window_layout}')")" = "$(norm_layout "$spre_layout")" ] || fail 'zen: focus multi layout restored'
  [ "$(s list-panes -t "$swin" -F '#{pane_id}' | tr '\n' ' ')" = "$spre_order" ] || fail 'zen: focus multi pane order restored'
  [ "$(s display-message -pt "$sp3" '#{pane_active}')" = 1 ] || fail 'zen: focus multi focus restored'
  [ "$(s list-windows -F '#{window_id}' | grep -c .)" = "$nwin_focus" ] || fail 'zen: focus multi park window cleaned'
  v=$(s show -w -v -t "$swin" pane-border-style 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: focus multi off restores border'
  [ -z "$(wopt "$swin" @zen-focus)" ] && [ -z "$(wopt "$swin" @zen-park)" ] || fail 'zen: focus multi options cleaned'
  s kill-window -t "$swin"

  # 主 pane 进程退出 → pane-died 自动拆除（Can't find pane 根因修复）：
  # remain-on-exit 保留死 pane 触发钩子，off 还原后按原生语义销毁死 pane。
  # 杀的是 pane_pid（进程退出路径），不是 kill-pane（销毁路径，无钩子）。
  qwin=$(s new-window -d -n quit -P -F '#{window_id}' 'sleep 100')
  qmain=$(s display-message -pt "$qwin" -F '#{pane_id}')
  qsib=$(s split-window -h -t "$qmain" -l 40 -P -F '#{pane_id}' 'sleep 9999')
  z on "$qmain" || fail 'zen: quit-path on'
  kill "$(s display-message -pt "$qmain" '#{pane_pid}')"
  sleep 1.2
  n=$(s list-panes -t "$qwin" -F '#{pane_id}' 2>/dev/null | grep -c . || true)
  [ "$n" = 1 ] || fail "zen: quit teardown left $n panes (expect sibling only)"
  v=$(s show -w -v -t "$qwin" @zen-active 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: quit teardown zen residue'
  v=$(s show -p -v -t "$qsib" remain-on-exit 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: quit teardown keeps sibling pane options clean'
  if s show-hooks -g 2>/dev/null | grep -q 'after-set-option\['; then
    fail 'zen: quit teardown removed global retheme hook'
  fi
  s kill-window -t "$qwin"
  q2=$(s new-window -d -n q1 -P -F '#{window_id}' 'sleep 100')
  qm=$(s display-message -pt "$q2" -F '#{pane_id}')
  z on "$qm" || fail 'zen: single quit on'
  kill "$(s display-message -pt "$qm" '#{pane_pid}')"
  sleep 1.2
  n=$(s list-panes -t "$q2" -F '#{pane_id}' 2>/dev/null | grep -c . || true)
  [ "$n" = 0 ] || fail "zen: single quit closes window (left $n panes)"

  s resize-window -t "$win" -x 100
  z on "$main"
  v=$(s show -w -v -t "$win" @zen-active 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: narrow window refused'
  s resize-window -t "$win" -x 200

  # kill-window 绕过 off → retheme 全量路径兜底卸载钩子与缓存
  resid=$(s new-window -d -n leak -P -F '#{window_id}')
  z on "$(s display-message -pt "$resid" -F '#{pane_id}')" || fail 'zen: on leak window'
  s kill-window -t "$resid"
  z retheme force
  if s show-hooks -g 2>/dev/null | grep -q 'after-set-option\[90\]'; then
    fail 'zen: leak fallback removes hook'
  fi
  v=$(s show -g -v @zen-painted-bg 2>/dev/null || true)
  [ -z "$v" ] || fail 'zen: leak fallback removes cache'

  # 容错拆除：main 已死，从 filler 再按 toggle
  s kill-pane -t "$tail_p"
  z on "$main" || fail 'zen: tolerant on'
  left=$(s show -w -v -t "$win" @zen-left)
  s kill-pane -t "$main"
  z toggle "$left" || fail 'zen: tolerant toggle from filler'
  n=$(s list-panes -t "$win" -F '#{pane_id}' 2>/dev/null | grep -c . || true)
  [ "$n" = 0 ] || fail 'zen: tolerant teardown closes window'
}

test_zen_lifecycle
printf 'tmux zen tests passed\n'
