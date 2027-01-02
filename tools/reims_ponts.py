"""Ponts de Reims à deux niveaux, pour tools/reims.py.
Altitudes des tabliers : BD TOPO de l'IGN (tronçons « au-dessus du sol ») ; sol et talus dessous : LiDAR HD. Emprises : OpenStreetMap."""
import json, math
import numpy as np, shapely, shapely.geometry, shapely.ops
from shapely import STRtree, Point, LineString, Polygon
from scipy.ndimage import gaussian_filter, gaussian_filter1d, map_coordinates, grey_opening, grey_closing
from scipy.spatial import cKDTree
CREUX = .8                              # au-dessous de ce vide, le tablier repose sur du remblai
ROUTE, PIED, RAIL, TRAM = range(4)
EP = {ROUTE: 1.1, PIED: .5, RAIL: 1.3, TRAM: .9}      # épaisseur du tablier
def sub(l, a, b): return shapely.ops.substring(l, a, b)
def cut(f, t0, t1, L, rev):
    """Parties « pont » d'un tronçon, en mètres le long de l'arête t0..t1."""
    o = []
    for r in f or []:
        if 'is_bridge' not in (r['values'] or []): continue
        a, b = r['between'] or (0, 1); a, b = (max(a, t0) - t0) * L, (min(b, t1) - t0) * L
        if b - a > .5: o.append(((t1 - t0) * L - b, (t1 - t0) * L - a) if rev else (a, b))
    return o

class Ponts:
    def __init__(s, D, H, hgt, base, rs, rx0, geo):
        s.H, s.hgt, s.base, s.rs, s.rx0 = H, hgt, base, rs, rx0
        s.mnt = gaussian_filter(np.load(D + '/ign/mnt.npy'), 1.0)
        s.nu, s.sur_sol = np.load(D + '/ign/mnt.npy', mmap_mode='r'), np.load(D + '/ign/mnh.npy', mmap_mode='r')
        s.tl, s.tz = [], []
        for x in json.load(open(D + '/ign/topo_troncon_de_route.json')):
            if x['properties'].get('position_par_rapport_au_sol') not in ('1', '2', '3'): continue
            g = shapely.geometry.shape(x['geometry'])
            for g in getattr(g, 'geoms', [g]):
                z = np.array(g.coords)[:, 2]
                if z.min() > 0: s.tl.append(geo(shapely.to_wkb(shapely.force_2d(g)))); s.tz.append(z - base)
        s.tt = STRtree(s.tl); s.p = []          # morceaux : way, a, b, kind, hw, cw, line, d, y, ext, gid
    def brut(s, x, z):
        c = lambda a: np.clip((np.asarray(a, float) + 4400) / 2 - .5, 0, 4399)
        u, v = np.broadcast_arrays(c(z), c(x)); return map_coordinates(s.mnt, [np.atleast_1d(u), np.atleast_1d(v)], order=1) - s.base
    def ign(s, q):
        i = s.tt.query_nearest(q, max_distance=9)
        if not len(i): return None
        l = s.tl[i[0]]; c = np.array(l.coords); d = np.r_[0, np.cumsum(np.hypot(*np.diff(c, axis=0).T))]
        return float(np.interp(l.project(q), d, s.tz[i[0]]))
    def laser(s, l, t, hw):
        """Surface vue par le laser (tablier compris) le long de la ligne l, aux abscisses t ; nan sous les arbres et là où elle est confuse."""
        t = np.asarray(t, float); pt = lambda d: shapely.get_coordinates(shapely.line_interpolate_point(l, np.clip(d, 0, l.length))); c, u = pt(t), pt(t + .6) - pt(t - .6)
        u /= np.maximum(np.hypot(*u.T), 1e-6)[:, None]; q = c[:, None] + np.c_[-u[:, 1], u[:, 0]][:, None] * np.linspace(-.6 * hw, .6 * hw, 9)[None, :, None]
        ix = lambda v, k, n: np.clip(((v + 4400) * k).astype(int), 0, n - 1); a, b = s.nu.shape[0], s.sur_sol.shape[0]
        z = s.nu[ix(q[..., 1], a / 8800, a), ix(q[..., 0], a / 8800, a)] + s.sur_sol[ix(q[..., 1], b / 8800, b), ix(q[..., 0], b / 8800, b)] * .01 - s.base
        m = np.percentile(z, 35, axis=1); return np.where(np.percentile(z, 75, axis=1) - np.percentile(z, 15, axis=1) < .7, m, np.nan)
    def profil(s, l, t, hw, topo=None):
        """Profil mesuré, débarrassé des sauts (camions, caténaires, feuillage) ; None si le relevé ne suffit pas."""
        z = s.laser(l, t, hw)
        if topo is not None: z = np.where(np.abs(z - topo) > 4.5, np.nan, z)
        ok = np.isfinite(z); n = len(t)
        for _ in range(6):
            if ok.sum() < max(2, .4 * n): return None
            y = np.interp(t, t[ok], z[ok]); g = np.array([np.median(y[max(0, i - 3):i + 4]) for i in range(n)]) if n > 4 else y; k = ok & (np.abs(y - g) < .5)
            if (k == ok).all(): break
            ok = k
        y = np.interp(t, t[ok], z[ok])
        if n > 2 and np.abs(np.diff(y) / np.maximum(np.diff(t), .5)).max() > .2: return None
        return gaussian_filter1d(y, 1., mode='nearest') if n > 4 else y
    def corrige(s, ways, eau=()):
        """Passages absents de la carte. Une bosse étroite sous une autre voie est un passage inférieur : la voie du dessous garde son niveau, celle du dessus devient un pont.
        Un creux que la surface vue par le laser enjambe est un pont oublié. Un « pont » posé sur le sol, sans rien dessous, n'en est pas un."""
        V = [w for w in ways if w['kind'] != PIED]; bt = {}
        for w in V:
            for e, sg in ((0, 1), (w['l'].length, -1)): bt.setdefault((round(w['e'][0 if sg > 0 else 1][0], 1), round(w['e'][0 if sg > 0 else 1][1], 1), w['kind']), []).append((w, e, sg))
        sens = lambda w, e, sg: (lambda a, b: (b - a) / max(np.hypot(*(b - a)), .01))(np.array(w['l'].interpolate(e).coords[0]), np.array(w['l'].interpolate(e + sg * min(4, w['l'].length)).coords[0]))
        def suite(w, sg, reste):
            """Points au-delà d'un bout de la voie, tout droit, sur « reste » mètres."""
            o = []; vu = {id(w)}
            while reste > 0:
                e = w['l'].length if sg > 0 else 0; c = w['l'].interpolate(e).coords[0]; u = -sens(w, e, -sg); best = None
                for v, e2, g2 in bt.get((round(c[0], 1), round(c[1], 1), w['kind']), []):
                    if id(v) in vu: continue
                    x = float(sens(v, e2, g2) @ u)
                    if x > .6 and (best is None or x > best[0]): best = (x, v, e2, g2)
                if not best: break
                _, w, e2, sg = best; vu.add(id(w)); t = np.arange(2, min(reste, w['l'].length) + .01, 2.); o += [(w, e2 + sg * q) for q in t]; reste -= w['l'].length
            return o
        st = []
        for w in V:       # d'abord les seules voies au relief brutal
            n = max(2, int(w['l'].length / 3) + 1); c = shapely.get_coordinates(shapely.line_interpolate_point(w['l'], np.linspace(0, w['l'].length, n))); z = s.brut(c[:, 0], c[:, 1]); k = np.abs(np.diff(z)) / max(w['l'].length / (n - 1), .5) > .14
            k &= np.abs(c[:-1]).max(1) < 4330
            if k.any(): st.append(c[:-1][k])
        P = shapely.points(np.vstack(st)); T = STRtree([w['l'] for w in V]); cand = sorted({int(i) for i in T.query(P, 'dwithin', 75.)[1]}); bas, neuf = [], 0
        for i in cand:
            w = V[i]; L = w['l'].length; av, ap = suite(w, -1, 70)[::-1], suite(w, 1, 70); t = np.linspace(0, L, max(2, int(L / 2) + 1)); X = av + [(w, q) for q in t] + ap; m = len(av); k = np.arange(len(X))
            c = np.array([v['l'].interpolate(q).coords[0] for v, q in X]); R = np.r_[0, np.cumsum(np.hypot(*np.diff(c, axis=0).T))]; z = s.brut(c[:, 0], c[:, 1]); las = np.empty(len(X)); a = 0
            while a < len(X):
                b = a
                while b < len(X) and X[b][0] is X[a][0]: b += 1
                las[a:b] = s.laser(X[a][0]['l'], [q for _, q in X[a:b]], X[a][0]['hw']); a = b
            pe = np.abs(np.gradient(z, np.maximum(R, R + k * 1e-6))) > .13
            for haut in (1, 0):
                d = z - grey_opening(z, 33, mode='nearest') if haut else grey_closing(z, 33, mode='nearest') - z; g = d > .6; a = 0
                while a < len(X):
                    if not g[a]: a += 1; continue
                    b = a
                    while b + 1 < len(X) and g[b + 1]: b += 1
                    i0, i1 = a, b; a = b + 1
                    while i0 > 0 and (pe[i0 - 1] or pe[max(i0 - 2, 0)]): i0 -= 1
                    while i1 < len(X) - 1 and (pe[i1 + 1] or pe[min(i1 + 2, len(X) - 1)]): i1 += 1
                    a = max(a, i1 + 1); i0, i1 = max(i0 - 1, 0), min(i1 + 1, len(X) - 1)
                    if d[i0:i1 + 1].max() < (.8 if haut and np.nanmax(np.r_[las[i0:i1 + 1] - z[i0:i1 + 1], 0]) > 2.5 else 1.5) or i0 == 0 or i1 == len(X) - 1 or not pe[i0:i0 + 9].any() or not pe[max(i1 - 8, 0):i1 + 1].any(): continue
                    x0, x1 = max(i0, m), min(i1, m + len(t) - 1)
                    if x1 <= x0: continue
                    y = np.interp(R, [R[i0], R[i1]], [z[i0], z[i1]]); q0, q1 = X[x0][1], X[x1][1]
                    if abs(z[i1] - z[i0]) / max(R[i1] - R[i0], 1) > .11: continue
                    if haut: w.setdefault('bas', []).append((q0, q1, float(y[x0]), float(y[x1]))); bas.append((w, q0, q1))
                    else:
                        v = np.abs(las[i0:i1 + 1] - y[i0:i1 + 1]); ok = np.isfinite(v)
                        if ok.sum() < .3 * len(v) or np.median(v[ok]) > 1.3: continue
                        if not any(u < q1 and v_ > q0 for u, v_ in w['br']): w['br'].append((q0, q1)); w['br'].sort(); neuf += 1
        # au-dessus d'un passage inférieur, toute voie qui le croise est un pont
        TT = STRtree([w['l'] for w in ways]); ids = {id(w): i for i, w in enumerate(ways)}; dess = 0; zone = s.zone = []
        for w, a, b in bas:
            if b - a < .5: continue
            l = sub(w['l'], a, b); Z = l.buffer(w['hw'] + 2.2, cap_style='flat'); zone.append(Z); u0, u1 = next((u, v) for p, q, u, v in w['bas'] if p == a and q == b)
            for i in TT.query(Z, 'intersects'):
                v = ways[i]
                if v is w: continue
                for g in shapely.get_parts(v['l'].intersection(Z)):
                    if g.geom_type != 'LineString' or not .3 < g.length < 70: continue
                    q = sorted(v['l'].project(Point(c)) for c in (g.coords[0], g.coords[-1])); e = (q[0] + q[1]) / 2; x = v['l'].interpolate(e)
                    if any(p - 1 < e < q_ + 1 for p, q_, *_ in v.get('bas', [])) or any(p - 1 < e < q_ + 1 for p, q_ in v['br']): continue
                    if float(s.brut(x.x, x.y)[0]) - np.interp(w['l'].project(x), [a, b], [u0, u1]) < 1.6: continue
                    v['br'].append((q[0], q[1])); v['br'].sort(); dess += 1
        faux = 0; E = STRtree(list(eau)) if len(eau) else None; ZT = STRtree(zone) if zone else None
        for w in ways:
            for a, b in w['br'][:]:
                l = sub(w['l'], a, b); t = np.linspace(a, b, max(3, int((b - a) / 2))); z = s.laser(w['l'], t, w['hw']); c = shapely.get_coordinates(shapely.line_interpolate_point(w['l'], t)); ok = np.isfinite(z)
                if ok.sum() < .7 * len(t) or np.abs(z - s.brut(c[:, 0], c[:, 1]))[ok].max() > .7 or ZT is not None and len(ZT.query(l, 'intersects')) or E is not None and len(E.query(l, 'dwithin', 2.)): continue
                w['br'].remove((a, b)); faux += 1
        R_ = [w for w in ways if w['kind'] == RAIL]; RT = STRtree([w['l'] for w in R_])
        for w in ways:       # une passerelle franchit toutes les voies du faisceau, pas seulement les premières
            if w['kind'] != PIED: continue
            for i in RT.query(w['l'], 'intersects'):
                for x in shapely.get_parts(w['l'].intersection(R_[i]['l'])):
                    if x.geom_type != 'Point': continue
                    e = w['l'].project(x); z = s.laser(w['l'], [e - 1, e, e + 1], 1.5) - s.brut(x.x, x.y)
                    if np.isfinite(z).any() and 3.5 < np.nanmedian(z) < 11: w['br'].append((max(e - 4, 0), min(e + 4, w['l'].length)))
        for w in ways:       # deux tabliers voisins n'en font qu'un
            o = []
            for a, b in sorted(w['br']):
                if o and a - o[-1][1] < 45: o[-1] = (o[-1][0], max(b, o[-1][1]))
                else: o.append((a, b))
            w['br'][:] = o
        print('passages inférieurs', len(bas), 'ponts ajoutés au-dessus', dess, 'ponts oubliés', neuf, 'faux ponts', faux)
    def dedans(s, c):
        if not s.zone: return np.zeros(len(c), bool)
        if not hasattr(s, 'zt'): s.zt = STRtree([z.buffer(-1.5) for z in s.zone])
        o = np.zeros(len(c), bool); o[s.zt.query(shapely.points(c), 'intersects')[0]] = True; return o
    def sculpte(s, ways):
        """Chaque rue au sol reçoit un profil en travers plat, au niveau relevé sur son axe."""
        P, Z, W = [], [], []
        for w in ways:
            l = w['l']; n = max(2, int(l.length / 4) + 1); d = np.linspace(0, l.length, n); c = shapely.get_coordinates(shapely.line_interpolate_point(l, d)); z = gaussian_filter1d(s.brut(c[:, 0], c[:, 1]), 1.5, mode='nearest')
            for a, b, u, v in w.get('bas', []): k = (d >= a) & (d <= b); z[k] = np.interp(d[k], [a, b], [u, v])
            k = np.ones(n, bool)
            for a, b in w['br']: k &= (d < a) | (d > b)
            if not w.get('bas'): k &= ~s.dedans(c)
            P.append(c[k]); Z.append(z[k]); W.append(np.full(k.sum(), w['hw']))
        P, Z, W = np.vstack(P), np.concatenate(Z), np.concatenate(W); n = s.H.shape[0]; lin = np.arange(n) * s.rs + s.rx0
        x, z = np.meshgrid(lin, lin); Q = np.c_[x.ravel(), z.ravel()]; d, i = cKDTree(P).query(Q, k=5, distance_upper_bound=22)
        ok = np.isfinite(d); e = np.where(ok, d - W[np.where(ok, i, 0)], 99.); j = e.argmin(1); r = np.arange(len(Q)); e = e[r, j]; i = np.where(ok, i, 0)[r, j]
        t = np.clip((9.0 - e) / 6.5, 0, 1); t = t * t * (3 - 2 * t); h = s.H.ravel(); s.H[:] = (h * (1 - t) + Z[i] * t).reshape(n, n); s.tranche(ways)
    def tranche(s, ways):
        """Passage inférieur : le terrain reste au niveau de la voie du dessous sur toute sa largeur."""
        for w in ways:
            for a, b, u, v in w.get('bas', []):
                l = sub(w['l'], a, b)
                if l.length < .5 or max(map(abs, l.bounds)) > 4330: continue
                R = w['hw'] + 5.5; x0, y0, x1, y1 = l.bounds; i0, i1, j0, j1 = (int((q - s.rx0) / s.rs) + e for q, e in ((x0 - R, 0), (x1 + R, 2), (y0 - R, 0), (y1 + R, 2)))
                X, Z = np.meshgrid(np.arange(i0, i1) * s.rs + s.rx0, np.arange(j0, j1) * s.rs + s.rx0); P = shapely.points(X, Z); k = shapely.distance(P, l) < R; y = np.interp(shapely.line_locate_point(l, P) / l.length, [0, 1], [u, v])
                h = s.H[j0:j1, i0:i1]; h[k] = np.minimum(h[k], y[k])
    def batir(s, ways, eau=()):
        """ways : {l, br, kind, hw, cw, id}. Calcule les profils, creuse les passages trop bas, prolonge les abords."""
        s.ways = ways; ends = []
        for w in ways:
            for a, b in w['br']:
                q = w['l'].interpolate((a + b) / 2)
                if max(abs(q.x), abs(q.y)) > 4360: continue
                s.p.append(dict(w=w, a=a, b=b, ext=False)); ends += [(len(s.p) - 1, 0), (len(s.p) - 1, 1)]
        pt = lambda l, d: np.array(l.interpolate(d).coords[0])
        E = np.array([pt(s.p[i]['w']['l'], s.p[i]['b' if k else 'a']) for i, k in ends]); pa = list(range(len(ends)))
        def rac(i):
            while pa[i] != i: i = pa[i]
            return i
        for i, j in cKDTree(E).query_pairs(.4):
            if s.p[ends[i][0]]['w']['kind'] == s.p[ends[j][0]]['w']['kind']: pa[rac(i)] = rac(j)
        nd = {}
        for i in range(len(ends)): nd.setdefault(rac(i), []).append(ends[i])
        for p in s.p:      # profil mesuré, tous les 4 m environ
            L = p['b'] - p['a']; p['d'] = np.linspace(0, L, max(2, int(L / 4) + 1)); c = [s.p and pt(p['w']['l'], p['a'] + d) for d in p['d']]; z = [s.ign(Point(q)) for q in c]; ok = [i for i, v in enumerate(z) if v is not None]
            p['c'] = np.array(c); p['m'] = np.interp(p['d'], p['d'][ok], [z[i] for i in ok]) if len(ok) > len(z) / 2 and p['w']['kind'] != RAIL else None
            m = s.profil(p['w']['l'], p['a'] + p['d'], p['w']['hw'], p['m']); p['laser'] = m is not None and (p['m'] is not None or p['w']['kind'] != PIED or L > 12)
            if p['laser']: p['m'] = m
        lib = {}
        for n, q in nd.items():
            i, k = q[0]; p = s.p[i]; l = p['w']['l']; d = p['b' if k else 'a']; o = pt(l, d)
            if len(q) == 1:
                e = pt(l, max(d - 2, 0)) if k else pt(l, min(d + 2, l.length)); u = (o - e) / max(np.hypot(*(o - e)), .01)
                zs = [float(s.brut(*(o + u * r))[0]) for r in (2., 4., 6., 9.)]; g = s.ign(Point(o)) if p['m'] is None else float(p['m'][-1 if k else 0]); z = min(zs, key=lambda v: abs(v - g)) if g is not None else max(zs)
                lib[n] = g if p['laser'] and abs(z - g) > .6 else z; p['fin%d' % k] = True
            for i, k in q: s.p[i]['n%d' % k] = n
        hau = dict(lib)
        for n, q in nd.items():
            if n in lib: continue
            v = [s.p[i]['m'][-1 if k else 0] for i, k in q if s.p[i]['m'] is not None]; hau[n] = float(np.mean(v)) if v else None
        for _ in range(60):     # noeuds entre deux ponts : correction moyenne des voisins ; sans mesure, interpolation
            for n, q in nd.items():
                if n in lib: continue
                a = b = 0
                for i, k in q:
                    p = s.p[i]; m = p['n%d' % (1 - k)]
                    if hau[m] is None: continue
                    w = 1 / max(p['b'] - p['a'], 1); dz = 0 if p['m'] is None else p['m'][-1 if k else 0] - p['m'][0 if k else -1]; a += w * (hau[m] + dz); b += w
                if b: hau[n] = a / b
        for _ in range(6):      # une voie ferrée est presque plate : l'extrémité mal relevée prend la hauteur de l'autre
            for p in s.p:
                if p['w']['kind'] != RAIL or hau[p['n0']] is None or hau[p['n1']] is None: continue
                e = .03 * (p['b'] - p['a']) + .1; u, v = ('n0', 'n1') if hau[p['n0']] < hau[p['n1']] else ('n1', 'n0'); hau[p[u]] = max(hau[p[u]], hau[p[v]] - e)
        for p in s.p:
            h0, h1 = hau[p['n0']], hau[p['n1']]; h0 = h1 if h0 is None else h0; h1 = h0 if h1 is None else h1; h0 = h1 = 0. if h0 is None else h0; h1 = hau[p['n1']] if hau[p['n1']] is not None else h0
            t = p['d'] / p['d'][-1]; m = p['m'] if p['m'] is not None else h0 * (1 - t) + h1 * t; p['y'] = m + (h0 - m[0]) * (1 - t) + (h1 - m[-1]) * t
            for _ in range(400):      # relevé bruité : lissé jusqu'à une pente de pont
                y, d = p['y'], p['d']
                if len(y) < 3 or np.abs(np.diff(y) / np.maximum(np.diff(d), .1)).max() < max(.085, abs(y[-1] - y[0]) / d[-1] * 1.25): break
                y[1:-1] = y[:-2] * .25 + y[1:-1] * .5 + y[2:] * .25
        s.creuse(ways); s.noie(eau)
        s.abords(); C = np.array([p['c'][-1 if k else 0] for p in s.p for k in (0, 1)]); kd = cKDTree(C); K = [p['w']['kind'] for p in s.p for _ in (0, 1)]
        for i, p in enumerate(s.p): p['l_'] = [bool(s.suites(C[2 * i + k], p['w']['kind'], ())) or (1 < p['b' if k else 'a'] < p['w']['l'].length - 1 and not any(j // 2 != i and K[j] == p['w']['kind'] for j in kd.query_ball_point(C[2 * i + k], .4))) for k in (0, 1)]
        s.raccorde()
        for p in s.p:
            p['l'] = LineString(p['c']) if len(p['c']) > 1 else None
            p['sol'] = s.hgt(p['c'][:, 0], p['c'][:, 1]); p['plein'] = p['y'] - p['sol'] < CREUX
        s.p = [p for p in s.p if p['l'] is not None and p['l'].length > .3]; s.groupes()
    def creuse(s, ways):
        """Gabarit sous les ponts : 4,4 m pour une route, 5,2 m pour un train."""
        T = STRtree([w['l'] for w in ways]); n = s.H.shape[0]; rap = []; trou = np.zeros_like(s.H)
        for p in s.p:
            l = LineString(p['c'])
            for i in T.query(l, 'intersects'):
                w = ways[i]
                if w is p['w'] or w['kind'] == PIED: continue
                x = w['l'].intersection(l); x = x if x.geom_type == 'Point' else x.centroid; t = w['l'].project(x); u = l.project(x)
                if any(a - 1 < t < b + 1 for a, b in w['br']) or u < 1.5 or u > l.length - 1.5: continue
                y = float(np.interp(u, p['d'], p['y'])); v = y - float(s.hgt(x.x, x.y)); need = (4.4 if w['kind'] == ROUTE else 5.2 if w['kind'] == RAIL else 4.8) + EP[p['w']['kind']] - (.7 if p['laser'] else 0); rap.append(v)
                if v >= need: continue
                m = need - v
                if v < 2.2 and p['w']['kind'] != RAIL or w['cls'] in ('service', 'track') and v < 3: continue      # relevé incertain : ruisseau busé, passage piéton
                R = 45; i0, i1 = (int((q - s.rx0) / s.rs) for q in (x.x - R, x.x + R + s.rs)); j0, j1 = (int((q - s.rx0) / s.rs) for q in (x.y - R, x.y + R + s.rs))
                X, Z = np.meshgrid(np.arange(i0, i1) * s.rs + s.rx0, np.arange(j0, j1) * s.rs + s.rx0); P = shapely.points(X, Z); d = shapely.distance(P, sub(w['l'], max(t - R, 0), t + R)); e = np.hypot(X - x.x, Z - x.y)
                f = np.clip((w['hw'] + 7 - d) / 4, 0, 1) * np.clip((R - e) / (R - 12), 0, 1); f = f * f * (3 - 2 * f); trou[j0:j1, i0:i1] = np.maximum(trou[j0:j1, i0:i1], m * f)
        s.H -= trou; print('croisements sous tablier', len(rap), 'hauteur libre médiane', round(float(np.median(rap)), 1))
    def noie(s, eau):
        """Sous un pont, l'eau coule au moins 2,6 m plus bas que le tablier."""
        if not len(eau): return
        T = STRtree(eau); R = 90
        for p in s.p:
            for q in T.query(LineString(p['c']), 'intersects'):
                x = eau[q].intersection(LineString(p['c'])); c = x.centroid
                if x.length < 1.5: continue
                v = float(np.interp(LineString(p['c']).project(c), p['d'], p['y'])) - float(s.hgt(c.x, c.y)) + .9; m = 2.6 + EP[p['w']['kind']] * .5 - v
                if m <= 0: continue
                i0, i1 = (int((w - s.rx0) / s.rs) for w in (c.x - R, c.x + R)); j0, j1 = (int((w - s.rx0) / s.rs) for w in (c.y - R, c.y + R))
                X, Z = np.meshgrid(np.arange(i0, i1) * s.rs + s.rx0, np.arange(j0, j1) * s.rs + s.rx0); d = shapely.distance(shapely.points(X, Z), eau[q])
                f = np.clip((3.5 - d) / 3.5, 0, 1) * np.clip((R - np.hypot(X - c.x, Z - c.y)) / (R - 15), 0, 1); s.H[j0:j1, i0:i1] -= (min(m, 3.) * f).astype(np.float32)
    def suites(s, o, kind, sauf):
        """Voies de même genre qui partent du point o sans être sur un tablier : (voie, abscisse, sens)."""
        g = []
        for q in s.bouts.query_ball_point(o, .4):
            v, e, sg = s.bv[q]
            if v['kind'] == kind and (id(v), sg) not in sauf and not any(a - .5 < e < b + .5 for a, b in v['br']): g.append((v, e, sg))
        return g
    def abords(s):
        """Prolonge les tabliers sur les rues qui y mènent, croisements compris, jusqu'à retrouver le terrain sans dépasser la pente admise."""
        s.bv = [(w, e, sg) for w in s.ways for e, sg in ((0, 1), (w['l'].length, -1))]; s.bouts = cKDTree([w['e'][0 if sg > 0 else 1] for w, e, sg in s.bv]); file, vus = [], set()
        for p in s.p[:]:
            for k in (0, 1):
                if not p.get('fin%d' % k): continue
                w = p['w']; d0 = p['b' if k else 'a']; o = p['c'][-1 if k else 0]; y0 = p['y'][-1 if k else 0]
                go = [(w, d0, 1 if k else -1)] if (w['l'].length - d0 if k else d0) > 1 else s.suites(o, w['kind'], {(id(w), -1 if k else 1)})
                if go: p['fin%d' % k] = False
                u = o - p['c'][-2 if k else 1]; file += [(v, d, sg, float(y0), u) for v, d, sg in go]
        while file:
            v, d, sg, y0, u = file.pop(0)
            if (id(v), sg, round(d)) in vus or (id(v), -sg, round(d)) in vus: continue
            kind = v['kind']; pente, loin = (.045, 130) if kind == RAIL else (.06, 90) if kind == TRAM else (.085, 80); mor = []; tot = 0      # morceaux : voie, abscisses, points
            while tot < loin and v is not None:
                vus.add((id(v), sg, round(d))); m = v['l'].length - d if sg > 0 else d; arret = False
                for a, b in v['br']:
                    if sg > 0 and a >= d and a - d < m: m = a - d; arret = True
                    if sg < 0 and b <= d and d - b < m: m = d - b; arret = True
                if m < .05: break
                n = max(1, math.ceil(m / 2)); t = np.linspace(0, m, n + 1); c = np.array([v['l'].interpolate(d + sg * e).coords[0] for e in t]); mor.append((v, d, sg, t, c, tot)); tot += m; u = c[-1] - c[-2]
                if arret: break
                vus.add((id(v), -sg, round(d + sg * m))); g = s.suites(c[-1], kind, {(id(v), -sg)}); best = None
                for q in g:      # tout droit de préférence
                    e = np.array(q[0]['l'].interpolate(q[1] + q[2] * min(3, q[0]['l'].length)).coords[0]) - c[-1]; x = float(e @ u) / max(np.hypot(*e) * np.hypot(*u), 1e-6)
                    if x > .5 and (best is None or x > best[0]): best = (x, q)
                v, d, sg = best[1] if best else (None, 0, 1)
            if not mor: continue
            R = np.concatenate([t + o for _, _, _, t, _, o in mor]); C = np.vstack([m[4] for m in mor]); g = s.hgt(C[:, 0], C[:, 1]); q = s.brut(C[:, 0], C[:, 1]); r_ = np.concatenate([s.laser(v['l'], d + sg * t_, v['hw']) for v, d, sg, t_, _, _ in mor]) if kind != PIED else q; r_ = np.where(np.isfinite(r_) & (np.abs(r_ - y0) < 1.5 + .13 * R), r_, np.where(np.abs(q - y0) < 1.5 + .13 * R, q, np.nan)); ok = np.isfinite(r_)
            r_ = gaussian_filter1d(np.interp(R, R[ok], r_[ok]), 1.5, mode='nearest') if ok.any() else q; f = np.abs(r_ - g) < .1
            n = next((i for i in range(1, len(R)) if R[i] >= min(6, R[-1]) and f[i] and f[min(i + 1, len(R) - 1)] and abs(y0 - g[i]) < pente * R[i]), None)
            if n is None: n = next((i for i in range(1, len(R)) if R[i] >= 6 and abs(y0 - g[i]) < pente * R[i]), None)
            if n is None: n = int(np.argmin(np.abs(y0 - g[1:]) / np.maximum(R[1:], 12))) + 1       # nulle part assez doux : la pente la plus faible
            t = np.clip(R / max(R[n], .1), 0, 1); t = t * t * (3 - 2 * t) * .35 + t * .65; Y = y0 * (1 - t) + g[n] * t; i = 0
            fin_ = g[n] if f[n] or kind == PIED or abs(r_[n] - g[n]) < .25 else r_[n]; Y = y0 * (1 - t) + fin_ * t       # plus bas que le terrain, la voie passe en tranchée
            if kind != PIED and n > 2:       # rampe mesurée, raccordée aux deux bouts
                l_ = np.clip(R / max(R[n], .1), 0, 1); z_ = r_ + (y0 - r_[0]) * (1 - l_) + (fin_ - r_[n]) * l_; p_ = np.abs(np.diff(z_[:n + 1]) / np.maximum(np.diff(R[:n + 1]), .5))
                if p_.max() < max(.11 if kind == ROUTE else pente, abs(y0 - fin_) / R[n] * 1.6): Y = z_
            i = 0
            for v, d, sg, r, c, o in mor:
                k = len(r); y = Y[i:i + k]; fin = min(n - i, k - 1)
                if n <= i: break
                i += k; r, c, y = r[:fin + 1], c[:fin + 1], y[:fin + 1]
                if r[-1] > .3:
                    a, b = sorted((d, d + sg * r[-1])); bout = n < i; z = dict(w=v, a=a, b=b, ext=True, d=r, c=c, y=y, fin0=False, fin1=bout)
                    if sg < 0: z.update(d=(r[-1] - r)[::-1], c=c[::-1], y=y[::-1], fin0=bout, fin1=False)
                    s.p.append(z)
                if n >= i and abs(y[-1] - float(s.hgt(*c[-1]))) > .08: file += [(w, e, h, float(y[-1]), c[-1] - c[-2]) for w, e, h in s.suites(c[-1], kind, {(id(v), -sg)})]      # rues latérales, à la hauteur du croisement
    def raccorde(s):
        """Le terrain monte ou descend jusqu'au bout du tablier : pas de marche au passage de l'un à l'autre."""
        B = [(p['c'][-1 if k else 0], float(p['y'][-1 if k else 0]), p['w']['hw']) for p in s.p for k in (0, 1) if p['w']['kind'] != PIED and p['l_'][k]]
        for _ in range(4):
            N, D = np.zeros_like(s.H), np.zeros_like(s.H)
            for o, y, hw in B:
                dz = y - float(s.hgt(*o)); R = hw + 11
                if not .03 < abs(dz) < 2.6: continue
                i0, i1, j0, j1 = (int((q - s.rx0) / s.rs) + e for q, e in ((o[0] - R, 0), (o[0] + R, 2), (o[1] - R, 0), (o[1] + R, 2))); X, Z = np.meshgrid(np.arange(i0, i1) * s.rs + s.rx0, np.arange(j0, j1) * s.rs + s.rx0)
                f = np.clip((R - np.hypot(X - o[0], Z - o[1])) / (R - 5), 0, 1); f = f * f * (3 - 2 * f); N[j0:j1, i0:i1] += dz * f * f; D[j0:j1, i0:i1] += f
            s.H += (N / np.maximum(D, 1e-6)).astype(np.float32); s.tranche(s.ways)
    def groupes(s):
        P = [p['l'].buffer(p['w']['hw'], cap_style='flat') for p in s.p]; T = STRtree(P); pa = list(range(len(P)))
        def rac(i):
            while pa[i] != i: i = pa[i]
            return i
        for i, g in enumerate(P):
            for j in T.query(g.buffer(.3), 'intersects'):
                if j <= i: continue
                c = g.buffer(.3).intersection(P[j].buffer(.3)).centroid
                if c.is_empty: continue
                if abs(np.interp(s.p[i]['l'].project(c), s.p[i]['d'], s.p[i]['y']) - np.interp(s.p[j]['l'].project(c), s.p[j]['d'], s.p[j]['y'])) < 1.2: pa[rac(i)] = rac(j)
        ids = {}
        for i, p in enumerate(s.p): p['gid'] = ids.setdefault(rac(i), len(ids)); p['poly'] = P[i]
        s.g = [[p for p in s.p if p['gid'] == g] for g in range(len(ids))]; s.T = STRtree([p['l'] for p in s.p])
    def y(s, x, z, gid=None):
        """Altitude du tablier (du groupe gid, sinon le plus haut) en des points ; nan hors de tout tablier."""
        x, z = np.atleast_1d(np.asarray(x, float)), np.atleast_1d(np.asarray(z, float)); o = np.full(len(x), np.nan); Q = shapely.points(x, z)
        ps = s.g[gid] if gid is not None else s.p
        D = np.array([shapely.distance(Q, p['l']) - (0 if gid is not None else 0) for p in ps]); Y = np.array([np.interp(shapely.line_locate_point(p['l'], Q), p['d'], p['y']) for p in ps])
        if gid is not None: return Y[D.argmin(0), np.arange(len(x))]
        hw = np.array([p['w']['hw'] + .2 for p in ps])[:, None]; Y = np.where(D <= hw, Y, -np.inf); m = Y.max(0); o[np.isfinite(m)] = m[np.isfinite(m)]; return o
    def sur(s, way, d):
        """Groupe du tablier portant la voie way à l'abscisse d, ou None."""
        for p in s.p:
            if p['w'] is way and p['a'] - .01 <= d <= p['b'] + .01: return p['gid']
    def surfaces(s, KERB, AS, SW, BA, PL, KE):
        """Couches de chaque tablier : [(nature, polygone, hauteur, groupe)], dessous et trou à percer dans le sol."""
        lay, des, trou = [], [], []
        for gi, g in enumerate(s.g):
            nat = {AS: [], BA: [], PL: [], SW: []}; full = []; hole = []
            for p in g:
                k, hw, cw = p['w']['kind'], p['w']['hw'], p['w']['cw']; full.append(p['poly'])
                c = {ROUTE: AS, PIED: SW, RAIL: BA, TRAM: PL}[k]; nat[c].append(p['l'].buffer(cw, cap_style='flat'))
                for e in (0, 1):
                    if not p.get('fin%d' % e): q = Point(p['c'][-1 if e else 0]); full.append(q.buffer(hw, quad_segs=4)); nat[c].append(q.buffer(cw, quad_segs=4))
                i = 0; f = p['plein']; n = len(f)
                while i < n - 1:
                    if f[i] or f[i + 1]:
                        j = i + 1
                        while j < n - 1 and (f[j] or f[j + 1]): j += 1
                        hole.append(sub(p['l'], p['d'][i], p['d'][j]).buffer(hw + .01, cap_style='flat')); p.setdefault('murs', []).extend(t for t in (i, j)); i = j
                    else: i += 1
            full = shapely.union_all(full).buffer(.7, join_style='mitre').buffer(-.7, join_style='mitre'); hole = shapely.union_all(hole) if hole else Polygon(); taken = Polygon()
            for c in (AS, BA, PL, SW):
                if not nat[c]: continue
                q = shapely.union_all(nat[c]).intersection(full).difference(taken); taken = taken.union(q); lay.append((c, q, 0 if c == AS else KERB, gi))
            q = full.difference(taken); lay.append((SW, q, KERB, gi)); g[0]['full'] = full; g[0]['hole'] = hole
            des.append((full.difference(hole), gi)); trou.append(hole)
        return lay, des, trou
    def ouvrages(s, KERB, quad, cartree, lower):
        """Maçonnerie et garde-corps : par groupe, [(V, J), (ferronneries), murs au sol, murs de tablier]."""
        out = []; st = (31.5, 1)
        for gi, g in enumerate(s.g):
            full, hole = g[0]['full'], g[0]['hole']
            fins = [(p['c'][-1 if e else 0], (lambda a, b: (a - b) / max(np.hypot(*(a - b)), .01))(*( (p['c'][-1], p['c'][-2]) if e else (p['c'][0], p['c'][1]))), p['w']['hw']) for p in g for e in (0, 1) if p.get('fin%d' % e)]
            def box(): return ([], [], []), [], ([], [], []), [], [], []
            B = {}
            def at(m): return B.setdefault((int(m[0] // 200), int(m[1] // 200)), box())
            for ring in [r for q in shapely.get_parts(full) if q.geom_type == 'Polygon' for r in [q.exterior, *q.interiors]]:
                if ring.length < 4: continue
                c = np.array(ring.simplify(.03).segmentize(5).coords); Y = s.y(c[:, 0], c[:, 1], gi); S = s.hgt(c[:, 0], c[:, 1]); run = 0.
                for i in range(len(c) - 1):
                    a, b = c[i], c[i + 1]; L = np.hypot(*(b - a)); m = (a + b) / 2
                    if L < .05: continue
                    if any(abs((m - p) @ u) < .45 and abs((m - p) @ np.array([-u[1], u[0]])) < w + .4 for p, u, w in fins): continue
                    n = np.array([-(b - a)[1], (b - a)[0]]) / L
                    if not full.contains(Point(m + n * .05)): n = -n
                    p = min(g, key=lambda p: p['l'].distance(Point(m)) - p['w']['hw']); k = p['w']['kind']; ep = EP[k]; V, J, GV, GJ, W, WD = at(m)
                    bas = [min(Y[i + e] - ep, S[i + e] - 1.5) if hole.distance(Point(c[i + e])) < .05 else Y[i + e] - ep for e in (0, 1)]
                    ouvert = len(cartree.query(Point(m), 'dwithin', .25)) and hole.distance(Point(m)) < .05       # une rue au sol rejoint l'abord : pas de garde-corps en travers
                    h0 = KERB + (.02 if ouvert else .42 if k != PIED else .12); z = lambda q, y: (q[0], y, q[1]); ai, bi = a + n * .28, b + n * .28
                    quad(V, J, [z(a, bas[0]), z(b, bas[1]), z(b, Y[i + 1] + h0), z(a, Y[i] + h0)], [(run, 0), (run + L, 0), (run + L, 2), (run, 2)], st); J += J[-6:][::-1]
                    if not ouvert:
                        quad(V, J, [z(a, Y[i] + h0), z(b, Y[i + 1] + h0), z(bi, Y[i + 1] + h0), z(ai, Y[i] + h0)], [(run, 0), (run + L, 0), (run + L, .3), (run, .3)], st); J += J[-6:][::-1]
                        quad(V, J, [z(ai, Y[i]), z(bi, Y[i + 1]), z(bi, Y[i + 1] + h0), z(ai, Y[i] + h0)], [(run, 0), (run + L, 0), (run + L, .5), (run, .5)], st); J += J[-6:][::-1]
                        am, bm = a + n * .14, b + n * .14; hh = 1.12; quad(GV, GJ, [z(am, Y[i] + h0 - .02), z(bm, Y[i + 1] + h0 - .02), z(bm, Y[i + 1] + h0 + hh - h0 + KERB), z(am, Y[i] + h0 + hh - h0 + KERB)], [(run, 0), (run + L, 0), (run + L, 1.1), (run, 1.1)], (6.3, 1.1))
                        WD.append((*ai, *bi, (Y[i] + Y[i + 1]) / 2))
                    run += L
            for p in g:       # culées, poutres et piles
                l, d, hw, k = p['l'], p['d'], p['w']['hw'], p['w']['kind']; ep = EP[k]
                def cs(t):
                    a, b = np.array(l.interpolate(max(t - .5, 0)).coords[0]), np.array(l.interpolate(min(t + .5, l.length)).coords[0]); u = (b - a) / max(np.hypot(*(b - a)), .01); return np.array(l.interpolate(t).coords[0]), np.array([-u[1], u[0]]), float(np.interp(t, d, p['y']))
                mur = sorted({min(max(d[i], .02), d[-1] - .02) for i in p.get('murs', []) if not ((i == 0 and p.get('fin0')) or (i == len(d) - 1 and p.get('fin1')))} | ({0.02} if not p['plein'][0] and p.get('fin0') else set()) | ({d[-1] - .02} if not p['plein'][-1] and p.get('fin1') else set()) | ({.02} if not p['ext'] and p['a'] > 1 else set()) | ({d[-1] - .02} if not p['ext'] and p['b'] < p['w']['l'].length - 1 else set()))
                for t in mur:
                    o, n, y = cs(t); a, b = o - n * (hw - .02), o + n * (hw - .02); V, J, *_ = at(o); lo = min(float(s.hgt(*q)) for q in (a, o, b)) - 1.5
                    quad(V, J, [(a[0], lo, a[1]), (b[0], lo, b[1]), (b[0], y - .05, b[1]), (a[0], y - .05, a[1])], [(0, 0), (2 * hw, 0), (2 * hw, y - lo), (0, y - lo)], st); J += J[-6:][::-1]
                if p['ext']: continue
                libre = ~p['plein']
                if libre.sum() < 2: continue
                i0, i1 = np.argmax(libre), len(libre) - 1 - np.argmax(libre[::-1]); t0, t1 = d[i0], d[i1]
                if k != PIED and t1 - t0 > 5:
                    ts = np.linspace(t0, t1, max(2, int((t1 - t0) / 5) + 1)); K = [cs(t) for t in ts]
                    for v in np.arange(-hw + .9, hw - .8, 2.3):
                        for (o, n, y), (o2, n2, y2) in zip(K[:-1], K[1:]):
                            A = [o + n * (v - .22), o + n * (v + .22)]; C = [o2 + n2 * (v - .22), o2 + n2 * (v + .22)]; V, J, *_ = at(o); y -= ep; y2 -= ep; h = .55
                            for q in ([(*A[0], y), (*C[0], y2), (*C[0], y2 - h), (*A[0], y - h)], [(*A[1], y), (*C[1], y2), (*C[1], y2 - h), (*A[1], y - h)], [(*A[0], y - h), (*C[0], y2 - h), (*C[1], y2 - h), (*A[1], y - h)]): quad(V, J, [(e[0], e[2], e[1]) for e in q], [(0, 0), (5, 0), (5, .5), (0, .5)], st); J += J[-6:][::-1]
                port = t1 - t0; pas = 21. if k != PIED else 16.
                if port < pas * 1.15: continue
                m = math.ceil(port / pas); h = .55 if k != PIED else 0
                for q in range(1, m):
                    best = None
                    for e in np.arange(0, pas * .48, 1.):
                        for sg in (1, -1):
                            t = t0 + port * q / m + sg * e; o, n, y = cs(t); bar = LineString([o - n * (hw - .8), o + n * (hw - .8)])
                            if y - ep - h - float(s.hgt(*o)) > 1.6 and not len(lower.query(bar, 'dwithin', 1.2)): best = t; break
                        if best is not None: break
                    if best is None: continue
                    o, n, y = cs(best); V, J, GV, GJ, W, WD = at(o); u = np.array([n[1], -n[0]]); top = y - ep - h; r = .42 if k != PIED else .26
                    nc = 1 if hw < 2.2 else max(2, int(round(2 * hw / 4.2)))
                    def prism(o, a, b, lo, hi):       # a le long, b en travers
                        q = [o - u * a - n * b, o + u * a - n * b, o + u * a + n * b, o - u * a + n * b]
                        for i in range(4): e, f = q[i], q[(i + 1) % 4]; w = np.hypot(*(f - e)); quad(V, J, [(e[0], lo, e[1]), (f[0], lo, f[1]), (f[0], hi, f[1]), (e[0], hi, e[1])], [(0, 0), (w, 0), (w, hi - lo), (0, hi - lo)], st); J.extend(J[-6:][::-1])
                        quad(V, J, [(e[0], lo, e[1]) for e in q], [(0, 0), (1, 0), (1, 1), (0, 1)], st); J.extend(J[-6:][::-1]); return q
                    if nc > 1: prism(o, r + .12, hw - .5, top - .7, top)
                    for v in (np.linspace(-hw + 1.3, hw - 1.3, nc) if nc > 1 else [0.]):
                        c = o + n * v; lo = float(s.hgt(*c)) - .6; hi = top - (.7 if nc > 1 else 0); R = [(c[0] + r * math.cos(x), c[1] + r * math.sin(x)) for x in np.linspace(0, 2 * math.pi, 15)]
                        for i, (e, f) in enumerate(zip(R[:-1], R[1:])): quad(V, J, [(e[0], lo, e[1]), (f[0], lo, f[1]), (f[0], hi, f[1]), (e[0], hi, e[1])], [(i * .19, 0), (i * .19 + .19, 0), (i * .19 + .19, hi - lo), (i * .19, hi - lo)], st); J += J[-6:][::-1]
                        W += [(c[0] - r, c[1] - r, c[0] + r, c[1] + r), (c[0] - r, c[1] + r, c[0] + r, c[1] - r)]
            out += list(B.values()); 
        return out
    def bloc(s):
        """Segments pour le moteur de jeu : ax az ay bx bz by, demi-largeur, demi-chaussée, genre."""
        o = []
        for p in s.p:
            for (a, y0), (b, y1) in zip(zip(p['c'][:-1], p['y'][:-1]), zip(p['c'][1:], p['y'][1:])): o.append((*a, y0, *b, y1, p['w']['hw'], p['w']['cw'], p['w']['kind']))
        return np.array(o, '<f4')
