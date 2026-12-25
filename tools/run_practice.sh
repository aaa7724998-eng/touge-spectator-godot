#!/bin/sh
# Lets every driver practise alone until they know the fastest lap for their own car: line, angle, front wheels and pedals.
# Then they drive it in the game, and wherever that goes wrong they learn that bit again with more room.
# Run after changing a road, a car's grip/power/brakes, the tires or a driver's style, then re-run the gates.
# Needs python3 with numpy, numba and casadi. About 20 minutes. usage: GODOT=godot tools/run_practice.sh [rounds of driving, 2]
set -e
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"; PYTHON="${PYTHON:-python3}"; export OMP_NUM_THREADS=1
rm -rf build/practice_*.json build/whole_car build/solo; mkdir -p build/whole_car
"$GODOT" --headless --path . res://tools/practice.tscn
learn() {
  for road in build/practice_*.json; do "$PYTHON" tools/four_wheel.py "$road" build/whole_car $1; done
  "$PYTHON" tools/merge_four_wheel.py build/whole_car resources/tracks
  "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
}
# The way through the drain, for the one who uses it, is only a line.
"$PYTHON" tools/practice.py build/practice_akina.json resources/tracks/akina_practiced.tres fujiwara
learn
for round in $(seq "${1:-2}"); do
  rm -rf build/solo
  for run in "akina 0" "akina 1" "myogi 0" "usui 0" "akagi 1" "irohazaka 0"; do
    for cars in 0,1 2,3 4,5 6,7; do echo "$run $cars"; done
  done | xargs -P "$(nproc 2>/dev/null || echo 4)" -L 1 sh -c '"$0" --headless --path . --fixed-fps 120 res://tools/solo_lab.tscn -- --track=$1 --direction=$2 --cars=$3' "$GODOT" | grep SOLO
  learn build/solo
done
