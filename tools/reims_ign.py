"""Mesures IGN pour tools/reims.py : toits et hauteurs (LiDAR HD), couleurs (BD ORTHO), arbres, relief, végétation, époque et matériaux (BDNB).
Lit D/ign/{mnh,mnt,ndvi,ortho1}.npy, D/ign/topo_batiment.json, D/bdnb51.parquet ; écrit D/ign/{bati.pkl,arbres.npy,relief.npy,vert.npy}.
Données IGN et BDNB : Licence Ouverte / Etalab 2.0."""
import sys, json, math, pickle
from multiprocessing import Pool
import numpy as np, shapely
from scipy.ndimage import gaussian_filter, maximum_filter, median_filter, uniform_filter, minimum_filter, distance_transform_edt, label
from scipy.spatial import cKDTree
import reims as R
D = R.D + '/ign/'; HALF = 4400.0
M = np.load(D + 'mnh.npy', mmap_mode='r'); OR = np.load(D + 'ortho1.npy', mmap_mode='r')
def box_(g, res, n, m=0):
    x0, z0, x1, z1 = g.bounds; f = lambda a: int(np.clip((a + HALF) / res, 0, n))
    return f(x0 - m), f(z0 - m), f(x1 + m) + 1, f(z1 + m) + 1
def grid(g, res, n, A):
    i0, j0, i1, j1 = box_(g, res, n); a = np.array(A[j0:j1, i0:i1]); X, Z = np.meshgrid((np.arange(i0, i0 + a.shape[1]) + .5) * res - HALF, (np.arange(j0, j0 + a.shape[0]) + .5) * res - HALF)
    return a, X, Z
def split(g):
    """Bâtiment composé : découpé en ailes et pavillons selon la hauteur, dans un quadrillage aligné sur ses façades."""
    O = R.obb(g); C = O.mean(0); L = np.hypot(*(O[1] - O[0])); W = np.hypot(*(O[2] - O[1])); u = (O[1] - O[0]) / L; v = np.array([-u[1], u[0]]); st = 1.0 if g.area < 9000 else 2.0
    na, nb = int(math.ceil(L / st)) + 2, int(math.ceil(W / st)) + 2; A, B = np.meshgrid((np.arange(na) - (na - 1) / 2) * st, (np.arange(nb) - (nb - 1) / 2) * st)
    X = C[0] + A * u[0] + B * v[0]; Z = C[1] + A * u[1] + B * v[1]; q = g.buffer(-.8); inn = shapely.contains_xy(q, X.ravel(), Z.ravel()).reshape(X.shape)
    if inn.sum() < 40: return None
    h = np.asarray(M[np.clip(((Z + HALF) * 2).astype(int), 0, M.shape[0] - 1), np.clip(((X + HALF) * 2).astype(int), 0, M.shape[0] - 1)], np.float32) / 100
    # un pan de toit monte jusqu'à son faîtage : chaque point prend la hauteur du sommet voisin, sans regarder hors du bâtiment
    near = distance_transform_edt(~inn, return_distances=False, return_indices=True); h = median_filter(h[tuple(near)], 3); k = int(round(15 / st)) | 1
    c = maximum_filter(np.where(inn, h, -99), k); c = minimum_filter(np.where(inn, c, 999), k); c = median_filter(c[tuple(near)], max(3, int(round(5 / st))))
    y = c[inn]; best = None
    for K in range(2, 6):
        m = np.percentile(y, np.linspace(6, 94, K))
        for _ in range(25): l = np.abs(y[:, None] - m).argmin(1); m = np.array([y[l == i].mean() if (l == i).any() else m[i] for i in range(K)])
        m = np.sort(m); l = np.abs(y[:, None] - m).argmin(1); e = np.abs(y - m[l]).mean()
        if np.diff(m).min() < 2.4: break
        best = m
    if best is None: return None
    lab = np.abs(c[..., None] - best).argmin(-1)
    vote = np.stack([uniform_filter((lab == i).astype(np.float32), max(3, int(round(5 / st)))) for i in range(len(best))], -1); lab = vote.argmax(-1); out = []
    for i in range(len(best)):
        cc, n = label(lab == i)
        for z in range(1, n + 1):
            J, I = np.nonzero(cc == z)
            if len(J) * st * st < 22: continue
            a0 = (I - (na - 1) / 2) * st - st / 2; b0 = (J - (nb - 1) / 2) * st - st / 2
            P = shapely.union_all(shapely.box(a0, b0, a0 + st, b0 + st)).simplify(st * .75)
            out.append(shapely.transform(P, lambda w: C + w[:, :1] * u + w[:, 1:] * v))
    if len(out) < 2 or len(out) > 24: return None
    res = []; left = g
    for P in sorted(out, key=lambda a: -a.area):
        P = shapely.make_valid(P.buffer(.02, join_style='mitre')).intersection(left)
        for w in shapely.get_parts(P):
            if w.geom_type == 'Polygon' and w.area > 18: res.append(shapely.orient_polygons(w)); left = left.difference(w)
    # les miettes rejoignent l'aile qu'elles touchent le plus
    for w in sorted((w for w in shapely.get_parts(left) if w.geom_type == 'Polygon' and w.area > .3), key=lambda a: -a.area):
        d = [w.buffer(.05).intersection(r.boundary).length for r in res]
        if d and max(d) > 0:
            i = int(np.argmax(d)); z = res[i].union(w.buffer(.03, join_style='mitre')).intersection(g)
            if z.geom_type == 'Polygon': res[i] = z
    return [(shapely.to_wkb(r.simplify(.15)), fit_(shapely.make_valid(r.simplify(.15)), False)) for r in res if r.simplify(.15).geom_type == 'Polygon']
def plat(g, h, X, Z, o):
    """Toit-terrasse : reconnu à ses surfaces horizontales, même encombrées ; rend son vrai niveau et les volumes posés dessus (édicules, machines, lanterneaux)."""
    if g.area < 60: return {}
    h = median_filter(h, 3); gz, gx = np.gradient(h, .5); inn = shapely.contains_xy(g.buffer(-1.0), X.ravel(), Z.ravel()).reshape(X.shape)
    if inn.sum() < 60: return {}
    f = inn & (np.hypot(gx, gz) < .10); part = f.sum() / inn.sum()
    if part < (.30 if o['kind'] == 'flat' else .48): return {}
    y = h[f]; b = np.arange(y.min() - .3, y.max() + .6, .3); c = np.histogram(y, b)[0] if len(b) > 1 else np.array([1]); c = np.convolve(c, [1, 1, 1], 'same'); i = int(c.argmax()); k = np.abs(y - b[i] - .15) < .5; lev = float(np.median(y[k])) if k.any() else float(np.median(y))
    if lev < 2.4: return {}
    u = dict(kind='flat', med=lev, e=lev, sur_plat=1, obj=[]); O = R.obb(g)
    if O is None: return u
    a = (O[1] - O[0]) / np.hypot(*(O[1] - O[0])); v = np.array([-a[1], a[0]]); cc, n = label(inn & (h > lev + .8)); q = []
    for z in range(1, n + 1):
        m = cc == z; ar = m.sum() * .25
        if not 1.5 <= ar < .5 * g.area: continue
        t = h[m]; top = float(np.percentile(t, 70)) - lev
        if top < .8 or top > 9 or np.percentile(t, 85) - np.percentile(t, 35) > 1.3: continue       # feuillage
        P = np.c_[X[m], Z[m]]; p, w = P @ a, P @ v; p0, p1, w0, w1 = p.min() - .25, p.max() + .25, w.min() - .25, w.max() + .25
        if ar < .5 * (p1 - p0) * (w1 - w0): continue
        q.append((ar, [*(a * (p0 + p1) / 2 + v * (w0 + w1) / 2), (p1 - p0) / 2, (w1 - w0) / 2, *a, min(top, 6.)]))
    u['obj'] = [[round(float(e), 2) for e in w] for _, w in sorted(q, key=lambda z: -z[0])[:16]]; return u
def fit(a):
    i, g = a
    try: return i, fit_(g)
    except Exception as e: return i, {'err': repr(e)}
def fit_(g, cut=True):
    h, X, Z = grid(g, .5, M.shape[0], M); h = h.astype(np.float32) / 100; q = g.buffer(-.7)
    if q.is_empty or q.area < 4: q = g
    inn = shapely.contains_xy(q, X.ravel(), Z.ravel()).reshape(X.shape); n = int(inn.sum())
    if n < 6: return {}
    o, X1, Z1 = grid(g, 1.0, OR.shape[0], OR); m = shapely.contains_xy(g.buffer(-1.0) if g.area > 30 else g, X1.ravel(), Z1.ravel()).reshape(X1.shape)
    out = {}
    if m.sum() > 2:
        c = o[m].astype(float); l = c.sum(1); c = c[l >= np.percentile(l, 40)]; out['rgb'] = np.median(c, 0).tolist()
    x, z, y = X[inn], Z[inn], h[inn]
    if n > 900: s = np.random.default_rng(1).choice(n, 900, False); x, z, y = x[s], z[s], y[s]
    d = shapely.distance(shapely.points(x, z), g.boundary); O = R.obb(g)
    if O is None: return out
    C = O.mean(0); L = np.hypot(*(O[1] - O[0])); W = np.hypot(*(O[2] - O[1])); u = (O[1] - O[0]) / L; v = np.array([-u[1], u[0]]); a = (x - C[0]) * u[0] + (z - C[1]) * u[1]; b = (x - C[0]) * v[0] + (z - C[1]) * v[1]
    full = g.area / (L * W); one = np.ones_like(x); best = None
    cand = [('flat', [one], 1.0, 0)]
    if full > .8: cand += [('gable', [one, W / 2 - np.abs(b)], .85, W / 2), ('gableb', [one, L / 2 - np.abs(a)], .85, L / 2)]
    if full > .7 and g.area > 500: cand += [('barrel', [one, np.sqrt(np.clip(1 - (2 * b / W) ** 2, 0, 1))], .8, 1.0)]
    cand += [('hip', [one, np.minimum(d, k)], .85, min(k, d.max())) for k in (1.5, 2.5, 4.0, 30.0)]
    if g.area < 400: cand += [('shed', [one, a, b], .80, 0)]
    for nm, A, pen, ext in cand:
        A = np.stack(A, 1); w = np.ones(len(x), bool)
        for _ in range(3):
            p = np.linalg.lstsq(A[w], y[w], rcond=None)[0]; r = np.abs(A @ p - y); w = r <= max(np.percentile(r, 80), .1)
        if nm not in ('flat', 'shed') and (p[1] < .12 or p[1] * ext < .8): continue
        e = np.minimum(r, 3).mean() / pen
        if best is None or e < best[0]: best = (e, nm, p, ext, float(np.minimum(r, 3).mean()))
    _, nm, p, ext, e = best; out.update(kind=nm, e=float(p[0]), err=e, top=float(np.percentile(y, 97)), med=float(np.median(y)))
    if nm in ('gable', 'gableb', 'hip', 'barrel'): out.update(rise=float(p[1] * ext), ext=float(ext))
    if nm == 'shed': out.update(pl=[float(p[0] - (C @ u) * p[1] - (C @ v) * p[2]), *(p[1] * u + p[2] * v).tolist()])
    if e > .6 and nm in ('flat', 'shed', 'hip') and g.area > 38:      # comble brisé, croupes, lucarnes : égout au bord, faîte au percentile haut
        s = y[d < 1.9]; lo, hi = float(np.percentile(s if len(s) > 5 else y, 30)), float(np.percentile(y, 88))
        if hi - lo > 1.3 and lo > 2: out.pop('pl', None); out.update(kind='mans', e=lo, rise=min(hi - lo, 7.0), ext=2.2)
    out.update(plat(g, h, X, Z, out))
    if out.get('sur_plat'): e = out['err'] = min(e, .74) if g.area < 400 else e
    if cut and (g.area > 90 and e > .75 or g.area > 900 and e > .5):
        t = split(g)
        if t: out['parts'] = t
    return out
def trees():
    V = np.load(D + 'ndvi.npy'); B = R.buildings(); Bt = shapely.STRtree([b[0] for b in B]); res = []; n = M.shape[0]; S = 2200
    for j in range(0, n, S):
        for i in range(0, n, S):
            p = 30; a, b, c, d = max(j - p, 0), min(j + S + p, n), max(i - p, 0), min(i + S + p, n)
            h = np.array(M[a:b, c:d]).astype(np.float32) / 100; g = gaussian_filter(h, 1.6); v = np.array(V[a // 2:(b + 1) // 2, c // 2:(d + 1) // 2]).repeat(2, 0).repeat(2, 1)[:h.shape[0], :h.shape[1]]
            pk = (g > 2.6) & (h < 38) & (v > 138) & ((g == maximum_filter(g, 9)) & (g < 9) | (g == maximum_filter(g, 15)))
            J, I = np.nonzero(pk); k = (J + a >= j) & (J + a < j + S) & (I + c >= i) & (I + c < i + S); J, I = J[k], I[k]
            res.append(np.stack([(I + c + .5) * .5 - HALF, (J + a + .5) * .5 - HALF, maximum_filter(h, 5)[J, I]], 1))
    t = np.vstack(res); t = t[np.argsort(-t[:, 2])]; q = Bt.query(shapely.points(t[:, 0], t[:, 1]), 'dwithin', .4)[0]; k = np.ones(len(t), bool); k[q] = False; t = t[k]
    T = cKDTree(t[:, :2]); k = np.ones(len(t), bool)
    for i, nb in enumerate(T.query_ball_point(t[:, :2], np.clip(t[:, 2] * .36, 3.0, 7.0))):
        if k[i]: k[[x for x in nb if x > i]] = False
    t = t[k]; np.save(D + 'arbres.npy', t.astype(np.float32)); print('arbres', len(t), np.percentile(t[:, 2], [5, 50, 95]))
def bdnb():
    """Fiche BDNB (année, matériaux, niveaux, usage) de l'emprise qui recouvre le mieux chaque bâtiment."""
    import pyarrow.parquet as pq
    B = R.buildings(); P = []; K = []
    for x in pq.read_table(R.D + '/bdnb51.parquet').to_pylist():
        g = shapely.from_wkt(x['geom_text_4326']) if x['geom_text_4326'] else None
        if g is not None and 3.965 < g.bounds[0] < 4.103 and 49.209 < g.bounds[1] < 49.298: P.append(shapely.make_valid(R.geo(shapely.to_wkb(g)))); K.append(x)
    G = np.array([b[0] for b in B]); q = shapely.STRtree(P).query(G, 'intersects'); a = shapely.area(shapely.intersection(G[q[0]], np.array(P)[q[1]])); best = {}
    for i, j, v in zip(*q, a):
        if v > best.get(i, (0, 0))[0]: best[i] = (v, j)
    inf = [None] * len(B)
    for i, (v, j) in best.items():
        if v > .3 * min(G[i].area, P[j].area): inf[i] = {k: K[j][k] for k in ('hauteur', 'nb_niveau', 'annee_construction', 'usage_niveau_1_txt', 'mat_mur_txt', 'mat_toit_txt', 'nb_log')}
    pickle.dump(inf, open(D + 'bdnb.pkl', 'wb')); print('fiches BDNB', sum(x is not None for x in inf))
FANTOMES = [(-738, 532)]      # ouvrages démolis depuis le vol laser, constatés sur la photo aérienne : viaduc du port et ses quatre rampes
def fantomes():
    """Efface du relevé laser les ouvrages qui n'existent plus : la crête étroite qui passe par le point est remplacée par le terrain alentour."""
    import os, shutil
    from scipy.ndimage import grey_opening, label, binary_dilation
    if not os.path.exists(D + 'mnt_vol.npy'): shutil.copy(D + 'mnt.npy', D + 'mnt_vol.npy')
    g = np.load(D + 'mnt_vol.npy'); q = gaussian_filter(g, .7); o = grey_opening(q[::2, ::2], (17, 17)); L, _ = label(q - np.repeat(np.repeat(o, 2, 0), 2, 1) > 1.2); H_ = np.load(D + 'mnh.npy', mmap_mode='r+')
    for x, z in FANTOMES:
        j, i = int((x + HALF) / 2), int((z + HALF) / 2); w = L[i - 6:i + 7, j - 6:j + 7]; m = binary_dilation(L == np.bincount(w[w > 0]).argmax(), iterations=4); a, b = np.nonzero(m); A = slice(a.min() - 8, a.max() + 9), slice(b.min() - 8, b.max() + 9); m = m[A]; t = g[A].copy(); t[m] = np.median(t[~m])
        for _ in range(6000):
            n = (np.roll(t, 1, 0) + np.roll(t, -1, 0) + np.roll(t, 1, 1) + np.roll(t, -1, 1)) / 4; t[m] = n[m]
        g[A] = t; k = H_.shape[0] // g.shape[0]; v = H_[A[0].start * k:A[0].stop * k, A[1].start * k:A[1].stop * k]; v[np.repeat(np.repeat(m, k, 0), k, 1)] = 0; print('ouvrage effacé', x, z, int(m.sum() * 4), 'm²')
    np.save(D + 'mnt.npy', g); H_.flush()
def main():
    what = sys.argv[2:] or ['fantomes', 'relief', 'arbres', 'bati', 'bdnb']
    if 'fantomes' in what: fantomes()
    if 'relief' in what:
        g = np.load(D + 'mnt.npy'); s = gaussian_filter(g, 7.0); e = gaussian_filter(g, 1.3) - s; s = gaussian_filter(s + np.sign(e) * np.maximum(np.abs(e) - .22, 0), 1.0);      # lisse là où c'est plat, précis sur les talus, les quais et les tranchées
        lin = np.arange(R.RX) * R.RS + R.RX0; c = np.clip((lin + HALF) / 2 - .5, 0, 4399); from scipy.ndimage import map_coordinates
        x, z = np.meshgrid(c, c); np.save(D + 'relief.npy', map_coordinates(s, [z, x], order=1)); v = np.load(D + 'ndvi.npy').astype(np.float32); v = gaussian_filter(v, 1.0)[::2, ::2]; np.save(D + 'vert.npy', np.clip(v, 0, 255).astype(np.uint8)); print('relief ok')
    if 'arbres' in what: trees()
    if 'bdnb' in what: bdnb()
    if 'bati' in what:
        B = R.buildings(); out = [None] * len(B)
        with Pool(4) as p:
            for n, (i, r) in enumerate(p.imap_unordered(fit, [(i, b[0]) for i, b in enumerate(B)], 64)):
                out[i] = r
                if n % 5000 == 0: print(n, flush=True)
        pickle.dump(out, open(D + 'bati.pkl', 'wb'))
        import collections; print(len(out), collections.Counter(r.get('kind', 'rien') for r in out), 'composés', sum('parts' in r for r in out), 'volumes', sum(len(r['parts']) for r in out if 'parts' in r), 'err', collections.Counter(r.get('err') for r in out if isinstance(r.get('err'), str)).most_common(3), 'ecart median', np.median([r['err'] for r in out if 'kind' in r]))
if __name__ == '__main__': main()
