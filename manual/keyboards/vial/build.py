#!/usr/bin/env python3
"""keymap.toml（单一事实源）→ 三块键盘 .vil。

用法：
  python3.14 build.py init [--from outputs/w-corne.vil]   一次性引导：从现有 .vil 生成 keymap.toml
  python3.14 build.py [--kb silakka,w-corne]      校验（缺省）：报告差异，不写入
  python3.14 build.py --write                     写入各键盘 .vil（archive/ 时间戳备份 + 写后校验）
  python3.14 explore.py                           交互式浏览共享布局（h/l 翻层、j/k 行走、Tab 切段落）

未在 keymap.toml 中出现的配置段（如 key_override）不会被接管，保持各 .vil 原样。
"""
import argparse
import copy
import json
import os
import re
import shutil
import sys
import time
from pathlib import Path

if sys.version_info < (3, 11):
    _main = Path(sys.argv[0]).resolve()
    for _cand in ("python3.14", "python3.13", "python3.12", "python3.11"):
        _exe = shutil.which(_cand)
        if _exe:
            os.execv(_exe, [_exe, str(_main), *sys.argv[1:]])
    sys.exit("需要 Python 3.11+（tomllib）：可用 brew 的 python3.14")

import tomllib

ROOT = Path(__file__).resolve().parent
TOML_PATH = ROOT / "keymap.toml"

# ---- 键盘矩阵库（原 sync-vil.py 的库部分，CLI 已随文件移除） ----
SHAPES = {(10, 6): "silakka", (4, 12): "w-corne", (4, 11): "sharp34"}
THUMB_NAMES = {(3, 4): "拇指L1", (3, 5): "拇指L2", (3, 6): "拇指R1", (3, 7): "拇指R2"}


def build_roles():
    """34 个共享键的规范坐标（采用 w-corne 矩阵）。"""
    roles = []
    for r in range(3):
        for c in range(1, 6):
            roles.append((r, c))
        for c in range(7, 12):
            roles.append((r, c))
    roles += [(3, 4), (3, 5), (3, 6), (3, 7)]
    return roles


ROLES = build_roles()


def build_pos_map(kind):
    """返回 {规范坐标: 该键盘矩阵坐标}。"""
    if kind == "w-corne":
        m = {role: role for role in ROLES}
    elif kind == "silakka":
        m = {}
        for r in range(3):
            for c in range(1, 6):
                m[(r, c)] = (r + 1, c)
            for c in range(7, 12):
                m[(r, c)] = (r + 6, 12 - c)
        m.update({(3, 4): (4, 4), (3, 5): (4, 5), (3, 6): (9, 5), (3, 7): (9, 4)})
    elif kind == "sharp34":
        m = {}
        for r in range(3):
            if r in (0, 2):  # Q 行与 Z 行：可用 col 0-9，最右 col 10 为死键
                for c in range(1, 6):
                    m[(r, c)] = (r, c - 1)
                for c in range(7, 12):
                    m[(r, c)] = (r, c - 2)
                continue
            m[(r, 1)] = (r, 0)  # A 行：死键在 col 1，最右 ; 可用
            m[(r, 2)] = (r, 2)
            for c in (3, 4, 5):
                m[(r, c)] = (r, c)
            for c in range(7, 12):
                m[(r, c)] = (r, c - 1)
        m.update({(3, 4): (3, 3), (3, 5): (3, 5), (3, 6): (3, 7), (3, 7): (3, 8)})
    else:
        sys.exit(f"未知键盘类型: {kind}")
    shape = next(s for s, k in SHAPES.items() if k == kind)
    if sorted(m) != sorted(ROLES) or len(set(m.values())) != len(ROLES):
        sys.exit(f"内部错误：{kind} 位置表未完整覆盖 34 键或存在重复位置")
    for r, c in m.values():
        if not (0 <= r < shape[0] and 0 <= c < shape[1]):
            sys.exit(f"内部错误：{kind} 位置 ({r},{c}) 超出矩阵 {shape[0]}x{shape[1]}")
    return m


def detect_kind(data, path):
    l0 = data["layout"][0]
    shape = (len(l0), len(l0[0]))
    if shape in SHAPES:
        return SHAPES[shape]
    expect = " / ".join("%dx%d=%s" % (s + (k,)) for s, k in SHAPES.items())
    sys.exit(f"无法识别 {path} 的矩阵形状 {shape[0]}x{shape[1]}，预期 {expect}")


def pos_label(role):
    r, c = role
    if r < 3:
        return f"{'左' if c <= 5 else '右'}r{r}c{c}"
    return THUMB_NAMES[role]


def fmt(v):
    s = json.dumps(v, ensure_ascii=False)
    return s if len(s) <= 64 else s[:61] + "..."
# ---- 库部分结束 ----

ROW_COLS = tuple(range(1, 6)) + tuple(range(7, 12))
THUMB_COLS = (4, 5, 6, 7)
LAYER_NAMES = ["base", "symbols", "nav", "shift-sym+mods", "mouse", "media/F", "empty", "empty"]
COMBO_EMPTY = ["KC_NO"] * 5
TD_EMPTY = ["KC_NO", "KC_NO", "KC_NO", "KC_NO", 200]
KO_EMPTY = {"trigger": "KC_NO", "replacement": "KC_NO", "layers": 65535,
            "trigger_mods": 0, "negative_mod_mask": 0, "suppressed_mods": 0, "options": 7}
SECTIONS = ("combo", "tap_dance", "macro", "key_override")

NUM_RE = re.compile(r"-?0[xX][0-9a-fA-F]+|-?\d+")
WRAP_RE = re.compile(r"([A-Z0-9_]+)\((.*)\)")
LT_RE = re.compile(r"(LT|TD)(\d+)\((.*)\)")
MREF_RE = re.compile(r"M(\d+)")

ALIAS = {
    "KC_SCOLON": "KC_SEMICOLON", "KC_BSPACE": "KC_BACKSPACE",
    "KC_LBRACKET": "KC_LEFT_BRACKET", "KC_RBRACKET": "KC_RIGHT_BRACKET",
    "KC_BSLASH": "KC_BACKSLASH", "KC_PGUP": "KC_PAGE_UP", "KC_PGDOWN": "KC_PAGE_DOWN",
    "KC_MUTE": "KC_AUDIO_MUTE", "KC_VOLD": "KC_AUDIO_VOL_DOWN", "KC_VOLU": "KC_AUDIO_VOL_UP",
    "KC_BRID": "KC_BRIGHTNESS_DOWN", "KC_BRIU": "KC_BRIGHTNESS_UP",
    "KC_MS_U": "QK_MOUSE_CURSOR_UP", "KC_MS_D": "QK_MOUSE_CURSOR_DOWN",
    "KC_MS_L": "QK_MOUSE_CURSOR_LEFT", "KC_MS_R": "QK_MOUSE_CURSOR_RIGHT",
    "KC_WH_U": "QK_MOUSE_WHEEL_UP", "KC_WH_D": "QK_MOUSE_WHEEL_DOWN",
    "KC_WH_L": "QK_MOUSE_WHEEL_LEFT", "KC_WH_R": "QK_MOUSE_WHEEL_RIGHT",
    "KC_BTN1": "QK_MOUSE_BUTTON_1", "KC_BTN2": "QK_MOUSE_BUTTON_2", "KC_BTN3": "QK_MOUSE_BUTTON_3",
    "KC_TRNS": "KC_TRANSPARENT", "KC_CAPSLOCK": "KC_CAPS_LOCK",
    "KC_LGUI": "KC_LEFT_GUI", "KC_RGUI": "KC_RIGHT_GUI",
    "KC_LSHIFT": "KC_LEFT_SHIFT", "KC_RSHIFT": "KC_RIGHT_SHIFT",
    "KC_LCTRL": "KC_LEFT_CTRL", "KC_RCTRL": "KC_RIGHT_CTRL",
    "KC_LALT": "KC_LEFT_ALT", "KC_RALT": "KC_RIGHT_ALT",
    "KC_LCTL": "KC_LEFT_CTRL", "KC_RCTL": "KC_RIGHT_CTRL",
    "KC_LSFT": "KC_LEFT_SHIFT", "KC_RSFT": "KC_RIGHT_SHIFT",
}
MOD_BITS = {"KC_LEFT_CTRL": 1, "KC_LEFT_SHIFT": 2, "KC_LEFT_ALT": 4, "KC_LEFT_GUI": 8,
            "KC_RIGHT_CTRL": 16, "KC_RIGHT_SHIFT": 32, "KC_RIGHT_ALT": 64, "KC_RIGHT_GUI": 128}
MOD_NAME_ALIASES = {"LCTL": "KC_LEFT_CTRL", "LSFT": "KC_LEFT_SHIFT", "LALT": "KC_LEFT_ALT",
                    "LGUI": "KC_LEFT_GUI", "RCTL": "KC_RIGHT_CTRL", "RSFT": "KC_RIGHT_SHIFT",
                    "RALT": "KC_RIGHT_ALT", "RGUI": "KC_RIGHT_GUI", "LSHIFT": "KC_LEFT_SHIFT",
                    "RSHIFT": "KC_RIGHT_SHIFT", "LCTRL": "KC_LEFT_CTRL", "RCTRL": "KC_RIGHT_CTRL"}
MOD_TAP_ALIASES = {"LCTL_T": "LCTL", "LSFT_T": "LSFT", "LALT_T": "LALT", "LGUI_T": "LGUI",
                   "RCTL_T": "RCTL", "RSFT_T": "RSFT", "RALT_T": "RALT", "RGUI_T": "RGUI"}
MOD_COMPOSITES = {
    "SGUI": ("KC_LEFT_SHIFT", "KC_LEFT_GUI"), "LSG": ("KC_LEFT_SHIFT", "KC_LEFT_GUI"),
    "RSG": ("KC_RIGHT_SHIFT", "KC_RIGHT_GUI"),
    "LCG": ("KC_LEFT_CTRL", "KC_LEFT_GUI"), "RCG": ("KC_RIGHT_CTRL", "KC_RIGHT_GUI"),
    "MEH": ("KC_LEFT_CTRL", "KC_LEFT_SHIFT", "KC_LEFT_ALT"),
    "LCAG": ("KC_LEFT_CTRL", "KC_LEFT_ALT", "KC_LEFT_GUI"),
    "HYPR": ("KC_LEFT_CTRL", "KC_LEFT_SHIFT", "KC_LEFT_ALT", "KC_LEFT_GUI"),
}
_BASE_CODES = {f"KC_{chr(ord('A') + i)}": 4 + i for i in range(26)}
_BASE_CODES.update({f"KC_{d}": 30 + i for i, d in enumerate("1234567890")})
_BASE_CODES.update({
    "KC_ENTER": 40, "KC_ESCAPE": 41, "KC_BACKSPACE": 42, "KC_TAB": 43, "KC_SPACE": 44,
    "KC_MINUS": 45, "KC_EQUAL": 46, "KC_LEFT_BRACKET": 47, "KC_RIGHT_BRACKET": 48,
    "KC_BACKSLASH": 49, "KC_SEMICOLON": 51, "KC_QUOTE": 52, "KC_GRAVE": 53,
    "KC_COMMA": 54, "KC_DOT": 55, "KC_SLASH": 56,
})


def _split_args(s):
    out, depth, cur = [], 0, ""
    for ch in s:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        if ch == "," and depth == 0:
            out.append(cur.strip())
            cur = ""
        else:
            cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


def _try_modchain(s):
    m = WRAP_RE.fullmatch(s)
    if not m:
        return None
    name = MOD_NAME_ALIASES.get(m.group(1), m.group(1))
    args = m.group(2)
    if name in MOD_COMPOSITES:
        mods = set(MOD_COMPOSITES[name])
    elif name in MOD_BITS:
        mods = {name}
    else:
        return None
    if "," in args:
        return None
    sub = _try_modchain(args)
    if sub:
        return mods | sub[0], sub[1]
    return mods, ALIAS.get(args, args)


def canon_key(v):
    """键值 → 规范形式（int 或 str），用于比较：吸收 Vial/vitaly 记法差异。"""
    if isinstance(v, int):
        return v
    s = str(v).strip()
    if NUM_RE.fullmatch(s):
        return int(s, 0)
    m = LT_RE.fullmatch(s)
    if m:
        return "%s(%s,%s)" % (m.group(1), m.group(2), canon_key(m.group(3)))
    m = MREF_RE.fullmatch(s)
    if m:
        return "QK_MACRO_%s" % m.group(1)
    chain = _try_modchain(s)
    if chain:
        mods, base = chain
        if base in _BASE_CODES:
            bits = 0
            for name in mods:
                bits |= MOD_BITS[name]
            return _BASE_CODES[base] | (bits << 8)
        return "+".join(sorted(mods)) + "+" + base
    m = WRAP_RE.fullmatch(s)
    if m:
        name, args = m.group(1), m.group(2)
        if name in MOD_TAP_ALIASES:
            return "MT(%s,%s)" % (MOD_TAP_ALIASES[name], canon_key(args))
        parts = [str(canon_key(re.sub(r"\bMOD_", "", p))) for p in _split_args(args)]
        return "%s(%s)" % (name, ",".join(parts))
    return ALIAS.get(s, s)


def canon_action(act):
    verb = act[0] if act else ""
    if verb in ("tap", "down", "up"):
        return [verb, canon_key(act[1])] + list(act[2:])
    return list(act)


def extract_grid(layer, kind):
    m = build_pos_map(kind)
    rows = [[layer[m[(r, c)][0]][m[(r, c)][1]] for c in ROW_COLS] for r in range(3)]
    thumbs = [layer[m[(3, c)][0]][m[(3, c)][1]] for c in THUMB_COLS]
    return rows, thumbs


def load_source():
    if not TOML_PATH.is_file():
        sys.exit(f"缺少 {TOML_PATH.name}：先运行 build.py init 生成")
    raw = tomllib.loads(TOML_PATH.read_text(encoding="utf-8"))

    kbs = raw.get("keyboards")
    if not isinstance(kbs, dict) or not kbs:
        sys.exit("keymap.toml 缺少 [keyboards.*] 配置")
    for name, cfg in kbs.items():
        if name not in SHAPES.values():
            sys.exit(f"未知键盘 {name}，支持 {sorted(set(SHAPES.values()))}")
        vil = cfg.get("vil")
        if not isinstance(vil, str) or not vil:
            sys.exit(f"[keyboards.{name}] 缺少 vil")
        if not (ROOT / vil).is_file():
            sys.exit(f"[keyboards.{name}] vil 文件不存在: {vil}")
        cfg["product_name"] = str(cfg.get("product_name", "")).strip()

    layers = raw.get("layer")
    if not isinstance(layers, list) or not layers:
        sys.exit("keymap.toml 缺少 [[layer]]")
    for i, lay in enumerate(layers):
        if lay.get("index") != i:
            sys.exit(f"[[layer]] 第 {i} 个的 index 应为 {i}")
        rows, thumbs = lay.get("rows"), lay.get("thumbs")
        if not (isinstance(rows, list) and len(rows) == 3
                and all(isinstance(r, list) and len(r) == 10 and all(isinstance(v, str) for v in r) for r in rows)):
            sys.exit(f"layer {i}.rows 应为 3 行 × 10 个字符串（左 5 + 右 5）")
        if not (isinstance(thumbs, list) and len(thumbs) == 4 and all(isinstance(v, str) for v in thumbs)):
            sys.exit(f"layer {i}.thumbs 应为 4 个字符串（L1/L2/R1/R2）")

    src = {"keyboards": kbs, "layers": layers, "sections": []}
    for sec in SECTIONS:
        entries = raw.get(sec, [])
        if not isinstance(entries, list):
            sys.exit(f"[[{sec}]] 应为数组")
        if entries:
            src["sections"].append(sec)
        src[sec] = entries

    for i, cb in enumerate(src["combo"]):
        keys = cb.get("keys")
        if not (isinstance(keys, list) and 1 <= len(keys) <= 4 and all(isinstance(k, str) for k in keys)):
            sys.exit(f"combo[{i}].keys 应为 1-4 个字符串")
        if not isinstance(cb.get("action"), str):
            sys.exit(f"combo[{i}].action 应为字符串")

    seen = set()
    for td in src["tap_dance"]:
        idx = td.get("index")
        if not isinstance(idx, int) or idx < 0 or idx in seen:
            sys.exit("tap_dance.index 应为不重复的非负整数")
        seen.add(idx)
        for f in ("tap", "hold", "double_tap", "tap_hold"):
            if not isinstance(td.get(f), str):
                sys.exit(f"tap_dance#{idx}.{f} 应为字符串")
        if not isinstance(td.get("term"), int):
            sys.exit(f"tap_dance#{idx}.term 应为整数")

    seen = set()
    for mc in src["macro"]:
        idx = mc.get("index")
        if not isinstance(idx, int) or idx < 0 or idx in seen:
            sys.exit("macro.index 应为不重复的非负整数")
        seen.add(idx)
        actions = mc.get("actions")
        if not (isinstance(actions, list) and actions
                and all(isinstance(a, list) and a and isinstance(a[0], str) for a in actions)):
            sys.exit(f"macro#{idx}.actions 应为非空动作数组，如 [[\"tap\", \"KC_A\"]]")

    for i, ko in enumerate(src["key_override"]):
        for f in ("trigger", "replacement"):
            if not isinstance(ko.get(f), str):
                sys.exit(f"key_override[{i}].{f} 应为字符串")
        for f in ("layers", "trigger_mods", "negative_mod_mask", "suppressed_mods", "options"):
            if not isinstance(ko.get(f), int):
                sys.exit(f"key_override[{i}].{f} 应为整数")
    return src


def expand_section(sec, src, n_slots):
    entries = src[sec]
    if sec in ("tap_dance", "macro"):
        need = max((e["index"] for e in entries), default=-1) + 1
    else:
        need = len(entries)
    if need > n_slots:
        sys.exit(f"{sec} 需要 {need} 个槽位，目标 .vil 只有 {n_slots} 个")
    empty = {"combo": COMBO_EMPTY, "tap_dance": TD_EMPTY, "macro": [], "key_override": KO_EMPTY}[sec]
    out = [copy.deepcopy(empty) for _ in range(max(need, n_slots))]
    if sec == "combo":
        for i, e in enumerate(entries):
            out[i] = list(e["keys"]) + ["KC_NO"] * (4 - len(e["keys"])) + [e["action"]]
    elif sec == "tap_dance":
        for e in entries:
            out[e["index"]] = [e["tap"], e["hold"], e["double_tap"], e["tap_hold"], e["term"]]
    elif sec == "macro":
        for e in entries:
            out[e["index"]] = copy.deepcopy(e["actions"])
    else:
        for i, e in enumerate(entries):
            out[i] = {k: e[k] for k in KO_EMPTY}
    return out


def _canon_entry(sec, entry):
    if sec == "combo":
        return [canon_key(k) for k in entry]
    if sec == "tap_dance":
        return [canon_key(k) for k in entry[:4]] + list(entry[4:])
    if sec == "macro":
        return [canon_action(a) for a in entry]
    return entry


def compare_vil(data, kind, src):
    diffs = []
    layout = data["layout"]
    m = build_pos_map(kind)
    for lay in src["layers"]:
        li = lay["index"]
        if li >= len(layout):
            diffs.append(("L%d" % li, "整层", "TOML 定义", ".vil 仅 %d 层" % len(layout)))
            continue
        for r in range(3):
            for j, c in enumerate(ROW_COLS):
                ar, ac = m[(r, c)]
                if canon_key(layout[li][ar][ac]) != canon_key(lay["rows"][r][j]):
                    diffs.append(("L%d" % li, pos_label((r, c)), lay["rows"][r][j], layout[li][ar][ac]))
        for j, c in enumerate(THUMB_COLS):
            ar, ac = m[(3, c)]
            if canon_key(layout[li][ar][ac]) != canon_key(lay["thumbs"][j]):
                diffs.append(("L%d" % li, THUMB_NAMES[(3, c)], lay["thumbs"][j], layout[li][ar][ac]))
    for sec in src["sections"]:
        want_list = expand_section(sec, src, len(data.get(sec) or []))
        got_list = data.get(sec) or []
        for i, want in enumerate(want_list):
            got = got_list[i] if i < len(got_list) else None
            if got is None:
                got = {"combo": COMBO_EMPTY, "tap_dance": TD_EMPTY, "macro": [], "key_override": KO_EMPTY}[sec]
            if _canon_entry(sec, want) != _canon_entry(sec, got):
                diffs.append((sec, "#%d" % i, want, got))
    return diffs


def apply_vil(data, kind, src):
    changed = 0
    layout = data["layout"]
    m = build_pos_map(kind)
    for lay in src["layers"]:
        li = lay["index"]
        if li >= len(layout):
            sys.exit(f"layer {li} 超出目标 .vil 层数 {len(layout)}")
        for r in range(3):
            for j, c in enumerate(ROW_COLS):
                ar, ac = m[(r, c)]
                if layout[li][ar][ac] != lay["rows"][r][j]:
                    layout[li][ar][ac] = lay["rows"][r][j]
                    changed += 1
        for j, c in enumerate(THUMB_COLS):
            ar, ac = m[(3, c)]
            if layout[li][ar][ac] != lay["thumbs"][j]:
                layout[li][ar][ac] = lay["thumbs"][j]
                changed += 1
    sections = []
    for sec in src["sections"]:
        want = expand_section(sec, src, len(data.get(sec) or []))
        if (data.get(sec) or []) != want:
            data[sec] = want
            sections.append(sec)
    return changed, sections


def report(kind, diffs):
    if not diffs:
        print("%-8s 与 keymap.toml 一致" % kind)
        return
    print("%-8s 差异 %d 处（期望 <- keymap.toml，实际 <- .vil）：" % (kind, len(diffs)))
    for scope, label, want, got in diffs:
        print("    %-9s %-8s 期望=%-30s 实际=%s" % (scope, label, fmt(want), fmt(got)))


def jstr(v):
    return json.dumps(v, ensure_ascii=False)


def cmd_init(src_vil):
    if TOML_PATH.exists():
        sys.exit(f"{TOML_PATH.name} 已存在（防止误覆盖，请先删除或改名）")
    p = ROOT / src_vil
    if not p.is_file():
        sys.exit(f"文件不存在: {p}")
    data = json.loads(p.read_text(encoding="utf-8"))
    kind = detect_kind(data, p)
    lines = []
    a = lines.append
    a("# keymap.toml — 三键盘共享 34 键布局的单一事实源")
    a("# 规范坐标 = w-corne：rows 每行为左 5 键 + 右 5 键；thumbs 顺序 L1/L2/R1/R2（TAB/SPACE/BSPACE/ENTER 位）")
    a("# 修改后：python3.14 build.py --write 更新 .vil，再 python3.14 flash.py 加载到已连接的键盘")
    a("")
    for kind_name, pn in (("silakka", "silakka54"), ("w-corne", ""), ("sharp34", "")):
        a("[keyboards.%s]" % kind_name)
        vil = "%s.vil" % kind_name
        a("vil = %s" % jstr("outputs/" + vil))
        if pn:
            a("product_name = %s" % jstr(pn))
        else:
            a('product_name = ""  # TODO: 运行 vitaly devices 查看产品名后填写')
        a("")
    for li, layer in enumerate(data["layout"]):
        rows, thumbs = extract_grid(layer, kind)
        name = LAYER_NAMES[li] if li < len(LAYER_NAMES) else "L%d" % li
        a("[[layer]]")
        a("index = %d" % li)
        a("name = %s" % jstr(name))
        a("rows = [")
        for r in rows:
            a("    %s," % jstr(r))
        a("]")
        a("thumbs = %s" % jstr(thumbs))
        a("")
    combos = [c for c in (data.get("combo") or []) if c[:4] != ["KC_NO"] * 4]
    a("# 动态 combo：keys 为 1-4 个触发键（不足 4 个自动补 KC_NO）")
    for c in combos:
        keys = c[:4]
        while keys and keys[-1] == "KC_NO":
            keys.pop()
        a("[[combo]]")
        a("keys = %s" % jstr(keys))
        a("action = %s" % jstr(c[4]))
        a("")
    tds = [(i, td) for i, td in enumerate(data.get("tap_dance") or []) if td[:4] != ["KC_NO"] * 4]
    a("# tap dance 字段对应 .vil 顺序：tap / hold / double_tap / tap_hold / term(ms)")
    for i, td in tds:
        a("[[tap_dance]]")
        a("index = %d" % i)
        for f, v in zip(("tap", "hold", "double_tap", "tap_hold"), td[:4]):
            a("%s = %s" % (f, jstr(v)))
        a("term = %d" % td[4])
        a("")
    macros = [(i, mc) for i, mc in enumerate(data.get("macro") or []) if mc]
    a("# 宏在键位中引用为 M<index>；动作 verbs：tap / down / up / delay / text")
    for i, mc in macros:
        a("[[macro]]")
        a("index = %d" % i)
        a("actions = %s" % jstr(mc))
        a("")
    kos = [ko for ko in (data.get("key_override") or []) if ko["trigger"] != "KC_NO"]
    if kos:
        a("# key override")
        for ko in kos:
            a("[[key_override]]")
            for k in KO_EMPTY:
                a("%s = %s" % (k, jstr(ko[k])))
            a("")
    else:
        a("# key_override 当前为空，未纳入管理（写入 [[key_override]] 段即接管该配置）")
    TOML_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("已生成 %s（底板 %s：%d 层 / combo %d / tap_dance %d / macro %d）"
          % (TOML_PATH.name, p.name, len(data["layout"]), len(combos), len(tds), len(macros)))


def main():
    ap = argparse.ArgumentParser(description="keymap.toml → 三键盘 .vil（详见文件头用法说明）")
    ap.add_argument("command", nargs="?", default="check", choices=["init", "check"],
                    help="init=从 .vil 引导生成 keymap.toml；check=校验（缺省）")
    ap.add_argument("--from", dest="src_vil", default="outputs/w-corne.vil", metavar="VIL",
                    help="init 的底板 .vil（缺省 outputs/w-corne.vil）")
    ap.add_argument("--write", action="store_true", help="check 时实际写入（archive/ 时间戳备份 + 写后校验）")
    ap.add_argument("--kb", metavar="LIST", help="只处理指定键盘，逗号分隔：silakka,w-corne,sharp34")
    args = ap.parse_args()

    if args.command == "init":
        cmd_init(args.src_vil)
        return

    src = load_source()
    kinds = list(src["keyboards"])
    if args.kb:
        wanted = [k.strip() for k in args.kb.split(",") if k.strip()]
        unknown = [k for k in wanted if k not in kinds]
        if unknown:
            sys.exit("未知键盘: %s（可用 %s）" % (",".join(unknown), ",".join(kinds)))
        kinds = wanted

    total = 0
    for kind in kinds:
        vil = ROOT / src["keyboards"][kind]["vil"]
        data = json.loads(vil.read_text(encoding="utf-8"))
        actual = detect_kind(data, vil)
        if actual != kind:
            sys.exit(f"{vil.name} 矩阵识别为 {actual}，与 [keyboards.{kind}] 不符")
        diffs = compare_vil(data, kind, src)
        report(kind, diffs)
        total += len(diffs)
        if args.write and diffs:
            bak = ROOT / "archive" / ("%s.%s.bak.vil" % (vil.stem, time.strftime("%Y%m%d-%H%M%S")))
            bak.parent.mkdir(exist_ok=True)
            shutil.copy2(vil, bak)
            changed, sections = apply_vil(data, kind, src)
            vil.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
            data2 = json.loads(vil.read_text(encoding="utf-8"))
            if compare_vil(data2, kind, src):
                sys.exit(f"校验失败：{vil.name} 写入后仍有差异，备份 archive/{bak.name}")
            print("        已写入：键位 %d 处%s；备份 archive/%s"
                  % (changed, (" + 配置段 " + "/".join(sections)) if sections else "", bak.name))
    if total and not args.write:
        print("\ndry-run：确认后加 --write 写入（自动备份到 archive/）")
    elif args.write:
        print("\n完成：keymap.toml → .vil 全部对齐（写后校验通过）")
        print("提醒：python3.14 flash.py 可将 .vil 无头加载到已连接的键盘")


if __name__ == "__main__":
    main()
