"""Downloads the CC0 sources from Poly Haven into cache/ph (never committed)."""
import json, os, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
CACHE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cache", "ph")
TEX = {  # name in the game: Poly Haven identifier
    "wood": "rough_wood", "paint": "wood_peeling_paint_weathered", "brick": "red_brick_03", "stone": "sandstone_blocks_08", "leather": "brown_leather", "cloth": "rough_linen",
    "dirt": "dirt", "dirt2": "sandy_gravel_02", "rock": "rock_face_03", "walnut": "dark_wood"}
MODELS = ["namaqualand_boulder_02", "namaqualand_boulder_04", "shrub_03", "grass_medium_02", "dead_quiver_trunk"]
UA = {"User-Agent": "asset-fetch/1.0"}
def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=90).read()
def files(i): return json.loads(get(f"https://api.polyhaven.com/files/{i}"))
def save(path, url):
    p = os.path.join(CACHE, path)
    if not os.path.exists(p): os.makedirs(os.path.dirname(p), exist_ok=True); d = get(url); open(p + ".part", "wb").write(d); os.rename(p + ".part", p)
    return os.path.getsize(p)
def tex(kv):
    n, i = kv
    try:
        f = files(i); r = "1k" if n not in ("dirt", "dirt2") else "2k"; return n, i, [save(f"tex/{n}_{k}.jpg", f[m][r]["jpg"]["url"]) for k, m in (("dif", "Diffuse"), ("nor", "nor_gl"), ("arm", "arm"))]
    except Exception as e: return n, i, "ECHEC", repr(e), 
def model(i):
    try:
        f = files(i)["gltf"]["1k"]["gltf"]; s = save(f"models/{i}/{i}.gltf", f["url"])
        for rel, v in f["include"].items():
            if ".." in rel or rel.startswith("/"): raise ValueError(rel)
            s += save(f"models/{i}/{rel}", v["url"])
        if 'Alpha' in (F := files(i)): s += save(f"models/{i}/textures/{i}_alpha_1k.png", F['Alpha']['1k']['png']['url'])
        return i, s
    except Exception as e: return i, "ECHEC", repr(e)
def hdri(i): f = files(i)["hdri"]["4k"]; k = "hdr"; return i, save(f"hdri/{i}.hdr", f[k]["url"])
if __name__ == "__main__":
    with ThreadPoolExecutor(6) as ex:
        for r in ex.map(lambda j: j[0](j[1]), [(tex, t) for t in TEX.items()] + [(model, m) for m in MODELS] + [(hdri, h) for h in ("qwantani_sunset", "qwantani_night_puresky", "qwantani_morning_puresky", "qwantani_noon_puresky", "kloofendal_misty_morning_puresky")]): print(*r)
