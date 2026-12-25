#!/usr/bin/env python3
"""Puts what four_wheel.py found into the practised lines. usage: merge_four_wheel.py found_dir resources/tracks
With --bins instead of the tracks: one .bin per lap next to it, for solo_lab.tscn --laps= (run_tuning.sh)."""
import base64, glob, os, re, sys
import numpy as np

def pack(o):
    """speed, angle, turning, place, direction, slip of the front tires, pedal"""
    return np.vstack([o[:5], o[8], o[6] - o[7]]).T.astype("<f2").tobytes()


if sys.argv[2] == "--bins":
    for path in glob.glob(sys.argv[1] + "/*.npy"):
        open(path[:-4] + ".bin", "wb").write(pack(np.load(path)))
    sys.exit()

every = 2   # 2 m -> 4 m
found = {}
for path in sorted(glob.glob(sys.argv[1] + "/*.npy")):
    road, key = os.path.basename(path)[:-4].split("__")
    found.setdefault(road, {})[key] = np.load(path)


def table(text, name):
    block = re.search(r"\n%s = \{\n(.*?)\n\}" % name, text, re.S)
    rows = {}
    for row in block[1].split("\n") if block else []:
        key, value = row.rstrip(",").split(": ", 1)
        rows[key.strip('"')] = value
    return rows


for road, cars in found.items():
    path = "%s/%s_practiced.tres" % (sys.argv[2], road)
    text = open(path).read()
    tables = {name: table(text, name) for name in ("lines", "drifts")}
    for key, o in cars.items():
        tables["lines"][key] = "PackedFloat32Array(%s)" % ", ".join("%.3f" % q for q in o[3, ::every])
        tables["drifts"][key] = 'PackedByteArray("%s")' % base64.b64encode(pack(o)).decode()
    head = text[:re.search(r"\nlines = \{", text).start()]
    gripped = text[text.index("gripped = "):] if "gripped = " in text else ""
    body = "".join("\n%s = {\n%s\n}" % (name, ",\n".join('"%s": %s' % kv for kv in sorted(rows.items()))) for name, rows in tables.items())
    open(path, "w").write(head + body + "\n" + gripped)
