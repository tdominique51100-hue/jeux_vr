# Western VR — Mission 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans. Exécution native dans la session.

**Goal:** un APK installable contenant le socle VR et la mission 1 complète.
**Architecture:** cœur C++17 sans dépendance Android (`app/src/main/cpp/{core,render,audio,game}`), fine couche Kotlin/JNI,
hôte Linux (`host/`) qui exécute les tests et produit des captures avec le même moteur.
**Tech Stack:** C++17, OpenGL ES 3.0+, AAudio, Kotlin, Gradle/AGP, Python pour les ressources.
**Spec:** `docs/superpowers/specs/2026-12-25-western-vr-design.md`

## Global Constraints
- minSdk 29, arm64-v8a ; aucune permission réseau.
- Écart des yeux 58–68 mm ; Œil de faucon 30 % ; chargeurs 6 / 12 / 5.
- Textes en français ; ressources libres créditées.

## Review Focus
1. Manette en mode souris ou multimédia : l'assistant doit apprendre ces signaux (tâche 2).
2. Manette déconnectée en combat : pause automatique (tâche 2).
3. Mise en arrière-plan puis reprise : contexte GL recréé, mission conservée (tâche 6).
4. Réglages sauvegardés corrompus ou hors bornes : valeurs par défaut (tâche 1).
5. Baisse d'images par seconde : la simulation reste stable, pas borné (tâche 3).

### Tâche 1 : mathématiques, optique, réglages
`core/math.h`, `core/lens.{h,cpp}`, `core/settings.{h,cpp}` ; tests `host/tests.cpp`.
- [ ] Tests : quaternion aller-retour ; inverse de distorsion < 1e-3 ; écart borné 58–68 ; fichier corrompu → défauts.
- [ ] Implémenter, exécuter `ctest`, commit.

### Tâche 2 : entrées
`core/input.{h,cpp}` : `void rawKey(int source,int code,bool down)`, `void rawAxis(int axis,float v)`,
`bool pressed(Action)`, `void beginLearn()`.
- [ ] Tests : apprentissage clavier, souris et multimédia ; doublon refusé ; appui long D ; déconnexion → pause.
- [ ] Implémenter, tester, commit.

### Tâche 3 : règles de jeu
`game/{weapon,enemy,cover,mission,world}` ; `World::step(float dt, const Input&, Quat head)`.
- [ ] Tests : 6 / 12 / 5 coups ; rechargement interrompu ; couvert = aucun dégât ; ralenti 30 % ; dt de 2 s borné ;
      mission 1 terminée par un joueur automatique ; les deux choix modifient l'honneur.
- [ ] Implémenter, tester, commit.

### Tâche 4 : ressources
`tools/assets/*.py` : textures, HDRI, accessoires, bâtiments, armes, personnages, voix, sons → `app/src/main/assets`.
- [ ] Contrôle : chaque ressource référencée existe ; budget de triangles et de mémoire affiché.

### Tâche 5 : rendu et son
`render/*`, `audio/*` ; `host/shot.cpp` écrit des PNG.
- [ ] Captures relues : menu, réglage des lentilles, rue, combat, duel. Mixeur testé : gauche/droite, atténuation, pas de saturation.

### Tâche 6 : application Android
`MainActivity.kt`, `jni.cpp`, Gradle : capteurs, 120 Hz, température, vibrations, cycle de vie.
- [ ] `./gradlew assembleRelease`, contrôle de signature, du manifeste et des bibliothèques natives ; commit et push.
