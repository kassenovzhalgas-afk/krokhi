#!/usr/bin/env bash
# Снять кадры из игры: tools/shoot.sh <shots.json внутри game/tools> [WxH]
# Сначала импорт новых ассетов (без окна), потом запуск игры в режиме съёмки.
# Кадры попадают в Krokhi/shots/. Окно игры на несколько секунд появится на экране.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="$ROOT/engine/Godot_v4.8-stable_win64_console.exe"
SHOTS="${1:-shots_test.json}"
RES="${2:-1600x900}"
OUT="$(cygpath -m "$ROOT/shots")"
GAME="$(cygpath -m "$ROOT/game")"
mkdir -p "$ROOT/shots"
timeout 180 "$GODOT" --headless --path "$GAME" --import 2>&1 | grep -E "ERROR|SCRIPT ERROR|Parse Error" | head -20 || true
timeout 300 "$GODOT" --path "$GAME" --resolution "$RES" --position 40,40 -- --shots="res://tools/$SHOTS" --out="$OUT" 2>&1 \
  | grep -v -E "^\s*$" | grep -v -E "^\s+at: " | tail -40
