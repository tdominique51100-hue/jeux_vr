"""Passants de la ville : assets/reims/pietons.bin. Corps et poids de MakeHuman (fichiers graphiques sous CC0), habillés par décalage de la peau,
allégés, puis animés ici : un cycle de marche de 16 images et une image debout, rangés en texture (positions puis normales).
Avec --pc : silhouettes fines et plus nombreuses, pour assets/pc/ville/pietons.bin.
Usage : pietons.py DOSSIER [--pc] [planche.png] (base.obj, default.mhskel, default_weights.mhw, caucasian-*-young.target). Dépendances : numpy scipy fast-simplification zstandard."""
import sys, json, struct, math, numpy as np, fast_simplification as fs, zstandard
from scipy.spatial import cKDTree
PC = '--pc' in sys.argv
if PC: sys.argv.remove('--pc')
D = sys.argv[1]
V, F = [], {}; g = ''
for l in open(D + '/base.obj'):
    w = l.split()
    if not w: continue
    if w[0] == 'v': V.append([float(x) for x in w[1:4]])
    elif w[0] == 'g': g = w[1]
    elif w[0] == 'f': q = [int(x.split('/')[0]) - 1 for x in w[1:]]; F.setdefault(g, []).append(q)
V = np.array(V)
def target(n):
    o = V.copy()
    for l in open(f'{D}/{n}.target'):
        if l[0] != '#' and l.strip(): i, *d = l.split(); o[int(i)] += [float(x) for x in d]
    return o
sk = json.load(open(D + '/default.mhskel')); wt = json.load(open(D + '/default_weights.mhw'))['weights']
OS = ['root', 'buste', 'tete', 'cuisse.L', 'cuisse.R', 'jambe.L', 'jambe.R', 'pied.L', 'pied.R', 'bras.L', 'bras.R', 'avant.L', 'avant.R']
def soulier(F_, haut):
    """Chaussure lacée autour d'un pied (décimètres) : semelle débordante, empeigne bombée, tige jusqu'à la cheville."""
    y0 = F_[:, 1].min() - .06; z0, z1 = F_[:, 2].min() - .09, F_[:, 2].max() + .16; S = []; n = 20; che = F_[F_[:, 1] > F_[:, 1].max() - .25]; zc, xc = che[:, 2].mean(), che[:, 0].mean(); rz = np.ptp(che[:, 2]) / 2 + .10; rx = np.ptp(che[:, 0]) / 2 + .09
    for i in range(n):
        a = i / (n - 1); z = z0 + (z1 - z0) * (.5 - .5 * np.cos(np.pi * a)); g = F_[(np.abs(F_[:, 2] - np.clip(z, F_[:, 2].min() + .12, F_[:, 2].max() - .22)) < .22) & (F_[:, 1] < y0 + .9)]
        x = (g[:, 0].min() + g[:, 0].max()) / 2; w = np.ptp(g[:, 0]) / 2 + .07; r = max(1 - abs(2 * a - 1) ** (5 if a > .5 else 4), 0) ** .5; w = w * max(r, .28)
        bout = y0 + .30 + (.48 + .10 * np.sin(np.pi * min(a * 1.2, 1))) * max(r, .35); d = (z - zc) / rz; tige = haut if abs(d) < 1 else 0; cou = y0 + .78 + (haut - y0 - .78) * np.clip(1 - (z - zc - rz * .7) / (.45 * (z1 - zc)), 0, 1) ** 1.6 if d > .7 else haut if d > -1 else y0 + .9
        S.append((z, x, w, max(bout, cou if d > -1 and a < .80 else bout), np.sqrt(max(1 - min(abs(d), 1) ** 2, 0)) * rx if tige else .12))
    V_ = []; c = [(-.93, 0), (-.35, 0), (.35, 0), (.93, 0), (1.03, .06), (1.03, .25), (.96, .28)]; m = 9
    for z, x, w, h, wa in S:
        for a, b in c: V_.append((x + a * w, y0 + b, z))
        for j in range(1, m + 1):
            t = np.pi * j / (m + 1); e = np.sin(t) ** .62; yy = y0 + .28 + (h - y0 - .28) * e; q = np.clip((yy - y0 - .75) / max(haut - y0 - .75, .1), 0, 1); q = q * q * (3 - 2 * q); ww = w * .96 * (1 - q) + max(wa, .12) * q; V_.append(((x * (1 - q) + xc * q) + np.sign(np.cos(t)) * abs(np.cos(t)) ** .75 * ww, yy, z))
        V_.append((x - .96 * w, y0 + .28, z)); V_.append((x - 1.03 * w, y0 + .25, z)); V_.append((x - 1.03 * w, y0 + .06, z))
    V_ = np.array(V_); k = len(V_) // n; T_ = [f for i in range(n - 1) for j in range(k) for f in ((i * k + j, i * k + (j + 1) % k, (i + 1) * k + j), (i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j))]
    for i in (0, n - 1): T_ += [(i * k, i * k + j, i * k + j + 1) if i else (i * k, i * k + j + 1, i * k + j) for j in range(1, k - 1)]
    T_ = np.array(T_); v = V_ - V_.mean(0)
    if np.einsum('ij,ij->i', v[T_[:, 0]], np.cross(v[T_[:, 1]], v[T_[:, 2]])).sum() < 0: T_ = T_[:, ::-1]
    return V_, T_

def os_(b):
    while b:
        s = b[-2:] if b[-2:] in ('.L', '.R') else ''; n = b[:-2] if s else b
        for k, v in (('upperleg', 'cuisse'), ('lowerleg', 'jambe'), ('foot', 'pied'), ('upperarm', 'bras'), ('lowerarm', 'avant')):
            if n.startswith(k): return v + s
        if n in ('head', 'neck02', 'neck03'): return 'tete'
        if n in ('spine01', 'spine02', 'spine03', 'neck01', 'clavicle', 'shoulder01'): return 'buste'
        b = sk['bones'][b]['parent']
    return 'root'
W = np.zeros((len(V), len(OS)))
for b, l in wt.items():
    k = OS.index(os_(b))
    for i, v in l: W[i, k] += v
body = sorted({i for q in F['body'] for i in q}); none = np.where(W.sum(1) < 1e-6)[0]
ok = np.where(W.sum(1) > 1e-6)[0]; W[none] = W[ok[cKDTree(V[ok]).query(V[none])[1]]]; W /= W.sum(1)[:, None]
def tris(fs_): return np.array([t for q in fs_ for t in ([q[:3], [q[0], q[2], q[3]]] if len(q) == 4 else [q])])
def normals(P, T):
    n = np.zeros_like(P); f = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    for k in range(3): np.add.at(n, T[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]
def head(P, b): return P[sk['joints'][sk['bones'][b]['head']]].mean(0)
def rot(ax, a): ax = np.array(ax, float); ax /= np.linalg.norm(ax); c, s = math.cos(a), math.sin(a); x, y, z = ax; return np.array([[c + x*x*(1-c), x*y*(1-c) - z*s, x*z*(1-c) + y*s], [y*x*(1-c) + z*s, c + y*y*(1-c), y*z*(1-c) - x*s], [z*x*(1-c) - y*s, z*y*(1-c) + x*s, c + z*z*(1-c)]])
def between(a, b): a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); return rot(np.cross(a, b) + 1e-9, math.acos(np.clip(a @ b, -1, 1)))
def modele(tg, jupe, manteau, n_):
    P = target(tg); T = tris(F['body']); N = normals(P, T); dom = W.argmax(1); y = P[:, 1]
    J = {k: head(P, b) for k, b in {'cuisse': 'upperleg01.L', 'jambe': 'lowerleg01.L', 'pied': 'foot.L', 'bras': 'upperarm01.L', 'avant': 'lowerarm01.L', 'tete': 'neck02', 'buste': 'spine03'}.items()}
    hip, neck = J['cuisse'][1], J['tete'][1]; wr = head(P, 'wrist.L'); ank = J['pied'][1]; kn = J['jambe'][1]; u = (hip - ank)
    c = P[T].mean(1); d = dom[T[:, 0]]; arm = np.isin(d, (9, 10, 11, 12)); hand = arm & (np.abs(c[:, 0]) > abs(wr[0]) * .985); leg = np.isin(d, (3, 4, 5, 6, 7, 8))
    low = hip - (.42 * u if manteau else .09 * u if PC else -.02 * u)      # bas de la veste
    zones = {'peau': hand | (d == 2) & (c[:, 1] > neck - .1 * 0) | jupe & leg & (c[:, 1] < kn + .1 * u) & (c[:, 1] > ank + .06 * u),
             'haut': ~hand & (c[:, 1] > low - .05 * u) & ~((d == 2) & (c[:, 1] > neck + .18)) & ~(leg & (c[:, 1] < low)),
             'bas': (c[:, 1] < hip + .16 * u) & ~arm & (c[:, 1] > ank + .03 * u) & ((not jupe) | (c[:, 1] > kn)),
             'pied': (c[:, 1] < ank + .07 * u) & leg}
    if PC:
        zones['haut'] = ~hand & (P[T].max(1)[:, 1] > low) & ~((d == 2) & (c[:, 1] > neck + .18))
        zones['bas'] &= c[:, 1] < low + .12 * u
        # le tissu tombe : il ne suit ni les creux du dos ni ceux du corps
        from scipy.sparse import coo_matrix, diags
        e = np.vstack([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]); M = coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (len(P),) * 2).tocsr(); M.data[:] = 1; M = diags(1 / np.maximum(np.asarray(M.sum(1)).ravel(), 1)) @ M; drap = P.copy()
        for _ in range(60): drap = .4 * drap + .6 * (M @ drap)
        nd = normals(drap, T)
        def ample(o): Q = drap + nd * o; d_ = ((Q - P) * nd).sum(1); return Q + nd * np.maximum(o - d_, 0)[:, None]
    H = F['helper-hair']; out = []
    off = {'peau': 0, 'haut': .26 if manteau else .17 if PC else .20, 'bas': .13, 'pied': .07}; Z = {'yeux': 5, 'peau': 0, 'haut': 1, 'bas': 2, 'pied': 3, 'cheveux': 4}; part = {'peau': .30, 'haut': .30, 'bas': .17, 'pied': .10, 'cheveux': .13}
    if PC: part = {'peau': 1.2, 'haut': .55, 'bas': .35, 'pied': .12, 'cheveux': .20, 'yeux': .05}
    for k, m in zones.items():
        t = T[m]
        if len(t) == 0: continue
        Q = P + N * off[k]
        if PC and k in ('haut', 'bas'):       # plis du tissu, plus serrés aux coudes, aux genoux et à la taille
            X = Q = ample(off[k]); w_ = .35 + np.exp(-((X[:, 1] - kn) / (.16 * u)) ** 2) + np.exp(-((X[:, 1] - hip - .1 * u) / (.14 * u)) ** 2) + np.isin(dom, (9, 10, 11, 12)) * .7
            a_ = np.sin(X[:, 1] * 5.1 + 2.2 * np.sin(X[:, 0] * 2.3 + X[:, 2] * 1.7)) + .6 * np.sin(X[:, 1] * 9.3 + X[:, 0] * 4.1 - 2 * np.sin(X[:, 2] * 3.1)); Q = Q + N * (.030 * np.clip(w_, 0, 1.5) * a_)[:, None]
        if PC and k == 'haut': tr = ~np.isin(dom, (9, 10, 11, 12)); s = np.clip(1 - (Q[:, 1] - low) / (.35 * u), 0, 1) * tr; Q = Q + N * (s * .15)[:, None]; Q[:, 1] = np.where(tr, np.maximum(Q[:, 1], low + .02 * np.sin(Q[:, 0] * 2.1)), Q[:, 1])
        if k == 'haut' and manteau: s = np.clip((hip - P[:, 1]) / u, 0, 1)[:, None]; Q = Q + N * s * .35
        if PC and k == 'bas': Q = Q - nd * (np.clip((Q[:, 1] - low + .05 * u) / (.07 * u), 0, 1) * (.16 if not jupe else .12))[:, None]      # la ceinture passe sous le pull
        if k == 'bas': s = np.clip((kn + .2 * u - P[:, 1]) / u, 0, 1)[:, None]; Q = Q + N * s * .30
        if k == 'pied':
            Q[:, 1] = np.maximum(Q[:, 1], P[body, 1].min() - .05)
            if PC: out += [(k, soulier(P[np.unique(t[c[m][:, 0] * s > 0])], ank + .09 * u), np.unique(t[c[m][:, 0] * s > 0])) for s in (-1, 1)]; continue
        out.append((k, Q, t))
    if jupe: t = tris(F['helper-skirt']); t = t[P[t].mean(1)[:, 1] > kn + .05 * u]; out.append(('bas', P + normals(P, t) * .1, t))
    t = tris(H); c_ = P[t].mean(1); top = P[body, 1].max(); fz = P[body][P[body, 1] > top - 2, 2]; zf = fz.min() + .60 * np.ptp(fz); homme = 'female' not in tg
    t = t[~((c_[:, 2] > zf) & (c_[:, 1] < top - .62) & (np.abs(c_[:, 0]) < .78)) & (c_[:, 1] > top - (1.55 if homme else 3.3))]; P = P + (normals(P, t) * (.03 if homme else 0)); out.append(('cheveux', P, t))
    if PC: out.append(('yeux', target(tg), tris(F['helper-l-eye'] + F['helper-r-eye'])))
    A, B, K, Wt = [], [], [], []
    for k, Q, t in out:
        if isinstance(Q, tuple):      # chaussure modelée : elle suit les os du pied qu'elle habille
            b = sum(map(len, A)); A.append(Q[0]); B.append(Q[1] + b); K += [Z[k]] * len(Q[0]); Wt.append(W[t][cKDTree(P[t]).query(Q[0], 4)[1]].mean(1)); continue
        us, inv = np.unique(t, return_inverse=True); q, t = Q[us], inv.reshape(-1, 3); goal = int(n_ * part[k])
        if len(t) > goal: q2, t2 = fs.simplify(q.astype(np.float32), t.astype(np.int32), target_count=goal); q2 = np.asarray(q2, float)
        else: q2, t2 = q, t
        w = W[us][cKDTree(q).query(q2, 4)[1]].mean(1); b = sum(map(len, A)); A.append(q2); B.append(np.asarray(t2) + b); K += [Z[k]] * len(q2); Wt.append(w)
    A, B, Wt, K = np.vstack(A), np.vstack(B), np.vstack(Wt), np.array(K)
    for z in np.unique(K):                                        # faces tournées vers l'extérieur
        f = B[K[B[:, 0]] == z]; e = np.cross(A[f[:, 1]] - A[f[:, 0]], A[f[:, 2]] - A[f[:, 0]])
    jp = {}
    for i, o in enumerate(OS):
        n = o.split('.')[0]; j = J.get(n, np.array([0, hip, J['cuisse'][2]])).copy(); j[0] = 0 if n in ('root', 'buste', 'tete') else j[0] * (1 if o.endswith('.L') else -1) * np.sign(j[0]) * np.sign(J['cuisse'][0] if 1 else 1); jp[o] = j
    for o in OS:      # os droits : symétrie de l'os gauche
        if o.endswith('.R'): jp[o] = jp[o[:-2] + '.L'] * [-1, 1, 1]
        elif o.endswith('.L'): jp[o] = J[o[:-2]].copy()
    pere = {'buste': 'root', 'tete': 'buste', 'cuisse': 'root', 'jambe': 'cuisse', 'pied': 'jambe', 'bras': 'buste', 'avant': 'bras'}
    def pose(a):
        M = {}
        for o in OS:
            n, s = (o.split('.') + [''])[:2]; R = a.get(o, np.eye(3)); j = jp[o]; L = np.eye(4); L[:3, :3] = R; L[:3, 3] = j - R @ j
            M[o] = (M[pere[n] + ('.' + s if n not in ('buste', 'tete', 'cuisse', 'bras') and s else '')] if n != 'root' else np.eye(4)) @ L
        X = np.einsum('vo,oij->vij', Wt, np.stack([M[o] for o in OS])); return np.einsum('vij,vj->vi', X[:, :3, :3], A) + X[:, :3, 3]
    X_ = (1, 0, 0); bas = {}
    for s in ('.L', '.R'):       # bras le long du corps
        d1 = jp['avant' + s] - jp['bras' + s]; e = np.sign(d1[0]); w_ = wr * [e * np.sign(wr[0]), 1, 1]; r1 = between(d1, np.array([e * .17, -1, -.02])); d2 = r1 @ (w_ - jp['avant' + s]); bas[s] = (r1, between(d2, np.array([e * .06, -1, .12])))
    interp = lambda f, k: np.interp(f % 1, np.linspace(0, 1, len(k)), k)
    HAN = [24, 20, 11, 1, -8, -11, -3, 13, 25, 28, 24]; GEN = [4, 14, 16, 9, 5, 12, 36, 58, 50, 20, 4]; CHE = [0, -6, 3, 8, 12, 2, -16, -6, 2, 2, 0]      # analyse de la marche : hanche, genou, cheville en degrés
    fr = []
    for i in range(17):
        t = i / 16; a = {}; still = i == 16
        for s, p in (('.L', 0), ('.R', .5)):
            h, k, c_, b = (0, 2, 0, 3 if p else -2) if still else (interp(t + p, HAN), interp(t + p, GEN), interp(t + p, CHE), 19 * math.cos(2 * math.pi * (t + p + .5)))
            e = np.sign(jp['cuisse' + s][0]); a['cuisse' + s] = rot(X_, -math.radians(h)) @ rot((0, 0, 1), -e * .075); a['jambe' + s] = rot(X_, math.radians(k)); a['pied' + s] = rot((0, 0, 1), e * .07) @ rot(X_, -math.radians(c_))
            a['bras' + s] = rot(X_, -math.radians(b)) @ bas[s][0]; r1 = bas[s][0]; a['avant' + s] = r1.T @ rot(X_, -math.radians(14 + max(b, 0) * .8)) @ bas[s][1] @ r1
        tw = 0 if still else 5 * math.cos(2 * math.pi * t); a['root'] = rot((0, 1, 0), math.radians(-tw * .7)); a['buste'] = rot((0, 1, 0), math.radians(tw * 1.5)) @ rot(X_, math.radians(3)); a['tete'] = rot((0, 1, 0), math.radians(-tw * .8)) @ rot(X_, math.radians(-2))
        q = pose(a); q[:, 1] -= q[:, 1].min(); fr.append(q * .1)
    st = np.array(fr); gy = st[:16, :, 1].min(1); k = [normals(q, B) for q in st]
    st[:, :, 2] -= st[16, :, 2].mean(); print(tg, jupe, manteau, len(A), len(B), 'taille', round(st[16, :, 1].max(), 2))
    return st, np.array(k), B, K
if PC: M = [modele(a, b, c, 15000) for a, b, c in (('caucasian-male-young', False, False), ('caucasian-female-young', False, False), ('caucasian-female-young', True, False), ('caucasian-male-young', False, True), ('african-male-young', False, False), ('asian-female-young', False, True), ('caucasian-male-old', False, True), ('caucasian-female-old', True, False), ('african-female-young', False, False), ('asian-male-young', False, False))]
else: M = [modele('caucasian-male-young', False, False, 1700), modele('caucasian-female-young', False, False, 1700), modele('caucasian-female-young', True, False, 1700), modele('caucasian-male-young', False, True, 1700)]
blob = struct.pack('<i', len(M))
for st, n, B, K in M:
    nv = st.shape[1]; tex = np.ones((34, nv, 4), np.float16); tex[:17, :, :3] = st; tex[17:, :, :3] = n
    blob += struct.pack('<2i', nv, len(B) * 3) + st[16].astype('<f4').tobytes() + np.array([(i, z) for i, z in enumerate(K)], '<f4').tobytes() + B[:, [0, 2, 1]].astype('<i4').tobytes() + tex.tobytes()
z = zstandard.ZstdCompressor(level=19).compress(blob); open('assets/pc/ville/pietons.bin' if PC else 'assets/reims/pietons.bin', 'wb').write(struct.pack('<i', len(blob)) + z); print('ko', len(z) // 1000)
if len(sys.argv) > 2:
    import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt; from matplotlib.collections import PolyCollection
    f, ax = plt.subplots(2, 8, figsize=(20, 11)); C = np.array([(.85, .65, .5), (.25, .35, .5), (.2, .2, .22), (.1, .1, .1), (.3, .2, .1), (.9, .9, .9)])
    for r, view in enumerate((2, 0)):
        for i in range(8):
            st, n, B, K = M[i % 4] if i >= 4 else M[1]; q = st[i * 4 if i < 4 else 16 if r else 0]; a = ax[r][i]; z = q[B].mean(1)[:, view]; o = np.argsort(z); h = 0 if view == 2 else 2
            nn = np.cross(q[B[:, 1]] - q[B[:, 0]], q[B[:, 2]] - q[B[:, 0]]); nn /= np.linalg.norm(nn, axis=1)[:, None] + 1e-9; s = np.clip(.35 + .65 * np.abs(nn @ np.array([.4, .5, .75])), 0, 1)
            a.add_collection(PolyCollection(q[B[o]][:, :, [h, 1]], facecolors=C[K[B[o, 0]]] * s[o][:, None])); a.set_xlim(-.9, .9); a.set_ylim(0, 1.9); a.set_aspect('equal'); a.axis('off')
    plt.tight_layout(); plt.savefig(sys.argv[2], dpi=60)
