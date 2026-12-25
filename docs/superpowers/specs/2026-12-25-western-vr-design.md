# Western VR — conception

## Intention
Jeu de tir western immersif pour Galaxy S24 Ultra placé dans un casque Inovalley F1595 (type Cardboard),
joué avec une manette « VR Park » Bluetooth. Beaucoup de missions, un vrai scénario, rendu réaliste.

## Objectifs
- APK Android natif installable directement.
- 12 missions en 4 chapitres, dialogues français, choix moraux, deux fins.
- Déplacement **d'abri en abri** (validé), visée à la tête, tir à la manette.
- Étape 1 : mission 1 complète, testée dans le vrai casque. Étape 2 : les 11 autres.

## Hors objectifs
Suivi de position, déplacement libre, multijoueur, iOS, Play Store.

## Échecs à éviter
Nausée (saccades, mouvements de caméra imposés), image mal alignée avec les lentilles, manette non reconnue.

## Contraintes matérielles
- Casque : prévu pour 154 × 82 mm et 3,5–6" ; écart des yeux 58–68 mm. Le téléphone dépasse la cote annoncée :
  décalage, échelle et écart de l'image sont réglables et sauvegardés.
- Manette : joystick, 2 gâchettes, A B C D, 2 boutons de service. Signaux variables selon le mode
  (manette, souris, multimédia) : assistant d'apprentissage au premier lancement.
- Aucun essai sur l'appareil n'est possible pendant le développement : diagnostics visibles dans le jeu.

## Approches
| Approche | Compromis |
|---|---|
| **Moteur C++ / OpenGL ES 3 natif (retenu)** | Même moteur compilable et testable sous Linux ; tout est à écrire |
| Unity + plugin Cardboard | Outils riches ; le joueur devrait compiler lui-même |
| Unreal | Aucune prise en charge Cardboard trouvée |

Choix du constructeur : OpenGL ES 3 plutôt que Vulkan, car vérifiable ici image par image.

## Commandes
Gâchette haute : tirer. Gâchette basse : couvert. Joystick : changer d'abri / menus. A : recharger. B : arme.
C : Œil de faucon. D : recentrer, appui long : pause.

## Scénario
Elias Crowe, ancien marshal, revient à Red Hollow, incendiée par le gang de Silas Vane.
1. *Cendres* — 1 Retour à Red Hollow · 2 Le saloon du Corbeau · 3 La banque de Mercy
2. *La piste* — 4 Embuscade au canyon · 5 Le train de 21 h 10 · 6 Le ranch assiégé
3. *Sous la terre* — 7 La mine Santa Rita · 8 Le pont de corde · 9 Le duel de midi
4. *Le jugement* — 10 L'évasion · 11 L'assaut de Fort Vane · 12 Face à Silas
Chaque mission peut modifier l'**honneur** (épargner / exécuter). Honneur ≥ 0 : fin « La loi » ; < 0 : fin « La corde ».

### Mission 1
Arrivée au crépuscule ; l'adjoint Tom, mourant, raconte l'attaque ; tutoriel sur des bouteilles ; fusillade en
remontant la rue sur 5 abris ; duel contre Cole Brandt ; choix : l'épargner ou l'exécuter.

## Combat
Revolver (6 coups), carabine (12), fusil à pompe (5, plusieurs plombs). Recul, dispersion, rechargement par cartouche.
Ennemis : à couvert, exposition, tir imprécis, contournement, réaction à la zone touchée, chute physique.
Santé régénérée à couvert. Œil de faucon : temps ralenti à 30 %. Trois difficultés.

## Technique
Rendu stéréo avec correction de distorsion et d'aberration, matériaux PBR, éclairage HDRI, ombres, brouillard, MSAA.
120 Hz si disponible, prédiction de la pose, résolution dynamique selon la durée d'image et la température.
Son spatialisé, réverbération, vibrations. Voix françaises et sous-titres. Sauvegarde automatique.
Ressources sous licence libre uniquement, listées dans `CREDITS.md`.
