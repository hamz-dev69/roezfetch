"""Collect operating-system and hardware information."""

from __future__ import annotations

import os
import platform
import re
import shutil
import socket
import subprocess
import time
from pathlib import Path

try:  # optional: stdlib fallbacks exist for everything below
    import psutil
except ImportError:  # pragma: no cover
    psutil = None

UNAVAILABLE = "Unavailable"

KNOWN_TERMINALS = (  # process-name fragment -> pretty name
    ("gnome-terminal", "GNOME Terminal"), ("ptyxis", "Ptyxis"), ("konsole", "Konsole"),
    ("xfce4-terminal", "XFCE Terminal"), ("mate-terminal", "MATE Terminal"),
    ("lxterminal", "LXTerminal"), ("qterminal", "QTerminal"), ("alacritty", "Alacritty"),
    ("kitty", "kitty"), ("wezterm", "WezTerm"), ("ghostty", "Ghostty"), ("foot", "foot"),
    ("terminator", "Terminator"), ("tilix", "Tilix"), ("urxvt", "rxvt-unicode"),
    ("xterm", "XTerm"), ("terminology", "Terminology"),
    ("windowsterminal", "Windows Terminal"), ("conhost", "Windows Console"),
)


# --------------------------------------------------------------- formatting
def format_bytes(num: float) -> str:
    """1536 -> '1.5 KiB'."""
    value = float(num)
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if value < 1024 or unit == "TiB":
            return f"{int(value)} B" if unit == "B" else f"{value:.1f} {unit}"
        value /= 1024
    return f"{value:.1f} TiB"  # pragma: no cover


def format_uptime(seconds: float) -> str:
    """9420 -> '2 hours, 37 minutes'."""
    total = int(seconds)
    days, rem = divmod(total, 86400)
    hours, rem = divmod(rem, 3600)
    minutes = rem // 60
    parts = []
    for value, name in ((days, "day"), (hours, "hour"), (minutes, "minute")):
        if value:
            parts.append(f"{value} {name}{'s' if value != 1 else ''}")
    return ", ".join(parts) if parts else "less than a minute"


# ------------------------------------------------------------------ getters
def get_os() -> str:
    system = platform.system()
    if system == "Linux":
        try:
            for line in Path("/etc/os-release").read_text(encoding="utf-8").splitlines():
                if line.startswith("PRETTY_NAME="):
                    return line.split("=", 1)[1].strip().strip('"\'')
        except OSError:
            pass
        return "Linux"
    if system == "Windows":
        try:
            build = int(platform.version().split(".")[2])
            return "Windows 11" if build >= 22000 else f"Windows {platform.release()}"
        except (IndexError, ValueError):
            return f"Windows {platform.release()}".strip()
    if system == "Darwin":
        ver = platform.mac_ver()[0]
        return f"macOS {ver}".strip()
    return f"{system} {platform.release()}".strip() or UNAVAILABLE


def get_hostname() -> str:
    return platform.node() or socket.gethostname() or UNAVAILABLE


def get_kernel() -> str:
    if platform.system() == "Windows":
        return f"NT {platform.version()}"
    return f"{platform.system()} {platform.release()}".strip()


def _boot_uptime() -> float:
    if psutil is not None:
        return time.time() - psutil.boot_time()
    if os.name == "nt":
        import ctypes
        return ctypes.windll.kernel32.GetTickCount64() / 1000.0
    return float(Path("/proc/uptime").read_text().split()[0])


def get_uptime() -> str:
    return format_uptime(_boot_uptime())


def get_cpu() -> str:
    name = ""
    system = platform.system()
    if system == "Linux":
        try:
            text = Path("/proc/cpuinfo").read_text(encoding="utf-8", errors="replace")
            for key in ("model name", "Model", "Hardware", "cpu model"):
                m = re.search(rf"^{key}\s*:\s*(.+)$", text, re.M)
                if m:
                    name = m.group(1).strip()
                    break
        except OSError:
            pass
    elif system == "Windows":
        try:
            import winreg
            with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE,
                                r"HARDWARE\DESCRIPTION\System\CentralProcessor\0") as key:
                name = winreg.QueryValueEx(key, "ProcessorNameString")[0].strip()
        except Exception:
            pass
    elif system == "Darwin":
        try:
            name = subprocess.run(["sysctl", "-n", "machdep.cpu.brand_string"],
                                  capture_output=True, text=True, timeout=2).stdout.strip()
        except Exception:
            pass
    name = name or platform.processor() or os.environ.get("PROCESSOR_IDENTIFIER", "")
    name = re.sub(r"\s+", " ", name).strip()
    if not name:
        return UNAVAILABLE
    cores = os.cpu_count()
    return f"{name} ({cores})" if cores else name


def get_memory() -> str:
    if psutil is not None:
        mem = psutil.virtual_memory()
        total, used = mem.total, mem.total - mem.available
    else:
        info = {}
        for line in Path("/proc/meminfo").read_text().splitlines():
            key, _, rest = line.partition(":")
            info[key] = int(rest.split()[0]) * 1024
        total = info["MemTotal"]
        used = total - info.get("MemAvailable", info.get("MemFree", 0))
    return f"{format_bytes(used)} / {format_bytes(total)}"


def get_storage() -> str:
    root = (os.environ.get("SystemDrive", "C:") + "\\") if os.name == "nt" else "/"
    usage = shutil.disk_usage(root)
    return f"{format_bytes(usage.used)} / {format_bytes(usage.total)}"


def _parent_names() -> list[str]:
    """Names of this process's ancestors, nearest first."""
    names: list[str] = []
    if psutil is not None:
        try:
            names = [p.name() for p in psutil.Process().parents()]
        except Exception:
            names = []
    if not names and os.path.isdir("/proc"):
        pid = os.getppid()
        for _ in range(12):
            try:
                comm = Path(f"/proc/{pid}/comm").read_text().strip()
                stat = Path(f"/proc/{pid}/stat").read_text()
                ppid = int(stat.rsplit(")", 1)[1].split()[1])
            except (OSError, ValueError, IndexError):
                break
            names.append(comm)
            if ppid <= 1:
                break
            pid = ppid
    return names


def get_terminal() -> str:
    env = os.environ
    if env.get("WT_SESSION"):
        return "Windows Terminal"
    prog = env.get("TERM_PROGRAM")
    if prog:
        pretty = {"vscode": "VS Code", "Apple_Terminal": "Terminal.app", "iTerm.app": "iTerm2"}
        return pretty.get(prog, prog)
    for name in _parent_names():
        low = name.lower().replace(".exe", "")
        for fragment, pretty in KNOWN_TERMINALS:
            if fragment in low:
                return pretty
    return env.get("TERM") or ("Windows Console" if os.name == "nt" else UNAVAILABLE)


FIELDS = (
    ("OS", get_os),
    ("Host", get_hostname),
    ("Kernel", get_kernel),
    ("Uptime", get_uptime),
    ("CPU", get_cpu),
    ("Memory", get_memory),
    ("Storage", get_storage),
    ("Terminal", get_terminal),
)


def collect() -> list[tuple[str, str]]:
    """Ordered (label, value) pairs. Failed lookups become 'Unavailable'."""
    rows = []
    for label, getter in FIELDS:
        try:
            value = str(getter()).strip() or UNAVAILABLE
        except Exception:
            value = UNAVAILABLE
        rows.append((label, value))
    return rows
