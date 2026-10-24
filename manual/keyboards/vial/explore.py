#!/usr/bin/env python3
"""交互式浏览 keymap.toml 的共享键位（curses，无第三方依赖）。

h/l 翻层 · j/k 行走（行高亮 + 整行详情）· 0-7 跳层 · Tab 切段落（Layers/Combo/TapDance/Macro）· ? 帮助 · q 退出
--print [层号]：静态渲染一次后退出（层号如 1,3；缺省全部层），效果等同曾经的 build.py show。
"""
import argparse
import curses
import os
import re
import shutil
import sys
import textwrap
from pathlib import Path

if sys.version_info < (3, 11):
    _main = Path(sys.argv[0]).resolve()
    for _cand in ("python3.14", "python3.13", "python3.12", "python3.11"):
        _exe = shutil.which(_cand)
        if _exe:
            os.execv(_exe, [_exe, str(_main), *sys.argv[1:]])
    sys.exit("Python 3.11+ (tomllib) required; brew's python3.14 works")

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build  # noqa: E402

ROW_COLS = build.ROW_COLS
THUMB_COLS = build.THUMB_COLS
SECTION_NAMES = ("Layers", "Combo", "TapDance", "Macro")
BASE_NAMES = {
    (0, 1): "Q", (0, 2): "W", (0, 3): "E", (0, 4): "R", (0, 5): "T",
    (0, 7): "Y", (0, 8): "U", (0, 9): "I", (0, 10): "O", (0, 11): "P",
    (1, 1): "A", (1, 2): "S", (1, 3): "D", (1, 4): "F", (1, 5): "G",
    (1, 7): "H", (1, 8): "J", (1, 9): "K", (1, 10): "L", (1, 11): ";",
    (2, 1): "Z", (2, 2): "X", (2, 3): "C", (2, 4): "V", (2, 5): "B",
    (2, 7): "N", (2, 8): "M", (2, 9): ",", (2, 10): ".", (2, 11): "/",
    (3, 4): "TAB", (3, 5): "SPC", (3, 6): "BSP", (3, 7): "ENT",
}

GLYPH = {
    "KC_GRAVE": ("`", "~"), "KC_1": ("1", "!"), "KC_2": ("2", "@"), "KC_3": ("3", "#"),
    "KC_4": ("4", "$"), "KC_5": ("5", "%"), "KC_6": ("6", "^"), "KC_7": ("7", "&"),
    "KC_8": ("8", "*"), "KC_9": ("9", "("), "KC_0": ("0", ")"),
    "KC_MINUS": ("-", "_"), "KC_EQUAL": ("=", "+"),
    "KC_LBRACKET": ("[", "{"), "KC_RBRACKET": ("]", "}"),
    "KC_BSLASH": ("\\", "|"), "KC_SCOLON": (";", ":"), "KC_QUOTE": ("'", '"'),
    "KC_COMMA": (",", "<"), "KC_DOT": (".", ">"), "KC_SLASH": ("/", "?"),
    "KC_SPACE": ("SPC", None), "KC_TAB": ("TAB", None), "KC_ENTER": ("ENT", None),
    "KC_BSPACE": ("BSP", None), "KC_DELETE": ("DEL", None), "KC_ESCAPE": ("ESC", None),
    "KC_CAPSLOCK": ("CAPS", None), "KC_INSERT": ("INS", None),
    "KC_PGUP": ("PGU", None), "KC_PGDOWN": ("PGD", None),
    "KC_UP": ("\u2191", None), "KC_DOWN": ("\u2193", None),
    "KC_LEFT": ("\u2190", None), "KC_RIGHT": ("\u2192", None),
    "KC_AUDIO_MUTE": ("MUTE", None), "KC_AUDIO_VOL_DOWN": ("VOL-", None), "KC_AUDIO_VOL_UP": ("VOL+", None),
    "KC_MEDIA_PREV_TRACK": ("PREV", None), "KC_MEDIA_PLAY_PAUSE": ("PLAY", None),
    "KC_MEDIA_NEXT_TRACK": ("NEXT", None),
    "KC_BRIGHTNESS_DOWN": ("BRI-", None), "KC_BRIGHTNESS_UP": ("BRI+", None),
    "KC_MS_U": ("MS\u2191", None), "KC_MS_D": ("MS\u2193", None),
    "KC_MS_L": ("MS\u2190", None), "KC_MS_R": ("MS\u2192", None),
    "KC_WH_U": ("WH\u2191", None), "KC_WH_D": ("WH\u2193", None),
    "KC_WH_L": ("WH\u2190", None), "KC_WH_R": ("WH\u2192", None),
    "KC_BTN1": ("BTN1", None), "KC_BTN2": ("BTN2", None),
}
OSM_LABELS = {"MOD_LCTL": "osc", "MOD_LSFT": "oss", "MOD_LALT": "osa", "MOD_LGUI": "osg",
              "MOD_RCTL": "osC", "MOD_RSFT": "osS", "MOD_RALT": "osA", "MOD_RGUI": "osG"}
HINTS = "[h/l] layer [j/k] row/sel [0-7] goto [Tab] section [?] help [q] quit"


def _glyph_for(name):
    if name in ("KC_NO", "KC_TRNS"):
        return {"KC_NO": "\u00b7", "KC_TRNS": "\u25bd"}[name]
    for cand in (name, build.ALIAS.get(name)):
        if cand and cand in GLYPH:
            return GLYPH[cand][0]
    m = re.fullmatch(r"KC_([A-Z])", name)
    if m:
        return m.group(1)
    m = re.fullmatch(r"KC_F(\d+)", name)
    if m:
        return "F%s" % m.group(1)
    m = re.fullmatch(r"M(\d+)", name)
    if m:
        return name
    return None


def _tap_key(s, depth=0):
    if depth > 6:
        return None
    m = build.WRAP_RE.fullmatch(s)
    if not m:
        return s
    args = build._split_args(m.group(2))
    if not args:
        return None
    return _tap_key(args[-1], depth + 1)


def key_glyph(v):
    """键值 → (显示字形, 脚注键值或 None)。字形可直接显示则无脚注。"""
    s = str(v)
    if s.startswith("OSM("):
        return OSM_LABELS.get(s[4:-1], s), None
    m = re.fullmatch(r"MO\((\d+)\)", s)
    if m:
        return "MO%s" % m.group(1), None
    m = re.fullmatch(r"(?:LSFT|RSFT)\(([^()]+)\)", s)
    if m and m.group(1) in GLYPH and GLYPH[m.group(1)][1]:
        return GLYPH[m.group(1)][1], None
    g = _glyph_for(s)
    if g is not None:
        return g, None
    inner = _tap_key(s)
    g = _glyph_for(inner) if inner is not None else None
    return g, s


def grid_texts(lay):
    """Compact one-line-per-row grid (fallback for narrow terminals)."""
    footnotes = []

    def cell(v):
        g, fn = key_glyph(v)
        if fn is None:
            return str(g) if g is not None else "?"
        footnotes.append(fn)
        return "%s*%d" % (g, len(footnotes)) if g else "*%d" % len(footnotes)

    rows = [[cell(v) for v in row] for row in lay["rows"]]
    thumbs = [cell(v) for v in lay["thumbs"]]
    lines = []
    for i in range(3):
        lines.append("  " + " ".join("%-5s" % c for c in rows[i][:5]) + "  "
                     + " ".join("%-5s" % c for c in rows[i][5:]))
    lines.append("      Thumbs: " + "  ".join("%-5s" % t for t in thumbs))
    return lines, footnotes


def grid_box(lay):
    """Boxed table (two hands side by side, thumbs at physical positions).

    Returns (lines, row_lines, footnotes, width):
    row_lines[i] = display-line index of logical row i (0-3) for highlight.
    """
    footnotes = []

    def cell(v):
        g, fn = key_glyph(v)
        if fn is None:
            return str(g) if g is not None else "?"
        footnotes.append(fn)
        return "%s*%d" % (g, len(footnotes)) if g else "*%d" % len(footnotes)

    left = [[""] * 5 for _ in range(4)]
    right = [[""] * 5 for _ in range(4)]
    for r in range(3):
        for j in range(5):
            left[r][j] = cell(lay["rows"][r][j])
            right[r][j] = cell(lay["rows"][r][5 + j])
    tvals = [cell(v) for v in lay["thumbs"]]
    left[3][3], left[3][4] = tvals[0], tvals[1]
    right[3][0], right[3][1] = tvals[2], tvals[3]

    cw = 3
    for row in left + right:
        for c in row:
            if c:
                cw = max(cw, min(6, len(c)))

    def border(l, m, r_):
        return l + m.join("\u2500" * cw for _ in range(5)) + r_

    def content(row):
        return "\u2502" + "\u2502".join(c.center(cw)[:cw] for c in row) + "\u2502"

    def hand_table(grid):
        out = [border("\u250c", "\u252c", "\u2510")]
        rows_at = []
        for i in range(4):
            if i:
                out.append(border("\u251c", "\u253c", "\u2524"))
            out.append(content(grid[i]))
            rows_at.append(len(out) - 1)
        out.append(border("\u2514", "\u2534", "\u2518"))
        return out, rows_at

    ll, lrows = hand_table(left)
    rl, _ = hand_table(right)
    lines = [a + "   " + b for a, b in zip(ll, rl)]
    return lines, lrows, footnotes, max(len(x) for x in lines)


def row_pairs(lay, i):
    if i < 3:
        vals = lay["rows"][i]
        roles = [(i, c) for c in ROW_COLS]
        pairs = ["%s=%s" % (BASE_NAMES[role], v) for role, v in zip(roles[:5], vals[:5])]
        pairs.append("|")
        pairs += ["%s=%s" % (BASE_NAMES[role], v) for role, v in zip(roles[5:], vals[5:])]
    else:
        vals = lay["thumbs"]
        roles = [(3, c) for c in THUMB_COLS]
        pairs = ["%s=%s" % (BASE_NAMES[role], v) for role, v in zip(roles, vals)]
    return pairs


def find_on_base(src, keyvalue):
    lay0 = src["layers"][0]
    for r in range(3):
        for j, v in enumerate(lay0["rows"][r]):
            if v == keyvalue:
                return (r, ROW_COLS[j])
    for j, v in enumerate(lay0["thumbs"]):
        if v == keyvalue:
            return (3, THUMB_COLS[j])
    return None


def base_label(src, keyvalue):
    role = find_on_base(src, keyvalue)
    if role is None:
        return "?"
    return "%s(%s)" % (build.pos_label(role), BASE_NAMES[role])


def _macro_summary(actions):
    return " \u00b7 ".join(" ".join(str(x) for x in a) for a in actions)


def cmd_print(spec):
    src = build.load_source()
    defined = [lay["index"] for lay in src["layers"]]
    layers = src["layers"]
    if spec is not None and spec != "":
        want = []
        for part in spec.split(","):
            part = part.strip()
            if not part:
                continue
            if not part.isdigit() or int(part) not in defined:
                sys.exit("Invalid layer: %s (defined: %s)" % (part, ",".join(map(str, defined))))
            want.append(int(part))
        layers = [lay for lay in src["layers"] if lay["index"] in want]
    for lay in layers:
        lines, _, footnotes, _ = grid_box(lay)
        print("Layer %d - %s" % (lay["index"], lay.get("name", "")))
        for ln in lines:
            print(ln)
        for i, fn in enumerate(footnotes):
            print("  *%d %s" % (i + 1, fn))
        print()


def _nentries(src, section):
    return len((src["layers"], src["combo"], src["tap_dance"], src["macro"])[section])


def _put(stdscr, y, text, attr=0):
    h, w = stdscr.getmaxyx()
    if 0 <= y < h - 1:
        try:
            stdscr.addstr(y, 0, text[: max(1, w - 1)], attr)
        except curses.error:
            pass


def _draw_layer(stdscr, st, src):
    h, w = stdscr.getmaxyx()
    lay = src["layers"][st["layer"]]
    y = 0
    _put(stdscr, y, " Layer %d/%d - %s" % (st["layer"], len(src["layers"]) - 1, lay.get("name", "")),
         curses.A_BOLD)
    y += 2
    lines, row_lines, footnotes, twidth = grid_box(lay)
    if twidth > w - 1:
        lines, footnotes = grid_texts(lay)
        row_lines = list(range(4))
    for i, ln in enumerate(lines):
        _put(stdscr, y + i, ln, curses.A_REVERSE if i == row_lines[st["row"]] else 0)
    y += len(lines) + 1
    _put(stdscr, y, "\u2500" * min(w - 2, 62))
    y += 1
    for i in range(4):
        label = "r%d" % i if i < 3 else "Th"
        text = "  ".join(row_pairs(lay, i))
        for j, ln in enumerate(textwrap.wrap(text, width=max(20, w - 8))[:2]):
            prefix = " %-3s " % label if j == 0 else "     "
            _put(stdscr, y, prefix + ln, curses.A_REVERSE if i == st["row"] else 0)
            y += 1
    if footnotes:
        y += 1
        text = "   ".join("*%d %s" % (i + 1, f) for i, f in enumerate(footnotes))
        for ln in textwrap.wrap(text, width=max(20, w - 4))[:3]:
            _put(stdscr, y, "  " + ln)
            y += 1


def _draw_combo(stdscr, st, src):
    combos = src["combo"]
    sel = st["sel"][1]
    y = 0
    _put(stdscr, y, " Combo %d/%d" % (sel + 1, len(combos)), curses.A_BOLD)
    y += 2
    for i, cb in enumerate(combos):
        line = (" > " if i == sel else "   ") + " + ".join(cb["keys"]) + " \u2192 " + cb["action"]
        _put(stdscr, y + i, line, curses.A_REVERSE if i == sel else 0)
    y += len(combos) + 1
    h, w = stdscr.getmaxyx()
    _put(stdscr, y, "\u2500" * min(w - 2, 62))
    y += 1
    cb = combos[sel]
    for ln in textwrap.wrap("Trigger: " + " + ".join(cb["keys"]) + " \u2192 " + cb["action"],
                            width=max(20, w - 4))[:2]:
        _put(stdscr, y, "  " + ln)
        y += 1
    locs = " + ".join(base_label(src, k) for k in cb["keys"])
    _put(stdscr, y, "  Base positions: %s" % locs)


def _draw_td(stdscr, st, src):
    tds = src["tap_dance"]
    sel = st["sel"][2]
    y = 0
    _put(stdscr, y, " TapDance %d/%d" % (sel + 1, len(tds)), curses.A_BOLD)
    y += 2
    for i, td in enumerate(tds):
        line = (" > " if i == sel else "   ") + "TD%d  tap:%s  hold:%s  double:%s  tap_hold:%s" % (
            td["index"], td["tap"], td["hold"], td["double_tap"], td["tap_hold"])
        _put(stdscr, y + i, line, curses.A_REVERSE if i == sel else 0)
    y += len(tds) + 1
    h, w = stdscr.getmaxyx()
    _put(stdscr, y, "\u2500" * min(w - 2, 62))
    y += 1
    td = tds[sel]
    _put(stdscr, y, "  TD%d \u00b7 tap=%s \u00b7 hold=%s \u00b7 double_tap=%s \u00b7 tap_hold=%s \u00b7 term=%dms"
         % (td["index"], td["tap"], td["hold"], td["double_tap"], td["tap_hold"], td["term"]))


def _draw_macro(stdscr, st, src):
    macros = src["macro"]
    sel = st["sel"][3]
    y = 0
    _put(stdscr, y, " Macro %d/%d" % (sel + 1, len(macros)), curses.A_BOLD)
    y += 2
    for i, mc in enumerate(macros):
        line = (" > " if i == sel else "   ") + "M%d  %s" % (mc["index"], _macro_summary(mc["actions"]))
        _put(stdscr, y + i, line, curses.A_REVERSE if i == sel else 0)
    y += len(macros) + 1
    h, w = stdscr.getmaxyx()
    _put(stdscr, y, "\u2500" * min(w - 2, 62))
    y += 1
    _put(stdscr, y, "  Referenced as M<index> in the keymap; key_override is not managed in keymap.toml")


def _draw_help(stdscr):
    stdscr.erase()
    h, w = stdscr.getmaxyx()
    try:
        stdscr.border()
    except curses.error:
        pass
    lines = [
        "explore.py - key bindings",
        "",
        " h / l     previous / next layer (Layers view, wraps)",
        " j / k     down / up: Layers = row highlight; full keycodes of",
        "           ALL rows are listed below the grid (selected row",
        "           highlighted there too); list views = select entry",
        " 0-7       jump to layer (from any view, switches to Layers)",
        " Tab       cycle Layers -> Combo -> TapDance -> Macro (Shift+Tab back)",
        " ?         toggle this help",
        " q / Esc   quit",
        "",
        " Combo view shows the base-layer positions of trigger keys.",
        " key_override is not managed in keymap.toml and not shown.",
    ]
    for i, ln in enumerate(lines):
        if 1 + i < h - 1:
            try:
                stdscr.addstr(1 + i, 2, ln[: max(1, w - 4)], curses.A_BOLD if i == 0 else 0)
            except curses.error:
                pass


def _loop(stdscr, src):
    curses.curs_set(0)
    stdscr.keypad(True)
    st = {"section": 0, "layer": 0, "row": 0, "sel": [0, 0, 0, 0], "help": False}
    nl = len(src["layers"])
    drawers = (_draw_layer, _draw_combo, _draw_td, _draw_macro)
    while True:
        stdscr.erase()
        if st["help"]:
            _draw_help(stdscr)
        else:
            drawers[st["section"]](stdscr, st, src)
            h, w = stdscr.getmaxyx()
            try:
                stdscr.addstr(h - 1, 0, (" %s \u00b7 %s" % (SECTION_NAMES[st["section"]], HINTS))[: max(1, w - 1)],
                              curses.A_REVERSE)
            except curses.error:
                pass
        stdscr.refresh()
        ch = stdscr.getch()
        if ch == -1:
            return
        if st["help"]:
            st["help"] = False
            if ch in (ord("q"), 27):
                return
            continue
        if ch in (ord("q"), 27):
            return
        if ch == ord("?"):
            st["help"] = True
        elif ch in (9, curses.KEY_BTAB):
            st["section"] = (st["section"] + (1 if ch == 9 else -1)) % 4
        elif ch in (curses.KEY_LEFT, ord("h")) and st["section"] == 0:
            st["layer"] = (st["layer"] - 1) % nl
        elif ch in (curses.KEY_RIGHT, ord("l")) and st["section"] == 0:
            st["layer"] = (st["layer"] + 1) % nl
        elif ch in (curses.KEY_DOWN, ord("j")):
            if st["section"] == 0:
                st["row"] = min(3, st["row"] + 1)
            else:
                st["sel"][st["section"]] = min(_nentries(src, st["section"]) - 1, st["sel"][st["section"]] + 1)
        elif ch in (curses.KEY_UP, ord("k")):
            if st["section"] == 0:
                st["row"] = max(0, st["row"] - 1)
            else:
                st["sel"][st["section"]] = max(0, st["sel"][st["section"]] - 1)
        elif ord("0") <= ch <= ord("7"):
            li = ch - ord("0")
            if li < nl:
                st["section"] = 0
                st["layer"] = li


def main():
    ap = argparse.ArgumentParser(description="交互式浏览 keymap.toml 共享键位（详见文件头按键说明）")
    ap.add_argument("--print", dest="print_spec", nargs="?", const="", metavar="层号",
                    help="静态渲染一次后退出（层号如 1,3；缺省全部层）")
    args = ap.parse_args()
    if args.print_spec is not None:
        cmd_print(args.print_spec)
        return
    src = build.load_source()
    try:
        curses.wrapper(_loop, src)
    except (curses.error, OSError):
        sys.exit("Cannot start terminal UI (TTY required); use --print for static output")


if __name__ == "__main__":
    main()
