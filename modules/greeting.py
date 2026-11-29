"""Time-based greetings."""

from __future__ import annotations

from datetime import datetime


def time_greeting(now: datetime | None = None) -> str:
    """Greeting phrase for the local hour.

    05:00-10:59 Good Morning | 11:00-14:59 Good Afternoon
    15:00-17:59 Good Day     | 18:00-04:59 Good Evening
    """
    hour = (now or datetime.now()).hour
    if 5 <= hour < 11:
        return "Good Morning"
    if 11 <= hour < 15:
        return "Good Afternoon"
    if 15 <= hour < 18:
        return "Good Day"
    return "Good Evening"


def build_greeting(username: str, setting: str = "auto", now: datetime | None = None) -> str:
    """Full greeting line.

    setting == "auto"  -> "<time greeting>, <username>!"
    anything else      -> custom text; {username} and {greeting} are substituted.
    """
    base = time_greeting(now)
    text = (setting or "auto").strip()
    if text.lower() == "auto":
        return f"{base}, {username}!"
    return text.replace("{username}", username).replace("{greeting}", base)
