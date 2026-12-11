#!/usr/bin/env bash
# Полный откат перекодировки EN <-> BE/RU (новой и старых раздельных комплектов sunby/sunru).
# Запуск:  bash ./uninstall_sun_switch.sh      (БЕЗ sudo)
# keyd-конфиг НЕ заменяется старым бэкапом (это затёрло бы более поздние правки) —
# удаляются только строки, которые добавил установщик.
set -euo pipefail

KEYD_CONF="${KEYD_CONF:-/etc/keyd/default.conf}"
RULE='rightalt = overload(altgr, f13)'
MARK='# sun-switch: короткое нажатие Alt Graph = F13 (перекодировка текста), удержание = обычный AltGr'
LEGACY_MARK='# Перекодировка выделенного текста на короткое нажатие Alt Graph'
ALL_IDS="sun-switch sunby-switch sunru-switch"

if [ "$(id -u)" -eq 0 ]; then
    echo "Запустите без sudo." >&2
    exit 1
fi

echo "[1/3] Удаляем скрипты из ~/.local/bin..."
rm -f "$HOME/.local/bin/switch_sun.py" "$HOME/.local/bin/switch_sunby.py" "$HOME/.local/bin/switch_sunru.py"

echo "[2/3] Убираем горячую клавишу из Cinnamon..."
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

echo "[3/3] keyd: убираем добавленные строки из $KEYD_CONF..."
if [ -f "$KEYD_CONF" ] && grep -qxF "$RULE" "$KEYD_CONF"; then
    tmp="$(mktemp)"
    grep -vxF -e "$RULE" -e "$MARK" -e "$LEGACY_MARK" "$KEYD_CONF" > "$tmp"
    sudo install -m 644 "$tmp" "$KEYD_CONF"
    rm -f "$tmp"
    sudo keyd reload || sudo systemctl restart keyd
else
    echo "    наших строк в $KEYD_CONF нет — пропускаем."
fi

echo "Откат завершён. Резервные копии ($KEYD_CONF.bak.*) оставлены на месте."
