"""Mobilier urbain et tramway modélisés avec Blender (module bpy) : pièces biseautées, surfaces lissées, ombres de contact calculées par Cycles et rangées dans les sommets.
Repère du jeu : x vers l'arrière de l'objet, y en haut, z le long de la rue. Sortie : assets/pc/ville/mobilier/*.glb.
Usage : python tools/mobilier.py [--vue image.png] [nom…]        (pip install bpy)"""
import bpy, bmesh, sys, math, os
from mathutils import Vector, Matrix
OUT = 'assets/pc/ville/mobilier/'; os.makedirs(OUT, exist_ok=True)
A = sys.argv[1:]; VUE = None
if '--vue' in A: i = A.index('--vue'); VUE = A[i + 1]; A = A[:i] + A[i + 2:]
PI = math.pi
MAT = {     # couleur linéaire, rugosité, métal, [émission], [opacité]
    'acier': ((.46, .47, .48), .34, 1), 'galva': ((.52, .54, .55), .48, .9), 'fonte': ((.022, .026, .025), .42, .3), 'gris': ((.13, .14, .15), .40, .4), 'noir': ((.018, .019, .02), .5, 0), 'caoutchouc': ((.012, .012, .012), .85, 0),
    'bois': ((.27, .145, .065), .62, 0), 'lumiere': ((.80, .79, .74), .25, 0), 'verre': ((.60, .70, .70), .04, 0, None, .22), 'verre_sombre': ((.012, .014, .016), .05, 0), 'rouge': ((.52, .012, .016), .30, 0), 'jaune': ((.82, .50, .004), .28, 0),
    'vert': ((.018, .12, .055), .35, 0), 'bleu': ((.02, .07, .24), .32, 0), 'blanc': ((.78, .79, .78), .30, 0), 'beton': ((.42, .40, .37), .92, 0), 'laiton': ((.60, .42, .13), .3, 1), 'rotin': ((.42, .24, .10), .7, 0), 'bordeaux': ((.20, .015, .02), .6, 0), 'led': ((.05, .6, .2), .4, 0, (.1, .9, .35)), 'affiche': ((.55, .60, .66), .2, 0), 'cadre': ((.08, .22, .34), .22, .3), 'caisse': ((.8, .1, .3), .2, 0), 'phare': ((.9, .9, .88), .08, 0), 'siege': ((.06, .10, .22), .8, 0), 'sol': ((.10, .10, .11), .6, 0)}
def mat(n):
    m = bpy.data.materials.get(n)
    if m: return m
    m = bpy.data.materials.new(n); m.use_nodes = True; b = next(x for x in m.node_tree.nodes if x.type == 'BSDF_PRINCIPLED'); c, r, me, *x = MAT[n]
    b.inputs['Base Color'].default_value = (*c, 1); b.inputs['Roughness'].default_value = r; b.inputs['Metallic'].default_value = me
    if x and x[0]: b.inputs['Emission Color'].default_value = (*x[0], 1); b.inputs['Emission Strength'].default_value = 1.5
    if len(x) > 1: b.inputs['Alpha'].default_value = x[1]
    return m
parts = []
def piece(bm, m, bev=0., seg=2, sub=0, lisse=35, T=None):
    """Range une pièce : biseau, subdivision, normales pondérées."""
    me = bpy.data.meshes.new('p'); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new('p', me); bpy.context.collection.objects.link(o); me.materials.append(mat(m))
    if T: me.transform(T)
    if bev: q = o.modifiers.new('b', 'BEVEL'); q.width = bev; q.segments = seg; q.limit_method = 'ANGLE'; q.angle_limit = math.radians(32); q.harden_normals = False
    if sub: q = o.modifiers.new('s', 'SUBSURF'); q.levels = q.render_levels = sub
    for p in me.polygons: p.use_smooth = True
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    for q in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=q.name)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(lisse)); 
    for q in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=q.name)
    if bev: q = o.modifiers.new('w', 'WEIGHTED_NORMAL'); q.keep_sharp = True; bpy.ops.object.modifier_apply(modifier='w')
    o.select_set(False); parts.append(o); return o
def V(*p): return Vector(p)
def box(m, x, y, z, a, b, c, bev=.008, seg=2, R=None):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bm.transform(Matrix.Translation((x, y, z)) @ (R or Matrix()) @ Matrix.Diagonal((a, b, c, 1))); return piece(bm, m, bev, seg)
def loft(m, L, ferme=(True, True), bev=0., sub=0, boucle=False, lisse=35):
    """Peau tendue entre des contours de même nombre de points."""
    bm = bmesh.new(); R = [[bm.verts.new(p) for p in l] for l in L]; n = len(L[0])
    for a, b in zip(R, R[1:] + (R[:1] if boucle else [])):
        for i in range(n): bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    if not boucle:
        if ferme[0]: bm.faces.new(R[0][::-1])
        if ferme[1]: bm.faces.new(R[-1])
    return piece(bm, m, bev, 2, sub, lisse)
def tour(m, prof, x=0, z=0, n=32, y=0, lobe=0, creux=.0, axe='y', bev=0., lisse=35):
    """Solide de révolution ; lobe : cannelures. prof : [(rayon, hauteur)]."""
    L = []
    for r, h in prof:
        c = []
        for i in range(n):
            t = 2 * PI * i / n; q = r * (1 - creux * (.5 + .5 * math.cos(t * lobe)) if lobe and .035 < r < .12 else 1); a, b = q * math.cos(t), q * math.sin(t); c.append(V(x + a, y + h, z + b) if axe == 'y' else V(x + h, y + a, z + b) if axe == 'x' else V(x + a, y + b, z + h))
        L.append(c)
    return loft(m, L, bev=bev, lisse=lisse)
def courbe(P, n=10):
    """Points adoucis (Catmull-Rom)."""
    P = [V(*p) for p in P]; Q = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]; o = []
    for i in range(1, len(Q) - 2):
        for k in range(n):
            t = k / n; o.append(.5 * ((2 * Q[i]) + (Q[i + 1] - Q[i - 1]) * t + (2 * Q[i - 1] - 5 * Q[i] + 4 * Q[i + 1] - Q[i + 2]) * t * t + (3 * Q[i] - Q[i - 1] - 3 * Q[i + 1] + Q[i + 2]) * t ** 3))
    return o + [P[-1]]
def tube(m, P, r, n=12, lisse_=0, plat=1., boucle=False):
    """Tube le long de points ; r : rayon ou liste ; plat : section aplatie."""
    P = courbe(P, lisse_) if lisse_ else [V(*p) for p in P]; L = []; u = None
    for i, p in enumerate(P):
        d = ((P[(i + 1) % len(P)] if i + 1 < len(P) or boucle else p) - (P[i - 1] if i or boucle else p)).normalized()
        if u is None: u = d.orthogonal().normalized() if abs(d.y) > .9 else V(0, 1, 0).cross(d).normalized()
        u = (u - d * u.dot(d)).normalized(); w = d.cross(u); q = r if not isinstance(r, (list, tuple)) else r[0] + (r[1] - r[0]) * i / (len(P) - 1); L.append([p + u * q * math.cos(2 * PI * k / n) + w * q * plat * math.sin(2 * PI * k / n) for k in range(n)])
    return loft(m, L, boucle=boucle)
def dalle(m, P, axe, a, b, bev=.006, seg=2):
    """Contour plan (liste de couples) tiré entre a et b le long d'un axe."""
    f = {'x': lambda p, h: V(h, p[0], p[1]), 'y': lambda p, h: V(p[0], h, p[1]), 'z': lambda p, h: V(p[0], p[1], h)}[axe]; bm = bmesh.new(); A_ = [bm.verts.new(f(p, a)) for p in P]; B_ = [bm.verts.new(f(p, b)) for p in P]; n = len(P)
    for i in range(n): bm.faces.new((A_[i], A_[(i + 1) % n], B_[(i + 1) % n], B_[i]))
    bm.faces.new(A_[::-1]); bm.faces.new(B_); return piece(bm, m, bev, seg)
def rond(a, b, c, d, r, n=6):
    """Rectangle aux coins arrondis, de (a, b) à (c, d)."""
    o = []
    for x, y, t in ((c - r, d - r, 0), (a + r, d - r, PI / 2), (a + r, b + r, PI), (c - r, b + r, 1.5 * PI)): o += [(x + r * math.cos(t + PI / 2 * i / n), y + r * math.sin(t + PI / 2 * i / n)) for i in range(n + 1)]
    return o
def vis(m, x, y, z, r=.012, axe='y', s=1): tour(m, [(r, 0), (r, .008 * s), (r * .7, .012 * s)], x, z, 6, y, axe=axe)

def lampe():
    tour('gris', [(.19, 0), (.19, .018), (.11, .024), (.105, .05), (.098, .9), (.094, 1.0), (.078, 1.06), (.072, 3.0), (.055, 7.2), (.05, 7.45), (.03, 7.5)], n=24)
    for i in range(4): t = PI / 4 + i * PI / 2; vis('acier', .15 * math.cos(t), .018, .15 * math.sin(t), .018, s=2.5)
    dalle('gris', rond(.45, -.048, .85, .048, .012), 'x', -.103, -.088, .003); vis('acier', -.103, .79, 0, .008, 'x', -1)
    tube('gris', [(0, 7.05, 0), (-.25, 7.42, 0), (-.7, 7.60, 0), (-1.16, 7.63, 0)], (.034, .026), 14, 10)
    loft('gris', [[V(x, 7.62 + y * h, z * w) for y, z in rond(-.5, -.5, .5, .5, .24, 5)] for x, h, w in ((-1.08, .05, .10), (-1.14, .085, .19), (-1.30, .105, .27), (-1.62, .085, .27), (-1.80, .055, .20), (-1.84, .03, .12))], lisse=50)
    for i in range(5): box('gris', -1.22 - i * .055, 7.69, 0, .012, .05, .17, .003)
    dalle('lumiere', rond(-1.74, -.10, -1.30, .10, .03), 'y', 7.555, 7.572, .004)
def lanterne():
    tour('fonte', [(.235, 0), (.235, .05), (.215, .07), (.205, .17), (.175, .20), (.165, .25), (.13, .30), (.118, .38), (.115, .78), (.125, .82), (.145, .85), (.145, .89), (.115, .93), (.085, .99), (.062, 1.06), (.056, 1.12), (.050, 2.18), (.052, 2.20), (.078, 2.23), (.078, 2.26), (.055, 2.30), (.047, 2.34), (.040, 3.45), (.044, 3.47), (.066, 3.50), (.066, 3.53), (.048, 3.57), (.04, 3.64), (.055, 3.70), (.10, 3.74), (.115, 3.77)], n=48, lobe=12, creux=.16, lisse=40)
    for s in (-1, 1): tube('fonte', [(0, 3.30, .03 * s), (0, 3.36, .22 * s), (0, 3.34, .34 * s)], .016, 10, 6); tour('fonte', [(0.001, -.03), (.022, -.02), (.028, 0), (.022, .02), (.001, .03)], 0, .345 * s, 14, 3.34)
    H = lambda r, y, k=6: [V(r * math.cos(2 * PI * i / k + PI / k), y, r * math.sin(2 * PI * i / k + PI / k)) for i in range(k)]
    loft('fonte', [H(.13, 3.77), H(.15, 3.79), H(.15, 3.82), H(.14, 3.835)], bev=.004)
    for i in range(6): t = 2 * PI * i / 6 + PI / 6; tube('fonte', [(.137 * math.cos(t), 3.82, .137 * math.sin(t)), (.235 * math.cos(t), 4.36, .235 * math.sin(t))], .010, 8)
    loft('lumiere', [H(.125, 3.836), H(.222, 4.355)]); loft('fonte', [H(.245, 4.345), H(.26, 4.36), H(.26, 4.39), H(.235, 4.41), H(.15, 4.50), H(.085, 4.57), H(.075, 4.63), H(.095, 4.65), H(.055, 4.70)], bev=.003)
    tour('fonte', [(.05, 4.69), (.022, 4.73), (.035, 4.77), (.030, 4.80), (.010, 4.86), (.002, 4.90)], n=16)
def feu():
    tour('fonte', [(.16, 0), (.16, .015), (.085, .03), (.078, .5), (.055, .56), (.055, 3.42), (.05, 3.46), (.02, 3.48)], n=24)
    for i in range(4): t = PI / 4 + i * PI / 2; vis('acier', .125 * math.cos(t), .015, .125 * math.sin(t), .014, s=2)
    dalle('blanc', rond(2.24, -.20, 3.26, .20, .05), 'x', -.014, -.004, .003); dalle('noir', rond(2.265, -.175, 3.235, .175, .04), 'x', -.002, .006, .002); dalle('noir', rond(2.31, -.135, 3.19, .135, .05), 'x', -.01, .085, .012, 3)
    for i in range(3):
        y = 2.47 + i * .28; tour('noir', [(.118, .08), (.118, .096), (.104, .10), (.101, .088)], 0, 0, 32, y, axe='x')
        L = []      # visière : demi-tube coupé en biais
        for k in range(25): t = -PI * .18 + PI * 1.36 * k / 24; d = .10 + .13 * max(0, math.sin(t)) ** .5 if math.sin(t) > 0 else .10; c, s_ = math.cos(t), math.sin(t); L.append([V(.09, y + .116 * s_, .116 * c), V(.09 + d, y + .116 * s_, .116 * c), V(.09 + d, y + .110 * s_, .110 * c), V(.09, y + .110 * s_, .110 * c)])
        loft('noir', L)
    dalle('noir', rond(1.30, -.075, 1.72, .075, .02), 'x', .05, .135, .006); box('acier', 0, 1.02, .068, .09, .16, .04, .008); tour('laiton', [(.022, .088), (.022, .096), (.016, .10)], 0, 0, 20, 1.03, axe='z')
    for y in (2.45, 3.05): box('galva', .0, y, 0, .07, .04, .13, .006)
def borne():
    tour('fonte', [(.085, 0), (.085, .05), (.068, .07), (.060, .10), (.056, .78), (.066, .80), (.066, .825), (.055, .84), (.052, .88), (.060, .90), (.070, .94), (.070, .97), (.055, 1.01), (.03, 1.035), (.004, 1.045)], n=28); tour('blanc', [(.0575, .66), (.0595, .665), (.0592, .735), (.0570, .74)], n=28)
def banc():
    for z in (-.66, .66):
        tube('fonte', [(-.24, .0, z), (-.22, .16, z), (-.15, .34, z), (-.16, .42, z), (.0, .43, z), (.17, .42, z), (.24, .60, z), (.32, .86, z)], .020, 10, 7, .8); tube('fonte', [(.29, .0, z), (.24, .18, z), (.12, .36, z), (.0, .42, z)], .019, 10, 7, .8); tube('fonte', [(-.20, .42, z), (-.25, .56, z), (-.20, .66, z), (.02, .665, z), (.24, .64, z)], .015, 10, 7, 1.3)
        for x in (-.24, .29): box('fonte', x, .012, z, .09, .024, .07, .006)
        tour('fonte', [(.05, -.012), (.05, .012)], -.02, z, 20, .27, axe='z')
    for i in range(6): box('bois', -.19 + i * .068, .462 - .012 * math.sin(i / 5 * PI), 0, .055, .032, 1.72, .009, 3)
    for i in range(5): box('bois', .215 + i * .026, .555 + i * .072, 0, .030, .058, 1.72, .009, 3, Matrix.Rotation(-.34, 4, 'Z'))
    for z in (-.66, .66):
        for i in range(6): vis('laiton', -.19 + i * .068, .476 - .012 * math.sin(i / 5 * PI), z, .008)
def abri():
    for z in (-1.72, 1.72): box('gris', .80, 1.22, z, .09, 2.44, .06, .012, 3); box('gris', .80, .012, z, .18, .024, .16, .005)
    box('gris', .80, 1.22, 0, .05, 2.44, .05, .01)
    loft('gris', [[V(-.62 + 1.58 * u, 2.50 - .10 * (2 * u - .9) ** 2 + e, z) for u, e in [(i / 12, 0) for i in range(13)] + [(i / 12, .07) for i in range(12, -1, -1)]] for z in (-1.90, -1.86, 1.86, 1.90)], bev=.006, lisse=30)
    box('lumiere', .1, 2.475, 0, .10, .02, 2.9, .004)
    for z in (-.86, .86): box('verre', .81, 1.32, z, .012, 1.90, 1.62, .002)
    for z in (-1.72, 1.72): box('verre' if z < 0 else 'affiche', .22, 1.32, z, 1.02, 1.86, .012 if z < 0 else .10, .004)
    for a, b, c, d in ((.22, .36, 1.10, .05), (.22, 2.28, 1.10, .05)): box('gris', a, b, 1.72, c, d, .15, .01)
    for x in (-.31, .75): box('gris', x, 1.32, 1.72, .05, 1.95, .15, .01)
    box('gris', -.31, 1.2, -1.72, .04, 2.4, .05, .008)
    for i in range(4): box('bois', .38 + i * .085, .47, -.3, .07, .03, 2.1, .008, 3)
    for z in (-1.15, .55): box('gris', .62, .36, z, .36, .04, .05, .008); box('gris', .76, .24, z, .05, .48, .05, .008)
    tube('gris', [(-1.0, 0, 1.5), (-1.0, 3.0, 1.5)], .035, 14); dalle('blanc', rond(2.45, 1.18, 2.95, 1.47, .03), 'x', -1.012, -.988, .004); dalle('verre_sombre', rond(1.1, 1.20, 1.85, 1.46, .02), 'x', -1.03, -1.0, .004)
def mat_():
    tour('galva', [(.24, 0), (.24, .03), (.16, .035), (.15, .06), (.145, 2.5), (.10, 8.0), (.06, 8.04)], n=24)
    for i in range(6): t = i * PI / 3; vis('acier', .20 * math.cos(t), .03, .20 * math.sin(t), .018, s=3)
    for s in (-1, 1):
        tube('galva', [(.1 * s, 7.0, 0), (1.6 * s, 7.0, 0)], .032, 12); tube('galva', [(.08 * s, 7.75, 0), (1.25 * s, 7.06, 0)], .016, 10); tour('verre_sombre', [(.02, -.07), (.045, -.06), (.03, -.045), (.045, -.03), (.03, -.015), (.045, 0), (.03, .015), (.045, .03), (.02, .05)], .32 * s, 0, 18, 7.0, axe='x')
    tour('galva', [(.155, 6.94), (.155, 7.06)], n=24, bev=.006); tour('galva', [(.118, 7.70), (.118, 7.80)], n=24, bev=.006)
def poubelle():
    tube('fonte', [(.26, 0, 0), (.26, 1.16, 0)], .03, 14); tour('fonte', [(.05, 1.15), (.05, 1.17), (.02, 1.20)], .26, 0, 14)
    for y in (.20, .58, .95): tube('fonte', [(.235 * math.cos(t), y, .235 * math.sin(t)) for t in [2 * PI * i / 40 for i in range(40)]], .011, 8, boucle=True)
    for i in range(24): t = 2 * PI * i / 24; box('fonte', .226 * math.cos(t), .575, .226 * math.sin(t), .006, .76, .030, .002, 1, Matrix.Rotation(-t, 4, 'Y'))
    tour('gris', [(.20, .20), (.212, .24), (.212, .92), (.20, .93), (.195, .4)], n=28); tour('fonte', [(.25, .95), (.262, .965), (.262, .985), (.245, 1.0), (.155, 1.02), (.15, 1.0), (.20, .965)], n=40)
    box('fonte', .25, .55, 0, .06, .05, .05, .006); box('fonte', .25, .85, 0, .06, .05, .05, .006)
def incendie():
    tour('rouge', [(.17, 0), (.17, .03), (.12, .035), (.095, .08), (.088, .12), (.088, .52), (.115, .54), (.115, .58), (.10, .60), (.105, .72), (.09, .80), (.05, .85), (.02, .865)], n=36, bev=.003)
    for i in range(8): t = i * PI / 4; vis('acier', .14 * math.cos(t), .03, .14 * math.sin(t), .012, s=2)
    for a, r in ((0, .062), (PI / 2, .045), (-PI / 2, .045)):
        o = tour('rouge', [(r, .06), (r, .13), (r * 1.25, .135), (r * 1.25, .165), (r * 1.05, .17)], 0, 0, 24, .42, axe='x', bev=.003); o.data.transform(Matrix.Rotation(PI + a, 4, 'Y')); q = tour('acier', [(r * 1.0, .168), (r * 1.0, .195), (r * .4, .20), (r * .35, .225), (.004, .23)], 0, 0, 8, .42, axe='x', bev=.002); q.data.transform(Matrix.Rotation(PI + a, 4, 'Y'))
    tour('acier', [(.026, .865), (.026, .90), (.018, .905)], n=5); tour('blanc', [(.0885, .22), (.0905, .225), (.0905, .285), (.0885, .29)], n=36)
def arceaux():
    for i in range(3): z = (i - 1) * .9; tube('acier', [(-.38, 0, z), (-.38, .62, z), (-.355, .74, z), (-.27, .80, z), (.27, .80, z), (.355, .74, z), (.38, .62, z), (.38, 0, z)], .024, 16, 6); [tour('acier', [(.05, 0), (.05, .008), (.026, .014)], x, z, 20) for x in (-.38, .38)]
    for z, c in ((-.78, 'cadre'), (.22, 'bordeaux')): velo(z + .1, c)
def velo(z, c):
    P = lambda x, y, e=0: (x, y, z + e); ar, av, pe, se, di, db = (-.52, .34), (.53, .34), (-.05, .29), (-.19, .80), (.37, .86), (.395, .74)
    tube(c, [P(*pe), P(*se)], .0155, 12); tube(c, [P(*se), P(*di)], .0145, 12); tube(c, [P(*pe), P(*db)], .018, 12); tube(c, [P(.365, .90), P(.405, .70)], .021, 12)
    for e in (-.045, .045): tube(c, [P(*ar, e), P(pe[0], pe[1], e * .5)], .009, 8); tube(c, [P(*ar, e), P(se[0], se[1] - .02, e * .3)], .008, 8); tube('noir', [P(.405, .71, e * .8), P(.44, .55, e), P(*av, e)], (.012, .009), 8, 5)
    for w in (ar, av):
        C = lambda r, n_=56: [P(w[0] + r * math.cos(2 * PI * i / n_), w[1] + r * math.sin(2 * PI * i / n_)) for i in range(n_)]
        tube('caoutchouc', C(.332), .0155, 10, boucle=True); tube('acier', C(.311), .010, 8, boucle=True); tour('acier', [(.012, -.05), (.018, -.03), (.018, .03), (.012, .05)], w[0], z, 14, w[1], axe='z')
        for i in range(28): t = 2 * PI * i / 28; u = t + (.5 if i % 2 else -.5); tube('acier', [P(w[0] + .018 * math.cos(u), w[1] + .018 * math.sin(u), .022 * (-1) ** (i // 2)), P(w[0] + .306 * math.cos(t), w[1] + .306 * math.sin(t))], .0011, 4)
        a0 = .1 if w is ar else .5; tube('noir', [P(w[0] + .358 * math.cos(t), w[1] + .358 * math.sin(t)) for t in [a0 + (2.9 if w is ar else 1.9) * i / 14 for i in range(15)]], .022, 8, 0, .25)
    tube('acier', [P(-.19, .79), P(-.205, .90)], .012, 10); loft('noir', [[V(-.22 + x, .925 + y, z + w_ * s) for s, y in ((-1, 0), (-.6, .018), (0, .012), (.6, .018), (1, 0), (.5, -.02), (-.5, -.02))] for x, w_ in ((-.11, .05), (-.08, .075), (-.02, .07), (.06, .028), (.14, .016), (.155, .010))], sub=1)
    tube('acier', [P(.355, .93), P(.345, 1.0)], .012, 10); tube('acier', [P(.17, .985, -.30), P(.26, 1.0, -.26), P(.345, 1.0, -.10), P(.345, 1.0, .10), P(.26, 1.0, .26), P(.17, .985, .30)], .011, 10, 6)
    for s in (-1, 1): tube('caoutchouc', [P(.15, .982, .30 * s), P(.25, .998, .265 * s)], .0165, 10); tube('noir', [P(.27, .99, .24 * s), P(.20, .965, .31 * s)], .005, 6)
    tour('acier', [(.085, .038), (.088, .040), (.088, .043), (.08, .045)], pe[0], z, 36, pe[1], axe='z'); tour('acier', [(.014, -.06), (.014, .06)], pe[0], z, 12, pe[1], axe='z')
    for s in (-1, 1): tube('acier', [P(pe[0], pe[1], .062 * s), P(pe[0] + .11 * s, pe[1] - .13, .075 * s)], .008, 8, 0, 1.5); box('noir', pe[0] + .11 * s, pe[1] - .135, z + .115 * s, .085, .018, .07, .004)
    for dy in (.083, .036): tube('noir', [P(pe[0], pe[1] + dy, .042), P(ar[0], ar[1] + .034 * (1 if dy > .05 else -1), .042)], .004, 6)
    box('noir', .46, .84, z, .05, .05, .06, .012, 3); box('rouge', -.33, .83, z, .025, .05, .05, .008, 3)
def lettres():
    dalle('jaune', rond(-.19, .80, .19, 1.42, .05), 'z', -.25, .25, .016, 4); dalle('jaune', [(-.215, 1.405), (.215, 1.405), (.19, 1.47), (-.15, 1.455)], 'z', -.27, .27, .014, 3); box('jaune', .02, .40, 0, .24, .80, .09, .015, 3); box('gris', .02, .012, 0, .34, .024, .30, .006)
    box('bleu', -.192, 1.29, 0, .012, .055, .37, .004); box('noir', -.197, 1.285, 0, .012, .028, .32, .002); box('blanc', -.192, 1.04, 0, .008, .22, .26, .006); box('bleu', -.196, 1.115, 0, .006, .04, .22, .001); box('jaune', -.20, 1.33, 0, .035, .012, .38, .004)
    for i in range(5): box('gris', -.197, 1.065 - i * .025, 0, .002, .006, .20, 0)
    tour('acier', [(.014, -.198), (.014, -.190)], 0, .17, 16, .92, axe='x')
def tri():
    for i, c in enumerate(('vert', 'jaune', 'bleu')):
        z = (i - 1) * 1.45; S = lambda r, y, e=3.2: [V(.98 * r * math.copysign(abs(math.cos(t)) ** (2 / e), math.cos(t)), y, z + r * math.copysign(abs(math.sin(t)) ** (2 / e), math.sin(t))) for t in [2 * PI * k / 44 for k in range(44)]]
        loft(c, [S(.58, .04), S(.60, .07), S(.64, 1.28), S(.655, 1.30), S(.655, 1.36), S(.63, 1.39), S(.58, 1.52), S(.44, 1.66), S(.25, 1.73), S(.10, 1.745)], lisse=40); loft('gris', [S(.57, 0), S(.57, .06)])
        for s in (-1, 1): tour('noir', [(.135, .50), (.135, .575), (.115, .60), (.105, .56), (.10, .50)], 0, z, 30, 1.20, axe='x').data.transform(Matrix.Rotation(PI * (s > 0), 4, 'Y') if z == 0 else Matrix())
        for s in (-1, 1): tube('galva', [(0, 1.70, z + .12 * s), (0, 1.88, z + .09 * s), (0, 1.90, z)], .014, 10, 5)
        box('blanc', -.622, .78, z, .012, .40, .34, .004)
def recharge():
    dalle('blanc', rond(-.15, .05, .15, 1.58, .06), 'z', -.20, .20, .018, 4); box('gris', 0, .025, 0, .38, .05, .48, .008); dalle('noir', rond(.62, -.17, 1.50, .17, .03), 'x', -.160, -.148, .004); dalle('verre_sombre', rond(1.24, -.13, 1.44, .13, .012), 'x', -.166, -.158, .002); dalle('led', rond(1.545, -.15, 1.558, .15, .005), 'x', -.154, -.140, .001)
    for s in (-1, 1): tour('gris', [(.045, -.175), (.045, -.16)], 0, .08 * s, 24, .92, axe='x', bev=.003); tube('caoutchouc', [(-.17, .92, .08 * s), (-.24, .80, .10 * s), (-.25, .35, .16 * s), (-.20, .12, .22 * s), (-.05, .30, .24 * s), (.0, .75, .215 * s)], .014, 10, 9)
def bloc(): dalle('beton', rond(-.275, 0, .275, .50, .05), 'z', -.45, .45, .03, 4)
def terrasse():
    tour('blanc', [(.34, .715), (.35, .722), (.35, .738), (.342, .745)], n=48); tour('laiton', [(.351, .718), (.354, .722), (.354, .738), (.351, .742)], n=48); tour('fonte', [(.028, .05), (.022, .10), (.022, .66), (.05, .70), (.09, .714)], n=20)
    for i in range(3): t = i * 2 * PI / 3; tube('fonte', [(.02 * math.cos(t), .16, .02 * math.sin(t)), (.14 * math.cos(t), .10, .14 * math.sin(t)), (.25 * math.cos(t), .015, .25 * math.sin(t))], .016, 10, 6)
    tour('blanc', [(.022, .745), (.028, .752), (.034, .80), (.031, .80), (.02, .757)], .10, .08, 20); tour('blanc', [(.055, .746), (.066, .752), (.062, .754), (.02, .750)], .10, .08, 24)
    for s in (-1, 1):
        zc = s * .66; W = lambda x, y, d: (x, y, zc + s * d)
        for a in (-.19, .19): tube('rotin', [W(a, 0, -.20), W(a * .95, .44, -.18)], .013, 10); tube('rotin', [W(a * 1.05, 0, .24), W(a, .44, .19), W(a * .95, .72, .25), W(a * .55, .90, .28), W(0, .93, .285)], .013, 10, 7)
        tour('bordeaux', [(.20, .435), (.215, .445), (.215, .458), (.19, .468), (.02, .472)], 0, zc, 36); tube('rotin', [(.212 * math.cos(t), .445, zc + .212 * math.sin(t)) for t in [2 * PI * i / 32 for i in range(32)]], .013, 8, boucle=True)
        for i in range(7): x = -.13 + i * .0433; tube('bordeaux', [W(x, .56, .225), W(x * .95, .74, .252), W(x * .7, .90 - abs(x) * .35, .275)], .013, 6, 4, .3)
        for y in (.60, .67, .74, .81): w = .16 if y < .78 else .13; tube('bordeaux', [W(-w, y, .232 + (y - .6) * .17), W(0, y, .245 + (y - .6) * .17), W(w, y, .232 + (y - .6) * .17)], .012, 6, 5, .3)
        tube('rotin', [W(-.17, .20, -.19), W(.17, .20, -.19)], .008, 8)
MOD = 6.48
OBJ = {'lampe': lampe, 'lanterne': lanterne, 'feu': feu, 'borne': borne, 'banc': banc, 'abri': abri, 'mat': mat_, 'poubelle': poubelle, 'incendie': incendie, 'arceaux': arceaux, 'lettres': lettres, 'tri': tri, 'recharge': recharge, 'bloc': bloc, 'terrasse': terrasse}
# --- tramway : la peau est une grille dont les rangs et les colonnes suivent le bord des vitres et des portes
MAT.update({'vitre': ((.05, .06, .065), .03, 0, None, .45), 'pare': ((.012, .014, .016), .03, 0, None, .72), 'inter': ((.62, .63, .62), .5, 0), 'barre': ((.85, .55, .02), .3, .2), 'plafonnier': ((.95, .93, .86), .4, 0), 'afficheur': ((1, .45, .04), .5, 0, (1, .48, .06)), 'toit': ((.62, .63, .63), .35, 0), 'bas': ((.07, .075, .08), .5, .1)})
LT = MOD - .3
RANGS = [(.26, .925), (.34, .955), (.55, .985), (.72, .995), (.84, 1), (1.00, 1), (1.14, 1), (1.45, 1), (1.80, 1), (2.15, 1), (2.50, 1), (2.62, .997), (2.82, .975), (3.00, .925), (3.13, .85), (3.22, .74), (3.27, .58), (3.29, .36)]
def nez(y):
    """Recul de la face avant selon la hauteur : la flûte à champagne."""
    P = [(.26, .30), (.55, .09), (.84, 0), (1.14, .07), (1.8, .42), (2.5, .92), (2.82, 1.20), (3.13, 1.62), (3.29, 2.2)]
    for (a, u), (b, v) in zip(P, P[1:]):
        if y <= b: t = (y - a) / (b - a); return u + (v - u) * t
    return P[-1][1]
def caisse(cab, portes, baies):
    """portes : centres ; baies : (début, fin) ; distances depuis l'avant du module."""
    xs = {0. if not cab else 2.2, LT}
    for d in portes: xs |= {d + k for k in (-.66, -.57, -.09, 0, .09, .57, .66)}
    for a, b in baies: xs |= {a, b}
    xs = sorted(xs); xs = [x for i, x in enumerate(xs) if x >= (2.2 if cab else 0)]; NF = 18 if cab else 0; cote = []
    for j, (y, k) in enumerate(RANGS):
        w = 1.2 * k; r = []
        for x in reversed(xs): r.append((x - LT / 2, w))
        for i in range(1, NF + 1):
            t = PI / 2 * i / NF; f = nez(y); r.append((2.2 - (2.2 - f) * math.sin(t) ** .92 - LT / 2, w * max(math.cos(t), 0) ** .62 if i < NF else 0))
        cote.append(r)
    nc = len(cote[0]); bm = bmesh.new(); G = []
    for j, (y, k) in enumerate(RANGS):
        d = [bm.verts.new((x, y, z)) for x, z in cote[j]]; g = [bm.verts.new((x, y, -z)) for x, z in (cote[j][-2::-1] if cab else cote[j][::-1])]; G.append(d + g)
    me = ['caisse', 'caoutchouc', 'vitre', 'pare', 'toit', 'bas', 'phare', 'noir']; n = len(G[0]); F = {}
    for j in range(len(G) - 1):
        for i in range(n - 1):
            if not cab and i == nc - 1: continue
            f = bm.faces.new((G[j][i], G[j][i + 1], G[j + 1][i + 1], G[j + 1][i])); y = RANGS[j][0]; f.material_index = 5 if y < .5 else 4 if y >= 2.6 else 0; F[j, i] = f
    T = G[-1]; m = n // 2
    for i in range(m - (0 if n % 2 == 0 else 1) + (1 if cab else 0)):
        q = [T[i], T[i + 1], T[n - 2 - i], T[n - 1 - i]]; q = list(dict.fromkeys(q))
        if len(q) > 2 and i < n - 2 - i + 1 and (cab or i < nc - 1): bm.faces.new(q).material_index = 4
    bm.normal_update(); bm.faces.ensure_lookup_table(); ctr = lambda f: f.calc_center_median()
    def zone(ok, joint, ep, prof, dedans):
        fs = [f for f in F.values() if f.is_valid and ok(ctr(f).x + LT / 2, ctr(f).y, ctr(f).z)]
        if not fs: return []
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces); r = bmesh.ops.inset_region(bm, faces=fs, thickness=ep, depth=0, use_even_offset=True, use_boundary=True)
        for f in r['faces']: f.material_index = joint
        r = bmesh.ops.inset_region(bm, faces=fs, thickness=.004, depth=prof, use_even_offset=True)
        for f in r['faces']: f.material_index = joint
        for f in fs: f.material_index = dedans if dedans >= 0 else f.material_index
        return fs
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if ctr(F[3, 0]).z * F[3, 0].normal.z < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces)
    for s in (-1, 1):
        for a, b in baies: zone(lambda x, y, z: a < x < b and 1.14 < y < 2.50 and z * s > 1.1, 1, .03, -.010, 2)
        for d in portes:
            for h in (-1, 1):
                zone(lambda x, y, z: 0 < (x - d) * h < .66 and .34 < y < 2.62 and z * s > 1.05, 1, .010, -.022, 0)
                zone(lambda x, y, z: .09 < (x - d) * h < .57 and .84 < y < 2.50 and z * s > 1.05, 1, .016, -.006, 2)
    if cab:
        zone(lambda x, y, z: x < 1.9 and 1.14 < y < 2.82 and abs(z) < 1.17, 1, .02, -.006, 3)
        for s in (-1, 1): zone(lambda x, y, z: x < 1.25 and .72 < y < .84 and .42 < z * s < 1.04, 7, .008, -.012, 6)
    mesh = bpy.data.meshes.new('caisse'); bm.to_mesh(mesh); bm.free(); o = bpy.data.objects.new('caisse', mesh); bpy.context.collection.objects.link(o)
    for k in me: mesh.materials.append(mat(k))
    for p in mesh.polygons: p.use_smooth = True
    bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
    for q in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=q.name)
    o.select_set(False); parts.append(o)
def interieur(a, b, portes):
    a -= LT / 2; b -= LT / 2; c = (a + b) / 2; box('sol', c, .36, 0, b - a, .05, 2.2, .004); box('inter', c, 2.78, 0, b - a, .03, 2.1, .004)
    for s in (-1, 1): box('plafonnier', c, 2.755, .55 * s, b - a - .1, .02, .10, .004); tube('barre', [(a + .1, 2.15, .62 * s), (b - .1, 2.15, .62 * s)], .016, 10)
    for d in portes:
        for s in (-1, 1):
            for e in (-.78, .78): tube('barre', [(d + e - LT / 2, .38, .78 * s), (d + e - LT / 2, 2.76, .78 * s)], .017, 10)
        tube('barre', [(d - LT / 2, .38, 0), (d - LT / 2, 2.76, 0)], .017, 10)
    x = a + .45
    while x < b - .3:
        if all(abs(x + LT / 2 - d) > 1.0 for d in portes):
            for s in (-1, 1): box('siege', x, .80, .72 * s, .44, .07, .84, .03, 3); box('siege', x + .22, 1.17, .72 * s, .07, .72, .84, .03, 3, Matrix.Rotation(-.10, 4, 'Z')); box('gris', x, .58, .72 * s, .30, .40, .30, .02); tube('acier', [(x + .25, 1.50, .36 * s), (x + .25, 1.56, .55 * s), (x + .25, 1.50, .9 * s)], .012, 8, 4)
        x += .82
def boggie():
    box('noir', 0, .30, 0, 2.5, .16, 1.5, .03)
    for x in (-.9, .9):
        tour('acier', [(.05, -.80), (.05, .80)], x, 0, 16, .29, axe='z')
        for s in (-1, 1): tour('bas', [(.29, -.05), (.30, -.045), (.29, .035), (.20, .05), (.09, .055), (.08, .07)], x, .72 * s, 36, .29, axe='z')
def toiture(k):
    for x, l in ((-1.35, 1.9), (1.15, 2.3)) if k != 1 else ((1.5, 1.9),):
        dalle('toit', rond(3.25, -.78, 3.60, .78, .10), 'x', x - l / 2, x + l / 2, .03, 3)
        for s in (-1, 1):
            for i in range(9): box('gris', x - l * .36 + i * l * .09, 3.43, .782 * s, .05, .16, .012, .003)
        for i in range(2): tour('gris', [(.24, 3.60), (.24, 3.625), (.20, 3.63), (.20, 3.61), (.05, 3.612)], x - l * .22 + i * l * .44, 0, 32)
    if k == 1:
        for s in (-1, 1): tube('noir', [(-1.6, 3.42, .42 * s), (-.1, 3.56, .36 * s)], .022, 10); tube('noir', [(-.1, 3.56, .30 * s), (-1.9, 3.68, .5 * s)], .016, 10); tour('bordeaux', [(.05, 3.28), (.08, 3.30), (.05, 3.33), (.08, 3.35), (.04, 3.40)], -1.6, .42 * s, 18); tour('bordeaux', [(.05, 3.28), (.08, 3.30), (.05, 3.33), (.08, 3.35), (.04, 3.40)], -.3, .42 * s, 18)
        for x in (-1.95, -1.72): tube('gris', [(x, 3.66, -.82), (x, 3.72, -.55), (x, 3.72, .55), (x, 3.66, .82)], .018, 10, 5)
        box('gris', -.95, 3.34, 0, 1.6, .05, .7, .01)
def tram_cabine():
    caisse(True, [3.0], [(2.24, 2.30), (3.78, 4.90), (4.98, 6.02)]); interieur(2.0, LT - .02, [3.0]); boggie(); toiture(0)
    X = lambda x: x - LT / 2
    box('inter', X(2.02), 1.6, 0, .05, 2.4, 2.1, .01); box('siege', X(1.45), .95, 0, .5, .10, .5, .04, 3); box('siege', X(1.70), 1.35, 0, .09, .75, .46, .04, 3, Matrix.Rotation(-.12, 4, 'Z')); box('gris', X(1.45), .62, 0, .25, .6, .25, .02); box('noir', X(.80), .98, 0, .50, .22, 1.5, .05, 3, Matrix.Rotation(-.25, 4, 'Z')); box('verre_sombre', X(.93), 1.14, .25, .03, .20, .30, .008, 2, Matrix.Rotation(.5, 4, 'Z'))
    for s in (-1, 1):      # caméra de rétrovision et essuie-glace
        tube('gris', [(X(1.55), 2.72, 1.10 * s), (X(1.50), 2.76, 1.30 * s)], .025, 12); box('gris', X(1.48), 2.72, 1.33 * s, .16, .14, .07, .025, 3)
        tube('noir', [(X(.10), 1.14, .14 * s), (X(.44), 1.84, .30 * s)], .009, 8); tube('noir', [(X(.20), 1.42, .24 * s), (X(.70), 2.22, .36 * s)], .008, 8)
    c = bpy.data.curves.new('t', 'FONT'); c.body = 'LIGNE A'; c.size = .24; c.align_x = 'CENTER'; c.align_y = 'CENTER'; o = bpy.data.objects.new('t', c); bpy.context.collection.objects.link(o); bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.convert(target='MESH'); o = bpy.context.object; o.data.materials.clear(); o.data.materials.append(mat('afficheur'))
    o.data.transform(Matrix(((0, .5, 0, X(1.13)), (0, .866, 0, 2.66), (1, 0, 0, 0), (0, 0, 0, 1)))); o.select_set(False); parts.append(o)
    box('noir', X(1.20), 2.66, 0, .02, .26, 1.3, .004, 2, Matrix.Rotation(-.52, 4, 'Z'))
    box('bas', X(.40), .22, 0, .5, .10, 1.5, .03, 3); dalle('blanc', rond(.58, -.16, .70, .16, .02), 'x', X(.045), X(.075), .003)
def tram_porte(): caisse(False, [1.65, 4.53], [(.10, .88), (2.44, 3.74), (5.30, 6.08)]); interieur(.02, LT - .02, [1.65, 4.53]); toiture(1)
def tram_bogie(): caisse(False, [], [(.10, 1.52), (1.60, 3.05), (3.13, 4.58), (4.66, 6.08)]); interieur(.02, LT - .02, []); boggie(); toiture(2)
def tram_soufflet():
    L = []
    for i in range(15): r = .0 if i % 2 else .05; L.append([V(-.20 + .40 * i / 14, y, z) for y, z in rond(.42 + r, -1.13 + r, 3.16 - r, 1.13 - r, .30 - r * .5, 8)])
    loft('caoutchouc', L, ferme=(False, False), lisse=20); box('sol', 0, .37, 0, .5, .04, 1.5, .004)
OBJ |= {f.__name__: f for f in (tram_cabine, tram_porte, tram_bogie, tram_soufflet)}
sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 48
if sc.world is None: sc.world = bpy.data.worlds.new('m')
sc.world.light_settings.distance = .6
def fini(n):
    """Une seule maille par objet, ombres de contact dans les sommets, puis export."""
    for o in parts: o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]; bpy.ops.object.join(); o = bpy.context.object; o.name = o.data.name = n; parts.clear()
    o.data.transform(Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))))
    c = o.data.color_attributes.new('Color', 'FLOAT_COLOR', 'POINT'); o.data.color_attributes.active_color = c
    bpy.ops.mesh.primitive_plane_add(size=12, location=(0, 0, -.002)); s = bpy.context.object; bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.bake(type='AO', target='VERTEX_COLORS'); bpy.data.objects.remove(s)
    c = o.data.color_attributes['Color']
    for v in c.data: a = .30 + .70 * v.color[0]; v.color = (a, a, a, 1)
    bpy.ops.export_scene.gltf(filepath=OUT + n + '.glb', export_format='GLB', use_selection=True, export_yup=True, export_apply=True, export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_texcoords=False, export_animations=False)
    o.data.calc_loop_triangles(); print('OBJET', n, len(o.data.vertices), 'sommets', len(o.data.loop_triangles), 'triangles'); o.select_set(False); return o
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(); tous = []
for n in A or OBJ: OBJ[n](); tous.append(fini(n))
if VUE:      # planche de contrôle
    x = 0
    for o in tous:
        b = [o.matrix_world @ Vector(c) for c in o.bound_box]; w = max(v.y for v in b) - min(v.y for v in b); d = max(w, .8); o.location = (0, x + d / 2, 0); x += d + .5
    bpy.ops.mesh.primitive_plane_add(size=200); bpy.context.object.data.materials.append(mat('beton')); sun = bpy.data.objects.new('s', bpy.data.lights.new('s', 'SUN')); sun.data.energy = 3; sun.rotation_euler = (.7, -.6, .3); bpy.context.collection.objects.link(sun)
    sc.world.use_nodes = True; next(n_ for n_ in sc.world.node_tree.nodes if n_.type == 'BACKGROUND').inputs[0].default_value = (.55, .68, .9, 1)
    cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); bpy.context.collection.objects.link(cam); sc.camera = cam; h = max(o.dimensions.z for o in tous); D = max(x * .9, h * 1.9); cam.location = (-D, x / 2 - D * .35, h * .55 + D * .12); cam.rotation_euler = (Vector((0, x / 2, h * .42)) - cam.location).to_track_quat('-Z', 'Y').to_euler(); cam.data.angle = .95
    sc.render.resolution_x, sc.render.resolution_y = 1600, 800; sc.cycles.samples = 24; sc.cycles.use_denoising = False; sc.render.filepath = VUE; bpy.ops.render.render(write_still=True)
