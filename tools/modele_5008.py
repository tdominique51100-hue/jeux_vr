#!/usr/bin/env python3
"""Peugeot 5008 II restylé (2020-2024), finition Allure, sculpté d'après ses cotes publiées, sans modèle tiers.
    python3 tools/modele_5008.py assets/cars/p5008.glb"""
import sys
from sculpteur import *
import sculpteur

ID = "p5008"
L, W, WB, AV = 4.641, 1.844, 2.84, 0.924
XF, XR, VOIE = AV, AV + WB, 0.795
RW, RA, JANTE, PNEU = 0.3525, 0.392, 0.2286, 0.225      # 225/55 R18

TOP = curve((-.1, .955), (.04, .965), (.10, 1.000), (.22, 1.030), (.5, 1.062), (.8, 1.087), (1.05, 1.106), (1.17, 1.120), (1.24, 1.150), (1.5, 1.302), (1.75, 1.440), (1.95, 1.527), (2.12, 1.577),
            (2.4, 1.611), (2.8, 1.625), (3.3, 1.622), (3.8, 1.607), (4.2, 1.583), (4.42, 1.560), (4.8, 1.50))
AVANT = curve((.1, .16), (.22, .10), (.32, .035), (.42, .008), (.52, 0.0), (.66, .004), (.80, .014), (.90, .030), (.97, .060), (1.05, .17), (1.2, .5))
ARRIERE = curve((.1, 4.44), (.25, 4.53), (.36, 4.605), (.50, 4.638), (.62, 4.641), (.70, 4.622), (.76, 4.600), (.92, 4.598), (1.03, 4.592), (1.09, 4.565), (1.30, 4.500), (1.47, 4.440), (1.56, 4.455), (1.7, 4.45))
COTE = curve((.10, .74), (.19, .82), (.24, .872), (.30, .893), (.37, .896), (.46, .888), (.58, .893), (.70, .908), (.80, .918), (.88, .919), (.95, .910), (1.02, .897), (1.075, .880), (1.12, .860), (1.25, .813), (1.40, .752), (1.52, .690), (1.60, .640), (1.75, .52))
PLAN = curve((-.1, .95), (.3, .966), (.7, .992), (1.2, 1.0), (3.4, 1.0), (3.9, .994), (4.3, .972), (4.7, .940))
FOND = curve((0, .20), (.35, .185), (.9, .185), (3.8, .185), (4.3, .22), (4.7, .27))

def side_z(x, y):
    z = COTE(y) * PLAN(x)
    for c in (XF, XR):
        r = np.hypot(x - c, y - RW)
        z = z + .020 * bump(r, .30, .462, .010) * (y < .95)
        z = z + .014 * np.exp(-((r - .56) / .10) ** 2) * bump(y, .5, .98, .04)       # aile qui gonfle au-dessus du passage
    # creux de porte et arête qui remonte vers l'arrière
    door = bump(x, 1.45, 3.25, .06)
    z = z - .020 * door * np.exp(-((y - (.50 + .03 * (x - 2.4))) / .085) ** 2)
    ar = .845 + .030 * (x - 2.3)
    z = z + .007 * np.exp(-np.abs(y - ar) / .035) * bump(x, 1.0, 4.35, .1)
    return z

def top_y(x, z):
    a = np.abs(z)
    cab = 1 / (1 + np.exp(-(x - 1.30) / .05))
    crown = (1 - cab) * .050 * (a / .85) ** 2.4 + cab * .038 * (a / .62) ** 2.2
    # nervures du capot
    hood = bump(x, .22, 1.10, .05)
    rib = .011 * np.exp(-((a - (.60 + .06 * (x - .2))) / .055) ** 2) - .008 * np.exp(-((a - .30) / .13) ** 2)
    return TOP(x) - crown + hood * rib

def front_x(y, z):
    a = np.abs(z)
    c = .100 * (a / .88) ** 3.2 + .02 * (a / .88) ** 2
    # calandre légèrement en retrait, écopes latérales creusées
    s = .020 * bump(a, -1, .50 + .10 * (y - .5), .012) * bump(y, .47, .86, .010)
    s = s + .030 * bump(a, .60, .74, .010) * bump(y, .36, .60, .012) + .035 * bump(a, -1, .60, .015) * bump(y, .285, .415, .010)
    return AVANT(y) + c + s

def rear_x(y, z):
    a = np.abs(z)
    c = .105 * (a / .88) ** 3.2
    s = .022 * bump(a, -1, .29, .012) * bump(y, .735, .875, .008)                     # logement de plaque
    s = s + .012 * bump(a, -1, .78, .02) * bump(y, .925, 1.045, .008)
    return ARRIERE(y) - c - s

EMPTY = Polygon()
arch = [Point(c, RW).buffer(RA, 48) for c in (XF, XR)]
ring = [Point(c, RW).buffer(RA + .070, 48) for c in (XF, XR)]

def draw_side():
    belt = lambda x: 1.088 + .010 * (x - 1.4)
    dlo = Polygon(np.r_[[[1.44, belt(1.44)]], smooth([(1.44, belt(1.44) + .012), (1.68, 1.245), (1.92, 1.385), (2.12, 1.462), (2.40, 1.505), (2.80, 1.522), (3.30, 1.520), (3.75, 1.500), (4.02, 1.468)]), [[4.10, 1.40], [4.215, 1.135], [4.20, belt(4.2)]]])
    dlo = soft(dlo, .018)
    pil = [poly((2.405, .9), (2.50, .9), (2.475, 1.6), (2.375, 1.6)), poly((3.345, .9), (3.435, .9), (3.40, 1.6), (3.305, 1.6))]
    tri = poly((1.40, 1.0), (1.63, 1.0), (1.63, 1.30), (1.40, 1.30))
    glass = dlo.buffer(-.014)
    for p in pil + [line(.022, (1.655, 1.0), (1.655, 1.5))]: glass = glass.difference(p)
    front_glass = soft(glass.intersection(box(1, 1, 2.42, 1.7)), .006); rear_glass = soft(glass.intersection(box(2.42, 1, 4.5, 1.7)), .006)
    chrome = dlo.buffer(.013).difference(dlo).intersection(unary_union([box(1.75, 1.33, 4.6, 1.7), box(4.0, 1.0, 4.6, 1.7)]))
    low = poly((.0, .0), (4.7, .0), (4.7, .42), (4.25, .42), (4.2, .345), (.55, .345), (.45, .40), (.0, .40))
    sill = box(XF, 0, XR, .365)
    clad = unary_union(ring + [low, sill])
    inlay = soft(line(.022, (1.45, .398), (3.24, .398)), .005)
    w = .0065
    f_door = smooth([(1.395, 1.09), (1.372, .98), (1.362, .80), (1.366, .60), (1.385, .366)])
    r_door = smooth([(3.505, 1.10), (3.515, 1.00), (3.485, .90), (3.415, .815), (3.33, .72), (3.27, .60), (3.235, .47), (3.215, .366)])
    joints = unary_union([line(w, *f_door), line(w, (2.462, 1.10), (2.452, .80), (2.448, .366)), line(w, *r_door), line(w, (1.386, .366), (3.215, .366)),
        line(w, (.555, .66), (.47, .74), (.40, .845)), line(w, (4.27, .42), (4.30, .60), (4.345, .72), (4.7, .72)),
        box(3.76, .80, 3.93, .955).buffer(.012).boundary.buffer(w / 2)])
    # découpe du capot sur le flanc d'aile
    joints = joints.union(line(w, *smooth([(.05, .950), (.30, .966), (.60, 1.000), (.95, 1.032), (1.30, 1.062)])))
    # optique qui file sur l'aile
    phare = soft(poly((.0, .825), (.20, .833), (.40, .868), (.56, .938), (.40, .940), (.20, .925), (.0, .912)), .008)
    led = poly((.0, .914), (.20, .914), (.40, .930), (.40, .937), (.20, .925), (.0, .925))
    feu = soft(poly((4.36, .925), (4.8, .925), (4.8, 1.045), (4.40, 1.050), (4.30, 1.030)), .008)
    griffe = unary_union([poly((x, .940), (x + .020, .940), (x + .050, 1.034), (x + .030, 1.034)) for x in (4.385, 4.445, 4.505)])
    return [("body", box(-1, 0, 6, 3), 0), ("noir_mat", clad, .004), ("alu", inlay, .007), ("joint", joints, -.006), ("noir_brillant", dlo, -.001), ("vitre_avant", front_glass, -.004), ("vitre_sombre", rear_glass, -.004),
            ("chrome", chrome, .004), ("phare", phare, .002), ("led", led, .004), ("tail_sombre", feu, .002), ("tail_lampe", griffe, .004), ("vide", unary_union(arch), 0)]

def draw_front():
    grille = soft(mir(poly((0, .475), (.44, .475), (.52, .56), (.575, .72), (.535, .825), (.33, .858), (0, .866))), .012)
    # calandre sans cadre : barrettes teinte caisse et chromées qui s'effacent vers les bords
    bars = []; chro = []
    for i in range(11):
        y = .492 + i * .0345
        for j in range(-9, 10):
            z = j * .062 + (.031 if i % 2 else 0); f = max(0, 1 - abs(z) / .60)
            s = .010 + .016 * f; h = .0045 + .0055 * f
            q = poly((z - s, y), (z, y - h), (z + s, y), (z, y + h))
            (chro if f > .30 else bars).append(q)
    chro = unary_union(chro).intersection(grille.buffer(-.01)); bars = unary_union(bars).intersection(grille.buffer(-.008))
    phare = soft(mir(poly((.500, .845), (.57, .818), (.72, .820), (.95, .825), (.95, .912), (.72, .916), (.52, .898))), .010)
    led = mir(poly((.52, .888), (.72, .905), (.95, .914), (.95, .925), (.72, .917), (.52, .899)))
    lens = mir(unary_union([Point(z, .862).buffer(.020, 24) for z in (.585, .645, .705)]))
    lensr = lens.buffer(.006)
    croc = soft(mir(poly((.745, .822), (.770, .822), (.752, .545), (.735, .520), (.728, .545))), .004)
    ail = mir(unary_union([poly((.555 + k * .012, .742 - k * .032), (.700, .742 - k * .032), (.700, .748 - k * .032), (.552 + k * .012, .748 - k * .032)) for k in range(4)]))
    bas = soft(mir(poly((0, .285), (.60, .285), (.64, .34), (.60, .415), (0, .425))), .012)
    lames = unary_union([box(-.58, y, .58, y + .006) for y in (.312, .336, .360, .384)])
    prise = soft(mir(poly((.635, .43), (.725, .43), (.722, .60), (.690, .60))), .010)
    low = box(-2, 0, 2, .285); ski = soft(mir(poly((0, .225), (.40, .225), (.43, .262), (0, .270))), .006)
    pl = box(-.26, .428, .26, .538); pb = pl.boundary.buffer(.004)
    bleu = unary_union([box(-.26, .428, -.222, .538), box(.222, .428, .26, .538)])
    num = text("GX-208-VB", .070, (0, .483))
    ecu = Polygon([(-.050, .750), (-.054, .712), (-.040, .668), (0, .640), (.040, .668), (.054, .712), (.050, .750), (0, .760)])
    joints = unary_union([line(.006, *smooth([(-.86, .948), (-.6, .936), (-.35, .912), (0, .902), (.35, .912), (.6, .936), (.86, .948)]))])
    return [("body", box(-3, 0, 3, 3), 0), ("noir_mat", low, .003), ("alu", ski, .008), ("noir_brillant", grille, -.004), ("body", bars, .003), ("chrome", chro, .004), ("noir_brillant", bas, -.004), ("noir_mat", lames, .002),
            ("noir_brillant", prise, -.004), ("joint", joints, -.005), ("phare", phare, .001), ("chrome", lensr, .002), ("led", lens, .004), ("led", led, .004), ("led", croc, .003),
            ("noir_brillant", ecu.buffer(.006), .008), ("chrome", ecu.difference(ecu.buffer(-.007)), .011), ("noir_mat", pb.union(pl), .012), ("plaque", pl.buffer(-.004), .014), ("plaque_bleue", bleu.intersection(pl.buffer(-.004)), .0145), ("joint", num, .016)]

def draw_rear():
    vitre0 = soft(mir(poly((0, 1.115), (.70, 1.125), (.665, 1.28), (.605, 1.440), (0, 1.462))), .03)
    vitre = vitre0.buffer(-.030)
    spoil = box(-2, 1.478, 2, 3)
    bande = box(-3, .925, 3, 1.045)
    feu = mir(box(.50, .925, 3, 1.045))
    gr = mir(unary_union([poly((z, .940), (z + .022, .940), (z + .052, 1.034), (z + .030, 1.034)) for z in (.545, .625, .705)]))
    stop = box(-.20, 1.500, .20, 1.514)
    low = mir(poly((0, 0), (3, 0), (3, .42), (.80, .42), (.72, .50), (.56, .545), (0, .545)))
    ski = soft(mir(poly((0, .275), (.42, .275), (.45, .325), (0, .325))), .008)
    can = soft(mir(poly((.50, .330), (.72, .330), (.745, .385), (.51, .385))), .010)
    refl = soft(mir(box(.60, .455, .74, .485)), .005)
    pl = box(-.26, .752, .26, .862); bleu = unary_union([box(-.26, .752, -.222, .862), box(.222, .752, .26, .862)])
    num = text("GX-208-VB", .070, (0, .807))
    w = .0065
    hay = unary_union([line(w, (.79, 1.10), (.775, .92), (.755, .80), (.72, .725), (.66, .70)), line(w, (-.79, 1.10), (-.775, .92), (-.755, .80), (-.72, .725), (-.66, .70)), box(-.66, .697, .66, .7035)])
    peu = text("PEUGEOT", .030, (0, .985)); num5 = text("5008", .040, (.50, .885)); hdi = text("BlueHDi", .026, (-.52, .885))
    # vue de l'arrière : z croît vers la gauche de la voiture, donc le texte se lit à l'envers sans ce miroir
    f = lambda g: affinity.scale(g, -1, 1, origin=(0, 0))
    essuie = unary_union([line(.014, (0, 1.135), (.34, 1.160)), Point(0, 1.135).buffer(.022)])
    return [("body", box(-3, 0, 3, 3), 0), ("noir_mat", low, .003), ("alu", ski, .008), ("noir_brillant", can.buffer(.0), .001), ("chrome", can.difference(can.buffer(-.012)), .006), ("tail_lampe", refl, .003), ("joint", hay, -.006),
            ("noir_brillant", vitre0, -.001), ("vitre_sombre", vitre, -.003), ("tail_lampe", stop, .002), ("noir_brillant", bande, -.001), ("tail_sombre", feu, .002), ("tail_lampe", gr, .004), ("chrome", f(peu), .004), ("chrome", f(num5), .004), ("chrome", f(hdi), .003),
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
    return [("body", box(-2, -3, 7, 3), 0), ("noir_mat", grille, -.004), ("joint", capot, -.006), ("joint", raies, -.004), ("noir_brillant", pb0, -.001), ("vitre_avant", pb, -.003), ("noir_brillant", capteur, -.001), ("noir_mat", essuie, .014)]


def jante(R):
    """Cinq doubles branches bicolores, 18 pouces."""
    k = R / .2205
    dish = lambda r: .066 + .034 * np.clip((r - .035) / .185, 0, 1.1) ** 1.3
    faces, full = [], [Point(0, 0).buffer(.052, 32)]
    for i in range(5):
        for s in (1, -1):
            sp = Polygon([(.030, s * .004), (.060, s * .006), (.140, s * .026), (.224 * k, s * .062), (.224 * k, s * .098), (.150, s * .060), (.070, s * .034), (.035, s * .028)])
            full.append(affinity.rotate(sp, 72 * i + 90, origin=(0, 0)))
            fa = Polygon([(.056, s * .013), (.140, s * .034), (.219 * k, s * .070), (.219 * k, s * .091), (.150, s * .054), (.066, s * .027)])
            faces.append(affinity.rotate(fa, 72 * i + 90, origin=(0, 0)))
    return dish, unary_union(full).intersection(Point(0, 0).buffer(R, 64)), unary_union(faces)

def details():
    retros(); poignees([(2.27, .955), (3.24, .975)]); barres(2.06, 4.24, [.560, .578, .578, .575, .545]); antenne(4.05, 1.585); habitacle()

if __name__ == "__main__": sculpteur.fabrique(sys.modules[__name__], sys.argv[1] if len(sys.argv) > 1 else "assets/cars/p5008.glb")
