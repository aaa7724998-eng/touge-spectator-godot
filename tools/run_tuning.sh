#!/bin/sh
# Rebuilds a car for every road, by the clock: with every part in VehicleSpec.SETUPS the driver learns the road from
# scratch, then drives it in the game. What is quicker goes into the car's `setups`. Practise again afterwards.
# Needs python3 with casadi. usage: GODOT=godot tools/run_tuning.sh ryosuke 4 resources/vehicles/fc3s_fr.tres (4: number in WorldSim.drivers)
set -e
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"; PYTHON="${PYTHON:-python3}"; export OMP_NUM_THREADS=1
if [ -z "$DRIVE_ONLY" ]; then
  rm -rf build/tuning; mkdir -p build/tuning
  "$GODOT" --headless --path . res://tools/practice.tscn -- --tune="$1"
  for road in build/tuning/practice_*.json; do "$PYTHON" tools/four_wheel.py "$road" build/tuning/laps; done
fi
"$PYTHON" tools/merge_four_wheel.py build/tuning/laps --bins
for run in "akina 0 dh" "akina 1 uh" "myogi 0 dh" "usui 0 dh" "akagi 1 uh" "irohazaka 0 dh"; do
  for parts in "AS_BUILT TURBO_BIG" "TURBO_QUICK GEARS_SHORT" "GEARS_LONG SPRINGS_LOOSE" "SPRINGS_TIGHT AS_BUILT"; do echo "$run $parts"; done
done | xargs -P "$(nproc 2>/dev/null || echo 4)" -L 1 sh -c '
  lap="build/tuning/laps/$2__"; a="${5#AS_BUILT}"; b="${6#AS_BUILT}"
  "$0" --headless --path . --fixed-fps 120 res://tools/solo_lab.tscn -- --track=$2 --direction=$3 --cars='"$2,$2"' --parts="$a/$b" --laps="${lap}${5}__$4.bin,${lap}${6}__$4.bin" --out=build/tuning/$5 2>&1 | grep ^SOLO | sed "1s/^/$5 $4 /;2s/^/$6 $4 /"' "$GODOT" '' | tee build/tuning/times.txt
"$PYTHON" tools/tune_car.py build/tuning/times.txt "$3"
