#!/usr/bin/env bash
# Plays the balance matches in parallel (one process per CPU core), then judges them together.
# Usage: GODOT=/path/to/godot tools/run_balance_gate.sh [seeds] [track_id/rule_id substring]
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
SEEDS="${1:-1}"
RULES="${2:-}"
OUT="build/balance"
JOBS="$(nproc 2>/dev/null || echo 4)"

mkdir -p "$OUT"
rm -f "$OUT"/shard_*
for ((i = 0; i < JOBS; i++)); do
  "$GODOT" --headless --path . --fixed-fps 120 res://tools/balance_gate.tscn -- \
    --shard="$i/$JOBS" --seeds="$SEEDS" --rules="$RULES" --out="$OUT" >"$OUT/shard_$i.log" 2>&1 &
done
wait
grep -hE "SCRIPT ERROR|Parse Error" "$OUT"/shard_*.log && exit 1
"$GODOT" --headless --path . res://tools/balance_gate.tscn -- --aggregate --out="$OUT"
