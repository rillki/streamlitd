#!/usr/bin/env python3
"""Regenerate assets/icons/material/: the Material Symbols (Rounded, weight 400) icons that
`icon!":material/name:"` and the built-in icon set read at compile time.

Usage: tools/gen_icons.py <dir with the rounded/*.svg files of @material-symbols/svg-400>

Every icon is one <path> in the same 960-unit viewBox, so only the path data is kept, grouped
into one file per two-letter name prefix (`ho.txt`: "home <d>" lines). Few files keep dub's
up-to-date check fast (it looks at every file under the string import paths); small files keep
the compile-time lookup fast. Filled variants (`*-fill.svg`) are left out."""
import os
import re
import sys

src = sys.argv[1] if len(sys.argv) > 1 else None
if not src or not os.path.isdir(src):
    sys.exit(__doc__)
root = os.path.join(os.path.dirname(__file__), "..")
out_dir = os.path.join(root, "assets", "icons", "material")
os.makedirs(out_dir, exist_ok=True)
for f in os.listdir(out_dir):
    if f.endswith(".txt"):
        os.remove(os.path.join(out_dir, f))

shape = re.compile(r'^<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 -960 960 960"><path d="([^"]+)"/></svg>\s*$')
buckets = {}
count = 0
for f in sorted(os.listdir(src)):
    if not f.endswith(".svg") or f.endswith("-fill.svg"):
        continue
    name = f[:-4]
    if not re.fullmatch(r"[a-z0-9_]+", name):
        sys.exit("unexpected icon name: " + f)
    with open(os.path.join(src, f)) as fh:
        m = shape.match(fh.read())
    if not m:
        sys.exit("unexpected SVG shape: " + f)
    buckets.setdefault(name[:2], []).append("%s %s\n" % (name, m.group(1)))
    count += 1
for prefix, lines in buckets.items():
    with open(os.path.join(out_dir, prefix + ".txt"), "w", newline="\n") as out:
        out.writelines(lines)
print("%d icons in %d files" % (count, len(buckets)))
