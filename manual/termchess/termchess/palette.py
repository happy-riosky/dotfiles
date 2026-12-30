import colorsys
import os
import re
from pathlib import Path

from textual.theme import Theme

FRAPPE = {
    "00": "#303446", "01": "#292c3c", "02": "#414559", "05": "#c6d0f5",
    "08": "#e78284", "0a": "#e5c890", "0d": "#8caaee",
}

BOARD_PALETTES = (
    ("Walnut", "#b19b80", "#716057", "#e1a86f", "#783d18", "#99632f"),
    ("Sage", "#929f87", "#586c60", "#d9aa62", "#275a40", "#817137"),
    ("Slate", "#929bb6", "#545e7c", "#c4a5e6", "#593673", "#885f9f"),
)


def rgb(color):
    return tuple(int(color[i:i + 2], 16) / 255 for i in (1, 3, 5))


def load_theme():
    data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    palette = FRAPPE
    try:
        root = data / "tinted-theming/tinty"
        scheme = (root / "current_scheme").read_text().strip()
        match = re.fullmatch(r"(base16|base24|tinted8)-([a-zA-Z0-9_-]+)", scheme)
        if match:
            system, slug = match.groups()
            source = (root / "repos/schemes" / system / f"{slug}.yaml").read_text()
            colors = {slot.lower(): value for slot, value in re.findall(
                r'''(?im)^\s*base([a-f0-9]{2}):\s*["']?#?([a-f0-9]{6})(?=["'\s]|$)''', source
            )}
            if colors.keys() >= FRAPPE.keys():
                palette = {slot: f"#{value}" for slot, value in colors.items()}
    except (OSError, UnicodeError):
        pass
    try:
        accent = (config / "tinted-theming/tinty/accent-slot").read_text().strip().lower()
    except (OSError, UnicodeError):
        accent = "0a"
    if not re.fullmatch(r"0[89a-f]", accent):
        accent = "0a"
    return Theme(
        name="termchess", primary=palette.get(accent, palette["0a"]),
        secondary=palette["0d"], error=palette["08"],
        background=palette["00"], surface=palette["01"], panel=palette["02"],
        foreground=palette["05"], dark=colorsys.rgb_to_hls(*rgb(palette["00"]))[1] < 0.5,
    )
