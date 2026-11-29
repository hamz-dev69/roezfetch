#!/usr/bin/env python3
"""ROEZFETCH - personalized terminal identity & system dashboard."""

from __future__ import annotations

import argparse
import shutil
import sys
from itertools import zip_longest

if sys.version_info < (3, 8):  # pragma: no cover
    sys.exit("ROEZFETCH requires Python 3.8 or newer.")

from modules import __version__, ascii_renderer, color_engine, config_manager, greeting, system_info

GAP = 4          # columns between ASCII block and info block
MIN_VALUE = 18   # narrowest useful width for an info value before stacking
LAYOUT_HELP = {
    "compact": "ASCII + info side by side",
    "boxed": "side by side, info inside a box",
    "stacked": "everything in one vertical column",
}


# ------------------------------------------------------------------ helpers
def terminal_width(override: int | None = None) -> int:
    if override and override > 0:
        return override
    try:
        return max(shutil.get_terminal_size(fallback=(80, 24)).columns, 1)
    except Exception:
        return 80


def trunc(text: str, width: int) -> str:
    ell = "…" if ascii_renderer.can_encode("…") else "."
    if width <= 0:
        return ""
    if len(text) <= width:
        return text
    return ell if width == 1 else text[: width - 1] + ell


def box_chars() -> dict:
    if ascii_renderer.can_encode("╭╮╰╯─│"):
        return dict(tl="╭", tr="╮", bl="╰", br="╯", h="─", v="│")
    return dict(tl="+", tr="+", bl="+", br="+", h="-", v="|")


def info_block(info, value_width, scheme, support, boxed):
    """Coloured info lines; returns (lines, visible_width)."""
    if not info:
        return [], 0
    accent = scheme.accent
    label_w = max(len(k) for k, _ in info)
    rows = [(k, trunc(v, value_width)) for k, v in info]
    inner = max(label_w + 3 + len(v) for _, v in rows)
    lines = []
    for k, v in rows:
        text = color_engine.paint(k.ljust(label_w), accent, support, bold=True) + " : " + v
        lines.append(text + " " * (inner - label_w - 3 - len(v)))
    if not boxed:
        return [line.rstrip() if support == "none" else line for line in lines], inner
    b = box_chars()
    edge = lambda s: color_engine.paint(s, accent, support)
    out = [edge(b["tl"] + b["h"] * (inner + 2) + b["tr"])]
    out += [edge(b["v"]) + " " + line + " " + edge(b["v"]) for line in lines]
    out.append(edge(b["bl"] + b["h"] * (inner + 2) + b["br"]))
    return out, inner + 4


def hstack(left, left_w, right):
    pad = " " * GAP
    rows = []
    for l, r in zip_longest(left, right, fillvalue=""):
        rows.append((l + " " * (left_w - color_engine.visible_len(l)) + pad + r).rstrip()
                    if r else l)
    return rows


# --------------------------------------------------------------- dashboard
def build_dashboard(cfg, cols, support, info=None, now=None):
    """Return (lines, notes). `info` overrides live system info (for tests)."""
    cols = cols if cols and cols > 0 else 80
    scheme = color_engine.build_scheme(cfg["color_mode"], cfg["solid_color"], cfg["gradient_colors"])
    notes: list[str] = []

    greet = trunc(greeting.build_greeting(cfg["username"], cfg["greeting"], now), cols)
    if cfg["show_system_info"]:
        info = system_info.collect() if info is None else info
    else:
        info = []

    layout = cfg["layout"]
    boxed = layout == "boxed"
    label_w = max((len(k) for k, _ in info), default=0)
    max_val = max((len(v) for _, v in info), default=0)
    extra = 4 if boxed else 0

    styles = [cfg["ascii_style"]] + (["standard"] if cfg["ascii_style"] == "wide" else [])
    renderers, banners = {}, {}

    def banner_for(style):
        if style not in banners:
            if not cfg["show_ascii"]:
                banners[style] = []
            else:
                r = ascii_renderer.AsciiRenderer(style=style)
                renderers[style] = r
                if cols < r.min_width():
                    banners[style] = [cfg["username"].upper()[:cols]]
                else:
                    banners[style] = r.render(cfg["username"], max_width=cols)
                for w in r.warnings:
                    if w not in notes:
                        notes.append(w)
                if r.skipped:
                    msg = "Skipped unsupported characters in username: " + " ".join(r.skipped)
                    if msg not in notes:
                        notes.append(msg)
        return banners[style]

    def left_block(style):
        banner = banner_for(style)
        left = color_engine.colorize_lines(banner, scheme, support)
        if banner:
            left.append("")
        left += color_engine.colorize_lines([greet], scheme, support)
        width = max([len(x) for x in banner] + [len(greet)])
        return left, width

    # 1) side by side, preferring the configured style
    if info and layout != "stacked":
        for style in styles:
            left, left_w = left_block(style)
            avail = cols - left_w - GAP - extra - label_w - 3
            if avail >= min(MIN_VALUE, max_val):
                right, _ = info_block(info, max(avail, 1), scheme, support, boxed)
                return hstack(left, left_w, right), notes

    # 2) stacked: pick the style that needs the fewest banner rows
    chosen = min(styles, key=lambda s: len(banner_for(s)))  # fewest rows; ties keep configured style
    left, _ = left_block(chosen)
    lines = list(left)
    if info:
        right, _ = info_block(info, max(cols - label_w - 3 - extra, 1), scheme, support, boxed)
        lines += [""] + right
    return lines, notes


# ------------------------------------------------------------------- setup
class SetupAborted(Exception):
    pass


def ask(prompt, default=None):
    suffix = f" [{default}]" if default not in (None, "") else ""
    try:
        value = input(f"{prompt}{suffix}: ").strip()
    except (EOFError, KeyboardInterrupt):
        print()
        raise SetupAborted
    return value or (default if default is not None else "")


def choose(title, options, default=1):
    print(title)
    for i, label in enumerate(options, 1):
        print(f"  {i}) {label}")
    while True:
        raw = ask("Choose", str(default))
        if raw.isdigit() and 1 <= int(raw) <= len(options):
            return int(raw) - 1
        print(f"  Enter a number from 1 to {len(options)}.")


def run_setup(current, support, cols):
    """Interactive first-run setup. Returns (config, saved_flag) or raises SetupAborted."""
    accent = color_engine.NAMED["cyan"]
    head = color_engine.paint("ROEZFETCH setup", accent, support, bold=True)
    while True:
        cfg = dict(current)
        print(f"\n{head}  (Ctrl+C to cancel)\n")

        # 1. username
        while True:
            name = ask("1/7 Username (shown as ASCII art)", cfg["username"])
            if len(name) <= config_manager.MAX_USERNAME:
                cfg["username"] = name or cfg["username"]
                break
            print(f"  Max {config_manager.MAX_USERNAME} characters.")

        # 2. ascii style
        print("\n2/7 ASCII identity style")
        plain = color_engine.build_scheme("solid", "cyan")
        for style in ascii_renderer.STYLES:
            r = ascii_renderer.AsciiRenderer(style=style)
            art = r.render(cfg["username"], max_width=max(cols - 6, r.min_width()))
            print(f"  [{style}]")
            for line in color_engine.colorize_lines(art, plain, support):
                print("    " + line)
        cfg["ascii_style"] = ascii_renderer.STYLES[
            choose("", [s.capitalize() for s in ascii_renderer.STYLES],
                   ascii_renderer.STYLES.index(cfg["ascii_style"]) + 1)]

        # 3. mode
        print()
        mode = choose("3/7 Color mode", ["Solid color", "Gradient"],
                      2 if cfg["color_mode"] == "gradient" else 1)
        cfg["color_mode"] = ("solid", "gradient")[mode]

        # 4. colors
        print()
        if mode == 0:
            labels = [color_engine.paint(c.capitalize(), color_engine.NAMED[c], support)
                      for c in color_engine.SOLID_COLORS]
            default = (color_engine.SOLID_COLORS.index(cfg["solid_color"]) + 1
                       if cfg["solid_color"] in color_engine.SOLID_COLORS else 4)
            cfg["solid_color"] = color_engine.SOLID_COLORS[choose("4/7 Solid color", labels, default)]
        else:
            names = list(color_engine.GRADIENT_PRESETS)
            labels = []
            for n in names:
                sc = color_engine.build_scheme("gradient", gradient=color_engine.GRADIENT_PRESETS[n])
                labels.append(color_engine.colorize_lines([n], sc, support)[0])
            labels.append("Custom (your own colors)")
            idx = choose("4/7 Gradient", labels, 1)
            if idx < len(names):
                cfg["gradient_colors"] = list(color_engine.GRADIENT_PRESETS[names[idx]])
            else:
                while True:
                    raw = ask("  Colors, comma separated (names or #hex, at least 2)",
                              ", ".join(cfg["gradient_colors"]))
                    parts = [p.strip() for p in raw.split(",") if p.strip()]
                    bad = [p for p in parts if not color_engine.is_valid_color(p)]
                    if len(parts) >= 2 and not bad:
                        cfg["gradient_colors"] = [p.lower() for p in parts]
                        break
                    print("  Invalid: " + (", ".join(bad) if bad else "need at least 2 colors")
                          + ". Known names: " + ", ".join(color_engine.NAMED))

        # 5. greeting
        print()
        g = choose("5/7 Greeting", ["Automatic (time-based)", "Custom text"],
                   1 if cfg["greeting"].lower() == "auto" else 2)
        if g == 0:
            cfg["greeting"] = "auto"
        else:
            default = "Welcome back, {username}!" if cfg["greeting"].lower() == "auto" else cfg["greeting"]
            cfg["greeting"] = ask("  Greeting ({username} and {greeting} are replaced)", default)

        # 6. layout
        print()
        layouts = config_manager.LAYOUTS
        opts = [f"{n:<8} - {LAYOUT_HELP[n]}" for n in layouts]
        cfg["layout"] = layouts[choose("6/7 Dashboard layout", opts, layouts.index(cfg["layout"]) + 1)]

        # 7. preview + save
        print("\n7/7 Preview\n")
        lines, _ = build_dashboard(cfg, cols, support)
        print("\n".join(lines) + "\n")
        answer = ask("Save this configuration? [y]es / [n]o (use once) / [r]estart", "y").lower()
        if answer.startswith("r"):
            current = cfg
            continue
        return cfg, answer.startswith("y")


# -------------------------------------------------------------------- main
def parse_args(argv):
    p = argparse.ArgumentParser(prog="roezfetch", description="Personalized terminal identity & system dashboard.")
    p.add_argument("--setup", action="store_true", help="run the interactive setup again")
    p.add_argument("--config", metavar="PATH", help="use a different config file")
    p.add_argument("--no-color", action="store_true", help="disable colors")
    p.add_argument("--width", type=int, metavar="N", help="force terminal width")
    p.add_argument("--version", action="version", version=f"ROEZFETCH {__version__}")
    return p.parse_args(argv)


def main(argv=None) -> int:
    args = parse_args(argv)
    support = "none" if args.no_color else color_engine.detect_support()
    cols = terminal_width(args.width)
    path = args.config or config_manager.CONFIG_PATH
    notes: list[str] = []

    cfg, warnings = config_manager.load_config(path, color_engine.is_valid_color)
    notes += warnings
    first_run = not config_manager.config_exists(path)

    if args.setup or first_run:
        if sys.stdin.isatty() and sys.stdout.isatty():
            try:
                cfg, save = run_setup(cfg, support, cols)
                if save:
                    try:
                        print(f"Saved to {config_manager.save_config(cfg, path)}\n")
                    except OSError as exc:
                        print(f"Could not save configuration: {exc}\n", file=sys.stderr)
                else:
                    print()
            except SetupAborted:
                print("Setup cancelled; using defaults for this run.\n", file=sys.stderr)
                cfg = config_manager.default_config()
        else:
            notes.append("No config found and no interactive terminal: using defaults "
                         "(run `python3 main.py --setup` to create one).")

    lines, render_notes = build_dashboard(cfg, cols, support)
    notes += render_notes
    for n in notes:
        print(color_engine.dim(f"roezfetch: {n}", support), file=sys.stderr)
    try:
        sys.stdout.write("\n".join(lines) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        pass
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
