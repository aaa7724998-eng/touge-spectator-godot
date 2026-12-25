#!/bin/sh
# Rebuilds a car for every road, part by part, by the clock: parts from VehicleSpec.SETUPS that make this
# driver quicker alone go into the car's `setups`. Run after changing the car, then practise again.
# usage: GODOT=godot tools/run_tuning.sh <car number in WorldSim.drivers> resources/vehicles/<car>.tres
set -e
cd "$(dirname "$0")/.."
rm -rf build/tuning; mkdir -p build/tuning
for road in "akina 0" "akina 1" "myogi 0" "usui 0" "akagi 1" "irohazaka 0"; do
  for parts in "/TURBO_BIG" "TURBO_QUICK/GEARS_SHORT" "GEARS_LONG/SPRINGS_LOOSE" "SPRINGS_TIGHT/"; do echo "$road $parts"; done
done | xargs -P "$(nproc 2>/dev/null || echo 4)" -L 1 sh -c '"${GODOT:-godot}" --headless --path . --fixed-fps 120 res://tools/solo_lab.tscn -- --track=$0 --direction=$1 --cars='"$1,$1"' --parts=$2 --out=build/tuning/$(echo $2 | tr / _) 2>&1 | grep ^SOLO | sed "s|^|$2 |" >> build/tuning/$0_$1.txt'
python3 tools/tune_car.py build/tuning "$2"
