"""Load, validate and save the JSON configuration."""

from __future__ import annotations

import getpass
import json
import os
from pathlib import Path
from typing import Callable, Optional

ROOT = Path(__file__).resolve().parent.parent
CONFIG_PATH = ROOT / "config.json"
EXAMPLE_PATH = ROOT / "config.example.json"

COLOR_MODES = ("solid", "gradient")
LAYOUTS = ("compact", "boxed", "stacked")
ASCII_STYLES = ("standard", "wide")
MAX_USERNAME = 24


def _system_user() -> str:
    try:
        return getpass.getuser().upper() or "USER"
    except Exception:
        return "USER"


def default_config() -> dict:
    return {
        "username": _system_user(),
        "color_mode": "gradient",
        "solid_color": "cyan",
        "gradient_colors": ["purple", "pink"],
        "greeting": "auto",
        "show_ascii": True,
        "show_system_info": True,
        "layout": "compact",
        "ascii_style": "standard",
    }


def config_exists(path=None) -> bool:
    return Path(path or CONFIG_PATH).is_file()


def validate(raw, color_check: Optional[Callable[[str], bool]] = None) -> tuple[dict, list[str]]:
    """Return (clean_config, warnings). Invalid values fall back to defaults."""
    cfg = default_config()
    warnings: list[str] = []
    if not isinstance(raw, dict):
        return cfg, ["Config root must be a JSON object; using defaults."]

    ok_color = color_check or (lambda v: isinstance(v, str) and bool(v.strip()))

    for key in raw:
        if key not in cfg:
            warnings.append(f"Unknown setting '{key}' ignored.")

    def choice(key, allowed):
        if key in raw:
            val = raw[key]
            if isinstance(val, str) and val.strip().lower() in allowed:
                cfg[key] = val.strip().lower()
            else:
                warnings.append(f"Invalid '{key}': {val!r} (use {', '.join(allowed)}); using '{cfg[key]}'.")

    def boolean(key):
        if key in raw:
            if isinstance(raw[key], bool):
                cfg[key] = raw[key]
            else:
                warnings.append(f"Invalid '{key}': {raw[key]!r} (use true or false); using {str(cfg[key]).lower()}.")

    if "username" in raw:
        name = raw["username"]
        if isinstance(name, str) and name.strip():
            name = name.strip()
            if len(name) > MAX_USERNAME:
                warnings.append(f"'username' longer than {MAX_USERNAME} characters; truncated.")
                name = name[:MAX_USERNAME]
            cfg["username"] = name
        else:
            warnings.append(f"Invalid 'username': {name!r}; using '{cfg['username']}'.")

    choice("color_mode", COLOR_MODES)
    choice("layout", LAYOUTS)
    choice("ascii_style", ASCII_STYLES)
    boolean("show_ascii")
    boolean("show_system_info")

    if "solid_color" in raw:
        val = raw["solid_color"]
        if isinstance(val, str) and ok_color(val):
            cfg["solid_color"] = val.strip().lower()
        else:
            warnings.append(f"Invalid 'solid_color': {val!r}; using '{cfg['solid_color']}'.")

    if "gradient_colors" in raw:
        val = raw["gradient_colors"]
        good = []
        if isinstance(val, list):
            for item in val:
                if isinstance(item, str) and ok_color(item):
                    good.append(item.strip().lower())
                else:
                    warnings.append(f"Invalid gradient color {item!r} ignored.")
        if len(good) >= 2:
            cfg["gradient_colors"] = good
        else:
            warnings.append("'gradient_colors' needs at least 2 valid colors; using defaults.")

    if "greeting" in raw:
        val = raw["greeting"]
        if isinstance(val, str) and val.strip():
            cfg["greeting"] = val.strip()
        else:
            warnings.append(f"Invalid 'greeting': {val!r}; using 'auto'.")

    return cfg, warnings


def load_config(path=None, color_check=None) -> tuple[dict, list[str]]:
    """Load config from disk. Missing/broken files yield defaults (+ warnings if broken)."""
    path = Path(path or CONFIG_PATH)
    if not path.is_file():
        return default_config(), []
    try:
        with path.open("r", encoding="utf-8") as fh:
            raw = json.load(fh)
    except json.JSONDecodeError as exc:
        return default_config(), [f"{path.name} is not valid JSON ({exc.msg}, line {exc.lineno}); using defaults."]
    except (OSError, UnicodeDecodeError) as exc:
        return default_config(), [f"Cannot read {path.name}: {exc}; using defaults."]
    return validate(raw, color_check)


def save_config(cfg: dict, path=None) -> Path:
    """Atomically write config JSON. Raises OSError on failure."""
    path = Path(path or CONFIG_PATH)
    data = {k: cfg[k] for k in default_config() if k in cfg}
    tmp = path.with_name(path.name + ".tmp")
    with tmp.open("w", encoding="utf-8") as fh:
        json.dump(data, fh, indent=4, ensure_ascii=False)
        fh.write("\n")
    os.replace(tmp, path)
    return path
