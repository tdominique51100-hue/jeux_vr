# Simulateur de mécanique moteur (Android) : conception

## Intention
Un vrai simulateur pour téléphone : comprendre, démarrer, diagnostiquer et réparer de vrais moteurs
produits depuis 1986, puis les greffer dans des voitures pour créer des engins extrêmes et les essayer.

## Objectifs
- Gamme large : 60 moteurs ou plus (essence, diesel, turbo, compresseur, rotatif, V8/V10/V12/W16, hybride, électrique).
- Précision : cotes et performances constructeur ; le moteur simulé doit retrouver sa puissance et son couple
  publiés à 3 % près, vérifié par des tests automatiques.
- Les pannes agissent sur des grandeurs physiques. Les outils mesurent l'état simulé et ne donnent jamais le nom de la panne.
- Modes : Démarrage, Campagne, Bac à sable, Garage de swap, Essais (banc, 400 m, circuit).
- Jouable au doigt, en paysage, hors ligne, en français.

## Hors périmètre
Photoréalisme, multijoueur, achats intégrés, VR (rendue possible plus tard par Godot), publication sur un store.

## À éviter
- Une panne qui n'est qu'une étiquette, sans conséquence mesurable.
- Un swap sans contrepartie (poids, place, boîte, refroidissement).
- Un son enregistré identique pour tous les moteurs.

## Approches
1. **Godot 4 (retenue)** : APK léger, 3D et son intégrés, simulation testable sans écran.
2. Unreal : plus beau, mais lourd sur téléphone et impossible à compiler et tester ici.
3. Kotlin natif + moteur 3D : tout serait à refaire (physique, rendu, interface).
L'utilisateur a validé la proposition 1 pour téléphone, en demandant une gamme plus large et plus de précision.

## Modèle moteur
Pas fixe, sans dépendance à l'affichage :
- remplissage : papillon en écoulement compressible, collecteur, rendement volumétrique calé sur les courbes constructeur ;
- combustion cylindre par cylindre : allumage, injection, compression, richesse, avance, cliquetis ;
- frottements type Chen-Flynn, suralimentation avec inertie de turbine et soupape de décharge ;
- circuits thermique, huile, carburant et électrique ;
- usure et casse : surrégime, surchauffe, manque d'huile, cliquetis, surpression.

## Diagnostic et réparation
Mesures (valise, compression, pressions, étincelle, fumigène, gaz d'échappement...) puis dépose des pièces
dans un ordre logique, remplacement, remontage, essai de validation. Temps et argent sont comptés.

## Swap
Encombrement, masse et répartition, couple admissible de la boîte, capacité du radiateur, transmission, pneus.

## Choix laissés au constructeur
Voitures aux noms génériques ; modèles 3D procéduraux ; son synthétisé depuis l'ordre d'allumage ;
rendu « Compatibilité » de Godot pour couvrir un maximum de téléphones.
