"""Town: buildings, covers and street furniture. Fronts face -Z, origin on the ground."""
import sys
import numpy as np
from concurrent.futures import ProcessPoolExecutor
from common import Geo, rot, write_mesh, CACHE
from guns import loft, tube, spline

RNG = np.random.default_rng(7)
Y = lambda d: rot("y", d)

def text(g, mat, s, centre, width, R=np.eye(3), depth=.02, height=None):
    """Raised lettering from the Rye font."""
    import bpy
    font = bpy.data.fonts.load(f"{CACHE}/font1.ttf", check_existing=True)
    cu = bpy.data.curves.new("t", "FONT"); cu.body = s; cu.font = font; cu.extrude = depth / 2; cu.align_x = "CENTER"; cu.align_y = "CENTER"; cu.resolution_u = 2
    ob = bpy.data.objects.new("t", cu); bpy.context.collection.objects.link(ob)
    me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); me.calc_loop_triangles()
    V = np.array([v.co[:] for v in me.vertices]); T = np.array([t.vertices[:] for t in me.loop_triangles])
    V[:, 0] -= (V[:, 0].max() + V[:, 0].min()) / 2; V[:, 1] -= (V[:, 1].max() + V[:, 1].min()) / 2
    k = width / np.ptp(V[:, 0]); V[:, :2] *= k if height is None else [k, height / np.ptp(V[:, 1])]
    V = V @ Y(180).T  # read from -Z
    g.tris(mat, (V @ np.asarray(R).T + centre)[T]); bpy.data.objects.remove(ob)

def tone(a=.82, b=1.08): return RNG.uniform(a, b) * np.array([1, RNG.uniform(.97, 1.01), RNG.uniform(.94, 1.0)])

def clapboard(g, mat, x0, x1, y0, y1, z, holes=(), R=np.eye(3), t=(0, 0, 0), pitch=.17, broken=0.0, dark=1.0):
    """Horizontal lap siding on the plane z, facing -Z; holes: (x0, x1, y0, y1)."""
    y = y0
    while y < y1 - .01:
        h = min(pitch, y1 - y); spans = [(x0, x1)]
        for a, b, c, d in holes:
            if y + h > c + .02 and y < d - .02: spans = [s for p, q in spans for s in ((p, min(q, a)), (max(p, b), q)) if s[1] - s[0] > .02]
        for a, b in spans:
            cuts = [a] + ([RNG.uniform(a + 1, b - 1)] if b - a > 3 else []) + [b]
            for p, q in zip(cuts[:-1], cuts[1:]):
                if RNG.random() < broken: continue
                g.box(mat, np.asarray(R) @ [(p+q)/2, y + h/2, z - .012] + t, (q-p-.006, h + .025, .022), np.asarray(R) @ rot("x", 6 + RNG.normal(0, .6)) @ rot("z", RNG.normal(0, .12)), tone() * dark, 0)
        y += pitch

def boards(g, mat, x0, x1, z0, z1, y, along="z", w=.19, th=.04, dark=1.0, broken=0):
    """Floor or deck of separate planks."""
    a, b = (x0, x1) if along == "z" else (z0, z1); p = a
    while p < b - .02:
        ww = min(w * RNG.uniform(.9, 1.1), b - p)
        if RNG.random() >= broken:
            c, s = ((p + ww/2, y - th/2, (z0+z1)/2), (ww - .008, th, z1 - z0 + RNG.uniform(-.02, .02))) if along == "z" else (((x0+x1)/2, y - th/2, p + ww/2), (x1 - x0 + RNG.uniform(-.02, .02), th, ww - .008))
            g.box(mat, np.add(c, (0, RNG.uniform(-.004, .004), 0)), s, tone=tone(.75, 1.05) * dark)
        p += ww

def window(g, x, y, z, w=.95, h=1.55, lit=False, R=np.eye(3), t=(0, 0, 0), trim="trim", smashed=False, shutters=False):
    P = lambda *p: np.asarray(R) @ p + t
    B = lambda m, c, s, **k: g.box(m, P(*c), s, R, **k)
    B(trim, (x, y - h/2 - .05, z - .06), (w + .32, .07, .16)); B(trim, (x, y + h/2 + .08, z - .05), (w + .30, .15, .10)); B(trim, (x, y + h/2 + .175, z - .07), (w + .40, .045, .16))
    for s in (-1, 1): B(trim, (x + s*(w/2 + .055), y, z - .035), (.11, h + .04, .07))
    for s in (-1, 1): B(trim, (x + s*w/2*.97, y, z + .01), (.045, h, .05)); B(trim, (x, y + s*h/2*.98, z + .01), (w, .05, .05))
    B(trim, (x, y, z), (w, .05, .05)); B(trim, (x, y, z + .012), (.028, h, .03))
    if not smashed: B("window_lit" if lit else "window", (x, y, z + .03), (w, h, .01))
    B("curtain" if not smashed else "soot", (x, y, z + .16), (w, h, .01))
    if shutters:
        for s in (-1, 1):
            cx = x + s*(w + .16); B("shutter", (cx, y, z - .045), (w/2 - .02, h, .03), grain=1)
            for q in np.arange(-h/2 + .10, h/2 - .06, .075): B("shutter", (cx, y + q, z - .066), (w/2 - .12, .055, .012))

def door(g, x, z, w=1.05, h=2.15, y0=.0, mat="door", R=np.eye(3), t=(0, 0, 0), swing=False):
    P = lambda *p: np.asarray(R) @ p + t
    B = lambda m, c, s, **k: g.box(m, P(*c), s, R, **k)
    for s in (-1, 1): B("trim", (x + s*(w/2 + .07), y0 + h/2, z - .04), (.14, h, .09))
    B("trim", (x, y0 + h + .09, z - .05), (w + .36, .18, .11)); B("trim", (x, y0 + h + .2, z - .07), (w + .46, .04, .17))
    if swing:  # saloon batwings, one ajar, dark interior behind
        B("soot", (x, y0 + h/2, z + .9), (w + .6, h, .02))
        for s, a in ((-1, 14), (1, -9)):
            Rr = np.asarray(R) @ Y(a); o = P(x + s*w/2, y0 + 1.08, z)
            for k in range(9): g.box("door", o + Rr @ [-s*w/4, -.38 + k*.095, 0], (w/2 - .14, .07, .016), Rr @ rot("x", 28))
            for q in (.04, w/2 - .04): g.box("door", o + Rr @ [-s*q, 0, 0], (.07, 1.02 + (.12 if q > .1 else 0), .035), Rr, grain=1)
            for q in (-.47, .46): g.box("door", o + Rr @ [-s*w/4, q, 0], (w/2, .08, .034), Rr)
        return
    B(mat, (x, y0 + h/2, z + .02), (w, h, .045), grain=1)
    for cx in (-1, 1):
        for cy, hh in ((.52, .62), (1.42, .86)): B(mat, (x + cx*w*.235, y0 + cy, z - .008), (w*.34, hh, .018), tone=.8, grain=1)
    g.cyl("brass", P(x + w*.4, y0 + 1.0, z - .01), P(x + w*.4, y0 + 1.0, z - .06), .026, 10)

def post(g, x, y0, y1, z, r=.075, brace=0, dark=1):
    h = y1 - y0
    g.box("trim", (x, y0 + .14, z), (r*2.7, .28, r*2.7), tone=dark); g.box("trim", (x, y0 + h/2, z), (r*2, h, r*2), tone=tone() * dark, grain=1); g.box("trim", (x, y1 - .10, z), (r*2.6, .12, r*2.6), tone=dark)
    if brace:
        for s in (-1, 1): g.box("trim", (x + s*.25, y1 - .30, z), (.06, .60, .05), rot("z", s*-45), tone=dark, grain=1)

def railing(g, x0, x1, y, z, h=.95):
    g.box("trim", ((x0+x1)/2, y + h, z), (x1-x0, .06, .11)); g.box("trim", ((x0+x1)/2, y + .12, z), (x1-x0, .05, .06))
    for x in np.arange(x0 + .1, x1, .155): g.box("trim", (x, y + h/2 + .03, z), (.042, h - .16, .042), Y(45), grain=1)

def roof(g, x0, x1, z0, z1, y, rise, along="z", mat="shingle", over=.35, hole=None):
    """Gable roof made of overlapping shingle courses."""
    half = (x1 - x0)/2 + over if along == "z" else (z1 - z0)/2 + over; sl = np.hypot(half, rise); a = np.degrees(np.arctan2(rise, half)); cx, cz = (x0+x1)/2, (z0+z1)/2
    L = (z1 - z0 if along == "z" else x1 - x0) + 2*over; n = int(sl / .26)
    for s in (-1, 1):
        for k in range(n):
            u = (k + .5)/n; o, yy = half*(1-u), y + rise*u
            spans = np.linspace(-L/2, L/2, 5)
            for p, q in zip(spans[:-1], spans[1:]):
                if hole and hole(s, u, (p+q)/2) : continue
                c, size, R = ((cx + s*o, yy, cz + (p+q)/2), (sl/n + .09, .035, q-p), rot("z", -s*(a - 3.5))) if along == "z" else ((cx + (p+q)/2, yy, cz + s*o), (q-p, .035, sl/n + .09), rot("x", s*(a - 3.5)))
                g.box(mat, c, size, R, tone(.75, 1.05), grain=0 if along == "x" else 2)
        # rafters' ends and barge boards
        for e in (-1, 1):
            c, size, R = ((cx + s*half/2, y + rise/2 - .06, cz + e*L/2), (sl + .1, .2, .045), rot("z", -s*a)) if along == "z" else ((cx + e*L/2, y + rise/2 - .06, cz + s*half/2), (.045, .2, sl + .1), rot("x", s*a))
            g.box("trim", c, size, R)
    ridge = ((cx, y + rise + .03, cz), (.2, .05, L)) if along == "z" else ((cx, y + rise + .03, cz), (L, .05, .2)); g.box("trim", *ridge)

def gable(g, mat, x0, x1, y, rise, z, back=False, dark=1.0):
    n = max(3, int(rise/.17)); w = (x1-x0)/2; c = (x0+x1)/2
    for k in range(n):
        hw = w*(1 - (k + .75)/n); s = 1 if back else -1
        if hw > .05: g.box(mat, (c, y + rise*(k+.5)/n, z + s*.012), (hw*2, rise/n + .025, .022), rot("x", -s*6), tone() * dark, 0)

def shell(g, w, d, h, zf, holes_f=(), side_windows=(), mat="siding", dark=1.0, broken=0.0, back=True):
    """Four walls; the front stands at z = zf."""
    clapboard(g, mat, -w/2, w/2, 0, h, zf, holes_f, dark=dark, broken=broken)
    for s in (-1, 1):  # local frame of a side wall: its x runs along the building's depth
        R = Y(-90*s) if s > 0 else Y(90); t = np.array([s*w/2, 0, zf + d/2])
        clapboard(g, mat, -d/2, d/2, 0, h, 0, [(x - .5, x + .5, y - .8, y + .8) for x, y in side_windows], R, t, dark=dark, broken=broken)
        for x, y in side_windows: window(g, x, y, 0, R=R, t=t, smashed=broken > 0)
        for z in (zf, zf + d): g.box("trim", (s*w/2, h/2, z), (.17, h, .17), tone=dark, grain=1)
    if back: clapboard(g, mat, -w/2, w/2, 0, h, 0, (), Y(180), np.array([0, 0, zf + d]), dark=dark, broken=broken)

def porch(g, x0, x1, zf, depth, y=.28, top=2.95, posts=4, sloped=True, steps=True, brace=1, rail=()):
    boards(g, "deck", x0, x1, zf - depth, zf, y); g.box("trim", ((x0+x1)/2, y/2, zf - depth + .02), (x1-x0, y - .04, .05))
    if steps:
        for k in (0, 1): g.box("deck", (0, y*(k+.5)/2, zf - depth - .32 + k*.30), (1.9, y/2, .30))
    for x in np.linspace(x0 + .15, x1 - .15, posts): post(g, x, y, top, zf - depth + .16, brace=brace)
    g.box("trim", ((x0+x1)/2, top + .08, zf - depth + .16), (x1-x0 + .1, .17, .12))
    if sloped:
        a = np.degrees(np.arctan2(.45, depth)); n = 6
        for k in range(n):
            u = (k+.5)/n
            for p, q in zip(np.linspace(x0-.15, x1+.15, 5)[:-1], np.linspace(x0-.15, x1+.15, 5)[1:]): g.box("shingle", ((p+q)/2, top + .20 + .45*u, zf - depth*(1-u) - .1*(1-u)), (q-p, .035, depth/n + .11), rot("x", -(a - 3)), tone(.75, 1.05))

def cornice(g, x0, x1, y, z, brackets=True, d=.32):
    c, w = (x0+x1)/2, x1-x0
    for yy, dd, hh in ((0, d*.45, .10), (.10, d*.7, .08), (.18, d, .09), (.27, d*1.2, .05)): g.box("trim", (c, y + yy, z - dd/2), (w + dd, hh, dd))
    if brackets:
        for x in np.arange(x0 + .25, x1, .62): g.box("trim", (x, y - .14, z - d*.24), (.09, .26, d*.46))

def sign(g, s, y, z, w, h=.62, mat="signboard"):
    g.box(mat, (0, y, z - .05), (w, h, .05)); [g.box("trim", (0, y + k*h/2, z - .07), (w + .1, .06, .09)) for k in (-1, 1)]; [g.box("trim", (k*w/2, y, z - .07), (.06, h, .09), grain=1) for k in (-1, 1)]
    text(g, "sign_paint", s, np.array([0, y, z - .085]), min(w*.86, len(s)*h*.72), height=h*.56)

def false_front(g, w, y0, y1, z, mat="siding", step=True):
    clapboard(g, mat, -w/2, w/2, y0, y1, z); clapboard(g, mat, -w/2, w/2, y0, y1, 0, (), Y(180), np.array([0, 0, z + .16]))
    [g.box("trim", (s*w/2, (y0+y1)/2, z + .06), (.18, y1-y0, .22), grain=1) for s in (-1, 1)]
    cornice(g, -w/2, w/2, y1, z)
    if step: clapboard(g, mat, -w*.22, w*.22, y1 + .3, y1 + .95, z); cornice(g, -w*.22, w*.22, y1 + .95, z, False)

def store():
    g = Geo(); W, zf = 9.0, -2.4; dw = [(-2.9, 1.65), (2.9, 1.65)]
    shell(g, W, 7.4, 3.5, zf, [(-3.95, -1.85, .8, 2.5), (1.85, 3.95, .8, 2.5), (-.65, .65, 0, 2.45)], [(-1.6, 1.8), (1.6, 1.8)])
    for x, y in dw:
        for k in (-.55, .55): window(g, x + k, y, zf, 1.0, 1.6)
    door(g, 0, zf, y0=.28); porch(g, -4.4, 4.4, zf, 1.75); false_front(g, W, 3.5, 5.1, zf); sign(g, "GENERAL STORE", 4.35, zf, 6.4, .8)
    roof(g, -4.5, 4.5, zf + .2, zf + 7.4, 3.5, 1.35)
    g.box("trim", (3.2, .28 + .45, zf - .45), (1.4, .06, .4)); [g.box("trim", (3.2 + s*.6, .28 + .22, zf - .45), (.06, .44, .36)) for s in (-1, 1)]
    return g
def sheriff():
    g = Geo(); W, zf = 8.4, -2.3
    shell(g, W, 7.0, 3.3, zf, [(-3.0, -1.7, .85, 2.6), (1.7, 3.0, .85, 2.6), (-.65, .65, 0, 2.45)], [(0, 1.8)], "siding_dark")
    for x in (-2.35, 2.35):
        window(g, x, 1.72, zf, 1.05, 1.5, lit=x < 0); [g.cyl("iron", (x + k, .95, zf - .03), (x + k, 2.5, zf - .03), .013, 8) for k in np.arange(-.42, .5, .17)]
    door(g, 0, zf, y0=.28); porch(g, -4.1, 4.1, zf, 1.7); false_front(g, W, 3.3, 4.7, zf, "siding_dark", False); sign(g, "SHERIFF", 4.05, zf, 4.0, .85); roof(g, -4.2, 4.2, zf + .2, zf + 7, 3.3, 1.2)
    # star on the parapet, hanging lantern bench
    g.box("deck", (-2.4, .72, zf - .35), (1.7, .05, .36)); [g.box("trim", (-2.4 + s*.7, .5, zf - .35), (.06, .42, .32), grain=1) for s in (-1, 1)]
    return g
def saloon():
    g = Geo(); W, zf = 11.8, -3.0; D = 1.45
    ground = [(-4.3, 1.75), (-2.5, 1.75), (2.5, 1.75), (4.3, 1.75)]; up = [-4.4, -2.2, 2.2, 4.4]
    holes = [(x-.58, x+.58, y-.85, y+.9) for x, y in ground] + [(x-.55, x+.55, 4.55, 6.2) for x in up] + [(-.95, .95, 0, 2.55), (-.65, .65, 3.75, 6.15)]
    shell(g, W, 8.6, 6.9, zf, holes, [(-2.4, 1.8), (1.2, 1.8), (-2.4, 5.3), (1.2, 5.3)], "siding_red")
    for x, y in ground: window(g, x, y, zf, 1.0, 1.65, lit=x in (-2.5, 4.3))
    for x in up: window(g, x, 5.35, zf, .95, 1.6, shutters=True, lit=x == 2.2)
    door(g, 0, zf, 1.5, 2.25, .28, swing=True); door(g, 0, zf, 1.0, 2.2, 3.77)
    porch(g, -5.9, 5.9, zf, 2.4, top=3.42, posts=7, sloped=False)
    boards(g, "deck", -5.95, 5.95, zf - 2.45, zf, 3.77, th=.06); g.box("trim", (0, 3.62, zf - 2.42), (11.9, .22, .06)); railing(g, -5.85, 5.85, 3.77, zf - 2.3)
    [post(g, x, 3.77, 6.3, zf - 2.25, .06) for x in np.linspace(-5.75, 5.75, 7)]; g.box("trim", (0, 6.36, zf - 2.25), (11.8, .14, .12))
    for k in range(8):
        u = (k+.5)/8
        for p in np.linspace(-6.05, 6.05, 6)[:-1]: g.box("shingle", (p + 1.21, 6.46 + .5*u, zf - 2.45*(1-u)), (2.42, .035, .42), rot("x", -9), tone(.75, 1.05))
    false_front(g, W, 6.9, 8.2, zf, "siding_red"); sign(g, "SALOON", 7.62, zf, 5.6, 1.0); roof(g, -5.9, 5.9, zf + .2, zf + 8.6, 6.9, 1.5)
    return g
def bank():
    g = Geo(); W, zf, D, H = 9.6, -3.2, 8.4, 5.4
    def wall(x0, x1, z, holes, R=np.eye(3), t=np.zeros(3)):
        xs = sorted({x0, x1, *[v for h in holes for v in h[:2]]}); ys = sorted({0, H, *[v for h in holes for v in h[2:]]})
        for a, b in zip(xs[:-1], xs[1:]):
            for c, d in zip(ys[:-1], ys[1:]):
                if not any(h[0] <= (a+b)/2 <= h[1] and h[2] <= (c+d)/2 <= h[3] for h in holes): g.box("brick", R @ [(a+b)/2, (c+d)/2, z + .15] + t, (b-a, d-c, .3), R, grain=0)
    ho = [(-3.9, -2.7, .95, 2.85), (-2.1, -.95, .95, 2.85), (2.1, 3.3, .95, 2.85), (-.0, 1.3, 0, 2.7)] + [(x-.55, x+.55, 3.45, 4.85) for x in (-3.3, -1.1, 1.1, 3.3)]
    wall(-W/2, W/2, zf, ho); [wall(-D/2, D/2, 0, [(-2.2, -1.1, 1, 2.8), (1.1, 2.2, 1, 2.8)], Y(-90*s), np.array([s*W/2, 0, zf + D/2])) for s in (1, -1)]; wall(-W/2, W/2, 0, [], Y(180), np.array([0, 0, zf + D]))
    for a, b, c, d in ho[:3] + ho[4:]:
        window(g, (a+b)/2, (c+d)/2, zf + .12, b-a-.1, d-c-.1); g.box("stone", ((a+b)/2, d + .12, zf - .03), (b-a + .3, .26, .12)); g.box("stone", ((a+b)/2, c - .07, zf - .06), (b-a + .3, .13, .18))
    door(g, .65, zf + .12, 1.2, 2.4, .2)
    for y, h, d in ((.25, .5, .10), (3.1, .16, .14), (H - .1, .3, .22), (H + .13, .14, .34), (H + .55, .7, .06), (H + .95, .12, .2)): g.box("stone", (0, y, zf - d/2 + .05), (W + d*2, h, d + .1))
    for x in (-W/2 + .3, -.45, 1.75, W/2 - .3): g.box("stone", (x, H/2, zf - .05), (.42, H, .14), grain=1)
    text(g, "sign_paint", "BANK", np.array([0, H + .56, zf - .05]), 3.0, height=.46); boards(g, "deck", -4.8, 4.8, zf - 1.7, zf, .24); g.box("trim", (0, .1, zf - 1.68), (9.6, .2, .05)); g.box("tar", (0, H - .05, zf + D/2), (W, .1, D))
    return g
def stable():
    g = Geo(); W, zf = 10.8, -3.6
    clap = dict(mat="barn"); 
    def vert(x0, x1, y0, y1, z, holes=(), R=np.eye(3), t=np.zeros(3), topf=None):
        x = x0
        while x < x1 - .02:
            w = min(.24*RNG.uniform(.85, 1.15), x1-x); top = topf(x + w/2) if topf else y1; segs = [(y0, top)]
            for a, b, c, d in holes:
                if x + w/2 > a and x + w/2 < b: segs = [s for p, q in segs for s in ((p, min(q, c)), (max(p, d), q)) if s[1]-s[0] > .03]
            for p, q in segs: g.box("barn", R @ [x + w/2, (p+q)/2, z] + t, (w - .012, q-p + RNG.uniform(-.03, 0), .03), R, tone(.7, 1.1), 1)
            x += w
    slope = lambda x: 4.2 + (W/2 - abs(x))*.52
    vert(-W/2, W/2, 0, 0, zf, [(-1.7, 1.7, 0, 3.2), (-.7, .7, 4.5, 5.9)], topf=slope); vert(-W/2, W/2, 0, 0, 0, (), Y(180), np.array([0, 0, zf + 10]), slope)
    for s in (1, -1): vert(-5, 5, 0, 4.2, 0, [(-3, -2, 1.5, 2.4), (1, 2, 1.5, 2.4)], Y(-90*s), np.array([s*W/2, 0, zf + 5]))
    for x in (-1.78, 1.78): g.box("trim", (x, 1.6, zf - .05), (.18, 3.2, .1), grain=1)
    g.box("trim", (0, 3.3, zf - .06), (7.4, .2, .12)); g.box("soot", (0, 1.6, zf + 1.8), (3.6, 3.4, .02)); g.box("soot", (0, 5.2, zf + .4), (1.5, 1.5, .02))
    for s in (-1, 1):  # sliding doors, open
        cx = s*2.72; g.box("barn", (cx, 1.6, zf - .1), (1.75, 3.1, .05), grain=1, tone=.8)
        for y in (.2, 1.6, 3.0): g.box("trim", (cx, y, zf - .14), (1.75, .16, .04))
        for y, q in ((.9, 1), (2.3, -1)): g.box("trim", (cx, y, zf - .14), (2.1, .12, .035), rot("z", s*q*36))
    g.box("trim", (0, 6.7, zf - .6), (.18, .2, 1.4)); g.cyl("rope", (0, 6.6, zf - 1.1), (0, 5.2, zf - 1.1), .014, 6); roof(g, -W/2, W/2, zf, zf + 10, 4.2, 2.8); text(g, "sign_white", "LIVERY", np.array([0, 3.95, zf - .04]), 3.2, height=.5)
    return g
def house(burned=False):
    global RNG
    g = Geo(); W, zf, d = 8.2, -2.3, .16 if burned else 1.0; b = .26 if burned else 0; H = 3.3
    shell(g, W, 7.0, H, zf, [(-2.95, -1.75, .8, 2.7), (1.75, 2.95, .8, 2.7), (-.65, .65, 0, 2.45)], [(-1.4, 1.75), (1.4, 1.75)], "siding_burnt" if burned else "siding_blue", 1.0, b)
    for x in (-2.35, 2.35): window(g, x, 1.75, zf, 1.0, 1.65, smashed=burned, shutters=not burned, trim="charred" if burned else "trim")
    if not burned:
        door(g, 0, zf, y0=.28); porch(g, -4, 4, zf, 1.7, top=2.8); roof(g, -4.1, 4.1, zf, zf + 7, H, 2.1); gable(g, "siding_blue", -4.1, 4.1, H, 2.0, zf); gable(g, "siding_blue", -4.1, 4.1, H, 2.0, zf + 7, True); railing(g, -3.9, -1.0, .28, zf - 1.55, .8); railing(g, 1.0, 3.9, .28, zf - 1.55, .8)
        window(g, 0, H + .85, zf, .7, .9)
        for y in np.arange(3.6, 6.6, .075): [g.box("brick", (2.6 + a*.17, y + .035, zf + 5 + c*.17), (.34 if c else .30, .07, .16), tone=tone()) for a, c in ((0, 1), (0, -1))]
        g.box("brick", (2.6, 5.1, zf + 5), (.5, 3.1, .5)); g.box("stone", (2.6, 6.65, zf + 5), (.62, .1, .62))
    else:
        boards(g, "charred", -4, 4, zf - 1.6, zf, .26, broken=.25); boards(g, "charred", -4.1, 4.1, zf, zf + 7, .2, w=.25, broken=.2)
        for x in (-3.8, 1.3): post(g, x, .2, RNG.uniform(1.6, 2.6), zf - 1.45, dark=.13)
        for k, z in enumerate(np.linspace(zf, zf + 7, 8)):  # bare rafters, some fallen
            for s in (-1, 1):
                if RNG.random() < .3: continue
                L = 4.6*RNG.uniform(.55, 1); g.box("charred", (s*(4.1 - np.cos(np.radians(28))*L/2), H + np.sin(np.radians(28))*L/2, z), (L, .14, .07), rot("z", -s*28))
        for _ in range(12): g.box("charred", (RNG.uniform(-3.4, 3.4), RNG.uniform(.3, .8), RNG.uniform(zf + .6, zf + 6.2)), (RNG.uniform(1.5, 3.6), .14, .1), Y(RNG.uniform(0, 180)) @ rot("z", RNG.uniform(-28, 28)))
        for _ in range(6): g.box("charred", (RNG.uniform(-3, 3), .1, zf - RNG.uniform(1.9, 2.7)), (RNG.uniform(.6, 1.6), .06, .16), Y(RNG.uniform(0, 180)))
        for y in np.arange(.2, 5.6, .15): [g.box("brick", (2.5 + a, y + .07, zf + 5.2), (.25, .14, .62 if (int(y/.15) % 2) else .58), tone=tone(.35, .6)) for a in (-.13, .13)]
    return g
def church():
    g = Geo(); W, zf = 7.8, -1.0
    shell(g, W, 13.5, 4.6, zf, [(-1, 1, 0, 2.95)], [(-4, 2.3), (-1.2, 2.3), (1.6, 2.3), (4.4, 2.3)], "siding_white"); roof(g, -3.9, 3.9, zf, zf + 13.5, 4.6, 3.2); gable(g, "siding_white", -3.9, 3.9, 4.6, 3.1, zf); gable(g, "siding_white", -3.9, 3.9, 4.6, 3.1, zf + 13.5, True)
    [door(g, x, zf, .85, 2.4, .3) for x in (-.45, .45)]; [g.box("stone", (0, .05 + k*.1, zf - 1.1 + k*.35), (3 - k*.2, .1 + k*.1, .5)) for k in range(3)]
    for y in np.arange(5.6, 11.0, .17):
        for a in range(4): g.box("siding_white", Y(a*90) @ [0, y + .085, -1.12] + [0, 0, zf + 1.5], (2.24, .195, .022), Y(a*90) @ rot("x", 6), tone(.9, 1.05)) if not 8.7 < y < 10.3 else [g.box("trim_white", Y(a*90) @ [s*1.0, y + .085, -1.05] + [0, 0, zf + 1.5], (.24, .18, .16), Y(a*90)) for s in (-1, 1)]
    for k in range(4):
        b = np.array([[-1.35, 11.0, -1.35], [1.35, 11.0, -1.35]]) @ Y(k*90).T + [0, 0, zf + 1.5]; g.tris("shingle", [[b[1], b[0], [0, 15.2, zf + 1.5]]]); g.box("trim_white", Y(k*90) @ [0, 10.98, -1.2] + [0, 0, zf + 1.5], (2.7, .14, .3), Y(k*90))
    g.lathe("brass", [(9.0, .42), (9.05, .40), (9.35, .30), (9.6, .22), (9.7, .05), (9.75, .0001)], "y", (0, 0, zf + 1.5), 20); g.box("trim_white", (0, 15.75, zf + 1.5), (.09, 1.3, .09), grain=1); g.box("trim_white", (0, 15.95, zf + 1.5), (.7, .09, .09))
    return g
def watertower():
    g = Geo()
    for sx in (-1, 1):
        for sz in (-1, 1): g.cyl("trim", (sx*1.75, 0, sz*1.75), (sx*1.2, 4.6, sz*1.2), .13, 10)
    for y, r in ((1.5, 1.57), (3.2, 1.37)):
        for a in range(4): g.box("trim", Y(a*90) @ [0, y, r], (r*2, .14, .08), Y(a*90))
    for a in range(4): [g.cyl("iron", Y(a*90) @ [s*1.6, .3, 1.7], Y(a*90) @ [-s*1.3, 4.3, 1.25], .015, 6) for s in (-1, 1)]
    boards(g, "deck", -1.9, 1.9, -1.9, 1.9, 4.72)
    for k in range(34): a = 360/34*k; g.box("barrel_wood", Y(a) @ [0, 6.2, 1.62], (.295, 2.95, .06), Y(a), tone(.75, 1.05), 1)
    [g.lathe("iron", [(y-.03, 1.655), (y-.03, 1.67), (y+.03, 1.67), (y+.03, 1.655)], "y", n=40) for y in (4.95, 5.7, 6.5, 7.45)]
    for k in range(16):
        p = lambda q, r, y: [r*np.sin(np.radians(q)), y, r*np.cos(np.radians(q))]; a, b = 22.5*k, 22.5*(k+1); g.tris("shingle", [[p(a, 1.9, 7.6), p(b, 1.9, 7.6), (0, 8.9, 0)]])
    tube(g, "iron", [(0, 4.7, -.4), (0, 3.6, -.9), (0, 2.6, -1.9)], .07, 10); return g
def gate(name="RED HOLLOW"):
    g = Geo(); [g.cyl("trim", (s*4.4, 0, 0), (s*4.35, 5.6, 0), .17, 12, .14) for s in (-1, 1)]; g.cyl("trim", (-5.2, 5.2, 0), (5.2, 5.25, 0), .13, 12); g.box("signboard", (0, 4.5, 0), (4.6, .85, .06)); [g.cyl("iron", (s*1.9, 4.9, 0), (s*1.9, 5.2, 0), .012, 6) for s in (-1, 1)]
    text(g, "sign_paint", name, np.array([0, 4.5, .04]), 4.0, Y(180), height=.46); text(g, "sign_paint", name, np.array([0, 4.5, -.04]), 4.0, height=.46); loft(g, "bone", [((0, 5.58, -.05), .10, .06, 0), ((0, 5.55, -.12), .13, .10, 10), ((0, 5.45, -.2), .08, .09, 20), ((0, 5.33, -.28), .05, .05, 30)], 14, 2)
    for s in (-1, 1): tube(g, "bone", [(s*.1, 5.6, -.06), (s*.35, 5.62, -.06), (s*.55, 5.75, -.08), (s*.62, 5.95, -.1)], .025, 8)
    return g

# --- Covers and street furniture
def crate(g, c, s, a=0, t=0):
    R = Y(a) @ rot("z", t); w, h, d = s; c = np.asarray(c, float); k = .022
    for ax, sz, ln in ((2, d, w), (0, w, d)):
        for sg in (-1, 1):
            n = max(3, int(round(h/.14)))
            for i in range(n):
                p = np.zeros(3); p[ax] = sg*(sz/2 - k/2); p[1] = -h/2 + h*(i+.5)/n; q = np.full(3, k); q[1] = h/n - .007; q[2-ax] = ln - .01
                g.box("crate", R @ p + c, q, R, tone(.75, 1.1), 2-ax)
            for e in (-1, 1): p = np.zeros(3); p[ax] = sg*(sz/2 + .009); p[2-ax] = e*(ln/2 - .045); q = np.full(3, .02); q[1] = h; q[2-ax] = .085; g.box("crate", R @ p + c, q, R, tone(.7, 1), 1)
            p = np.zeros(3); p[ax] = sg*(sz/2 + .009); q = np.full(3, .018); q[2-ax] = np.hypot(ln - .16, h - .05); q[1] = .075; ang = np.degrees(np.arctan2(h - .05, ln - .16)); g.box("crate", R @ p + c, q, R @ rot("z" if ax == 2 else "x", ang*sg), tone(.7, 1), 2-ax)
    n = max(3, int(round(d/.14)))
    for sg in (-1, 1): [g.box("crate", R @ [0, sg*(h/2 - k/2), -d/2 + d*(i+.5)/n] + c, (w, k, d/n - .007), R, tone(.75, 1.1), 0) for i in range(n)]
def barrel(g, c, r=.29, h=.95, a=0, R=np.eye(3)):
    c = np.asarray(c, float); n = 18; bul = lambda y: r*(1 + .16*(1 - (2*y/h)**2)); ys = np.linspace(-h/2, h/2, 9)
    for k in range(n):  # separate staves
        t0, t1 = (k + .02)/n*2*np.pi + a, (k + .98)/n*2*np.pi + a; o = RNG.random()*3; P = np.array([[[bul(y)*np.sin(t), y, bul(y)*np.cos(t)] for t in (t0, (t0+t1)/2, t1)] for y in ys]); col = np.ones((*P.shape[:2], 4)); col[..., :3] = tone(.72, 1.08)
        g.grid("barrel_wood", P @ np.asarray(R).T + c, uv=lambda j, i, o=o: (o + ys[j], o*2 + i*.05), C=col)
    for y in (-.42, -.27, .27, .42): y *= h; g.lathe("iron", [(y-.018, bul(y-.018)+.001), (y-.018, bul(y)+.005), (y+.018, bul(y)+.005), (y+.018, bul(y+.018)+.001)], "y", c, 28, R=R)
    for s in (-1, 1): boards_disc(g, c, r*.985, s*(h/2 - .035), R)
def boards_disc(g, c, r, y, R):
    for x0 in np.arange(-r, r, .11): x1 = min(x0 + .108, r); xm = (x0+x1)/2; w = 2*np.sqrt(max(r*r - xm*xm, .0009)); g.box("barrel_wood", np.asarray(R) @ [xm, y, 0] + c, (x1-x0, .024, w), R, tone(.7, 1), 2)
def wheel(g, c, r, R):
    c = np.asarray(c, float); R = np.asarray(R)
    L = lambda p: g.lathe("trim", p, "x", c, 30, R=R); L([(-.03, r-.075), (.03, r-.075), (.03, r-.008), (-.03, r-.008), (-.03, r-.075)]); g.lathe("iron", [(-.032, r-.008), (-.032, r+.004), (.032, r+.004), (.032, r-.008)], "x", c, 30, R=R); g.lathe("trim", [(-.13, .0001), (-.13, .055), (-.05, .085), (.05, .085), (.13, .055), (.13, .0001)], "x", c, 16, R=R)
    for k in range(12): a = k*np.pi/6; d = np.array([0, np.cos(a), np.sin(a)]); g.cyl("trim", c + R @ (d*.07), c + R @ (d*(r-.06)), .023, 8, .017, caps=False)
def wagon():
    g = Geo(); L, W, y = 3.1, 1.22, .72
    boards(g, "deck", -W/2, W/2, -L/2, L/2, y)
    for s in (-1, 1):
        for k in range(3): g.box("wagon_wood", (s*(W/2 + .05*k/2), y + .10 + k*.185, 0), (.03, .18, L), rot("z", -s*7), tone(.8, 1.05), 2)
        for z in np.linspace(-L/2 + .15, L/2 - .15, 5): g.box("trim", (s*(W/2 + .06), y + .27, z), (.045, .62, .06), rot("z", -s*7), grain=1)
        wheel(g, (s*(W/2 + .24), .50, L/2 - .55), .50, rot("z", s*2)); wheel(g, (s*(W/2 + .24), .42, -L/2 + .5), .42, rot("z", s*2))
    for z in (-L/2, L/2): [g.box("wagon_wood", (0, y + .10 + k*.185, z), (W, .18, .03), tone=tone(.8, 1.05)) for k in range(3)]
    for z, h in ((L/2 - .55, .50), (-L/2 + .5, .42)): g.box("trim", (0, h, z), (W + .5, .1, .1)); g.box("trim", (0, (h + y)/2, z), (.7, y - h, .16))
    [g.box("trim", (s*.35, y - .09, 0), (.09, .12, L)) for s in (-1, 1)]; g.box("trim", (0, .36, -L/2 - .9), (.09, .08, 2.0), rot("x", 14)); g.box("wagon_wood", (0, y + .72, -L/2 + .35), (W + .1, .05, .36)); crate(g, (-.2, y + .2, .7), (.62, .4, .5), 12); [loft(g, "sack", [((x, y + .10, z - .28), .10, .08, 0), ((x, y + .16, z - .1), .20, .15, 0), ((x, y + .16, z + .12), .20, .15, 0), ((x, y + .11, z + .3), .08, .07, 0)], 16, 2.3) for x, z in ((.2, -.35), (-.22, -.2), (0, .1))]
    return g
def crates_cover():
    g = Geo(); crate(g, (-.52, .40, 0), (.92, .80, .74), 3); crate(g, (.48, .33, .04), (.86, .66, .70), -5); crate(g, (.42, .87, .03), (.66, .42, .52), 9); crate(g, (-.58, .95, -.02), (.55, .30, .45), -8); return g
def barrels_cover():
    g = Geo(); barrel(g, (-.62, .48, 0), a=.2); barrel(g, (.02, .48, .05), a=1.0); barrel(g, (.65, .48, -.03), a=2.2); barrel(g, (.33, .28, -.55), .25, .8, .4, Y(70) @ rot("x", 90)); return g
def trough():
    g = Geo(); [g.box("trim", (0, .20 + k*.21, s*.36), (2.45, .205, .045), rot("x", s*6), tone(.75, 1.05)) for s in (-1, 1) for k in range(3)]; [g.box("trim", (s*1.2, .42, 0), (.045, .66, .72)) for s in (-1, 1)]; g.box("trim", (0, .14, 0), (2.4, .05, .66)); g.box("water", (0, .66, 0), (2.38, .005, .72))
    [g.box("trim", (s*.85, .05, 0), (.12, .1, .9)) for s in (-1, 1)]; g.cyl("iron", (1.42, 0, 0), (1.42, 1.15, 0), .045, 12); g.cyl("iron", (1.42, .95, 0), (1.1, .90, 0), .028, 10); tube(g, "iron", [(1.42, 1.12, 0), (1.6, 1.18, 0), (1.85, .95, 0), (1.92, .7, 0)], .016, 8); g.cyl("iron", (1.42, 1.1, 0), (1.42, 1.22, 0), .055, 12); return g
def fence():
    g = Geo(); [g.box("trim", (x, .62, 0), (.13, 1.3, .13), rot("z", RNG.normal(0, 2)), tone(.7, 1), 1) for x in (-2.4, 0, 2.4)]; [g.box("trim", (x, y, -.075), (2.5, .13, .035), rot("z", RNG.normal(0, 1.4)), tone(.7, 1.05)) for x in (-1.2, 1.2) for y in (.45, .82, 1.15)]; return g
def lamp():
    g = Geo(); g.box("trim", (0, 1.55, 0), (.12, 3.1, .12), grain=1); g.box("trim", (0, .15, 0), (.22, .3, .22)); g.box("trim", (0, 2.95, -.19), (.07, .07, .5)); g.box("trim", (0, 2.74, -.11), (.05, .34, .05), rot("x", 45), grain=1); c = (0, 0, -.34)
    g.cyl("iron", (0, 2.92, -.34), (0, 2.80, -.34), .006, 6); g.lathe("iron", [(2.44, .0001), (2.44, .062), (2.47, .062), (2.475, .045)], "y", c, 16); g.lathe("lamp_glass", [(2.475, .034), (2.52, .052), (2.59, .046), (2.655, .032)], "y", c, 16); g.lathe("iron", [(2.655, .036), (2.66, .060), (2.72, .030), (2.76, .034), (2.80, .008), (2.80, .0001)], "y", c, 16)
    [g.cyl("iron", (s*.066, 2.46, -.34), (s*.056, 2.68, -.34), .004, 6) for s in (-1, 1)]; return g
def bottle_table():
    g = Geo(); barrel(g, (-.5, .40, 0), .24, .8, .3); barrel(g, (.5, .40, 0), .24, .8, 1.3); [g.box("deck", (0, .83, z), (1.6, .05, .2), tone=tone()) for z in (-.105, .105)]; return g
def hitch():
    g = Geo(); [g.cyl("trim", (s*1.25, 0, 0), (s*1.25, 1.12, 0), .075, 10) for s in (-1, 1)]; g.cyl("trim", (-1.5, 1.02, 0), (1.5, 1.04, 0), .055, 10); return g
def cactus():
    g = Geo()
    def arm(path, r):
        P = spline(path, 5); n = 48; th = np.arange(n)/n*2*np.pi; ring = []; L = len(P); rib = 1 + .10*np.cos(12*th)
        for i, p in enumerate(P):
            d = P[min(i+1, L-1)] - P[max(i-1, 0)]; d = d/np.linalg.norm(d); x = np.cross(d, [0, 0, 1]); x /= np.linalg.norm(x); y = np.cross(d, x); u = i/(L-1); rr = r*min(1, np.sqrt(max(0, 1 - ((u - .86)/.14)**2)) if u > .86 else 1)*(.88 + .12*min(1, u*4)); ring.append(p + rr*rib[:, None]*(np.cos(th)[:, None]*x + np.sin(th)[:, None]*y))
        C = np.ones((L, n, 4)); C[..., :3] = (.62 + .38*(rib - .9)/.2)[None, :, None]; g.grid("cactus", np.array(ring), closed_u=True, flip=True, C=C)
    arm([(0, -.1, 0), (0, 1.5, .02), (.03, 3.0, 0), (0, 4.6, .03)], .24); arm([(.15, 1.7, 0), (.65, 1.75, .03), (.88, 2.2, .04), (.9, 3.4, 0)], .16); arm([(-.15, 2.1, 0), (-.6, 2.15, -.05), (-.8, 2.55, -.05), (-.8, 3.3, -.02)], .145); return g

ALL = {f.__name__: f for f in (store, sheriff, saloon, bank, stable, church, watertower, gate, wagon, crates_cover, barrels_cover, trough, fence, lamp, bottle_table, hitch, cactus)}
ALL["house"] = house; ALL["house_burned"] = lambda: house(True)
def _b(): g = Geo(); barrel(g, (0, .48, 0)); return g
def _c(): g = Geo(); crate(g, (0, .4, 0), (.8, .8, .8)); return g
ALL["barrel"], ALL["crate"] = _b, _c

def run(n):
    global RNG
    import guns; RNG = np.random.default_rng(sum(map(ord, n)) * 7919); g = ALL[n](); big = n in ("store", "sheriff", "saloon", "bank", "stable", "church", "house", "house_burned")
    if n in ("cactus", "gate"): g.smooth(50)
    if big: g.split_long(1.6); g.bake_ao(14, 1.6, True, .95, .22)
    else: g.split_long(.7); g.bake_ao(20, .7, True, .9, .25)
    write_mesh(n, g)
if __name__ == "__main__":
    names = sys.argv[1:] or list(ALL)
    with ProcessPoolExecutor(4) as ex: list(ex.map(run, names))
