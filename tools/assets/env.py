"""Environment from an equirectangular HDR image: sky, sun, diffuse harmonics, pre-blurred reflections."""
import sys
import numpy as np
from common import CACHE, OUT, write_raw, write_texture

def rgb9e5(x):
    x = np.clip(x, 0, 65408.0); m = x.max(2); e = np.clip(np.floor(np.log2(np.maximum(m, 1e-9))) + 1 + 15, 0, 31); s = 2.0**(e - 24)
    over = np.round(m / s) >= 512; e = np.where(over, np.minimum(e + 1, 31), e); s = 2.0**(e - 24)
    q = np.clip(np.round(x / s[..., None]), 0, 511).astype(np.uint32)
    return (q[..., 0] | q[..., 1] << 9 | q[..., 2] << 18 | e.astype(np.uint32) << 27)[..., None]

def shrink(x, w):
    while x.shape[1] >= 2 * w: x = (x[0::2, 0::2] + x[1::2, 0::2] + x[0::2, 1::2] + x[1::2, 1::2]) / 4
    return x

def dirs(h, w):
    v, u = np.meshgrid((np.arange(h) + .5) / h * np.pi, ((np.arange(w) + .5) / w - .5) * 2 * np.pi, indexing="ij")
    return np.stack([np.sin(v) * np.sin(u), np.cos(v), -np.sin(v) * np.cos(u)], 2), np.sin(v) * (np.pi / h) * (2 * np.pi / w)

EXPOSURE = .4746   # every environment is scaled to it, so that a lamp keeps the same strength everywhere
SKY_CUT = .54      # the image stops just below the horizon; the shader knows this number

def build(name, hdr, sky_w=4096, level=1.0, tint=(1, 1, 1), lamp=None, fill=1.0, fog=.010, fog_tint=(1, 1, 1), sun_heading=None, sun_scale=1.0, elevation=None, ground=(.20, .15, .10), glow=1.0):
    hdr = hdr * np.asarray(tint, np.float32); small = shrink(hdr, 512); D, W = dirs(*small.shape[:2]); lum = small @ [.2126, .7152, .0722]
    sky = D[..., 1] > 0.0; peak = np.where(sky, lum, 0); i = np.unravel_index(peak.argmax(), peak.shape); s = D[i]
    near = (D @ s > np.cos(np.radians(9))) & sky; ring = (D @ s > np.cos(np.radians(16))) & ~near & sky
    base = np.median(small[ring], 0); sun = ((small[near] - base).clip(0) * W[near][:, None]).sum(0) * sun_scale
    w = (small[near] - base).clip(0).sum(1) * W[near]; s = (D[near] * w[:, None]).sum(0); s /= np.linalg.norm(s)
    amb = small.copy(); amb[near] = np.minimum(amb[near], base * 1.5)   # the sun is a light of its own
    # Below the horizon: bounce from the ground, not the photographer's meadow
    up = (amb * (W * D[..., 1].clip(0))[..., None]).sum(0).sum(0) / np.pi + sun / np.pi * max(s[1], 0); g = up * np.asarray(ground)
    k = np.clip(-D[..., 1] / .06, 0, 1)[..., None]; amb = amb * (1 - k) + g * k
    yaw = 0.0
    if sun_heading is not None:  # turn the sky so that the sun sits at a chosen heading (0 = -Z, 90 = +X)
        yaw = np.radians(sun_heading) - np.arctan2(s[0], -s[2]); c, q = np.cos(yaw), np.sin(yaw)
        # rotation taking heading h to h + yaw
        R = np.array([[c, 0, -q], [0, 1, 0], [q, 0, c]]); s = R @ s
        amb = np.roll(amb, int(round(yaw / (2*np.pi) * amb.shape[1])), 1)
    x, y, z = D[..., 0], D[..., 1], D[..., 2]
    B = [.282095*np.ones_like(x), .488603*y, .488603*z, .488603*x, 1.092548*x*y, 1.092548*y*z, .315392*(3*z*z-1), 1.092548*x*z, .546274*(x*x-y*y)]
    A = [1, 2/3, 2/3, 2/3, .25, .25, .25, .25, .25]; sh = [a * b0 * (amb * (b * W)[..., None]).sum((0, 1)) for a, b, b0 in zip(A, B, [.282095] + [.488603]*3 + [1.092548, 1.092548, .315392, 1.092548, .546274])]
    sun = sun*.6 + sun @ [.2126, .7152, .0722] * np.array([1.12, .98, .72]) * .4   # raised a little, so less red
    if elevation: h = np.hypot(s[0], s[2]); e = np.radians(elevation); s = np.array([s[0]/h*np.cos(e), np.sin(e), s[2]/h*np.cos(e)])  # shorter shadows than at true sunset
    # Reflections: each mip blurred with a wider lobe
    src = shrink(amb, 128); Ds, Ws = dirs(*src.shape[:2]); Ds, Ws, F = Ds.reshape(-1, 3), Ws.reshape(-1), src.reshape(-1, 3); levels = []
    for m in range(6):
        h, w = 128 >> m, 256 >> m
        if m == 0: levels.append(shrink(amb, 256)); continue
        Dd = dirs(h, w)[0].reshape(-1, 3); r = m / 5; p = 2 / max(r**4, 1e-3); out = np.zeros((len(Dd), 3))
        for a in range(0, len(Dd), 1024):
            K = np.clip(Dd[a:a+1024] @ Ds.T, 0, 1)**(p * .5 + 1) * Ws; out[a:a+1024] = K @ F / K.sum(1, keepdims=True)
        levels.append(out.reshape(h, w, 3))
    k = .42 * level / (sum(sh[0]) / 3 + sun.mean() / np.pi * max(s[1], .15)) / EXPOSURE
    write_raw(f"env_{name}", None, 0x8C3D, 0x1907, 0x8C3E, [rgb9e5(l * k) for l in levels])
    x = shrink(hdr, sky_w) * k * EXPOSURE * .8 * glow; x = x[:int(x.shape[0] * SKY_CUT) // 4 * 4]; x = np.clip((x*(2.51*x+.03))/(x*(2.43*x+.59)+.14), 0, 1)
    x = np.where(x < .0031308, x * 12.92, 1.055 * x**(1/2.4) - .055) * 255 + np.random.default_rng(1).uniform(-.5, .5, x.shape)   # dithered: no bands in the gradient
    write_texture(f"sky_{name}", np.clip(np.round(x), 0, 255).astype(np.uint8), srgb=True, block=5, mips=False)
    save(name, s, np.asarray(lamp) if lamp else sun * k, fog_tint, fog, -yaw/(2*np.pi), [c * k * fill for c in sh])
    print(name, "soleil", np.round(s, 2), "couleur", np.round(sun*k, 2), "ambiance", np.round(sh[0]*k, 3))

def save(name, sun, colour, tint, fog, yaw, sh, extra=""):
    with open(f"{OUT}/env/{name}.txt", "w") as f:
        f.write(f"{extra}sun {sun[0]:.5f} {sun[1]:.5f} {sun[2]:.5f}\nsuncolor {colour[0]:.4f} {colour[1]:.4f} {colour[2]:.4f}\nfog {tint[0]} {tint[1]} {tint[2]} {fog}\nexposure {EXPOSURE}\nyaw {yaw:.6f}\nsh " + " ".join(f"{v:.5f}" for c in sh for v in c) + "\n")

def closed(name, up, down, fog):
    """Under ground or indoors: no sky, a weak even light and no sun."""
    D, _ = dirs(64, 128); t = (D[..., 1:2] * .5 + .5); amb = np.asarray(up) * t + np.asarray(down) * (1 - t)
    write_raw(f"env_{name}", None, 0x8C3D, 0x1907, 0x8C3E, [rgb9e5(amb[::1 << m, ::1 << m]) for m in range(6)])
    write_texture(f"sky_{name}", np.zeros((8, 8, 3), np.uint8), srgb=True, block=4, mips=False)
    a, b = (np.asarray(up) + down) / 2, (np.asarray(up) - down) / 2; save(name, (0, 1, 0), (0, 0, 0), (1, 1, 1), fog, 0, [a, b * 2 / 3] + [a * 0] * 7)

def load(p):
    """Radiance RGBE, new-style run lengths."""
    b = open(p, "rb").read(); i = b.index(b"\n\n") + 2; j = b.index(b"\n", i); _, h, _, w = b[i:j].split(); h, w = int(h), int(w); k = j + 1; o = np.zeros((h, 4, w), np.uint8)
    for y in range(h):
        k += 4
        for c in range(4):
            row = bytearray()
            while len(row) < w:
                n = b[k]
                if n > 128: row += b[k+1:k+2] * (n - 128); k += 2
                else: row += b[k+1:k+1+n]; k += 1 + n
            o[y, c] = np.frombuffer(row, np.uint8)
    e = o[:, 3].astype(int); return (o[:, :3].transpose(0, 2, 1) * np.where(e > 0, 2.0**(e - 136), 0)[..., None]).astype(np.float32)

H = lambda n: load(f"{CACHE}/ph/hdri/{n}.hdr")
ALL = {
    "dusk": lambda: build("dusk", H("qwantani_sunset"), sun_heading=163, elevation=15, fog=.006),
    "night": lambda: build("night", H("qwantani_night_puresky"), level=.20, tint=(.80, .95, 1.25), sun_heading=-140, elevation=38, fog=.008, lamp=(.42, .55, .80)),
    "morning": lambda: build("morning", H("qwantani_morning_puresky"), sun_heading=125, elevation=26, fog=.004, level=1.2, fill=1.4, glow=2.4),
    "noon": lambda: build("noon", H("qwantani_noon_puresky"), level=1.45, tint=(1.04, 1, .95), sun_heading=150, elevation=62, fog=.004, fill=2.0, glow=3.4),
    "mist": lambda: build("mist", H("kloofendal_misty_morning_puresky"), level=.85, sun_heading=60, elevation=24, fog=.020, lamp=(.9, .84, .70), fill=.9),
    "mine": lambda: closed("mine", (.19, .175, .165), (.17, .13, .10), .010)}
if __name__ == "__main__":
    for n in sys.argv[1:] or ALL: ALL[n]()
