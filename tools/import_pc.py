"""Prépare les réglages d'import des images de assets/pc : compression carte graphique et mipmaps. À lancer après tout ajout."""
import glob, os
for p in glob.glob('assets/pc/**/*', recursive=True):
    if not p.lower().endswith(('.jpg', '.png', '.hdr')) or os.path.exists(p + '.import'): continue
    n = 1 if '_nor' in os.path.basename(p) else 2
    open(p + '.import', 'w').write(f'''[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{p}"

[params]

compress/mode={0 if p.endswith('.hdr') else 2}
compress/high_quality=false
compress/normal_map={n}
mipmaps/generate=true
detect_3d/compress_to=0
''')
