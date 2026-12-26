#!/usr/bin/env python3
"""Cuts the fonts down to the characters the game shows. Run after adding text (needs npm, fonttools, brotli):
     python3 tools/make_fonts.py
Titles: Dela Gothic One; what it lacks comes from Noto Sans TC Black. Text: Noto Sans TC, regular and bold.
All of them are under the SIL Open Font License."""
import csv, glob, io, os, subprocess, tarfile, tempfile
from fontTools import subset
from fontTools.merge import Merger
from fontTools.ttLib import TTFont

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = HERE + "/assets/fonts/"
ALWAYS = "".join(map(chr, range(32, 127))) + "　、。，：；！？「」『』（）〈〉《》【】…—─～·・●○▲▼◀▶★☆※→←↑↓×°％％／｜"
SOUNDS = "ガシャッギズルザゴオバアュンヴォコ"


def wanted():
    with open(HERE + "/localization/touge_strings.csv", encoding="utf-8") as f:
        text = "".join("".join(row[1:]) for row in csv.reader(f))
    return {ord(c) for c in text + ALWAYS + SOUNDS if c not in "\n\r"}


def collect(package, weight, chars, work):
    """The pieces of the web font that hold these characters, cut down and joined."""
    found = glob.glob(f"{work}/fontsource-{package}-*.tgz")
    if not found:
        subprocess.run(["npm", "pack", f"@fontsource/{package}", "--silent"], cwd=work, check=True, stdout=subprocess.DEVNULL)
        found = glob.glob(f"{work}/fontsource-{package}-*.tgz")
    left, pieces = set(chars), []
    with tarfile.open(found[0]) as tar:
        for member in tar.getmembers():
            if not member.name.endswith(f"-{weight}-normal.woff2"):
                continue
            font = TTFont(io.BytesIO(tar.extractfile(member).read()))
            here = left & set(font.getBestCmap())
            if not here:
                continue
            left -= here
            options = subset.Options()
            options.layout_features = []
            options.drop_tables += ["GSUB", "GPOS", "GDEF", "BASE", "vhea", "vmtx", "VORG", "STAT", "gasp", "DSIG"]
            options.hinting = False
            cutter = subset.Subsetter(options)
            cutter.populate(unicodes=here)
            cutter.subset(font)
            font.flavor = None
            pieces.append(f"{work}/{package}-{weight}-{len(pieces)}.ttf")
            font.save(pieces[-1])
    return pieces, left


def write(name, pieces):
    Merger().merge(pieces).save(OUT + name)
    print(name, os.path.getsize(OUT + name) // 1024, "kB")


if __name__ == "__main__":
    work = os.environ.get("FONT_CACHE") or tempfile.mkdtemp()
    chars = wanted()
    pieces, missing = collect("dela-gothic-one", 400, chars, work)
    write("DelaGothicOne-Subset.ttf", pieces)
    pieces, lost = collect("noto-sans-tc", 900, missing, work)
    write("NotoSansTC-Black-Subset.ttf", pieces)
    have = set(TTFont(OUT + "NotoSansTC-Bold.otf").getBestCmap()) & set(TTFont(OUT + "NotoSansTC-Regular.otf").getBestCmap())
    extra, _ = collect("noto-sans-tc", 700, {c for c in chars if c > 126 and c not in have}, work)     # what the text fonts lack
    if extra:
        write("NotoSansTC-Extra.ttf", extra)
    print("titles lack:", "".join(map(chr, sorted(lost))) or "nothing")
