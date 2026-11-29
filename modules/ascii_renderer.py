"""Load ASCII glyphs from the library folder and render text as an ASCII banner."""

from __future__ import annotations

import unicodedata
from collections import Counter
from pathlib import Path
import sys

DEFAULT_LIBRARY = Path(__file__).resolve().parent.parent / "library"
SUBDIRS = ("letters", "numbers")
STYLES = ("standard", "wide")
SUPPORTED = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
DEFAULT_HEIGHT = 5
DEFAULT_WIDTH = 5


def can_encode(text: str, stream=None) -> bool:
    """True if `text` can be written to the stream's encoding."""
    stream = stream or sys.stdout
    encoding = getattr(stream, "encoding", None) or "utf-8"
    try:
        text.encode(encoding)
        return True
    except (UnicodeEncodeError, LookupError):
        return False


class AsciiRenderer:
    """Renders text using one `.txt` file per character.

    styles:
        standard - glyphs exactly as stored on disk
        wide     - every glyph column doubled (square-looking pixels)
    """

    def __init__(self, library_dir=None, style: str = "standard"):
        self.library_dir = Path(library_dir) if library_dir else DEFAULT_LIBRARY
        self.style = style if style in STYLES else "standard"
        self.warnings: list[str] = []   # library problems (missing files etc.)
        self.skipped: list[str] = []    # unsupported characters in last render
        self.glyphs: dict[str, list[str]] = {}
        self.height = DEFAULT_HEIGHT
        self._placeholder: list[str] = []
        self._unicode_ok = can_encode("█")
        self._load_library()

    # ------------------------------------------------------------------ loading
    def _load_library(self) -> None:
        for sub in SUBDIRS:
            folder = self.library_dir / sub
            if not folder.is_dir():
                self.warnings.append(f"ASCII library folder not found: {folder}")
                continue
            for path in sorted(folder.glob("*.txt")):
                char = path.stem.upper()
                if len(char) != 1:
                    continue
                try:
                    text = path.read_text(encoding="utf-8")
                except (OSError, UnicodeDecodeError) as exc:
                    self.warnings.append(f"Cannot read {path.name}: {exc}")
                    continue
                rows = text.replace("\t", "    ").splitlines()
                while rows and rows[-1] == "":
                    rows.pop()
                if not rows:
                    self.warnings.append(f"Empty glyph file: {path.name}")
                    continue
                self.glyphs[char] = rows

        if self.glyphs:
            self.height = max(len(rows) for rows in self.glyphs.values())
            for char, rows in self.glyphs.items():
                width = max(len(r) for r in rows)
                rows = [r.ljust(width) for r in rows]
                rows += [" " * width] * (self.height - len(rows))
                self.glyphs[char] = rows
            width = Counter(len(r[0]) for r in self.glyphs.values()).most_common(1)[0][0]
        else:
            width = DEFAULT_WIDTH

        missing = [c for c in SUPPORTED if c not in self.glyphs]
        if missing:
            self.warnings.append(
                "Missing ASCII files for: " + ", ".join(missing) + " (placeholder boxes used)"
            )
        self._placeholder = self._make_placeholder(width, self.height)

    @staticmethod
    def _make_placeholder(width: int, height: int) -> list[str]:
        width = max(width, 2)
        rows = []
        for i in range(height):
            if i in (0, height - 1):
                rows.append("█" * width)
            else:
                rows.append("█" + " " * (width - 2) + "█")
        return rows

    # ---------------------------------------------------------------- internals
    def _rows(self, char: str) -> list[str]:
        rows = self.glyphs.get(char, self._placeholder)
        if self.style == "wide":
            rows = ["".join(c * 2 for c in r) for r in rows]
        return rows

    @property
    def _gap(self) -> int:
        return 2 if self.style == "wide" else 1

    @property
    def _space(self) -> int:
        return 6 if self.style == "wide" else 3

    def _glyph_width(self, char: str) -> int:
        return len(self._rows(char)[0])

    def min_width(self) -> int:
        """Width of the widest glyph; the smallest usable banner width."""
        chars = list(self.glyphs) or ["#"]
        return max(self._glyph_width(c) for c in chars)

    def _word_width(self, chars: list[str]) -> int:
        return sum(self._glyph_width(c) for c in chars) + self._gap * (len(chars) - 1)

    def _resolve(self, ch: str) -> list[str]:
        """Map an input character to library characters ([] if unsupported)."""
        out: list[str] = []
        for c in ch.upper():
            base = "".join(x for x in unicodedata.normalize("NFKD", c) if not unicodedata.combining(x))
            if base and all(b in SUPPORTED for b in base):
                out.extend(base)
            else:
                return []
        return out

    def _split_word(self, chars: list[str], max_width: int) -> list[list[str]]:
        if self._word_width(chars) <= max_width:
            return [chars]
        chunks, cur = [], []
        for c in chars:
            if cur and self._word_width(cur + [c]) > max_width:
                chunks.append(cur)
                cur = []
            cur.append(c)
        if cur:
            chunks.append(cur)
        return chunks

    def _render_line(self, words: list[list[str]]) -> list[str]:
        rows = []
        for r in range(self.height):
            parts = []
            for word in words:
                parts.append((" " * self._gap).join(self._rows(c)[r] for c in word))
            rows.append((" " * self._space).join(parts).rstrip())
        return rows

    def _safe(self, line: str) -> str:
        if self._unicode_ok:
            return line
        return "".join(c if c.isascii() else "#" for c in line)

    # ------------------------------------------------------------------- public
    def render(self, text: str, max_width: int | None = None) -> list[str]:
        """Return banner lines for `text`, wrapping words onto extra rows if needed."""
        self.skipped = []
        words: list[list[str]] = []
        for token in str(text).split():
            chars: list[str] = []
            for ch in token:
                resolved = self._resolve(ch)
                if resolved:
                    chars.extend(resolved)
                elif ch not in self.skipped:
                    self.skipped.append(ch)
            if chars:
                words.append(chars)
        if not words:
            return []

        limit = max_width if max_width and max_width > 0 else 10 ** 6
        chunks = [piece for w in words for piece in self._split_word(w, limit)]

        lines: list[list[list[str]]] = []
        cur: list[list[str]] = []
        cur_w = 0
        for chunk in chunks:
            w = self._word_width(chunk)
            if cur and cur_w + self._space + w > limit:
                lines.append(cur)
                cur, cur_w = [chunk], w
            elif cur:
                cur.append(chunk)
                cur_w += self._space + w
            else:
                cur, cur_w = [chunk], w
        if cur:
            lines.append(cur)

        out: list[str] = []
        for i, line_words in enumerate(lines):
            if i:
                out.append("")
            out.extend(self._safe(r) for r in self._render_line(line_words))
        return out
