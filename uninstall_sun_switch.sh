#!/usr/bin/env bash
# Full rollback of the EN <-> BE/RU switcher (this one and the old separate sunby/sunru kits).
# Run:  bash ./uninstall_sun_switch.sh      (WITHOUT sudo)
# The keyd config is NOT replaced by an old backup (that would wipe later edits) -
# only the lines added by the installer are removed.
set -euo pipefail

KEYD_CONF="${KEYD_CONF:-/etc/keyd/default.conf}"
RULE='rightalt = overload(altgr, f13)'
MARK='# sun-switch: short tap of Alt Graph = F13 (text conversion), hold = normal AltGr'
# Comments written by earlier installer versions (Russian, must match the text exactly):
LEGACY_MARK='# Перекодировка выделенного текста на короткое нажатие Alt Graph'
LEGACY_MARK2='# sun-switch: короткое нажатие Alt Graph = F13 (перекодировка текста), удержание = обычный AltGr'
ALL_IDS="sun-switch sunby-switch sunru-switch"

if [ "$(id -u)" -eq 0 ]; then
    echo "Run without sudo." >&2
    exit 1
fi

echo "[1/3] Removing the scripts from ~/.local/bin..."
rm -f "$HOME/.local/bin/switch_sun.py" "$HOME/.local/bin/switch_sunby.py" "$HOME/.local/bin/switch_sunru.py"

echo "[2/3] Removing the hotkey from Cinnamon..."
ALL_IDS="$ALL_IDS" python3 - <<'PYEOF'
import os
from gi.repository import Gio

BASE = "org.cinnamon.desktop.keybindings"
SCHEMA = BASE + ".custom-keybinding"
PATH = "/org/cinnamon/desktop/keybindings/custom-keybindings/%s/"
ids = os.environ["ALL_IDS"].split()

base = Gio.Settings.new(BASE)
base.set_strv("custom-list", [x for x in base.get_strv("custom-list") if x not in ids])
for i in ids:
    s = Gio.Settings.new_with_path(SCHEMA, PATH % i)
    for key in ("name", "command", "binding"):
        s.reset(key)
Gio.Settings.sync()
PYEOF

echo "[3/3] keyd: removing the added lines from $KEYD_CONF..."
if [ -f "$KEYD_CONF" ] && grep -qxF "$RULE" "$KEYD_CONF"; then
    tmp="$(mktemp)"
    grep -vxF -e "$RULE" -e "$MARK" -e "$LEGACY_MARK" -e "$LEGACY_MARK2" "$KEYD_CONF" > "$tmp"
    sudo install -m 644 "$tmp" "$KEYD_CONF"
    rm -f "$tmp"
    sudo keyd reload || sudo systemctl restart keyd
else
    echo "    none of our lines in $KEYD_CONF - skipping."
fi

echo "Rollback complete. Backups ($KEYD_CONF.bak.*) were left in place."
