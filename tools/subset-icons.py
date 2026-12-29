#!/usr/bin/env python3
"""Rebuild assets/fonts/MaterialSymbolsRounded-subset.ttf with exactly the icons listed in qml/components/Icons.js.

usage: tools/subset-icons.py "MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf"
(the variable font from https://github.com/google/material-design-icons, Apache 2.0)
Needs: pip install fonttools skia-pathops
"""
import os, re, sys
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# our own icons, drawn in tools/ and added after subsetting (private-use code points)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from clapper import clapper
CUSTOM = {0xF8F0: ("clapper", clapper)}
codes = sorted({int(c, 16) for c in re.findall(r'": (0x[0-9a-fA-F]+)', open(os.path.join(root, "qml/components/Icons.js")).read())} - set(CUSTOM))
font = TTFont(sys.argv[1])
# merge each glyph's overlapping outlines into one: Qt draws overlaps as holes
font = instancer.instantiateVariableFont(font, {"FILL": 1, "GRAD": 0, "opsz": 48, "wght": 400},
                                         overlap=instancer.OverlapMode.REMOVE)
opts = subset.Options()
opts.layout_features = []
opts.name_IDs = ["*"]
sub = subset.Subsetter(opts)
sub.populate(unicodes=codes)
sub.subset(font)
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.cu2quPen import Cu2QuPen
for code, (gname, draw) in CUSTOM.items():
    pen = TTGlyphPen(None)
    draw().draw(Cu2QuPen(pen, 1.0, reverse_direction=True))
    font["glyf"][gname] = pen.glyph()
    font["hmtx"][gname] = (960, 0)
    for t in font["cmap"].tables:
        if t.isUnicode():
            t.cmap[code] = gname
font.setGlyphOrder(list(font["glyf"].glyphOrder))
family = "Material Symbols Rounded Filled"
for rec in font["name"].names:
    if rec.nameID in (1, 4, 16):
        rec.string = family
    elif rec.nameID == 6:
        rec.string = family.replace(" ", "")
out = os.path.join(root, "assets/fonts/MaterialSymbolsRounded-subset.ttf")
font.save(out)
print(f"{len(codes) + len(CUSTOM)} icons -> {out} ({os.path.getsize(out)} bytes)")
