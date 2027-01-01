"""Arbres de la ville, à partir des arbres numérisés de Poly Haven (CC0) : chaque feuille devient une carte de deux triangles qui garde sa place,
son orientation et son image ; les brindilles disparaissent. Trois finesses, hauteur ramenée à 1. Sortie : assets/pc/ville/arbres.bin.
Usage : python3 tools/arbres.py dossier_des_modeles"""
import json, sys, os, struct, numpy as np, zstandard
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
SRC = sys.argv[1]; NOMS = ['tree_small_02', 'jacaranda_tree', 'island_tree_01']; rng = np.random.default_rng(3)
NIV = [(26000, 16000), (7000, 4500), (1700, 900)]       # feuilles, triangles de bois
T = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}; N = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}
def morceaux(pos, idx):
    _, w = np.unique(np.round(pos, 5), axis=0, return_inverse=True); w = w.ravel(); t = w[idx]; n = w.max() + 1
    k, lab = connected_components(coo_matrix((np.ones(len(t) * 2), (np.r_[t[:, 0], t[:, 1]], np.r_[t[:, 1], t[:, 2]])), (n, n)), False); return k, lab[t[:, 0]], lab[w]
def simplifie(pos, uv, nor, idx, cible):
    """Regroupement de sommets sur une grille, dont le pas est réglé pour atteindre le nombre voulu de triangles."""
    if len(idx) <= cible: return pos, uv, nor, idx
    lo, hi = .002, 60.
    for _ in range(16):
        s = (lo * hi) ** .5; k = np.c_[np.floor(pos / s), np.floor(uv / max(s * 2.5, .2))].astype(np.int64); _, r, i = np.unique(k, axis=0, return_index=True, return_inverse=True); t = i.ravel()[idx]; t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]; t = t[np.unique(np.sort(t, 1), axis=0, return_index=True)[1]]
        if len(t) > cible: lo = s
        else: hi = s; best = (r, i.ravel(), t, s)
    r, i, t, s = best; n = len(r); c = np.bincount(i, minlength=n)[:, None]; m = lambda v: np.stack([np.bincount(i, v[:, q], n) for q in range(v.shape[1])], 1) / c
    _, j = np.unique(np.floor(pos / s).astype(np.int64), axis=0, return_inverse=True); j = j.ravel(); cj = np.maximum(np.bincount(j), 1)[:, None]      # même maille, même point : pas de fente aux coutures
    nn = m(nor); return (np.stack([np.bincount(j, pos[:, q]) for q in range(3)], 1) / cj)[j[r]], uv[r], nn / np.maximum(np.linalg.norm(nn, axis=1), 1e-6)[:, None], t
sortie = b''; table = []
def blob(x):
    global sortie
    b = zstandard.ZstdCompressor(level=19).compress(x.tobytes()); table.append([len(sortie), len(b), x.nbytes]); sortie += b; return len(table) - 1
arbres = []
for nom in NOMS:
    g = json.load(open(f'{SRC}/{nom}/{nom}.gltf')); raw = open(f'{SRC}/{nom}/{g["buffers"][0]["uri"]}', 'rb').read()
    def get(i):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; n = N[a['type']]; x = np.frombuffer(raw, T[a['componentType']], a['count'] * n, v.get('byteOffset', 0) + a.get('byteOffset', 0)); return x.reshape(-1, n) if n > 1 else x
    P = {}; top = 0
    for p in g['meshes'][0]['primitives']:
        q = p['attributes']; P.setdefault('leaf' if 'lea' in g['materials'][p['material']]['name'] else 'wood' if 'branch' in g['materials'][p['material']]['name'] else 'trunk', []).append((get(q['POSITION']).astype(float), get(q['TEXCOORD_0']).astype(float), get(q['NORMAL']).astype(float), get(p['indices']).astype(np.int64).reshape(-1, 3))); top = max(top, get(q['POSITION'])[:, 1].max())
    pos, uv, nor, idx = P['leaf'][0]; k, tl, vl = morceaux(pos, idx); nt = np.bincount(tl, minlength=k); print(nom, 'hauteur', round(top, 1), 'feuilles', k, 'triangles par feuille', np.median(nt))
    # carte d'une feuille : plan moyen, et image retrouvée par moindres carrés entre UV et position
    o = np.argsort(vl, kind='stable'); st = np.searchsorted(vl[o], np.arange(k + 1)); ok = np.flatnonzero((st[1:] - st[:-1] >= 3) & (nt > 0))
    cible = min(NIV[0][0], len(ok)); ch = rng.permutation(ok)[:cible]; quads = []; cu = []; centre = np.array([0, top * .62, 0])
    for c in ch:
        v = o[st[c]:st[c + 1]]; X, U = pos[v], uv[v]; A = np.c_[U - U.mean(0), np.ones(len(U))]
        M, *_ = np.linalg.lstsq(A, X, rcond=None); lo, hi = U.min(0), U.max(0); q = np.array([[lo[0], lo[1]], [hi[0], lo[1]], [hi[0], hi[1]], [lo[0], hi[1]]]); quads.append(np.c_[q - U.mean(0), np.ones(4)] @ M); cu.append(q)
    quads, cu = np.array(quads), np.array(cu); mid = quads.mean(1, keepdims=True); surf = len(ok)
    # image des feuilles détourée par leur propre maillage
    im = Image.open(f'{SRC}/{nom}/textures/{nom}_leaves_diff_2k.jpg').convert('RGB'); W = im.width; al = Image.new('L', im.size, 0); dr = ImageDraw.Draw(al); tu = np.unique(np.round(uv[idx[:400000]] * W).astype(int).reshape(-1, 6), axis=0)
    for t in tu: dr.polygon([(int(t[0]), int(t[1])), (int(t[2]), int(t[3])), (int(t[4]), int(t[5]))], fill=255)
    aa = np.asarray(al) > 0; C = np.asarray(im).copy(); i_ = distance_transform_edt(~aa, return_distances=False, return_indices=True); C = C[i_[0], i_[1]]; Image.fromarray(np.dstack([C, aa.astype(np.uint8) * 255])).resize((1024, 1024), Image.LANCZOS).save(f'assets/pc/ville/feuilles{NOMS.index(nom)}.png'); print('  image', round(aa.mean(), 2), 'uv', uv.min(0).round(2), uv.max(0).round(2))
    bois = [x for kk in ('trunk', 'wood') for x in P.get(kk, [])]
    a = {'niv': []}
    for nf, nb in NIV:
        n = min(nf, len(quads)); s = min((surf / n) ** .5 * .86, 3.6 if nf > 20000 else 6 if nf > 4000 else 11); q = (mid[:n] + (quads[:n] - mid[:n]) * s); m = mid[:n, 0]
        # normales gonflées : le houppier s'éclaire comme un volume, pas comme un tas de cartes
        fn = np.cross(q[:, 1] - q[:, 0], q[:, 3] - q[:, 0]); fn /= np.maximum(np.linalg.norm(fn, axis=1), 1e-9)[:, None]; out = m - centre; out /= np.maximum(np.linalg.norm(out, axis=1), 1e-9)[:, None]; fn *= np.where((fn * out).sum(1) < 0, -1, 1)[:, None]; nn = out * .75 + fn * .35; nn /= np.linalg.norm(nn, axis=1)[:, None]
        r = np.linalg.norm((m - centre) / np.array([np.abs(m[:, 0]).max(), top * .4, np.abs(m[:, 2]).max()]), axis=1); ao = np.clip(.30 + .75 * r, .3, 1)      # cœur du houppier plus sombre
        fe = [blob((q.reshape(-1, 3) / top).astype('<f4')), blob(np.repeat(nn, 4, 0).astype('<f4')), blob(cu[:n].reshape(-1, 2).astype('<f4')), blob(np.c_[np.repeat(ao, 4), np.repeat(rng.random(n), 4)].astype('<f4')), blob((np.arange(n)[:, None] * 4 + np.array([0, 1, 2, 0, 2, 3])).ravel().astype('<i4'))]
        bo = []
        for j, (bp, bu, bn, bi) in enumerate(bois):
            part = nb // 3 if j == 0 and len(bois) > 1 else nb - nb // 3
            if j > 0:      # les branches maîtresses seulement
                kb, tb, vb = morceaux(bp, bi); hi, lo = np.full((kb, 3), -1e9), np.full((kb, 3), 1e9); np.maximum.at(hi, vb, bp); np.minimum.at(lo, vb, bp); oo = np.argsort(-np.linalg.norm(hi - lo, axis=1)); keep = np.zeros(kb, bool); keep[oo[:max(12, int(kb * {26000: .5, 7000: .2, 1700: .015}[nf]))]] = True; bi = bi[keep[tb]]; us, inv = np.unique(bi, return_inverse=True); bp, bu, bn, bi = bp[us], bu[us], bn[us], inv.reshape(-1, 3)
            bp, bu, bn, bi = simplifie(bp, bu, bn, bi, part); bo.append([blob((bp / top).astype('<f4')), blob(bn.astype('<f4')), blob(bu.astype('<f4')), blob(bi.ravel().astype('<i4'))]); print('  bois', len(bi), end='')
        print('  feuilles', n, 'agrandies', round(s, 2)); a['niv'].append({'f': fe, 'b': bo})
    arbres.append(a | {'nom': nom})
h = json.dumps({'arbres': arbres, 'blobs': table}).encode(); open('assets/pc/ville/arbres.bin', 'wb').write(struct.pack('<i', len(h)) + h + sortie); print('Mo', round(len(sortie) / 1e6, 1))
