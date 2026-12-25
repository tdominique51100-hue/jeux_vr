"""Scenery of missions 2 to 12: interiors, canyon, train, mine, gorge, fort. Same axes as town.py: fronts face -Z.
Each builder returns (Geo, colliders); a collider is (material letter, centre, half size[, yaw])."""
import sys
import numpy as np
from concurrent.futures import ProcessPoolExecutor
from common import Geo, rot, write_mesh, OUT
from guns import loft, tube, spline
from nature import noise, scan
import town as T
from town import Y, tone, text, boards, clapboard, window, door, post, railing, roof, gable, shell, porch, cornice, sign, false_front, crate, barrel, wheel

I3 = np.eye(3)
class _R:   # town.RNG is reseeded for each model
    def __getattr__(self, k): return getattr(T.RNG, k)
RNG = _R()

def wall(g, mat, x0, x1, H, holes=(), R=I3, t=(0, 0, 0), thick=.2, y0=0, step=1.6):
    """Wall on the plane z = 0 facing -Z, thickness towards +Z; holes: (x0, x1, y0, y1)."""
    xs = sorted({x0, x1, *[v for h in holes for v in h[:2]]}); ys = sorted({y0, H, *[v for h in holes for v in h[2:]]})
    for a, b in zip(xs[:-1], xs[1:]):
        for c, d in zip(ys[:-1], ys[1:]):
            if not any(h[0] <= (a+b)/2 <= h[1] and h[2] <= (c+d)/2 <= h[3] for h in holes): g.box(mat, R @ np.array([(a+b)/2, (c+d)/2, thick/2]) + t, (b-a, d-c, thick), R, grain=0)

def beam(g, a, b, w, h, mat="trim", tn=None):
    a, b = np.asarray(a, float), np.asarray(b, float); d = b - a; L = np.linalg.norm(d); z = d/L; x = np.cross([0, 1, 0], z) if abs(z[1]) < .95 else np.array([1., 0, 0]); x /= np.linalg.norm(x); R = np.stack([x, np.cross(z, x), z], 1)
    g.box(mat, (a+b)/2, (w, h, L), R, tone() if tn is None else tn, 2)

def bottle(g, c, mat, h=.28, r=.037):
    g.lathe(mat, [(0, .0001), (0, r), (h*.58, r), (h*.72, r*.42), (h*.97, r*.38), (h, r*.42), (h, .0001)], "y", c, 10)

def wainscot(g, x0, x1, R, t, h=1.05, holes=()):
    """Dark panels at the foot of a wall, moulding on top."""
    n = max(1, int(round((x1-x0)/.8)))
    for a, b in zip(np.linspace(x0, x1, n+1)[:-1], np.linspace(x0, x1, n+1)[1:]):
        if any(q[0] < (a+b)/2 < q[1] and q[2] < h for q in holes): continue
        for c, s, tn in (((a+b)/2, (b-a, h, .03), .8), ): g.box("panel", R @ np.array([c, h/2, -.015]) + t, s, R, tn, 1)
        for x in (a + .04, b - .04): g.box("panel", R @ np.array([x, h/2, -.035]) + t, (.08, h, .03), R, 1, 1)
        for y, hh in ((.08, .16), (h - .05, .10)): g.box("panel", R @ np.array([(a+b)/2, y, -.035]) + t, (b-a, hh, .034), R, 1, 0)
        g.box("panel", R @ np.array([(a+b)/2, h + .02, -.045]) + t, (b-a, .04, .09), R, 1.1, 0)

def sides(W, z0, z1):
    """Frames of the four inner walls of a room x in [-W/2, W/2], z in [z1, z0]: (R, t, half length); each local wall faces the room."""
    m = (z0+z1)/2; d = (z0-z1)/2
    return dict(back=(Y(180), np.array([0, 0, z1]), W/2), front=(I3, np.array([0, 0, z0]), W/2), left=(Y(-90), np.array([-W/2, 0, m]), d), right=(Y(90), np.array([W/2, 0, m]), d))

def room_boxes(W, z0, z1, H, mat="w"):
    m, d = (z0+z1)/2, (z0-z1)/2
    return [(mat, (-W/2 - .2, H/2, m), (.2, H/2, d)), (mat, (W/2 + .2, H/2, m), (.2, H/2, d)), (mat, (0, H/2, z1 - .2), (W/2, H/2, .2)), (mat, (0, H/2, z0 + .2), (W/2, H/2, .2)), (mat, (0, H + .2, m), (W/2, .2, d))]

# --- Mission 2: the Raven saloon, seen from inside. Entrance at z = 0, stage at the far end.
def corbeau_in():
    g = Geo(); W, L, H, B = 16, 21, 6.4, 3.3; g.box("soot", (0, -.12, -L/2), (W + .6, .1, L + .6)); g.box("soot", (0, H + .3, -L/2), (W + .6, .1, L + .6)); g.box("soot", (0, 1.4, 1.3), (4, 3, .02)); S = sides(W, 0, -L)
    boards(g, "floor_dark", -W/2, W/2, -L, 0, 0, w=.24, th=.05)
    for k, (R, t, h) in S.items():
        ho = [(-.85, .85, 0, 2.5)] if k == "front" else []; wi = [(-5.2, 1.0, 2.4), (-3.0, 1.0, 2.4), (3.0, 1.0, 2.4), (5.2, 1.0, 2.4)] if k == "front" else []
        wall(g, "wall_red", -h, h, H, ho + [(x-.5, x+.5, a, b) for x, a, b in wi], R, t); wainscot(g, -h, h, R, t, holes=ho + [(x-.5, x+.5, 0, 9) for x, *_ in wi])
        for x, a, b in wi:
            c = R @ np.array([x, (a+b)/2, 0]) + t; g.box("window", c + R @ np.array([0, 0, .1]), (1, b-a, .01), R)
            for s in (-1, 1): g.box("panel", c + R @ np.array([s*.55, 0, -.03]), (.1, b-a + .2, .08), R); g.box("velvet", c + R @ np.array([s*.42, .05, -.08]), (.26, b-a + .1, .05), R)
            g.box("panel", c + R @ np.array([0, (b-a)/2 + .08, -.05]), (1.3, .14, .12), R)
        g.box("panel", R @ np.array([0, H - .12, -.08]) + t, (2*h, .24, .16), R)
    for s, a in ((-1, 14), (1, -9)):   # batwings
        o = np.array([s*.85, 1.08, 0]); Rr = Y(a)
        for k in range(9): g.box("door", o + Rr @ [-s*.42, -.38 + k*.095, 0], (.62, .07, .016), Rr @ rot("x", 28))
        for q in (.05, .80): g.box("door", o + Rr @ [-s*q, 0, 0], (.08, 1.02, .035), Rr, grain=1)
    boards(g, "floor_dark", -W/2, W/2, -L, 0, H + .1, along="x", w=.3, th=.05, dark=.7)
    for z in np.arange(-2.5, -L, -3.1): g.box("panel", (0, H - .02, z), (W, .26, .2), grain=0)
    # Gallery on three sides
    D = 2.5
    for x0, x1, z0, z1, al in ((-W/2, -W/2 + D, -L, -1.0, "x"), (W/2 - D, W/2, -L, -1.0, "x"), (-W/2 + D, W/2 - D, -L, -L + 3.2, "z")): boards(g, "floor_dark", x0, x1, z0, z1, B, along=al, w=.22, th=.09)
    for s in (-1, 1):
        x = s*(W/2 - D); g.box("panel", (x, B - .16, -L/2 - .5 + 1.6), (.16, .30, L - 4.2)); railing_in(g, (x, B, -1.05), (x, B, -L + 3.2))
        railing_in(g, (x, B, -1.05), (s*W/2, B, -1.05))
        for z in (-1.2, -6.2, -11.6, -L + 3.2): column(g, (x, 0, z), B - .3); column(g, (x, B, z), H - .1, .06)
    g.box("panel", (0, B - .16, -L + 3.2), (W - 2*D, .30, .16)); railing_in(g, (-W/2 + D, B, -L + 3.2), (W/2 - D, B, -L + 3.2))
    for x in (-4.4, -2.2, 2.2, 4.4, ): door(g, x, 0, 1.0, 2.1, B, "door", Y(180), np.array([0, 0, -L]))
    # Stairs along the left wall
    n = 17
    for k in range(n): g.box("floor_dark", (-W/2 + 1.0, B*(k+1)/n - .03, -3.2 - k*.30), (1.3, .05, .33), tone=tone(.8, 1)); g.box("panel", (-W/2 + 1.0, B*(k+.5)/n - .03, -3.2 - k*.30 + .15), (1.3, B/n, .03), tone=.7)
    beam(g, (-W/2 + 1.66, .1, -3.0), (-W/2 + 1.66, B - .1, -3.2 - n*.30), .06, .30, "panel", 1); beam(g, (-W/2 + 1.66, 1.0, -3.0), (-W/2 + 1.66, B + .85, -3.2 - n*.30), .08, .07, "panel", 1)
    for k in range(0, n, 1): g.box("panel", (-W/2 + 1.66, B*(k+1)/n + .45, -3.2 - k*.30), (.04, .95, .04), tone=.9)
    # Bar
    x0 = 4.7
    g.box("panel", (x0, .54, -9.5), (.10, 1.08, 9.0)); g.box("bar_top", (x0 + .12, 1.12, -9.5), (.72, .06, 9.2)); g.box("panel", (x0 + .3, .54, -5.0), (.6, 1.08, .08)); g.box("panel", (x0 + .3, .54, -14.0), (.6, 1.08, .08))
    for z in np.arange(-5.4, -14, -.9): g.box("panel", (x0 - .065, .56, z), (.03, .74, .70), tone=.75, grain=1); g.box("panel", (x0 - .06, .54, z - .45), (.05, 1.0, .10), grain=1)
    tube(g, "brass", [(x0 - .22, .18, -5.0), (x0 - .22, .18, -14.0)], .025, 10); [g.cyl("brass", (x0 - .22, .18, z), (x0 - .04, .18, z), .012, 6) for z in np.arange(-5.4, -14, -1.4)]
    g.box("panel", (W/2 - .16, .5, -9.5), (.32, 1.0, 8.6)); g.box("bar_top", (W/2 - .18, 1.02, -9.5), (.42, .05, 8.8)); g.box("mirror", (W/2 - .03, 2.0, -9.5), (.02, 1.5, 3.2)); [g.box("panel", (W/2 - .05, y, -9.5), (.09, .12, 3.5)) for y in (1.22, 2.8)]; [g.box("panel", (W/2 - .05, 2.0, z), (.09, 1.6, .12), grain=1) for z in (-7.85, -11.15)]
    for z0, z1 in ((-5.2, -7.6), (-11.4, -13.8)):
        for y in (1.45, 1.85, 2.25): g.box("panel", (W/2 - .13, y, (z0+z1)/2), (.24, .03, z0 - z1))
        for y in (1.05, 1.47, 1.87, 2.27):
            for z in np.arange(z0 - .1, z1, -.155): RNG.random() < .82 and bottle(g, (W/2 - .13, y, z), RNG.choice(["glass", "glass_amber", "glass_clear", "glass_amber"]), RNG.uniform(.22, .31), RNG.uniform(.032, .042))
    for z in (-6.1, -7.0, -8.6, -10.3, -12.2): g.lathe("glass_clear", [(1.15, .0001), (1.15, .028), (1.24, .034)], "y", (x0 + RNG.uniform(0, .25), 0, z), 10)
    # Stage with curtains
    boards(g, "floor_dark", -4.6, 4.6, -L, -L + 2.9, .5, w=.2); g.box("panel", (0, .24, -L + 2.88), (9.2, .46, .05))
    for x in np.arange(-4.5, 4.6, .18): g.cyl("velvet", (x, .5, -L + .25 + .06*np.sin(x*9)), (x, B - .3, -L + .25 + .06*np.sin(x*9)), .10, 7, caps=False)
    g.box("velvet", (0, B - .45, -L + .4), (9.4, .5, .10))
    for z in np.arange(-3, -L, -4.6):   # pictures
        for s in (-1, 1):
            if s > 0 and -14 < z < -5: continue
            R = Y(90*s) if s > 0 else Y(-90); c = np.array([s*(W/2 - .03), 2.0, z]); g.box("gold", c, (1.0, .75, .05), Y(90)); g.box("canvas", c - [s*.03, 0, 0], (.84, .6, .01), Y(90), tone=np.array([.35, .28, .2]))
    c = room_boxes(W, 0, -L, H) + [("w", (x0 + .12, .56, -9.5), (.42, .58, 4.6)), ("w", (-W/2 + D/2, B - .05, -L/2 - .5), (D/2, .06, L/2 - .5)), ("w", (W/2 - D/2, B - .05, -L/2 - .5), (D/2, .06, L/2 - .5)), ("w", (0, B - .05, -L + 1.6), (W/2 - D, .06, 1.6)), ("w", (0, .24, -L + 1.45), (4.6, .25, 1.45))]
    return g, c

def column(g, c, y1, r=.09):
    x, y0, z = c; g.box("panel", (x, y0 + .12, z), (r*3, .24, r*3)); g.lathe("panel", [(y0 + .24, r*1.2), (y0 + .4, r), (y1 - .3, r*.85), (y1 - .15, r*1.4), (y1, r*1.5)], "y", (x, 0, z), 14)
def railing_in(g, a, b, h=.95):
    a, b = np.asarray(a, float), np.asarray(b, float); d = b - a; L = np.linalg.norm(d); beam(g, a + [0, h, 0], b + [0, h, 0], .10, .06, "panel", 1); beam(g, a + [0, .10, 0], b + [0, .10, 0], .06, .05, "panel", 1)
    for k in np.arange(.08, L, .17): p = a + d*k/L; g.box("panel", p + [0, h/2 + .03, 0], (.045, h - .16, .045), Y(45), tone(.8, 1), 1)

def chandelier():
    g = Geo(); g.cyl("iron", (0, .30, 0), (0, 2.0, 0), .012, 6); g.lathe("trim", [(.02, .62), (.08, .62), (.08, .70), (.02, .70), (.02, .62)], "y", n=32); [beam(g, Y(a) @ [0, .05, -.66], Y(a) @ [0, .05, .66], .06, .06) for a in (0, 60, 120)]
    for k in range(8): a = k*45; p = Y(a) @ [0, 0, .67]; g.cyl("iron", p + [0, .08, 0], p + [0, .12, 0], .045, 10); g.lathe("lamp_glass", [(.12, .030), (.17, .045), (.23, .036), (.30, .02)], "y", p, 10); g.cyl("iron", p + [0, .08, 0], (0, .62, 0), .005, 4)
    return g, []
def table():
    g = Geo(); g.lathe("panel", [(.70, .0001), (.70, .58), (.735, .62), (.77, .62), (.775, .57)], "y", n=28); g.lathe("felt_green", [(.771, .57), (.772, .0001)], "y", n=28); g.lathe("panel", [(.05, .05), (.15, .09), (.3, .05), (.5, .07), (.70, .10)], "y", n=14)
    for a in (0, 90, 180, 270): beam(g, (0, .16, 0), Y(a) @ [0, .03, .42], .07, .07, "panel", .9)
    for _ in range(9): g.box("paper", (RNG.uniform(-.35, .35), .776, RNG.uniform(-.35, .35)), (.062, .002, .09), Y(RNG.uniform(0, 180)))
    bottle(g, (.18, .772, -.1), "glass_amber"); [g.lathe("glass_clear", [(.772, .0001), (.772, .026), (.85, .032)], "y", (x, 0, z), 10) for x, z in ((-.22, .2), (.3, .22))]; [g.lathe("gold", [(.772 + k*.004, .014), (.775 + k*.004, .014)], "y", (.05 + (k % 3)*.03, 0, .3), 8) for k in range(6)]
    return g, [("w", (0, .73, 0), (.55, .05, .55)), ("w", (0, .35, 0), (.08, .35, .08))]
def chair():
    g = Geo(); g.box("panel", (0, .45, 0), (.42, .04, .42)); [g.cyl("panel", (sx*.17, 0, sz*.17), (sx*.16, .45, sz*.16), .02, 8) for sx in (-1, 1) for sz in (-1, 1)]; [g.cyl("panel", (s*.18, .45, .19), (s*.19, .98, .26), .018, 8) for s in (-1, 1)]
    [g.box("panel", (0, y, .19 + (y-.45)*.13), (.38, .07, .018), rot("x", -7)) for y in (.65, .80, .94)]; [g.cyl("panel", (-.17, .22, z), (.17, .22, z), .012, 6) for z in (-.17, .17)]; return g, []
def table_cover():
    g = Geo(); q, _ = table(); q.parts = [p for p in q.parts if p[0] not in ("paper", "glass_amber", "glass_clear", "gold")]; g.add(q, rot("x", 84), (0, .62, -.78)); c, _ = chair(); g.add(c, rot("x", 90) @ Y(30), (.95, .22, .25))
    [g.box("paper", (RNG.uniform(-.8, .8), .006, RNG.uniform(-.9, .5)), (.062, .002, .09), Y(RNG.uniform(0, 180))) for _ in range(12)]; return g, [("w", (0, .60, 0), (.60, .60, .06))]
def piano():
    g = Geo(); g.box("bar_top", (0, .62, .12), (1.5, 1.24, .42)); g.box("bar_top", (0, .66, -.22), (1.5, .12, .36)); [g.box("bar_top", (s*.70, .33, -.30), (.09, .66, .12)) for s in (-1, 1)]; g.box("bone", (0, .725, -.26), (1.28, .02, .20)); [g.box("soot", (-.60 + k*.0366, .742, -.22), (.014, .02, .12)) for k in range(34) if k % 7 not in (2, 6)]; g.box("panel", (0, 1.02, -.10), (1.2, .30, .02), rot("x", 12)); g.box("bar_top", (0, 1.26, .10), (1.56, .04, .50)); g.box("paper", (0, 1.02, -.125), (.40, .26, .004), rot("x", 12))
    g.lathe("panel", [(.48, .0001), (.48, .17), (.52, .17), (.52, .0001)], "y", (0, 0, -.85), 16); g.cyl("panel", (0, 0, -.85), (0, .48, -.85), .04, 8); return g, [("w", (0, .62, .1), (.75, .62, .24))]

# --- Mission 3: inside the bank. Counter at z = -7, vault behind the far wall.
def bank_in():
    g = Geo(); W, L, H = 12, 14, 4.4; g.box("soot", (0, -.12, -9.5), (12.6, .1, 19.6)); g.box("soot", (0, 1.4, .7), (2.4, 3, .02)); S = sides(W, 0, -L); boards(g, "bar_top", -W/2, W/2, -L - 5, 0, 0, w=.2, dark=.8)
    for k, (R, t, h) in S.items():
        ho = [(-.75, .75, 0, 2.6)] if k == "front" else [(-1.05, 1.05, 0, 2.3)] if k == "back" else []; wi = [(-4, 1.1, 3.0), (-2.3, 1.1, 3.0), (2.3, 1.1, 3.0), (4, 1.1, 3.0)] if k == "front" else [(-4.2, 1.2, 3.0), (0, 1.2, 3.0), (4.2, 1.2, 3.0)] if k != "back" else []
        wall(g, "wall_green", -h, h, H, ho + [(x-.5, x+.5, a, b) for x, a, b in wi], R, t); wainscot(g, -h, h, R, t, holes=ho + [(x-.5, x+.5, 0, 9) for x, *_ in wi])
        for x, a, b in wi:
            c = R @ np.array([x, (a+b)/2, 0]) + t; g.box("window_day", c + R @ np.array([0, 0, .12]), (1, b-a, .01), R); [g.box("trim_white", c + R @ np.array([s*.55, 0, -.03]), (.12, b-a + .2, .10), R) for s in (-1, 1)]; [g.box("trim_white", c + R @ np.array([0, y, .06]), (1, .05, .05), R) for y in (-.45, 0, .45)]; g.box("trim_white", c + R @ np.array([0, 0, .06]), (.05, b-a, .05), R)
            g.box("trim_white", c + R @ np.array([0, (b-a)/2 + .1, -.05]), (1.4, .16, .14), R); g.box("trim_white", c + R @ np.array([0, -(b-a)/2 - .05, -.06]), (1.3, .07, .18), R)
        g.box("trim_white", R @ np.array([0, H - .1, -.08]) + t, (2*h, .22, .16), R)
    g.box("plaster", (0, H + .06, -L/2), (W, .1, L)); [g.box("trim_white", (0, H - .02, z), (W, .14, .22)) for z in (-4.6, -9.3)]
    door(g, 0, 0, 1.3, 2.4, 0, "door", I3, np.array([0, 0, .02]))
    # Counter with brass grilles
    x0, x1, z = -W/2, 2.9, -7.0; g.box("panel", ((x0+x1)/2, .55, z), (x1-x0, 1.1, .12)); g.box("bar_top", ((x0+x1)/2, 1.13, z), (x1-x0 + .1, .06, .62)); g.box("panel", (x1, .55, z - .25), (.10, 1.1, .6))
    for x in np.arange(x0 + .5, x1, .95): g.box("panel", (x, .56, z + .075), (.74, .78, .03), tone=.75)
    for a, b in ((x0 + .2, -3.6), (-3.0, -.6), (0, 2.6)):
        for x in np.arange(a, b, .11): g.cyl("brass", (x, 1.16, z), (x, 2.05, z), .008, 6)
        g.box("brass", ((a+b)/2, 2.07, z), (b-a + .1, .05, .06)); [g.box("bar_top", (x, 1.62, z), (.09, .92, .09), grain=1) for x in (a - .06, b + .02)]
    # Vault room
    wall(g, "stone", -2.8, 2.8, 2.9, (), Y(180), np.array([0, 0, -L - 5])); [wall(g, "stone", -2.5, 2.5, 2.9, (), Y(-90*s), np.array([-s*2.8, 0, -L - 2.5])) for s in (1, -1)]; g.box("stone", (0, 2.95, -L - 2.5), (5.6, .1, 5))
    for s in (-1, 1): g.box("steel", (s*1.12, 1.15, -L + .02), (.20, 2.3, .34)); 
    g.box("steel", (0, 2.36, -L + .02), (2.44, .18, .34))
    for s in (-1, 1):
        for y in (.35, .85, 1.35, 1.85): g.box("steel", (s*2.35, y, -L - 3.1), (.75, .04, 3.6))
        for y in (.37, .87, 1.37):
            for z in np.arange(-L - 1.6, -L - 4.7, -.46):
                if RNG.random() < .7: g.box(RNG.choice(["steel", "panel", "steel"]), (s*2.35, y + .13, z), (.5, .25, .36), Y(RNG.uniform(-6, 6)))
                elif RNG.random() < .5: [g.box("gold", (s*2.30 + q*.0, y + .03 + .055*q, z + .08*((q % 2) - .5)), (.22, .05, .09), Y(RNG.uniform(-8, 8))) for q in range(4)]
    for x in (-4.4, -1.4): D = desk()[0]; g.add(D, Y(0), (x, 0, -10.2))
    return g, room_boxes(W, 0, -L, H, "w")[:2] + [("w", (0, H/2, .2), (W/2, H/2, .2)), ("s", (-3.55, H/2, -L - .2), (2.45, H/2, .2)), ("s", (3.55, H/2, -L - .2), (2.45, H/2, .2)), ("s", (0, 3.4, -L - .2), (1.1, 1.0, .2)), ("w", (-1.55, .57, -7), (4.45, .58, .28)), ("s", (0, 1.4, -L - 5.2), (2.8, 1.4, .2)), ("w", (-4.4, .39, -10.2), (.8, .39, .4)), ("w", (-1.4, .39, -10.2), (.8, .39, .4))]
def desk():
    g = Geo(); g.box("bar_top", (0, .77, 0), (1.6, .05, .8)); [g.box("panel", (s*.58, .38, 0), (.36, .74, .70)) for s in (-1, 1)]; g.box("panel", (0, .48, -.32), (.9, .5, .03)); [g.box("panel", (s*.58, y, .36), (.30, .19, .02), tone=.8) for s in (-1, 1) for y in (.18, .40, .62)]; [g.box("brass", (s*.58, y, .38), (.08, .02, .02)) for s in (-1, 1) for y in (.18, .40, .62)]
    [g.box("paper", (RNG.uniform(-.5, .5), .798 + k*.001, RNG.uniform(-.2, .2)), (.21, .002, .29), Y(RNG.uniform(0, 180))) for k in range(6)]; g.box("leather", (.35, .83, .1), (.24, .06, .32), Y(12), tone=.35); return g, [("w", (0, .39, 0), (.8, .39, .4))]
def vault(open_):
    g = Geo(); q = Geo(); q.box("steel", (1.02, 1.12, 0), (2.04, 2.24, .22)); [q.box("train_black", (1.02, y, -.13), (1.9, .10, .05)) for y in (.2, 1.12, 2.05)]; [q.box("train_black", (x, 1.12, -.13), (.10, 2.1, .05)) for x in (.1, 1.94)]; [q.cyl("brass", (x, y, -.15), (x, y, -.17), .02, 8) for x in np.arange(.1, 2, .23) for y in (.2, 2.05)]
    q.cyl("brass", (1.25, 1.15, -.11), (1.25, 1.15, -.24), .05, 14); q.lathe("brass", [(-.26, .20), (-.24, .225), (-.22, .20), (-.24, .18), (-.26, .20)], "z", (1.25, 1.15, 0), 26); [q.cyl("brass", (1.25, 1.15, -.24), (1.25 + .2*np.cos(a), 1.15 + .2*np.sin(a), -.24), .012, 6) for a in np.arange(0, 6.2, np.pi/3)]
    q.lathe("brass", [(-.15, .0001), (-.15, .09), (-.12, .10)], "z", (.65, 1.2, 0), 24); text(q, "sign_white", "MERCY", np.array([1.02, 1.72, -.16]), .9, height=.16)
    # Its outer face looks at the hall (+Z once turned round)
    g.add(q, Y(180), (1.02, 0, 0)) if not open_ else g.add(q, Y(180 + 112), (1.02, 0, .1)); return g, [] if open_ else [("m", (0, 1.12, 0), (1.05, 1.12, .12))]
def vault_door(): return vault(False)
def vault_open(): return vault(True)

# --- Mission 4: canyon along a winding line
def cx(z): return 7*np.sin((np.asarray(z, float) + 10)*.055)
def cw(z): z = np.asarray(z, float); w = 6.8 + 1.6*np.sin(z*.11 + 1); return np.where(z > 14, np.maximum(w*(1 - (z-14)/12), .6), np.where(z < -112, np.maximum(w*(1 - (-112-z)/12), .6), w))
LEDGE = 4.6
def canyon():
    g = Geo(); zs = np.arange(28, -128.1, -.9)
    prof = [(0, -.3), (.15, .5), (.35, 1.5), (.55, 2.6), (.75, 3.7), (1.0, LEDGE), (1.7, LEDGE + .05), (2.6, LEDGE + .1), (3.5, LEDGE + .25), (3.9, 6.2), (4.2, 7.8), (4.5, 9.4), (4.8, 11), (5.1, 12.6), (5.4, 14.2), (5.9, 15.8), (6.8, 16.8), (9, 17.4), (13, 18), (20, 19.5), (34, 22), (60, 23)]
    col = []
    for s in (-1, 1):
        P = np.zeros((len(prof), len(zs), 3)); C = np.ones((len(prof), len(zs), 4))
        for j, (o, y) in enumerate(prof):
            n1 = noise(zs*.10 + s*31, np.full(len(zs), y*.10), 3, 4); n2 = noise(zs*.45 + s*17, np.full(len(zs), y*.42), 4, 3); steep = y > .3 and not (LEDGE - .1 < y < LEDGE + .3); h = 1 + .22*noise(zs*.03 + s*9, zs*0, 5, 2)
            out = cw(zs) + o + (n1*1.3 + n2*.55 if steep else n1*.35)*min(1, max(y, 0)/1.2); yy = y if y < 5 else 5 + (y - 5)*h + n2*.5
            P[j] = np.stack([cx(zs) + s*out, np.broadcast_to(yy, zs.shape), zs], 1); C[j, :, :3] = (.80 + .20*np.sin(np.broadcast_to(yy, zs.shape)*1.5 + n1*3) + .15*n2)[:, None]
        g.grid("cliff", P, C=np.clip(C, 0, 1), flip=s < 0); m, P_, N_, U_, C_ = g.parts[-1]
        if (N_[..., 0]*s).mean() > 0: P_, N_, C_, U_ = P_[:, ::-1], -N_[:, ::-1], C_[:, ::-1], U_[:, ::-1]
        g.parts[-1] = (m, P_, N_, U_/6, C_)
        for z in np.arange(20, -120, -6.):
            a = np.degrees(np.arctan2(cx(z-3) + s*cw(z-3) - cx(z+3) - s*cw(z+3), -6)); x = cx(z) + s*(cw(z) + .9)
            col += [("s", (x + s*1.2, LEDGE/2 - .05, z), (1.5, LEDGE/2 - .05, 3.3), a - 180), ("s", (x + s*5.6, 9, z), (2.2, 9, 3.3), a - 180)]
    xs = np.linspace(-14, 14, 57); Z, X = np.meshgrid(zs, xs, indexing="ij"); X = X + cx(Z); n = noise(X*.08, Z*.08, 1); m = noise(X*.4, Z*.4, 2); Yy = .05*m*np.clip(np.abs(X - cx(Z)) - 2, 0, 1) - .012; C = np.ones((*X.shape, 4)); C[..., 3] = np.clip(.45 + n + m*.4, 0, 1); C[..., :3] = (.92 + .1*n)[..., None]
    f = Geo(); f.grid("ground", np.stack([X, Yy, Z], 2), C=np.clip(C, 0, 1)); from nature import fix; fix(f, 2.5); g.add(f); g.smooth(55); return g, col
def coach():
    g = Geo(); L = 2.3; prof = [(-1.15, 1.35), (-1.12, 1.0), (-.75, .80), (.75, .80), (1.12, 1.0), (1.18, 1.35), (1.15, 2.35), (-1.15, 2.35)]
    for s in (-1, 1):
        P = [(s*.74, y, z) for z, y in prof]; [g.tris("train_red", [[P[0], P[k], P[k+1]]] if s < 0 else [[P[0], P[k+1], P[k]]]) for k in range(1, len(P)-1)]
        for z, w in ((-.72, .42), (0, .56), (.72, .42)): g.box("soot", (s*.745, 1.95, z), (.02, .52, w)); [g.box("gold", (s*.755, 1.95 + k*.27, z), (.02, .025, w + .05)) for k in (-1, 1)]; [g.box("gold", (s*.755, 1.95, z + k*(w/2 + .01)), (.02, .56, .02)) for k in (-1, 1)]; g.box("leather", (s*.752, 2.12, z), (.02, .2, w), tone=.6)
        g.box("gold", (s*.752, 1.60, 0), (.02, .03, 2.28)); [g.box("gold", (s*.752, 1.5, z), (.02, 1.3, .02)) for z in (-.33, .33)]; g.cyl("brass", (s*.76, 1.45, .22), (s*.80, 1.45, .22), .02, 8)
    for (z0, y0), (z1, y1) in zip(prof, prof[1:] + prof[:1]): beam(g, (0, y0, z0), (0, y1, z1), 1.48, .04, "train_red", 1)
    g.box("train_black", (0, 2.40, 0), (1.62, .06, 2.5)); [g.cyl("iron", (s*.72, 2.62, -1.1), (s*.72, 2.62, 1.1), .014, 6) for s in (-1, 1)]; [g.cyl("iron", (s*.72, 2.42, z), (s*.72, 2.62, z), .012, 6) for s in (-1, 1) for z in (-1.1, 0, 1.1)]
    crate(g, (-.2, 2.62, .35), (.85, .40, .55), 6); g.box("trim", (.25, 2.57, -.45), (.75, .30, .45), Y(-8), .8); g.box("leather", (-.4, 2.52, -.5), (.4, .2, .3), Y(20), .5)
    g.box("train_red", (0, 1.62, -1.45), (1.35, .06, .55)); g.box("train_red", (0, 1.25, -1.62), (1.35, .6, .04), rot("x", 24)); g.box("leather", (0, 1.95, -1.2), (1.3, .5, .08), tone=.5); [beam(g, (s*.6, 1.6, -1.6), (s*.55, .75, -1.35), .06, .06) for s in (-1, 1)]
    g.box("trim", (0, 1.35, 1.45), (1.3, .75, .55), rot("x", -12), .5); [beam(g, (s*.42, .62, -1.6), (s*.42, .62, 1.55), .07, .10) for s in (-1, 1)]; [tube(g, "leather", [(s*.5, .75, -1.35), (s*.5, .62, 0), (s*.5, .75, 1.35)], .05, 8) for s in (-1, 1)]
    for z, r in ((-1.15, .50), (1.10, .68)): [wheel(g, (s*.92, r, z), r, rot("z", s*2)) for s in (-1, 1)]; g.cyl("trim", (-.9, r, z), (.9, r, z), .045, 8)
    beam(g, (0, .58, -1.5), (0, .45, -4.0), .09, .09); [g.box("trim", (0, .55, z), (1.5, .06, .07)) for z in (-1.9,)]; [g.lathe("lamp_glass", [(1.95, .04), (2.1, .04)], "y", (s*.80, 0, -1.0), 8) for s in (-1, 1)]; [g.box("brass", (s*.80, y, -1.0), (.11, .03, .11)) for s in (-1, 1) for y in (1.94, 2.11)]
    return g, [("w", (0, 1.6, 0), (.76, .82, 1.2)), ("w", (0, .55, -1.12), (.95, .45, .12)), ("w", (0, .62, 1.1), (.95, .60, .12)), ("w", (0, 1.4, 1.45), (.62, .4, .3))]
def tuft():
    g = Geo(); gr, sh = scan("grass_medium_02", "grass", 130), scan("shrub_03", "sage", 420); r = np.random.default_rng(3)
    for k in range(7): q = k > 4; g.add((sh if q else gr)[r.integers(4 if q else 5)], rot("y", r.uniform(0, 360)), (r.normal(0, .5), -.03, r.normal(0, .5)), r.uniform(1.4, 2.2))
    for j, (m, P, N, U, C) in enumerate(g.parts): h = np.clip(P[..., 1]/.25, 0, 1); C = C.copy(); C[..., 3] = .35 + .65*h; N = N*.35 + [0, .65, 0]; N /= np.linalg.norm(N, axis=2, keepdims=True); g.parts[j] = (m, P, N, U, C)
    return g, []

# --- Mission 5: the train. Rails along Z, floor of the cars at 1.2 m.
def bogie(g, z):
    for dz in (-.85, .85):
        g.cyl("train_black", (-.9, .42, z + dz), (.9, .42, z + dz), .06, 10)
        for s in (-1, 1): g.lathe("steel", [(-.05, .0001), (-.05, .36), (-.05, .42), (.05, .42), (.05, .46), (.075, .46), (.075, .30), (.03, .28), (.03, .08), (.09, .07), (.09, .0001)], "x", (s*.75, .42, z + dz), 24, R=I3 if s < 0 else Y(180))
    for s in (-1, 1): g.box("train_black", (s*.98, .48, z), (.10, .16, 2.3)); [g.box("train_black", (s*.98, .50, z + d), (.14, .30, .30)) for d in (-.85, .85)]; [g.cyl("iron", (s*.98, .56 + k*.05, z), (s*.98, .58 + k*.05, z), .09, 12) for k in range(5)]
    g.box("train_black", (0, .74, z), (2.0, .14, .4))
def frame(g, L):
    [g.box("train_black", (s*1.32, 1.0, 0), (.10, .30, L)) for s in (-1, 1)]; [g.box("train_black", (0, 1.0, s*L/2), (2.7, .30, .12)) for s in (-1, 1)]; [bogie(g, s*(L/2 - 1.9)) for s in (-1, 1)]; [g.box("steel", (0, .85, s*(L/2 + .28)), (.20, .22, .60)) for s in (-1, 1)]; [g.cyl("iron", (s*.7, .62, -L/4), (s*.7, .62, L/4), .022, 6) for s in (-1, 1)]
def flatcar():
    g = Geo(); L = 12; frame(g, L); boards(g, "deck", -1.4, 1.4, -L/2, L/2, 1.2, along="x", w=.22, th=.06, dark=.75)
    for s in (-1, 1): [g.box("trim", (s*1.42, 1.35, z), (.09, .55, .09), grain=1) for z in np.arange(-5.4, 5.6, 1.8)]
    return g, [("w", (0, 1.05, 0), (1.4, .15, L/2))]
def boxcar():
    g = Geo(); L = 12; frame(g, L); g.box("train_red", (0, 2.5, 0), (2.7, 2.7, L - .1), tone=.9)
    for s in (-1, 1):
        R = Y(-90*s)
        for z in np.arange(-L/2 + .08, L/2, .165): g.box("train_red", (s*1.365, 2.5, z), (.025, 2.66, .155), tone=tone(.72, 1.05), grain=1)
        g.box("train_red", (s*1.42, 2.45, 0), (.05, 2.4, 2.3), tone=.75, grain=1); [g.box("train_black", (s*1.46, y, 0), (.03, .10, 2.3)) for y in (1.4, 2.45, 3.5)]; g.box("iron", (s*1.45, 3.72, 0), (.05, .08, 5)); g.box("iron", (s*1.48, 2.4, -1.0), (.04, .3, .06))
        text(g, "sign_white", "SANTA RITA", np.array([s*1.392, 3.0, 3.9]), 2.6, R, height=.30); text(g, "sign_white", "417", np.array([s*1.392, 2.5, -3.9]), .9, R, height=.34)
    for e in (-1, 1):
        for x in np.arange(-1.28, 1.35, .165): g.box("train_red", (x, 2.5, e*(L/2 - .04)), (.155, 2.66, .025), tone=tone(.72, 1.05), grain=1)
        [g.box("iron", (.95, y, e*(L/2 + .05)), (.45, .03, .03)) for y in np.arange(1.4, 4.0, .36)]
    P = [[(x, 3.85 + .28*(1 - (x/1.5)**2), z) for x in np.linspace(-1.5, 1.5, 13)] for z in np.linspace(L/2 + .1, -L/2 - .1, 9)]; g.grid("tar", P); m, a, n, u, c = g.parts[-1]; a, n = (a, n) if n[..., 1].mean() > 0 else (a[:, ::-1], -n[:, ::-1]); g.parts[-1] = (m, a, n, u, c)
    [g.box("trim", (s*1.5, 3.84, 0), (.05, .10, L + .2)) for s in (-1, 1)]; boards(g, "deck", -.32, .32, -L/2 - .2, L/2 + .2, 4.2, w=.2, th=.04)
    return g, [("w", (0, 2.6, 0), (1.4, 1.5, L/2))]
def passenger():
    g = Geo(); L = 15; frame(g, L + 1.6); F, H = 1.2, 3.75; boards(g, "floor_dark", -1.4, 1.4, -L/2 - .8, L/2 + .8, F, along="x", w=.2, th=.06)
    ws = np.arange(-L/2 + .95, L/2 - .5, 1.32)
    for s in (-1, 1):
        R, t = Y(90*s), np.array([s*1.38, 0, 0]); holes = [(z-.36, z+.36, 2.12, 3.15) for z in ws]
        wall(g, "train_green", -L/2, L/2, 4.0, [(-b if s > 0 else a, -a if s > 0 else b, c, d) for a, b, c, d in holes], R, t, .05, F - .25)
        for z in ws:
            [g.box("panel", (s*1.36, y, z), (.06, .06, .80)) for y in (2.09, 3.18)]; [g.box("panel", (s*1.36, 2.63, z + k*.38), (.06, 1.1, .05)) for k in (-1, 1)]; g.box("panel", (s*1.345, 1.65, z), (.03, .78, 1.28), tone=.8, grain=1); g.box("brass", (s*1.30, 3.35, z), (.05, .03, 1.0))
        g.box("panel", (s*1.32, 2.0, 0), (.06, .06, L)); g.box("panel", (s*1.32, 3.32, 0), (.05, .22, L), tone=.9); g.box("gold", (s*1.445, 3.42, 0), (.01, .03, L)); g.box("gold", (s*1.445, 1.9, 0), (.01, .03, L)); text(g, "gold", "RED HOLLOW & MERCY", np.array([s*1.44, 3.62, 0]), 6.2, Y(-90*s), height=.24)
        for k, z in enumerate(ws[:-1] + .66):   # benches facing forward
            x = s*.86; g.box("velvet", (x, F + .42, z), (.92, .12, .46)); g.box("velvet", (x, F + .78, z + .22), (.92, .72, .10), rot("x", -8)); g.box("panel", (x, F + .19, z), (.86, .36, .40), tone=.7); g.box("panel", (x - s*.47, F + .55, z + .05), (.05, .5, .5)); g.box("panel", (x, F + 1.16, z + .28), (.94, .06, .08))
    for e in (-1, 1):
        wall(g, "panel", -1.38, 1.38, 4.0, [(-.42, .42, F, 3.3)], I3 if e < 0 else Y(180), np.array([0, 0, e*L/2 + (0 if e < 0 else 0)]), .06, F - .25)
        [g.cyl("iron", (s*1.3, F, e*(L/2 + .75)), (s*1.3, F + 1, e*(L/2 + .75)), .018, 6) for s in (-1, 1)]; [g.box("iron", (s*.95, F + 1, e*(L/2 + .75)), (.75, .04, .04)) for s in (-1, 1)]; g.box("trim", (0, 3.95, e*(L/2 + .5)), (2.8, .06, 1.0))
    for sg, mat in ((1, "tar"), (-1, "panel")):
        P = [[(x, 3.95 + .32*(1 - (x/1.55)**2) - (.05 if sg < 0 else 0), z) for x in np.linspace(-1.5, 1.5, 11)] for z in np.linspace(L/2 + .1, -L/2 - .1, 12)]; g.grid(mat, P); m, a, n, u, c = g.parts[-1]; a, n = (a, n) if n[..., 1].mean()*sg > 0 else (a[:, ::-1], -n[:, ::-1]); g.parts[-1] = (m, a, n, u, c)
    g.box("deck", (0, 4.36, 0), (.5, .04, L)); [g.box("panel", (0, 4.18, z), (2.7, .06, .06)) for z in np.arange(-L/2 + 1, L/2, 1.32)]
    c = [("w", (s*1.41, 1.6, 0), (.05, .52, L/2)) for s in (-1, 1)] + [("w", (s*1.41, 3.6, 0), (.05, .42, L/2)) for s in (-1, 1)] + [("w", (0, 4.1, 0), (1.45, .08, L/2)), ("w", (0, 1.1, 0), (1.4, .1, L/2 + .8))] + [("w", (s*.92, F + .6, z + .2), (.48, .58, .09)) for s in (-1, 1) for z in ws[:-1] + .66] + [("w", (s*.92, 2.6, e*L/2), (.5, 1.4, .05)) for s in (-1, 1) for e in (-1, 1)]
    return g, c
def tender():
    g = Geo(); L = 6; frame(g, L); 
    for s in (-1, 1): g.box("train_black", (s*1.3, 1.95, 0), (.06, 1.5, L - .4)); g.box("gold", (s*1.335, 2.55, 0), (.005, .03, L - .8)); text(g, "gold", "R.H. & M.", np.array([s*1.335, 2.0, 0]), 2.4, Y(-90*s), height=.4)
    g.box("train_black", (0, 1.95, L/2 - .2), (2.6, 1.5, .06)); g.box("train_black", (0, 1.5, .4), (2.55, .7, L - 1.6)); boards(g, "deck", -1.3, 1.3, -L/2, L/2, 1.2, along="x", dark=.5); n = noise
    for _ in range(170): x, z = RNG.uniform(-1.15, 1.15), RNG.uniform(-1.6, 2.6); r = RNG.uniform(.09, .17); g.box("coal", (x, 1.85 + .45*(1 - (x/1.4)**2)*(1 - ((z-.5)/2.8)**2) + RNG.uniform(-.06, .06), z), (r*1.6, r, r*1.3), rot("y", RNG.uniform(0, 360)) @ rot("x", RNG.uniform(-40, 40)), RNG.uniform(.6, 1.4))
    return g, [("m", (0, 1.7, .4), (1.32, .95, 2.4))]
def loco():
    g = Geo(); r, yb = .78, 2.05; g.lathe("train_black", [(-6.0, .0001), (-6.0, r*.9), (-5.9, r + .03), (-4.6, r + .03), (-4.6, r), (1.2, r), (1.2, r + .12), (2.6, r + .12), (2.6, .0001)], "z", (0, yb, 0), 36); [g.lathe("brass", [(z - .035, r + .001), (z - .035, r + .02), (z + .035, r + .02), (z + .035, r + .001)], "z", (0, yb, 0), 36) for z in (-4.6, -3.1, -1.6, -.1)]
    g.lathe("train_black", [(2.8, .22), (3.4, .22), (3.6, .30), (4.35, .52), (4.45, .54), (4.6, .40), (4.6, .0001)], "y", (0, 0, -5.2), 28); g.lathe("brass", [(4.33, .53), (4.40, .56), (4.47, .53)], "y", (0, 0, -5.2), 28)   # flared chimney
    for z, h in ((-3.7, .75), (-1.0, .62)): g.lathe("brass", [(2.75, .30), (2.8, .28), (2.8 + h*.6, .27), (2.8 + h*.9, .18), (2.8 + h, .0001)], "y", (0, 0, z), 24)
    g.cyl("train_black", (0, 2.85, -2.3), (0, 3.1, -2.3), .10, 12); g.lathe("brass", [(3.1, .15), (3.15, .14), (3.3, .09), (3.36, .0001)], "y", (0, 0, -2.3), 16)
    g.box("train_black", (0, 3.05, -6.05), (.44, .5, .40)); g.cyl("lamp_glass", (0, 3.05, -6.26), (0, 3.05, -6.28), .17, 20); g.lathe("brass", [(-6.27, .17), (-6.32, .20), (-6.27, .20)], "z", (0, 3.05, 0), 20)
    # Cab
    for s in (-1, 1): wall(g, "train_red", 2.6, 4.9, 3.9, [(3.1, 4.4, 2.6, 3.4)], np.array([[0, 0, 1], [0, 1, 0], [1, 0, 0]], float), np.array([s*1.35, 0, 0]), .05, 1.2); g.box("gold", (s*1.41, 2.4, 3.75), (.01, .03, 2.2))
    wall(g, "train_red", -1.35, 1.35, 3.9, [(-1.15, -.65, 2.7, 3.4), (.65, 1.15, 2.7, 3.4)], I3, np.array([0, 0, 2.6]), .05, 1.2); P = [[(x, 3.9 + .25*(1 - (x/1.6)**2), z) for x in np.linspace(-1.6, 1.6, 9)] for z in (5.4, 2.3)]; g.grid("train_black", P); m, a, n, u, c = g.parts[-1]; g.tris("train_black", a[:, ::-1] + [0, -.03, 0], u[:, ::-1])
    if n[..., 1].mean() < 0: g.parts[-2] = (m, a[:, ::-1], -n[:, ::-1], u[:, ::-1], c[:, ::-1]); g.parts[-1] = (m, a + [0, -.03, 0], n, u, c)
    boards(g, "deck", -1.35, 1.35, 2.4, 5.2, 1.2, along="x", dark=.6); g.cyl("ember", (0, 1.75, 2.68), (0, 1.75, 2.70), .22, 18); g.lathe("train_black", [(2.68, .24), (2.75, .27), (2.68, .30)], "z", (0, 1.75, 0), 18)
    g.box("train_black", (0, 2.1, 2.665), (1.28, 1.75, .05)); [g.cyl("brass", (sx*.58, y, 2.66), (sx*.58, y, 2.71), .018, 8) for sx in (-1, 1) for y in np.arange(1.35, 2.95, .2)]; [tube(g, "brass", [(x, 2.95, 2.72), (x, 2.4, 2.74), (x*1.2, 1.9, 2.71)], .012, 6) for x in (-.22, .28)]; [g.cyl("train_red", (x, 2.32, 2.68), (x, 2.32, 2.76), .055, 12) for x in (-.35, 0, .38)]
    for x, y in ((-.45, 2.6), (.1, 2.75), (.45, 2.55)): g.cyl("brass", (x, y, 2.66), (x, y, 2.75), .09, 16); g.cyl("bone", (x, y, 2.75), (x, y, 2.755), .075, 16)
    # Running gear
    [g.box("train_black", (s*.62, 1.0, -.6), (.12, .34, 10.6)) for s in (-1, 1)]; [g.box("train_black", (s*1.15, 1.75, -1.8), (.5, .05, 8.6)) for s in (-1, 1)]
    for z in (-1.6, 1.3):
        for s in (-1, 1):
            c = (s*.80, .86, z); g.lathe("train_red", [(-.04, .72), (.04, .72), (.04, .80), (-.04, .80), (-.04, .72)], "x", c, 32); g.lathe("steel", [(-.05, .80), (-.05, .86), (.05, .86), (.05, .80)], "x", c, 32); g.cyl("train_red", (s*.74, .86, z), (s*.88, .86, z), .13, 14); [beam(g, np.array(c) + [0, .1*np.cos(a), .1*np.sin(a)], np.array(c) + [0, .73*np.cos(a), .73*np.sin(a)], .04, .05, "train_red", 1) for a in np.arange(0, 6.2, np.pi/6)]
        g.cyl("train_black", (-.8, .86, z), (.8, .86, z), .07, 10)
    for s in (-1, 1): beam(g, (s*.95, 1.05, -1.6), (s*.95, 1.05, 1.3), .05, .10, "steel", 1); beam(g, (s*.98, .82, -4.4), (s*.98, 1.05, -1.6), .05, .09, "steel", 1); g.cyl("train_black", (s*.98, .85, -5.4), (s*.98, .85, -4.4), .20, 18)
    bogie(g, -4.9); g.box("train_red", (0, .95, -6.3), (2.5, .30, .20))
    for x in np.linspace(-1.15, 1.15, 13): beam(g, (x, .92, -6.4), (x*.25, .16, -7.6 + abs(x)*.55), .05, .05, "train_red", 1)
    return g, [("m", (0, yb, -1.7), (r, r, 4.4)), ("m", (0, 2, 2.65), (1.35, .8, .06)), ("m", (-1.38, 1.9, 3.75), (.05, .7, 1.15)), ("m", (1.38, 1.9, 3.75), (.05, .7, 1.15))]
RAIL = 120.
def railway():
    g = Geo(); xs = np.concatenate([np.linspace(-90, -14, 20), np.linspace(-12, 12, 17), np.linspace(14, 90, 20)]); zs = np.linspace(RAIL/2, -RAIL/2, 81); X, Z = np.meshgrid(xs, zs); a = Z/RAIL*2*np.pi; n = noise(np.cos(a)*2.2 + X*.04, np.sin(a)*2.2 + X*.013, 4, 3); far = np.clip((np.abs(X) - 14)/70, 0, 1)
    Yy = -.42 + .5*n*np.clip((np.abs(X) - 3)/8, 0, 1) + far**1.6*(15 + 15*n); C = np.ones((*X.shape, 4)); C[..., 3] = np.clip(.5 + n, 0, 1); C[..., :3] = (.9 + .15*n)[..., None]
    f = Geo(); f.grid("ground", np.stack([X, Yy, Z], 2), C=np.clip(C, 0, 1)); from nature import fix; fix(f, 3); g.add(f)
    for z0, z1 in zip(np.linspace(-60, 60, 25)[:-1], np.linspace(-60, 60, 25)[1:]):
        p = [(-2.3, -.45), (-1.35, -.10), (1.35, -.10), (2.3, -.45)]
        for (xa, ya), (xb, yb) in zip(p[:-1], p[1:]): g.tris("gravel", [[(xa, ya, z0), (xa, ya, z1), (xb, yb, z1)], [(xa, ya, z0), (xb, yb, z1), (xb, yb, z0)]])
    for z in np.arange(-59.7, 60, .6): g.box("trim", (RNG.uniform(-.04, .04), -.08, z), (2.4, .13, .22), Y(RNG.normal(0, 1)), RNG.uniform(.30, .5), 0)
    for s in (-1, 1): g.box("steel", (s*.75, .02, 0), (.07, .10, 120)); g.box("steel", (s*.75, -.02, 0), (.13, .02, 120))
    return g, []
def pole():
    g = Geo(); g.cyl("trim", (0, -.6, 0), (0, 7.2, 0), .13, 10, .10); [g.box("trim", (0, y, -.1), (1.9, .11, .10)) for y in (6.4, 6.9)]; [g.lathe("glass_clear", [(y + .05, .03), (y + .10, .04), (y + .17, .025), (y + .17, .0001)], "y", (x, 0, -.1), 8) for y in (6.4, 6.9) for x in (-.8, -.4, .4, .8)]; return g, []

# --- Mission 6: ranch
def gate_mercy(): return T.gate("MERCY"), []
def gate_ranch(): return T.gate("RANCH DUNN"), []
def windmill():
    g = Geo()
    for sx in (-1, 1):
        for sz in (-1, 1): beam(g, (sx*1.3, 0, sz*1.3), (sx*.25, 9, sz*.25), .12, .12)
    for y in (1.8, 3.6, 5.4, 7.2):
        r = 1.3 - 1.05*y/9
        for a in range(4): g.box("trim", Y(a*90) @ [0, y, r], (r*2, .08, .06), Y(a*90)); beam(g, Y(a*90) @ [-r, y, r], Y(a*90) @ [r*.8, y + 1.7, r*.8], .05, .03)
    boards(g, "deck", -.6, .6, -.6, .6, 8.8); g.cyl("iron", (0, 9.2, -.5), (0, 9.2, 1.0), .05, 8); g.box("iron", (0, 9.2, 0), (.2, .25, .5))
    for k in range(16): a = k*22.5; g.box("steel", rot("z", a) @ [0, .95, 0] + [0, 9.2, -.55], (.26, 1.1, .015), rot("z", a) @ rot("y", 28), tone(.6, 1.1))
    for r in (.5, 1.35): g.lathe("iron", [(-.57, r - .012), (-.57, r + .012), (-.54, r + .012), (-.54, r - .012), (-.57, r - .012)], "z", (0, 9.2, 0), 32)
    g.box("steel", (0, 9.2, 1.7), (.02, .75, 1.3)); g.cyl("iron", (0, 9.2, 1.0), (0, 9.2, 1.2), .02, 6); g.cyl("iron", (0, 0, 0), (0, 9, 0), .02, 6); return g, [("w", (0, .6, 0), (1.25, .08, 1.25))]
def well():
    g = Geo()
    for k in range(5):
        for a in range(14): g.box("stone", Y(a*360/14 + (k % 2)*12.8) @ [0, .10 + k*.19, .78], (.345, .185, .26), Y(a*360/14 + (k % 2)*12.8), tone(.75, 1.05))
    g.lathe("soot", [(.35, .0001), (.35, .70)], "y", n=20); [g.box("trim", (s*.85, 1.2, 0), (.13, 2.4, .13), grain=1) for s in (-1, 1)]; g.cyl("trim", (-.95, 1.75, 0), (.95, 1.75, 0), .09, 12); g.cyl("rope", (0, 1.75, .09), (0, .9, .09), .012, 6); roof(g, -.95, .95, -.75, .75, 2.4, .55, "x", over=.2); g.lathe("trim", [(.95, .12), (1.2, .15)], "y", (0, 0, .1), 14); return g, [("s", (0, .5, 0), (.88, .5, .88))]
def hay():
    g = Geo()
    for (x, y, z, a) in ((-.62, .24, 0, 2), (.60, .24, .04, -3), (-.05, .72, .02, 4)): g.box("hay", (x, y, z), (1.15, .46, .62), Y(a), tone(.85, 1.05), 0); [g.box("rope", (x + k*.3, y, z), (.02, .475, .635), Y(a)) for k in (-1, 1)]
    for _ in range(90): a = RNG.uniform(0, 360); g.box("hay", (RNG.uniform(-1.4, 1.4), RNG.uniform(.01, .03), RNG.uniform(-.7, .7)), (RNG.uniform(.12, .3), .008, .012), Y(a) @ rot("z", RNG.uniform(-12, 12)), tone(.8, 1.2))
    return g, [("w", (0, .24, 0), (1.18, .24, .31)), ("w", (-.05, .72, 0), (.58, .24, .31))]

# --- Mission 7: mine. One long cave: gallery, cavern, gallery.
def mc(z): z = np.asarray(z, float); return 1.6*np.sin(z*.09)*np.clip(-z/20, 0, 1)*np.clip((z + 116)/20, 0, 1)
def mr(z):   # half width, height
    z = np.asarray(z, float); k = np.clip(1 - np.abs(z + 61)/19, 0, 1); k = np.sqrt(np.clip(k*(2 - k), 0, 1))**1.5; return 2.3 + 12.7*k, 2.9 + 7.6*k
def mine_cave():
    g = Geo(); zs = np.concatenate([np.arange(6, -40, -.8), np.arange(-40, -82, -1.1), np.arange(-82, -122, -.8)]); th = np.radians(np.linspace(-28, 208, 47)); w, h = mr(zs); P = np.zeros((len(zs), len(th), 3))
    for i, t in enumerate(th):
        n1 = noise(zs*.22 + 5, np.full(len(zs), t*1.6), 7, 4); n2 = noise(zs*.9, np.full(len(zs), t*4.2), 8, 3); r = 1 + (n1*.22 + n2*.10)
        x = np.cos(t)*np.abs(np.cos(t))**-.25*w*r if abs(np.cos(t)) > 1e-3 else 0*zs; P[:, i] = np.stack([mc(zs) + x, np.sin(t)*np.abs(np.sin(t))**-.15*(h - .7)*r + .7 if abs(np.sin(t)) > 1e-3 else 0*zs + .7, zs], 1)
    P[..., 1] = np.maximum(P[..., 1], -.25); n = noise(P[..., 0]*.4 + P[..., 1]*.3, P[..., 2]*.4, 3); C = np.ones((*P.shape[:2], 4)); C[..., :3] = (.82 + .35*n)[..., None]
    g.grid("mine_rock", P, C=np.clip(C, 0, 1)); m, a, nn, u, c = g.parts[-1]; ce = np.stack([mc(a[..., 2]), a[..., 1]*0 + 1.5, a[..., 2]], 2); inward = ((ce - a)*nn).sum(2).mean() > 0
    g.parts[-1] = (m, a if inward else a[:, ::-1], nn if inward else -nn[:, ::-1], (u if inward else u[:, ::-1])/3.2, c if inward else c[:, ::-1])
    xs = np.linspace(-1.35, 1.35, 41); Zf, Xf = np.meshgrid(zs, xs, indexing="ij"); Xw = mc(Zf) + Xf*mr(Zf)[0]; q = noise(Xw*.5, Zf*.5, 2); f = Geo(); f.grid("gravel", np.stack([Xw, .05*q - .02, Zf], 2), C=np.concatenate([np.repeat((.75 + .3*q)[..., None], 3, 2).clip(0, 1), np.ones((*q.shape, 1))], 2)); from nature import fix; fix(f, 2.2); g.add(f)
    for z0 in (6, -121.4): W_, H_ = 6, 7; g.box("mine_rock", (mc(z0), 2, z0), (W_, H_, .4))
    # Veins of gold ore in the cavern
    for _ in range(60):
        z = RNG.uniform(-74, -48); s = RNG.choice([-1, 1]); y = RNG.uniform(.6, 4); k = int(np.argmin(np.abs(zs - z))); j = int(np.argmin(np.abs(P[k, :, 1] - y) + (np.sign(P[k, :, 0] - mc(z)) != s)*99)); r = RNG.uniform(.06, .22); g.box("ore", P[k, j], (r*2, r, r*1.4), rot("y", RNG.uniform(0, 360)) @ rot("x", RNG.uniform(-40, 40)))
    g.smooth(60); col = []
    for z in np.arange(4, -121, -4.):
        for s in (-1, 1):
            f0, f1 = (mc(zz) + s*(mr(zz)[0] + .1) for zz in (z + 2, z - 2)); L = np.hypot(f1 - f0, 4); a = np.degrees(np.arctan2(f1 - f0, -4)); col.append(("s", ((f0+f1)/2 + s*.6, 3, z), (.6, 3, L/2 + .1), a - 180))
        col.append(("s", (float(mc(z)), float(mr(z)[1]) + .6, z), (float(mr(z)[0]), .5, 2.1)))
    return g, col
def mineframe(lamp=False):
    g = Geo(); [beam(g, (s*1.72, 0, 0), (s*1.50, 2.45, 0), .22, .22) for s in (-1, 1)]; g.box("trim", (0, 2.55, 0), (3.6, .24, .24), grain=0, tone=.9); [beam(g, (s*1.55, 1.9, 0), (s*.95, 2.45, 0), .10, .10) for s in (-1, 1)]; [g.box("trim", (x, 2.70, .0), (.24, .05, 2.4), rot("x", RNG.uniform(-2, 2)), tone(.6, .9)) for x in np.arange(-1.5, 1.6, .5)]
    if lamp: q, _ = lantern(); g.add(q, I3, (.55, 1.99, -.1)); g.cyl("iron", (.55, 2.3, -.1), (.55, 2.45, -.1), .006, 5)
    return g, [("w", (s*1.6, 1.2, 0), (.13, 1.2, .13)) for s in (-1, 1)]
def mineframe_lamp(): return mineframe(True)
def minerail():
    g = Geo(); [g.box("trim", (0, .03, z), (1.2, .08, .16), Y(RNG.normal(0, 2)), RNG.uniform(.4, .7), 0) for z in np.arange(-4.7, 5, .75)]; [g.box("iron", (s*.42, .11, 0), (.05, .07, 10), grain=2) for s in (-1, 1)]; return g, []
def minecart():
    g = Geo(); y0, y1 = .38, 1.12; q = lambda k, y: np.array([[-.42 - k, y, -.62 - k], [.42 + k, y, -.62 - k], [.42 + k, y, .62 + k], [-.42 - k, y, .62 + k]]); A, B, A2, B2 = q(0, y0), q(.14, y1), q(-.03, y0 + .03), q(.11, y1)
    for i in range(4): j = (i+1) % 4; g.tris("iron", [[A[i], B[i], B[j]], [A[i], B[j], A[j]]]); g.tris("iron", [[A2[i], B2[j], B2[i]], [A2[i], A2[j], B2[j]]]); beam(g, B[i], B[j], .06, .06, "steel", .7); beam(g, A[i], B[i], .05, .05, "steel", .7)
    g.box("iron", (0, y0, 0), (.84, .03, 1.24)); [g.lathe("steel", [(-.03, .0001), (-.03, .17), (.03, .17), (.03, .0001)], "x", (s*.42, .30, z), 18) for s in (-1, 1) for z in (-.38, .38)]; g.box("trim", (0, .33, 0), (.6, .08, 1.3))
    for _ in range(46): x, z = RNG.uniform(-.42, .42), RNG.uniform(-.6, .6); r = RNG.uniform(.08, .17); g.box(RNG.choice(["mine_rock", "mine_rock", "ore"]), (x, 1.08 + .16*(1 - (x/.6)**2)*(1 - (z/.8)**2), z), (r*1.5, r, r*1.2), rot("y", RNG.uniform(0, 360)) @ rot("x", RNG.uniform(-40, 40)), RNG.uniform(.7, 1.2))
    return g, [("m", (0, .70, 0), (.54, .50, .74))]
def scaffold():
    g = Geo(); H = 3.0; boards(g, "deck", -2.4, 2.4, -1.1, 1.1, H, along="x", w=.24, th=.06)
    for x in (-2.25, 0, 2.25): [g.box("trim", (x, H/2, z), (.16, H, .16), grain=1, tone=tone()) for z in (-.95, .95)]; g.box("trim", (x, H - .12, 0), (.12, .16, 2.2))
    for x in (-1.13, 1.13): [beam(g, (x - 1.1, .2, z), (x + 1.1, H - .3, z), .07, .07) for z in (-.98, .98)]
    [g.box("trim", (2.7, y, .3), (.05, .05, .5)) for y in np.arange(.3, H, .33)]; [g.box("trim", (2.7, H/2 + .3, .3 + s*.25), (.06, H + .6, .06), rot("z", 0), grain=1) for s in (-1, 1)]; [g.box("trim", (x, H + .45, -1.02), (4.6 if x == 0 else .08, .10 if x == 0 else .9, .06)) for x in (0, -2.2, 2.2)]; g.box("trim", (0, H + .85, -1.02), (4.6, .09, .06))
    return g, [("w", (0, H - .05, 0), (2.4, .06, 1.1))]
def orepile():
    g = Geo()
    for _ in range(150):
        a, q = RNG.uniform(0, 6.28), np.sqrt(RNG.random()); x, z = np.cos(a)*q*1.25, np.sin(a)*q*.75; r = RNG.uniform(.13, .32); g.box(RNG.choice(["mine_rock", "mine_rock", "mine_rock", "ore"]), (x, .95*(1 - q**1.6) + RNG.uniform(-.05, .05), z), (r*1.5, r, r*1.25), rot("y", RNG.uniform(0, 360)) @ rot("x", RNG.uniform(-50, 50)), RNG.uniform(.7, 1.15))
    return g, [("s", (0, .42, 0), (1.05, .44, .5))]
def cage():
    """Barred gate of the miners' dormitory."""
    g = Geo(); [g.cyl("iron", (x, 0, 0), (x, 2.4, 0), .018, 8) for x in np.arange(-1.4, 1.41, .14)]; [g.box("iron", (0, y, 0), (2.9, .07, .05)) for y in (.08, 1.1, 2.4)]; g.box("trim", (0, 2.6, 0), (3.4, .3, .3)); [g.box("trim", (s*1.6, 1.3, 0), (.26, 2.6, .28), grain=1) for s in (-1, 1)]; g.box("steel", (.5, 1.1, -.05), (.22, .3, .08)); return g, []

# --- Mission 8: gorge and rope bridge (z from -12 to -52)
Z0, Z1, DEEP = -12., -52., 44.
def sag(z): return -1.5*(1 - ((np.asarray(z, float) + 32)/20)**2)
def gorge():
    g = Geo(); xs = np.linspace(-80, 80, 161); from nature import fix
    e = lambda x, k: noise(x*.06 + k*9, x*0 + k, 5, 3)*4*np.clip((np.abs(x) - 3)/10, 0, 1)
    def edge(s, u): x = xs; return (Z0 + .6 + e(x, 1) if s > 0 else Z1 - .6 + e(x, 2)) - s*u
    for s in (1, -1):
        prof = [(-.6, 0), (0, -.25), (.3, -1.2), (.7, -3), (.9, -5), (1.6, -7.5), (2.0, -10), (2.1, -13), (3.2, -16), (3.6, -20), (4.0, -25), (5.5, -30), (6.0, -36), (9, -DEEP + 2), (13, -DEEP + .5), (21, -DEEP)]
        P = np.zeros((len(prof), len(xs), 3)); C = np.ones((len(prof), len(xs), 4))
        for j, (u, y) in enumerate(prof): n1, n2 = noise(xs*.09, np.full(len(xs), y*.09 + s*20), 3), noise(xs*.42, np.full(len(xs), y*.4 + s*20), 4, 3); k = min(1, max(0, -y)/3); P[j] = np.stack([xs, np.full(len(xs), y) + n2*.4*k, edge(s, u) - s*(n1*2.2 + n2*.8)*k], 1); C[j, :, :3] = (.78 + .20*np.sin(y*1.2 + n1*3) + .15*n2)[:, None]
        g.grid("cliff", P, C=np.clip(C, 0, 1)); m, a, n, u, c = g.parts[-1]
        if (n[..., 2]*-s).mean() < 0: a, n, u, c = a[:, ::-1], -n[:, ::-1], u[:, ::-1], c[:, ::-1]
        g.parts[-1] = (m, a, n, u/6, c)
        rows = np.concatenate([[0, .8, 1.8, 3], np.linspace(4.5, 60, 38)]); P = np.stack([np.stack([xs, noise(xs*.3, xs*0 + r*.3, 2)*.08*(np.abs(xs) > 2.5)*min(1, r/2) - .012 + np.clip((np.abs(xs) - 25)/40, 0, 1)*3*np.clip(r/20, 0, 1), edge(s, -.6) + s*r + (0 if r < 60 else 0)], 1) for r in rows]); n = noise(P[..., 0]*.07, P[..., 2]*.07, 1); C = np.ones((*n.shape, 4)); C[..., 3] = np.clip(.5 + n, 0, 1); f = Geo(); f.grid("ground", P, C=C); fix(f, 2.5); g.add(f)
    g.box("river", (0, -DEEP + 1.1, -32), (160, .02, 26), grain=0); g.smooth(55)
    return g, [("d", (0, -22, Z0 + 26), (80, 21.95, 26)), ("d", (0, -22, Z1 - 26), (80, 21.95, 26))]
def bridge(cut=False):
    g = Geo(); posts(g)
    if not cut:
        for z in np.arange(Z0 - .15, Z1, -.27):
            if RNG.random() > .05: g.box("deck", (RNG.normal(0, .02), float(sag(z)) - .03, z), (1.7, .045, .22), Y(RNG.normal(0, 1.5)) @ rot("x", np.degrees(np.arctan2(-1.5*2*(z+32)/400, 1))), tone(.55, .95), 0)
        zz = np.linspace(Z0, Z1, 41)
        for s in (-1, 1):
            tube(g, "rope", [(s*.80, float(sag(z)) - .07, z) for z in zz], .035, 6); tube(g, "rope", [(s*.95, float(sag(z)) + 1.05 + .28*((z+32)/20)**2, z) for z in zz], .030, 6)
            for z in np.arange(Z0 - .8, Z1, -.8): g.cyl("rope", (s*.80, float(sag(z)) - .05, z), (s*.95, float(sag(z)) + 1.05 + .28*((z+32)/20)**2, z), .011, 5, caps=False)
    else:   # hangs from the far side
        for k in np.arange(.3, 34, .27): RNG.random() > .12 and g.box("deck", (RNG.normal(0, .06), -k, Z1 + .9 + .5*np.sin(k*.5)), (1.7, .22, .045), rot("z", RNG.normal(0, 5)), tone(.55, .95), 0)
        for s in (-1, 1): tube(g, "rope", [(s*.8, -k, Z1 + .85 + .5*np.sin(k*.5)) for k in np.linspace(0, 36, 40)], .035, 6)
    return g, [] if cut else [("w", (0, float(sag(z)) - .08, z), (.85, .06, 2.05)) for z in np.arange(Z0 - 2, Z1, -4)]
def posts(g):
    for z in (Z0 + .25, Z1 - .25):
        for s in (-1, 1): g.cyl("trim", (s*1.05, -1, z), (s*1.02, 1.75, z), .15, 12, .13); [g.lathe("rope", [(y, .16), (y + .04, .175), (y + .08, .16)], "y", (s*1.03, 0, z), 12) for y in (1.22, 1.3, 1.38, .02, .1)]; tube(g, "rope", [(s*1.03, 1.35, z), (s*1.6, .05, z + (4 if z > -30 else -4))], .03, 6); g.cyl("trim", (s*1.6, -.2, z + (4 if z > -30 else -4)), (s*1.62, .35, z + (4 if z > -30 else -4)), .07, 8)
def ropebridge(): return bridge()
def ropebridge_cut(): return bridge(True)
def cabin():
    g = Geo(); W, zf, D = 5.6, -2.1, 5.0
    for s, R, t, ho in ((0, I3, (0, 0, zf), [(-.55, .55, 0, 2.1), (1.2, 2.0, 1.1, 1.8)]), (1, Y(180), (0, 0, zf + D), []), (2, Y(90), (-W/2, 0, zf + D/2), [(-.4, .4, 1.1, 1.8)]), (3, Y(-90), (W/2, 0, zf + D/2), [])):
        L = W/2 if s < 2 else D/2
        for k in range(11):
            y = .13 + k*.235; sp = [(-L - .22, L + .22)]
            for a, b, c, d in ho:
                if c < y < d: sp = [q for p, r in sp for q in ((p, min(r, a)), (max(p, b), r)) if q[1] - q[0] > .05]
            for a, b in sp: g.cyl("trim", R @ np.array([a, y, 0]) + t, R @ np.array([b, y, 0]) + t, .125, 10)
    g.box("soot", (0, 1.05, zf + .1), (1.1, 2.1, .02)); roof(g, -W/2, W/2, zf, zf + D, 2.65, 1.5, over=.5); [[g.cyl("trim", (-W/2*(1 - k/6.), 2.75 + k*.24, z), (W/2*(1 - k/6.), 2.75 + k*.24, z), .125, 10) for k in range(6)] for z in (zf, zf + D)]; return g, [("w", (0, 1.3, zf + D/2), (W/2, 1.3, D/2))]

# --- Mission 9: centre of Mercy at noon
def clocktower():
    g = Geo(); W, zf = 4.6, -2.3; wall_ = lambda R, t, ho: clapboard(g, "siding_white", -W/2, W/2, 0, 8.6, 0, ho, R, t)
    wall_(I3, (0, 0, zf), [(-.75, .75, 0, 2.7)]); [wall_(R, t, []) for R, t in ((Y(180), (0, 0, zf + W)), (Y(90), (-W/2, 0, zf + W/2)), (Y(-90), (W/2, 0, zf + W/2)))]
    door(g, 0, zf, 1.3, 2.4, .1); [g.box("trim_white", (sx*W/2, 4.3, zf + W/2 + sz*W/2), (.22, 8.6, .22), grain=1) for sx in (-1, 1) for sz in (-1, 1)]
    for y in (3.1, 8.6): [g.box("trim_white", Y(a*90) @ [0, y, W/2 + .1] + [0, 0, zf + W/2], (W + .5, .22, .3), Y(a*90)) for a in range(4)]
    for a in range(4):
        R = Y(a*90); o = np.array([0, 6.6, zf + W/2]); f = lambda p: R @ np.asarray(p, float) + o; zc = -W/2 - .10
        g.lathe("trim_white", [(zc + .1, 1.42), (zc - .06, 1.42), (zc - .06, 1.28), (zc, 1.26)], "z", o, 40, R=R); g.lathe("bone", [(zc, .0001), (zc, 1.28)][::-1], "z", o, 40, R=R); g.lathe("bone", [(zc - .01, .0001), (zc - .005, 1.28)], "z", o, 40, R=R)
        for h in range(12): b = np.radians(h*30); g.box("sign_paint", f([np.sin(b)*1.08, np.cos(b)*1.08, zc - .02]), (.05 if h % 3 else .08, .22, .02), R @ rot("z", -h*30))
        g.box("sign_paint", f([-.02, .33, zc - .04]), (.09, .72, .02), R @ rot("z", 2)); g.box("sign_paint", f([0, .48, zc - .055]), (.055, 1.02, .02), R); g.lathe("brass", [(zc - .07, .0001), (zc - .07, .06), (zc - .03, .07)], "z", o, 14, R=R)
    for sx in (-1, 1):
        for sz in (-1, 1): g.box("trim_white", (sx*1.7, 9.7, zf + W/2 + sz*1.7), (.24, 2.1, .24), grain=1)
    for k in range(4): b = np.array([[-2.5, 10.7, -2.5], [2.5, 10.7, -2.5]]) @ Y(k*90).T + [0, 0, zf + W/2]; g.tris("shingle", [[b[1], b[0], [0, 13.6, zf + W/2]]]); g.box("trim_white", Y(k*90) @ [0, 10.68, -2.3] + [0, 0, zf + W/2], (4.9, .18, .35), Y(k*90))
    g.lathe("brass", [(9.2, .55), (9.25, .53), (9.6, .40), (10.0, .28), (10.1, .06), (10.4, .04)], "y", (0, 0, zf + W/2), 24); return g, [("w", (0, 5.5, zf + W/2), (W/2, 5.5, W/2))]
def hotel():
    g = Geo(); W, zf = 11.0, -3.0; up = [-4.2, -2.1, 2.1, 4.2]; holes = [(x-.55, x+.55, .9, 2.7) for x in up] + [(x-.52, x+.52, 4.5, 6.15) for x in up] + [(-.8, .8, 0, 2.55), (-.65, .65, 3.75, 6.1)]
    shell(g, W, 8.4, 6.9, zf, holes, [(-2.4, 1.8), (1.2, 1.8), (-2.4, 5.3), (1.2, 5.3)], "siding_blue")
    for x in up: window(g, x, 1.8, zf, 1.0, 1.7); window(g, x, 5.32, zf, .95, 1.6, shutters=True)
    door(g, 0, zf, 1.3, 2.25, .28); door(g, 0, zf, 1.0, 2.2, 3.77); porch(g, -5.5, 5.5, zf, 2.2, top=3.42, posts=6, sloped=False); boards(g, "deck", -5.55, 5.55, zf - 2.25, zf, 3.77, th=.06); g.box("trim", (0, 3.62, zf - 2.22), (11.1, .22, .06)); railing(g, -5.4, 5.4, 3.77, zf - 2.1)
    cornice(g, -W/2, W/2, 6.9, zf); sign(g, "HOTEL MERCY", 7.55, zf + .15, 5.6, .8); roof(g, -W/2, W/2, zf, zf + 8.4, 7.1, 1.6, "x"); return g, [("w", (0, 3.6, 1.2), (W/2, 3.6, 4.2)), ("w", (0, 3.7, zf - 1.1), (5.5, .1, 1.1))]
def gallows():
    g = Geo(); H = 1.9; boards(g, "deck", -2.2, 2.2, -1.6, 1.6, H, along="z"); [g.box("trim", (x, H/2, z), (.18, H, .18), grain=1) for x in (-2, 2) for z in (-1.4, 1.4)]; [beam(g, (-2, .2, z), (2, H - .2, z), .08, .08) for z in (-1.42, 1.42)]
    for k in range(7): g.box("deck", (-2.4 - k*.3, H*(1 - (k+1)/8), 0), (.32, .05, 1.1))
    [g.box("trim", (s*1.5, H + 1.6, 0), (.2, 3.2, .2), grain=1) for s in (-1, 1)]; g.box("trim", (0, H + 3.2, 0), (3.5, .22, .2)); [beam(g, (s*1.5, H + 2.5, 0), (s*.8, H + 3.15, 0), .1, .1) for s in (-1, 1)]
    for x in (-.6, .6): g.cyl("rope", (x, H + 3.1, 0), (x, H + 2.2, 0), .018, 6); th = np.linspace(0, 2*np.pi, 17); tube(g, "rope", [(x + .13*np.sin(t), H + 1.98 + .2*np.cos(t), 0) for t in th], .018, 6); g.cyl("rope", (x, H + 2.14, 0), (x, H + 2.32, 0), .035, 8)
    return g, [("w", (0, H - .05, 0), (2.2, .08, 1.6))]

# --- Missions 10 and 11: Fort Vane
def palisade():
    """Six metres of logs; walkway on the +Z side at 2.4 m."""
    g = Geo(); n = 21
    for k in range(n): x = -3 + (k + .5)*6/n; h = 4.0 + RNG.uniform(-.10, .10); r = 6/n*.52; t = RNG.uniform(.7, 1.05); g.cyl("trim", (x, -.2, 0), (x + RNG.uniform(-.02, .02), h - .28, 0), r, 9, r*.95, caps=False); g.cyl("trim", (x, h - .28, 0), (x, h, 0), r*.95, 9, .015, caps=False)
    [g.box("trim", (0, y, .19), (6, .14, .10), grain=0) for y in (.7, 3.2)]; boards(g, "deck", -3, 3, .20, 1.7, 2.4, along="x", w=.25, th=.06); [g.box("trim", (x, 1.2, 1.55), (.14, 2.4, .14), grain=1) for x in (-2.6, 0, 2.6)]; [g.box("trim", (x, 2.28, .9), (.10, .16, 1.5)) for x in (-2.6, 0, 2.6)]
    return g, [("w", (0, 1.9, 0), (3, 1.9, .16)), ("w", (0, 2.35, .95), (3, .06, .75))]
def tower():
    g = Geo(); H = 5.4; r = 1.7
    for sx in (-1, 1):
        for sz in (-1, 1): g.cyl("trim", (sx*r, 0, sz*r), (sx*r, H + 2.5, sz*r), .14, 10)
    for a in range(4):
        R = Y(a*90); [beam(g, R @ [-r, y, r], R @ [r, y + 2.2, r], .09, .09) for y in (.3, 2.8)]; [g.box("trim", R @ [0, y, r], (2*r, .14, .12), R) for y in (2.6, H - .1)]
        for k in range(6): g.box("trim", R @ [0, H + .12 + k*.17, r], (2*r, .16, .06), R, tone(.65, 1), 0)
    boards(g, "deck", -r, r, -r, r, H, th=.07)
    for k in range(4): b = np.array([[-2.2, H + 2.5, -2.2], [2.2, H + 2.5, -2.2]]) @ Y(k*90).T; g.tris("shingle", [[b[1], b[0], [0, H + 3.7, 0]]]); g.tris("shingle", [[b[0], b[1], [0, H + 3.6, 0]]])
    return g, [("w", (0, H - .05, 0), (r, .08, r)), ("w", (0, H + .55, -r), (r, .53, .06)), ("w", (0, H + .55, r), (r, .53, .06)), ("w", (-r, H + .55, 0), (.06, .53, r)), ("w", (r, H + .55, 0), (.06, .53, r))]
def gateposts(g):
    [g.cyl("trim", (s*2.75, 0, 0), (s*2.75, 5.6, 0), .24, 14) for s in (-1, 1)]; g.cyl("trim", (-3.4, 5.1, 0), (3.4, 5.1, 0), .20, 12); g.box("signboard", (0, 4.55, -.05), (3.6, .62, .07)); text(g, "sign_paint", "FORT VANE", np.array([0, 4.55, -.10]), 3.0, height=.36)
def fortgate():
    g = Geo(); gateposts(g)
    for s in (-1, 1):
        for k in range(9): g.cyl("trim", (s*(.15 + k*.29), .08, 0), (s*(.15 + k*.29), 3.9 + RNG.uniform(-.06, .06), 0), .15, 9, tone if False else None) if False else g.cyl("trim", (s*(.15 + k*.29), .08, 0), (s*(.15 + k*.29), 3.9, 0), .15, 9)
        for y in (.6, 2.0, 3.4): g.box("iron", (s*1.32, y, -.16), (2.5, .16, .03))
    g.box("trim", (0, 1.4, .22), (4.6, .22, .16)); return g, [("w", (0, 2, 0), (2.7, 2, .18))]
def fortgate_broken():
    g = Geo(); gateposts(g)
    for s in (-1, 1):
        for k in range(4): h = RNG.uniform(.5, 3.4); g.cyl("charred", (s*(2.45 - k*.29), .05, 0), (s*(2.45 - k*.29) + RNG.uniform(-.1, .1), h, RNG.uniform(-.2, .2)), .15, 9, .10)
    for _ in range(12): a = RNG.uniform(0, 180); c = np.array([RNG.uniform(-2.3, 2.3), .14, RNG.uniform(-2.6, 1.2)]); L = RNG.uniform(.6, 1.9); d = Y(a) @ [L/2, RNG.uniform(-.05, .12), 0]; g.cyl("charred", c - d, c + d, .13, 8, .09)
    return g, []
def gatling():
    g = Geo(); y = 1.08; bs = [(.052*np.cos(a), .052*np.sin(a)) for a in np.arange(6)*np.pi/3]
    for x, yy in bs: g.cyl("gun_steel", (x, y + yy, .1), (x, y + yy, -.95), .016, 8)
    for z in (-.9, -.45, -.05): g.lathe("brass", [(z - .015, .03), (z - .015, .085), (z + .015, .085), (z + .015, .03)], "z", (0, y, 0), 20)
    g.lathe("brass", [(.05, .0001), (.05, .10), (.45, .105), (.55, .07), (.56, .0001)], "z", (0, y, 0), 22); g.box("brass", (0, y + .28, .15), (.06, .40, .12)); g.cyl("iron", (.10, y, .40), (.24, y, .40), .012, 6); g.cyl("iron", (.24, y, .40), (.24, y - .12, .44), .012, 6); g.cyl("trim", (.24, y - .12, .44), (.32, y - .12, .44), .018, 8)
    [g.box("iron", (s*.13, y - .10, .05), (.03, .30, .12)) for s in (-1, 1)]; g.box("trim", (0, y - .28, .1), (.34, .12, .7)); [beam(g, (s*.14, y - .3, .3), (s*.05, .10, 1.7), .10, .13) for s in (-1, 1)]; g.cyl("iron", (-.65, .52, .05), (.65, .52, .05), .035, 8); [beam(g, (s*.14, .52, .05), (s*.12, y - .3, .05), .08, .10) for s in (-1, 1)]; [wheel(g, (s*.62, .54, .05), .54, rot("z", s*2)) for s in (-1, 1)]
    for s in (-1, 1): g.box("iron", (s*.36, y - .12, -.22), (.52, .80, .012), rot("x", 5))
    return g, [("m", (-.36, y - .12, -.22), (.26, .40, .02)), ("m", (.36, y - .12, -.22), (.26, .40, .02))]
def barracks():
    g = Geo(); W, zf = 15, -2.6; ws = [-6, -4, -2, 2, 4, 6]; shell(g, W, 6.6, 3.2, zf, [(x-.5, x+.5, .95, 2.4) for x in ws] + [(-.65, .65, 0, 2.45)], [(-1.3, 1.7), (1.3, 1.7)], "siding_dark"); [window(g, x, 1.67, zf, .9, 1.35, lit=x in (-4, 2)) for x in ws]
    door(g, 0, zf, y0=.28); porch(g, -7.4, 7.4, zf, 1.8, top=2.75, posts=7); roof(g, -W/2, W/2, zf, zf + 6.6, 3.2, 1.7, "x"); return g, [("w", (0, 2, zf + 3.3), (W/2, 2, 3.3))]
def flag():
    g = Geo(); g.cyl("trim_white", (0, 0, 0), (0, 9.5, 0), .08, 10, .05); g.lathe("gold", [(9.5, .0001), (9.55, .08), (9.62, .0001)], "y", n=12); P = [[(.06 + u*2.2, 9.3 - v*1.35 - .25*u*u, .16*np.sin(u*7 + v)*u) for u in np.linspace(0, 1, 18)] for v in np.linspace(0, 1, 7)]; C = np.ones((7, 18, 4)); C[..., :3] = (.12, .02, .02); g.grid("canvas", P, C=C); return g, []
def jail_in():
    """Corridor with three cells on each side; the player's is the first on the right."""
    g = Geo(); L, H = 12.6, 2.9; W = 8.0; S = sides(W, 0, -L)
    for k, (R, t, h) in S.items(): wall(g, "stone", -h, h, H, [(-.6, .6, 0, 2.3)] if k == "back" else [(-2.9, -2.3, 1.7, 2.3)] if k == "front" else [], R, t, .4)
    g.box("stone", (0, -.05, -L/2), (W, .1, L)); g.box("soot", (0, H + .3, -L/2), (W + 1, .1, L + 1)); boards(g, "deck", -W/2, W/2, -L, 0, H + .08, along="x", dark=.4); [g.box("trim", (0, H - .08, z), (W, .2, .2), tone=.6) for z in np.arange(-1.5, -L, -2.1)]
    door(g, 0, 0, 1.15, 2.2, 0, "door", Y(180), np.array([0, 0, -L - .1]))
    for s in (-1, 1):
        for z in (-3.4, -6.8, -10.2): g.box("stone", (s*2.65, H/2, z), (2.7, H, .3))
        for z in np.arange(-.1, -10.2, -.14):
            if s > 0 and -2.6 < z < -1.5: continue
            g.cyl("iron", (s*1.3, 0, z), (s*1.3, H, z), .016, 7)
        [g.box("iron", (s*1.3, y, -5.1), (.05, .07, 10.2)) for y in ((.05, 2.2, H - .05) if s < 0 else (H - .05, 2.2))]
        for z in (-1.7, -5.1, -8.5): g.box("deck", (s*3.45, .45, z), (.85, .06, 1.9)); g.box("sack", (s*3.45, .52, z), (.75, .10, 1.8)); g.box("sack", (s*3.45, .60, z + .75), (.6, .12, .32)); [g.box("trim", (s*3.45 + a*.36, .22, z + b*.85), (.07, .44, .07)) for a in (-1, 1) for b in (-1, 1)]
    return g, room_boxes(W, 0, -L, H, "s") + [("s", (s*2.65, H/2, z), (1.35, H/2, .15)) for s in (-1, 1) for z in (-3.4, -6.8, -10.2)]
def celldoor():
    g = Geo(); [g.cyl("iron", (0, 0, z), (0, 2.2, z), .018, 8) for z in np.arange(-.5, .51, .125)]; [g.box("iron", (0, y, 0), (.05, .07, 1.05)) for y in (.05, 1.1, 2.18)]; g.box("steel", (-.02, 1.1, .4), (.09, .26, .18)); return g, []

# --- Small things
def lantern():
    g = Geo(); g.lathe("iron", [(.0, .0001), (0, .075), (.05, .075), (.06, .05)], "y", n=16); g.lathe("lamp_glass", [(.06, .045), (.12, .062), (.20, .055), (.25, .04)], "y", n=16); g.lathe("iron", [(.25, .05), (.26, .065), (.31, .035), (.34, .0001)], "y", n=16); [g.cyl("iron", (s*.072, .04, 0), (s*.06, .28, 0), .005, 6) for s in (-1, 1)]; th = np.linspace(0, np.pi, 9); tube(g, "iron", [(.065*np.cos(t), .27 + .10*np.sin(t), 0) for t in th], .004, 5); return g, []
def walllamp():
    g = Geo(); g.box("brass", (0, 0, -.01), (.10, .18, .02)); tube(g, "brass", [(0, 0, -.02), (0, -.05, -.10), (0, .0, -.20)], .010, 8); g.lathe("brass", [(0, .0001), (0, .05), (.04, .055)], "y", (0, 0, -.20), 14); g.lathe("lamp_glass", [(.04, .035), (.10, .055), (.20, .042), (.26, .03)], "y", (0, 0, -.20), 14); return g, []
def campfire():
    g = Geo(); [g.box("stone", Y(a) @ [0, .07, .48], (.22, .16, .18), Y(a + RNG.uniform(-15, 15)), tone(.4, .7)) for a in np.arange(0, 360, 32)]; [g.cyl("charred", Y(a) @ [0, .05, .4], Y(a) @ [0, .32, -.06], .05, 8, .035) for a in (10, 85, 160, 235, 300)]; [g.box("ember", (RNG.uniform(-.2, .2), .05, RNG.uniform(-.2, .2)), (.09, .05, .07), Y(RNG.uniform(0, 90))) for _ in range(9)]; return g, []
def powder():
    g = Geo(); barrel(g, (0, .45, 0), .27, .9, .3); g.parts = [("powder_red" if m == "barrel_wood" else m, *r) for m, *r in g.parts]; [text(g, "sign_white", "POUDRE", R @ np.array([0, .47, -.325]), .36, R, height=.10, depth=.012) for R in (I3,)]; tube(g, "rope", [(0, .9, 0), (.03, 1.0, .02), (.08, 1.05, .0)], .008, 6); return g, []
def padlock():
    g = Geo(); g.box("steel", (0, .09, 0), (.16, .18, .07)); g.box("brass", (0, .08, -.04), (.05, .07, .01)); th = np.linspace(0, np.pi, 11); tube(g, "steel", [(.055*np.cos(t), .18 + .08*np.sin(t), 0) for t in th], .013, 8); return g, []
def ropeknot():
    g = Geo(); [tube(g, "rope", [(.10*np.cos(t), .10 + y + .02*np.sin(t*2), .10*np.sin(t)) for t in np.linspace(0, 2*np.pi, 15)], .034, 7) for y in np.arange(0, .56, .065)]; tube(g, "rope", [(0, 0, -.1), (0, .35, -.16), (0, .7, -.1)], .04, 8); return g, []
def register():
    g = Geo(); g.box("leather", (0, 0, 0), (.24, .05, .33), tone=.45); g.box("paper", (.006, 0, 0), (.225, .042, .315)); [g.box("brass", (s*.105, 0, t*.15), (.035, .054, .035)) for s in (-1, 1) for t in (-1, 1)]; g.box("gold", (0, .027, 0), (.12, .002, .03)); return g, []
def key():
    g = Geo(); g.lathe("brass", [(-.008, .025), (-.008, .04), (.008, .04), (.008, .025), (-.008, .025)], "z", (0, .06, 0), 18); g.cyl("brass", (0, .03, 0), (0, -.08, 0), .007, 8); [g.box("brass", (.02, y, 0), (.03, .012, .006)) for y in (-.05, -.075)]; return g, []
def dynamite():
    g = Geo(); [g.cyl("powder_red", (x, -.10, z), (x, .10, z), .021, 12) for x, z in ((0, 0), (.042, 0), (-.042, 0), (.021, .037), (-.021, .037), (.021, -.037), (-.021, -.037))]; [g.lathe("rope", [(y - .012, .064), (y, .070), (y + .012, .064)], "y", n=16) for y in (-.05, .05)]; tube(g, "rope", [(0, .10, 0), (.02, .16, .01), (.07, .19, .02)], .005, 6); return g, []
def lever():
    g = Geo(); g.box("iron", (0, -.35, 0), (.16, .10, .26)); beam(g, (0, -.32, .02), (0, .10, -.10), .03, .04, "steel", 1); g.cyl("brass", (0, .06, -.09), (0, .18, -.125), .022, 10); return g, []
def gun_table():
    g = Geo(); g.box("deck", (0, .78, 0), (1.2, .05, .7)); [g.box("trim", (sx*.52, .38, sz*.28), (.08, .76, .08), grain=1) for sx in (-1, 1) for sz in (-1, 1)]; return g, [("w", (0, .4, 0), (.6, .4, .35))]
def grave():
    g = Geo(); g.box("trim", (0, .5, 0), (.11, 1.1, .06), grain=1); g.box("trim", (0, .72, -.02), (.62, .11, .05)); loft(g, "gravel", [((0, -.05, -1.8), .30, .12, 90), ((0, .0, -1.0), .42, .20, 90), ((0, -.05, -.2), .30, .12, 90)], 14, 2); return g, []

ALL = {f.__name__: f for f in (gate_mercy, gate_ranch, corbeau_in, chandelier, table, chair, table_cover, piano, bank_in, desk, vault_door, vault_open, canyon, coach, tuft, flatcar, boxcar, passenger, tender, loco, railway, pole, windmill, well, hay, mine_cave, mineframe, mineframe_lamp, minerail, minecart, scaffold,
        orepile, cage, gorge, ropebridge, ropebridge_cut, cabin, clocktower, hotel, gallows, palisade, tower, fortgate, fortgate_broken, gatling, barracks, flag, jail_in, celldoor, lantern, walllamp, campfire, powder, padlock, ropeknot, register, key, dynamite, lever, gun_table, grave)}
ROOMS = ("corbeau_in", "bank_in", "jail_in", "passenger"); LAND = ("canyon", "railway", "gorge"); RAW = ("tuft", "flag", "register", "key", "dynamite", "lever", "padlock"); BIG = ("hotel", "clocktower", "barracks", "cabin", "palisade", "tower", "fortgate", "loco", "boxcar")

def run(n):
    T.RNG = np.random.default_rng(sum(map(ord, n)) * 7919); g, col = ALL[n]()
    if n in ROOMS: g.split_long(1.3); g.bake_ao(14, 2.6, False, .85, .25)
    elif n in LAND: pass
    elif n == "mine_cave": g.bake_ao(12, 2.0, False, .8, .3)
    elif n in RAW: pass
    elif n in BIG: g.split_long(1.6); g.bake_ao(12, 1.4, True, .95, .22)
    else: g.split_long(.7); g.bake_ao(16, .7, n not in ("chandelier", "walllamp", "minerail"), .9, .25)
    write_mesh(n, g)
    return n, ["%s %s %s" % (n, m, " ".join("%.3f" % v for v in (*c, *h, *y))) for m, c, h, *y in col]

if __name__ == "__main__":
    names = sys.argv[1:] or list(ALL); p = f"{OUT}/colliders_sets.txt"
    with ProcessPoolExecutor(4) as ex: res = dict(ex.map(run, names))
    old = [l for l in open(p, encoding="utf-8").read().splitlines() if l and l[0] != "#" and l.split()[0] not in res]
    open(p, "w", encoding="utf-8").write("# Écrit par tools/assets/sets.py : modèle matière centre demi-taille [angle]\n" + "".join(l + "\n" for l in sorted(old + sum(res.values(), []), key=lambda l: l.split()[0])))
