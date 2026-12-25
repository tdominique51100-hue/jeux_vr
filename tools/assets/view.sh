#!/bin/sh
# view.sh <scenario> <seconds> <png> [largeur hauteur] : capture du vrai moteur
R=$(cd "$(dirname "$0")/../.." && pwd); T=$(mktemp)
"$R/build/host/shot" "$T" "$1" "$2" ${4:-1560} ${5:-720} 2>&1 | grep -v absent | sort -u; python3 -c "from PIL import Image;import sys;Image.open(sys.argv[1]).save(sys.argv[2])" "$T" "$3"; rm "$T"
