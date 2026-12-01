#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Compare chaque rendu PNG au rendu de référence <morceau>__native_rsvg.png.
Affiche le % de pixels qui diffèrent de plus de 64 niveaux de gris."""
import glob, os, sys
from PIL import Image, ImageChops

d = sys.argv[1]
print(f"{'rendu':55s} {'%diff':>7s}  (référence: sortie native x86 rendue par rsvg)")
for ref in sorted(glob.glob(os.path.join(d, "*__native_rsvg.png"))):
    n = os.path.basename(ref).split("__")[0]
    r = Image.open(ref).convert("L")
    for p in sorted(glob.glob(os.path.join(d, f"{n}__*.png"))):
        if p == ref:
            continue
        im = Image.open(p).convert("L")
        if im.size != r.size:
            im = im.resize(r.size)
        diff = ImageChops.difference(r, im).point(lambda v: 255 if v > 64 else 0)
        pct = 100.0 * diff.histogram()[255] / (r.width * r.height)
        print(f"{os.path.basename(p):55s} {pct:7.3f}")
