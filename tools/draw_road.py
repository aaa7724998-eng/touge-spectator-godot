#!/usr/bin/env python3
"""Draws the passes from the outlines below and writes them into resources/tracks/*.tres.

Akina, Akagi and Irohazaka are traced from overhead maps (points in map pixels, x right, y down, from the
top of the pass to the bottom) and stretched to their official length. H marks a hairpin: maps draw them far
too wide, so they get a real radius. Myogi and Usui have no map; they are drawn after their character.

usage: draw_road.py [--plot OUT.png] [road ...]    then: tools/export_roads.tscn and the gates
"""
import math, re, sys

H = "H"
# kind: (curvature_type, entry km/h, width, overtaking window, friction, drain side, drain bonus, blind crest)
KINDS = {
    "SECTOR_START_STRAIGHT": (0, 150, 9.2, .90, 1.0, 0, 0, 0),
    "SECTOR_FINISH_SPRINT": (0, 150, 9.2, .95, 1.0, 0, 0, 0),
    "SECTOR_LONG_STRAIGHT": (0, 165, 9.4, .95, 1.0, 0, 0, 0),
    "SECTOR_CLIMB": (0, 125, 9.0, .80, 1.0, 0, 0, 0),
    "SECTOR_FAST_SWEEPERS": (1, 118, 9.0, .65, .98, 3, .36, 0),
    "SECTOR_CLIFF_ES": (2, 96, 8.6, .40, .98, 3, .36, 0),
    "SECTOR_MEDIUM_BENDS": (2, 92, 8.6, .50, .98, 3, .36, 0),
    "SECTOR_CLIMB_BENDS": (2, 88, 8.6, .45, .98, 3, .36, 0),
    "SECTOR_BLIND_CREST": (2, 95, 8.6, .60, .98, 3, .36, 1),
    "SECTOR_C121": (4, 72, 8.7, .60, .98, 3, .36, 0),
    "SECTOR_HAIRPINS": (4, 70, 8.7, .60, .98, 3, .36, 0),
    "SECTOR_HAIRPINS_UPPER": (4, 72, 8.7, .60, .98, 3, .36, 0),
    "SECTOR_HAIRPINS_LAST": (4, 68, 8.7, .60, .98, 3, .36, 0),
    "SECTOR_HAIRPINS_LOWER": (4, 68, 8.7, .60, .98, 3, .36, 0),
}

DRAINED = "SECTOR_HAIRPINS_LOWER"   # the drain covers: Akina's five hairpins, and only Takumi knows them

# road: (length m, tire_wear_mult, [(sector, grade, [points])...]). Tight bends are half as steep.
ROADS = {
    "akina_pass": (7552, .40, [
        ("SECTOR_START_STRAIGHT", -.055, [(48, 369), (50, 349), (56, 336)]),
        ("SECTOR_FAST_SWEEPERS", -.07, [(66, 319), (62, 308), (48, 299), (34, 278)]),
        ("SECTOR_HAIRPINS_UPPER", -.075, [(46, 254, H), (45, 279), (67, 300), (77, 302), (82, 317, H), (86, 298), (77, 288), (75, 272)]),
        ("SECTOR_CLIFF_ES", -.07, [(71, 259), (85, 249), (99, 225, H), (97, 251, H), (107, 236)]),
        ("SECTOR_LONG_STRAIGHT", -.08, [(120, 227), (147, 207), (182, 199)]),
        ("SECTOR_MEDIUM_BENDS", -.065, [(192, 187), (180, 180), (175, 170), (160, 177), (143, 170), (125, 175), (109, 167), (100, 176)]),
        ("SECTOR_FAST_SWEEPERS", -.075, [(94, 189, H), (92, 174), (102, 160), (120, 158), (133, 153), (150, 153), (167, 157), (188, 153), (200, 160), (210, 161)]),
        ("SECTOR_BLIND_CREST", -.06, [(226, 166, H), (216, 154), (200, 149), (194, 140), (193, 126), (184, 121), (170, 120)]),
        ("SECTOR_HAIRPINS_LOWER", -.085, [(158, 112), (158, 92), (161, 76, H), (167, 91, H), (172, 71, H), (181, 87, H), (178, 62), (187, 44, H), (194, 62, H), (203, 45)]),
        ("SECTOR_CLIFF_ES", -.075, [(216, 34), (211, 26), (195, 25), (180, 17, H)]),
        ("SECTOR_FAST_SWEEPERS", -.07, [(204, 16), (249, 23), (258, 32), (249, 44), (249, 60), (258, 68)]),
        ("SECTOR_MEDIUM_BENDS", -.06, [(275, 59), (283, 62), (296, 82), (304, 80), (308, 58)]),
        ("SECTOR_FINISH_SPRINT", -.05, [(316, 49), (323, 60), (328, 80)]),
    ]),
    "akagi_pass": (5804, .46, [
        ("SECTOR_FINISH_SPRINT", -.06, [(331, 65), (302, 97)]),
        ("SECTOR_FAST_SWEEPERS", -.08, [(297, 108), (299, 120), (308, 129)]),
        ("SECTOR_HAIRPINS_UPPER", -.09, [(316, 141, H), (305, 118), (311, 113), (338, 111), (358, 102, H), (349, 112), (354, 124), (334, 126, H), (349, 133), (351, 148, H), (337, 136, H)]),
        ("SECTOR_CLIMB", -.10, [(344, 160), (342, 175), (346, 190), (345, 209)]),
        ("SECTOR_MEDIUM_BENDS", -.085, [(358, 216), (346, 222), (322, 222), (311, 235), (308, 248), (299, 255), (296, 268)]),
        ("SECTOR_HAIRPINS", -.09, [(289, 277), (290, 300), (283, 315, H), (281, 295), (276, 283), (275, 264, H), (270, 292), (262, 302), (240, 302)]),
        ("SECTOR_CLIFF_ES", -.085, [(219, 315, H), (221, 290, H), (205, 301), (198, 312), (181, 340, H), (179, 318), (170, 303)]),
        ("SECTOR_CLIMB", -.10, [(160, 306), (158, 320), (150, 332), (147, 345), (134, 354), (129, 369), (119, 380)]),
        ("SECTOR_HAIRPINS_LAST", -.085, [(113, 393, H), (108, 374, H), (93, 398, H), (91, 379, H), (80, 402, H)]),
        ("SECTOR_START_STRAIGHT", -.05, [(70, 385), (55, 380), (30, 385)]),
    ]),
    "irohazaka": (5130, .42, [
        ("SECTOR_START_STRAIGHT", -.05, [(100, 402), (150, 325), (178, 283)]),
        ("SECTOR_FAST_SWEEPERS", -.075, [(196, 262), (225, 242), (243, 205), (243, 178), (275, 153), (290, 148)]),
        ("SECTOR_HAIRPINS_UPPER", -.09, [(312, 124), (338, 78, H), (323, 122), (313, 134), (308, 156), (288, 167, H), (318, 156), (324, 134), (337, 125)]),
        ("SECTOR_MEDIUM_BENDS", -.085, [(350, 108), (380, 97), (386, 85), (391, 58), (415, 47)]),
        ("SECTOR_HAIRPINS", -.10, [(430, 37, H), (404, 62), (403, 88, H), (414, 68), (440, 48), (495, 20, H), (468, 37), (440, 66, H), (468, 46), (505, 34), (528, 23, H), (490, 47), (466, 67, H), (490, 56), (535, 42), (550, 32, H), (505, 73), (464, 99, H), (492, 84), (510, 82), (556, 57, H)]),
        ("SECTOR_CLIFF_ES", -.09, [(537, 72), (515, 105), (497, 117), (484, 134), (512, 136), (532, 108), (538, 94), (571, 77)]),
        ("SECTOR_HAIRPINS", -.10, [(579, 47, H), (577, 76), (549, 104, H), (587, 88, H), (559, 119, H), (578, 105, H), (571, 145, H), (584, 116, H), (585, 140), (594, 160)]),
        ("SECTOR_FAST_SWEEPERS", -.085, [(560, 156, H), (578, 170), (603, 172), (645, 187), (662, 210)]),
        ("SECTOR_HAIRPINS_LAST", -.085, [(690, 215, H), (666, 222), (680, 232), (722, 211), (705, 170, H), (728, 201, H), (721, 160, H), (740, 210, H), (743, 160, H)]),
        ("SECTOR_FINISH_SPRINT", -.045, [(757, 200), (790, 204), (830, 222), (880, 222), (905, 235), (920, 255), (950, 270), (978, 308)]),
    ]),
    # Up over the crest and down again, twice as much straight as anything else.
    "myogi_pass": (5200, .44, [
        ("SECTOR_START_STRAIGHT", .015, [(0, 0), (36, 0)]),
        ("SECTOR_FAST_SWEEPERS", .04, [(58, -10), (76, -8), (100, -26)]),
        ("SECTOR_LONG_STRAIGHT", .05, [(150, -30), (164, -26)]),
        ("SECTOR_MEDIUM_BENDS", -.03, [(182, -40), (178, -58), (194, -70), (212, -64), (226, -78)]),
        ("SECTOR_LONG_STRAIGHT", -.045, [(222, -98), (246, -150)]),
        ("SECTOR_CLIFF_ES", .05, [(240, -170), (254, -184), (250, -200), (268, -214)]),
        ("SECTOR_LONG_STRAIGHT", .035, [(290, -210), (346, -226)]),
        ("SECTOR_HAIRPINS", -.055, [(372, -240, H), (340, -246), (326, -262), (332, -280, H), (350, -262)]),
        ("SECTOR_FAST_SWEEPERS", -.05, [(376, -266), (398, -284), (424, -282)]),
        ("SECTOR_FINISH_SPRINT", -.02, [(446, -296), (500, -300)]),
    ]),
    # Bend after bend, over two ridges; the road ends as high as it began.
    "usui_pass": (5600, .42, [
        ("SECTOR_START_STRAIGHT", .01, [(0, 0), (22, 0)]),
        ("SECTOR_CLIMB_BENDS", .10, [(34, -8), (32, -20), (46, -28), (58, -20), (70, -28), (68, -42), (80, -50), (94, -44), (104, -54), (100, -68)]),
        ("SECTOR_BLIND_CREST", -.065, [(112, -78), (128, -74), (138, -86), (152, -84)]),
        ("SECTOR_C121", -.07, [(162, -96), (152, -110, H), (172, -108), (186, -116), (194, -134, H), (198, -112), (212, -106), (222, -118), (238, -112)]),
        ("SECTOR_MEDIUM_BENDS", -.06, [(248, -122), (246, -136), (258, -146), (274, -138), (288, -146)]),
        ("SECTOR_CLIMB_BENDS", .10, [(290, -162), (304, -170), (318, -160), (332, -168), (330, -184), (344, -192), (360, -184), (372, -194)]),
        ("SECTOR_BLIND_CREST", -.065, [(370, -210), (384, -220), (400, -212), (414, -222)]),
        ("SECTOR_HAIRPINS", -.065, [(420, -244, H), (428, -218), (444, -214), (452, -236, H), (460, -210), (476, -206)]),
        ("SECTOR_MEDIUM_BENDS", -.05, [(486, -216), (502, -210), (512, -222), (528, -218)]),
        ("SECTOR_FINISH_SPRINT", -.01, [(540, -226), (580, -226)]),
    ]),
    # Ours: a road cut into the cliffs above the sea. Fast bends that open and close, a harbour of hairpins halfway.
    "shionari_cliffs": (6200, .42, [
        ("SECTOR_START_STRAIGHT", -.03, [(0, 0), (34, -10)]),
        ("SECTOR_FAST_SWEEPERS", -.05, [(62, -34), (96, -36), (126, -14), (134, 18), (120, 46)]),
        ("SECTOR_CLIFF_ES", -.06, [(124, 64), (110, 80), (116, 98), (100, 114), (104, 132)]),
        ("SECTOR_LONG_STRAIGHT", -.045, [(116, 150), (170, 182)]),
        ("SECTOR_HAIRPINS_UPPER", -.07, [(212, 190, H), (186, 208), (170, 236, H), (206, 226), (228, 232)]),
        ("SECTOR_BLIND_CREST", .03, [(250, 222), (262, 204), (284, 198)]),
        ("SECTOR_FAST_SWEEPERS", -.055, [(312, 206), (336, 236), (330, 272), (300, 296), (292, 328)]),
        ("SECTOR_MEDIUM_BENDS", -.055, [(302, 344), (296, 360), (310, 374), (306, 392), (322, 404)]),
        ("SECTOR_CLIFF_ES", -.06, [(342, 400), (354, 414), (374, 408), (388, 420)]),
        ("SECTOR_FINISH_SPRINT", -.025, [(416, 416), (470, 384)]),
    ]),
    # Ours: up the north side of a snowy ridge, along its top, and down into the woods.
    "shimonaki_pass": (5400, .42, [
        ("SECTOR_START_STRAIGHT", .03, [(0, 0), (4, -28)]),
        ("SECTOR_CLIMB_BENDS", .085, [(20, -42), (16, -60), (32, -74), (26, -94), (42, -106)]),
        ("SECTOR_HAIRPINS_UPPER", .075, [(74, -112, H), (46, -132), (28, -160, H), (62, -152), (88, -158)]),
        ("SECTOR_CLIMB", .085, [(110, -174), (158, -176)]),
        ("SECTOR_FAST_SWEEPERS", .01, [(188, -196), (222, -190), (240, -160), (268, -146)]),
        ("SECTOR_BLIND_CREST", -.05, [(290, -156), (308, -142), (328, -150), (346, -136)]),
        ("SECTOR_HAIRPINS", -.085, [(382, -132, H), (350, -112), (326, -86, H), (362, -88), (392, -72, H), (358, -56), (336, -28, H), (370, -34)]),
        ("SECTOR_MEDIUM_BENDS", -.07, [(388, -22), (384, -4), (400, 10), (394, 28), (408, 42)]),
        ("SECTOR_FINISH_SPRINT", -.03, [(404, 66), (372, 104)]),
    ]),
    # Shomaru: narrow and old, hardly a straight anywhere, bend after bend under the cedars. Drawn after its character.
    "shomaru_pass": (5000, .42, [
        ("SECTOR_START_STRAIGHT", -.035, [(0, 0), (24, 10)]),
        ("SECTOR_CLIFF_ES", -.065, [(38, 4), (50, 16), (66, 10), (76, 24), (92, 20)]),
        ("SECTOR_HAIRPINS_UPPER", -.075, [(126, 26, H), (96, 42), (70, 62, H), (100, 66), (136, 80, H), (108, 92)]),
        ("SECTOR_MEDIUM_BENDS", -.065, [(96, 104), (104, 118), (94, 132), (104, 146), (96, 160)]),
        ("SECTOR_BLIND_CREST", -.05, [(110, 172), (128, 166), (142, 176), (158, 170)]),
        ("SECTOR_HAIRPINS", -.08, [(196, 172, H), (170, 192), (146, 214, H), (178, 214), (212, 226, H), (184, 240)]),
        ("SECTOR_CLIFF_ES", -.065, [(170, 252), (176, 266), (162, 276), (166, 292), (150, 300)]),
        ("SECTOR_HAIRPINS_LAST", -.07, [(118, 318, H), (150, 326), (164, 338)]),
        ("SECTOR_MEDIUM_BENDS", -.055, [(182, 334), (192, 346), (208, 342), (220, 354)]),
        ("SECTOR_FINISH_SPRINT", -.03, [(240, 352), (270, 364)]),
    ]),
    # Tsubaki Line, Hakone down to the hot springs: open grassland on top, a long fall through the woods below.
    "tsubaki_line": (6400, .42, [
        ("SECTOR_START_STRAIGHT", -.03, [(0, 0), (40, -6)]),
        ("SECTOR_FAST_SWEEPERS", -.05, [(74, -24), (110, -20), (134, 6), (168, 14), (196, 0)]),
        ("SECTOR_LONG_STRAIGHT", -.06, [(222, 4), (270, 34)]),
        ("SECTOR_HAIRPINS_UPPER", -.075, [(300, 58, H), (268, 62), (240, 88, H), (276, 88), (304, 100)]),
        ("SECTOR_MEDIUM_BENDS", -.065, [(310, 116), (326, 124), (324, 142), (342, 150), (340, 168)]),
        ("SECTOR_FAST_SWEEPERS", -.07, [(322, 188), (292, 190), (266, 206), (238, 200), (212, 214)]),
        ("SECTOR_HAIRPINS", -.08, [(176, 208, H), (204, 236), (240, 246, H), (206, 256), (172, 262, H), (206, 280)]),
        ("SECTOR_CLIFF_ES", -.07, [(222, 276), (236, 288), (252, 282), (266, 296), (284, 292)]),
        ("SECTOR_BLIND_CREST", -.06, [(302, 304), (320, 298), (336, 310)]),
        ("SECTOR_FINISH_SPRINT", -.035, [(362, 312), (404, 330)]),
    ]),
}


def outline(sectors):
    pts, home, grades = [], [], []
    for i, (_, grade, part) in enumerate(sectors):
        for p in part:
            pts.append(p); home.append(i); grades.append(grade)
    return pts, home, grades


def build(sectors, scale):
    """The road as pieces [sector, length m, radius m, grade]."""
    pts, home, grades = outline(sectors)
    n = len(pts)
    edge = [(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]) for i in range(n - 1)]
    length = [math.hypot(*e) * scale for e in edge]
    head = [math.atan2(e[0], -e[1]) for e in edge]
    cut, bends, pins = [0.0] * n, [None] * n, 0
    for i in range(1, n - 1):
        turn = (head[i] - head[i - 1] + math.pi) % (2 * math.pi) - math.pi
        if len(pts[i]) > 2:
            # A hairpin always goes on turning the way the map shows, however the legs lie.
            radius = [13.5, 12.5, 15.0, 13.0, 14.0][pins % 5]
            pins += 1
            cut[i] = radius
        else:
            room = .42 * min(length[i - 1], length[i])
            radius = min(max(room / math.tan(max(abs(turn), .02) / 2), 17.0), 420.0)
            cut[i] = radius * math.tan(min(abs(turn), 2.4) / 2)
        if abs(turn) > .05:
            bends[i] = (max(8, round(radius * abs(turn))), math.copysign(radius, turn))
    out = []
    for i in range(n - 1):
        if bends[i]:
            size, radius = bends[i]
            out.append([home[i], size, radius, grades[i] * (.5 if abs(radius) < 25 else .85)])
        straight = round(length[i] - cut[i] - cut[i + 1])
        if straight > 3:
            out.append([home[i], straight, 0, grades[i]])
    return out


def walk(pieces):
    x = z = h = y = 0.0
    path = []
    for _, size, radius, grade in pieces:
        for _ in range(size):
            path.append((x, z, y))
            h += 1 / radius if radius else 0
            x += math.sin(h); z -= math.cos(h); y += grade
    return path


def fit(name):
    total, wear, sectors = ROADS[name]
    lo, hi = .5, 40.0
    for _ in range(40):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if sum(p[1] for p in build(sectors, mid)) < total else (lo, mid)
    pieces = build(sectors, lo)
    last = pieces[-1]
    last[1] += total - sum(p[1] for p in pieces)
    return total, wear, sectors, pieces


def check(name, path):
    """Two legs of the road must not touch: a hairpin needs its hillside."""
    bad, cells = [], {}
    for i, (x, z, y) in enumerate(path):
        if i % 4 == 0:
            cells.setdefault((int(x // 24), int(z // 24)), []).append(i)
    for (cx, cz), here in cells.items():
        near = [j for dx in (-1, 0, 1) for dz in (-1, 0, 1) for j in cells.get((cx + dx, cz + dz), [])]
        for i in here:
            for j in near:
                if j > i + 70:
                    d = math.hypot(path[i][0] - path[j][0], path[i][1] - path[j][1])
                    if d < 21:
                        bad.append((i, j, round(d)))
    bad.sort()
    seen, last = [], -99
    for b in bad:
        if b[0] > last + 40:
            seen.append(b)
        last = b[0]
    print("%-11s %d m, falls %.0f m, legs too close at %s" % (name, len(path), path[0][2] - path[-1][2], seen or "none"))


def write(name, total, wear, sectors, pieces):
    path = "resources/tracks/%s.tres" % name
    text = open(path).read()
    head = text[:text.index("[sub_resource")]
    tail = text[text.index("[resource]"):]
    blocks, at = [], 0
    for i, (kind, grade, _) in enumerate(sectors):
        size = sum(p[1] for p in pieces if p[0] == i)
        k = KINDS[kind]
        blocks.append('''[sub_resource type="Resource" id="Sector_%d"]
script = ExtResource("2_sector")
sector_index = %d
name_key = "%s"
start_distance_m = %.1f
end_distance_m = %.1f
curvature_type = %d
recommended_entry_speed_kmh = %.1f
road_width_m = %.1f
overtaking_window_score = %.2f
downhill_grade_slope = %.3f
surface_friction_mult = %.2f
gutter_side = %d
gutter_hook_grip_bonus = %.2f
has_blind_crest = %s
has_trackside_camera = true
''' % (i, i, kind, at, at + size, k[0], k[1], k[2], k[3], sum(p[1] * p[3] for p in pieces if p[0] == i) / size, k[4], k[5] if kind == DRAINED else 0, k[6] if kind == DRAINED else 0, "true" if k[7] else "false"))
        at += size
    head = re.sub(r"load_steps=\d+", "load_steps=%d" % (len(sectors) + 4), head)
    numbers = ", ".join("%d, %d, %s, %.3f" % (s, l, ("%.1f" % r).rstrip("0").rstrip("."), g) for s, l, r, g in pieces)
    tail = re.sub(r"total_length_m = .*", "total_length_m = %.1f" % total, tail)
    tail = re.sub(r"sectors = .*", 'sectors = Array[ExtResource("2_sector")]([%s])' % ", ".join('SubResource("Sector_%d")' % i for i in range(len(sectors))), tail)
    tail = re.sub(r"segments = .*", "segments = PackedVector4Array(%s)" % numbers, tail)
    if "tire_wear_mult" not in tail:
        tail = tail.replace("segments = ", "tire_wear_mult = 1\nsegments = ")
    tail = re.sub(r"tire_wear_mult = .*", "tire_wear_mult = %.2f" % wear, tail)
    open(path, "w").write(head + "\n".join(blocks) + "\n" + tail)


def main():
    args = sys.argv[1:]
    plot = args.pop(args.index("--plot") + 1) if "--plot" in args else None
    names = [a for a in args if not a.startswith("--")] or list(ROADS)
    drawn = []
    for name in names:
        total, wear, sectors, pieces = fit(name)
        path = walk(pieces)
        check(name, path)
        write(name, total, wear, sectors, pieces)
        drawn.append((name, path, pieces))
    if plot:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        fig, axes = plt.subplots(1, len(drawn), figsize=(8 * len(drawn), 8), squeeze=False)
        for ax, (name, path, pieces) in zip(axes[0], drawn):
            ax.plot([p[0] for p in path], [-p[1] for p in path], lw=1.6)
            for m in range(0, len(path), 250):
                ax.annotate(str(m), (path[m][0], -path[m][1]), fontsize=7, color="r")
            ax.set_aspect("equal"); ax.set_title("%s %d m" % (name, len(path)))
        fig.tight_layout(); fig.savefig(plot, dpi=70)


if __name__ == "__main__":
    main()
