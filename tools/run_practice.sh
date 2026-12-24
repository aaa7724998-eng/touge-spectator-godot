#!/bin/sh
# Lets every driver practise alone until they know the fastest line for their own car.
# Run after changing the road, a car's grip/power/brakes or a driver's style, then re-run the gates.
# Needs python3 with numpy and numba. usage: GODOT=godot tools/run_practice.sh
set -e
cd "$(dirname "$0")/.."
mkdir -p build
"${GODOT:-godot}" --headless --path . res://tools/practice.tscn
python3 tools/practice.py build/practice.json resources/tracks/akina_practiced.tres
