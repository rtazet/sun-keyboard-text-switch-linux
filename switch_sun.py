#!/usr/bin/env python3
"""Convert selected text EN <-> BE / RU for Sun keyboard layouts (X11 only).

Select text -> hotkey (short tap of Alt Graph: keyd sends F13) -> text is replaced.

Tables are verified against the real XKB keymap
(setxkbmap -model sun_type7_euro_usb -layout us,sunby,ru):
  EN = sun_vndr/us,  BE = sunby,  RU = sun_vndr/ru (sun_type6).

Usage: switch_sun.py [--lang auto|by|ru]
  --lang: what Latin text is turned into. auto (default) = the first Cyrillic layout
          from `setxkbmap -query` (sunby/by -> by, ru/sunru -> ru).
  In the other direction (Cyrillic -> Latin) both layouts are understood at once.

Safety: does nothing in terminals (Ctrl+C there is SIGINT); pastes nothing if nothing
is selected; restores the previous text clipboard; a parallel second run is ignored.
"""
import argparse
import fcntl
import os
import subprocess
import sys
import time
import uuid

import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GLib, Gtk  # noqa: E402

# ---------------------------------------------------------------- tables
# Key rows Q..] / A..' / Z../ without and with Shift, US layout.
EN_ROWS = ("qwertyuiop[]", "QWERTYUIOP{}", "asdfghjkl;'", "ASDFGHJKL:\"",
           "zxcvbnm,./", "ZXCVBNM<>?")
CY_ROWS = {
    "ru": ("йцукенгшщзхъ", "ЙЦУКЕНГШЩЗХЪ", "фывапролджэ", "ФЫВАПРОЛДЖЭ",
           "ячсмитьбюё", "ЯЧСМИТЬБЮЁ"),
    # in sunby the "hard sign" key is empty: ] and } stay as is; ў instead of щ, і instead of и
    "by": ("йцукенгшўзх]", "ЙЦУКЕНГШЎЗХ}", "фывапролджэ", "ФЫВАПРОЛДЖЭ",
           "ячсмітьбюё", "ЯЧСМІТЬБЮЁ"),
}
# Same in both layouts: US \ | -> / ?  and Shift+2..8 -> " № % : , . ;
EN_COMMON = "\\|@#$%^&*"
CY_COMMON = "/?\"№%:,.;"

TO_CYR = {}
TO_EN = {}
for _lang, _rows in CY_ROWS.items():
    _en = "".join(EN_ROWS) + EN_COMMON
    _cy = "".join(_rows) + CY_COMMON
    assert len(_en) == len(_cy), _lang
    TO_CYR[_lang] = str.maketrans(_en, _cy)
    for _e, _c in zip(_en, _cy):
        if _e != _c:
            TO_EN[ord(_c)] = _e
# The key left of Z: US < > = Cyrillic \ |
TO_EN[ord("\\")] = "<"
TO_EN[ord("|")] = ">"

CYR_LETTERS = set("абвгдеёжзийклмнопрстуфхцчшщъыьэюяіў")

# ---------------------------------------------------------------- settings
COPY_TIMEOUT = 0.8   # how long to wait for the app to hand over the selection on Ctrl+C
PASTE_WAIT = 0.5     # how long to keep the clipboard after Ctrl+V while the window reads it

TERMINAL_PARTS = ("terminal", "konsole", "kitty", "alacritty", "xterm", "rxvt",
                  "tilix", "terminator", "wezterm", "ghostty", "termite",
                  "guake", "yakuake", "sakura", "kgx")
TERMINAL_EXACT = {"st", "st-256color", "foot", "footclient"}


def convert(text, lang):
    """Return the converted text, or None if it contains no letters."""
    low = text.lower()
    cyr = sum(c in CYR_LETTERS for c in low)
    lat = sum("a" <= c <= "z" for c in low)
    if cyr == 0 and lat == 0:
        return None
    if cyr > lat:
        return text.translate(TO_EN)
    return text.translate(TO_CYR[lang])


def detect_lang():
    try:
        out = subprocess.run(["setxkbmap", "-query"], capture_output=True,
                             text=True, timeout=2).stdout
    except (OSError, subprocess.SubprocessError):
        return "by"
    for line in out.splitlines():
        if line.startswith("layout:"):
            for name in line.split(":", 1)[1].split(","):
                name = name.strip()
                if name in ("sunby", "by"):
                    return "by"
                if name in ("ru", "sunru"):
                    return "ru"
    return "by"


def active_window_class():
    try:
        out = subprocess.run(["xdotool", "getactivewindow", "getwindowclassname"],
                             capture_output=True, text=True, timeout=2).stdout
    except (OSError, subprocess.SubprocessError):
        return ""
    return out.strip().lower()


def in_terminal():
    cls = active_window_class()
    return cls in TERMINAL_EXACT or any(p in cls for p in TERMINAL_PARTS)


def send(keys):
    subprocess.run(["xdotool", "key", "--clearmodifiers", keys],
                   check=True, timeout=3)


def notify(msg):
    try:
        subprocess.run(["notify-send", "-a", "switch_sun", "-t", "1500",
                        "Sun text switch", msg], timeout=2)
    except (OSError, subprocess.SubprocessError):
        pass


# ---------------------------------------------------------------- clipboard
_CTX = GLib.MainContext.default()


def pump():
    while _CTX.pending():
        _CTX.iteration(False)


def wait(seconds):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        pump()
        time.sleep(0.01)


def wait_new_text(cb, marker):
    """Wait until the clipboard holds text different from marker."""
    end = time.monotonic() + COPY_TIMEOUT
    while time.monotonic() < end:
        pump()
        text = cb.wait_for_text()
        if text is not None and text != marker:
            return text
        time.sleep(0.02)
    return None


def restore(cb, old):
    if old is None:
        cb.clear()
    else:
        cb.set_text(old, -1)
        cb.store()   # hand over to the clipboard manager (csd-clipboard) so it survives exit
    wait(0.2)


def single_instance():
    path = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "switch_sun.lock")
    handle = open(path, "w")
    try:
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        sys.exit(0)
    return handle


def run(lang):
    if in_terminal():
        notify("Disabled in terminals (Ctrl+C there interrupts the process)")
        return
    cb = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD)
    old = cb.wait_for_text()
    # A marker replaces the old clipboard: if it is unchanged after Ctrl+C,
    # nothing was selected and there is nothing to paste.
    marker = "​[switch_sun:%s]" % uuid.uuid4().hex
    cb.set_text(marker, -1)
    pump()
    try:
        send("ctrl+c")
        text = wait_new_text(cb, marker)
        if text is None:
            return
        converted = convert(text, lang)
        if converted is None or converted == text:
            return
        cb.set_text(converted, -1)
        pump()
        time.sleep(0.05)
        send("ctrl+v")
        wait(PASTE_WAIT)
    finally:
        restore(cb, old)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--lang", choices=("auto", "by", "ru"), default="auto")
    args = parser.parse_args()
    lock = single_instance()  # noqa: F841 - keep the file open until exit
    lang = detect_lang() if args.lang == "auto" else args.lang
    try:
        run(lang)
    except (OSError, subprocess.SubprocessError) as exc:
        notify("Error: %s" % exc)
        sys.exit(1)


if __name__ == "__main__":
    main()
