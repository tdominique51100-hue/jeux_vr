# Simulateur de mécanique moteur : plan d'implémentation

**Goal:** un jeu Android de simulation moteur : démarrage, pannes, campagne, bac à sable, swap et essais.
**Architecture:** `sim/` contient la physique pure (RefCounted, testable sans écran) ; `data/` les fiches ;
`view/` la 3D et le son procéduraux ; `ui/` les écrans, qui lisent la simulation sans la réimplémenter.
**Tech Stack:** Godot 4.5.1, GDScript typé, rendu Compatibilité, export APK arm64.
**Spec:** docs/superpowers/specs/2026-12-28-simulateur-moteur-design.md

## Contraintes globales
- 60 moteurs ou plus ; puissance et couple simulés à 3 % près des valeurs constructeur.
- Hors ligne, paysage, tactile, interface en français.
- Aucun outil ne donne le nom de la panne.

## Points de vigilance
- Électrique et rotatif : écrans et outils sans piston ni compression classique ne doivent pas planter.
- Sauvegarde absente ou corrompue : repartir de zéro sans planter.
- Application mise en arrière-plan : couper le son, reprendre sans saut de simulation.
- Démarrage avec batterie vide ou pièces déposées : refus expliqué au joueur.
- Swap extrême (W16 en citadine) : pas de NaN, conséquences visibles.

## Tâches
Tests : `godot --headless --path . -s tests/run_tests.gd` (code retour 0).

1. **Catalogue** : `data/engine_db.gd`, `EngineDB.all() -> Array[EngineSpec]`, `EngineDB.get_spec(id)`.
   Tests : 60+ fiches, cylindrée recalculée depuis les cotes à 1 %, puissance et couple cohérents, ordre d'allumage complet.
2. **Simulation moteur** : `sim/engine_sim.gd`, `step(dt)`, `dyno_run()`. Tests : démarre, tient le ralenti,
   chauffe, se coupe, retrouve ses valeurs constructeur, électrique et rotatif compris.
3. **Pannes et outils** : `sim/fault_db.gd`, `sim/diagnostics.gd`, `sim/teardown.gd`. Tests : chaque panne change
   au moins une mesure ou un comportement ; réparer rend le moteur sain ; ordre de dépose sans cycle.
4. **Voitures et swap** : `data/car_db.gd`, `sim/build.gd`, `sim/car_sim.gd`. Tests : 0 à 100 plausible,
   boîte trop faible qui casse, W16 en citadine sans NaN.
5. **Son et 3D** : `view/engine_audio.gd`, `view/engine_view.gd`, `view/car_view.gd`. Captures par architecture.
6. **Écrans** : menu, démarrage, atelier, bac à sable, campagne, garage, banc, 400 m, circuit.
   Tests : chaque écran s'ouvre et se ferme sans erreur ; sauvegarde corrompue tolérée.
7. **APK** : export arm64 signé, vérifié avec `apksigner verify`.
