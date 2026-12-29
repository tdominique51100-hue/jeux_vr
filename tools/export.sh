#!/bin/sh
# Exporte le jeu : sh tools/export.sh pc | android
# Android se construit dans une copie sans assets/pc, car ses textures demandent un autre format de compression.
set -e
cd "$(dirname "$0")/.."
R=$(pwd)
case "$1" in
pc)
  mkdir -p build/pc
  # les grandes textures partent dans un second paquet, chargé au démarrage par ui/game.gd
  godot --headless --path . --export-release Windows build/pc/MecanoSimulateur.exe
  godot --headless --path . --export-pack Textures build/pc/textures.pck
  cp docs/LISEZMOI.txt build/pc/
  rm -rf build/zip build/MecanoSimulateur*.zip; mkdir -p build/zip/MecanoSimulateur
  ln build/pc/* build/zip/MecanoSimulateur/
  (cd build/zip && zip -q -6 ../MecanoSimulateur-Windows.zip MecanoSimulateur/*
   # les mêmes fichiers en deux parties, pour les envois limités en taille
   zip -q -6 ../MecanoSimulateur-1.zip MecanoSimulateur/* -x '*textures.pck' && zip -q -6 ../MecanoSimulateur-2.zip MecanoSimulateur/textures.pck)
  rm -r build/zip ;;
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
