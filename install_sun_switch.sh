#!/usr/bin/env bash
# Install the selected-text EN <-> BE/RU switcher on a short tap of Alt Graph.
# Run:  bash ./install_sun_switch.sh      (WITHOUT sudo; use bash in case the folder is mounted noexec)
# Safe to run again (updates the script and the binding). Rollback: bash ./uninstall_sun_switch.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_BIN="$HOME/.local/bin/switch_sun.py"
KEYD_CONF="${KEYD_CONF:-/etc/keyd/default.conf}"
KEYD_BAK="$KEYD_CONF.bak.sun-switch"
KB_ID="sun-switch"
LEGACY_IDS="sunby-switch sunru-switch"          # bindings of the old separate kits
RULE='rightalt = overload(altgr, f13)'
MARK='# sun-switch: short tap of Alt Graph = F13 (text conversion), hold = normal AltGr'

if [ "$(id -u)" -eq 0 ]; then
    echo "Run without sudo: as root, the Cinnamon settings and ~/.local/bin would be written for the wrong user." >&2
    exit 1
fi

echo "[0/3] Checking dependencies..."
command -v xdotool >/dev/null || { echo "xdotool is missing (install it, e.g. sudo pacman -S xdotool)." >&2; exit 1; }
command -v keyd >/dev/null || { echo "keyd is missing." >&2; exit 1; }
python3 -c 'import gi; gi.require_version("Gtk","3.0"); gi.require_version("Gdk","3.0"); from gi.repository import Gtk, Gdk' 2>/dev/null \
    || { echo "Python cannot import GTK 3 (packages python-gobject + gtk3)." >&2; exit 1; }

echo "[1/3] Installing the script to $TARGET_BIN..."
mkdir -p "$HOME/.local/bin"
cp "$SCRIPT_DIR/switch_sun.py" "$TARGET_BIN"
chmod +x "$TARGET_BIN"
rm -f "$HOME/.local/bin/switch_sunby.py" "$HOME/.local/bin/switch_sunru.py"   # old kits

echo "[2/3] keyd: Alt Graph (rightalt) - short tap = F13, hold = AltGr..."
[ -f "$KEYD_CONF" ] || { echo "Error: $KEYD_CONF not found." >&2; exit 1; }
if grep -qxF "$RULE" "$KEYD_CONF"; then
    echo "    already configured - skipping."
elif grep -qE '^[[:space:]]*rightalt[[:space:]]*=' "$KEYD_CONF"; then
    echo "    WARNING: $KEYD_CONF already has another rightalt binding:" >&2
    grep -nE '^[[:space:]]*rightalt[[:space:]]*=' "$KEYD_CONF" >&2
    echo "    Leaving it alone. For this to work it must send F13 on a short tap." >&2
else
    [ -f "$KEYD_BAK" ] || sudo cp -p "$KEYD_CONF" "$KEYD_BAK"
    tmp="$(mktemp)"
    # insert right below the [main] header
    awk -v mark="$MARK" -v rule="$RULE" \
        '{print} !done && /^\[main\][[:space:]]*$/ {print mark; print rule; done=1}' \
        "$KEYD_CONF" > "$tmp"
    if ! grep -qxF "$RULE" "$tmp"; then
        rm -f "$tmp"
        echo "Error: no [main] section in $KEYD_CONF." >&2
        exit 1
    fi
    sudo install -m 644 "$tmp" "$KEYD_CONF"
    rm -f "$tmp"
    sudo keyd reload || sudo systemctl restart keyd
fi

echo "[3/3] Cinnamon: hotkey F13 -> switch_sun.py..."
KB_ID="$KB_ID" LEGACY_IDS="$LEGACY_IDS" BIN="$TARGET_BIN" python3 - <<'PYEOF'
import os
from gi.repository import Gio

BASE = "org.cinnamon.desktop.keybindings"
SCHEMA = BASE + ".custom-keybinding"
PATH = "/org/cinnamon/desktop/keybindings/custom-keybindings/%s/"

def kb(i):
    return Gio.Settings.new_with_path(SCHEMA, PATH % i)

kb_id = os.environ["KB_ID"]
legacy = os.environ["LEGACY_IDS"].split()

new = kb(kb_id)
new.set_string("name", "Switch text EN/BE/RU (Sun)")
new.set_string("command", os.environ["BIN"])
new.set_strv("binding", ["XF86Tools", "F13"])   # keyd's F13 is named XF86Tools in XKB

base = Gio.Settings.new(BASE)
lst = [x for x in base.get_strv("custom-list") if x not in legacy]
if kb_id not in lst:
    lst.append(kb_id)
base.set_strv("custom-list", lst)
for i in legacy:
    s = kb(i)
    for key in ("name", "command", "binding"):
        s.reset(key)
Gio.Settings.sync()
PYEOF

echo "Done. Select text and tap Alt Graph briefly."
echo "(Disabled in terminals on purpose: Ctrl+C there interrupts the process.)"
