"""Fabrique assets/reims/ville.bin : la ville de Reims à partir d'OpenStreetMap (diffusé par Overture Maps), des mesures de l'IGN (voir reims_ign.py) et de la BDNB.
Sources (parquet Overture et hgt) dans le dossier donné en argument. Repère : x vers l'est, z vers le sud, en mètres depuis la cathédrale.
Dépendances : pyarrow shapely numpy scipy zstandard. Données dérivées sous licence ODbL."""
import sys, gzip, json, struct, math, zlib
from multiprocessing import Pool
import numpy as np, shapely, shapely.geometry, zstandard
import reims_monuments as Mo, reims_ponts as Po, reims_pietons as Pi
import pyarrow.parquet as pq
from shapely import STRtree, Point, LineString, Polygon, box
from scipy.ndimage import gaussian_filter, map_coordinates, distance_transform_edt
from scipy.spatial import cKDTree
D = sys.argv[1] if len(sys.argv) > 1 else '/tmp/reims'
LON, LAT = 4.0341, 49.2539
KX, KY = 111320 * math.cos(math.radians(LAT)), 111200.0
T = 200.0; NX = 44; NZ = 44; X0 = -T * NX / 2; Z0 = -T * NZ / 2; CELL = 20.0; KERB = 0.11
RS = 5.0; RX = 1801; RX0 = -4500.0          # grille de relief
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
try: H = np.load(f'{D}/ign/relief.npy')          # sol nu mesuré au laser (IGN)
except OSError: H = relief()
BASE = float(H[RX // 2, RX // 2]); H = (H - BASE).astype(np.float32)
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
    # largeur de chaussée mesurée par l'IGN ; au-dessous de 5 m le fichier ne donne qu'une valeur type
    tl, tw = [], []
    for x in json.load(open(f'{D}/ign/topo_troncon_de_route.json')):
        v = x['properties'].get('largeur_de_chaussee')
        if v and v >= 5: g = shapely.force_2d(shapely.geometry.shape(x['geometry'])); g = geo(shapely.to_wkb(g)); tl += list(getattr(g, 'geoms', [g])); tw += [float(v)] * (len(tl) - len(tw))
    tt = STRtree(tl); wide = 0
    nodes, nid, edges, names, nix, paths, rails = [], {}, [], [''], {'': 0}, [], []
    for s in load('segment'):
        c = s['class']; g = geo(s['geometry'])
        fl = [f for r in s['road_flags'] or [] for f in r['values']]
        lv = [r['value'] for r in s['level_rules'] or []]
        if s['subtype'] == 'rail':
            if c in ('standard_gauge', 'tram') and not any(l < 0 for l in lv): rails.append((c, g, Po.cut(s['rail_flags'], 0, 1, g.length, False)))
            continue
        if any(l < 0 for l in lv) or 'is_under_construction' in fl: continue
        if c in ('footway', 'cycleway', 'path', 'steps', 'bridleway'):
            if s['subclass'] != 'crosswalk': paths.append((g, Po.cut(s['road_flags'], 0, 1, g.length, False), c))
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
            if c not in ('service', 'track', 'pedestrian'):
                q = [ln.interpolate(f, normalized=True) for f in (.3, .5, .7)]; i = tt.query_nearest(q[1], max_distance=5)
                if len(i) and all(tl[i[0]].distance(z) < 5 for z in q): w = min(max(w, tw[i[0]]), w * 1.7); wide += 1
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
            edges.append((nid[a], nid[b], one, int(v), CID[c], w, nix[nm], p, c, Po.cut(s['road_flags'], t0, t1, L, not fwd)))
    print('largeurs mesurées', wide)
    return nodes, edges, names, paths, rails

def voies(edges, paths, rails):
    """Toutes les voies, pour les ponts : demi-largeur hors tout, demi-chaussée, parties en tablier."""
    o = []
    for i, e in enumerate(edges): o.append(dict(l=LineString(e[7]), br=e[9], kind=Po.PIED if e[8] in ('pedestrian', 'track') else Po.ROUTE, hw=e[5] / 2 + (0 if e[8] == 'pedestrian' else max(WALK[e[8]], .75)), cw=e[5] / 2, cls=e[8], id=i))
    rt = [w for w in o if w['br'] and w['kind'] == Po.ROUTE]; large = shapely.union_all([shapely.ops.substring(w['l'], *b).buffer(w['hw'] + 1.6) for w in rt for b in w['br']])
    for g, br, c in paths:
        br = [b for b in br if shapely.ops.substring(g, *b).intersection(large).length < .6 * (b[1] - b[0])]         # le trottoir d'un pont routier n'est pas une passerelle
        o.append(dict(l=g, br=br, kind=Po.PIED, hw=1.5, cw=1.5, cls=c, id=-1))
    for c, g, br in rails: o.append(dict(l=g, br=br, kind=Po.TRAM if c == 'tram' else Po.RAIL, hw=1.9 if c == 'tram' else 2.6, cw=1.5 if c == 'tram' else 2.0, cls=c, id=-1))
    for w in o: c = w['l'].coords; w['e'] = (c[0], c[-1])
    return [w for w in o if w['l'].length > .3]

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
    # bâtiments connus de l'IGN (BD TOPO) et absents d'OpenStreetMap
    t = STRtree([b[0] for b in out]); n = len(out)
    for x in json.load(open(f'{D}/ign/topo_batiment.json')):
        p = x['properties']
        if p['etat_de_l_objet'] != 'En service' or p['construction_legere'] and False: continue
        g = geo(shapely.to_wkb(shapely.force_2d(shapely.geometry.shape(x['geometry']))))
        for g in getattr(g, 'geoms', [g]):
            g = shapely.make_valid(g.simplify(.12)); c = g.centroid
            if g.geom_type != 'Polygon' or g.area < 12 or abs(c.x) > -X0 - 30 or abs(c.y) > -Z0 - 30: continue
            q = t.query(g, 'intersects')
            if len(q) and sum(g.intersection(out[i][0]).area for i in q) > .08 * g.area: continue
            if len(q): g = g.difference(shapely.union_all([out[i][0].buffer(.05) for i in q])); g = max(shapely.get_parts(g), key=lambda a: a.area)
            if g.geom_type == 'Polygon' and g.area > 12: out.append((shapely.orient_polygons(g), x['id'], 'legere' if p['construction_legere'] else None, None, None, None, None, None, 0, ''))
    print('ajoutés depuis la BD TOPO', len(out) - n)
    return out
def dress(B, shops):
    """Style, étages et toit de chaque bâtiment : mesures laser IGN, époque et matériaux de la BDNB ; le reste est déduit du voisinage."""
    import pickle
    F = pickle.load(open(f'{D}/ign/bati.pkl', 'rb')); K = pickle.load(open(f'{D}/ign/bdnb.pkl', 'rb'))
    geoms = [b[0] for b in B]; tr = STRtree(geoms); area = np.array([g.area for g in geoms]); cen = np.array([g.centroid.coords[0] for g in geoms])
    shop = set(tr.query(shops, 'dwithin', 3.0)[1].tolist()) if len(shops) else set()
    kn = [i for i, k in enumerate(K) if k and k['annee_construction'] and 1600 < k['annee_construction'] < 2030 and area[i] > 35]; kt = cKDTree(cen[kn]); ky = np.array([K[i]['annee_construction'] for i in kn])
    nb = kt.query(cen, 5)[1]; yr = np.median(ky[nb], 1)
    for i, y in zip(kn, ky): yr[i] = y
    out = []; todo = []
    for i, (g, id, cl, sub, h, nf, rs, rh, mh, nm) in enumerate(B):
        r = rnd(id); a = area[i]; d = math.hypot(*cen[i]); rel = cl in ('cathedral', 'church', 'chapel') or 'Basilique' in nm or sub == 'part' and d < 95
        mono = any(k in nm for k in ('Opéra de', 'Hôtel de Ville', 'Palais du Tau', 'Porte de Mars', 'Carnegie', 'Musée')); f = F[i] or {}; k = K[i] or {}; x = {'c': tuple(cen[i])}
        if sub == 'part' and d < 95 and h:
            if h == 21 and a < 40: continue                 # porche nord : repris dans la façade sculptée
            west = a > 450 and h == 42                      # façade occidentale : sculptée à part, voir facade()
            x['old'] = 1; out.append((g, 14 if west else 5, max(round((h - mh) / 15), 1), h, 0, 1 if (rh or 0) > 0 or rs else 0, rh or (4 if rs else 0), mh, r, 2, r, x)); continue
        if not nm and h and abs(h - 6.156) < .01 and math.hypot(cen[i][0] + 295, cen[i][1] + 736) < 3: continue      # doublon au pied de la Porte de Mars
        if Mo.replaced(*cen[i]): continue                   # monuments sculptés à part
        todo.append((i, g, f, a))
    for i, g, f, a in [(i, shapely.from_wkb(w), dict(q, rgb=q.get('rgb') or f.get('rgb')), a) for i, g, f, a in todo for w, q in (f.get('parts') or [(shapely.to_wkb(g), f)])]:
        _, id, cl, sub, h, nf, rs, rh, mh, nm = B[i]; r = rnd(id); d = math.hypot(*cen[i]); rel = cl in ('cathedral', 'church', 'chapel') or 'Basilique' in nm
        mono = any(k in nm for k in ('Opéra de', 'Hôtel de Ville', 'Palais du Tau', 'Porte de Mars', 'Carnegie', 'Musée')); k = K[i] or {}; x = {'c': tuple(cen[i])}
        # volume : mesure laser, sinon hauteur IGN, sinon plan
        kd = f.get('kind'); H_ = f.get('e', 0); rise = f.get('rise', 0)
        if kd == 'shed' and math.hypot(*f['pl'][1:]) < .05: kd = 'flat'; H_ = f['med']
        if kd == 'flat': H_ = f['med']
        if kd is None or f['med'] < 1.7: kd = 'flat'; f = {q: f[q] for q in ('rgb',) if q in f}; H_ = k.get('hauteur') or h or (2.6 if a < 40 else 4.0 + r); rise = 0
        o = obb(g); wd = np.hypot(*(o[2] - o[1])) if o is not None else 3
        if (H_ + rise > 2.4 * wd or a < 70 and H_ > 9) and a < 110 and not rel and not mono:      # kiosque ou cabanon sous un arbre : le laser a mesuré la cime
            H_ = min(k.get('hauteur') or 3.0, 1.6 * wd + 2); kd = 'flat'; rise = 0; f = {q: f[q] for q in ('rgb',) if q in f}
        H_ = min(max(H_, 1.9), 130)
        mat = k.get('mat_mur_txt') or ''; mt = k.get('mat_toit_txt') or ''; us = k.get('usage_niveau_1_txt') or ''; y = yr[i]; nv = k.get('nb_niveau') or nf or 0; coll = us == 'Résidentiel collectif' or cl in ('apartments', 'dormitory') or H_ > 9.5
        big = cl in ('industrial', 'warehouse', 'hangar', 'retail', 'supermarket', 'greenhouse', 'sports_centre')
        if 'Porte de Mars' in nm: st = 18
        elif rel: st = 5
        elif cl in ('garage', 'garages', 'shed', 'shelter', 'roof', 'service', 'carport') or us == 'Dépendance' or a < 34 and H_ < 4 or a < 60 and H_ < 2.9: st = 6
        elif not mono and (big and (d > 700 or a > 1200) or a > 1400 and H_ < 14 and d > 900 and us != 'Résidentiel collectif' and cl not in ('school', 'university', 'hospital', 'residential') and not (y < 1940 and H_ > 9)): st = 4
        elif mono: st = 1
        elif y < 1919: st = 2 if mat.startswith('BRIQUES') and 'PIERRE' not in mat or not mat and r < .3 else 1 if coll or 'PIERRE' in mat or d < 1100 else 0 if r < .45 else 2
        elif y < 1942: st = 19 if coll or d < 1200 and H_ > 6.5 else 2 if mat.startswith('BRIQUES') or 'MEULIERE' in mat and r < .6 or not mat and r < .5 else 0
        elif y < 1976: st = 22 if coll else 21 if y > 1958 else 0
        elif y < 2001: st = 3 if coll else 21
        else: st = 20
        if math.hypot(cen[i][0] - 5, cen[i][1] + 168) < 62 and H_ > 7: st = 1; coll = True        # place Royale : ordonnance du XVIIIe siècle
        if st == 4 and mat.startswith('BRIQUES') and y < 1945: st = 2
        if st in (20, 21) and H_ < 3.2 and a > 400: st = 4
        ht = {1: 3.35, 19: 3.15, 4: 99, 5: 11, 6: 99, 2: 3.0}.get(st, 2.8); n = max(1, round(H_ / ht))
        if nv and st not in (4, 5, 6) and 2.35 <= H_ / nv <= 4.3: n = int(nv)
        # toit : couleur de la photo aérienne, recoupée avec le fichier foncier
        c = f.get('rgb') or [120, 118, 112]; q = c[0] / (c[2] + 1); lum = sum(c) / 3
        flat_ = kd == 'flat' or kd == 'shed' and math.hypot(*f['pl'][1:]) < .12
        if st == 4: roof = 3 if lum > 95 else 2
        elif q > 1.17 or q > 1.0 and mt.startswith('TUILES') and not flat_: roof = 0
        elif flat_: roof = 2 if lum < 165 else 3
        elif mt.startswith('ZINC') or lum > 158: roof = 3
        else: roof = 1
        if st == 5 and d < 4000: roof = 1 if roof == 2 else roof
        x['kd'] = kd
        if kd == 'flat' and f.get('obj'): x['obj'] = f['obj']
        if st in (3, 22): r = .86 + .13 * r if 'BRIQUES' in mat else .84 * r       # habillage en brique seulement là où le fichier foncier le dit
        if cl in ('roof', 'shelter', 'carport') or cl == 'legere' and a < 90: x['auvent'] = 1
        for z in ('pl', 'ext'):
            if z in f: x[z] = f[z]
        out.append((g, st, n, H_, int(i in shop and st in (0, 1, 2, 3, 19, 20, 21, 22) and not mono), int(kd != 'flat'), rise, 0, r, roof, min(max((lum - 70) / 110, 0), 1), x))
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
def assise(g, road, y0):
    """Niveau du rez-de-chaussée : celui du trottoir devant la plus longue façade sur rue, pas celui du centre de l'îlot."""
    if road is None: return y0
    best = (3.0, y0)
    for a, q in zip(*(lambda c: (c[:-1], c[1:]))(np.array(g.exterior.coords))):
        L = math.hypot(*(q - a))
        if L <= best[0]: continue
        m = (a + q) / 2; o = np.array([(q - a)[1], -(q - a)[0]]) / L; f = road.interpolate(road.project(Point(m))); f = np.array([f.x, f.y]) - m; fd = math.hypot(*f)
        if fd < 16 and abs(f @ o) > .8 * fd: best = (L, float(hgt(*m)))
    return min(max(best[1], y0 - 2.5), y0 + 1.2)
BAY = {1: 2.3, 3: 2.9, 4: 6.0, 5: 5.0, 19: 2.9, 20: 3.2, 21: 3.4, 22: 3.0}
def mesh(b, road, V, I, W, fine=True, Gr=None):
    """Murs en unités de travée et d'étage (le motif des fenêtres tombe toujours juste), toit mesuré, et ce qui dépasse : corniche, cheminées, lucarnes, stores."""
    g, st, n, h, shop, rk, rh, mh, r, roof, rt, x = b
    c = x['c']; y0 = float(hgt(*c))
    if fine and 'old' not in x and mh <= 2: z = assise(g, road, y0); h += y0 - z; y0 = z
    fh = (h - (mh if mh > 2 else 0)) / max(n, 1); top = y0 + h; kd = x.get('kd', 'flat'); old = 'old' in x
    if rh and st == 5 and old: top = y0 + max(h - rh, 1.0)
    low = y0 + mh if mh > 0 else y0 - 2.5
    if x.get('auvent') and fine:       # abri ouvert : des poteaux et un toit
        y = y0 + min(max(h, 2.4), 6.0)
        for R in rings(g)[:1]:
            for a, q in zip(R[:-1], R[1:]): quad(V, I, [(a[0], y - .22, a[1]), (q[0], y - .22, q[1]), (q[0], y, q[1]), (a[0], y, a[1])], [(0, 0), (1, 0), (1, 1), (0, 1)], (30, 0))
            P_ = LineString(R); n_ = max(4, int(P_.length / 5)); ins = g.buffer(-.25)
            for i in range(n_):
                p = P_.interpolate((i + .5) / n_, normalized=True); p = ins.exterior.interpolate(ins.exterior.project(p)) if ins.geom_type == 'Polygon' and not ins.is_empty else p; p = np.array([p.x, p.y]); W.append((*(p - .05), *(p + .05)))
                for u in ((.05, 0), (0, .05)): u = np.array(u); quad(V, I, [(*(p - u)[:1], y0 - .3, *(p - u)[1:]), (*(p + u)[:1], y0 - .3, *(p + u)[1:]), (*(p + u)[:1], y, *(p + u)[1:]), (*(p - u)[:1], y, *(p - u)[1:])], [(0, 0), (1, 0), (1, 1), (0, 1)], (30, 0))
        for t in shapely.constrained_delaunay_triangles(g).geoms:
            cc = np.array(t.exterior.coords)[:3]; b_ = len(V[0]); V[0].extend([(q[0], y, q[1]) for q in cc]); V[1].extend([(q[0], q[1]) for q in cc]); V[2].extend([(31, 0)] * 3); I.extend((b_, b_ + 1, b_ + 2))
        return
    rr = (10 + roof + rt * .9, 0); par = .5 if not rk and st not in (6, 4) else 0
    K_ = lambda s, q=r: (s + q * .9, 1)
    pl = x.get('pl') if kd == 'shed' else None
    def head(q):
        if pl: return y0 + min(max(pl[0] + pl[1] * q[0] + pl[2] * q[1], h - 6, 1.8), h + 6)
        return top + par
    front = []
    for R in rings(g):
        for a, q in zip(R[:-1], R[1:]):
            L = math.hypot(*(q - a))
            if L < .02: continue
            bay = max(1, round(L / BAY.get(st, 2.7))); cut = [(0., head(a)), (1., head(q))]
            if mh > 2: y0 = low
            for (s0, t0), (s1, t1) in zip(cut[:-1], cut[1:]):
                p0, p1 = a + (q - a) * s0, a + (q - a) * s1; u0, u1 = (bay * s0, bay * s1) if L > 1.5 else (.02, .06)
                nn = n if not pl else max(1, int((min(t0, t1) - y0) / fh + .2)); uv2 = (st + r * .9, min(nn, 60) + (.5 if shop else 0))
                quad(V, I, [(p0[0], low, p0[1]), (p1[0], low, p1[1]), (p1[0], t1, p1[1]), (p0[0], t0, p0[1])], [(u0, (low - y0) / fh), (u1, (low - y0) / fh), (u1, (t1 - y0) / fh), (u0, (t0 - y0) / fh)], uv2)
            if mh < 2: W.append((a[0], a[1], q[0], q[1]))
            if L > 3.5 and road is not None and fine:
                m = (a + q) / 2; o = np.array([(q - a)[1], -(q - a)[0]]) / L; f = road.interpolate(road.project(Point(m))); f = np.array([f.x, f.y]) - m; fd = math.hypot(*f)
                if fd < 16 and abs(f @ o) > .8 * fd:
                    if f @ o < 0: o = -o
                    front.append((a, q, L, o, cut, bay))
    uv2 = (st + r * .9, n + (.5 if shop else 0))
    def tri(ps, uv, k):
        a, b_, c_ = (np.array(p) for p in ps)
        if np.cross(b_ - a, c_ - a)[1] < 0 and k[0] >= 10: ps = ps[::-1]; uv = uv[::-1]
        s = len(V[0]); V[0].extend(ps); V[1].extend(uv); V[2].extend([k] * 3); I.extend((s, s + 1, s + 2))
    def slab(a, q, o, y1, y2, e, k):       # bandeau en saillie le long d'un mur
        a1, q1 = a + o * e, q + o * e; L = math.hypot(*(q - a)); P = lambda p, y: (p[0], y, p[1])
        quad(V, I, [P(a1, y1), P(q1, y1), P(q1, y2), P(a1, y2)], [(0, y1), (L, y1), (L, y2), (0, y2)], k); quad(V, I, [P(a, y1), P(q, y1), P(q1, y1), P(a1, y1)], [(0, 0), (L, 0), (L, e), (0, e)], k); quad(V, I, [P(a, y2), P(q, y2), P(q1, y2), P(a1, y2)], [(0, 0), (L, 0), (L, e), (0, e)], k)
    def post(p, u, w, d_, y1, y2, k):      # souche de cheminée
        v = np.array([-u[1], u[0]]); c4 = [p + u * s * w + v * t * d_ for s, t in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        for a, q in zip(c4, c4[1:] + c4[:1]): quad(V, I, [(a[0], y1, a[1]), (q[0], y1, q[1]), (q[0], y2, q[1]), (a[0], y2, a[1])], [(0, y1), (1, y1), (1, y2), (0, y2)], k)
        quad(V, I, [(a[0], y2, a[1]) for a in c4], [(0, 0), (1, 0), (1, 1), (0, 1)], K_(12, .2))
    stone = K_(14)
    def grille(p, q_, y1, y2, k): L_ = math.hypot(*(q_ - p)); quad(*Gr, [(p[0], y1, p[1]), (q_[0], y1, q_[1]), (q_[0], y2, q_[1]), (p[0], y2, p[1])], [(0, 0), (L_, 0), (L_, y2 - y1), (0, y2 - y1)], (k + r * .9, y2 - y1))
    def balcon(a, u_, o, s0, s1, y, e, k, h_=.98):
        p0, p1 = a + u_ * s0, a + u_ * s1
        if e > .12: slab(p0, p1, o, y - .15, y, e, stone if st in (1, 19) else K_(31))
        q0, q1 = p0 + o * (e - .05), p1 + o * (e - .05); grille(q0, q1, y, y + h_, k)
        if e > .12: grille(p0, q0, y, y + h_, k); grille(p1, q1, y, y + h_, k)
    if fine and not old and Gr is not None and n >= 2:
        z = (r * 11) % 1; z2 = (r * 23) % 1
        for a, q, L, o, cut, bay in front:
            if L < 2.2 or abs(cut[0][1] - cut[-1][1]) > .3: continue
            u_ = (q - a) / L; bw = L / bay; ky = 0 if z2 < .6 else 1
            for f_ in range(1, n):
                y = y0 + fh * f_
                if st == 1:
                    if n >= 3 and z < .45 and f_ in (1, 4) and L > 4: balcon(a, u_, o, .25, L - .25, y + .02, .62, ky); continue
                    if n >= 3 and .45 <= z < .8 and f_ == 1:
                        for i in range(0, bay, 1 if bay < 4 else 2): balcon(a, u_, o, (i + .12) * bw, (i + .88) * bw, y + .02, .55, ky)
                        continue
                    for i in range(bay): balcon(a, u_, o, (i + .26) * bw, (i + .74) * bw, y + .19 * fh, .09, ky, .62 if z2 < .6 else .5)
                elif st == 19 and f_ < n - (1 if n > 3 else 0):
                    for i in range(bay):
                        if (i + int(r * 9)) % 3 == 0: balcon(a, u_, o, (i + .08) * bw, (i + .92) * bw, y + .02, .6, ky)
                elif st == 20 and z < .75 and L > 5:
                    for i in range(bay):
                        if (i + f_ * (z2 > .6)) % 2 == 0: balcon(a, u_, o, (i + .04) * bw, (i + .96) * bw, y, 1.25, 2 if z < .4 else 1, 1.05)
                elif st in (3, 22) and z < .7 and L > 5:
                    for i in range(int(z2 * 2), bay, 2 if z < .4 else 3): balcon(a, u_, o, (i + .04) * bw, (i + .96) * bw, y, 1.05, 3 if z2 < .5 else 1, 1.05)
                elif st in (0, 2) and n >= 3 and z < .6:
                    for i in range(bay): balcon(a, u_, o, (i + .26) * bw, (i + .74) * bw, y + .29 * fh, .08, 1, .42)
    if fine and not old:
        for a, q, L, o, cut, bay in front:
            lv = abs(cut[0][1] - cut[-1][1]) < .3 and len(cut) == 2; t = cut[0][1]
            if lv and st in (1, 19) and n >= 2 and L > 4:
                slab(a, q, o, t - .42, t - (.05 if rk else .0), .34, stone)
                if n >= 3: slab(a, q, o, y0 + fh - .13, y0 + fh + .03, .14, stone)
            elif lv and st in (20, 22, 3) and not rk: slab(a, q, o, t - .16, t + .02, .07, K_(14))
            if shop and L > 3 and rnd('%.1f%.1f' % tuple(a)) < .42:
                P = lambda p, y: (p[0], y, p[1]); u_ = (q - a) / L; w = min(L - .6, 9.0); a_, q_ = a + u_ * .3, a + u_ * (.3 + w); y = y0 + min(fh * .78, 3.0); e = 1.15; k = (23 + .9 * rnd('b%.1f' % a[0]), 1)
                quad(V, I, [P(a_ + o * e, y - .55), P(q_ + o * e, y - .55), P(q_, y), P(a_, y)], [(0, 0), (w, 0), (w, 1), (0, 1)], k); quad(V, I, [P(a_ + o * e, y - .8), P(q_ + o * e, y - .8), P(q_ + o * e, y - .55), P(a_ + o * e, y - .55)], [(0, 0), (w, 0), (w, .2), (0, .2)], k)
    def lucarnes(a, q, o, sl, t, rise):    # lucarnes posées sur un versant : o vers la rue, sl la pente
        if sl < .55 or rise < 2.1 or st not in (1, 2, 19) or n < 2: return
        L = math.hypot(*(q - a)); m = int(L / (BAY.get(st, 2.7) * 2)); u_ = (q - a) / L
        if m < 1 or r < .25: return
        d0 = .45; y1 = t + d0 * sl - .05; y2 = y1 + min(1.45, rise - d0 * sl - .25); d1 = (y2 - t) / sl
        if y2 - y1 < .9: return
        for i in range(m):
            p = a + (q - a) * (i + .5) / m; w = .58; P = lambda s, d_, y: (*(p + u_ * s - o * d_)[:1], y, *(p + u_ * s - o * d_)[1:])
            quad(V, I, [P(-w, d0, y1), P(w, d0, y1), P(w, d0, y2), P(-w, d0, y2)], [(0, 0), (1, 0), (1, 1), (0, 1)], K_(24))
            for s in (-w, w): tri([P(s, d0, y1), P(s, d0, y2), P(s, d1, y2)], [(0, 0), (0, 1), (1, 1)], rr)
            quad(V, I, [P(-w - .12, d0 - .15, y2 - .02), P(w + .12, d0 - .15, y2 - .02), P(w + .12, d1, y2 + .12), P(-w - .12, d1, y2 + .12)], [(0, 0), (1.3, 0), (1.3, 1.2), (0, 1.2)], K_(13, .4))
    if pl:
        for t in shapely.constrained_delaunay_triangles(g).geoms:
            cc = np.array(t.exterior.coords)[:3]; tri([(q[0], head(q), q[1]) for q in cc], [(q[0], q[1]) for q in cc], rr)
        return
    if rk:
        O = obb(g); full = g.area / max(shapely.Polygon(O).area, 1) if O is not None else 0
        if O is not None and not g.interiors and (old and full > .86 or not old and (kd in ('gable', 'gableb') and full > .7 or kd == 'hip' and x['ext'] > 4.2 and full > .8)):
            if kd == 'gableb': O = np.roll(O, -1, 0)
            wd = np.hypot(*(O[2] - O[1])); ln = np.hypot(*(O[1] - O[0]))
            up = rh or min(wd * .5 * (.85 if roof == 1 else .68), 4.6); ev = 0
            k = (0 if ln > wd * 1.35 else .5) if old else min(wd / (2 * ln), .5) if kd == 'hip' else 0         # clochers et pinacles : pyramide
            if not old and fine:
                ev = .32; dn = (O[1] - O[0]) / ln; dv = (O[2] - O[1]) / wd; gv = .18; O = np.array([O[0] - dn * gv - dv * ev, O[1] + dn * gv - dv * ev, O[2] + dn * gv + dv * ev, O[3] - dn * gv + dv * ev]); top -= ev * up / (wd / 2)
            A, B_ = (O[1] + O[2]) / 2, (O[3] + O[0]) / 2; m = (A + B_) / 2; A = A + (m - A) * 2 * k; B_ = B_ + (m - B_) * 2 * k
            P = lambda q, y: (q[0], y, q[1]); sl = math.hypot(wd / 2, up); rg = y0 + h + up if not old else top + up
            for p0, p1, q1, q0 in ((O[0], O[1], A, B_), (O[2], O[3], B_, A)):
                tri([P(p0, top), P(p1, top), P(q1, rg)], [(0, 0), (ln, 0), (ln, sl)], rr); tri([P(p0, top), P(q1, rg), P(q0, rg)], [(0, 0), (ln, sl), (0, sl)], rr)
                if fine and not old:
                    o = (p0 + p1) / 2 - (A + B_) / 2; o /= max(math.hypot(*o), .01)
                    if any((o @ f[3]) > .8 for f in front): lucarnes(p0 + o * -ev, p1 + o * -ev, o, up / (wd / 2), y0 + h, up)
            for p0, p1, q in ((O[1], O[2], A), (O[3], O[0], B_)):
                if k: tri([P(p0, top), P(p1, top), P(q, rg)], [(0, 0), (wd, 0), (wd / 2, sl)], rr)
                else:
                    i_ = (q - m) / max(math.hypot(*(q - m)), .01) * (.18 if ev else 0); z = .04; tri([P(p0 - i_, top + z), P(p1 - i_, top + z), P(q - i_, rg)], [(.02, n), (.04, n), (.03, n + .4)], uv2); s = I[-3:]; I.extend(s[::-1])
            if fine and not old and st in (0, 1, 2, 19, 21) and g.area > 38:
                u_ = (O[1] - O[0]) / ln
                for i, (q, s) in enumerate(((A, -1), (B_, 1))):
                    if rnd('h%d%.1f%.1f' % (i, *c)) < (.75 if st != 21 else .45) and (i == 0 or ln > 9): post(q + u_ * s * .7, u_, .24, .42 if st in (0, 21) else .62, rg - .7, rg + (.75 if st in (0, 21) else 1.15), K_(26))
            return
        if kd == 'barrel' and O is not None:
            N = 12; u_ = O[2] - O[1]; w = [(O[1] + u_ * (.5 - .5 * math.cos(math.pi * i / N)), O[0] + u_ * (.5 - .5 * math.cos(math.pi * i / N)), y0 + h + rh * math.sin(math.pi * i / N)) for i in range(N + 1)]
            for i, ((a, b_, y1), (a2, b2, y2)) in enumerate(zip(w[:-1], w[1:])):
                quad(V, I, [(a[0], y1, a[1]), (b_[0], y1, b_[1]), (b2[0], y2, b2[1]), (a2[0], y2, a2[1])], [(0, i), (20, i), (20, i + 1), (0, i + 1)], (12.3, 0))
                for p, q in ((a, a2), (b_, b2)): quad(V, I, [(p[0], y0 + h, p[1]), (q[0], y0 + h, q[1]), (q[0], y2, q[1]), (p[0], y1, p[1])], [(.02, 0), (.04, 0), (.04, .5), (.02, .5)], (3.3, 0))
            return
        if kd == 'mans' and O is not None and front and full > .8 and not g.interiors:
            # comble sur rue : versant brisé côté rue et côté cour, pignons mitoyens
            a, q, L, o, *_z = max(front, key=lambda f: f[2]); e = (O[1] - O[0]) / max(np.hypot(*(O[1] - O[0])), .01)
            if abs(e @ o) > .7: O = np.roll(O, -1, 0)
            if (O[0] - O[2]) @ o < 0: O = np.roll(O, 2, 0)
            dv = O[3] - O[0]; wd = np.hypot(*dv); dv /= wd; ln = np.hypot(*(O[1] - O[0]))
            if roof == 0 or rh < 2.3: pf = [(-.3, -.15), (wd / 2, rh), (wd + .3, -.15)]
            else: w = min(1.25, wd * .2); pf = [(-.12, -.05), (w, rh * .74), (wd / 2, rh), (wd - w, rh * .74), (wd + .12, -.05)]
            P = lambda p, d_, y: (p[0] + dv[0] * d_, top + y, p[1] + dv[1] * d_); s = 0
            for (d0, h0), (d1, h1) in zip(pf[:-1], pf[1:]):
                l = math.hypot(d1 - d0, h1 - h0); ps = [P(O[0], d0, h0), P(O[1], d0, h0), P(O[1], d1, h1), P(O[0], d1, h1)]; u4 = [(0, s), (ln, s), (ln, s + l), (0, s + l)]; s += l
                tri([ps[0], ps[1], ps[2]], u4[:3], rr); tri([ps[0], ps[2], ps[3]], [u4[0], u4[2], u4[3]], rr)
            for p in (O[0], O[1]):
                for (d0, h0), (d1, h1) in zip(pf[1:-1], pf[2:]): tri([P(p, pf[0][0], pf[0][1]), P(p, d0, h0), P(p, d1, h1)], [(.02, n), (.03, n), (.04, n + .4)], uv2); I.extend(I[-3:][::-1])
            if fine: lucarnes(O[0], O[1], -dv, (pf[1][1] - pf[0][1]) / (pf[1][0] - pf[0][0]), top, pf[1][1] + .2)
            if fine and st in (0, 1, 2, 19):
                for i, p in enumerate((O[0], O[1])):
                    if rnd('m%d%.1f%.1f' % (i, *c)) < .7: u_ = (O[1] - O[0]) / ln * (.5 if i == 0 else -.5); post(p + u_ + dv * wd * .42, dv, .75, .3, top + rh - 1.3, top + rh + 1.2, K_(26))
            return
        ins = x['ext'] if kd == 'hip' else 2.2 if h > 8 else 1.6
        up = rh or (3.0 if roof == 1 else 1.7); q = g.buffer(-ins, join_style='mitre')
        if q.is_empty or q.area < 3:
            from shapely import maximum_inscribed_circle as mic
            z = mic(g, .3).length; f_ = .8 * z / ins; ins *= f_; up *= min(f_, 1); q = g.buffer(-ins, join_style='mitre')
        if not q.is_empty and q.area > .5:
            ring = g.difference(q)
            for t in shapely.constrained_delaunay_triangles(ring).geoms:
                cc = np.array(t.exterior.coords)[:3]; dd = shapely.distance(shapely.points(cc), g.boundary)
                tri([(x_, top + (up if d_ > ins * .3 else 0), z) for (x_, z), d_ in zip(cc, dd)], [(x_, z) for x_, z in cc], rr)
            for t in shapely.constrained_delaunay_triangles(q).geoms:
                cc = np.array(t.exterior.coords)[:3]; tri([(x_, top + up, z) for x_, z in cc], [(x_, z) for x_, z in cc], (12 + r * .9, 0))
            if fine and not old:
                for a, q_, L, o, cut, bay in front:
                    if L > 5: lucarnes(a, q_, o, up / ins, top, up)
                if st in (1, 2, 19) and g.area > 120:
                    for i, (a, q_, L, *_z) in enumerate(front[:3]): p = np.array(a) + (np.array(q_) - a) * .03 - _z[0] * (ins + .8); post(p, _z[0], .8, .3, top + up - 1.2, top + up + 1.2, K_(26)) if shapely.contains_xy(g, *p) else None
            return
    if fine and not rk and not old:       # terrasse : acrotère épais, édicules, cages d'ascenseur et machines relevés au laser
        P = lambda p, y: (p[0], y, p[1])
        if par and g.area > 110:
            q = g.buffer(-.3, join_style='mitre')
            if q.geom_type == 'Polygon' and not q.is_empty:
                for R in rings(q):
                    for a, b_ in zip(R[:-1], R[1:]): L = math.hypot(*(b_ - a)); quad(V, I, [P(a, top - .02), P(b_, top - .02), P(b_, top + par), P(a, top + par)], [(0, 0), (L, 0), (L, par), (0, par)], (31.1, 0)); I.extend(I[-6:][::-1])
                for t in shapely.constrained_delaunay_triangles(g.difference(q)).geoms: cc = np.array(t.exterior.coords)[:3]; tri([(x_, top + par, z) for x_, z in cc], [(x_, z) for x_, z in cc], (31.1, 0))
        for j, (cx, cz, a2, b2, ux, uz, hh) in enumerate(x.get('obj', [])):
            u = np.array([ux, uz]); v = np.array([-uz, ux]); o = np.array([cx, cz]); dur = 4 * a2 * b2 > 7 and hh > 1.7; k = (31.1, 0) if dur else K_(13, (r * 7 + j * .37) % 1); zb = top + (0 if dur else .18); c4 = [o + u * s_ * a2 + v * t_ * b2 for s_, t_ in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            for a, b_ in zip(c4, c4[1:] + c4[:1]): L = math.hypot(*(b_ - a)); quad(V, I, [P(a, zb), P(b_, zb), P(b_, top + hh), P(a, top + hh)], [(0, 0), (L, 0), (L, hh), (0, hh)], k); I.extend(I[-6:][::-1])
            e = .14 if dur else 0; c5 = [o + u * s_ * (a2 + e) + v * t_ * (b2 + e) for s_, t_ in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            if dur:
                for a, b_ in zip(c5, c5[1:] + c5[:1]): L = math.hypot(*(b_ - a)); quad(V, I, [P(a, top + hh), P(b_, top + hh), P(b_, top + hh + .2), P(a, top + hh + .2)], [(0, 0), (L, 0), (L, .2), (0, .2)], (31.1, 0)); I.extend(I[-6:][::-1])
                p = o + u * (a2 + .02) * (1 if j % 2 else -1); w = min(.45, b2 - .2)
                if w > .3: quad(V, I, [P(p - v * w, top + .05), P(p + v * w, top + .05), P(p + v * w, top + min(2.05, hh - .1)), P(p - v * w, top + min(2.05, hh - .1))], [(0, 0), (1, 0), (1, 1), (0, 1)], (30.1, 0)); I.extend(I[-6:][::-1])
            ps = [P(q, top + hh + (.2 if dur else 0)) for q in c5]; uv_ = [tuple(q) for q in c5]; tri(ps[:3], uv_[:3], (12 + roof % 1 + r * .9, 0) if dur else k); tri([ps[0], ps[2], ps[3]], [uv_[0], uv_[2], uv_[3]], (12 + r * .9, 0) if dur else k)
    for t in shapely.constrained_delaunay_triangles(g).geoms:
        cc = np.array(t.exterior.coords)[:3]; tri([(x_, top, z) for x_, z in cc], [(x_, z) for x_, z in cc], rr if not rk else (12 + r * .9, 0))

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
AS, SW, GR, PL, GV, BA, PK, WA, UR, FA, WH, ST, KE, SP, BT = range(15)
def flat(gs): return shapely.union_all([g for g in gs if not g.is_empty]) if gs else Polygon()
def polys(g): return [p for p in shapely.get_parts(g) if p.geom_type == 'Polygon' and p.area > .02] if g.geom_type != 'Polygon' else ([g] if g.area > .02 else [])
G = {}
def moins(a, b):
    try: return a.difference(b)
    except shapely.errors.GEOSException: return shapely.difference(a, b, grid_size=.001)
def tile(k):
    ix, iz = k; x0, z0 = X0 + ix * T, Z0 + iz * T; bx = box(x0, z0, x0 + T, z0 + T); big = bx.buffer(12)
    q = lambda n: [G[n][1][i] for i in G[n][0].query(big, 'intersects')]
    car = shapely.intersection(flat([g for g in q('car')]), bx).simplify(.04)
    sub = lambda a, b: moins(a, b) if not a.is_empty else a
    hole = shapely.intersection(flat(q('trou')), bx); car = sub(car, hole) if not hole.is_empty else car; taken = car.union(hole); L = [(AS, car)]
    for c, n in ((PK, 'park'), (GV, 'trk'), (SW, 'walk'), (WA, 'water'), (BA, 'rail'), (PL, 'tpav'), (GR, 'tgaz'), (PL, 'plaza'), (SP, 'pitch'), (SW, 'path'), (GR, 'grass'), (FA, 'farm'), (PL, 'parvis')):
        g = sub(shapely.intersection(flat(q(n)).simplify(.04), bx), taken)
        if g.is_empty: continue
        L.append((c, g)); taken = taken.union(g)
    # pied de façade : entre la rue et les immeubles, le trottoir va jusqu'au mur
    r_ = 6.0 if math.hypot(x0 + T / 2, z0 + T / 2) < 1500 else 2.2
    f_ = [b[0][0] for a_ in (-1, 0, 1) for c_ in (-1, 0, 1) for b in G['bld'].get((ix + a_, iz + c_), []) if b[0][0].distance(bx) < 8]
    if f_ and G['front']:
        g = sub(shapely.intersection(shapely.intersection(flat(q('front')).buffer(r_, quad_segs=2), flat(f_).buffer(r_, quad_segs=2)), bx), taken)
        if not g.is_empty: L.append((SW, g)); taken = taken.union(g)
    ur = bx.difference(taken); bits = [w for w in polys(ur) if w.area < 120 and w.buffer(-2.2).is_empty or w.area < 25] if G['front'] else []
    if bits and len(G['front'][0].query(bx, 'intersects')): L.append((SW, flat(bits))); ur = ur.difference(flat(bits))      # miettes entre deux trottoirs
    L.append((UR, ur))
    lowu = shapely.union_all([g for c, g in L if c in (AS, PK, GV) and not g.is_empty]); ring = shapely.intersection(lowu.buffer(.15, join_style='mitre', mitre_limit=2).difference(lowu), bx) if not lowu.is_empty else lowu; ring = sub(ring, hole)      # dessus des bordures
    if not ring.is_empty: L = [(c, g if c in (AS, PK, GV, WA) else moins(g, ring)) for c, g in L]; L.append((KE, shapely.intersection(ring, shapely.union_all([g for c, g in L if c == WA])) if 0 else ring))
    P, C, I, turn = [], [], [], []
    ras = np.full((400, 400), UR, np.uint8); rx, rz = np.meshgrid(x0 + .25 + np.arange(400) * .5, z0 + .25 + np.arange(400) * .5)
    lowp = []; levee = []
    def add(tris, y, c):
        for t in tris:
            cc = np.array(t.exterior.coords)[:3]
            if (cc[1][0] - cc[0][0]) * (cc[2][1] - cc[0][1]) < (cc[1][1] - cc[0][1]) * (cc[2][0] - cc[0][0]): cc = cc[::-1]
            b = len(P); P.extend((x, y, z) for x, z in cc); C.extend([(c, 0)] * 3); I.extend((b, b + 1, b + 2))
            if c in (AS, PK, SW, PL, KE): turn.append((b, *cc.mean(0)))
    # mailles de 20 m, redécoupées jusqu'à 5 m là où le terrain se courbe
    lx, lz = np.meshgrid(x0 + np.arange(81) * 2.5, z0 + np.arange(81) * 2.5); hl = hgt(lx, lz); cells = []
    def part_(i, j, n):
        h = hl[j:j + n + 1, i:i + n + 1]; u, v = np.meshgrid(np.linspace(0, 1, n + 1), np.linspace(0, 1, n + 1)); e = np.abs(h - (h[0, 0] * (1 - u) * (1 - v) + h[0, -1] * u * (1 - v) + h[-1, 0] * (1 - u) * v + h[-1, -1] * u * v)).max()
        if n > 2 and e > .045: [part_(i + a, j + b, n // 2) for a in (0, n // 2) for b in (0, n // 2)]
        else: cells.append(box(x0 + i * 2.5, z0 + j * 2.5, x0 + (i + n) * 2.5, z0 + (j + n) * 2.5))
    [part_(i, j, 8) for i in range(0, 80, 8) for j in range(0, 80, 8)]
    for c, g in L:
        low = c in (AS, PK, GV)
        if low: lowp.append(g)
        y = 0 if low else KERB if c != WA else -.9
        for p in polys(g):
            if not p.is_valid: p = shapely.make_valid(p)
            shapely.prepare(p)
            for e in cells:
                if not p.intersects(e): continue
                if p.contains(e): add([Polygon([(e.bounds[0], e.bounds[1]), (e.bounds[2], e.bounds[1]), (e.bounds[2], e.bounds[3])]), Polygon([(e.bounds[0], e.bounds[1]), (e.bounds[2], e.bounds[3]), (e.bounds[0], e.bounds[3])])], y, c); continue
                for s in polys(p.intersection(e)): add(shapely.constrained_delaunay_triangles(s).geoms, y, c)
            if c != UR: ras[shapely.contains_xy(p, rx, rz)] = c if c != KE else SW
    nsol = len(I)
    # bordures de trottoir et murs de quai
    def skirt(g, y0_, y1_, c):
        for p in polys(g):
            for R in rings(p.simplify(.04)):
                R = shapely.get_coordinates(LineString(R).segmentize(6))
                for a, b in zip(R[:-1], R[1:]):
                    m = (a + b) / 2
                    if min(m[0] - x0, x0 + T - m[0], m[1] - z0, z0 + T - m[1]) < .01 or not hole.is_empty and hole.distance(Point(m)) < .04: continue
                    s = len(P); P.extend([(a[0], y0_, a[1]), (b[0], y0_, b[1]), (b[0], y1_, b[1]), (a[0], y1_, a[1])]); C.extend([(c, (math.atan2(b[1] - a[1], b[0] - a[0]) / (math.pi / 2)) % 2)] * 4); I.extend((s, s + 1, s + 2, s, s + 2, s + 3, s, s + 2, s + 1, s, s + 3, s + 2))
    low = flat(lowp)
    if not low.is_empty: skirt(low, 0, KERB, KE)
    w = [g for c, g in L if c == WA]
    if w: skirt(w[0], -.95, KERB, KE)
    # tabliers : mêmes matières que le sol, à leur altitude
    Pt = G['pont']; dal = [box(x0 + i * 5, z0 + j * 5, x0 + i * 5 + 5, z0 + j * 5 + 5) for i in range(40) for j in range(40)]
    def leve(n0, g, up=0): levee.append((n0, len(P), g, up))
    for i in G['tab'][0].query(bx, 'intersects'):
        c, g, y, gi = G['tab'][1][i]; g = shapely.intersection(g, bx).simplify(.02); n0 = len(P)
        for p in polys(g):
            shapely.prepare(p)
            for e in dal:
                if p.intersects(e): [add(shapely.constrained_delaunay_triangles(s).geoms, y, c) for s in polys(p.intersection(e))]
        if c == AS: skirt(g, 0, KERB, KE)
        leve(n0, gi)
    for p in polys(hole): ras[shapely.contains_xy(p, rx, rz)] = AS
    for a_ in (-1, 0, 1):       # intérieur des bâtiments : on n'y marche pas
        for c_ in (-1, 0, 1):
            for b in G['bld'].get((ix + a_, iz + c_), []):
                g = b[0][0]; e = g.bounds
                if b[0][1] in (6, 14, 18) and g.area < 60 or e[2] < x0 or e[0] > x0 + T or e[3] < z0 or e[1] > z0 + T: continue
                i0, i1, j0, j1 = (int(np.clip(v, 0, 400)) for v in ((e[0] - x0) * 2, (e[2] - x0) * 2 + 1, (e[1] - z0) * 2, (e[3] - z0) * 2 + 1)); m_ = shapely.contains_xy(g, rx[j0:j1, i0:i1], rz[j0:j1, i0:i1]); ras[j0:j1, i0:i1][m_] = BT
    if turn:       # les matières suivent la rue la plus proche
        t_ = np.array(turn); Q = shapely.points(t_[:, 1:]); tr, ln = G['axes']; near = np.zeros(len(t_), int); w_ = tr.query_nearest(Q, all_matches=False); near[w_[0]] = w_[1]; ln = ln[near]; d_ = shapely.line_locate_point(ln, Q)
        a_, b_ = (shapely.get_coordinates(shapely.line_interpolate_point(ln, np.maximum(d_ + e, 0))) for e in (-.6, .6)); an = np.arctan2(b_[:, 1] - a_[:, 1], b_[:, 0] - a_[:, 0]) / (math.pi / 2) % 2
        for (b, *_), e in zip(turn, an): C[b] = C[b + 1] = C[b + 2] = (C[b][0], e)
    # entre deux mailles de finesse différente, et au bord du carreau, un liseré de 8 cm vers le bas : pas de fente
    if nsol:
        A_ = np.round(np.array(P), 2); t_ = np.array(I[:nsol]).reshape(-1, 3); e_ = np.vstack([t_[:, [0, 1]], t_[:, [1, 2]], t_[:, [2, 0]]]); p_, q_ = A_[e_[:, 0]], A_[e_[:, 1]]
        sur = lambda k_: (np.abs(p_[:, k_] - q_[:, k_]) < .006) & (np.abs(p_[:, k_] / 2.5 - np.round(p_[:, k_] / 2.5)) < .003); m_ = np.flatnonzero(sur(0) | sur(2)); p_, q_ = p_[m_], q_[m_]; s_ = (p_[:, 0] > q_[:, 0]) | (p_[:, 0] == q_[:, 0]) & (p_[:, 2] > q_[:, 2]); K_ = np.where(s_[:, None], np.hstack([q_, p_]), np.hstack([p_, q_]))
        _, f_, n_ = np.unique(K_, axis=0, return_index=True, return_counts=True)
        for a, b in e_[m_[f_[n_ == 1]]]:
            if C[a][0] == WA: continue
            s = len(P); u_, v_ = P[a], P[b]; P.extend([u_, v_, (v_[0], v_[1] - .08, v_[2]), (u_[0], u_[1] - .08, u_[2])]); C.extend([(C[i_][0], C[i_][1] + 4) for i_ in (a, b, b, a)]); I.extend((s, s + 1, s + 2, s, s + 2, s + 3, s, s + 2, s + 1, s, s + 3, s + 2))
    # peinture : bandes, pointues pour les flèches
    for a, b, wd, c, y, hp in G['paint'].get(k, []):
        d = np.array(b) - a; L_ = math.hypot(*d); n = np.array([-d[1], d[0]]) / max(L_, .01) / 2; n0, n1 = (n * wd[0], n * wd[1]) if isinstance(wd, tuple) else (n * wd, n * wd)
        m = max(1, math.ceil(L_ / 5)); s0 = len(P)
        for i in range(m):
            p, q_ = np.array(a) + d * i / m, np.array(a) + d * (i + 1) / m
            s = len(P); P.extend([(*r_[:1], y, *r_[1:]) for r_ in (p - n0, q_ - n1, q_ + n1, p + n0)]); C.extend([(c, 0)] * 4); I.extend((s, s + 1, s + 2, s, s + 2, s + 3))
        if hp: leve(s0, hp - 1, .004)
    P = np.array(P); yr = P[:, 1].copy(); P[:, 1] += hgt(P[:, 0], P[:, 2])
    for a, b, g, u in levee:
        if b > a: P[a:b, 1] = yr[a:b] + Pt.y(P[a:b, 0], P[a:b, 2], g) + u
    far_ = np.abs(P[:, [0, 2]] - [x0 + T / 2, z0 + T / 2]).max(); assert far_ < T / 2 + 20, ('sommet hors de la tuile', k, far_)
    V, J, W = ([], [], []), [], []; Gr = (([], [], []), []); WD = []
    for i in G['des'][0].query(bx, 'intersects'):        # dessous des tabliers
        g, gi = G['des'][1][i]; ep = Po.EP[Pt.g[gi][0]['w']['kind']]
        for p in polys(shapely.intersection(g, bx)):
            for e in dal:
                if not p.intersects(e): continue
                for s_ in polys(p.intersection(e)):
                    for t in shapely.constrained_delaunay_triangles(s_).geoms:
                        c_ = np.array(t.exterior.coords)[:3]; y_ = Pt.y(c_[:, 0], c_[:, 1], gi) - ep; n0 = len(V[0]); V[0].extend((a[0], h, a[1]) for a, h in zip(c_, y_)); V[1].extend((a[0], a[1]) for a in c_); V[2].extend([(28.5, 1)] * 3); J += [n0, n0 + 1, n0 + 2] if (c_[1][0] - c_[0][0]) * (c_[2][1] - c_[0][1]) > (c_[1][1] - c_[0][1]) * (c_[2][0] - c_[0][0]) else [n0, n0 + 2, n0 + 1]
    for MV, MI, RV, RI, MW, MD in G['ouv'].get(k, []):
        for T_, I_, V_, N_ in ((V, J, MV, MI), (*Gr, RV, RI)):
            n0 = len(T_[0]); I_ += [i + n0 for i in N_]
            for a, b in zip(T_, V_): a.extend(b)
        W += MW; WD += MD
    for b, rd in G['bld'].get(k, []):
        if b[1] == 18: gate(b[0], V, J, W); continue
        mesh(b, rd, V, J, W, True, Gr)
        if b[1] == 14: facade(V, J)
    for MV, MI, MW in G['mon'].get(k, []):
        n0 = len(V[0]); J += [i + n0 for i in MI]; W += MW
        for a, b in zip(V, MV): a.extend(b)
    for ring, hh, ks in G['fence'].get(k, []):
        for a, b in zip(ring[:-1], ring[1:]):
            y = [float(hgt(*a)), float(hgt(*b))]; Lf = math.hypot(b[0] - a[0], b[1] - a[1]); q3 = lambda h0, h1: [(a[0], y[0] + h0, a[1]), (b[0], y[1] + h0, b[1]), (b[0], y[1] + h1, b[1]), (a[0], y[0] + h1, a[1])]
            W.append((*a, *b))
            if ks in ('hedge', 'wall'): quad(V, J, q3(-.3, hh), [(0, 0), (Lf, 0), (Lf, hh), (0, hh)], ((9 if ks == 'hedge' else 8) + .5, 1)); J += J[-6:][::-1]; continue
            lo = 0.1
            if ks == 'pont': lo = .12
            elif ks == 'fence' and rnd('f%.0f' % (a[0] / 60)) < .4: lo = .5; quad(V, J, q3(-.3, lo), [(0, 0), (Lf, 0), (Lf, lo), (0, lo)], (8.5, 1)); J += J[-6:][::-1]
            quad(*Gr, q3(lo, hh + lo * .5), [(0, 0), (Lf, 0), (Lf, hh), (0, hh)], (6.3 if ks == 'pont' else 4.3 if lo > .2 else 5.3, hh))
    for a, b, ya, yb in G['fil'].get(k, []):       # ligne aérienne du tramway
        y = [float(hgt(*a)) + ya, float(hgt(*b)) + yb]; quad(*Gr, [(a[0], y[0], a[1]), (b[0], y[1], b[1]), (b[0], y[1] + .05, b[1]), (a[0], y[0] + .05, a[1])], [(0, 0), (1, 0), (1, 1), (0, 1)], (7, 0))
    org = np.array([x0 + T / 2, 0, z0 + T / 2])
    f = lambda a, w_: np.array(a, dtype=np.float64).reshape(-1, w_)
    qz = lambda a: (np.round((f(a, 3) - org) * 64) / 64).astype('<f4').tobytes()
    q2 = lambda a: (np.round(f(a, 2) * 256) / 256).astype('<f4').tobytes()
    pts = np.array(G['pts'].get(k, []), dtype='<f4').reshape(-1, 4); ww = np.array(W, dtype='<f4').reshape(-1, 4)
    # normales : une par facette, sur quatre octets
    vp = f(V[0], 3); ix_ = np.array(J, int).reshape(-1, 3); nm_ = np.zeros((len(vp), 4)); 
    if len(ix_): fn = np.cross(vp[ix_[:, 1]] - vp[ix_[:, 0]], vp[ix_[:, 2]] - vp[ix_[:, 0]]); fn /= np.maximum(np.linalg.norm(fn, axis=1), 1e-9)[:, None]; [nm_.__setitem__((ix_[:, e], slice(0, 3)), fn) for e in range(3)]
    nb = np.round(nm_ * 127).astype('i1').tobytes()
    wd = np.array(WD, dtype='<f4').reshape(-1, 5); raw = struct.pack('<9i', len(P), len(I), len(V[0]), len(J), len(ww), len(pts), len(Gr[0][0]), len(Gr[1]), len(wd)) + qz(P) + q2(C) + np.array(I, '<i4').tobytes() + qz(V[0]) + q2(V[1]) + q2(V[2]) + nb + np.array(J, '<i4').tobytes() + ww.tobytes() + pts.tobytes() + ras.tobytes() + qz(Gr[0][0]) + q2(Gr[0][1]) + q2(Gr[0][2]) + np.array(Gr[1], '<i4').tobytes() + wd.tobytes()
    return k, len(raw), zstandard.ZstdCompressor(level=19).compress(raw), (len(P), len(V[0]), len(pts))

def main():
    B = buildings(); print('bâtiments', len(B))
    nodes, edges, names, paths, rails = roads([b[0] for b in B]); print('rues', len(edges), 'noeuds', len(nodes))
    ways = voies(edges, paths, rails); eau = [shapely.make_valid(geo(x['geometry'])) for x in load('water') if 'olygon' in geo(x['geometry']).geom_type]
    pont = Po.Ponts(D, H, hgt, BASE, RS, RX0, geo); pont.corrige(ways, eau); pont.sculpte([w for w in ways if w['kind'] in (Po.ROUTE, Po.RAIL)]); pont.batir(ways, eau); print('ponts', len(pont.g))
    lay2, dessous, trous = pont.surfaces(KERB, AS, SW, BA, PL, KE); tab = shapely.union_all([p['poly'] for p in pont.p]); tabt = STRtree([p['poly'].buffer(.6) for p in pont.p]); part = {}
    for p in pont.p: part.setdefault(id(p['w']), []).append(p['poly'].buffer(.05))
    de = {w['id']: w for w in ways if w['id'] >= 0}
    def sol(w, g): return g.difference(shapely.union_all(part[id(w)])) if id(w) in part else g          # ce qui est sur un tablier quitte le sol
    def up(i, s_): return 0 if i not in de or id(de[i]) not in part else (lambda q: 0 if q is None else q + 1)(pont.sur(de[i], s_))
    lines = [LineString(e[7]) for e in edges]; drv = [i for i, e in enumerate(edges) if e[8] not in ('service', 'track')]
    et = STRtree(lines); dt = STRtree([lines[i] for i in drv])
    car = [q for q in (sol(de[i], l.buffer(e[5] / 2, quad_segs=3)) if i in de else l.buffer(e[5] / 2, quad_segs=3) for i, (l, e) in enumerate(zip(lines, edges)) if e[8] not in ('pedestrian', 'track')) if not q.is_empty]
    walk = [sol(de[i], l.buffer(e[5] / 2 + WALK[e[8]], quad_segs=3)) for i, (l, e) in enumerate(zip(lines, edges)) if WALK[e[8]] and i in de]
    lay = {'car': car, 'walk': walk, 'trk': [l.buffer(e[5] / 2, quad_segs=2) for l, e in zip(lines, edges) if e[8] == 'track'],
        'path': [sol(w, w['l'].buffer(1.0, quad_segs=2)) for w in ways if w['kind'] == Po.PIED and w['id'] < 0], 'park': [], 'plaza': [sol(de[i], l.buffer(e[5] / 2, quad_segs=3)) for i, (l, e) in enumerate(zip(lines, edges)) if e[8] == 'pedestrian' and i in de],
        'rail': [sol(w, w['l'].buffer(2.0, cap_style='flat')) for w in ways if w['kind'] == Po.RAIL], 'tpav': [], 'tgaz': [], 'water': [], 'grass': [], 'farm': [], 'pitch': []}
    tv = shapely.union_all([sol(w, w['l'].buffer(1.5, cap_style='flat')) for w in ways if w['kind'] == Po.TRAM]); pv = shapely.union_all([g.buffer(5.5) for g, e in zip(lines, edges) if e[8] == 'pedestrian'])
    lay['parvis'] = [(lambda q: q.difference(tab) if q.intersects(tab) else q)(g.buffer(11, cap_style='flat')) for g, e in zip(lines, edges) if e[8] == 'pedestrian']       # rues piétonnes pavées de façade à façade
    lay['tpav'] = list(shapely.get_parts(shapely.intersection(tv, pv))); lay['tgaz'] = list(shapely.get_parts(shapely.difference(tv, pv)))      # plate-forme du tramway : pavée dans les rues piétonnes, engazonnée ailleurs
    pts, paint, fence = {}, {}, {}
    key = lambda p: (int((p[0] - X0) // T), int((p[1] - Z0) // T))
    ok = lambda k: 0 <= k[0] < NX and 0 <= k[1] < NZ
    def pt(t, x, z, a=0.0):
        if not ok(key((x, z))): return
        q = tabt.query(Point(x, z), 'within')
        if len(q):       # sur un pont : lampadaires et signaux montent sur le tablier, arbres et voitures garées disparaissent
            k_ = {pont.p[i]['w']['kind'] for i in q}
            if t in (4, 5, 19) or t == 10 and Po.TRAM not in k_ or k_ == {Po.RAIL}: return
            t += 100
        pts.setdefault(key((x, z)), []).append((t, x, z, a))
    def band(a, b, w, c=WH, y=.014, h=0):
        k = key(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2))
        if ok(k): paint.setdefault(k, []).append((np.array(a), np.array(b), w, c, y, h))
    cartree = STRtree(car); btree = STRtree([b[0] for b in B])
    free = lambda p, m=.5: not len(cartree.query(p, 'dwithin', m)) and not len(btree.query(p, 'dwithin', m))
    marks = {}
    for x in load('land_use') + load('water') + load('land'):
        g = geo(x['geometry']); c, s = x['class'], x['subtype']
        area = g.geom_type in ('Polygon', 'MultiPolygon')
        if s in ('river', 'canal', 'stream', 'water', 'pond', 'reservoir', 'human_made') and area: lay['water'].append(shapely.make_valid(g))
        elif area:
            g = shapely.make_valid(g)
            if c in ('grass', 'park', 'garden', 'flowerbed', 'village_green', 'cemetery', 'allotments', 'recreation_ground', 'wood', 'forest', 'scrub', 'grassland', 'greenfield', 'meadow', 'shrubbery', 'heath', 'golf_course', 'playground', 'wetland'): lay['grass'].append(g)
            elif c in ('farmland', 'vineyard', 'orchard'): lay['farm'].append(g)
            elif c in ('pedestrian', 'plaza', 'schoolyard'): lay['plaza'].append(g)
            elif c in ('pitch', 'track'): lay['pitch'].append(g)
    # arbres relevés au laser, un par un ; le tronc est écarté de la chaussée quand seule la cime la surplombe
    nt = 0
    for x, z, h in np.load(f'{D}/ign/arbres.npy'):
        p = Point(x, z)
        if not free(p, .45):
            q = [c for r_ in (1.2, 2.4, 3.4) for a in np.arange(0, 6.28, .79) for c in [Point(x + r_ * math.cos(a), z + r_ * math.sin(a))] if free(c, .45)][:1]
            if not q: continue
            p = q[0]
        pt(5, p.x, p.y, float(h)); nt += 1
    print('arbres', nt)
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
    MOB = {'waste_basket': 11, 'fire_hydrant': 12, 'bicycle_parking': 13, 'post_box': 14, 'recycling': 15, 'charging_station': 16, 'block': 18}      # mobilier relevé dans la rue
    def face(g, mx=25):        # angle d'un objet tourné vers la rue
        i = dt.query_nearest(g, max_distance=mx)
        if not len(i): return 0.0
        p = lines[drv[i[0]]].interpolate(lines[drv[i[0]]].project(g)); return math.atan2(-(p.y - g.y), -(p.x - g.x))
    def panel(k_, p, d, side=1, back=0.0, w=None):    # panneau au bord droit de la chaussée, face au conducteur qui roule selon d
        n = np.array([-d[1], d[0]]) * side
        for u in (.5, 1.0, 1.7):
            o = p + n * (w / 2 + u) - d * back
            if free(Point(o), .22): pt(30 + k_, *o, math.atan2(-d[1], -d[0])); return True
        return False
    for x in load('infrastructure'):
        c = x['class']; g = geo(x['geometry']); tg = dict(x['source_tags'] or [])
        if c == 'crossing':
            if tg.get('crossing') == 'unmarked' or tg.get('crossing:markings') == 'no': continue
            s = snap(g, 2)
            if s:
                i, p, d, _ = s; n = np.array([-d[1], d[0]]); w = edges[i][5]; m = max(2, int((w - .4) / 1.0))
                for q in range(m): o = p + n * ((q + .5) * w / m - w / 2); band(o - d * 1.4, o + d * 1.4, .5, h=up(i, s[3]))
                marks.setdefault(i, []).append(s[3])
                if edges[i][8] in ('primary', 'secondary', 'tertiary', 'residential') and rnd('z%d' % i) < .55: panel(3, p, d, 1, 2.0, w); edges[i][2] or panel(3, p, -d, 1, 2.0, w)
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
                    for q in range(m): z = l0 + (l1 - l0) * (q + .25) / m; band(z, z + (l1 - l0) / m * .5, .3, h=up(i, s[3]))
                else: band(l0, l1, .45 if c == 'stop' else .3, h=up(i, s[3]))
                if c == 'traffic_signals':
                    sig.append((*p, a, i))
                    for m in range(1 if w / (1 if e[2] else 2) < 5 else 2):        # flèches directionnelles avant la ligne
                        lw = w / (1 if e[2] else 2) / (1 if w / (1 if e[2] else 2) < 5 else 2); o = p + n * ((m + .5) * lw - (w / 2 if e[2] else 0))
                        for back in (11.0, 27.0):
                            if s[3] < 30 and lines[i].length < 30: break
                            z = o - d * back
                            if up(i, s[3]) or up(i, min(lines[i].length, s[3] + 20)) or up(i, max(0, s[3] - 30)): break
                            if not car[0].is_empty and not len(cartree.query(Point(z), 'dwithin', 0.0)): break
                            band(z, z + d * 2.6, .16); band(z + d * 2.5, z + d * 3.9, (.62, .02))
                            if m == 0 and w > 5.5: g1 = z + d * .9; g2 = g1 + n * .75 + d * .8; band(g1, g2, .16); band(g2 - (g2 - g1) * .05, g2 + n * .55 + d * .45, (.55, .02))
        elif c == 'street_lamp':
            i = dt.query_nearest(g, max_distance=25); a = 0.0
            if len(i): p = lines[drv[i[0]]].interpolate(lines[drv[i[0]]].project(g)); a = math.atan2(-(p.y - g.y), -(p.x - g.x))
            if tg.get('support') != 'wall' and free(g, .12): pt(0, g.x, g.y, a)
        elif c == 'catenary_mast':
            if free(g, .2): pt(10, g.x, g.y)
        elif c == 'bench':
            if g.geom_type == 'Point' and free(g, .6): pt(8, g.x, g.y, R.random() * 6.28)
        elif c in MOB:
            g = g if g.geom_type == 'Point' else g.centroid
            if free(g, {13: .9, 15: 1.0}.get(MOB[c], .3)): pt(MOB[c], g.x, g.y, face(g))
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
            if l.intersects(tab): l = l.difference(tab.buffer(1.0))
            for s in shapely.get_parts(l):
                if s.geom_type == 'LineString' and s.length > 1:
                    r = s.segmentize(8).coords[:]
                    if ok(key(r[0])): fence.setdefault(key(r[0]), []).append((r, {'fence': 1.25, 'wall': 1.9, 'hedge': 1.35}[c], c))
    # grands parkings : rangées de places de part et d'autre d'allées de 6 m, dans l'axe du terrain, hors des voies, des arbres et des bâtiments
    sp_ = [shapely.make_valid(geo(x['geometry'])) for x in load('infrastructure') if x['class'] == 'parking_space']; spt = STRtree(sp_); tr_ = [Point(q[1], q[2]) for v_ in pts.values() for q in v_ if q[0] in (1, 2, 3, 5, 0)]; trt = STRtree(tr_); npl = 0
    for g in [p for g in lay['park'] for p in shapely.get_parts(g) if p.geom_type == 'Polygon' and p.area > 260]:
        if len(spt.query(g, 'intersects')) > 3: continue
        o = obb(g); L_ = np.hypot(*(o[1] - o[0])); W_ = np.hypot(*(o[2] - o[1])); u = (o[1] - o[0]) / L_; v = (o[2] - o[1]) / W_; q = g.buffer(-.4); shapely.prepare(q); plein_ = .35 + .5 * rnd('k%.0f%.0f' % tuple(o[0])); y = .5; row = 0
        while y + 4.9 < W_:
            prev = False
            for i in range(int((L_ - 1) / 2.5)):
                c0 = o[0] + u * (.5 + i * 2.5) + v * y; P = Polygon([c0, c0 + u * 2.5, c0 + u * 2.5 + v * 4.9, c0 + v * 4.9])
                if not q.contains(P) or len(cartree.query(P, 'dwithin', .3)) or len(btree.query(P, 'dwithin', 1.2)) or len(trt.query(P, 'dwithin', .5)) or P.intersects(tab): prev = False; continue
                if not prev: band(c0, c0 + v * 4.9, .1)
                band(c0 + u * 2.5, c0 + u * 2.5 + v * 4.9, .1); prev = True; npl += 1
                if R.random() < plein_: m = c0 + u * 1.25 + v * (2.45 + R.uniform(-.2, .2)); d = v if row % 2 else -v; d = -d if R.random() < .25 else d; pt(4, *m, math.atan2(-d[1], -d[0]) + R.uniform(-.03, .03)); ncar += 1
            y += 10.9 if row % 2 == 0 else 4.95; row += 1
    print('places de parking', npl)
    # éclairage : les rues sans lampadaire relevé en reçoivent, un tous les 28 m, en quinconce
    lamps = [Point(q[1], q[2]) for v_ in pts.values() for q in v_ if q[0] == 0]; lt = STRtree(lamps); extra = 0
    for i in drv:
        e, l = edges[i], lines[i]
        if e[8] in ('motorway', 'trunk') or l.length < 16: continue
        off = e[5] / 2 + .6 if e[8] != 'pedestrian' else 6.1 if tv.distance(l) < 4 else e[5] / 2 + .2
        for j, s in enumerate(np.arange(9, l.length - 6, 28.0)):
            a, b = l.interpolate(s), l.interpolate(s + 1); d = np.array([b.x - a.x, b.y - a.y]); n = np.array([-d[1], d[0]]) * (1 if j % 2 else -1)
            o = np.array([a.x, a.y]) + n * off; P = Point(o)
            if len(lt.query(P, 'dwithin', 32)) or not free(P, .35) or e[8] == 'pedestrian' and tv.distance(P) < 1.2: continue
            pt(0, *o, math.atan2(n[1], n[0])); extra += 1
    print('lampadaires ajoutés', extra)
    # sens uniques, sens interdits, zones 30, stationnement
    seen = []
    def once(p, k_, r_): 
        if any(k_ == q[0] and abs(q[1] - p[0]) < r_ and abs(q[2] - p[1]) < r_ for q in seen): return False
        seen.append((k_, *p)); return True
    for i in drv:
        e, l = edges[i], lines[i]
        if l.length < 22 or e[8] in ('motorway', 'trunk', 'pedestrian'): continue
        P_ = lambda s_: np.array(l.interpolate(s_).coords[0]); d0 = P_(4) - P_(1); d0 /= np.hypot(*d0); L_ = l.length; d1 = P_(L_ - 1) - P_(L_ - 4); d1 /= np.hypot(*d1)
        if e[2]:
            if e[1] in jn and once(nodes[e[1]], 1, 14): panel(1, P_(L_ - 7), -d1, 1, 0, e[5]); panel(1, P_(L_ - 7), -d1, -1, 0, e[5])
            if e[0] in jn and rnd('u%d' % i) < .6 and once(nodes[e[0]], 2, 20): panel(2, P_(8), d0, 1, 0, e[5])
        if e[3] <= 30 and e[0] in jn and rnd('v%d' % i) < .22 and once(nodes[e[0]], 0, 90): panel(0, P_(11), d0, 1, 0, e[5])
        if e[8] in ('residential', 'tertiary') and rnd('w%d' % i) < .14: panel(5 if rnd('y%d' % i) < .6 else 4, P_(L_ * .5), d0, 1, 0, e[5])
    # stationnement le long des rues résidentielles assez larges
    for i, e in enumerate(edges):
        l = lines[i]
        if e[8] in ('residential', 'tertiary', 'unclassified') and l.length > 34 and rnd('s%d' % i) < .75:
            side = 1 if rnd('c%d' % i) < .5 or e[2] else -1; bays = []
            for s in np.arange(11, l.length - 13, 5.6):
                if up(i, s) or up(i, s + 5.4): continue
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
                if not any(abs(s - m) < 4 for m in marks.get(i, [])): band((p.x, p.y), (q.x, q.y), .13, h=up(i, s + 1.5))
            if fast and b - a > 4:
                for o in (e[5] / 2 - .3, -e[5] / 2 + .3):
                    r = shapely.ops.substring(l, a, b).offset_curve(o) if hasattr(shapely, 'ops') else l.offset_curve(o)
                    for r in shapely.get_parts(r):
                        r = np.array(r.segmentize(5 if i in de and id(de[i]) in part else 40).coords)
                        for p, q in zip(r[:-1], r[1:]): band(p, q, .18, h=up(i, lines[i].project(Point((p + q) / 2))))
    for w in ways:
        if w['kind'] not in (Po.RAIL, Po.TRAM): continue
        for o in (-.72, .72):
            for r in shapely.get_parts(w['l'].offset_curve(o)):
                r = shapely.get_coordinates(r.segmentize(5 if id(w) in part else 40))
                for p, q in zip(r[:-1], r[1:]): gp = pont.sur(w, w['l'].project(Point((p + q) / 2))) if id(w) in part else None; band(p, q, .07, ST, KERB + .13 if w['kind'] == Po.RAIL else KERB + .01, 0 if gp is None else gp + 1)
    SH = ('store', 'shop', 'restaurant', 'eatery', 'bakery', 'bank', 'cafe', 'coffee', 'bar', 'pharmacy', 'salon', 'beauty', 'market', 'boutique', 'hotel', 'florist', 'flowers', 'laundry', 'optic', 'real_estate', 'travel_service', 'winery', 'auto_dealer', 'gym')
    PL_ = [p for p in load('place') if (p['confidence'] or 0) > .5 and any(k in str(p.get('basic_category')) + str(p.get('taxonomy')) for k in SH)]; shops = [geo(p['geometry']) for p in PL_]
    DB = dress(B, shops)
    # abris de bus et de tramway dessinés comme des bâtiments : le mobilier les remplace
    ar = STRtree([geo(x['geometry']).centroid for x in load('infrastructure') if x['class'] in ('bus_stop', 'platform')]); n0 = len(DB); DB = [b for b in DB if not (b[1] == 6 and b[0].area < 60 and len(ar.query(b[0], 'dwithin', 9 if b[11].get('auvent') else 4)))]; print('abris retirés', n0 - len(DB))
    print('auvents', sum('auvent' in b[11] for b in DB)); print('commerces', sum(b[4] for b in DB), 'voitures', ncar)
    # enseignes : vrais noms des commerces, posés sur le mur de rue le plus proche
    import re
    bg = [b[0] for b in DB]; bt_ = STRtree(bg); used = {}; signs = {}; ns = 0
    def front(g, P):
        best = None
        for R_ in rings(g)[:1]:
            for a, q in zip(R_[:-1], R_[1:]):
                L_ = math.hypot(*(q - a))
                if L_ < 2.6: continue
                m = (a + q) / 2; o = np.array([(q - a)[1], -(q - a)[0]]) / L_; i = dt.query_nearest(Point(m), max_distance=22)
                if not len(i): continue
                f_ = lines[drv[i[0]]]; f_ = np.array(f_.interpolate(f_.project(Point(m))).coords[0]) - m
                if abs(f_ @ o) < .75 * math.hypot(*f_): continue
                if f_ @ o < 0: o = -o
                if len(bt_.query(LineString([m + o * .4, m + o * 2.5]), 'intersects')): continue
                u = (q - a) / L_; s_ = float(np.clip((np.array(P.coords[0]) - a) @ u, 0, L_)); dd = math.hypot(*(a + u * s_ - P.coords[0])) + math.hypot(*f_) * .15
                if best is None or dd < best[0]: best = (dd, a, u, L_, o, s_)
        return best
    for p, P in sorted(zip(PL_, shops), key=lambda q: -(q[0]['confidence'] or 0)):
        nm = re.split(r' [-–|:/] |\(|,', (p['names'] or {}).get('primary') or '')[0].strip(); nm = re.sub(r'\s+(Reims|REIMS|reims)(\s+.*)?$', '', nm)
        if not 2 < len(nm) < 25 or not re.fullmatch(r"[\w '’&.+!éèêàçôîûëïüÉÈ°-]+", nm) or not ok(key(P.coords[0])): continue
        i = bt_.query_nearest(P, max_distance=7)
        if not len(i): continue
        b = DB[i[0]]
        if b[1] in (5, 6, 14, 18) or b[3] < 2.6: continue
        f_ = front(b[0], P)
        if not f_: continue
        _, a, u, L_, o, s_ = f_; fh = b[3] / max(b[2], 1); big = b[1] == 4; hh = 1.1 if big else .46; w = min(max(len(nm) * hh * .62 + .6, 1.8), L_ - .3); ky = (round(a[0]), round(a[1]))
        if w < len(nm) * hh * .36: continue
        s_ = float(np.clip(s_, w / 2 + .1, L_ - w / 2 - .1)); ok_ = False
        for dv in (0, 1, -1, 2, -2, 3, -3):
            z = s_ + dv * (w * .6 + .4)
            if w / 2 <= z <= L_ - w / 2 and all(abs(z - y) > (w + w1) / 2 + .15 for y, w1 in used.get(ky, [])): ok_ = True; break
        if not ok_: continue
        used.setdefault(ky, []).append((z, w)); c = a + u * z + o * .10; y = min(b[3] - .8, 6.5) if big else min(fh * .845, 3.6) if b[2] > 1 else min(fh - .45, 3.4)
        if y < 2.1 or b[11].get('auvent'): continue
        yc = float(hgt(*b[11]['c'])); y += assise(b[0], lines[drv[dt.query_nearest(b[0].centroid, max_distance=40)[0]]] if len(dt.query_nearest(b[0].centroid, max_distance=40)) else None, yc) - float(hgt(*c))
        ct = str(p.get('basic_category')); kd = 1 if 'pharmacy' in ct else 2 if 'bank' in ct else 3 if any(k in ct for k in ('restaurant', 'eatery', 'bar', 'coffee')) else 4 if 'hotel' in ct else 0
        signs.setdefault('%d_%d' % key(c), []).append([round(float(c[0]), 2), round(float(c[1]), 2), round(y, 2), round(math.atan2(o[0], o[1]), 3), round(w, 2), hh, nm, kd]); ns += 1
        if kd == 3 and not big:       # terrasse si le trottoir est assez large
            for t in (-1, 1):
                z = a + u * (s_ + t * 1.3) + o * 1.5
                if free(Point(z), 1.0 if t < 0 else .9) and not len(btree.query(Point(z), 'dwithin', .8)) and rnd('t%.1f' % z[0]) < .8: pt(19, *z, math.atan2(-o[1], -o[0]))
    print('enseignes', ns)
    # plaques de rue au coin des immeubles
    plaq = {}; npq = 0
    for i in drv:
        e, l = edges[i], lines[i]
        if not names[e[6]] or l.length < 14 or e[8] in ('motorway', 'trunk'): continue
        for n_, s_, t in ((e[0], 7.5, 1), (e[1], l.length - 7.5, -1)):
            if n_ not in jn: continue
            p = np.array(l.interpolate(s_).coords[0]); q = np.array(l.interpolate(s_ + .5).coords[0]); d = (q - p) / max(np.hypot(*(q - p)), .01)
            for sd in (1, -1):
                n = np.array([-d[1], d[0]]) * sd; ray = LineString([p, p + n * (e[5] / 2 + 6.5)]); hit = bt_.query(ray, 'intersects')
                if not len(hit): continue
                j = min(hit, key=lambda j: ray.project(Point(ray.intersection(bg[j]).coords[0])) if ray.intersection(bg[j]).geom_type == 'LineString' else 99); x = ray.intersection(bg[j])
                if x.geom_type != 'LineString' or DB[j][3] < 3.2: continue
                c = np.array(x.coords[0]); g = bg[j].exterior; v = g.project(Point(c)); a, b = (np.array(g.interpolate((v + w_) % g.length).coords[0]) for w_ in (-.35, .35)); u = (b - a) / max(np.hypot(*(b - a)), .01); o = np.array([u[1], -u[0]]); o = o if o @ n < 0 else -o
                if abs(u @ d) < .93 or not once(c, e[6] + 1000, 11): continue
                c = c + o * .06; plaq.setdefault('%d_%d' % key(c), []).append([round(float(c[0]), 2), round(float(c[1]), 2), 3.0 if DB[j][4] == 0 else 3.9, round(math.atan2(o[0], o[1]), 3), names[e[6]]]); npq += 1
    print('plaques', npq)
    # tramway : les deux voies mises bout à bout, arrêts, quais et ligne aérienne
    tm = [np.array(g.coords) for g in shapely.get_parts(shapely.line_merge(shapely.union_all([r_[1] for r_ in rails if r_[0] == 'tram']))) if g.length > 20]; tram = []
    def suite(i):
        e_ = tm[i][-1]; d = e_ - tm[i][-2]; d /= np.hypot(*d); r = []
        for j, t in enumerate(tm):
            g_ = t[0] - e_; q = t[1] - t[0]; q /= np.hypot(*q)
            if j != i and np.hypot(*g_) < 26 and q @ d > .6 and g_ @ d > -4: r.append(j)
        return r
    nx_ = [suite(i) for i in range(len(tm))]; tl = [shapely.length(LineString(t)) for t in tm]
    def loin(i, vu):
        b_ = (0, [])
        for j in nx_[i]:
            if j not in vu: q = loin(j, vu | {j}); b_ = max(b_, q)
        return tl[i] + b_[0], [i] + b_[1]
    for st_ in ((-633, -3381), (-1631, 2943)):          # une voie descend vers le sud, l'autre remonte vers le nord
        i0 = [i for i, t in enumerate(tm) if (t[0][1] < t[-1][1]) == (st_[1] < 0)]; _, way = max(loin(i, {i}) for i in i0 if not len(tram) or not any(tram[0].distance(Point(tm[i].mean(0))) < .3 for _ in [0]))
        w_ = np.vstack([tm[i] for i in way]); w_ = LineString([p for i, p in enumerate(w_) if i == 0 or np.hypot(*(p - w_[i - 1])) > .05]); tram.append(w_); print('tram', round(w_.length), w_.coords[0], w_.coords[-1])
    stops = [[], []]; quai = []
    for x in load('infrastructure'):
        tg = dict(x['source_tags'] or [])
        if tg.get('tram') != 'yes': continue
        g = geo(x['geometry'])
        if x['class'] == 'stop_position':
            i = 0 if tram[0].distance(g) < tram[1].distance(g) else 1
            if tram[i].distance(g) < 2.5: stops[i].append([round(tram[i].project(g), 1), (x['names'] or {}).get('primary') or ''])
        elif x['class'] == 'platform':
            g = g if g.geom_type == 'Polygon' else g.buffer(1.3, cap_style='flat'); quai.append(shapely.make_valid(g)); O = obb(g)
            if O is None: continue
            c = O.mean(0); u = (O[1] - O[0]) / np.hypot(*(O[1] - O[0])); i = 0 if tram[0].distance(Point(c)) < tram[1].distance(Point(c)) else 1; z = np.array(tram[i].interpolate(tram[i].project(Point(c))).coords[0]); a = math.atan2(-(z - c)[1], -(z - c)[0]); nm = re.sub('^Reims, ', '', (x['names'] or {}).get('primary') or '')
            for t in (-7, 7): pt(9, *(c + u * t), a)
            pt(11, *(c + u * 2.5), a); pt(8, *(c - u * 2.5), a); plaq.setdefault('%d_%d' % key(c), []).append([round(float(c[0]), 2), round(float(c[1]), 2), 2.75, round(math.atan2((z - c)[0], (z - c)[1]), 3), '#' + nm])
    lay['plaza'] += quai; print('arrêts de tram', [len(q) for q in stops])
    masts = STRtree([Point(q[1], q[2]) for v in pts.values() for q in v if q[0] == 10]); fil = {}; nf = 0
    for w_ in tram:
        z = [np.array(w_.interpolate(t).coords[0]) for t in np.arange(0, w_.length, 12.5)]
        for i, (a, b) in enumerate(zip(z[:-1], z[1:])):
            if len(masts.query(LineString([a, b]), 'dwithin', 24)) and ok(key(a)): fil.setdefault(key(a), []).append((a, b, 5.75, 5.75)); fil[key(a)].append((a, b, 6.9 - .55 * (i % 3 > 0) * (1 if i % 3 < 2 else 1), 6.9 - .55 * ((i + 1) % 3 > 0))); nf += 1
    print('ligne aérienne', nf)
    bld, far, skip = {}, [], 0
    carb = [c.buffer(.35) for c in car]
    for b in DB:
        g = b[0]
        if 'old' not in b[11]:
            hit = cartree.query(g, 'intersects')
            if len(hit): g = g.difference(shapely.union_all([carb[i] for i in hit]))
        i = dt.query_nearest(g.centroid, max_distance=40) if not g.is_empty else []
        for g in polys(g):
            if g.area < 6: skip += 1; continue
            k = key(g.centroid.coords[0])
            if ok(k): bld.setdefault(k, []).append(((shapely.orient_polygons(g),) + b[1:], lines[drv[i[0]]] if len(i) else None))
            if b[3] > 13.5: far.append((g,) + b[1:])
    mon = {}
    for n, c, MV, MI in Mo.build(hgt, MW := []): mon[key(c)] = mon.get(key(c), []) + [(MV, MI, MW[:])]; MW.clear(); print('monument', n, len(MV[0]))
    # silhouettes lointaines : une boîte par grand bâtiment
    V, J, CC = ([], [], []), [], []
    for b in far:
        o = obb(b[0]); c = o.mean(0); s = math.sqrt(min(b[0].area / max(Polygon(o).area, 1), 1)); o = c + (o - c) * s
        n0 = len(V[0]); mesh((Polygon(o), b[1], b[2], b[3] if 'old' in b[11] else b[3] + b[6] * .5, 0, 0, 0, b[7], b[8], b[9], b[10], {'c': b[11]['c']}), None, V, J, [], False)
        CC += [tuple(c)] * (len(V[0]) - n0)
    for v in mon.values():
        for MV, MI, _ in v:
            if len(MV[0]) < 1500: continue
            n0 = len(V[0]); J += [i + n0 for i in MI]; c = tuple(np.mean(MV[0], 0)[[0, 2]]); CC += [c] * len(MV[0])
            for a, b in zip(V, MV): a.extend(b)
    print('lointains', len(far), len(V[0]), 'chutes', skip)
    lower = STRtree([q for k_ in ('car', 'rail', 'tpav', 'tgaz') for q in lay[k_] if not q.is_empty]); ouv = pont.ouvrages(KERB, quad, cartree, lower); G['ouv'] = {}
    for V_, J_, GV_, GJ_, W_, WD_ in ouv:
        m_ = (V_[0] or GV_[0])
        if m_ and ok(key((m_[0][0], m_[0][2]))): G['ouv'].setdefault(key((m_[0][0], m_[0][2])), []).append((V_, J_, GV_, GJ_, W_, WD_))
    G['tab'] = (STRtree([q[1] for q in lay2]), lay2); G['des'] = (STRtree([q[0] for q in dessous]), dessous); q_ = [q for q in trous if not q.is_empty]; G['trou'] = (STRtree(q_), q_); G['pont'] = pont
    lay = {k: [q for q in v if not q.is_empty] for k, v in lay.items()}
    for k, v in lay.items(): G[k] = (STRtree(v), v)
    v = [w for w, e in ((l.buffer(e[5] / 2, quad_segs=2), e) for l, e in zip(lines, edges)) if WALK[e[8]]]; v = [q.difference(tab) if q.intersects(tab) else q for q in v]; v = [q for q in v if not q.is_empty]; G['front'] = (STRtree(v), v)
    G['axes'] = (STRtree([lines[i] for i in drv]), np.array([lines[i] for i in drv], dtype=object)); G.update(fil=fil, mon=mon, bld=bld, pts=pts, paint=paint, fence=fence)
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
    print([(d[0], round(d[1]), round(d[2])) for d in dest]); haut = []
    for i, e in enumerate(edges):         # profil en long : altitude du tablier, -999 au sol
        w = de.get(i); ps = [p for p in pont.p if p['w'] is w] if w is not None and id(w) in part else []
        if not ps: haut.append(np.full(len(e[7]), -999.)); continue
        c = e[7]; cum = np.r_[0, np.cumsum(np.hypot(*np.diff(c, axis=0).T))]; d = sorted({round(float(v), 2) for v in cum} | {round(float(v), 2) for p in ps for v in np.linspace(p['a'], p['b'], max(2, int((p['b'] - p['a']) / 5) + 1))}); d = np.array([v for k_, v in enumerate(d) if k_ == 0 or v - d[k_ - 1] > .05])
        edges[i] = e[:7] + (np.c_[np.interp(d, cum, c[:, 0]), np.interp(d, cum, c[:, 1])],) + e[8:]; h = np.full(len(d), -999.)
        for p in ps: m = (d >= p['a'] - .02) & (d <= p['b'] + .02); q = np.array([lines[i].interpolate(v).coords[0] for v in d[m]]); h[m] = np.interp([p['l'].project(Point(v)) for v in q], p['d'], p['y'])
        haut.append(h)
    blobs, idx = [], {}
    def put(n, raw, z=None):
        z = z or zstandard.ZstdCompressor(level=19).compress(raw); idx[n] = [sum(map(len, blobs)), len(z), len(raw)]; blobs.append(z)
    # végétation au sol ; loin de tout bâtiment, un sol nu est un champ labouré (valeur 20), pas une cour
    vt = np.load(f'{D}/ign/vert.npy').astype(np.float32); vt = vt.reshape(2200, len(vt) // 2200, 2200, -1).mean((1, 3)).astype(np.uint8); occ = np.ones(vt.shape, bool)
    for b in B:
        q = ((np.array(b[0].exterior.coords) + 4400) / 4).astype(int); q = q[((q >= 0) & (q < len(vt))).all(1)]; occ[q[:, 1], q[:, 0]] = False
    ch = (vt < 138) & (distance_transform_edt(occ) > 17); vt = np.maximum(vt, 100); vt[ch] = 20; put('vert', vt.tobytes())
    put('relief', H.astype('<f4').tobytes())
    q2 = lambda a: np.round(np.array(a, float).reshape(-1, 2) * 256).astype(float) / 256
    put('loin_v', (np.round(np.array(V[0]) * 16) / 16).astype('<f4').tobytes()); put('loin_uv', q2(V[1]).astype('<f4').tobytes()); put('loin_uv2', q2(V[2]).astype('<f4').tobytes()); put('loin_i', np.array(J, '<i4').tobytes()); put('loin_c', np.array(CC, '<f4').tobytes())
    put('noeuds', np.array(nodes, '<f4').tobytes())
    put('aretes', np.array([e[:3] + (e[3], e[4], round(e[5] * 100), e[6]) for e in edges], '<i4').tobytes())
    off = np.cumsum([0] + [len(e[7]) for e in edges]); put('debut', off.astype('<i4').tobytes()); put('traces', np.vstack([e[7] for e in edges]).astype('<f4').tobytes()); put('ponts', pont.bloc().tobytes()); put('hauts', np.concatenate(haut).astype('<f4').tobytes())
    bt = [b[0][0] for v_ in bld.values() for b in v_ if b[0][1] not in (6, 14) or b[0][0].area > 20]
    for k_, v_ in Pi.reseau(edges, [LineString(e[7]) for e in edges], WALK, marks, jn, nodes, up, pont, [w for w in ways if w['kind'] == Po.PIED and w['id'] < 0], [w['l'] for w in ways if w['kind'] == Po.TRAM], X0, Z0, NX, NZ, bt, lay['water'], car, [LineString(f_[0]) for v_ in fence.values() for f_ in v_] + [LineString([w_[:2], w_[2:]]) for v_ in mon.values() for m_ in v_ for w_ in m_[2] if w_[:2] != w_[2:]], [q[:3] for v_ in pts.values() for q in v_ if q[0] < 100], ways).items(): put(k_, v_)
    put('feux', np.array(sig, '<f4').reshape(-1, 4).tobytes())
    put('enseignes', json.dumps(signs, ensure_ascii=False, separators=(',', ':')).encode()); put('plaques', json.dumps(plaq, ensure_ascii=False, separators=(',', ':')).encode())
    for i, w_ in enumerate(tram): q_ = shapely.get_coordinates(w_.simplify(.05)); tp_ = [p for p in pont.p if p['w']['kind'] == Po.TRAM]; q_ = np.vstack([np.array(w_.interpolate(v).coords[0]) for v in sorted({round(w_.project(Point(p)), 2) for p in q_} | {round(float(w_.project(Point(c_))), 2) for p in tp_ for c_ in p['c'] if w_.distance(Point(c_)) < .5})]); put('tram%d' % i, q_.astype('<f4').tobytes()); put('tram%dh' % i, np.array([max([-999.] + [float(np.interp(p['l'].project(Point(c_)), p['d'], p['y'])) for p in tp_ if p['l'].distance(Point(c_)) < .5]) for c_ in q_], '<f4').tobytes()); put('arrets%d' % i, json.dumps(sorted(stops[i]), ensure_ascii=False).encode())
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
    cm = np.cumsum([len(b) for b in blobs]); mid = int(np.searchsorted(cm, cm[-1] / 2))
    head = json.dumps({'cut': int(cm[mid - 1]), 'idx': idx, 'names': names, 'dest': dest, 'nx': NX, 'nz': NZ, 't': T, 'x0': X0, 'z0': Z0, 'rx': RX, 'rx0': RX0, 'rs': RS, 'cs': cs, 'base': BASE, 'classes': list(WID), 'sources': '© contributeurs OpenStreetMap (ODbL), Overture Maps 2026-12-16.0, Microsoft ML Buildings (ODbL) ; IGN LiDAR HD, BD ORTHO, BD TOPO et CSTB BDNB (Licence Ouverte 2.0)'}, ensure_ascii=False).encode()
    # deux fichiers : aucun ne dépasse la taille admise par GitHub
    with open('assets/reims/ville.bin', 'wb') as f: f.write(b'VIL1' + struct.pack('<i', len(head)) + head); [f.write(b) for b in blobs[:mid]]
    with open('assets/reims/ville2.bin', 'wb') as f: [f.write(b) for b in blobs[mid:]]
    print('Mo', round((len(head) + sum(map(len, blobs))) / 1e6, 1))
import shapely.ops
if __name__ == '__main__': main()
