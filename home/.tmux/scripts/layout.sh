#!/usr/bin/env bash
# layout.sh - prefix+C-w pane 布局选择弹窗：七个标准布局（tmux 3.8
# layout_sets[] 全集 = prefix+Space 循环 + prefix+M-1..M-7）加 zen 分列
# 布局与 focus-zen 专注布局（聚焦 pane 居中、其余隐藏或左右交替分列；
# 选后经 zen.sh 进入对应模式，退出恢复原布局）fzf --reverse 列表，
# 标准布局 Enter 后 select-layout 到
# 当前窗口——prefix+Space 盲切 next-layout 的可视补足。--preview 生成铺满
# 预览窗格（fzf 导出的 FZF_PREVIEW_LINES/COLUMNS）的 ASCII 示意图（数字 =
# pane），尺寸语义对齐 tmux 3.8 layout-set.c：main-* 的主 pane 取
# main-pane-height/width 选项（默认 24 行/80 列，支持 %）对当前窗口尺寸的
# 占比——Space 产出的"不均分"程度由此决定，示意图随之（夹在 20%-85% 保
# 可读）；pane 数与 tiled 排布（末行单 pane 占满全宽、
# tiled-layout-max-columns 上限）取窗口实况；zen 预览按 @zen-width 占
# 窗宽比例画居中列，其余 pane 按原顺序交替画到左右两侧，空侧标注 filler；
# focus-zen 预览则恒为居中主 pane + 两侧 filler。
# 示意图恒恰好放下，故用 --preview-window noinfo 关掉 fzf 默认画在预览区
# 右上角的滚动偏移标识（1/N，会压住示意图边框）。
# 交互同 prefix+C-j 会话选择：即焚 switcher 类直跑 popup（不做 3.8
# new-pane 双绑定，select-layout 须作用于外层窗口）、ESC/C-c 静默退出、
# fzf 缺失静默不弹窗。
# 当前窗口在弹窗内 runtime 解析：display-message 经 popup client 回到
# 会话当前窗口（同 C-j 的 #S 解析路径），再显式 -t 免多客户端歧义。
# select-layout 只重排平铺 pane（floating pane 不受影响）；单 pane 窗口
# 各布局等价，弹窗照常可用。契约测试见 tests/tmux.sh。
set -euo pipefail

# 布局名列表；形状语义由 --preview ASCII 示意图承担。
layouts() {
  printf '%s\n' \
    even-horizontal \
    even-vertical \
    main-horizontal \
    main-vertical \
    tiled \
    main-horizontal-mirrored \
    main-vertical-mirrored \
    zen \
    focus-zen
}

# pct_or_abs STR BASE DEFAULT：tmux 选项值解析（同 args_string_percentage）
# ——"N%" 取 BASE 的 N%，纯数字原样，其余回落 DEFAULT。
pct_or_abs() {
  case "$1" in
    *%)
      case "${1%\%}" in
        ''|*[!0-9]*) printf '%d' "$3" ;;
        *) printf '%d' $(( ${1%\%} * $2 / 100 )) ;;
      esac
      ;;
    ''|*[!0-9]*) printf '%d' "$3" ;;
    *) printf '%d' "$1" ;;
  esac
}

# --preview NAME：按预览窗格尺寸与当前窗口实况生成布局示意图。
# 渲染用格栅法：每布局先铺 pane 矩形（相邻矩形共用 1 列/行边框），再按
# 邻接边拼盒线字符；直跑无 tmux 时用 stock 默认（4 pane / 120×40 /
# main-pane 80×24 / 无限列）。
preview() {
  local rows cols panes wins ww wh sx sy mh other oh mw ow maxcols zenw
  local mainh mainw otherh otherw
  rows="${FZF_PREVIEW_LINES:-16}" cols="${FZF_PREVIEW_COLUMNS:-40}"
  case "$rows" in ''|*[!0-9]*) rows=16 ;; esac
  case "$cols" in ''|*[!0-9]*) cols=40 ;; esac
  [ "$rows" -ge 7 ] || rows=7
  [ "$cols" -ge 15 ] || cols=15

  # 窗口实况（popup 内 runtime 解析，同选后 select-layout 的路径）。
  panes="$(tmux display-message -p '#{window_panes}' 2>/dev/null || true)"
  wins="$(tmux display-message -p '#{window_width}x#{window_height}' 2>/dev/null || true)"
  mainh="$(tmux show-option -gqv main-pane-height 2>/dev/null || true)"
  mainw="$(tmux show-option -gqv main-pane-width 2>/dev/null || true)"
  otherh="$(tmux show-option -gqv other-pane-height 2>/dev/null || true)"
  otherw="$(tmux show-option -gqv other-pane-width 2>/dev/null || true)"
  maxcols="$(tmux show-option -gqv tiled-layout-max-columns 2>/dev/null || true)"
  zenw="$(tmux show-option -wqv @zen-width 2>/dev/null || true)"
  case "$zenw" in
    ''|*[!0-9]*) zenw="$(tmux show-option -gqv @zen-width 2>/dev/null || true)" ;;
  esac
  case "$zenw" in ''|*[!0-9]*) zenw=120 ;; esac

  case "$panes" in ''|*[!0-9]*) panes=4 ;; esac
  [ "$panes" -ge 1 ] || panes=4
  case "$wins" in *x*) ww="${wins%x*}"; wh="${wins#*x}" ;; *) ww=120; wh=40 ;; esac
  case "$ww" in ''|*[!0-9]*) ww=120 ;; esac
  case "$wh" in ''|*[!0-9]*) wh=40 ;; esac
  case "$maxcols" in ''|*[!0-9]*) maxcols=0 ;; esac

  # main-horizontal：mainh 越界时缩到留 1 行，other-pane-height 非 0 时
  # 由它反推（tmux layout_set_main_h 的分支顺序）。
  sy=$((wh - 1))
  mh="$(pct_or_abs "$mainh" "$sy" 24)"
  if [ $((mh + 1)) -ge "$sy" ]; then
    if [ "$sy" -le 2 ]; then mh=1; else mh=$((sy - 1)); fi
    other=1
  else
    oh="$(pct_or_abs "$otherh" "$sy" 0)"
    if [ "$oh" -le 0 ] || [ "$oh" -gt "$sy" ] || [ $((sy - oh)) -lt "$mh" ]; then
      other=$((sy - mh))
    else
      other=$oh
      mh=$((sy - other))
    fi
  fi
  mh=$((mh * 100 / (mh + other + 1)))

  # main-vertical：同语义，基准为窗口列数。
  sx=$((ww - 1))
  mw="$(pct_or_abs "$mainw" "$sx" 80)"
  if [ $((mw + 1)) -ge "$sx" ]; then
    if [ "$sx" -le 2 ]; then mw=1; else mw=$((sx - 1)); fi
    ow=1
  else
    ow="$(pct_or_abs "$otherw" "$sx" 0)"
    if [ "$ow" -le 0 ] || [ "$ow" -gt "$sx" ] || [ $((sx - ow)) -lt "$mw" ]; then
      ow=$((sx - mw))
    else
      mw=$((sx - ow))
    fi
  fi
  mw=$((mw * 100 / (mw + ow + 1)))

  awk -v layout="${1:-}" -v W="$cols" -v H="$rows" \
    -v N="$panes" -v MH="$mh" -v MW="$mw" -v COLMAX="$maxcols" \
    -v ZW="$zenw" -v WW="$ww" '
    # rect(x, y, w, h[, lbl])：左下闭合的格栅矩形，落盘其四边。lbl 缺省
    # 按创建序编号；"0" 表示无编号（zen 空侧 filler），其余为指定编号。
    function rect(x, y, w, h, lbl,   i, j) {
      n++; RX[n] = x; RY[n] = y; RW[n] = w; RH[n] = h
      if (lbl == "") LBL[n] = "auto"
      else if (lbl == "0") LBL[n] = ""
      else LBL[n] = lbl
      for (i = x; i < x + w; i++) { HZ[y, i] = 1; HZ[y + h - 1, i] = 1 }
      for (j = y; j < y + h; j++) { VT[j, x] = 1; VT[j, x + w - 1] = 1 }
    }
    # split_h/split_v：w×h 区域均分 k 份（相邻矩形共用 1 列/行边框）
    function split_h(x, y, w, h, k,   i, b0, b1) {
      if (k <= 0) return
      if (k == 1) { rect(x, y, w, h); return }
      for (i = 0; i < k; i++) {
        b0 = int(i * (w - 1) / k)
        b1 = (i == k - 1) ? w - 1 : int((i + 1) * (w - 1) / k)
        rect(x + b0, y, b1 - b0 + 1, h)
      }
    }
    function split_v(x, y, w, h, k,   i, b0, b1) {
      if (k <= 0) return
      if (k == 1) { rect(x, y, w, h); return }
      for (i = 0; i < k; i++) {
        b0 = int(i * (h - 1) / k)
        b1 = (i == k - 1) ? h - 1 : int((i + 1) * (h - 1) / k)
        rect(x, y + b0, w, b1 - b0 + 1)
      }
    }
    # glyph(y, x)：按上下左右邻接边选盒线字符
    function glyph(y, x,   u, d, l, r) {
      u = VT[y - 1, x]; d = VT[y + 1, x]; l = HZ[y, x - 1]; r = HZ[y, x + 1]
      if (u && d && l && r) return "┼"
      if (u && d && r) return "├"
      if (u && d && l) return "┤"
      if (l && r && d) return "┬"
      if (l && r && u) return "┴"
      if (d && r) return "┌"
      if (d && l) return "┐"
      if (u && r) return "└"
      if (u && l) return "┘"
      if (u || d) return "│"
      if (l || r) return "─"
      return HZ[y, x] ? "─" : "│"
    }
    BEGIN {
      if (N < 1) N = 1
      if (MH < 20) MH = 20
      if (MH > 85) MH = 85
      if (MW < 20) MW = 20
      if (MW > 85) MW = 85
      if (N == 1 && layout != "zen" && layout != "focus-zen") {
        rect(0, 0, W, H)
      } else if (layout == "even-horizontal") {
        split_h(0, 0, W, H, N)
      } else if (layout == "even-vertical") {
        split_v(0, 0, W, H, N)
      } else if (layout == "main-horizontal") {
        mh = int(H * MH / 100); if (mh < 3) mh = 3; if (mh > H - 3) mh = H - 3
        rect(0, 0, W, mh + 1)
        split_h(0, mh, W, H - mh, N - 1)
      } else if (layout == "main-horizontal-mirrored") {
        mh = int(H * MH / 100); if (mh < 3) mh = 3; if (mh > H - 3) mh = H - 3
        split_h(0, 0, W, H - mh, N - 1)
        rect(0, H - 1 - mh, W, mh + 1)
      } else if (layout == "main-vertical") {
        mw = int(W * MW / 100); if (mw < 5) mw = 5; if (mw > W - 5) mw = W - 5
        rect(0, 0, mw + 1, H)
        split_v(mw, 0, W - mw, H, N - 1)
      } else if (layout == "main-vertical-mirrored") {
        mw = int(W * MW / 100); if (mw < 5) mw = 5; if (mw > W - 5) mw = W - 5
        split_v(0, 0, W - mw, H, N - 1)
        rect(W - 1 - mw, 0, mw + 1, H)
      } else if (layout == "tiled") {
        # tmux layout_set_tiled：先加行再加列；末行只剩 1 个 pane 时占满
        # 全宽，其余末行由最后一个 pane 拉伸补满。
        rows = 1; cols = 1
        while (rows * cols < N) {
          rows++
          if (rows * cols < N && (COLMAX == 0 || cols < COLMAX)) cols++
        }
        for (j = 0; j < rows; j++) {
          y0 = int(j * (H - 1) / rows)
          y1 = (j == rows - 1) ? H - 1 : int((j + 1) * (H - 1) / rows)
          count = N - j * cols
          if (count > cols) count = cols
          if (count <= 0) break
          if (count == 1) { rect(0, y0, W, y1 - y0 + 1); continue }
          for (i = 0; i < count; i++) {
            x0 = int(i * (W - 1) / cols)
            x1 = (i == count - 1) ? W - 1 : int((i + 1) * (W - 1) / cols)
            rect(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
          }
        }
      } else if (layout == "zen" || layout == "focus-zen") {
        # 居中列宽取 @zen-width/window_width 比例（夹在 40%-55% 保两侧
        # 可读，窄窗也画出三列）；zen 其余 pane 按原顺序交替分左右（左
        # 2,4,6… / 右 3,5,7…），空侧画标注 filler 的自动占位框（单
        # pane 时两侧都是 filler）；focus-zen 隐藏其他 pane，恒为两侧
        # filler。
        if (ZW <= 0) ZW = 120
        if (WW <= 0) WW = 120
        avail = W - 4
        c = int(avail * ZW / WW)
        minc = int(avail * 40 / 100)
        if (minc < 5) minc = 5
        maxc = int(avail * 55 / 100)
        if (maxc < minc) maxc = minc
        if (c < minc) c = minc
        if (c > maxc) c = maxc
        rem = avail - c
        l = int(rem / 2)
        sep1 = l + 1
        sep2 = sep1 + c + 1
        if (layout == "focus-zen") {
          kl = 0
          kr = 0
        } else {
          kl = int(N / 2)
          kr = N - 1 - kl
        }
        rect(sep1, 0, c + 2, H, "1")
        if (kl > 0) {
          for (i = 0; i < kl; i++) {
            b0 = int(i * (H - 1) / kl)
            b1 = (i == kl - 1) ? H - 1 : int((i + 1) * (H - 1) / kl)
            rect(0, b0, sep1 + 1, b1 - b0 + 1, (2 + 2 * i) "")
          }
        } else {
          rect(0, 0, sep1 + 1, H, "filler")
        }
        if (kr > 0) {
          for (i = 0; i < kr; i++) {
            b0 = int(i * (H - 1) / kr)
            b1 = (i == kr - 1) ? H - 1 : int((i + 1) * (H - 1) / kr)
            rect(sep2, b0, W - sep2, b1 - b0 + 1, (3 + 2 * i) "")
          }
        } else {
          rect(sep2, 0, W - sep2, H, "filler")
        }
      }
      if (n == 0) exit
      for (y = 0; y < H; y++)
        for (x = 0; x < W; x++)
          G[y, x] = (HZ[y, x] || VT[y, x]) ? glyph(y, x) : " "
      for (i = 1; i <= n; i++) {
        if (LBL[i] == "") continue
        d = (LBL[i] == "auto") ? i "" : LBL[i]
        if (RW[i] >= length(d) + 2 && RH[i] >= 3) {
          cx = RX[i] + int((RW[i] - length(d)) / 2)
          cy = RY[i] + int(RH[i] / 2)
          for (k = 0; k < length(d); k++) G[cy, cx + k] = substr(d, k + 1, 1)
        }
      }
      for (y = 0; y < H; y++) {
        line = ""
        for (x = 0; x < W; x++) line = line G[y, x]
        print line
      }
    }
  '
}

case "${1:-}" in
  --preview) preview "${2:-}"; exit 0 ;;
esac

command -v fzf >/dev/null 2>&1 || exit 0

case $0 in
  */*) self_dir=${0%/*} ;;
  *)   self_dir=. ;;
esac

# 弹窗内解析当前窗口（popup client → 会话当前窗口），后续显式 -t。
win="$(tmux display-message -p '#{window_id}')"
sel="$(layouts | fzf --reverse --cycle \
  --preview-window noinfo --preview "$0 --preview {}")" || exit 0
[ -n "$sel" ] || exit 0
if [ "$sel" = zen ]; then
  # zen 是带退出还原生命周期的模式，不能经 select-layout 应用。
  exec "$self_dir/zen.sh" on "$win"
elif [ "$sel" = focus-zen ]; then
  exec "$self_dir/zen.sh" focus "$win"
fi
exec tmux select-layout -t "$win" "$sel"
