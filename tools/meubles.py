#!/usr/bin/env python3
"""Meubles et sanitaires du logement, modélisés avec Blender (module bpy) : literie drapée par simulation de tissu, cuisine, salle de bain, télévision...
    python3 tools/meubles.py [assets/pc/models] [--vue dossier] [noms...]
Repère : posé au sol, dos du meuble contre y = 0 côté mur (Blender +y vers le mur), largeur selon x."""
import bpy, bmesh, math, os, sys, random
from mathutils import Vector

def raz():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def mat(n, c, r=.5, m=0., a=1., e=None, coat=0.):
    k = bpy.data.materials.get(n)
    if k: return k
    k = bpy.data.materials.new(n); k.use_nodes = True; b = k.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*c, 1); b.inputs['Roughness'].default_value = r; b.inputs['Metallic'].default_value = m
    if a < 1: b.inputs['Alpha'].default_value = a; k.surface_render_method = 'BLENDED'
    if e: b.inputs['Emission Color'].default_value = (*e, 1); b.inputs['Emission Strength'].default_value = 1
    return k

CH = lambda: mat('chene', (.42, .27, .15), .45); BL = lambda: mat('laque_blanche', (.80, .80, .78), .28); NO = lambda: mat('noir', (.012, .012, .013), .35)
IN = lambda: mat('inox', (.62, .62, .63), .26, 1.); CE = lambda: mat('ceramique', (.86, .86, .85), .07); VE = lambda: mat('verre', (.75, .85, .85), .03, 0, .16); CR = lambda: mat('chrome', (.85, .85, .86), .06, 1.)
PL = lambda: mat('plan', (.10, .10, .105), .22); LI = lambda: mat('drap', (.82, .81, .78), .92); CO = lambda: mat('couette', (.20, .27, .33), .95); TI = lambda: mat('tissu', (.30, .30, .31), .95); VD = lambda: mat('ecran', (.004, .004, .006), .08)

def fin(o, m, b=.0, seg=3, lisse=True):
    o.data.materials.clear(); o.data.materials.append(m)
    if b > 0:
        k = o.modifiers.new('b', 'BEVEL'); k.width = b; k.segments = seg; k.limit_method = 'ANGLE'; k.harden_normals = False
    if lisse:
        for p in o.data.polygons: p.use_smooth = True
    return o

def pave(x, y, z, sx, sy, sz, m, b=.003, seg=2, rz=0.):
    """Centre en x, y ; z = dessous."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, z + sz / 2), rotation=(0, 0, rz)); o = bpy.context.object; o.scale = (sx, sy, sz)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return fin(o, m, b, seg)

def cyl(x, y, z, r, h, m, b=.002, n=40, rot=(0, 0, 0), r2=None):
    if r2 is None: bpy.ops.mesh.primitive_cylinder_add(vertices=n, radius=r, depth=h, location=(x, y, z), rotation=rot)
    else: bpy.ops.mesh.primitive_cone_add(vertices=n, radius1=r, radius2=r2, depth=h, location=(x, y, z), rotation=rot)
    return fin(bpy.context.object, m, b, 2)

def tube(pts, r, m, res=10):
    c = bpy.data.curves.new('t', 'CURVE'); c.dimensions = '3D'; c.bevel_depth = r; c.bevel_resolution = 4; c.resolution_u = res
    s = c.splines.new('BEZIER'); s.bezier_points.add(len(pts) - 1)
    for p, q in zip(s.bezier_points, pts): p.co = q; p.handle_left_type = p.handle_right_type = 'AUTO'
    o = bpy.data.objects.new('t', c); bpy.context.collection.objects.link(o); c.materials.append(m)
    return o

def bol(x, y, z, sx, sy, h, m, ep=.018, n=6., fond=.55, seg=48, haut=None):
    """Cuve à bord arrondi (superellipse), creuse : lavabo, baignoire, cuvette."""
    me = bpy.data.meshes.new('b'); bm = bmesh.new(); rings = []
    def ring(kx, ky, zz):
        o = []
        for i in range(seg):
            a = 2 * math.pi * i / seg; c, s = math.cos(a), math.sin(a)
            o.append(bm.verts.new((x + math.copysign(abs(c) ** (2 / n), c) * sx / 2 * kx, y + math.copysign(abs(s) ** (2 / n), s) * sy / 2 * ky, zz)))
        rings.append(o)
    dx, dy = ep * 2 / sx, ep * 2 / sy
    for t in (0, .12, .35, .7, 1): k = fond + (1 - fond) * (t ** .45); ring(k, k, z + h * t)
    ring(1 - dx * .5, 1 - dy * .5, z + h + ep * .35); ring(1 - dx, 1 - dy, z + h)
    for t in (.75, .45, .2, .06): k = (fond + (1 - fond) * (t ** .40)); ring(k - dx, k - dy, z + ep + (h - ep) * t)
    ring(fond * .55, fond * .55, z + ep)
    for a, b in zip(rings, rings[1:]):
        for i in range(seg): bm.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]))
    bm.faces.new(rings[-1]); bm.faces.new(rings[0][::-1]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); o = bpy.data.objects.new('b', me); bpy.context.collection.objects.link(o); fin(o, m)
    s = o.modifiers.new('s', 'SUBSURF'); s.levels = s.render_levels = 1
    return o

def drap(x, y, z, sx, sy, m, cibles, n=70, img=45, ep=.022, cale=None, plis=.010):
    """Tissu qui tombe sur ses cibles : plis et retombées calculés, pas dessinés."""
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=n, y_subdivisions=int(n * sy / sx), size=1, location=(x, y, z)); o = bpy.context.object; o.scale = (sx, sy, 1)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=True)
    rd = random.Random(3)
    for v in o.data.vertices: v.co.z += plis * (math.sin(v.co.x * 9 + v.co.y * 4) + math.sin(v.co.y * 13 - v.co.x * 5)) + rd.uniform(-.002, .002)
    for c in cibles:
        k = c.modifiers.new('c', 'COLLISION'); c.collision.thickness_outer = .012; c.collision.cloth_friction = 12
    k = o.modifiers.new('t', 'CLOTH'); s = k.settings; s.quality = 7; s.mass = .35; s.tension_stiffness = s.compression_stiffness = 18; s.bending_stiffness = 1.2; s.air_damping = 2
    k.collision_settings.use_self_collision = True; k.collision_settings.self_distance_min = .008; k.collision_settings.distance_min = .008
    k.point_cache.frame_end = img
    for f in range(1, img + 1): bpy.context.scene.frame_set(f)
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier='t')
    fin(o, m)
    if ep: a = o.modifiers.new('e', 'SOLIDIFY'); a.thickness = ep; a.offset = 1
    a = o.modifiers.new('s', 'SUBSURF'); a.levels = a.render_levels = 1
    for c in cibles: c.modifiers.remove(c.modifiers['c'])
    return o

def coussin(x, y, z, sx, sy, h, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=20, y_subdivisions=14, size=2); o = bpy.context.object; me = o.data; bm = bmesh.new(); bm.from_mesh(me)
    d = bmesh.ops.duplicate(bm, geom=bm.verts[:] + bm.faces[:] + bm.edges[:]); bas = [v for v in d['geom'] if isinstance(v, bmesh.types.BMVert)]; B = set(bas)
    for v in bm.verts:
        u, w = v.co.x, v.co.y; k = (1 - abs(u) ** 3.2) * (1 - abs(w) ** 3.2); k = max(k, 0) ** .48
        rid = .05 * math.sin(6 * u + 2 * w) * (1 - k)
        v.co = ((u * (1 - .05 * (1 - abs(w)) * 0 - .06 * w * w * abs(u))) * sx / 2, w * (1 - .07 * u * u) * sy / 2, (-1 if v in B else 1) * (h / 2) * (k + rid))
    for f in bm.faces:
        if f.verts[0] in B: f.normal_flip()
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.002); bm.to_mesh(me); bm.free()
    o.location = (x, y, z); o.rotation_euler = rot; fin(o, m); s = o.modifiers.new('s', 'SUBSURF'); s.levels = s.render_levels = 1
    return o

# ------------------------------------------------------------------ catalogue
def lit(l):
    L = 2.02
    tete = pave(0, -.045, .10, l + .16, .09, 1.02, TI(), .03, 4)
    for i in range(1, 5): pave(-l / 2 - .08 + i * (l + .16) / 5, -.092, .42, .006, .006, .68, NO(), 0)
    cadre = pave(0, -L / 2 - .09, .12, l + .06, L + .04, .22, TI(), .02, 3)
    for sx in (-1, 1):
        for y in (-.25, -L + .05): cyl(sx * (l / 2 - .10), y, .06, .022, .12, NO())
    mate = pave(0, -L / 2 - .09, .34, l, L, .24, LI(), .05, 5)
    bpy.context.view_layer.update()
    sol = pave(0, -L / 2, -.05, 4, 5, .05, NO(), 0)
    drap(0, -L / 2 - .30, .66, l + .62, L - .30, CO(), [mate, cadre, sol], 84, 42, .035)
    bpy.data.objects.remove(sol)
    pave(0, -.78, .600, l + .02, .34, .030, LI(), .014, 3)
    for x in ((-l / 4, l / 4) if l > 1.2 else (0,)):
        coussin(x, -.30, .70, .66, .46, .19, LI(), (.42, 0, .02)); coussin(x + .02, -.50, .69, .52, .38, .16, CO(), (.60, 0, -.05))
def lit_double(): lit(1.60)
def lit_simple(): lit(.90)

def facade(x, z, l, h, y, m, poignee=True):
    pave(x, y - .011, z + .002, l - .004, .020, h - .004, m, .0015)
    if poignee: pave(x, y - .028, z + h - .045, min(l * .45, .30), .010, .012, NO(), .002); [pave(x + s * min(l * .2, .13), y - .022, z + h - .044, .010, .014, .010, NO(), 0) for s in (-1, 1)]

def cuisine():
    W = 3.0; y = -.60
    pave(0, -.27, 0, W, .50, .10, NO(), 0); pave(0, -.29, .10, W, .575, .78, BL(), .002)
    xs = [-1.2, -.6, 0, .6, 1.2]
    for i, x in enumerate(xs):
        if i == 2:
            pave(x, y + .010, .24, .595, .022, .595, NO(), .004); pave(x, y - .003, .28, .50, .006, .40, VD(), .002); tube([(x - .25, y - .035, .76), (x + .25, y - .035, .76)], .008, IN())
            for s in (-1, 1): pave(x + s * .24, y - .018, .752, .012, .034, .016, IN(), 0)
            facade(x, .10, .60, .135, y + .012, BL(), False)
        elif i in (1, 3):
            for k in range(3): facade(x, .10 + [0, .30, .56][k], .60, [.30, .26, .22][k], y + .012, BL())
        else: facade(x, .10, .60, .78, y + .012, BL())
    # plan de travail troué par l'évier
    ev = (.95, -.31, .62, .40)
    for a, b, c, d in ((-1.515, ev[0] - ev[2] / 2, -.63, 0), (ev[0] + ev[2] / 2, 1.515, -.63, 0), (ev[0] - ev[2] / 2, ev[0] + ev[2] / 2, -.63, ev[1] - ev[3] / 2), (ev[0] - ev[2] / 2, ev[0] + ev[2] / 2, ev[1] + ev[3] / 2, 0)): pave((a + b) / 2, (c + d) / 2, .88, b - a, d - c, .038, PL(), 0)
    bol(ev[0], ev[1], .735, ev[2] + .01, ev[3] + .01, .178, IN(), .008, 14, .96)
    cyl(ev[0], ev[1], .747, .035, .006, CR())
    cyl(ev[0], -.065, .93, .024, .03, CR()); tube([(ev[0], -.065, .93), (ev[0], -.065, 1.20), (ev[0], -.14, 1.27), (ev[0], -.24, 1.22), (ev[0], -.25, 1.16)], .011, CR()); tube([(ev[0] + .02, -.065, .965), (ev[0] + .09, -.075, .985)], .006, CR())
    pave(0, -.31, .918, .58, .51, .006, VD(), .002)
    for x, yy, r in ((-.14, -.20, .075), (.14, -.20, .095), (-.14, -.43, .095), (.14, -.43, .075)):
        bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=.0008, location=(x, yy, .9245), major_segments=48, minor_segments=4); fin(bpy.context.object, IN())
    pave(0, -.006, .918, W, .012, .55, mat('credence', (.72, .74, .73), .12), 0)
    for i in range(1, 15): pave(-1.5 + i * .2, -.0125, .918, .002, .001, .55, TI(), 0)
    for k in range(1, 7): pave(0, -.0125, .918 + k * .078, W, .001, .002, TI(), 0)
    for i, x in enumerate(xs):
        if i == 2: continue
        pave(x, -.17, 1.47, .598, .33, .72, BL(), .002); facade(x, 1.47, .60, .72, -.335, CH(), False)
    pave(0, -.16, 1.52, .598, .32, .06, IN(), .004); pave(0, -.14, 1.58, .30, .26, .61, IN(), .004)
    for x in (-1.2, -.6, .6, 1.2): pave(x, -.20, 1.466, .45, .02, .004, mat('led', (1, .9, .75), .5, 0, 1, (1., .82, .58)), 0)
    # de quoi vivre : planche, bouilloire, bocaux
    pave(-.95, -.05, .918, .30, .022, .42, CH(), .008); cyl(-1.25, -.30, 1.02, .075, .20, IN(), .012, 40, (0, 0, 0), .055); tube([(-1.19, -.30, 1.10), (-1.11, -.30, 1.08), (-1.12, -.30, .97), (-1.18, -.30, .95)], .009, NO()); cyl(-1.25, -.30, 1.125, .012, .02, NO())
    for i in range(3): cyl(-.62 + i * .10, -.10, .918 + .06 + i * .012, .040, .12 + i * .024, VE()); cyl(-.62 + i * .10, -.10, .918 + .125 + i * .024, .041, .012, CH())

def ilot():
    pave(0, 0, 0, 1.68, .74, .10, NO(), 0); pave(0, 0, .10, 1.74, .80, .78, BL(), .002)
    for x in (-.58, 0, .58):
        for k in range(2): facade(x, .10 + .40 * k, .58, .40 - .02 * k, -.39, CH())
    pave(0, .10, .88, 1.90, 1.10, .040, PL(), .003)

def frigo():
    m = mat('inox_brosse', (.42, .43, .44), .34, .9); pave(0, -.33, .04, .90, .62, 1.80, NO(), .01)
    for s in (-1, 1): pave(s * .2265, -.665, .76, .445, .05, 1.08, m, .012, 4); tube([(s * .035, -.715, .90), (s * .035, -.715, 1.60)], .010, IN()); [pave(s * .035, -.70, z, .012, .03, .012, IN(), 0) for z in (.93, 1.56)]
    for k in range(2): pave(0, -.665, .05 + k * .353, .898, .05, .345, m, .012, 4); tube([(-.34, -.715, .345 + k * .353), (.34, -.715, .345 + k * .353)], .010, IN())
    pave(-.23, -.692, 1.18, .20, .006, .30, VD(), .006)
    for s in (-1, 1): cyl(s * .35, -.5, .02, .02, .04, NO())

def armoire():
    pave(0, -.30, 0, 1.80, .58, .07, NO(), 0); pave(0, -.30, .07, 1.80, .58, 2.10, CH(), .002)
    for i in range(3): x = -.60 + i * .60; pave(x, -.600, .075, .596, .020, 2.09, BL() if i != 1 else mat('miroir', (.9, .91, .91), .01, 1.), .001)
    for x in (-.33, .33): pave(x, -.618, .95, .012, .016, .40, NO(), .003)

def tele():
    pave(0, -.055, .0, 1.45, .035, .83, NO(), .004); pave(0, -.074, .008, 1.436, .003, .812, VD(), .001); pave(0, -.025, .18, .50, .05, .35, NO(), .01)
def meuble_tele():
    pave(0, -.21, .16, 1.90, .42, .34, CH(), .004)
    for i in range(3): facade(-.62 + i * .62, .18, .61, .30, -.415, BL() if i != 1 else NO(), False)
    for x in (-.80, .80):
        for y in (-.08, -.34): cyl(x, y, .08, .012, .16, NO(), .001, 20, (0, 0, 0), .017)
    pave(0, -.20, .50, .95, .09, .065, NO(), .015, 3)

def bureau():
    pave(0, -.35, .72, 1.60, .70, .030, CH(), .004)
    for x in (-.72, .72):
        pave(x, -.35, 0, .05, .62, .025, NO(), .004); pave(x, -.35, .695, .05, .55, .025, NO(), .004)
        for y in (-.15, -.55): pave(x, y, .02, .045, .045, .68, NO(), .003)
    pave(.50, -.33, .50, .40, .50, .20, BL(), .003); facade(.50, .50, .40, .20, -.575, BL())
    # deux écrans, clavier, souris, tour
    for x, r in ((-.30, .18), (.32, -.18)):
        pave(x, -.20, .88, .60, .022, .35, NO(), .004, 2, r); o = pave(x, -.20, .885, .59, .024, .338, mat('image', (.02, .05, .09), .15, 0, 1, (.03, .10, .17)), .001, 1, r); pave(x, -.17, .75, .05, .03, .22, NO(), .004); pave(x, -.18, .75, .24, .18, .010, NO(), .004)
    pave(0, -.52, .75, .44, .14, .018, NO(), .005)
    for i in range(14):
        for k in range(4): pave(-.20 + i * .031, -.566 + k * .030, .767, .026, .025, .007, TI(), .002, 1)
    o = coussin(.34, -.52, .765, .062, .11, .034, NO()); pave(0, -.49, .7505, .90, .34, .002, TI(), 0)
    pave(-.52, -.35, .0, .21, .46, .47, NO(), .006); pave(-.413, -.35, .02, .003, .42, .43, mat('led_bleue', (.1, .3, 1), .3, 0, 1, (.04, .16, .6)), 0)

def douche():
    pave(0, -.45, 0, 1.20, .90, .035, CE(), .006); cyl(.35, -.45, .036, .045, .004, CR())
    pave(0, -.89, .035, 1.20, .008, 1.96, VE(), 0); pave(-.60, -.45, .035, .004, .88, 1.96, CR(), 0) if False else None
    for z in (.035, 1.985): pave(0, -.89, z, 1.20, .018, .016, NO(), .001)
    for x in (-.595, .0, .595): pave(x, -.89, .035, .014, .018, 1.96, NO(), .001)
    tube([(.35, -.04, 1.05), (.35, -.04, 2.06), (.35, -.10, 2.14), (.35, -.40, 2.15)], .011, CR()); cyl(.35, -.40, 2.13, .125, .012, CR()); pave(.35, -.045, 1.02, .28, .045, .045, CR(), .012, 3)
    cyl(.46, -.075, 1.30, .020, .17, CR(), .004, 20, (.3, 0, 0)); tube([(.46, -.06, 1.22), (.50, -.10, .80), (.40, -.10, .70), (.35, -.06, 1.02)], .007, CR())
    pave(.35, -.005, .035, .002, .002, .002, CE(), 0)

def baignoire():
    o = bol(0, -.39, 0, 1.68, .78, .57, CE(), .035, 3.2, .70, 64); cyl(.45, -.39, .045, .028, .006, CR())
    cyl(-.0, -.02 + .0, .0, .001, .001, CR()); cyl(.95, -.39, .45, .018, .90, CR()); tube([(.95, -.39, .88), (.95, -.39, .96), (.86, -.39, .99), (.72, -.39, .93)], .014, CR()); cyl(.95, -.39, .01, .045, .02, CR()); tube([(.95, -.34, .80), (.95, -.25, .80)], .007, CR())

def toilettes():
    pave(0, -.055, .0, .50, .11, 1.14, BL(), .004); pave(0, -.113, .98, .24, .006, .16, NO(), .006); [pave(s * .055, -.117, 1.005, .09, .004, .11, IN(), .006) for s in (-1, 1)]
    bol(0, -.37, .10, .37, .52, .29, CE(), .030, 2.5, .62, 56); pave(0, -.18, .12, .30, .18, .24, CE(), .05, 5)
    o = bol(0, -.37, .405, .375, .525, .008, CE(), .03, 2.5, .97, 56); cyl(.0, -.37, .445, 1, .022, CE(), .008, 64); o = bpy.context.object; o.scale = (.185, .262, 1)
    tube([(.33, -.02, .72), (.33, -.09, .72), (.33, -.09, .72), (.45, -.09, .72)], .006, CR()); cyl(.40, -.09, .72, .052, .10, LI(), .004, 40, (0, math.pi / 2, 0))

def vasque():
    pave(0, -.25, .30, 1.00, .48, .54, CH(), .003)
    for k in range(2): facade(0, .31 + .26 * k, .99, .26, -.49, CH(), False); pave(0, -.505, .31 + .26 * k + .246, .99, .016, .012, NO(), 0)
    pave(0, -.255, .84, 1.02, .51, .018, CE(), .004); bol(0, -.26, .858, .46, .36, .115, CE(), .012, 3, .62)
    cyl(0, -.05, .87, .024, .02, CR()); tube([(0, -.05, .86), (0, -.05, 1.10), (0, -.10, 1.15), (0, -.17, 1.12)], .011, CR()); cyl(0, -.26, .876, .020, .005, CR())
    pave(0, -.018, 1.22, .90, .020, .72, mat('miroir', (.9, .91, .91), .01, 1.), .002); pave(0, -.014, 1.205, .93, .016, .75, mat('led', (1, .9, .75), .5, 0, 1, (1., .82, .58)), .004)
    cyl(.38, -.14, .93, .032, .14, NO(), .004); cyl(.38, -.14, 1.02, .006, .04, CR()); cyl(-.38, -.14, .905, .034, .09, CE(), .004); [cyl(-.38 + s * .012, -.14 + s * .006, .96, .004, .15, m_, .001, 10, (.14 * s, .10 * s, 0)) for s, m_ in ((-1, CO()), (1, LI()))]

def rideaux():
    for s in (-1, 1):
        bpy.ops.mesh.primitive_grid_add(x_subdivisions=120, y_subdivisions=24, size=1); o = bpy.context.object
        for v in o.data.vertices:
            u, h = v.co.x + .5, v.co.y + .5; am = .045 * (.55 + .45 * (1 - h)) ; w = .62 + .05 * (1 - h)
            v.co = (s * (.78 - (u) * w * .62 + .0), -.10 + am * math.sin(u * 2 * math.pi * 7 + .5 * math.sin(h * 3)), .02 + h * 2.33)
        fin(o, CO()); a = o.modifiers.new('e', 'SOLIDIFY'); a.thickness = .003
    tube([(-.98, -.10, 2.38), (.98, -.10, 2.38)], .012, NO()); [cyl(s * .99, -.10, 2.38, .022, .04, NO(), .006, 24, (0, math.pi / 2, 0)) for s in (-1, 1)]; [pave(s * .9, -.055, 2.37, .016, .11, .016, NO(), 0) for s in (-1, 1)]

def angle():
    """Canapé d'angle en tissu."""
    T = TI()
    for x, y, sx, sy in ((0, -.48, 2.70, .96), (.87, -1.35, .96, .86)): pave(x, y, .08, sx, sy, .22, T, .025, 4)
    pave(0, -.11, .30, 2.70, .22, .46, T, .06, 5); pave(-1.245, -.48, .30, .21, .96, .30, T, .05, 5); pave(1.25, -.86, .30, .20, 1.50, .42, T, .05, 5)
    for x, y, sx, sy in ((-.72, -.58, .84, .76), (.12, -.58, .84, .76), (.85, -1.0, .60, 1.56)): pave(x, y, .30, sx - .012, sy, .17, T, .055, 6)
    for x, c in ((-.72, TI()), (.10, TI()), (.82, TI())): coussin(x, -.30, .62, .78, .44, .22, c, (1.22, 0, 0))
    coussin(-.98, -.42, .60, .44, .44, .17, CO(), (1.15, 0, .25)); coussin(.95, -.55, .60, .42, .42, .16, CH() and mat('cuir', (.35, .17, .07), .55), (1.1, 0, -.4))
    for x in (-1.25, 1.25):
        for y in (-.08, -.88): cyl(x, y, .04, .02, .08, NO())
    coussin(.86, -1.35, .482, .55, .75, .05, LI(), (0, 0, .1))

def etabli():
    """Établi de garage : plateau bois, tiroirs rouges, panneau perforé garni."""
    R = mat('rouge', (.50, .02, .015), .35); pave(0, -.33, .86, 2.20, .66, .05, CH(), .005)
    for x in (-.80, .80):
        pave(x, -.33, 0, .56, .58, .86, R, .006)
        for k in range(4): pave(x, -.63, .04 + k * .20, .52, .018, .19, R, .004); pave(x, -.645, .19 + k * .20, .50, .016, .012, IN(), .003)
    pave(0, -.33, .18, 1.04, .55, .025, IN(), .003); pave(0, -.012, 1.05, 2.20, .024, .95, mat('tole', (.09, .095, .10), .45, .4), .003)
    for i in range(9):
        x = -.95 + i * .13; h = .14 + .02 * (i % 4); tube([(x, -.045, 1.80), (x, -.045, 1.80 - h)], .006, CR()); cyl(x, -.045, 1.80 - h - .008, .013, .010, CR(), .001, 6, (math.pi / 2, 0, 0)); cyl(x, -.045, 1.81, .013, .010, CR(), .001, 12, (math.pi / 2, 0, 0))
    for i in range(5): x = .35 + i * .14; cyl(x, -.05, 1.74, .014, .10, R, .004, 12); cyl(x, -.05, 1.62, .004, .16, CR(), .0005, 10)
    pave(-.25, -.30, .91, .38, .22, .20, R, .01); tube([(-.38, -.30, 1.11), (-.38, -.30, 1.15), (-.12, -.30, 1.15), (-.12, -.30, 1.11)], .009, IN()); pave(0, -.12, 2.02, 1.5, .10, .05, NO(), .004); pave(0, -.12, 2.014, 1.44, .07, .006, mat('tube', (1, 1, 1), .5, 0, 1, (.95, 1., 1.)), 0)

NOMS = dict(lit_double=lit_double, lit_simple=lit_simple, cuisine=cuisine, ilot=ilot, frigo=frigo, armoire=armoire, tele=tele, meuble_tele=meuble_tele, bureau=bureau, douche=douche, baignoire=baignoire, toilettes=toilettes, vasque=vasque, rideaux=rideaux, canape_angle=angle, etabli=etabli)

def vue(chemin, d):
    S = bpy.context.scene; S.render.engine = 'CYCLES'; S.cycles.samples = 16; S.cycles.use_denoising = True; S.render.resolution_x = S.render.resolution_y = 420; S.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new('w'); S.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.8, .82, .85, 1)
    bpy.ops.mesh.primitive_plane_add(size=40); l = bpy.data.objects.new('s', bpy.data.lights.new('s', 'AREA')); l.data.energy = 250; l.data.size = 2; l.location = (-2, -4, 4); S.collection.objects.link(l); l.rotation_euler = (-Vector(l.location)).to_track_quat('-Z', 'Y').to_euler()
    c = bpy.data.objects.new('c', bpy.data.cameras.new('c')); S.collection.objects.link(c); S.camera = c; p = Vector((-1.4, -3.0, 1.5)).normalized() * d * 2.0; t = Vector((0, -.3, d * .32)); c.location = p + t; c.data.lens = 45; c.rotation_euler = (-p).to_track_quat('-Z', 'Y').to_euler()
    S.render.filepath = chemin; bpy.ops.render.render(write_still=True)

if __name__ == '__main__':
    A = [a for a in sys.argv[1:]]; V = None
    if '--vue' in A: i = A.index('--vue'); V = A[i + 1]; del A[i:i + 2]
    D = A.pop(0) if A and os.path.isdir(A[0]) else 'assets/pc/models'
    for n in (A or NOMS):
        raz(); NOMS[n]()
        bpy.ops.object.select_all(action='SELECT'); os.makedirs(f'{D}/{n}', exist_ok=True)
        for o in list(bpy.context.scene.objects):
            if o.type == 'CURVE': bpy.context.view_layer.objects.active = o; bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.ops.object.convert(target='MESH')
        # un seul maillage par meuble, une surface par matière
        for o in bpy.context.scene.objects:
            bpy.context.view_layer.objects.active = o
            for m in list(o.modifiers): bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.ops.object.modifier_apply(modifier=m.name)
        bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.join(); o = bpy.context.object; o.name = n
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True); bpy.ops.object.shade_smooth_by_angle(angle=.7)
        bpy.ops.object.modifier_apply(modifier=o.modifiers[0].name) if o.modifiers else None
        bpy.ops.export_scene.gltf(filepath=f'{D}/{n}/{n}.glb', export_format='GLB', export_yup=True, export_apply=True, export_texcoords=False, export_animations=False)
        print('MEUBLE', n, len(o.data.polygons), [round(v, 2) for v in o.dimensions], flush=True)
        if V: vue(f'{V}/m_{n}.png', max(o.dimensions))
