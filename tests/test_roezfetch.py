"""ROEZFETCH test-suite (standard library only):  python3 -m unittest discover -s tests -v"""

import json
import shutil
import sys
import tempfile
import unittest
from datetime import datetime
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

import main  # noqa: E402
from modules import ascii_renderer, color_engine, config_manager, greeting, system_info  # noqa: E402

LIB = ROOT / "library"
FAKE_INFO = [("OS", "Test Linux 1.0"), ("Host", "box"), ("Kernel", "Linux 6.1"), ("Uptime", "2 hours, 37 minutes"),
             ("CPU", "Test CPU 9000 @ 3.0GHz (8)"), ("Memory", "2.1 GiB / 7.7 GiB"),
             ("Storage", "120.0 GiB / 476.0 GiB"), ("Terminal", "XFCE Terminal")]


class FakeStream:
    def __init__(self, tty=True):
        self._tty = tty

    def isatty(self):
        return self._tty


class AsciiTests(unittest.TestCase):
    def setUp(self):
        self.r = ascii_renderer.AsciiRenderer()

    def test_library_complete(self):
        self.assertEqual(self.r.warnings, [])
        for ch in ascii_renderer.SUPPORTED:
            self.assertIn(ch, self.r.glyphs, ch)
        self.assertEqual({len(rows) for rows in self.r.glyphs.values()}, {6})
        for ch, rows in self.r.glyphs.items():  # every row of a glyph has the same width
            self.assertEqual(len({len(x) for x in rows}), 1, ch)
        self.assertEqual(len(list((LIB / "letters").glob("*.txt"))), 26)
        self.assertEqual(len(list((LIB / "numbers").glob("*.txt"))), 10)

    def w(self, text):
        return sum(len(self.r.glyphs[c][0]) for c in text)

    def test_single_character(self):
        out = self.r.render("A")
        self.assertEqual(len(out), 6)
        self.assertEqual(max(len(x) for x in out), self.w("A"))
        self.assertEqual(out[0].strip(), "█████╗")

    def test_multiple_characters(self):
        out = self.r.render("ROEZ")
        self.assertEqual(len(out), 6)
        self.assertEqual(max(len(x) for x in out), self.w("ROEZ"))

    def test_lowercase_matches_uppercase(self):
        self.assertEqual(self.r.render("roez"), self.r.render("ROEZ"))

    def test_spaces_between_words(self):
        out = self.r.render("AB CD")
        self.assertEqual(max(len(x) for x in out), self.w("AB") + 4 + self.w("CD"))
        self.assertEqual(self.r.render("A   B"), self.r.render("A B"))

    def test_numbers(self):
        out = self.r.render("2026")
        self.assertEqual(len(out), 6)
        self.assertEqual(max(len(x) for x in out), self.w("2026"))
        for d in "0123456789":
            self.assertEqual(len(self.r.render(d)), 6, d)

    def test_unsupported_characters_skipped(self):
        out = self.r.render("A-B!")
        self.assertEqual(self.r.skipped, ["-", "!"])
        self.assertEqual(out, self.r.render("AB"))

    def test_accents_folded(self):
        self.assertEqual(self.r.render("É"), self.r.render("E"))

    def test_empty_or_all_unsupported(self):
        self.assertEqual(self.r.render(""), [])
        self.assertEqual(self.r.render("---"), [])

    def test_wrapping(self):
        out = self.r.render("ROEZ", max_width=12)
        self.assertGreater(len(out), 6)
        self.assertLessEqual(max(len(x) for x in out), 12)

    def test_missing_glyph_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            lib = Path(tmp) / "library"
            shutil.copytree(LIB, lib)
            (lib / "letters" / "Q.txt").unlink()
            r = ascii_renderer.AsciiRenderer(lib)
            self.assertTrue(any("Q" in w for w in r.warnings))
            out = r.render("AQ")
            self.assertEqual(len(out), 6)  # placeholder box, no crash

    def test_missing_library(self):
        r = ascii_renderer.AsciiRenderer("/nonexistent/path")
        self.assertTrue(r.warnings)
        self.assertEqual(len(r.render("AB")), 6)


class ColorTests(unittest.TestCase):
    def test_parse(self):
        self.assertEqual(color_engine.parse_color("CYAN"), color_engine.NAMED["cyan"])
        self.assertEqual(color_engine.parse_color("#ff0000"), (255, 0, 0))
        self.assertEqual(color_engine.parse_color("f00"), (255, 0, 0))
        self.assertIsNone(color_engine.parse_color("nope"))
        self.assertIsNone(color_engine.parse_color(5))

    def test_all_required_colors_exist(self):
        for c in ("red", "green", "blue", "cyan", "magenta", "yellow", "white", "purple", "pink", "orange"):
            self.assertTrue(color_engine.is_valid_color(c), c)

    def test_solid_rendering(self):
        sc = color_engine.build_scheme("solid", "red")
        out = color_engine.colorize_lines(["AB", "CD"], sc, "truecolor")
        self.assertTrue(all("\x1b[38;2;" in l and l.endswith(color_engine.RESET) for l in out))
        self.assertEqual(color_engine.strip_ansi(out[0]), "AB")

    def test_gradient_rendering(self):
        sc = color_engine.build_scheme("gradient", gradient=["purple", "pink"])
        line = color_engine.colorize_lines(["█" * 10], sc, "truecolor")[0]
        codes = {c for c in line.split("\x1b[") if c.startswith("38;2;")}
        self.assertGreater(len(codes), 3)
        self.assertEqual(color_engine.strip_ansi(line), "█" * 10)
        self.assertEqual(sc.at(0), sc.stops[0])
        self.assertEqual(sc.at(1), sc.stops[-1])

    def test_multi_stop_gradient(self):
        sc = color_engine.build_scheme("gradient", gradient=["red", "#00ff00", "blue"])
        self.assertEqual(len(sc.stops), 3)
        self.assertEqual(sc.at(0.5), sc.stops[1])

    def test_bad_gradient_falls_back_to_solid(self):
        sc = color_engine.build_scheme("gradient", "green", ["nope", "red"])
        self.assertFalse(sc.is_gradient)

    def test_fallbacks(self):
        sc = color_engine.build_scheme("gradient", gradient=["purple", "pink"])
        self.assertIn("38;5;", color_engine.colorize_lines(["██"], sc, "256")[0])
        l16 = color_engine.colorize_lines(["██"], sc, "16")[0]
        self.assertRegex(l16, r"\x1b\[(3|9)\d")
        self.assertEqual(color_engine.colorize_lines(["██"], sc, "none"), ["██"])

    def test_contrast_lifts_dark_colors(self):
        self.assertGreater(sum(color_engine.ensure_contrast((0, 0, 40))), 40)

    def test_detect_support(self):
        tty = FakeStream(True)
        d = color_engine.detect_support
        self.assertEqual(d(tty, {"COLORTERM": "truecolor", "TERM": "xterm"}), "truecolor")
        self.assertEqual(d(tty, {"TERM": "xterm-256color"}), "256" if color_engine.os.name != "nt" else "truecolor")
        self.assertEqual(d(tty, {"TERM": "xterm"}), "16" if color_engine.os.name != "nt" else "truecolor")
        self.assertEqual(d(tty, {"TERM": "dumb"}), "none")
        self.assertEqual(d(tty, {"COLORTERM": "truecolor", "NO_COLOR": "1"}), "none")
        self.assertEqual(d(FakeStream(False), {"COLORTERM": "truecolor"}), "none")
        self.assertEqual(d(FakeStream(False), {"COLORTERM": "truecolor", "FORCE_COLOR": "1"}), "truecolor")


class GreetingTests(unittest.TestCase):
    def test_schedule_boundaries(self):
        cases = {(0, 0): "Evening", (4, 59): "Evening", (5, 0): "Morning", (10, 59): "Morning",
                 (11, 0): "Afternoon", (14, 59): "Afternoon", (15, 0): "Day", (17, 59): "Day",
                 (18, 0): "Evening", (23, 59): "Evening"}
        for (h, m), word in cases.items():
            self.assertEqual(greeting.time_greeting(datetime(2026, 1, 1, h, m)), f"Good {word}", (h, m))

    def test_auto_and_custom(self):
        now = datetime(2026, 1, 1, 8, 0)
        self.assertEqual(greeting.build_greeting("ROEZ", "auto", now), "Good Morning, ROEZ!")
        self.assertEqual(greeting.build_greeting("ROEZ", "Welcome back, {username}!", now), "Welcome back, ROEZ!")
        self.assertEqual(greeting.build_greeting("ROEZ", "{greeting} {username}", now), "Good Morning ROEZ")
        self.assertEqual(greeting.build_greeting("ROEZ", "", now), "Good Morning, ROEZ!")


class ConfigTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "config.json"

    def tearDown(self):
        self.tmp.cleanup()

    def test_missing_file_gives_defaults(self):
        cfg, warn = config_manager.load_config(self.path)
        self.assertEqual(cfg, config_manager.default_config())
        self.assertEqual(warn, [])
        self.assertFalse(config_manager.config_exists(self.path))

    def test_save_and_load_roundtrip(self):
        cfg = config_manager.default_config()
        cfg.update(username="ROEZ", color_mode="solid", solid_color="red", layout="boxed", greeting="Hi {username}")
        config_manager.save_config(cfg, self.path)
        self.assertTrue(config_manager.config_exists(self.path))
        loaded, warn = config_manager.load_config(self.path, color_engine.is_valid_color)
        self.assertEqual(loaded, cfg)
        self.assertEqual(warn, [])

    def test_example_config_valid(self):
        raw = json.loads((ROOT / "config.example.json").read_text())
        cfg, warn = config_manager.validate(raw, color_engine.is_valid_color)
        self.assertEqual(warn, [])
        self.assertEqual(cfg["username"], "ROEZ")

    def test_invalid_json(self):
        self.path.write_text("{ not json")
        cfg, warn = config_manager.load_config(self.path)
        self.assertEqual(cfg, config_manager.default_config())
        self.assertTrue(warn)

    def test_invalid_values(self):
        raw = {"username": "", "color_mode": "rainbow", "solid_color": "nope", "gradient_colors": ["red"],
               "greeting": 5, "show_ascii": "yes", "layout": "huge", "extra": 1}
        cfg, warn = config_manager.validate(raw, color_engine.is_valid_color)
        self.assertEqual(cfg, config_manager.default_config())
        self.assertGreaterEqual(len(warn), 8)

    def test_legacy_ascii_style_ignored_silently(self):
        cfg, warn = config_manager.validate({"ascii_style": "wide"})
        self.assertEqual(warn, [])
        self.assertNotIn("ascii_style", cfg)

    def test_non_object_root(self):
        cfg, warn = config_manager.validate([1, 2])
        self.assertEqual(cfg, config_manager.default_config())
        self.assertTrue(warn)

    def test_partial_gradient_keeps_valid_entries(self):
        cfg, warn = config_manager.validate({"gradient_colors": ["red", "oops", "#00f"]}, color_engine.is_valid_color)
        self.assertEqual(cfg["gradient_colors"], ["red", "#00f"])
        self.assertTrue(warn)

    def test_long_username_truncated(self):
        cfg, warn = config_manager.validate({"username": "X" * 50})
        self.assertEqual(len(cfg["username"]), config_manager.MAX_USERNAME)
        self.assertTrue(warn)


class SystemInfoTests(unittest.TestCase):
    def test_collect_fields(self):
        rows = system_info.collect()
        self.assertEqual([k for k, _ in rows],
                         ["OS", "Host", "Kernel", "Uptime", "CPU", "Memory", "Storage", "Terminal"])
        for k, v in rows:
            self.assertTrue(v and isinstance(v, str), k)
            self.assertNotIn("python", (k + v).lower())

    def test_formatters(self):
        self.assertEqual(system_info.format_bytes(0), "0 B")
        self.assertEqual(system_info.format_bytes(1024 ** 3), "1.0 GiB")
        self.assertEqual(system_info.format_uptime(2 * 3600 + 37 * 60), "2 hours, 37 minutes")
        self.assertEqual(system_info.format_uptime(86400 + 60), "1 day, 1 minute")
        self.assertEqual(system_info.format_uptime(5), "less than a minute")

    def test_failing_getter_is_unavailable(self):
        def boom():
            raise RuntimeError("nope")
        with mock.patch.object(system_info, "FIELDS", (("CPU", boom), ("OS", lambda: "X"))):
            self.assertEqual(system_info.collect(), [("CPU", "Unavailable"), ("OS", "X")])

    def test_works_without_psutil(self):
        with mock.patch.object(system_info, "psutil", None):
            rows = dict(system_info.collect())
        if sys.platform.startswith("linux"):
            self.assertNotEqual(rows["Memory"], "Unavailable")
            self.assertNotEqual(rows["Uptime"], "Unavailable")
        self.assertNotEqual(rows["Storage"], "Unavailable")


class DashboardTests(unittest.TestCase):
    def cfg(self, **kw):
        c = config_manager.default_config()
        c["username"] = "ROEZ"
        c.update(kw)
        return c

    def test_side_by_side_when_wide(self):
        lines, notes = main.build_dashboard(self.cfg(), 100, "none", FAKE_INFO, datetime(2026, 1, 1, 8))
        self.assertEqual(notes, [])
        self.assertIn("OS       : Test Linux 1.0", lines[0])
        self.assertTrue(lines[0].startswith("██████╗"))
        self.assertTrue(any(l.startswith("Good Morning, ROEZ!") for l in lines))
        self.assertLess(len(lines), 12)

    def test_stacked_layout(self):
        lines, _ = main.build_dashboard(self.cfg(layout="stacked"), 100, "none", FAKE_INFO)
        self.assertTrue(lines[0].startswith("██████╗"))
        self.assertNotIn("OS ", lines[0])
        self.assertEqual(lines[-1].split(":")[0].strip(), "Terminal")

    def test_boxed_layout(self):
        lines, _ = main.build_dashboard(self.cfg(layout="boxed"), 100, "none", FAKE_INFO)
        self.assertTrue(any("╭" in l or "+--" in l for l in lines))

    def test_narrow_terminal_stacks(self):
        lines, _ = main.build_dashboard(self.cfg(), 40, "none", FAKE_INFO)
        self.assertTrue(lines[0].startswith("██████╗"))
        self.assertNotIn("OS", lines[0])
        self.assertLessEqual(max(len(l) for l in lines), 40)

    def test_80_columns_stays_side_by_side(self):
        lines, _ = main.build_dashboard(self.cfg(), 80, "none", FAKE_INFO)
        self.assertIn("OS       :", lines[0])
        self.assertLessEqual(max(len(l) for l in lines), 80)

    def test_any_width_never_crashes_and_fits(self):
        for layout in config_manager.LAYOUTS:
            for cols in (1, 3, 5, 8, 12, 16, 20, 30, 40, 60, 80, 120, 200, 0, -5):
                lines, _ = main.build_dashboard(self.cfg(layout=layout, username="ROEZ 2026"),
                                                cols, "none", FAKE_INFO)
                self.assertTrue(lines)
                if cols >= 24:
                    self.assertLessEqual(max(len(l) for l in lines), cols, (layout, cols))

    def test_visible_width_with_color(self):
        lines, _ = main.build_dashboard(self.cfg(layout="boxed"), 60, "truecolor", FAKE_INFO)
        self.assertLessEqual(max(color_engine.visible_len(l) for l in lines), 60)
        self.assertTrue(any("\x1b[" in l for l in lines))

    def test_toggles(self):
        lines, _ = main.build_dashboard(self.cfg(show_ascii=False), 100, "none", FAKE_INFO)
        self.assertTrue(lines[0].startswith("Good"))
        lines, _ = main.build_dashboard(self.cfg(show_system_info=False), 100, "none", FAKE_INFO)
        self.assertFalse(any("OS " in l for l in lines))
        lines, _ = main.build_dashboard(self.cfg(show_system_info=False, show_ascii=False), 100, "none")
        self.assertEqual(len(lines), 1)

    def test_unsupported_username_chars_reported(self):
        _, notes = main.build_dashboard(self.cfg(username="RO-EZ"), 100, "none", FAKE_INFO)
        self.assertTrue(any("-" in n for n in notes))

    def test_no_python_info_in_output(self):
        lines, _ = main.build_dashboard(self.cfg(), 120, "none")
        self.assertNotIn("python", "\n".join(lines).lower())


class CliTests(unittest.TestCase):
    def run_main(self, *args):
        import io
        from contextlib import redirect_stderr, redirect_stdout
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = main.main(list(args))
        return code, out.getvalue(), err.getvalue()

    def test_missing_config_non_interactive_uses_defaults(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "none.json"
            code, out, err = self.run_main("--config", str(path), "--width", "100")
            self.assertEqual(code, 0)
            self.assertIn("OS ", out)
            self.assertFalse(path.exists())
            self.assertIn("--setup", err)

    def test_invalid_config_warns_and_runs(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "c.json"
            path.write_text('{"layout": "nope", "username": "ROEZ"}')
            code, out, err = self.run_main("--config", str(path), "--width", "100")
            self.assertEqual(code, 0)
            self.assertIn("layout", err)
            self.assertIn("ROEZ", out)

    def test_runs_with_example_config(self):
        code, out, _ = self.run_main("--config", str(ROOT / "config.example.json"), "--width", "90", "--no-color")
        self.assertEqual(code, 0)
        self.assertNotIn("\x1b[", out)
        self.assertIn("Terminal :", out)


if __name__ == "__main__":
    unittest.main()
