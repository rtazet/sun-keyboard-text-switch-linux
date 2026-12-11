#!/usr/bin/env bash
# Установка перекодировки выделенного текста EN <-> BE/RU на короткое нажатие Alt Graph.
# Запуск:  bash ./install_sun_switch.sh      (БЕЗ sudo; раздел Rclone смонтирован noexec, поэтому именно через bash)
# Можно запускать повторно (обновляет скрипт и привязку). Откат: bash ./uninstall_sun_switch.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_BIN="$HOME/.local/bin/switch_sun.py"
KEYD_CONF="${KEYD_CONF:-/etc/keyd/default.conf}"
KEYD_BAK="$KEYD_CONF.bak.sun-switch"
KB_ID="sun-switch"
LEGACY_IDS="sunby-switch sunru-switch"          # привязки старых раздельных комплектов
RULE='rightalt = overload(altgr, f13)'
MARK='# sun-switch: короткое нажатие Alt Graph = F13 (перекодировка текста), удержание = обычный AltGr'

if [ "$(id -u)" -eq 0 ]; then
    echo "Запустите без sudo: от root настройки Cinnamon и ~/.local/bin запишутся не тому пользователю." >&2
    exit 1
fi

echo "[0/3] Проверяем зависимости..."
command -v xdotool >/dev/null || { echo "Нет xdotool (sudo pacman -S xdotool)." >&2; exit 1; }
command -v keyd >/dev/null || { echo "Нет keyd." >&2; exit 1; }
python3 -c 'import gi; gi.require_version("Gtk","3.0"); gi.require_version("Gdk","3.0"); from gi.repository import Gtk, Gdk' 2>/dev/null \
    || { echo "Не импортируется GTK 3 для Python (пакет python-gobject + gtk3)." >&2; exit 1; }

echo "[1/3] Устанавливаем скрипт в $TARGET_BIN..."
mkdir -p "$HOME/.local/bin"
cp "$SCRIPT_DIR/switch_sun.py" "$TARGET_BIN"
chmod +x "$TARGET_BIN"
rm -f "$HOME/.local/bin/switch_sunby.py" "$HOME/.local/bin/switch_sunru.py"   # старые комплекты

echo "[2/3] keyd: Alt Graph (rightalt) — короткое нажатие = F13, удержание = AltGr..."
[ -f "$KEYD_CONF" ] || { echo "Ошибка: $KEYD_CONF не найден." >&2; exit 1; }
if grep -qxF "$RULE" "$KEYD_CONF"; then
    echo "    уже настроено — пропускаем."
elif grep -qE '^[[:space:]]*rightalt[[:space:]]*=' "$KEYD_CONF"; then
    echo "    ВНИМАНИЕ: в $KEYD_CONF уже есть другое назначение rightalt:" >&2
    grep -nE '^[[:space:]]*rightalt[[:space:]]*=' "$KEYD_CONF" >&2
    echo "    Его не трогаю. Чтобы заработало, оно должно слать F13 по короткому нажатию." >&2
else
    [ -f "$KEYD_BAK" ] || sudo cp -p "$KEYD_CONF" "$KEYD_BAK"
    tmp="$(mktemp)"
    # вставляем сразу под заголовок [main]
    awk -v mark="$MARK" -v rule="$RULE" \
        '{print} !done && /^\[main\][[:space:]]*$/ {print mark; print rule; done=1}' \
        "$KEYD_CONF" > "$tmp"
    if ! grep -qxF "$RULE" "$tmp"; then
        rm -f "$tmp"
        echo "Ошибка: в $KEYD_CONF нет секции [main]." >&2
        exit 1
    fi
    sudo install -m 644 "$tmp" "$KEYD_CONF"
    rm -f "$tmp"
    sudo keyd reload || sudo systemctl restart keyd
fi

echo "[3/3] Cinnamon: горячая клавиша F13 -> switch_sun.py..."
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
new.set_strv("binding", ["XF86Tools", "F13"])   # keyd F13 в XKB = XF86Tools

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

echo "Готово. Выделите текст и коротко нажмите Alt Graph."
echo "(В терминалах не работает намеренно: там Ctrl+C прерывает процесс.)"
