#!/usr/bin/env bash
# Снять кадры из игры: tools/shoot.sh <shots.json внутри game/tools> [WxH]
# Кадры попадают в Krokhi/shots/. Окно игры на пару секунд появится на экране.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="$ROOT/engine/Godot_v4.8-stable_win64_console.exe"
SHOTS="${1:-shots_test.json}"
RES="${2:-1600x900}"
OUT="$(cygpath -m "$ROOT/shots")"
mkdir -p "$ROOT/shots"
"$GODOT" --path "$(cygpath -m "$ROOT/game")" --resolution "$RES" --position 40,40 -- --shots="res://tools/$SHOTS" --out="$OUT" 2>&1 | grep -v -E "^\s*$" | tail -40
