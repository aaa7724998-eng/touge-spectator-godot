#!/usr/bin/env python3
"""Draws the drivers: assets/drivers/<driver_id>.svg, a bust each, ink and flat colours like the cars in the panels.
Our own drawings: hair, eyes and clothes tell who it is. Never trace a page of a real comic.
usage: draw_drivers.py [driver ...]     then re-import"""
import math, os, sys

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets/drivers")
INK = "#0b0b12"
CX = 292            # middle of the face: it looks a little to the left


def path(points, close=True):
    """Corner to corner. A point is (x, y) or (x, y, bulge): how far the line to it swings out to its left."""
    d = "M%g %g" % points[0][:2]
    run = points[1:] + ([points[0]] if close else [])
    last = points[0]
    for p in run:
        bulge = p[2] if len(p) > 2 else 0
        dx, dy = p[0] - last[0], p[1] - last[1]
        long = math.hypot(dx, dy) or 1
        mx, my = (last[0] + p[0]) / 2 + dy / long * bulge, (last[1] + p[1]) / 2 - dx / long * bulge
        d += " Q%.1f %.1f %.1f %.1f" % (mx, my, p[0], p[1])
        last = p
    return d + ("Z" if close else "")


def shape(points, fill, width=6, extra=""):
    return '<path d="%s" fill="%s" stroke="%s" stroke-width="%g" stroke-linejoin="round" %s/>' % (path(points), fill, INK, width, extra)


def stroke(points, width=5, color=INK):
    return '<path d="%s" fill="none" stroke="%s" stroke-width="%g" stroke-linecap="round" stroke-linejoin="round"/>' % (path(points, False), color, width)


def tone(color, k):
    c = [int(color[i:i + 2], 16) for i in (1, 3, 5)]
    c = [max(0, min(255, round(v * k if k <= 1 else v + (255 - v) * (k - 1)))) for v in c]
    return "#%02x%02x%02x" % tuple(c)


def eye(x, side, d):
    """side -1: the eye on the left of the picture."""
    wide, high, tilt = d.get("eye_w", 31), d.get("eye_h", 15), d.get("eye_tilt", 5)
    y = 316
    inner, outer = (x - side * wide, y + tilt * .6), (x + side * wide, y - tilt)
    lid = d.get("lid", 0.0)      # how sleepy: the upper lid hangs over the iris
    top = high * (1 - lid)
    up = -1 if side > 0 else 1
    ball = path([inner, outer + (up * -top * 1.7,), inner + (up * -high * 1.1,)])
    name = "e%d" % (1 if side > 0 else 0)
    r = d.get("iris", 14)
    ix = x - 4
    out = '<clipPath id="%s"><path d="%s"/></clipPath><path d="%s" fill="#fbfaf4"/>' % (name, ball, ball)
    out += '<g clip-path="url(#%s)"><ellipse cx="%g" cy="%g" rx="%g" ry="%g" fill="%s" stroke="%s" stroke-width="4"/>' % (name, ix, y - 2, r, r * 1.15, d["eyes"], INK)
    out += '<circle cx="%g" cy="%g" r="%g" fill="%s"/><circle cx="%g" cy="%g" r="4.2" fill="#fff"/></g>' % (ix, y - 1, r * .48, INK, ix - 5, y - 7)
    out += stroke([inner, outer + (up * -top * 1.7,)], d.get("lash", 8))
    out += stroke([(x - side * wide * .3, y + high * .62), (outer[0] - side * 3, outer[1] + 7, up * high * .4)], 3)
    if d.get("lashes"):
        out += stroke([outer, (outer[0] + side * 11, outer[1] - 7)], 6) + stroke([(outer[0] - side * 5, outer[1] - 4), (outer[0] + side * 5, outer[1] - 14)], 4)
    out += stroke([(x - side * wide * .7, y - top - 7 + tilt * .4), (x + side * wide * .8, y - top - 8 - tilt * .7, up * -top * .55)], 2.5)
    # brow
    b, bt, lift = d.get("brow", 9), d.get("brow_tilt", 6), d.get("brow_up", 31)
    a, z = (x - side * wide * 1.05, y - lift + bt), (x + side * wide * 1.15, y - lift - bt * .7)
    out += '<path d="%s" fill="%s" stroke="%s" stroke-width="2.5" stroke-linejoin="round"/>' % (path([(a[0], a[1] - b * .5), z + (up * -9,), (a[0], a[1] + b * .6, up * 6)]), d.get("brow_color", tone(d["hair"], .6)), INK)
    return out


def face(d):
    jaw, chin = d.get("jaw", 0), d.get("chin", 466)
    skin = d.get("skin", "#f3cfa9")
    dark = tone(skin, .78)
    out = [shape([(252, 400), (246, 520), (300, 575, -20), (356, 520, -20), (352, 400)], dark)]
    out += d["body"]
    # ears
    for s in (-1, 1):
        x = 300 + s * 106
        out.append(shape([(x, 292), (x + s * 22, 296, s * 10), (x + s * 10, 352, s * 8), (x - s * 8, 362)], skin, 5))
        out.append(stroke([(x + s * 4, 306), (x + s * 9, 340, s * 6)], 3))
    line = [(190, 240), (200, 345, -4), (228 - jaw, 414, -4), (CX - 18 - jaw * .4, chin, -7), (CX + 20 + jaw * .4, chin, -3), (372 + jaw, 414, -7), (404, 345, -4), (410, 240, -4), (300, 130, -60), (190, 240, -60)]
    out.append(shape(line, skin))
    out.append('<clipPath id="face"><path d="%s"/></clipPath>' % path(line))
    # shadow: under the hair and down the right cheek
    out.append('<g clip-path="url(#face)"><path d="%s" fill="%s"/>' % (path([(420, 220), (420, 480), (330, 480), (366, 410, 6), (380, 330, 6), (372, 262)]), dark))
    if "fringe_shade" in d:
        out.append('<path d="%s" fill="%s"/>' % (path(d["fringe_shade"]), dark))
    out.append("</g>")
    ex = d.get("eye_gap", 49)
    out += [eye(CX - ex, -1, d), eye(CX + ex + 6, 1, d)]
    # nose
    n = d.get("nose", 1.0)
    out.append(stroke([(CX - 4, 334), (CX - 17 * n, 372, 3), (CX - 3, 379, -4)], 4.5))
    out.append('<path d="%s" fill="%s"/>' % (path([(CX - 2, 346), (CX + 14, 375), (CX - 6, 377)]), dark))
    # mouth
    out.append(d.get("mouth") or stroke([(CX - 27, 416), (CX + 24, 414, 3)], 5))
    out.append(stroke([(CX - 9, 431), (CX + 10, 431, -2)], 3))
    return out


def smirk(side=1, teeth=False):
    if teeth:
        p = [(CX - 32, 412), (CX + 34, 402, -10), (CX + 20, 426, 6), (CX - 14, 428, 4)]
        return shape(p, "#fbfaf4", 5) + stroke([(CX - 24, 418), (CX + 30, 412, -5)], 2.5)
    return stroke([(CX - 26 * side, 418), (CX + 8 * side, 416, 2 * side), (CX + 33 * side, 403, -4 * side)], 5.5)


def jacket(main, inner, collar=None, stripe=None, high=False, zipped=False, neck="#bda283"):
    """Shoulders, what is worn underneath, lapels."""
    collar = collar or tone(main, 1.25)
    out = [shape([(18, 730), (44, 600, 14), (118, 548, 12), (250, 508), (350, 508), (482, 548), (556, 600, 12), (582, 730, 14)], main, 7)]
    out.append(shape([(240, 494), (300, 580), (362, 494)], neck, 0))
    out.append(shape([(246, 506), (218, 730), (382, 730), (354, 506), (300, 566, -24), (246, 506, -24)], inner, 5))
    if high:
        out.append(shape([(238, 488), (232, 548, 5), (296, 610), (364, 548), (360, 488), (350, 540, -4), (297, 572, -8), (250, 540, -8)], collar, 6))
    out.append(shape([(248, 498), (188, 540, 6), (204, 612), (262, 730), (236, 730), (158, 600), (170, 532)], collar, 6) if not zipped else shape([(244, 494), (190, 536, 6), (214, 600), (296, 618), (252, 540)], collar, 6))
    out.append(shape([(352, 498), (412, 540, -6), (396, 612), (338, 730), (366, 730), (442, 600), (430, 532)], collar, 6) if not zipped else shape([(356, 494), (410, 536, -6), (388, 600), (304, 618), (348, 540)], collar, 6))
    if zipped:
        out.append(shape([(214, 602), (298, 620), (388, 602), (402, 730), (200, 730)], main, 0) + stroke([(299, 620), (299, 730)], 5))
    if stripe:
        for s in (-1, 1):
            out.append('<path d="%s" fill="%s" stroke="%s" stroke-width="4"/>' % (path([(300 + s * 188, 552), (300 + s * 214, 566), (300 + s * 196, 730), (300 + s * 160, 730)]), stripe, INK))
    out += [stroke([(92, 640), (110, 730, 4)], 5), stroke([(508, 640), (490, 730, -4)], 5)]
    return out


def shine(points, d, k=1.4):
    return '<path d="%s" fill="%s"/>' % (path(points), tone(d["hair"], k))


DRIVERS = {}


def driver(name, **d):
    d["name"] = name
    DRIVERS[name] = d


# --- Who is who --------------------------------------------------------------------------------------------

driver("fujiwara", hair="#7a5232", eyes="#6d4b2c", lid=.42, eye_h=16, eye_tilt=1, brow=7, brow_tilt=0, brow_up=36, iris=15,
       body=jacket("#4f79b8", "#f6f4ee", "#6c95cf"),
       fringe_shade=[(180, 200), (180, 290), (232, 268), (262, 302), (296, 270), (330, 300), (366, 264), (420, 290), (420, 200)],
       back=[(176, 380), (156, 300, 6), (164, 190, 16), (238, 104, 22), (346, 98, 20), (432, 172, 22), (446, 300, 14), (424, 382, 6), (300, 330)],
       front=[(178, 372), (164, 270, 8), (178, 172, 14), (206, 128, 6), (196, 104), (252, 98, 10), (284, 66), (312, 86), (352, 72, 6), (364, 98), (412, 116, 8), (408, 142), (452, 182, 8), (434, 204), (440, 274, 6), (424, 374, 8), (404, 296, -6), (398, 246), (380, 292, 8), (352, 226), (334, 296, 10), (306, 224), (276, 306, 12), (254, 226), (226, 292, 10), (210, 240), (200, 300, 6)],
       shine=[(214, 178), (262, 134, 10), (330, 128, 6), (290, 150, -4), (240, 192, -8)])

driver("nakazato", hair="#23232c", eyes="#2c2a30", eye_tilt=9, eye_h=13, iris=11, brow=15, brow_tilt=11, brow_up=27, jaw=9, skin="#e8bd92",
       body=jacket("#26262e", "#d9d6cc", "#3a3a46", high=False), mouth=stroke([(CX - 30, 420), (CX, 413, 2), (CX + 28, 419, 2)], 6),
       back=[(188, 330), (170, 240, 6), (190, 130, 16), (290, 78, 18), (396, 116, 18), (430, 230, 16), (412, 330, 6), (300, 260)],
       front=[(190, 336), (176, 236, 6), (194, 142, 12), (262, 84, 12), (330, 72, 8), (400, 116, 12), (426, 220, 12), (410, 336, 6), (404, 262), (388, 208, 5), (344, 186, 4), (306, 190), (270, 262, 14), (262, 198, -8), (222, 206, 6), (200, 260, 4)],
       shine=[(222, 160), (276, 112, 8), (352, 108, 8), (300, 126, -4), (244, 176, -6)],
       lines=[[(300, 184), (322, 88, -8)], [(344, 182), (372, 108, -6)], [(262, 196), (254, 104, 8)]])

driver("shingo", hair="#5a3324", eyes="#5e2f22", eye_tilt=10, eye_h=11, iris=10, lid=.1, brow=6, brow_tilt=9, brow_up=27, chin=474, jaw=-6, mouth=smirk(1, True),
       body=jacket("#8f1f2a", "#1c1c22", "#b4313c"),
       fringe_shade=[(180, 200), (180, 330), (222, 320), (262, 230), (296, 200), (330, 230), (376, 320), (420, 330), (420, 200)],
       back=[(182, 410), (156, 300, 6), (176, 170, 16), (250, 112, 16), (346, 110, 12), (424, 170, 16), (446, 300, 16), (420, 410, 6), (300, 340)],
       front=[(196, 404), (164, 316, 8), (176, 186, 14), (244, 118, 16), (296, 126, 6), (352, 112, 6), (424, 184, 16), (438, 316, 14), (408, 404, 8), (404, 330, -4), (384, 262, -10), (340, 206, -10), (296, 134, -8), (258, 206, -8), (214, 262, -10), (200, 330, -10)],
       shine=[(196, 218), (242, 150, 10), (274, 146), (230, 206, -8), (204, 260, -4)],
       lines=[[(296, 134), (232, 232, 14)], [(296, 134), (366, 232, -14)]])

driver("kogashiwa", hair="#1f2430", eyes="#2b4a78", eye_tilt=7, eye_h=15, iris=13, brow=10, brow_tilt=8,
       body=jacket("#1f58b0", "#f2f2ee", "#f2f2ee", stripe="#f2f2ee", zipped=True),
       fringe_shade=[(180, 190), (180, 262), (240, 252), (300, 262), (360, 250), (420, 262), (420, 190)],
       back=[(184, 330), (166, 240, 6), (196, 140, 14), (300, 92, 18), (406, 140, 18), (434, 240, 14), (416, 330, 6), (300, 260)],
       front=[(186, 340), (168, 262, 5), (148, 212), (178, 198), (166, 146), (212, 148), (218, 92), (262, 118), (296, 66), (324, 112), (372, 80), (380, 130), (430, 134), (418, 184), (452, 214), (430, 262), (414, 340, 5), (404, 262), (382, 226), (360, 266, 4), (338, 220), (310, 270, 6), (290, 222), (256, 262, 6), (240, 218), (210, 252, 4), (198, 270)],
       shine=[(224, 170), (260, 138, 4), (284, 132), (250, 176, -4)])

driver("ryosuke", hair="#2a3148", eyes="#33466e", eye_tilt=7, eye_h=12, iris=12, lid=.12, brow=8, brow_tilt=6, brow_up=28, chin=474, jaw=-5, nose=1.15, skin="#f6d8b8",
       body=jacket("#2b3350", "#fbfaf6", "#fbfaf6"),
       fringe_shade=[(180, 180), (180, 330), (214, 300), (250, 270), (340, 226), (392, 290), (420, 330), (420, 180)],
       back=[(184, 372), (164, 280, 6), (178, 170, 14), (256, 108, 14), (356, 104, 12), (430, 180, 18), (440, 290, 12), (418, 372, 6), (300, 320)],
       front=[(192, 366), (168, 276, 8), (180, 176, 12), (240, 112, 14), (330, 88, 12), (412, 142, 16), (440, 250, 14), (412, 372, 10), (406, 300, -4), (384, 244, -8), (344, 166, -12), (318, 232, 8), (272, 280, 12), (286, 226, -4), (244, 276, 8), (212, 300, 6), (224, 256, -4), (200, 300, 4)],
       shine=[(208, 206), (254, 142, 10), (322, 118, 6), (270, 162, -6), (222, 226, -6)],
       lines=[[(344, 166), (282, 226, 12)], [(344, 166), (392, 244, -10)], [(344, 166), (238, 226, 26)]])

driver("keisuke", hair="#e9b53a", eyes="#7a5a20", eye_tilt=10, eye_h=14, iris=12, brow=10, brow_tilt=12, brow_up=27, mouth=smirk(-1), brow_color="#8a6418",
       body=jacket("#d8a015", "#1c1c22", "#1c1c22", stripe="#1c1c22"),
       fringe_shade=[(180, 180), (180, 250), (250, 236), (300, 248), (350, 234), (420, 250), (420, 180)],
       back=[(186, 330), (164, 240, 6), (190, 130, 14), (300, 84, 18), (410, 130, 18), (438, 240, 14), (414, 330, 6), (300, 260)],
       front=[(188, 342), (170, 268, 5), (132, 236), (166, 206), (130, 148), (184, 146), (172, 74), (236, 98), (258, 26), (300, 82), (352, 18), (362, 88), (430, 62), (416, 132), (474, 142), (436, 200), (468, 240), (430, 268), (412, 342, 5), (404, 262), (390, 212), (366, 246, 4), (346, 200), (318, 254, 6), (296, 200), (262, 240, 6), (244, 202), (212, 244, 4), (200, 262)],
       shine=[(206, 176), (232, 122, 4), (270, 104), (290, 150, 4), (250, 140, -4), (228, 190, -4)],
       lines=[[(258, 60), (268, 150, -6)], [(346, 60), (330, 150, 6)], [(406, 96), (372, 170, 6)]])

driver("kyoichi", hair="#b9713a", eyes="#4a3a2c", eye_tilt=5, eye_h=11, iris=10, lid=.12, brow=12, brow_tilt=8, brow_up=25, jaw=12, chin=470, skin="#dfae80",
       body=jacket("#1d1d23", "#1d1d23", "#33333d"), mouth=stroke([(CX - 30, 418), (CX + 28, 418, -2)], 6.5),
       back=[(184, 360), (166, 290, 6), (178, 200, 8), (300, 150), (424, 200), (436, 290, 8), (418, 360, 6), (300, 300)],
       front=[(190, 362), (172, 300, 5), (176, 232), (424, 232), (430, 300), (412, 362, 5), (404, 282), (374, 250), (300, 246), (226, 250), (198, 282)],
       over=[shape([(170, 246), (176, 150, 16), (250, 92, 14), (350, 92, 10), (424, 150, 14), (432, 246, 16), (300, 226, -10)], "#f4f1e8", 7),
             '<path d="%s" fill="#cfcabc"/>' % path([(400, 236), (428, 238), (420, 160, -12), (372, 106, -10), (396, 170, 10)]),
             stroke([(180, 214), (300, 194, 8), (424, 214, 8)], 4), stroke([(232, 112), (222, 196, -8)], 3.5), stroke([(340, 100), (352, 190, 8)], 3.5),
             shape([(428, 214), (488, 236, 8), (506, 300, 6), (470, 276), (452, 312, 6), (430, 246)], "#f4f1e8", 6)])

driver("kiyoji", hair="#3a2430", eyes="#3a2a2a", eye_tilt=13, eye_h=11, iris=9, brow=6, brow_tilt=14, brow_up=24, jaw=4, chin=480, nose=1.3, skin="#e6bb92", mouth=stroke([(CX - 30, 424), (CX - 4, 412, 2), (CX + 30, 418, 2)], 6),
       body=jacket("#8b8f78", "#26262c", "#a9ad94", high=True),
       back=[(206, 420), (172, 350, 8), (168, 220, 10), (220, 110, 14), (340, 82, 14), (430, 160, 18), (434, 350, 8), (396, 420, 8), (300, 330)],
       front=[(190, 340), (172, 240, 6), (196, 142, 12), (260, 90, 12), (340, 78, 8), (410, 130, 14), (432, 240, 12), (412, 340, 6), (406, 250), (380, 186, 6), (300, 222, -10), (222, 186, -10), (198, 250, 6)],
       shine=[(214, 172), (268, 118, 8), (346, 110, 6), (290, 134, -4), (238, 184, -6)],
       lines=[[(300, 218), (296, 90, 3)], [(258, 206), (240, 118, 8)], [(344, 206), (360, 108, -8)], [(222, 188), (206, 158, 3)], [(382, 188), (402, 150, -3)]],
       extra=[stroke([(CX - 52, 366), (CX - 44, 396, 5)], 3.5), stroke([(CX + 60, 366), (CX + 54, 396, -5)], 3.5)])

driver("nagisa", hair="#2f8f8a", eyes="#1f7f86", eye_w=32, eye_h=19, iris=17, eye_tilt=3, brow=6, brow_tilt=2, brow_up=38, jaw=-10, chin=456, lashes=True, nose=.75, skin="#f0c79f", mouth=smirk(1),
       body=jacket("#f3efe4", "#2f6f8f", "#f3efe4", high=True),
       fringe_shade=[(180, 200), (180, 300), (230, 280), (280, 262), (340, 284), (420, 300), (420, 200)],
       back=[(176, 440), (146, 340, 10), (158, 190, 16), (246, 106, 18), (356, 106, 14), (440, 190, 18), (456, 340, 16), (424, 440, 10), (300, 360)],
       front=[(186, 432), (152, 350, 12), (166, 200, 14), (240, 112, 16), (340, 100, 14), (430, 184, 18), (448, 350, 14), (414, 432, 12), (402, 350, -8), (396, 262, -6), (356, 284, 8), (330, 222, -8), (300, 270, 8), (252, 292, 8), (262, 232, -6), (214, 296, 10), (200, 350, 4)],
       shine=[(196, 214), (240, 146, 10), (318, 126, 6), (260, 164, -6), (212, 236, -6)])

driver("reiji", hair="#7b46a8", eyes="#8a4fc0", eye_tilt=9, eye_h=13, iris=12, lid=.2, brow=6, brow_tilt=7, chin=476, jaw=-7, skin="#f6dcc4", mouth=smirk(-1),
       body=jacket("#1a1820", "#5a2f80", "#2f2a3a"),
       fringe_shade=[(180, 200), (180, 300), (240, 270), (290, 240), (330, 330), (400, 390), (420, 200)],
       back=[(150, 560), (142, 400, 10), (156, 190, 16), (246, 98, 18), (360, 98, 14), (446, 190, 18), (462, 400, 12), (452, 560, 10), (380, 480), (300, 380), (220, 480)],
       front=[(178, 470), (156, 340, 10), (168, 190, 14), (236, 108, 16), (336, 92, 12), (430, 170, 18), (450, 340, 14), (424, 470, 10), (404, 396, -4), (376, 404, 6), (318, 316, 18), (276, 176, 16), (250, 240, 10), (214, 300, 10), (202, 360, 4)],
       shine=[(200, 212), (240, 146, 10), (270, 140), (232, 204, -6), (208, 262, -4)],
       lines=[[(276, 176), (388, 380, -30)], [(276, 176), (404, 340, -40)], [(170, 380), (182, 440, -3)]])

driver("toma", hair="#8fa9bf", eyes="#5d86a8", eye_tilt=3, eye_h=13, iris=12, lid=.18, brow=9, brow_tilt=3, brow_up=29, jaw=4, skin="#f3d5b8", brow_color="#6b8296",
       body=jacket("#2b3f63", "#c8d2dc", "#3f588a", zipped=True) + [shape([(212, 470), (204, 540, 6), (300, 584, -14), (398, 540, -14), (390, 470, 6), (300, 520, 18)], "#c23a3a", 6), shape([(330, 550), (380, 540), (396, 668), (340, 676)], "#c23a3a", 6), stroke([(214, 506), (300, 552, -14), (392, 506, -14)], 3.5)],
       back=[(182, 380), (164, 300, 6), (178, 200, 8), (300, 150), (424, 200), (438, 300, 8), (420, 380, 6), (300, 300)],
       front=[(188, 380), (166, 300, 6), (174, 232), (426, 232), (434, 300), (414, 380, 6), (404, 300), (384, 292), (366, 256), (338, 296, 5), (314, 254), (280, 300, 6), (258, 256), (226, 292, 5), (212, 262), (200, 310)],
       over=[shape([(172, 214), (186, 120, 18), (262, 62, 14), (342, 62, 8), (416, 120, 14), (430, 214, 18)], "#3d5f93", 7),
             shape([(162, 210), (300, 190, 10), (440, 210, 10), (440, 258), (300, 240, -10), (162, 258, -10)], "#e9edf2", 7)]
            + [stroke([(x, 203 - abs(x - 300) * -.05), (x, 246 + abs(x - 300) * .08)], 3) for x in range(190, 430, 24)]
            + ['<circle cx="302" cy="56" r="26" fill="#e9edf2" stroke="%s" stroke-width="6"/>' % INK])

driver("sayo", hair="#2b2030", eyes="#7a2f46", eye_w=31, eye_h=15, iris=14, eye_tilt=6, lid=.1, brow=6, brow_tilt=4, brow_up=34, jaw=-10, chin=458, lashes=True, nose=.8, skin="#f7dcc2",
       body=jacket("#e8e4e0", "#c04a63", "#fbfaf6"),
       fringe_shade=[(180, 200), (180, 300), (240, 268), (300, 252), (360, 268), (420, 300), (420, 200)],
       back=[(196, 380), (160, 300, 8), (170, 180, 14), (250, 106, 16), (354, 106, 12), (432, 180, 16), (470, 250), (540, 300, 16), (520, 470, 20), (478, 540, 8), (486, 420, -10), (440, 330, -8), (404, 380), (300, 320)],
       front=[(196, 396), (166, 300, 8), (176, 190, 12), (246, 110, 14), (346, 104, 12), (422, 180, 16), (434, 300, 10), (408, 396, 8), (402, 296, -4), (384, 266), (346, 276, 6), (320, 168, -14), (292, 278, 14), (236, 276, 6), (212, 262), (200, 300)],
       shine=[(200, 200), (248, 142, 10), (318, 130, 6), (264, 160, -6), (216, 222, -6)],
       extra=['<g fill="none" stroke="%s" stroke-width="6"><rect x="%g" y="294" width="82" height="46" rx="14"/><rect x="%g" y="294" width="82" height="46" rx="14"/><path d="M%g 310h16M%g 306L196 298M%g 306L404 298"/></g>' % (INK, CX - 90, CX + 14, CX - 5, CX - 90, CX + 96)])

driver("mako", hair="#4a2f2a", eyes="#6b3f2a", eye_w=33, eye_h=19, iris=17, eye_tilt=4, brow=6, brow_tilt=2, brow_up=37, jaw=-10, chin=456, lashes=True, nose=.75, skin="#f7dabd",
       body=jacket("#2456b8", "#f6f4ee", "#f2c12e", stripe="#f2c12e", zipped=True), mouth=stroke([(CX - 20, 413), (CX + 19, 411, -5)], 5),
       fringe_shade=[(180, 200), (180, 300), (240, 286), (300, 276), (360, 286), (420, 300), (420, 200)],
       back=[(150, 600), (142, 420, 6), (156, 190, 16), (246, 102, 18), (356, 102, 14), (442, 190, 18), (458, 420, 12), (452, 600, 6), (392, 560), (300, 400), (206, 560)],
       front=[(184, 500), (154, 360, 8), (166, 200, 14), (240, 110, 16), (346, 102, 12), (432, 190, 18), (448, 360, 12), (416, 500, 8), (404, 370, -2), (398, 262, -4), (376, 288, 5), (352, 228), (334, 286, 6), (306, 226), (278, 290, 6), (254, 230), (230, 290, 6), (208, 258), (200, 370, 4)],
       shine=[(188, 220), (236, 146, 12), (336, 130, 8), (262, 164, -6), (206, 240, -8)],
       lines=[[(172, 380), (188, 460, -3)], [(430, 380), (416, 460, 3)]])

driver("wataru", hair="#94612f", eyes="#4c5a2c", eye_tilt=8, eye_h=14, iris=12, brow=12, brow_tilt=9, brow_up=28, jaw=7, chin=470, skin="#e3b487", mouth=smirk(1, True),
       body=jacket("#3d6b45", "#e9e4d4", "#558a5f"),
       fringe_shade=[(180, 190), (180, 270), (240, 246), (300, 256), (360, 244), (420, 270), (420, 190)],
       back=[(184, 340), (164, 240, 6), (190, 140, 14), (300, 92, 18), (410, 140, 18), (436, 240, 14), (416, 340, 6), (300, 260)],
       front=[(188, 352), (166, 280, 6), (146, 224, 4), (170, 190), (164, 128, 6), (216, 118), (246, 68, 6), (290, 92), (342, 60, 6), (366, 104), (422, 106, 6), (424, 168), (456, 214, 6), (434, 280, 4), (412, 352, 6), (404, 276), (394, 224), (352, 252, 8), (346, 212), (300, 256, 8), (286, 212), (240, 248, 8), (232, 214), (204, 256, 5)],
       shine=[(212, 176), (244, 132, 6), (284, 122), (250, 170, -4)],
       extra=[shape([(CX - 13, 446), (CX + 14, 446, 3), (CX + 8, 464, 3), (CX - 8, 464)], "#94612f", 2.5)])


def draw(d):
    out = [shape(d["back"], tone(d["hair"], .55))] + face(d)
    out += d.get("extra", [])
    out.append(shape(d["front"], d["hair"]))
    if "shine" in d:
        out.append(shine(d["shine"], d))
    out += [stroke(l, 3.5) for l in d.get("lines", [])]
    out += d.get("over", [])
    return '<svg xmlns="http://www.w3.org/2000/svg" width="750" height="900" viewBox="0 0 600 720">%s</svg>\n' % "".join(out)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name in sys.argv[1:] or DRIVERS:
        open("%s/%s.svg" % (OUT, name), "w").write(draw(DRIVERS[name]))
