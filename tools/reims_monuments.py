"""Grands monuments de Reims, sculptés un par un. Plans, hauteurs et faîtages relevés sur le LiDAR HD de l'IGN ;
le dessin des façades est une interprétation simplifiée. Repère de chaque monument : u dans sa longueur, v en travers."""
import math, numpy as np
PI = math.pi
PIERRE, ROSE, PORTE = 14, 15, 17
class Mon:
    def __init__(m, V, I, W, hgt, c, u):
        m.V, m.I, m.W = V, I, W; m.c = np.array(c, float); m.u = np.array(u, float) / np.hypot(*u); m.v = np.array([-m.u[1], m.u[0]]); m.y0 = float(hgt(*c))
    def xz(m, a, b): return m.c + m.u * a + m.v * b
    def P(m, a, b, y): q = m.xz(a, b); return (q[0], m.y0 + y, q[1])
    def fan(m, ps, uv, k):
        """Face pleine ; ps en (a, b, y)."""
        V = m.V; s = len(V[0]); V[0].extend(m.P(*p) for p in ps); V[1].extend(uv); V[2].extend([k] * len(ps))
        for i in range(1, len(ps) - 1): m.I.extend((s, s + i, s + i + 1))
    def k(m, st, n=1, q=.45): return (st + q * .9, n)
    def wall(m, a0, b0, a1, b1, y0, y1, st, fh=1e9, bay=1., q=.45, y1b=None, shop=0):
        """Mur de (a0,b0) à (a1,b1) ; fh hauteur d'étage, bay largeur de travée."""
        L = math.hypot(a1 - a0, b1 - b0); n = max(1, round(L / bay)) if st in (0, 1, 3, 5, 19, 20, 27) else L; f = max(1, round((y1 - max(y0, 0)) / fh)) if fh < 1e8 else 1; h = (y1 - max(y0, 0)) / f if fh < 1e8 else 1.; z = max(y0, 0); t = y1 if y1b is None else y1b
        m.fan([(a0, b0, y0), (a1, b1, y0), (a1, b1, t), (a0, b0, y1)], [(0, (y0 - z) / h if fh < 1e8 else y0), (n, (y0 - z) / h if fh < 1e8 else y0), (n, (t - z) / h if fh < 1e8 else t), (0, (y1 - z) / h if fh < 1e8 else y1)], m.k(st, f + .5 * shop, q))
    def box(m, a0, a1, b0, b1, y0, y1, st=PIERRE, fh=1e9, bay=1., q=.45, top=PIERRE, solid=False):
        for s in ((a0, b0, a1, b0), (a1, b0, a1, b1), (a1, b1, a0, b1), (a0, b1, a0, b0)):
            m.wall(*s, y0, y1, st, fh, bay, q)
            if solid: m.W.append((*m.xz(*s[:2]), *m.xz(*s[2:])))
        for y in ((y1, y0) if y0 > 2 else (y1,)): m.fan([(a0, b0, y), (a1, b0, y), (a1, b1, y), (a0, b1, y)], [(a0, b0), (a1, b0), (a1, b1), (a0, b1)], m.k(top, 1, q))
    def band(m, a0, a1, b0, b1, y, h=.5, e=.5): m.box(a0 - e, a1 + e, b0 - e, b1 + e, y, y + h)
    def roof(m, a0, a1, b0, b1, y, r, mat=11, hip0=0., hip1=0., gable=1, ax=0, q=.3, e=.35):
        """Deux versants, faîtage selon u (ax=0) ou v (ax=1) ; hip0/hip1 : retrait du faîtage aux bouts (croupe)."""
        if ax: T = lambda s, t, h: (t, s, h); s0, s1, t0, t1 = b0, b1, a0, a1
        else: T = lambda s, t, h: (s, t, h); s0, s1, t0, t1 = a0, a1, b0, b1
        c = (t0 + t1) / 2; sl = math.hypot((t1 - t0) / 2, r); k = m.k(mat, 0, q); d = e * r / max(c - t0, .1)
        for t, g in ((t0, -1), (t1, 1)): m.fan([T(s0 - (e if hip0 else 0), t + g * e, y - d), T(s1 + (e if hip1 else 0), t + g * e, y - d), T(s1 - hip1, c, y + r), T(s0 + hip0, c, y + r)], [(0, 0), (s1 - s0, 0), (s1 - s0 - hip1, sl), (hip0, sl)], k)
        for s, h, g in ((s0, hip0, -1), (s1, hip1, 1)):
            if h: m.fan([T(s + g * e, t0 - e, y - d), T(s + g * e, t1 + e, y - d), T(s - g * h, c, y + r)], [(0, 0), (t1 - t0, 0), ((t1 - t0) / 2, sl)], k)
            elif gable: m.fan([T(s, t0, y), T(s, t1, y), T(s, c, y + r)], [(t0, y), (t1, y), (c, y + r)], m.k(PIERRE))
    def pent(m, a0, b0, a1, b1, a2, b2, a3, b3, y0, y1, mat=11, q=.3):
        """Appentis : bas de (a0,b0) à (a1,b1), haut de (a2,b2) à (a3,b3)."""
        L = math.hypot(a1 - a0, b1 - b0); s = math.hypot(math.hypot(a3 - a0, b3 - b0), y1 - y0); m.fan([(a0, b0, y0), (a1, b1, y0), (a2, b2, y1), (a3, b3, y1)], [(0, 0), (L, 0), (L, s), (0, s)], m.k(mat, 0, q))
    def rev(m, a, b, prof, st=PIERRE, n=16, t0=0., t1=2 * PI, q=.45, um=1., vm=1., fl=1):
        """Surface de révolution : prof = [(rayon, hauteur)…] ; um, vm : tours et mètres ramenés en travées et étages."""
        for (r0, y0), (r1, y1) in zip(prof[:-1], prof[1:]):
            for i in range(n):
                a0, a1 = t0 + (t1 - t0) * i / n, t0 + (t1 - t0) * (i + 1) / n; R = max(r0, r1) if um == 1. else 1.
                m.fan([(a + r0 * math.cos(a0), b + r0 * math.sin(a0), y0), (a + r0 * math.cos(a1), b + r0 * math.sin(a1), y0), (a + r1 * math.cos(a1), b + r1 * math.sin(a1), y1), (a + r1 * math.cos(a0), b + r1 * math.sin(a0), y1)],
                      [((a0 - t0) * R * um, y0 * vm), ((a1 - t0) * R * um, y0 * vm), ((a1 - t0) * R * um, y1 * vm), ((a0 - t0) * R * um, y1 * vm)], m.k(st, fl, q))
    def dome(m, a, b, r, y, h, st=PIERRE, n=20, t0=0., t1=2 * PI, q=.45, N=7): m.rev(a, b, [(max(r * math.cos(PI / 2 * i / N), .01), y + h * math.sin(PI / 2 * i / N)) for i in range(N + 1)], st, n, t0, t1, q)
    def vault(m, a0, a1, b0, b1, y, h, st, N=16, um=1., vm=1., ends=None, p=1., q=.45):
        """Berceau selon u ; ends : style des tympans."""
        c, w = (b0 + b1) / 2, (b1 - b0) / 2; z = [(c - w * math.cos(PI * i / N), y + h * math.sin(PI * i / N) ** p) for i in range(N + 1)]; s = 0
        for (c0, y0), (c1, y1) in zip(z[:-1], z[1:]):
            l = math.hypot(c1 - c0, y1 - y0); m.fan([(a0, c0, y0), (a1, c0, y0), (a1, c1, y1), (a0, c1, y1)], [(0, s * vm), ((a1 - a0) * um, s * vm), ((a1 - a0) * um, (s + l) * vm), (0, (s + l) * vm)], m.k(st, 1, q)); s += l
            for a in (a0, a1) if ends else (): m.fan([(a, c0, y), (a, c1, y), (a, c1, y1), (a, c0, y0)], [(c0, 0), (c1, 0), (c1, y1 - y), (c0, y0 - y)], m.k(ends, 1, q))
    def arch(m, a, b, w, y0, h, d=0., st=27, face='b', e=.28, t=.45):
        """Grande baie en plein cintre plaquée sur une façade (face b : mur parallèle à u), avec son encadrement."""
        g = 1 if d >= 0 else -1; T = (lambda s, z, y: (a + s, b + g * z, y)) if face == 'b' else (lambda s, z, y: (b + g * z, a + s, y)); r = w / 2; ys = y0 + h - r
        c = [(-r, y0)] + [(-r * math.cos(PI * i / 12), ys + r * math.sin(PI * i / 12)) for i in range(13)] + [(r, y0)]
        m.fan([T(s, .05, y) for s, y in c], [(s + r, y - y0) for s, y in c], m.k(st)); o = [(s * (1 + t / r), y if i in (0, 14) else ys + (y - ys) * (1 + t / r)) for i, (s, y) in enumerate(c)]
        for p, q, p2, q2 in zip(c[:-1], c[1:], o[:-1], o[1:]):
            m.fan([T(p[0], e, p[1]), T(q[0], e, q[1]), T(q2[0], e, q2[1]), T(p2[0], e, p2[1])], [p, q, q2, p2], m.k(PIERRE)); m.fan([T(p2[0], e, p2[1]), T(q2[0], e, q2[1]), T(q2[0], 0, q2[1]), T(p2[0], 0, p2[1])], [p2, q2, q2, p2], m.k(PIERRE)); m.fan([T(p[0], e, p[1]), T(q[0], e, q[1]), T(q[0], 0, q[1]), T(p[0], 0, p[1])], [p, q, q, p], m.k(PIERRE))
    def col(m, a, b, r, y0, y1, n=8): m.rev(a, b, [(r * 1.35, y0), (r * 1.35, y0 + r), (r, y0 + r * 1.1), (r * .86, y1 - r * 1.6), (r * 1.4, y1 - r * .5), (r * 1.4, y1)], PIERRE, n)
    def solid(m, *p):
        for a, b in zip(p, p[1:] + p[:1]): m.W.append((*m.xz(*a), *m.xz(*b)))

def remi(m):
    """Basilique Saint-Remi : nef romane du XIe siècle, chœur gothique primitif, deux tours grêles à l'ouest."""
    n0, n1 = -9.6, 7.6; c = (n0 + n1) / 2
    for b, s in ((n0, -1), (n1, 1)):
        m.wall(-60, b, 39, b, 12, 25, 5, 7, 4.9); w = 12.4 if s < 0 else 7.2; o = b + s * w; h0, h1 = 12.6, 18.6 if s < 0 else 17.2
        for a0, a1 in ((-57, 5), (20, 39)):
            m.wall(a0, o, a1, o, -2, h0, 5, 7, 4.9); m.pent(a0, o + s * .4, a1, o + s * .4, a1, b, a0, b, h0, h1); m.wall(a0, o, a0, b, -2, h0, PIERRE); m.fan([(a0, o, h0), (a0, b, h0), (a0, b, h1)], [(0, h0), (w, h0), (w, h1)], m.k(PIERRE))
            for i in range(int((a1 - a0) / 4.9) + 1):
                a = a0 + min(i * 4.9 + .4, a1 - a0 - .4); big = i % 2 == 0; m.box(a - .55, a + .55, min(o, o + s * 1.5), max(o, o + s * 1.5), -2, 14.5 if big else 11.5)
                if big:      # arc-boutant
                    m.box(a - .45, a + .45, min(o, o + s * 1.3), max(o, o + s * 1.3), 14, 19.5); q = [(o + (b - o) * t, 18.2 + 4.8 * t - 1.6 * math.sin(PI * t) * .5) for t in (0, .25, .5, .75, 1)]
                    for (b0, y0), (b1, y1) in zip(q[:-1], q[1:]):
                        for e in (-.35, .35): m.fan([(a + e, b0, y0 - .9), (a + e, b1, y1 - .9), (a + e, b1, y1), (a + e, b0, y0)], [(b0, y0), (b1, y1), (b1, y1 + 1), (b0, y0 + 1)], m.k(PIERRE))
                        for d in (-.9, 0): m.fan([(a - .35, b0, y0 + d), (a + .35, b0, y0 + d), (a + .35, b1, y1 + d), (a - .35, b1, y1 + d)], [(0, b0), (.7, b0), (.7, b1), (0, b1)], m.k(PIERRE))
    m.roof(-60, 39, n0, n1, 25, 9.6); m.band(-59, 38, n0, n1, 24.6, .4, .25)
    for b0, b1, e in ((-28, n0, -28), (n1, 29, 29)):      # transept
        m.wall(5, b0, 5, b1, -2, 26.5, 5, 9, 4.6); m.wall(20, b0, 20, b1, -2, 26.5, 5, 9, 4.6); m.wall(5, e, 20, e, -2, 26.5, 5, 9, 5); g = 1 if e > 0 else -1
        m.fan([(8.5, e + g * .06, 15.2), (16.5, e + g * .06, 15.2), (16.5, e + g * .06, 23.2), (8.5, e + g * .06, 23.2)], [(-1, -1), (1, -1), (1, 1), (-1, 1)], m.k(ROSE))
        for a in (5, 20): m.box(a - 1.1, a + 1.1, e - 1.3, e + 1.3, -2, 28); m.rev(a, e, [(1.5, 28), (.01, 33)], PIERRE, 8)
    m.roof(5, 20, -28, 29, 26.5, 7.8, ax=1)
    t = (-PI / 2, PI / 2)      # chevet : abside, déambulatoire, cinq chapelles
    m.rev(39, c, [(8.6, 12), (8.6, 25)], 5, 10, *t, um=8.6 / 4.6, vm=1 / 7, fl=3); m.rev(39, c, [(9.0, 24.8), (.01, 34.6)], 11, 14, *t); m.rev(39, c, [(15.4, -2), (15.4, 12.5)], 5, 12, *t, um=15.4 / 4.6, vm=1 / 6.5, fl=2); m.rev(39, c, [(15.8, 12.3), (8.6, 18)], 11, 14, *t)
    for i in range(5):
        x = (i - 2) * .62; a, b = 39 + 16.5 * math.cos(x), c + 16.5 * math.sin(x); m.rev(a, b, [(4.6, -2), (4.6, 9.5)], 5, 12, x - 2, x + 2, um=4.6 / 2.4, vm=1 / 9.5); m.rev(a, b, [(5.0, 9.3), (.01, 14)], 11, 12, x - 2, x + 2)
        for z in (x - .31,): d = (math.cos(z), math.sin(z)); m.box(39 + 20 * d[0] - .6, 39 + 20 * d[0] + .6, c + 20 * d[1] - .6, c + 20 * d[1] + .6, -2, 17); m.rev(39 + 20 * d[0], c + 20 * d[1], [(.8, 17), (.01, 20)], PIERRE, 6)
    # façade occidentale
    m.wall(-60, n0, -60, n1, -2, 25, 5, 9, 4.3); m.wall(-57, -22, -57, 14.8, -2, 12.6, 5, 7, 5)
    m.fan([(-60.1, c - 4, 16), (-60.1, c + 4, 16), (-60.1, c + 4, 24), (-60.1, c - 4, 24)], [(-1, -1), (1, -1), (1, 1), (-1, 1)], m.k(ROSE))
    for b, w, h in ((c, 4.6, 7.4), (c - 7.4, 2.6, 5), (c + 7.4, 2.6, 5)): m.arch(b, -60.1, w, -.4, h, -1, PORTE if 0 else 27, 'a', .5, .8)
    for b in (n0 - 2.6, n1 + 2.6):
        m.box(-62, -57, b - 2.5, b + 2.5, -2, 31, 5, 7.8, 2.5); m.band(-62, -57, b - 2.5, b + 2.5, 22.6, .5, .3); m.band(-62, -57, b - 2.5, b + 2.5, 30.8, .6, .4)
        m.rev(-59.5, b, [(3.5, 31.3), (.01, 40.5)], 11, 4, PI / 4, PI / 4 + 2 * PI)
    m.solid((-62, -22), (39, -22), (55, -14), (55, 12), (39, 15), (20, 15), (20, 29), (5, 29), (5, 15), (-62, 15))

def hdv(m):
    """Hôtel de ville : quatre ailes autour d'une cour, pavillons d'angle, campanile, colonnes sur deux niveaux."""
    def wing(a0, a1, b0, b1, ax, hh=12.6, r=5.4):
        m.box(a0, a1, b0, b1, -2, hh, 1, 6.3, 3.3, .2); m.band(a0, a1, b0, b1, hh, .55, .5); m.band(a0, a1, b0, b1, 6.1, .35, .25); m.roof(a0, a1, b0, b1, hh + .5, r, 11, ax=ax)
    wing(-30, 30, 24.5, 36.5, 0); wing(-30, 30, -36.5, -25, 0, 12.2, 5); wing(-31, -19, -30, 30, 1); wing(19.5, 31, -30, 30, 1); wing(-9, 9, 12, 26, 1, 12, 5)
    for a, b in ((-28, 31), (28, 31), (-28, -31), (28, -31)):      # pavillons : combles hauts à la française
        m.box(a - 6.2, a + 6.2, b - 6.4, b + 6.4, -2, 14.2, 1, 7, 3.1, .2); m.band(a - 6.2, a + 6.2, b - 6.4, b + 6.4, 14.2, .7, .6); m.rev(a, b, [(9.0, 14.9), (3.0, 23.2)], 11, 4, PI / 4, PI / 4 + 2 * PI); m.box(a - 2.1, a + 2.1, b - 2.1, b + 2.1, 23.1, 23.6)
        for e in (-4.6, 4.6): m.box(a + e - .8, a + e + .8, b - .5, b + .5, 15, 24.4, 26)
    F = 36.5
    for i in range(19):      # colonnade de la place
        a = -20.7 + i * 2.3
        if abs(a) > 5.2: m.col(a, F + .55, .34, 0, 6.1); m.col(a, F + .55, .30, 6.5, 12.5)
    for a0, a1 in ((-22, -5), (5, 22)):
        for y, h in ((6.0, .6), (12.4, .8)): m.box(a0, a1, F - .2, F + 1.05, y, y + h)
        for i in range(3): x = (a0 + a1) / 2 + (i - 1) * 5.4; m.box(x - 1.1, x + 1.1, F - .6, F + .3, 13.2, 16.2, 24); m.fan([(x - 1.4, F + .45, 16.2), (x + 1.4, F + .45, 16.2), (x, F + .45, 17.5)], [(0, 0), (1, 0), (.5, .4)], m.k(PIERRE))
    m.box(-5.2, 5.2, F - 3, F + 1.2, -2, 15.4, 1, 7.7, 3.4, .2); m.band(-5.2, 5.2, F - 3, F + 1.2, 15.2, .6, .5); m.arch(0, F + 1.2, 3.4, 0, 5.4)
    for a in (-4.7, -2.6, 2.6, 4.7): m.col(a, F + 1.7, .38, 0, 6.8); m.col(a, F + 1.7, .34, 7.4, 15)
    m.box(-5.5, 5.5, F + 1.1, F + 2.2, 6.8, 7.5); m.fan([(-5.8, F + 1.9, 15.8), (5.8, F + 1.9, 15.8), (0, F + 1.9, 18.8)], [(0, 0), (11, 0), (5, 3)], m.k(16)); m.roof(-5.8, 5.8, F - 3, F + 1.9, 15.8, 3, ax=1)
    m.box(-3.2, 3.2, F - 9, F - 2.6, 16, 24.2, 1, 8, 3.2, .2); m.band(-3.2, 3.2, F - 9, F - 2.6, 24, .7, .5)      # campanile
    b = F - 5.8
    m.dome(0, b, 3.4, 24.7, 3.4, 11, 8, PI / 8, PI / 8 + 2 * PI)
    for i in range(8): m.col(1.5 * math.cos(i * PI / 4), b + 1.5 * math.sin(i * PI / 4), .2, 27.6, 31, 6)
    m.rev(0, b, [(2.0, 31), (2.0, 31.4), (1.7, 31.5), (.9, 33.2), (.25, 33.6), (.12, 36.5), (.01, 36.6)], 11, 10)
    m.solid((-34, -37), (34, -37), (34, 37), (-34, 37))

def gare(m):
    """Gare Centre : deux halles métalliques en berceau, façade de 1860 à trois pavillons sur le square."""
    for b0, b1 in ((-67, -34.5), (-34.5, -2)):
        m.vault(-48, 59, b0, b1, 9, 6.4, 13, 14, ends=27, q=.5); m.vault(-44, 55, (b0 + b1) / 2 - 4.5, (b0 + b1) / 2 + 4.5, 15.1, .9, 27, 6)
    for b in (-67, -2): m.wall(-48, b, 59, b, -2, 9, 1, 9, 5.9, .2)
    for a in (-48, 59):
        for b in (-67, -56, -45.5, -34.5, -24, -13, -2): m.box(a - .4, a + .4, b - .4, b + .4, -2, 9)
        m.box(a - .5, a + .5, -67, -2, 8.3, 9.2)
    F = 14
    for a0, a1 in ((-34, -4), (16, 46)):
        m.box(a0, a1, -2, F - 1, -2, 7.6, PIERRE); m.band(a0, a1, -2, F - 1, 7.4, .6, .35); m.roof(a0, a1, -2, F - 1, 8, 1.6, 13)
        for i in range(7): m.arch(a0 + 2.15 + i * 4.28, F - 1, 2.9, 0, 5.8)
    for a0, a1 in ((-46, -33), (-4.5, 16.5), (45, 59)):
        mid = a1 - a0 > 20; h = 12.6; m.box(a0, a1, -2, F, -2, h, PIERRE); m.band(a0, a1, -2, F, h - .2, .8, .6); m.band(a0, a1, -2, F, 6.8 if not mid else 10.9, .35, .25); m.roof(a0, a1, -2, F, h + .6, 3.6, 11, 5, 5)
        if mid:
            for i in (-1, 0, 1): m.arch(6 + i * 6.4, F, 4.9 if i == 0 else 4.3, 0, 10.2 if i == 0 else 9.4, e=.45, t=.6)
            m.box(3.4, 8.6, F - .6, F + .5, 13.2, 16.2); m.fan([(2.9, F + .6, 16.2), (9.1, F + .6, 16.2), (6, F + .6, 18.2)], [(0, 0), (6, 0), (3, 2)], m.k(PIERRE))
            m.fan([(6 + 1.15 * math.cos(t), F + .56, 14.8 + 1.15 * math.sin(t)) for t in np.linspace(0, 2 * PI, 17)[:-1]], [(0, 0)] * 16, m.k(28, 1, 1.)); m.fan([(6 + .98 * math.cos(t), F + .6, 14.8 + .98 * math.sin(t)) for t in np.linspace(0, 2 * PI, 17)[:-1]], [(.5, .5)] * 16, m.k(29))
            for x, y, r in ((.05, .8, 0), (.05, .55, 2.1)): m.fan([(6 + s * x * math.cos(r) + t * y * math.sin(r), F + .63, 14.8 - s * x * math.sin(r) + t * y * math.cos(r)) for s, t in ((-1, 0), (1, 0), (1, 1), (-1, 1))], [(0, 0)] * 4, m.k(30))
        else:
            for i in (-1, 0, 1): m.arch((a0 + a1) / 2 + i * 3.9, F, 2.7, 0, 5.8); m.arch((a0 + a1) / 2 + i * 3.9, F, 2.3, 7.5, 4.2)
    m.solid((-48, -67), (59, -67), (59, 14), (-46, 14))

def opera(m):
    """Opéra : façade de 1873 reprise en 1931 (ferronneries Art déco), coupole de la salle, cage de scène."""
    m.box(-26.5, 26.5, -22.3, 22.3, -2, 13.4, 1, 6.7, 3.2, .2); m.band(-26.5, 26.5, -22.3, 22.3, 13.2, .7, .5); m.box(-26.5, 27.2, -13.5, 13.5, -2, 16, PIERRE); m.band(-26.5, 27.2, -13.5, 13.5, 15.8, .8, .6)
    for i in range(7): b = (i - 3) * 3.7; m.arch(b, 27.2, 2.5, 7.1, 6.6, 1, 27, 'a', .3, .35); m.arch(b, 27.2, 2.5, 0, 5.2, 1, 27, 'a', .3, .35)
    for i in range(8): m.col(27.9, (i - 3.5) * 3.7, .36, 6.8, 14.9)
    m.box(27, 28.5, -14, 14, 6.1, 6.9); m.box(27, 28.5, -14, 14, 14.9, 15.8); m.box(27, 30, -12, 12, 4.9, 5.2, 28)      # marquise
    for b in (-14, 14): m.box(24.5, 27.4, b - 1.6, b + 1.6, 16.6, 19.5); m.rev(26, b, [(1.9, 19.5), (.01, 22)], PIERRE, 6)
    m.box(-24, -5.5, -14, 14, 13.5, 23.4, PIERRE); m.band(-24, -5.5, -14, 14, 23.2, .5, .4); m.roof(-24, -5.5, -14, 14, 23.6, 5.4, 11, ax=1, hip0=6, hip1=6)
    m.rev(1, 0, [(13, 15.5), (13, 22)], PIERRE, 24, -PI / 2, PI / 2); m.rev(1, 0, [(13.4, 21.8), (13.4, 22.4)], PIERRE, 24, -PI / 2, PI / 2); m.dome(1, 0, 13.2, 22.3, 4.4, 11, 24, -PI / 2, PI / 2)
    for b in (-13, 13): m.wall(-6, b, 1, b, 15.5, 22.3, PIERRE)
    m.roof(-6, 1, -13.2, 13.2, 22.3, 4.4, 11); m.rev(1, 0, [(1.7, 26.2), (1.7, 28), (2, 28.1), (.01, 29.6)], 11, 10); m.solid((-26.5, -22.3), (26.5, -22.3), (28.5, -14), (28.5, 14), (26.5, 22.3), (-26.5, 22.3))

def halles(m):
    """Halles du Boulingrin (1929) : voûte mince en béton de Freyssinet et Maigrot, arcs extérieurs, pignons vitrés."""
    m.vault(-42, 42, -18, 17, 7.6, 12.2, PIERRE, 22, ends=27, p=.9, q=.7)
    for i in range(9): a = -42 + i * 10.5; m.vault(a - .35, a + .35, -18.5, 17.5, 7.6, 12.9, PIERRE, 22, ends=PIERRE, p=.9, q=.7)
    for i in range(8):      # jours zénithaux
        a = -36.7 + i * 10.5
        for s in (-1, 1): m.pent(a - 3.4, -.5 + s * 9.9, a + 3.4, -.5 + s * 9.9, a + 3.4, -.5 + s * 5.6, a - 3.4, -.5 + s * 5.6, 17.55, 19.45, 27)
    for b0, b1 in ((-24, -18), (17, 23)):
        m.box(-44.5, 44.5, b0, b1, -2, 8.4, PIERRE, q=.7); m.band(-44.5, 44.5, b0, b1, 8.2, .4, .5); f = b0 if b0 < 0 else b1; g = -1 if f < 0 else 1
        for i in range(16): a = -41.5 + i * 5.53; m.fan([(a - 2.1, f + g * .06, .5), (a + 2.1, f + g * .06, .5), (a + 2.1, f + g * .06, 7), (a - 2.1, f + g * .06, 7)], [(0, 0), (4.2, 0), (4.2, 6.5), (0, 6.5)], m.k(27))
    for a in (-44.5, 44.5):
        g = 1 if a > 0 else -1; m.box(min(a, a - g * 2.5), max(a, a - g * 2.5), -18, 17, -2, 8, PIERRE, q=.7)
        for i in range(5): b = -14 + i * 6.75; m.fan([(a + g * .06, b - 2.3, 0), (a + g * .06, b + 2.3, 0), (a + g * .06, b + 2.3, 6), (a + g * .06, b - 2.3, 6)], [(0, 0), (4.6, 0), (4.6, 6), (0, 6)], m.k(27))
        for i in range(6): b = -14.6 + i * 5.64; m.box(a - g * 2.5 - .3, a - g * 2.5 + .3, b - .3, b + .3, 7.6, 7.6 + 12 * math.sqrt(max(1 - ((b + .5) / 17.5) ** 2, .05)) ** .9)
    m.solid((-44.5, -24), (44.5, -24), (44.5, 23), (-44.5, 23))

def clotilde(m):
    """Basilique Sainte-Clotilde (1898) : plan néo-byzantin, coupole blanche, absides, deux clochers à l'entrée."""
    q = .8
    m.box(-9.5, 9.5, -9.5, 9.5, -2, 27, 5, 9.5, 4.7, q); m.band(-9.5, 9.5, -9.5, 9.5, 26.6, .7, .6); m.rev(0, 0, [(9.6, 27), (9.6, 34)], 5, 24, um=9.6 / 2.5, vm=1 / 7, q=q); m.rev(0, 0, [(10.1, 33.8), (10.1, 34.6), (9.7, 34.7)], PIERRE, 24, q=q)
    m.dome(0, 0, 9.7, 34.6, 8.2, PIERRE, 24, q=q)
    for i in range(12):
        t = i * PI / 6; d = (math.cos(t), math.sin(t)); z = [(9.85 * math.cos(PI / 2 * j / 6), 34.7 + 8.3 * math.sin(PI / 2 * j / 6)) for j in range(6)]
        for (r0, y0), (r1, y1) in zip(z[:-1], z[1:]): m.fan([(r0 * d[0] - .2 * d[1], r0 * d[1] + .2 * d[0], y0 + .12), (r0 * d[0] + .2 * d[1], r0 * d[1] - .2 * d[0], y0 + .12), (r1 * d[0] + .2 * d[1], r1 * d[1] - .2 * d[0], y1 + .12), (r1 * d[0] - .2 * d[1], r1 * d[1] + .2 * d[0], y1 + .12)], [(0, y0), (.4, y0), (.4, y1), (0, y1)], m.k(13, 1, .2))
        m.rev(10 * d[0], 10 * d[1], [(.5, 34.5), (.5, 36.2), (.01, 37.8)], PIERRE, 6)
    for i in range(8): m.col(1.4 * math.cos(i * PI / 4), 1.4 * math.sin(i * PI / 4), .18, 42.4, 45.6, 6)
    m.dome(0, 0, 1.9, 45.6, 2, PIERRE, 10, q=q); m.box(-.09, .09, -.09, .09, 47.5, 50.5, 28); m.box(-.09, .09, -.75, .75, 49.2, 49.4, 28)
    for t in (PI, PI / 2, -PI / 2):
        a, b = 10 * math.cos(t), 10 * math.sin(t); m.rev(a, b, [(7.2, -2), (7.2, 18.4)], 5, 14, t - PI / 2, t + PI / 2, um=7.2 / 2.5, vm=1 / 9.2, fl=2, q=q); m.rev(a, b, [(7.6, 18.2), (7.6, 18.9)], PIERRE, 14, t - PI / 2, t + PI / 2); m.dome(a, b, 7.3, 18.8, 5.6, 13, 14, t - PI / 2, t + PI / 2)
    for t in (PI * .75, -PI * .75, PI / 4, -PI / 4): a, b = 11.5 * math.cos(t), 11.5 * math.sin(t); m.rev(a, b, [(3.6, -2), (3.6, 20)], 5, 10, um=1.5, vm=1 / 10, fl=2, q=q); m.dome(a, b, 3.9, 20, 3.4, 13, 10)
    m.box(9, 24, -7, 7, -2, 18, 5, 9, 4.7, q); m.roof(9, 24.5, -7.3, 7.3, 18, 4.6, 13)
    m.fan([(24.56, -3, 10), (24.56, 3, 10), (24.56, 3, 16), (24.56, -3, 16)], [(-1, -1), (1, -1), (1, 1), (-1, 1)], m.k(ROSE)); m.arch(0, 24.1, 4.4, 0, 7, 1, 27, 'a', .6, .9)
    for b in (-8.3, 8.3):
        m.box(20, 24.8, b - 2.4, b + 2.4, -2, 22, 5, 7.3, 2.4, q); m.band(20, 24.8, b - 2.4, b + 2.4, 21.8, .6, .4); m.rev(22.4, b, [(2.2, 22.4), (2.2, 26)], 5, 12, um=1.3, vm=1 / 3.6, q=q); m.dome(22.4, b, 2.5, 26, 2.8, 13, 12); m.rev(22.4, b, [(.1, 28.7), (.05, 30.6)], 28, 5)
    m.solid((-17, -7), (-7, -17), (7, -17), (12, -12), (25, -11), (25, 11), (12, 12), (7, 17), (-7, 17), (-17, 7))

def figure(m, a, b, y, h, q=1., wings=False):
    """Silhouette drapée, en bronze (q = 0) ou dorée (q = 1)."""
    s = h / 2.2; m.rev(a, b, [(.42 * s, y), (.34 * s, y + .9 * s), (.24 * s, y + 1.2 * s), (.33 * s, y + 1.65 * s), (.12 * s, y + 1.8 * s), (.16 * s, y + 2.0 * s), (.01, y + 2.2 * s)], 28, 8, q=q)
    if wings:
        for g in (-1, 1): m.fan([(a, b, y + 1.1 * s), (a + g * .5 * s, b - .35 * s, y + 1.0 * s), (a + g * 1.15 * s, b - .5 * s, y + 2.3 * s), (a + g * .5 * s, b - .3 * s, y + 1.9 * s)], [(0, 0), (1, 0), (1, 1), (0, 1)], m.k(28, 1, q))
        m.fan([(a + .1 * s, b, y + 1.6 * s), (a + .25 * s, b, y + 1.6 * s), (a + .5 * s, b + .2 * s, y + 2.7 * s), (a + .4 * s, b + .2 * s, y + 2.7 * s)], [(0, 0)] * 4, m.k(28, 1, q))
def sube(m):
    """Fontaine Subé (1906) : vasques, groupes de bronze, colonne et Victoire ailée dorée."""
    m.rev(0, 0, [(5.6, -.5), (5.6, .7), (5.2, .7), (5.2, .35)], PIERRE, 24); m.rev(0, 0, [(5.2, .5), (.1, .5)], 29, 24, q=.1); m.rev(0, 0, [(3.0, .3), (3.0, 1.5), (2.5, 1.7), (2.1, 3.3), (2.5, 3.6), (2.5, 3.9), (1.5, 4.2), (1.2, 6.3), (1.7, 6.6), (1.7, 7.0), (.95, 7.3), (.78, 13.2), (1.2, 13.8), (1.2, 14.1), (.7, 14.3), (.55, 15.2), (.01, 15.3)], PIERRE, 16)
    for i in range(4): t = PI / 4 + i * PI / 2; figure(m, 2.5 * math.cos(t), 2.5 * math.sin(t), 1.7, 1.9, 0.); figure(m, 1.5 * math.cos(t + .78), 1.5 * math.sin(t + .78), 4.1, 1.6, 0.)
    figure(m, 0, 0, 15.2, 2.9, 1., True); m.solid(*[(5.6 * math.cos(i * PI / 4), 5.6 * math.sin(i * PI / 4)) for i in range(8)])
def royale(m):
    """Statue de Louis XV, place Royale."""
    for r, h in ((3.6, .3), (3.1, .6), (2.6, .9)): m.box(-r, r, -r, r, -.5, h)
    m.box(-1.5, 1.5, -1.5, 1.5, .9, 4.6); m.band(-1.5, 1.5, -1.5, 1.5, 4.5, .4, .3); figure(m, 0, 0, 4.9, 3.6, 0.)
    for a in (-2.2, 2.2): figure(m, a, 0, .9, 2.1, 0.)
    m.solid((-3.6, -3.6), (3.6, -3.6), (3.6, 3.6), (-3.6, 3.6))
def paris(m):
    """Porte de Paris : grille dorée de 1774, posée pour le sacre de Louis XVI."""
    for b in (-10.4, -4.2, 4.2, 10.4): h = 6.4 if abs(b) < 5 else 5; m.box(-.6, .6, b - .6, b + .6, -.5, h); m.band(-.6, .6, b - .6, b + .6, h, .4, .25); m.rev(0, b, [(.5, h + .4), (.62, h + 1.0), (.2, h + 1.6), (.01, h + 2)], 28, 8, q=1.); m.solid((-.6, b - .6), (.6, b - .6), (.6, b + .6), (-.6, b + .6))
    for b0, b1 in ((-9.8, -4.8), (4.8, 9.8)):
        for i in range(21): b = b0 + (b1 - b0) * i / 20; m.box(-.025, .025, b - .025, b + .025, .1, 4.1, 30); m.rev(0, b, [(.06, 4.1), (.01, 4.45)], 28, 4, q=1.)
        for y in (.3, 2.1, 3.9): m.box(-.04, .04, b0, b1, y, y + .09, 30)
        m.solid((-.1, b0), (-.1, b1))
    for i in range(25):
        t = PI * i / 24; b, h = -3.6 * math.cos(t), 5.6 + 2.2 * math.sin(t); m.box(-.03, .03, b - .03, b + .03, 5.5, h, 28)
        if i < 24: b2, h2 = -3.6 * math.cos(t + PI / 24), 5.6 + 2.2 * math.sin(t + PI / 24); m.fan([(0, b, h), (0, b2, h2), (0, b2, h2 + .16), (0, b, h + .16)], [(0, 0)] * 4, m.k(28, 1, 1.))
    m.box(-.05, .05, -3.6, 3.6, 5.4, 5.6, 28); m.dome(0, 0, .55, 7.9, .9, 28, 8, q=1.)

# nom -> (centre, axe u, emprise des bâtiments remplacés (a0, a1, b0, b1))
ALL = dict(remi=((565.9, 1204.9), (.945, -.326), (-60, 56, -23, 24)), hdv=((-184, -482.6), (.885, -.466), (-20, 20, -20, 20)), gare=((-715, -565), (.65, -.76), (-49, 60, -66, 14)),
           opera=((-224.3, -2.9), (-.538, -.843), (-10, 10, -10, 10)), halles=((-152.6, -717.9), (.997, -.076), (-46, 46, -24, 24)), clotilde=((-110.9 + 1.0, 1796.6 + .5), (.637, -.771), (-15, 15, -15, 15)),
           sube=((-500, -136), (.89, .45), None), royale=((1, -180), (.9, -.44), None), paris=((-1340, 538), (.958, -.287), None))
def replaced(x, z):
    for c, u, r in ALL.values():
        if r:
            u = np.array(u) / np.hypot(*u); d = np.array([x, z]) - c; a, b = d @ u, d @ np.array([-u[1], u[0]])
            if r[0] < a < r[1] and r[2] < b < r[3]: return True
    return False
def build(hgt, W):
    """Chaque monument : (centre, sommets, indices)."""
    for n, (c, u, _) in ALL.items():
        V, I = ([], [], []), []; globals()[n](Mon(V, I, W, hgt, c, u)); yield n, c, V, I
