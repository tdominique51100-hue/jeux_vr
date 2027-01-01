"""Allège un arbre scanné (glTF) : garde une fraction des feuilles, agrandies d'autant, et retire les brindilles.
Usage : python3 tools/lighten_tree.py dossier/modele.gltf triangles_feuilles triangles_bois"""
import json, sys, os, numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
path, want_leaf, want_wood = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
g = json.load(open(path)); d = os.path.dirname(path)
raw = open(os.path.join(d, g['buffers'][0]['uri']), 'rb').read()
T = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}; N = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}
def get(i):
    a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; n = N[a['type']]
    o = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    x = np.frombuffer(raw, T[a['componentType']], a['count'] * n, o)
    return x.reshape(-1, n) if n > 1 else x
out, views, accs = bytearray(), [], []
def put(x, typ, target):
    while len(out) % 4: out.append(0)
    views.append({'buffer': 0, 'byteOffset': len(out), 'byteLength': x.nbytes, 'target': target}); out.extend(x.tobytes())
    a = {'bufferView': len(views) - 1, 'componentType': {'f': 5126, 'u': 5125}[x.dtype.kind], 'count': len(x), 'type': typ}
    if typ == 'VEC3': a['min'] = x.min(0).tolist(); a['max'] = x.max(0).tolist()
    accs.append(a); return len(accs) - 1
rng = np.random.default_rng(1)
for m in g['meshes']:
    for p in m['primitives']:
        idx = get(p['indices']).astype(np.int64).reshape(-1, 3)
        pos = get(p['attributes']['POSITION']).copy()
        _, w = np.unique(np.round(pos, 5), axis=0, return_inverse=True); w = w.ravel()
        t = w[idx]; n = w.max() + 1
        c = coo_matrix((np.ones(len(t) * 2), (np.r_[t[:, 0], t[:, 1]], np.r_[t[:, 1], t[:, 2]])), (n, n))
        k, lab = connected_components(c, False); tl = lab[t[:, 0]]; vl = lab[w]
        size = np.bincount(tl, minlength=k)
        name = g['materials'][p['material']]['name']; leaf = 'lea' in name.lower()
        print(name, 'triangles', len(idx), 'morceaux', k, 'plus gros', size.max())
        keep = np.zeros(k, bool)
        if leaf:
            f = min(1.0, want_leaf / len(idx)); keep = rng.random(k) < f; s = min((1 / f) ** 0.5 * 0.92, 3.2)
            cnt = np.bincount(vl, minlength=k)[:, None]
            cen = np.stack([np.bincount(vl, pos[:, q], k) for q in range(3)], 1) / np.maximum(cnt, 1)
            pos = cen[vl] + (pos - cen[vl]) * s
        else:
            # les plus grands morceaux d'abord : les branches maîtresses avant les brindilles
            hi = np.full((k, 3), -1e9); lo = np.full((k, 3), 1e9); np.maximum.at(hi, vl, pos); np.minimum.at(lo, vl, pos)
            o = np.argsort(-np.linalg.norm(hi - lo, axis=1)); keep[o[np.cumsum(size[o]) <= max(want_wood, size.max())]] = True
        idx = idx[keep[tl]]
        used, inv = np.unique(idx, return_inverse=True)
        at = {}
        for a, i in p['attributes'].items():
            if a == 'TANGENT' or a.startswith('TEXCOORD') and a != 'TEXCOORD_0': continue
            x = (pos if a == 'POSITION' else get(i))[used].astype(np.float32); at[a] = put(x, 'VEC%d' % x.shape[1], 34962)
        p['attributes'] = at; p['indices'] = put(inv.ravel().astype(np.uint32), 'SCALAR', 34963)
        print('  gardés', len(idx))
g['bufferViews'], g['accessors'] = views, accs; g['buffers'][0]['byteLength'] = len(out)
open(os.path.join(d, g['buffers'][0]['uri']), 'wb').write(out); json.dump(g, open(path, 'w'))
print(len(out) >> 10, 'Ko')
