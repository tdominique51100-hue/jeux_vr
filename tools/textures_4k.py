"""Télécharge les matières haute définition : objets et surfaces en 4K ou 2K, ciels en 8K.
Rien de tout cela n'est gardé dans le dépôt : python3 tools/textures_4k.py <dossier>, puis sh tools/export.sh 4k.
Poly Haven, licence CC0. Les voitures ne sont pas concernées : leurs images d'origine ne dépassent pas 1024 pixels."""
import concurrent.futures as cf, glob, hashlib, json, os, sys, time, urllib.request

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, 'build/4k/src')
UA = {'User-Agent': 'mecano-build/1.0'}
# objets tenant dans la main : le 2K dépasse déjà la finesse de l'écran
SMALL = {'adjustable_wrench', 'combination_wrench', 'ratchet_wrench', 'cross_pein_hammer', 'pipe_wrench', 'pliers', 'screwdriver', 'lubricant_spray',
         'spray_paint_bottles', 'small_oil_can_01', 'oil_tin', 'cleaner_tin_01', 'retro_multimeter', 'security_camera_01', 'Drill_01', 'grass_medium_02',
         'shrub_03', 'classic_laptop', 'desk_lamp_arm_01', 'cardboard_box_01', 'plastic_crate_01', 'plastic_crate_02', 'plastic_crate_03', 'power_box_01'}
MAPS = {'col': ['Diffuse', 'diffuse'], 'nor': ['nor_gl'], 'rough': ['Rough']}


def get(url, tries=5):
    for i in range(tries):
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120).read()
        except Exception as e:
            if i == tries - 1: raise RuntimeError(f'{url} : {e}')
            time.sleep(2 ** i)


def info(name): return json.loads(get('https://api.polyhaven.com/files/' + name))


def fetch(job):
    url, md5, dst = job
    dst = os.path.join(OUT, dst)
    if os.path.exists(dst) and (not md5 or hashlib.md5(open(dst, 'rb').read()).hexdigest() == md5): return 0
    data = get(url)
    if md5 and hashlib.md5(data).hexdigest() != md5: raise RuntimeError('somme de contrôle fausse : ' + url)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with open(dst + '.part', 'wb') as f: f.write(data)
    os.replace(dst + '.part', dst)
    return len(data)


def model(path):
    """Images d'un objet : mêmes noms que dans le jeu, en plus grand."""
    folder = os.path.dirname(path)
    name = os.path.basename(folder)
    d = info(name)['gltf']
    res = '2k' if name in SMALL or '4k' not in d else '4k'
    big = d[res]['gltf']['include']
    jobs = []
    for im in json.load(open(path)).get('images', []):
        here = im['uri']
        want = os.path.basename(here).replace('_1k', '_' + res)
        hit = [v for k, v in big.items() if os.path.basename(k) == want]
        if not hit: hit = [v for k, v in big.items() if os.path.splitext(os.path.basename(k))[0] == os.path.splitext(want)[0]]
        if not hit: print('sans équivalent :', name, here); continue
        jobs.append((hit[0]['url'], hit[0]['md5'], os.path.relpath(os.path.join(folder, here), HERE)))
    return jobs


def surface(path):
    base = os.path.basename(path)[:-4]
    name, kind = base.rsplit('_', 1)
    if kind not in MAPS: return []
    d = info(name)
    key = next((k for k in MAPS[kind] if k in d), None)
    if key is None: print('sans équivalent :', base); return []
    v = d[key]['4k']['jpg']
    return [(v['url'], v['md5'], os.path.relpath(path, HERE))]


def sky(path):
    v = info(os.path.basename(path)[:-4])['hdri']['8k']['hdr']
    return [(v['url'], v['md5'], os.path.relpath(path, HERE))]


def main():
    g = lambda p: sorted(glob.glob(os.path.join(HERE, p)))
    tasks = [(model, p) for p in g('assets/models/*/*.gltf') + g('assets/pc/models/*/*.gltf')]
    tasks += [(surface, p) for p in g('assets/tex/*.jpg') + g('assets/pc/tex/box_*.jpg')]
    tasks += [(sky, p) for p in g('assets/pc/hdri/*.hdr')]
    with cf.ThreadPoolExecutor(8) as ex:
        jobs = [j for r in ex.map(lambda t: t[0](t[1]), tasks) for j in r]
        n = sum(ex.map(fetch, jobs))
    print('%d fichiers, %d Mo reçus' % (len(jobs), n // 10 ** 6))


main()
