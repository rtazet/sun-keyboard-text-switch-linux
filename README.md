# sun-keyboard-text-switch-linux

Convert **selected text** typed in the wrong layout: EN ⇄ Belarusian / Russian, on the Sun keyboard layouts.
Select the text, tap **Alt Graph**, the text is replaced. Like Punto Switcher, but on demand and aware of the Sun layouts.

Companion to [rtazet/sun-type7-keyboard-linux](https://github.com/rtazet/sun-type7-keyboard-linux), which sets up the Sun Type 7 keyboard
(XKB `sunby` and `sun_vndr/ru` layouts, `keyd`). Those layouts have non-standard `/ ? \ |`, Shift+digits (`" № % : , . ;`),
`ё` on the `/` key and `ў`/`і` in Belarusian, so ready-made switchers (gswitch, punto-like tools) convert them wrongly.
The tables here were checked against the real XKB dump of `us,sunby,ru` (148 key/level pairs, 0 mismatches).

> Script messages and comments are in Russian. / Сообщения и комментарии скрипта на русском.

## Requirements
Linux, **X11** (not Wayland), Cinnamon (the installer sets a Cinnamon custom keybinding), `keyd`, `xdotool`, Python 3 with GTK 3 (`python-gobject`, `gtk3`).
The keyboard layouts `sunby` / `ru` from the companion repo are assumed (`setxkbmap -model sun_type7_euro_usb -layout us,sunby,ru`).

## Install / uninstall
```bash
bash ./install_sun_switch.sh      # run WITHOUT sudo; sudo is used inside, only for /etc/keyd
bash ./uninstall_sun_switch.sh    # full rollback
```
What the installer does:
1. copies `switch_sun.py` to `~/.local/bin/`;
2. adds to the `[main]` section of `/etc/keyd/default.conf`: `rightalt = overload(altgr, f13)` — a short tap of Alt Graph sends F13,
   holding it stays a normal AltGr (the AltGr layer types Latin letters in the Cyrillic layouts). Make sure the `[ids]` section limits keyd to your keyboard;
3. binds `XF86Tools`/`F13` (that is how XKB names keyd's F13) to the script in Cinnamon.

The uninstaller removes only the lines the installer added (it does not restore an old backup over your config).

## Usage
`switch_sun.py [--lang auto|by|ru]` — what Latin text is turned into. `auto` (default) takes the first Cyrillic layout from `setxkbmap -query`.
Cyrillic → Latin works for both layouts at once.

## Safety
- Nothing selected → nothing is pasted.
- Disabled in terminals on purpose (`Ctrl+C` there is SIGINT).
- Previous text clipboard is restored; a parallel second run is ignored; text without letters (`12.5`) is left alone.

## Limitations
- X11 only (xdotool + GTK 3).
- Apps where `Ctrl+C` without a selection copies the whole line (VS Code, JetBrains): an accidental tap duplicates the line.
- A non-text clipboard (image) is lost.
- The key left of `Z`: in Cyrillic it is `\ |`; for EN→Cyrillic `<` `>` are treated as Б/Ю (like Shift+`,` `.`).
- The layout is not switched after conversion.

## По-русски
Выделили текст, набранный не в той раскладке → коротко нажали Alt Graph → текст заменён (EN ⇄ BE/RU под раскладки Sun).
Установка: `bash ./install_sun_switch.sh` (без sudo), откат: `bash ./uninstall_sun_switch.sh`. Подробности выше.

## License
MIT
