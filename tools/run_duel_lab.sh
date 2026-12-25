#!/usr/bin/env bash
# How well does the car behind drive? Every ordered pair on a few roads, one process per CPU core.
# Usage: GODOT=/path/to/godot tools/run_duel_lab.sh [tracks] [seed]
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
JOBS="$(nproc 2>/dev/null || echo 4)"
mkdir -p build/duel
LOGS=()
for ((i = 0; i < JOBS; i++)); do
  LOGS+=("build/duel/$i.log")
  "$GODOT" --headless --path . --fixed-fps 120 res://tools/duel_lab.tscn -- \
    --shard="$i/$JOBS" --tracks="${1:-akina,usui,myogi}" --seed="${2:-1}" >"build/duel/$i.log" 2>&1 &
done
wait
grep -hE "SCRIPT ERROR|Parse Error" -A1 "${LOGS[@]}" && exit 1
python3 tools/duel_lab.py "${LOGS[@]}"
