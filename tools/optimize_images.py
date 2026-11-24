#!/usr/bin/env python3
"""Shrink docs/images/*.png and build the theme contact sheets (needs Pillow)."""
import glob, os
from PIL import Image

root = os.path.join(os.path.dirname(__file__), "..", "docs", "images")
designs = ["streamlit", "terminal", "retro", "win95", "xp", "brutalist", "material", "glass",
           "nature", "cosmos", "blueprint", "notebook", "cyberpunk", "undersea", "synthwave", "parchment", "artdeco"]
schemes = ["streamlit", "minimal", "ocean", "forest", "sunset", "finance", "solarized", "paper"]

# contact sheets, light and dark, for design styles (6 columns) and color schemes (4 columns)
for prefix, names, cols in (("design", designs, 6), ("scheme", schemes, 4)):
    for mode in ("light", "dark"):
        files = [os.path.join(root, f"{prefix}-{n}-{mode}.png") for n in names]
        if all(os.path.exists(f) for f in files):
            w, h = 480, 300
            rows = (len(files) + cols - 1) // cols
            sheet = Image.new("RGB", (w * cols, h * rows), "white")
            for i, f in enumerate(files):
                sheet.paste(Image.open(f).convert("RGB").resize((w, h), Image.LANCZOS), ((i % cols) * w, (i // cols) * h))
            sheet.save(os.path.join(root, f"{prefix}s-{mode}.png"))

before = after = 0
for f in sorted(glob.glob(os.path.join(root, "*.png"))):
    before += os.path.getsize(f)
    im = Image.open(f).convert("RGB")
    im.quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(f, optimize=True)
    after += os.path.getsize(f)
print(f"{len(glob.glob(os.path.join(root, '*.png')))} images, {before // 1024} KB -> {after // 1024} KB")
