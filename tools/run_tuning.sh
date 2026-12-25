#!/bin/sh
# Rebuilds a car for every road: the driver learns it from scratch with every part in VehicleSpec.SETUPS, and what makes
# the fastest lap quicker goes into the car's `setups`. Run after changing the car, then practise again.
# Needs python3 with casadi. usage: GODOT=godot tools/run_tuning.sh ryosuke resources/vehicles/fc3s_fr.tres
set -e
cd "$(dirname "$0")/.."
rm -rf build/tuning; mkdir -p build/tuning
"${GODOT:-godot}" --headless --path . res://tools/practice.tscn -- --tune="$1"
for road in build/tuning/practice_*.json; do
  "${PYTHON:-python3}" tools/four_wheel.py "$road" build/tuning/laps
done | tee build/tuning/times.txt
python3 tools/tune_car.py build/tuning/times.txt "$2"
