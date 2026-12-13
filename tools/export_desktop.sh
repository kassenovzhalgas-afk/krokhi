#!/bin/bash
# Сборка из корня репозитория на macOS с шаблонами Godot 4.8.
# Пример запуска: GODOT=/Applications/Godot.app/Contents/MacOS/Godot bash tools/export_desktop.sh
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
GODOT="$(command -v "$GODOT")"
case "$("$GODOT" --version)" in 4.8.stable*) ;; *) echo "Ожидается Godot 4.8 stable"; exit 1 ;; esac
root="$PWD"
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
pack_game "macOS" Krokhi-macOS Krokhi.app
pack_game "Windows Desktop" Krokhi-Windows-x64 Krokhi.exe
pack_game "Linux" Krokhi-Linux-x64 Krokhi
pack_game "Windows ARM64" Krokhi-Windows-ARM64 Krokhi.exe
pack_game "Linux ARM64" Krokhi-Linux-ARM64 Krokhi
(cd "$dest" && shasum -a 256 Krokhi-*.zip Krokhi-*.tar.gz > SHA256SUMS.txt)
