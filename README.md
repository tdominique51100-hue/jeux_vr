# Mécano Simulateur

Simulateur de mécanique moteur pour téléphone Android (paysage, hors ligne), fait avec Godot 4.5.

- **Démarrage** : 75 moteurs de 1986 à aujourd'hui, contact, démarreur, gaz, radiographie, vue éclatée.
- **Bac à sable** : une quarantaine de pannes à provoquer, réglages, mesures, dépose des pièces, banc.
- **Campagne** : 36 clients en 6 chapitres, 6 défis de préparation, puis clients aléatoires sans fin.
- **Garage et swap** : n'importe quel moteur dans 14 voitures, puis banc, 400 m et circuit.

## Organisation

| Dossier | Rôle |
|---|---|
| `data/` | moteurs, voitures, missions |
| `sim/` | physique du moteur, pannes, mesures, dynamique de la voiture, circuit |
| `view/` | moteurs et voitures 3D, son synthétisé |
| `ui/` | écrans |
| `tools/bake_cars.gd` | prépare les modèles de voitures |
| `tools/bake_ao.gd` | recalcule l'ombrage des moteurs (`assets/ao`), à relancer après toute retouche de leur géométrie |
| `assets/CREDITS.md` | auteurs et licences |

## Lancer, tester, exporter

    godot --path .                 # jouer sur ordinateur (flèches, espace, A/E)
    sh tests/run.sh                # toute la suite de tests
    godot --headless --path . --export-release Android build/mecano-simulateur.apk

L'export demande le SDK Android et une clé de signature, donnée par les variables
`GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER` et `_PASSWORD`. Une mise à jour doit être signée avec la même clé.

## Limites connues

- Les moteurs 3D sont construits d'après leurs cotes et leur architecture, ce ne sont pas des scans.
- Les caractéristiques viennent des valeurs constructeur publiées, recoupées par calcul ; quelques détails
  (pression de turbo, ordre d'allumage des moteurs rares) n'ont pas pu être confirmés.
- Les marques sont citées à titre descriptif : une publication sur un magasin d'applications demande de s'en assurer.
