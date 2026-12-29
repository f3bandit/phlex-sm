#!/usr/bin/env python3
"""Phlex-SM's logo and Steam library artwork, drawn from the logo's shapes (f3bandit's design: an amber chevron
with three rays). Writes packaging/steam/ and the app icon. Needs Pillow and Inter Bold (assets/fonts)."""
import math, os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "packaging", "steam")
AMBER = (230, 160, 13)
BG = (40, 42, 46)
BG_DARK = (22, 23, 26)
GREY = (128, 128, 128)        # grey
FONT = os.path.join(ROOT, "assets", "fonts", "Inter-Bold.ttf")
os.makedirs(OUT, exist_ok=True)

# the logo in its own 800x600 drawing's coordinates
CHEVRON = [(211.5, 368.5), (398, 260.5), (584.5, 368.5), (584.5, 476.5), (398, 368.5), (211.5, 476.5)]
RAYS = [((398.5, 178.5), (0.0, 1.0)), ((327.5, 194.0), (0.425, 0.905)), ((471.5, 194.0), (-0.425, 0.905))]
RAY_LEN, RAY_W = 89.0, 22.0
BOX = (211.5, 134.0, 584.5, 476.5)      # what the logo covers

def ray_poly(c, a):
    ux, uy = a
    px, py = -uy, ux
    hl, hw = RAY_LEN / 2, RAY_W / 2
    return [(c[0] + ux * hl * sx + px * hw * sy, c[1] + uy * hl * sx + py * hw * sy) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]

def logo(height, color=AMBER, ss=4):
    """the mark alone, on transparent, `height` pixels tall"""
    bw, bh = BOX[2] - BOX[0], BOX[3] - BOX[1]
    k = height * ss / bh
    w, h = int(bw * k) + 2 * ss, int(height * ss) + 2 * ss
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    tr = lambda p: ((p[0] - BOX[0]) * k + ss, (p[1] - BOX[1]) * k + ss)
    d.polygon([tr(p) for p in CHEVRON], fill=color + (255,))
    for c, a in RAYS:
        d.polygon([tr(p) for p in ray_poly(c, a)], fill=color + (255,))
    return im.resize((w // ss, h // ss), Image.LANCZOS)

def hex_texture(w, h, size, color=AMBER, alpha=14):
    """Phosphor's faint hex grid"""
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    r = size
    dx, dy = r * math.sqrt(3), r * 1.5
    row = 0
    y = -r
    while y < h + r:
        x = -r + (dx / 2 if row % 2 else 0)
        while x < w + r:
            pts = [(x + r * math.cos(math.radians(60 * i + 30)), y + r * math.sin(math.radians(60 * i + 30))) for i in range(6)]
            d.polygon(pts, outline=color + (alpha,), width=max(1, size // 18))
            x += dx
        y += dy
        row += 1
    return im

def background(w, h, glow_at=None, glow_r=None):
    """plain dark grey"""
    return Image.new("RGBA", (w, h), BG + (255,))

def wordmark(height, color=GREY, ss=4):
    """PHLEX-SM in Inter Bold, light grey, with the X's lower half (its lower arms and the crossing) in amber,
    so the bottom of the X reads as the logo's chevron"""
    f = ImageFont.truetype(FONT, int(height * ss))
    text = "PHLEX-SM"
    bb = f.getbbox(text)
    pad = 2 * ss
    w, h = bb[2] - bb[0] + 2 * pad, bb[3] - bb[1] + 2 * pad
    ox, oy = pad - bb[0], pad - bb[1]
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((ox, oy), text, font=f, fill=color + (255,))
    # the X on its own, to find its crossing and colour its lower part
    xstart = ox + f.getlength("PHLE")
    xmask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(xmask).text((xstart, oy), "X", font=f, fill=255)
    box = xmask.getbbox()
    xl, yt, xr, yb = box
    cx = (xl + xr) / 2
    px = xmask.load()
    col = int(round(cx))
    ytop = next(y for y in range(yt, yb) if px[col, y] > 128)       # the top of the crossing
    row = [x for x in range(xl, xr) if px[x, yt + 1] > 128]
    wh = 0                                                          # a stroke's width along the top
    for x in row:
        if x - row[0] > wh and px[x, yt + 1] > 128 and all(px[k, yt + 1] > 128 for k in range(row[0], x + 1)):
            wh = x - row[0] + 1
    slope = (yb - yt) / max(1, (xr - xl) - wh)                      # the strokes' slope (down per across)
    # the amber chevron is the X's own lower arms: same stroke width, same angle, same height, laid over them.
    # Column by column, the lower arms start below the gap that separates them from the upper arms (near the
    # middle, where there is no gap, along the strokes' slope from the crossing's top)
    # chevron geometry measured from his corrected wordmark: apex position within the X's box, edge slopes
    ax, ay = xl + 0.505 * (xr - xl), yt + 0.321 * (yb - yt)
    amber = Image.new("L", (w, h), 0)
    ad = ImageDraw.Draw(amber)
    for x in range(xl, xr + 1):
        line = ay + (1.417 * (ax - x) if x < ax else 1.456 * (x - ax))
        runs, inside, start = [], False, 0
        for y in range(yt, yb + 1):
            on = px[x, y] > 100
            if on and not inside: start, inside = y, True
            if not on and inside: runs.append((start, y)); inside = False
        if inside: runs.append((start, yb + 1))
        cut = line
        ad.line([(x, cut), (x, h)], fill=255)
    from PIL import ImageChops
    im.paste(Image.new("RGBA", (w, h), AMBER + (255,)), (0, 0), ImageChops.multiply(amber, xmask))
    return im.resize((w // ss, h // ss), Image.LANCZOS)

def paste_center(im, part, cx, cy):
    im.alpha_composite(part, (int(cx - part.width / 2), int(cy - part.height / 2)))

def shadow(part, blur):
    s = Image.new("RGBA", (part.width + blur * 4, part.height + blur * 4), (0, 0, 0, 0))
    s.alpha_composite(Image.new("RGBA", part.size, (0, 0, 0, 160)), (blur * 2, blur * 2), )
    mask = Image.new("L", s.size, 0)
    mask.paste(part.getchannel("A"), (blur * 2, blur * 2))
    out = Image.new("RGBA", s.size, (0, 0, 0, 0))
    out.putalpha(mask.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: v * 0.6))
    return out

# portrait capsule 600x900
im = background(600, 900, (300, 330), 260)
paste_center(im, logo(250), 300, 330)
paste_center(im, wordmark(70), 300, 640)
im.convert("RGB").save(os.path.join(OUT, "capsule.png"))

# wide capsule 920x430 (also the "header")
im = background(920, 430, (250, 215), 200)
paste_center(im, logo(200), 250, 215)
paste_center(im, wordmark(78), 640, 215)
im.convert("RGB").save(os.path.join(OUT, "wide.png"))

# hero 3840x1240, no text (Steam lays the logo over it)
im = background(3840, 1240, (2900, 560), 700)
big = logo(900, AMBER)
big.putalpha(big.getchannel("A").point(lambda v: v * 0.22))
im.alpha_composite(big, (2900 - big.width // 2, 560 - big.height // 2))
im.convert("RGB").save(os.path.join(OUT, "hero.png"))

# logo for over the hero: mark + wordmark, transparent
mk, wm = logo(360), wordmark(150)
gap = 60
lg = Image.new("RGBA", (mk.width + gap + wm.width, max(mk.height, wm.height)), (0, 0, 0, 0))
lg.alpha_composite(mk, (0, (lg.height - mk.height) // 2))
lg.alpha_composite(wm, (mk.width + gap, (lg.height - wm.height) // 2))
sh = shadow(lg, 12)
full = Image.new("RGBA", sh.size, (0, 0, 0, 0))
full.alpha_composite(sh)
full.alpha_composite(lg, (24, 24))
full.save(os.path.join(OUT, "logo.png"))

# icon: the mark on a dark rounded square
def icon(size):
    ss = 4
    im = Image.new("RGBA", (size * ss, size * ss), (0, 0, 0, 0))
    ImageDraw.Draw(im).rounded_rectangle([0, 0, size * ss - 1, size * ss - 1], radius=size * ss // 5, fill=BG + (255,))
    im = im.resize((size, size), Image.LANCZOS)
    paste_center(im, logo(int(size * 0.62)), size / 2, size * 0.53)
    return im
icon(256).save(os.path.join(OUT, "icon.png"))
icon(256).save(os.path.join(ROOT, "packaging", "io.github.f3bandit.PhlexSM.png"))
icon(512).save(os.path.join(OUT, "icon-512.png"))
print("artwork in", OUT)
