#!/bin/sh
# Installe Godot et ses modèles d'export sur une machine de compilation Linux : sh tools/godot.sh <adresse> <version>
set -e
D=$(mktemp -d); cd "$D"
curl -fsSLO "$1/Godot_v$2_linux.x86_64.zip"; curl -fsSLO "$1/Godot_v$2_export_templates.tpz"; curl -fsSLO "$1/SHA512-SUMS.txt"
sha512sum -c --ignore-missing --strict SHA512-SUMS.txt
unzip -q "Godot_v$2_linux.x86_64.zip"; sudo install "Godot_v$2_linux.x86_64" /usr/local/bin/godot
T="$HOME/.local/share/godot/export_templates/$(echo "$2" | tr - .)"
unzip -q "Godot_v$2_export_templates.tpz"; mkdir -p "$T"; mv templates/* "$T/"
cd /; rm -r "$D"; godot --version
