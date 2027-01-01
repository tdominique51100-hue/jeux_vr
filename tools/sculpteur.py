"""Sculpteur de carrosseries : noyau commun aux fiches tools/modele_*.py.
La caisse est une surface implicite (profils de côté, de face et de dessus) ; vitres, joints de portes,
feux et bas de caisse sont des dessins 2D découpés dans cette surface.
    pip install numpy scipy scikit-image shapely mapbox_earcut fonttools
Repère de travail : x depuis le pare-chocs avant vers l'arrière, y vers le haut, z vers la gauche."""
import json, struct, sys
import numpy as np
from scipy.interpolate import PchipInterpolator as PC
from skimage.measure import marching_cubes
import shapely
from shapely import affinity
from shapely.geometry import Polygon, LineString, Point, box
from shapely.ops import unary_union
import mapbox_earcut as earcut

STEP = 0.030
AUTO = None   # fiche de la voiture (module tools/modele_*.py)

# ------------------------------------------------------------------ matières : couleur, métal, rugosité, alpha, émission
M = {
    "body": ((0.02, 0.09, 0.24), .4, .28, 1, 0), "noir_mat": ((.016, .016, .017), 0, .75, 1, 0), "noir_brillant": ((.008, .008, .009), .1, .08, 1, 0),
    "joint": ((.004, .004, .004), 0, .9, 1, 0), "chrome": ((.80, .81, .83), .72, .20, 1, 0), "alu": ((.60, .61, .63), .6, .32, 1, 0),
    "vitre_avant": ((.03, .04, .045), 0, .05, .34, 0), "vitre_sombre": ((.008, .010, .012), 0, .05, .80, 0),
    "optique": ((.66, .68, .70), .45, .16, 1, 0), "phare": ((.10, .105, .115), .75, .12, 1, 0), "led": ((.95, .97, 1.0), 0, .2, 1, 1.1), "tail_lampe": ((.55, .008, .010), 0, .15, 1, .35),
    "tail_sombre": ((.045, .003, .004), 0, .07, 1, 0), "clignotant": ((.8, .28, .02), 0, .25, 1, 0), "plaque": ((.86, .86, .84), 0, .4, 1, 0), "plaque_bleue": ((.006, .025, .20), 0, .4, 1, 0),
    "pneu": ((.016, .016, .017), 0, .88, 1, 0), "jante_sombre": ((.055, .058, .065), .6, .32, 1, 0), "jante_polie": ((.80, .81, .83), .55, .28, 1, 0),
    "disque": ((.38, .37, .36), .95, .35, 1, 0), "interieur": ((.030, .030, .034), 0, .85, 1, 0), "sellerie": ((.075, .078, .088), 0, .9, 1, 0), "ecran": ((.02, .08, .14), 0, .1, 1, .5),
    "ciel": ((.42, .42, .41), 0, .95, 1, 0),
}
OUT = {}      # objet -> matière -> [P, N]

def put(obj, mat, P, N):
    P = np.asarray(P, float).reshape(-1, 3); N = np.asarray(N, float).reshape(-1, 3)
    if len(P): OUT.setdefault(obj, {}).setdefault(mat, []).append((P, N))

# ------------------------------------------------------------------ profils
def curve(*p):
    p = np.array(p); f = PC(p[:, 0], p[:, 1], extrapolate=True)
    return lambda x: f(np.clip(x, p[0, 0], p[-1, 0]))

def bump(x, a, b, s): return 1 / (1 + np.exp(-(x - a) / s)) * 1 / (1 + np.exp((x - b) / s))

def slope(f, x, h=1e-3): return (f(x + h) - f(x - h)) / (2 * h)

def body(p):
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    a = np.abs(z)
    d1 = a - AUTO.side_z(x, y)
    d1 = d1 / np.sqrt(1 + slope(AUTO.COTE, y) ** 2)
    d2 = (y - AUTO.top_y(x, z)) / np.sqrt(1 + slope(AUTO.TOP, x) ** 2)
    d3 = (AUTO.front_x(y, z) - x) / np.sqrt(1 + np.minimum(slope(AUTO.AVANT, y) ** 2, 9))
    d4 = (x - AUTO.rear_x(y, z)) / np.sqrt(1 + slope(AUTO.ARRIERE, y) ** 2)
    d5 = AUTO.FOND(x) - y
    cab = 1 / (1 + np.exp(-(x - 1.35) / .08)) * 1 / (1 + np.exp(-(y - 1.12) / .02))
    r = .050 + .030 * cab
    q = np.stack([d1, d2, d3, d4, d5], -1) + r[..., None]
    return np.minimum(q.max(-1), 0) + np.sqrt((np.maximum(q, 0) ** 2).sum(-1)) - r

def grad(f, p, h=8e-4):
    g = np.zeros_like(p)
    for i in range(3):
        e = np.zeros(3); e[i] = h
        g[:, i] = (f(p + e) - f(p - e)) / (2 * h)
    return g

def unit(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)

def implicit(f, lo, hi, step, it=5):
    ax = [np.arange(l, h + step, step) for l, h in zip(lo, hi)]
    G = np.stack(np.meshgrid(*ax, indexing="ij"), -1)
    v, t, _, _ = marching_cubes(f(G), 0.0, spacing=(step,) * 3)
    v = v + np.array(lo)
    for _ in range(it):
        g = grad(f, v); v = v - np.clip(f(v), -.02, .02)[:, None] * g / np.maximum((g ** 2).sum(-1, keepdims=True), .05)
    n = unit(grad(f, v))
    c = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    area = np.linalg.norm(c, axis=1)
    t = t[area > 1e-9]; c = c[area > 1e-9]
    bad = (c * n[t].sum(1)).sum(1) < 0
    t[bad] = t[bad][:, ::-1]
    return v, n, t

# ------------------------------------------------------------------ dessins
def poly(*p): return Polygon(p).buffer(0)
def soft(g, r): return g.buffer(-r).buffer(2 * r).buffer(-r)
def line(w, *p): return LineString(p).buffer(w / 2, cap_style="flat", join_style="round")
def mir(g): return unary_union([g, affinity.scale(g, -1, 1, origin=(0, 0))])
def smooth(pts, n=60):
    pts = np.array(pts, float); s = np.r_[0, np.cumsum(np.hypot(*np.diff(pts, axis=0).T))]
    u = np.linspace(0, s[-1], n); return np.c_[PC(s, pts[:, 0])(u), PC(s, pts[:, 1])(u)]

def text(txt, h, center, bold=True):
    from fontTools.ttLib import TTFont
    from fontTools.pens.recordingPen import DecomposingRecordingPen
    import os
    f = TTFont(os.path.join(os.path.dirname(__file__), "..", "assets", "fonts", "BarlowCondensed-SemiBold.ttf"))
    gs = f.getGlyphSet(); cm = f.getBestCmap(); x = 0; res = None
    for ch in txt:
        g = gs[cm[ord(ch)]]; pen = DecomposingRecordingPen(gs); g.draw(pen); ring = []; rings = []
        for op, a in pen.value:
            if op == "moveTo": ring = [a[0]]
            elif op == "lineTo": ring.append(a[0])
            elif op == "qCurveTo":
                pts = list(a); p0 = ring[-1]
                for i in range(len(pts) - 1):
                    c = pts[i]; e = pts[i + 1] if i == len(pts) - 2 else ((c[0] + pts[i + 1][0]) / 2, (c[1] + pts[i + 1][1]) / 2)
                    for t in (.33, .66, 1.): ring.append(tuple((1 - t) ** 2 * np.array(p0) + 2 * t * (1 - t) * np.array(c) + t * t * np.array(e)))
                    p0 = e
            elif op == "curveTo":
                p0, (a1, a2, a3) = ring[-1], a
                for t in (.25, .5, .75, 1.): ring.append(tuple((1 - t) ** 3 * np.array(p0) + 3 * t * (1 - t) ** 2 * np.array(a1) + 3 * t * t * (1 - t) * np.array(a2) + t ** 3 * np.array(a3)))
            elif op in ("closePath", "endPath"): rings.append(ring)
        g2 = Polygon()
        for r in rings: g2 = g2.symmetric_difference(Polygon(r).buffer(0))
        g2 = affinity.translate(g2, x, 0); res = g2 if res is None else res.union(g2)
        x += g.width + 90
    b = res.bounds; k = h / (b[3] - b[1])
    return affinity.translate(affinity.scale(res, k, k, origin=((b[0] + b[2]) / 2, (b[1] + b[3]) / 2)), center[0] - (b[0] + b[2]) / 2, center[1] - (b[1] + b[3]) / 2)

EMPTY = Polygon()
def tri2d(g):
    """Triangule un polygone shapely : liste de triangles (n, 3, 2)."""
    res = []
    for q in (g.geoms if hasattr(g, "geoms") else [g]):
        if q.geom_type != "Polygon" or q.area < 1e-10: continue
        rings = [np.array(q.exterior.coords)[:-1]] + [np.array(i.coords)[:-1] for i in q.interiors]
        v = np.concatenate(rings); e = np.cumsum([len(r) for r in rings]).astype(np.uint32)
        t = earcut.triangulate_float64(v, e).reshape(-1, 3)
        if len(t): res.append(v[t])
    return np.concatenate(res) if res else np.zeros((0, 3, 2))

def cut(obj, V, N, layers, ax, depth):
    """Répartit les triangles (n, 3, 3) entre les couches dessinées dans le plan `ax`, en découpant ceux qui sont à cheval."""
    P2 = V[:, :, ax]
    lay = []; over = EMPTY
    for name, g, off in reversed(layers):
        keep = g.difference(over) if not over.is_empty else g
        over = unary_union([over, g]); lay.append((name, keep.buffer(0), off))
    tp = shapely.polygons(np.concatenate([P2, P2[:, :1]], 1))
    flat = shapely.area(tp) < 1e-9
    for name, g, off in lay:
        if g.is_empty: continue
        shapely.prepare(g)
        whole = shapely.contains_properly(g, tp) & ~flat
        part = shapely.intersects(g, tp) & ~whole & ~flat
        Vs = [V[whole]]; Ns = [N[whole]]
        idx = np.nonzero(part)[0]
        if len(idx):
            inter = shapely.intersection(tp[idx], g)
            for i, q in zip(idx, inter):
                t2 = tri2d(q)
                if not len(t2): continue
                a, b, c = P2[i]; T = np.array([b - a, c - a]).T
                uv = np.linalg.solve(T, (t2.reshape(-1, 2) - a).T).T
                w = np.c_[1 - uv.sum(1), uv]
                Vs.append((w @ V[i]).reshape(-1, 3, 3)); Ns.append(unit(w @ N[i]).reshape(-1, 3, 3))
        v = np.concatenate(Vs); n = np.concatenate(Ns)
        if name == "vide" or not len(v): continue
        # même sens de rotation que la normale
        c = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0]); bad = (c * n.sum(1)).sum(1) < 0
        v[bad] = v[bad][:, ::-1]; n[bad] = n[bad][:, ::-1]
        good = np.linalg.norm(c, axis=1) > 1e-11
        v, n = v[good], n[good]
        v = v + n * off
        put(obj, name, v, n)
        if off > .0005: skirt(obj, name, v, n, off + .003)
        if off < -.0025: skirt(obj, "joint", v, n, off)

def skirt(obj, mat, v, n, h):
    """Tranche du bord : descend de h sous la surface (ou remonte si h est négatif)."""
    k = np.round(v * 20000).astype(np.int64)
    E = np.concatenate([np.stack([k[:, i], k[:, (i + 1) % 3]], 1) for i in range(3)])
    A = np.concatenate([v[:, i] for i in range(3)]); B = np.concatenate([v[:, (i + 1) % 3] for i in range(3)])
    NA = np.concatenate([n[:, i] for i in range(3)]); NB = np.concatenate([n[:, (i + 1) % 3] for i in range(3)])
    s = {}
    for i, e in enumerate(E):
        a, b = tuple(e[0]), tuple(e[1])
        if (b, a) in s: s.pop((b, a))
        else: s[(a, b)] = i
    i = np.array(list(s.values()), int)
    if not len(i): return
    a, b, na, nb = A[i], B[i], NA[i], NB[i]
    c, d = a - na * h, b - nb * h
    m = unit(np.cross(b - a, na)) * (1 if h > 0 else -1)
    q = np.stack([a, d, b, a, c, d], 1) if h > 0 else np.stack([a, b, d, a, d, c], 1)
    put(obj, mat, q, np.repeat(m[:, None], 6, 1))

# ------------------------------------------------------------------ petits volumes
def revolve(obj, mat, prof, c, seg=64, axis=2, sm=True, sgn=1):
    prof = np.array(prof, float); a = np.linspace(0, 2 * np.pi, seg + 1)
    d = np.diff(prof, axis=0); nr = np.c_[d[:, 1], -d[:, 0]]; nr = unit(nr)
    for i in range(len(prof) - 1):
        r0, h0 = prof[i]; r1, h1 = prof[i + 1]; nn = nr[i]
        q = lambda r, h, t: np.stack([r * np.cos(t), r * np.sin(t), np.full_like(t, h)], -1)
        A, B = q(r0, h0, a[:-1]), q(r0, h0, a[1:]); C, D = q(r1, h1, a[:-1]), q(r1, h1, a[1:])
        NA, NB = q(nn[0], nn[1], a[:-1]), q(nn[0], nn[1], a[1:])
        flush(obj, mat, np.stack([A, B, D, A, D, C], 1).reshape(-1, 3, 3), np.stack([NA, NB, NB, NA, NB, NA], 1).reshape(-1, 3, 3), c, sgn)

def flush(obj, mat, v, n, c=(0, 0, 0), sgn=1):
    v = v.copy(); n = n.copy(); v[..., 2] *= sgn; n[..., 2] *= sgn
    k = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0]); bad = (k * n.sum(1)).sum(1) < 0
    v[bad] = v[bad][:, ::-1]; n[bad] = n[bad][:, ::-1]
    good = np.linalg.norm(k, axis=1) > 1e-12
    put(obj, mat, v[good] + np.array(c), n[good])

def extrude(obj, mat, g, dish, back, c=(0, 0, 0), sgn=1, side=None, fine=.03):
    """Plaque découpée g(x, y) dont la face avant est en z = dish(r) ; tranche jusqu'à `back`."""
    g = shapely.segmentize(g, fine)
    t = tri2d(g)
    # subdivise une fois pour suivre le galbe
    m = (t + np.roll(t, -1, 1)) / 2
    t = np.concatenate([np.stack([t[:, 0], m[:, 0], m[:, 2]], 1), np.stack([t[:, 1], m[:, 1], m[:, 0]], 1), np.stack([t[:, 2], m[:, 2], m[:, 1]], 1), m])
    z = lambda p: dish(np.hypot(p[..., 0], p[..., 1]))
    v = np.concatenate([t, z(t)[..., None]], -1)
    r = np.hypot(t[..., 0], t[..., 1]); s = (dish(r + 1e-3) - dish(r - 1e-3)) / 2e-3
    n = unit(np.stack([-s * t[..., 0] / np.maximum(r, 1e-5), -s * t[..., 1] / np.maximum(r, 1e-5), np.ones_like(r)], -1))
    flush(obj, mat, v, n, c, sgn)
    for q in (g.geoms if hasattr(g, "geoms") else [g]):
        for ringp in [q.exterior] + list(q.interiors):
            p = np.array(ringp.coords); a, b = p[:-1], p[1:]
            nn = unit(np.c_[b[:, 1] - a[:, 1], a[:, 0] - b[:, 0]])
            if ringp.is_ccw != (ringp is q.exterior): nn = -nn
            nn = np.c_[nn, np.zeros(len(nn))]
            A, B = np.c_[a, z(a)], np.c_[b, z(b)]; C, D = np.c_[a, np.full(len(a), back)], np.c_[b, np.full(len(b), back)]
            flush(obj, side or mat, np.stack([A, B, D, A, D, C], 1).reshape(-1, 3, 3), np.repeat(nn[:, None], 6, 1).reshape(-1, 3, 3), c, sgn)

def rbox(obj, mat, c, s, r=.03, rot=0.0, step=None):
    """Pavé arrondi, éventuellement basculé autour de z."""
    s = np.array(s) / 2; r = min(r, min(s) * .95)
    u = np.linspace(-1, 1, 7); g = np.sign(u) * np.abs(u) ** .6
    V = []; N = []
    for ax in range(3):
        for sg in (1, -1):
            a, b = np.meshgrid(g, g, indexing="ij")
            p = np.zeros(a.shape + (3,)); p[..., ax] = sg; p[..., (ax + 1) % 3] = a; p[..., (ax + 2) % 3] = b
            q = p * s; core = np.clip(q, -(s - r), s - r); d = unit(q - core); q = core + d * r
            f = lambda m: np.concatenate([np.stack([m[:-1, :-1], m[1:, :-1], m[1:, 1:]], 2).reshape(-1, 3, 3), np.stack([m[:-1, :-1], m[1:, 1:], m[:-1, 1:]], 2).reshape(-1, 3, 3)])
            V.append(f(q)); N.append(f(d))
    V = np.concatenate(V); N = np.concatenate(N)
    ca, sa = np.cos(rot), np.sin(rot); R = np.array([[ca, -sa, 0], [sa, ca, 0], [0, 0, 1]])
    flush(obj, mat, V @ R.T, N @ R.T, c)

# ------------------------------------------------------------------ assemblage
def caisse():
    v, n, t = implicit(body, (-.05, .10, -.012), (AUTO.L + .05, 1.70, .99), STEP)
    # le quadrillage déborde un peu de l'autre côté du plan médian : on coupe net à z = 0 puis on duplique
    V, Nn = v[t], n[t]
    keep = V[..., 2].min(1) > -1e-6; cross = (V[..., 2].max(1) > 1e-6) & ~keep
    A, NA = [V[keep]], [Nn[keep]]
    for T, K in zip(V[cross], Nn[cross]):
        o, m = [], []
        for i in range(3):
            j = (i + 1) % 3; a, b = T[i, 2], T[j, 2]
            if a >= 0: o.append(T[i]); m.append(K[i])
            if (a < 0) != (b < 0): w = a / (a - b); o.append(T[i] + w * (T[j] - T[i])); m.append(unit(K[i] + w * (K[j] - K[i])))
        for i in range(1, len(o) - 1): A.append(np.array([[o[0], o[i], o[i + 1]]])); NA.append(np.array([[m[0], m[i], m[i + 1]]]))
    V = np.concatenate(A); Nn = np.concatenate(NA)
    V[..., 2] = np.where(np.abs(V[..., 2]) < 1e-6, 0, V[..., 2])
    f = np.array([1, 1, -1.]); V = np.concatenate([V, (V * f)[:, ::-1]]); Nn = np.concatenate([Nn, (Nn * f)[:, ::-1]])
    m = unit(Nn.mean(1)); c = V.mean(1)
    # soubassement à part
    under = m[:, 1] < -.80
    put("Caisse", "noir_mat", V[under & ~hole(c)], Nn[under & ~hole(c)])
    front = ~under & (m[:, 0] < -.62) & (c[:, 0] < .9)
    rear = ~under & (m[:, 0] > .62) & (c[:, 0] > 3.9)
    # au-dessus de la ceinture, le haut des portes se dessine de côté même quand il bascule vers le toit
    top = ~under & ~front & ~rear & (m[:, 1] > .62) & ((np.abs(m[:, 2]) < .58) | (c[:, 1] < 1.2))
    side = ~(under | front | rear | top)
    cut("Caisse", V[front], Nn[front], AUTO.draw_front(), [2, 1], 0)
    cut("Caisse", V[rear], Nn[rear], AUTO.draw_rear(), [2, 1], 0)
    cut("Caisse", V[top], Nn[top], AUTO.draw_top(), [0, 2], 0)
    cut("Caisse", V[side], Nn[side], AUTO.draw_side(), [0, 1], 0)

def hole(c): return ((np.hypot(c[:, 0] - AUTO.XF, c[:, 1] - AUTO.RW) < AUTO.RA) | (np.hypot(c[:, 0] - AUTO.XR, c[:, 1] - AUTO.RW) < AUTO.RA)) & (np.abs(c[:, 2]) > .50)

def passages():
    for cx in (AUTO.XF, AUTO.XR):
        for sg in (1, -1):
            a = np.linspace(-.34, np.pi + .34, 41)
            P = lambda r, z: np.c_[cx + r * np.cos(a), AUTO.RW + r * np.sin(a), np.full(len(a), z * sg)]
            for r0, z0, r1, z1, inn in ((AUTO.RA, .925, AUTO.RA, .52, 1), (AUTO.RA, .52, .02, .52, 0)):
                A, B = P(r0, z0), P(r1, z1)
                if inn: A[:, 2] = sg * (np.minimum(AUTO.side_z(A[:, 0], np.maximum(A[:, 1], .25)), 2) - .004)
                n = np.c_[-np.cos(a), -np.sin(a), 0 * a] if inn else np.tile([0, 0, sg], (len(a), 1)).astype(float)
                V = np.concatenate([np.stack([A[:-1], A[1:], B[1:]], 1), np.stack([A[:-1], B[1:], B[:-1]], 1)])
                N = np.concatenate([np.stack([n[:-1], n[1:], n[1:]], 1), np.stack([n[:-1], n[1:], n[:-1]], 1)])
                flush("Caisse", "noir_mat", V, N)

def retros(at=(1.60, 1.115, .985), s=(.075, .070, .105)):
    for sg in (1, -1):
        c = np.array(at)
        def f(p):
            q = (p - c) / np.array(s); q[..., 0] = np.where(q[..., 0] > 0, q[..., 0] * 1.6, q[..., 0])
            return ((np.abs(q) ** 2.8).sum(-1) ** (1 / 2.8) - 1) * .07
        v, n, t = implicit(f, c - .13, c + .13, .013)
        T, K = v[t].copy(), n[t].copy(); m = K.mean(1); o = T.mean(1)
        glass = (m[:, 0] > .9); black = (o[:, 1] < c[1] - .028) & ~glass
        for mat, k in (("chrome", glass), ("noir_brillant", black), ("body", ~glass & ~black)): flush("Caisse", mat, T[k], K[k], (0, 0, 0), sg)
        rbox("Caisse", "noir_brillant", (at[0], at[1] - .037, sg * (at[2] - .10)), (.075, .035, .12), .014)
        rbox("Caisse", "clignotant", (at[0] - .068, at[1], sg * (at[2] + .025)), (.012, .010, .11), .004)

def poignees(pts):
    for sg in (1, -1):
        for x, y in pts:
            z = float(AUTO.side_z(np.array(x), np.array(y)))
            rbox("Caisse", "joint", (x, y - .003, sg * (z - .004)), (.15, .044, .012), .005)
            rbox("Caisse", "body", (x, y, sg * (z + .022)), (.215, .024, .016), .0078)
            rbox("Caisse", "chrome", (x, y + .001, sg * (z + .031)), (.195, .005, .003), .0014)
            for e in (-.095, .095): rbox("Caisse", "body", (x + e, y, sg * (z + .010)), (.026, .022, .030), .008)

def barres(x0, x1, zk):
    for sg in (1, -1):
        xs = np.linspace(x0, x1, 60); zz = np.interp(xs, np.linspace(x0, x1, len(zk)), zk)
        yb = AUTO.top_y(xs, zz); lift = .034 * np.clip(np.minimum(xs - x0, x1 - xs) / .14, 0, 1) ** .5
        a = np.linspace(0, 2 * np.pi, 11)
        R = np.stack([np.repeat(xs[:, None], 11, 1), (yb + lift)[:, None] + .010 * np.sin(a)[None] - .002, zz[:, None] + .013 * np.cos(a)[None]], -1)
        NN = np.stack([np.zeros((60, 11)), np.repeat(np.sin(a)[None], 60, 0), np.repeat(np.cos(a)[None], 60, 0)], -1)
        f = lambda m: np.concatenate([np.stack([m[:-1, :-1], m[1:, :-1], m[1:, 1:]], 2).reshape(-1, 3, 3), np.stack([m[:-1, :-1], m[1:, 1:], m[:-1, 1:]], 2).reshape(-1, 3, 3)])
        flush("Caisse", "alu", f(R), f(NN), (0, 0, 0), sg)
def antenne(x, y, mat="body"):
    # antenne requin
    c = np.array([x, y, 0.]); 
    def f2(p):
        q = p - c; h = np.clip((q[..., 1]) / .062, 0, 1); lx = .095 * (1 - h) + .012
        return np.maximum(np.maximum(np.sqrt(((q[..., 0] - .055 * h) / lx) ** 2 + (q[..., 2] / (.030 * (1 - .75 * h))) ** 2) - 1, 0) * .02 + np.minimum(np.sqrt(((q[..., 0] - .055 * h) / lx) ** 2 + (q[..., 2] / (.030 * (1 - .75 * h))) ** 2) - 1, 0) * .02, q[..., 1] - .060)
    v, n, t = implicit(f2, c - [.13, .004, .05], c + [.13, .075, .05], .008, 2)
    flush("Caisse", mat, v[t], n[t])

def habitacle(dx=0.0, dy=0.0, rang2=3.02, fond=2.95, toit=(2.02, 4.35), portes=(1.40, 4.25), larg=1.0, coffre=True):
    I = "interieur"; S = "sellerie"
    rbox("Caisse", I, ((portes[0] + portes[1]) / 2, .42, 0), (fond, .05, 1.50), .02)
    rbox("Caisse", I, (1.50 + dx, .86 + dy, 0), (.46, .30, 1.50), .10, -.12)
    rbox("Caisse", I, (1.36 + dx, .99 + dy, 0), (.34, .10, 1.46), .05, .1)
    rbox("Caisse", I, (1.78 + dx, .66 + dy, 0), (.75, .26, .27), .06, -.18)
    rbox("Caisse", "ecran", (1.700 + dx, 1.045 + dy, .0), (.012, .115, .27), .005, .16)
    rbox("Caisse", I, (1.60 + dx, 1.075 + dy, .37), (.20, .13, .34), .04)
    rbox("Caisse", "ecran", (1.703 + dx, 1.085 + dy, .37), (.010, .085, .27), .004, .1)
    # petit volant à deux méplats
    a = np.linspace(0, 2 * np.pi, 41); b = np.linspace(0, 2 * np.pi, 9); A, B = np.meshgrid(a, b, indexing="ij")
    R = .172 + .017 * np.cos(B); loc = np.stack([.017 * np.sin(B), np.clip(R * np.sin(A), -.150, .155), R * np.cos(A)], -1)
    nn = np.stack([np.sin(B), np.cos(B) * np.sin(A), np.cos(B) * np.cos(A)], -1)
    ca, sa = np.cos(.42), np.sin(.42); T = np.array([[ca, -sa, 0], [sa, ca, 0], [0, 0, 1]]); f = lambda m: np.concatenate([np.stack([m[:-1, :-1], m[1:, :-1], m[1:, 1:]], 2).reshape(-1, 3, 3), np.stack([m[:-1, :-1], m[1:, 1:], m[:-1, 1:]], 2).reshape(-1, 3, 3)])
    flush("Caisse", I, f(loc @ T.T), f(nn @ T.T), (1.80 + dx, .965 + dy, .37))
    rbox("Caisse", I, (1.775 + dx, .955 + dy, .37), (.05, .10, .30), .024, .42)
    def siege(x, z, w, h=.60, y=.62):
        rbox("Caisse", S, (x, y, z), (.52, .17, w), .06, .08)
        rbox("Caisse", S, (x + .29, y + .34, z), (.15, h, w * .96), .06, -.22)
        rbox("Caisse", S, (x + .385, y + .34 + h * .5 + .09, z), (.09, .17, w * .52), .04, -.15)
    for z in (.37, -.37): siege(2.10 + dx, z, .50, .60, .62 + dy)
    for z in (.46, 0, -.46): siege(rang2, z, .43, .56, .60 + dy)
    if coffre: rbox("Caisse", I, (4.02, .72, 0), (.72, .52, 1.10), .05)      # plancher de coffre, sièges du troisième rang repliés
    # ciel de toit et montants vus de l'intérieur
    xs = np.linspace(*toit, 24); zs = np.linspace(-.56, .56, 13); X, Z = np.meshgrid(xs, zs, indexing="ij"); Y = AUTO.top_y(X, Z) - .035
    f3 = lambda m: np.concatenate([np.stack([m[:-1, :-1], m[1:, :-1], m[1:, 1:]], 2).reshape(-1, 3, 3), np.stack([m[:-1, :-1], m[1:, 1:], m[:-1, 1:]], 2).reshape(-1, 3, 3)])
    P = f3(np.stack([X, Y, Z], -1)); flush("Caisse", "ciel", P, np.tile([0., -1, 0], (len(P), 3, 1)))
    # garnitures de portes
    for sg in (1, -1):
        xs = np.linspace(*portes, 30); ys = np.linspace(.42, 1.06, 6); X, Yy = np.meshgrid(xs, ys, indexing="ij"); Zz = AUTO.side_z(X, Yy) - .07
        P = f3(np.stack([X, Yy, Zz * sg], -1)); flush("Caisse", I, P, np.tile([0., 0, -sg], (len(P), 3, 1)))

def roue(obj, sg):
    """Pneu (rayon AUTO.RW, largeur AUTO.PNEU) sur une jante de rayon AUTO.JANTE dessinée par AUTO.jante()."""
    R, J, e = AUTO.RW, AUTO.JANTE, AUTO.PNEU / .225
    f = lambda t: J + (R - J) * t        # position dans le flanc, 0 au talon, 1 à la bande de roulement
    rev = lambda mat, p, n=96: revolve(obj, mat, p, (0, 0, 0), n, sgn=sg)
    rev("pneu", [(f(0), -.100 * e), (f(.18), -.113 * e), (f(.58), -.114 * e), (f(.84), -.106 * e), (f(.94), -.092 * e), (R, -.066 * e), (R, -.050 * e)])
    rev("pneu", [(R, .050 * e), (R, .066 * e), (f(.94), .092 * e), (f(.84), .106 * e), (f(.73), .112 * e), (f(.58), .114 * e), (f(.28), .1145 * e), (f(.18), .113 * e), (f(.04), .104 * e), (f(0), .098 * e)])
    for a, b in ((-.050, -.018), (-.011, .011), (.018, .050)): rev("pneu", [(R - .007, a * e - .0035), (R, a * e), (R, b * e), (R - .007, b * e + .0035)])
    rev("pneu", [(R - .007, -.06 * e), (R - .007, .06 * e)])
    for k in range(60):
        a = 2 * np.pi * k / 60; ca, sa = np.cos(a), np.sin(a)
        for z in (.060 * e, -.060 * e):
            p = np.array([[R + .0004, -.0022, z - .012], [R + .0004, .0022, z - .012], [R - .0012, .0022, z + .010], [R - .0012, -.0022, z + .010]])
            q = p @ np.array([[ca, -sa, 0], [sa, ca, 0], [0, 0, 1]]).T
            flush(obj, "joint", np.array([[q[0], q[1], q[2]], [q[0], q[2], q[3]]]), np.tile([ca, sa, 0.], (2, 3, 1)), sgn=sg)
    # fût de jante vu de l'intérieur, lèvre, disque et étrier
    n0 = len(OUT.setdefault(obj, {}).setdefault("jante_sombre", []))
    rev("jante_sombre", [(J - .012, .080 * e), (J - .024, .05), (J - .028, -.05), (J - .012, -.085 * e), (J - .002, -.098 * e)], 72)
    OUT[obj]["jante_sombre"][n0:] = [(p[::-1], -n[::-1]) for p, n in OUT[obj]["jante_sombre"][n0:]]
    rev("jante_polie", [(J - .011, .080 * e), (J - .008, .101 * e), (J - .002, .1065 * e), (J + .004, .105 * e)])
    rev("disque", [(.150, -.012), (.150, .012), (.055, .012)], 48)
    d = Point(0, 0).buffer(J - .026, 32)
    extrude(obj, "noir_mat", d, lambda r: np.full_like(r, -.030), -.034, sgn=sg)
    extrude(obj, "disque", Point(0, 0).buffer(.149, 32), lambda r: np.full_like(r, .0125), .010, sgn=sg)
    et = Point(0, 0).buffer(.152).difference(Point(0, 0).buffer(.088)).intersection(poly((0, 0), (.3, .13), (.3, -.13)))
    extrude(obj, "alu", et, lambda r: np.full_like(r, .036), -.03, sgn=sg)
    dish, sombre, polie = AUTO.jante(J - .008)
    trous = unary_union([Point(.034 * np.cos(np.pi / 2 + 2 * np.pi * (k + .5) / 5), .034 * np.sin(np.pi / 2 + 2 * np.pi * (k + .5) / 5)).buffer(.0085) for k in range(5)])
    if sombre is not None: extrude(obj, "jante_sombre", sombre.difference(trous), dish, .040, sgn=sg)
    extrude(obj, "jante_polie", polie.difference(trous), lambda r: dish(r) + .0014, .06 if sombre is not None else .040, sgn=sg)
    extrude(obj, "joint", trous, lambda r: np.full_like(r, .055), .05, sgn=sg)
    extrude(obj, "noir_brillant", Point(0, 0).buffer(.0235, 32), lambda r: dish(r) + .004, .06, sgn=sg)
    extrude(obj, "chrome", Point(0, 0).buffer(.0235, 32).difference(Point(0, 0).buffer(.0205, 32)), lambda r: dish(r) + .0055, .06, sgn=sg)

def write(path):
    mats = list(M); buf = bytearray(); views, accs, meshes, nodes = [], [], [], []
    def blob(a, target):
        while len(buf) % 4: buf.append(0)
        views.append({"buffer": 0, "byteOffset": len(buf), "byteLength": a.nbytes, "target": target}); buf.extend(a.tobytes()); return len(views) - 1
    mid = (AUTO.XF + AUTO.XR) / 2; total = 0
    pos = {"Caisse": (0, 0, 0), "AvG": (AUTO.XF - mid, AUTO.RW, AUTO.VOIE), "AvD": (AUTO.XF - mid, AUTO.RW, -AUTO.VOIE), "ArG": (AUTO.XR - mid, AUTO.RW, AUTO.VOIE), "ArD": (AUTO.XR - mid, AUTO.RW, -AUTO.VOIE)}
    for obj, ms in OUT.items():
        prims = []
        for mat, L_ in ms.items():
            P = np.concatenate([a for a, _ in L_]); N = np.concatenate([b for _, b in L_])
            if obj == "Caisse": P = P - [mid, 0, 0]
            key = np.c_[np.round(P * 1e5), np.round(N * 60)].astype(np.int64)
            _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.reshape(-1)
            t = inv.reshape(-1, 3); t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
            P = P[first].astype("<f4"); N = unit(N[first]).astype("<f4"); t = t.astype("<u4"); total += len(t)
            accs.append({"bufferView": blob(P, 34962), "componentType": 5126, "count": len(P), "type": "VEC3", "min": P.min(0).tolist(), "max": P.max(0).tolist()})
            accs.append({"bufferView": blob(N, 34962), "componentType": 5126, "count": len(N), "type": "VEC3"})
            accs.append({"bufferView": blob(t.reshape(-1), 34963), "componentType": 5125, "count": t.size, "type": "SCALAR"})
            k = len(accs); prims.append({"attributes": {"POSITION": k - 3, "NORMAL": k - 2}, "indices": k - 1, "material": mats.index(mat)})
        meshes.append({"name": obj, "primitives": prims}); nodes.append({"name": obj, "mesh": len(meshes) - 1, "translation": list(pos[obj])})
    g = {"asset": {"version": "2.0", "generator": "tools/sculpteur.py"}, "scene": 0, "scenes": [{"nodes": [len(nodes)]}], "nodes": nodes + [{"name": AUTO.ID, "children": list(range(len(nodes)))}], "meshes": meshes, "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(buf)}],
         "materials": [dict({"name": k, "pbrMetallicRoughness": {"baseColorFactor": list(c) + [a], "metallicFactor": me, "roughnessFactor": ro}}, **({"alphaMode": "BLEND"} if a < 1 else {}), **({"emissiveFactor": [min(1, x * e) for x in c]} if e else {})) for k, (c, me, ro, a, e) in M.items()]}
    j = json.dumps(g, separators=(",", ":")).encode(); j += b" " * (-len(j) % 4); buf.extend(b"\0" * (-len(buf) % 4))
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(buf))); f.write(struct.pack("<II", len(j), 0x4E4F534A) + j); f.write(struct.pack("<II", len(buf), 0x004E4942) + bytes(buf))
    print(path, total, "triangles", {o: sum(len(a) for l in ms.values() for a, _ in l) // 3 for o, ms in OUT.items()})

def fabrique(auto, path):
    """Assemble la voiture décrite par le module `auto` et l'écrit en GLB."""
    global AUTO
    AUTO = auto
    caisse(); passages(); auto.details()
    for o, s in (("AvG", 1), ("AvD", -1), ("ArG", 1), ("ArD", -1)): roue(o, s)
    write(path)
