#!/bin/sh
# Exporte le jeu : sh tools/export.sh pc | android
# Android se construit dans une copie sans assets/pc, car ses textures demandent un autre format de compression.
set -e
cd "$(dirname "$0")/.."
R=$(pwd)
case "$1" in
pc)
  mkdir -p build/pc
  godot --headless --path . --export-release Windows build/pc/MecanoSimulateur.exe ;;
android)
  T=$(mktemp -d)
  mkdir -p build "$T/assets"
  cp -r project.godot export_presets.cfg icon.png* data sim ui view "$T/"
  for f in assets/*; do [ "$f" = assets/pc ] || cp -r "$f" "$T/assets/"; done
  sed -i 's/import_etc2_astc=false/import_etc2_astc=true/' "$T/project.godot"
  godot --headless --path "$T" --import
  godot --headless --path "$T" --export-release Android "$R/build/mecano-simulateur.apk"
  rm -r "$T" ;;
*) echo "usage : sh tools/export.sh pc|android"; exit 1 ;;
esac
