"""Cathédrale Notre-Dame de Reims, modélisée avec Blender (module bpy) d'après ses dimensions connues et son emprise OpenStreetMap.
Repère : u le long de la nef vers le chevet, v vers le sud, y en haut ; origine à la croisée. Détail sculpté interprété, non relevé.
Sortie : assets/pc/ville/cathedrale.glb, en morceaux ; ombres de contact dans les sommets.   Usage : python tools/cathedrale.py [--vue dossier]"""
import bpy, math, sys, numpy as np
from mathutils import Vector
from mathutils.geometry import tessellate_polygon
PI = math.pi; M = ['pierre', 'vitrail', 'ardoise', 'plomb', 'porte', 'sombre']; lots = {}; cour = None
def lot(n):
    global cour; cour = lots.setdefault(n, ([], [], [], []))      # points, faces, matières, uv
class Rep:
    """Plan de dessin : origine, horizontale a, verticale b, normale n vers l'extérieur."""
    def __init__(s, o, a, n, b=(0, 0, 1)): s.o, s.a, s.b, s.n = (np.array(x, float) for x in (o, a, b, n))
    def __call__(s, x, y, d): return s.o + s.a * x + s.b * y + s.n * d
def mesh(P, F, m, U=None):
    V, Fs, Ms, Us = cour; n = len(V); V.extend(map(tuple, P)); Us.extend(U if U is not None else [(0, 0)] * len(P))
    for f in F: Fs.append([i + n for i in f]); Ms.append(M.index(m))
def plaque(r, L, d0, d1, m='pierre'):
    """Contour (et trous) tiré entre deux profondeurs d'un plan."""
    if isinstance(L[0][0], (int, float)): L = [L]
    L = [[p for i, p in enumerate(l) if abs(p[0] - l[i - 1][0]) + abs(p[1] - l[i - 1][1]) > 1e-4] for l in L]; T = tessellate_polygon([[Vector((x, y, 0)) for x, y in l] for l in L]); Q = [p for l in L for p in l]; n = len(Q)
    P = [r(x, y, d0) for x, y in Q] + [r(x, y, d1) for x, y in Q]; F = [tuple(t) for t in T] + [tuple(i + n for i in t[::-1]) for t in T]; k = 0
    for l in L:
        for i in range(len(l)): a, b = k + i, k + (i + 1) % len(l); F.append((a, b, b + n, a + n))
        k += len(l)
    mesh(P, F, m, [(x, y) for x, y in Q] * 2)
def bloc(u0, u1, v0, v1, y0, y1, m='pierre'): mesh([(u, v, y) for y in (y0, y1) for u, v in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], m)
def tour(u, v, prof, n=8, m='pierre', ph=None, plat=1., dir=(1, 0)):
    """Révolution à n pans."""
    ph = PI / n if ph is None else ph; d = np.array(dir); e = np.array([-d[1], d[0]]); P = []
    for r, y in prof:
        for i in range(n): t = ph + 2 * PI * i / n; w = d * math.cos(t) * r * plat + e * math.sin(t) * r; P.append((u + w[0], v + w[1], y))
    k = len(prof); F = [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(k - 1) for j in range(n)] + [tuple(range(n))[::-1], tuple((k - 1) * n + j for j in range(n))]; mesh(P, F, m)
def ogive(c, y0, w, ys, k=1., n=9):
    """Arc brisé : pied y0, naissance ys, rayon k fois la largeur."""
    R = w * k; a = math.acos((R - w / 2) / R); g = [(c + w / 2 - R + R * math.cos(a * i / n), ys + R * math.sin(a * i / n)) for i in range(n + 1)]; return [(c - w / 2, y0), (c + w / 2, y0)] + g + [(2 * c - x, y) for x, y in g[-2::-1]]
def sommet(w, ys, k=1.): R = w * k; return ys + math.sqrt(R * R - (R - w / 2) ** 2)
def rond(c, y, r, n=24, ph=0.): return [(c + r * math.cos(ph + 2 * PI * i / n), y + r * math.sin(ph + 2 * PI * i / n)) for i in range(n)]
def lobes(c, y, r, n, q=6):
    """Polylobe de n lobes."""
    e = r / (1 + math.sin(PI / n)); ρ = e * math.sin(PI / n); o = []
    for i in range(n):
        t = 2 * PI * i / n + PI / 2
        for j in range(q + 1): a = t - (PI / 2 + PI / n) + (PI + 2 * PI / n) * j / q; o.append((c + e * math.cos(t) + ρ * math.cos(a), y + e * math.sin(t) + ρ * math.sin(a)))
    return o
def grandit(c, L, e):      # élargit un contour d'arc autour de son axe
    y0 = L[0][1]; x0 = max(x for x, _ in L) - c; ys = min(y for x, y in L[2:]); h = max(y for _, y in L) - ys; return [(c + (x - c) * (x0 + e) / x0, y if y <= ys + 1e-6 else ys + (y - ys) * (h + e * 1.15) / h) for x, y in L]
def baie(r, c, y0, w, ys, k=1., jours=2, rose=6, prof=-.9, moul=2, vitre=True):
    """Fenêtre à remplage : ébrasement mouluré, meneaux, lancettes, rose polylobée, verrière."""
    top = sommet(w, ys, k); G = ogive(c, y0, w, ys, k)
    for i in range(moul): a, b = .30 - i * .16, -.02 - i * .0; plaque(r, [grandit(c, G, a), grandit(c, G, a - .17)], .14 - i * .10 - .0, -.10 - i * .05)
    if vitre: plaque(r, G, prof + .10, prof + .04, 'vitrail')
    e0, e1 = prof + .38, prof + .08; plaque(r, [G, grandit(c, G, -.16)], e0, e1)
    if jours < 2: return
    lw = (w - .16) / jours; yl = ys - .1 - (0 if rose else -lw * .2)
    for i in range(jours):
        x = c - w / 2 + .08 + lw * (i + .5); H = ogive(x, y0, lw, yl, 1.); plaque(r, [H, grandit(x, H, -.13)], e0 - .05, e1); hh = ogive(x, y0, lw - .3, yl - .05); tt = sommet(lw - .3, yl - .05)
        plaque(r, [(x - lw * .32, yl + lw * .28), (x - .04, yl + lw * .20), (x + .04, yl + lw * .20), (x + lw * .32, yl + lw * .28), (x + lw * .16, yl + lw * .52), (x, yl + lw * .40), (x - lw * .16, yl + lw * .52)], e0 - .12, e1 + .08)
    for i in range(1, jours): x = c - w / 2 + .08 + lw * i; plaque(r, [(x - .11, y0), (x + .11, y0), (x + .11, yl + lw * .5), (x - .11, yl + lw * .5)], e0 + .04, e1); tour(*r(x, 0, e0 + .02)[:2], [(.15, y0 + r.o[2]), (.15, y0 + .35 + r.o[2]), (.10, y0 + .45 + r.o[2]), (.10, yl - .35 + r.o[2]), (.17, yl - .1 + r.o[2]), (.17, yl + r.o[2])], 8)
    if rose: R = min(w * .255, (top - yl - lw * .55) * .52); yr = top - R * 1.02 - w * .16; plaque(r, [rond(c, yr, R + .12), lobes(c, yr, R - .06, rose)], e0, e1); [plaque(r, [rond(c + s * w * .29, yl + lw * .78, R * .27, 12), rond(c + s * w * .29, yl + lw * .78, R * .17, 12)], e0 - .05, e1) for s in (-1, 1)]
def mur(r, x0, x1, y0, y1, trous=(), ep=1.1): plaque(r, [[(x0, y0), (x1, y0), (x1, y1), (x0, y1)], *trous], 0, -ep)
def corniche(r, x0, x1, y, e=.45, h=.7):
    plaque(r, [(x0, y), (x1, y), (x1, y + h * .35), (x0, y + h * .35)], e * .5, -.3); plaque(r, [(x0, y + h * .35), (x1, y + h * .35), (x1, y + h), (x0, y + h)], e, -.3); n = max(1, int((x1 - x0) / .62))      # feuillages
    for i in range(n): x = x0 + (x1 - x0) * (i + .5) / n; P = [r(x - .2, y - .02, .05), r(x + .2, y - .02, .05), r(x + .2, y + h * .32, e * .95), r(x - .2, y + h * .32, e * .95), r(x, y + h * .15, e * 1.15)]; mesh(P, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)], 'pierre')
def balustrade(r, x0, x1, y, h=2.0, pas=.95, d=.2):
    n = max(1, round((x1 - x0) / pas)); w = (x1 - x0) / n; T = [ogive(x0 + w * (i + .5), y + .25, w - .22, y + h * .58, 1., 4) for i in range(n)]; plaque(r, [[(x0, y), (x1, y), (x1, y + h), (x0, y + h)], *T], d, d - .28); plaque(r, [(x0, y + h), (x1, y + h), (x1, y + h + .2), (x0, y + h + .2)], d + .1, d - .38)
def crochet(p, d, q=.22):
    """Crochet de feuillage au point p, vers d."""
    p, d = np.array(p, float), np.array(d, float); d /= max(np.linalg.norm(d), 1e-6); a = np.cross(d, (0, 0, 1)); a = a / np.linalg.norm(a) if np.linalg.norm(a) > .05 else np.array([1., 0, 0]); b = np.cross(a, d)
    P = [p - a * q * .4 - b * q * .4, p + a * q * .4 - b * q * .4, p + a * q * .4 + b * q * .4, p - a * q * .4 + b * q * .4, p + d * q - a * q * .7 + b * q * .3, p + d * q + a * q * .7 + b * q * .3, p + d * q * 1.5 + b * q * .7, p + d * q * .7 + b * q * 1.1]
    mesh(P, [(3, 2, 1, 0), (0, 1, 5, 4), (4, 5, 6), (4, 6, 7), (6, 5, 7), (1, 2, 5), (2, 7, 5), (2, 3, 7), (3, 4, 7), (3, 0, 4)], 'pierre')
def fleche(u, v, y, r, h, n=8, cr=True, m='pierre'):
    """Flèche à pans et à crochets, fleuron au bout."""
    tour(u, v, [(r, y), (r * .5, y + h * .5), (.06, y + h)], n, m); tour(u, v, [(.05, y + h - .1), (.22, y + h + .12), (.26, y + h + .28), (.10, y + h + .42), (.16, y + h + .55), (.02, y + h + .8)], 6, m)
    if cr:
        for i in range(n if r > .7 else 4):
            t = PI / n + 2 * PI * i / (n if r > .7 else 4); k = max(3, int(h / .85))
            for j in range(k): q = (j + .3) / k; w = r * (1 - q); crochet((u + w * math.cos(t), v + w * math.sin(t), y + h * q), (math.cos(t), math.sin(t), .5), .16 + .10 * min(r, 1.2))
def gable(r, c, y, w, h, d0, d1, ep=.28, cr=True, plein=True, oeil=0.):
    """Gâble : triangle aigu, rampants à crochets, fleuron."""
    T = [(c - w / 2, y), (c + w / 2, y), (c, y + h)]
    if plein: plaque(r, [T] + ([rond(c, y + h * .36, oeil, 16)] if oeil else []), d0 - .1, d1)
    k = ep / (w / 2) * math.hypot(w / 2, h) / h; I = [(c - w / 2 * (1 - k), y), (c + w / 2 * (1 - k), y), (c, y + h * (1 - k))]; plaque(r, [T[0], I[0], I[2], I[1], T[1], T[2]], d0 + .05, d1)
    if cr:
        L = math.hypot(w / 2, h); n = max(2, int(L / .75))
        for s in (-1, 1):
            for i in range(n): q = (i + .5) / n; crochet(r(c + s * w / 2 * (1 - q), y + h * q, (d0 + d1) / 2), r.a * s * h / L + r.b * w / 2 / L, .17 + .02 * w)
        p = r(c, y + h, (d0 + d1) / 2); tour(p[0], p[1], [(.10, p[2] - .2), (.12, p[2] + .25), (.36, p[2] + .5), (.14, p[2] + .7), (.26, p[2] + .95), (.03, p[2] + 1.25)], 8)
def pinacle(u, v, y, c, hc, hf):
    """Dé carré à quatre gâbles et flèche."""
    bloc(u - c, u + c, v - c, v + c, y, y + hc)
    for a, n in (((1, 0, 0), (0, -1, 0)), ((1, 0, 0), (0, 1, 0)), ((0, 1, 0), (1, 0, 0)), ((0, 1, 0), (-1, 0, 0))):
        r = Rep((u, v, 0), a, n); gable(r, 0, y + hc - .1, c * 2.1, c * 2.3, c + .08, c - .12, .10 + c * .06, c > .45); plaque(r, [ogive(0, y + .2, c * 1.25, y + hc - c * .9, 1., 4), ogive(0, y + .3, c * .95, y + hc - c * .95, 1., 4)], c + .05, c - .02)
    fleche(u, v, y + hc, c * 1.05, hf, 8 if c > .5 else 4)
def dais(u, v, y, r):
    """Dais d'architecture au-dessus d'une statue : six petits gâbles et un toit à pans."""
    tour(u, v, [(r * .9, y + .05), (r, y + .15), (r, y + .5), (r * .8, y + .55), (r * .75, y + .9), (r * .4, y + 1.05), (.03, y + 1.45)], 6)
    for k in range(6): t = k * PI / 3; q = Rep((u, v, 0), (-math.sin(t), math.cos(t), 0), (math.cos(t), math.sin(t), 0)); gable(q, 0, y + .12, r * 1.05, r * 1.5, r * .90, r * .78, .035, False)
def statue(u, v, y, h, dir, c=0, aile=False):
    """Figure drapée : robe plissée, épaules, bras, tête couronnée ou mitrée."""
    d = np.array(dir, float); d /= np.linalg.norm(d); e = np.array([-d[1], d[0]]); n = 30 if h > 2.5 else 16; P = []; g = (c * 37 % 11) / 11; ba = .5 + .5 * (c % 3)
    # robe : ourlet, plis tuyautés qui s'ouvrent vers le bas, ceinture, manteau rejeté sur une épaule, encolure
    rs = [(.150, 0), (.158, .03), (.150, .12), (.140, .24), (.132, .36), (.126, .46), (.118, .555), (.112, .575), (.122, .60), (.140, .68), (.158, .76), (.150, .805), (.105, .838), (.058, .855), (.046, .87), (.044, .89)]
    for i, (r, t) in enumerate(rs):
        for j in range(n):
            a = 2 * PI * j / n; k = max(0., .58 - t) / .58; pl = 1 + (.10 * k + .015) * math.sin(a * 9 + g * 6 + 1.6 * t) + .05 * k * math.sin(a * 4 + g * 9); man = .030 * math.exp(-((a - 1.2 - 2.2 * t * ba) % (2 * PI) - .4) ** 2 / .10) * (.15 < t < .8); w = d * math.cos(a) * (r * pl * .70 + man) * h + e * math.sin(a) * (r * pl + man) * h + e * .020 * h * math.sin(t * 4.5 + g * 6) + d * .012 * h * math.sin(t * 6); P.append((u + w[0], v + w[1], y + t * h))
    k = len(rs); mesh(P, [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(k - 1) for j in range(n)] + [tuple(range(n))[::-1], tuple((k - 1) * n + j for j in range(n))], 'pierre')
    x = np.array([u, v]) + e * .020 * h * math.sin(4.0 + g * 6); m_ = 12; T_ = [(.040, .862), (.046, .880), (.054, .905), (.057, .930), (.055, .955), (.045, .978), (.020, .993)]; H_ = []      # tête : menton, pommettes, nez, barbe ou voile
    for r, t in T_:
        for j in range(m_): a = 2 * PI * j / m_; nez = .012 * (j == 0) * (.90 < t < .94); bb = .020 * max(0., math.cos(a)) * (t < .90) * (c % 2); w = d * (math.cos(a) * r * 1.08 + nez + bb + .006) * h + e * math.sin(a) * r * .88 * h; H_.append((x[0] + w[0], x[1] + w[1], y + t * h))
    mesh(H_, [(i * m_ + j, i * m_ + (j + 1) % m_, (i + 1) * m_ + (j + 1) % m_, (i + 1) * m_ + j) for i in range(len(T_) - 1) for j in range(m_)] + [tuple(range(m_))[::-1], tuple((len(T_) - 1) * m_ + j for j in range(m_))], 'pierre')
    if c % 3 == 1: tour(*x, [(.055 * h, y + .958 * h), (.060 * h, y + .965 * h), (.066 * h, y + 1.00 * h), (.056 * h, y + 1.00 * h), (.05 * h, y + .97 * h)], 10)      # couronne
    elif c % 3 == 2: tour(*x, [(.057 * h, y + .945 * h), (.060 * h, y + .975 * h), (.050 * h, y + 1.02 * h), (.006 * h, y + 1.065 * h)], 8, plat=.6, dir=d)      # mitre
    else: tour(*x, [(.064 * h, y + .875 * h), (.066 * h, y + .93 * h), (.058 * h, y + .972 * h), (.02 * h, y + .998 * h)], 10, plat=.9, dir=-d)      # chevelure
    for s in (-1, 1):      # avant-bras ramenés devant
        a = x + e * s * .15 * h; b = x + d * .13 * h + e * s * (.05 + .06 * g) * h; z0, z1 = y + .74 * h, y + (.60 + .05 * (s * (1 if g > .5 else -1))) * h; o = .034 * h; q = np.array([e[0], e[1], 0]) * o; w = np.array([0, 0, 1]) * o; A, B = np.array([*a, z0]), np.array([*b, z1]); mesh([A - q - w, A + q - w, A + q + w, A - q + w, B - q - w, B + q - w, B + q + w, B - q + w], [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], 'pierre')
    if aile:
        for s in (-1, 1): r = Rep((u, v, y), (e[0] * s, e[1] * s, 0), (-d[0], -d[1], 0)); plaque(r, [(.05 * h, .45 * h), (.12 * h, .25 * h), (.24 * h, .18 * h), (.34 * h, .45 * h), (.33 * h, .80 * h), (.22 * h, .98 * h), (.10 * h, .82 * h)], .13 * h, .09 * h)
def rosace(r, c, y, R, n=12, prof=-.9):
    """Grande rose : couronne de pétales, ronde d'oculi, cœur rayonnant."""
    plaque(r, rond(c, y, R, 48), prof + .10, prof + .04, 'vitrail'); e0, e1 = prof + .42, prof + .08
    for a, b, h in ((R + .35, R - .02, .22), (R + .05, R - .24, -.12)): plaque(r, [rond(c, y, a, 48), rond(c, y, b, 48)], h, prof)
    plaque(r, [rond(c, y, R * .23, 24), rond(c, y, R * .15, 24)], e0 + .05, e1); plaque(r, [rond(c, y, R * .13, 12), lobes(c, y, R * .10, 6, 4)], e0, e1)
    for i in range(n):
        t = 2 * PI * i / n; f = lambda s, q, t=t: (c + s * math.cos(t) - q * math.sin(t), y + s * math.sin(t) + q * math.cos(t)); w = .065; plaque(r, [f(R * .21, -w), f(R * .72, -w), f(R * .72, w), f(R * .21, w)], e0, e1); t2 = t + PI / n; g = lambda s, q: (c + s * math.cos(t2) - q * math.sin(t2), y + s * math.sin(t2) + q * math.cos(t2))
        hw = R * .72 * math.sin(PI / n); N = 8; arc = [g(R * .70 + hw * math.sin(PI * j / N), -hw * math.cos(PI * j / N)) for j in range(N + 1)]; arc2 = [g(R * .70 + (hw - .15) * math.sin(PI * j / N), -(hw - .15) * math.cos(PI * j / N)) for j in range(N + 1)]; plaque(r, arc + arc2[::-1], e0, e1)
        q = g(R * .735, 0); plaque(r, [rond(*q, R * .125, 14), lobes(*q, R * .105, 5, 3)], e0 - .06, e1); q = f(R * .915, 0); plaque(r, [rond(*q, R * .085, 12), lobes(*q, R * .07, 3, 4)], e0 - .04, e1)
        hi = R * .36 * math.sin(PI / n) * 1.6; A = [g(R * .40 + hi * math.sin(PI * j / 6), -hi * math.cos(PI * j / 6)) for j in range(7)]; B = [g(R * .40 + (hi - .09) * math.sin(PI * j / 6), -(hi - .09) * math.cos(PI * j / 6)) for j in range(7)]; plaque(r, A + B[::-1], e0 - .05, e1)
def volee(u, v0, y0, v1, y1, e=.42, h=1.15, r=None):
    """Arc-boutant de la culée (v0) au mur (v1), dans le plan d'abscisse u."""
    r = r or Rep((u, 0, 0), (0, 1, 0), (1, 0, 0)); N = 10; D = v1 - v0; hb = [(v0 + D * i / N, y0 - 3.4 + (y1 - y0 + 2.6) * math.sin(PI / 2 * (i / N)) ** .8) for i in range(N + 1)]; plaque(r, hb + [(v1, y1 + .5), (v0, y0 + .5 + (h - 1.15))], e, -e); plaque(r, [(v0, y0 + .5), (v1, y1 + .5), (v1, y1 + .78), (v0, y0 + .78)], e + .16, -e - .16)
    for i in range(7): q = (i + .5) / 7; crochet(r(v0 + D * q, y0 + .75 + (y1 - y0) * q, 0), r.b * 1., .26)
def culee(u, v, s, y1=29., grand=True):
    """Contrefort d'un bas-côté : ressauts, tabernacle à l'ange, grande flèche."""
    a, b = sorted((v - s * 3.0, v + s * 1.9)); bloc(u - 1.05, u + 1.05, a, b, -2, 9); b2 = sorted((v - s * 3.0, v + s * 1.5)); bloc(u - .98, u + .98, *b2, 9, 18); b3 = sorted((v - s * 2.6, v + s * 1.2)); bloc(u - .9, u + .9, *b3, 18, y1)
    for y, e, w in ((8.9, 1.9, 1.05), (17.9, 1.5, .98)): bloc(u - w - .14, u + w + .14, *sorted((v - s * 2.4, v + s * (e + .16))), y - .25, y); mesh([(u - w, v + s * e, y), (u + w, v + s * e, y), (u + w, v + s * (e - .42), y + .9), (u - w, v + s * (e - .42), y + .9), (u - w, v + s * (e - .5), y), (u + w, v + s * (e - .5), y)], [(0, 1, 2, 3), (0, 3, 4), (1, 5, 2), (4, 3, 2, 5), (0, 4, 5, 1)], 'pierre')
    bloc(u - 1.2, u + 1.2, *sorted((v - s * 1.5, v + s * 1.45)), y1, y1 + .4); c = v - s * .05; y = y1 + .4
    for i in (-1, 1):
        for j in (-1, 1): tour(u + i * .92, c + j * 1.1, [(.20, y), (.20, y + .3), (.13, y + .4), (.13, y + 3.5), (.22, y + 3.8), (.22, y + 4.)], 8)
    bloc(u - .45, u + .45, c - .5, c + .5, y, y + .45); statue(u, c + s * .15, y + .45, 3.0, (0, s), int(abs(u * 3 + v)), True); bloc(u - 1.12, u + 1.12, c - 1.3, c + 1.3, y + 4, y + 4.35)
    for a_, n, w, d in (((1, 0, 0), (0, s, 0), 2.3, 1.32), ((1, 0, 0), (0, -s, 0), 2.3, 1.32), ((0, 1, 0), (1, 0, 0), 2.7, 1.14), ((0, 1, 0), (-1, 0, 0), 2.7, 1.14)): gable(Rep((u, c, 0), a_, n), 0, y + 4.2, w, 2.3, d + .05, d - .22, .16)
    for i in (-1, 1):
        for j in (-1, 1): pinacle(u + i * 1.0, c + j * 1.15, y + 4.3, .22, 1.1, 2.2)
    fleche(u, c, y + 4.3, 1.05, 9.5 if grand else 6.5)
def toit(r, L0, L1, w, y, h, m='ardoise', e=.5): plaque(r, [(-w - e, y - .2), (w + e, y - .2), (0, y + h)], L0, L1, m)
NEF = (-68.6, -9.0); P0 = 7.45; YC, YF, YB = 44., 58., 16.8        # corniche haute, faîte, bas-côtés
def travee_haute(r, c, p): mur(r, c - p / 2, c + p / 2, 16, YC, [ogive(c, 25.5, p - 2.3, 34.6)], 1.1); baie(r, c, 25.5, p - 2.3, 34.6); corniche(r, c - p / 2, c + p / 2, 24.3, .3, .5); corniche(r, c - p / 2, c + p / 2, YC - .2, .6, 1.0); balustrade(r, c - p / 2, c + p / 2, YC + .8, 2.3, .95, .35)
def travee_basse(r, c, p, w=None): w = w or p - 2.9; mur(r, c - p / 2, c + p / 2, -2, YB, [ogive(c, 5.2, w, 10.4)], 1.1); baie(r, c, 5.2, w, 10.4); corniche(r, c - p / 2, c + p / 2, 4.0, .3, .5); corniche(r, c - p / 2, c + p / 2, YB - .2, .45, .8); balustrade(r, c - p / 2, c + p / 2, YB + .6, 1.3, .85, .25); plaque(r, [(c - p / 2, -2), (c + p / 2, -2), (c + p / 2, 1.2), (c - p / 2, 1.2)], .35, -.1)
def appentis(r, c, p, v0, v1, y1=22.5): mesh([r(c - p / 2, YB + .4, 0), r(c + p / 2, YB + .4, 0), r(c + p / 2, y1, -(v0 - v1)), r(c - p / 2, y1, -(v0 - v1)), r(c - p / 2, YB - .2, -.3), r(c + p / 2, YB - .2, -.3), r(c + p / 2, y1 - .5, -(v0 - v1)), r(c - p / 2, y1 - .5, -(v0 - v1))], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], 'plomb')
def nef():
    for s in (-1, 1):
        lot('nef_%s' % ('sud' if s > 0 else 'nord')); H, B = Rep((0, 8.6 * s, 0), (1, 0, 0), (0, s, 0)), Rep((0, 16.9 * s, 0), (1, 0, 0), (0, s, 0))
        for i in range(8):
            c = NEF[0] + P0 * (i + .5); travee_haute(H, c, P0); travee_basse(B, c, P0); appentis(B, c, P0, 16.9, 8.6)
        for i in range(9): boutant(NEF[0] + P0 * i, s, 18.7)
def boutant(u, s, v, y1=29.):
    culee(u, v * s, s, y1); r = Rep((u, 0, 0), (0, s, 0), (1, 0, 0)); volee(u, v - 1.5, y1 - 2.2, 8.6, 33., r=r); volee(u, v - 1.2, y1 + 3.6, 8.6, 40.2, r=r); bloc(u - .55, u + .55, *sorted((8.3 * s, 9.5 * s)), 22, 42.5); pinacle(u, 9.1 * s, 42.5, .5, 2.2, 3.2)
def combles():
    lot('combles'); r = Rep((0, 0, 0), (0, 1, 0), (1, 0, 0)); toit(r, -70, 37, 8.2, YC + .9, YF - YC - .9); q = Rep((0, 0, 0), (1, 0, 0), (0, 1, 0)); toit(q, -29.5, 29.5, 7.6, YC + .9, YF - YC - .9)
    for a, b in ((-70, 37),):      # crête de plomb fleurdelisée
        bloc(a, b, -.16, .16, YF - .1, YF + .25, 'plomb'); R = Rep((0, 0, 0), (1, 0, 0), (0, 1, 0)); k = int((b - a) / 1.3)
        for i in range(k): x = a + (i + .5) * (b - a) / k; plaque(R, [(x - .09, YF + .2), (x + .09, YF + .2), (x + .09, YF + .6), (x + .32, YF + .85), (x + .1, YF + .85), (x, YF + 1.35), (x - .1, YF + .85), (x - .32, YF + .85), (x - .09, YF + .6)], .05, -.05, 'plomb')
    bloc(-.16, .16, -29, 29, YF - .1, YF + .25, 'plomb'); tour(37, 0, [(8.9, YC + .7), (.05, YF)], 18, 'ardoise')
    tour(0, 0, [(3.2, YF - 4.), (3.2, YF + 2.5), (3.5, YF + 2.6), (3.5, YF + 3.0), (2.6, YF + 3.2), (.3, YF + 6.4), (.05, YF + 7)], 8, 'ardoise')
    u = 33.; tour(u, 0, [(1.5, YF - 2), (1.5, YF + 1.5), (1.75, YF + 1.6), (1.75, YF + 1.9)], 8, 'plomb')      # clocher à l'ange
    for i in range(8): t = PI / 8 + i * PI / 4; tour(u + 1.35 * math.cos(t), 1.35 * math.sin(t), [(.14, YF + 1.8), (.14, YF + 6.4)], 6, 'plomb'); pinacle(u + 1.5 * math.cos(t), 1.5 * math.sin(t), YF + 6.2, .18, .9, 1.6)
    tour(u, 0, [(1.7, YF + 6.3), (1.7, YF + 6.7), (1.1, YF + 7.), (.5, YF + 12), (.10, YF + 16.5), (.3, YF + 16.7), (.05, YF + 17)], 8, 'plomb'); statue(u, 0, YF + 17, 2.2, (-1, 0), 1, True)
def transept():
    for s in (-1, 1):
        lot('transept_%s' % ('sud' if s > 0 else 'nord'))
        for e in (-1, 1):
            R = Rep((7.9 * e, 0, 0), (0, 1, 0), (e, 0, 0)); [travee_haute(R, s * (8.6 + 4.9 * (i + .5)), 4.9) for i in range(2)]
            uc, vc = 12.6 * e, 23.9 * s; hw = 5.3; tour_basse(uc, vc, hw, s, e)
            bloc(*sorted((7.9 * e, 17.9 * e)), *sorted((8.6 * s, 18.6 * s)), -2, YB); appentis(Rep((17.9 * e, 0, 0), (0, 1, 0), (e, 0, 0)), s * 13.6, 10, 17.9, 7.9); r = Rep((17.9 * e, 0, 0), (0, 1, 0), (e, 0, 0)); baie(r, s * 15.4, 5.2, 3.6, 10.4, prof=-.2)
        F = Rep((0, 30.2 * s, 0), (1, 0, 0), (0, s, 0)); y = 33.2; w = 7.4
        mur(F, -7.6, 7.6, -2, YC, [rond(0, y, 5.0, 48), *[ogive(x, 21.0, 2.2, 23.8) for x in (-4.6, 0, 4.6)], ogive(0, 0, 4.4, 5.6, .75)], 1.3); rosace(F, 0, y, 5.0); plaque(F, [ogive(0, 25.6, 13.2, 32.2, .75), ogive(0, 25.7, 12.3, 32.2, .75)], .35, -.1)
        for x in (-4.6, 0, 4.6): baie(F, x, 21.0, 2.2, 23.8, jours=1)
        portail(F, 0, 4.4, 5.6, 5, .62, gab=5.); corniche(F, -7.6, 7.6, 19.6, .4, .7); corniche(F, -7.6, 7.6, YC - .2, .6, 1.)
        for i in range(7): x = -6.3 + 2.1 * i; plaque(F, [ogive(x, 45.6, 1.9, 49.0, 1., 5), ogive(x, 45.8, 1.5, 49.0, 1., 5)], .45, -.1); statue(*F(x, 0, .30)[:2], 45.9, 2.9, (0, s), i + 3)
        plaque(F, [(-7.6, YC + .7), (7.6, YC + .7), (7.6, 50.9), (-7.6, 50.9)], .1, -.9); gable(F, 0, 50.9, 15.2, 12.5, .2, -.9, .6, oeil=1.3); rosace(F, 0, 50.9 + 12.5 * .36, 1.25, 6, -.5)
def tour_basse(uc, vc, hw, s, e):
    """Tours courtes des croisillons, restées sans flèche : baies hautes ouvertes."""
    for a, n, k in (((1, 0, 0), (0, s, 0), 1), ((1, 0, 0), (0, -s, 0), 0), ((0, 1, 0), (e, 0, 0), 1), ((0, 1, 0), (-e, 0, 0), 0)):
        r = Rep((uc + n[0] * hw, vc + n[1] * hw, 0), a, n); T = [ogive(x, 45.5, 3.0, 50.5, 1.1) for x in (-2.1, 2.1)]; lo = [ogive(0, 24.5, 4.6, 34.5)] if k else []; lb = [ogive(0, 5.2, 4.2, 10.6)] if k else []; mur(r, -hw, hw, -2, 54.5, T + lo + lb, 1.0)
        for x in (-2.1, 2.1): baie(r, x, 45.5, 3.0, 50.5, 1.1, 2, 4, -.9, vitre=False)
        if k: baie(r, 0, 24.5, 4.6, 34.5); baie(r, 0, 5.2, 4.2, 10.6); corniche(r, -hw, hw, 20.2, .4, .7); gable(r, 0, 36.6, 6.2, 6.4, .25, -.1, .25)
        corniche(r, -hw, hw, YC - .2, .5, .9); corniche(r, -hw, hw, 54.3, .6, .9); balustrade(r, -hw, hw, 55.2, 1.9, .9, .3)
        if k:
            for x in (-hw, hw):
                p = r(x, 0, .3); q = (p[0], p[1]); bloc(q[0] - 1.15, q[0] + 1.15, q[1] - 1.15, q[1] + 1.15, -2, 22); bloc(q[0] - .95, q[0] + .95, q[1] - .95, q[1] + .95, 22, 40); pinacle(*q, 40, .7, 3.5, 4.6)
    bloc(uc - hw + .3, uc + hw - .3, vc - hw + .3, vc + hw - .3, 43.5, 44.2); bloc(uc - hw + .6, uc + hw - .6, vc - hw + .6, vc + hw - .6, 54.6, 55)
    for i in (-1, 1):
        for j in (-1, 1): tour(uc + i * (hw - .2), vc + j * (hw - .2), [(1.1, YC), (1.1, 55.3), (1.3, 55.5), (1.3, 56.)], 8); fleche(uc + i * (hw - .2), vc + j * (hw - .2), 56, 1.0, 5)
def portail(r, c, w, ys, ordres, pas, statues=True, gab=7.5, av=0., KP=.75):
    """Portail ébrasé : voussures, statues-colonnes, tympan vitré, trumeau, gâble à crochets."""
    top = sommet(w, ys, KP)
    for i in range(ordres):
        G = ogive(c, 0, w + 2 * pas * i, ys + .12 * i, KP, 12); d = av + pas * (i + 1); plaque(r, [grandit(c, G, pas), G], d, d - pas - .05); q = grandit(c, G, pas * .5); q = q[2:]      # figurines des voussures
        n = 7 + 2 * i
        for j in range(n): a = q[int((j + .5) / n * (len(q) - 1))]; p = r(a[0], a[1], d + .10); tour(p[0], p[1], [(.05, p[2] - .42), (.17, p[2] - .36), (.15, p[2] + .1), (.19, p[2] + .24), (.08, p[2] + .32), (.11, p[2] + .44), (.03, p[2] + .54)], 7)
        for s in (-1, 1):
            x = c + s * (w / 2 + pas * (i + .5)); p = r(x, 0, d); bloc(p[0] - .31, p[0] + .31, p[1] - .31, p[1] + .31, -2, .75); tour(p[0], p[1], [(.33, .75), (.33, .85), (.24, .95), (.17, 1.0), (.17, 1.72), (.24, 1.86), (.33, 1.95), (.33, 2.1)], 10)
            if statues: statue(p[0], p[1], 2.1, 2.9, r.n[:2] + r.a[:2] * -s * .6, i * 2 + int(s > 0) + int(abs(c)))
            dais(p[0], p[1], 5.2, .36)
    b = w + 2 * pas * ordres; d = av + pas * ordres; yt = sommet(b, ys + .12 * ordres, KP); G = ogive(c, -2, b - .02, ys + .12 * ordres, KP, 12)
    plaque(r, [[(c - b / 2 - .7, -2), (c + b / 2 + .7, -2), (c + b / 2 + .7, ys + 2.6), (c, yt + 1.6), (c - b / 2 - .7, ys + 2.6)], [(x, y + (.001 if y > -2 else .002)) for x, y in G]], d, d - .7); yb = ys + 2.4; bw = b + 1.9; gab = yt + gab - yb; gable(r, c, yb, bw, gab, d + .25, d - .45, .42, plein=False); A = [p for p in G[2:] if p[1] > yb + .05]; plaque(r, [(c - bw / 2 + .1, yb), (A[-1][0], yb), *A[::-1], (A[0][0], yb), (c + bw / 2 - .1, yb), (c, yb + gab - .2)], d + .15, d - .45)
    k = 3 if b < 12 else 5      # groupe sculpté du gâble
    for i in range(k): h_ = yt + .9 + (.8 if i == k // 2 else 0); p = r(c + (i - (k - 1) / 2) * 1.25, h_, d + .45); bloc(p[0] - .5, p[0] + .5, p[1] - .5, p[1] + .5, h_ - .3, h_); statue(p[0], p[1], p[2], 2.3, r.n[:2], i + 5, i != k // 2)
    plaque(r, [[(c - w / 2, ys - .1), (c + w / 2, ys - .1), (c + w / 2, ys + .6), (c - w / 2, ys + .6)]], .1, -.8); T = ogive(c, ys + .6, w, ys + .61, KP); plaque(r, T, -.5, -.6, 'vitrail'); rr = (top - ys) * .40; plaque(r, [T, rond(c, ys + .75 + rr, rr, 24)], -.2, -.5); rosace(r, c, ys + .75 + rr, rr, 8, -.55)
    for s in (-1, 1):
        x = c + s * w / 4; h = ys - .1; plaque(r, [(x - w / 4 + .12, 0), (x + w / 4 - .12, 0), (x + w / 4 - .12, h), (x - w / 4 + .12, h)], -.55, -.7, 'porte')
        for i in range(1, 6): plaque(r, [(x - w / 4 + .2, h * i / 6 - .07), (x + w / 4 - .2, h * i / 6 - .07), (x + w / 4 - .2, h * i / 6 + .07), (x - w / 4 + .2, h * i / 6 + .07)], -.49, -.58, 'sombre')
    p = r(c, 0, -.25); bloc(p[0] - .32, p[0] + .32, p[1] - .32, p[1] + .32, -2, ys); statue(*r(c, 0, .12)[:2], 1.6, 2.7, r.n[:2], 2)
    for i in range(4): plaque(r, [(c - b / 2, -2), (c + b / 2, -2), (c + b / 2, .02 - .16 * i), (c - b / 2, .02 - .16 * i)], d * .2 + .45 * i, -1)
def chevet():
    lot('chevet'); C = 37.
    for s in (-1, 1):
        H, B = Rep((0, 8.6 * s, 0), (1, 0, 0), (0, s, 0)), Rep((0, 22.6 * s, 0), (1, 0, 0), (0, s, 0)); p = (C - 17.9) / 3
        for i in range(3): c = 17.9 + p * (i + .5); travee_haute(H, c, p); travee_basse(B, c, p); appentis(B, c, p, 22.6, 8.6, 23.5); bloc(c - p / 2, c + p / 2, *sorted((9 * s, 21.6 * s)), -2, YB - .2)
        travee_haute(H, 12.9, 10.)
        for i in range(4): u = 17.9 + p * i; culee(u, 23.6 * s, s, 27, False); r = Rep((u, 0, 0), (0, s, 0), (1, 0, 0)); tour(u, 15.8 * s, [(1.0, YB), (1.0, 32)], 4, ph=PI / 4); pinacle(u, 15.8 * s, 32, .8, 3.2, 5.5); volee(u, 21.8, 26.5, 15.8, 29.5, r=r); volee(u, 15.2, 29.5, 8.6, 33.5, r=r); volee(u, 15.2, 36.2, 8.6, 40.5, r=r); bloc(u - .55, u + .55, *sorted((8.3 * s, 9.5 * s)), 22, 42.5); pinacle(u, 9.1 * s, 42.5, .5, 2.2, 3.2)
    n = 7; A = [-PI / 2 + PI * i / n for i in range(n + 1)]
    def pan(R, a0, a1): p, q = np.array([C + R * math.cos(a0), R * math.sin(a0)]), np.array([C + R * math.cos(a1), R * math.sin(a1)]); m = (p + q) / 2; L = np.linalg.norm(q - p); t = (q - p) / L; return Rep((*m, 0), (*t, 0), (t[1], -t[0], 0)), L
    for i in range(n): r, L = pan(8.6, A[i], A[i + 1]); L += .02; mur(r, -L / 2, L / 2, 16, YC, [ogive(0, 25.5, L - 1.3, 35.6, 1.1)], 1.); baie(r, 0, 25.5, L - 1.3, 35.6, 1.1); corniche(r, -L / 2, L / 2, YC - .2, .6, 1.); balustrade(r, -L / 2, L / 2, YC + .8, 2.3, .8, .35)
    for i in range(n + 1):
        t = A[i]; d = (math.cos(t), math.sin(t)); r = Rep((C, 0, 0), (*d, 0), (-d[1], d[0], 0)); pinacle(C + 9.2 * d[0], 9.2 * d[1], 42.5, .45, 2.2, 3.)
        if 0 < i < n: pu, pv = C + 21.3 * d[0], 21.3 * d[1]; tour(pu, pv, [(1.7, -2), (1.7, 12), (1.45, 12.6), (1.45, 27)], 4, ph=PI / 4, dir=d); tour(C + 15 * d[0], 15 * d[1], [(1.2, YB), (1.2, 32)], 4, ph=PI / 4, dir=d); pinacle(C + 15 * d[0], 15 * d[1], 32, .75, 3., 5.5); pinacle(pu, pv, 27, .85, 3.6, 6.5); volee(0, 20.6, 26, 15.2, 29, r=r); volee(0, 14.6, 29.5, 8.8, 33.5, r=r); volee(0, 14.6, 36, 8.8, 40.5, r=r)
    tour(C, 0, [(16.2, -2), (16.2, YB), (16.7, YB + .1), (16.7, YB + .5), (8.8, 23.5)], 28, 'pierre'); tour(C, 0, [(16.75, YB + .55), (8.7, 23.6)], 28, 'plomb')
    for a in (-88, -44, 0, 44, 88):      # chapelles rayonnantes
        t = math.radians(a); cu, cv = C + 17.4 * math.cos(t), 17.4 * math.sin(t); R = 5.6
        for i in range(5):
            a0, a1 = t - 1.75 + 3.5 * i / 5, t - 1.75 + 3.5 * (i + 1) / 5; p, q = np.array([cu + R * math.cos(a0), cv + R * math.sin(a0)]), np.array([cu + R * math.cos(a1), cv + R * math.sin(a1)]); m = (p + q) / 2; L = np.linalg.norm(q - p); w = (q - p) / L; r = Rep((*m, 0), (*w, 0), (w[1], -w[0], 0)); L += .02
            mur(r, -L / 2, L / 2, -2, YB, [ogive(0, 5.2, L - 1.25, 11.2)], .9); baie(r, 0, 5.2, L - 1.25, 11.2); corniche(r, -L / 2, L / 2, 4., .3, .5); corniche(r, -L / 2, L / 2, YB - .2, .45, .8); balustrade(r, -L / 2, L / 2, YB + .6, 1.5, .7, .25)
            if i: tour(*p, [(.95, -2), (.95, 10), (.75, 10.6), (.75, YB - .5)], 4, ph=PI / 4, dir=(math.cos(a0), math.sin(a0))); statue(*(p + .2 * np.array([math.cos(a0), math.sin(a0)])), YB - .4, 2.6, (math.cos(a0), math.sin(a0)), i, True)
        tour(cu, cv, [(R + .2, YB + .5), (.05, YB + 6.5)], 10, 'plomb')
def tour_ouest(s):
    uc, vc, h = -76., 12.4 * s, 6.3; Y0, Y1, Y2 = 21.5, 53.5, 80.
    R = {k: Rep((uc + n[0] * h, vc + n[1] * h, 0), a, n) for k, a, n in (('O', (0, 1, 0), (-1, 0, 0)), ('E', (0, 1, 0), (1, 0, 0)), ('X', (1, 0, 0), (0, s, 0)), ('I', (1, 0, 0), (0, -s, 0)))}
    for k, r in R.items():
        bas = k in 'OX'; T1 = [ogive(x, 25.2, 3.1, 36.2, 1.2) for x in (-2.15, 2.15)] if bas else []; T0 = [ogive(0, 5.2, 4.6, 11.)] if k == 'X' else [ogive(0, 0, 4.2, 6.6, .75)] if k == 'O' else []; mur(r, -h, h, -2, Y1, T1 + T0, 1.1)
        for x in (-2.15, 2.15) if bas else (): baie(r, x, 25.2, 3.1, 36.2, 1.2, 2, 5, -.95, vitre=k != 'O')
        if k == 'X': baie(r, 0, 5.2, 4.6, 11.)
        if bas: corniche(r, -h, h, Y0, .5, .9); gable(r, -2.15, 40.2, 4.2, 5.4, .35, 0, .25); gable(r, 2.15, 40.2, 4.2, 5.4, .35, 0, .25)
        for y in (46.0, Y1 - .4): corniche(r, -h, h, y, .55, .9)
        # étage du beffroi : longues baies jumelles ouvertes
        mur(r, -h + .8, h - .8, Y1, Y2 - .5, [ogive(x, Y1 + 2.4, 3.5, 70.5, 1.3) for x in (-2.25, 2.25)], .95)
        for x in (-2.25, 2.25): baie(r, x, Y1 + 2.4, 3.5, 70.5, 1.3, 2, 5, -.8, vitre=False); gable(r, x, 73.2, 4.5, 5.6, .3, 0, .25)
        balustrade(r, -h + .8, h - .8, Y1 + .4, 1.9, .8, .2); corniche(r, -h + .8, h - .8, Y2 - .8, .7, 1.1); balustrade(r, -h, h, Y2 + .3, 2.0, .85, .5)
    bloc(uc - h + .4, uc + h - .4, vc - h + .4, vc + h - .4, Y1 - .6, Y1 + .1); bloc(uc - h + .6, uc + h - .6, vc - h + .6, vc + h - .6, Y2 - .6, Y2 + .2); tour(uc, vc, [(5.6, Y2), (.3, Y2 + 2.4)], 4, 'plomb')
    bloc(uc - 2.2, uc + 2.2, vc - .3, vc + .3, 66, 66.6, 'porte'); tour(uc, vc, [(1.15, 63.2), (1.12, 63.4), (.85, 64.2), (.72, 65.2), (.55, 65.7), (.12, 65.9), (.1, 66.1)], 24, 'sombre')
    for i in (-1, 1):      # tourelles d'angle ajourées, à pans
        for j in (-1, 1):
            a, b = uc + i * (h - .1), vc + j * (h - .1)
            if (i, j) != (1, -s) or 1:
                if i < 0 or j == s: bloc(a - 1.35, a + 1.35, b - 1.35, b + 1.35, -2, Y0); bloc(a - 1.15, a + 1.15, b - 1.15, b + 1.15, Y0, 38.5); tabernacle(a, b, 38.5, 1.0, (i, 0) if i < 0 else (0, j))
            tour(a, b, [(.62, Y1), (.62, Y2)], 8)
            for lv in range(4):
                y = Y1 + .2 + lv * 6.55; tour(a, b, [(1.55, y), (1.75, y + .2), (1.75, y + .5), (1.5, y + .7)], 8)
                for k in range(8):
                    t = PI / 8 + k * PI / 4; tour(a + 1.38 * math.cos(t), b + 1.38 * math.sin(t), [(.17, y + .6), (.11, y + .8), (.11, y + 5.0), (.19, y + 5.3)], 6); t += PI / 8; r = Rep((a, b, 0), (-math.sin(t), math.cos(t), 0), (math.cos(t), math.sin(t), 0)); O = ogive(0, y + 4.6, .86, y + 5.1, 1., 4); plaque(r, [[(-.56, y + 4.6), (.56, y + 4.6), (.56, y + 6.6), (-.56, y + 6.6)], [(x, max(v, y + 4.601)) for x, v in O]], 1.38, 1.18)
            tour(a, b, [(1.65, Y2 + .2), (1.85, Y2 + .4), (1.85, Y2 + .8), (1.5, Y2 + 1.)], 8); balustrade_ronde(a, b, Y2 + .8, 1.7); tour(a, b, [(1.2, Y2 + .8), (1.2, Y2 + 1.4), (.1, Y2 + 2.)], 8, 'plomb')
def balustrade_ronde(a, b, y, R):
    for k in range(8): t = k * PI / 4; r = Rep((a, b, 0), (-math.sin(t), math.cos(t), 0), (math.cos(t), math.sin(t), 0)); L = R * math.tan(PI / 8); balustrade(r, -L, L, y, 1.5, .7, R * .96)
def tabernacle(a, b, y, c, d):
    """Niche à colonnettes et statue, coiffée d'une flèche, devant un contrefort."""
    bloc(a - 1.3, a + 1.3, b - 1.3, b + 1.3, y, y + .4)
    for i in (-1, 1):
        for j in (-1, 1): tour(a + i * c, b + j * c, [(.2, y + .4), (.13, y + .7), (.13, y + 5.), (.22, y + 5.3)], 8)
    bloc(a - .5, a + .5, b - .5, b + .5, y + .4, y + .9); statue(a + d[0] * .2, b + d[1] * .2, y + .9, 3.9, d, int(abs(a + b))); bloc(a - 1.25, a + 1.25, b - 1.25, b + 1.25, y + 5.3, y + 5.7)
    for A, n in (((1, 0, 0), (0, 1, 0)), ((1, 0, 0), (0, -1, 0)), ((0, 1, 0), (1, 0, 0)), ((0, 1, 0), (-1, 0, 0))): gable(Rep((a, b, 0), A, n), 0, y + 5.5, 2.5, 2.8, 1.3, 1.05, .17)
    fleche(a, b, y + 5.6, 1.05, 8.2)
def facade():
    for s in (-1, 1): lot('tour_%s' % ('sud' if s > 0 else 'nord')); tour_ouest(s)
    lot('facade'); F = Rep((-82.3, 0, 0), (0, 1, 0), (-1, 0, 0)); y = 33.4; mur(F, -6.3, 6.3, -2, YC + 2, [rond(0, y, 5.9, 48), ogive(0, 0, 5.8, 8.2, .75)], 1.4); rosace(F, 0, y, 5.9); corniche(F, -6.3, 6.3, 21.5, .5, .9)
    for q in (.0, .5): plaque(F, [ogive(0, 23.0, 13.9 - q * 2, 32.6, .78, 14), ogive(0, 23.1, 12.9 - q * 2 + .1, 32.6, .78, 14)], .9 - q, -.1)
    P = [ogive(0, 23.0, 12.9, 32.6, .78, 14)][0][2:]
    for i in range(2, len(P) - 2, 2): p = F(P[i][0] * .93, P[i][1] - .3, .25); statue(p[0], p[1], p[2], 1.5, (-1, 0), i)
    portail(F, 0, 5.8, 8.2, 6, .68, gab=7.5)
    for s in (-1, 1): portail(F, 12.4 * s, 4.2, 6.6, 6, .62, gab=6.5)
    for x in (-18.7, -6.25, 6.25, 18.7): p = F(x, 0, 2.3); bloc(p[0] - 2.3, p[0] + 2.3, p[1] - .72, p[1] + .72, -2, 14.5); pinacle(p[0] - 1.1, p[1], 14.5, .85, 4.2, 6.); pinacle(p[0] + 1.1, p[1], 14.5, .8, 6.2, 7.); statue(p[0] - 2.35, p[1], 5.2, 2.9, (-1, 0), int(abs(x)))
    # galerie des rois
    n = 27; L = 37.4; G = Rep((-82.3, 0, 0), (0, 1, 0), (-1, 0, 0)); w = L / n; plaque(G, [(-L / 2, 46.8), (L / 2, 46.8), (L / 2, 53.3), (-L / 2, 53.3)], .3, -1)
    for i in range(n):
        x = -L / 2 + w * (i + .5); statue(*G(x, 0, .95)[:2], 47.4, 4.3, (-1, 0), i * 2 + 1); gable(G, x, 52.3, w * .98, 2.3, 1.45, 1.1, .12); plaque(G, [[(x - w / 2, 51.2), (x + w / 2, 51.2), (x + w / 2, 52.9), (x - w / 2, 52.9)], [(a, max(b, 51.201)) for a, b in ogive(x, 51.2, w - .25, 51.4, 1., 5)]], 1.4, 1.15)
    for i in range(n + 1): tour(*G(-L / 2 + w * i, 0, 1.28)[:2], [(.2, 46.9), (.12, 47.4), (.12, 50.9), (.2, 51.2)], 8)
    plaque(G, [(-L / 2, 46.2), (L / 2, 46.2), (L / 2, 47.4), (-L / 2, 47.4)], 1.6, 0); corniche(G, -L / 2, L / 2, 45.9, 1.7, .6); balustrade(G, -6.3, 6.3, 53.4, 1.9, .85, 1.3)
    g = Rep((-80.8, 0, 0), (0, 1, 0), (-1, 0, 0)); gable(g, 0, 53.2, 12.6, 8.5, .2, -.8, .5); statue(*g(0, 0, .5)[:2], 54.5, 4.2, (-1, 0), 2)
    bloc(-82, -69.5, -6.2, 6.2, YC, YC + 1.2, 'plomb'); bloc(-69.8, -68.6, -17, -8, -2, YC); bloc(-69.8, -68.6, 8, 17, -2, YC)
    lot('sol'); bloc(-69, 37, -8.2, 8.2, -2, .3, 'sombre')
def mat(n):
    m = bpy.data.materials.get(n) or bpy.data.materials.new(n); m.use_nodes = True; b = next(x for x in m.node_tree.nodes if x.type == 'BSDF_PRINCIPLED'); c = {'pierre': (.50, .43, .33), 'vitrail': (.05, .06, .12), 'ardoise': (.10, .11, .13), 'plomb': (.24, .26, .27), 'porte': (.13, .035, .022), 'sombre': (.05, .05, .05)}[n]; b.inputs['Base Color'].default_value = (*c, 1); b.inputs['Roughness'].default_value = .25 if n == 'vitrail' else .85; return m
def ombre(pas=.5):
    """Volume d'ombre : part de matière autour de chaque point, serrée (rouge) et large (vert)."""
    from scipy.ndimage import gaussian_filter; import zstandard, struct
    lo = np.array([-92., -42., -3.]); dim = np.array([312, 168, 196]); G = np.zeros(dim, 'f4'); rng = np.random.default_rng(1)
    for V, F, Ms, U in lots.values():
        V = np.array(V)
        for f, m in zip(F, Ms):
            if M[m] == 'sombre': continue
            Q = V[list(f)]
            for i in range(1, len(Q) - 1):
                a, b, c = Q[0], Q[i], Q[i + 1]; n = int(min(4e5, np.linalg.norm(np.cross(b - a, c - a)) * .5 * 14 / pas ** 2)) + 1; r = rng.random((n, 2)); s = r.sum(1) > 1; r[s] = 1 - r[s]; I = np.floor((a + r[:, :1] * (b - a) + r[:, 1:] * (c - a) - lo) / pas).astype(int); k = np.all((I >= 0) & (I < dim), 1); I = I[k]; G[I[:, 0], I[:, 1], I[:, 2]] = 1
    A = [gaussian_filter(G, s, truncate=3) for s in (1.1, 4.)]; B = np.stack([np.clip(x * k * 255, 0, 255) for x, k in zip(A, (1., 2.))], -1).astype('u1').transpose(2, 1, 0, 3)      # tranches y, lignes v, colonnes u
    open('assets/pc/ville/cathedrale_ombre.bin', 'wb').write(struct.pack('<6i', *map(int, dim), *(lo * 10).astype(int).tolist()) + zstandard.ZstdCompressor(level=12).compress(B.tobytes())); print('OMBRE', [round(float(x.max()), 2) for x in A])
def main():
    nef(); combles(); transept(); chevet(); facade(); bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(); tous = []; total = 0
    import bmesh
    for n, (V, F, Ms, U) in lots.items():
        me = bpy.data.meshes.new(n); me.from_pydata([(u, -v, y) for u, v, y in V], [], F); [me.materials.append(mat(m)) for m in M]; me.polygons.foreach_set('material_index', Ms); uv = me.uv_layers.new(name='UVMap'); li = np.empty(len(me.loops), int); me.loops.foreach_get('vertex_index', li); uv.data.foreach_set('uv', np.array(U, 'f4')[li].ravel())
        bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4]); bm.to_mesh(me); bm.free(); me.validate(); o = bpy.data.objects.new(n, me); bpy.context.collection.objects.link(o); tous.append(o)
        for p in me.polygons: p.use_smooth = True
        bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40)); [bpy.ops.object.modifier_apply(modifier=q.name) for q in list(o.modifiers)]; o.select_set(False); me.calc_loop_triangles(); total += len(me.loop_triangles); print('MORCEAU', n, len(me.vertices), len(me.loop_triangles))
    print('TOTAL', total); sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 20
    if sc.world is None: sc.world = bpy.data.worlds.new('m')
    sc.world.light_settings.distance = 5.
    if '--vue' not in sys.argv or '--ao' in sys.argv:
        for o in tous: o.select_set(True)
        ombre(); bpy.ops.export_scene.gltf(filepath='assets/pc/ville/cathedrale.glb', export_format='GLB', use_selection=True, export_yup=True, export_animations=False)
    if '--vue' in sys.argv:
        d = sys.argv[sys.argv.index('--vue') + 1]; sun = bpy.data.objects.new('s', bpy.data.lights.new('s', 'SUN')); sun.data.energy = 3.5; sun.rotation_euler = (.75, -.75, 0); bpy.context.collection.objects.link(sun); sc.world.use_nodes = True; next(n_ for n_ in sc.world.node_tree.nodes if n_.type == 'BACKGROUND').inputs[0].default_value = (.50, .64, .9, 1)
        bpy.ops.mesh.primitive_plane_add(size=600); cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); bpy.context.collection.objects.link(cam); sc.camera = cam; sc.render.resolution_x, sc.render.resolution_y = 1100, 800; sc.cycles.samples = 10; sc.cycles.use_denoising = False
        for n, p, c, f in (('a', (-165, 42, 14), (-76, 0, 38), 1.0), ('b', (70, 110, 50), (0, 0, 24), 1.1), ('c', (-112, 14, 2), (-82, 2, 14), 1.1)): cam.location = (p[0], -p[1], p[2]); cam.rotation_euler = (Vector((c[0], -c[1], c[2])) - cam.location).to_track_quat('-Z', 'Y').to_euler(); cam.data.angle = f; sc.render.filepath = d + '/cath_%s.png' % n; bpy.ops.render.render(write_still=True)
main()
