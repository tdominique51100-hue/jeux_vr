#!/usr/bin/env python3
"""Peugeot 5008 II restylé (2020-2024), finition Allure, sculpté d'après ses cotes publiées et des vues de référence, sans modèle tiers.
    python3 tools/modele_5008.py assets/cars/p5008.glb"""
import sys
from sculpteur import *
import sculpteur
M["toit_noir"] = ((.010, .010, .011), .15, .14, 1, 0)      # pavillon et montants laqués noir
M["jante_polie"] = ((.14, .14, .145), .75, .30, 1, 0)     # branches graphite
M["jante_sombre"] = ((.030, .031, .034), .6, .36, 1, 0)
M["vitre_sombre"] = ((.006, .008, .009), 0, .05, .80, 0)

ID = "p5008"
L, W, WB, AV = 4.641, 1.844, 2.84, 0.924
XF, XR, VOIE = AV, AV + WB, 0.795
RW, RA, JANTE, PNEU = 0.3525, 0.392, 0.2286, 0.225      # 225/55 R18

TOP = curve((-.1, .950), (.03, .966), (.10, 1.004), (.20, 1.041), (.35, 1.071), (.55, 1.094), (.8, 1.112), (1.05, 1.121), (1.17, 1.129), (1.24, 1.153), (1.5, 1.302), (1.75, 1.440), (1.95, 1.527), (2.12, 1.577),
            (2.4, 1.611), (2.8, 1.625), (3.3, 1.622), (3.8, 1.607), (4.2, 1.583), (4.42, 1.560), (4.8, 1.50))
AVANT = curve((.1, .16), (.22, .10), (.32, .035), (.42, .008), (.52, 0.0), (.66, .004), (.80, .014), (.90, .030), (.95, .047), (.99, .080), (1.03, .145), (1.08, .28), (1.2, .7))
ARRIERE = curve((.1, 4.44), (.25, 4.52), (.36, 4.600), (.50, 4.636), (.575, 4.641), (.598, 4.622), (.66, 4.590), (.76, 4.584), (.92, 4.592), (1.01, 4.596), (1.10, 4.590), (1.165, 4.572), (1.21, 4.545), (1.32, 4.475), (1.42, 4.412),
                (1.455, 4.400), (1.485, 4.425), (1.520, 4.462), (1.56, 4.472), (1.7, 4.46))
COTE = curve((.10, .74), (.19, .82), (.24, .872), (.30, .893), (.37, .896), (.46, .888), (.58, .893), (.70, .908), (.80, .918), (.88, .919), (.95, .910), (1.02, .897), (1.075, .880), (1.12, .860), (1.25, .813), (1.40, .752), (1.52, .690), (1.60, .640), (1.75, .52))
PLAN = curve((-.1, .95), (.3, .966), (.7, .992), (1.2, 1.0), (3.4, 1.0), (3.9, .994), (4.3, .972), (4.7, .940))
FOND = curve((0, .20), (.35, .185), (.9, .185), (3.8, .185), (4.3, .22), (4.7, .27))

def belt(x): return 1.112 + .042 * (x - 1.767)      # ligne de caisse, qui remonte vers l'arrière

def side_z(x, y):
    # la caisse monte avec sa ligne de ceinture : le profil est étiré d'autant, sans toucher au pavillon
    yy = y - .042 * np.clip(x - 1.767, 0, 3) * np.clip((y - .85) / .18, 0, 1) * np.clip((1.52 - y) / .22, 0, 1)
    z = COTE(yy) * PLAN(x)
    for c in (XF, XR):
        r = np.hypot(x - c, y - RW)
        z = z + .020 * bump(r, .30, .462, .010) * (y < .95)
        z = z + .014 * np.exp(-((r - .56) / .10) ** 2) * bump(y, .5, .98, .04)       # aile qui gonfle au-dessus du passage
    # creux de porte et arête qui remonte vers l'arrière
    door = bump(x, 1.45, 3.25, .06)
    z = z - .020 * door * np.exp(-((y - (.50 + .03 * (x - 2.4))) / .085) ** 2)
    ar = .845 + .030 * (x - 2.3)
    z = z + .007 * np.exp(-np.abs(y - ar) / .035) * bump(x, 1.0, 4.35, .1)
    z = z + .010 * bump(x, 1.50, 3.34, .03) * bump(y, .405, .470, .006)        # moulure basse en saillie
    return z

def top_y(x, z):
    a = np.abs(z)
    cab = 1 / (1 + np.exp(-(x - 1.30) / .05))
    crown = (1 - cab) * (.050 * (a / .85) ** 2.4 + .018 * bump(x, .52, 1.20, .07) * (a / .85) ** 2) + cab * .038 * (a / .62) ** 2.2
    # nervures du capot
    hood = bump(x, .16, 1.12, .05)
    # bossage central bordé de deux arêtes qui s'écartent vers le pare-brise, creux doux à leur pied
    ar = .43 + .17 * np.clip((x - .1) / 1.1, 0, 1) ** .8
    hood = hood * (1 - .75 * bump(a, .60, 2, .03) * bump(x, -1, .45, .05))
    rib = .015 / (1 + np.exp((a - ar) / .012)) - .007 * np.exp(-((a - ar - .055) / .045) ** 2) - .006 * np.exp(-((a / .16) ** 2))
    return TOP(x) - crown + hood * rib

def nez(y, z):
    """Face avant lisse, sans ses creux : sert d'assise aux pièces rapportées (calandre, lion, verres d'optiques)."""
    a = np.abs(z); return AVANT(y) + .118 * (a / .88) ** 3.0 + .02 * (a / .88) ** 2

def front_x(y, z):
    a = np.abs(z)
    # calandre, boîtiers d'optiques, prise d'air basse et ouïes creusés ; les lames et verres sont posés par details()
    s = .036 * bump(a, -1, np.interp(y, [.68, .70, .76, .842, .866, .93], [.33, .405, .485, .555, .462, .505]), .006) * bump(y, .682, .930, .006)
    s = s + .026 * bump(a, .575, .835, .008) * bump(y, .868, .930 + .15 * (a - .60), .006)
    s = s + .034 * bump(a, -1, .61, .015) * bump(y, .318, .498, .010) + .022 * bump(a, .742 - .030 * np.clip((.62 - y) / .2, 0, 1), .812, .008) * bump(y, .375, .675, .012)
    return nez(y, z) + s

def rear_x(y, z):
    a = np.abs(z)
    c = .105 * (a / .88) ** 3.2
    s = .016 * bump(a, -1, .33, .016) * bump(y, .715, .885, .012)                     # logement de plaque
    s = s + .010 * bump(a, -1, .80, .02) * bump(y, 1.018, 1.160, .006)
    return ARRIERE(y) - c - s

EMPTY = Polygon()
arch = [Point(c, RW).buffer(RA, 48) for c in (XF, XR)]
ring = [Point(c, RW).buffer(RA + .070, 48) for c in (XF, XR)]

def draw_side():
    # arc chromé : pied de pare-brise, pavillon, puis montant arrière incliné
    arc = np.r_[smooth([(1.215, 1.068), (1.45, 1.190), (1.70, 1.320), (1.95, 1.424), (2.15, 1.474), (2.60, 1.508), (3.20, 1.508), (3.60, 1.496), (3.78, 1.480)]), smooth([(3.84, 1.462), (3.97, 1.405), (4.11, 1.305), (4.245, 1.216)])]
    haut = Polygon(np.r_[arc, [[5, 1.216], [5, 3], [1.215, 3]]]).buffer(0)
    sous = Polygon(np.r_[arc, [[4.245, belt(4.245)], [1.30, belt(1.30)]]]).buffer(0)      # vitrage et montants, entre l'arc et la ceinture
    bord = LineString(arc)
    chrome = unary_union([bord.buffer(.0075), Polygon(np.r_[arc[-60:], (arc[-60:] - np.c_[np.linspace(.004, .034, 60), np.zeros(60)])[::-1]]).buffer(0)]).intersection(box(1.74, 1.06, 4.3, 1.7))
    lecheur = line(.010, (1.50, belt(1.50) - .002), (4.215, belt(4.215) - .002))
    vit = sous.buffer(-.030)
    for p in [poly((2.395, .9), (2.625, .9), (2.605, 1.7), (2.455, 1.7)), poly((3.425, .9), (3.66, .9), (3.475, 1.7), (3.315, 1.7)), poly((1.2, .9), (1.80, .9), (1.72, 1.7), (1.2, 1.7)), poly((3.98, 1.0), (4.6, 1.0), (4.6, 1.5), (3.76, 1.5))]: vit = vit.difference(p)
    vit = soft(vit, .012)
    av = vit.intersection(box(1, 1, 2.5, 1.7)); ar = vit.intersection(box(2.5, 1, 4.5, 1.7))
    joncs = unary_union([line(.004, (2.505, 1.0), (2.530, 1.6))]).intersection(sous)
    low = poly((-.2, .0), (4.9, .0), (4.9, .735), (4.52, .720), (4.37, .655), (4.24, .545), (4.19, .42), (3.9, .40), (.60, .36), (.50, .375), (-.2, .375))
    sill = poly((XF, 0), (XR, 0), (XR, .415), (3.34, .432), (3.20, .452), (2.45, .462), (1.95, .452), (1.66, .425), (XF, .40))
    clad = unary_union(ring + [low, sill])
    inlay = Polygon(np.r_[smooth([(1.53, .405), (1.68, .446), (1.95, .470), (2.45, .482), (2.95, .478), (3.22, .460), (3.345, .432)]), smooth([(3.20, .440), (2.95, .448), (2.45, .452), (2.00, .440), (1.74, .418)])]).buffer(0)
    inlay = inlay.difference(line(.010, (2.452, .3), (2.452, .6)))
    w = .0065
    f_door = smooth([(1.395, 1.09), (1.372, .98), (1.362, .80), (1.366, .60), (1.385, .366)])
    r_door = smooth([(3.580, belt(3.58)), (3.572, 1.06), (3.530, .93), (3.440, .825), (3.34, .72), (3.27, .60), (3.235, .47), (3.215, .366)])
    joints = unary_union([line(w, *f_door), line(w, (2.505, belt(2.5)), (2.468, .85), (2.448, .366)), line(w, *r_door), line(w, (1.386, .366), (3.215, .366)),
        line(w, (.555, .66), (.47, .74), (.42, .845)), line(w, (4.19, .42), (4.24, .545), (4.37, .655), (4.52, .720), (4.9, .735)),
        box(3.80, .815, 3.97, .985).buffer(.014).boundary.buffer(w / 2)])
    # baguette noire à filet chromé entre l'optique et le pare-brise
    bag = soft(poly((.585, .990), (.90, 1.024), (1.215, 1.060), (1.22, 1.078), (.90, 1.046), (.60, 1.008)), .002)
    filet = line(.0045, (.62, 1.000), (.90, 1.0335), (1.20, 1.068))
    joints = joints.union(line(w, *smooth([(.05, .955), (.28, .978), (.50, .996), (.60, 1.006)])))
    phare = soft(poly((-.1, .850), (.24, .840), (.47, .838), (.535, .900), (.600, .992), (.50, .986), (.26, .962), (-.1, .938)), .006)
    led = poly((-.1, .934), (.26, .953), (.50, .976), (.585, .984), (.60, .992), (.50, .986), (.26, .962), (-.1, .940))
    feu = soft(poly((4.165, 1.020), (4.9, 1.018), (4.9, 1.160), (4.60, 1.166), (4.215, 1.190)), .008)
    griffe = unary_union([poly((x, 1.046), (x + .012, 1.046), (x + .034, 1.140), (x + .022, 1.140)) for x in (4.27, 4.34, 4.41)])
    cadre = feu.buffer(-.012).difference(feu.buffer(-.015))
    return [("body", box(-1, 0, 6, 3), 0), ("noir_mat", clad, .004), ("chrome", inlay, .007), ("joint", joints, -.006), ("toit_noir", haut, 0), ("noir_brillant", sous, -.001),
            ("vitre_avant", av, -.004), ("vitre_sombre", ar, -.004), ("joint", joncs, -.004), ("joint", lecheur, .003), ("chrome", chrome, .004), ("noir_brillant", bag, -.002), ("chrome", filet, .003),
            ("phare", phare, .002), ("led", led, .004), ("tail_sombre", feu, .003), ("tail_lampe", cadre, .004), ("tail_lampe", griffe, .005), ("vide", unary_union(arch), 0)]

CALANDRE = soft(mir(poly((0, .672), (.28, .677), (.385, .694), (.450, .727), (.515, .785), (.572, .846), (.455, .866), (.512, .934), (.30, .943), (0, .948))), .006)

def pose(mat, g, av, ar, biseau=0.0, fine=.02):
    """Pièce découpée g(z, y) posée sur le nez : face avant à `av` devant l'assise, tranche jusqu'à `ar`, arête chanfreinée."""
    def P(q, d): return np.stack([nez(q[..., 1], q[..., 0]) - d, q[..., 1], q[..., 0]], -1)
    def Nn(q):
        e = 1e-3; z, y = q[..., 0], q[..., 1]
        return unit(np.stack([-np.ones_like(y), (nez(y + e, z) - nez(y - e, z)) / (2 * e), (nez(y, z + e) - nez(y, z - e)) / (2 * e)], -1))
    for q in (g.geoms if hasattr(g, "geoms") else [g]):
        if q.geom_type != "Polygon" or q.area < 1e-7: continue
        q = shapely.segmentize(q.simplify(.0002), fine); top = q.buffer(-biseau, join_style=2) if biseau else q
        t = tri2d(top)
        if len(t): flush("Caisse", mat, P(t, av), Nn(t))
        for ringp in [q.exterior] + list(q.interiors):
            p = np.array(ringp.coords); a, b = p[:-1], p[1:]
            n = unit(np.c_[b[:, 1] - a[:, 1], a[:, 0] - b[:, 0]])
            if ringp.is_ccw != (ringp is q.exterior): n = -n
            h = av - biseau * .8
            for (da, db, ia, ib, nx) in ((h, ar, 0, 0, 0), (av, h, biseau, 0, -1)):
                if da == db: continue
                A, B, C, D = P(a - n * ia, da), P(b - n * ia, da), P(a - n * ib, db), P(b - n * ib, db)
                nn = unit(np.c_[np.full(len(n), float(nx)), n[:, 1], n[:, 0]])
                flush("Caisse", mat, np.stack([A, B, D, A, D, C], 1).reshape(-1, 3, 3), np.repeat(nn[:, None], 6, 1).reshape(-1, 3, 3))

def fuseau(*p):
    """Membre effilé : enveloppe de disques (x, y, rayon)."""
    return unary_union([unary_union([Point(a[0], a[1]).buffer(a[2], 12), Point(b[0], b[1]).buffer(b[2], 12)]).convex_hull for a, b in zip(p, p[1:])])

def lion():
    """Lion dressé, tourné vers la droite de la voiture ; dessin maison, hauteur 2 unités."""
    corps = unary_union([fuseau((.02, 1.40, .23), (.10, 1.02, .18), (.20, .66, .19)), fuseau((-.06, 1.66, .17), (.02, 1.42, .25)), fuseau((-.10, 1.68, .14), (-.25, 1.64, .085), (-.33, 1.60, .05)),
        fuseau((-.20, 1.52, .06), (-.30, 1.49, .030)), poly((-.06, 1.80), (.04, 1.97), (.10, 1.78)), poly((.06, 1.80), (.25, 1.84), (.16, 1.62)), poly((.14, 1.66), (.36, 1.62), (.22, 1.44)), poly((.18, 1.48), (.38, 1.38), (.22, 1.24))])
    def patte(x, y, a):
        return unary_union([fuseau((x, y, .050), (x + .13 * np.cos(a + d), y + .13 * np.sin(a + d), .014)) for d in (-.55, 0, .55)])
    bras = unary_union([fuseau((-.05, 1.34, .13), (-.38, 1.27, .075), (-.60, 1.42, .055)), patte(-.62, 1.44, 2.5), fuseau((.0, 1.12, .13), (-.32, .98, .075), (-.55, 1.08, .055)), patte(-.57, 1.09, 2.7)])
    jambes = unary_union([fuseau((.22, .64, .19), (.36, .42, .11), (.24, .22, .060), (.30, .06, .050), (.14, .05, .045)), patte(.14, .05, 3.2), fuseau((.12, .68, .18), (-.17, .54, .11), (-.13, .30, .060), (-.20, .12, .050), (-.34, .10, .045)), patte(-.34, .10, 3.2)])
    c = np.linspace(0, 1, 24); q = smooth([(.34, .58), (.56, .62), (.66, .82), (.54, 1.00), (.50, 1.18), (.60, 1.34)])
    queue = unary_union([LineString(q).buffer(.042), fuseau((.60, 1.32, .065), (.72, 1.50, .012)), fuseau((.59, 1.32, .055), (.50, 1.48, .012))])
    g = unary_union([corps, bras, jambes, queue])
    # coups de ciseau : crinière, côtes, cuisse, oeil
    for l in ([(.02, 1.62), (.08, 1.48), (.06, 1.34)], [(.12, 1.56), (.17, 1.42), (.14, 1.28)], [(-.02, 1.20), (.09, 1.14), (.18, 1.18)], [(.02, .86), (.16, .88), (.28, .80)], [(.10, .56), (.14, .44), (.24, .40)]): g = g.difference(LineString(smooth(l)).buffer(.014))
    g = g.difference(Point(-.15, 1.69).buffer(.018))
    return affinity.translate(affinity.scale(g.buffer(.018), .090, .088, origin=(0, 0)), 0, .717)

def calandre():
    """Rangs de lingots chromés en quinconce, montés sur lames noires ; ils s'amincissent et s'assombrissent vers les optiques."""
    dedans = CALANDRE.buffer(-.006); ecu = lion()
    vide = ecu.buffer(.010)
    xs = np.linspace(-.5, .5, 41)
    for i in range(14):
        y0 = .684 + i * .0192
        ligne = lambda z: y0 - .010 * (np.abs(z) / .5) ** 2.2 * (i / 13) * .6
        lame = Polygon(np.r_[np.c_[xs, ligne(xs) - .0016], np.c_[xs, ligne(xs) + .0016][::-1]]).intersection(dedans)
        pose("noir_brillant", lame, -.014, -.036)
        for j in range(-9, 10):
            z = (j + [0, .5, .22, .72][i % 4]) * .0700; f = max(0., 1 - (abs(z) / .60) ** 1.5)
            l, h = .0150 + .0100 * f, .0012 + .0020 * f
            g = Polygon([(z - l, ligne(z - l) - h * .55), (z - l + .004, ligne(z - l) - h), (z + l - .004, ligne(z + l) - h), (z + l, ligne(z + l) - h * .55), (z + l, ligne(z + l) + h * .55), (z + l - .004, ligne(z + l) + h), (z - l + .004, ligne(z - l) + h), (z - l, ligne(z - l) + h * .55)])
            g = g.intersection(dedans).difference(vide)
            if not g.is_empty: pose("chrome", g, .001, -.018, h * .55)
    # jonc noir laqué du pourtour, puis lion en relief sur son ombre
    pose("noir_brillant", CALANDRE.buffer(.002).difference(CALANDRE.buffer(-.0030)), .0005, -.034, .0012)
    pose("noir_brillant", ecu.buffer(.0045), .004, -.030, .001); pose("chrome", ecu, .0125, .002, .0016)

def optiques():
    """Trois modules à lentille par phare dans leur boîtier, verre par-dessus."""
    for s in (1, -1):
        for z in (.595, .682, .769):
            y = .8935 + .16 * (z - .595); h = .018 + .07 * (z - .595)
            g = soft(poly((z, y - h * .8), (z + .068, y - h * .75), (z + .074, y + h + .006), (z + .006, y + h - .004)), .005); m = lambda q: affinity.scale(q, s, 1, origin=(0, 0))
            pose("optique", m(g.difference(g.buffer(-.005))), -.006, -.030, .0012); pose("noir_brillant", m(g.buffer(-.005)), -.021, -.028)
            c = Point(z + .037, y + .002); R = h * .80
            pose("chrome", m(c.buffer(R, 24).difference(c.buffer(R * .80, 24))), -.008, -.026, .0012); pose("optique", m(c.buffer(R * .80, 24)), -.014, -.026, .003); pose("led", m(c.buffer(R * .42, 20)), -.0105, -.014, .0015)
        v = soft(poly((.560, .864), (.60, .8615), (.78, .852), (.848, .852), (.848, .972), (.80, .966), (.62, .938), (.570, .925)), .005)
        pose("vitre_avant", affinity.scale(v, s, 1, origin=(0, 0)), .0035, .003)

def draw_front():
    grille = CALANDRE
    # ouïes noires sous l'optique, dans l'alignement des rangs de la calandre
    lames = mir(unary_union([poly((.438 + .0215 * k, y - .0050), (.640 + k * .0135, y - .0035), (.645 + k * .0135, y + .0035), (.438 + .0215 * k, y + .0056)) for k, y in enumerate(np.arange(.727, .852, .0205))]))
    phare = soft(mir(poly((.452, .874), (.60, .860), (.78, .850), (1.0, .850), (1.0, .998), (.80, .978), (.62, .950), (.50, .922))), .008)
    led = mir(poly((.50, .915), (.62, .942), (.80, .969), (1.0, .989), (1.0, .998), (.80, .978), (.62, .950), (.50, .922)))
    croc = soft(mir(poly((.752, .848), (.786, .848), (.706, .530), (.668, .500), (.652, .510), (.690, .560))), .004)
    crocb = croc.buffer(.008)
    ouie = soft(mir(poly((.754, .692), (.776, .692), (.826, .470), (.816, .385), (.765, .350), (.712, .385), (.704, .440))), .012)
    ou2 = mir(unary_union([box(.72, y, .88, y + .006) for y in np.arange(.36, .69, .016)])).intersection(ouie.buffer(-.006))
    bas = soft(mir(poly((0, .318), (.60, .318), (.635, .360), (.585, .490), (0, .498))), .012)
    lam = unary_union([box(-.64, y, .64, y + .008) for y in np.arange(.342, .48, .026)]).intersection(bas.buffer(-.008))
    radar = soft(box(-.085, .345, .085, .470), .010)
    low = mir(poly((-.1, -1), (2, -1), (2, .375), (.72, .375), (.66, .318), (-.1, .300)))
    ski = mir(poly((-.01, .276), (.52, .276), (.62, .292), (.735, .352), (.70, .356), (.60, .316), (.52, .300), (-.01, .296)))
    pl = box(-.26, .545, .26, .655); pb = pl.boundary.buffer(.004)
    bleu = unary_union([box(-.26, .545, -.222, .655), box(.222, .545, .26, .655)])
    num = text("GX-208-VB", .070, (0, .600)); nom = text("5008", .026, (0, .962))
    joints = unary_union([line(.006, *smooth([(-.512, .936), (-.45, .945), (-.30, .949), (0, .953), (.30, .949), (.45, .945), (.512, .936)]))])
    return [("body", box(-3, 0, 3, 3), 0), ("noir_mat", low, .003), ("noir_brillant", lames, -.003), ("noir_mat", grille, -.001), ("noir_brillant", bas, -.004), ("noir_mat", lam, .003), ("noir_mat", radar, .006), ("chrome", ski, .007),
            ("noir_brillant", ouie, -.004), ("noir_mat", ou2, .002), ("joint", joints, -.005), ("chrome", nom, .004), ("phare", phare, .002), ("led", led, .004), ("noir_brillant", crocb, .001), ("led", croc, .005),
            ("noir_mat", pb.union(pl), .012), ("plaque", pl.buffer(-.004), .014), ("plaque_bleue", bleu.intersection(pl.buffer(-.004)), .0145), ("joint", num, .016)]

def draw_rear():
    haut = box(-3, 1.166, 3, 3)
    vitre = soft(mir(poly((0, 1.205), (.66, 1.212), (.690, 1.245), (.625, 1.420), (.580, 1.448), (0, 1.456))), .025)
    bande = box(-3, 1.016, 3, 1.166)
    feu = soft(mir(box(.40, 1.022, 3, 1.160)), .006)
    gr = mir(unary_union([poly((z, 1.046), (z + .012, 1.046), (z + .030, 1.140), (z + .018, 1.140)) for z in (.47, .56, .65, .74)]))
    cadre = feu.buffer(-.012).difference(feu.buffer(-.015))
    stop = box(-.17, 1.500, .17, 1.514)
    low = mir(poly((-.1, -1), (3, -1), (3, .735), (.84, .735), (.775, .690), (.715, .598), (.66, .560), (-.1, .548)))
    seuil = mir(poly((-.01, .560), (.655, .572), (.70, .600), (.70, .616), (-.01, .608)))
    crans = unary_union([poly((z, .578), (z + .050, .578), (z + .062, .602), (z + .012, .602)) for z in np.arange(-.60, .56, .078)])
    lisere = mir(poly((-.01, .548), (.665, .560), (.66, .544), (-.01, .532)))
    jupe = soft(mir(poly((-.01, .235), (.48, .235), (.53, .330), (-.01, .330))), .010)
    can = soft(mir(poly((.50, .285), (.74, .300), (.76, .345), (.52, .340))), .008)
    refl = soft(mir(poly((.545, .395), (.80, .405), (.82, .450), (.56, .440))), .008)
    pl = box(-.26, .745, .26, .855); bleu = unary_union([box(-.26, .745, -.222, .855), box(.222, .745, .26, .855)])
    num = text("GX-208-VB", .070, (0, .800))
    w = .0065
    hay = unary_union([line(w, (s * .80, 1.02), (s * .795, .86), (s * .775, .72), (s * .71, .625), (s * .60, .618)) for s in (1, -1)] + [box(-.61, .6148, .61, .6212), line(w, (.40, 1.016), (.40, 1.166)), line(w, (-.40, 1.016), (-.40, 1.166))])
    peu = text("PEUGEOT", .028, (0, 1.048)); num5 = text("5008", .034, (.52, .965)); hdi = text("BlueHDi", .024, (-.54, .965))
    ecu = Polygon([(-.030, 1.140), (-.033, 1.115), (-.024, 1.090), (0, 1.074), (.024, 1.090), (.033, 1.115), (.030, 1.140), (0, 1.146)])
    # vue de l'arrière : z croît vers la gauche de la voiture, donc le texte se lit à l'envers sans ce miroir
    f = lambda g: affinity.scale(g, -1, 1, origin=(0, 0))
    essuie = unary_union([line(.014, (0, 1.200), (.34, 1.232)), Point(0, 1.196).buffer(.022)])
    return [("body", box(-3, 0, 3, 3), 0), ("noir_mat", low, .003), ("noir_mat", jupe, .010), ("noir_brillant", can, -.003), ("tail_lampe", refl, .004), ("joint", hay, -.006), ("alu", seuil, .004), ("chrome", crans, .007), ("chrome", lisere, .007),
            ("toit_noir", haut, 0), ("vitre_sombre", vitre, -.003), ("tail_lampe", stop, .002), ("noir_brillant", bande, -.001), ("tail_sombre", feu, .003), ("tail_lampe", cadre, .004), ("tail_lampe", gr, .005), ("chrome", f(peu), .004), ("chrome", ecu.difference(ecu.buffer(-.005)), .005), ("chrome", f(num5), .004), ("chrome", f(hdi), .004),
            ("noir_mat", essuie, .012), ("noir_mat", pl, .006), ("plaque", pl.buffer(-.004), .008), ("plaque_bleue", bleu.intersection(pl.buffer(-.004)), .0085), ("joint", f(num), .010)]

def draw_top():   # coordonnées (x, z)
    def sy(p): p = np.array(p); return Polygon(np.r_[p, (p * [1, -1])[::-1]])
    pb0 = soft(sy(np.r_[smooth([(1.205, .0), (1.215, .35), (1.262, .62), (1.335, .765)]), smooth([(1.60, .700), (1.86, .625), (1.985, .580)]), smooth([(2.030, .40), (2.045, .2), (2.05, 0.)])]), .02)
    pb = pb0.buffer(-.022)
    w = .0065
    capot = unary_union([line(w, *smooth([(1.09, s * .0), (1.10, s * .40), (1.14, s * .66), (1.20, s * .80)])) for s in (1, -1)])
    grille = unary_union([Polygon(np.r_[smooth([(1.10, s * .0), (1.11, s * .40), (1.15, s * .66), (1.21, s * .80)]), smooth([(1.215, 0.), (1.225, s * .35), (1.272, s * .62), (1.33, s * .77)])[::-1]]).buffer(0) for s in (1, -1)])
    raies = unary_union([line(.012, *smooth([(2.03, s * .575), (2.4, s * .598), (3.2, s * .598), (3.9, s * .582), (4.38, s * .555)])) for s in (1, -1)])
    essuie = unary_union([line(.014, (1.215, .60), (1.295, .02)), line(.014, (1.225, -.05), (1.330, -.58))])
    capteur = soft(poly((1.86, -.07), (2.05, -.06), (2.05, .06), (1.86, .07)), .01)
    toit = Polygon(np.r_[smooth([(1.245, .0), (1.255, .35), (1.300, .62), (1.345, .80)]), [(1.345, 3), (7, 3), (7, 0)]]); toit = unary_union([toit, affinity.scale(toit, 1, -1, origin=(0, 0))]).buffer(.001)
    pano = soft(box(2.20, -.425, 3.42, .425), .05); store = line(.008, (2.80, -.425), (2.80, .425)); cadre = pano.buffer(.016)
    return [("body", box(-2, -3, 7, 3), 0), ("toit_noir", toit, 0), ("joint", cadre, -.003), ("vitre_sombre", pano, -.001), ("joint", store, -.003), ("noir_mat", grille, -.004), ("joint", capot, -.006), ("joint", raies, -.004), ("noir_brillant", pb0, -.001), ("vitre_avant", pb, -.003), ("noir_brillant", capteur, -.001), ("noir_mat", essuie, .014)]


def jante(R):
    """Cinq doubles lames graphite qui s'évasent vers la jante, 18 pouces."""
    k = R / .2205
    dish = lambda r: .060 + .040 * np.clip((r - .035) / .185, 0, 1.1) ** 1.2
    faces, full = [], [Point(0, 0).buffer(.054, 32)]
    for i in range(5):
        full.append(affinity.rotate(Polygon([(.030, -.030), (.030, .030), (.100, .030), (.224 * k, .078), (.224 * k, -.078), (.100, -.030)]).difference(Polygon([(.085, 0), (.224 * k, .012), (.224 * k, -.012)])), 72 * i + 90, origin=(0, 0)))
        for s in (1, -1):
            fa = Polygon([(.040, s * .004), (.090, s * .006), (.222 * k, s * .018), (.222 * k, s * .072), (.150, s * .047), (.095, s * .026), (.044, s * .022)])
            faces.append(affinity.rotate(fa, 72 * i + 90, origin=(0, 0)))
    faces.append(Point(0, 0).buffer(.050, 32))
    return dish, unary_union(full).intersection(Point(0, 0).buffer(R, 64)), unary_union(faces).intersection(Point(0, 0).buffer(R, 64))

def details():
    calandre(); optiques()
    retros((1.70, 1.135, .985)); poignees([(2.29, .975), (3.33, 1.000)]); barres(2.10, 3.98, [.590, .600, .600, .598, .580]); antenne(4.10, 1.580, "toit_noir"); habitacle()

if __name__ == "__main__": sculpteur.fabrique(sys.modules[__name__], sys.argv[1] if len(sys.argv) > 1 else "assets/cars/p5008.glb")
