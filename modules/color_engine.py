"""Solid and gradient ANSI colouring with true-colour / 256 / 16 / none fallbacks."""

from __future__ import annotations

import os
import re
import sys

RESET = "\x1b[0m"
ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")

# Tuned for dark terminal backgrounds (readable, not pure primaries).
NAMED = {
    "red": (255, 85, 85),
    "green": (80, 250, 123),
    "blue": (90, 150, 255),
    "cyan": (80, 220, 240),
    "magenta": (230, 90, 230),
    "yellow": (250, 220, 80),
    "white": (240, 240, 240),
    "purple": (160, 100, 255),
    "pink": (255, 110, 180),
    "orange": (255, 150, 50),
}
SOLID_COLORS = ("red", "green", "blue", "cyan", "magenta", "yellow", "white")
GRADIENT_PRESETS = {
    "Purple to Pink": ["purple", "pink"],
    "Blue to Cyan": ["blue", "cyan"],
    "Red to Orange": ["red", "orange"],
    "Green to Cyan": ["green", "cyan"],
}

# xterm-style 16 colours. Black/dark-blue/bright-black are excluded when
# quantising so output stays readable on dark backgrounds.
_ANSI16 = [
    (0, 0, 0), (205, 0, 0), (0, 205, 0), (205, 205, 0),
    (0, 0, 238), (205, 0, 205), (0, 205, 205), (229, 229, 229),
    (127, 127, 127), (255, 0, 0), (0, 255, 0), (255, 255, 0),
    (92, 92, 255), (255, 0, 255), (0, 255, 255), (255, 255, 255),
]
_ANSI16_USABLE = [i for i in range(16) if i not in (0, 4, 8)]


# ------------------------------------------------------------------ parsing
def parse_color(value):
    """Name or hex ('#rrggbb', '#rgb', 'rrggbb') -> (r, g, b) or None."""
    if not isinstance(value, str):
        return None
    v = value.strip().lower()
    if v in NAMED:
        return NAMED[v]
    h = v.lstrip("#")
    if len(h) == 3 and re.fullmatch(r"[0-9a-f]{3}", h):
        h = "".join(c * 2 for c in h)
    if re.fullmatch(r"[0-9a-f]{6}", h):
        return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
    return None


def is_valid_color(value) -> bool:
    return parse_color(value) is not None


def _luminance(rgb) -> float:
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(c) for c in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def ensure_contrast(rgb, min_luminance: float = 0.2):
    """Lighten colours that would be hard to read on a dark background."""
    rgb = tuple(rgb)
    for _ in range(20):
        if _luminance(rgb) >= min_luminance:
            break
        rgb = tuple(round(c + (255 - c) * 0.15) for c in rgb)
    return rgb


# ---------------------------------------------------------------- detection
def enable_windows_ansi() -> bool:
    """Turn on VT sequence processing in the Windows console. True if available."""
    if os.name != "nt":
        return True
    try:
        import ctypes
        kernel = ctypes.windll.kernel32
        handle = kernel.GetStdHandle(-11)
        mode = ctypes.c_uint32()
        if not kernel.GetConsoleMode(handle, ctypes.byref(mode)):
            return False
        return bool(kernel.SetConsoleMode(handle, mode.value | 0x0004))
    except Exception:
        return False


def detect_support(stream=None, env=None, windows_vt=None) -> str:
    """Return 'truecolor', '256', '16' or 'none'."""
    env = os.environ if env is None else env
    stream = stream or sys.stdout
    if "NO_COLOR" in env and env["NO_COLOR"] != "":
        return "none"
    forced = bool(env.get("FORCE_COLOR"))
    try:
        is_tty = stream.isatty()
    except Exception:
        is_tty = False
    if not is_tty and not forced:
        return "none"
    term = env.get("TERM", "").lower()
    if term == "dumb":
        return "none"
    colorterm = env.get("COLORTERM", "").lower()
    if colorterm in ("truecolor", "24bit"):
        return "truecolor"
    if env.get("WT_SESSION") or env.get("TERM_PROGRAM") in ("iTerm.app", "vscode", "WezTerm", "ghostty"):
        return "truecolor"
    if os.name == "nt":
        ok = enable_windows_ansi() if windows_vt is None else windows_vt
        return "truecolor" if ok else "none"
    if "256color" in term:
        return "256"
    if "direct" in term:
        return "truecolor"
    if term:
        return "16"
    return "16" if forced else "none"


# -------------------------------------------------------------- quantising
def rgb_to_256(rgb) -> int:
    r, g, b = rgb
    if r == g == b:
        if r < 8:
            return 16
        if r > 248:
            return 231
        return round((r - 8) / 247 * 24) + 232
    return 16 + 36 * round(r / 255 * 5) + 6 * round(g / 255 * 5) + round(b / 255 * 5)


def rgb_to_16(rgb) -> int:
    """Nearest usable ANSI 16 colour as an SGR foreground code (30-37 / 90-97)."""
    best = min(_ANSI16_USABLE, key=lambda i: sum((a - b) ** 2 for a, b in zip(rgb, _ANSI16[i])))
    return 30 + best if best < 8 else 90 + (best - 8)


def sgr(rgb, support: str) -> str:
    """SGR parameter string for a foreground colour ('' when colour is off)."""
    if support == "truecolor":
        return "38;2;%d;%d;%d" % tuple(rgb)
    if support == "256":
        return "38;5;%d" % rgb_to_256(rgb)
    if support == "16":
        return str(rgb_to_16(rgb))
    return ""


# ------------------------------------------------------------------ scheme
class ColorScheme:
    """One stop = solid colour, two or more = gradient."""

    def __init__(self, stops):
        self.stops = [ensure_contrast(s) for s in stops]

    @property
    def accent(self):
        return self.stops[0]

    @property
    def is_gradient(self) -> bool:
        return len(self.stops) > 1

    def at(self, t: float):
        if len(self.stops) == 1:
            return self.stops[0]
        t = min(max(t, 0.0), 1.0) * (len(self.stops) - 1)
        i = min(int(t), len(self.stops) - 2)
        f = t - i
        a, b = self.stops[i], self.stops[i + 1]
        return tuple(round(a[k] + (b[k] - a[k]) * f) for k in range(3))


def build_scheme(mode: str, solid: str = "cyan", gradient=None) -> ColorScheme:
    if mode == "gradient":
        stops = [c for c in (parse_color(g) for g in (gradient or [])) if c]
        if len(stops) >= 2:
            return ColorScheme(stops)
    return ColorScheme([parse_color(solid) or NAMED["cyan"]])


# ---------------------------------------------------------------- painting
def strip_ansi(text: str) -> str:
    return ANSI_RE.sub("", text)


def visible_len(text: str) -> int:
    return len(strip_ansi(text))


def paint(text: str, rgb, support: str, bold: bool = False) -> str:
    code = sgr(rgb, support)
    if not code:
        return text
    return f"\x1b[{'1;' if bold else ''}{code}m{text}{RESET}"


def dim(text: str, support: str) -> str:
    return text if support == "none" else f"\x1b[2m{text}{RESET}"


def colorize_lines(lines, scheme: ColorScheme, support: str) -> list[str]:
    """Colour a block of text. Gradients run left-to-right across the block width."""
    lines = list(lines)
    if support == "none" or not lines:
        return lines
    width = max((len(line) for line in lines), default=1)
    out = []
    for line in lines:
        buf, current = [], None
        for x, ch in enumerate(line):
            if ch == " ":
                buf.append(ch)
                continue
            code = sgr(scheme.at(x / (width - 1) if width > 1 else 0.0), support)
            if code != current:
                buf.append(f"\x1b[{code}m")
                current = code
            buf.append(ch)
        if current is not None:
            buf.append(RESET)
        out.append("".join(buf))
    return out
