"""Weapons and small props, modelled from dimensions. Barrel along -Z, grip near the origin."""
import numpy as np
from common import Geo, rot, write_mesh

def arc(cz, cy, r, a0, a1, n=8, ry=None): return [(cz + r*np.cos(np.radians(a)), cy + (ry or r)*np.sin(np.radians(a))) for a in np.linspace(a0, a1, n)]

def spline(P, k=4):
    """Catmull-Rom through the points, so that hand-placed controls give round shapes."""
    P = np.asarray(P, float); Q = np.concatenate([[2*P[0]-P[1]], P, [2*P[-1]-P[-2]]]); out = []
    for i in range(len(P) - 1):
        a, b, c, d = Q[i:i+4]
        for t in np.arange(k) / k: out.append(.5*((2*b) + (c-a)*t + (2*a-5*b+4*c-d)*t*t + (3*b-a-3*c+d)*t**3))
    return np.array(out + [P[-1]])

def loft(g, mat, secs, n=20, power=2.4, uvscale=1.0):
    """secs: (centre xyz, half width x, half height, tilt degrees about x) – superellipse cross-sections."""
    th = np.arange(n) / n * 2*np.pi; P = []
    secs = [((a[0], a[1], a[2]), a[3], a[4], a[5]) for a in spline([(*c, hx, hy, t) for c, hx, hy, t in secs], 3)]
    for c, hx, hy, tilt in secs:
        cx = np.sign(np.cos(th)) * np.abs(np.cos(th))**(2/power) * hx; cy = np.sign(np.sin(th)) * np.abs(np.sin(th))**(2/power) * hy
        P.append(np.stack([cx, cy, 0*cx], 1) @ rot("x", tilt).T + np.asarray(c))
    P = [np.repeat(P[0].mean(0)[None], n, 0)] + P + [np.repeat(P[-1].mean(0)[None], n, 0)]
    P = np.array(P); d = P[-1].mean(0) - P[0].mean(0); L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P.mean(1), axis=0), axis=1))])
    # grain runs along the length
    g.grid(mat, P, closed_u=True, flip=True, uv=lambda j, i: (L[j]*uvscale*3, i / n * 0.25 * uvscale*3))

def tube(g, mat, path, r, n=8):
    path = spline(path); P = []; D = np.abs(np.gradient(path, axis=0)); D /= np.linalg.norm(D, axis=1, keepdims=True); k = 0 if D[:, 0].max() < .9 else int(D.max(0).argmin())   # reference axis never along the path
    for i, p in enumerate(path):
        d = path[min(i+1, len(path)-1)] - path[max(i-1, 0)]; d /= np.linalg.norm(d); x = np.eye(3)[k]; y = np.cross(d, x); y /= np.linalg.norm(y); x = np.cross(y, d)
        th = np.arange(n)/n*2*np.pi; P.append(p + r*(np.cos(th)[:, None]*x + np.sin(th)[:, None]*y))
    P = [np.repeat(path[0][None], n, 0)] + P + [np.repeat(path[-1][None], n, 0)]
    g.grid(mat, np.array(P), closed_u=True, flip=True)

def revolver():
    g = Geo(); by = 0.062   # bore height
    # Barrel with a crowned muzzle and a dark bore
    g.lathe("gun_steel", [(-0.066, .0095), (-0.236, .0082), (-0.2385, .0074), (-0.2385, .0058)], "z", (0, by, 0), 24)
    g.lathe("gun_black", [(-0.2385, .0058), (-0.200, .0056), (-0.200, 0.0001)], "z", (0, by, 0), 16)
    g.lathe("gun_steel", [(-0.070, .0046), (-0.196, .0046), (-0.199, .003), (-0.199, .0001)], "z", (0.0062, by - .0125, 0), 14)   # ejector housing
    g.extrude("gun_steel", [(-.236, by+.007), (-.214, by+.007), (-.219, by+.0155), (-.230, by+.0165)], .0022, .0004)            # front sight
    # Fluted cylinder
    fl = lambda t, a, r: r - (.0042 * max(0, np.cos(6*t))**3 if a < -.0325 else 0)
    g.lathe("gun_steel", [(-.0655, .0001), (-.0655, .0185), (-.0640, .0205), (-.0400, .0207), (-.0330, .0207), (-.0322, .0207), (-.0265, .0207), (-.0255, .0198), (-.0255, .0001)], "z", (0, by - .0085, 0), 60, fl)
    for k in range(6):
        a = np.radians(60*k + 30); c = np.array([.0128*np.cos(a), by - .0085 + .0128*np.sin(a), 0])
        g.lathe("gun_brass", [(-.0255, .0062), (-.0238, .0062), (-.0234, .0052), (-.0234, .0001)], "z", c, 12)
        g.lathe("gun_black", [(-.0655, .0001), (-.0656, .0050)], "z", c, 10)
    # Frame: window for the cylinder left open
    g.extrude("gun_case", [(-.0755, by+.0125), (-.030, by+.0155), (-.012, by+.0155), (-.0095, by+.010), (-.0675, by+.0125), (-.0675, by-.0305), (-.0215, by-.0305), (-.0215, by+.010), (-.0095, by+.010), (.004, by-.002), (.010, by-.016), (.008, by-.034), (-.004, by-.046), (-.030, by-.0405), (-.070, by-.038), (-.0755, by-.030)], .0165, .0018)
    g.extrude("gun_steel", [(-.005, by+.004), (.004, by+.012), (.016, by+.021), (.027, by+.0225), (.0245, by+.0165), (.014, by+.010), (.008, by-.002), (.0, by-.010)], .0078, .0016)  # hammer
    # Trigger guard and trigger
    tube(g, "gun_brass", [(0, y, z) for z, y in [(-.058, by-.037), (-.057, by-.050), (-.050, by-.0615), (-.037, by-.066), (-.023, by-.062), (-.014, by-.050), (-.011, by-.040)]], .0036, 10)
    tube(g, "gun_steel", [(0, y, z) for z, y in [(-.034, by-.034), (-.0365, by-.046), (-.0335, by-.055)]], .0026, 8)
    # Grip: brass strap core, walnut scales swelling to the butt
    S = [((0, by-.030, .000), .0095, .0165, 62), ((0, by-.044, .008), .0118, .0170, 58), ((0, by-.060, .017), .0140, .0178, 56), ((0, by-.080, .026), .0152, .0188, 60), ((0, by-.100, .035), .0165, .0212, 66), ((0, by-.113, .042), .0168, .0235, 72), ((0, by-.119, .045), .0140, .0210, 74)]
    loft(g, "gun_walnut", S, 28, 2.6)
    loft(g, "gun_brass", [((c[0], c[1]-.0005, c[2]), .0042, hy + .0016, t) for c, hx, hy, t in S], 20, 5)
    g.lathe("gun_steel", [(-.0162, .0001), (-.0162, .0032), (-.0150, .0036)], "x", (0, by-.085, .028), 12); g.lathe("gun_steel", [(.0150, .0036), (.0162, .0032), (.0162, .0001)], "x", (0, by-.085, .028), 12)
    return g

def longgun(pump):
    g = Geo(); by = .058
    if pump:
        g.lathe("gun_steel", [(-.10, .0128), (-.16, .0118), (-.70, .0106), (-.7015, .0093)], "z", (0, by, 0), 26); g.lathe("gun_black", [(-.7015, .0093), (-.66, .0091), (-.66, .0001)], "z", (0, by, 0), 16)
        g.lathe("gun_steel", [(-.10, .0125), (-.555, .0125), (-.560, .0105), (-.572, .0105), (-.572, .0001)], "z", (0, by-.0268, 0), 22)
        g.extrude("gun_steel", [(-.548, by+.012), (-.560, by+.012), (-.560, by-.040), (-.548, by-.040)], .012, .002); g.lathe("gun_brass", [(0, .0024), (.0030, .0024), (.0042, .0001)], "y", (0, by+.0105, -.692), 10)
        g.lathe("gun_walnut", [(-.250, .0150)] + [(z + d, r) for z in np.arange(-.258, -.425, -.0092) for d, r in ((0, .0205), (-.0046, .0205), (-.0056, .0188), (-.0086, .0188))] + [(-.430, .0160)], "z", (0, by-.0268, 0), 24)
        g.extrude("gun_steel", [(-.105, by+.0150), (.030, by+.0150), (.048, by+.003), (.062, by-.018), (.055, by-.046), (-.090, by-.046), (-.105, by-.040)], .0300, .004)
        g.box("gun_black", (.0151, by-.002, -.045), (.0012, .015, .062))
        g.extrude("gun_steel", [(.040, by+.004), (.050, by+.020), (.064, by+.026), (.062, by+.018), (.054, by+.006), (.050, by-.006)], .009, .0018)
        tg = [(-.032, by-.044), (-.030, by-.062), (-.018, by-.073), (.004, by-.074), (.020, by-.064), (.026, by-.046)]
    else:
        # Octagonal barrel, tube magazine, brass receiver of the 1873 pattern
        th = np.radians(np.arange(8)*45 + 22.5); ring = lambda z, r: np.stack([r*np.cos(th), by + r*np.sin(th), np.full(8, z)], 1)
        a, b = ring(-.115, .0122), ring(-.690, .0108)
        for i in range(8): k = (i+1) % 8; g.tris("gun_steel", [[a[i], a[k], b[k]], [a[i], b[k], b[i]]] if True else []); g.tris("gun_steel", [[b[i], b[k], (0, by, -.690)]])
        g.lathe("gun_black", [(-.6905, .0056), (-.6906, .0001)], "z", (0, by, 0), 14)
        g.lathe("gun_steel", [(-.110, .0088), (-.655, .0088), (-.660, .0070), (-.660, .0001)], "z", (0, by-.0212, 0), 18)
        g.extrude("gun_steel", [(-.640, by+.010), (-.652, by+.010), (-.652, by-.031), (-.640, by-.031)], .0135, .002)
        g.extrude("gun_steel", [(-.662, by+.010), (-.686, by+.010), (-.682, by+.021), (-.670, by+.021)], .0024, .0005); g.extrude("gun_steel", [(-.200, by+.011), (-.250, by+.011), (-.236, by+.018), (-.206, by+.021)], .010, .001)
        loft(g, "gun_walnut", [((0, by-.0165, -.118), .0165, .0205, 0), ((0, by-.017, -.20), .0172, .0212, 0), ((0, by-.017, -.30), .0162, .0200, 0), ((0, by-.0165, -.335), .0148, .0185, 0)], 26, 3); g.extrude("gun_brass", [(-.334, by+.004), (-.346, by+.004), (-.346, by-.035), (-.334, by-.035)], .0315, .003)
        g.extrude("gun_brass", [(-.120, by+.0145), (.012, by+.0145), (.030, by+.006), (.052, by-.010), (.052, by-.040), (-.112, by-.044), (-.120, by-.036)], .0290, .0028)
        g.box("gun_case", (.0148, by-.012, -.045), (.0010, .030, .085)); g.box("gun_steel", (.0152, by-.020, -.072), (.0012, .012, .026)); g.extrude("gun_steel", [(-.060, by+.0135), (.010, by+.0135), (.010, by+.0185), (-.060, by+.0185)], .013, .0015)
        g.extrude("gun_steel", [(.020, by+.004), (.030, by+.022), (.046, by+.030), (.044, by+.021), (.034, by+.008), (.032, by-.004)], .008, .0016)
        tg = [(-.052, by-.043), (-.050, by-.060), (-.038, by-.068), (-.020, by-.064), (-.010, by-.052)]
        tube(g, "gun_steel", [(0, y, z) for z, y in [(-.010, by-.050), (.004, by-.058), (.014, by-.074), (.040, by-.094), (.075, by-.104), (.098, by-.096), (.094, by-.078), (.066, by-.064), (.036, by-.050)]], .0042, 10)
    tube(g, "gun_steel", [(0, y, z) for z, y in tg], .0036, 10); z0 = tg[2][0] + .010
    tube(g, "gun_steel", [(0, y, z) for z, y in [(z0, by-.042), (z0-.003, by-.053), (z0+.001, by-.062)]], .0024, 8)
    loft(g, "gun_walnut", [((0, by-.022, .036), .0145, .0215, 8), ((0, by-.030, .070), .0148, .0190, 16), ((0, by-.040, .110), .0165, .0215, 14), ((0, by-.052, .170), .0190, .0330, 8), ((0, by-.062, .250), .0200, .0460, 4), ((0, by-.070, .325), .0198, .0580, 1), ((0, by-.071, .345), .0195, .0600, 0)], 30, 2.5)
    g.extrude("gun_steel" if pump else "gun_brass", [(.345, by-.0125), (.350, by-.012), (.3515, by-.130), (.345, by-.130)], .038, .002)
    return g

def bottle():
    g = Geo()
    g.lathe("glass", [(0, .0001), (0.001, .031), (.004, .034), (.135, .034), (.155, .030), (.178, .0165), (.190, .0135), (.232, .0128), (.232, .0155), (.242, .0155), (.243, .010)], "y", n=24)
    g.lathe("cork", [(.240, .0095), (.256, .0105), (.257, .0001)], "y", n=12); g.lathe("label", [(.045, .0344), (.112, .0344)], "y", n=24)
    return g

if __name__ == "__main__":
    for n, g in (("revolver", revolver()), ("carbine", longgun(False)), ("shotgun", longgun(True)), ("bottle", bottle())):
        g.smooth(38); g.bake_ao(24, .05, False, .8, .35); write_mesh(n, g)
