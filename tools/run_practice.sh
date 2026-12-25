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
# Drivers who throw the car sideways instead of balancing it on four wheels (car numbers; nobody now):
# is a slide quicker, bend by bend?
SLIDERS=""
[ -n "$SLIDERS" ] || exit 0
"${GODOT:-godot}" --headless --path . --import >/dev/null 2>&1 || true
mkdir -p build/slides
rm -f build/slides/*.csv build/slides/*.bends
for run in "akina 0" "akina 1" "myogi 0" "usui 0" "akagi 1" "irohazaka 0"; do
  for car in $SLIDERS; do echo "$run $car"; done
done | xargs -P "$(nproc 2>/dev/null || echo 4)" -L 1 sh -c '"${GODOT:-godot}" --headless --path . --fixed-fps 120 res://tools/solo_lab.tscn -- --track=$0 --direction=$1 --cars=$2,$2 --both-ways --out=build/slides' | grep SOLO
python3 tools/learn_slides.py build/slides resources/tracks
