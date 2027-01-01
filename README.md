# Mécano Simulateur

Simulateur de mécanique automobile, hors ligne, fait avec Godot 4.5. Deux éditions partagent le même code :
téléphone Android (paysage) et PC Windows.

- **Démarrage** : 94 moteurs de 1986 à aujourd'hui, contact, démarreur, gaz, radiographie, vue éclatée.
- **Bac à sable** : une quarantaine de pannes à provoquer, réglages, mesures, dépose des pièces, banc.
- **Campagne** : 42 clients en 7 chapitres, 7 défis de préparation, puis clients aléatoires sans fin.
- **Garage et swap** : n'importe quel moteur dans 19 voitures, puis banc, 400 m et circuit.

Édition PC, en plus :

- **Atelier 3D** parcouru à pied, manette ou clavier et souris.
- **Bureau d'études** : cotes, distribution, suralimentation, matériaux ; puissance, usure et coût calculés, puis moteur montable.
- **Labo électrique** : 8 circuits avec leçon, multimètre et panne à trouver. Oscilloscope sur chaque moteur.
- **Boulon par boulon** : dévissage à la clé, resserrage au couple.
- **Marché** : voitures d'occasion à inspecter, négocier, réparer et revendre.
- **Reims** : la vraie ville d'après OpenStreetMap et les relevés laser de l'IGN, 8,8 km de côté : rues, 71 000 bâtiments à leur hauteur et dans le style de leur époque, neuf monuments sculptés en plus de la cathédrale et de la Porte de Mars, 95 000 arbres à leur place, relief, feux, circulation, plan et itinéraires. À hauteur de rue : balcons et garde-corps, vitres en retrait avec la pièce derrière, enseignes portant le vrai nom des commerces, plaques de rue, panneaux, flèches au sol, mobilier relevé, tramway qui marque ses arrêts et passants.
- **Chez soi à Reims** : neuf logements à acheter comptant ou à crédit, quatre plans, 113 meubles à poser au centimètre, murs et sols au choix, garage où ranger ses voitures (`sim/foyer.gd`, `view/logis.gd`, `ui/chez.gd`).
- **Style et châssis** : finitions de peinture, bandes, jantes, kits, habitacle, et une géométrie de train qui change vraiment la tenue de route (`sim/style.gd`) ; les voitures modifiées se gardent et se conduisent en ville.
- **Conduite** : circuit, 400 m et aire d'essais, de jour, au couchant, sous la pluie ou de nuit ; six caméras.
- **Carrosserie souple** : chaque voiture est un treillis d'environ 400 nœuds et 4 000 poutres calculé 2 880 fois par seconde ;
  la tôle plie, les trains se tordent, les roues s'arrachent, portes, capot et hayon s'ouvrent puis se détachent. Neuf essais : murs, poteau, face-à-face, tonneau, tremplin, chute, presse.
- **Moteurs reconnaissables** : 88 fiches d'aspect (couvre-culasse, cache, admission, collecteur, turbo, catalyseur) et ligne d'échappement complète ; un swap change aussi le pot de la voiture.
- **Pannes visibles** : courroie ou chaîne rompue qui pend, carter percé, coulures d'huile, de carburant et de liquide,
  gouttes et flaques au sol, traînée derrière la voiture.
- **Tout se règle** : 73 réglages par famille (allumage, carburant, distribution, bas moteur, suralimentation, huile, électronique) et des cartographies régime et charge, moteur tournant ; chacun agit sur la physique et d'origine rien ne change (`sim/tuning.gd`).
- **Son synthétisé en direct** : chaque combustion part au bon angle, traverse sa ligne d'échappement et son silencieux ; aucun enregistrement.

## Organisation

| Dossier | Rôle |
|---|---|
| `data/` | moteurs, voitures, missions |
| `sim/` | physique du moteur, pannes, mesures, dynamique de la voiture, circuit |
| `view/` | moteurs et voitures 3D, son synthétisé |
| `ui/` | écrans |
| `native/` | solveur de structure souple et synthèse du son en C++, compilé dans `addons/souple` (PC seulement) |
| `assets/pc/` | matières et objets de l'édition PC, absents de l'APK |
| `tools/bake_cars.gd` | prépare les modèles de voitures |
| `tools/bake_ao.gd` | recalcule l'ombrage des moteurs (`assets/ao`), à relancer après toute retouche de leur géométrie |
| `assets/CREDITS.md` | auteurs et licences |

## Lancer, tester, exporter

    godot --path .                 # jouer sur ordinateur (flèches, espace, A/E)
    sh tests/run.sh                # toute la suite de tests
    sh tools/export.sh pc          # build/pc
    sh tools/export.sh 4k          # build/pc/textures_4k_*.pck, sources 4K et 8K téléchargées de Poly Haven
    sh tools/export.sh android     # build/mecano-simulateur.apk

L'export PC précalcule les shaders : sans écran, il passe par `xvfb-run`. GitHub compile aussi le jeu à chaque envoi (`.github/workflows/compiler.yml`) : onglet Actions, dernière exécution, rubrique Artifacts.

Recompiler la bibliothèque native (inutile pour jouer), avec [godot-cpp](https://github.com/godotengine/godot-cpp) 4.5 et SCons :

    cd native
    scons platform=windows use_mingw=yes target=template_release lto=full optimize=speed GODOT_CPP=../../godot-cpp
    scons platform=linux target=template_release lto=full optimize=speed GODOT_CPP=../../godot-cpp

Sans elle, le jeu garde son modèle de choc simplifié ; c'est ce que fait l'édition Android.

L'export Android demande le SDK Android et une clé de signature, donnée par les variables
`GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER` et `_PASSWORD`. Une mise à jour doit être signée avec la même clé.

## Limites connues

- La structure souple a une maille d'environ 35 cm ; les ouvrants arrachés sont rigides, les vitres se fêlent mais ne tombent pas en morceaux.
  Résistances et masses sont réparties d'après des ordres de grandeur, pas d'après les plans de chaque modèle. Le 400 m garde le châssis simple.
- Les effets des réglages suivent des ordres de grandeur d'atelier, pas des mesures constructeur.
- L'édition PC demande une carte graphique Vulkan ou Direct3D 12.

- Les moteurs 3D sont construits d'après leurs cotes et leur architecture, ce ne sont pas des scans.
- Les caractéristiques viennent des valeurs constructeur publiées, recoupées par calcul ; quelques détails
  (pression de turbo, ordre d'allumage des moteurs rares) n'ont pas pu être confirmés.
- Les marques sont citées à titre descriptif : une publication sur un magasin d'applications demande de s'en assurer.
