"""Poly Haven sources turned into the game's compressed textures."""
import sys
import numpy as np
from concurrent.futures import ProcessPoolExecutor
from PIL import Image
from scipy.ndimage import gaussian_filter
from common import CACHE, write_texture
SRC = f"{CACHE}/ph/tex"
def load(n, k, s=1024): return np.asarray(Image.open(f"{SRC}/{n}_{k}.jpg").convert("RGB").resize((s, s), Image.LANCZOS)).astype(np.float32) / 255
def out(n, x, **k): write_texture(n, np.round(np.clip(x, 0, 1) * 255).astype(np.uint8), **k)
def turn(x): return np.rot90(x).copy()
def turn_n(x): y = turn(x); r = y.copy(); r[..., 0], r[..., 1] = 1 - y[..., 1], y[..., 0]; return r   # quarter turn counter-clockwise, vectors too
def grey(x, keep=.0, level=.72, contrast=1.0):
    """Tint-neutral version: the material's colour does the rest."""
    l = x**2.2; m = l.mean((0, 1)); g = (l @ [.3, .5, .2])[..., None] / (m @ [.3, .5, .2]); return np.clip((g**contrast * (1 - keep) + l / m * keep) * level, 0, 1)**(1/2.2)
def plain(n, rot=False, dif=True):
    for k, b in (("dif", 6), ("nor", 6), ("arm", 8)):
        if k == "dif" and not dif: continue
        x = load(n, k); x = (turn_n if k == "nor" else turn)(x) if rot else x; out(f"{n}_{k}", x, srgb=k == "dif", block=b, normal=k == "nor")
def job(n):
    if n == "folds":  # weave plus creases, 33 cm per tile on clothes
        rng = np.random.default_rng(9); f = lambda s, a=1: (lambda q: q / q.std())(gaussian_filter(rng.standard_normal((1024, 1024)), (s*a, s), mode="wrap"))
        from scipy.ndimage import map_coordinates
        y, x = np.mgrid[0:1024, 0:1024].astype(float); wx, wy = f(90)*38, f(90)*38; h = 0
        for s, a, k in ((34, 2.2, 26), (15, 2.6, 8)): r = 1 - np.minimum(np.abs(f(s, a)), 1.6)/1.6; h = h + k * r**2.2
        h = gaussian_filter(map_coordinates(h, [y + wy, x + wx], order=1, mode="wrap"), 2.2, mode="wrap"); gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0))/2; gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1))/2
        b = load("cloth", "nor")*2 - 1; v = np.stack([-gx*1.1 + b[..., 0]*.5, gy*1.1 + b[..., 1]*.5, np.ones_like(gx)], 2); v /= np.linalg.norm(v, axis=2, keepdims=True); out("folds_nor", v*.5 + .5, normal=True)
    elif n == "wood": plain(n, True, False); out("wood_dif", turn(grey(load(n, "dif"), .35, .60)), srgb=True)
    elif n == "cloth": plain(n, dif=False); out("cloth_dif", grey(load(n, "dif"), 0, .8), srgb=True)
    elif n == "leather": plain(n, dif=False); out("leather_dif", grey(load(n, "dif"), .1, .7, 1.6), srgb=True)
    elif n == "paint":
        plain(n, dif=False); x = load(n, "dif")**2.2; bare = np.clip((x[..., 0] - x[..., 2]) / (x.sum(2) + .02) * 5 + .15, 0, 1); bare = gaussian_filter(bare, .6)[..., None]; l = (x @ [.3, .5, .2])[..., None]
        p = .62 * (.8 + .2 * l / l.mean()); w = np.array([.23, .17, .12]) * (l / l.mean())**.7; out("paint_dif", (p * (1 - bare) + w * bare)**(1/2.2), srgb=True)
    elif n == "hair":
        rng = np.random.default_rng(3); a = np.zeros((512, 512))
        for s, k in ((1.1, 1.0), (.8, .6)): f = gaussian_filter(rng.standard_normal((512, 512)), (s*9, s), mode="wrap"); a += k * f / f.std()
        r = np.argsort(np.argsort(a.ravel())).reshape(a.shape) / a.size; c = np.repeat((.45 + .5*r)[..., None], 3, 2); out("hair", np.concatenate([c, r[..., None]], 2), srgb=True)
    else: plain(n)
if __name__ == "__main__":
    with ProcessPoolExecutor(4) as ex: list(ex.map(job, sys.argv[1:] or ["dirt", "dirt2", "wood", "paint", "brick", "stone", "leather", "cloth", "rock", "walnut", "hair", "folds"]))
