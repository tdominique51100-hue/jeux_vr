"""Réseau des piétons de Reims, pour tools/reims.py : trottoirs, angles de rue, traversées, rues piétonnes et allées.
Chaque lien est vérifié tous les 25 cm : jamais dans un bâtiment ni contre un mur, et hors des traversées jamais sur la chaussée."""
import math, heapq
import numpy as np, shapely, shapely.ops
from multiprocessing import Pool
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt
from scipy.spatial import cKDTree
from shapely import LineString, Point, STRtree
S = {}; M = 14.0; Q = 4                      # marge autour d'une tuile, points par mètre
RAYON = {0: .10, 1: .09, 2: .07, 3: .07, 5: .22, 7: .07, 8: .55, 9: 1.9, 10: .16, 11: .24, 12: .12, 13: .9, 14: .3, 15: 1.9, 16: .25, 18: .55, 19: .9, 4: 2.3}
def carte(k):
    """Distances aux obstacles et à la chaussée, à 25 cm près."""
    x0, z0 = S['x0'] + k[0] * 200. - M, S['z0'] + k[1] * 200. - M; n = int((200 + 2 * M) * Q); b = shapely.box(x0, z0, x0 + n / Q, z0 + n / Q)
    a, c = Image.new('L', (n, n), 0), Image.new('L', (n, n), 0); da, dc = ImageDraw.Draw(a), ImageDraw.Draw(c)
    px = lambda q: [(float((u - x0) * Q - .5), float((v - z0) * Q - .5)) for u, v in q]
    def plein(d, T, L):
        # du plus grand au plus petit : la cour d'un îlot n'efface pas ce qui s'y trouve
        for p in sorted((p for i in T.query(b, 'intersects') for p in shapely.get_parts(L[i]) if p.geom_type == 'Polygon'), key=lambda p: -(p.bounds[2] - p.bounds[0]) * (p.bounds[3] - p.bounds[1])):
            d.polygon(px(p.exterior.coords), fill=1)
            for r in p.interiors: d.polygon(px(r.coords), fill=0)
    plein(da, *S['bat']); plein(da, *S['eau']); plein(dc, *S['car'])
    for i in S['clo'][0].query(b, 'intersects'): da.line(px(S['clo'][1][i].coords), fill=1, width=2)
    for i in S['obj'][0].query(b, 'intersects'): (t, x, z), r = S['obj'][1][i], RAYON.get(S['obj'][1][i][0], .07); da.ellipse([*px([(x - r, z - r)])[0], *px([(x + r, z + r)])[0]], fill=1)
    A, C = np.asarray(a) > 0, np.asarray(c) > 0
    return x0, z0, distance_transform_edt(~A) / Q if A.any() else np.full(A.shape, 99.), distance_transform_edt(~C) / Q if C.any() else np.full(A.shape, 99.)
def lit(k):
    x0, z0, A, C = carte(k); P = S['P'][S['g'][k]]; i = np.clip(((P - [x0, z0]) * Q).astype(int), 0, A.shape[0] - 1); return k, A[i[:, 1], i[:, 0]].astype(np.float32), C[i[:, 1], i[:, 0]].astype(np.float32)
def mesure(P):
    """Pour chaque point : distance au plus proche obstacle, distance à la chaussée (0 dessus)."""
    P = np.asarray(P, float).reshape(-1, 2); K = np.floor((P - [S['x0'], S['z0']]) / 200).astype(int); o = np.lexsort((K[:, 1], K[:, 0])); g = {}
    if len(P):
        e = np.r_[0, np.flatnonzero(np.any(np.diff(K[o], axis=0), axis=1)) + 1, len(o)]
        for a, b in zip(e[:-1], e[1:]):
            k = tuple(int(v) for v in K[o[a]])
            if 0 <= k[0] < S['nx'] and 0 <= k[1] < S['nz']: g[k] = o[a:b]
    S['P'], S['g'] = P, g; A, C = np.zeros(len(P), np.float32), np.zeros(len(P), np.float32)
    with Pool(4) as p:
        for k, a, c in p.imap_unordered(lit, list(g), 8): A[g[k]] = a; C[g[k]] = c
    return A, C

def reseau(edges, lines, WALK, marks, jn, nodes, up, pont, paths, tram, x0, z0, nx, nz, bat, eau, car, clo, obj, ways=()):
    S.update(x0=x0, z0=z0, nx=nx, nz=nz, bat=(STRtree(bat), bat), eau=(STRtree(eau), eau), car=(STRtree(car), car), clo=(STRtree(clo), clo), obj=(STRtree([Point(q[1], q[2]) for q in obj]), obj))
    tv = shapely.union_all([t.buffer(1.75) for t in tram]); shapely.prepare(tv)
    lim = -x0 - 40
    # --- places possibles sur chaque trottoir : six écarts au bord de la chaussée, tous les 2,5 m
    rows, cand = [], []
    for i, e in enumerate(edges):
        ped = e[8] == 'pedestrian'
        if not ped and not WALK[e[8]] or lines[i].length < 3: continue
        L = lines[i].length; n = max(2, int(L / 2.5) + 1); d = np.linspace(0, L, n); c = shapely.get_coordinates(shapely.line_interpolate_point(lines[i], d)); a, b = (shapely.get_coordinates(shapely.line_interpolate_point(lines[i], np.clip(d + v, 0, L))) for v in (-.6, .6)); t = b - a; t /= np.maximum(np.hypot(*t.T), 1e-6)[:, None]; nn = np.c_[-t[:, 1], t[:, 0]]
        of = np.array([1.2, 2., 3., 4., 5., 6.]) if ped else e[5] / 2 + np.array([.5, .8, 1.15, 1.6, 2.1, 2.8])
        for sd in (1, -1): rows.append((i, sd, d, c, nn * sd, of)); cand.append((c[:, None] + nn[:, None] * sd * of[None, :, None]).reshape(-1, 2))
    A, C = mesure(np.vstack(cand)); N, Y, L, info = [], [], [], {}; at = 0; bouts = {}; cote = {}
    def noeud(p, y=-999.): N.append((float(p[0]), float(p[1]))); Y.append(float(y)); return len(N) - 1
    for (i, sd, d, c, nn, of), q in zip(rows, cand):
        n, m = len(d), len(of); a, r = A[at:at + n * m].reshape(n, m), C[at:at + n * m].reshape(n, m); at += n * m; e = edges[i]; ped = e[8] == 'pedestrian'; q = q.reshape(n, m, 2)
        v = np.minimum(np.minimum(a, r + .1), 1.1)
        if ped: v = np.where(shapely.contains_xy(tv, q[..., 0], q[..., 1]), 0, np.minimum(a, 1.6))
        bon = np.minimum(a, r if not ped else 9) >= .34; g = [up(i, s) for s in d]; co = np.where(bon, -v, 3.) + .05 * np.abs(of - of[1 if not ped else 3]); D = .45 * np.abs(of[:, None] - of[None])
        T = co[0]; bk = []
        for k in range(1, n): z = T[None] + D; j = z.argmin(1); bk.append(j); T = z[np.arange(m), j] + co[k]
        j = int(T.argmin()); ch = [j]
        for w in reversed(bk): j = int(w[j]); ch.append(j)
        ch = ch[::-1]; prev = None; ids = []
        for k in range(n):
            if g[k]:       # sur un pont, le trottoir est libre par construction
                o = e[5] / 2 + (WALK[e[8]] * .5 if not ped else 0) if not ped else e[5] * .28; p = c[k] + nn[k] * o; w = noeud(p, pont.y(p[0], p[1], g[k] - 1)[0])
            elif bon[k, ch[k]] and max(abs(q[k, ch[k]])) < lim: w = noeud(q[k, ch[k]])
            else: w = None
            ids.append(w)
            if w is None: continue
            if prev is not None:
                if k - prev[1] == 1: L.append((prev[0], w, 2 if ped else 0))
                elif (k - prev[1]) * 2.5 < 13: L.append((prev[0], w, 1))      # entrée de cour ou ruelle : on traverse
            prev = (w, k)
        cote[i, sd] = (d, ids); z = [(k, w) for k, w in enumerate(ids) if w is not None]
        if z: bouts.setdefault(e[0], []).append(z[0][1]); bouts.setdefault(e[1], []).append(z[-1][1])
    ns = len(N); print('points de trottoir', ns)
    # --- traversées : passages relevés, sinon au débouché des petites rues
    def face(i, s):
        o = []
        for sd in (1, -1):
            d, ids = cote.get((i, sd), (None, None))
            if d is None: return None
            k = [(abs(d[j] - s), w) for j, w in enumerate(ids) if w is not None and abs(d[j] - s) < 3.2]
            if not k: return None
            o.append(min(k)[1])
        return o
    for i, v in marks.items():
        for s in v:
            q = face(i, s)
            if q: L.append((*q, 1))
    for i, e in enumerate(edges):
        if (i, 1) not in cote: continue
        if e[8] == 'pedestrian':
            for s in np.arange(6, lines[i].length - 4, 24.):
                q = face(i, s)
                if q: L.append((*q, 2))
            continue
        for n, s0 in ((e[0], 0), (e[1], lines[i].length)):
            if n not in jn or e[5] > 7.2 or e[8] in ('primary', 'secondary') or any(abs(s0 - m) < 16 for m in marks.get(i, [])): continue
            for u in np.arange(3, 12, 1.5):
                q = face(i, abs(s0 - u))
                if q: L.append((*q, 1)); break
    # --- angles de rue : un semis de points, dont on ne garde que les plus courts chemins entre bouts de trottoir
    sem, own = [], []
    hx = np.array([(x + .7 * (y % 2), y * 1.25) for y in range(-11, 12) for x in np.arange(-15, 15.1, 1.4)]); hx = hx[np.hypot(*hx.T) < 15]
    for n, w in bouts.items():
        w = [v for v in dict.fromkeys(w) if Y[v] < -900 and math.dist(N[v], nodes[n]) < 24]
        if len(w) < 2: continue
        r = max(math.dist(N[v], nodes[n]) for v in w) + 1.5; p = hx[np.hypot(*hx.T) < min(r, 15)] + nodes[n]; sem.append(p); own += [n] * len(p)
    sem = np.vstack(sem); own = np.array(own); A, C = mesure(sem); k = (A >= .42) & (C >= .36) & (C < 5.5); sem, own = sem[k], own[k]; par = {}
    for j, n in enumerate(own): par.setdefault(int(n), []).append(j)
    E, grp = [], []
    for n, js in par.items():
        w = [v for v in dict.fromkeys(bouts[n]) if Y[v] < -900 and math.dist(N[v], nodes[n]) < 24]; P = np.vstack([np.array([N[v] for v in w]), sem[js]]); pr = cKDTree(P).query_pairs(2.35, output_type='ndarray')
        if len(w) > 1:       # deux bouts tout proches se rejoignent aussi directement
            pr = np.vstack([pr.reshape(-1, 2)] + [[[a, b]] for a in range(len(w)) for b in range(a) if 2.3 < math.dist(P[a], P[b]) < 9])
        grp.append((w, P, pr.astype(int))); E.append((P[pr[:, 0].astype(int)], P[pr[:, 1].astype(int)]))
    def libre(a, b, pas=.3, cap=12.):
        """Distances minimales le long de segments : obstacle, chaussée."""
        l = np.hypot(*(b - a).T); m = np.maximum(2, np.ceil(np.minimum(l, 60) / pas).astype(int) + 1); idx = np.repeat(np.arange(len(a)), m); st = np.r_[0, np.cumsum(m)[:-1]]; f = (np.arange(m.sum()) - st[idx]) / (m - 1)[idx]
        A, C = mesure(a[idx] + (b - a)[idx] * f[:, None]); return np.minimum.reduceat(A, st), np.minimum.reduceat(C, st)
    a, b = np.vstack([e[0] for e in E]), np.vstack([e[1] for e in E]); A, C = libre(a, b); good = (A >= .33) & (C >= .25); at = 0; nang = 0
    for w, P, pr in grp:
        g = good[at:at + len(pr)]; at += len(pr); adj = {}
        for (u, v), o in zip(pr, g):
            if o: z = math.dist(P[u], P[v]); adj.setdefault(u, []).append((v, z)); adj.setdefault(v, []).append((u, z))
        keep = set()
        for s in range(len(w)):
            D = {s: 0.}; B = {}; h = [(0., s)]; fin = 0
            while h:
                z, u = heapq.heappop(h)
                if z > D[u]: continue
                if u < len(w) and u != s:
                    x = u
                    while x != s: keep.add((min(x, B[x]), max(x, B[x]))); x = B[x]
                    fin += 1
                    if fin >= 2: break
                    continue
                for v, q in adj.get(u, []):
                    if z + q < D.get(v, 26.): D[v] = z + q; B[v] = u; heapq.heappush(h, (z + q, v))
        m = {}
        for u in {x for q in keep for x in q}: m[u] = w[u] if u < len(w) else noeud(P[u])
        L += [(m[u], m[v], 0) for u, v in keep]; nang += len(keep)
    print('angles', nang)
    # --- allées, sentiers et passerelles
    fin = []; deb = len(N)
    for w in paths:
        if w['cls'] in ('cycleway', 'bridleway', 'steps') and not w['br'] or w['l'].length < 4: continue
        n = max(2, int(w['l'].length / 3) + 1); d = np.linspace(0, w['l'].length, n); c = shapely.get_coordinates(shapely.line_interpolate_point(w['l'], d)); ids = []
        for s, p in zip(d, c):
            gi = pont.sur(w, s) if w['br'] else None; ids.append(noeud(p, -999. if gi is None else pont.y(p[0], p[1], gi)[0]) if max(abs(p)) < lim else None)
        L += [(u, v, 3) for u, v in zip(ids[:-1], ids[1:]) if u is not None and v is not None]; fin += [u for u in (ids[0], ids[-1]) if u is not None]
    T = cKDTree(np.array(N))
    for u in fin:
        if Y[u] > -900: continue
        k = [v for v in T.query_ball_point(N[u], 7.) if v != u and Y[v] < -900 and (v < deb or v in fin)]; k.sort(key=lambda v: math.dist(N[u], N[v])); L += [(u, v, 3) for v in k[:3]]
    # --- contrôle de chaque lien
    N_, Y_ = np.array(N), np.array(Y); L = np.array(sorted({(min(a, b), max(a, b), t) for a, b, t in L if a != b}), int); _, k = np.unique(L[:, :2], axis=0, return_index=True); L = L[k]; A, C = libre(N_[L[:, 0]], N_[L[:, 1]], .25); haut = (Y_[L[:, 0]] > -900) | (Y_[L[:, 1]] > -900); t = L[:, 2].copy()
    t[(t == 3) & (C < .05)] = 1; t[t == 3] = 0; rue = t == 1; lg = np.hypot(*(N_[L[:, 0]] - N_[L[:, 1]]).T)
    # voies ferrées et voies rapides : personne, ni le long ni en travers ; on ne les passe que sur un pont ou dessous
    def sol(w):
        o, q = [], 0.
        for a, b in sorted(w['br']) + [(w['l'].length, w['l'].length)]:
            if a - q > .5: o.append(shapely.ops.substring(w['l'], q, a))
            q = max(q, b)
        return o
    lim_ = shapely.box(x0, z0, x0 + 200 * nx, z0 + 200 * nz); inter = [l.intersection(lim_).buffer(w['hw'] + (1.2 if w['kind'] == 2 else 2.)) for w in ways if w['kind'] == 2 or w['cls'] in ('motorway', 'trunk') for l in sol(w)]; rails_ = [l.buffer(1.3) for w in ways if w['kind'] == 3 for l in sol(w)]
    seg = shapely.linestrings(np.stack([N_[L[:, 0]], N_[L[:, 1]]], 1)); mal, tr = np.zeros(len(L), bool), np.zeros(len(L), bool); mal[STRtree(inter).query(seg, 'intersects')[0]] = True; tr[STRtree(rails_).query(seg, 'intersects')[0]] = True
    sur_ = (Y_[L[:, 0]] > -900) & (Y_[L[:, 1]] > -900); mal &= ~sur_; t[tr & ~haut & (t == 0)] = 1; rue = t == 1; print('liens retirés des voies ferrées et rapides', int(mal.sum()))
    ok = ~mal & (haut | (A >= .30) & np.where(rue, lg < 24, np.where(t == 2, True, C >= .2))); print('liens', len(L), 'refusés', int((~ok).sum()))
    marge = np.where(haut, .35, np.clip(np.minimum(A, np.where(rue | (t == 2), 9, C + .1)) - .3, 0, 1.3)); L, t, marge, lg = L[ok], t[ok], marge[ok], lg[ok]
    # composantes trop petites : on y tournerait en rond
    pa = np.arange(len(N_))
    def rac(i):
        while pa[i] != i: pa[i] = pa[pa[i]]; i = pa[i]
        return i
    for a, b, _ in L: pa[rac(a)] = rac(b)
    r = np.array([rac(i) for i in range(len(N_))]); tot = np.bincount(r[L[:, 0]], lg, len(N_)); k = tot[r[L[:, 0]]] > 90; L, t, marge, lg = L[k], t[k], marge[k], lg[k]; u = np.unique(L[:, :2]); m = np.full(len(N_), -1); m[u] = np.arange(len(u)); L = m[L[:, :2]]; N_, Y_ = N_[u], Y_[u]
    print('réseau piéton', len(N_), 'points', len(L), 'liens', round(lg.sum() / 1000), 'km', int((t == 1).sum()), 'traversées')
    ad = [[] for _ in N_]
    for j, (a, b) in enumerate(L): ad[a].append(j); ad[b].append(j)
    cs = 40.; n = int(200 * nx / cs); cell = [[] for _ in range(n * n)]; mid = (N_[L[:, 0]] + N_[L[:, 1]]) / 2; ij = np.clip(((mid - [x0, z0]) / cs).astype(int), 0, n - 1)
    for j, (a, b) in enumerate(ij): cell[b * n + a].append(j)
    fl = lambda v: (np.cumsum([0] + [len(c) for c in v]).astype('<i4').tobytes(), np.array([i for c in v for i in c], '<i4').tobytes())
    return dict(pas_n=np.c_[N_, Y_].astype('<f4').tobytes(), pas_l=np.c_[L, t + 16 * np.round(marge * 100).astype(int)].astype('<i4').tobytes(), pas_ad=fl(ad)[0], pas_a=fl(ad)[1], pas_cd=fl(cell)[0], pas_c=fl(cell)[1])
