#!/bin/bash
# Браузерная версия для itch.io: build/release/Krokhi-Web.zip (index.html в корне архива).
# Пример: GODOT=engine/Godot.app/Contents/MacOS/Godot bash tools/export_web.sh
# Нужны шаблоны экспорта Godot 4.8 с web_nothreads_release.zip.
# Однопоточная сборка: itch.io не отдаёт заголовки COOP/COEP, а потокам они нужны.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
GODOT="$(command -v "$GODOT")"
case "$("$GODOT" --version)" in 4.8.stable*) ;; *) echo "Ожидается Godot 4.8 stable"; exit 1 ;; esac
root="$PWD"
dest="$root/build/release"
web="$root/build/web"
mkdir -p "$dest"
rm -rf "$web"
mkdir -p "$web"
"$GODOT" --headless --editor --path game --import > "$dest/import-web.log" 2>&1
if grep -E 'SCRIPT ERROR|^ERROR:' "$dest/import-web.log"; then exit 1; fi
"$GODOT" --headless --path game --export-release "Web" "$web/index.html" > "$dest/Krokhi-Web.log" 2>&1
if grep -E 'SCRIPT ERROR|^ERROR:|^WARNING:' "$dest/Krokhi-Web.log"; then exit 1; fi
for f in index.html index.js index.wasm index.pck index.audio.worklet.js index.audio.position.worklet.js; do
    test -s "$web/$f" || { echo "нет $f"; exit 1; }
done
# Заставка загрузки (shell.html) берёт фон из cover.jpg рядом с index.html.
cp pitch/deck/shots/s_cover.jpg "$web/cover.jpg"
grep -q 'krokhiReady' "$web/index.html"
grep -q 'GODOT_THREADS_ENABLED = false' "$web/index.html"
rm -f "$dest/Krokhi-Web.zip"
(cd "$web" && zip -Xqr "$dest/Krokhi-Web.zip" .)
unzip -tq "$dest/Krokhi-Web.zip"
unzip -l "$dest/Krokhi-Web.zip" | grep -qE ' index\.html$'
echo "OK Krokhi-Web.zip $(du -h "$dest/Krokhi-Web.zip" | cut -f1)"
