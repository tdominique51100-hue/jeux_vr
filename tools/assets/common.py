"""Shared helpers: geometry in game space (metres, y up, models face -Z), mesh and texture files."""
import os, struct
import bpy  # noqa: F401  (makes mathutils importable)
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "../../app/src/main/assets"))
CACHE = os.path.join(HERE, "cache")


def rot(axis, deg):
    a = np.radians(deg); c, s = np.cos(a), np.sin(a)
    x, y, z = {"x": (1, 0, 0), "y": (0, 1, 0), "z": (0, 0, 1)}[axis] if isinstance(axis, str) else np.array(axis) / np.linalg.norm(axis)
    return np.array([[c + x*x*(1-c), x*y*(1-c) - z*s, x*z*(1-c) + y*s], [y*x*(1-c) + z*s, c + y*y*(1-c), y*z*(1-c) - x*s], [z*x*(1-c) - y*s, z*y*(1-c) + x*s, c + z*z*(1-c)]])


class Geo:
    """Triangle soup grouped by material. Every triangle owns its three corners until export."""
    def __init__(self):
        self.parts = []  # (material, P[n,3,3], N[n,3,3], UV[n,3,2], C[n,3,4])

    def tris(self, mat, P, UV=None, N=None, C=None):
        P = np.asarray(P, float).reshape(-1, 3, 3)
        if len(P) == 0: return self
        if N is None:
            n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
            N = np.repeat(n[:, None], 3, 1)
        N = np.asarray(N, float).reshape(-1, 3, 3)
        if UV is None:  # box projection in metres
            a = np.abs(N[:, 0]); k = np.argmax(a, 1); UV = np.empty((len(P), 3, 2))
            for ax, (u, v) in enumerate([(2, 1), (0, 2), (0, 1)]):
                m = k == ax; UV[m, :, 0] = P[m][:, :, u]; UV[m, :, 1] = -P[m][:, :, v]
        C = np.ones((len(P), 3, 4)) if C is None else np.asarray(C, float).reshape(-1, 3, 4)
        self.parts.append((mat, P, N, np.asarray(UV, float).reshape(-1, 3, 2), C))
        return self

    def add(self, other, R=np.eye(3), t=(0, 0, 0), s=1.0):
        for m, P, N, UV, C in other.parts: self.parts.append((m, (P * s) @ np.asarray(R).T + np.asarray(t), N @ np.asarray(R).T, UV, C))
        return self

    def box(self, mat, c, size, R=np.eye(3), tone=None, grain=None, bevel=0.0):
        """grain: axis (0, 1, 2) along which the texture's U runs; planks need the grain along their length."""
        c, h = np.asarray(c, float), np.asarray(size, float) / 2
        g = int(np.argmax(size)) if grain is None else grain
        off = np.random.default_rng(int(abs(c[0]*131 + c[1]*733 + c[2]*977 + size[0]*37) * 1000) % 2**32).random(2) * 7
        tone = 1.0 if tone is None else tone
        for ax in range(3):
            u, v = [i for i in range(3) if i != ax]
            if u != g and v == g: u, v = v, u
            for sg in (-1, 1):
                q = []
                for su, sv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    p = np.zeros(3); p[ax] = sg * h[ax]; p[u] = su * h[u]; p[v] = sv * h[v]; q.append(p)
                q = np.array(q)
                nrm = np.zeros(3); nrm[ax] = sg
                if np.dot(np.cross(q[1] - q[0], q[2] - q[0]), nrm) < 0: q = q[::-1]
                uv = np.stack([q[:, u] + off[0], q[:, v] + off[1]], 1)
                idx = [0, 1, 2, 0, 2, 3]
                C = np.ones((6, 4)); C[:, :3] = tone
                self.tris(mat, (q @ np.asarray(R).T + c)[idx], uv[idx], np.repeat((np.asarray(R) @ nrm)[None], 6, 0), C)
        return self

    def grid(self, mat, P, closed_u=False, closed_v=False, uv=None, flip=False, C=None):
        """Smooth surface from a [v][u][3] array of points."""
        P = np.asarray(P, float); nv, nu = P.shape[:2]
        du = np.roll(P, -1, 1) - np.roll(P, 1, 1); dv = np.roll(P, -1, 0) - np.roll(P, 1, 0)
        if not closed_u: du[:, 0] = P[:, 1] - P[:, 0]; du[:, -1] = P[:, -1] - P[:, -2]
        if not closed_v: dv[0] = P[1] - P[0]; dv[-1] = P[-1] - P[-2]
        N = np.cross(du, dv); ln = np.linalg.norm(N, axis=2, keepdims=True)
        N = N / np.maximum(ln, 1e-12)
        for j in range(nv):  # poles: use the neighbouring ring
            if ln[j].max() < 1e-9 or np.linalg.norm(du[j], axis=1).max() < 1e-7:
                k = 1 if j == 0 else nv - 2; m = N[k].mean(0); N[j] = m / max(np.linalg.norm(m), 1e-9)
        if flip: N = -N
        if uv is None:
            su = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(np.concatenate([P, P[:, :1]], 1) if closed_u else P, axis=1), axis=2).max(0))])
            sv = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=2).max(1))])
            uv = lambda j, i: (su[i], sv[j])
        T, NN, U, K = [], [], [], []
        for j in range(nv - (not closed_v)):
            for i in range(nu - (not closed_u)):
                ids = [(j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)]
                for t in ((0, 1, 2), (0, 2, 3)):
                    t = t[::-1] if flip else t
                    pts = [P[ids[k][0] % nv, ids[k][1] % nu] for k in t]
                    if np.linalg.norm(np.cross(pts[1] - pts[0], pts[2] - pts[0])) < 1e-12: continue
                    T.append(pts); NN.append([N[ids[k][0] % nv, ids[k][1] % nu] for k in t]); U.append([uv(*ids[k]) for k in t])
                    if C is not None: K.append([C[ids[k][0] % nv, ids[k][1] % nu] for k in t])
        return self.tris(mat, T, U, NN, K if C is not None else None)

    def lathe(self, mat, profile, axis="z", centre=(0, 0, 0), n=24, radius=None, R=np.eye(3)):
        """profile: [(position along axis, radius)]; radius(theta, pos, r) may modulate it."""
        th = np.arange(n) / n * 2 * np.pi
        P = np.zeros((len(profile), n, 3))
        for j, (a, r) in enumerate(profile):
            rr = np.full(n, r) if radius is None else np.array([radius(t, a, r) for t in th])
            if axis == "z": P[j] = np.stack([rr * np.cos(th), rr * np.sin(th), np.full(n, a)], 1)
            elif axis == "y": P[j] = np.stack([rr * np.sin(th), np.full(n, a), rr * np.cos(th)], 1)
            else: P[j] = np.stack([np.full(n, a), rr * np.cos(th), rr * np.sin(th)], 1)
        asc = profile[-1][0] >= profile[0][0]
        return self.grid(mat, P @ np.asarray(R).T + np.asarray(centre), closed_u=True, flip=not asc)

    def cyl(self, mat, a, b, r, n=12, r2=None, caps=True):
        a, b = np.asarray(a, float), np.asarray(b, float); d = b - a; L = np.linalg.norm(d); d = d / L
        x = np.cross(d, [0, 1, 0] if abs(d[1]) < 0.9 else [1, 0, 0]); x /= np.linalg.norm(x); y = np.cross(d, x)
        prof = [(0, r), (L, r if r2 is None else r2)]
        self.lathe(mat, prof, "z", a, n, R=np.stack([x, y, d], 1))
        if caps:
            for o, rr, s in ((a, r, -1), (b, prof[1][1], 1)):
                th = np.arange(n + 1) / n * 2 * np.pi
                ring = o + rr * (np.cos(th)[:, None] * x + np.sin(th)[:, None] * y)
                T = [[o, ring[i], ring[i + 1]] if s > 0 else [o, ring[i + 1], ring[i]] for i in range(n)]
                U = [[(0.5, 0.5)] + [(0.5 + rr * np.cos(th[k]), 0.5 + rr * np.sin(th[k])) for k in ((i, i + 1) if s > 0 else (i + 1, i))] for i in range(n)]
                self.tris(mat, T, U)
        return self

    def extrude(self, mat, outline, width, bevel=0.0015, x0=0.0):
        """Outline in the (z, y) plane, extruded along x with softened edges."""
        from mathutils.geometry import tessellate_polygon
        O = np.asarray(outline, float)
        area = 0.5 * np.sum(O[:, 0] * np.roll(O[:, 1], -1) - np.roll(O[:, 0], -1) * O[:, 1])
        if area < 0: O = O[::-1]
        e = np.roll(O, -1, 0) - O; n = np.stack([e[:, 1], -e[:, 0]], 1); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        vn = n + np.roll(n, 1, 0); vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 0.5)
        inner = O - vn * bevel
        h = width / 2
        to3 = lambda A, x: np.stack([np.full(len(A), x0 + x), A[:, 1], A[:, 0]], 1)
        rings = [to3(inner, -h), to3(O, -h + bevel), to3(O, h - bevel), to3(inner, h)]
        m = len(O)
        for a, b in zip(rings[:-1], rings[1:]):
            for i in range(m):
                k = (i + 1) % m
                self.tris(mat, [[a[i], b[i], b[k]], [a[i], b[k], a[k]]])
        tri = tessellate_polygon([[(p[0], p[1], 0) for p in inner]])
        for x, s in ((-h, -1), (h, 1)):
            ring = to3(inner, x); T = []
            for t in tri:
                q = ring[list(t)]
                if np.cross(q[1] - q[0], q[2] - q[0])[0] * s < 0: q = q[::-1]
                T.append(q)
            self.tris(mat, T)
        return self

    def smooth(self, angle=40):
        """Averages normals across edges softer than the angle, per material."""
        out = []
        for m, P, N, UV, C in self.parts: out.append((m, P, N, UV, C))
        by = {}
        for m, *r in out: by.setdefault(m, []).append(r)
        self.parts = []
        for m, l in by.items():
            P, N, UV, C = (np.concatenate([x[i] for x in l]) for i in range(4))
            f = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
            fu = f / np.maximum(np.linalg.norm(f, axis=1, keepdims=True), 1e-14)
            key = np.round(P.reshape(-1, 3) * 20000).astype(np.int64)
            _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.reshape(-1)
            order = np.argsort(inv, kind="stable"); b = np.flatnonzero(np.diff(inv[order], prepend=-1)); b = np.append(b, len(order))
            NN = N.reshape(-1, 3).copy(); fi = np.repeat(np.arange(len(P)), 3); ca = np.cos(np.radians(angle))
            for s, e in zip(b[:-1], b[1:]):
                g = order[s:e]
                if len(g) > 200: continue
                F, A = fu[fi[g]], f[fi[g]]
                M = (F @ F.T) > ca
                v = M @ A; NN[g] = v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-14)
            self.parts.append((m, P, NN.reshape(-1, 3, 3), UV, C))
        return self

    def merged(self):
        by = {}
        for m, *r in self.parts: by.setdefault(m, []).append(r)
        return {m: [np.concatenate([x[i] for x in l]) for i in range(4)] for m, l in by.items()}

    def split_long(self, limit=0.9):
        """Subdivides long triangles so that baked occlusion has vertices to live on."""
        self.parts = [p for p in self.parts if len(p[1])]
        for _ in range(7):
            again = False; new = []
            for m, *a in self.parts:
                e = np.stack([np.linalg.norm(a[0][:, (k + 1) % 3] - a[0][:, k], axis=1) for k in range(3)], 1)
                k = e.argmax(1); big = e.max(1) > limit
                if not big.any(): new.append((m, *a)); continue
                again = True; keep = [x[~big] for x in a]; halves = [[], []]
                idx = np.arange(big.sum()); kk = k[big]
                for x in a:
                    y = x[big]; A, B, O = y[idx, kk], y[idx, (kk + 1) % 3], y[idx, (kk + 2) % 3]; M = (A + B) / 2
                    halves[0].append(np.stack([A, M, O], 1)); halves[1].append(np.stack([M, B, O], 1))
                new.append((m, *[np.concatenate([keep[i], halves[0][i], halves[1][i]]) for i in range(4)]))
            self.parts = new
            if not again: break
        return self

    def bake_ao(self, rays=40, dist=2.0, ground=True, strength=1.0, floor=0.25):
        """Ambient occlusion stored in the vertex colour's alpha."""
        from mathutils.bvhtree import BVHTree
        from mathutils import Vector
        P = np.concatenate([p[1] for p in self.parts]); V = P.reshape(-1, 3)
        if ground:
            lo, hi = V.min(0) - 6, V.max(0) + 6
            V = np.concatenate([V, [[lo[0], 0, lo[2]], [hi[0], 0, hi[2]], [hi[0], 0, lo[2]], [lo[0], 0, lo[2]], [lo[0], 0, hi[2]], [hi[0], 0, hi[2]]]])
        tree = BVHTree.FromPolygons([tuple(v) for v in V], [(i, i + 1, i + 2) for i in range(0, len(V), 3)])
        k = np.arange(rays) + 0.5; ph = np.pi * (1 + 5**0.5) * k; z = 1 - k / rays; r = np.sqrt(1 - z*z)
        dirs = np.stack([r * np.cos(ph), r * np.sin(ph), z], 1)
        cache = {}; parts = []
        for m, P, N, UV, C in self.parts:
            C = C.copy(); c = P.mean(1, keepdims=True); Pi = P + (c - P) * 0.04
            for i in range(len(P)):
                for j in range(3):
                    n = N[i, j]; key = (*np.round(P[i, j] * 100).astype(int), *np.round(n * 4).astype(int))
                    if key not in cache:
                        t = np.cross(n, [0, 1, 0] if abs(n[1]) < 0.9 else [1, 0, 0]); t /= max(np.linalg.norm(t), 1e-9); b = np.cross(n, t)
                        o = Vector(Pi[i, j] + n * 0.012); occ = 0.0
                        for d in dirs:
                            h = tree.ray_cast(o, Vector(d[0] * t + d[1] * b + d[2] * n), dist)
                            if h[3] is not None: occ += (1 - h[3] / dist) * d[2]
                        cache[key] = max(floor, 1 - strength * occ / dirs[:, 2].sum())
                    C[i, j, 3] = cache[key]
            parts.append((m, P, N, UV, C))
        self.parts = parts
        return self


def write_mesh(name, geo, skin=None):
    """skin: dict material -> (joints[n,3,4], weights[n,3,4]) matching the merged order."""
    groups = geo.merged(); verts, idx, subs, base, first = [], [], [], 0, 0
    lo = np.full(3, 1e9); hi = -lo
    for m, (P, N, UV, C) in groups.items():
        # tangents from UVs
        e1, e2 = P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]; d1, d2 = UV[:, 1] - UV[:, 0], UV[:, 2] - UV[:, 0]
        det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]; s = np.where(det >= 0, 1.0, -1.0)
        T = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * s[:, None]
        T = np.repeat(T[:, None], 3, 1); W = np.repeat(-s[:, None], 3, 1)  # V runs down in the images
        T = T - N * np.sum(T * N, 2, keepdims=True); ln = np.linalg.norm(T, axis=2, keepdims=True)
        alt = np.cross(N, [0.3, 0.9, 0.1]); T = np.where(ln > 1e-10, T / np.maximum(ln, 1e-10), alt)
        n = len(P) * 3; stride = 40 if skin else 32
        rec = np.zeros((n, stride), np.uint8)
        rec[:, 0:12] = P.reshape(-1, 3).astype("<f4").view(np.uint8).reshape(n, 12)
        i8 = lambda a: np.clip(np.round(a * 127), -127, 127).astype(np.int8).view(np.uint8)
        rec[:, 12:15] = i8(N.reshape(-1, 3)); rec[:, 16:19] = i8(T.reshape(-1, 3)); rec[:, 19] = i8(W.reshape(-1))
        rec[:, 20:28] = UV.reshape(-1, 2).astype("<f4").view(np.uint8).reshape(n, 8)
        rec[:, 28:32] = np.clip(np.round(C.reshape(-1, 4) * 255), 0, 255).astype(np.uint8)
        if skin:
            J, Wt = skin[m]; rec[:, 32:36] = J.reshape(-1, 4); w = Wt.reshape(-1, 4); w = w / np.maximum(w.sum(1, keepdims=True), 1e-9)
            rec[:, 36:40] = np.round(w * 255).astype(np.uint8)
        # weld: tangents are averaged first so that smooth surfaces share vertices
        key = np.concatenate([rec[:, :16], rec[:, 19:]], 1)
        _, fi, inv = np.unique(key.view([("", np.uint8)] * key.shape[1]).reshape(-1), return_index=True, return_inverse=True); inv = inv.reshape(-1)
        tsum = np.zeros((len(fi), 3)); np.add.at(tsum, inv, T.reshape(-1, 3)); tsum /= np.maximum(np.linalg.norm(tsum, axis=1, keepdims=True), 1e-9)
        u = rec[fi].copy(); u[:, 16:19] = i8(tsum)
        verts.append(u); idx.append(inv.astype(np.uint32) + base); subs.append((m, first, n)); base += len(u); first += n
        lo = np.minimum(lo, P.reshape(-1, 3).min(0)); hi = np.maximum(hi, P.reshape(-1, 3).max(0))
    V, I = np.concatenate(verts), np.concatenate(idx)
    os.makedirs(f"{OUT}/models", exist_ok=True)
    # Lighter versions for the distance and the shadows: same vertices, fewer triangles
    import meshoptimizer as mo
    pos = np.ascontiguousarray(V[:, :12]).view("<f4").reshape(-1, 3); size = float(np.linalg.norm(hi - lo)); lods, extra = [], []; at = len(I)
    for ratio, err in ((.30, min(.012, .03 / size)), (.08, min(.05, .11 / size))):  # never thicker than a wall board
        ranges = []
        for m, a, c in subs:
            src = np.ascontiguousarray(I[a:a+c], np.uint32); used, loc = np.unique(src, return_inverse=True); loc = loc.astype(np.uint32); p = np.ascontiguousarray(pos[used]); dst = np.zeros(c, np.uint32); tgt = max(12, int(c * ratio) // 3 * 3)
            k = mo.simplify(dst, loc, p, target_index_count=tgt, target_error=err * size, options=mo.SIMPLIFY_ERROR_ABSOLUTE | mo.SIMPLIFY_PRUNE)
            extra.append(used[dst[:k]].astype("<u4")); ranges.append((at, k)); at += k
        lods.append(ranges)
    write_packed(f"{OUT}/models/{name}.msh", bool(skin), V, I, subs, lods, np.concatenate(extra), lo, hi)
    print(f"{name:16s} {len(I)//3:7d} triangles {len(V):7d} sommets  {len(subs)} matériaux, allégé {[sum(k for _, k in r)//3 for r in lods]}")


def planes(v):
    """Whole numbers, column by column: difference with the previous one, then the four bytes apart. The APK's deflate does the rest."""
    v = np.asarray(v, np.int64).astype(np.int32); d = np.diff(v, prepend=np.int32(0)); z = ((d << 1) ^ (d >> 31)).astype("<u4"); return z.view(np.uint8).reshape(-1, 4).T.tobytes()

def write_packed(path, skinned, V, I, subs, lods, extra, lo, hi):
    """MSH2: see Renderer::mesh. Triangles and vertices are first put in the order the graphics chip prefers."""
    import meshoptimizer as mo
    order = lambda x: (lambda d: (mo.optimize_vertex_cache(d, np.ascontiguousarray(x, np.uint32), len(x), len(V)), d)[1])(np.zeros(len(x), np.uint32)) if len(x) else x
    I = np.concatenate([order(I[a:a+c]) for _, a, c in subs]); at = len(I); extra = np.concatenate([order(extra[a-at:a-at+k]) for r in lods for a, k in r]) if len(extra) else extra
    seen, first = np.unique(I, return_index=True); seen = seen[np.argsort(first)]; new = np.zeros(len(V), np.uint32); new[seen] = np.arange(len(seen)); V, I, extra = V[seen], new[I], new[extra]
    f32 = lambda a, b: np.ascontiguousarray(V[:, a:b]).view("<f4")
    with open(path, "wb") as f:
        f.write(b"MSH2" + struct.pack("<5I6f", int(skinned), len(V), len(I), len(subs), len(extra), *lo, *hi))
        for m, a, c in subs: f.write(m.encode().ljust(32, b"\0") + struct.pack("<2I", a, c))
        for r in lods:
            for a, k in r: f.write(struct.pack("<2I", a, k))
        for col in np.round(f32(0, 12).astype(float) * 16384).T: f.write(planes(col))
        for col in np.round(f32(20, 28).astype(float) * 4096).T: f.write(planes(col))
        for c in [*range(12, 20), *range(28, V.shape[1])]: f.write(np.diff(V[:, c], prepend=np.uint8(0)).tobytes())
        f.write(planes(I)); f.write(planes(extra))

def write_texture(name, img, srgb=False, block=6, mips=True, normal=False):
    """img: uint8 [h, w, 3 or 4]. Compressed to ASTC with mipmaps filtered in linear light."""
    import astc_encoder as astc  # noqa
    from astc_encoder import ASTCConfig, ASTCContext, ASTCImage, ASTCProfile, ASTCSwizzle, ASTCType
    h, w = img.shape[:2]
    if img.shape[2] == 3: img = np.concatenate([img, np.full((h, w, 1), 255, np.uint8)], 2)
    x = img.astype(np.float32) / 255
    if srgb: x[..., :3] = x[..., :3] ** 2.2
    levels = []
    while True:
        y = x.copy()
        if normal and levels: n = y[..., :3] * 2 - 1; n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6); y[..., :3] = n * 0.5 + 0.5
        if srgb: y[..., :3] = np.clip(y[..., :3], 0, 1) ** (1 / 2.2)
        levels.append(np.clip(np.round(y * 255), 0, 255).astype(np.uint8))
        if not mips or min(x.shape[:2]) <= 4: break
        x = (x[0::2, 0::2] + x[1::2, 0::2] + x[0::2, 1::2] + x[1::2, 1::2]) / 4
    cfg = ASTCConfig(ASTCProfile.LDR_SRGB if srgb else ASTCProfile.LDR, block, block, 1, 60); ctx = ASTCContext(cfg)
    fmt = {4: 0x93B0, 5: 0x93B2, 6: 0x93B4, 8: 0x93B7}[block] + (0x20 if srgb else 0)
    os.makedirs(f"{OUT}/textures", exist_ok=True)
    with open(f"{OUT}/textures/{name}.tex", "wb") as f:
        f.write(b"TEX1" + struct.pack("<6I", fmt, 0, 0, w, h, len(levels)))
        for l in levels:
            im = ASTCImage(ASTCType.U8, l.shape[1], l.shape[0], 1, l.tobytes()); d = ctx.compress(im, ASTCSwizzle.from_str("RGBA"))
            f.write(struct.pack("<I", len(d)) + d)


def write_raw(name, img, internal, fmt, typ, levels=None):
    levels = levels or [img]; h, w = levels[0].shape[:2]
    with open(f"{OUT}/textures/{name}.tex", "wb") as f:
        f.write(b"TEX1" + struct.pack("<6I", internal, fmt, typ, w, h, len(levels)))
        for l in levels: d = l.tobytes(); f.write(struct.pack("<I", len(d)) + d)
