"""Draws the clapperboard icon (font units, Material Symbols 960/em grid) as a pathops Path."""
import math, pathops

U = 40  # one unit of Material's 24-unit grid

def rrect(x0, y0, x1, y1, r):
    p = pathops.Path(); k = 0.5523 * r
    p.moveTo(x0 + r, y0); p.lineTo(x1 - r, y0); p.cubicTo(x1 - r + k, y0, x1, y0 + r - k, x1, y0 + r)
    p.lineTo(x1, y1 - r); p.cubicTo(x1, y1 - r + k, x1 - r + k, y1, x1 - r, y1)
    p.lineTo(x0 + r, y1); p.cubicTo(x0 + r - k, y1, x0, y1 - r + k, x0, y1 - r)
    p.lineTo(x0, y0 + r); p.cubicTo(x0, y0 + r - k, x0 + r - k, y0, x0 + r, y0); p.close()
    return p

def poly(pts):
    p = pathops.Path(); p.moveTo(*pts[0])
    for q in pts[1:]: p.lineTo(*q)
    p.close(); return p

def op(a, b, kind):
    return pathops.op(a, b, kind)

def clapper():
    u = lambda v: v * U
    # slate: body with a striped band along its top, a thin gap between them (Material's live area is 2..22)
    body = rrect(u(3), u(2.5), u(21), u(10.2), u(1.6))
    band = rrect(u(3), u(11.2), u(21), u(13.9), u(0.8))
    # arm: hinged at the top left, raised 12 degrees, joined to the band by the hinge
    a = math.radians(12); hx, hy = u(3), u(14.9)
    L, T = u(18.4), u(2.8)
    rot = lambda x, y: (hx + x * math.cos(a) - y * math.sin(a), hy + x * math.sin(a) + y * math.cos(a))
    arm = poly([rot(0, 0), rot(L, 0), rot(L, T), rot(0, T)])
    hinge = rrect(u(3), u(13), u(5.2), u(16.2), u(0.6))
    shape = body
    for part in (band, arm, hinge):
        shape = op(shape, part, pathops.PathOp.UNION)
    # diagonal stripe gaps: on the band slanting right, on the arm slanting the other way
    for x in (7.0, 11.6, 16.2):
        shape = op(shape, poly([(u(x), u(11.2)), (u(x + 1.4), u(11.2)), (u(x + 2.8), u(13.9)), (u(x + 1.4), u(13.9))]), pathops.PathOp.DIFFERENCE)
    for x in (6.0, 10.6, 15.2):
        shape = op(shape, poly([rot(u(x + 1.4), 0), rot(u(x + 2.8), 0), rot(u(x + 1.4), T), rot(u(x), T)]), pathops.PathOp.DIFFERENCE)
    return shape
