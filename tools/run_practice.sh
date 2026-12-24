#!/bin/sh
# Lets every driver practise alone until they know the fastest line for their own car.
# Run after changing the road, a car's grip/power/brakes or a driver's style, then re-run the gates.
# Needs python3 with numpy and numba. usage: GODOT=godot tools/run_practice.sh [driver_id: only this one]
set -e
cd "$(dirname "$0")/.."
mkdir -p build
rm -f build/practice_*.json
"${GODOT:-godot}" --headless --path . res://tools/practice.tscn
for road in build/practice_*.json; do
  id=$(basename "$road" .json); id=${id#practice_}
  python3 tools/practice.py "$road" "resources/tracks/${id}_practiced.tres" $1
done
