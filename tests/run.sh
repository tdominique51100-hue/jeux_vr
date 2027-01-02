#!/bin/sh
# Lance toute la suite, tests longs répartis sur 4 processus. Code retour 0 si tout passe.
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d); G="godot --headless --path . -s tests/run_tests.gd --"; n=0; pids=""
go() { n=$((n+1)); $G "$@" > "$D/$n.log" 2>&1 & pids="$pids $!"; }
for t in ${*:-moteur reglages pannes catalogue chez voitures son modeles pc 4k souple conduite ecrans ecrans_pc clics ville ville_pc}; do
  case $t in ecrans_pc) go $t --pc;; ville_pc|clics) for i in 0 1 2 3; do go $t $i 4 --pc; done;; moteur|reglages|pannes|voitures|son|modeles|conduite|ecrans|ville) for i in 0 1 2 3; do go $t $i 4; done;; *) go $t;; esac
done
r=0; for p in $pids; do wait $p || r=1; done
grep -hE "ÉCHEC|vérifications|SCRIPT ERROR|Parse Error" "$D"/*.log
grep -lqE "SCRIPT ERROR|Parse Error" "$D"/*.log && r=1
rm -r "$D"; exit $r
