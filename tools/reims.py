"""Fabrique assets/reims/ville.bin : la ville de Reims à partir d'OpenStreetMap (diffusé par Overture Maps) et du relief SRTM.
Sources (parquet Overture et hgt) dans le dossier donné en argument. Repère : x vers l'est, z vers le sud, en mètres depuis la cathédrale.
Dépendances : pyarrow shapely numpy scipy zstandard. Données dérivées sous licence ODbL."""
import sys, gzip, json, struct, math, zlib
from multiprocessing import Pool
import numpy as np, shapely, zstandard
import pyarrow.parquet as pq
from shapely import STRtree, Point, LineString, Polygon, box
from scipy.ndimage import gaussian_filter, map_coordinates
D = sys.argv[1] if len(sys.argv) > 1 else '/tmp/reims'
LON, LAT = 4.0341, 49.2539
KX, KY = 111320 * math.cos(math.radians(LAT)), 111200.0
T = 200.0; NX = 44; NZ = 44; X0 = -T * NX / 2; Z0 = -T * NZ / 2; CELL = 20.0; KERB = 0.11
RS = 25.0; RX = 361; RX0 = -4500.0          # grille de relief
def geo(b):
    g = shapely.from_wkb(b)
    return shapely.transform(g, lambda a: np.stack([(a[:, 0] - LON) * KX, -(a[:, 1] - LAT) * KY], 1))
def load(n): return pq.read_table(f'{D}/{n}.parquet').to_pylist()
def rnd(s): return (zlib.crc32(s.encode()) % 100003) / 100003.0

# --- relief : SRTM lissé, sinon les toits et les arbres du relevé feraient des bosses dans les rues
def relief():
    q = {}
    for k, f in ((3, 'e3.gz'), (4, 'e4.gz')):
        a = np.frombuffer(gzip.open(f'{D}/{f}').read(), '>i2').astype(float); n = int(math.sqrt(a.size)); q[k] = a.reshape(n, n)
    n = q[3].shape[0]
    a = np.concatenate([q[3][:, :-1], q[4]], 1)
    lin = np.arange(RX) * RS + RX0
    x, z = np.meshgrid(lin, lin)
    lon = LON + x / KX; lat = LAT - z / KY
    a = gaussian_filter(a, (2.6, 2.6 / math.cos(math.radians(LAT))) if n > 2000 else 1.2)
    return map_coordinates(a, [(50 - lat) * (n - 1), (lon - 3) * (n - 1)], order=1)
H = relief(); BASE = float(H[RX // 2, RX // 2]); H = (H - BASE).astype(np.float32)
def hgt(x, z):
    """B-spline quadratique, la même que sim/relief.gd."""
    u = np.clip((np.asarray(x) - RX0) / RS, 1, RX - 2.001); v = np.clip((np.asarray(z) - RX0) / RS, 1, RX - 2.001)
    i = np.clip((u + .5).astype(int), 1, RX - 2); j = np.clip((v + .5).astype(int), 1, RX - 2); a = u - i; b = v - j
    w = lambda t: (.5 * (.5 - t) ** 2, .75 - t * t, .5 * (.5 + t) ** 2)
    A, B = w(a), w(b)
    return sum(B[q] * sum(A[p] * H[j + q - 1, i + p - 1] for p in range(3)) for q in range(3))

# --- rues
WID = {'motorway': 8.5, 'trunk': 8, 'primary': 8, 'secondary': 7, 'tertiary': 6.5, 'unclassified': 5.6, 'residential': 5.4, 'living_street': 4.6, 'service': 3.4, 'pedestrian': 5.0, 'track': 3.0}
ONE = {'motorway': 7.6, 'trunk': 7, 'primary': 6.6, 'secondary': 6.2, 'tertiary': 4.8, 'unclassified': 4.2, 'residential': 4.0, 'living_street': 3.8, 'service': 3.2}
SPD = {'motorway': 90, 'trunk': 70, 'primary': 50, 'secondary': 50, 'tertiary': 50, 'unclassified': 50, 'residential': 30, 'living_street': 20, 'service': 20, 'pedestrian': 20, 'track': 30}
CID = {k: i for i, k in enumerate(WID)}
WALK = {'motorway': 0, 'trunk': 0, 'primary': 2.6, 'secondary': 2.4, 'tertiary': 2.1, 'unclassified': 1.8, 'residential': 1.7, 'living_street': 1.2, 'service': 0, 'pedestrian': 0, 'track': 0}
def roads(blds):
    tree = STRtree(blds)
    nodes, nid, edges, names, nix, paths, rails = [], {}, [], [''], {'': 0}, [], []
    for s in load('segment'):
        c = s['class']; g = geo(s['geometry'])
        fl = [f for r in s['road_flags'] or [] for f in r['values']]
        lv = [r['value'] for r in s['level_rules'] or []]
        if s['subtype'] == 'rail':
            if c in ('standard_gauge', 'tram') and not any(l < 0 for l in lv): rails.append((c, g))
            continue
        if any(l < 0 for l in lv) or 'is_under_construction' in fl: continue
        if c in ('footway', 'cycleway', 'path', 'steps', 'bridleway'):
            if s['subclass'] != 'crosswalk': paths.append(g)
            continue
        if c not in WID: continue
        fwd = bwd = True
        for r in s['access_restrictions'] or []:
            w = r['when'] or {}
            if r['access_type'] == 'denied' and w.get('heading') and not w.get('mode') and not w.get('using') and not w.get('vehicle'):
                if w['heading'] == 'backward': bwd = False
                else: fwd = False
        if not fwd and not bwd: fwd = bwd = True
        sp = [r for r in s['speed_limits'] or [] if r['max_speed'] and not r['when']]
        nm = (s['names'] or {}).get('primary') or ''
        if nm not in nix: nix[nm] = len(names); names.append(nm)
        co = np.array(g.coords); cum = np.r_[0, np.cumsum(np.hypot(*np.diff(co, axis=0).T))]; L = cum[-1]
        if L < 0.5: continue
        cs = sorted(((k['at'], k['connector_id']) for k in s['connectors']), key=lambda q: q[0])
        for (t0, a), (t1, b) in zip(cs, cs[1:]):
            if (t1 - t0) * L < 0.3: continue
            at = lambda t: np.array([np.interp(t * L, cum, co[:, 0]), np.interp(t * L, cum, co[:, 1])])
            m = (cum > t0 * L + .05) & (cum < t1 * L - .05)
            p = np.vstack([at(t0), co[m], at(t1)])
            if not bwd and not fwd: pass
            one = 0 if fwd and bwd else 1
            if not fwd: p = p[::-1]; a, b = b, a
            for k, q in ((a, p[0]), (b, p[-1])):
                if k not in nid: nid[k] = len(nodes); nodes.append(q)
            w = (ONE if one and c in ONE else WID)[c]
            if 'is_link' in fl: w = min(w, 4.5)
            ln = LineString(p)
            if c not in ('motorway', 'trunk'):
                near = tree.query(ln, 'dwithin', w / 2 + 1.2)
                if len(near):
                    dm = min(ln.distance(blds[i]) for i in near)
                    if dm > 0: w = max(2.9, min(w, 2 * (dm - .7)))
                    else: w = min(w, 3.4)
            mid = (t0 + t1) / 2; v = SPD[c]
            for r in sp:
                bt = r['between'] or [0, 1]
                if bt[0] <= mid <= bt[1]: v = r['max_speed']['value']
            edges.append((nid[a], nid[b], one, int(v), CID[c], w, nix[nm], p, c))
    return nodes, edges, names, paths, rails

# --- bâtiments
def buildings():
    out = []
    for x in load('building') + [dict(p, part=1, num_floors=p.get('num_floors'), **{'class': 'part'}) for p in load('building_part')]:
        g = geo(x['geometry'])
        if x.get('is_underground') or x.get('has_parts'): continue
        for g in getattr(g, 'geoms', [g]):
            g = shapely.make_valid(g.simplify(.12))
            if g.geom_type != 'Polygon' or g.area < 7: continue
            x0, z0 = g.centroid.coords[0]
            if abs(x0) > -X0 - 30 or abs(z0) > -Z0 - 30: continue
            out.append((shapely.orient_polygons(g), x['id'], x['class'], x['subtype'] if not x.get('part') else 'part', x['height'], x['num_floors'], x['roof_shape'], x['roof_height'], x['min_height'] or 0, (x['names'] or {}).get('primary') or ''))
    return out
def dress(B, shops, R, rtree):
    """Hauteur, style, toit : relevés quand OSM les donne, sinon estimés selon l'usage, la surface et la densité du quartier."""
    geoms = [b[0] for b in B]; tr = STRtree(geoms); area = np.array([g.area for g in geoms])
    cen = np.array([g.centroid.coords[0] for g in geoms])
    pts = STRtree([Point(p) for p in cen]); shop = set()
    if len(shops):
        q = tr.query(shops, 'dwithin', 3.0)
        shop = set(q[1].tolist())
    out = []
    near = pts.query([Point(p) for p in cen], 'dwithin', 90.0); cov = np.zeros(len(B)); np.add.at(cov, near[0], area[near[1]]); cov /= math.pi * 90 ** 2
    for i, (g, id, cl, sub, h, nf, rs, rh, mh, nm) in enumerate(B):
        r = rnd(id); a = area[i]; d = math.hypot(*cen[i]); rel = cl in ('cathedral', 'church', 'chapel') or 'Basilique' in nm or sub == 'part' and d < 95
        mono = any(k in nm for k in ('Opéra de', 'Hôtel de Ville', 'Palais du Tau', 'Porte de Mars', 'Carnegie', 'Musée'))
        if sub == 'part' and d < 95 and h:
            if h == 21 and a < 40: continue                 # porche nord : repris dans la façade sculptée
            west = a > 450 and h == 42                      # façade occidentale : sculptée à part, voir facade()
            out.append((g, 14 if west else 5, max(round((h - mh) / 15), 1), h, 0, 1 if (rh or 0) > 0 or rs else 0, rh or (4 if rs else 0), mh, r, 2)); continue
        if rel: H_ = h or (22 if 'Basilique' in nm else (17 if a > 500 else 9)); st, n = 5, max(round(H_ / 11), 1)
        elif cl in ('garage', 'garages', 'shed', 'shelter', 'roof', 'service', 'carport') or a < 34 and not nf: st, n, H_ = 6, 1, h or 2.5 + r * .5
        elif cl in ('industrial', 'warehouse', 'hangar', 'retail', 'supermarket', 'greenhouse', 'sports_centre') and d > 900 or a > 1500 and d > 1300 and cl not in ('apartments', 'school', 'university', 'hospital', 'residential', 'dormitory') and not nf: st, n, H_ = 4, 1, h or 5.5 + min(a / 1500, 3.5) + r
        else:
            if nf: n = int(nf)
            elif h: n = max(1, round(h / 3.0))
            elif mono: n = 3
            elif cl in ('house', 'detached', 'semidetached_house'): n = 1 + (r > .25)
            elif cl in ('apartments', 'dormitory'): n = 5 + int(r * 3) if a > 260 and d > 900 else 4
            else:
                q = cov[i] + (r - .5) * .1
                n = 5 if q > .52 else 4 if q > .42 else 3 if q > .30 else 2
                if d > 1500: n = min(n, 2 if a < 220 else 3)
                if a < 60: n = min(n, 2)
            st = 1 if mono or d < 1000 and (r > .22 or n > 3 and n < 6) else 3 if n >= 5 or cl in ('school', 'university', 'hospital', 'office') else 2 if r < .42 else 0
            if n >= 8: st = 3
            H_ = h or n * (3.3 if st == 1 else 2.85) + .5
        n = max(n, 1)
        fr = 0
        if st == 6: rk = 0
        elif st in (3, 4) or rs == 'flat' or H_ > 22: rk = 0
        elif st == 5: rk, fr = 1, rh or 5
        else: rk, fr = 1, rh or 0
        roof = 2 if rk == 0 and st != 4 else 3 if st == 4 else 1 if st in (1, 5) or r > .62 else 0
        if 'Porte de Mars' in nm: st = 18                   # arc romain : sculpté à part, voir gate()
        elif not nm and h and abs(h - 6.156) < .01 and math.hypot(cen[i][0] + 295, cen[i][1] + 736) < 3: continue   # doublon détecté par image au pied de l'arc
        out.append((g, st, n, H_, int(i in shop and st < 4 and not mono), rk, fr, mh, r, roof))
    return out

def quad(V, I, p, uv, uv2):
    b = len(V[0]); V[0].extend(p); V[1].extend(uv); V[2].extend([uv2] * 4); I.extend((b, b + 1, b + 2, b, b + 2, b + 3))
def rings(g): return [np.array(g.exterior.coords)] + [np.array(r.coords) for r in g.interiors]
def obb(g):
    q = shapely.minimum_rotated_rectangle(g)
    if q.geom_type != 'Polygon': return None
    c = np.array(q.exterior.coords)[:4]
    if np.hypot(*(c[1] - c[0])) < np.hypot(*(c[2] - c[1])): c = np.roll(c, -1, 0)
    return c
def mesh(b, road, V, I, W):
    """Murs en unités de travée et d'étage (le motif des fenêtres tombe toujours juste), toit à deux pans ou brisé."""
    g, st, n, h, shop, rk, rh, mh, r, roof = b
    c = g.centroid; y0 = float(hgt(c.x, c.y)); fh = (h - (mh if mh > 2 else 0)) / max(n, 1); top = y0 + h
    if rh and st == 5: top = y0 + max(h - rh, 1.0)
    low = y0 + mh if mh > 0 else y0 - 2.5
    uv2 = (st + r * .9, n + (.5 if shop else 0))
    rr = (10 + roof + r * .9, 0)
    par = .5 if rk == 0 and st not in (6, 4) else 0
    for R in rings(g):
        for a, q in zip(R[:-1], R[1:]):
            L = math.hypot(*(q - a))
            if L < .02: continue
            bay = max(1, round(L / {1: 2.3, 3: 2.9, 4: 6.0, 5: 5.0}.get(st, 2.7)))
            u0, u1 = (0, bay) if L > 1.5 else (.02, .06)
            T_ = top + par
            if mh > 2: y0 = low
            quad(V, I, [(a[0], low, a[1]), (q[0], low, q[1]), (q[0], T_, q[1]), (a[0], T_, a[1])], [(u0, (low - y0) / fh), (u1, (low - y0) / fh), (u1, (T_ - y0) / fh), (u0, (T_ - y0) / fh)], uv2)
            if mh < 2: W.append((a[0], a[1], q[0], q[1]))
    def tri(ps, uv, k):
        a, b_, c_ = (np.array(p) for p in ps)
        if np.cross(b_ - a, c_ - a)[1] < 0 and k[0] >= 10: ps = ps[::-1]; uv = uv[::-1]
        s = len(V[0]); V[0].extend(ps); V[1].extend(uv); V[2].extend([k] * 3); I.extend((s, s + 1, s + 2))
    if rk:
        O = obb(g)
        if O is not None and not g.interiors and g.area / max(shapely.Polygon(O).area, 1) > (.86 if g.area < 400 else .95):
            if st != 5 and road is not None and np.hypot(*(O[1] - O[0])) < 1.9 * np.hypot(*(O[2] - O[1])):
                # maison de ville : faîtage parallèle à la rue
                p = road.interpolate(road.project(c)); e = road.interpolate(min(road.project(c) + 2, road.length)); s = road.interpolate(max(road.project(c) - 2, 0))
                dr = np.array([e.x - s.x, e.y - s.y])
                if p.distance(c) < 30 and abs(dr @ (O[1] - O[0])) / np.hypot(*(O[1] - O[0])) < abs(dr @ (O[2] - O[1])) / np.hypot(*(O[2] - O[1])): O = np.roll(O, -1, 0)
            wd = np.hypot(*(O[2] - O[1])); ln = np.hypot(*(O[1] - O[0]))
            up = rh or min(wd * .5 * (.85 if roof == 1 else .68), 4.6)
            k = 0 if st != 5 or ln > wd * 1.35 else .5            # clochers et pinacles : pyramide
            A, B_ = (O[1] + O[2]) / 2, (O[3] + O[0]) / 2
            m = (A + B_) / 2; A = A + (m - A) * 2 * k; B_ = B_ + (m - B_) * 2 * k
            P = lambda q, y: (q[0], y, q[1]); sl = math.hypot(wd / 2, up)
            for p0, p1, q1, q0 in ((O[0], O[1], A, B_), (O[2], O[3], B_, A)):
                tri([P(p0, top), P(p1, top), P(q1, top + up)], [(0, 0), (ln, 0), (ln, sl)], rr); tri([P(p0, top), P(q1, top + up), P(q0, top + up)], [(0, 0), (ln, sl), (0, sl)], rr)
            for p0, p1, q in ((O[1], O[2], A), (O[3], O[0], B_)):
                if k: tri([P(p0, top), P(p1, top), P(q, top + up)], [(0, 0), (wd, 0), (wd / 2, sl)], rr)
                else:
                    tri([P(p0, top), P(p1, top), P(q, top + up)], [(.02, n), (.04, n), (.03, n + .4)], uv2); s = I[-3:]; I.extend(s[::-1])
            return
        ins = 2.2 if h > 8 else 1.6
        up = rh or (3.0 if roof == 1 else 1.7)
        q = g.buffer(-ins, join_style='mitre')
        if not q.is_empty and q.area > 4:
            ring = g.difference(q)
            for t in shapely.constrained_delaunay_triangles(ring).geoms:
                cc = np.array(t.exterior.coords)[:3]; dd = shapely.distance(shapely.points(cc), g.boundary)
                tri([(x, top + (up if d_ > .5 else 0), z) for (x, z), d_ in zip(cc, dd)], [(x, z) for x, z in cc], rr)
            for t in shapely.constrained_delaunay_triangles(q).geoms:
                cc = np.array(t.exterior.coords)[:3]; tri([(x, top + up, z) for x, z in cc], [(x, z) for x, z in cc], (12 + r * .9, 0))
            return
    for t in shapely.constrained_delaunay_triangles(g).geoms:
        cc = np.array(t.exterior.coords)[:3]; tri([(x, top, z) for x, z in cc], [(x, z) for x, z in cc], rr if not rk else (12 + r * .9, 0))

def facade(V, I):
    """Façade occidentale de la cathédrale : trois portails à voussures, grande rose, galerie des rois."""
    A, B = np.array([-89.1, 31.9]), np.array([-69.0, 65.2]); u = (B - A) / np.hypot(*(B - A)); o = np.array([u[1], -u[0]]) ; o = o if o[0] < 0 else -o
    C = (A + B) / 2; y0 = float(hgt(*C))
    P = lambda s, y, d: (*(C + u * s + o * d)[:1], y0 + y, *(C + u * s + o * d)[1:])
    ST_, ROSE, KING, DOOR = (14.4, 1), (15.0, 1), (16.4, 1), (17.4, 1)
    def fan(ps, uv, k):
        b = len(V[0]); V[0].extend(ps); V[1].extend(uv); V[2].extend([k] * len(ps))
        for i in range(1, len(ps) - 1): I.extend((b, b + i, b + i + 1))
    def arch(w, h, n=9):
        """Arc brisé : montants droits puis deux arcs de cercle."""
        y1 = h - w * 1.5; R = 1.75 * w / 1.0; pts = [(-w, 0), (-w, y1)]
        for i in range(1, n): t = i / n; pts.append((-w * (1 - t ** 1.7), y1 + (h - y1) * math.sin(t * math.pi / 2) ** .92))
        pts.append((0, h)); return pts + [(-x, y) for x, y in pts[-2::-1]]
    def ring(p, q, d0, d1, s):
        for i in range(len(p) - 1):
            a, b, c, e = p[i], p[i + 1], q[i + 1], q[i]
            fan([P(s + a[0], a[1], d0), P(s + b[0], b[1], d0), P(s + c[0], c[1], d1), P(s + e[0], e[1], d1)], [a, b, c, e], ST_)
    for s, w, h, g in ((0, 5.6, 16.5, 21.5), (-12.6, 4.6, 13.5, 17.5), (12.6, 4.6, 13.5, 17.5)):
        n = 6; pr = [arch(w * (1 - .075 * i), h - w * .075 * i * 1.5) for i in range(n + 1)]
        # gâble : du contour de l'arc au pignon
        out = []
        W = w + 1.3
        for x, y in pr[0]: out.append((x / w * W, y if y < h * .62 else h * .62 + (g - h * .62) * (1 - abs(x / w)) if abs(x) < w else y))
        ring(pr[0], out, 3.4, 3.4, s)
        for i in range(len(out) - 1): a, b = out[i], out[i + 1]; fan([P(s + a[0], a[1], 3.4), P(s + b[0], b[1], 3.4), P(s + b[0], b[1], 0), P(s + a[0], a[1], 0)], [(0, a[1]), (0, b[1]), (3, b[1]), (3, a[1])], ST_)
        ring(out, [(x * .93, y - (.5 if y > h * .62 else 0)) for x, y in out], 3.9, 3.75, s); ring([(x * .93, y - (.5 if y > h * .62 else 0)) for x, y in out], [(x * .93, y - (.5 if y > h * .62 else 0)) for x, y in out], 3.75, 3.4, s)
        for i in range(n):
            d0, d1 = 3.4 - i * .53, 3.4 - (i + 1) * .53
            ring(pr[i], pr[i], d0, d1 + .12, s); ring(pr[i], pr[i + 1], d1 + .12, d1, s)
        q = pr[n]; ww = q[-1][0]; fan([P(s, 0, .22)] + [P(s + x, y, .22) for x, y in q], [(0, 0)] + [(x / ww, y / 5.2) for x, y in q], DOOR)
    for y, r, d in ((30.2, 6.1, .35),):
        n = 48; c = [(math.cos(i / n * math.tau), math.sin(i / n * math.tau)) for i in range(n + 1)]
        fan([P(0, y, d)] + [P(a * r, y + b * r, d) for a, b in c], [(0, 0)] + c, ROSE)
        for r0, r1, d0, d1 in ((r, r + .5, d, 1.1), (r + .5, r + 1.0, 1.1, 1.1), (r + 1.0, r + 1.0, 1.1, 0)):
            ring([(a * r0, y + b * r0) for a, b in c], [(a * r1, y + b * r1) for a, b in c], d0, d1, 0)
    for s in (-13.2, 13.2):          # baies hautes des tours, de part et d'autre de la rose
        for e in (-2.2, 2.2):
            q = [(x, y + 22.5) for x, y in arch(1.75, 14)]; q1 = [(x * 1.25, y + (.6 if y > 24 else 0)) for x, y in q]
            fan([P(s + e, 22.5, .06)] + [P(s + e + x, y, .06) for x, y in q], [(.5, .3)] + [(.5 + x / 1.75 * .24, .26 + (y - 22.5) / 14 * .55) for x, y in q], (5.3, 1)); ring(q, q1, .06, .7, s + e); ring(q1, q1, .7, 0, s + e)
    for y1, y2, hw in ((38.0, 42.3, 19.4), (18.6, 20.2, 19.4)):
        fan([P(-hw, y1, .9), P(hw, y1, .9), P(hw, y2, .9), P(-hw, y2, .9)], [(0, 0), (hw * 2 / 1.25, 0), (hw * 2 / 1.25, 1), (0, 1)], KING if y1 > 30 else ST_)
        for y in (y1, y2): fan([P(-hw, y, 0), P(hw, y, 0), P(hw, y, .9), P(-hw, y, .9)], [(0, 0), (9, 0), (9, 1), (0, 1)], ST_)
    for s in (-19.0, -6.9, 6.9, 19.0):    # contreforts entre les portails, coiffés d'un pinacle
        for w, y1, y2, d in ((1.1, 0, 24, 3.2), (.8, 24, 37.6, 1.8)):
            for a, b in (((-w, d), (w, d)), ((w, d), (w, 0)), ((-w, 0), (-w, d))): fan([P(s + a[0], y1, a[1]), P(s + b[0], y1, b[1]), P(s + b[0], y2, b[1]), P(s + a[0], y2, a[1])], [(0, y1), (2, y1), (2, y2), (0, y2)], ST_)
            for a, b in (((-w, d), (w, d)), ((w, d), (w, 0)), ((-w, 0), (-w, d))): fan([P(s + a[0], y2, a[1]), P(s + b[0], y2, b[1]), P(s, y2 + 5, .5)], [(0, 0), (2, 0), (1, 5)], ST_)

def gate(g, V, I, W):
    """Porte de Mars : arc romain du IIIe siècle, trois baies en plein cintre, huit demi-colonnes par face, entablement."""
    O = obb(g); C = O.mean(0); L = np.hypot(*(O[1] - O[0])); D_ = np.hypot(*(O[2] - O[1])) / 2; u = (O[1] - O[0]) / L; o = np.array([-u[1], u[0]]); L /= 2; y0 = float(hgt(*C)); H = 12.6
    k = (14.4, 1)
    def P(s, y, d): q = C + u * s + o * d; return (q[0], y0 + y, q[1])
    def fan(ps, uv):
        b = len(V[0]); V[0].extend(ps); V[1].extend(uv); V[2].extend([k] * len(ps))
        for i in range(1, len(ps) - 1): I.extend((b, b + i, b + i + 1))
    def cube(a, b, y1, y2, d):      # bloc ceinturant les deux faces
        for e in (-d, d): fan([P(a, y1, e), P(b, y1, e), P(b, y2, e), P(a, y2, e)], [(a, y1), (b, y1), (b, y2), (a, y2)])
        for s in (a, b): fan([P(s, y1, -d), P(s, y1, d), P(s, y2, d), P(s, y2, -d)], [(-d, y1), (d, y1), (d, y2), (-d, y2)])
        for y in (y1, y2): fan([P(a, y, -d), P(b, y, -d), P(b, y, d), P(a, y, d)], [(a, -d), (b, -d), (b, d), (a, d)])
    holes = []
    for s, w, h in ((-9.4, 2.0, 8.6), (0, 2.5, 9.0), (9.4, 2.0, 8.6)):
        a = [(s - w, -1.5), (s - w, h - w)] + [(s - w * math.cos(t), h - w + w * math.sin(t)) for t in np.linspace(0, math.pi, 17)[1:-1]] + [(s + w, h - w), (s + w, -1.5)]
        holes.append(Polygon(a)); t = 0
        for p, q in zip(a[:-1], a[1:]):
            l = math.hypot(q[0] - p[0], q[1] - p[1]); fan([P(*p, -D_), P(*q, -D_), P(*q, D_), P(*p, D_)], [(0, t), (0, t + l), (2 * D_, t + l), (2 * D_, t)]); t += l
        for e in (-1, 1):           # archivolte en saillie
            c = a[1:-1]; c2 = [(s + (x - s) * (1 + .5 / w), y if i in (0, len(c) - 1) else h - w + (y - h + w) * (1 + .5 / w)) for i, (x, y) in enumerate(c)]
            for p, q, p2, q2 in zip(c[:-1], c[1:], c2[:-1], c2[1:]):
                f = e * (D_ + .18); fan([P(*p, f), P(*q, f), P(*q2, f), P(*p2, f)], [p, q, q2, p2]); fan([P(*p2, f), P(*q2, f), P(*q2, e * D_), P(*p2, e * D_)], [p2, q2, q2, p2])
    for t in shapely.constrained_delaunay_triangles(box(-L, -1.5, L, H).difference(shapely.union_all(holes))).geoms:
        c = list(t.exterior.coords)[:3]
        for e in (-D_, D_): fan([P(x, y, e) for x, y in c], c)
    for s in (-L, L): fan([P(s, -1.5, -D_), P(s, -1.5, D_), P(s, H, D_), P(s, H, -D_)], [(-D_, -1.5), (D_, -1.5), (D_, H), (-D_, H)])
    fan([P(-L, H, -D_), P(L, H, -D_), P(L, H, D_), P(-L, H, D_)], [(-L, -D_), (L, -D_), (L, D_), (-L, D_)])
    cube(-L - .25, L + .25, 9.9, 10.5, D_ + .75); cube(-L - .45, L + .45, 11.5, 12.0, D_ + .95)
    for s in (-14.6, -12.5, -6.3, -3.7, 3.7, 6.3, 12.5, 14.6):
        for e in (-1, 1):
            for (r0, ya), (r1, yb) in zip(((.62, -1.5), (.62, 1.3), (.50, 1.35), (.44, 8.9), (.66, 9.8)), ((.62, 1.3), (.50, 1.35), (.44, 8.9), (.66, 9.8), (.66, 9.9))):
                for i in range(8):
                    t0, t1 = math.pi * i / 8, math.pi * (i + 1) / 8
                    fan([P(s + r * math.cos(t), y, e * (D_ + r * math.sin(t))) for r, t, y in ((r0, t0, ya), (r0, t1, ya), (r1, t1, yb), (r1, t0, yb))], [(t0 * .5, ya), (t1 * .5, ya), (t1 * .5, yb), (t0 * .5, yb)])
    for a, b in zip(O, np.roll(O, -1, 0)): W.append((*a, *b))

# --- pavage d'une tuile
AS, SW, GR, PL, GV, BA, PK, WA, UR, FA, WH, ST, KE, SP = range(14)
def flat(gs): return shapely.union_all([g for g in gs if not g.is_empty]) if gs else Polygon()
def polys(g): return [p for p in shapely.get_parts(g) if p.geom_type == 'Polygon' and p.area > .02] if g.geom_type != 'Polygon' else ([g] if g.area > .02 else [])
G = {}
def tile(k):
    ix, iz = k; x0, z0 = X0 + ix * T, Z0 + iz * T; bx = box(x0, z0, x0 + T, z0 + T); big = bx.buffer(12)
    q = lambda n: [G[n][1][i] for i in G[n][0].query(big, 'intersects')]
    car = shapely.intersection(flat([g for g in q('car')]), bx)
    sub = lambda a, b: a.difference(b) if not a.is_empty else a
    taken = car; L = [(AS, car)]
    for c, n in ((PK, 'park'), (GV, 'trk'), (SW, 'walk'), (WA, 'water'), (BA, 'rail'), (PL, 'plaza'), (SP, 'pitch'), (SW, 'path'), (GR, 'grass'), (FA, 'farm')):
        g = sub(shapely.intersection(flat(q(n)), bx), taken)
        if g.is_empty: continue
        L.append((c, g)); taken = taken.union(g)
    # pied de façade : entre la rue et les immeubles, le trottoir va jusqu'au mur
    r_ = 6.0 if math.hypot(x0 + T / 2, z0 + T / 2) < 1500 else 2.2
    f_ = [b[0][0] for a_ in (-1, 0, 1) for c_ in (-1, 0, 1) for b in G['bld'].get((ix + a_, iz + c_), []) if b[0][0].distance(bx) < 8]
    if f_ and G['front']:
        g = sub(shapely.intersection(shapely.intersection(flat(q('front')).buffer(r_, quad_segs=2), flat(f_).buffer(r_, quad_segs=2)), bx), taken)
        if not g.is_empty: L.append((SW, g)); taken = taken.union(g)
    L.append((UR, bx.difference(taken)))
    P, C, I = [], [], []
    ras = np.full((400, 400), UR, np.uint8); rx, rz = np.meshgrid(x0 + .25 + np.arange(400) * .5, z0 + .25 + np.arange(400) * .5)
    lowp = []
    def add(tris, y, c):
        for t in tris:
            cc = np.array(t.exterior.coords)[:3]
            if (cc[1][0] - cc[0][0]) * (cc[2][1] - cc[0][1]) < (cc[1][1] - cc[0][1]) * (cc[2][0] - cc[0][0]): cc = cc[::-1]
            b = len(P); P.extend((x, y, z) for x, z in cc); C.extend([(c, 0)] * 3); I.extend((b, b + 1, b + 2))
    cells = [box(x0 + i * CELL, z0 + j * CELL, x0 + (i + 1) * CELL, z0 + (j + 1) * CELL) for i in range(int(T / CELL)) for j in range(int(T / CELL))]
    for c, g in L:
        low = c in (AS, PK, GV)
        if low: lowp.append(g)
        y = 0 if low else KERB if c != WA else -.9
        for p in polys(g):
            p = p.simplify(.04)
            if not p.is_valid: p = shapely.make_valid(p)
            shapely.prepare(p)
            for e in cells:
                if not p.intersects(e): continue
                if p.contains(e): add([Polygon([(e.bounds[0], e.bounds[1]), (e.bounds[2], e.bounds[1]), (e.bounds[2], e.bounds[3])]), Polygon([(e.bounds[0], e.bounds[1]), (e.bounds[2], e.bounds[3]), (e.bounds[0], e.bounds[3])])], y, c); continue
                for s in polys(p.intersection(e)): add(shapely.constrained_delaunay_triangles(s).geoms, y, c)
            if c != UR: ras[shapely.contains_xy(p, rx, rz)] = c
    # bordures de trottoir et murs de quai
    def skirt(g, y0_, y1_, c):
        for p in polys(g):
            for R in rings(p.simplify(.04)):
                R = shapely.get_coordinates(LineString(R).segmentize(CELL))
                for a, b in zip(R[:-1], R[1:]):
                    m = (a + b) / 2
                    if min(m[0] - x0, x0 + T - m[0], m[1] - z0, z0 + T - m[1]) < .01: continue
                    s = len(P); P.extend([(a[0], y0_, a[1]), (b[0], y0_, b[1]), (b[0], y1_, b[1]), (a[0], y1_, a[1])]); C.extend([(c, 0)] * 4); I.extend((s, s + 1, s + 2, s, s + 2, s + 3, s, s + 2, s + 1, s, s + 3, s + 2))
    low = flat(lowp)
    if not low.is_empty: skirt(low, 0, KERB, KE)
    w = [g for c, g in L if c == WA]
    if w: skirt(w[0], -.95, KERB, KE)
    # peinture : bandes rectangulaires
    for a, b, wd, c, y in G['paint'].get(k, []):
        d = np.array(b) - a; L_ = math.hypot(*d); n = np.array([-d[1], d[0]]) / max(L_, .01) * wd / 2
        m = max(1, math.ceil(L_ / 12))
        for i in range(m):
            p, q_ = np.array(a) + d * i / m, np.array(a) + d * (i + 1) / m
            s = len(P); P.extend([(*r_[:1], y, *r_[1:]) for r_ in (p - n, q_ - n, q_ + n, p + n)]); C.extend([(c, 0)] * 4); I.extend((s, s + 1, s + 2, s, s + 2, s + 3))
    P = np.array(P); P[:, 1] += hgt(P[:, 0], P[:, 2])
    V, J, W = ([], [], []), [], []
    for b, rd in G['bld'].get(k, []):
        if b[1] == 18: gate(b[0], V, J, W); continue
        mesh(b, rd, V, J, W)
        if b[1] == 14: facade(V, J)
    for ring, hh in G['fence'].get(k, []):
        for a, b in zip(ring[:-1], ring[1:]):
            y = [float(hgt(*a)), float(hgt(*b))]; st_ = 7 if hh < 1.3 else 9 if hh < 1.5 else 8; Lf = math.hypot(b[0] - a[0], b[1] - a[1])
            s = len(V[0]); quad(V, J, [(a[0], y[0] - .3, a[1]), (b[0], y[1] - .3, b[1]), (b[0], y[1] + hh, b[1]), (a[0], y[0] + hh, a[1])], [(0, 0), (Lf, 0), (Lf, hh), (0, hh)], (st_ + .5, 1)); t = J[-6:]; J += t[::-1]; W.append((*a, *b))
    org = np.array([x0 + T / 2, 0, z0 + T / 2])
    f = lambda a, w_: np.array(a, dtype=np.float64).reshape(-1, w_)
    qz = lambda a: (np.round((f(a, 3) - org) * 64) / 64).astype('<f4').tobytes()
    q2 = lambda a: (np.round(f(a, 2) * 256) / 256).astype('<f4').tobytes()
    pts = np.array(G['pts'].get(k, []), dtype='<f4').reshape(-1, 4); ww = np.array(W, dtype='<f4').reshape(-1, 4)
    raw = struct.pack('<6i', len(P), len(I), len(V[0]), len(J), len(ww), len(pts)) + qz(P) + q2(C) + np.array(I, '<i4').tobytes() + qz(V[0]) + q2(V[1]) + q2(V[2]) + np.array(J, '<i4').tobytes() + ww.tobytes() + pts.tobytes() + ras.tobytes()
    return k, len(raw), zstandard.ZstdCompressor(level=19).compress(raw), (len(P), len(V[0]), len(pts))

def main():
    B = buildings(); print('bâtiments', len(B))
    nodes, edges, names, paths, rails = roads([b[0] for b in B]); print('rues', len(edges), 'noeuds', len(nodes))
    lines = [LineString(e[7]) for e in edges]; drv = [i for i, e in enumerate(edges) if e[8] not in ('service', 'track')]
    et = STRtree(lines); dt = STRtree([lines[i] for i in drv])
    car = [l.buffer(e[5] / 2, quad_segs=3) for l, e in zip(lines, edges) if e[8] not in ('pedestrian', 'track')]
    walk = [l.buffer(e[5] / 2 + WALK[e[8]], quad_segs=3) for l, e in zip(lines, edges) if WALK[e[8]]]
    lay = {'car': car, 'walk': walk, 'trk': [l.buffer(e[5] / 2, quad_segs=2) for l, e in zip(lines, edges) if e[8] == 'track'],
        'path': [p.buffer(1.0, quad_segs=2) for p in paths], 'park': [], 'plaza': [l.buffer(e[5] / 2, quad_segs=3) for l, e in zip(lines, edges) if e[8] == 'pedestrian'],
        'rail': [g.buffer(2.0 if c != 'tram' else 1.4, cap_style='flat') for c, g in rails], 'water': [], 'grass': [], 'farm': [], 'pitch': []}
    pts, paint, fence = {}, {}, {}
    key = lambda p: (int((p[0] - X0) // T), int((p[1] - Z0) // T))
    ok = lambda k: 0 <= k[0] < NX and 0 <= k[1] < NZ
    def pt(t, x, z, a=0.0):
        if ok(key((x, z))): pts.setdefault(key((x, z)), []).append((t, x, z, a))
    def band(a, b, w, c=WH, y=.014):
        k = key(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2))
        if ok(k): paint.setdefault(k, []).append((np.array(a), np.array(b), w, c, y))
    cartree = STRtree(car); btree = STRtree([b[0] for b in B])
    free = lambda p, m=.5: not len(cartree.query(p, 'dwithin', m)) and not len(btree.query(p, 'dwithin', m))
    marks = {}
    for x in load('land_use') + load('water') + load('land'):
        g = geo(x['geometry']); c, s = x['class'], x['subtype']
        area = g.geom_type in ('Polygon', 'MultiPolygon')
        if s in ('river', 'canal', 'stream', 'water', 'pond', 'reservoir', 'human_made') and area: lay['water'].append(shapely.make_valid(g))
        elif c == 'tree':
            if free(g, .3): pt(5, g.x, g.y, 7.5 + rnd(x['id']) * 6)
        elif c == 'tree_row':
            for g in getattr(g, 'geoms', [g]):
                if g.geom_type == 'LineString':
                    for d in np.arange(3, g.length, 8.5): p = g.interpolate(d); pt(5, p.x, p.y, 8 + rnd(x['id'] + str(d)) * 4) if free(p, .4) else None
        elif area:
            g = shapely.make_valid(g)
            if c in ('grass', 'park', 'garden', 'flowerbed', 'village_green', 'cemetery', 'allotments', 'recreation_ground', 'wood', 'forest', 'scrub', 'grassland', 'greenfield', 'meadow', 'shrubbery', 'heath', 'golf_course', 'playground', 'wetland'): lay['grass'].append(g)
            elif c in ('farmland', 'vineyard', 'orchard'): lay['farm'].append(g)
            elif c in ('pedestrian', 'plaza', 'schoolyard'): lay['plaza'].append(g)
            elif c in ('pitch', 'track'): lay['pitch'].append(g)
            n = {'wood': 90, 'forest': 90, 'park': 420, 'cemetery': 700, 'scrub': 160, 'garden': 900, 'village_green': 420}.get(c)
            if n:
                x0, z0, x1, z1 = g.bounds; R = np.random.default_rng(zlib.crc32(x['id'].encode()))
                m = min(int((x1 - x0) * (z1 - z0) / n), 4000)
                q = R.uniform((x0, z0), (x1, z1), (m, 2))
                for p in q[shapely.contains_xy(g, q[:, 0], q[:, 1])]:
                    if free(Point(p), 2.0): pt(5, *p, 6.5 + R.random() * 8 if c != 'garden' else 4 + R.random() * 3)
    deg = {}
    for e in edges:
        if e[8] != 'service':
            for n in e[:2]: deg[n] = deg.get(n, 0) + 1
    jn = {n for n, d in deg.items() if d > 2}; jt = STRtree([Point(nodes[n]) for n in sorted(jn)]); jl = [np.array(nodes[n]) for n in sorted(jn)]
    def snap(g, mx=6):
        i = dt.query_nearest(g, max_distance=mx)
        if not len(i): return None
        i = drv[i[0]]; l = lines[i]; s = l.project(g); a, b = l.interpolate(max(s - .7, 0)), l.interpolate(min(s + .7, l.length)); d = np.array([b.x - a.x, b.y - a.y]); d /= max(np.hypot(*d), 1e-6); p = l.interpolate(s)
        return i, np.array([p.x, p.y]), d, s
    R = np.random.default_rng(5); sig = []; ncar = 0
    for x in load('infrastructure'):
        c = x['class']; g = geo(x['geometry']); tg = dict(x['source_tags'] or [])
        if c == 'crossing':
            if tg.get('crossing') == 'unmarked' or tg.get('crossing:markings') == 'no': continue
            s = snap(g, 2)
            if s:
                i, p, d, _ = s; n = np.array([-d[1], d[0]]); w = edges[i][5]; m = max(2, int((w - .4) / 1.0))
                for q in range(m): o = p + n * ((q + .5) * w / m - w / 2); band(o - d * 1.4, o + d * 1.4, .5)
                marks.setdefault(i, []).append(s[3])
        elif c in ('traffic_signals', 'stop', 'give_way'):
            s = snap(g, 3)
            if not s: continue
            i, p, d, _ = s; e = edges[i]; di = tg.get('traffic_signals:direction') or tg.get('direction') or ''
            both = di == 'both'
            if di == 'backward' and not e[2]: d = -d
            elif di != 'forward' and not e[2]:
                q = jt.query_nearest(Point(p), max_distance=40)
                if len(q) and (jl[q[0]] - p) @ d < 0: d = -d
            for d in ((d, -d) if both and not e[2] else (d,)):
                n = np.array([-d[1], d[0]])             # z vers le sud : n est à droite du sens de marche
                w = e[5]; a = math.atan2(-d[1], -d[0])
                # le mât reste sur le trottoir : on recule, puis on s'écarte, tant qu'il tombe sur une chaussée ou dans un mur
                o = next((z for s_ in np.arange(0, 9, .6) for k_ in (.55, 1.1, 1.8) for z in [p + n * (w / 2 + k_) - d * s_] if free(Point(z), .3)), None)
                if o is not None: pt({'traffic_signals': 1, 'stop': 2, 'give_way': 3}[c], *o, a)
                l0, l1 = (p - n * w / 2, p + n * w / 2) if e[2] else (p, p + n * w / 2)
                if c == 'give_way':
                    m = max(2, int(np.hypot(*(l1 - l0)) / .8))
                    for q in range(m): z = l0 + (l1 - l0) * (q + .25) / m; band(z, z + (l1 - l0) / m * .5, .3)
                else: band(l0, l1, .45 if c == 'stop' else .3)
                if c == 'traffic_signals': sig.append((*p, a, i))
        elif c == 'street_lamp':
            i = dt.query_nearest(g, max_distance=25); a = 0.0
            if len(i): p = lines[drv[i[0]]].interpolate(lines[drv[i[0]]].project(g)); a = math.atan2(-(p.y - g.y), -(p.x - g.x))
            if tg.get('support') != 'wall' and free(g, .12): pt(0, g.x, g.y, a)
        elif c == 'catenary_mast':
            if free(g, .2): pt(10, g.x, g.y)
        elif c == 'bench':
            if g.geom_type == 'Point' and free(g, .6): pt(8, g.x, g.y, R.random() * 6.28)
        elif c == 'bollard' and g.geom_type == 'Point' and free(g, .1): pt(7, g.x, g.y)
        elif c == 'bus_stop' and g.geom_type == 'Point':
            s = snap(g, 15)
            if s and free(g, .6): pt(9, g.x, g.y, math.atan2(-(s[1][1] - g.y), -(s[1][0] - g.x)))
        elif c in ('parking', 'parking_space') and g.geom_type == 'Polygon':
            if tg.get('parking') in ('underground', 'multi-storey', 'rooftop') or tg.get('location') == 'underground': continue
            g = shapely.make_valid(g); lay['park'].append(g)
            if c == 'parking_space' and g.geom_type == 'Polygon' and 7 < g.area < 30:
                o = obb(g); m = o.mean(0); d = o[1] - o[0]
                for a, b in ((0, 1), (2, 3)): band(o[a], o[b], .1)
                if R.random() < .62 and not len(btree.query(Point(m), 'dwithin', .8)): pt(4, *m, math.atan2(-d[1], -d[0]) + (math.pi if R.random() < .4 else 0)); ncar += 1
        elif c in ('fence', 'wall', 'hedge') and g.geom_type in ('LineString', 'Polygon'):
            l = LineString(g.exterior.coords) if g.geom_type == 'Polygon' else g
            l = l.simplify(.3)
            for i in cartree.query(l, 'intersects'): l = l.difference(car[i].buffer(1.2))
            for s in shapely.get_parts(l):
                if s.geom_type == 'LineString' and s.length > 1:
                    r = s.segmentize(25).coords[:]
                    if ok(key(r[0])): fence.setdefault(key(r[0]), []).append((r, {'fence': 1.25, 'wall': 1.9, 'hedge': 1.35}[c]))
    # éclairage : les rues sans lampadaire relevé en reçoivent, un tous les 28 m, en quinconce
    lamps = [Point(q[1], q[2]) for v_ in pts.values() for q in v_ if q[0] == 0]; lt = STRtree(lamps); extra = 0
    for i in drv:
        e, l = edges[i], lines[i]
        if e[8] in ('motorway', 'trunk', 'pedestrian') or l.length < 16: continue
        for j, s in enumerate(np.arange(9, l.length - 6, 28.0)):
            a, b = l.interpolate(s), l.interpolate(s + 1); d = np.array([b.x - a.x, b.y - a.y]); n = np.array([-d[1], d[0]]) * (1 if j % 2 else -1)
            o = np.array([a.x, a.y]) + n * (e[5] / 2 + .6); P = Point(o)
            if len(lt.query(P, 'dwithin', 32)) or not free(P, .35): continue
            pt(0, *o, math.atan2(n[1], n[0])); extra += 1
    print('lampadaires ajoutés', extra)
    # stationnement le long des rues résidentielles assez larges
    for i, e in enumerate(edges):
        l = lines[i]
        if e[8] in ('residential', 'tertiary', 'unclassified') and l.length > 34 and rnd('s%d' % i) < .75:
            side = 1 if rnd('c%d' % i) < .5 or e[2] else -1; bays = []
            for s in np.arange(11, l.length - 13, 5.6):
                a, b = l.interpolate(s), l.interpolate(s + 5.4); d = np.array([b.x - a.x, b.y - a.y]); q = np.hypot(*d)
                if q < 5.3: continue
                d /= q; n = np.array([-d[1], d[0]]) * side; o = np.array([a.x, a.y]) + d * 2.7 + n * (e[5] / 2 + 1.0)
                P = Polygon([o - d * 2.8 - n * 1.05, o + d * 2.8 - n * 1.05, o + d * 2.8 + n, o - d * 2.8 + n])
                if len(btree.query(P, 'dwithin', 1.1)) or any(j != i and lines[j].distance(P) < edges[j][5] / 2 + .6 for j in et.query(P, 'dwithin', 6)): continue
                if any(abs(s + 2.7 - m) < 7 for m in marks.get(i, [])): continue
                bays.append(P); band(o + d * 2.75 - n, o + d * 2.75 + n * .95, .1)
                if R.random() < .6: pt(4, *(o - n * .05), math.atan2(-d[1] * side, -d[0] * side)); ncar += 1
            lay['park'] += bays
        # axes et voies
        if e[8] in ('motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'unclassified') and e[5] >= 5.2:
            a = 13 if e[0] in jn else 0; b = l.length - (13 if e[1] in jn else 0); fast = e[8] in ('motorway', 'trunk')
            for s in np.arange(a, b - 3, 13.0 if fast else 7.0):
                p, q = l.interpolate(s), l.interpolate(s + 3)
                if not any(abs(s - m) < 4 for m in marks.get(i, [])): band((p.x, p.y), (q.x, q.y), .13)
            if fast and b - a > 4:
                for o in (e[5] / 2 - .3, -e[5] / 2 + .3):
                    r = shapely.ops.substring(l, a, b).offset_curve(o) if hasattr(shapely, 'ops') else l.offset_curve(o)
                    for r in shapely.get_parts(r):
                        r = np.array(r.coords)
                        for p, q in zip(r[:-1], r[1:]): band(p, q, .18)
    for c, g in rails:
        for o in (-.72, .72):
            for r in shapely.get_parts(g.offset_curve(o)):
                r = shapely.get_coordinates(r.segmentize(40))
                for p, q in zip(r[:-1], r[1:]): band(p, q, .07, ST, KERB + .13 if c != 'tram' else KERB + .01)
    shops = [geo(p['geometry']) for p in load('place') if (p['confidence'] or 0) > .5 and any(k in str(p.get('taxonomy') or p.get('basic_category')) for k in ('store', 'shop', 'restaurant', 'bakery', 'bank', 'cafe', 'bar', 'pharmacy', 'salon', 'market', 'boutique'))]
    DB = dress(B, shops, None, None); print('commerces', sum(b[4] for b in DB), 'voitures', ncar)
    bld, far, skip = {}, [], 0
    carb = [c.buffer(.35) for c in car]
    for b in DB:
        g = b[0]
        if b[1] != 5 or b[9] != 2:
            hit = cartree.query(g, 'intersects')
            if len(hit): g = g.difference(shapely.union_all([carb[i] for i in hit]))
        i = dt.query_nearest(g.centroid, max_distance=40) if not g.is_empty else []
        for g in polys(g):
            if g.area < 6: skip += 1; continue
            k = key(g.centroid.coords[0])
            if ok(k): bld.setdefault(k, []).append(((shapely.orient_polygons(g),) + b[1:], lines[drv[i[0]]] if len(i) else None))
            if b[3] > 13.5: far.append((g,) + b[1:])
    # silhouettes lointaines : une boîte par grand bâtiment
    V, J, CC = ([], [], []), [], []
    for b in far:
        o = obb(b[0]); c = o.mean(0); s = math.sqrt(min(b[0].area / max(Polygon(o).area, 1), 1)); o = c + (o - c) * s
        n0 = len(V[0]); mesh((Polygon(o), b[1], b[2], b[3], 0, b[5], b[6], b[7], b[8], b[9]), None, V, J, [])
        CC += [tuple(c)] * (len(V[0]) - n0)
    print('lointains', len(far), len(V[0]), 'chutes', skip)
    lay = {k: [q for q in v if not q.is_empty] for k, v in lay.items()}
    for k, v in lay.items(): G[k] = (STRtree(v), v)
    v = [w for w, e in ((l.buffer(e[5] / 2, quad_segs=2), e) for l, e in zip(lines, edges)) if WALK[e[8]]]; G['front'] = (STRtree(v), v)
    G.update(bld=bld, pts=pts, paint=paint, fence=fence)
    # monuments et destinations
    want = {'Cathédrale Notre-Dame': None, 'Basilique Saint-Remi': None, 'Porte de Mars': None, 'Gare de Reims': 'Gare de Reims', 'Hôtel de Ville de Reims': 'Hôtel de ville', 'Halles du Boulingrin': None, 'Opéra de Reims': None, 'Palais du Tau': None, 'Reims Arena': None}
    dest = []
    for b in B:
        if b[9] in want and b[2] != 'part' and not any(d[0] == (want[b[9]] or b[9]) for d in dest): dest.append((want[b[9]] or b[9], *b[0].centroid.coords[0]))
    for x in load('building') + load('land_use') + load('infrastructure'):
        nm = (x['names'] or {}).get('primary') or ''
        for a, b in (('Cathédrale Notre-Dame', 'Cathédrale'), ('Halles du Boulingrin', 'Halles du Boulingrin'), ('Stade Auguste', 'Stade Auguste-Delaune'), ('Place Drouet', 'Place Drouet-d’Erlon'), ('Parc Léo', 'Parc Léo-Lagrange'), ('Parc de Champagne', 'Parc de Champagne'), ('Moulin de la Housse', 'Moulin de la Housse')):
            if nm.startswith(a) and not any(d[0].startswith(b) for d in dest): dest.append((b, *geo(x['geometry']).centroid.coords[0]))
    dest = [d for d in dest if abs(d[1]) < 4300 and abs(d[2]) < 4300]
    print([(d[0], round(d[1]), round(d[2])) for d in dest])
    blobs, idx = [], {}
    def put(n, raw, z=None):
        z = z or zstandard.ZstdCompressor(level=19).compress(raw); idx[n] = [sum(map(len, blobs)), len(z), len(raw)]; blobs.append(z)
    put('relief', H.astype('<f4').tobytes())
    q2 = lambda a: np.round(np.array(a, float).reshape(-1, 2) * 256).astype(float) / 256
    put('loin_v', (np.round(np.array(V[0]) * 16) / 16).astype('<f4').tobytes()); put('loin_uv', q2(V[1]).astype('<f4').tobytes()); put('loin_uv2', q2(V[2]).astype('<f4').tobytes()); put('loin_i', np.array(J, '<i4').tobytes()); put('loin_c', np.array(CC, '<f4').tobytes())
    put('noeuds', np.array(nodes, '<f4').tobytes())
    put('aretes', np.array([e[:3] + (e[3], e[4], round(e[5] * 100), e[6]) for e in edges], '<i4').tobytes())
    off = np.cumsum([0] + [len(e[7]) for e in edges]); put('debut', off.astype('<i4').tobytes()); put('traces', np.vstack([e[7] for e in edges]).astype('<f4').tobytes())
    put('feux', np.array(sig, '<f4').reshape(-1, 4).tobytes())
    cs = 100.0; n = int(T * NX / cs); cell = [[] for _ in range(n * n)]
    for i, l in enumerate(lines):
        x0, z0, x1, z1 = l.buffer(12).bounds
        for a in range(max(0, int((x0 - X0) // cs)), min(n, int((x1 - X0) // cs) + 1)):
            for b in range(max(0, int((z0 - Z0) // cs)), min(n, int((z1 - Z0) // cs) + 1)):
                if l.dwithin(box(X0 + a * cs, Z0 + b * cs, X0 + (a + 1) * cs, Z0 + (b + 1) * cs), 12): cell[b * n + a].append(i)
    put('case_d', np.cumsum([0] + [len(c) for c in cell]).astype('<i4').tobytes()); put('case', np.array([i for c in cell for i in c], '<i4').tobytes())
    tot = np.zeros(3)
    with Pool(4) as p:
        for k, n, z, st in p.imap_unordered(tile, [(i, j) for i in range(NX) for j in range(NZ)], 4): put('%d_%d' % k, b'\0' * n, z); tot += st
    print('sommets sol, murs, objets', tot)
    head = json.dumps({'idx': idx, 'names': names, 'dest': dest, 'nx': NX, 'nz': NZ, 't': T, 'x0': X0, 'z0': Z0, 'rx': RX, 'rx0': RX0, 'rs': RS, 'cs': cs, 'base': BASE, 'classes': list(WID), 'sources': '© contributeurs OpenStreetMap (ODbL), Overture Maps 2026-12-16.0, Microsoft ML Buildings (ODbL), relief SRTM'}, ensure_ascii=False).encode()
    with open('assets/reims/ville.bin', 'wb') as f: f.write(b'VIL1' + struct.pack('<i', len(head)) + head); [f.write(b) for b in blobs]
    print('Mo', round((len(head) + sum(map(len, blobs))) / 1e6, 1))
import shapely.ops
if __name__ == '__main__': main()
