"""Characters and first-person hands from the MakeHuman base mesh and morphs (CC0), dressed here."""
import json, os, sys
import numpy as np
from concurrent.futures import ProcessPoolExecutor
from scipy.ndimage import gaussian_filter
from common import CACHE, Geo, OUT, rot, write_mesh, write_texture
from guns import loft, tube, spline

MH = os.environ.get("MAKEHUMAN", "/home/user/makehumancommunity/makehuman/makehuman/data")
B = dict(PELVIS=0, SPINE=1, CHEST=2, HEAD=3, UAL=4, FAL=5, HL=6, UAR=7, FAR=8, HR=9, THL=10, SHL=11, FTL=12, THR=13, SHR=14, FTR=15)

def bone_of(n):
    s = n[-1] if n.endswith((".L", ".R")) else ""
    b = n.split(".")[0]
    if b in ("root", "pelvis", "spine05"): return B["PELVIS"]
    if b in ("spine04", "spine03"): return B["SPINE"]
    if b.startswith(("spine", "breast", "clavicle", "shoulder")): return B["CHEST"]
    if b.startswith("upperarm"): return B["UA" + s]
    if b.startswith("lowerarm"): return B["FA" + s]
    if b.startswith(("wrist", "metacarpal", "finger")): return B["H" + s]
    if b.startswith("upperleg"): return B["TH" + s]
    if b.startswith("lowerleg"): return B["SH" + s]
    if b.startswith(("foot", "toe")): return B["FT" + s]
    return B["HEAD"]

class Base:
    def __init__(self):
        V, VT, self.groups, g = [], [], {}, None
        for l in open(f"{MH}/3dobjs/base.obj"):
            p = l.split()
            if not p: continue
            if p[0] == "v": V.append([float(x) for x in p[1:4]])
            elif p[0] == "vt": VT.append([float(x) for x in p[1:3]])
            elif p[0] == "g": g = self.groups.setdefault(p[1], [])
            elif p[0] == "f": g.append([tuple(int(i) - 1 for i in c.split("/")[:2]) for c in p[1:]])
        self.V, self.VT = np.array(V), np.array(VT); n = len(V)
        self.rig = json.load(open(f"{MH}/rigs/default.mhskel")); w = json.load(open(f"{MH}/rigs/default_weights.mhw"))["weights"]
        self.W = np.zeros((n, 16)); self.fine = w
        for b, l in w.items():
            a = np.array(l)
            if len(a): np.add.at(self.W, (a[:, 0].astype(int), bone_of(b)), a[:, 1])
        s = self.W.sum(1, keepdims=True); self.W = np.where(s > 0, self.W / np.maximum(s, 1e-9), np.eye(16)[2])
    def target(self, name):
        D = np.zeros_like(self.V)
        for l in open(f"{MH}/targets/{name}.target"):
            p = l.split()
            if len(p) == 4 and p[0] != "#": D[int(p[0])] = [float(x) for x in p[1:]]
        return D
    def body(self, mix, height=1.80):
        V = self.V.copy()
        for n, k in mix.items(): V += self.target(n) * k
        V = V * [-1, 1, -1] * .1                         # face -Z, metres
        skin = np.unique([v for f in self.groups["body"] for v, _ in f]); lo, hi = V[skin, 1].min(), V[skin, 1].max()
        V[:, 1] -= lo; V *= height / (hi - lo)
        return V
    def joint(self, V, name): return V[self.rig["joints"][name]].mean(0)
    def head(self, V, bone): return self.joint(V, self.rig["bones"][bone]["head"])
    def tail(self, V, bone): return self.joint(V, self.rig["bones"][bone]["tail"])

BASE = Base()

def curl_fingers(V, side, curls, thumb=(25, 20, 25), swing=0):
    """Forward kinematics on the fine rig; curls: degrees per joint for the four fingers."""
    V0, V = V, V.copy(); sg = 1 if side == "R" else -1
    wrist, mid, idx, lit = (BASE.head(V0, f"{b}.{side}") for b in ("wrist", "finger3-1", "finger2-1", "finger5-1"))
    fwd = mid - wrist; fwd /= np.linalg.norm(fwd); across = idx - lit; across /= np.linalg.norm(across)
    M = {}
    def bone_m(b): return M.get(b, np.eye(4))
    def spin(o, ax, deg): m = np.eye(4); m[:3, :3] = rot(ax, deg); m[:3, 3] = o - m[:3, :3] @ o; return m
    for f in range(1, 6):
        prev = np.eye(4)
        for k in range(1, 4):
            b = f"finger{f}-{k}.{side}"; o = BASE.head(V0, b)
            if f == 1: ax = np.cross(BASE.tail(V0, f"finger1-3.{side}") - BASE.head(V0, f"finger1-1.{side}"), across); ax /= np.linalg.norm(ax); d = thumb[k-1] * sg
            else: d = curls[f-2][k-1] * sg; ax = across
            prev = prev @ (spin(o, np.cross(across, fwd), swing) if f == 1 and k == 1 else np.eye(4)) @ spin(o, ax, d); M[b] = prev
    H = np.concatenate([V0, np.ones((len(V0), 1))], 1); acc = np.zeros_like(H); tot = np.zeros(len(V0))
    for b, l in BASE.fine.items():
        a = np.array(l)
        if not len(a) or not b.endswith(side) or not b.startswith("finger"): continue
        i = a[:, 0].astype(int); acc[i] += (H[i] @ bone_m(b).T) * a[:, 1:2]; tot[i] += a[:, 1]
    k = np.clip(tot, 0, 1)[:, None]
    V = V0 * (1 - k) + acc[:, :3] * np.where(tot > 1, 1 / np.maximum(tot, 1e-9), 1)[:, None]
    return V

class Dress:
    """Geometry plus skin weights, kept in the same order."""
    def __init__(self): self.g = Geo(); self.w = {}
    def mesh(self, mat, V, F, W, UV=None, tint=(1, 1, 1), N=None):
        F = np.asarray(F)
        if not len(F): return
        C = np.ones((len(F), 3, 4)); C[..., :3] = tint if np.ndim(tint) == 1 else np.asarray(tint)[F]
        self.g.tris(mat, V[F], UV, None, C); m, P_, N_, U_, C_ = self.g.parts[-1]
        if UV is None: self.g.parts[-1] = (m, P_, N_, U_ * (15 if mat.startswith("hair") else 3), C_)
        self.w.setdefault(mat, []).append(W[F])
    def solid(self, geo, weights):
        w = np.zeros(16); [w.__setitem__(B[k], v) for k, v in weights.items()]
        for m, P, N, UV, C in geo.parts: self.g.parts.append((m, P, N, UV, C)); self.w.setdefault(m, []).append(np.tile(w, (len(P), 3, 1)))
    def write(self, name):
        self.g.smooth(75); self.g.bake_ao(18, .28, False, .85, .3); skin = {}
        for m, l in self.w.items():
            w = np.concatenate(l); J = np.argsort(-w, axis=2)[..., :4]; skin[m] = (J.astype(np.uint8), np.take_along_axis(w, J, 2))
        write_mesh(name, self.g, skin)

def tri(faces, uv=False): return np.array([[f[i][1 if uv else 0] for i in t] for f in faces for t in (((0, 1, 2), (0, 2, 3)) if len(f) == 4 else ((0, 1, 2),))])
def normals(V, F):
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); N = np.zeros_like(V); [np.add.at(N, F[:, i], n) for i in range(3)]; return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
def subdivide(V, F, W):
    E = {}; V, W = list(V), list(W); out = []
    def mid(a, b):
        k = (min(a, b), max(a, b))
        if k not in E: E[k] = len(V); V.append((V[a] + V[b]) / 2); W.append((W[a] + W[b]) / 2)
        return E[k]
    for a, b, c in F: x, y, z = mid(a, b), mid(b, c), mid(c, a); out += [(a, x, z), (x, b, y), (z, y, c), (x, y, z)]
    return np.array(V), np.array(out), np.array(W)
def relax(V, F, n=2, k=.5, lock=None):
    E = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0)
    for _ in range(n):
        S = np.zeros_like(V); c = np.zeros(len(V))
        for a, b in ((0, 1), (1, 0)): np.add.at(S, E[:, a], V[E[:, b]]); np.add.at(c, E[:, a], 1)
        M = np.where(c[:, None] > 0, S / np.maximum(c[:, None], 1), V); V = V + (M - V) * k * (1 if lock is None else (~lock)[:, None])
    return V
def compact(V, F, W): u, i = np.unique(F, return_inverse=True); return V[u], i.reshape(F.shape), W[u]

def smooth_border(V, F, n=10):
    E = np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1); u, c = np.unique(E, axis=0, return_counts=True); u = u[c == 1]
    for _ in range(n):
        S = np.zeros_like(V); k = np.zeros(len(V)); [(np.add.at(S, u[:, a], V[u[:, b]]), np.add.at(k, u[:, a], 1)) for a, b in ((0, 1), (1, 0))]; m = k == 2; V = V.copy(); V[m] = V[m]*.4 + S[m]/2*.6
    return V

def noise3(P, scale, seed=0):
    from mathutils import noise, Vector
    return np.array([noise.noise(Vector(p * scale + seed * 13.7)) for p in P])

def garment(V, F, W, off, fold=.006, scale=(9, 5, 9), seed=0, smooth_n=3, sub=1, under=None):
    """Cloth: smoothed body envelope pushed outwards, with soft folds."""
    V, F, W = compact(V, F, W); V = relax(V, F, smooth_n)
    for _ in range(sub): V, F, W = subdivide(V, F, W)
    V = smooth_border(V, F); N = normals(V, F); n = noise3(V * np.asarray(scale), 1.0, seed); m = noise3(V * np.asarray(scale) * 2.3, 1.0, seed + 5)
    d = off + fold * (1 - np.abs(n)*2.4) + fold * .4 * m
    if under is not None: k = under(V, W); d = d * (1 - k) + k * .006   # flat below another garment
    return V + N * d[:, None], F, W

def ring_radius(P, y, h=.025, n=48):
    """Outline of a point set around height y, as radius per heading."""
    q = P[np.abs(P[:, 1] - y) < h]; c = (q.max(0) + q.min(0)) / 2; a = np.arctan2(q[:, 0] - c[0], -(q[:, 2] - c[2])); r = np.hypot(q[:, 0] - c[0], q[:, 2] - c[2]); th = np.arange(n) / n * 2*np.pi
    R = np.array([np.quantile(r[np.abs(np.angle(np.exp(1j*(a - t)))) < .22], .92) if (np.abs(np.angle(np.exp(1j*(a - t)))) < .22).any() else np.nan for t in th]); R = np.where(np.isnan(R), np.nanmean(R), R)
    return c, th, np.real(np.fft.ifft(np.fft.fft(R) * (np.abs(np.fft.fftfreq(n, 1/n)) < 7)))

def paint_skin(name, V, tone, age, stubble, dirt):
    """Albedo painted in the atlas from the 3D position of each texel."""
    S = 1024; F, T = tri(BASE.groups["body"]), tri(BASE.groups["body"], True); pos = np.zeros((S, S, 3)); hit = np.zeros((S, S), bool); UV = BASE.VT * [S, S]
    for f, t in zip(F, T):
        p = UV[t].copy(); p[:, 1] = S - p[:, 1]; lo, hi = np.floor(p.min(0) - 1).astype(int).clip(0, S-1), np.ceil(p.max(0) + 1).astype(int).clip(0, S-1)
        d = (p[1, 0]-p[0, 0])*(p[2, 1]-p[0, 1]) - (p[2, 0]-p[0, 0])*(p[1, 1]-p[0, 1])
        if abs(d) < 1e-9: continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0]+1) + .5, np.arange(lo[1], hi[1]+1) + .5)
        b = ((x-p[0, 0])*(p[2, 1]-p[0, 1]) - (p[2, 0]-p[0, 0])*(y-p[0, 1]))/d; c = ((p[1, 0]-p[0, 0])*(y-p[0, 1]) - (x-p[0, 0])*(p[1, 1]-p[0, 1]))/d; a = 1-b-c; m = (a > -.08) & (b > -.08) & (c > -.08)
        yy, xx = y[m].astype(int), x[m].astype(int); pos[yy, xx] = a[m][:, None]*V[f[0]] + b[m][:, None]*V[f[1]] + c[m][:, None]*V[f[2]]; hit[yy, xx] = True
    P = pos; rng = np.random.default_rng(len(name)); fbm = lambda s: gaussian_filter(rng.standard_normal((S, S)), s, mode="wrap") * s * 3.5
    eyeL, eyeR = BASE.head(V, "eye.L"), BASE.head(V, "eye.R"); e = (eyeL + eyeR)/2; ed = abs(eyeL[0] - eyeR[0]); mouth = (BASE.head(V, "oris01") + BASE.head(V, "oris05"))/2
    hd = V[np.unique(F)]; hd = hd[hd[:, 1] > mouth[1]]; nose = hd[hd[:, 2].argmin()]
    blob = lambda c, r: np.exp(-(((P - c)/r)**2).sum(2)); front = np.clip((e[2] + .07 - P[..., 2])/.06, 0, 1)
    c = np.ones((S, S, 3)) * tone; c *= (1 + .035*fbm(24) + .02*fbm(5) + .025*fbm(1.2))[..., None]
    red = .55*blob(nose, (.02, .022, .03)) + sum(.38*blob([s*.045, nose[1]+.004, nose[2]+.035], (.028, .024, .04)) for s in (-1, 1)) + sum(.4*blob([s*.078, e[1]-.02, e[2]+.09], (.02, .04, .03)) for s in (-1, 1))
    c *= 1 - red[..., None]*np.array([.03, .28, .30])
    lips = np.exp(-((P[..., 0]/.024)**4)) * np.exp(-(((P[..., 1]-mouth[1])/.0085)**2)) * front; c *= 1 - lips[..., None]*np.array([.18, .42, .38])
    for s in (-1, 1):
        ex = s*ed/2; c *= 1 - (.30*blob([ex, e[1]-.012, e[2]], (.020, .010, .05)) + .22*blob([ex, e[1], e[2]], (.022, .012, .05)))[..., None]*np.array([.7, 1, .9])
        arch = e[1] + .021 - 14*(P[..., 0] - ex*1.06)**2; brow = np.exp(-(((P[..., 1]-arch)/.0052)**2)) * np.exp(-(((P[..., 0]-ex*1.05)/.023)**4)) * front; hair = np.clip(brow*1.5 - .35 + .35*fbm(1.0), 0, 1); c = c*(1-hair[..., None]*.85) + hair[..., None]*.85*np.array([.07, .045, .03])
    jaw = np.clip((nose[1] - .010 - P[..., 1])/.012, 0, 1) * np.clip((P[..., 1] - mouth[1] + .105)/.03, 0, 1) * np.clip((e[2] + .095 - P[..., 2])/.03, 0, 1) * (1 - lips)
    st = np.clip(jaw*stubble*(.75 + .5*fbm(.8)), 0, .85)[..., None]; c = c*(1-st) + st*np.array([.12, .09, .075])
    c *= (1 - age*.16*np.clip(fbm(2.2), 0, 1))[..., None]; g = np.clip(dirt*(.4 + .6*fbm(16)), 0, .6)[..., None]; c = c*(1-g) + g*np.array([.22, .15, .10])
    lin = np.clip(c, 0, 1)
    from scipy.ndimage import distance_transform_edt
    i = distance_transform_edt(~hit, return_distances=False, return_indices=True); lin = lin[i[0], i[1]]
    write_texture(f"skin_{name}", np.round(lin**(1/2.2)*255).astype(np.uint8), srgb=True, block=6)
    if name == "a":  # pores and creases shared by everyone
        h = .5*fbm(1.0) + .6*fbm(3.0); gy, gx = np.gradient(gaussian_filter(h, .6)); n = np.stack([-gx*.55, gy*.55, np.ones_like(gx)], 2); n /= np.linalg.norm(n, axis=2, keepdims=True)
        write_texture("skin_nor", np.round((n*.5+.5)*255).astype(np.uint8), block=6, normal=True); r = np.clip(.52 + .08*fbm(3), 0, 1); write_texture("skin_arm", np.round(np.stack([np.ones_like(r), r, 0*r], 2)*255).astype(np.uint8), block=8)

def head_parts(d, V, spec, uvmat):
    F, T = tri(BASE.groups["body"]), tri(BASE.groups["body"], True); W = BASE.W; neck = BASE.head(V, "neck01")
    face = W[F][:, :, B["HEAD"]].mean(1) > .35; hand = (W[F][:, :, B["HL"]] + W[F][:, :, B["HR"]]).mean(1) > .45; collar = (V[F].mean(1)[:, 1] > neck[1] - .075) & (np.abs(V[F].mean(1)[:, 0]) < .11)
    k = face | hand | collar; uv = BASE.VT[T[k]] * [1, -1] + [0, 1]; d.g.tris(uvmat, V[F[k]], uv); d.w.setdefault(uvmat, []).append(W[F[k]])
    for s in ("l", "r"):
        q = V[np.unique(tri(BASE.groups[f"helper-{s}-eye"]))]; c = (q.max(0)+q.min(0))/2; r = np.ptp(q[:, 0])/2*.985; g = Geo(); pr = [(np.cos(a), np.sin(a)) for a in np.radians([180, 165, 150, 120, 90, 60, 44, 29.5, 29, 13.5, 13, 0])]
        for mat, a, b in (("eye_white", 0, 8), ("eye_iris", 8, 10), ("eye_pupil", 10, 12)): g.lathe(mat, [(-x*r, max(y*r, 1e-5)) for x, y in pr[a:b+(1 if b < 12 else 0)]], "z", c, 20)
        d.solid(g, {"HEAD": 1})

def fur(d, V, sel, colour, layers=4, step=.0028, off=.0015, sub=False):
    F = tri(BASE.groups["body"]); C = V[F].mean(1); F = F[sel(C)]
    if not len(F): return
    v, f, w = compact(V, F, BASE.W); N = normals(v, f); edge = np.zeros(len(v)); E = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1); u, n = np.unique(E, axis=0, return_counts=True); edge[np.unique(u[n == 1])] = 1
    for k in range(layers):
        p = v + (N*(1 - .6*edge[:, None]) + [0, -.45*k/layers, 0]) * (off + step*k)
        d.mesh(f"hair{min(k, 3)}", p, f, w, tint=np.array(colour)*(.65 + .35*k/max(layers-1, 1)))

def hat(d, V, colour, crown=.125, brim=.092, curl=.030, band=(.15, .10, .06), tilt=6):
    """Felt hat: creased crown and a brim rolled at the sides."""
    F = tri(BASE.groups["body"]); top = V[np.unique(F), 1].max(); q = V[np.unique(F)]; q = q[(q[:, 1] > top - .115) & (q[:, 1] < top - .085)]; c = (q.max(0)+q.min(0))/2; rx, rz = np.ptp(q[:, 0])/2 + .004, np.ptp(q[:, 2])/2 + .006
    n = 48; th = np.arange(n)/n*2*np.pi; sx, sz = np.sin(th), -np.cos(th); P = []
    def ring(kx, y, f=lambda t: 0): P.append(np.stack([sx*rx*kx, y + np.array([f(t) for t in th]), sz*rz*kx], 1))
    dent = lambda a: (lambda t: -a*np.exp(-(np.sin(t)/.45)**2))
    B1 = lambda u: (lambda t: curl*u**1.8*(np.abs(np.sin(t))**1.6*1.5 - .35) )
    for u in (1, .985, .8, .55, .28, .08): k = 1 + brim/((rx+rz)/2)*u; ring(k, -.004*(1-u), B1(u))
    nb = len(P); body = [(1.0, .010), (.985, .034), (.96, .065), (.92, .092), (.86, .112), (.74, .124), (.55, .122), (.30, .112), (.1, .104), (.001, .102)]
    for k, y in body: ring(k, y*crown/.125, dent(.018*max(0, 1 - k)))
    R = rot("x", tilt*-1); g = Geo(); o = c + [0, .004, .004]; A = np.array(P); C = np.ones((*A.shape[:2], 4)); C[..., :3] = colour; g.grid("felt", A @ R.T + o, closed_u=True, C=C, uv=lambda j, i: (i*.02, j*.03), flip=True)
    under = A[:nb+1].copy(); under[..., 1] -= .004; under[0] = A[0]; C2 = C[:nb+1].copy(); g.grid("felt", under @ R.T + o, closed_u=True, C=C2, uv=lambda j, i: (i*.02, j*.03))
    bd = np.stack([np.stack([sx*rx*k, np.full(n, y), sz*rz*k], 1) for k, y in ((1.012, .004), (1.022, .008), (1.008, .030), (.99, .032))]); C = np.ones((4, n, 4)); C[..., :3] = band; g.grid("leather", bd @ R.T + o, closed_u=True, C=C, flip=True)
    d.solid(g, {"HEAD": 1})

SPEC = {
    "bandit_a": dict(tex="a", mix={"macrodetails/caucasian-male-young": .4, "macrodetails/caucasian-male-old": .6, "macrodetails/universal-male-young-averagemuscle-averageweight": .5, "macrodetails/universal-male-old-averagemuscle-averageweight": .5}, tone=(.50, .29, .19), hat=(.13, .085, .055), shirt=(.42, .36, .27), pants=(.16, .13, .11), vest=(.10, .07, .05), mask=(.36, .05, .04), beard=(.10, .07, .05)),
    "bandit_b": dict(tex="b", mix={"macrodetails/caucasian-male-young": 1, "macrodetails/universal-male-young-minmuscle-averageweight": .35, "macrodetails/universal-male-young-averagemuscle-averageweight": .65}, tone=(.44, .25, .16), hat=(.045, .04, .038), shirt=(.20, .24, .30), pants=(.24, .19, .13), coat=(.21, .155, .10), beard=(.05, .035, .025), moustache=True),
    "bandit_c": dict(tex="c", mix={"macrodetails/african-male-young": .35, "macrodetails/caucasian-male-young": .65, "macrodetails/universal-male-young-maxmuscle-averageweight": .7, "macrodetails/universal-male-young-averagemuscle-maxweight": .3}, tone=(.33, .18, .115), hat=(.30, .23, .15), shirt=(.45, .13, .08), pants=(.10, .12, .17), mask=(.10, .12, .20), suspenders=(.13, .08, .05), beard=(.04, .03, .025)),
    "brandt": dict(tex="d", mix={"macrodetails/caucasian-male-old": .55, "macrodetails/caucasian-male-young": .45, "macrodetails/universal-male-old-maxmuscle-averageweight": .5, "macrodetails/universal-male-young-maxmuscle-averageweight": .5}, tone=(.47, .27, .18), hat=(.02, .018, .017), shirt=(.55, .52, .46), pants=(.045, .04, .04), vest=(.16, .035, .03), coat=(.035, .032, .032), beard=(.07, .045, .03), moustache=True, full=True, height=1.88),
    "tom": dict(tex="e", mix={"macrodetails/caucasian-male-old": .8, "macrodetails/caucasian-male-young": .2, "macrodetails/universal-male-old-averagemuscle-averageweight": 1}, tone=(.50, .33, .25), shirt=(.38, .40, .42), pants=(.20, .16, .12), vest=(.22, .16, .10), beard=(.34, .30, .26), moustache=True, full=True, star=True, blood=True),
    "bandit_d": dict(tex="b", borrow=True, mix={"macrodetails/caucasian-male-young": .7, "macrodetails/caucasian-male-old": .3, "macrodetails/universal-male-young-averagemuscle-averageweight": .6, "macrodetails/universal-male-young-maxmuscle-averageweight": .4}, tone=(.44, .25, .16), hat=(.18, .16, .14), shirt=(.13, .13, .14), pants=(.13, .105, .08), coat=(.26, .25, .235), mask=(.28, .24, .17), beard=(.06, .045, .035)),
    "bandit_e": dict(tex="a", borrow=True, mix={"macrodetails/caucasian-male-old": .5, "macrodetails/caucasian-male-young": .5, "macrodetails/universal-male-old-averagemuscle-maxweight": .55, "macrodetails/universal-male-young-averagemuscle-averageweight": .45}, tone=(.50, .29, .19), hat=(.055, .042, .035), shirt=(.33, .20, .13), pants=(.09, .08, .075), vest=(.20, .17, .13), beard=(.13, .065, .03), moustache=True, full=True),
    "silas": dict(tex="f", mix={"macrodetails/caucasian-male-old": .75, "macrodetails/caucasian-male-young": .25, "macrodetails/universal-male-old-averagemuscle-averageweight": .4, "macrodetails/universal-male-young-maxmuscle-averageweight": .6}, tone=(.52, .33, .25), hat=(.50, .44, .35), shirt=(.62, .60, .56), pants=(.10, .095, .10), vest=(.075, .10, .16), coat=(.16, .145, .135), beard=(.52, .49, .45), moustache=True, full=True, height=1.86),
    "kane": dict(tex="g", mix={"macrodetails/caucasian-male-young": .5, "macrodetails/caucasian-male-old": .5, "macrodetails/universal-male-young-minmuscle-averageweight": .7, "macrodetails/universal-male-old-averagemuscle-averageweight": .3}, tone=(.56, .40, .33), hat=(.012, .012, .013), shirt=(.70, .69, .66), pants=(.022, .022, .024), vest=(.02, .02, .022), coat=(.020, .020, .023), beard=(.03, .025, .022), height=1.92),
    "hollis": dict(tex="h", mix={"macrodetails/caucasian-male-old": 1, "macrodetails/universal-male-old-minmuscle-averageweight": .4, "macrodetails/universal-male-old-averagemuscle-maxweight": .6}, tone=(.56, .37, .29), shirt=(.68, .66, .60), pants=(.11, .11, .13), vest=(.12, .19, .15), beard=(.58, .56, .53), moustache=True),
    "ruiz": dict(tex="i", mix={"macrodetails/caucasian-male-young": .75, "macrodetails/african-male-young": .25, "macrodetails/universal-male-young-maxmuscle-averageweight": .8, "macrodetails/universal-male-young-averagemuscle-averageweight": .2}, tone=(.36, .20, .125), hat=(.46, .37, .22), shirt=(.55, .50, .40), pants=(.14, .115, .09), suspenders=(.20, .12, .07), beard=(.022, .018, .016), moustache=True, full=True),
    "clara": dict(tex="j", mix={"macrodetails/caucasian-female-young": 1, "macrodetails/universal-female-young-averagemuscle-averageweight": 1}, tone=(.55, .36, .28), hat=(.27, .185, .11), shirt=(.46, .52, .50), pants=(.17, .13, .10), vest=(.24, .14, .08), hair=(.24, .11, .05), braid=True, height=1.76),
}

def person(name):
    s = SPEC[name]; V = BASE.body(s["mix"], s.get("height", 1.80)); s.get("borrow") or paint_skin(s["tex"], V, np.array(s["tone"]), .12 if "braid" in s else .45, 0 if "braid" in s else .75 if "beard" in s else .3, .12 if "braid" in s else .20)
    # All characters share one skeleton: bring the joints of this body onto it.
    grip = [(62, 78, 45), (66, 82, 50), (70, 84, 50), (72, 86, 50)]; V = curl_fingers(V, "R", [(20, 45, 25)] + grip[1:], (34, 28, 35), 48); V = curl_fingers(V, "L", [(38, 50, 30)]*4, (10, 15, 20))
    d = Dress(); head_parts(d, V, s, f"skin_{s['tex']}"); W = BASE.W; F = tri(BASE.groups["helper-tights"]); C = V[F].mean(1); hipL, neck = BASE.head(V, "upperleg01.L"), BASE.head(V, "neck01"); belt = hipL[1] + .075; wf = W[F].mean(1); arm = wf[:, [4, 5, 6, 7, 8, 9]].sum(1); foot = wf[:, [12, 15]].sum(1); wristy = max(BASE.head(V, "wrist.L")[1], 0)
    notHand = wf[:, [6, 9]].sum(1) < .5; sd = len(name)
    v, f, w = garment(V, F[(C[:, 1] < belt + .025) & (arm < .3) & (foot < .5)], W, .018, .011, (11, 6, 11), sd); bot = v[:, 1] < .16; d.mesh("denim", v, f, w, tint=s["pants"]); hips = v
    sv, sf, sw = garment(V, F[(C[:, 1] > belt - .03) & notHand & (C[:, 1] < neck[1] + .012)], W, .015, .011, (10, 9, 10), sd + 1, under=(lambda P, w: np.clip((.42 - w[:, 4:10].sum(1))*4, 0, 1)*(np.abs(P[:, 0]) < .19)) if 'vest' in s else None); up = d.mesh("cotton", sv, sf, sw, tint=s["shirt"])
    # Boots: tall shaft over the trousers, sole and heel
    for side, x in (("L", -1), ("R", 1)):
        m = (C[:, 1] < .33) & (C[:, 0]*x > 0) & (arm < .3); bv, bf, bw = garment(V, F[m], W, .019, .003, (14, 14, 14), sd + 2, 5, 1); q = bv[:, 1] < .035; bv[q, 1] = np.maximum(bv[q, 1], .026); d.mesh("boot", bv, bf, bw, tint=(.30, .27, .26))
        ft = bv[bv[:, 1] < .06]; zf, zb = ft[:, 2].min(), ft[:, 2].max(); cx = lambda z: np.array([ft[np.abs(ft[:, 2]-z) < .02][:, 0].min(), ft[np.abs(ft[:, 2]-z) < .02][:, 0].max()]); g = Geo(); zs = np.linspace(zf + .004, zb - .004, 14); L = [cx(z) for z in zs]
        out = [(l[0]+.001, z) for z, l in zip(zs, L)] + [(l[1]-.001, z) for z, l in list(zip(zs, L))[::-1]]; out = np.array(out); top, bt = np.c_[out[:, 0], np.full(len(out), .034), out[:, 1]], np.c_[out[:, 0], np.full(len(out), .016), out[:, 1]]; n = len(out)
        for i in range(n): k = (i+1) % n; g.tris("sole", [[top[i], bt[k], bt[i]], [top[i], top[k], bt[k]]]); g.tris("sole", [[bt[i], bt[k], bt.mean(0)]])
        g.parts = [(m_, np.where(np.sum(N_[:, :1]*(P_.mean(1, keepdims=True) - top.mean(0)), 2, keepdims=True) < 0, P_[:, ::-1], P_), N_, U_, C_) for m_, P_, N_, U_, C_ in g.parts]; g2 = Geo(); [g2.tris(m_, P_) for m_, P_, *_ in g.parts]
        h = cx(zb - .035); g2.box("sole", (h.mean(), .013, zb - .037), (np.ptp(h)*.92, .026, .062)); d.solid(g2, {"FT" + side: 1})
    torso = arm < .22
    if "vest" in s:
        front = (C[:, 2] < BASE.head(V, "spine02")[2]) ; vee = front & (np.abs(C[:, 0]) < np.clip((C[:, 1] - (neck[1] - .25))*.30, 0, .075)); v, f, w = garment(V, F[(C[:, 1] > belt - .055) & (arm < .42) & (np.abs(C[:, 0]) < .178) & ~vee & (C[:, 1] < neck[1] + .004)], W, .020, .004, (8, 6, 8), sd + 3, 1); d.mesh("wool", v, f, w, tint=s["vest"])
        g = Geo(); T_ = v[(np.abs(v[:, 0]) < .012)]
        for y in np.linspace(belt - .02, neck[1] - .27, 5): q = T_[np.abs(T_[:, 1] - y) < .02]; z = q[:, 2].min() if len(q) else -.13; g.lathe("gun_brass", [(-.004, .0001), (-.003, .006), (.002, .0065)], "z", (0, y, z), 10)
        if s.get("star"):
            q = v[(np.abs(v[:, 0] + .085) < .02) & (np.abs(v[:, 1] - (neck[1] - .17)) < .02)]; z = q[:, 2].min() - .004; pts = [(.030 if i % 2 == 0 else .013)*np.array([np.sin(i*np.pi/5), np.cos(i*np.pi/5)]) for i in range(10)]
            for i in range(10): a, b = pts[i], pts[(i+1) % 10]; g.tris("gun_brass", [[(-.085 + a[0], neck[1]-.17 + a[1], z), (-.085, neck[1]-.17, z - .006), (-.085 + b[0], neck[1]-.17 + b[1], z)]][::1]); 
            g.parts = [(m_, P_ if N_[0, 0, 2] < 0 else P_[:, ::-1], N_ if N_[0, 0, 2] < 0 else -N_, U_, C_) for m_, P_, N_, U_, C_ in g.parts[:-10]] + [(m_, P_ if N_[0, 0, 2] < 0 else P_[:, ::-1], N_ if N_[0, 0, 2] < 0 else -N_, U_, C_) for m_, P_, N_, U_, C_ in g.parts[-10:]]
        d.solid(g, {"CHEST": .6, "SPINE": .4})
    if "coat" in s:
        open_ = (C[:, 2] < BASE.head(V, "spine02")[2]) & (np.abs(C[:, 0]) < .055 + np.clip((C[:, 1] - neck[1] + .22)*.18, 0, .05)); v, f, w = garment(V, F[(C[:, 1] > belt - .02) & notHand & ~open_ & (C[:, 1] < neck[1] + .02)], W, .034, .011, (8, 7, 8), sd + 4); d.mesh("wool", v, f, w, tint=s["coat"])
        # Tails: a cone from the waist to the calves, split in front and behind, following the thighs
        c, th, r = ring_radius(v[w[:, 4:10].sum(1) < .3], belt + .03); n = 64; T_ = np.linspace(np.radians(26), np.radians(334), n); y1, rows = .36, 14; P, Wt = [], []
        for j in range(rows):
            u = j/(rows-1); rr = np.interp(T_, th, r, period=2*np.pi) + .006 + u*.085 + .016*u*np.sin(T_*9 + 1.3); y = belt + .02 - u*(belt + .02 - y1); P.append(np.stack([c[0] + np.sin(T_)*rr, np.full(n, y) + .02*u*np.sin(T_*3), c[2] - np.cos(T_)*rr], 1)); wt = np.zeros((n, 16)); rt = np.clip(np.sin(T_)*2.2 + .5, 0, 1); leg = .72*min(1, u*2.2); wt[:, B["PELVIS"]] = 1 - leg; wt[:, B["THR"]] = leg*rt; wt[:, B["THL"]] = leg*(1-rt); Wt.append(wt)
        P, Wt = np.array(P), np.array(Wt); idx = np.arange(rows*n).reshape(rows, n); ff = np.concatenate([np.stack([idx[:-1, :-1], idx[1:, :-1], idx[1:, 1:]], 2).reshape(-1, 3), np.stack([idx[:-1, :-1], idx[1:, 1:], idx[:-1, 1:]], 2).reshape(-1, 3)]); PV = P.reshape(-1, 3); t = PV[ff[0]]; fn = np.cross(t[1]-t[0], t[2]-t[0]); ff = ff if np.dot(fn, t.mean(0) - c) > 0 else ff[:, ::-1]; d.mesh("wool", PV, ff, Wt.reshape(-1, 16), tint=s["coat"])
        # Collar
        g = Geo(); nk = V[np.unique(F)]; cc, tt, rr = ring_radius(nk[np.abs(nk[:, 0]) < .085], neck[1] + .035, .02); rr = rr + .016; K = np.linspace(np.radians(38), np.radians(322), 40); R0 = np.interp(K, tt, rr, period=2*np.pi); X = np.array([[cc[0] + np.sin(a)*(q + e), neck[1] + h, cc[2] - np.cos(a)*(q + e)] for e, h in ((-.002, -.03), (.000, .040), (.010, .043), (.030, -.004), (.042, -.034)) for a, q in zip(K, R0)]).reshape(5, 40, 3); CC = np.ones((5, 40, 4)); CC[..., :3] = np.array(s["coat"])*.85; g.grid("wool", X, C=CC); d.solid(g, {"CHEST": .8, "HEAD": .2})
    if "suspenders" in s:
        for x in (-1, 1):
            g = Geo(); P = []
            for a in np.linspace(0, 1, 26):
                y = belt + (neck[1] - .035 - belt)*np.sin(a*np.pi); x0 = x*(.085 + .012*np.sin(a*np.pi)); fr = a < .5; q = sv[(np.abs(sv[:, 0] - x0) < .02) & (np.abs(sv[:, 1] - y) < .02)]; z = (q[:, 2].min() - .004 if fr else q[:, 2].max() + .004) if len(q) else 0; P.append([[x0 - .017, y, z], [x0 + .017, y, z]])
            P = np.array(P); CC = np.ones((26, 2, 4)); CC[..., :3] = s["suspenders"]; g.grid("leather", P, C=CC); d.solid(g, {"CHEST": .55, "SPINE": .45})
    # Belt, buckle, cartridges, holster
    for y0, h, dr, col in ((belt, .040, .004, (.30, .20, .13)), (belt - .035, .055, .012, (.38, .24, .14))):
        c, th, r = ring_radius(np.concatenate([hips, sv]), y0, .03); g = Geo(); tl = lambda t: (-.035*np.sin(t) if dr > .01 else 0); P = np.array([[[c[0] + np.sin(t)*(q + e), y0 + yy + tl(t), c[2] - np.cos(t)*(q + e)] for t, q in zip(th, r)] for e, yy in ((-.004, -h/2), (dr, -h/2), (dr, h/2), (-.004, h/2))]); CC = np.ones((4, len(th), 4)); CC[..., :3] = col; g.grid("leather", P, closed_u=True, C=CC, flip=True); z = c[2] - r[0] - dr; g.box("gun_brass", (0, y0, z - .003), (.052, h*.95, .006)); g.box("leather", (0, y0, z - .0065), (.030, h*.5, .002), tone=.3)
        if dr > .01:
            for t in np.radians(np.arange(60, 300, 7.0)):
                if abs(t - np.radians(90)) < .3: continue
                q = np.interp(t, th, r, period=2*np.pi) + dr + .004; p = np.array([c[0] + np.sin(t)*q, y0 + tl(t), c[2] - np.cos(t)*q]); g.cyl("gun_brass", p + [0, -.017, 0], p + [0, .016, 0], .0052, 6)
            hx = c[0] + np.interp(np.radians(90), th, r) + dr + .018; top = y0 - .035; H = Geo(); loft(H, "leather", [((hx, top + .02, c[2]), .024, .040, 90), ((hx, top - .04, c[2] - .004), .026, .044, 90), ((hx, top - .12, c[2] - .012), .022, .034, 90), ((hx + .002, top - .21, c[2] - .02), .017, .024, 90)], 18, 2.6); H.parts = [(m_, P_, N_, U_, np.concatenate([np.tile([.34, .21, .13], (*C_.shape[:2], 1)), C_[..., 3:]], 2)) for m_, P_, N_, U_, C_ in H.parts]; d.solid(H, {"PELVIS": .55, "THR": .45})
        d.solid(g, {"PELVIS": 1})
    # Head: hair, beard, bandana, hat
    e = (BASE.head(V, "eye.L") + BASE.head(V, "eye.R"))/2; mouth = (BASE.head(V, "oris01") + BASE.head(V, "oris05"))/2; bd = V[np.unique(tri(BASE.groups["body"]))]; h_ = bd[bd[:, 1] > mouth[1]]; nose = h_[h_[:, 2].argmin()]; topy = bd[:, 1].max(); hairc = s.get("hair", s.get("beard"))
    fur(d, V, lambda P: (P[:, 1] > e[1] - .055) & (P[:, 2] > e[2] + .100 - .35*np.clip(P[:, 1] - e[1] - .045, 0, 1)) & ~((np.abs(P[:, 0]) > .068) & (P[:, 1] < e[1] + .012) & (P[:, 2] < e[2] + .125)) & (P[:, 2] > e[2] + .03), hairc, 4, .0040)
    if s.get("braid"):   # long hair: a cap at the back of the head and a braid down to the shoulder blades
        fur(d, V, lambda P: (P[:, 1] > e[1] - .085) & (P[:, 2] > e[2] + .118) & (P[:, 1] < e[1] + .09), hairc, 6, .0055, .004)
        back = bd[(np.abs(bd[:, 0]) < .03)]; zb = lambda y: back[np.abs(back[:, 1] - y) < .03][:, 2].max(); ys = np.linspace(e[1] - .045, e[1] - .47, 40); g = Geo(); n = 14; th = np.arange(n)/n*2*np.pi
        path = np.array([[.012*np.sin(y*30), y, max(zb(y), zb(max(y, e[1] - .02)) - .10) + .040] for y in ys]); path[:, 2] = gaussian_filter(path[:, 2], 3, mode="nearest")
        for q in range(3):
            P = []
            for k, c in enumerate(path): a = k*.62 + q*2*np.pi/3; u = k/39; r = .0165*(1 - .45*u)*(1 if u < .97 else .4); P.append(np.stack([c[0] + np.sin(a)*r*.95 + np.sin(th)*r, np.full(n, c[1]), c[2] + np.sin(2*a)*r*.45 + np.cos(th)*r], 1))
            CC = np.ones((40, n, 4)); CC[..., :3] = np.array(hairc)*(.75 + .2*np.sin(np.arange(40)*.62 + q*2.1))[:, None, None]; g.grid("felt", np.array(P), closed_u=True, C=CC)
        g.cyl("leather", path[-3] + [0, .008, 0], path[-3] - [0, .012, 0], .015, 10); d.solid(g, {"CHEST": .7, "HEAD": .3})
    if s.get("moustache"): fur(d, V, lambda P: (np.abs(P[:, 0]) < .031) & (P[:, 1] < nose[1] - .006) & (P[:, 1] > mouth[1] + .002) & (P[:, 2] < e[2] + .03), hairc, 5, .0030, .002)
    if s.get("full"): fur(d, V, lambda P: (P[:, 1] < mouth[1] - .006 + .9*np.clip(np.abs(P[:, 0]) - .03, 0, .045)) & (P[:, 1] > mouth[1] - .070) & (P[:, 2] < e[2] + .085) , hairc, 5, .0038, .002)
    if "mask" in s:
        FF = np.concatenate([tri(BASE.groups["body"])]); CC = V[FF].mean(1); fr = np.clip((e[2] + .06 - CC[:, 2])/.05, 0, 1); lowlim = neck[1] - .005 - .045*fr; m = (CC[:, 1] < nose[1] + .020 - .25*np.clip(CC[:, 2] - e[2], 0, .12)*0) & (CC[:, 1] > lowlim) & (np.abs(CC[:, 0]) < .115) & (W[FF][:, :, B["HEAD"]].mean(1) > .1)
        v, f, w = compact(V, FF[m], W); v = relax(v, f, 14, .6); N = normals(v, f); v = relax(v + N*.010, f, 3); v, f, w = subdivide(v, f, w); N = normals(v, f); v = v + N*(.004 + .0045*noise3(v*[18, 7, 18], 1., 3))[:, None]; d.mesh("cotton", v, f, w, tint=s["mask"])
    if "hat" in s: hat(d, V, s["hat"])
    if s.get("blood"):
        for m_, P_, N_, U_, C_ in d.g.parts:
            if m_ in ("wool", "cotton"): k = np.clip(1.4 - np.linalg.norm((P_ - [.05, belt + .13, -.13])/[.085, .11, .10], axis=2) + .3*np.sin(P_[..., 0]*90)*np.sin(P_[..., 1]*70), 0, 1)[..., None]; C_[..., :3] = C_[..., :3]*(1-k) + k*np.array([.10, .006, .004])
    # Retarget to the common skeleton
    J = skeleton(V); ref = skeleton(BASE.body(SPEC["bandit_a"]["mix"])); DEF = [(0, 1), (1, 2), (2, 3), (3, 4), (5, 6), (6, 7), (7, 8), (9, 10), (10, 11), (11, 12), (13, 14), (14, 15), (15, 16), (17, 18), (18, 19), (19, 20)]
    M = []
    for a, b in DEF:
        x, y = J[b]-J[a], ref[b]-ref[a]; k = np.linalg.norm(y)/np.linalg.norm(x); x, y = x/np.linalg.norm(x), y/np.linalg.norm(y); ax = np.cross(x, y); sn = np.linalg.norm(ax); Rm = rot(ax/sn, np.degrees(np.arcsin(min(sn, 1)))) if sn > 1e-6 else np.eye(3); M.append((Rm*k, ref[a] - Rm*k @ J[a]))
    seen = {}
    for i, (m_, P_, N_, U_, C_) in enumerate(d.g.parts):
        j = seen.get(m_, 0); seen[m_] = j+1; w = d.w[m_][j]; out = sum((P_ @ Rk.T + tk)*w[..., b:b+1] for b, (Rk, tk) in enumerate(M)); d.g.parts[i] = (m_, out, N_, U_, C_)
    d.write(name)

def skeleton(V):
    hl, hr = BASE.head(V, "upperleg01.L"), BASE.head(V, "upperleg01.R"); pel = (hl + hr)/2 + [0, .03, 0]; neck = BASE.head(V, "neck01"); top = V[np.unique(tri(BASE.groups["body"])), 1].max(); sp, ch = BASE.head(V, "spine04"), BASE.head(V, "spine02"); J = [pel, sp, ch, neck, np.array([0, top, neck[2] - .01])]
    for s in "LR": J += [BASE.head(V, f"{b}.{s}") for b in ("upperarm01", "lowerarm01", "wrist", "finger3-1")]
    for s in "LR": J += [BASE.head(V, f"{b}.{s}") for b in ("upperleg01", "lowerleg01", "foot", "toe2-1")]
    J = np.array(J); J[:5, 0] = 0; return J

def held(name, grips):
    """Bare hands and coat sleeves around a weapon; grips: (side, centre, forward, up, finger curls, thumb, wrist bend)."""
    base = BASE.body(SPEC["brandt"]["mix"], 1.86); W = BASE.W; d = Dress(); unit = lambda x: np.asarray(x, float)/np.linalg.norm(x)
    for side, centre, fw, up, curls, thumb, swing, bend in grips:
        V = curl_fingers(base, side, curls, thumb, swing); J = lambda b, t=False: (BASE.tail if t else BASE.head)(V, f"{b}.{side}"); J0 = lambda b: BASE.head(base, f"{b}.{side}")
        wrist = J0("wrist"); u = J0("finger2-1") - J0("finger5-1"); f = unit((J0("finger3-1") + J0("finger4-1"))/2 - wrist); u = unit(u - f*(u @ f)); n = np.cross(u, f)
        hv = np.unique(tri(BASE.groups["body"])); tips = hv[W[hv, B["H" + side]] > .9]; q = V[tips]; rel = (q - J0("finger3-1")) @ n; n = n if abs(rel.max()) > abs(rel.min()) else -n; flip = np.sign(np.cross(u, f) @ n)
        P = [J0("finger3-1"), J0("finger4-1")]; c = np.mean(P, 0) + n*.030 + f*.004   # inside the curled fingers
        F_ = unit(fw); U_ = unit(np.asarray(up) - F_*(np.asarray(up) @ F_)); R = np.stack([U_, F_, np.cross(U_, F_)*flip], 1) @ np.stack([u, f, n], 1).T
        X = (V - c) @ R.T + centre; w0 = (wrist - c) @ R.T + centre; fa = W[:, B["FA" + side]] + W[:, B["UA" + side]]; Q = (X - w0) @ rot(*bend).T + w0; X = X*(1 - fa[:, None]) + Q*fa[:, None]
        T = tri(BASE.groups["body"]); TU = tri(BASE.groups["body"], True); k = (W[T][:, :, B["H" + side]].mean(1) > .02) & (W[T][:, :, B["H" + side]].mean(1) + W[T][:, :, B["FA" + side]].mean(1) > .9)
        d.g.tris("skin_b", X[T[k]], BASE.VT[TU[k]]*[1, -1] + [0, 1]); d.w.setdefault("skin_b", []).append(W[T[k]])
        T = tri(BASE.groups["helper-tights"]); a = W[T].mean(1); el = BASE.head(base, f"lowerarm01.{side}"); ax = unit(wrist - el); s = (base[T].mean(1) - wrist) @ ax; k = (a[:, B["FA" + side]] + a[:, B["UA" + side]] + a[:, B["H" + side]] > .8) & (s < -.012)
        for mat, off, fold, col, cut in (("cotton", .010, .004, (.50, .45, .36), -.004), ("wool", .019, .009, (.17, .125, .085), -.045)):
            m = k & (s < cut); v, ff, w = garment(X, T[m], W, off, fold, (13, 11, 13), 2, 3, 1); d.mesh(mat, v, ff, w, tint=col); N = normals(v, ff); d.mesh(mat, v - N*.003, ff[:, ::-1], w, tint=np.array(col)*.35)
    d.g.smooth(70); d.g.bake_ao(24, .09, False, .8, .35); write_mesh(name, d.g)

def hands():
    G = [(20, 48, 30), (58, 76, 45), (62, 78, 45), (66, 80, 45)]; by = .058; T = (38, 28, 35)
    held("hand_revolver", [("R", np.array([0, .052 - .070, .020]), (0, -.30, -.95), (0, 1, -.3), G, T, 52, ("x", 24))])
    left = ("L", np.array([0, by - .030, -.255]), (.93, .30, -.22), (.1, 0, -1), [(38, 62, 40)]*4, (12, 15, 20), 0, ("y", 0))
    for n, z in (("hand_carbine", .078), ("hand_shotgun", .085)): held(n, [("R", np.array([0, by - .036, z]), (-.05, -.38, -.92), (0, 1, -.35), G, T, 52, ("x", 26)), (left if n == "hand_carbine" else (left[0], left[1] + [0, -.006, -.08], *left[2:]))])

if __name__ == "__main__":
    J = skeleton(BASE.body(SPEC["bandit_a"]["mix"])); open(f"{OUT}/skeleton.txt", "w").write("\n".join("%.5f %.5f %.5f" % tuple(p) for p in J) + "\n"); print(np.round(J, 3).tolist())
    names = sys.argv[1:] or list(SPEC)
    if names == ['hands']: hands()
    else:
        with ProcessPoolExecutor(4) as ex: list(ex.map(person, names)); hands()
