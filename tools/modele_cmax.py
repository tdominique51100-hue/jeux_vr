#!/usr/bin/env python3
"""Ford C-Max II (2010-2015), finition Titanium, sculpté d'après ses cotes publiées, sans modèle tiers.
    python3 tools/modele_cmax.py assets/cars/cmax2.glb"""
import sys
from sculpteur import *
import sculpteur

ID = "cmax2"
L, W, WB, AV = 4.380, 1.828, 2.648, 0.905
XF, XR, VOIE = AV, AV + WB, 0.780
RW, RA, JANTE, PNEU = 0.3215, 0.356, 0.2032, 0.215      # 215/55 R16

POIGNEES = [(2.17, .905), (3.10, .950)]

# ligne de toit monocorps : capot court et plongeant, pare-brise très avancé
TOP = curve((-.1, .715), (.04, .745), (.10, .792), (.22, .855), (.45, .925), (.7, .985), (.92, 1.032), (1.02, 1.056), (1.10, 1.098), (1.35, 1.248), (1.62, 1.396), (1.88, 1.508), (2.10, 1.568),
            (2.4, 1.605), (2.75, 1.618), (3.2, 1.608), (3.6, 1.580), (3.95, 1.540), (4.15, 1.510), (4.6, 1.43))
AVANT = curve((.1, .20), (.18, .10), (.26, .040), (.36, .010), (.46, 0.0), (.56, .006), (.64, .028), (.71, .062), (.78, .13), (.88, .27), (1.1, .6))
ARRIERE = curve((.1, 4.22), (.24, 4.31), (.36, 4.365), (.50, 4.380), (.60, 4.374), (.68, 4.352), (.76, 4.338), (.92, 4.322), (1.02, 4.296), (1.10, 4.262), (1.30, 4.180), (1.44, 4.118), (1.52, 4.130), (1.7, 4.12))
COTE = curve((.10, .76), (.18, .83), (.23, .868), (.30, .884), (.38, .884), (.48, .882), (.60, .892), (.72, .908), (.82, .914), (.90, .908), (.98, .890), (1.04, .868), (1.12, .840), (1.25, .788), (1.40, .716), (1.50, .650), (1.58, .590), (1.75, .47))
PLAN = curve((-.1, .90), (.2, .925), (.5, .965), (.9, .992), (1.3, 1.0), (3.1, 1.0), (3.6, .992), (4.0, .965), (4.45, .915))
FOND = curve((0, .19), (.35, .165), (.9, .165), (3.6, .165), (4.0, .20), (4.5, .26))

def side_z(x, y):
    z = COTE(y) * PLAN(x)
    for c in (XF, XR):
        r = np.hypot(x - c, y - RW)
        z = z + .016 * bump(r, .28, .395, .010) * (y < .9)
        z = z + .012 * np.exp(-((r - .52) / .10) ** 2) * bump(y, .45, .92, .04)
    porte = bump(x, 1.35, 3.05, .07)
    z = z - .024 * porte * np.exp(-((y - (.44 + .045 * (x - 2.2))) / .075) ** 2)
    # deux arêtes « kinetic » : une basse qui remonte, une à hauteur des poignées
    z = z + .008 * np.exp(-np.abs(y - (.545 + .060 * (x - 2.2))) / .030) * bump(x, 1.40, 3.15, .08)
    z = z + .008 * np.exp(-np.abs(y - (.850 + .048 * (x - 2.2))) / .032) * bump(x, .80, 4.15, .1)
    # cuvettes rondes derrière les poignées
    for px, py in POIGNEES: z = z - .020 * np.exp(-(((x - px) ** 2 + (y - py) ** 2) / .055 ** 2) ** 2)
    return z

def top_y(x, z):
    a = np.abs(z)
    cab = 1 / (1 + np.exp(-(x - 1.18) / .05))
    crown = (1 - cab) * .085 * (a / .85) ** 2.2 + cab * .046 * (a / .60) ** 2.2
    rib = .013 * np.exp(-((a - (.40 + .17 * (x - .2))) / .055) ** 2)
    return TOP(x) - crown + bump(x, .24, 1.0, .05) * rib

def front_x(y, z):
    a = np.abs(z)
    c = .185 * (a / .88) ** 2.5 + .02 * (a / .88) ** 2
    s = .045 * bump(a, -1, .37 + .66 * (.53 - y), .012) * bump(y, .235, .530, .010)      # grande bouche trapézoïdale
    s = s + .035 * bump(a, .60, .765, .010) * bump(y, .27, .43, .012) + .016 * bump(a, -1, .41, .02) * bump(y, .632, .694, .008)
    return AVANT(y) + c + s

def rear_x(y, z):
    a = np.abs(z)
    return ARRIERE(y) - .120 * (a / .88) ** 3.0 - .020 * bump(a, -1, .29, .012) * bump(y, .695, .835, .008)

EMPTY = Polygon()
arch = [Point(c, RW).buffer(RA, 48) for c in (XF, XR)]

def draw_side():
    belt = lambda x: 1.020 + .030 * (x - 1.3)
    haut = smooth([(1.30, belt(1.30) + .012), (1.52, 1.185), (1.78, 1.335), (2.02, 1.428), (2.35, 1.482), (2.75, 1.503), (3.15, 1.494), (3.50, 1.462), (3.72, 1.418)])
    dlo = soft(Polygon(np.r_[[[1.24, belt(1.24)]], haut, [[3.86, 1.335], [3.95, 1.175], [3.90, belt(3.9) + .02]]]), .016)
    glass = dlo.buffer(-.013)
    pil = [poly((2.315, .8), (2.410, .8), (2.375, 1.6), (2.275, 1.6)), poly((3.235, .8), (3.320, .8), (3.255, 1.6), (3.165, 1.6)), line(.042, (1.625, .9), (1.600, 1.6))]
    for p in pil: glass = glass.difference(p)
    av = soft(glass.intersection(box(1, .9, 2.33, 1.7)), .006); ar = soft(glass.intersection(box(2.33, .9, 4.4, 1.7)), .006)
    # Titanium : jonc chromé en bas de vitrage
    chrome = Polygon(np.r_[[(x, belt(x) - .013) for x in np.linspace(1.28, 3.88, 20)], [(x, belt(x) + .002) for x in np.linspace(3.88, 1.28, 20)]])
    bas = unary_union([box(XF, 0, XR, .232), box(4.0, 0, 5, .30)])
    w = .0065
    f_door = smooth([(1.262, 1.02), (1.232, .90), (1.224, .74), (1.232, .52), (1.262, .285)])
    r_door = smooth([(3.352, 1.075), (3.372, .97), (3.345, .86), (3.262, .755), (3.175, .66), (3.115, .54), (3.080, .42), (3.065, .285)])
    joints = unary_union([line(w, *f_door), line(w, (2.362, 1.05), (2.345, .76), (2.335, .285)), line(w, *r_door), line(w, (1.262, .285), (3.065, .285)),
        line(w, (.60, .505), (.52, .575), (.46, .645)), line(w, (3.93, .60), (4.02, .655), (4.5, .672)), Point(3.60, .845).buffer(.078, 24).boundary.buffer(w / 2),
        line(w, *smooth([(.30, .802), (.55, .875), (.85, .950), (1.13, 1.005)]))])
    # optique étirée en amande loin sur l'aile
    phare = soft(poly((.0, .585), (.22, .600), (.44, .690), (.66, .830), (.735, .900), (.60, .876), (.36, .805), (.0, .735)), .010)
    cadre = phare.difference(phare.buffer(-.006)); cligno = soft(poly((.43, .760), (.59, .842), (.65, .868), (.55, .846), (.42, .790)), .006)
    # feux arrière à hauteur de ceinture, qui mordent sur l'aile
    feu = soft(poly((3.985, .835), (4.6, .800), (4.6, 1.015), (4.12, 1.030), (3.93, .960)), .012)
    blanc = soft(poly((4.10, .895), (4.6, .880), (4.6, .918), (4.13, .930)), .006); feu2 = feu.buffer(-.020).difference(blanc.buffer(.012))
    return [("body", box(-1, 0, 6, 3), 0), ("noir_mat", bas, .003), ("joint", joints, -.006), ("noir_brillant", dlo, -.001), ("vitre_avant", av, -.004), ("vitre_sombre", ar, -.004), ("chrome", chrome, .004),
            ("optique", phare, .001), ("noir_brillant", cadre, .002), ("clignotant", cligno, .002), ("tail_sombre", feu, .002), ("tail_lampe", feu2, .0035), ("plaque", blanc, .0035), ("vide", unary_union(arch), 0)]

def draw_front():
    # calandre haute : fente fine cerclée de chrome, deux barrettes de part et d'autre de l'ovale
    haute = soft(mir(poly((0, .628), (.350, .634), (.445, .684), (.425, .702), (0, .696))), .005)
    cadre_h = haute.difference(haute.buffer(-.008)); jonc = soft(mir(poly((.10, .660), (.385, .664), (.402, .675), (.10, .672))), .002)
    # bouche trapézoïdale, bandeau noir laqué en haut, lames en bas, jonc chromé sur les flancs et le bas
    bouche = soft(mir(poly((0, .232), (.545, .236), (.565, .262), (.385, .528), (0, .534))), .014)
    lames = unary_union([box(-.7, y, .7, y + .009) for y in (.262, .290, .318, .346)]).intersection(bouche.buffer(-.012))
    traverse = bouche.buffer(-.016).intersection(box(-1, .372, 1, .7))
    contour = bouche.difference(bouche.buffer(-.012)).intersection(box(-2, 0, 2, .500))
    prise = soft(mir(poly((.545, .392), (.560, .418), (.820, .430), (.815, .296), (.690, .284))), .008)
    anti = mir(Point(.715, .352).buffer(.036, 32)); cercle = mir(Point(.715, .352).buffer(.046, 32))
    # optiques claires : fond chromé, lentille au centre, long triangle qui remonte vers l'aile
    phare = soft(mir(poly((.462, .606), (.60, .572), (.80, .585), (1.0, .610), (1.0, .815), (.80, .770), (.62, .706), (.480, .640))), .010)
    cadre = phare.difference(phare.buffer(-.006)); lens = mir(Point(.700, .650).buffer(.040, 32))
    reflet = mir(unary_union([soft(poly((.520, .612), (.630, .592), (.640, .660), (.560, .640)), .006), soft(poly((.765, .625), (.86, .640), (.86, .735), (.775, .705)), .006)]))
    ov = affinity.scale(Point(0, 0).buffer(1, 48), .078, .031); ov = affinity.translate(ov, 0, .666)
    pl = box(-.26, .385, .26, .495); bleu = unary_union([box(-.26, .385, -.222, .495), box(.222, .385, .26, .495)]); num = text("CM-115-AX", .070, (0, .440))
    capot = line(.006, *smooth([(-.84, .822), (-.6, .738), (-.44, .712), (0, .706), (.44, .712), (.6, .738), (.84, .822)]))
    return [("body", box(-3, 0, 3, 3), 0), ("noir_mat", box(-3, 0, 3, .205), .003), ("joint", capot, -.005), ("noir_brillant", haute, -.004), ("chrome", cadre_h, .005), ("chrome", jonc, .005), ("noir_mat", bouche, -.004), ("noir_brillant", lames, .004), ("noir_brillant", traverse, .001),
            ("chrome", contour, .006), ("noir_brillant", prise, -.004), ("chrome", cercle, .003), ("optique", anti, .005),
            ("optique", phare, .001), ("noir_brillant", cadre, .002), ("chrome", reflet, .003), ("chrome", lens.buffer(.012), .003), ("plaque", lens, .005), ("chrome", ov, .008), ("plaque_bleue", ov.buffer(-.005), .010),
            ("noir_mat", pl, .010), ("plaque", pl.buffer(-.004), .012), ("plaque_bleue", bleu.intersection(pl.buffer(-.004)), .0125), ("joint", num, .014)]

def draw_rear():
    vitre0 = soft(mir(poly((0, 1.055), (.680, 1.080), (.640, 1.24), (.570, 1.398), (0, 1.418))), .03); vitre = vitre0.buffer(-.030)
    stop = box(-.17, 1.440, .17, 1.452)
    feu = soft(mir(poly((.585, .800), (3, .800), (3, 1.015), (.700, 1.030), (.610, .930))), .012)
    blanc = soft(mir(poly((.655, .880), (3, .880), (3, .918), (.670, .918))), .006); feu2 = feu.buffer(-.020).difference(blanc.buffer(.012))
    low = soft(mir(poly((0, 0), (.62, 0), (.66, .30), (.56, .345), (0, .352))), .012).union(box(-3, 0, 3, .22))
    refl = soft(mir(box(.60, .395, .77, .422)), .005); can = Point(.50, .262).buffer(.036, 24)
    pl = box(-.26, .710, .26, .820); bleu = unary_union([box(-.26, .710, -.222, .820), box(.222, .710, .26, .820)]); num = text("CM-115-AX", .070, (0, .765))
    w = .0065
    hay = unary_union([line(w, (.76, 1.08), (.735, 1.03)), line(w, (.63, .800), (.61, .72), (.57, .665)), line(w, (-.76, 1.08), (-.735, 1.03)), line(w, (-.63, .800), (-.61, .72), (-.57, .665)), box(-.57, .662, .57, .6685)])
    ov = affinity.translate(affinity.scale(Point(0, 0).buffer(1, 48), .064, .025), 0, .970)
    jonc = soft(mir(poly((0, .846), (.300, .846), (.290, .862), (0, .864))), .003)
    f = lambda g: affinity.scale(g, -1, 1, origin=(0, 0))
    essuie = unary_union([line(.014, (0, 1.075), (.33, 1.105)), Point(0, 1.075).buffer(.020)])
    return [("body", box(-3, 0, 3, 3), 0), ("noir_mat", low, .003), ("tail_lampe", refl, .003), ("chrome", can, .010), ("joint", can.buffer(-.004), .011), ("joint", hay, -.006), ("noir_brillant", vitre0, -.001), ("vitre_sombre", vitre, -.003), ("tail_lampe", stop, .002),
            ("tail_sombre", feu, .002), ("tail_lampe", feu2, .0035), ("plaque", blanc, .0035), ("chrome", jonc, .005), ("chrome", ov, .008), ("plaque_bleue", ov.buffer(-.005), .010),
            ("chrome", f(text("C-MAX", .034, (.47, .770))), .004), ("chrome", f(text("TDCi", .030, (-.47, .770))), .004), ("chrome", f(text("TITANIUM", .018, (-.47, .735))), .004),
            ("noir_mat", essuie, .012), ("noir_mat", pl, .006), ("plaque", pl.buffer(-.004), .008), ("plaque_bleue", bleu.intersection(pl.buffer(-.004)), .0085), ("joint", f(num), .010)]

def draw_top():
    def sy(p): p = np.array(p); return Polygon(np.r_[p, (p * [1, -1])[::-1]])
    pb0 = soft(sy(np.r_[smooth([(1.065, .0), (1.080, .35), (1.130, .60), (1.195, .735)]), smooth([(1.46, .675), (1.74, .590), (1.90, .530)]), smooth([(1.955, .36), (1.975, .18), (1.98, 0.)])]), .02)
    pb = pb0.buffer(-.022); w = .0065
    capot = unary_union([line(w, *smooth([(.945, 0.), (.96, s * .40), (1.00, s * .62), (1.07, s * .78)])) for s in (1, -1)])
    grille = unary_union([Polygon(np.r_[smooth([(.955, 0.), (.97, s * .40), (1.01, s * .62), (1.08, s * .78)]), smooth([(1.075, 0.), (1.090, s * .35), (1.140, s * .60), (1.20, s * .74)])[::-1]]).buffer(0) for s in (1, -1)])
    raies = unary_union([line(.012, *smooth([(1.96, s * .525), (2.4, s * .550), (3.0, s * .548), (3.6, s * .530), (4.05, s * .500)])) for s in (1, -1)])
    # balais opposés, comme sur la vraie
    essuie = unary_union([line(.014, (1.115, s * .60), (1.20, s * .04)) for s in (1, -1)])
    capteur = soft(poly((1.78, -.07), (1.98, -.06), (1.98, .06), (1.78, .07)), .01)
    return [("body", box(-2, -3, 7, 3), 0), ("noir_mat", grille, -.004), ("joint", capot, -.006), ("joint", raies, -.004), ("noir_brillant", pb0, -.001), ("vitre_avant", pb, -.003), ("noir_brillant", capteur, -.001), ("noir_mat", essuie, .014)]

def jante(R):
    """Seize pouces, cinq branches dédoublées, alliage clair uni."""
    dish = lambda r: .060 + .030 * np.clip((r - .035) / .175, 0, 1.1) ** 1.2
    g = [Point(0, 0).buffer(.056, 32)]
    for i in range(5):
        for s in (1, -1):
            g.append(affinity.rotate(Polygon([(.030, s * -.002), (.085, s * .004), (R + .003, s * .024), (R + .003, s * .050), (.090, s * .029), (.035, s * .032)]), 72 * i + 90, origin=(0, 0)))
    return dish, None, unary_union(g).intersection(Point(0, 0).buffer(R, 64))

def details():
    retros((1.46, 1.055, .965), (.072, .068, .100)); poignees(POIGNEES)
    rbox("Caisse", "noir_mat", (3.80, 1.572, 0), (.055, .022, .034), .010); rbox("Caisse", "noir_mat", (3.865, 1.665, 0), (.007, .20, .007), .003, -.62)
    habitacle(-.13, .015, 2.82, 2.70, (1.96, 4.05), (1.27, 3.95), 1.0, False)
    # tablette de coffre
    rbox("Caisse", "interieur", (3.70, .96, 0), (.62, .02, 1.16), .008)

if __name__ == "__main__": sculpteur.fabrique(sys.modules[__name__], sys.argv[1] if len(sys.argv) > 1 else "assets/cars/cmax2.glb")
