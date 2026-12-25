"""Ground, hills, rocks, dead tree and brush."""
import glob, sys
import numpy as np
from concurrent.futures import ProcessPoolExecutor
from PIL import Image
from common import CACHE, Geo, rot, write_mesh, write_texture
PH = f"{CACHE}/ph/models"

def noise(x, z, seed=0, octaves=4):
    from mathutils import noise as n, Vector
    f = np.vectorize(lambda a, b: n.fractal(Vector((a, b, seed * 17.3)), 1.0, 2.0, octaves)); return f(x, z)

def scan(name, mat, tris, parts=None):
    """Imports a Poly Haven model, reduced to about `tris` triangles per part; y up, base at 0."""
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f"{PH}/{name}/{name}.gltf"); res = []
    for o in sorted([o for o in bpy.data.objects if o.type == "MESH"], key=lambda o: o.name):
        o.data.calc_loop_triangles(); n = len(o.data.loop_triangles)
        if n > tris: m = o.modifiers.new("d", "DECIMATE"); m.ratio = tris / n
        me = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); me.calc_loop_triangles()
        V = np.array([v.co[:] for v in me.vertices])[:, [0, 2, 1]] * [1, 1, -1]; T = np.array([t.vertices[:] for t in me.loop_triangles]); L = np.array([t.loops[:] for t in me.loop_triangles])
        N = np.array([c.vector[:] for c in me.corner_normals])[:, [0, 2, 1]] * [1, 1, -1]; uv = np.array([u.uv[:] for u in me.uv_layers[0].data]) * [1, -1] + [0, 1]
        V -= [(V[:, 0].max()+V[:, 0].min())/2, V[:, 1].min(), (V[:, 2].max()+V[:, 2].min())/2]; g = Geo(); g.tris(mat, V[T], uv[L], N[L]); res.append(g)
    d = f"{PH}/{name}/textures/"; im = lambda k: np.asarray(Image.open(glob.glob(f"{d}*_{k}_1k.*")[0]).convert("RGB"))
    a = glob.glob(f"{d}*alpha*"); dif = im("diff")
    if a: dif = np.concatenate([dif, np.asarray(Image.open(a[0]).convert("L").resize(dif.shape[1::-1]))[..., None]], 2)
    write_texture(mat, dif, srgb=True, block=6); write_texture(mat + "_nor", im("nor_gl"), block=6, normal=True); r = im("arm")[..., 1]; write_texture(mat + "_arm", np.stack([r*0 + 255, r, r*0], 2), block=8)
    return res

def ground():
    g = Geo(); xs, zs = np.linspace(-70, 70, 141), np.linspace(-150, 60, 211); X, Z = np.meshgrid(xs, zs); n = noise(X*.05, Z*.05, 1); m = noise(X*.35, Z*.35, 2)
    street = np.clip((np.abs(X) - 5.5)/6, 0, 1); Y = .035*m*street + np.clip((np.hypot(X, (Z + 40)*.62) - 40)/30, 0, 1)**2*(1.6 + 2.2*n) - .012
    ruts = sum(np.exp(-((X - c - .4*np.sin(Z*.05))/.28)**2) for c in (-1.9, -.4, 1.0, 2.5)); Y -= .012*ruts*(street < .05)
    C = np.ones((*X.shape, 4)); C[..., :3] = (1 - .16*np.clip(ruts, 0, 1))[..., None]*(.95 + .12*n[..., None]); C[..., 3] = np.clip(.5 + n*.9 + m*.35 + street*.35 - .2*np.clip(ruts, 0, 1), 0, 1)
    g.grid("ground", np.stack([X, Y, Z], 2)[::-1], uv=None, C=np.clip(C, 0, 1)[::-1]); fix(g, 2.5); write_mesh("ground", g)

def fix(g, s, up=True):
    for i, (m, P, N, U, C) in enumerate(g.parts):
        if up and N[..., 1].mean() < 0: P, N, C = P[:, ::-1], -N[:, ::-1], C[:, ::-1]
        U = np.stack([P[..., 0], P[..., 2]], 2)/s; g.parts[i] = (m, P, N, U, C)

def hills():
    g = Geo(); n = 360; th = np.arange(n + 1)/n*2*np.pi; r = np.array([62, 75, 90, 110, 135, 150, 156, 160, 164, 170, 178, 186, 192, 198, 215, 260, 330, 420.])
    T, R = np.meshgrid(th, r); X, Z = np.sin(T)*R, -40 - np.cos(T)*R; c = noise(np.cos(T)*1.7, np.sin(T)*1.7, 5, 3); d = noise(X*.02, Z*.02, 6, 5); f = noise(np.cos(T)*22, np.sin(T)*22, 8, 3)
    mesa = np.clip((c - .02)*9, 0, 1); front = np.clip((R + f*9 - 152)/14, 0, 1)**.7; top = 20 + 26*np.clip(c + .2, 0, 1); far = np.clip((R - 200)/200, 0, 1)
    Y = -1.5 + 4*np.clip((R - 62)/90, 0, 1)*(1 + d) + mesa*(front*top + np.clip((R + f*9 - 172)/8, 0, 1)*top*.55) + far*30*(1 + .8*d) + d*2*np.clip((R-80)/40, 0, 1)
    band = .85 + .22*np.sin(Y*.9 + d*3); C = np.ones((*X.shape, 4)); slope = np.clip(np.abs(np.gradient(Y, axis=0))/6, 0, 1); C[..., :3] = band[..., None]; C[..., 3] = 1 - slope
    g.grid("hills", np.stack([X, Y, Z], 2), C=np.clip(C, 0, 1)); g.smooth(50); m, P, N, U, C = g.parts[0]
    if N[..., 1].mean() < 0: P, N, C = P[:, ::-1], -N[:, ::-1], C[:, ::-1]
    a = np.arctan2(P[..., 0], P[..., 2] + 40); a = np.where(a - a[:, :1] > 3, a - 2*np.pi, np.where(a - a[:, :1] < -3, a + 2*np.pi, a)); g.parts = [(m, P, N, np.stack([a*150/14, (np.hypot(P[..., 0], P[..., 2] + 40) + P[..., 1])/14], 2), C)]; write_mesh("hills", g)

def rocks():
    b4, b2 = scan("namaqualand_boulder_04", "boulder_a", 5000)[0], scan("namaqualand_boulder_02", "boulder_b", 5000)[0]; g = Geo(); g.add(b4, rot("y", 30), (0, -.25, 0), .95); g.add(b2, rot("y", -40), (2.0, -.12, .7), .75); g.bake_ao(16, 1.2, True, .8, .3); write_mesh("rock", g)

def tree(): g = Geo(); t = scan("dead_quiver_trunk", "deadwood", 6000)[0]; g.add(t, np.eye(3), (0, -.15, 0), 2.1); g.bake_ao(12, .8, True, .7, .3); write_mesh("deadtree", g)

def brush():
    gr, sh = scan("grass_medium_02", "grass", 130), scan("shrub_03", "sage", 420); rng = np.random.default_rng(4)
    keep = [(-10.5, -8), (-10.5, -21), (-11.5, -36), (-10.5, -51), (-10.5, -64), (10.5, -6), (10.8, -20), (11.5, -35), (10.5, -50), (10.5, -63)]
    parts = [Geo() for _ in range(8)]; placed = 0
    while placed < 520:
        x, z = rng.uniform(-38, 38), rng.uniform(-100, 30)
        if abs(x) < 5.2 and -76 < z < 12 and rng.random() > .04: continue
        if any(abs(x-a) < 6.2 and abs(z-b) < 7.3 for a, b in keep) or np.hypot(x, z + 80) < 9: continue
        if rng.random() > 1.25 - abs(x)/45: continue
        q = (0 if x < 0 else 1) + 2*int(np.clip((22 - z)/32, 0, 3))
        for _ in range(rng.integers(1, 4)):
            p = (x + rng.normal(0, .35), -.03, z + rng.normal(0, .35)); s = rng.random() < .22; src = (sh if s else gr)[rng.integers(4 if s else 5)]; R = rot("y", rng.uniform(0, 360)); k = rng.uniform(1.6, 2.6) if s else rng.uniform(1.1, 2.0); parts[q].add(src, R, p, k)
        placed += 1
    for i, g in enumerate(parts):
        for j, (m, P, N, U, C) in enumerate(g.parts): h = np.clip(P[..., 1]/.25, 0, 1); C = C.copy(); C[..., 3] = .35 + .65*h; N = N*.35 + [0, .65, 0]; N /= np.linalg.norm(N, axis=2, keepdims=True); g.parts[j] = (m, P, N, U, C)
        write_mesh(f"brush{i}", g)
ALL = dict(ground=ground, hills=hills, rocks=rocks, tree=tree, brush=brush)
def run(n): ALL[n]()
if __name__ == "__main__":
    with ProcessPoolExecutor(4) as ex: list(ex.map(run, sys.argv[1:] or list(ALL)))
