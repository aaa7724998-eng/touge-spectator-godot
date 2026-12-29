#!/usr/bin/env bash
# Does everybody drive every road well, alone and against each other? All CPU cores, about ten minutes for everything.
# Usage: GODOT=/path/to/godot tools/run_match_gate.sh [solo|duels|all] [roads, e.g. akina_dh,myogi_dh] [matches per road, default 14] [seed]
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
WHAT="${1:-all}"
ROADS="${2:-}"
MATCHES="${3:-14}"
SEED="${4:-1}"
[ -n "$ROADS" ] || ROADS="$(ls resources/skill/*.res | xargs -n1 basename | sed 's/\.res//' | paste -sd,)"
OUT="$(mktemp -d)"
for road in ${ROADS//,/ }; do
  if [ "$WHAT" != duels ]; then for p in 0 1; do echo "solo_${road}_$p --track=$road --solo --part=$p/2"; done; fi
  if [ "$WHAT" != solo ]; then for p in 0 1; do echo "duel_${road}_$p --track=$road --from=$SEED --sample=$MATCHES --part=$p/2"; done; fi
done | xargs -P "${JOBS:-$(nproc)}" -L 1 sh -c 'out=$1; shift; "$0" --headless --path . res://tools/match_lab.tscn -- "$@" > "'"$OUT"'/$out.txt" 2>&1' "$GODOT"
python3 tools/match_gate.py "$OUT"/*.txt
