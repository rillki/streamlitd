#!/usr/bin/env python3
"""Regenerate assets/fonts/: the few web fonts that design styles use (notebook, parchment, nature,
cyberpunk, synthwave, artdeco). They are embedded in the binary and served by the app, so these designs
look the same on every machine, offline included; a browser downloads a font only when the active
design uses it.

Usage: tools/gen_fonts.py <dir with the google/fonts files>
  Caveat.ttf (ofl/caveat/Caveat[wght].ttf), Alegreya.ttf (ofl/alegreya/Alegreya[wght].ttf),
  RussoOne-Regular.ttf (ofl/russoone), PoiretOne-Regular.ttf (ofl/poiretone)
and their OFL.txt saved as caveat-OFL.txt, alegreya-OFL.txt, russoone-OFL.txt, poiretone-OFL.txt.

Needs fontTools and brotli (pip install fonttools brotli). Each font is subset to Latin, Latin
Extended-A, Cyrillic (with Kazakh and the other Cyrillic Supplement letters) and common
punctuation, and saved as woff2; Alegreya keeps its weight axis (400-700), Caveat is pinned to 500."""
import os
import shutil
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

src = sys.argv[1] if len(sys.argv) > 1 else None
if not src or not os.path.isdir(src):
    sys.exit(__doc__)
root = os.path.join(os.path.dirname(__file__), "..")
out_dir = os.path.join(root, "assets", "fonts")
lic_dir = os.path.join(root, "assets", "vendor", "licenses")
os.makedirs(out_dir, exist_ok=True)

# (source file, output name, license file, weight: a number pins a variable font to that weight,
# a (min, max) range keeps the axis within it)
FONTS = [
    ("Caveat.ttf", "caveat.woff2", "caveat-OFL.txt", 500),  # one weight: the variable font is 3x the size
    ("Alegreya.ttf", "alegreya.woff2", "alegreya-OFL.txt", (400, 700)),
    ("RussoOne-Regular.ttf", "russo-one.woff2", "russoone-OFL.txt", None),
    ("PoiretOne-Regular.ttf", "poiret-one.woff2", "poiretone-OFL.txt", None),
]
UNICODES = (list(range(0x20, 0x7F)) + list(range(0xA0, 0x180)) + list(range(0x400, 0x530))
            + [0x2BB, 0x2BC, 0x2C6, 0x2DA, 0x2DC, 0x2013, 0x2014, 0x2018, 0x2019, 0x201A, 0x201C, 0x201D,
               0x201E, 0x2020, 0x2021, 0x2022, 0x2026, 0x2030, 0x2039, 0x203A, 0x20AC, 0x20B8, 0x20BD,
               0x2116, 0x2122, 0x2190, 0x2191, 0x2192, 0x2193, 0x2212, 0x2215, 0x2766])

for name, out, lic, wght in FONTS:
    font = TTFont(os.path.join(src, name))
    opts = subset.Options()
    opts.flavor = "woff2"
    opts.layout_features = ["kern", "liga", "calt", "locl", "mark", "mkmk", "ccmp"]
    opts.name_IDs = [0, 1, 2, 3, 4, 5, 6]  # keep the copyright and the font's names
    opts.notdef_outline = True
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=UNICODES)
    sub.subset(font)
    if "fvar" in font and wght is not None:
        font = instancer.instantiateVariableFont(font, {"wght": wght})
    path = os.path.join(out_dir, out)
    font.flavor = "woff2"
    font.save(path)
    shutil.copy(os.path.join(src, lic), os.path.join(lic_dir, lic))
    print("%s: %d bytes" % (out, os.path.getsize(path)))
