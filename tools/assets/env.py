"""Environment from an equirectangular HDR image: sky, sun, diffuse harmonics, pre-blurred reflections."""
import sys
import numpy as np
from common import CACHE, OUT, write_raw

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

def build(name, hdr, sky_w=4096, exposure=None, fog=.010, fog_tint=(1, 1, 1), sun_heading=None, sun_scale=1.0, elevation=None, ground=(.20, .15, .10)):
    small = shrink(hdr, 512); D, W = dirs(*small.shape[:2]); lum = small @ [.2126, .7152, .0722]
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
    write_raw(f"env_{name}", None, 0x8C3D, 0x1907, 0x8C3E, [rgb9e5(l) for l in levels])
    write_raw(f"sky_{name}", None, 0x8C3D, 0x1907, 0x8C3E, [rgb9e5(np.minimum(shrink(hdr, sky_w), 60))])
    mid = sum(sh[0]) / 3 + sun.mean() / np.pi * max(s[1], .15)
    exposure = exposure or .42 / mid
    with open(f"{OUT}/env/{name}.txt", "w") as f:
        f.write(f"sun {s[0]:.5f} {s[1]:.5f} {s[2]:.5f}\nsuncolor {sun[0]:.4f} {sun[1]:.4f} {sun[2]:.4f}\nfog {fog_tint[0]} {fog_tint[1]} {fog_tint[2]} {fog}\nexposure {exposure:.4f}\nyaw {-yaw/(2*np.pi):.6f}\nsh " + " ".join(f"{v:.5f}" for c in sh for v in c) + "\n")
    print(name, "soleil", np.round(s, 2), "couleur", np.round(sun, 2), "ambiance", np.round(sh[0], 3), "exposition", round(exposure, 3))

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

if __name__ == "__main__":
    build("dusk", load(f"{CACHE}/ph/hdri/qwantani_sunset.hdr"), 4096, sun_heading=163, elevation=15, fog=.006)
