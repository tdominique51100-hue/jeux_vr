#!/bin/sh
# Exporte le jeu : sh tools/export.sh pc | 4k | android
# Android se construit dans une copie sans assets/pc (sauf les arbres), car ses textures demandent un autre format de compression.
set -e
cd "$(dirname "$0")/.."
R=$(pwd)
case "$1" in
pc)
  mkdir -p build/pc
  # les grandes textures partent dans un second paquet, chargé au démarrage par ui/game.gd
  # les shaders se précalculent avec un vrai moteur graphique : écran virtuel si la machine n'en a pas
  E="godot --path . --audio-driver Dummy --export-release Windows build/pc/MecanoSimulateur.exe"
  if [ -n "$DISPLAY" ]; then $E; else xvfb-run -a $E; fi
  grep -aq 'shader_cache/SceneForwardClustered' build/pc/MecanoSimulateur.pck || { echo "shaders non précalculés"; exit 1; }
  godot --headless --path . --export-pack Textures build/pc/textures.pck
  godot --headless --path . --export-pack Ville build/pc/ville.pck
  godot --headless --path . --export-pack Mobilier build/pc/mobilier.pck
  cp docs/LISEZMOI.txt build/pc/
  rm -rf build/zip build/MecanoSimulateur-[123W]*.zip build/MecanoSimulateur-4.zip; mkdir -p build/zip/MecanoSimulateur
  for f in build/pc/*; do case $f in *textures_4k*) ;; *) ln "$f" build/zip/MecanoSimulateur/ ;; esac; done
  # en quatre parties, pour les envois limités en taille
  (cd build/zip && zip -q -6 ../MecanoSimulateur-1.zip MecanoSimulateur/* -x '*textures.pck' -x '*ville.pck' -x '*mobilier.pck' &
   cd build/zip && zip -q -6 ../MecanoSimulateur-2.zip MecanoSimulateur/textures.pck &
   cd build/zip && zip -q -6 ../MecanoSimulateur-3.zip MecanoSimulateur/ville.pck &
   cd build/zip && zip -q -6 ../MecanoSimulateur-4.zip MecanoSimulateur/mobilier.pck & wait)
  rm -r build/zip ;;
4k)
  # textures 4K : sources téléchargées par tools/textures_4k.py, importées dans une copie, rien dans le dépôt
  S=${2:-build/4k/src}; D=build/4k/projet
  [ -d "$S/assets" ] || python3 tools/textures_4k.py "$S"
  mkdir -p "$D" build/pc; rm -f build/pc/textures_4k*.pck
  cp -r project.godot icon.png* data sim ui view tools "$D/"
  # seules les images à remplacer sont copiées, avec leurs réglages d'import et leur identifiant
  (cd "$S" && find assets -name '*.jpg' -o -name '*.png' -o -name '*.hdr') | sort > "$D/liste.txt"
  while read -r f; do mkdir -p "$D/$(dirname "$f")"; ln -f "$S/$f" "$D/$f" 2>/dev/null || cp "$S/$f" "$D/$f"; sed -e 's/^compress\/mode=.*/compress\/mode=2/' -e 's/^mipmaps\/generate=.*/mipmaps\/generate=true/' $(case $f in *_nor*) echo "-e s/^compress\/normal_map=.*/compress\/normal_map=1/";; esac) -e '/^path/d; /^dest_files/d; /^metadata/,/^}/d; /^valid/d' "$f.import" > "$D/$f.import"; done < "$D/liste.txt"
  printf 'extends SceneTree\nfunc _initialize(): quit()\n' > "$D/rien.gd"
  # écran virtuel : le compresseur pour carte graphique traite les ciels 8K, l'autre y passe des heures
  if [ -n "$DISPLAY" ]; then godot --path "$D" --import; else xvfb-run -a godot --path "$D" --audio-driver Dummy --import; fi
  godot --headless --path "$D" -s tools/pack_4k.gd -- "$R/$D/liste.txt" "$R/build/pc"
  rm -rf build/zip4k build/MecanoSimulateur-4K-*.zip
  for f in build/pc/textures_4k_*.pck; do
    n=$(basename "$f" .pck); n=${n##*_}; mkdir -p "build/zip4k/$n/MecanoSimulateur"; ln "$f" "build/zip4k/$n/MecanoSimulateur/"
    (cd "build/zip4k/$n" && zip -qr -9 "$R/build/MecanoSimulateur-4K-$n.zip" MecanoSimulateur) &
  done; wait; rm -r build/zip4k ;;
android)
  T=$(mktemp -d)
  mkdir -p build "$T/assets"
  cp -r project.godot export_presets.cfg icon.png* data sim ui view "$T/"
  for f in assets/*; do [ "$f" = assets/pc ] || cp -r "$f" "$T/assets/"; done
  # seule exception : les arbres de la ville, communs aux deux versions
  mkdir -p "$T/assets/pc/models"; cp -r assets/pc/models/bois "$T/assets/pc/models/"
  # l'éditeur retire les valeurs par défaut de project.godot : la ligne est ajoutée, pas remplacée
  sed -i '/import_etc2_astc/d; s/^\[rendering\]$/[rendering]\ntextures\/vram_compression\/import_etc2_astc=true/' "$T/project.godot"
  godot --headless --path "$T" --import
  godot --headless --path "$T" --export-release Android "$R/build/mecano-simulateur.apk"
  rm -r "$T"
  for f in assets/pc/models/bois/*.png assets/reims/*.jpg; do unzip -l build/mecano-simulateur.apk "assets/$f.import" > /dev/null || { echo "absent de l'APK : $f"; exit 1; }; done ;;
*) echo "usage : sh tools/export.sh pc|4k|android"; exit 1 ;;
esac
