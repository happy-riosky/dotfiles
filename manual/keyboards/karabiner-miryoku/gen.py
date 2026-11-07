#!/usr/bin/env python3
"""Generate the Miryoku Karabiner complex-modifications asset from keymap.toml.

Source of truth: manual/keyboards/vial/keymap.toml (shared 34-key Vial layout).
Built-in keyboard only (device_if is_built_in_keyboard):
  hold left_command  -> L1 numbers/symbols   tap -> Tab
  hold space         -> L2 navigation        tap -> Space
  hold right_command -> L3 shifted symbols   tap -> Backspace
  hold right_option  -> L4 mouse             tap -> Enter

Translation rules:
  - layers 1-4 generated; layer 5 (media/F) intentionally skipped
    (the built-in keyboard has real media/F keys)
  - OSM(mod) -> to.sticky_modifier toggle (one-shot, == QMK OSM);
    combos downgrade OSM to momentary modifiers
  - KC_MS_* / KC_WH_* -> to.mouse_key; KC_BTN* -> pointing_button
  - BUILTIN_OVERRIDES: intentional built-in-only divergences from keymap.toml
  - APP_OVERRIDES: frontmost-app chain overrides for synthesized events
    (kitty+tmux ctrl+tab family)

Rollback: `rules.sh disable`, or
`git restore platforms/darwin/home/.config/karabiner/karabiner.json`.
"""
import json
import os
import re
import sys
from pathlib import Path

if sys.version_info < (3, 11):
    # PATH python3 is 3.9; tomllib needs 3.11+ (same auto-restart as vial build.py)
    try:
        os.execvp("python3.14", ["python3.14", __file__, *sys.argv[1:]])
    except FileNotFoundError:
        sys.exit("python3.14 (or any Python 3.11+) is required for tomllib")

import tomllib

REPO = Path(__file__).resolve().parents[3]
TOML = REPO / "manual" / "keyboards" / "vial" / "keymap.toml"
OUT = (
    REPO
    / "platforms/darwin/home/.config/karabiner/assets/complex_modifications/miryoku.json"
)

KEYS = {
    "KC_Q": "q", "KC_W": "w", "KC_E": "e", "KC_R": "r", "KC_T": "t",
    "KC_Y": "y", "KC_U": "u", "KC_I": "i", "KC_O": "o", "KC_P": "p",
    "KC_A": "a", "KC_S": "s", "KC_D": "d", "KC_F": "f", "KC_G": "g",
    "KC_H": "h", "KC_J": "j", "KC_K": "k", "KC_L": "l", "KC_SCOLON": "semicolon",
    "KC_Z": "z", "KC_X": "x", "KC_C": "c", "KC_V": "v", "KC_B": "b",
    "KC_N": "n", "KC_M": "m", "KC_COMMA": "comma", "KC_DOT": "period", "KC_SLASH": "slash",
    "KC_1": "1", "KC_2": "2", "KC_3": "3", "KC_4": "4", "KC_5": "5",
    "KC_6": "6", "KC_7": "7", "KC_8": "8", "KC_9": "9", "KC_0": "0",
    "KC_GRAVE": "grave_accent_and_tilde", "KC_MINUS": "hyphen", "KC_EQUAL": "equal_sign",
    "KC_LBRACKET": "open_bracket", "KC_RBRACKET": "close_bracket",
    "KC_BSLASH": "backslash", "KC_QUOTE": "quote",
    "KC_TAB": "tab", "KC_SPACE": "spacebar", "KC_BSPACE": "delete_or_backspace",
    "KC_ENTER": "return_or_enter", "KC_DELETE": "delete_forward",
    "KC_ESCAPE": "escape", "KC_CAPSLOCK": "caps_lock",
    "KC_LALT": "left_option", "KC_LGUI": "left_command",
    "KC_PGUP": "page_up", "KC_PGDOWN": "page_down",
    "KC_HOME": "home", "KC_END": "end",
    "KC_UP": "up_arrow", "KC_DOWN": "down_arrow", "KC_LEFT": "left_arrow",
    "KC_RIGHT": "right_arrow",
}
MODS = {
    "LCTL": ["left_control"], "LALT": ["left_option"],
    "LGUI": ["left_command"], "LSFT": ["left_shift"],
    "RCTL": ["right_control"], "RALT": ["right_option"],
    "RGUI": ["right_command"], "RSFT": ["right_shift"],
    "SGUI": ["left_shift", "left_command"],
    "MEH": ["left_control", "left_option", "left_shift"],
    "RCG": ["right_control", "right_command"],
    "LCG": ["left_control", "left_command"],
}
OSM = {
    "MOD_LCTL": "left_control", "MOD_LALT": "left_option",
    "MOD_LGUI": "left_command", "MOD_LSFT": "left_shift",
    "MOD_RCTL": "right_control", "MOD_RALT": "right_option",
    "MOD_RGUI": "right_command", "MOD_RSFT": "right_shift",
}

MOUSE_MOVE = 1536
MOUSE_WHEEL = 32
MOUSE_KEYS = {
    "KC_MS_U": {"mouse_key": {"y": -MOUSE_MOVE}},
    "KC_MS_D": {"mouse_key": {"y": MOUSE_MOVE}},
    "KC_MS_L": {"mouse_key": {"x": -MOUSE_MOVE}},
    "KC_MS_R": {"mouse_key": {"x": MOUSE_MOVE}},
    "KC_WH_U": {"mouse_key": {"vertical_wheel": -MOUSE_WHEEL}},
    "KC_WH_D": {"mouse_key": {"vertical_wheel": MOUSE_WHEEL}},
    "KC_WH_L": {"mouse_key": {"horizontal_wheel": MOUSE_WHEEL}},
    "KC_WH_R": {"mouse_key": {"horizontal_wheel": -MOUSE_WHEEL}},
    "KC_BTN1": {"pointing_button": "button1"},
    "KC_BTN2": {"pointing_button": "button2"},
    "KC_BTN3": {"pointing_button": "button3"},
}

TRIGGERS = [
    (1, "miryoku_l1", "left_command", "tab"),
    (2, "miryoku_l2", "spacebar", "spacebar"),
    (3, "miryoku_l3", "right_command", "delete_or_backspace"),
    (4, "miryoku_l4", "right_option", "return_or_enter"),
]
THUMB_FROM = [t[2] for t in TRIGGERS]
DEVICE = {"type": "device_if", "identifiers": [{"is_built_in_keyboard": True}]}
KITTY = {
    "type": "frontmost_application_if",
    "bundle_identifiers": [r"^net\.kovidgoyal\.kitty$"],
}

# kitty+tmux chain: synthesized ctrl+tab events bypass complex modifications
# (they never re-enter the rules), so emit the tmux window bindings directly
# (.tmux.conf: bind -n C-M-n/C-M-p next/previous-window) when kitty is frontmost
APP_OVERRIDES = {
    (2, "e"): [{"key_code": "p", "modifiers": ["left_control", "left_option"]}],
    (2, "r"): [{"key_code": "n", "modifiers": ["left_control", "left_option"]}],
}

# built-in-only divergences from keymap.toml (Vial keyboards keep TOML values)
# （2026-10-24 曾有 L2 W/T=ctrl+arrows 的内置专属覆盖，同日统一进 keymap.toml）
BUILTIN_OVERRIDES = {}

SKIP_LAYERS = {5}  # media/F: real keys exist on the built-in keyboard


def unwrap(token):
    """Return (mods, key_token) for (possibly nested) modifier wrappers."""
    m = re.fullmatch(r"(LCTL|LALT|LGUI|LSFT|RCTL|RALT|RGUI|RSFT|SGUI|MEH|RCG|LCG)\((.*)\)", token)
    if not m:
        return [], token
    mods, inner = unwrap(m.group(2))
    return MODS[m.group(1)] + mods, inner


def tap_key(token):
    """Return the tap keycode of KC_X / mod-tap (LCTL_T(KC_F)) / layer-tap (LT1(KC_TAB))."""
    m = re.fullmatch(r"(?:[A-Z]+_T|LT\d+)\((.*)\)", token)
    return m.group(1) if m else token


def parse(token, sticky_osm=True):
    """Return a list of `to` events, [] for block (KC_NO), or None for passthrough (KC_TRNS).

    sticky_osm=False downgrades OSM to a momentary modifier (used for combos:
    the sticky latch is too costly on accidental chord rolls).
    """
    if token == "KC_TRNS":
        return None
    if token == "KC_NO":
        return []
    if token in MOUSE_KEYS:
        return [MOUSE_KEYS[token]]
    m = re.fullmatch(r"OSM\((MOD_\w+)\)", token)
    if m:
        if sticky_osm:
            return [{"sticky_modifier": {OSM[m.group(1)]: "toggle"}, "repeat": False}]
        return [{"key_code": OSM[m.group(1)]}]
    mods, inner = unwrap(token)
    if inner in MOUSE_KEYS:
        return [MOUSE_KEYS[inner]]
    key = KEYS.get(inner)
    if key is None:
        raise ValueError("unhandled token: " + token)
    if mods:
        return [{"key_code": key, "modifiers": mods}]
    return [{"key_code": key}]


def manip(frm, to, var=None, simultaneous=None, extra=None):
    # `modifiers.optional: any` on every from: layer keys must keep matching
    # while a layer modifier (sticky latch or held `to` modifier) is active —
    # otherwise the key falls through as mod+letter instead of its layer
    # mapping (e.g. space+s held + j must be opt+down_arrow, not opt+j).
    if simultaneous:
        src = {
            "simultaneous": [{"key_code": k} for k in simultaneous],
            "modifiers": {"optional": ["any"]},
        }
    else:
        src = {"key_code": frm, "modifiers": {"optional": ["any"]}}
    m = {"type": "basic", "from": src}
    if to:
        m["to"] = to
    conditions = []
    if var:
        conditions.append({"type": "variable_if", "name": var, "value": 1})
    conditions.append(DEVICE)
    if extra:
        conditions.extend(extra)
    m["conditions"] = conditions
    return m


def main():
    data = tomllib.loads(TOML.read_text())
    layers = {layer["index"]: layer for layer in data["layer"]}
    base_rows = layers[0]["rows"]

    letters = {}
    for r in range(3):
        for c in range(10):
            letters[(r, c)] = KEYS[tap_key(base_rows[r][c])]

    rules = []
    layer_names = {
        1: "numbers/symbols",
        2: "navigation",
        3: "shifted symbols",
        4: "mouse layer",
    }
    for layer in (1, 2, 3, 4):
        if layer in SKIP_LAYERS:
            continue
        var = "miryoku_l%d" % layer
        mans = []
        for idx, frm in enumerate(THUMB_FROM):
            to = parse(layers[layer]["thumbs"][idx])
            if to is None:
                continue
            mans.append(manip(frm, to, var=var))
        for (r, c), key in sorted(letters.items()):
            token = layers[layer]["rows"][r][c]
            m = re.fullmatch(r"OSM\((MOD_\w+)\)", token)
            if m:
                # official sticky-key dual mode (== QMK OSM tap/hold):
                # hold -> plain modifier, tap -> one-shot sticky.
                # Non-lazy `to`: the modifier is really held at OS level, so
                # layer-mapped keys fired via `optional: any` froms inherit
                # it (space+s held + j -> opt+down_arrow).
                mod = OSM[m.group(1)]
                mans.append(
                    {
                        "type": "basic",
                        "from": {
                            "key_code": key,
                            "modifiers": {"optional": ["any"]},
                        },
                        "to": [{"key_code": mod}],
                        "to_if_alone": [
                            {"sticky_modifier": {mod: "toggle"}, "repeat": False}
                        ],
                        "conditions": [
                            {"type": "variable_if", "name": var, "value": 1},
                            DEVICE,
                        ],
                    }
                )
                continue
            to = parse(token)
            if to is None:
                continue
            if (layer, key) in BUILTIN_OVERRIDES:
                to = BUILTIN_OVERRIDES[(layer, key)]
            if (layer, key) in APP_OVERRIDES:
                mans.append(
                    manip(key, APP_OVERRIDES[(layer, key)], var=var, extra=[KITTY])
                )
            mans.append(manip(key, to, var=var))
        rules.append(
            {
                "description": "Miryoku L%d: %s — hold %s"
                % (
                    layer,
                    layer_names[layer],
                    {
                        "miryoku_l1": "left_command",
                        "miryoku_l2": "space",
                        "miryoku_l3": "right_command",
                        "miryoku_l4": "right_option",
                    }[var],
                ),
                "manipulators": mans,
            }
        )

    mans = []
    for _layer, var, frm, tap in TRIGGERS:
        mans.append(
            {
                "type": "basic",
                "from": {"key_code": frm},
                "to": [{"set_variable": {"name": var, "value": 1}}],
                "to_if_alone": [{"key_code": tap}],
                "to_after_key_up": [{"set_variable": {"name": var, "value": 0}}],
                "conditions": [DEVICE],
            }
        )
    rules.append(
        {
            "description": "Miryoku: thumb layer-tap triggers "
            "(⌘L→L1 tap⇥, ␣→L2, ⌘R→L3 tap⌫, ⌥R→L4 tap⏎; modifiers not emitted)",
            "manipulators": mans,
        }
    )

    mans = []
    for combo in data.get("combo", []):
        keys = [k for k in combo["keys"] if k != "KC_NO"]
        if len(keys) != 2:
            continue
        if re.fullmatch(r"MO\(\d+\)", combo["action"]):
            continue  # media/F layer combo — layer not ported
        mans.append(
            manip(
                None,
                parse(combo["action"], sticky_osm=False),
                simultaneous=[KEYS[tap_key(k)] for k in keys],
            )
        )
    rules.append(
        {
            "description": "Miryoku: combos (S+D→Esc, F+J→CapsLock, D+F/J+K→⇧ held)",
            "manipulators": mans,
        }
    )

    asset = {
        "title": "Miryoku (built-in keyboard port)",
        "rules": rules,
    }
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(asset, indent=2, ensure_ascii=False) + "\n")

    for rule in rules:
        print("%-72s %3d manipulators" % (rule["description"], len(rule["manipulators"])))
    if SKIP_LAYERS:
        print("skipped layers: %s (media/F not ported)" % ", ".join(map(str, sorted(SKIP_LAYERS))))
    if BUILTIN_OVERRIDES:
        for (layer, key) in sorted(BUILTIN_OVERRIDES):
            print("built-in override: L%d %s" % (layer, key))
    if APP_OVERRIDES:
        for (layer, key) in sorted(APP_OVERRIDES):
            print("app chain override: L%d %s (kitty)" % (layer, key))
    print("wrote %s" % OUT)


if __name__ == "__main__":
    sys.exit(main())
