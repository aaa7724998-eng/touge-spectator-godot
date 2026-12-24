#!/usr/bin/env bash
# Runs the driving quality gate in parallel (one process per CPU core). Fails if any shard fails.
# Usage: GODOT=/path/to/godot tools/run_race_gate.sh [seeds]
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
SEEDS="${1:-2}"
OUT="build/qa"
JOBS="$(nproc 2>/dev/null || echo 4)"

mkdir -p "$OUT"
rm -f "$OUT"/shard_*.json "$OUT"/shard_*.log
pids=()
for ((i = 0; i < JOBS; i++)); do
  "$GODOT" --headless --path . --fixed-fps 120 --script res://tools/qa_race_verifier.gd -- \
    --json-out="$OUT/shard_$i.json" --seeds="$SEEDS" --shard="$i/$JOBS" >"$OUT/shard_$i.log" 2>&1 &
  pids+=($!)
done
status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
cat "$OUT"/shard_*.log | grep -vE "^(Godot Engine|===|Seeds:|$)"
grep -qE "SCRIPT ERROR|Parse Error" "$OUT"/shard_*.log && status=1
((status == 0)) && echo "RACE GATE: PASS" || echo "RACE GATE: FAIL"
exit "$status"
