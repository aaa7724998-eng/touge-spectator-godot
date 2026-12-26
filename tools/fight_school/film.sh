#!/bin/sh
# Films rows made by film_export.py: film.sh OUT.avi TESTS.json   (GODOT=godot, needs xvfb; import the project first)
# Look at a contact sheet before showing it to anybody. Encode one film at a time.
cd "$(dirname "$0")/../.." || exit 1
LP_NUM_THREADS=1 xvfb-run -a -s "-screen 0 600x1200x24" "${GODOT:-godot}" --path . --fixed-fps 30 --resolution 450x1000 --audio-driver Dummy --write-movie "$1" res://tools/road_show.tscn -- --tests="$2"
