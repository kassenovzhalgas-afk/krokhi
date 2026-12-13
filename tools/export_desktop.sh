#!/bin/bash
# Сборка из корня репозитория на macOS с шаблонами Godot 4.8.
# Пример запуска: GODOT=/Applications/Godot.app/Contents/MacOS/Godot bash tools/export_desktop.sh
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
GODOT="$(command -v "$GODOT")"
case "$("$GODOT" --version)" in 4.8.stable*) ;; *) echo "Ожидается Godot 4.8 stable"; exit 1 ;; esac
root="$PWD"
# Windows: официальный exe Godot 4.8 с подписью Prehensile Tales B.V. (Godot_v4.8-stable_win64.exe
# с godotengine.org), игра лежит рядом в Krokhi.pck. Шаблоны экспорта Godot не подписаны, а вклеенный
# .pck стирает подпись — тогда SmartScreen показывает красное «Система Windows защитила ваш компьютер».
# Поэтому exe копируется без изменений, а целостность подписи проверяет tools/check_win_signature.py.
WIN_EXE="${GODOT_WIN_EXE:-$root/engine/Godot_v4.8-stable_win64.exe}"
WIN_ARM64_EXE="${GODOT_WIN_ARM64_EXE:-}"
engine_hash="$("$GODOT" --version | sed -E 's/.*\.([0-9a-f]{9})$/\1/')"
dest="$root/build/release"
mkdir -p "$dest"
# Не подписываем .app внутри синхронизируемой папки. Finder может добавить служебные атрибуты.
stage="$(mktemp -d "${TMPDIR:-/tmp}/krokhi-build.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
"$GODOT" --headless --editor --path game --import > "$dest/import.log" 2>&1
if grep -E 'SCRIPT ERROR|^ERROR:' "$dest/import.log"; then exit 1; fi
pack_game() {
    local preset="$1" name="$2" binary="$3" dir="$stage/$2"
    mkdir -p "$dir"
    "$GODOT" --headless --path game --export-release "$preset" "$dir/$binary" > "$dest/$name.log" 2>&1
    if grep -E 'SCRIPT ERROR|^ERROR:|^WARNING:' "$dest/$name.log"; then exit 1; fi
    test -s "$dir/$binary" || test -d "$dir/$binary"
    cp -R licenses "$dir/"
    cp tools/START.txt "$dir/"
    if [[ "$preset" == "macOS" ]]; then
        codesign --force --sign - --timestamp=none "$dir/$binary"
        codesign --verify --deep --strict "$dir/$binary"
        lipo "$dir/$binary/Contents/MacOS/КРОХИ" -verify_arch arm64 x86_64
    fi
    if [[ "$preset" == Linux* ]]; then
        chmod 755 "$dir/$binary"
        COPYFILE_DISABLE=1 tar -czf "$stage/$name.tar.gz" -C "$stage" "$name"
        mv "$stage/$name.tar.gz" "$dest/"
    else
        (cd "$stage" && zip -Xqr "$name.zip" "$name")
        unzip -tq "$stage/$name.zip"
        mv "$stage/$name.zip" "$dest/"
    fi
    echo "OK $name"
}
pack_windows() {
    local preset="$1" name="$2" exe="$3" dir="$stage/$2"
    python3 tools/check_win_signature.py "$exe"
    LC_ALL=C grep -aq "$engine_hash" "$exe" || { echo "$exe собран не из той же версии Godot ($engine_hash)"; exit 1; }
    mkdir -p "$dir"
    "$GODOT" --headless --path game --export-pack "$preset" "$dir/Krokhi.pck" > "$dest/$name.log" 2>&1
    if grep -E 'SCRIPT ERROR|^ERROR:|^WARNING:' "$dest/$name.log"; then exit 1; fi
    test -s "$dir/Krokhi.pck"
    cp "$exe" "$dir/Krokhi.exe"
    cmp "$exe" "$dir/Krokhi.exe"
    cp -R licenses "$dir/"
    cp tools/START.txt "$dir/"
    (cd "$stage" && zip -Xqr "$name.zip" "$name")
    unzip -tq "$stage/$name.zip"
    unzip -oq "$stage/$name.zip" "$name/Krokhi.exe" -d "$stage/unzipped"
    python3 tools/check_win_signature.py "$stage/unzipped/$name/Krokhi.exe"
    mv "$stage/$name.zip" "$dest/"
    echo "OK $name"
}
pack_game "macOS" Krokhi-macOS Krokhi.app
pack_windows "Windows Desktop" Krokhi-Windows-x64 "$WIN_EXE"
pack_game "Linux" Krokhi-Linux-x64 Krokhi
if [[ -n "$WIN_ARM64_EXE" ]]; then
    pack_windows "Windows ARM64" Krokhi-Windows-ARM64 "$WIN_ARM64_EXE"
else
    echo "Windows ARM64 пропущен: укажите GODOT_WIN_ARM64_EXE (официальный Godot_v4.8-stable_windows_arm64.exe). x64-версия работает на ARM через эмуляцию."
fi
pack_game "Linux ARM64" Krokhi-Linux-ARM64 Krokhi
(cd "$dest" && shasum -a 256 Krokhi-*.zip Krokhi-*.tar.gz > SHA256SUMS.txt)
