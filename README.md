# jeux_vr

# Red Hollow VR

Jeu de tir western en réalité virtuelle pour un téléphone Android placé dans un casque (réglé pour l'Inovalley F1595 et le Galaxy S24 Ultra) et une manette Bluetooth VR Park. La campagne complète compte 12 missions en 4 chapitres et deux fins. Tes choix (épargner ou exécuter) changent la suite de l'histoire.

| Chapitre | Missions |
|---|---|
| Cendres | 1. Retour à Red Hollow · 2. Le saloon du Corbeau · 3. La banque de Mercy |
| La piste | 4. Embuscade au canyon · 5. Le train de 21 h 10 · 6. Le ranch assiégé |
| Sous la terre | 7. La mine Santa Rita · 8. Le pont de corde · 9. Le duel de midi |
| Le jugement | 10. L'évasion · 11. L'assaut de Fort Vane · 12. Face à Silas |

Chaque mission terminée ouvre la suivante. Dans Options, « Ouvrir toutes les missions » les rend toutes accessibles, et « Paysage qui défile (train) » fige le décor de la mission 5 si le mouvement te donne la nausée. « Images par seconde » reste à 60 par défaut pour limiter la chauffe ; 120 est plus fluide mais chauffe davantage.

## Installer

1. Copie `release/red-hollow-vr.apk` sur le téléphone et ouvre-le. Android demande d'autoriser cette source : accepte.
2. Dans Paramètres > Affichage > Résolution d'écran, choisis QHD+ : l'image est bien plus nette dans les lentilles.
3. Associe la manette dans Paramètres > Connexions > Bluetooth, avant de lancer le jeu.
4. Lance le jeu. Au premier démarrage, il te demande d'appuyer sur A, B, C, D, les deux gâchettes et le joystick, puis de régler l'image dans le casque. La configuration est gardée pour les lancements suivants.

Si un bouton n'est pas reconnu, change la position de l'interrupteur latéral de la manette et recommence avec « Configurer la manette ».

## Commandes

Tout le jeu se joue avec les 6 boutons et le joystick de la manette (A, B, C, D et les deux gâchettes).

| Manette | Action |
|---|---|
| Tourner la tête | Viser |
| Gâchette du haut | Tirer ; ouvrir, ramasser ou actionner ce que tu regardes ; valider dans les menus |
| Gâchette du bas | Se couvrir, se relever |
| Joystick vers le repère lumineux | Courir à l'abri suivant |
| A | Recharger |
| B | Changer d'arme |
| C | Œil de faucon (ralenti) |
| D | Pause (le menu permet de recentrer la vue) |

Joue assis ou debout sur place, au milieu d'un espace libre. Arrête-toi si tu te sens mal.

## Développer

- `app/src/main/cpp` : moteur C++ (OpenGL ES 3), sans dépendance à Android hormis `jni.cpp`.
- `host` : le même moteur sous Linux, pour les tests et les captures.
- `tools/assets` : scripts qui fabriquent les modèles, les textures, les sons et les voix.
- `docs/superpowers` : conception et plan.

```sh
cmake -S host -B build/host -G Ninja && ninja -C build/host && ctest --test-dir build/host
gradle :app:assembleRelease   # SDK Android 35, NDK 27.2
```

`app/test.keystore` est une clé publique de test. Il faudra une clé privée avant toute diffusion.

Crédits et licences : [CREDITS.md](CREDITS.md).
