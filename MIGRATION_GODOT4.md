# Pinpouin Le Ninja — Migration Godot 3.4 → Godot 4.7 + corrections

Branche git : `godot4-migration` (le premier commit, « Baseline », contient votre état local d'avant, modifications non commitées comprises).
Lancement : ouvrir le projet dans **Godot 4.7** puis F5 (la scène principale est maintenant `src/screens/MainScreen.tscn`).

Toutes les modifications dans le code sont repérées par des balises en commentaire :
`[MIGRATION GODOT 4.7]`, `[FIX VITESSE -> 0]`, `[GRAPPIN]`, `[MORT / RESPAWN]`, `[ARRIVÉE]`, `[NOUVEAU]`, `[PATCH PINPOUIN]`.
Aucun nom de variable existant n'a été changé, aucun visuel ni aucune ressource n'a été supprimé.

---

## 1. Migration Godot 4.7

- Conversion automatique (`godot --convert-3to4`) puis relecture et corrections à la main de tous les scripts du jeu.
- `KinematicBody2D` → `CharacterBody2D`. **Point important** : en Godot 4, `move_and_slide()` ne modifie plus la vitesse après une collision. Le comportement de Godot 3 est reproduit à la main dans `Player._apply_godot3_slide()` (mode `FLOATING`, `wall_min_slide_angle = 0`), sinon le pingouin accumulait de la gravité dans le sol ou s'arrêtait net contre les pentes.
- `OpenSimplexNoise` → `FastNoiseLite` (période → fréquence, persistence → gain…). ⚠️ L'algorithme de bruit n'est plus le même : un même `world_seed` donne un relief de forme différente. **Calibrage (13/11)** : mesuré contre le bruit de Godot 3.4 recompilé à l'identique, FastNoiseLite donnait un relief ~1,5x plus haut avec des bosses ~2x plus serrées (25 % des montées > 25°, contre 0 % en 3.4). `sol.gd` applique maintenant fréquence x 0,5 et amplitude x 0,668 : pentes, bosses et amplitude identiques à la 3.4 à quelques % près, avec les mêmes réglages de niveau. En simulation, la vitesse moyenne est 1,5 à 2,7 fois plus élevée qu'avec le bruit brut. Interrupteur `g3_terrain_calibration` sur `sol.gd` pour comparer.
- `Vector2.angle_to_point()` a changé de sens en Godot 4 : corrigé dans `Chain.gd` (rotation de la chaîne) et `sol.gd` (rotation des décorations).
- Zoom caméra inversé en Godot 4 (le mode debug « zoom 10 » devient « zoom 0.1 »).
- Capsules de collision : en Godot 4, `height` inclut les demi-cercles → tailles recalculées pour garder les mêmes dimensions (pingouin et crochet).
- La répétition des textures n'est plus une option d'import mais une propriété des nœuds : activée sur les sols, la chaîne du grappin, les fonds et les niveaux SmartShape (sinon textures étirées).
- Thème : l'ancien bloc `ToolButton` (fusionné dans `Button` en Godot 4) écrasait le style des boutons → retiré ; police Roboto rebranchée.
- Écrans : `expand` → `expand_mode` / `ignore_texture_size`, `_get_configuration_warnings()` renvoie une liste, `export(String, FILE)` → `@export_file`.
- Manettes : les numéros de boutons/axes ont été remappés automatiquement vers la nomenclature Godot 4.
- **SmartShape2D** : remplacé par la version 3.3.2 (portage officiel Godot 4). Un petit correctif de plantage est appliqué dans `addons/rmsmartshape/shapes/shape.gd` (texture `null` dans les matériaux `Ice*.tres`).
- Outils Godot 3 incompatibles (addon GUT + ses tests, démo `godot-git-plugin`, scripts de tests, ancien SmartShape2D, `SoundController` inutilisé dont les sons n'existent pas) : **déplacés** dans `_archive_godot3/` (ignoré par Godot via `.gdignore`), rien n'est supprimé.
- `breakpoint` qui figeaient le jeu (Spaghetti, GroundGeneratorBlock) retirés.
- Les fichiers `.tscn` sont encore au format texte Godot 3 (Godot 4.7 les lit sans souci) ; ils passeront au format 4 la première fois que vous les enregistrerez dans l'éditeur.

## 2. Bug « vitesse → 0 » (prioritaire)

Plusieurs causes, toutes traitées :

1. **Collisions fantômes** (cause principale) : le sol généré est un grand polygone concave que le moteur découpe en morceaux convexes ; les arêtes internes renvoyaient parfois une normale presque horizontale et `velocity.slide()` annulait toute la vitesse en une frame. → Les sols générés (`sol`, `HalfPipe`, `Tremplin`) utilisent maintenant des collisions en **segments** (contour seul), plus un filtre dans `Player.gd` qui remplace une normale « aberrante » aux pieds par celle mesurée par les raycasts.
2. **Atterrissage contre une pente** (fond de vallée) : la projection de Godot 3 effaçait toute la vitesse « écrasée » contre le sol (900 → 60 px/s observé en test). → 50 % de cette vitesse est rendue le long de la pente (`landing_speed_keep`, réglable ; 0 = comportement d'origine).
3. **Touche Shift partagée entre `pull` et `trix`** : tirer sur le grappin en l'air lançait une figure, et toucher le sol en figure = état STAGGERED = vitesse forcée à 0 pendant 2 s. → Pas de figure pendant le grappin.
4. **État IDLE trop agressif** : il freinait fort dès que la vitesse *horizontale* passait sous 100 px/s (donc dans les pentes raides). → On regarde la vitesse totale.
5. **NaN** possibles dans le swing du grappin → calcul réécrit + garde anti-NaN.

Un diagnostic reste actif : si la vitesse s'effondre encore, la console affiche `[SPEED DROP] …` avec l'état et la collision en cause (désactivable : `debug_speed_drop` sur le Player). Lors des tests, les seuls cas restants étaient des chocs réels (pingouin tiré par le grappin contre un plafond).

## 3. Grappin stabilisé (les modes de traction sont conservés)

- La direction de traction était calculée dans le repère d'un nœud qui **tourne avec le pingouin** : penché à 90°, la traction partait sur le côté. → Calcul en coordonnées globales.
- Le choix « pull » (crochet en dessous) / « swing » (crochet au-dessus) changeait à chaque frame autour de la hauteur du crochet → hystérésis de 48 px.
- `pull_factor` restait bloqué à 2 après un premier appui sur « pull ».
- `Vector2 < Vector2` (comparaison lexicographique) remplacé par une vraie comparaison composante par composante.
- Sorties d'état propres ; si le grappin se décroche tout seul, on sort proprement de l'état grappin.
- Le crochet ne déclenche plus les zones (ligne d'arrivée, boosts) et une accroche collée au joueur (< 40 px) est ignorée.

## 4. Parallax vertical (`src/levels/parallax/VerticalParallax.gd`)

L'horizontal reste géré par Godot exactement comme avant. Le vertical est piloté par script : chaque plan se décale d'une fraction du déplacement de la caméra proportionnelle à sa profondeur (perspective conservée), avec une saturation douce (`tanh`) et un garde-fou qui empêche de voir le vide sous le décor. Les fonds ignorent le zoom de la caméra. Réglages dans l'inspecteur du nœud `ParallaxBackground` de chaque niveau (`vertical_strength`, `max_vertical_shift`, `reference_camera_y`).

## 5. Mort et arrivée

- **Chute** : sous le point le plus bas du décor (+ `fall_death_margin`), ou après `max_fall_time` s de chute rapide, le pingouin réapparaît là où il glissait ~2 s avant, **avec l'élan qu'il avait** (on peut retenter le saut) ; chaque mort successive rembobine un peu plus loin. `respawn_on_death = false` → game over (rechargement du niveau).
- **Arrivée** (`FinishGate.gd`) : la zone n'est plus un carré de 128 px mais une **bande verticale de 6000 px** (franchir la ligne à n'importe quelle altitude compte), avec une sécurité anti-traversée à grande vitesse, un faisceau lumineux pulsant + le texte « ARRIVÉE » visibles de loin, et un petit ralenti de victoire.

## 6. Caméra adaptative (`src/actors/AdaptiveCamera.gd`)

Toutes les 0,2 s, la trajectoire du pingouin est prédite (vitesse + gravité) et le point d'atterrissage cherché par raycasts. La caméra dézoome juste assez pour voir ce point, ou au maximum s'il n'y a rien en vue. Anti-nausée : 4 paliers fixes (1 / 0,8 / 0,65 / 0,5), dézoom rapide mais re-zoom lent et retardé d'1 s, rien ne bouge pendant le grappin. En test : environ un changement de palier toutes les 6 à 9 s, et 70-80 % du temps au zoom normal. Tout est réglable sur le nœud `Camera2D` du Player.

## 7. LevelRandomSpaghetti

Ajouté au menu (le bouton « Spaghetti » existait déjà mais n'avait pas de scène). Le `breakpoint` qui bloquait le niveau est retiré et une ligne d'arrivée couvrant la hauteur de tous les spaghettis est placée à leur extrémité.

## À vérifier manette en main

Les tests ont été faits en simulation (sans écran, entrées scriptées) + captures d'écran : les sensations de glisse, l'intensité de l'amorti d'atterrissage et le rythme du zoom méritent d'être validés en jouant. Remarques :
- Sur les niveaux générés, l'arche décorative au bout de la dernière île (`Arche.tscn`) n'est **pas** une arrivée : la vraie arrivée est dans le half-pipe qui suit. Si les joueurs la confondent, il suffit de remplacer `end_res` par `FinishGate.tscn` dans `sol.gd`.
- Les niveaux Chill (704 / 917) n'ont pas d'arrivée (comme avant).
- `LevelTest2` affiche des erreurs SmartShape « collision_polygon_node_path » : ces chemins étaient déjà faux en Godot 3 (les collisions déjà calculées dans la scène fonctionnent).

---

## 8. Version mobile : boutons tactiles + détection PC / mobile

**Détection** (`src/autoload/Settings.gd`) :
- Au lancement : `Settings.is_mobile_device` est vrai sur Android / iOS ; le jeu démarre alors directement en mode tactile, en plein écran sans bandes noires (aspect `expand`) et en paysage.
- En cours de jeu, le mode suit le dernier périphérique utilisé : toucher l'écran → **TOUCH**, manette → **GAMEPAD**, clavier / vraie souris → **KBD_MOUSE**. Un PC ou une tablette tactile passe donc d'un mode à l'autre automatiquement.
- En mode tactile, les clics souris « émulés » par Godot à partir d'un toucher sont retirés des actions `hook` et `pull` (sinon chaque toucher lançait le grappin) ; ils reviennent dès qu'on retouche clavier/souris.

**Boutons** (`src/ui/touch/TouchControls.gd`, chargé en autoload, donc présent dans tous les niveaux sans modifier les scènes) :
- Gauche : ◀ ▶ (on peut glisser le doigt de l'un à l'autre) et ↺ ↻ pour la rotation en l'air.
- Droite : SAUT, GRAPPIN, TIRER, PUMP, FIGURE ; pause en haut à droite.
- **GRAPPIN = mini-joystick** : un tap tire vers l'avant-haut (visée par défaut) ; appuyer puis glisser tire dans la direction du glissé (une flèche jaune l'affiche). Maintenir le doigt = rester accroché.
- Multi-touch (on peut avancer, sauter et grappiner en même temps). Les boutons restent collés aux bords sur les écrans plus larges que 1024x720.
- Visibles uniquement en mode tactile, dans un niveau, hors pause. Aucun nouvel asset : tout est dessiné en code.
- La caméra décale légèrement la vue (vers le haut et vers l'avant) en mode tactile pour que le pingouin ne passe pas sous les boutons (`touch_view_shift` sur la Camera2D).
- Les écrans titre / fin acceptent aussi un toucher pour continuer.

**Corrigé au passage** : le menu pause (Échap) appelait `SceneTree.set_input_as_handled()`, qui n'existe plus en Godot 4 (erreur à chaque pause).

**Export Android** : preset « Android » ajouté (`export_presets.cfg`) — APK sans Gradle, ARM 32 + 64 bits, Android 7.0 minimum (API 24), paquet `com.pinpouin.leninja`, plein écran immersif, rendu « Compatibility » (OpenGL ES, le plus compatible pour un jeu 2D) et compression de textures ETC2/ASTC activée. L'APK est signé avec une clé de publication dédiée (`pinpouin-release.keystore`, alias `pinpouin`), fournie à part et **jamais commitée** (`*.keystore` dans `.gitignore`). Gardez-la précieusement : toutes les mises à jour de l'appli devront être signées avec la même clé. Pour ré-exporter depuis l'éditeur : Éditeur → Paramètres de l'éditeur → Export → Android (chemin du SDK Android + JDK), puis Projet → Exporter → Android, en renseignant la clé dans la section Keystore → Release du preset.

## 9. Map « bateau » : niveau d'apprentissage (`src/levels/LevelBateau.tscn`)

Premier bouton du menu : **« Tuto : Bateau »**. Il a son propre petit générateur (`src/levels/tutorial/BateauGenerator.gd`) qui réutilise `sol.tscn` et la ligne d'arrivée :
- **une seule piste continue, sans aucun trou**, en légère descente (3,4°), relief doux, sol épais ;
- **graine choisie par calcul** parmi 400 : le départ ne fait que descendre et la pire montée de la piste ne dépasse pas ~3° ;
- **mur invisible au départ** (on ne peut pas tomber en reculant) ;
- **plafond d'entraînement au grappin** au milieu, visible à l'écran mais hors de portée d'un simple saut ;
- **8 panneaux** (avancer, sauter, pump, rotation, grappin, tirer, figure, arrivée) qui affichent les **vraies touches** lues dans les réglages du projet, adaptées au mode (clavier / manette / tactile) et mises à jour en direct. Quand le pingouin passe un panneau, son texte reste **6 s en haut de l'écran** ;
- **ligne d'arrivée** posée sur la piste.

Tests en simulation : sans rien toucher, le pingouin glisse jusqu'à l'arrivée (~32 s) ; avec seulement la flèche droite : 44 s ; avec le pump : 29 s ; 0 mort, et le grappin s'accroche bien au plafond. Tous les réglages (longueur, pente, relief, plafond, arrivée, textes) sont exportés dans `BateauGenerator.gd`.

⚠️ La **figure** (`trix`) n'a **aucun bouton manette** dans les réglages du projet (le panneau l'indique). À choisir.

## 10. Boutons mobiles v2 (13/11)

- **Disposition** (proposition de l'équipe) : **PUMP dans le coin bas-droit** (le plus gros bouton, le plus accessible au pouce), **SAUT juste au-dessus**, GRAPPIN à gauche du PUMP, FIGURE un peu plus loin. À gauche : ◀ ▶ et ↺ ↻ (inchangé).
- **TIRER n'est plus un bouton séparé.** Avant, il fallait maintenir GRAPPIN et appuyer sur TIRER en même temps, deux doigts sur la même zone : impossible en pratique. Maintenant, une fois accroché, on **glisse le doigt loin du bouton GRAPPIN** (plus de 90 px) pour tirer sur la corde. Un cercle pointillé montre la distance à franchir, puis « TIRE ! » et une flèche orange s'affichent pendant qu'on tire. On revient sous 70 px pour arrêter. Un petit glissé de visée ne tire jamais par erreur.
- Positions et seuils regroupés en haut de `src/ui/touch/TouchControls.gd` (`_buttons`, `PULL_DISTANCE`, `PULL_RELEASE`).

## 11. Finition visuelle et menus (13/11, version 1.2)

- **Pixel-art net retrouvé** : en Godot 3, 88 images étaient importées « sans lissage ». Ce réglage d'import n'existe plus en Godot 4, et le lissage par défaut rendait tout le jeu légèrement flou depuis la migration. Le projet utilise maintenant le filtrage « Nearest » par défaut (`rendering/textures/canvas_textures/default_texture_filter`).
- **Caméra** : le dézoom maximal passe de ×0,5 à ×0,7 sur PC et ×0,8 sur mobile (`zoom_levels` / `zoom_levels_mobile`). À ×0,5, le pingouin devenait minuscule.
- **Menu de sélection des niveaux refait** :
  - titre en haut, panneau « COURSES » (tuto en premier, mis en avant) et panneau « CHILL » (étiquette d'origine, dans le bon sens) ;
  - Spaghetti rangé dans les courses, puisqu'il a désormais une arrivée ;
  - bouton Retour et numéro de version ;
  - navigation complète au clavier et à la manette, avec un cadre jaune sur le bouton sélectionné.
  - Le bouton « todo bolo » (sans niveau) est masqué, pas supprimé. L'ancienne scène est archivée dans `_archive_godot3/LevelSelectionScreen_v1_godot4.tscn`.
- **Menu pause** : fond assombri, titre « PAUSE », boutons plus grands en français (Reprendre / Recommencer / Choisir un niveau / Quitter le jeu), focus clavier/manette. « Choisir un niveau » ramène à la sélection des niveaux (avant : écran titre). L'interface passe au-dessus du bandeau du tuto.
- **Touche « retour » Android** : avant, elle fermait l'appli même en pleine partie. Maintenant : pause en jeu, retour au menu précédent dans la sélection des niveaux, et sortie seulement depuis l'écran titre (`application/config/quit_on_go_back = false` + gestion dans `Settings.gd`).
- **Version** affichée dans le menu, lue dans `application/config/version` (1.2).

## 12. Seed de course, chrono, records et fantômes (13/11, version 1.3)

Première brique du multijoueur (étape 5 de la feuille de route). Un nouvel autoload, `src/autoload/RaceManager.gd`, gère :
- **Seed de course** : à chaque chargement de niveau, un seed est choisi, et tout le hasard qui change le terrain en dépend (graines des îles `random_seed` des 3 générateurs, choix des décorations). Même seed = exactement le même terrain (vérifié : mêmes graines d'îles à chaque rejeu).
- **Chrono** en haut à gauche, avec le record du niveau, sur les niveaux avec arrivée seulement. Il s'arrête pendant la pause.
- **Record** : à l'arrivée, un bandeau affiche « NOUVEAU RECORD ! » (avec l'écart) ou « Temps / Record ». Le record s'affiche aussi sur le bouton du niveau dans le menu.
- **Fantôme** : chaque record est enregistré (30 fois par seconde : position, rotation, animation, grappin) dans `user://ghosts/<niveau>.ghost`, environ 16 Ko compressé pour 30 s de course. À la course suivante, un pingouin bleu translucide (« record ») rejoue cette course, sans aucune collision. Testé : avec les mêmes entrées, le fantôme suit le joueur à une image près et le temps est identique au centième.
- **Niveaux à terrain aléatoire** (SlightOffset, Spaghetti) : si un fantôme existe, on court sur SON terrain. Pour un nouveau terrain aléatoire, désactiver « Fantôme » dans le menu.
- **Partage** : sur PC, le bouton « Dossier des fantômes » ouvre le dossier. On y copie le `.ghost` d'un ami (renommé, par ex. `LevelBateau_leo.ghost`) : le plus rapide des fantômes du dossier pour un niveau est celui qui court, sur son terrain.
- **Menu** : interrupteur « Fantôme » (mémorisé dans `user://pinpouin.cfg`), records sur les boutons de course.

## 13. Multijoueur en réseau local (13/11, version 1.4)

Étape 6 de la feuille de route : des courses à plusieurs, en temps réel, sur le même Wi-Fi (jusqu'à 8 joueurs). Pas de serveur à héberger : un des joueurs crée la partie.

- **Menu** : nouveau bouton « Multijoueur » en bas de la sélection des niveaux → **salon** (`src/screens/MultiplayerLobby.tscn`).
  - Champ « Ton nom », mémorisé.
  - « Créer la partie » : le panneau devient le SALON, avec l'adresse IP de l'hôte, la liste des joueurs (★ = hôte), le choix de la course et « Lancer la course ».
  - « Rejoindre » : les parties du même Wi-Fi apparaissent toutes seules (un bouton par partie). On peut aussi taper l'adresse IP de l'hôte (utile si le réseau bloque la découverte).
- **Course** :
  - Tout le monde charge le même niveau avec **le même seed**, donc le même terrain.
  - Les pingouins sont figés jusqu'à ce que tous soient prêts, puis un **compte à rebours 3-2-1-GO** démarre pour tous en même temps.
  - Chacun voit **les autres pingouins en direct**, colorés, avec leur nom et leur grappin. Ils se traversent : pas de collision entre joueurs.
  - Le **classement** s'affiche en haut à droite et se remplit à chaque arrivée.
  - À l'arrivée, un bandeau affiche la **place** (« 1re place ! ») et le temps.
  - Quand tout le monde est arrivé (ou 45 s après le premier), tous reviennent au salon. Le classement de la course y reste affiché et on peut relancer.
- **Pause en multijoueur** : le jeu ne s'arrête pas (les autres continuent). « Recommencer » est masqué, puisque la chute fait déjà réapparaître le pingouin. « Choisir un niveau » devient « Quitter la course ».
- **Déconnexions** :
  - Si un invité part, la course continue sans lui.
  - Si l'hôte part, les invités reviennent au salon avec le message « L'hôte a quitté la partie ».
  - Une partie refuse un joueur qui a une autre version du jeu, ou qui arrive pendant une course.
- **Technique** :
  - Nouvel autoload `src/autoload/NetSession.gd` : ENet sur le port 47230, annonces UDP sur le port 47231 une fois par seconde.
  - Chaque appareil simule son propre pingouin, donc **aucune latence sur ses commandes**. Il envoie son état 20 fois par seconde.
  - Les autres sont affichés avec 100 ms de retard volontaire, interpolés, pour rester fluides (`src/ui/race/RemotePenguin.gd`).
  - `RaceManager` impose le seed de l'hôte, désactive le fantôme et gère le compte à rebours.
  - `RaceHud` affiche le décompte et le classement.
- **Android** : permissions réseau ajoutées à l'export (internet, état du réseau / Wi-Fi, multidiffusion Wi-Fi).
- **Testé** avec deux jeux qui se connectent l'un à l'autre :
  - découverte automatique, puis connexion par IP ;
  - départ synchronisé et même terrain (même seed des deux côtés) ;
  - pingouins distants visibles et fidèles ;
  - classement identique des deux côtés, retour au salon, deux courses d'affilée ;
  - départ d'un invité et de l'hôte en pleine course.
- **Limites connues** :
  - Les records battus en multijoueur sont aussi enregistrés comme records solo, avec leur fantôme.
  - Certains Wi-Fi (entreprise, école, réseau invité) isolent les appareils : ni découverte ni connexion possible. Un partage de connexion depuis un téléphone marche en général.
  - Sur certains Android, la découverte automatique peut ne rien trouver. Taper l'IP fonctionne quand même.
  - Deux jeux sur le même PC : seul le premier voit les annonces, l'autre peut rejoindre via `127.0.0.1`.

## 14. Score (temps + figures) et caméra qui regarde devant (14/11, version 1.5)

**Score** : `SCORE = points de vitesse + points de figures`.
- **Points de vitesse** : 60 000 ÷ le temps en secondes (30 s → 2000 points). Plus on arrive vite, plus on en a. Constante `SPEED_POINTS` dans `RaceManager.gd`.
- **Points de figures**, comptés par `src/ui/race/TrickScore.gd`, qui observe la machine à états du pingouin sans la modifier :
  - **figure réussie** (son animation va jusqu'au bout) : +100 (Toupie, Boule, Étoile ninja, Carpe) ;
  - **vrille** (un tour complet en l'air avec les touches de rotation, hors grappin) : +150 par tour ;
  - **combo** : plusieurs éléments dans le même saut multiplient le total du saut (×2, ×3… jusqu'à ×5) ;
  - les points d'un saut sont **en jeu** pendant le vol. On les gagne à l'atterrissage, ou en passant l'arrivée en l'air. On les perd si on touche le sol en pleine figure (« Raté ! ») ou si on tombe dans le vide (« Chute… »).
  - Le barème est regroupé dans les constantes `TRICK_POINTS`, `SPIN_POINTS` et `MAX_COMBO`.
- **À l'écran** :
  - sous le chrono, le total des figures ;
  - en bas au centre, les figures en jeu (« Boule + Vrille ×2 »), puis « +500 COMBO ×2 » en jaune ou « Raté ! » en rouge ;
  - à l'arrivée, « Vitesse … + Figures … / SCORE … » et le meilleur score du niveau.
- Le **meilleur score** de chaque niveau est mémorisé dans `user://pinpouin.cfg` et affiché sur les boutons de course. Le record de **temps** et son fantôme ne changent pas.
- **Multijoueur** : le classement se fait au score (à égalité, au temps). Le temps reste affiché entre parenthèses. Une version 1.4 et une version 1.5 ne peuvent pas jouer ensemble.
- **Tuto Bateau** : un panneau « SCORE = vitesse + figures » au départ. Le panneau des rotations explique la vrille, celui des figures leurs points et le risque de les perdre, et un nouveau panneau explique les combos.
- **Testé en simulation** :
  - figures validées (+100 chacune) ;
  - figure non finie à l'atterrissage : points perdus ;
  - vrilles et combo ×2 (+600) sur « Hook, you fool ! » ;
  - points perdus en tombant ;
  - score envoyé et classé en multijoueur.
- ⚠️ **Sur le tuto, les sauts sont courts** (moins d'une seconde) : une figure passe, mais une vrille complète ou un combo demande un grand saut. Les panneaux le précisent.

**Caméra** (`AdaptiveCamera.gd`, nouveaux réglages dans l'inspecteur, groupes « Regard vers l'avant » et « Dézoom au-dessus des trous ») :
- **Regard vers l'avant** : plus le pingouin va vite, plus la vue avance. À pleine vitesse, il est à environ 25 % du bord gauche de l'écran (mesuré : 25-27 % à 1000 px/s). Avant, c'était l'inverse : le lissage de position de Godot faisait traîner la caméra, et le pingouin se retrouvait à droite. Le lissage intégré est maintenant coupé à l'horizontale, et c'est le décalage d'avance qui est lissé, avec une courbe douce et sans à-coup aux demi-tours. En chute, la vue descend un peu.
- **Au-dessus d'un trou** (aucun atterrissage prévu sur la trajectoire) :
  - la caméra lance 32 rayons autour du pingouin, à la portée du grappin (1200 px, `distance_max` de `Chain.gd`) ;
  - elle se recentre et dézoome pour montrer toutes les prises trouvées, jusqu'à un palier spécial ×0,55 (×0,65 sur mobile), utilisé uniquement dans ce cas ;
  - le pingouin reste toujours à l'écran, et le zoom garde les règles anti-nausée (paliers, re-zoom lent et retardé, rien ne bouge pendant le grappin).
- **Correction au passage** : le décalage tactile passait par `position`, qui tournait avec le pingouin pendant les vrilles. Il passe maintenant par `offset`, qui ne tourne pas. Le petit décalage de ±20 px de `Player._process` est remplacé par le regard vers l'avant (l'ancien code est conservé si `look_ahead_enabled = false`).

## 15. Multijoueur par Internet, sans serveur : code de partie (14/11, version 1.6)

Choix de l'équipe : pas de serveur à payer ou à gérer. C'est l'hôte qui ouvre la porte de sa box.

- **Côté hôte** :
  - dans le salon, après « Créer la partie », un bouton **« Ouvrir sur Internet »** ;
  - le jeu demande alors à la box d'ouvrir le port UDP 47230 vers cet appareil (protocole **UPnP**, classe `UPNP` de Godot) et récupère l'adresse Internet de la box ;
  - un **code de partie** de 8 signes s'affiche (ex. `KKEA-DAHQ`), avec un bouton « Copier ». Il suffit de l'envoyer aux amis par message.
- **Côté invités** : on tape le code dans le champ de « Rejoindre », qui accepte un code ou une adresse IP. Ensuite, tout est identique au Wi-Fi : salon, compte à rebours, pingouins en direct, score, classement.
- **Le code** contient l'adresse Internet de la box de l'hôte.
  - Il n'utilise que des signes sans ambiguïté (ni I/1 ni O/0) et ignore les majuscules et minuscules.
  - Un signe de contrôle détecte toute faute de frappe sur un signe : testé sur 5000 fautes, toutes détectées.
  - Fonctions `ip_to_code()` et `code_to_ip()` dans `NetSession.gd`.
- **En quittant**, le port est refermé sur la box.
- **Sans blocage** : la discussion avec la box (1 à 5 s) se fait en tâche de fond, le jeu ne se fige pas.
- **Messages clairs en cas d'échec** :
  - box sans UPnP, ou UPnP désactivé ;
  - connexion 4G ou adresse partagée (« CGNAT ») ;
  - port refusé ;
  - côté invité : code invalide, ou connexion impossible (« vérifie le code et que l'hôte a bien ouvert la partie »).
- **Par Internet**, les autres pingouins sont affichés avec 150 ms de marge au lieu de 100 ms, pour rester fluides malgré une connexion moins régulière.
- **Testé ici** :
  - codes : 20 000 adresses converties aller-retour sans erreur ;
  - connexion par code entre deux jeux (code de 127.0.0.1), avec une course complète ;
  - échec UPnP : message affiché, et la partie en Wi-Fi continue normalement ;
  - non-régression du multijoueur en Wi-Fi.
- ⚠️ **À tester en vrai** : il n'y a pas de box dans l'environnement de test. L'ouverture du port n'a donc pas pu être essayée sur une vraie box.
- **Limites** :
  - l'**hôte** doit être sur une box qui accepte l'UPnP. C'est souvent activé par défaut, sinon il faut l'activer dans l'interface de la box ;
  - l'hôte ne peut pas être en 4G ni derrière un CGNAT ;
  - les **invités** peuvent être n'importe où, 4G comprise.
  - Si personne ne peut héberger, il faudra un relais (noray ou GD-Sync, notés dans la feuille de route).
- **Si l'UPnP ne marche pas** mais que l'hôte ouvre lui-même le port UDP 47230 dans sa box, les invités peuvent taper directement son adresse IP publique à la place du code.

## 16. Aide, options, tremplins et partage de fantômes (14/11, version 1.7)

- **Pause pour lire dans le tuto** (demande de l'équipe) :
  - quand le pingouin arrive à un panneau, le jeu se met en pause et le texte s'affiche en grand au centre ;
  - on repart avec n'importe quelle touche, bouton de manette, clic ou toucher. Les appuis des 0,4 premières secondes sont ignorés pour éviter de fermer par erreur, et les touches maintenues (avancer) restent maintenues ;
  - le chrono s'arrête pendant la lecture : lire ne coûte pas de temps ;
  - à la reprise, le texte reste 6 s en haut de l'écran, comme avant ;
  - c'est `src/ui/ReadingPause.gd`. Il n'y a jamais de pause en multijoueur.
- **Aide en début de niveau** :
  - au départ de chaque niveau, une carte « C'EST PARTI ! » rappelle les commandes, avec les vraies touches du périphérique utilisé, et le principe du score, jeu en pause ;
  - pas sur le tuto, dont les panneaux expliquent déjà tout ;
  - désactivable : « Aide en début de niveau » dans les Options.
- **Écran Options** (bouton « Options » dans la sélection des niveaux, `src/screens/OptionsScreen.tscn`) :
  - aide en début de niveau, pause de lecture du tuto, course contre son fantôme, volume de la musique ;
  - tout est mémorisé dans `user://pinpouin.cfg` (`Settings.set_option`).
- **Échanger des fantômes, téléphone compris** :
  - « Copier » transforme son record en texte (environ 19 Ko pour 25 s) à coller dans un message (WhatsApp, SMS, Discord…) ;
  - l'ami copie le message en entier et clique sur « Coller le fantôme d'un ami » : le fantôme est vérifié puis ajouté (`RaceManager.export_ghost_text` / `import_ghost_text`) ;
  - un texte coupé, abîmé ou d'une autre version est refusé avec un message clair ;
  - le texte collé ne peut contenir que des données, jamais de code.
- **Tuto : 2 tremplins d'entraînement** après le plafond du grappin :
  - ils donnent environ 2 s de vol, assez pour une vrille ou un combo ; le sol continue dessous, donc aucun risque ;
  - un panneau les annonce et explique les combos ;
  - en simulation : une vrille validée à chaque saut (+150).
- **Bouton manette pour la figure** : croix directionnelle haut. Les panneaux et l'aide l'affichent tout seuls.
- **Corrigé au passage** : un nœud ajouté par code à la racine de l'arbre était pris pour un changement de scène par `RaceManager`, ce qui coupait le chrono. Seules les vraies scènes comptent maintenant.

## 17. Fond infini qui suit le niveau (14/11, version 1.8)

Demande de l'équipe : plus de coupure nette du fond, une boucle infinie qui suit les pentes et s'adapte à la forme du niveau. Tout est dans `src/levels/parallax/VerticalParallax.gd`, aucune image n'est modifiée.

- **Boucle horizontale infinie** : chaque plan se répète tous les 3200 px (largeur de l'image × échelle du sprite, `motion_mirroring`). Avant, les plans s'arrêtaient au bout de leur région de 70 000 px.
- **Plus de bords nets** :
  - le bas du ciel était coupé en ligne droite par la région du sprite (ligne 180 de l'image, alors que le dessin descend jusqu'à 200 avec un bord ondulé). La région est maintenant rallongée jusqu'au bord naturel du dessin, sans rien déplacer ;
  - le ciel est prolongé vers le haut avec sa couleur dominante ;
  - le glacier, qui est le plan le plus au fond (`z_index` -126), est prolongé vers le haut (brume) et vers le bas (sa dernière ligne étirée : les falaises continuent).
  - Ces prolongements sont des `Sprite2D` enfants, dessinés derrière l'image d'origine (`show_behind_parent`).
  - Les plans de devant ne sont pas prolongés vers le bas : ils cacheraient le glacier.
- **Le fond suit les pentes** :
  - la composition est fixe à l'écran : ciel et montagnes en haut, glacier en bas, avec le bas du glacier calé sur le bas de l'écran (`anchor_offset` pour la décaler) ;
  - la hauteur de référence suit la caméra en douceur (`follow_time` = 3 s) : sur une longue descente, le fond accompagne le niveau au lieu de rester en butée ;
  - les mouvements rapides (sauts, chutes, grappin) font toujours bouger les plans selon leur profondeur ;
  - l'ancien garde-fou « anti-vide », qui recalait le décor par à-coups, n'est plus nécessaire quand les images sont prolongées. Il reste actif si `extend_vertically` est coupé.
- **Réglages** (inspecteur du nœud `ParallaxBackground` de chaque niveau) : `infinite_horizontal`, `extend_vertically`, `follow_time`, `anchor_offset`, `extension_rows`, en plus des anciens.
- **Vérifié** sur Spaghetti, Nice Slope et le tuto, en courant tout le niveau : composition cohérente partout, aucun vide (couleur de fond de la fenêtre) détecté à l'écran.
- **Note** : l'ordre d'affichage des plans dépend de leur `z_index` dans les scènes (glacier -126 au fond, nuages -123, montagnes -120 devant), pas de leur ordre dans l'arbre.

## 18. Corrections après les tests de la 1.8 (14/11, version 1.9)

- **Menu pause absent dans Chill 917** : le niveau n'avait pas l'interface (`UserInterface.tscn`). Elle est ajoutée ; Échap, la manette et le bouton pause tactile fonctionnent.
- **Niveaux Chill vraiment infinis** (`src/levels/ChillLoop.gd`, nœud « BoucleInfinie » dans 704 et 917) :
  - au bout du terrain, Pinpouin tombait dans le vide ; la réapparition le relançait au même endroit, avec son élan, et il retombait en boucle ;
  - maintenant, le terrain (sols + boosts) est recopié bout à bout, la fin de chaque copie raccordée au début de la suivante. Deux copies sont toujours prêtes devant le pingouin, et celles laissées derrière sont supprimées ;
  - la limite de « chute infinie » suit le terrain qui descend ;
  - testé : passage du raccord sans choc ni mort, sur 704 et 917.
- **Pinpouin qui s'enfonce dans le sol (Chill 704)** :
  - les sols générés n'ont qu'un contour de collision (correction du bug vitesse → 0), donc un intérieur creux ;
  - un sol fait ~40 px d'épaisseur et le pingouin 20 px de haut. Dans 704, il apparaissait 20 px sous la surface et glissait sur le bord intérieur, dans la glace ;
  - `Player._unstick_from_ground()` le remonte maintenant sur la surface s'il se retrouve à l'intérieur d'un sol. Sur 5 niveaux testés, le cas ne se produit qu'au départ de 704 ;
  - au passage, la bordure texturée des sols retournés (pistes du haut de 704) dépassait de ~60 px au-dessus de la vraie surface : corrigé dans `sol.gd`.
- **Écran d'accueil sur mobile** :
  - les 5 images de l'écran (carrés de 256 px superposés) n'étaient pas agrandies de la même façon : le titre « couvrait » l'écran, le bouton « tenait » dans l'écran. Sur un téléphone, le bouton tombait sur le titre ;
  - `MainScreen.gd` les place maintenant toutes au même endroit, à la même taille, pour que pingouin, titre et bouton tiennent toujours dans l'écran ;
  - vérifié en 1024 × 720, 1280 × 720, 2400 × 1080 (téléphone 20/9) et 2048 × 1536 (tablette).
- **Fond « veines grises qui bougent à peine »** (régression de la 1.8) :
  - les prolongements des images étiraient une ligne de pixels : cela faisait de longues traînées. Ce sont maintenant des aplats unis de la couleur du bord ;
  - **échelle uniforme** : les images étaient agrandies ×10 en largeur et ×5 en hauteur, ce qui écrasait le pixel-art en traînées horizontales. Elles sont maintenant agrandies ×5 dans les deux sens : vrais sommets de montagnes, falaises du glacier lisibles ;
  - **vitesses de défilement par profondeur** : glacier au fond 0,2, nuages 0,35, montagnes devant 0,5, au lieu de 0,7 à 0,9 où les fonds défilaient presque aussi vite que la piste. L'effet vertical est un peu renforcé ;
  - réglages `readable_parallax`, `parallax_speeds` et `readable_vertical_strength` sur le `ParallaxBackground` de chaque niveau. `readable_parallax = false` remet l'ancienne échelle.

## 19. Physique : pump, vitesses max, panneau de réglage (14/11, version 1.10)

**Ce que les mesures ont montré** (pingouin lancé à 1500 px/s sur le tuto, 3 s) :

| Touches | 1.9 | 1.10 |
|---|---|---|
| rien | 1500 → 1600 | identique |
| avancer | 1500 → **700** | 1500 → 1600 |
| pump (après un atterrissage rapide) | 1500 → **980 d'un coup** | ~1480, entretenu |
| pump depuis 600 | plafonne à 980 | 1450 en 1,5 s |

- **« Avancer » freinait.** `CanMoveState` ramenait toujours la vitesse vers `running_speed` (500), au sol comme en l'air. Maintenant, avancer accélère jusqu'à 500 mais ne freine jamais un pingouin plus rapide dans le même sens. Appuyer dans le sens opposé freine toujours.
- **Le pump plafonnait à 980 px/s** (`max_speed × 1,4`, dans `PumpState`), d'où la perte de vitesse après un saut. Le nouveau pump (l'ancien calcul est gardé en commentaire) :
  - il accélère le long du mouvement : `pump_accel` (450 px/s²) sur le plat, plus `gravité × pente × pump_slope_bonus` en descente, et seulement `pump_uphill_factor` (35 %) en montée ;
  - il s'arrête d'accélérer à `pump_max_speed` (1450), mais ne fait jamais perdre de vitesse ;
  - chaque nouvel appui donne une impulsion de `pump_impulse` (+90 px/s) : c'est la sensation de boost.
- **Vitesses max « douces »** : au-delà de `ground_max_speed` (1450) au sol et de `air_max_speed` (1750) en l'air, on perd chaque seconde une part de l'excédent (`over_speed_drag`). Il n'y a plus de coupure brutale. Le grappin garde son propre plafond (`MAX_SPEED_HOOKED`).
- **Sensation de vitesse** : une traînée blanche apparaît derrière le pingouin au-delà de 1200 px/s (`speed_trail_from`, 0 = jamais).
- **Résultat sur un parcours type** (avancer + pump 1 s sur 2 + sauts, 20 s) :

| Niveau | Vitesse moyenne 1.9 | Vitesse moyenne 1.10 |
|---|---|---|
| Tuto | 759 px/s | 1233 px/s |
| Nice Slope | 925 px/s | 1504 px/s |
| Spaghetti | 821 px/s | 1227 px/s |

  Les réglages ont été choisis parmi 4 jeux d'essai, pour aller environ 1,6 fois plus vite sans dépasser ~2000 px/s. Graphique : `vitesse_avant_apres_1.10.png`.
- **Panneau de réglage** (`src/autoload/PhysicsTuner.gd`) :
  - **F2** en jeu ; en tactile, le bouton ⚙ s'active dans Options (« Panneau de réglage physique ») ;
  - 12 curseurs appliqués tout de suite et mémorisés (`user://pinpouin.cfg`, section « physique ») ;
  - courbe de vitesse des 10 dernières secondes ;
  - « Par défaut » remet les valeurs d'origine, « Copier » met tous les réglages en texte, à partager avec l'équipe pour les mettre par défaut dans le jeu.
- **Non-régression** : 7 niveaux × 2 modes de jeu automatiques, aucune chute brutale de vitesse et aucune mort inattendue. Le multijoueur est OK.
- ⚠️ **Équilibrage à vérifier** : sur « Hook, you fool ! », la simulation qui ne fait qu'avancer passe maintenant les trous sans grappin (avant : 3 morts au premier trou). Si ce niveau doit obliger à utiliser le grappin, il faudra élargir les trous ou baisser les vitesses max.
- Les records et fantômes faits avec l'ancienne physique restent rejouables, mais ils seront faciles à battre.

## 20. Grappin tactile : toucher l'écran = viser là (14/11, version 1.11)

- **Problème** (retour de test de la 1.8) : sur mobile, un appui sur le bouton GRAPPIN tirait toujours à 45° vers l'avant. On pouvait viser en glissant depuis le bouton, mais c'était peu pratique et peu compris.
- **Maintenant** (`src/ui/touch/TouchControls.gd`) :
  - **toucher n'importe où dans la zone de jeu**, hors boutons, lance le grappin **vers le point touché**. La direction est calculée dans le monde, en tenant compte du zoom et du décalage de la caméra ;
  - **maintenir le doigt** : rester accroché ; **relever** : se décrocher ;
  - une fois accroché, **glisser ce doigt loin** du point touché (au-delà de 90 px) fait **tirer** sur la corde, comme avec le bouton ;
  - une petite cible jaune marque le point touché, avec le cercle « glisse loin = TIRER » autour ;
  - le bouton GRAPPIN marche toujours comme avant (tap = avant-haut, glissé = direction) ;
  - un toucher sur le panneau de réglage physique (⚙) ne lance pas le grappin ;
  - `free_aim_enabled = false` remet le comportement de la 1.10.
- **Textes en tactile** : les panneaux du tuto et la carte d'aide disent maintenant « le doigt sur l'endroit visé » pour le grappin et « le doigt et glisse-le loin » pour tirer.
- **Testé** en simulant des doigts :
  - visée à 20°, 60°, 70°, 100° et 110° : le grappin part dans la bonne direction, à quelques degrés près (le pingouin avance pendant le tir) ;
  - sous le plafond du tuto, il s'accroche ; doigt relevé, il se décroche.
- **À tester sur un vrai téléphone** : le confort du geste, et vérifier qu'on ne lance pas le grappin par erreur en visant mal un bouton. Les boutons gardent une zone de toucher un peu plus large que leur dessin.

## 21. « Hook, you fool ! » : prises d'accroche centrées sur les trous (14/11, version 1.12)

- **Demande** : avoir les endroits où utiliser le grappin au centre des trous ; le premier était beaucoup trop à gauche.
- **Mesure sur la 1.11** :

| Trou | Bords | Centre | Prise(s) 1.11 | Prise(s) 1.12 |
|---|---|---|---|---|
| 1 | 19136 → 20264 | 19700 | 19214 (au bord) | **19700** |
| 2 | 39400 → 41628 | 40514 | 40328 | **40514** |
| 3 | 60764 → 63492 | 62128 | 62192 | **62128** |
| 4 | 82628 → 85356 | 83992 | 83356 et 84356 | **83537 et 84447** (aux tiers) |
| 5 (avant le half-pipe) | 104492 → 106620 | 105556 | 105620 et 106620 (sur le bord du half-pipe) | **105201 et 105911** (aux tiers) |

- **Cause** (`GroundGeneratorBlock.gd`) : la position des prises était calculée avec `gap[i]`, alors que le trou réellement creusé avant l'île i vaut `gap[i-1] + 64` (`sum_gap(i)` n'additionne que les trous 0 à i-1).
- **Correction** :
  - les îles ne bougent pas, donc même niveau et fantômes toujours valables ;
  - les prises sont maintenant réparties sur la largeur réelle de chaque trou, de la fin de l'île précédente au début de la suivante. Le nombre de prises par trou ne change pas.
- **Effet de bord voulu** : la simulation qui ne fait qu'avancer, sans grappin, retombe maintenant dans le premier trou. Le niveau redemande donc le grappin, ce qui répond aussi à la remarque de la 1.10 (« on passe les trous sans grappin »).

## 22. Équilibrage des scores + arrivée du half-pipe (14/11, version 1.13)

- **Mesure sur la 1.12** (bots `vitesse` = avancer + pump, `mixte` = + un saut/figure toutes les 3 s) : avec l'ancien barème `60 000 / temps`, la vitesse valait 3140 pts sur le Bateau (19 s) mais seulement ~900 pts sur les niveaux longs (66 s) ; les figures (100 à 150 pts) écrasaient tout sur les longs niveaux, même en arrivant 30 s plus tard.
- **Nouveau barème** (`RaceManager.speed_points(time, reference)`) :
  - temps de référence = distance départ → arrivée ÷ `REF_SPEED` (1250 px/s, vitesse moyenne mesurée) ;
  - points de vitesse = `SPEED_BASE` (3000) au temps de référence, ± `SPEED_PER_SECOND` (100) par seconde d'avance / de retard, jamais négatif ;
  - figures inchangées → règle simple : **1 seconde = 100 points = 1 figure**.
- **Meilleurs scores** : nouvelle section de config `scores_v2` (l'ancienne `scores` est ignorée, pas supprimée) ; les records de temps sont conservés.
- **Textes** : panneau SCORE du tuto, aide de début de niveau, écran de résultat (affiche le temps de référence).
- **Résultats 1.13** :

  | Niveau | vitesse | mixte |
  |---|---|---|
  | Bateau | 19.08 s → 3020 | 21.77 s → 2750 + 600 = 3350 |
  | Flat | 65.80 s → 3210 | 68.97 s → 2890 + 1900 = 4790 |
  | Corridor | 67.05 s → 3010 | 94.93 s → 230 + 2100 = 2330 |
  | Spaghetti | 32.60 s → 3060 | — |
  | Nice Slope | 53.53 s → 4370 | — |

  Des figures qui ne coûtent presque pas de temps rapportent gros ; des figures qui font perdre 28 s font perdre la course.
- **Bug trouvé au passage (Nice Slope)** : sans grappin, le pingouin pouvait rester collé en haut du mur vertical du half-pipe final, à 274 px de l'arche posée sur le deck. `FinishGate.trigger_offset_x` (nouveau, 0 par défaut) permet de décaler la ligne de détection : `HalfPipe` la descend au milieu de la courbe de droite et allonge la bande vers le bas. L'arche ne bouge pas.

## 23. Écran titre, multijoueur et interface responsive (14/11, version 1.14)

- **Écran titre « appuie pour jouer »** : sur téléphone, les boutons de volume le faisaient passer (Android les envoie comme des touches). Nouveau tri commun `Settings.is_continue_press()` : sur téléphone, seul un toucher (ou un bouton de manette) compte ; sur PC, toute touche sauf volume / média. Utilisé par l'écran titre, l'écran de fin et la pause de lecture du tuto. Au passage, une touche de volume en pleine course faisait passer en mode « clavier » et **cachait les boutons tactiles** : corrigé (`Settings.is_system_key`).
- **Attente avant le décompte** (multi) : Pinpouin était figé en l'air au départ, la corde du grappin plantée dans le sol (le grappin ne se cache que dans son propre `_process`, qui ne tournait pas). Il est maintenant posé sur la piste, incliné comme la pente, grappin caché (`RaceManager._freeze_player_for_start`), et un panneau « En attente des autres joueurs — 1 / 2 prêts — on attend Léo » s'affiche. L'hôte renvoie la liste à chaque joueur prêt.
- **Flèches vers les autres joueurs** (`src/ui/race/PlayerArrows.gd`) : chaque joueur hors écran a une flèche à sa couleur sur le bord gauche ou droit, à sa hauteur, avec son nom et l'écart en mètres (+ devant, − derrière). Le joueur juste devant et celui juste derrière ont une flèche plus grosse. `only_neighbours = true` n'affiche que ces deux-là. En tactile, les flèches restent dans la moitié haute (au-dessus des boutons).
- **Interface responsive** :
  - plus de bandes noires sur PC : l'écran s'étend dans les deux sens (`aspect = expand`, comme sur téléphone) ;
  - taille de l'interface automatique selon la hauteur physique de l'écran (`Settings.auto_ui_scale` : ×1 sur PC et tablette, jusqu'à ×1,4 sur un petit téléphone), multipliée par le nouveau réglage **« Taille de l'interface »** des Options (80 à 150 %) ;
  - menus : agrandis autant que possible sans que rien ne déborde (calcul sur la taille minimale du contenu, revérifié 2 fois par seconde : le salon grandit avec les joueurs). Le grand titre de la sélection des niveaux se réduit si l'écran est peu haut ;
  - en jeu : HUD, menu pause et pause de lecture agrandis via `src/ui/UiScaler.gd` (les ancrages restent justes). La vue du jeu elle-même ne change pas.
- **Vérifié** en captures : PC 1024 × 720, fenêtre large 1900 × 700, fenêtre haute 900 × 1100, téléphone 2400 × 1080 (menus, salon, attente, flèches, pause). Course réseau à 2 et course solo inchangées.

## 24. Écran de démarrage Pinpouin (14/11, version 1.15)

- **Demande** : remplacer le logo Godot du lancement par une image de Pinpouin qui se prépare. Sur 4 propositions, l'équipe a gardé la n° 4 et la n° 1, **affichées à la suite** :
  1. **pendant le chargement** (écran de démarrage du moteur, réglages `application/boot_splash/*`) : logo « Pinpouin le ninja » et Pinpouin sur fond bleu nuit (`sprites/screens/splash_boot_nuit.png`, 1920 × 1080). Fond uni de la même couleur que la bordure : il tient sur tous les formats d'écran. Filtre coupé (pixel-art net) ;
  2. **puis l'intro** (`src/screens/SplashIntro.gd`, lancée par `MainScreen.gd`) : fondu depuis la même couleur nuit vers « Pinpouin prêt au départ » — debout sur la banquise, sa corde et son grappin à ses pieds, igloo et glaçons (`sprites/screens/splash_intro_banquise.png`) — 1,5 s, puis fondu vers l'écran titre. Un appui la passe ; jouée une seule fois par lancement.
- Les deux images sont des **montages des sprites existants** (logo, Pinpouin, igloo, glaçons, grappin, fond) ; seuls la corde enroulée et le sol de glace sont dessinés en pixels. Aucun asset d'origine n'est modifié.
- L'image d'intro fait 432 × 180 pixels (plus large que le 16/9) et s'affiche en « remplir l'écran » : sur un téléphone allongé (20/9), ni bandes ni logo coupé.
- La scène principale reste `MainScreen.tscn`.

## 25. Choix des flèches en multi (14/11, version 1.16)

- **Options → « Flèches des joueurs (multi) »** : *Toutes* (défaut), *Devant et derrière seulement* ou *Aucune*. Mémorisé dans `user://pinpouin.cfg` (`Settings.player_arrows`).
- **Mode « devant et derrière »** : seul le joueur le plus proche devant et le plus proche derrière ont une flèche. Cas des bords : le 1er de la course n'a personne devant, il ne voit que la flèche de son poursuivant ; le dernier ne voit que celle du joueur qui le précède. Vérifié en captures (milieu de peloton, en tête, mode Aucune).
- Décisions de l'équipe : disposition actuelle des boutons tactiles validée par Léo ; point « banquise » clos.

## 26. Version navigateur pour itch.io + jeu plus léger (14/11, version 1.17)

- **Export Web** (preset « Web » ajouté, sans threads : marche sur itch.io sans réglage spécial). Dans le navigateur (`Settings.is_web`) : bouton Multijoueur masqué (ENet / UDP indisponibles), boutons « Dossier des fantômes » et « Quitter le jeu » masqués. Les fantômes et options sont gardés par le navigateur. Testé dans Chrome : démarrage, menus, course complète.
- **Symboles ★ ◀ ▶ ⚙ ↺ ↻** : dans le navigateur, ils s'affichaient en petits rectangles (pas de police système). Ajout de la police libre **DejaVu Sans** (`assets/font/`, licence à côté) comme police de secours de Roboto et de la police par défaut (`Settings._add_symbol_font_fallback`).
- **Jeu bien plus léger** : les 2 musiques WAV (58 Mo) sont maintenant compressées à l'import en **QOA** (réglage `compress/mode` de leur `.import`, fichiers d'origine intacts) → 11,7 Mo, qualité quasi identique. Les fichiers d'éditeur de l'extension SmartShape (thème d'interface 7,7 Mo, documentation) ne sont plus exportés dans le jeu. Données du jeu : 67 Mo → 13,7 Mo.
- **Kit itch.io** : captures, GIF de gameplay, image de couverture 630 × 500, texte de la page (doc projet `claude/page-itch-io.md`).

## 27. Arrivée sur l'arche, vrilles plus tolérantes (15/11, version 1.18)

- **Arrivée sur l'arche** (retour de l'équipe : « le niveau finit dans le half-pipe et pas dans la petite arche prévue à cet effet ») : la ligne d'arrivée est maintenant posée sur l'arche du bout de la dernière île (`sol.gd`, `_add_finish_at_arch`) — une FinishGate invisible au même endroit, avec son faisceau « ARRIVÉE » ; l'arche d'origine reste le visuel. Le half-pipe ne pose plus sa propre arrivée quand celle-ci existe (il reste en fin de niveau). Concerne Flat and fun, Corridor, Nice Slope, Hook you fool !, SlightOffset ; Tuto et Spaghetti inchangés. Le temps de référence du score se recalcule tout seul (distance plus courte). Testé : arrivée franchie sur Flat (62 s), Nice Slope (52 s), Corridor (62 s).
- **Vrilles** : un tour complet compte à partir de 320° (tolérance `SPIN_TOLERANCE_DEG = 40` dans `TrickScore.gd`), pour les saltos un peu courts, surtout au départ d'une pente montante.
- **Meilleurs scores** : ils sont bien sauvegardés d'une version à l'autre. Ils avaient été remis à zéro une seule fois, volontairement, en 1.13 (changement de barème, section `scores_v2`). Pas de nouvelle remise à zéro en 1.18 : les anciens meilleurs scores restent affichés, même si l'arrivée plus proche rend les nouveaux temps plus courts.

## 28. Le maître ninja fait un clin d'œil + tolérance des vrilles à 20° (15/11, version 1.19)

- **Vrilles** : tolérance ramenée à 20° (un tour compte à partir de 340°), valeur validée par l'équipe (40° était trop généreux).
- **Clin d'œil du maître ninja** (`src/ui/race/MasterWink.gd`) : à chaque figure ou vrille réussie (points validés à l'atterrissage), le maître passe la tête par le bord droit de l'écran, bandeau au vent, fait un clin d'œil et repart (~1,2 s). Désactivable dans **Options → « Clin d'œil du maître ninja »** (`Settings.master_wink`, activé par défaut).
  - Le code d'une ancienne version n'a pas été retrouvé dans l'historique git (aucune branche du dépôt ne le contient). Le dessin du maître, lui, existait : `sprites/screens/bad_penguin_1/2/3.png` (64 × 64, bandeau animé), utilisé par l'écran titre des toutes premières versions puis abandonné. Il est réutilisé tel quel.
  - Une image **ajoutée** : `bad_penguin_wink.png`, copie de `bad_penguin_1` avec un œil fermé.
- **Captures itch.io supplémentaires** : colisée, podium d'arrivée, pump, grappin, figure en l'air, clin d'œil du maître.

## 29. Figures bonus dans le half-pipe d'arrivée (15/11, version 1.20)

- **Demande** : à l'arrivée, avoir encore ~30 s pour faire des figures dans le half-pipe de fin, et que ces points comptent dans le score final.
- **Déroulé** (`RaceManager.finish_race` / `_complete_race`, constante `BONUS_TIME = 30`) :
  1. passer l'arche arrête le chrono : temps, record et fantôme sont fixés tout de suite ;
  2. un bandeau « ARRIVÉE ! 1:02.43 — BONUS HALF-PIPE : 30 s, tes figures comptent encore ! » affiche le compte à rebours ; `TrickScore` continue de compter ;
  3. à 0 s, une figure encore en l'air est validée, puis le score final (vitesse + toutes les figures) est calculé, enregistré et affiché ; retour au menu 4 s plus tard.
- Seulement sur les niveaux avec un half-pipe après l'arrivée (Flat, Corridor, Nice Slope, Hook you fool !, SlightOffset). Tuto et Spaghetti : comme avant. En multijoueur aussi : le score est annoncé aux autres à la fin du bonus (le classement au temps n'est pas touché).
- L'aide de début de niveau le signale (« Après l'arrivée : 30 s de figures BONUS dans le half-pipe ! »).
- **Deux sécurités ajoutées pour le bonus** :
  - un **mur invisible** au bout du deck de droite du half-pipe (`HalfPipe._add_end_wall`) : lancé à pleine vitesse, le pingouin sortait du half-pipe et tombait dans le vide au bout du niveau ;
  - pendant le bonus, une chute (par exemple dans le trou entre la dernière île et le half-pipe) fait **réapparaître sur le deck de gauche du half-pipe** (`RaceManager.bonus_respawn_point`), pas avant l'arrivée.

## 30. Panneau à l'envers dans Chill 704 (15/11, version 1.21)

- **Retour de l'équipe** : dans Chill 704, après la première boucle, un panneau « attention » apparaissait à l'envers sur la piste.
- **Cause** : les pistes du haut de 704 sont des sols retournés (`scale = (-1, -1)`). Leurs décors (panneau, igloo, glaçons…) sont posés sur la face d'origine, qui se retrouve dessous, tête en bas. Dans le niveau d'origine ces sols partent vers la gauche, hors de vue ; recopiés par la boucle infinie (`ChillLoop.gd`), ils arrivent devant le pingouin.
- **Correction** (`sol.gd`, `_is_flipped`) : un sol retourné ne pose plus ni décor ni panneau. Le tirage au hasard des décors est conservé (décor tiré puis libéré) pour que les autres sols gardent exactement les mêmes décors. Seul Chill 704 a des sols retournés ; aucun asset supprimé.

## 31. « Test enfant » : 4 bugs trouvés en jouant n'importe comment (16/11, version 1.22)

- **Demande** : tester le jeu « comme un enfant ».
- **Méthode** : un bot pose de vrais doigts virtuels sur un écran de téléphone simulé (2400 × 1080, paysage). Il tapote partout, garde le doigt collé, appuie sur les boutons au hasard, ne fait plus rien, martèle la pause… 2 profils (« petit » au hasard, « grand » qui a compris ▶) × 5 parties de 4 min sur les 6 courses + 2 parties sur Chill 704/917, soit 68 parties. Outil hors projet (`child_test.gd`).
- **Bugs trouvés et corrigés** :
  1. **L'appli se fermait toute seule** : en tapotant, l'enfant ouvrait le menu pause puis touchait « Quitter le jeu » dans plus d'une partie sur deux (37 parties sur 68). Désormais (`MenuPause.gd`) :
     - « Quitter le jeu » est masqué sur téléphone et tablette (on quitte avec le geste retour / accueil ; iOS interdit d'ailleurs aux applis de se fermer seules) ;
     - « Recommencer », « Choisir un niveau » / « Quitter la course » et « Quitter le jeu » (PC) demandent **deux touchers** : le 1er affiche « Sûr ? Touche encore » en orange pendant 3 s. Les scripts des boutons ne changent pas : leur signal est seulement rebranché derrière la confirmation. En multi, on ne quitte la session réseau qu'à la confirmation.
  2. **Erreur de script à chaque SAUT en l'air** (migration Godot 4) : en Godot 3, le `_ready()` de la classe parente était appelé automatiquement ; en Godot 4 non. `JumpingState`, `TrixState` et `HookingInAirState` n'appelaient pas `InAirState._ready()`, donc `coyote_timer` restait vide : appuyer sur SAUT dans ces états plantait la lecture des commandes de la frame (pump en l'air ignoré). Ajout de `super._ready()` comme dans les états au sol.
  3. **Doigt relevé pendant une pause ignoré** (`TouchControls.gd`) : un doigt posé (grappin lancé, ▶ tenu) au moment où une carte d'aide, un panneau du tuto ou le menu pause apparaît, puis relevé pendant la pause, n'était pas vu : à la reprise le grappin restait « tenu » tout seul. Un doigt connu est maintenant toujours relâché.
  4. **Centaines d'erreurs « slide »** (`TouchControls.gd`) : poser un doigt sur le bouton GRAPPIN pendant qu'un « grappin libre » (toucher dans le décor) était actif faisait planter le glissé de l'autre doigt. Le bouton reprend proprement la main, et relever l'ancien doigt ne décroche plus.
  - Bonus, PC tactile seulement (`Settings.gd`) : le tout premier toucher sur un PC à écran tactile pouvait laisser l'action « hook » appuyée pour toujours (clic souris émulé). L'action est relâchée quand le jeu passe en mode tactile.
- **Résultat après corrections** : 0 erreur de script, plus aucune fermeture d'appli, 116 fichiers OK.
- **Ce qu'un enfant arrive à faire** : ⚠️ le tableau publié avec la 1.22 était faux. L'outil de test ne voyait pas toujours que l'enfant avait quitté le niveau par le menu pause, et comptait alors l'arrivée d'un AUTRE niveau. Les bons chiffres (6 min par partie, même version) sont dans la section 32, colonnes « sans mode enfant ».

## 32. Mode enfant (16/11, version 1.23)

- **Demande** : un mode pour les enfants dans les paramètres, suite au « test enfant ».
- **Options → « Mode enfant (avance tout seul + aide) »** (`Settings.kid_mode`, coupé par défaut, mémorisé). Jamais actif en multijoueur. Tout est dans `src/ui/race/KidAssist.gd`, créé par `RaceManager` au début de chaque niveau solo :
  1. **Pinpouin avance tout seul** au sol, jusqu'à 650 px/s (◀▶ normal : 500). La poussée s'arrête si on appuie sur ◀, en l'air ou au grappin ; pentes, pump et grappin restent les seuls moyens d'aller plus vite.
  2. **Coup de pouce dans les creux** : coincé 4 s sans avancer, il reçoit une petite impulsion vers l'avant et le haut.
  3. **Pont magique** : après 2 chutes de suite dans le même trou, il réapparaît sur l'île suivante, avec le message « Coup de pouce ! ». Le trou est repéré par son bord (cherché au rayon depuis le dernier endroit sûr), et les prises de grappin « poisson » au-dessus des trous ne sont pas prises pour du sol.
  4. **Aide visuelle** : 6 s sans avancer, des cercles jaunes clignotent autour de ▶ et PUMP (tactile), ou un message rappelle les touches (clavier, manette).
  5. **Boutons tactiles plus faciles à toucher** : zone de toucher ×1,6 au lieu de ×1,25 (`TouchControls._button_at`).
  6. **Pause par appui long** : le bouton pause tactile doit être tenu 1 s, avec un anneau qui se remplit (`TouchControls.KID_PAUSE_HOLD`). La touche retour Android ouvre toujours la pause.
  7. **Carte d'aide courte** : « Pinpouin avance tout seul ! Sauter, Grappin, PUMP ».
- **Au passage** (menu pause) : sur téléphone, sans « Quitter le jeu », le bouton « Choisir un niveau » s'étirait sur deux hauteurs ; il garde maintenant la taille des autres.
- **Mesuré avec le bot enfant** (téléphone simulé, 6 min par partie, 5 parties par course et par profil) :

  | Course | Petit, sans mode | Petit, mode enfant | Grand, sans mode | Grand, mode enfant |
  |---|---|---|---|---|
  | Tuto Bateau | 4 / 5 | 5 / 5 | 5 / 5 | 5 / 5 |
  | Nice Slope | 1 / 5 | 5 / 5 | 2 / 5 | 4 / 5 |
  | Spaghetti | 1 / 5 | 5 / 5 | 1 / 5 | 5 / 5 |
  | Hook you fool ! | 0 / 5 | 3 / 5 | 0 / 5 | 2 / 5 |
  | Flat and fun | 0 / 5 | 5 / 5 | 0 / 5 | 4 / 5 |
  | Corridor | 0 / 5 | 5 / 5 | 0 / 5 | 4 / 5 |
  | **Total** | **6 / 30** | **28 / 30** | **8 / 30** | **24 / 30** |
  | Sorties du niveau par erreur (menu pause) | 24 | 0 | 21 | 4 |

  Sans le mode, l'enfant ouvre la pause en tapotant, et finit souvent par toucher deux fois « Choisir un niveau » ou « Recommencer » malgré la confirmation. Les 4 sorties restantes du profil « grand » viennent d'un doigt gardé plus d'1 s sur le bouton pause. Hook you fool ! reste le plus dur : le pont magique aide, mais l'enfant tombe encore souvent (le niveau est long).
- **À noter** : les records, temps et fantômes faits en mode enfant comptent comme les autres (le mode est pensé pour les petits, pas pour battre des records).

## 33. Retours de Léo, lot 1 (16/11, version 1.24)

- **Volume de la musique** (Options) : il ne faisait rien. Le lecteur de musique (`MusicController`) n'était branché sur aucun bus, donc sur « Master », alors que le curseur règle le bus « Music ». Il est maintenant branché sur « Music » (vérifié : curseur à 20 % = −14 dB sur ce bus).
- **« Vitesse gardée à l'atterrissage »** (`landing_speed_keep`, panneau F2) : 0,5 → **0,75** par défaut. Ce réglage date de la correction du bug vitesse → 0 (section 2) : à l'atterrissage contre une pente, Godot 3 effaçait toute la vitesse « écrasée » contre le sol. À 0,5, le pingouin en perdait encore la moitié à chaque bosse, d'où un petit « freeze » à répétition. Mesure (bot avance + pump, 30 s) : vitesse moyenne +3 à +12 % selon le niveau, aucune chute brutale. ⚠️ Un réglage déjà changé avec le panneau F2 reste prioritaire : bouton « Par défaut » du panneau pour prendre la nouvelle valeur.
- **Tutoriel** :
  - le bouton s'appelle « ★ Tutoriel ★ » (au lieu de « Tuto : Bateau ») ; même nom dans le salon multi et l'échange de fantômes. Le fichier du niveau ne change pas (`LevelBateau.tscn`) : records et fantômes conservés ;
  - nouvel ordre des panneaux : avancer → PUMP → SAUT → rotation en l'air → SCORE → grappin… (avant : avancer → SCORE → saut → pump → rotation). Les panneaux restent aux mêmes endroits, seuls les textes changent de place.
- **Un seul écran de démarrage** : le logo nuit (tête de Pinpouin masquée dans le rond du « i »). L'image « Pinpouin prêt au départ » n'est plus montrée ; il reste un fondu de 0,35 s de la couleur nuit vers l'écran titre. Image conservée, `SplashIntro.SHOW_INTRO_IMAGE = true` pour la remettre.

## 34. Deux modes de jeu : Chill et Score (16/11, version 1.25)

- **Demande** (retours de Léo, lot 2 + choix de Manu) : garder le jeu « compétition » tel qu'il est, avec des médailles, et ajouter le mode « relax » que préfère Léo (« Chill > score, Tricks > score »).
- **Choix du mode** : deux boutons **Chill / Score** sous « COURSES », dans la sélection des niveaux (`Settings.game_mode`, **Chill par défaut**, mémorisé). En multijoueur, l'hôte choisit le mode dans le salon (`NetSession.race_mode`, envoyé à tous avec le niveau et le seed). `Settings.is_chill()` donne le mode de la partie en cours.
- **Mode Chill** :
  - **arrivée d'origine, dans le half-pipe** : l'arrivée sur l'arche (1.18) n'est pas posée (`sol.gd`), c'est `HalfPipe.add_finish_gate` qui pose la sienne, comme avant la 1.18 ;
  - **pas de chrono, de record, de total de figures, de classement ni de fantôme** (rien n'est enregistré). Les figures réussies s'affichent quand même en jaune, et le maître fait son clin d'œil ;
  - **le niveau ne se ferme pas** à l'arrivée : bandeau « BRAVO ! Reste faire des figures autant que tu veux » et bouton **Menu** pour partir quand on veut (`RaceManager.free_ride`). Un toucher sur ce bouton ne lance pas le grappin (groupe `touch_block`, `TouchControls._blocked_by_ui`) ;
  - tuto (sans half-pipe) : « BRAVO ! » puis retour au menu au bout de 3,5 s, sans ralenti ;
  - en multi : pas de classement ; le bandeau indique combien sont arrivés, et tout le monde rentre au salon 60 s après la dernière arrivée (150 s au plus après la première), pour rider ensemble.
- **Mode Score** (le jeu de la 1.24, avec des médailles) :
  - arrivée sur l'arche, chrono, record, fantôme, **30 s de figures bonus** ;
  - **médailles mesurées par un bot** « bon joueur » (▶, PUMP dans les descentes, grappin au-dessus des trous ; hors projet, `medal_bot.gd`). Or = temps du bot arrondi à la demi-seconde au-dessus, argent = or + 25 %, bronze = or + 60 % :

    | Course | Bot | Or | Argent | Bronze |
    |---|---|---|---|---|
    | Tutoriel | 17,28 s | 17,5 s | 21,9 s | 28,0 s |
    | Flat and fun | 1:03,83 | 1:04,0 | 1:20,0 | 1:42,4 |
    | Corridor | 1:03,45 | 1:03,5 | 1:19,4 | 1:41,6 |
    | Nice Slope | 47,68 s | 48,0 s | 1:00,0 | 1:16,8 |
    | Spaghetti | 30,9 à 34,1 s (10 terrains) | 34,5 s | 43,1 s | 55,2 s |
    | Hook, you fool ! | estimé | 1:37,0 | 2:01,3 | 2:35,2 |

    Spaghetti : le terrain change à chaque partie, on garde le plus lent des 10 pour que l'or soit faisable partout. Hook you fool : le bot ne passe pas encore tous les trous au grappin (il reste suspendu ou tombe au 4e trou) ; temps extrapolé de ses meilleurs passages, à ajuster avec vos essais (`RaceManager.MEDAL_GOLD`).
  - **points de vitesse** (`RaceManager.speed_points`) : bronze 1000, argent 2000, or 3000, puis +100 par seconde gagnée sous l'or ; entre deux médailles les points évoluent en continu ; plus lent que le bronze : 0. Les figures s'ajoutent comme avant ;
  - **affichage** : pastille de la meilleure médaille au bout de chaque bouton de course (dessinée en code, `src/ui/MedalBadge.gd`) ; pendant la course, la prochaine médaille à décrocher à côté du record (« Or 1:04.00 ») ; à l'arrivée, « MÉDAILLE OR (nouvelle !) » ou le temps du bronze à battre ;
  - les meilleurs scores repartent à zéro (nouvelle section `scores_v3`, l'ancienne reste ignorée) ; records de temps et fantômes conservés ; médailles dans la section `medals` de `user://pinpouin.cfg`.
- **Durée du bonus** (question de Manu) : un bot « joueur correct » (avance dans le sens du mouvement, PUMP dans les descentes, une figure à chaque décollage) fait **environ 10 passages et 7 à 11 figures en 30 s** (700 à 1100 points), soit le tiers des points de l'or. **30 s est gardé** : assez pour s'amuser, sans que le bonus écrase le chrono. Constat au passage : un pingouin qui retombe à la verticale au fond du half-pipe s'y arrête net ; il faut appuyer sur ◀ ou ▶ pour repartir (le mode enfant le fait tout seul).
- **Plus de mur invisible** au bout du half-pipe (Léo), dans les deux modes : une chute après l'arrivée fait réapparaître sur le bord gauche du dernier half-pipe (`RaceManager.half_pipe_respawn_point`, utilisé par `Player._pick_respawn_sample`). Spaghetti a son half-pipe tout en bas, sous la fin des spaghettis : on y tombe après l'arrivée, comme avant.
- **Testé** :
  - bots en Score (Tutoriel, Flat, Nice Slope : or obtenu, bonus compté) ;
  - bots en Chill (Flat et Spaghetti : on reste 40 s dans le half-pipe, figures comptées ; tuto : retour au menu) ;
  - multi à 2 dans les deux modes (Score : classement et retour au salon ; Chill : pas de classement, retour au salon après la dernière arrivée) ;
  - bot enfant en Chill avec mode enfant ;
  - 0 erreur de script, 118 fichiers OK.

## 35. Fond « à la Alto's Odyssey » (16/11, version 1.26)

- **Retour de Léo** : sur les longues pentes, le fond « pète » encore ; proposition de Manu : garder nos images mais les afficher comme dans Alto's Odyssey.
- **Cause trouvée** (captures sur Nice Slope, Spaghetti et Corridor) : les 3 images glissaient en hauteur à des vitesses différentes. La grande bande sombre du bas de l'image des nuages apparaissait alors entre les montagnes et la brume (bande noire à bord droit). Et le cadrage calé sur le bas du glacier cachait presque toutes les montagnes.
- **Nouvelle mise en page** (`VerticalParallax.gd`, `alto_layout = true`) :
  - **composition fixe à l'écran** : le décor ne suit plus les pentes. Chaque image est placée à une hauteur choisie (`alto_rows`, en lignes de pixels de l'image) dans un écran de 180 lignes, centré verticalement ;
  - **nouvel ordre des plans** (z_index changés par le script, scènes intactes) : nuages au fond, glacier au milieu (sa brume passe au pied des montagnes), montagnes devant. La bande sombre des nuages reste toujours cachée ;
  - **échelle entière ×4** (`art_scale`, avant ×5) : 180 lignes d'image = 720 px. Pixels nets, et tout le dessin tient à l'écran : nuages, sommets, brume, falaises ;
  - **à peine de mouvement vertical** : léger décalage selon la profondeur pendant les sauts et les chutes, au plus 40 px, qui revient en 0,8 s (`alto_vertical_strength`, `alto_max_shift`, `alto_follow_time`) ;
  - **prolongements** : ciel vers le haut, falaises vers le bas, en aplats de couleur. Aucun vide, même sur un écran très haut (vérifié en 900 × 1100) ;
  - **légère brume de profondeur** sur les nuages, teintés à 12 % vers la couleur du ciel (`alto_haze`) ;
  - défilement horizontal inchangé : 0,2 / 0,35 / 0,5 selon la profondeur.
- **Vérifié** en captures toutes les 3 s sur toute la descente de Nice Slope et de Corridor : composition identique du haut en bas des pentes, plus de bande noire. Même rendu sur le Tutoriel, Chill 704, Chill 917, Flat, Hook you fool ! et Spaghetti.
- Aucune image modifiée ni supprimée. `alto_layout = false` (sur le `ParallaxBackground` d'un niveau) remet le fond de la 1.9.

## 36. PUMP en l'air = descendre plus vite (16/11, version 1.27)

- **Demande de Léo**, validée par Manu, **activée par défaut** : tant que PUMP est maintenu en l'air, la gravité est plus forte et Pinpouin redescend plus vite.
- `Player.air_pump_gravity` = **×2** (1 = désactivé) ; réglable en jeu dans le panneau F2 (« Gravité en pumpant en l'air », de ×1 à ×4).
- **Pas pendant le grappin** (il a sa propre physique) **ni en mode enfant** (les petits appuient sur PUMP au hasard). Le petit coup de pump en l'air d'origine (`InAirState`) est conservé.
- **Mesuré** sur un saut du Tutoriel lancé à ~850 px/s : 1,67 s en l'air et 935 px sans PUMP ; **0,92 s et 514 px** en gardant PUMP. Ça sert à écourter un saut trop long, à viser son atterrissage, et à « coller » à une descente pour garder l'élan. Revers : un saut écourté laisse moins de temps pour les figures.
- Temps des médailles inchangés : le bot de mesure ne pumpe qu'au sol.

## 37. Niveau Chill « Half-pipe » + figures visibles en Chill (16/11, version 1.28)

- **Demande de Léo** : « un level à mettre dans Chill avec juste un half-pipe ».
- **Niveau** : la scène `LevelHalfPipe.tscn` existait déjà dans le projet sans être au menu. Elle y est ajoutée : bouton « Half-pipe » dans le panneau CHILL, après 917.
  - Pas de ligne d'arrivée : nouvelle option `HalfPipe.with_finish = false`. On y fait des figures sans fin.
  - Menu pause ajouté (`UserInterface`), comme dans les autres niveaux.
  - Podium, décors et prises de grappin (blocs au-dessus) conservés.
  - Une chute par un bout fait réapparaître sur le bord gauche du half-pipe.
- **Figures visibles dans tous les niveaux Chill** (704, 917, Half-pipe) : avant, sans arrivée, il n'y avait aucun affichage. Maintenant, un HUD sans chrono ni score montre les figures réussies, et le maître fait son clin d'œil (`RaceManager._setup_tricks`, ride libre `free_ride`).
- **Testé** : bot qui fait des allers-retours avec une figure à chaque décollage : 60 s sans chute, figures comptées. 704 et 917 sans erreur. 118 fichiers OK.

## 38. Plafonds pour s'accrocher dans Chill 704 et 917 (16/11, version 1.29)

- **Retour de Léo** : « Les chill levels ont pas de plafond, donc c'est peu dynamique ».
- **Principe** (`ChillLoop.gd`, `_add_ceilings`) : au chargement, des plafonds de glace (des `sol` presque plats, comme celui du tutoriel) sont posés au-dessus de la piste.
  - Un plafond de 1600 px tous les 4200 px (`ceiling_length`, `ceiling_period`), pas dans les 1500 premiers / derniers px (`ceiling_margin`).
  - À 450 px au-dessus du point le plus haut de la piste sous lui (`ceiling_clearance`), comme le plafond du tutoriel : hors de portée d'un simple saut, à portée de grappin.
  - Incliné comme la piste en dessous.
  - Dans 704, pas de plafond là où une piste retournée sert déjà de plafond à portée de grappin (entre 150 et 1100 px au-dessus).
  - Ils sont dans « Plateforms » : la boucle infinie les recopie avec le reste.
  - `add_ceilings = false` sur le nœud `BoucleInfinie` pour les retirer.
- **Résultat** : 917 : 18 plafonds ; 704 : 21. Bot qui lance le grappin vers le haut toutes les 3 s pendant 60 s : 917 : 4 → 15 accroches ; 704 : 3 → 11 accroches ; aucune chute. 118 fichiers OK.
- **À vérifier en jouant** : les plafonds sont parfois juste au-dessus du haut de l'écran (on voit la corde partir hors champ). Si c'est gênant, baisser `ceiling_clearance` (ex. 380).

## 39. Boost de figure (16/11, version 1.30)

- **Demande de Manu** (après la vidéo d'Alto's Odyssey) : « un petit boost de vitesse quand on a réussi un trick », partout.
- **Principe** : quand les points d'un saut sont gagnés (atterrissage propre, `TrickScore.bank()`), le pingouin reçoit une poussée dans le sens de sa vitesse (`Player.trick_boost(combo)`).
  - +220 px/s pour une figure seule (`trick_boost_base`), +90 px/s par figure en plus du combo (`trick_boost_per_combo`) ; combo ×5 = +580 px/s.
  - Pendant 1,6 s (`trick_boost_time`), la vitesse max « douce » est relevée d'autant, puis redescend progressivement : sinon le frottement au-dessus de la vitesse max mangerait le boost.
  - Traînée rose, plus épaisse et plus longue, pendant le boost.
  - Réglable avec F2 (3 nouvelles lignes dans le panneau physique).
  - Partout : courses, Chill, half-pipe, mode enfant.
- **Médailles remesurées** : le bot « bon joueur » fait maintenant des figures pendant la course. Il simule sa trajectoire et ne tente une figure que si le vol dure plus de 1,1 s, et jamais au-dessus d'un trou (il lui faut le grappin). 0 figure ratée.

| Niveau | Or avant | Bot avec boost | Or 1.30 |
|---|---|---|---|
| Tutoriel | 17,5 s | 17,23 s | 17,5 s |
| Flat and fun | 64 s | 54,82 s | 55 s |
| Corridor | 63,5 s | 55,62 s | 56 s |
| Nice Slope | 48 s | 45,75 s | 46 s |
| Spaghetti | 34,5 s | 26,1 à 28,0 s | 28 s |
| Hook, you fool ! | 97 s (estimé) | non mesuré | 97 s |

- **À savoir** : une figure ratée (atterrissage pendant la figure) arrête net le pingouin 2 s (comportement d'origine, `StaggeredState`). Le boost rend donc les figures intéressantes mais risquées sur les petits sauts.
- **Testé** : 118 fichiers OK ; boost vérifié dans le half-pipe et dans les courses.

## 40. Gerbe de neige et de glace au sol (16/11, version 1.31)

- **Demande de Manu** : une traînée de neige ou de glace derrière Pinpouin, de plus en plus grosse avec la vitesse, au sol ; garder la traînée actuelle en l'air.
- **Au sol** (`Player._update_snow_spray`) : 3 gerbes de grains (`CPUParticles2D`, marche aussi dans la version navigateur) s'allument l'une après l'autre à 220, 650 et 1100 px/s (`snow_spray_speeds`).
  - 28, 56, puis 84 grains par gerbe (`snow_spray_amount`).
  - Grains carrés, pour coller au pixel art : blancs (neige) à bleus (éclats de glace).
  - Projetés vers l'arrière et vers le haut, en panache. Ils retombent avec la gravité et s'effacent.
  - Taille et vitesse de projection augmentent en continu avec la vitesse.
  - Roses pendant un boost de figure.
  - Seulement quand le pingouin glisse au sol : pas en l'air, pas accroché au grappin, pas sonné.
- **En l'air** : la traînée d'avant (blanche, rose pendant un boost) reste ; au sol elle s'efface.
- Aucun asset ajouté : le grain est une texture de 1 pixel créée en code.
- **Testé** : 118 fichiers OK ; captures à 500, 1370 et 1620 px/s ; temps du bot des médailles inchangé.

## 41. Niveau « Sans fin » (Chill) (16/11, version 1.32)

- **Idée de Manu** (vidéo d'Alto's Odyssey) : un niveau sans fin avec des trous qu'on passe d'abord en sautant, puis au grappin de façon normale, puis de façon plus subtile, avec des passages testés par des bots.
- **Niveau** : `src/levels/LevelEndless.tscn`, bouton « Sans fin » dans le panneau CHILL. Le terrain est fabriqué au fur et à mesure devant le pingouin par `src/levels/endless/EndlessGenerator.gd`, et libéré loin derrière (mémoire constante).
- **Un tronçon** = une île de glace (`sol`, longue de 3000 à 4600 px, en légère descente pour garder de la vitesse) suivie d'un trou :

| Trou | Largeur | Arrivée | Comment le passer |
|---|---|---|---|
| Saut | 450 à 800 px | 80 à 220 px plus bas | sauter au bord |
| Grand saut | 950 à 1450 px | 200 à 380 px plus bas | PUMP + sauter |
| Grappin | 2300 à 2700 px | 150 à 250 px plus haut | une prise au milieu |
| Grappin double | 4000 à 4500 px | même niveau | deux prises à enchaîner |
| Grappin montée | 1600 à 1900 px | 420 à 520 px plus haut | prise au-dessus de l'arrivée : lâcher dans la remontée |
| Plafond | 3800 à 4400 px | 100 à 200 px plus haut | s'accrocher au plafond, lâcher, se raccrocher plus loin |

- **Difficulté qui monte** (`_pick_type`) :
  - les 3 premiers trous sont des sauts ;
  - puis arrivent, dans l'ordre : grand saut (3e), grappin (5e), plafond (8e), grappin double (9e), grappin montée (12e) ;
  - les petits sauts deviennent plus rares ;
  - jamais deux fois de suite le même trou à grappin ;
  - les sauts s'allongent jusqu'à +15 %.
- **Chute** : réapparition au début de l'île d'avant le trou raté, avec un peu d'élan (`respawn_sample`, appelé par `Player._pick_respawn_sample`). Attention : en tombant, le pingouin dérive souvent sous l'île suivante ; on se sert donc de la dernière île où il a glissé, sinon on « sautait » le trou raté.
- **Carte d'aide** propre au niveau : sauter les petits trous, grappin sur les blocs de glace, lâcher quand Pinpouin remonte.
- **Ce que les bots ont appris sur le grappin** : avec une prise au-dessus, c'est un balancier rigide qui tire en plus vers la prise. La chaîne vole à 3000 px/s, donc à pleine vitesse il faut tirer environ 900 px avant la prise. Le bon moment pour lâcher : quand on remonte en avançant (vitesse verticale vers le haut > 45 % de la vitesse).
- **Validation par bots** (outil hors projet `endless_bot.gd`, 120 s par type de trou forcé) :

| Trou | Bot « saut seul » | Bot « saut + grappin » |
|---|---|---|
| Saut | 43/43 | 42/42 |
| Grand saut | 34/34 | 36/36 |
| Grappin | 0/19 | 17/21 |
| Grappin double | 0/19 | 15/15 |
| Grappin montée | 0/19 | 21/25 |
| Plafond | 0/20 | 11/11 |

  - Partie normale de 5 min avec le bot grappin : 41 îles, 8 chutes.
  - Mode enfant, bot qui ne saute jamais : 17 îles en 150 s grâce au pont magique, contre 1 sans le mode enfant.
- **Testé** : 120 fichiers OK ; captures de chaque type de trou ; panneau CHILL avec 4 boutons sur écran de téléphone.
- **Prochaine étape (1.33)** : mode Score du Sans fin (compteur de mètres, record, 3 vies en têtes de Pinpouin, médailles 1 / 3 / 5 km).

## 42. Sans fin en mode Score : mètres, 3 vies, médailles (16/11, version 1.33)

- **Choix de Manu** : 3 vies en têtes de Pinpouin ; médailles bronze 1 km, argent 3 km, or 5 km.
- **Où le trouver** :
  - bouton « ∞ Sans fin ∞ » dans les COURSES, qui suit le choix Chill / Score ;
  - le bouton « Sans fin » du panneau CHILL reste toujours en Chill (scène `LevelEndlessChill.tscn`, qui reprend `LevelEndless.tscn` avec `force_chill = true`).
- **En Score** (`src/levels/endless/EndlessScore.gd`, créé par le générateur) :
  - **Compteur** en haut au centre (en haut à droite, il y a le bouton pause tactile) : distance en mètres, record dessous, puis la médaille en cours et la suivante (« Argent à 3 km »).
  - **Distance** = point le plus loin atteint ; une chute ne fait pas reculer le compteur.
  - **1 m = 40 px**, à peu près la taille du pingouin (`PX_PER_METER`).
  - **3 vies** : 3 têtes de Pinpouin en haut à gauche, découpées dans le sprite du pingouin, sans image ajoutée. Chaque chute en grise une, et on réapparaît avant le trou. À la 3e chute : panneau « PLUS DE VIES ! » avec distance, record, médaille, et boutons Rejouer / Menu.
  - **Médailles** : « MÉDAILLE BRONZE ! » s'affiche en passant 1 km, de même pour 3 et 5 km. La meilleure médaille et le record (section `endless` du fichier d'options) s'affichent sur le bouton du menu en mode Score.
  - La carte d'aide du départ rappelle les 3 vies et les médailles.
- **Réglage de l'échelle aux bots** (parties complètes jusqu'à la 3e chute) :
  - bot « saut + grappin » : 3,4 à 8,9 km, l'or est atteint dans 4 parties sur 6 (comme les temps de l'or des courses, mesurés sur un bon joueur) ;
  - bot « saut seul » : 783 m, il s'arrête aux premiers trous à grappin, donc pas de bronze sans le grappin.
- **Testé** : 122 fichiers OK ; captures du compteur et de l'écran de fin ; menu sur écran de téléphone avec le 7e bouton ; le Sans fin du panneau CHILL reste sans vies même quand le mode Score est choisi.

## 43. Bruitages provisoires + médailles corrigées (16/11, version 1.34)

### Bruitages provisoires
- **Demande de Manu** : en attendant les vrais enregistrements de son ami, des bruitages générés par Claude d'après la liste « Pinpouin Le Ninja — Sons à enregistrer ».
- **Les sons** (`assets/sfx_provisoire/`) : entièrement calculés (bruit filtré, sinus, enveloppes), rien de récupéré ailleurs. Outil hors projet `gen_sfx.py`. 60 fichiers WAV mono 44,1 kHz, 5 Mo :
  - 25 sons, la plupart en 3 variantes, tirées au hasard et à une hauteur légèrement différente à chaque fois ;
  - 5 boucles : glisse, glisse rapide, vent en l'air, sifflement de vitesse, vent d'ambiance ;
  - les **voix** (hop, youhou, aïe, maître ninja), les applaudissements, la corde tendue et le freinage ne sont pas faits : des voix calculées sonneraient faux, c'est le travail de l'ami.
- **Lecteur** : autoload `Sfx` (`src/autoload/Sfx.gd`).
  - `Sfx.play("nom")` pour les sons courts ; `Sfx.loop("nom", volume)` pour les boucles, redemandées à chaque image et qui s'éteignent en douceur quand on ne les demande plus (pause, changement de niveau).
  - Bus audio « Sound », qui existait déjà sans être utilisé. Nouveau curseur **« Volume des effets »** dans les Options, sous la musique (`Settings.sfx_volume`), avec un « ding » d'essai.
  - Clic sur tous les boutons des menus, ajouté automatiquement.
- **Pour passer aux vrais sons** : déposer les WAV de l'ami dans `assets/sfx/` avec les noms de la liste (`saut_01.wav`, `saut_02.wav`… ou `glisse_boucle.wav`). Ils sont pris en priorité, sans toucher au code. Pour une boucle, régler *Loop Mode = Forward* dans l'import (fait pour les provisoires).
- **Où on les entend** :

| Moment | Son |
|---|---|
| Glisse au sol (plus fort avec la vitesse ; « rapide » au-delà de 1000 px/s) | `glisse_boucle`, `glisse_rapide_boucle` |
| En l'air (vent ; sifflement au-delà de 1300 px/s) | `vent_boucle`, `vitesse_boucle` |
| Fond sonore de tous les niveaux | `ambiance_vent` |
| Saut, atterrissage (plus fort si on tombait vite), appui sur PUMP au sol | `saut`, `atterrissage`, `pump` |
| Grappin : lancer, accroche, lâcher | `grappin_lancer`, `grappin_accroche`, `grappin_lacher` |
| Figure lancée, réussie, combo (de plus en plus aigu), vrille, figure ratée | `figure_whoosh`, `figure_ok`, `combo`, `vrille`, `figure_rate` |
| Chute dans le vide, réapparition | `chute`, `reapparition` |
| Décompte 3-2-1, GO (multi) | `decompte_bip`, `decompte_go` |
| Ligne d'arrivée, nouveau record, fin du bonus | `arrivee`, `record`, `bonus_fin` |
| Clin d'œil du maître | `maitre_clin` |
| Sans fin : médaille, plus de vies | `record`, `bonus_fin` |
| Boutons des menus | `ui_clic` |

- Testé : un bot sur Nice Slope déclenche glisse, glisse rapide, vent, sifflement, ambiance, atterrissage, pump, figures, figure ratée, clin d'œil et arrivée ; le temps du bot est identique avec et sans les sons.

### Médailles corrigées (important)
- En vérifiant les sons, le temps du bot était différent de celui mesuré en 1.30. Cause : le fichier d'options de la machine de test contenait d'anciens réglages du panneau F2, restés d'un essai précédent, qui rendaient le pingouin plus rapide. **Les temps de l'or de la 1.30 et l'échelle des mètres de la 1.33 avaient été mesurés avec cette physique-là**, pas avec celle des joueurs.
- Remesuré avec les réglages par défaut (fichier d'options effacé avant chaque partie, terrains au hasard pour Spaghetti). Or = meilleur temps du bot, avec ou sans figures, arrondi à la demi-seconde au-dessus :

| Niveau | Or 1.30 (faux) | Bot avec figures | Bot sans figures | Or 1.34 |
|---|---|---|---|---|
| Tutoriel | 17,5 s | 18,95 s | 19,12 s | 19 s |
| Flat and fun | 55 s | 63,60 s | 65,15 s | 64 s |
| Corridor | 56 s | 74,33 s | 66,40 s | 66,5 s |
| Nice Slope | 46 s | 49,07 s | 52,17 s | 49,5 s |
| Spaghetti | 28 s | 31,3 à 33,6 s | 32,55 s | 33,5 s |
| Hook, you fool ! | 97 s | — | — | 97 s (estimé) |

  - À noter : dans Corridor, faire des figures fait perdre du temps (atterrissages ratés) ; dans les autres niveaux, le boost fait gagner 1 à 3 s.
- **Sans fin** revalidé avec la vraie physique :
  - bot « saut seul » : 100 % des sauts, 0 % des trous à grappin ;
  - bot grappin : grappin 15/15, double 11/12, montée 17/17, plafond 8/8.
  - Échelle des mètres : le bot grappin faisait 6,9 à 10,9 km avant sa 3e chute. L'or serait atteint à chaque fois, donc **1 m = 55 px** au lieu de 40. Le bot fait alors 5,0 à 8,0 km (or 4 fois sur 5) ; le bot « saut seul » environ 670 m (pas de bronze sans grappin).
- **Leçon pour la suite** : avant chaque mesure aux bots, effacer `user://pinpouin.cfg` (réglages F2, records et fantômes) de la machine de test.

## 44. Ciel qui change de couleur (16/11, version 1.35)

- **Idée de Léo** (« un ciel qui change de couleur, dans l'esprit d'Alto »), lancée par Manu.
- **Sans fin** : le ciel suit la distance parcourue.
  - 0 m aube rosée, 1 km plein jour (couleurs d'origine), 3 km couchant orangé, 5 à 6,5 km nuit bleue avec étoiles et pleine lune, retour à l'aube à 8 km, et ainsi de suite.
  - Fondus doux. Le ciel suit le point le plus loin atteint : une chute ne fait pas revenir le jour.
  - La nuit, avec la lune et les étoiles, devient la récompense visuelle de ceux qui passent les 5 km (l'or).
- **Niveaux Chill** : ambiance fixe. 704 au petit matin, 917 au couchant, Half-pipe de nuit étoilée.
- **Comment** (`src/levels/parallax/SkyCycle.gd`, un nœud « Ciel » dans chaque niveau concerné ; `fixed_at` = ambiance fixe, en « mètres » du cycle) :
  - les 3 plans du fond sont teintés via leur `ParallaxLayer` (la teinte passe aussi à leurs prolongements) ;
  - le premier plan (îles, pingouin, décor) est teinté plus légèrement par un `CanvasModulate`, pour rester lisible ; au couchant, presque pas, pour que la glace reste bleue ;
  - la couleur du ciel derrière les images (couleur de fond du rendu) change aussi, et elle est remise d'origine en quittant le niveau ;
  - étoiles qui scintillent et lune dessinées en code (`SkyStars.gd`), entre les nuages et les montagnes ;
  - l'interface (HUD, boutons) n'est pas teintée.
- **Aucune image ajoutée ni modifiée.** Les autres niveaux (courses) gardent le ciel d'origine.
- Palette réglable en tête de `SkyCycle.gd` (`KEYS` : mètres, teinte du fond, teinte du premier plan, couleur du ciel, nuit).
- **Testé** : 125 fichiers OK ; captures des 4 moments du Sans fin et des 3 niveaux Chill.

## 45. Fantôme du Sans fin et défis entre amis (16/11, version 1.36)

- **Demande de Manu** : courir contre son meilleur essai dans le Sans fin, sur le même terrain, et pouvoir défier un ami.
- **Mode Score seulement** (comme les fantômes des courses ; rien ne change en Chill ni en multi).
- **Enregistrement** : la partie est enregistrée comme celle d'une course (30 positions par seconde, même `GhostPenguin.gd`). À la fin de la partie (plus de vies), elle devient le fantôme si elle est allée **plus loin** que tous les fantômes du niveau.
  - Le fichier garde la distance, rangée en `time = -mètres` : « le plus petit temps » de `load_best_ghost` est ainsi le fantôme allé le plus loin, sans toucher au code des courses.
  - Il garde aussi la **graine du terrain** : la partie suivante a le même terrain que le fantôme.
- **En jeu** :
  - le fantôme bleu glisse à côté, avec l'étiquette « fantôme 330 m » ;
  - sous le compteur, l'écart : « Fantôme : 34 m devant / derrière / à côté de toi ! » (le fantôme est vite hors de l'écran dans ce niveau) ;
  - carte d'aide : « Ton FANTÔME glisse avec toi : il est allé jusqu'à … m, même terrain ! ».
- **Écran de fin** : « Fantôme : 330 m (encore 258 m) » ou « C'est ton nouveau fantôme ! ». Trois boutons :
  - **Rejouer** : le même terrain que la partie qu'on vient de finir (avec le fantôme s'il a été fait sur ce terrain) ;
  - **Nouveau terrain** : terrain neuf, sans fantôme ;
  - **Menu**. En revenant par le menu, on retrouve le terrain du fantôme.
- **Défi entre amis** : l'échange de fantômes des Options marche aussi pour le Sans fin (ligne « Sans fin   330 m », bouton Copier). Coller le texte d'un ami : « Défi ajouté : Sans fin, 330 m ». S'il est allé plus loin que le sien, on glisse contre lui, sur son terrain.
- **Corrigé au passage** : la carte d'aide du Sans fin en mode Score avait le titre « GLISSE TRANQUILLE » (défaut de la 1.33) ; elle dit maintenant « C'EST PARTI ! ».
- **Fichiers** : `RaceManager.gd` (`_start_endless_ghost`, `save_endless_ghost`, `endless_ghost_meters`, `endless_new_terrain`, `endless_replay_seed`), `EndlessScore.gd` (écart, écran de fin), `OptionsScreen.gd` (`RACES` + affichage en mètres).
- **Testé** : 125 fichiers OK ; bot : partie 1 enregistre le fantôme, partie 2 le charge sur la même graine ; Nouveau terrain → graine neuve sans fantôme, Rejouer → même graine, menu → terrain du fantôme ; export puis import du texte (« Défi ajouté : Sans fin, 330 m »).

## 46. Un seul menu pour tous les niveaux (21/11, version 1.37)

- **Demande de Manu** : plus de panneau « CHILL » à droite ; tous les niveaux dans la liste COURSES, et le choix Chill / Score s'applique à chacun.
- **Nouvelle liste** (`LevelSelectionScreen.tscn`) : les 10 boutons sont dans une grille de deux colonnes (nœud `Grid`, un `GridContainer`), dans cet ordre : Tutoriel, Flat and fun, Corridor, Nice Slope, Hook you fool !, Spaghetti, 704, 917, Half-pipe, ∞ Sans fin ∞. Sur une seule colonne, la liste aurait été trop haute : l'écran aurait tout rétréci sur téléphone.
- **Les modes** :
  - les 6 courses avec arrivée et le Sans fin suivent le choix Chill / Score comme avant ;
  - 704, 917 et Half-pipe n'ont pas d'arrivée : ils restent en glisse libre dans les deux modes. En Score, leur bouton affiche « · glisse libre » et le texte sous les boutons le rappelle (`FREE_RIDE_LEVELS` dans `LevelSelectionScreen.gd`).
- **Ancien panneau CHILL** : masqué (`visible = false`), pas supprimé. Son étiquette CHILL d'origine et le bouton vers `LevelEndlessChill.tscn` (Sans fin toujours en Chill) y restent. Ce bouton faisait doublon avec « ∞ Sans fin ∞ » en mode Chill.
- Boutons élargis à 380 px et séparateurs « · » resserrés : en mode Score, la médaille au bout du bouton ne mord plus sur le texte.
- **Testé** : 125 fichiers OK ; captures en Chill et en Score (avec records, points et médailles sur tous les boutons) en 1280 × 720, 1024 × 720 et 2400 × 1080.

## 47. Bouton « Menu » retiré du bandeau d'arrivée Chill (21/11, version 1.38)

- **Retour de Manu** : en mode Chill, à l'arrivée, le bouton « Menu » du bandeau « BRAVO ! Reste faire des figures autant que tu veux » ne marchait pas, alors que le menu pause (Échap) permet déjà de partir.
- **Changement** (`RaceHud.show_chill_finish`) : le bouton est retiré ; le bandeau dit à la place « (pour partir : menu pause) ». En multi, le bandeau ne change pas (retour au salon ensemble).
- Pour partir : Échap, bouton pause tactile ou manette → « Choisir un niveau ».
- **Testé** : 125 fichiers OK ; capture du bandeau.

## 48. Boutons de fin de partie du Sans fin qui ne répondaient pas (21/11, version 1.39)

- **Retour de Manu** : à la fin d'une partie du Sans fin (« PLUS DE VIES ! »), les boutons Rejouer, Nouveau terrain et Menu ne marchaient pas. C'était aussi la cause du bouton « Menu » de l'arrivée Chill retiré en 1.38.
- **Cause** : le menu pause (`MenuPause`, calque 60) est un `Control` qui couvre tout l'écran. Même caché (seul son fond `PauseOverlay` est masqué), il attrapait la souris par défaut (`mouse_filter = STOP`) et passait au-dessus du HUD (calque 36). Il mangeait donc tous les clics destinés aux boutons du HUD. Trouvé en simulant un clic : le contrôle sous la souris était `MenuPause`, pas le bouton.
- **Correction** (`MenuPause.gd`) : `mouse_filter = IGNORE` sur ce nœud. Quand la pause est ouverte, c'est `PauseOverlay` (plein écran) qui reçoit les clics, comme avant.
- **Testé** (clics de souris simulés) : Rejouer (même terrain), Nouveau terrain (terrain neuf), Menu (sélection des niveaux), et « Reprendre » du menu pause ; 125 fichiers OK.

## 49. Atterrissages comme en skate : pattes, nose, chute (21/11, version 1.40)

- **Demande de Manu** : Pinpouin ne doit plus retomber toujours de la même façon. Glisser debout sur les pattes ; un « nose » comme en skate (atterrir le bec en avant, en restant allongé) ; une vraie chute s'il retombe sur le dos, avec une roulade et une petite explosion de neige pour cacher le passage dos → fesses.
- **Choix de Manu** (questions posées avant de lancer) :
  - pattes : il reste debout jusqu'au prochain saut, **juste visuel** (même vitesse) ;
  - nose : **« NOSE ! » + points + petit boost**, comme une figure réussie ;
  - chute : **roulade puis assis étourdi 1 s** ;
  - tolérance **généreuse** : chute seulement au-delà de 120° de travers par rapport à la pente.
- **Comment c'est mesuré** (`src/actors/LandingStyle.gd`, créé par `Player._ready`, appelé par `Player._physics_process` juste après le mouvement) :
  - à chaque image en l'air, on garde l'écart entre l'angle du pingouin et celui de la pente sous lui (rayon vertical, indépendant de sa rotation), **avant** que `InAirState` ne le redresse tout seul en approchant du sol ;
  - au contact, cet écart décide : plus de 120° → chute ; bec en avant de plus de 35° → nose ; sinon → pattes ;
  - les deux capteurs de sol tournent avec le pingouin : sur le dos, ils regardent le ciel. C'est donc le contact du corps (`move_and_slide`) qui détecte la chute ;
  - seul un **vrai sol** compte (surface tournée vers le haut). Bug trouvé en test et corrigé : à l'envers sous une île, les capteurs touchaient le dessous de l'île, et ça déclenchait une fausse chute en plein vol ;
  - pas de nose ni de chute pendant le grappin. Une figure pas finie à l'atterrissage reste la « figure ratée » d'avant (2 s sonné), sauf sur le dos, où c'est la chute.
- **Pattes** : nouvelle animation `glide_feet` avec le dessin de Pinpouin debout déjà dans le jeu (`Ninja-Chinstrap_idle.png`, aucune image ajoutée). Il se penche un peu en arrière quand il va vite, avec un léger rebond, et se tasse quand on tient PUMP. Les états au sol (glisse, course, pump) passent par `Player.play_ground_anim()`, qui choisit debout ou à plat ventre. Au départ d'un niveau, il est à plat ventre, comme avant.
- **Nose** : à plat ventre (la glisse d'origine). `TrickScore` ajoute « Nose » (`LandingStyle.NOSE_POINTS` = 50) aux figures du saut : il compte dans le combo, s'affiche « +… NOSE ! » et donne le boost de figure.
- **Chute** (`src/states/CrashState.gd`, nouvel état de la machine à états) :
  - explosion de neige au contact (gros paquets lents qui masquent le pingouin + éclats rapides), qui part avec l'élan du pingouin ;
  - roulade 0,5 s avec le dessin « boule » de la figure Boule, qui tourne sur lui-même ; le pingouin freine et se remet dans le sens de la pente ;
  - deuxième petit nuage au moment où il s'assoit, pour cacher le passage boule → assis ;
  - puis 1 s assis étourdi, avec les étoiles (`StaggeredState` accepte maintenant une durée et un dessin imposés : `next_time`, `next_anim`) ;
  - les points du saut en cours sont perdus (« Chute ! »).
- **Mode enfant** : pas de chute ; un atterrissage sur le dos remet Pinpouin sur ses pattes.
- **Testé** :
  - bot qui retombe exprès à 0° (pattes), 59° (nose) et 167 à 177° (chute) : bon classement, captures de chaque cas ;
  - temps du bot des médailles identiques à la 1.34 (Tutoriel 19,12 s, Nice Slope 52,17 s, Flat 1:05,15) : aucun nose involontaire ;
  - bot grappin du Sans fin : grappin 20/20, double 15/15, montée 25/25, plafond 11/11, aucune chute après un lâcher de grappin ;
  - 127 fichiers OK.
- **À régler en jouant** (en tête de `LandingStyle.gd`) : `CRASH_ANGLE_DEG` (120), `NOSE_ANGLE_DEG` (35), `NOSE_POINTS` (50) ; durées dans `CrashState.gd` (`ROLL_TIME` 0,5 s, `DIZZY_TIME` 1 s).

## 50. Tuto par ateliers, mené par le maître ninja (21/11, version 1.41)

- **Demande de l'équipe** : ajouter les nouveautés au tuto, le rendre plus long, et faire refaire chaque action en boucle jusqu'à ce qu'elle soit réussie.
- **Choix de l'équipe** (questions posées avant de lancer) :
  - **3 réussites** pour les gestes de base, **1 ou 2** pour les gestes durs ;
  - un bouton **« Passer » après 5 échecs** dans le même atelier ;
  - les consignes données par **le maître ninja, dans des bulles** ;
  - pour finir, une **petite course chronométrée avec médaille**.
- **Les 9 ateliers**, dans l'ordre (`workshop_specs`, en tête de `BateauGenerator.gd`) :

  | # | Atelier | À réussir | Comment c'est reconnu |
  |---|---|---|---|
  | 1 | PUMP | 3 | PUMP tenu au sol dans une descente ≥ 0,25 s (ou chaque 0,7 s sans relâcher) |
  | 2 | Saut | 3 | un saut suivi d'un atterrissage sans chute |
  | 3 | Sur les pattes (3 tremplins) | 3 | atterrissage « pattes » après ≥ 0,6 s en l'air |
  | 4 | Nose (2 tremplins) | 2 | atterrissage « nose » |
  | 5 | La chute (1 tremplin) | 1 | atterrissage sur le dos, fait exprès pour voir ce qui se passe |
  | 6 | Figures (2 tremplins) | 2 | un saut validé avec une figure |
  | 7 | Combo (1 tremplin) | 1 | un saut validé avec au moins 2 éléments (figure, vrille, nose) |
  | 8 | Grappin au plafond | 1 | accroché ≥ 1 s au plafond en tirant ≥ 0,3 s |
  | 9 | Balancier (grand trou + bloc de glace) | 1 | de l'autre côté du trou, au-dessus du sol |

- **Déroulé d'un atelier** (`src/levels/tutorial/TutorialCoach.gd`) :
  - en entrant, le maître donne **une** consigne avec les vraies touches du joueur. Le jeu se met en pause le temps de lire si l'option « Pause pour lire les panneaux du tuto » est active (comme avant) ;
  - un compteur à ronds s'affiche **sous Pinpouin** (`SuccessCounter.gd`) : là où le joueur regarde. Il était d'abord au-dessus, mais passait derrière la bulle quand la caméra met le pingouin en haut de l'écran ;
  - chaque réussite remplit un rond (« +1 ! ») ; atelier réussi → clin d'œil du maître, « RÉUSSI ! » ;
  - **échec** = arriver au bout de l'atelier sans assez de réussites, tomber dans le trou, chuter sur le dos (hors atelier « chute ») ou ne pas finir une figure. Le maître donne alors un **indice plus précis** (une phrase différente à chaque échec) ;
  - au bout de l'atelier : **retour au début** (la boucle), avec l'élan qu'on avait en entrant. Les réussites déjà faites sont **gardées** : la boucle redonne de la place pour finir, elle ne punit pas ;
  - après 5 échecs : bouton **« Passer cet atelier ▶▶ »** sous la bulle (Tab au clavier, Back à la manette, ou toucher). Il est testé avant les boutons tactiles, pour que toucher le bouton ne lance pas aussi le grappin.
- **Le maître ninja** (`src/levels/tutorial/MasterBubble.gd`) : le dessin déjà dans le jeu (`bad_penguin_1/2/3` + `bad_penguin_wink`, ceux du clin d'œil) en haut à gauche. Son bandeau flotte quand il parle, et il fait un clin d'œil à chaque atelier réussi. Bulle dessinée en code, aux couleurs du HUD : **aucune image ajoutée**. Pendant les ateliers, le chrono est caché, la place est libre.
- **Course finale** : sur la ligne de départ (panneau « COURSE FINALE, le chrono part ici »), départ lancé. `RaceManager.start_tutorial_final()` :
  - remet le chrono et les points de figures à zéro ;
  - lance l'enregistrement du fantôme et le fantôme lui-même ;
  - le maître descend sous le chrono, puis s'efface au bout de 4 s.
  
  Le parcours compte 3 tremplins et un petit trou à sauter. Or : **13,5 s** (bot : 13,28 à 13,55 s), argent 16,9 s, bronze 21,6 s. Une chute dans le petit trou fait réapparaître juste avant ce trou, jamais derrière la ligne de départ.
- **La piste** (`BateauGenerator.gd`) :
  - construite à partir de la liste des ateliers : changer la longueur d'un atelier recale tout le reste ;
  - elle n'est plus d'un seul morceau : elle est coupée par des trous (`gaps`), et `surface_y(x)` lit le bon morceau ;
  - le grand trou du balancier reprend les mesures du trou « GRAPPIN » du Sans fin (2400 px, autre bord 200 px plus haut, bloc de glace au milieu, 600 px au-dessus), réglé aux bots : un saut seul ne passe pas ;
  - les tremplins passent de 35° à **28°**. Lancé à pleine vitesse, un tremplin à 35° faisait voler ~3700 px et passer par-dessus le tremplin suivant. À 28°, on vole ~2 s, assez pour une figure suivie d'un nose ;
  - les anciens panneaux d'explication deviennent de simples panneaux d'entrée « ATELIER 3 · SUR LES PATTES » (`TutorialSign.announce = false` : ni pause ni bandeau).
- **Déjà fait une fois ?** Le tuto s'en souvient (`user://pinpouin.cfg`, section `tutorial`). Au retour, le bouton est là dès l'accueil (« Aller à la course ») et dans chaque atelier.
- **Mode enfant** : 1 réussite suffit partout, « Passer » après 2 échecs, pas d'atelier « chute » (on ne chute jamais en mode enfant).
- **Multijoueur** : pas d'ateliers ; le tuto reste une course du départ à l'arrivée.
- **Anciens records du tuto** : le chrono ne couvre plus le même parcours. La médaille et le meilleur score de l'ancien tuto sont effacés une seule fois (`migrations/tuto_141`). Les anciens fantômes sont ignorés : seuls ceux marqués `tuto = 2` sont lus.
- **Petits ajouts ailleurs** :
  - `Player.teleport_to()` : retour au début de l'atelier, avec un fondu ;
  - `Player._pick_respawn_sample()` : demande d'abord au tuto ;
  - `TrickScore.last_bank_items` : les noms des éléments du dernier saut validé ;
  - `RaceHud.set_tutorial_intro()`.
- **Testé** :
  - bot qui joue tout le tuto : 9/9 ateliers, ~83 s jusqu'à l'arrivée, médaille d'or ;
  - bot qui rate exprès un atelier (nose, grappin, balancier) : boucle ou réapparition, indices, « Passer » au 5e échec, puis la suite normalement ;
  - modes enfant, Chill et « déjà fait » : OK ;
  - captures de l'accueil, d'un atelier, des échecs avec « Passer », de la course finale ;
  - temps des autres niveaux au bot inchangés (Flat 1:05,15, Nice Slope 52,17 s) ;
  - 130 fichiers OK.
  
  Deux bugs trouvés par les bots et corrigés :
  - en tombant dans le trou, le pingouin pouvait dériver sous l'autre bord et l'atelier « balancier » se validait ;
  - le petit trou de la course finale était trop dur à passer sans sauter : il est maintenant plus court et plus bas.
- **À régler en jouant** :
  - longueurs, tremplins et textes dans `workshop_specs` ;
  - seuils en tête de `TutorialCoach.gd` (`FAILS_BEFORE_SKIP`, `PUMP_STROKE_TIME`, `FEET_MIN_AIR`, `HOOK_MIN_TIME`…) ;
  - course finale : `final_length`, `final_ramps`, `final_gap_*`.

## 51. Grappin du tuto qui ne validait pas + atterrissage sur le ventre (21/11, version 1.42)

- **Retour de l'équipe** (vidéo) : dans l'atelier GRAPPIN du tuto, « je me balance pourtant ça ne marche pas ».
  - **Cause** : la réussite demandait la pointe du grappin à plus de 100 px au-dessus du pingouin. Or en se hissant ({pull}), Pinpouin arrive juste sous le plafond : le compteur de temps repartait à zéro à chaque image. Il fallait aussi obligatoirement tirer : se balancer sans tirer ne comptait jamais.
  - **Correction** (`TutorialCoach.gd`) : réussite après **1 s accroché au plafond en tout**, en se balançant ou en tirant, même en plusieurs fois. Consigne et indices du maître réécrits (« tu peux te balancer ou tirer : les deux comptent »).
  - Le bot passait, lui, parce qu'il s'accrochait de loin et tirait toujours. Il est maintenant testé aussi sans tirer.
- **Atterrissages** (`LandingStyle.gd`), demande de l'équipe : « si on atterrit sur le ventre, on glisse sur le ventre comme avant ; on n'est debout que si l'on tombe sur les pattes ».

  | Angle avec la pente juste avant le sol | 1.40 / 1.41 | 1.42 |
  |---|---|---|
  | bec en avant > 35° | nose (ventre + points) | nose (inchangé) |
  | entre −30° et +35° (à plat) | debout | **sur le ventre** (glisse d'origine) |
  | bec relevé de 30° à 120° (pattes vers le sol) | debout | **debout** |
  | au-delà de 120° | chute | chute (inchangé) |

  - Nouveau style d'atterrissage `"belly"` (signal `Player.landed`) ; réglage `FEET_ANGLE_DEG` = 30.
  - Atelier « SUR LES PATTES » du tuto : il faut maintenant relever le bec avec {rotate_trigo} avant de toucher le sol (consigne et indices réécrits).
- **Testé** : bot du tuto complet, avec et sans tirer au grappin : 9/9 ateliers, or à la course finale ; captures d'un atterrissage à plat (ventre) et bec relevé (debout) ; temps de Nice Slope au bot inchangé (52,17 s) ; 130 fichiers OK.

## 52. Défi figures chronométré : 704, 917 et Half-pipe en mode Score (21/11, version 1.43)

- **Demande de l'équipe** : « Dans le 704 et le 917, lance un chrono en mode Score : le but est juste de faire le meilleur score en figures, chrono 4 minutes. Dans le Half-pipe pareil, un chrono de 3 minutes. »
- **En mode Score** (`src/ui/race/TrickAttack.gd`, créé par `RaceManager._start_race`) :
  - compte à rebours en haut au centre : **4:00** pour 704 et 917, **3:00** pour le Half-pipe (`TIME_LIMITS`). Il s'arrête pendant la pause et la carte d'aide ;
  - dessous : les points de figures, le record et la prochaine médaille à décrocher ;
  - 10 dernières secondes : chiffres rouges et un bip par seconde ;
  - à 0 : une figure encore en l'air compte, le pingouin s'arrête, panneau « TEMPS ÉCOULÉ ! » (points, record, médaille), boutons **Rejouer** et **Menu** ;
  - les points se marquent comme partout (figures, vrilles, nose, combos ; une chute fait perdre le saut en cours).
- **En mode Chill** : rien ne change, glisse libre sans chrono.
- **Médailles en points** (`MEDAL_POINTS_GOLD`) : or = points d'un bot « joueur correct » qui fait une figure dès que le vol dure plus de 1,1 s (outil hors projet `trick_bot.gd`) ; argent = 65 % de l'or ; bronze = 35 %.

  | Niveau | Durée | Bot figures seules | Bot figures + nose | Bronze | Argent | Or |
  |---|---|---|---|---|---|---|
  | 704 | 4 min | 3450 | 11 800 | 1200 | 2300 | 3500 |
  | 917 | 4 min | 7100 | 23 000 | 2500 | 4600 | 7000 |
  | Half-pipe | 3 min | 6500 | 10 000 | 2300 | 4200 | 6500 |

- **Menu** (mode Score) : « 704 · 4 min · 2350 pts » avec la pastille de la meilleure médaille ; le texte sous Chill / Score l'annonce.
- **Carte d'aide** : « DÉFI FIGURES : 4 minutes pour faire le plus de points ! ».
- **Meilleur score / médaille** : enregistrés comme ceux des courses (sections `scores_v3` et `medals`).
- **Testé** : bot sur les 3 niveaux jusqu'au bout du chrono ; captures de l'aide, du chrono, de la fin et du menu ; 131 fichiers OK.

### Icône de l'exe Windows (21/11, 1.43)
- L'exe Windows avait l'icône de Godot. Il prend maintenant le pingouin ninja de l'appli Android (`icon.png`, agrandi en pixels nets) : nouveau fichier `icon.ico` (16 à 256 px), preset « Windows Desktop » : `application/icon = res://icon.ico`, `modify_resources = true` (Godot 4.7 l'écrit dans l'exe sans outil externe). Vérifié en relisant l'icône dans l'exe.

## 53. Retours du questionnaire : grappin vers l'arrière, interface trop petite (21/11, version 1.44)

Réponses relues dans Google Forms. Léo et Manu ont tous les deux testé sur téléphone Android.

- **Léo : « des fois le grappin part vers l'arrière, mais je sais pas trop dans quels cas »** ; Léo et Manu : grappin lancé « parfois » en visant un bouton.
  - **Cause trouvée (tactile)** : toucher la zone de jeu lance le grappin vers le point touché (1.11). Un pouce qui rate de peu un bouton de GAUCHE (◀ ▶ ↺ ↻, ou l'espace entre eux) touchait la zone de jeu : le grappin partait vers ce point, donc **derrière et sous** Pinpouin.
  - **Correction** (`TouchControls.gd`) : tout le pavé de gauche (rectangle autour des 4 boutons, marge 70 px, jusqu'au bas de l'écran) appartient aux boutons. Un toucher dedans prend le bouton le plus proche et ne lance jamais le grappin. Ailleurs, la zone de toucher des boutons passe de ×1,25 à ×1,4 leur taille.
  - **Même problème au clavier** : Espace visait la souris, même posée et oubliée dans un coin (souvent à gauche, derrière le pingouin). Maintenant (`Player._get_aim_direction`) : clic, ou souris bougée depuis moins de 2 s → on vise la souris ; sinon (Espace, souris immobile) → visée par défaut, vers l'avant et le haut.
  - Testé : touchers simulés entre les boutons de gauche, au bord de l'écran, sous ◀ → bouton ; au-dessus du pavé et à droite → grappin. Clavier : souris immobile → avant-haut ; clic ou souris bougée → vers la souris.
- **Manu : « taille de l'interface par défaut : trop petite »** (textes lisibles 3/5).
  - Sur téléphone, l'interface est agrandie de 15 % de plus (`Settings.MOBILE_UI_BOOST`) : ×1,15 à ×1,5 selon la taille de l'écran (avant ×1,0 à ×1,4). Toujours réglable dans Options → Taille de l'interface.
  - Les cartes d'aide (`ReadingPause`) se réduisent toutes seules si elles ne tiennent plus à l'écran (la plus longue, celle du Sans fin, dépassait à ×1,6).
  - Vérifié en captures sur un écran de téléphone simulé (2400 × 1080) à ×1,5 : menus, tuto, carte d'aide, HUD de course, défi figures.
- **« Appli non sûre » à l'installation (Léo)** : message d'Android pour tout APK installé hors du Play Store, impossible à supprimer depuis le jeu. Texte d'explication FR/EN à mettre sous le téléchargement Android sur itch.io (feuille de route).
- **Au passage** : si la scène changeait pendant une pause de lecture du maître ninja, le niveau suivant démarrait en pause (`MasterBubble._exit_tree`).
- Testé : tuto complet au bot (or), 131 fichiers OK.

## 54. Créateur de niveau dessiné (1.45, prototype)

Demande de l'équipe (21/11) : dessiner un niveau, les plateformes et les petits blocs pour le grappin se forment tout seuls.

- **Fichiers** : `src/levels/drawn/DrawnLevel.gd` (classe `DrawnLevel` : données du dessin, nettoyage du trait, îlots, trous, blocs de grappin, sauvegarde) ; `src/levels/drawn/DrawnGenerator.gd` + `src/levels/LevelDrawn.tscn` (copie de `LevelBateau.tscn`, seul le générateur change) ; `src/screens/LevelEditor.gd` + `.tscn` (l'éditeur). Bouton « Créer un niveau » ajouté à la grille de `LevelSelectionScreen.tscn`.
- **Nettoyage du trait** : points qui avancent vers la droite seulement → Ramer-Douglas-Peucker (14 px) → 3 passes de Chaikin → un point tous les 32 px → pente limitée à 60°. Un trait par-dessus un sol existant est coupé ; deux traits à moins de 70 px se recollent.
- **Construction** : chaque îlot = trait + fond commun 450 px sous le point le plus bas ; même rendu que les tremplins du tuto (remplissage bleu de `sol.tscn`, bordure `tile_ice_up_long1.png`) ; collision `BUILD_SEGMENTS` (correctif « vitesse → 0 »). Blocs de grappin : le poisson de glace du tuto (`StaticBody2DFish.tscn`), auto au-dessus des trous > 420 px (un tous les ~950 px, 600 px au-dessus du bord) + posés à la main. Murs avant le départ et au bout de la piste de freinage (1 600 px). Arrivée `FinishGate` au bout du dernier trait, `next_scene_path` = l'éditeur. La mort par chute vient de `Player._compute_fall_death_y` (rien à ajouter).
- **RaceManager** : `DRAWN_LEVEL` / `_is_drawn_level()` : pas de fantôme, pas de carte d'aide, record / score / médaille affichés mais jamais enregistrés.
- **Interface** : deux barres (haut : actions ; bas : outils, infos, TESTER) ; échelle = celle du jeu, réduite pour tenir dans l'écran (`_ui_scale`, téléphone 20:9 ≈ 1024 × 460 px logiques) ; reconstruite quand la taille de l'écran change. Deux doigts : déplacer + zoomer (le trait commencé est annulé).
- **Tests** (outils hors projet) : `editor_input_test.gd` (dessin, trait refusé, grappin, gomme, annuler, tout effacer, molette, deux doigts, sauvegarde : tout OK) ; `medal_bot.gd` sur un dessin tremblé synthétique : arrivée en 13,57 s en passant le grand trou au grappin ; joueur « naïf » sans grappin : aucune mort sur ce dessin (le grand trou se saute sur la bosse d'avant, d'où l'avertissement orange « conseillé » et pas « impossible ») ; retour à l'éditeur après l'arrivée en Chill ; aucun fichier de record écrit. Non-régression : Flat 65,15 s et NiceSlope 52,17 s inchangés ; check_all 136 fichiers, 0 échec.

## 55. Mes niveaux : plusieurs niveaux dessinés, record, médaille, fantôme (1.46)

Étape 3 du créateur, demandée le 21/11.

- **Stockage** : un fichier par niveau, `user://niveaux/<id>.json` (nom, dessin, empreinte, dates). L'id est fixe ; renommer ne le change pas. Un niveau vide n'est pas écrit. Au premier lancement, l'ancien `user://niveau_dessine.json` de la 1.45 devient « Mon niveau 1 » (le fichier d'origine est laissé en place).
- **Records** : `RaceManager._prepare_level` remplace le chemin réel `LevelDrawn.tscn` par un chemin virtuel `res://src/levels/LevelDrawn_<id>_<empreinte>.tscn` (`DrawnLevel.race_path()`). Tout le reste (fantômes, record, score, médaille, HUD) marche sans autre changement, rangé sous ce chemin. L'empreinte (md5 du dessin arrondi au 1/10 de px) change dès qu'on modifie le dessin : l'ancien record ne compte plus. L'éditeur prévient une fois ; « Annuler » retrouve le record tant qu'on reste dans l'éditeur ; les fantômes des anciens dessins sont effacés en sortant (`prune_ghosts`). Médaille : temps de référence (distance ÷ `REF_SPEED`), comme un niveau absent de `MEDAL_GOLD`.
- **Écrans** : `src/screens/MyLevelsScreen.gd/.tscn` (Jouer / Modifier / Supprimer en deux touchers / + Nouveau niveau ; record et médaille sur chaque ligne). Le bouton de la sélection devient « Mes niveaux · créer ». Éditeur : bouton du nom (toucher = fenêtre « Nom du niveau »), record dans la ligne d'infos, « Retour » vers Mes niveaux. `DrawnLevel.return_scene` : après JOUER, l'arrivée ramène à la liste ; après TESTER, à l'éditeur.
- **UiScaler** : la connexion `size_changed` est retirée quand le calque quitte l'arbre (avant : « Lambda capture was freed » dans le journal, et une erreur sur un calque retiré mais pas encore libéré).
- **Tests** : `mylevels_test.gd` (reprise 1.45, 2e niveau, renommage, record dans l'éditeur, avertissement, Annuler, suppression en deux touchers : tout OK) ; deux courses au bot en Score sur le niveau repris : record + médaille argent à la 1re, fantôme chargé à la 2e, même empreinte d'un lancement à l'autre ; captures téléphone 2400 × 1080 ; `editor_input_test.gd` OK ; non-régression Flat 65,15 s, tuto complet (13,4 à 14,3 s selon les parties, même dispersion qu'avant), check_all 138 fichiers, 0 échec.

## 56. Partage des niveaux dessinés et Niveaux de la communauté (1.47)

Demande de l'équipe (21/11) : partager un niveau, et pouvoir l'exporter pour ajouter au jeu les niveaux qu'on trouve cool. Choix : section à part « Niveaux de la communauté », fantôme inclus au choix.

- **Code** (`DrawnLevel` partie 6) : `PINPOUIN-NIVEAU:1:<taille>:<base64>:FIN`, même principe que les fantômes en texte (`var_to_bytes` → zstd → base64). Il contient le nom, l'auteur, le dessin et, au choix, le meilleur fantôme. ~3,5 Ko sans fantôme, ~14 Ko avec pour un niveau de 15 000 px. On peut le coller au milieu d'un message, retours à la ligne compris.
- **Import** : `decode_code` vérifie tout (taille, version, `bytes_to_var` sans objets, nombres finis et bornés, 300 traits / 40 000 points max). `import_level` ajoute le niveau à « Mes niveaux » avec un nouvel id et garde son auteur. Un nom déjà pris devient « Nom (2) ». Un dessin déjà présent n'est pas dupliqué, seul son fantôme est ajouté. Le fantôme est rangé sous le chemin de record du niveau (`<chemin>_ami_<date>.ghost`).
- **Fichier** : `.pinpouin` = le code dans un fichier texte. Sur PC, il va dans `user://niveaux_exportes` (dossier ouvert) ; dans le navigateur, il est téléchargé (`JavaScriptBridge.download_buffer`). Sur téléphone, on passe par le code.
- **Auteur** : « Ton nom de créateur », demandé dans la fenêtre Partager et gardé dans `pinpouin.cfg` (`creator/author`). Un niveau reçu garde l'auteur d'origine.
- **Niveaux de la communauté** : fichiers JSON dans `res://src/levels/drawn/officiels/` (format d'un niveau + `order` + `gold_time`). Vérifié : ils sont bien dans le jeu exporté (pck) et listés par `DirAccess`. Écran `CommunityLevelsScreen.tscn` (même script que Mes niveaux, `community = true`) : seulement Jouer, avec l'auteur ; pas de bouton « Éditer » en course ; `save()` refuse d'écrire un niveau officiel. Records sous l'id `off-<fichier>`. L'or vient de `gold_time` (`RaceManager`, après `MEDAL_GOLD`).
- **Ajouter un niveau officiel** (outils hors projet) : `add_official.gd -- <fichier du code> <slug> [ordre] [nom] [auteur]`, puis `official_bot.sh <slug>` (bot avec et sans figures, or = meilleur temps arrondi à la demi-seconde au-dessus, écrit dans le fichier). Exemple livré : « Première glisse » par « Claude (exemple) », or 13,5 s (bot 13,42 / 13,57). Pour le retirer, effacer son fichier.
- **Tests** : `share_test.gd` entre deux dossiers de joueur (export, import, auteur, même empreinte, fantôme repris, doublon, message avec retours à la ligne, code coupé, texte quelconque, code de fantôme, nombres absurdes, nom en double) : tout OK. Captures PC et téléphone des fenêtres. Non-régression : `editor_input_test`, `mylevels_test`, Flat 65,15 s, check_all 139 fichiers, 0 échec.

## 57. Médailles de « Hook, you fool ! » mesurées pour de vrai (21/11, pour la 1.48)

- **Avant** : l'or (97 s) était **estimé**, parce que le bot « bon joueur » ne passait pas les trous de ce niveau. Il lançait le tremplin du départ droit dans le bord avant du plafond du couloir, et tombait (45 chutes en 400 s).
- **Nouveau bot** (`gap_bot.gd`, hors projet, copie de `medal_bot.gd`), réglé en essayant plusieurs façons de faire :
  - il accroche le poisson presque à la verticale (moins de 150 px devant) ; accroché trop tôt, il faisait un tour complet et perdait toute sa vitesse ;
  - il lâche quand la corde fait environ 25° de l'autre côté de la prise, en remontant (`REL = 0,4` × longueur de corde) ;
  - sans poisson à portée, il s'accroche au **plafond du couloir**, au point le plus loin devant (grand balancier). Il ignore le dessous des îles flottantes (vide en dessous) : un joueur ne ramperait pas dessous.
- **Fausse alerte au passage** : le bot semblait « coincé dans la glace ». En fait, les îles de ce niveau sont des bandes d'environ 300 px d'épaisseur avec du vide dessous, et il pendait SOUS une île en s'accrochant à son dessous. Ce n'est pas un bug du jeu, rien n'a été changé dans le pingouin.
- **Résultat** : course sans chute en **85,57 s** avec figures (89,3 à 95,6 s selon les réglages, 90,1 s sans figures). Le terrain est le même à chaque partie (les trous ne dépendent pas du seed).
- **Nouvelles médailles** (`RaceManager.MEDAL_GOLD["LevelRandomGap"]`) : or **86 s** (avant 97), argent 1:47,5, bronze 2:17,6. Une médaille déjà gagnée reste gagnée.

## 58. Enquête « ralentissements » et compteur de vitesse (21/11, pour la 1.48)

**Enquête** (aucun changement de physique, seulement des mesures). Outils hors projet : `speed_probe.gd` (relève la vitesse à chaque image et cherche la cause de chaque perte), branché sur les bots (`probe_endless.gd`, `probe_medal.gd`). Environ 40 min de jeu au bot (Sans fin normal / Chill / sans grappin, 9 niveaux de course).
- **Aucun ralentissement sans cause.** Les pertes viennent : du tremplin de départ (montée), des chocs contre le flanc d'une île (saut raté), des morts (réapparition à 450 px/s en Sans fin, `EndlessGenerator.respawn_sample`), du grappin, et du plafond de vitesse au sol.
- **Grappin** : à l'accroche, le pingouin perd en moyenne un tiers de sa vitesse en UNE image (75 accroches, 3 sur 4 au-dessus de 25 %). `HookingInAirState.swing()` retire toute la vitesse dans l'axe de la corde, même quand on fonce VERS le crochet (une vraie corde ne retient que si on s'éloigne). `pull_original()` borne aussi la vitesse horizontale à 1000 (`MAX_SPEED_HOOKED`).
- **Au sol** : pas de frottement caché (somme vitesse + hauteur constante, à quelques px/s près). 75 % de la vitesse perdue au sol vient du plafond doux `ground_max_speed = 1450` (`Player._apply_soft_speed_caps`, `over_speed_drag = 1.5`), plus bas que celui en l'air (1750) : après un gros saut, on perd jusqu'à 20 % en 1,5 s (1989 → 1566), même en descente. Petit à-coup de 3-4 % quand un plat rejoint une montée de ~15° (deux surfaces touchées à la fois, `_apply_godot3_slide`).
- Rien n'a été modifié : ce sont des choix de réglage à faire avec l'équipe (et les médailles seraient à remesurer).

**Compteur de vitesse** (demande de l'équipe) : Options → « Afficher la vitesse de Pinpouin » (`Settings.show_speed`, coupé par défaut), ou **F3** en jeu.
- `src/ui/race/SpeedMeter.gd` : en haut à droite, sous le bouton pause tactile : km/h (55 px = 1 m, même échelle que les distances du Sans fin), px/s et « au sol / en l'air / grappin », jauge 0 → 2200 px/s avec un trait blanc (plafond au sol) et un trait bleu (plafond en l'air). La jauge devient **orange** quand le frein doux agit.
- Créé par `RaceManager._start_race()` dans tous les niveaux, solo et multi (pingouin local). En multi, le classement de `RaceHud` passe sous le compteur quand il est affiché.
- **Tests** : check_all 140 fichiers, 0 échec ; captures PC (course + Sans fin) et téléphone (Options).

## 59. Physique réelle : résistance de l'air + frottement à la place des plafonds (21/11, pour la 1.49)

**Décision de l'équipe** après l'enquête de la section 58 : partir de principes physiques plutôt que de freiner le pingouin au-dessus de 1450 px/s au sol et 1750 en l'air.

- **Ce qui change** (`Player._apply_air_drag_and_friction`, appelée par `_apply_soft_speed_caps`) :
  - **Résistance de l'air** en k·v², la même au sol et en l'air : plus de changement de règle en touchant le sol. Avec la gravité, elle crée toute seule une vitesse limite qui dépend de la pente, v_lim = √(g·sin θ / k). Réglage `drag_terminal_speed` = vitesse limite sur 10° de pente (k en est déduit, avec la gravité du moment).
  - **Frottement de glisse** au sol (Coulomb), μ·g·cos θ, très faible sur la glace (`ground_friction` = 0,02, soit 16 px/s²). Il ne fait jamais changer de sens.
  - Rien pendant le grappin, comme avant. Le PUMP reste volontairement « non physique » (il ajoute de l'énergie).
  - Boost de figure préservé : pendant le boost, l'air ne freine que la vitesse au-delà de la part « boost » (qui décroît comme l'ancien plafond relevé).
  - `realistic_physics = 0` remet exactement l'ancien système. C'est le premier curseur du panneau F2, pour comparer en jouant.
- **Réglage aux bots** :
  - 1600 px/s sur 10° (premier essai) : le plat était trop freiné (Flat 73,95 s au lieu de 65,15) et le trou « grappin » du Sans fin ne passait plus (0/14).
  - Cause du trou raté : la vitesse d'APPROCHE. Avant, la gravité poussait au-delà de 1450 sur les îles en légère descente (le bot arrivait à 1550-1630). Maintenant, l'air le retient et le PUMP s'arrêtait à 1450.
  - **Retenu : `drag_terminal_speed` = 2000** (≈ 1790 px/s sur 8°, 2440 sur 15°, 2830 sur 20°) et **`pump_max_speed` 1450 → 1650**.
- **Validation** :
  - Sans fin par type de trou : saut 37/37, grand saut 30/31, grappin 22/23, double 15/15, montée 24/24, plafond 11/11.
  - Tuto complet 9/9 ateliers.
  - Toutes les courses terminées, Hook you fool sans chute.
  - Atterrissage rapide dans une descente : 1981 → 2027 px/s une seconde plus tard (avant : 1989 → 1566).
  - Vitesse max relevée : 2534 px/s (Nice Slope).
- **Médailles remesurées** (`RaceManager.MEDAL_GOLD`, `TrickAttack.MEDAL_POINTS_GOLD`) :

  | Niveau | Bot avec figures | Bot sans | Or 1.49 | Or 1.48 |
  |---|---|---|---|---|
  | Tutoriel (course finale) | — | 12,72 à 12,97 s | 13 s | 13,5 s |
  | Flat and fun | 61,55 s | 64,15 s | 62 s | 64 s |
  | Corridor | 62,00 s | 64,85 s | 62 s | 66,5 s |
  | Nice Slope | 36,88 s | 41,32 s | 37 s | 49,5 s |
  | Spaghetti (12 terrains) | 32,3 à 40,5 s | 32,9 à 38,4 s | 38,5 s | 33,5 s |
  | Hook, you fool ! | 89,03 s | chute | 89 s | 86 s |
  | Défi figures 704 / 917 / Half-pipe | 3600 / 7100 / 5300 pts | — | 3500 / 7000 / 5500 | 3500 / 7000 / 6500 |
  | Première glisse (communauté) | 13,08 s | 13,07 s | 13,5 s (inchangé) | 13,5 s |

  Spaghetti : terrain au hasard à chaque partie, l'or couvre 11 terrains sur 12 (un terrain difficile à 40,5 s). Half-pipe : l'air raccourcit un peu les sauts.
- **Sans fin** : échelle des mètres inchangée (55 px = 1 m, pour ne pas fausser les records). Le bot grappin fait maintenant 3,5 à 5,7 km avant sa 3e chute (avant : 5,0 à 8,0) : l'or (5 km) est un peu plus dur.
- **Records et fantômes** : ceux faits avant restent, mais la physique a changé ; sur Nice Slope en particulier, les anciens temps seront faciles à battre.
- **Compteur de vitesse** (`SpeedMeter.gd`), avec la nouvelle physique : un seul repère blanc = la vitesse limite de la pente sous Pinpouin ; orange = il perd de la vitesse ; pente affichée (« au sol · descente 11° »). Jauge jusqu'à 3000 px/s.

## 60. TAIL comme le NOSE, équilibre sur la tail, roulade pour les figures ratées (21/11, pour la 1.50)

Demande de l'équipe : le « tail » (atterrissage bec relevé, glisse debout) doit marcher comme le nose ; pendant la glisse debout, pouvoir basculer vers le ventre ou vers le dos (chute) ; et la roulade de la chute aussi pour une figure ratée, avec « 1 s pour tous » au lieu de 2 s.

- **TAIL !** (`LandingStyle.TAIL_POINTS` = 50, `TrickScore._on_landed`, style `"feet"` inchangé pour le tuto) : un atterrissage bec relevé ajoute « Tail » aux éléments du saut. Il compte dans le combo, s'affiche « +50 TAIL ! » et donne le boost de figure. L'atelier « Figures » du tuto ne le prend pas pour une figure (comme Nose et Vrille).
- **Équilibre sur la tail** (`LandingStyle._update_tail_balance`, choix de l'équipe : touches de rotation) : pendant la glisse debout, la touche « vers l'avant » (horaire en allant à droite) penche Pinpouin vers le ventre ; « vers l'arrière » (trigo) vers le dos. Le sens suit le sens de la glisse, comme pour le nose.
  - Penché de 35° vers l'avant (`TAIL_TO_BELLY_DEG`, ~0,25 s d'appui) : il se couche et glisse sur le ventre, avec un petit « flop » de neige. Rien à gagner (choix de l'équipe).
  - Penché de 70° vers l'arrière (`TAIL_FALL_DEG`, ~0,5 s d'appui) : chute, avec la même roulade que sur le dos. En relâchant avant, il se redresse tout seul (`TAIL_RETURN_SPEED_DEG`).
  - Seul le dessin penche (`tail_tilt`) : la physique de la glisse ne change pas. Mode enfant : jamais de chute.
- **Figure ratée** (`TrixState`) : toucher le sol en pleine figure fait maintenant la roulade (neige + 0,5 s de roulade + 1 s étourdi, `CrashState`) au lieu de rester sonné 2 s arrêté net. Les points du saut sont perdus tout de suite (« Raté ! »). Mode enfant : pas de roulade, étourdi 1 s.
- **1 s pour tous** : `StaggeredState.staggered_time` 2 → 1 s.
- **Bug évité au passage** : à chaque début de niveau, Pinpouin apparaît en l'air et retombait bec relevé sur le tremplin de départ. Il aurait gagné un « TAIL ! » gratuit (points + boost). Le premier contact après une apparition ne compte plus (`LandingStyle.fresh_spawn`, remis à vrai par une réapparition et par le retour au début d'un atelier du tuto).
- **Tuto** : consigne de l'atelier « Sur les pattes » complétée (TAIL, bascule vers le ventre, chute en arrière) + un indice.
- **Testé** :
  - bot qui atterrit bec relevé : « +50 TAIL ! », puis ventre en 0,25 s (scénario A), chute + roulade + étourdi 1 s + repart (scénario B) ; figure lancée juste avant le sol : roulade puis 1 s étourdi (scénario C) ;
  - plus de TAIL au départ ;
  - tuto complet 9/9 (normal et mode enfant) ;
  - Flat 61,55 s et Nice Slope 36,88 s inchangés ; Sans fin sans chute ;
  - défis figures : 917 = 7100 et Half-pipe = 5300 inchangés. 704 = 2600 au lieu de 3600 : ce n'est pas une régression, ce score du bot est très sensible (2800 à 3700 en changeant le frottement de 0,019 à 0,021) ; or 3500 gardé ;
  - check_all 140 fichiers, 0 échec.

## 61. Chute plus courte avant la réapparition (21/11, version 1.51)

Retour de l'équipe : « on chute pendant longtemps, raccourcir ce temps pour que ce soit moins frustrant d'attendre ».

- **Avant** (mesuré aux bots, du moment où Pinpouin quitte le sol jusqu'à la réapparition) : 3,0 s dans le Sans fin, 4,3 à 6,1 s dans les courses. Seules deux règles existaient : passer 1500 px sous le point le plus bas du niveau, ou 4 s de chute rapide.
- **Règle 3, « chute sans retour »** (`Player._is_doomed_fall`, réglages `doomed_fall_depth` = 600 px, `doomed_confirm_time` = 0,15 s). On réapparaît dès que tout est vrai à la fois :
  - en l'air, en train de descendre, sans grappin accroché ni lancé ;
  - au moins 600 px sous le dernier appui (sol ou grappin) : les prises de grappin, 600 px au-dessus du bord des trous, sont alors hors de portée (1200 px) ;
  - aucun sol sous lui jusqu'au fond du niveau (s'il y a une piste plus bas, comme dans Spaghetti, il atterrit dessus) ;
  - sa trajectoire ne touche rien pendant 1,2 s.
  `doomed_fall_depth = 0` désactive la règle.
- **Vérifiée « à blanc »** (outil hors projet `doom_check.gd`) : la règle est coupée, et on note chaque fois qu'elle aurait tué, puis ce qui se passe vraiment. Sur 129 cas (Sans fin sans grappin, sans saut, LevelRandom, SlightOffset, Hook you fool sans grappin), Pinpouin est mort à chaque fois : **0 fausse alerte**. Sur les parties où le bot passe ses trous (6 types du Sans fin, Spaghetti et ses pistes empilées), elle ne s'est jamais déclenchée par erreur.
- **Après** : 1,4 s dans les courses (avant 4,3 à 6,1 s), 2,25 s dans le Sans fin (avant 3,0 s ; Pinpouin y saute avant de tomber, il part donc de plus haut).
- **Sans fin** : on réapparaît à **1000 px/s** au lieu de 450 (`EndlessGenerator.RESPAWN_SPEED`), pour ne plus « ramer » après une chute. Le bot grappin fait maintenant 5,1 à 7,2 km avant sa 3e chute (3,5 à 5,7 en 1.49-1.50) ; le pont magique du mode enfant marche toujours.
- Non-régression : tuto complet, Flat 61,55 s, Nice Slope 36,88 s, Hook you fool 89,03 s, défis figures et niveau de la communauté inchangés ; check_all 140 fichiers, 0 échec.
- **Au passage** : les figures sont tirées au hasard à chaque saut (`TrixState`, `randomize()`). Le temps du bot qui fait des figures varie donc d'une partie à l'autre : une figure longue qui n'a pas le temps de finir donne une roulade. Exemple : Corridor 62,00 s ou 76,82 s.

## 62. Chute sans retour plus prudente : grappin à portée et longs sauts (21/11, version 1.52)

Retour de l'équipe sur la 1.51 : « la chute dans le vide apparaît trop rapidement des fois ; ne l'active que quand chaque plateforme aux alentours est trop loin pour être grappinée. Attention aux longs sauts, qu'ils ne soient pas pris pour une chute. »

- **Longs sauts** : la trajectoire est maintenant suivie jusqu'au fond du niveau (6 s max, `DOOMED_LOOKAHEAD`), plus seulement 1,2 s. Test sur un niveau dessiné (outil hors projet `longjump_setup.gd`) : tremplin, grand vide sans grappin, piste 3000 px plus bas et loin devant. En 1.51, Pinpouin réapparaissait en plein vol (à x = 6237) alors qu'il allait atterrir ; en 1.52, il atterrit. Si la piste est ratée (3500 px plus bas, à partir de x = 8500), la réapparition n'arrive qu'une fois la piste dépassée.
- **Prises à portée** (`Player._has_rescue_hook_in_reach`, 32 rayons tout autour, longueur du grappin 1200 px, masque du grappin) : pas de réapparition tant qu'une prise UTILE est à portée :
  - tout ce qui est à la hauteur du bord d'où il est parti, ou plus haut (blocs, plafonds, coin du bord) ;
  - le dessus d'une plateforme, même plus bas sur le côté.
  Ne comptent pas : le dessous d'une plateforme et les murs plus bas que ce bord. Premier essai avec les dessous : en tombant, Pinpouin dérive souvent sous l'île suivante, et la règle ne se déclenchait plus jamais dans le Sans fin (3 s, comme en 1.50).
- **Vérifié à blanc** (`doom_check.gd`) : 0 fausse alerte (Sans fin 6 types de trous, sans grappin, sans saut ; LevelRandom, SlightOffset, Hook you fool avec et sans grappin, Spaghetti).
- **Durée des chutes** (quitter le sol → réapparition) :

  | | 1.50 | 1.51 | 1.52 |
  |---|---|---|---|
  | Courses (LevelRandom, SlightOffset) | 4,3 à 6,1 s | 1,4 s | 1,7 à 1,9 s |
  | Sans fin | 3,0 s | 2,25 s | 2,25 s |

- Non-régression : tuto complet (or), Hook you fool 89,03 s sans chute, Sans fin (grappin 25/25, double 18/18, plafond 14/14…) ; check_all 140 fichiers, 0 échec.

## 63. Grappin (option d'essai), glisse lissée, médailles ajustées (21/11, version 1.53)

- **Coup de frein du grappin à l'accroche** (enquête 1.48 : un tiers de la vitesse perdue en une image) : essayé de trois façons, gardé **en option** (`Player.hook_keep_speed`, panneau F2 « Grappin : garder la vitesse à l'accroche », **0 par défaut** : comportement d'origine).
  1. « Corde molle » (ne retenir que quand la corde est tendue) : la petite traction élastique vers le crochet s'accumulait et aspirait Pinpouin vers la prise. Abandonné.
  2. Garder toute la vitesse à l'image de l'accroche (réorientée le long du balancier) : prise droit devant à la même hauteur → Pinpouin envoyé à la verticale à 1450 px/s. Dans le mode « traction », ne plus brider à 1000 px/s → il s'écrasait dans le bloc de glace et restait pendu dessous. Grappin double du Sans fin : 6-7 sur 17 au lieu de 18/19.
  3. Version gardée en option (`HookingInAirState.swing`, seulement à l'image de l'accroche) : réorientation progressive selon l'angle d'arrivée (toute la vitesse gardée si on arrive de biais, comportement d'origine si on fonce droit sur la prise). Encore 7 sur 16 au grappin double pour le bot : à essayer en jouant avant de décider. Le mode « traction » garde son plafond de 1000 px/s.
  Par défaut, rien ne change (vérifié : Hook you fool 89,03 s, grappin double 19/19, comme en 1.52).
- **Glisse lissée** (`Player._apply_godot3_slide`, `SMOOTH_KINK_MAX_DEG` = 25°, `was_grounded_before_move`) : au sol, sur une cassure de pente de moins de 25° (un plat qui rejoint une montée…), Pinpouin garde la vitesse qu'il avait le long de l'ancien sol au lieu de perdre 3-4 % en une image. Ne crée pas de vitesse (seule la vitesse le long de l'ancien sol est reprise), ne touche pas aux atterrissages ni aux chocs (grand angle). Mesuré : plus aucun à-coup de plus de 30 px/s en une image sur Flat, Corridor, Nice Slope, Spaghetti.
- **Non-régression** : Sans fin saut 46/46, grand saut 38/39, grappin 27/27, double 18/18, montée 29/30, plafond 14/14 ; tuto complet (normal et mode enfant) ; défis figures 704 2850 / 917 7900 / Half-pipe 5300 (or inchangés : 3500 / 7000 / 5500) ; Première glisse 12,90 s (or 13,5 inchangé) ; Sans fin Score 3,7 à 5,6 km.
- **Médailles ajustées** (courses un peu plus rapides avec la glisse lissée) : Corridor 62 → **61,5 s** (bot 61,13 s), Hook you fool 89 → **86,5 s** (bot 86,27 s), Tutoriel 13 → **13,5 s** (bot 12,38 à 13,27 s selon les figures tirées : 13 s était trop juste). Inchangés : Flat 62 s (bot 61,70), Nice Slope 37 s (bot 36,68), Spaghetti 38,5 s (bot 31,7 à 37,5 s sur 8 terrains).
- **Questionnaire Google** mis à jour pour la 1.53 : titre, version, figure ratée (roulade + 1 s), médailles remesurées, et 5 nouvelles questions (nouvelle glisse, TAIL et équilibre, durée des chutes, compteur de vitesse, option d'essai du grappin).

## 64. Pas de pump pour grimper un mur, sauf accroché au grappin (21/11, version 1.54)

- **Le problème** : sur un mur presque vertical (côtés du half-pipe), PUMP donnait quand même de la vitesse. Chaque nouvel appui ajoute `pump_impulse` (+90 px/s) et l'accélération continue s'y ajoute : en tapotant, on battait la gravité et on remontait le mur sans élan ni grappin.
- **Choix de l'équipe** :
  - « mur » = surface sous Pinpouin plus raide que **75°** (`Player.PUMP_WALL_DEG`) ;
  - bloqué **en montée seulement** : en redescendant le mur, le pump accélère comme avant (le geste normal du half-pipe) ;
  - **autorisé** si Pinpouin est bien accroché : grappin qui tient **et** crochet plus haut que lui.
- **Code** :
  - `Player.pump_blocked_on_wall()` décide ; `Player.apply_pump_accel(delta)` et `Player.apply_pump_impulse()` reprennent la formule de `PumpState` (1.10) **sans la changer**, sauf ce blocage.
  - `PumpState` appelle ces deux fonctions.
  - `HookingOnGroundState` n'avait aucun pump (accroché au sol, PUMP ne faisait rien) : il l'applique maintenant **uniquement** sur un mur avec le crochet au-dessus. Partout ailleurs, accroché au sol, rien ne change.
- **Mesuré** (`wallonly_test.gd` : posé au fond du half-pipe à 900 px/s, PUMP pressé seulement sur le mur) :

  | Hauteur atteinte | sans pump | pump tenu | pump tapoté |
  |---|---|---|---|
  | 1.53 | 489 px | 564 px | 689 px (sort du half-pipe) |
  | 1.54 | 489 px | 487 px | 487 px |
  | 1.54, grappin accroché au-dessus | 661 px | 692 px | 631 px |

- **Non-régression** (même résultat qu'en 1.53) : Nice Slope 41,17 s, Flat 63,02 s (bot sans figures), défi Half-pipe 11 500 points (11 650 en 1.53, figures tirées au hasard), tuto complet (or), Sans fin grappin 11/11, double 5/5, montée 7/7, plafond 2/2 ; check_all 140 fichiers, 0 échec.

## 65. Bandeaux d'arrivée qui s'effacent (21/11, pour la 1.55)

- **Demande de l'équipe** : le bandeau « BRAVO ! Reste faire des figures autant que tu veux » (Chill) prend trop de place pendant les figures dans le half-pipe ; pareil pour le panneau de résultat du mode Score.
- **Fait** (`RaceHud._show_then_fade`, réglages `FADE_DELAY` = 3 s, `FADE_TIME` = 0,8 s, `FADE_ALPHA` = 0,15) : le bandeau Chill et le panneau de résultat (solo et multi) restent bien lisibles 3 s, puis deviennent presque transparents par un fondu doux. Ils ne disparaissent pas complètement.
- Si le texte change (en multi : « 2 / 3 arrivés », classement), le bandeau redevient lisible 3 s. Même texte renvoyé : rien ne bouge (pas de clignotement).
- Pas touché : le compte à rebours « BONUS HALF-PIPE : N s » du mode Score (info qui change chaque seconde, sans fond).
- **Testé** (`fade_test.gd`) : opacité 1,00 à 2,9 s, 0,57 à 3,4 s, 0,15 à 4 s et après ; rappel avec le même texte : reste à 0,15 ; nouveau texte : revient à 1. check_all 140 fichiers, 0 échec.

## 66. Tuto : une seule réussite, pause au moment du geste, bulle qui s'efface, falaises (21/11, pour la 1.55)

Demande de l'équipe : ne plus redemander plusieurs fois le même geste ; mettre la pause AU MOMENT où il faut agir, en montrant le bouton selon l'appareil (PC, téléphone, manette) ; texte qui s'efface ; un atelier pour grimper une falaise avant la course finale. Choix de l'équipe : on repart en appuyant sur le bon bouton (l'action se fait tout de suite) ; pause à la 1re tentative seulement ; bulle effacée selon la longueur du texte ; falaise simple au grappin puis une plus difficile.

- **Une réussite par atelier** (`need` = 1 dans `BateauGenerator.workshop_specs`).
- **Invites « Appuie sur… »** (`src/levels/tutorial/ActionPrompt.gd`, nouveau) :
  - le jeu se fige (`Engine.time_scale = 0` : le pingouin ne bouge plus mais lit encore les touches, donc l'appui fait l'action tout de suite ; une vraie pause cachait les boutons tactiles) ;
  - le bouton affiché dépend de l'appareil : touche du clavier, bouton de manette, ou bouton tactile entouré d'un cercle jaune qui « respire » ;
  - modes : appuyer, relâcher (lâcher le grappin au bon moment) ;
  - le temps est toujours remis à 1 en sortant (changement de scène compris) ; option coupée (`Settings.tutorial_pause`, renommée « Tuto : figer le jeu sur les gestes ») : l'invite s'affiche sans figer ;
  - le panneau se place pour ne jamais cacher Pinpouin.
- **Moments des invites** (`prompts` de chaque atelier, `TutorialCoach._prompt_ready`) : au sol / dans une descente, au bord d'un tremplin, juste après le décollage, juste avant le sol (0,22 s : un appui maintenu ne peut pas dépasser ~80° de rotation, donc pas de chute), plus tôt pour l'atelier chute (0,45 s), sous le plafond, accroché, quand une prise est dans l'axe du grappin lancé sans viser (45°), quand lâcher le balancier fait retomber de l'autre côté du trou, au-dessus du bord d'une falaise. Seulement à la 1re tentative ; après un échec, seulement l'indice du maître.
- **Plus de pause en entrant dans un atelier** ; la bulle du maître reste lisible le temps de la lire (15 caractères par seconde, 3 à 10 s) puis devient presque transparente (`MasterBubble._show_then_fade`).
- **Deux ateliers falaise** avant la course finale (11 ateliers au lieu de 9) :
  - FALAISE : un mur de 500 px, une prise (boule de glace dessinée en code) au-dessus du bord ; grappin, tirer, lâcher au-dessus ;
  - GRANDE FALAISE : deux murs de 500 px en escalier avec une marche de 1000 px ; le même geste deux fois.
  - Bloqué au pied d'un mur 1,2 s = échec et retour au début de l'atelier.
  - La caméra garde la prise à grimper dans le cadre (`AdaptiveCamera.focus_point`).
  - Premiers essais ratés aux bots : gros blocs « poisson » (le grappin accrochait leur coin, Pinpouin restait pendu contre la paroi) ; un seul mur de 1000 px avec une prise basse devant (Pinpouin, projeté en tirant, restait posé sur la prise).
- **Grappin** (`HookingInAirState.swing`) : pendu presque à la verticale et presque immobile, « tirer » ne faisait rien (sortie anticipée du code d'origine). Corrigé seulement quand on tire. Vérifié : Hook you fool 86,27 s (comme en 1.53), Sans fin grappin 9/9, double 5/5 et 30/30, montée 7/7, plafond 4/4.
- **Manette** : « Avance avec {move_right} » affichait « (aucun bouton manette) » ; maintenant « Stick gauche ▶ » (`TutorialSign._binding_text`).
- **Testé** (`tuto_prompt_bot.gd`, élève qui ne fait QUE ce que disent les invites) : les 11 ateliers réussis du premier coup au clavier, à la manette, au tactile et en mode enfant ; captures PC et téléphone ; course finale inchangée (12,85 s, or 13,5) ; check_all 141 fichiers, 0 échec.
- **Retour de l'équipe sur la capture du tuto (même soir, 1.55b)** : la bulle et le panneau « Appuie sur… » au milieu de l'écran faisaient doublon, et le panneau cachait l'action.
  - L'invite passe **dans la bulle** (`MasterBubble.show_prompt`) : petit titre « APPUIE SUR » (« TOUCHE » sur téléphone), le bouton en gros, puis ce que ça fait. Le milieu de l'écran reste libre ; le voile léger (sous la bulle) et le cercle jaune autour du bouton tactile restent. Le panneau du milieu ne sert plus que si aucune bulle n'est donnée.
  - Après l'action, la bulle dit un **rappel court** du geste en cours (champ `after` de chaque invite, ex. « Tire… et lâche Espace une fois au-dessus du bord »), qui s'efface ensuite.
  - Choix de l'équipe : c'est **PINPOUIN** qui parle (titre de la bulle d'accueil, avant « LE MAÎTRE NINJA »), « Salut, c'est moi, Pinpouin ! ».
  - Re-testé : 11 ateliers sur 11 du premier coup au clavier, à la manette et au tactile, 10 sur 10 en mode enfant ; captures PC et téléphone.
- **Retour de l'équipe sur une vidéo du tuto (même soir, 1.55c)** : un igloo du décor au milieu de la falaise ; en bas de la descente, deux bouts de terrain l'un dans l'autre ; demande d'une falaise « plus montagne », moins verticale.
  - **Paroi rocheuse** (`BateauGenerator.FACE_PROFILE`) : sections à 78°, 90°, 100° (petit surplomb), 84°, 76°, puis un haut de paroi arrondi. Choix de l'équipe : 75° et plus, jusqu'à 90-100° par endroits. Sommet bombé (`SUMMIT_DOME` = 60 px) au lieu d'un plateau plat, épaulement presque plat entre les deux parois de la grande falaise. Bordure de glace sur les dessus seulement (une seule ligne du sommet jusqu'au bas de la descente).
  - **Un seul terrain** : la falaise est dessinée par-dessus la piste (`z_index` = 5) et son dessous suit la piste (`CLIFF_UNDER` = 90 px sous la surface) : on ne voit plus la bordure de la piste à travers la falaise, et la descente rejoint la piste en douceur.
  - **Décors cachés** sous la falaise (igloo, glaçons… de la piste : `visible = false`, rien n'est supprimé).
  - Prises placées après le HAUT de la paroi (`cliff_face_tops`) ; l'invite « lâche » s'y réfère.
  - Re-testé : 11 ateliers sur 11 du premier coup au clavier, à la manette et au tactile, 10 sur 10 en mode enfant ; captures des parois et des descentes.
- **Atelier CHEMINÉE (1.55d, demande de l'équipe)** : dernier atelier avant la course (12 ateliers). Un couloir de 600 px entre un rocher suspendu à gauche (on glisse dessous) et un grand massif à paroi droite à droite. On grimpe en zigzag : prise de droite, de gauche, de droite, de gauche, puis la prise au bord du sommet de droite (5 prises, choix de l'équipe), on se pose sur le replat et on redescend vers la course (`BateauGenerator._add_chimney`).
  - Les prises sont calculées de bas en haut : chacune est dans l'axe du grappin lancé sans viser (45°) depuis l'endroit où Pinpouin pend sous la précédente.
  - Invites : grappin, tirer, puis pour chaque prise « balance-toi vers la gauche / la droite » (sans figer : il faut voir le mouvement ; `freeze` = false) et « relance le grappin » quand la prise suivante est dans l'axe (`aim_swing`), enfin tirer et lâcher au-dessus du sommet.
  - Pendu immobile sous une prise, Pinpouin ne peut pas se retourner (il regarde du côté où il allait) : au moment de l'appui, le tuto le tourne vers la prise montrée (`ActionPrompt.face_dir`).
  - La caméra suit la prochaine prise au-dessus de Pinpouin.
- **Correction du gel (1.55d)** : pendant un gel, le pingouin n'est plus seulement « au ralenti zéro » mais arrêté (`process_mode` DISABLED). Avant, des forces du jeu qui ne dépendent pas du temps (traction du grappin au sol) s'accumulaient pendant le gel : jusqu'à 3000 px/s à la reprise, et grappin relancé du mauvais côté. À la reprise, l'appui sur le bon bouton est « rejoué » pour que le pingouin le voie comme un appui neuf, et l'action est relâchée quand le joueur relâche le vrai bouton.
- Re-testé : 12 ateliers sur 12 du premier coup au clavier, à la manette et au tactile, 11 sur 11 en mode enfant ; course finale 13,47 s (or 13,5 s) ; captures de la cheminée.

## 67. Tuto : plus de place pour les sauts, gestes anticipés, cheminée revue (22/11, version 1.57)

Retour de l'équipe sur une vidéo de la 1.56.

- **Plus de place après les tremplins** : un vol lancé fait 2000 à 3500 px ; l'atelier pouvait se terminer pendant le vol (« On recommence ! » en pleine figure). Ateliers allongés (pattes 17 500 px, nose et figures 12 000, chute et combo 6500 ; 5600 px entre deux tremplins), et l'atelier ne recommence plus tant que Pinpouin est en l'air.
- **Gestes faits en avance** (`TutorialCoach._already_done`) : si le joueur a déjà fait le geste attendu (sauté avant le bord, figure lancée, bec déjà relevé ou penché, déjà presque sur le dos, déjà accroché à la prise visée, PUMP déjà tenu), l'invite n'est pas affichée et on passe à la suivante. Avant, elle attendait le tremplin suivant et redemandait un geste déjà fait.
- **Cheminée** :
  - prises **encastrées** dans les parois (`CHIMNEY_EMBED` : centre 15 px dans le mur ; elles dépassent de ~40 px au lieu de 110) : on ne se coince plus entre une prise et la paroi d'en face ;
  - **galerie de sortie** : le rocher de gauche se prolonge en plafond au-dessus du haut du massif (1000 px, hauteur 380 px), ouverte seulement à droite ; une prise de sortie à droite (juste après le bord, dans l'axe depuis la dernière prise de gauche) et une à gauche (au-dessus du couloir) pour s'ajuster ; on se pose sur le sol de la galerie et on ressort à droite vers le replat et la descente.
- Corrigé au passage : juste après un « lâche ! », l'invite de grappin suivante était parfois sautée (le grappin tenait encore une image).
- Testé (`tuto_prompt_bot.gd`) : tous les ateliers réussis du premier coup, testés par morceaux au clavier, à la manette, au tactile et en mode enfant ; captures de la cheminée et de la galerie ; course finale 13,68 s (or 13,5 s, figures tirées au hasard) ; check_all 141 fichiers, 0 échec.

## 68. Grappin qui colle sous la prise, saut contre les murs, « Passer » dans le menu pause (22/11, version 1.58)

Retour de l'équipe sur une vidéo de la 1.57.

- **Bloqué sous le bloc de glace** (atelier BALANCIER, puis partout) : accroché au bloc, la petite traction élastique du balancier (`stretch`, `HookingInAirState.swing`) raccourcit la corde à chaque passage ; Pinpouin finissait à ~70 px du crochet, plaqué contre le flanc du bloc. Le calcul « corde rigide » effaçait alors aussi la gravité (elle tire dans l'axe de la corde) : il flottait immobile (mesuré : 13 px/s pendant plus de 5 s, outil hors projet `swing_stuck.gd`).
  - Corrigé (`HookingInAirState.ROPE_MIN_LENGTH` = 160 px) : sous cette longueur et sans tirer, on n'efface plus la vitesse qui l'éloigne du crochet et on ne fait plus la traction élastique ; il retombe au bout d'une corde de 160 px et peut se balancer. En tirant ({pull}), rien ne change (falaises, cheminée).
  - Filet de sécurité du tuto (`TutorialCoach`, `SWING_STILL_SPEED` 250 px/s, `SWING_STILL_TIME` 2,5 s) : au balancier, pendu sans élan 2,5 s = « Plus assez d'élan ! », retour au début de l'atelier.
- **Plus d'escalade en sautant** : collé à un mur, SAUT donnait toujours une vitesse vers le haut ; en tapotant, on grimpait (half-pipe : 489 px sans sauter, 662 à 668 px en tapotant). Choix de l'équipe, comme pour le PUMP (section 64) : sur un mur (> 75°, `PUMP_WALL_DEG`), sans grappin accroché au-dessus, SAUT **repousse du mur** : Pinpouin se décolle à l'horizontale (`Player.WALL_JUMP_PUSH` = 450 px/s) en gardant sa vitesse verticale, en montée comme en descente. Même règle pour le saut « coyote » (`_last_ground_normal`). Code : `Player.wall_jump_normal()`, `JumpingState.enter`. Mesuré : 480 px en tapotant (489 sans sauter).
- **« Passer cet atelier »** : le gros bouton sous la bulle prenait de la place et on cliquait dessus en visant le grappin. Choix de l'équipe : il passe dans le **menu pause** (ligne sous « Reprendre », visible quand « Passer » est permis : règle d'avant inchangée ; `MenuPause._add_tuto_skip_button`, `MasterBubble.skip_available / skip_label / request_skip`). Sous la bulle ne reste qu'un petit rappel non cliquable (« Passer : Tab ou menu pause »). Tab et Back passent toujours l'atelier.
- Testé : Hook you fool 86,27 s (inchangé), Sans fin grappin 25/26, double 19/19, montée 31/33, plafond 14/14 ; défi Half-pipe 11 050 points (11 500 en 1.57, figures au hasard) ; captures PC et téléphone de la bulle et du menu pause.

## 69. Nouveau niveau « Le Half-Pipe de l'œuf » (maquette) (22/11, version 1.59)

Niveau imaginé par l'équipe (croquis « Level_Egg_V2 »), plan v3 validé : un seul tour d'environ 3 minutes autour d'un grand œuf de glace, sans retour possible. Vue de côté.

- **Construit par le code** (`src/levels/egg/EggGenerator.gd`, scène `src/levels/LevelEgg.tscn`, copie de `LevelDrawn.tscn`) : le créateur de niveau ne fait ni parois verticales, ni boucle, ni surplomb. Toutes les formes viennent de quelques constantes en tête du fichier (taille de l'œuf, de la grotte, des trous, de la cheminée…). Aucun nouvel asset : remplissages et contours en couleur (bleu glace pour l'œuf et les tremplins, bleu plus sombre pour la grotte, pour bien lire les parois), bordure de glace existante sur les sols, prises = boules de glace du tuto, half-pipe = `HalfPipe.tscn` (sans sa propre arrivée), arrivée = `FinishGate.tscn` (bande d'arrivée réduite à 1500 px de haut).
- **Le tour** :
  1. départ sur une plateforme en pente douce ; mur derrière (jusqu'au plafond) ; la plateforme devient un **toboggan** qui rejoint l'épaule de l'œuf (la « paroi ajoutée » du plan v3 : le dessous est plein, aucun chemin vers le half-pipe) ;
  2. descente à droite : tremplins sur le toboggan et l'épaule de l'œuf ; Pinpouin est lancé vers la paroi, qu'il longe jusqu'au grand **bol** du bas ;
  3. le bas, **vers la gauche** : 3 trous sur le vide (saut avec tremplin, balancier sous une stalactite, grappin double sous deux stalactites) ;
  4. le bol de gauche (plus serré) fait remonter dans la **cheminée** entre la paroi et un pilier : 14 prises en zigzag, calculées de haut en bas avec la règle de l'atelier CHEMINÉE du tuto (prises encastrées), jusqu'à une galerie de sortie ouverte à droite ;
  5. un **pont** en pente douce, puis un **plafond suspendu** (2 prises) au-dessus du dos de l'œuf jusqu'au sommet ;
  6. **arrivée** au bord de la fente creusée dans le haut de l'œuf, puis chute dans le **half-pipe** (30 s de figures bonus en Score, glisse libre en Chill : règles de `RaceManager` inchangées).
- **Points de passage** (groupe `course_checkpoints`) : départ, bol droit, trou 2, trou 3, cheminée, pont. Une chute réapparaît au dernier point atteint (`Player._pick_respawn_sample` demande au niveau, comme pour le tuto et le Sans fin ; après l'arrivée, règle du half-pipe). Tomber sous le pont = réapparition au début du pont (sinon on redescendrait toute la cheminée).
- **Mode enfant** (groupe `course_direction`) : `KidAssist` demande au niveau le sens « vers l'avant » (gauche dans le bas, aucun dans la cheminée) et l'avancement le long du tour ; deux chutes depuis le même point = point suivant (« pont magique ») ; coincé 15 s (pied de la cheminée) = point suivant. Ailleurs, rien ne change (sens = droite, avancement = x).
- **Menu** : bouton « Le Half-Pipe de l'œuf » dans COURSES. **Médaille d'or provisoire** : 82 s (`RaceManager.MEDAL_GOLD`).
- **Testé** (outil hors projet `egg_bot.gd`, bot « bon joueur » qui vise les prises) : tour complet en 1:21,07 (1 chute au grappin double), arrivée en Score (bonus half-pipe) et en Chill (glisse libre) ; mode enfant depuis le bas et depuis la cheminée jusqu'à l'arrivée ; captures de chaque partie et du menu (PC, téléphone) ; check_all 143 fichiers, 0 échec.
- **Réglages en cours de route** : 1re cheminée inaccessible (le pilier descendait sous l'endroit où l'élan fait remonter Pinpouin : bol gauche resserré, `R_BL` = 2500) ; grappin double trop près du balancier (on volait dans les stalactites : trou 3 décalé à gauche) ; plateforme de départ plate (9 s à 460 px/s : pente de 450 px) ; pont plat (12 s : pente de 650 px).
- **Durée** : un tour au bot prend 1:21. Un joueur qui découvre le niveau mettra nettement plus (chutes, prises de la cheminée), mais sans doute moins de 3 minutes une fois le parcours connu : à régler avec l'équipe après les premiers essais (plus d'épreuves, œuf plus grand, ou cheminée plus longue).

## 70. « Le Half-Pipe de l'œuf » : zigzag, chemin de gauche, crevasse, habillage pixel art (22/11, version 1.60)

Retours de l'équipe sur la maquette 1.59 : raccourci possible par le dos de l'œuf, pas assez de dézoom en bas, remplacer la cheminée par des plateformes, ajouter un zigzag à droite, des panneaux, et habiller le niveau (œuf bleu glace en pixel art, grotte plus sombre).

- **Zigzag à droite** : 4 corniches de glace en pente de 10°, alternées œuf / paroi (la 1re part de l'œuf, dans le sens de l'élan). Sous le « ventre » de l'œuf, le bout libre d'une corniche dépasse son point le plus large (`_egg_reach_right`), sinon Pinpouin se coincerait en tombant. Les tremplins de l'épaule de l'œuf sont supprimés.
- **Chemin de gauche** (remplace cheminée, pilier et galerie) : une **marche** de 800 px avec une rampe arrondie (arc de 60°, l'élan du bas fait monter dessus), puis **12 plateformes-stalactites** alternées (côté paroi / côté œuf, 760 px plus haut à chaque fois), la 13e étant le **pont**. Chaque prise est 300 px au-dessus du niveau de la plateforme visée mais **dans la colonne d'en face**, à 60 px de son bord : au-dessus de la plateforme, le grappin se plantait dans son dessous (essai 1). On tire, on monte le long du bord, on lâche au-dessus et on se pose.
- **Crevasse** creusée dans le dos de l'œuf (x de -5800 à -1800, fond en V à y = -300) : plus de raccourci, il faut passer par le plafond (2 prises). Tomber dedans = retour au début du pont.
- **Points de passage** : départ, bol droit, trou 2, trou 3, marche, mi-hauteur (6e plateforme), pont, **crevasse franchie** (nouveau : sans lui, le mode enfant tombait sans fin dans la crevasse).
- **Caméra** : en bas, cadrage de la stalactite suivante (jusqu'à 4800 px devant) et dézoom jusqu'à 0,33 (`AdaptiveCamera.focus_min_zoom`, nouvelle variable, 0,5 par défaut : les autres niveaux ne changent pas) ; au-dessus de l'œuf et dans le zigzag, cadrage de la corniche suivante ; sur le chemin de gauche, de la prise suivante.
- **Habillage pixel art** : images générées par `tools/art/egg_art.py` (dossier ignoré par Godot) dans `sprites/levels/egg/`, palette des sprites du jeu. Œuf texturé sur sa vraie équation (1 pixel d'art = 6 px du monde, tramage aux transitions, éclats, fissures, neige au sommet) ; tuile de glace sur stalactites, corniches, plateformes, pont et tremplins ; rangées de glaçons sous les plateformes (décor, sans collision, jamais devant les prises) ; prises en boules de glace à anneau bleu ; **fond de roche sombre** derrière tout le niveau (cache le ciel et les montagnes) ; **14 panneaux flèches** à chaque changement de direction (style du panneau « attention »).
- **Médaille d'or provisoire** : 108 s. Bot « bon joueur » : tour complet en 1:46,33 sans chute (Score et Chill) ; mode enfant sans rien toucher : arrivée en 1:33,88 (5 chutes, « pont magique »). check_all 143 fichiers, 0 échec.

## 71. Menus : nouveau plan de la sélection des niveaux, fenêtres plus larges, tableau des scores du salon (22/11, version 1.61)

Demande de l'équipe (capture du salon et croquis du menu), choix validés : un écran à onglets derrière « Niveaux custom », fantômes dans Options, boutons en français, titre de la colonne de droite qui suit le mode. Le niveau de la 1.60 s'appelle maintenant **« L'Œuf »** (au lieu de « Le Half-Pipe de l'œuf », qui se confondait avec le niveau « Half-pipe »).

- **Largeur commune des menus** (`src/ui/MenuLayout.gd`, nouveau) : marge de 5 % de chaque côté (40 unités minimum), largeur utile plafonnée à 1400 unités (au-delà, la marge grandit) ; les panneaux d'une rangée se partagent toute la largeur. Appliqué à la sélection des niveaux, au salon multijoueur, aux Options et à Mes niveaux / Communauté.
- **Salon, « Dernière course »** (`MultiplayerLobby._fill_results`) : vrai tableau rang | nom | points | temps. Points et temps alignés à droite, chiffres de même largeur (`tnum`), points en gras, temps plus clair, ta ligne en jaune avec « (toi) », nom trop long coupé avec « … », tableau plafonné à 760 unités pour que le score reste près du nom. Le panneau prend la hauteur de son contenu (plus de grand vide en bas).
- **Sélection des niveaux** (plan de l'équipe) : en haut « MODE : ○ CHILL / ○ SCORE », chaque choix suivi d'une phrase ; trois colonnes :
  - « Autres modes » : Tutoriel, Sans fin, Niveaux custom ;
  - « Niveaux » (courses avec une arrivée) : Flat and fun, Corridor, Nice Slope, Hook you fool, Spaghetti, **L'Œuf** ;
  - « Défis figures » en Score / « Glisse libre » en Chill : 704, 917, Half-pipe.
  En Score, chaque bouton montre son record sur une 2e ligne (« pas encore de record » sinon) avec sa médaille. Logo Pinpouin en bas à droite, à côté de la version. Le bouton « Niveaux de la communauté », l'interrupteur et le dossier des fantômes restent dans la scène mais sont masqués (le fantôme se règle dans Options, où il était déjà).
- **Niveaux custom** : ouvre « Mes niveaux », qui a maintenant deux **onglets** en haut, MES NIVEAUX / COMMUNAUTÉ (`MyLevelsScreen._build`).
- **L'Œuf** ajouté aux courses du multijoueur et à l'échange de fantômes des Options.
- Testé : captures PC (1600×900, 1024×768) et téléphone (2340×1080) en Chill et en Score ; salon avec un faux classement (nom long, joueur pas arrivé) ; parcours des boutons (Niveaux custom → onglet Communauté → onglet Mes niveaux ; L'Œuf lance bien le niveau) ; check_all 144 fichiers, 0 échec.

## 72. Compteur de vitesse : repère de vitesse limite avec le frottement de glisse (22/11, pour la 1.62)

- **Équation du jeu** (`Player._apply_air_drag_and_friction`, par unité de masse, g = `gravity` = 800 px/s²) : dv/dt = g·sin θ − μ·g·cos θ − k·v². Air partout (k·v²), frottement de glisse au sol seulement (μ = `ground_friction` = 0,02). k = g·sin(10°) / `drag_terminal_speed`² : 2000 px/s est la vitesse limite **sur 10° avec l'air seul**, pas en chute libre (en chute libre : √(g/k) ≈ 4800 px/s).
- **Correction** : `Player.terminal_speed_on_slope` (repère du compteur F3) utilisait √(g·sin θ / k), sans le frottement, et affichait donc une limite un peu trop haute. Elle calcule maintenant v = √( g·(sin θ − μ·cos θ) / k ), et 0 quand la pente ne vainc pas le frottement (≤ ~1,15°).
- **La physique ne change pas** : seule cette fonction d'affichage est modifiée (aucune médaille à remesurer).
- Vérifié : 8° → 1658, 10° → 1883, 15° → 2349, 20° → 2729 px/s, identique à l'intégration numérique de l'équation (8° : 1658, 15° : 2349) ; check_all 144 fichiers, 0 échec.

## 73. « Le Gruyère de glace » : maquette de la partie 1 + balançoire au PUMP (22/11, pour la 1.62)

- **Niveau** `src/levels/LevelGruyere.tscn` + `src/levels/gruyere/GruyereGenerator.gd` (géométrie calculée, comme L'Œuf). Pas encore dans le menu (maquette).
- **Motif répété 3 fois**, de plus en plus dur : 3 piliers « vague » sur le vide (creux puis lèvre à 24°), **plafond-guide** en voûte au-dessus de chaque trou (filet de sécurité : rabat sur le pilier suivant si on saute trop haut), **grand bol** puis **tremplin à 45°**, **grand saut** avec **zone de dézoom** (caméra `focus_point`, zoom 0,4 au plus large). Motif 1 : on se pose sur une pente. Motifs 2 et 3 : la plateforme est plus haute que la fin du saut, il faut **grappiner l'œuf** (au-dessus de la plateforme, en retrait du bord, comme les ateliers FALAISE : on tire, on monte, on lâche au-dessus).
- La trajectoire du saut est **calculée** (gravité + air, mêmes lois que le joueur) depuis la vitesse de décollage mesurée au bot (`JUMP_SPEED`) ; l'arrivée ou l'œuf sont posés dessus.
- **Points de passage** : départ, début de chaque série de piliers, bol (réapparition sur le 3e pilier : Player limite la vitesse de réapparition à 1200 px/s, trop peu pour le grand saut si l'on repart dans le bol).
- **Arrivée provisoire** : un pilier, l'arche, le half-pipe (mur au bout). Les cavernes viendront s'intercaler ici.
- **Balançoire (nouvelle mécanique, `HookingInAirState.swing`)** : PUMP tenu près du bas du balancier (±45°) pousse le long de l'arc dans le sens du mouvement (700 px/s², jusqu'à 1250 px/s) ; presque arrêté, sens de la flèche tenue. Sans PUMP, rien ne change. Constantes `SWING_PUMP_*`.
- **Bot** (`tools` hors projet : `gruyere_bot.gd`, env FIRE_D, NOPUMP, NOSWINGPUMP, PULL, LOG, SHOTS ; `gruyere_view.gd` avec NOBG=1) : partie 1 en 42,9 s sans chute (grappin lancé à 800, 950 ou 1100 px de l'œuf : 0 chute) ; sans PUMP : 48 à 59 s, 0 ou 1 chute.
- Itérations notées dans le code : remontée du bol raccourcie (trop d'élan perdu), plafonds sur les 3 trous (survol des piliers à grande vitesse, atterrissage à plat au fond du bol), pilier long après l'œuf qui descend d'abord (sinon on n'en ressortait pas), départ en haut d'une pente (sans PUMP, 450 px/s au 1er trou).
- **Version 1.62 (code 65)** : le Gruyère de glace est dans le menu (colonne Niveaux, sous L'Œuf), dans le multijoueur et dans l'échange de fantômes ; or provisoire 44 s (`MEDAL_GOLD`). Vérifié : Chill 41,3 s ; mode enfant sans toucher à rien : arrivée en 60,9 s (3 chutes, « pont magique » compris) ; menus en Chill et en Score (PC 1600×900, 1024×768, téléphone 2340×1080) ; check_all 146 fichiers, 0 échec.

## 74. Cavernes générées (graine, N entrées / M sorties) et fin du Gruyère de glace (23/11, version 1.63)

- **Générateur** `src/levels/cave/CaveGenerator.gd` (`class_name CaveGenerator`, un nœud réutilisable) : `cave_seed`, `entry_lanes` / `exit_lanes` (étages des entrées et sorties), `entry_angles` θ / `exit_angles` φ, `columns`. Une graine donne toujours la même caverne.
  - **Plan** : colonnes (`COL_W` 2600) × étages (`LANE_GAP` 1250). Entre deux colonnes, chaque étage est un **couloir** (épreuve : glissade, trou, balancier, double prise ; plus dur en haut, plus sûr en bas) ou une **salle de croisement** de deux étages : rester en haut (balancier), se laisser tomber (descendre d'étage), rester en bas, monter au grappin (deux prises). Salle à 4 ouvertures = X ; nœud à 2 sorties = Y.
  - **Routes** tirées au hasard d'une entrée vers une sortie (on ne change d'étage que dans une salle) : la caverne est leur réunion, donc **aucun cul-de-sac par construction**. `check_plan()` revérifie sur les passages réels : tout nœud atteignable et menant à une sortie, chaque sortie atteinte, chaque entrée vers au moins 2 sorties, au moins un X et un Y ; sinon nouveau sous-tirage avec la même graine.
  - Contrôle sur 1 000 graines pour 4 réglages (2→3, 3→4, 4→2, 3→3), en 8 et 10 colonnes : 100 % conformes (`tools/cave_check.gd` hors projet). Planche des graines : `tools/cave_sketch.gd` + `tools/py/cave_planche.py`.
  - **Géométrie** : collisions en chaînes de segments ouvertes (les ouvertures entre couloirs ne sont pas des murs), roche dessinée en tranches (montagne moins les galeries), **voile de glace léger** dans les galeries (on voit le décor à travers), contour sombre et bordure de glace sur les sols. Dôme au-dessus des trous à prises (prise plus haute = vrai balancier). Pas de simple trou juste après un balancier (on en sort lancé très loin).
  - **Grappin** : la roche des cavernes est dans le groupe `no_hook` : le crochet n'y tient pas (`Chain.gd`), seules les prises comptent ; la « chute sans retour » ignore aussi cette roche (`Player._has_rescue_hook_in_reach`).
- **Gruyère de glace** : après la partie 1, 3 cavernes (graines 1440, 2302, 3303 ; 2→3, 3→4, 4→2 étages ; 10 colonnes) reliées par des **passages à l'air libre** (rebord de sortie, balcon d'entrée du même étage ; tomber entre les deux ramène sur le sol de l'étage le plus bas : pas de chute mortelle). Fin : la sortie du haut se laisse tomber dans le **half-pipe**, celle du bas y monte au grappin (deux prises). Arche sur le deck gauche.
  - **Points de passage** : chaque carrefour touché au sol ; un puits fait réapparaître au dernier carrefour. Mode enfant : « pont magique » = carrefour suivant.
  - **Œufs (partie 1)** : même place, mais la descente qui suit est 650 px plus bas : on attrape l'œuf par en dessous, balancier, on retombe dans la pente (demande de l'équipe).

## 75. Cavernes moins hautes, dézoom haut / bas, panneau des montées (23/11, version 1.64)

- Retour de l'équipe (1.63) : « cul-de-sac » en passant par le bas, cavernes trop hautes, dézoom souhaité sur les galeries du dessus et du dessous.
- Le « cul-de-sac » était une **montée obligatoire** (salle de croisement dont la galerie du bas n'a pas de suite : il faut monter au grappin) dont les prises étaient hors de l'écran. Désormais : **panneau flèche « haut »** au pied du rebord, et la caméra montre les prises.
- **Étages plus serrés** : `LANE_GAP` 1250 → 950, `TUNNEL_H` 720 → 620, `PIT_DEPTH` 300 → 220, dôme 860 ; prise 1 des montées à 700 px du sol. Un couloir à prises (balancier, double) n'est placé que si l'étage du dessus n'est pas creusé au même endroit (place pour le dôme) ; l'étage du haut garde donc la plupart des balanciers.
- **Caméra** (`AdaptiveCamera.focus_point2`, `GruyereGenerator._cave_focus`) : dans une caverne, le cadre englobe Pinpouin et les carrefours de la colonne suivante sur l'étage du dessus et celui du dessous (s'ils existent), zoom 0,4 au plus large ; il ne change qu'à chaque colonne.
- Contrôle 1 000 graines × 3 réglages : 100 %. Bot : route du haut 2:04 (la plus rapide), du bas 2:34, au hasard 2:43 à 3:16, mode enfant 3:01 ; or 125 s.

## 76. Boosts « Trackmania », plafonds accrochables, rampes, vide tout en bas (23/11, version 1.65)

- **Boost réparé** (`src/levels/boost/BoostArea.gd` / `.tscn`, flèches jaunes et rouges d'origine `Speed_arrow1/2.png`). Il n'avait jamais marché : aucun niveau ne l'activait, la scène gardait des noms Godot 3 (`frames`, `extents` : flèche invisible, zone minuscule) et l'effet (64 px/s) était mangé par la limite de vitesse. Scène réécrite au format Godot 4 (mêmes nœuds, mêmes images).
- **Mode turbo** (par défaut, `turbo_mode`) : tant que le pingouin est dans la zone, puis `boost_time` s après, **accélération** dans le sens de la flèche (au sol : le long de la pente). `boost_strength` de 0 à 1 = **spectre de couleur** proportionnel (blanc nul → jaune → orange → rouge), accélération = force × 1800 px/s². Le jaune (0,25 = 450 px/s²) suffit pour grimper une pente de 20°. `in_air` : boost en l'air (zone colorée flottante) ; `arrow_scale` : taille de la flèche. Couleur par shader (`boost_tint.gdshader`) : les PNG ne sont pas modifiés. Traînée du pingouin à la couleur du boost, son provisoire `boost.wav`. Anciens réglages `impulse_*` / `accel_*` conservés (utilisés seulement si `turbo_mode = false`). `Player.pad_boost()` / `_apply_pad_boost()`.
- **Cavernes** (`CaveGenerator`) :
  - **plafonds accrochables** (`hookable_ceilings`) sur toute la longueur : corps « Plafonds » hors du groupe `no_hook` ; habillage bandeau de glace + stalactites (`sprites/levels/cave/plafond_glace.png`, nouvelle image). Murs et reste de la roche : toujours non accrochables ;
  - **plus de trous mortels entre deux galeries** (`pits_only_bottom`) : aux étages du haut, les épreuves passent au-dessus d'une **cuvette** arrondie sans danger ; **tout en bas**, le trou traverse la montagne et donne sur le **vide** (boost en l'air au-dessus des trous simples) ;
  - **rampes** (`climb_style = "rampe"`) : une montée obligatoire devient une pente (~21°) jusqu'à la sortie haute, avec un boost orange au pied et deux rappels jaunes. `climb_style = "grappin"` remet les deux prises (levier de difficulté pour de futures cavernes) ;
  - petits **rappels** jaunes dans une glissade sur deux de la moitié basse.
- Contrôles : 1 500 graines (4 → 2 étages, 10 colonnes) : 100 % ; check_all 147 fichiers, 0 échec. Bot : bas 1:55 (le plus rapide), haut 2:07, hasard 2:07 à 2:16, Chill 1:51, sans PUMP 2:07, mode enfant 2:14 ; une rampe se monte seule depuis 300 px/s (≈ 1240 px/s en haut). Or 116 s.

## 77. Zones de vide, virages en morceau de pipe, 4e caverne, retours de test (23/11, version 1.66)

- **Retours de test 1.65** :
  - **caméra** : tout en bas d'une caverne, le cadre garde aussi le sol de sa propre galerie plus loin et 260 px dessous (`GruyereGenerator._cave_focus`) ;
  - **arrivée par le bas** : rampe à boosts (virages PipeBend : creux, montée à 28°, arrondi) qui arrive pile sur le deck du half-pipe ; plus de prises de grappin ;
  - **chute en pleine figure contre un plafond** : Pinpouin à l'envers « touchait le sol » sur le plafond (capteurs tournés vers le haut, normale de segment renvoyée vers le haut) ; la roulade le figeait 1 s en l'air (« mur blanc »). `LandingStyle.on_real_floor()` exige un contact SOUS Pinpouin ; `TrixState`, `CrashState`, `StaggeredState` et la détection d'atterrissage s'en servent ; en l'air, la roulade et l'étourdissement laissent agir la gravité. Vérifié avant / après (`ceil_trick.gd` hors projet).
- **Virages** (`src/levels/cave/PipeBend.gd`, nouveau, `class_name PipeBend`) : arc réglable (cap de départ, angle de virage signé de 0 à 180°, rayon), droites, raccords, et `boosts_along()` qui pose des boosts dans les montées (force selon la pente, couleur = force).
- **Angles θ / φ des cavernes** (`CaveGenerator.entry_angles` / `exit_angles`, de -90 à +90, rayons `entry_bend_radius` / `exit_bend_radius` ou par étage `entry_radii` / `exit_radii`) : les couloirs restent à 8° dans la montagne ; devant une entrée / après une sortie, un virage hors de la montagne : rampe d'accueil (θ > 8, on arrive en tombant), tube courbe avec plafond qui plaque et boosts en l'air (θ < 8, on arrive par en dessous), tremplin (φ < 8), plongeon en tube (φ > 8, plafond + 600 px tout droit, sinon on décollait). Toits en pente (on ne reste plus coincé contre le flanc). Bouts exposés : `exit_tips`, `entry_tips`.
- **Zones de vide** entre cavernes (croquis de l'équipe) : tremplins à -18° en sortie, rampes d'accueil à 55° en entrée ; les entrées sont un étage + 150 px plus bas que les sorties de même numéro, calculé avec la vraie physique : de 1000 à 2200 px/s on retombe en face, plus lent un étage plus bas, tout en bas le vide. **Échelle d'œufs** pour monter (un par sortie sauf la plus haute, deux à enchaîner pour monter de deux) + deux balançoires au-dessus. Zone 2 : la sortie du bas plonge (+70°) dans un **virage en U** à boosts qui remonte dans l'entrée du bas de la caverne 3 **par en dessous** (-55°). Caméra : cadre sur l'entrée en face et l'œuf de l'étage (zoom jusqu'à 0,33).
- **4 cavernes** (graines 1440, 2302, 3303, 4404).
- **Stalactites** : bandeau lisse + stalactites posées tous les 110 px là où un bruit (graine de la caverne) dépasse 0 ; 4 tailles selon sa valeur ; plafond lisse ailleurs (nouvelles images `plafond_glace_lisse.png`, `stalactite_1..4.png`).
- **Routes équivalentes** : rappels jaunes dans les glissades de tous les étages ; au-dessus des trous à prises (sans vide dessous), un boost en l'air au milieu ; un boost à l'arrivée de chaque trou. Bot : haut 2:14, bas 2:09 (rester sur son étage) ; changer d'étage (œufs, montées au grappin) coûte du temps : hasard 2:23 à 3:04 ; Chill 2:40 ; sans PUMP 2:30 ; mode enfant 2:32. Or 130 s.
- Contrôles : 1 000 graines (4 → 3 étages) : 100 % ; check_all 148 fichiers, 0 échec.

## 78. Œufs au milieu du vide, U plus doux, or à 2:00, Pinpouin collé aux plafonds (23/11, version 1.67)

- **Œufs** (retour de l'équipe : « pile entre les deux plateformes, sur la trajectoire mais un peu plus haut, pour appuyer le grappin ») : `LADDER_EGG` = 1250 px après le tremplin, 470 px plus haut. Au bot, en se balançant, Pinpouin butait sous la rampe d'accueil du dessus : rampes raccourcies (rayon 1400 -> 1000) et tremplins à -15° (au lieu de -18°). Recalculé : de 1300 à 2500 px/s on retombe en face, plus lent un étage plus bas ; la trajectoire la plus rapide passe ~250 px sous l'œuf ; le bout de la rampe du dessus est 570 px à droite et 200 px sous l'œuf. Bot : en lâchant à hauteur de l'œuf on monte d'un étage, et on peut enchaîner l'œuf du dessus.
- **Virage en U plus doux** : le plus grand rayon qui tient (750 au lieu de 500).
- **Pinpouin collé sous un plafond** (vu au bot, jusqu'à 28 s) : en longeant un plafond qui descend, la projection « à la Godot 3 » retirait aussi la gravité à chaque image. `Player._apply_godot3_slide` : contre un plafond, on n'enlève que la vitesse qui rentre dedans (sols et murs inchangés) ; `Player._ray_sees_floor` : un capteur tourné vers le haut ne compte plus comme sol. Hook you fool (gap_bot) : temps identique au centième avant / après ; L'Œuf 107 s (inchangé).
- **Or : 2:00** (demande de l'équipe ; Manu 2:07 avec des ratés). Bot : haut 2:10, bas 2:09, hasard 2:00,5 à 3:04, sans PUMP 2:06, Chill 2:23, mode enfant 2:50.

## 79. 100 % air + glace : plus de plafonds de vitesse, air au grappin, pump à puissance limitée (23/11, version 1.68)

Demande de l'équipe : « enlever tous les plafonds, laisser 100 % air + glace ».

- **`SUPER_MAX_SPEED`** (3000 px/s par axe) et **`MAX_SPEED_HOOKED`** (1000 px/s par axe, `HookingInAirState`) ne sont plus appliqués ; noms gardés. Nouvel interrupteur `Player.hard_speed_caps` (false) qui remet des plafonds sur la vitesse TOTALE : `HARD_CAP_SPEED` = 5000 (au-dessus de la chute libre √(g/k) ≈ 4800) et `HARD_CAP_SPEED_HOOKED` = 2600 (balancier à corde maximale ≈ 2530).
- **Résistance de l'air au grappin** : avant, rien ne freinait pendant qu'on était accroché (`_apply_soft_speed_caps` sortait tout de suite) ; maintenant air (et glace si l'on glisse accroché), comme partout.
- **PUMP** : comme un moteur, force limitée à basse vitesse, puissance limitée à haute vitesse. Sous `pump_max_speed` (1650) : le pump d'avant, inchangé. Au-dessus (avant : rien) : gain = P / v, avec P = (k·v² + μ·g)·v à 1650 sur le plat (≈ 182 500) : ≈ 110 px/s² à 1650, 60 à 3000 ; l'impulsion d'un appui suit la même loi (+22 px/s à 1650, +12 à 3000). `Player.pump_power()`. Essai abandonné : puissance pure partout (gain = P / v dès 400 px/s) -> pump trop faible entre 400 et 1650 (Flat 64,5 -> 86 s, Sans fin 0 saut sur 37, Hook you fool pas fini).
- **L'Œuf** : avec l'air au grappin, la 2e prise du plafond était hors de portée après le balancier sur la 1re (le bot tombait en boucle) : plafond abaissé de 100 px (`CEIL_UNDER` 750 -> 650).
- Compteur de vitesse : jauge jusqu'à 5000 (était 3000) ; F2 : « Pump : vitesse d'équilibre sur le plat ».
- **Avant / après aux bots** (mêmes terrains) : Flat 64,5 -> 62,2 s ; Corridor 62,4 -> 62,6 ; Nice Slope 41,2 -> 40,4 ; Spaghetti 32,8 -> 32,2 ; Hook you fool 86,3 -> 82,7 (**or 86,5 -> 83**) ; L'Œuf 107,0 -> 108,2 ; tuto (course finale) 15,6 -> 15,5 ; Gruyère bas 2:14 -> 2:10, haut 2:34 -> 2:16 ; Sans fin (trous passés) grappin 36/39 -> 41/43, double 29/31 -> 25/29, montée 50/50 -> 55/58, plafond 21/21 -> 21/21. Enlever les deux plafonds seuls : aucun effet mesuré ; l'air au grappin : +2 s sur Hook you fool (compensé par le pump au-delà de 1650). Aucune traversée de sol vue.
- Outils hors projet : `medal_bot.gd` / `gap_bot.gd` acceptent `SEED=<n>` (graine fixe, comparaisons avant / après).


## 80. Fond dans le bon ordre de profondeur, plus de ralentissements au sol (23/11, version 1.69)

Retours de l'équipe : « les montagnes, plus loin que le glacier, bougent plus vite que lui » et « des ralentissements au sol par moment, même lentement ; en sautant à ce moment on a un boost ; l'air n'a pas ce problème ».

- **Fond (`VerticalParallax.gd`, disposition Alto)** : la vitesse de chaque plan était donnée par son RANG d'affichage (`parallax_speeds` [0,2 ; 0,35 ; 0,5] dans l'ordre de `alto_z`), d'où montagnes 0,5 et glacier 0,35. Nouveau dictionnaire `alto_speeds` (nuages 0,2, montagnes 0,35, glacier 0,5) : le plan le plus proche défile le plus vite. Le glacier, passé devant, cachait les montagnes avec sa brume : rangée `alto_rows.glacier` -100 -> -70 (à -55, la bande sombre du bas des nuages réapparaît). Effet de bord : le pied des falaises du glacier est en grande partie sous l'écran.
- **Ralentissements au sol (`Player.gd`)** : mesurés avec une sonde (`ground_probe.gd`, hors projet : ▶ tenu, perte = vitesse prévue par la physique - vitesse réelle). Niveaux normaux propres (0 à 1 perte de 12 px/s) ; cavernes du Gruyère : pertes de 20 à 100 px/s en une image. Deux causes :
  1. au sommet d'une bosse, les deux rayons de sol touchent de part et d'autre et leur normale moyenne est fausse (jusqu'à 24°) ; le filtre « arête fantôme » remplaçait la vraie collision par cette normale -> vitesse tordue vers le bas (452 -> 352 px/s). Maintenant, si les deux capteurs diffèrent de plus de 10° (`GHOST_RAYS_AGREE_DEG`), le filtre ne s'applique pas ;
  2. aux jonctions de segments, 2 ou 3 contacts dans la même image, chacun retirant un peu de vitesse (≈ 6 %). Le lissage GLISSE LISSE (1.53) prend maintenant comme référence la normale du vrai contact au sol de l'image précédente (`_last_floor_n`, effacée dès qu'une image n'a pas de contact) au lieu de celle des capteurs, et lisse dès 0° (avant : au-delà de 0,5°). Physiquement, c'est une glisse sans frottement sur une courbe : la vitesse ne change pas en suivant le sol.
  - Sonde avant / après (30 s) : caverne 2, 9 pertes / 293 px/s -> 6 / 167 ; les pertes restantes sont toutes des **atterrissages** (vitesse verticale absorbée, 75 % rendue par `landing_speed_keep`), pas de la glisse. Niveaux normaux inchangés.
- **Bots avant / après** : Corridor 62,6 -> 62,5 s ; Nice Slope 40,4 -> 39,7 ; Spaghetti 32,2 -> 31,3 ; Flat 62,2 -> 63,3 ; Hook you fool 82,7 -> 88,4 ; L'Œuf 108,2 -> 106,6 ; Gruyère haut 2:16 -> 2:09, bas 2:10 -> 2:16 (2 chutes du bot dans la caverne 3), hasard 2:58 -> 3:27 (autres routes) ; Sans fin mitigé (deux types mieux, deux moins bien). Les trajectoires divergent dès 1 px/s d'écart (Hook you fool : écart de 1 px/s à 1,1 s, puis sauts et grappins différents) : ces écarts sont du chaos du bot, pas une perte de vitesse au sol (vitesse et pertes au sol mesurées identiques ou meilleures). Médailles non touchées.

## 81. Sols des cavernes lissés à la source, coins saillants sous la capsule (23/11, version 1.70)

Question de l'équipe : « les plateformes de Flat and fun et celles des cavernes sont différentes ? Encore des bugs dus au terrain dans les cavernes, plus sur Flat ». Mesure de la géométrie (outil `terrain_stats.gd`, hors projet) : Flat = une courbe de bruit, un point tous les 64 px, 0,4 % de cassures de plus de 10° ; cavernes = 448 morceaux (courbes de 8 à 12 points) raccordés bout à bout, 8 % de cassures de plus de 10° dont 146 de plus de 25°.

- **`CaveGenerator.gd`, `_smooth_collision_chains()`** (interrupteur `smooth_floors`, true) : juste avant de créer les collisions, les morceaux de sol qui se touchent bout à bout et continuent dans un sens voisin (< 60°) sont recollés en une seule chaîne ; les points à moins de 2 px sont fusionnés ; chaque coin « de sol » (pentes < 55° des deux côtés, `SMOOTH_SLOPE_MAX_DEG`) qui tourne de plus de 4° (`SMOOTH_MAX_TURN_DEG`) devient un petit arc de Bézier tangent aux deux segments (au plus 90 px de chaque côté, `SMOOTH_MAX_CUT`). Murs et plafonds accrochables inchangés. La bordure dessinée suit les chaînes lissées ; écart à la forme d'origine : quelques pixels. Résultat : cassures de sol de plus de 10° dans les cavernes 414 -> 0 (celles qui restent dans la zone sont des murs, des plafonds accrochables et le contour des œufs).
- **`Player.gd`, coins saillants** : la capsule de Pinpouin est couchée et ne tourne pas ; son dessous est plat (20 px). Sur une pente raide (rampes à 27° des cavernes, montée vers l'arrivée), un sommet du sol touchait ce dessous plat et le moteur renvoyait la normale (0, -1) : vitesse verticale effacée (1836 -> 1618 px/s en une image), sous le seuil du filtre « arête fantôme » (35°). Nouveau test dans `_is_ghost_collision` : si les deux capteurs voient la même pente et que le contact est sur ou au-dessus de la corde entre leurs points d'impact (coin saillant), le contact est fantôme dès 3° d'écart (`GHOST_VERTEX_MIN_DEG`, jusqu'à 50°) ; un contact sous la corde (vrai creux) n'est pas touché.
- **Sonde avant / après (30 s)** : caverne 4 + arrivée 1 366 -> 0 px/s perdus ; cavernes 1 à 3 : il ne reste que des atterrissages ; Flat, Nice Slope, Spaghetti : 0 perte.
- **Bots 1.69 -> 1.70** : Flat 63,3 -> 63,2 s ; Corridor 62,4 -> 63,8 ; Nice Slope 39,8 -> 40,2 ; Spaghetti 32,9 -> 32,8 ; Hook you fool 88,4 -> 85,9 ; L'Œuf 108,5 -> 106,2 ; Gruyère haut 2:09 -> 2:20, bas 2:16 -> 1:59, hasard 3:27 -> 2:32 (moyenne 2:38 -> 2:17) ; Sans fin : grappin 32/41 -> 45/45, double 30/30 -> 22/27, montée 41/49 -> 56/56, plafond 22/22 -> 22/22. Médailles non touchées.

## 82. Sols lissés partout : courbes C², au plus 1° d'un segment au suivant (23/11, version 1.71)

Demande de l'équipe : « réduire encore la pente entre les bouts de terrain… des courbes C^infini en vrai ». Réponse : un sol de collision reste une suite de segments ; 0,001° est impossible (il faudrait des segments de 0,01 px, plus fins que la précision des nombres du moteur, ~0,016 px vers x = 150 000) et inutile (à 1 500 px/s, Pinpouin avance de 25 px par image). Choix de l'équipe : **option 2** (courbes C², 1° par segment, tous les niveaux) ; **option 3** (glisse sur la courbe mathématique exacte) gardée pour plus tard dans la feuille de route.

- **`src/levels/SmoothCurve.gd`** (nouveau, `class_name SmoothCurve`, commun) : `smooth_open` (lignes) et `smooth_closed` (contours de polygones). Le contour est coupé aux **coins durs** (mur : pente > 55° ; vrai angle : > 30°, > 60° dans les cavernes), chaque tronçon est recoupé (points posés sur les segments d'origine, tous les 24 px, jusqu'à 48 px près d'un coin fort, 96 px dans les cavernes), puis remplacé par sa **B-spline cubique uniforme** (C² : tangente et courbure continues), serrée aux bouts (bouts et directions inchangés), découpée morceau par morceau en juste assez de pas pour ne jamais tourner de plus de 1° (`MAX_TURN_DEG`), sans pas plus court que 1,5 px (`MIN_STEP_PX`, précision des nombres) ; points alignés retirés.
- Appliqué aux **collisions** de : `sol.gd` (Flat, Corridor, Nice Slope, Hook you fool, Spaghetti, Sans fin, Chill 704 / 917), `Tremplin.gd`, `HalfPipe.gd`, `GruyereGenerator._add_body`, `EggGenerator._add_body` et `_chain_to_segments`, `BateauGenerator` (tuto), `CaveGenerator` (remplace les arcs de Bézier de la 1.70). **Le dessin garde ses points d'origine** (art inchangé) : écart dessin / collision mesuré < 1 px (Flat, Spaghetti, Gruyère, Chill), 1,5 px (tuto), 3,3 px au plus (L'Œuf). Point d'indice 0 et coins durs conservés (le coin du deck du half-pipe, `poly[1]`, lu par `RaceManager`, est vérifié inchangé). Non touchés : niveaux dessinés / communauté (forme choisie par leur auteur), œufs à grappin, plafonds accrochables des cavernes.
- **Cassures de plus de 1° (segments de sol)**, avant -> après : Flat 3 483 -> 62, Nice Slope 3 243 -> 62, Spaghetti 5 548 -> 69, Hook you fool 4 973 -> 220, Chill 704 9 784 -> 158, Chill 917 1 970 -> 38, tuto 773 -> 84, Gruyère 5 791 -> 983. Celles qui restent : coins durs voulus (bords, murs, lèvres de tremplin), virages très serrés (rayon < 86 px : pas de 1,5 px, jusqu'à ~2°), contour des œufs et plafonds accrochables. Courbes de plus de 5° : Flat 644 -> 42, Spaghetti 1 294 -> 49, Chill 704 3 267 -> 107.
- Chargement des niveaux : +0 à +0,2 s (essai abandonné : subdivision + nettoyage, +0,3 à +1,5 s ; remplacé par l'échantillonnage direct de la B-spline).
- **Sonde** : aucune perte au sol hors atterrissages (Flat, Nice Slope, Hook you fool, cavernes) ; Spaghetti : une perte de 15 px/s (creux serré).
- **Bots 1.70 -> 1.71** : Flat 63,2 -> 62,5 s ; Corridor 63,8 -> 61,5 ; Nice Slope 40,2 -> 39,6 ; Spaghetti 32,8 -> 31,7 ; Hook you fool 85,9 -> 85,6 ; L'Œuf 106,2 -> 108,2 ; tuto (élève des invites) course finale 15,8 s, 0 atelier passé ; Gruyère (bot avec `FIRE_D=1000` ; à 900, il reste pendu sous l'œuf 3 après une approche différente, limite du bot) haut 2:21 -> 2:25, bas 1:52 -> 2:04, hasard 2:25 -> 3:07 (autres routes tirées dans les cavernes) ; Sans fin : comparable (le terrain du Sans fin est tiré au hasard à chaque partie : grappin double 25/29 avec comme sans le lissage). Médailles non touchées.
- Outil hors projet : `terrain_stats.gd` (env `KMIN`, `DETAIL=1|2` : cassures par objet).

## 83. Options à onglets, plein écran, caméra douce, zoom libre, air et frottement à l'écran, figure fixée (23/11, version 1.72)

Demandes de l'équipe (23/11). Choix validés : zoom libre au stick droit (R3 tenu) et au pincement ; le zoom libre s'ajoute au zoom automatique ; onglet Développeur visible, en dernier.

- **Options rangées en onglets latéraux** (`OptionsScreen.gd`, `_build_tabs`) : JEU (mode enfant, aide au début, clin d'œil, tuto figé, fantôme), AFFICHAGE (plein écran, taille de l'interface, zoom libre, flèches multi), SON (musique, effets), FANTÔMES (échange, l'ancienne colonne de droite), DÉVELOPPEUR (panneau physique F2, vitesse F3, air et frottement, figure fixée). Les nœuds de la scène et leurs variables sont gardés, simplement déplacés dans les pages. Manette / clavier : haut / bas dans les onglets (arriver sur un onglet l'ouvre), droite pour entrer dans la page, gauche pour revenir. Dernier onglet ouvert retenu.
- **Plein écran** (`Settings.fullscreen`, `apply_fullscreen`) : case dans AFFICHAGE + touche **F11** partout ; mémorisé et rétabli au lancement (PC) ; dans le navigateur, seulement par la case ou F11 (le navigateur exige un geste du joueur) ; masqué sur téléphone (déjà plein écran).
- **Caméra douce** (`AdaptiveCamera.gd`, `smooth_follow_enabled`) : le zoom automatique, le regard vers l'avant et la hauteur de la vue passent par des **ressorts amortis** (« smooth damp ») : départ en douceur, vitesse continue, plus de saut de vitesse à chaque nouveau palier de zoom ; la marge « drag » verticale de Godot (vue figée puis qui repart d'un coup) est remplacée par un ressort court (`follow_y_time` 0,12 s ; saut direct au-delà de `snap_distance`, ex. réapparition). Mesure (accélération de la vue, px / image², 40 s de course au ▶ + PUMP + sauts) : à-coups de plus de 10 px / image² : Gruyère 25 -> 3 (horizontal) et 38 -> 2 (vertical), Spaghetti 16 -> 5 et 21 -> 3, L'Œuf 16 -> 10 et 21 -> 0. Les à-coups horizontaux qui restent viennent des chocs de Pinpouin lui-même (la vue le suit sans retard en x).
- **Zoom libre** (`Settings.free_zoom`, coupé par défaut ; `Settings.zoom_factor` de 0,5 à 1,8, non mémorisé) : molette (clic molette = zoom auto), manette : tenir R3 et pousser le stick droit (clic court sur R3 = zoom auto ; le stick droit vise aussi le grappin, sans gêne), téléphone : pincer à deux doigts dans la zone de jeu (`TouchControls._pinch_input` : le 1er doigt lance le grappin comme avant ; un 2e doigt posé moins de 0,3 s après transforme le geste en pincement et relâche le grappin). Le facteur multiplie le zoom automatique (lissé lui aussi).
- **Air et frottement sous la vitesse** (`Settings.show_coefs`, onglet Développeur ; `SpeedMeter._update_coefs`) : « Air k = 3,47·10⁻⁵ /px −N px/s² » et « Glace μ = 0,020 −N px/s² » (freinage de la dernière image, `Player.last_air_decel` / `last_friction_decel`), en **gras blanc** quand le jeu l'applique (frottement : au sol ; air : dès que Pinpouin bouge, grappin compris), gris pâle sinon (3 images de suite avant de changer : pas de clignotement). Le cadre s'affiche aussi sans le compteur de vitesse.
- **Figure fixée** (`Settings.fixed_trick`, onglet Développeur ; `TrixState.enter`) : « Au hasard (normal) » ou Toupie / Boule / Étoile ninja / Carpe (`Settings.TRICKS`, noms de `TrickScore.gd`).
- Physique inchangée : bots identiques à la 1.71 (Flat, Corridor, Nice Slope, Spaghetti, Hook you fool, L'Œuf ; Sans fin tiré au hasard) ; tuto (élève des invites) terminé.

## 84. Bouton « Quitter le jeu » dans le menu principal (23/11, version 1.73)

Demande de l'équipe : on ne pouvait quitter le jeu que par le menu pause, en pleine course.

- `LevelSelectionScreen._add_quit_button()` : bouton « Quitter le jeu » en bas du menu principal, juste après « Options » (copie de son style). PC seulement : masqué dans le navigateur (impossible de fermer l'onglet) et sur téléphone (geste « accueil »), comme dans le menu pause.
- Confirmation comme dans le menu pause : 1er clic -> « Sûr ? Clique encore » (rouge foncé) pendant 3 s, 2e clic -> `get_tree().quit()`. Vérifié : un seul clic ne ferme pas le jeu, deux clics le ferment.

## 85. Fond « Thalès complet » : le dézoom est une caméra qui recule (27/11, version 1.74)

Retour de l'équipe : « là où on glisse, ça va encore moins vite que le glacier du fond ; plus on s'éloigne, plus les couches doivent aller lentement : c'est Thalès, non ? ».

- **Cause** : les plans du fond ignoraient le zoom de la caméra (`scroll_ignore_camera_zoom`) pour garder leur taille, donc aussi pour leur vitesse, alors que la piste ralentit à l'écran quand on dézoome. Au zoom 0,4 (trous, cavernes), la piste défilait à 0,4 et le glacier toujours à 0,5 : il passait devant. La correction de la 1.69 n'avait remis l'ordre qu'au zoom 1.
- **Correction (choix B de l'équipe)**, `VerticalParallax.gd` (`thales_dolly`, `dolly_reference_zoom`, `dolly_horizon_row`) : en perspective, un objet à la distance Z se déplace à l'écran de f·T/Z quand la caméra se décale de T (Thalès). Piste à la distance 1, plans à Z = 1 / `alto_speeds` (glacier 2, montagnes ~2,9, nuages 5). Le dézoom z de la caméra est traité comme un recul D = 1/z − 1 : taille d'un plan = Z / (Z + D), vitesse à l'écran = 1 / (Z + D). Au zoom 0,33 : piste ×0,33, glacier ×0,5, montagnes ×0,59, nuages ×0,71 ; l'ordre des vitesses (piste > glacier > montagnes > nuages) est toujours respecté, quel que soit le zoom.
- Les plans rétrécissent vers le **point de fuite** : centre de l'écran en largeur, **ligne d'horizon** (ligne 75 sur 180 : pied des montagnes / haut de la brume) en hauteur. (Avec le centre de l'écran en hauteur, le bas sombre des nuages apparaissait entre les montagnes et la brume.) Au dézoom, les falaises du glacier remontent dans l'image ; leurs prolongements évitent tout vide.
- Le défilement est **cumulé image par image** (pas recalculé depuis la position absolue de la caméra : sinon le fond sauterait à chaque changement de zoom).
- Les images quittent leur `ParallaxLayer` pour un nœud `DollyPlans` placé en coordonnées d'écran (le `ParallaxBackground` recalculait la place de ses plans selon le zoom après notre placement : l'image se décalait). La répétition de texture est remise sur ce nœud ; `SkyCycle.gd` teinte aussi `DollyPlans` (ciel du Sans fin). Aucune image modifiée.
- `thales_dolly = false` remet le fond de la 1.73.
- Vérifié : Nice Slope, Gruyère, Chill 704, Sans fin (jour et nuit), L'Œuf (fond de grotte, non concerné) ; tuto (élève des invites) terminé ; physique inchangée.

## 86. Thèmes du fond : bas du glacier et ciel lointain (27/11, version 1.75)
Demande de l'équipe : « continue le glacier plus bas en générant de l'art semblable » et « au-dessus des nuages, un plan encore beaucoup plus loin : le ciel, voire les étoiles ». Trois propositions de chaque ont été dessinées ; réponse : « je les veux tous, en thème dans les options ».
- **6 nouvelles images** (`sprites/levels/fonds/`, 320 px de large comme les fonds d'origine, répétées en largeur), générées par `tools/art/fond_themes.py` dans la palette des fonds d'origine (graines fixes : relancer le script redonne les mêmes images ; `--planches` refait les planches de présentation). Images d'origine non modifiées.
  - Bas du glacier (260 lignes) : `Fond_bas_falaise.png` (la falaise continue puis s'enfonce dans l'ombre), `Fond_bas_strates.png` (couches de glace et petites grottes bleues), `Fond_bas_mer.png` (pied du glacier sur une mer glacée, reflet, icebergs). La 1re ligne de chaque image est calculée à partir de la dernière ligne des falaises : crevasses et reflets continuent sans coupure.
  - Ciel lointain (240 lignes) : `Fond_ciel_etoiles.png`, `Fond_ciel_aurore.png` (3 teintes vert-bleu ajoutées), `Fond_ciel_voie_lactee.png`. Le bas a la couleur du haut des nuages, puis le ciel fonce vite (on n'en voit que le bas en jeu).
- **Options → Affichage** : « Fond : bas du glacier » et « Fond : ciel lointain », chacun avec « D'origine » (aplats de la 1.74) + 3 thèmes, un aperçu de l'image et une phrase (`OptionsScreen._add_theme_choice`). Réglages `Settings.bg_glacier_theme` / `bg_sky_theme` (listes `BG_GLACIER_THEMES` / `BG_SKY_THEMES`), mémorisés ; par défaut « Falaise sans fond » + « Nuit étoilée ». Le choix s'applique au prochain niveau lancé.
- `VerticalParallax.gd` :
  - `_add_glacier_bottom` : l'image du bas est un enfant de l'image du glacier (même place, même échelle, même défilement), posée sous les falaises, avec la même origine horizontale de région que le glacier (les colonnes de glace tombent pile dessous) ; sous elle, l'aplat de sa dernière ligne (très sombre) continue à l'infini.
  - `_add_far_sky` : le ciel lointain est un **plan à part** du fond « Thalès » (distance `far_sky_distance` = 10 ; nuages 5) : il défile deux fois moins vite que les nuages et rétrécit moins qu'eux au dézoom. Ses `SKY_JOIN_ROWS` (30) dernières lignes passent derrière les nuages (raccord quand les plans glissent). L'aplat bleu au-dessus des nuages est retiré quand un ciel est choisi ; au-dessus du ciel, l'aplat de sa 1re ligne (bleu nuit). Teinté avec les autres plans (`DollyPlans`) : il suit le jour et la nuit du Sans fin.
  - `_add_extension` accepte une longueur optionnelle.
- **Quand les voit-on ?** La composition du fond reste fixe à l'écran (choix de la 1.26) : les nouveaux plans apparaissent quand la caméra **dézoome** (trous, cavernes, grands sauts, zoom libre) et sur les écrans plus hauts que 16:9. Au zoom 0,2 : environ un quart de l'écran de glacier en dessous et une bande de ciel étoilé au-dessus.
- Vérifié : les 13 niveaux à fond se chargent avec chaque thème (le ciel lointain est bien créé), chargement de tous les scripts et scènes sans erreur, captures à 1920×1080 aux zooms 1 / 0,33 / 0,2.

## 87. Le fond suit les grands sauts et les chutes (27/11, version 1.76)
Demande de l'équipe : « faire glisser le fond quand Pinpouin monte ou descend beaucoup : le ciel apparaît en haut d'un grand saut, le glacier en bas d'une chute ». Fin de la règle « composition fixe » de la 1.26 (option pour la remettre).
- `VerticalParallax._update_slide` : une **hauteur de référence** suit la caméra vite au sol (`slide_ground_time` 0,5 s) et lentement en l'air ou au grappin (`slide_air_time` 2,5 s) ; l'écart caméra / référence = hauteur gagnée ou perdue depuis le dernier appui. Toute la composition glisse **d'un seul bloc** (les plans ne se séparent pas : pas de « bande noire » entre montagnes et brume), de écart / (`slide_distance` 3 + recul de la caméra) : saut → le fond descend, le ciel lointain apparaît ; chute → le fond monte, le bas du glacier apparaît.
- **Zones mortes** : 700 px vers le bas (`slide_dead_zone`), 200 px vers le haut (`slide_dead_zone_up`), et glissement ×1,6 vers le haut (`slide_up_boost`) : les montées sont plus courtes que les chutes. Sans zone morte, Nice Slope (en l'air 76 % du temps en descendant) gardait le fond décalé 90 % du temps. Plafond doux (tanh) à 60 % de la hauteur d'écran (`slide_max_frac`). Téléportation (réapparition) : la référence repart de la caméra.
- Mesures (glissement de plus de 100 px, part du temps ; extrêmes) : Nice Slope 27 % (+182 / −280), Gruyère 13 % (+201 / −193), L'Œuf 11 % (−358), Hook you fool 6 % (+262), Spaghetti et Corridor ~0 %.
- Option **« Le fond suit les sauts et les chutes »** (Affichage, `Settings.bg_follow_jumps`, activée par défaut) ; coupée = composition fixe comme avant.

## 88. Plateformes en glace et couche de neige (27/11, version 1.77)
Demandes de l'équipe : « on a deux types de plateformes, uniformiser la couleur et leur donner un côté glace ; motif léger car on défile vite ; changer la ligne bleue pour un côté plus "dessus de la glace" », puis « l'impression d'une plus grosse couche de neige sur la glace, pour faire sens avec la traînée de Pinpouin ».
- **`src/autoload/IceStyle.gd`** (nouvel autoload, après Sfx) : regarde chaque `Polygon2D` / `Line2D` qui entre dans le jeu (`node_added`, traité en différé) et reconnaît le terrain à sa couleur ou à sa texture d'origine, sans toucher aux générateurs :
  - corps bleu clair (sol.tscn, tremplins, half-pipes, tuto, L'Œuf, dessinés) ET bleu « roche » (piliers et plafonds du Gruyère, roche de L'Œuf) → `ICE_BODY` + shader ; masse des cavernes → `ICE_DEEP` (un peu plus profonde, les galeries restent lisibles) ;
  - bordure de cristaux (`tile_ice_up_long1`, `tile_ice_up_1`) → cachée (pas supprimée) et remplacée par des `Line2D` « DessusGlace » posés seulement sur les morceaux de contour tournés vers le haut (normale à moins de ~70° de la verticale, `EDGE_UP_MIN`), plus un fin contour « ContourGlace » (`ICE_RIM`, 4 px) sur les flancs, dessous et plafonds ; avant, les cristaux faisaient tout le tour, dessous compris ;
  - contours foncés des générateurs (`RIM_COLOR`) → `ICE_RIM`.
  Pas touchés : œufs à grappin (presque blancs), images (pixel art de L'Œuf, voiles des galeries, plafonds accrochables à stalactites), boosts, arrivée.
- **`src/levels/ice_body.gdshader`** : grandes facettes de Voronoï (~420 px, ± 2,5 % de luminosité) et fines fissures claires (3,5 %), calculées dans le repère du MONDE (le motif défile avec le sol) et par gros pixels de 4 px (comme le fond). Assez calme pour la haute vitesse.
- **`sprites/levels/tiles/ice_surface.png`** (nouvelle image, générée par `tools/art/ice_style.py`, 128 × 24, 1 pixel = 4 px) : `Line2D` de 96 px centré sur la surface ; contour bleu ; bosses de neige de 4 px (congères de 8 px) au-dessus de la surface ; couche de neige de 20 à 28 px (blanc, ombré vers le bas, bas irrégulier) ; limite neige / glace ; glace claire qui s'efface. Motif de 512 px.
- **Option** « Plateformes en glace » (Affichage, `Settings.ground_style`, 1 par défaut ; 0 = rendu d'origine, rien n'est retouché). S'applique au prochain niveau lancé.
- Physique inchangée (affichage seulement). Planches avant / après de chaque niveau faites au bot (`ice_ride.gd`, `ice_gru_bot.gd` avec GS=0/1).

## 89. Prises de glace, neige continue, rebords nets, décor planté, raccords fusionnés (27/11, version 1.78)
Demandes de l'équipe : « les blocs bleu clair (prises du grappin) en glace aussi, même diamètre mais forme aléatoire avec une graine fixe par niveau » ; « de la neige continue (ou en dégradé) sur le half-pipe » ; « les coins intérieurs du half-pipe doivent avoir la forme d'un vrai half-pipe de skatepark » ; « réaligner les décorations sur la neige, un peu enfoncées » (choix D) ; « entre deux plateformes côte à côte, les lignes bleues de contour se chevauchent : rendre le design continu » (choix : fusionner le dessin, partout, trous rebouchés seulement s'ils sont plus petits que Pinpouin).
Tout est dans **`src/autoload/IceStyle.gd`** (affichage ; seule la forme des prises change aussi leur collision).
- **[PRISES]** `StaticBody2DFish` : forme SS2D d'origine cachée, nouveau bloc de glace à 8–11 facettes dont les sommets restent DANS le contour d'origine (bas, gauche, droite gardés exacts : même place pour la corde et le balancier) ; graine = niveau + emplacement ; collision = nouvelle forme.
- **[NEIGE]** neige posée jusqu'aux pentes presque verticales, de plus en plus fine (`width_curve`, `_snow_scale`) ; petits passages verticaux entre deux morceaux enneigés recouverts (`SNOW_BRIDGE_MAX`) ; coupure nette aux angles de plus de 40° (`SNOW_SPLIT_DEG`) : rebord carré comme une « coping » de skatepark.
- **[DÉCOR]** décorations (arche d'arrivée, podium FIN, blocs, buissons, igloos, panneaux…) recalées : bas réel des images à `deco_sink` = 10 px sous la neige (rayon vers le sol, calque 2), plus un petit tas de neige au pied (`deco_mound`).
- **[CONTINUITÉ]** chaque morceau de terrain est un corps à part avec son propre contour : deux morceaux collés montraient deux contours au milieu de la glace (L'Œuf, Gruyère, tuto, Chill 917…). Maintenant :
  - les corps de glace qui se touchent, ou qui sont séparés de moins de `FUSION_GAP` = 20 px (épaisseur de la capsule de Pinpouin, 40 × 20 : il ne passe dans aucun sens par une fente plus petite), forment un groupe ;
  - le groupe reçoit UN contour et UNE couche de neige sur le tour de leur union (`_union_all`, même code `_replace_edge` que partout) ; les fentes < 20 px sont rebouchées au dessin par des « ponts » (fermeture : gonfler de 10 px, fusionner, dégonfler) ; les contours propres à chaque morceau sont cachés (pas supprimés) ; les remplissages d'origine restent (même couleur, même motif accroché au monde : pas de couture) ;
  - deux corps qui se CROISENT (en X, rubans de Chill 704, sols entrelacés des niveaux aléatoires) ne sont pas fusionnés (`_crosses`) : ce ne sont pas des plateformes côte à côte ;
  - le calcul géométrique tourne en arrière-plan (`WorkerThreadPool`) : pas de saccade au chargement (jusqu'à 0,6 s de calcul sur Chill 704) ; niveaux qui se construisent en jouant (Sans fin) : un groupe est refait quand un morceau arrive ou est libéré ;
  - COLLISIONS INCHANGÉES (bots identiques : Gap 1:23.67 / 1 mort, tuto 16,0 s / 0 mort, Sans fin 28 tronçons / 0 mort).
- Debug : `IceStyle.fusion_enabled`, `fusion_debug` (temps et groupes en console), `fusion_cross_check`.

## 90. Gruyère : balcons de glace à stalactites et œufs en pixel art (27/11, version 1.79)
Demande de l'équipe : « les bouts de plateforme entre les cavernes du Gruyère mieux intégrés au design (pas de trait bleu entre la plateforme et la caverne), comme des balcons de glace sans barrière, des stalactites aux formes arrondies » et « plusieurs designs pour les petits œufs ». Propositions faites en jeu (planches `gruyere-1.79/`) ; choix : balcons **B (stalactites rondes)**, œufs : **tous** (mélange), balcons **accrochables**.
- **`CaveGenerator.gd`** : `balcony_style` (0 bloc d'origine, 1 console, 2 stalactites rondes, 3 grosse goutte, 4 corniche). Les virages à l'air libre (tremplins de sortie qui montent, rampes d'accueil des entrées par le haut) ne posent plus leur bloc droit (`_outer_slab(..., balcony = true)` → `bend_slabs`) : `_balcony_shape` dessine sous la ligne de sol une dalle qui s'amincit, un congé arrondi contre la caverne, des gouttes en demi-ellipses (graine = caverne + position) et un nez rond au bout ; fin contour sur le dessous seulement. Le contour du flanc de la montagne est coupé derrière chaque balcon (`flank_cuts`) : plus de trait bleu au raccord. Le dessus (sol, collision) est inchangé.
- **Dessous accrochable** : la ligne du dessous devient une collision du corps « Plafonds » (hors `no_hook`, comme les plafonds à stalactites) : le grappin s'y plante, et Pinpouin ne traverse plus le dessous des balcons (avant : dessin sans collision).
- **Œufs** : `tools/art/oeufs_gruyere.py` → `sprites/levels/gruyere/oeuf_{glace,tachete,craquele,neige,bebe}.png` (forme exacte de la collision, 1 pixel = 4 px). `GruyereGenerator._add_egg` cache l'ellipse et son contour (gardés) et pose l'image ; `Settings.egg_style` (-1 = mélange : les 5 dessins à tour de rôle dans l'ordre du niveau, 0 = d'origine, 1 à 5 = un seul dessin). `Settings.gruyere_balcony_style` = 2.

## 91. Créateur de niveau, étape 1 : les fondations (27/11, version 1.80)
Plan validé par l'équipe (doc `claude/plan-createur-niveau.md`) : tout ce qui existe dans les niveaux du jeu ira dans le créateur, en 6 versions (1.80 à 1.85) ; page vierge par défaut, copie si on part d'un niveau existant (1.85), pas de tuto, multijoueur en 1.85, une version par étape.
- **Format 2** (`DrawnLevel.gd`, `SAVE_VERSION` 2, formats 1 et 2 lus) : les blocs de grappin posés à la main deviennent des `{pos, rot, scale}` (`make_hook`) ; écrits `[x, y]` quand ils ne sont ni tournés ni agrandis, donc **même empreinte qu'avant pour les niveaux existants** (records, médailles et fantômes gardés ; vérifié sur les niveaux de la communauté), sinon `[x, y, angle, taille]` ; liste `objects` (objets typés) prête pour la 1.81. Code de partage : version 1 si rien de nouveau (lisible par les anciennes versions), version 2 sinon (`CODE_VERSION_MAX`).
- **Traits** : dans les deux sens (un trait tracé de droite à gauche est retourné), **plus de limite de pente** (décision de l'équipe ; `_clamp_slope` ne sert plus qu'au raccord de deux traits presque collés), ré-échantillonnage le long du trait (`_resample_arc`, `RESAMPLE_ARC` 32). Collision des îlots lissée par `SmoothCurve.smooth_closed` comme les autres niveaux (dessin inchangé).
- **Éditeur** (`LevelEditor.gd`) :
  - outil **Sélection** : toucher un bloc ou un trait, le glisser ; poignées du bloc (rond = tourner, carré = agrandir, ×0,5 à ×2,5) ; un trait ne peut pas être posé au-dessus ou en dessous d'un autre (aperçu rouge, refus) ;
  - **panneau de réglages** à droite : taille et angle (Simple), + X / Y (Expert), Dupliquer, Supprimer ; il se cache pendant un geste et la vue se décale s'il couvre la sélection ;
  - outil **Objets** (ex-Grappin) avec **palette à onglets** Objets / Terrain / Décor / Gros blocs : tout l'inventaire du plan, les éléments à venir grisés avec leur version ;
  - **Annuler / Refaire** (↶ ↷, Ctrl+Z, Ctrl+Y, Ctrl+Maj+Z), 60 pas ; un réglage continu = une seule étape ;
  - **« ▶ D'ici »** : départ sur le sol sous le milieu de l'écran, vitesse 600 px/s (Simple) ou réglable 0–2500 (Expert) ; ne compte jamais (RaceManager garde le chemin réel `LevelDrawn.tscn`) ; `DrawnLevel.test_from` / `test_speed` ; retour à la **même vue** (`editor_view`) après tout test ;
  - **mode Simple / Expert** (retenu dans `pinpouin.cfg`, section `creator`) ; Expert : aimant 🧲 (grille de 32 px, angles de 15°, taille par pas de 0,25), position exacte, raccourcis Suppr, D, Échap ;
  - l'interface se réduit si les barres ne tiennent pas dans la largeur (téléphone en paysage).
- `DrawnGenerator.gd` : angle et taille des blocs, départ et élan de « D'ici ».
- Test : `editor_180_test.gd` (outil hors projet, 28 vérifications).

## 92. Créateur de niveau, étape 2 : objets de jeu et validation (27/11, version 1.81)
Étape 2 du plan (`claude/plan-createur-niveau.md`) : tout ce qui se pose dans les niveaux du jeu, sauf le terrain spécial (1.82) et les gros blocs (1.83).
- **Objets typés** (`DrawnLevel.gd`, liste `objects`, `make_object`, `VALID_TYPES`) : œuf (5 dessins, rotation, taille), boost (force, au sol / en l'air, sens), départ (vitesse de départ) et arrivée (uniques, `UNIQUE_TYPES`), point de passage, panneau (8 sens, `SIGN_DIRS`), zone de caméra (largeur, hauteur, zoom minimal), décors (arche, podium, buisson, igloo, colisée, 3 blocs de glace, `DECOR_SCENES` : scènes existantes réutilisées, aucun asset ajouté). Format 2 inchangé : un niveau sans objet garde son empreinte.
- **En jeu** (`DrawnGenerator._build_objects`) : œuf = corps solide (calque 2) + image ; boost = `BoostArea.tscn` (force, en l'air, flèche tournée) ; départ / arrivée remplacent le départ et l'arche automatiques ; point de passage = reprise après une chute (`respawn_sample`, groupe `course_checkpoints`) ; zone de caméra = `focus_point` / `focus_min_zoom` de la caméra tant que Pinpouin est dedans.
- **Éditeur** (`LevelEditor.gd`) : onglets Objets et Décor actifs ; poser, sélectionner, glisser, tourner, agrandir, dupliquer (sauf départ/arrivée), supprimer, Annuler/Refaire ; panneau de réglages par type (Expert : angle, X, Y) ; aperçus fidèles (images en cache `_tex` : corrige les aperçus blancs).
- **Validation** : bouton « ✔ Valider » = une course complète en mode Score depuis le vrai départ ; à l'arrivée, l'or du niveau = temps du créateur (`record_validation`, `validated_hash` + `gold_time` dans la sauvegarde). Toute modification invalide (empreinte différente) ; Annuler jusqu'à l'état validé revalide. Le mode de jeu d'avant est rendu au retour (`validation_prev_mode`). Course abandonnée : « Validation interrompue ».
- **Partage** : un niveau à soi non validé ne peut pas être partagé (message dans Mes niveaux) ; le code transporte l'or (`gold`), repris à l'import.
- Tests : `objets_181_test.gd` (10 objets, unicité, réglages + annuler, course de validation ≈ 5,1 s, mode rendu, partage, code avec objets et or, modification → non validé, annuler → validé) ; `editor_180_test.gd` OK ; check_all 0 échec.

## 93. Créateur de niveau : ergonomie — icônes, bulles d'aide, vignettes, survol (27/11, version 1.82)
Demande de l'équipe : « une petite image qui montre l'objet dans la palette », « chaque bouton de l'éditeur en image / icône avec au survol un rappel de ce qu'il fait », « un élément du niveau survolé en surbrillance avec ses infos et ses stats, visiblement différent de la sélection, survol désactivable ». Choix : **la 1.82 est consacrée à l'ergonomie** (formes de terrain en 1.83, tout le plan décalé d'une version : multijoueur en 1.86), texte sous l'icône **en Simple seulement**, **pixel art du jeu**, survol **activé par défaut en Expert seulement**.
- **Icônes** : `tools/art/icones_editeur.py` → `sprites/ui/editor/*.png` (21 icônes 16×16 ×2 = 32 px, contour sombre automatique, palette des œufs / panneaux) et `palette_*.png` (22 vignettes 24×24 ×2 pour les formes de terrain, gros blocs, zone de caméra, point de passage, prise). Aucun visuel existant modifié.
- **Barres** (`LevelEditor._ibutton`) : tous les boutons en icônes ; Simple : icône + mot dessous (Retour, Annuler, Effacer, Grappins, Infos, Choisir, Bouger…), Expert : icône seule ; TESTER garde son mot. « Grappins auto » devient un bouton-icône à bascule (même variable `_auto_check`) ; bascule éteinte = icône pâle (`_dim_if_off`) pour Grappins, Aimant, Infos. Hauteur réelle des barres (`_top_bar_h`, `_bottom_bar_h`) : palette, réglages, aide et cadrage se placent selon elle.
- **Bulles d'aide** (`TIPS`, `_register_tip`, `_tip_show`) : souris : après 0,55 s sur un bouton, bulle nom + rôle + raccourci, fermée en sortant ou en cliquant ; doigt : **appui long** = bulle, et le bouton ne se déclenche PAS (désactivé le temps de lever le doigt, `_suppressed`), bulle 2 s ; appui court = bouton normal. La souris émulée par un doigt est reconnue (`InputEvent.DEVICE_ID_EMULATION`, `_input`).
- **Palette en vignettes** (grille 2 colonnes, `PaletteThumb`) : vraie image de l'objet (œuf, flèches de boost, panneau, Pinpouin pour le départ, décor ENTIER avec tous ses morceaux), sinon vignette pixel art ; nom dessous ; bulle de description (`PALETTE_TIPS`) ; éléments à venir grisés avec leur version (terrain 1.83, gros blocs 1.84) ; fond opaque.
- **Survol des éléments** (`_update_hover`, `_draw_hover`, `_hover_info`) : à la souris, l'élément sous le curseur (objet, prise, trait) reçoit un **halo bleu glacier qui pulse**, sans poignées, et une **fiche** à côté du curseur (lecture seule) : boost « Force 80 % · au sol · taille · angle · position », œuf (dessin), départ (élan), panneau (direction), zone de caméra (taille, dézoom), prise (taille, angle), trait (longueur, dénivelé, pente max). La **sélection** reste jaune (cadre plein + poignées + panneau) ; un élément sélectionné n'a pas de halo ; rien sur l'interface. **Bouton 👁 « Infos »** : on / off, retenu séparément en Simple (`hover_simple`, coupé par défaut) et en Expert (`hover_expert`, activé par défaut).
- Test : `ergonomie_182_test.gd` (outil hors projet, 25 vérifications : icônes et mots, bulle au survol, appui long sans déclenchement, appui court, vignettes, survol objet / prise / trait, survol + sélection, 👁, réglage par mode) ; `editor_180_test.gd` et `objets_181_test.gd` OK ; check_all 0 échec.

## 94. Créateur de niveau : formes du terrain, 1re partie (28/11, version 1.83)
Étape « formes du terrain » du plan, en deux versions (choix de l'équipe) : ici les 10 pièces de glisse et structures ; balcon de glace, plateforme-stalactite et falaise en 1.84 (plan décalé : gros blocs 1.85, règles et ambiance 1.86, partage v2 + multijoueur 1.87). Autres choix : une forme **se colle au sol**, **superposition libre** (tunnels, plafonds, étages), **tailles toutes faites + poignées** en Simple.
- **Formes** (`DrawnLevel.gd`, partie 10) : tremplin (`ramp` : largeur, hauteur, angle de sortie), half-pipe (`halfpipe`, creusé : largeur, profondeur), bol (`bowl`), rampe à boosts (`slope` : pente arrondie, palier, boosts `strength`), virage en pipe (`bend` : rayon, angle 30–150°), virage en U (`upipe` : diamètre), plafond (`ceiling` : accrochable avec stalactites rondes, ou lisse = groupe `no_hook`), plateforme flottante (`floating`), mur (`wall`), pilier (`pillar`). Ce sont des objets de la liste `objects` (même format, mêmes gestes, Annuler / Refaire, validation, partage) ; dimensions dans `props`, bornées par `shape_prop` (codes reçus sûrs). **Une seule géométrie** pour l'éditeur et le jeu : `shape_geometry(o, bottom)` (contour, ligne de glisse, entrée, sortie, cadre, boosts).
- **Aimantation** (`snap_shape`) : l'entrée se colle au bout d'un trait ou à la sortie d'une autre forme (sinon la sortie au début d'un trait / à l'entrée d'une forme) à moins de 240 px ; sinon les formes qui montent du sol (tremplin, rampe, virages, mur) se posent sur le sol dessous ; les formes creusées (half-pipe, bol) seulement par les bouts ; plafond, plateforme, pilier flottent. Au lâcher d'un geste et à la pose ; message « Forme collée au bout du sol ».
- **Trous enjambés** (`gap_bridged`) : un trou couvert par des formes posées au sol n'a plus de grappins automatiques ni d'alerte « Grand trou ». **Arrivée automatique** (`chain_end`) : au bout de la chaîne de formes collées au dernier sol (fin du half-pipe, lèvre du tremplin), dans le jeu et dans l'éditeur.
- **En jeu** (`DrawnGenerator._add_shape`) : construites comme les îlots (calque 2, collision en segments lissée par `SmoothCurve`, remplissage de glace, bordure) puis habillées par IceStyle (neige, raccords fusionnés) ; les formes posées au sol descendent jusqu'au fond commun des îlots (plus de bloc suspendu) ; boosts de la rampe = `BoostArea.tscn`.
- **Éditeur** (`LevelEditor.gd`, partie « Formes du terrain ») : onglet Terrain actif (10 formes, vignettes de la 1.82) ; aperçu fidèle (glace + ligne de glisse, plafond lisse plus foncé, chevrons des boosts) ; sélection = contour jaune ; poignées : rond = tourner (au-dessus), **losanges = étirer** en largeur (à droite) et en hauteur / profondeur / épaisseur (en haut, ou en bas pour les formes creusées et celles qui pendent), aussi avec l'outil Objets juste après la pose ; panneau : **Petit / Moyen / Grand** (×0,6 / ×1 / ×1,6), largeur, hauteur ; Expert : angle de sortie, virage, force des boosts, accrochable, angle, X, Y ; copie (D) enchaînée à la sortie de l'original ; fiche de survol (dimensions, angle, force, accrochable, « Collée au bout d'un sol ») et halo le long du contour.
- Test : `formes_183_test.gd` (outil hors projet, 19 vérifications : aimantation bout / sol / vide, poignée de largeur, Annuler / Refaire, trou enjambé, Petit / Moyen / Grand, copie enchaînée, fiche, arrivée auto, construction en jeu, plafond lisse non accrochable ; descente : half-pipe traversé sans arrêt — vitesse mini ~1000 px/s — et décollage du tremplin) ; `formes_183_vue.gd` (planche des 10 formes en jeu) ; tests 1.80, 1.81, 1.82 OK ; check_all 0 échec.

## 95. Cavernes sinueuses et caverne dans le créateur (28/11, version 1.84)
Demande de l'équipe : « des cavernes à la trajectoire générale plus sinueuse, avec des hauts, des bas, des galeries qui se suivent » (pour les cavernes générées ET les futures cavernes taillées à la main). Choix : cavernes d'abord (1.84 sinueuses + gros bloc caverne, 1.85 taillées à la main ; plan décalé : balcon / stalactite / falaise 1.86, autres gros blocs 1.87, règles et ambiance 1.88, partage v2 + multijoueur 1.89) ; **mode sinueux en option, Gruyère inchangé** (ses cavernes et ses médailles restent les mêmes : vérifié au bot, 74,85 s au centième près).
- **`CaveGenerator.gd`** : `sinuous_amp` (px, 0 = plat comme avant) et `sinuous_wave` (colonnes). Une VAGUE par colonne (`_wave_at`, `_compute_wave` : sinusoïde de phase tirée de la graine + bruit, enveloppe sur la 1re et la dernière colonne, écart d'une colonne à l'autre ≤ `WAVE_STEP_MAX` 900 px) décale toutes les galeries d'une colonne ensemble (`node_pos`) : les salles en X / Y restent valides, les sols se raccordent à la pente locale (`_joint_deg_at`). Galeries qui montent nettement : boosts automatiques au sol (hors trous) ; fond de salle qui remonte : un boost ; trou sur le vide : réception toujours ≥ 100 px sous le bord de départ ; montagne au-dessus de l'étage du haut et fond sous le point le plus bas (`_top_lane_y_at`, `_lowest_lane_y`). `max_attempts` (60 pour le Gruyère, 500 dans le créateur). Pour vérifier : `Settings.cave_sinuous_test` (0 par défaut, jamais enregistré) + `gruyere_bot.gd` (env `SINU`) : 8 courses à 900 et 1 500 px, toutes à l'arrivée, 0 mort.
- **Caverne dans le créateur** (onglet Gros blocs, `DrawnLevel.gd` partie 11) : forme `cave` (même aimantation, sélection, survol, Annuler que les formes de la 1.83) ; réglages graine (🎲 « Autre caverne »), longueur (Petit / Moyen / Grand = 3 / 5 / 8 colonnes, au moins étages + 2), étages (2 à 4), sinuosité (0 à 1 800 px, 900 par défaut : plate / douce / forte / montagnes russes) ; Expert : étage d'entrée, étage de sortie (2e sortie en bas si aucune ne l'est), vagues, graine exacte. Une seule géométrie (`cave_data`, en cache) pour l'aperçu et l'aimantation ; en jeu, le MÊME `CaveGenerator` (`DrawnGenerator._add_cave`) : fente sur le vide = chute, reprise au dernier carrefour touché, caméra qui montre la galerie du dessus et du dessous (`_cave_tick`). Plan vérifié affiché dans la fiche (« aucun cul-de-sac ») : 400 cavernes tirées au hasard, 400 vérifiées (`caverne_graines.gd`).
- **Piège évité** : `DrawnLevel` est lu par l'autoload RaceManager, chargé AVANT l'autoload Sfx ; citer `CaveGenerator` directement faisait compiler trop tôt `BoostArea.gd` (« Identifier not found: Sfx ») → le générateur est chargé par `load()` au moment de s'en servir (`CAVE_SCRIPT`).
- Petit correctif 1.83 : le losange de largeur d'une forme large ne reste plus caché sous le panneau de réglages (la vue glisse).
- Vignette « Caverne taillée » (1.85) ajoutée à `tools/art/icones_editeur.py`.
- Test : `caverne_184_test.gd` (outil hors projet : pose collée au sol, plan vérifié, vague, trou enjambé, 🎲 + Annuler, 4 étages, arrivée auto, fiche, caverne construite en jeu, Pinpouin traverse la caverne au PUMP, carrefour retenu) ; tests 1.80 à 1.83 OK ; check_all 0 échec.

## 96. Cavernes taillées à la main (28/11, version 1.85)
Demande de l'équipe : partir d'un bloc (rectangle, œuf, rond / montagne ou forme libre) et le **tailler soi-même**, à distinguer des cavernes générées par une graine. Choix de l'équipe : le grappin s'accroche **partout** dans la roche taillée ; largeur de galerie en **3 tailles** (Étroite / Normale / Large) + valeur libre en Expert ; sur téléphone **deux doigts** déplacent la vue (un doigt taille) ; **avertissement** (pas de blocage) si aucune galerie ne traverse le bloc.
- **Gros bloc « Caverne taillée »** (`carved`, onglet Gros blocs, `DrawnLevel.gd` partie 12) : bloc de départ `carved_base` (rectangle aux coins arrondis, œuf, rond, montagne, forme libre normalisée 0..1), taille 600 à 9 000 px (poignées + Petit / Moyen / Grand comme les formes 1.83). Les gestes sont enregistrés comme des **coups** dans l'ordre (`props.ops` : {k, r, p}) : ✏ **Tracer** (galerie qui suit le trait, lissée comme les sols), ⛏ **Pioche** (creuse), 🧱 **Truelle** (rebouche, seulement dans le bloc). Chaque coup = une étape Annuler ; « Tout reboucher » ; 400 coups au plus par bloc.
- **Géométrie** (`carved_data`, en cache sha256) : le bloc est coupé en tranches de 96 px, chaque tranche = bloc ∩ tranche puis les coups dans l'ordre (clip / merge de `Geometry2D`) ; les bords sont orientés roche à droite, les coupures internes entre tranches retirées (`_merge_intervals` / `_subtract_intervals`) puis chaînés : segments de collision (`ConcavePolygonShape2D`), lignes de neige, voile de glace des galeries, test « traverse de part en part ».
- **Entrée / sortie** (`carved_entry_exit`) : à 260 px au-dessus du bas du bloc, sur le contour (œuf, rond…) — il reste de la roche sous la galerie (au ras du bas, Pinpouin passait dessous). Posé au doigt, le bloc se tient par son entrée et se colle au bout du sol.
- **Aimant des galeries** (`LevelEditor._carve_magnet`) : une galerie commencée / finie près de l'entrée / la sortie démarre par un plancher bien plat, 8 px SOUS le sol à l'entrée et 8 px AU-DESSUS à la sortie (petite descente, jamais une marche). Sans ça le lissage laissait une marche de 17 px au bord du bloc : un mur qui arrêtait Pinpouin net (même famille que le bug « vitesse → 0 »).
- **Tracé dans tous les sens** : `_resample_free` (un point tous les 40 px le long du trait) au lieu de `DrawnLevel._resample_arc` (x croissants, bon pour un sol mais qui coupait une galerie qui monte à la verticale ou revient à gauche).
- **Contour libre** : le bloc prend la forme dessinée d'un seul trait ; les coups déjà faits restent à la même place dans le monde.
- **En jeu** (`DrawnGenerator._add_carved`) : nœud `CaverneTaillee` (roche couleur `CaveGenerator.ROCK_COLOR` habillée par IceStyle, voile `GLASS_TILE` derrière les galeries, bords de neige), collisions couche 2 **accrochables** (pas dans `no_hook`).
- Éditeur : outil actif = le doigt taille le bloc sélectionné, aperçu du geste en couleur (galerie / pioche / truelle / contour), deux doigts annulent le geste en cours et déplacent la vue ; fiche de survol (bloc, nombre de coups, traversée) ; avertissement dans les réglages.
- Test : `taillee_185_test.gd` (outil hors projet : pose collée au sol, avertissement, galerie tracée + Annuler, pioche, truelle, trait qui revient à gauche, deux doigts, contour libre, entrée / sortie des 4 blocs, fiche, construit en jeu, roche accrochable, Pinpouin traverse sans arrêt net — vitesse mini 870 px/s dans la galerie) ; tests 1.80 à 1.84 OK ; check_all 0 échec.

## 97. Formes du terrain, 2e partie : balcon, plateforme-stalactite, falaise (28/11, version 1.86)
Suite du plan du créateur (étape 1.86). Choix de l'équipe : dessous du balcon **toujours accrochable** ; plateformes-stalactites **une par une + « Série »** ; falaise avec une **prise automatique désactivable** (et détachable pour la déplacer à la main).
- **`DrawnLevel.gd` partie 13** : trois nouvelles formes dans le système des formes de la 1.83 (`SHAPE_TYPES`, `SHAPE_DEFAULTS`, `VALID_TYPES`, aimantation, poignées, Petit / Moyen / Grand, survol, Annuler) :
  - `balcony` (`balcony_outline`) : dalle qui sort du bout d'un sol, plus fine vers le bout, congé à la racine, gouttes rondes dessous, nez arrondi — même dessin que les balcons du Gruyère (`CaveGenerator._balcony_shape`, style 2) mais sans hasard (motif fixe : même balcon à chaque partie). Entrée = racine (collée au bout d'un sol), sortie = le bout.
  - `stal` (`stal_icicles`) : plateforme de L'Œuf (`EggGenerator._add_left_path` : dessus plat, flancs biseautés), glaçons dessous (décor). `stal_series(i, count, rise)` : escalier alterné autour du bout droit de la 1re plateforme (une à droite, une à gauche, chacune `STAL_RISE` 760 px plus haut) et une prise par marche dans la colonne d'en face (`STAL_HOLD_IN` 60, `STAL_HOLD_UP` 300 : valeurs de L'Œuf), en vraies prises (`hooks`) qu'on déplace ensuite à la main.
  - `cliff` (`cliff_outline`) : profil de paroi du tuto (`CLIFF_FACE` = `BateauGenerator.FACE_PROFILE` : 75° à 100° avec un petit surplomb), sommet bombé (`CLIFF_DOME` 60), descente en cosinus de 2,2 × la hauteur jusqu'au niveau du pied ; prise automatique (`holds`) 200 px après le haut de la paroi et 300 px au-dessus, comme dans le tuto, ajoutée par `hook_list` (indépendante de « Grappins auto »).
  - `shape_geometry` rend aussi `icicles` et `holds`.
- **`DrawnGenerator._add_shape`** : glaçons en images de L'Œuf (`stalactite_0..3.png`, image choisie selon la place), aucune des trois formes dans `no_hook` (balcon : dessous accrochable).
- **`LevelEditor.gd`** : palette Terrain complète (plus rien de grisé), `SHAPE_W_NAME` (Longueur / Sommet), réglages en Simple : falaise « Prise automatique » + « Détacher la prise » (`_detach_cliff_holds`, une étape Annuler), plateforme-stalactite « Série : plateformes » (2 à 12) + « Série : montée » en Expert (`stal_count`, `stal_rise`) ; glaçons dessinés dans l'aperçu ; fiches de survol. Le balcon et la falaise ne se tournent pas (ils seraient à l'envers).
- Test : `formes2_186_test.gd` (outil hors projet : balcon et falaise collés au bout des sols, prise automatique + détacher + Annuler, série de 5 = 4 plateformes et 4 prises en escalier, glaçons, fiche, en jeu : 18 corps tous accrochables, 35 glaçons, prise de la falaise, Pinpouin glisse sur le balcon, s'envole au bout et retombe jusqu'au pied de la falaise) ; `ergonomie_182_test.gd` adapté (les éléments grisés restants sont les gros blocs 1.87) ; tests 1.80 à 1.85 OK ; check_all 0 échec.

## 98. Créateur tout en icônes, panneau qui défile, grotte grande comme un niveau (28/11, version 1.87)
Demandes de l'équipe : le panneau de réglages dépassait en bas de l'écran (caverne taillée : Dupliquer / Supprimer coupés) ; « enlever le texte des boutons dans tout cet éditeur, juste une bulle info au survol » ; des cavernes taillées « de la taille d'un niveau entier, pour faire un niveau uniquement dedans », avec boosts et déco dans les galeries. Choix de l'équipe : **icônes pour tous** les boutons (même les choix) ; **défilement + actions fixes** ; **bloc géant + « Remplir le niveau »** ; **un toucher dans une galerie pose l'objet**. Le plan est décalé d'une version (autres gros blocs 1.88, règles et ambiance 1.89, partage v2 + multijoueur 1.90).
- **Icônes partout** (`LevelEditor.gd`) : `_ibutton` n'écrit plus de mot sous l'icône (Simple comme Expert) ; nouveaux `_icon_choice` (icône + bulle [nom, rôle]), `_icon_toggle` (interrupteur : icône pâle = coupé, remplace les cases à cocher écrites : boost en l'air, plafond accrochable, prise automatique de la falaise), `_icon_row`, `ICON_BUTTON_SIZE`. Remplacés : Dupliquer, Supprimer, Petit / Moyen / Grand (`PRESET_ICONS`), blocs de départ (`CARVED_BASE_ICONS`), Tracer / Pioche / Truelle / Fini, Étroite / Normale / Large, Tout reboucher, dé « Autre caverne », Détacher la prise, Série, fenêtre du nom (coche / croix), TESTER (icône seule, plus large, teintée de vert), onglets de la palette (`PALETTE_TAB_ICONS`, `PALETTE_TAB_TIPS`) et cases de la palette (vignette seule, nom et version dans la bulle). Seul le nom du niveau reste écrit (c'est une information). 31 icônes ajoutées à `tools/art/icones_editeur.py` (`ICONS.update`).
- **Panneau de réglages** : titre, zone qui défile (`_settings_scroll`, hauteur calculée par `_fit_settings` selon la place entre les barres) et actions fixes en bas (`_settings_footer` : Dupliquer, Supprimer, et pour une caverne taillée Remplir le niveau + Tout reboucher).
- **Grandes grottes** (`DrawnLevel.gd` partie 14) : `CARVED_MAX_W` 60 000 et `CARVED_MAX_H` 16 000 px (étirement aux poignées compris), `CARVE_MAX_OPS` 400 → 1 500, zoom de l'éditeur jusqu'à 0,02. Performances : clé du cache de `carved_data` par `hash()` au lieu de JSON + sha256 (5 ms → 0,05 ms par toucher) ; index par tranche (`grid`) pour les touchers ; roche et voile en un seul maillage chacun (`_tri_mesh`, `LevelEditor._draw_mesh` par `canvas_item_add_triangle_array`). Mesuré : grotte de 40 000 × 6 000 px avec 60 galeries = 1 230 morceaux, 8 600 segments, calcul 0,23 s, chargement du niveau 1,9 s, images/s en jeu identiques à une petite grotte.
- **« Remplir le niveau »** (`_fill_level_with_block`) : le bloc couvre tout le niveau (`level_bounds` + `FILL_MARGIN`), ou 16 000 × 5 000 px (`FILL_DEFAULT`) sur un niveau vide ; les galeries déjà creusées restent à leur place ; sans sol ni départ : une salle creusée (`FILL_ROOM_R` 520) avec le Départ à gauche et une avec l'Arrivée à droite ; l'outil Tracer est prêt et la vue cadre le bloc.
- **Objets dans les galeries** : `carved_hit` (la roche seulement, près d'une paroi à 80 px au plus) remplace le contour du bloc pour toucher une caverne taillée ; un toucher dans une galerie pose l'objet choisi ; `carved_air_at` ; « D'ici » part du milieu de l'écran s'il est dans une galerie.
- **Niveau tout en grotte** (aucun sol dessiné) : `is_playable` / `has_carved`, `DrawnGenerator._ready_cave_only` (pas d'îlots, de piste de freinage ni de murs ; prises, objets, arrivée, départ ; `carved_default_ends` = bouts de galerie le plus à gauche / à droite si pas d'objet Départ / Arrivée) ; l'éditeur dessine départ et arrivée (`_draw_start_finish`) et affiche « Niveau tout en grotte » ; TESTER actif.
- Tests : `grotte_187_test.gd` (outil hors projet : aucun bouton écrit, une bulle partout, panneau dans l'écran en Simple et en Expert, Remplir, galerie tracée, boost posé dans la galerie, bloc choisi dans la roche, « D'ici », niveau tout en grotte joué jusqu'à l'arrivée en 11 s) ; `grotte_perf.gd`, `grotte_editeur_perf.gd`, `grotte_jeu_perf.gd` (mesures) ; `formes_183_test.gd`, `caverne_184_test.gd`, `ergonomie_182_test.gd` adaptés (boutons trouvés par leur bulle) ; tests 1.80 à 1.86 OK ; check_all 0 échec.

## 99. Créateur plus intuitif (28/11, version 1.88)
Retour de l'équipe sur la 1.87 : « certaines choses devraient quand même avoir du texte pour s'y retrouver ; réfléchir comme un vrai UX designer pour rendre la création plus intuitive ». Analyse : icônes reconnues partout (retour, annuler, corbeille, zoom) contre icônes qu'on ne devine pas (Valider, D'ici, Grappins auto, outils de taille…) ; la bulle seule ne suffit pas au doigt ; page blanche sur un niveau vide ; on ne sait pas où on en est ; pas d'aperçu avant de poser ; pas de légende sur les groupes de choix. Choix de l'équipe : **texte hybride**, **checklist Étapes**, **écran de départ**, **aperçu avant de poser**, **légendes des choix**, **visite guidée courte** par Pinpouin. Le plan est décalé d'une version (autres gros blocs 1.89, règles et ambiance 1.90, partage v2 + multijoueur 1.91).
- **Texte hybride** (`LevelEditor.gd`) : `_ibutton` écrit le mot de `TIPS` sous l'icône (`_add_word`, `WORD_BUTTON_SIZE`), sauf `ICON_ONLY` (retour, annuler, refaire, corbeille, zoom) ; `_icon_choice(…, word)` ; TESTER écrit en grand (icône à gauche) ; mots courts dans les panneaux (Tracer, Pioche, Truelle, Fini, Série, Détacher, Autre, Remplir, Reboucher, Copier, Enlever) ; onglets de la palette avec un mot (`PALETTE_TAB_WORDS`) et **noms sous les vignettes** ; panneau de réglages et palette élargis.
- **Légendes des choix** : `_legend` « Titre : choix actif » (Bloc de départ : Rectangle, Outil : Tracer une galerie, Galerie : Normale (520 px), Tailles toutes faites…) ; les interrupteurs (`_icon_toggle`) ont leur légende « Nom : oui / non » qui suit le bouton.
- **Étapes** (en haut à droite, cachées quand le panneau de réglages ou l'écran de départ est ouvert) : `_steps` (Sol ou grotte, Départ, Arrivée — « automatique » ou « posé(e) » —, Tester, Valider), `_refresh_steps` (en-tête « Étapes 3 / 5 » repliable, retenu dans `steps_open`, prochaine étape en jaune), `_on_step_pressed` (dit quoi faire et fait clignoter le bouton utile, `_pulse`) ; « Tester » coché par `DrawnLevel.tested_hash` (empreinte au dernier TESTER, pour la séance).
- **Écran de départ** (niveau vide) : `_show_start_screen` (3 cartes : Dessiner un sol, Niveau en grotte = bloc + « Remplir le niveau », Partir d'un exemple = `_build_example_level` : descente, tremplin, trou, sol d'arrivée avec boost, point de passage, panneau) + « Plus tard (page vierge) » ; `_start_with` ; fermé tout seul si le niveau se remplit autrement.
- **Aperçu avant de poser** : `_placement_at` (même aimantation que la pose : essai sur une copie, `_place_snap`), `_draw_ghost` (forme, prise, œuf, panneau, départ, arrivée, zone de caméra, décors en transparent ; au survol de la souris sauf sur un bloc / objet existant, et pendant l'appui au doigt) ; **pose au lâcher** (`_placing`, `_place_wp`, `_place_at`) : on voit où l'objet tombe avant de le lâcher ; deux doigts annulent.
- **Visite guidée** : `TOUR` (5 bulles de Pinpouin : outils, Objets + aperçu, Choisir, Étapes, TESTER), `_start_tour`, `_show_tour_step`, `_place_tour` (cadre jaune qui clignote autour de la cible, bulle au-dessus ou en dessous), `_end_tour` (retenu dans `tour_done`) ; lancée la 1re fois (après l'écran de départ), relançable par le bouton « Aide » (`aide.png`) de la barre du haut. Nouvelles icônes `aide` et `etapes` (`tools/art/icones_editeur.py`).
- Tests : `ux_188_test.gd` (outil hors projet : écran de départ et ses 3 cartes, exemple, visite 5 bulles avec cadre, mots / icônes seules, étapes 3 / 5 puis Tester ✓ après TESTER, noms de la palette, aperçu d'un tremplin collé au bout du sol, pose au lâcher, légendes, panneau dans l'écran, « ? » relance la visite) ; anciens tests adaptés (`tour_done` mis à vrai au début, écran de départ fermé) ; tests 1.80 à 1.87 OK ; check_all 0 échec.

## 100. Derniers gros blocs : zone de vide, motif piliers, grand œuf, tronçon du Sans fin (28/11, version 1.89)
Fin du plan des formes du créateur (étape 1.89). Choix de l'équipe : grand œuf **complet** (coquille, fente, half-pipe dedans) ; tronçon du Sans fin **type choisi + 🎲** (ou au hasard, tirage figé par une graine) ; zone de vide : **tailles toutes faites et nombre d'œufs** en Simple.
- **`DrawnLevel.gd` partie 15** (`BIG_BLOCKS`, `big_block_geometry`) : quatre nouvelles formes dans le système des formes (`SHAPE_TYPES`, `SHAPE_DEFAULTS`, `VALID_TYPES`, aimantation au bout du sol, survol, Annuler). `shape_geometry` rend en plus `extra` (autres morceaux {poly, top, hook}) et `eggs` (œufs à grappiner) ; `shape_hit` et le contour de sélection tiennent compte des morceaux ; `shape_prop` a des bornes par bloc (œuf jusqu'à 20 000 × 9 000 px).
  - `void` (`_void_geometry`, recette de `GruyereGenerator._add_void_zone`) : tremplin (arc de 0° à −15°), trou `w` (2 500 px), rampe d'accueil `h` plus bas (arc de 55° à 8°, rayon 1 000) puis sol de sortie ; avec des œufs (0 à 4) : balcon un étage (950 px) au-dessus du tremplin côté arrivée, échelle du 1er œuf (milieu du trou, 470 px au-dessus du tremplin) jusqu'à 350 px au-dessus du balcon. Le balcon est au-dessus du vol normal : sans œuf on passe dessous.
  - `pillars` (`_pillars_geometry`, `_hermite` comme le Gruyère) : 1 à 6 piliers « vague » (creux 340, lèvre qui remonte de 190 à 24°), trous `gap`, bord suivant 120 px plus bas ; plafonds-guides lisses (non accrochables) au-dessus des trous, désactivables.
  - `bigegg` (`_bigegg_geometry`) : coquille de 320 px, un peu plus large en bas, fente de 900 px un peu à droite du sommet, neige sur les deux dessus et sur le fond intérieur (half-pipe), accrochable partout.
  - `endless` (`_endless_geometry`, `endless_type`, `ENDLESS_TYPES`, fourchettes d'`EndlessGenerator._add_chunk`) : île en pente (0,10) à bosses (110 px) de longueur réglable, trou du type Saut / Grand saut / Grappin / Grappin double / Grappin montée / Plafond, prises (`holds`, ajoutées par `hook_list`), plafond accrochable, début de l'île d'arrivée. « Au hasard » : type tiré par la graine — le même tronçon à chaque partie.
- **`DrawnGenerator.gd`** : `_shape_body` (corps, remplissage, bordure ; `no_hook` si besoin) sert au morceau principal et aux autres morceaux ; œufs de l'échelle = `_add_egg`. **Correctif** : la piste de freinage partait du bout du dernier TRAIT même quand des formes y étaient collées, et bouchait la forme (Pinpouin s'arrêtait sur la piste au-dessus du trou de la zone de vide ; même souci pour un half-pipe au bout du dernier sol) : elle part maintenant du bout de la dernière forme collée (`chain_end`), en îlot à part.
- **`LevelEditor.gd`** : palette Gros blocs complète (plus rien de grisé), `_big_settings` (`BIG_PRESETS` Petite / Moyenne / Grosse, Œufs, Piliers, Plafonds-guides, Type + dé « Autre », Île ; Trou / Chute / Pilier / Largeur / Hauteur en Expert), étirement aux poignées borné par `shape_prop`, aperçu (morceaux, œufs, prises, plafonds-guides plus foncés), fiches de survol, bulles de la palette. Plus de rond « tourner » sur les formes qui ne se tournent pas (balcon, falaise, gros blocs : il ne faisait rien).
- Test : `gros_189_test.gd` (outil hors projet : zone de vide collée au sol, 0 / 2 / 3 œufs, piliers à la suite (5, sans guides), tronçon à la suite (grappin double = 2 prises, plafond accrochable, même tirage pour la même graine, les 6 types selon la graine), grand œuf (fente ouverte, coquille solide, 14 000 px permis), palette sans « 1.89 », fiche ; en jeu : 21 corps, 2 plafonds-guides `no_hook`, 3 œufs, prise du tronçon ; Pinpouin passe la zone de vide en 4 s) ; `ergonomie_182_test.gd` (6 gros blocs prêts) et `formes_183_test.gd` (piste de freinage à part) adaptés ; tests 1.80 à 1.88 OK ; check_all 0 échec.

## 101. Règles et ambiance des niveaux du créateur (28/11, version 1.90)
Étape 1.90 du plan du créateur. Choix de l'équipe : **fenêtre « Niveau »** (bouton de la barre du haut) ; **les 3 types** (course, glisse libre, défi figures) ; ciel, fond et musique **imposés, sauf si le joueur coche « Toujours mon fond »** ; mode enfant : **ponts magiques posables**. Aussi : le gros bloc « Tronçon du Sans fin » s'appelle maintenant **« Île + trou »** (nom affiché seulement : le type reste `endless`).
- **`DrawnLevel.gd` partie 16** : `rules` {type, time} et `ambiance` {sky, music, glacier, far}, vides = par défaut, nettoyés à la lecture (`clean_rules`, `clean_ambiance`) ; `LEVEL_TYPES`, `TRICKS_TIME_*` (1 à 5 min, 3 par défaut), `SKY_TIMES` (Jour = couleurs d'origine, Aube, Couchant, Nuit, Le temps passe), `MUSICS` (Glisse, Espoir, Sans musique) ; `level_type`, `tricks_time`, `set_rule`, `amb`, `set_ambiance`, `sky_position`, `bridge_points`. Les règles entrent dans l'empreinte seulement si elles ne sont pas celles par défaut (une course garde son empreinte, ses records et son code) ; l'ambiance n'y entre pas. Enregistrées dans le fichier, dans Annuler / Refaire (`snapshot`), dans le code de partage (v2) et à l'import. Validation : glisse libre = toujours prête (rien à finir) ; défi figures = l'or est le **meilleur score en points** du créateur (`record_validation`).
- **Jeu** : `DrawnGenerator` sans arrivée en glisse libre et en défi (RaceManager passe en glisse libre ; en mode Score, `TrickAttack` lance le chrono du défi avec la durée du créateur, médailles à partir de l'or du créateur, rien d'enregistré pour « D'ici », bouton Menu → éditeur ou Mes niveaux, bouton « Éditer » rangé à droite du chrono) ; ciel par `SkyCycle` (nouveau `px_per_meter` : « Le temps passe » va de l'aube à la nuit sur la longueur du niveau) ; fond : `Settings.level_glacier_theme` / `level_sky_theme` posés par `RaceManager._prepare_level` avant la construction du niveau, lus par `VerticalParallax` via `Settings.glacier_theme()` / `sky_theme()` ; musique : `MusicController.play_level` / `end_level_music` (reprise de la musique habituelle en sortant). Option **« Toujours mon fond »** (`Settings.keep_my_bg`, Options → Affichage).
- **Ponts magiques** (objet `bridge`) : `DrawnGenerator.kid_bridge_after` (groupe `kid_bridges`) ; `KidAssist` y pose Pinpouin après 2 chutes au même endroit, sinon recherche du sol suivant comme avant. **Correctif** : en mode enfant, un niveau du créateur avec des points de passage plantait à la 1re chute (`KidAssist` appelait `current_checkpoint` / `kid_skip`, propres à L'Œuf) ; ces niveaux passent maintenant par la règle des trous.
- **`LevelEditor.gd`** : bouton « Niveau » ; `_open_level_window` (type, durée du défi, mode enfant + « Poser » un pont, ciel avec aperçu `_sky_preview`, bas du glacier, ciel lointain, musique, note « Toujours mon fond ») ; `_set_level_rule` (une étape Annuler, message si le type change l'empreinte ; les curseurs ne refont que l'aperçu) ; étapes, Valider et message de retour selon le type ; pont magique dans la palette Objets (`_draw_bridge`, fiche, réglages). `MyLevelsScreen` : « ✦ défi » et meilleur score, « glisse libre ». 13 icônes et 1 vignette ajoutées (`tools/art/icones_editeur.py`).
- Tests : `regles_190_test.gd` (outil hors projet : renommage, règles nettoyées, empreinte d'une course inchangée, fenêtre dans l'écran, défi + ambiance enregistrés, Annuler / Refaire, étapes, « Poser » un pont, code de partage, validation du défi en jeu — pas d'arrivée, chrono 3:00, nuit, fond 2 / 3, musique Espoir, or 1500 pts —, retour : fond et musique rendus, glisse libre, « Toujours mon fond », pont magique après 2 chutes, mode enfant + point de passage sans erreur) ; `barre_190_check.gd` (barre du haut dans l'écran) ; `ergonomie_182_test.gd` et `gros_189_test.gd` adaptés ; tests 1.80 à 1.89 OK ; check_all 0 échec.

## 102. Multijoueur avec les niveaux du créateur, partage v2 (28/11, version 1.91)
Étape 1.91 du plan du créateur, découpée en deux (choix de l'équipe) : **1.91 = multijoueur + partage v2**, 1.92 = copier les niveaux officiels (tous, Gruyère et L'Œuf compris). Choix : l'hôte lance **ses niveaux (validés ou en glisse libre) et ceux de la Communauté** ; miniatures en **silhouette**.
- **`DrawnLevel.gd` partie 17** :
  - **Multijoueur** : `multi_levels` (mes niveaux validés / en glisse libre, puis la Communauté), `net_payload` (dessin, règles, ambiance, nom, auteur, or), `pack_payload` / `unpack_payload` (compressé, traits en écarts entiers ; vérifié comme un code reçu, `_validate`), `load_net_level` (ouvert en mémoire, lecture seule : `is_official`, jamais enregistré, pas de bouton Éditer), `end_net_level` (chacun retrouve SON niveau ouvert ; appelé au retour au salon, dans les menus et à l'ouverture du salon).
  - **Codes v3** (`CODE_VERSION_PACKED`, `pack_strokes` / `unpack_strokes`) : les traits voyagent en dixièmes de px, codés en écarts d'un point au suivant ; codes 3 fois plus courts sur un grand niveau (11 552 → 3 676 signes au test) ; même empreinte après aller-retour ; codes v1 et v2 toujours lus.
  - **Copier pour modifier** (`copy_to_mine`, `official_data`, `level_data`, `clean_based_on`) : copie « … (copie) » dans Mes niveaux, à toi, non validée ; l'auteur d'origine est gardé dans `based_on` (fichier, code de partage, import) et affiché « d'après … ».
  - **Miniatures** (`thumbnail`, `_draw_thumbnail`, `_fill_poly`, `THUMB_*`) : silhouette du niveau (îlots et formes en glace sur le ciel, caverne taillée plus foncée, prises en gris, départ vert, arrivée jaune), dessinée par balayage de lignes, gardée dans `user://miniatures/<empreinte>.png` (5 ms la 1re fois, 1 ms ensuite).
- **`NetSession`** : `start_drawn_race` / `_rpc_start_drawn` (le niveau part avec l'ordre de départ ; niveau illisible = retour au salon avec un message) ; `end_net_level` au retour au salon. **`MultiplayerLobby`** : après les courses du jeu, séparateurs « Mes niveaux » / « Communauté » (`_choices`, `_on_start_pressed`).
- **En course** : l'ambiance du niveau reçu s'applique aussi en multijoueur (`RaceManager._prepare_level`) ; un niveau **sans arrivée** (glisse libre, défi figures) se joue en **défi figures chronométré pour tous** (durée du créateur, 3 min en glisse libre) : `TrickAttack` part au « GO », annonce les points à la fin (`NetSession.report_finish`), classement au score, retour au salon par l'hôte.
- **`MyLevelsScreen`** : miniature à gauche de chaque niveau (Mes niveaux et Communauté), « d'après … », bouton **« Copier pour modifier »** dans la Communauté (ouvre la copie dans le créateur).
- Tests : `partage_191_test.gd` + `multi_191_client.gd` (outils hors projet, deux jeux lancés en même temps, le client avec un autre dossier joueur `XDG_DATA_HOME` : codes v3, paquet abîmé refusé, miniatures et cache, copie + « d'après », listes, salon avec mes niveaux et la Communauté ; partie réelle sur 127.0.0.1 : le client reçoit le niveau qu'il n'a pas, défi chronométré, classement 900 / 400 pts, retour au salon, chacun retrouve son niveau ouvert, rien d'enregistré chez le client) ; `editor_180_test.gd` adapté (code v3) ; tests 1.80 à 1.90 OK ; check_all 0 échec.

## 103. Copier les niveaux du jeu dans le créateur (28/11, version 1.92)
Dernière étape du plan du créateur. Choix de l'équipe : on peut copier **tous** les niveaux du jeu, même le Gruyère et L'Œuf ; le niveau du jeu ne change jamais (on part d'une copie dans « Mes niveaux »).
- **`LevelCopier.gd`** (nouveau, `src/levels/drawn/`) : regarde un niveau du jeu déjà construit et en fait les données d'un niveau du créateur (format de `DrawnLevel._drawing_data`) :
  - sols (`sol.tscn`) et tremplin du départ → **traits**, seulement si rien n'est dessous (un trait descend jusqu'au fond commun et engloutirait ce qui est dessous : plafonds des courses, pistes empilées de 704, Spaghetti) ;
  - tout le reste du terrain → **morceaux de glace** (nouveau type `piece`, contour exact simplifié à 1,5 px, 4 000 points au plus) : plafonds, half-pipe de l'arrivée, roche et coquille de L'Œuf, piliers / balcons / zones de vide du Gruyère, plafonds des niveaux Chill ;
  - contours en segments (la grande caverne qui entoure L'Œuf, `ConcavePolygonShape2D`) : chaînes recollées ; les puits du bas restent ouverts (reliés par en dessous) ; le départ est dedans → c'est une enceinte : cadre de roche découpé en bandes de 3 000 px ;
  - cavernes du Gruyère (`CaveGenerator`) → objets **Caverne** avec leurs réglages d'origine (`props.cfg` : entrées, sorties, angles θ / φ et rayons, colonnes, balcons), reconstruites par le même générateur ;
  - prises « poisson » et boules de glace → prises de grappin ; œufs du Gruyère → objets Œuf (dessin d'origine) ; boosts, décors, arrivée, départ, points de passage (avec leur élan de reprise) → objets du créateur ;
  - niveaux Chill : seulement le terrain d'origine (`ChillLoop._sources`), pas les copies de la boucle infinie ;
  - laissés de côté (comptés par l'outil) : panneaux « danger » (`Warning.tscn`), panneaux du tuto.
- **`tools/copie_niveaux_jeu.gd`** (outil du projet) : charge les 11 niveaux (graine fixe, dossier joueur neuf), fige le pingouin à son départ et écrit `res://src/levels/drawn/jeu/<slug>.json` (nom, ordre, scène d'origine, règles : défi figures 4 min pour 704 / 917, 3 min pour le Half-pipe, « Le temps passe » ; `runout` à faux). Le Sans fin n'est pas copié (infini ; le bloc « Île + trou » en reprend les trous).
- **`DrawnLevel.gd` partie 18** : `GAME_COPY_DIR`, `list_game_levels`, `game_level_data`, `copy_game_level` (« d'après <nom> · Pinpouin ») ; type `piece` (`piece_points`, `piece_tops` = bords dont la normale extérieure monte, neige d'IceStyle ; `piece_tris` ; cache rangé dans l'objet, clé `_c`, jamais écrite dans les fichiers : un morceau de 704 coûtait ~60 ms par image à trianguler dans l'éditeur) ; `_apply_cave_cfg` (valeurs bornées) ; règle **`runout`** (`clean_rules` : faux = ni piste de freinage ni murs aux bouts, absente = même empreinte qu'avant) ; `has_carved` compte aussi morceaux et cavernes (niveau sans trait jouable) ; **correctif** : `_validate` refusait le code d'un niveau sans trait (« vide ») alors qu'il se jouait (tout en grotte depuis la 1.87).
- **`DrawnGenerator.gd`** : pas de piste de freinage ni de murs si `runout` est faux ; morceau non accrochable (`no_hook`) ; **élan à la reprise** des points de passage (`props.speed`, 400 px/s par défaut comme avant ; le Gruyère relance à 700–1 000 px/s avant un trou, sinon on ne repasse jamais le saut).
- **`MyLevelsScreen.gd`** : sous la Communauté, « — Niveaux du jeu — » (`_fill_game_levels`) : miniature, ▶ = le vrai niveau (record et médaille du jeu), « Copier pour modifier » (`_on_copy_game`, ouvre la copie dans le créateur).
- **`LevelEditor.gd`** : morceau de glace (nom, bulle, fiche, réglage « Accrochable », position en Expert, pas de poignées) dessiné avec ses triangles en cache ; caverne copiée : réglages d'origine + bouton « Réglable » (oublie `cfg`) ; point de passage : curseur « Élan à la reprise » ; « Tout voir » cadre tout le contenu (une copie de L'Œuf n'a aucun trait) ; plus de « Dessine le sol ici » sur un niveau tout en blocs (« Niveau sans trait (blocs) » dans la barre du bas) ; plus de faisceau « ARRIVÉE » sur un défi figures ou une glisse libre (le jeu n'en pose pas).
- **`IceStyle.gd`** : **correctif** : la courbe de neige des très longues lignes (trait de 76 000 px de 704 / 917) demandait une résolution > 1 000, refusée par Godot (erreur) ; bornée à 1 000.
- Vérifications : vues d'ensemble original / copie des 11 niveaux ; bot « bon joueur » sur les copies : Flat and fun, Corridor, Nice Slope, Spaghetti finis ; **Gruyère fini en 116,5 s (l'original : 116,3 s)** ; L'Œuf et Hook, you fool ! : le bot s'arrête au même endroit que sur l'original ; 704 / 917 / Half-pipe en défi sans erreur ; chargement de la copie de 704 : 1,6 s (l'original : 1,75 s). Test `copie_192_test.gd` (outil hors projet : 11 niveaux prêts, Gruyère et L'Œuf compris, types, `piece_tops`, empreinte avec / sans `runout`, copie des 11 niveaux + codes lisibles, L'Œuf sans trait importable, Communauté « Niveaux du jeu » + 11 boutons + miniatures, Copier → créateur, copie du Gruyère : 29 morceaux, 4 cavernes d'origine, 14 œufs, réglages d'un morceau, copie de L'Œuf jouable) ; tests 1.80 à 1.91 OK ; check_all 0 échec.

## 104. Version de sortie : compteur d'images par seconde, devlog, page itch.io, questionnaire (28/11, version 1.93)
Le plan du créateur est terminé (1.92) ; choix de l'équipe pour la suite : **une version de sortie** (itch.io est encore en 1.79, les versions 1.80 à 1.92 n'ont pas été testées sur de vrais appareils).
- **Compteur d'images par seconde** (`Settings.gd` : `show_fps`, `_update_fps` ; `OptionsScreen.gd` : interrupteur « Afficher les images par seconde », onglet Développeur, coupé par défaut) : « 58 i/s · pire image 21 ms », 2 fois par seconde, en bas au milieu de l'écran (en haut à gauche, il cachait le chrono), dans tout le jeu (menus, éditeur, niveaux) ; vert à 55 i/s et plus, orange de 30 à 55, rouge en dessous. Sert aux tests de fluidité sur téléphone (question du questionnaire).
- **Fluidité des gros niveaux** (mesures sur PC, rendu logiciel) : les copies du Gruyère, de L'Œuf et de 704 ont autant de collisions que les originaux (Gruyère : 39 903 segments contre 40 751) et ne coûtent pas plus cher par image (le travail de `DrawnGenerator` à chaque image : 2 µs) ; chargement de la copie de 704 1,6 s, l'original 1,75 s. La taille maximale d'un niveau sur téléphone reste à mesurer en vrai (questionnaire).
- **Hors du jeu** (docs du projet et fichiers livrés) : devlog 1.62 → 1.93 en français et en anglais (`devlog-1.93.md`, images `devlog-1.93-images.zip`) ; page itch.io mise à jour (`page-itch-io.md` : 8 courses, glisse sans limite de vitesse, fond en profondeur, créateur complet, F11 et zoom) ; script `questionnaire-maj-1.93.gs` (titre et version 1.93, nouvelle section « 5 bis. Nouveautés 1.62 → 1.93 » : Gruyère, cavernes, glisse, fond, glace, options, créateur, copies des niveaux du jeu, multijoueur, fluidité ; à lancer une fois, même lien de réponse).
- Note : le bot du Gruyère (`gruyere_bot.gd`, outil hors projet) reste maintenant pendu sous un œuf du motif 3 ; le bot « bon joueur » (`game_bot.gd`) finit pourtant le Gruyère en 116 s et le code du jeu (pingouin, états, Gruyère) n'a pas changé depuis la 1.79 : c'est l'outil qui est à revoir, pas le niveau.
- Tests : check_all 0 échec ; option et compteur vérifiés (`fps_test`, outil hors projet).

## 105. Départ de L'Œuf, boosts dans d'autres niveaux, Gruyère surprise, sons de Léo (28/11, version 1.94)
- **Départ de L'Œuf** (schéma de l'équipe du 28/11, « idée n°2 : implicite ») — `EggGenerator.gd` partie 2 ter :
  - **Plafond lisse en courbe** (`_add_start_dome`, `DOME_X0`, `DOME_Y1`) : quart d'ellipse du haut de la grotte (x = 4 200) jusqu'à la paroi de droite (y = -1 250), tangent au plafond puis à la paroi ; groupe `no_hook` (le grappin n'y tient pas) ; habillé comme les parois. Loin au-dessus des trajectoires normales : il ne touche que les très hauts vols, il montre que le niveau descend.
  - **Mesure aux bots** (`egg_start_probe.gd`, outil hors projet : 40 façons de jouer tirées au hasard, avancer / PUMP / sauts) : avant, **40 départs sur 40** glissaient sur la 1re corniche et tapaient la paroi de droite au bout (~2 400 px/s → ~1 000 px/s) : c'est la « zone rouge » du schéma ; aucun ne passait par-dessus la corniche. Le plafond seul n'y change rien.
  - **Virage en U** au bout de la 1re corniche (`_add_wall_bend`, `U_CLEAR`, `U_ROOF_LEN`, `U_ROOF_THICK`, `U_RADIUS` calculé, `u_turn`) : un toit parallèle à la corniche sur ses 650 derniers px, qui s'enroule en demi-cercle (180° - 2 × la pente) jusqu'à la 2e corniche ; lancé, Pinpouin est plaqué contre le toit puis le bord du virage et ressort vers la gauche sur la corniche 2 (lent, il tombe dans le virage). Essais écartés : coin arrondi au pied de la paroi (pire : ~300 px/s) ; U dont le haut passait au bout de la corniche (Pinpouin arrivait au-dessus de la roche). Après : **0 départ sur 40** contre la paroi, sortie du virage à ~2 400 px/s (au lieu de ~1 000), arrivée sur la 3e corniche en 12,7 s au lieu de 13,9 (médiane), 5 essais sur 40 hors délai (20 s) au lieu de 15.
  - **Petite flèche « bas »** sur la 1re corniche, avant le toit (idée n°1 en petit).
- **Boosts dans d'autres niveaux** (demande de l'équipe) :
  - **L'Œuf** (`_add_floor_boosts`, `FLOOR_BOOSTS`) : 3 flèches jaunes (force 0,35) vers la gauche sur le sol du bas (après le bol de droite, après le 1er et le 2e trou). Bot « bon joueur » : 108,18 s (1.93) → 107,15 s (virage en U) → **104,50 s** ; **or 108 → 106 s**.
  - **Chill 704 et 917** (`ChillLoop.gd` : `add_boosts`, `boost_min_climb` 12°, `boost_spacing` 2 600 px, `boost_max` 12) : une flèche au pied des vraies montées de la piste (pas sur les murs ni les bords de half-pipe, > 60°), force selon la pente (`PipeBend.boost_strength_for_slope`), 12 par tour réparties sur tout le tour, posées dans `Objects` (917) ou `Plateforms` (704) : la boucle infinie les recopie.
  - Virages en pipe : le virage en U de L'Œuf ; les autres niveaux (courses générées par `sol.gd`) n'en ont pas encore.
- **Nouveau niveau « Gruyère surprise »** (`LevelGruyereSurprise.tscn`, `GruyereGenerator.random_caves`) : le Gruyère avec ses 4 cavernes tirées au hasard **à chaque partie** (graine de chaque caverne tirée de `RaceManager.race_seed` ; en multijoueur, imposée par l'hôte : mêmes cavernes pour tous) ; piliers du début, zones de vide et arrivée inchangés, cavernes garanties sans cul-de-sac (`CaveGenerator`). Pas de fantôme (`RaceManager.SURPRISE_LEVEL` : il imposerait sa graine) ; record gardé, toutes cavernes confondues ; **or 150 s** (bot depuis la 1re caverne : 89 à 146 s selon le tirage, 8 tirages finis sur 8 ; Gruyère : 92 s). Essai écarté : cavernes sinueuses au hasard (1 tirage sur 8 impossible : la sortie ondulée tombait mal pour la zone de vide suivante). Bouton dans la sélection des niveaux (colonne Niveaux) et dans le salon multijoueur.
- **Sons de Léo** (`assets/sfx/`, originaux sans perte dans `sons_leo/`, traitement refait par `tools/sons/integrer_sons_leo.py` : passe-haut, débruitage avec le profil du « room tone », silences coupés, fondus, volume calé sur le son provisoire remplacé, mono 44,1 kHz) :
  - remplacent les provisoires (choix de l'équipe) : atterrissage, chute dans le vide (son qui s'éloigne), souffle de figure, figure réussie, vrille, grappin lancé / accroché, glisse et glisse rapide (les 2 prises enchaînées en une boucle sans raccord, `loop_mode` forward), bip et « go » du décompte, arrivée, clin d'œil du maître, clic des menus ; saut et figure ratée : provisoires gardés ;
  - **nouveaux sons** : `voix_hop` (sauts lancés > 1 100 px/s, sinon 1 sur 4 : `JumpingState`), `voix_aie` + `glace_craquement` (chute sur le dos : `CrashState`), `voix_joie` (record, or, arrivée en Chill, 3e figure enchaînée, médailles du Sans fin : `RaceManager`, `TrickScore`, `EndlessScore`), `grappin_tirer` (on se met à tirer : `HookingInAirState`), `grappin_rate` (crochet au bout de la corde sans prise, ou rebond sur une roche `no_hook` : états du grappin, `Chain`), `freinage` (au sol, flèche à l'opposé du mouvement > 400 px/s : `CanMoveState`), `titre_start` (écran de démarrage : `SplashIntro`) ;
  - `Sfx.voice()` (option, jamais deux voix à moins de 1,2 s, hauteur peu variée) et `Sfx.play_spaced()` (un son au plus toutes les N s) ; **option « Voix de Pinpouin »** (`Settings.pinpouin_voices`, Options → Son, activée ; un « hop » d'essai quand on la rallume).
- **Copies des niveaux du jeu** refaites (`tools/copie_niveaux_jeu.gd`) : L'Œuf (plafond, virage en U, boosts), 704 et 917 (boosts).

## 106. Réglages des sons de Léo à l'écoute, trailer v4 (28/11, version 1.95)
- **Grappin** (choix de l'équipe sur la page d'écoute) : le « gling » du lancer couvrait l'accroche qui part 0,1 à 0,3 s après. Accroche **+4 dB** par rapport à la 1.94 (`tools/sons/integrer_sons_leo.py` : `EXTRA_DB`, limiteur doux `louder()` pour ne pas saturer), lancer **-3 dB** (`HookingInAirState` : -2 → -5 dB).
- **Clin d'œil du maître** : joué en même temps que le « ding » de figure réussie, il sortait ~9 dB en dessous. Clin **+6 dB** (`RaceHud.show_master_wink` : -4 → +2 dB ; tuto `ActionPrompt` : -6 → 0 dB), figure réussie **-3 dB** (`TrickScore` : -2 → -5 dB).
- **Trailer v4** (YouTube) : 34,8 s, filmé dans le jeu avec le Movie Maker de Godot (`--write-movie`, image et son du jeu ; outils hors projet : `cine_node.gd` pour une image sans interface, `override.cfg` temporaire pour le 1920 × 1080), musique « 8 Bit Surf » mixée devant les bruitages, « go » au départ, arrivée avec record battu, carton titre + jingle.
- **Projet Godot complet** fourni en zip (sans la clé ni `export_presets.cfg`) : `assets/sfx/` (sons du jeu), `assets/sfx_provisoire/`, `sons_leo/` (originaux de Léo, ignorés par Godot), `tools/sons/` (traitement).

## 107. Grappin sans ralentissement par défaut, Gruyère surprise refait (28/11, version 1.96)
Point du 28/11 avec l'équipe : Manu a essayé l'option d'essai du grappin et préfère qu'il n'y ait « pas de ralentissement » entre la vitesse en l'air et celle à l'accroche ; retours sur le Gruyère surprise (« le début différent, des cavernes avec plus de sinusoïde, une caverne type montagne taillée à la toute fin, pouvoir utiliser le half-pipe à la fin »).
- **Grappin « garder la vitesse à l'accroche » par défaut** (`Player.hook_keep_speed` 0 → 1 ; le panneau F2 garde l'ancien grappin à 0). Aux bots, le seul trou qui en souffrait était le **grappin double du Sans fin** (1 passé sur 13) : sortie plus rapide du 1er balancier, Pinpouin montait jusqu'à la hauteur de la 2e prise et la corde le tirait dans le bloc. `EndlessGenerator` : 2e prise 1000 px au-dessus de l'île (avant 600) → 22/22 (ancien grappin : 21/21) ; partie normale de 300 s : 64 îles, 0 chute (saut 10/10, grand saut 12/12, grappin 21/21, double 7/7, montée 8/8, plafond 6/6).
- **Médailles remesurées** (même graine, ancien → nouveau grappin) : Flat, Corridor, Spaghetti identiques (pas de grappin) ; Nice Slope 40,38 → 36,25 s ; Hook you fool 86,05 → 82,15 ; L'Œuf 106,25 → 103,60 ; Gruyère par le bas 119,85 → 119,90, par le haut 154,7 → 141,1. Le bot reste sous l'or partout : médailles gardées.
- **Gruyère surprise, nouveau début** (`GruyereGenerator._build_surprise_start`, seulement quand `random_caves`) : grande pente de départ puis 5 sauts tirés au hasard à chaque partie (graine de la course : la même pour tous en multijoueur). Chaque pilier descend dans un creux puis remonte vers un tremplin (angle 14 à 24°, longueurs tirées) ; deux sortes de sauts : **tremplin** (on se pose sur la pente du pilier suivant) et **œuf** (pilier plus haut que la fin du saut : grappiner l'œuf, comme les motifs 2 et 3 du Gruyère ; jamais deux de suite, au moins un). Les vitesses au bord sont **calculées** (`_slide_speed` : gravité, glace, air et PUMP, mêmes lois que `Player`) pour le plus lent (réapparition à 1100 px/s, ou ~400 px/s après un œuf) et le plus rapide (arrivée lancée en pompant) ; le bord du pilier suivant est posé 70 px sous le saut le plus lent, et sa pente allongée jusqu'à ce que le saut le plus rapide s'y pose avant le creux (`_first_hit`). Points de passage au début de chaque pilier, dézoom sur chaque saut.
- **Cavernes sinueuses** dans le Gruyère surprise (`SURPRISE_SINU_AMP` 900 px, vague de 2 à 3 colonnes tirée par caverne) ; le Gruyère de glace reste plat.
- **Arrivée** (`_add_final_surprise`) : les deux sorties de la dernière caverne mènent à une **montagne taillée** (bloc « Montagne » du créateur, `DrawnLevel.carved_base` / `carved_data`, rendu de `DrawnGenerator._add_carved` repris dans `_add_carved_block`) : galerie du **bas** au niveau de la piste (le sol est la piste : aucune marche), boosts au sol ; galerie du **haut** atteinte par une passerelle depuis la sortie du haut, qui ondule puis redescend rejoindre celle du bas ; roche accrochable partout. Puis un **grand half-pipe** (768 px de haut au lieu de 448, decks de 1024 px) **sans les deux blocs de glace** qui flottaient au-dessus (`HalfPipe.with_blocks`, nouveau, vrai par défaut : les autres niveaux ne changent pas), arche sur le deck gauche, caméra qui dézoome sur le creux et les deux bords.
- **Vérifié au bot** (`gruyere_bot.gd`, de bout en bout) : 7 tirages finis en 130,8 à 154,3 s (0 à 1 chute) ; un 8e tirage où le bot est resté coincé dans la zone de vide 2 a été rejoué et fini en 132,4 s (limite du bot, pas un cul-de-sac) ; le début seul : 9 tirages sans chute, aussi sans PUMP et depuis chaque point de passage ; les deux routes de la montagne jusqu'à l'arche, puis glisse dans le half-pipe. **Or 150 → 155 s.**
- Gruyère de glace, L'Œuf, Chill et niveaux du créateur : inchangés. check_all 153 fichiers, 0 échec ; suites editor_180 à copie_192 OK.

## 108. Manual sur la tail, décors automatiques dans le créateur (28/11, version 1.97)
Suite de la feuille de route (« à faire bientôt »), réglages choisis par Claude, à ajuster en jouant.
- **Manual** (`LandingStyle.gd`, en-tête « MANUAL ») : pendant la glisse debout (après un TAIL), Pinpouin penché vers l'arrière entre **22° et 62°** (`MANUAL_MIN_DEG`, `MANUAL_MAX_DEG`) est en MANUAL. Dans cette zone, il se redresse lentement (45°/s au lieu de 220), penche moins vite (95°/s au lieu de 140) et tangue un peu (`MANUAL_WOBBLE_DEG`, deux sinus : pas de hasard) : on tient la zone par petits appuis sur {rotate_trigo}. Trop penché (70°, règle de la 1.50) : chute, points du manual perdus. Relâché : il se redresse, le manual se termine (sortie de zone tolérée 0,25 s). **60 points par seconde** (`MANUAL_POINTS_PER_S`, au moins 0,5 s), arrondis à 5. Redressé au sol : gagnés tout de suite (avec le petit boost de figure) ; décollé en plein manual : le manual compte dans le combo du saut. Pendant le manual, le bandeau affiche « MANUAL 1,8 s +110 » ; à la fin, « +110 MANUAL ! ». Une petite bosse (capteurs qui quittent le sol une image) ne casse plus l'inclinaison. L'inclinaison se voit aussi à petite vitesse. Mode enfant : jamais plus penché que le bord de la zone (pas de chute, le manual tient). Tuto : une phrase ajoutée à l'atelier SUR LES PATTES. `TrickScore._check_manual` lit `manual_time` / `manual_end`. Outil hors projet `manual_197_test.gd` : manual tenu 3,3 s = +200, touche tenue = chute sans points, mode enfant sans chute, manual + saut = points à l'atterrissage.
- **Décors automatiques** (`DrawnGenerator._add_auto_decor`) : en jeu, igloos, buissons, blocs de glace (et parfois un colisée sur un plat) sont posés tout seuls sur les dessus des sols dessinés, mêmes scènes et proportions que `sol.gd` ; un tous les 700 à 1700 px, seulement sur une pente de moins de 22°, jamais à moins de 350 px d'un objet posé à la main, d'une prise ou du départ ; tirage qui ne dépend que du dessin (mêmes décors pour tout le monde). Interrupteur « Décors automatiques » dans la fenêtre Niveau (colonne ambiance, oui par défaut ; `DrawnLevel.auto_decor()`, clé `decor` de l'ambiance, hors empreinte : changer l'interrupteur ne remet pas les records à zéro). Non par défaut pour les copies des niveaux du jeu (elles ont déjà leurs décors).
- check_all 153 fichiers, 0 échec ; suites editor_180 à copie_192 OK.

## 109. « Glisse sur la courbe exacte » (option 3) : mesure avant de refaire le contact au sol (28/11, après la 1.97)
Demande de Manu (1.71) gardée pour plus tard : suivre au sol la tangente EXACTE de la courbe mathématique de chaque sol au lieu des segments. Avant d'engager la refonte du contact au sol (`Player.gd`, tous les niveaux), mesure de ce qu'elle pourrait encore gagner, avec la sonde `ground_probe.gd` (hors projet : à chaque image au sol, vitesse réelle comparée à celle que prévoit la physique ; ▶ et PUMP, 40 s par niveau, 1.97) :
- **Flat, Gruyère de glace, Gruyère surprise, L'Œuf** : **0 perte** au sol.
- **Nice Slope** : 3 pertes (13, 27, 19 px/s) ; **Spaghetti** : 1 perte (16 px/s). Toutes ont une grosse vitesse verticale juste avant (ex. (1612, 1079) → (1838, 583)) : ce sont des **atterrissages** (règle `landing_speed_keep`), pas de la glisse.
- Pourquoi : depuis la 1.53 / 1.69 (« glisse lissée »), quand Pinpouin glisse déjà et que la pente tourne de moins de 25°, sa vitesse est gardée et seulement réorientée (c'est exactement ce que ferait une glisse sans frottement sur une courbe), et depuis la 1.71 les sols sont des courbes C² découpées à 1° au plus : la direction de la vitesse tourne d'au plus 1° par segment (quelques pixels), la position suit la courbe à moins de 1 px.
- **Conclusion** : sur la vitesse, l'option 3 n'a plus rien à gagner de mesurable ; la refonte coûterait cher (contact au sol de tous les niveaux, niveaux dessinés à part) pour un risque réel de régressions. **Pas engagée** : à rediscuter avec Manu (s'il ressent encore des à-coups, une vidéo du passage montrerait ce qui reste : atterrissage, saut, prise de grappin…).

## 110. Nose manual (28/11, version 1.98)
Demande de l'équipe : « on peut faire la même chose pour le nose ? ».
- **Nose manual** (`LandingStyle.gd`, en-tête « NOSE MANUAL ») : le même jeu d'équilibre que le manual (1.97), **vers l'avant**, bec vers le sol, avec {rotate_horaire} (en allant à droite ; le sens suit la glisse). Même zone (22° à 62°), même tangage, mêmes **60 points par seconde** ; décollé en plein nose manual, il compte dans le combo du saut.
- Pour lui faire la place, Pinpouin ne se couche sur le ventre qu'à **70°** vers l'avant (`TAIL_TO_BELLY_DEG` 35 → 70), le même angle que la chute en arrière. Trop penché vers l'avant : il se couche (pas de chute ni de roulade) mais les points du nose manual sont perdus (« Trop penché ! »).
- `manual_kind` ("manual" / "nose") ; passer d'un côté à l'autre termine le manual en cours. Bandeau « NOSE MANUAL 1,8 s +110 », puis « +110 NOSE MANUAL ! ». Mode enfant : bloqué au bord de la zone des deux côtés (jamais couché ni tombé en tenant la touche). Tuto : la phrase de l'atelier SUR LES PATTES parle des deux.
- Le NOSE à l'atterrissage (bec en avant → à plat ventre, +50, boost) ne change pas : le nose manual se fait debout, après un TAIL.
- Outil hors projet `manual_198_test.gd` (reprend `manual_197_test.gd`) : nose manual tenu 3 s = +195, touche tenue = couché sur le ventre en 0,6 s sans chute ni points ; manual en arrière inchangé. check_all 153 fichiers, 0 échec.

## 111. BEAK et Beak ride, nouvelles règles des points et des boosts (28/11, version 1.99)
Demandes de l'équipe (choix 1 : une seule figure pour « rester sur le bec ») :
- **NOSE → BEAK** : l'atterrissage bec en avant s'appelle BEAK. Au lieu de coucher Pinpouin sur le ventre, il le laisse **debout, penché sur le bec** (38°, dans la zone d'équilibre vers l'avant) : c'est le **BEAK RIDE**, même jeu d'équilibre que le nose manual (22° à 62°, petits appuis, couché sur le ventre au-delà de 70°), mêmes points (60 par seconde). Le **nose manual** garde son nom quand on y entre debout après un TAIL.
- **Points** : l'atterrissage TAIL ou BEAK ne rapporte plus rien (avant : +50) et ne compte plus dans le combo ; il s'affiche quand même (« TAIL ! », « BEAK ! », sans points, `TrickScore.announce`). Seuls le manual, le nose manual et le Beak ride rapportent des points, comptés à part (pas dans le combo d'un saut) : « +110 BEAK RIDE ! ». Figures et vrilles en l'air : inchangées.
- **Boost** : plus de boost à l'atterrissage (TAIL, BEAK) ni à la fin d'un manual ; **seul le Beak ride tenu** donne de la vitesse, PENDANT le ride : turbo continu (`LandingStyle.BEAK_RIDE_ACCEL` 260 px/s², le long de la pente, `Player.pad_boost`, traînée rose). Boost de figure (figures en l'air) inchangé.
- **Un saut n'interrompt plus** un manual, nose manual ou Beak ride (ni la courbe du terrain qui fait décoller) : le compteur se met **en pause** en l'air (« (en l'air) » dans le bandeau) et **reprend** si l'on retombe dans la même posture : TAIL pour un manual / nose manual (avec l'inclinaison qu'il avait au décollage), BEAK pour un Beak ride. Retomber à plat : terminé, points gagnés ; chute (dos, figure ratée, roulade) : perdus ; s'accrocher au grappin : terminé. Un petit saut (< 0,25 s) reprend tout seul.
- **Tuto** : atelier NOSE renommé BEAK (« reste sur le bec : BEAK RIDE = points + vitesse ») ; atelier SUR LES PATTES (TAIL sans points, manual / nose manual) ; atelier COMBO : « une figure puis une vrille » (le NOSE ne compte plus dans le combo ; nouveau moment d'invite `after_trick` : figure finie, assez de temps pour un tour).
- **Conséquence sur le Gruyère de glace** : ses grands sauts avaient été réglés avec le boost du NOSE en retombant dans le bol 2 (1672 px/s au bord du bol 2 ; sans lui 1322 à 1367 : œuf 2 hors de portée, 2 chutes). Sauts recalibrés (`JUMP_SPEED` 1540 / 1560 / 1530 → 1520 / 1320 / 1530) : au bot (sans Beak ride), 1534 / 1435 / 1513 au bord des bols, 0 chute ; bas 116,3 s, haut 121,2 s, hasard 136,9 s ; or 120 s gardé. Copie du Gruyère pour le créateur refaite (`tools/copie_niveaux_jeu.gd`).
- **Médailles** (bot sans Beak ride, mêmes graines) : Flat, Corridor, Spaghetti, L'Œuf, Nice Slope inchangés ; **Hook you fool** 83,2 / 84,5 / 86,2 s selon la graine : **or 83 → 84,5 s**. Tutoriel (course finale) et défis figures non remesurés (les défis perdent les +50 des TAIL / NOSE mais gagnent les manuals) : à vérifier en jouant.
- Outil hors projet `beak_199_test.gd` : manual sans turbo (+200), TAIL annoncé sans points, BEAK = debout sur le bec + Beak ride + turbo (+170), pause en l'air puis points gagnés une fois, couché sur le ventre sans chute ni points, reprises (TAIL → manual, BEAK → Beak ride) et fin à plat. check_all 153 fichiers, 0 échec ; copie_192 OK.

## 112. Version 2.0 : Beak ride réparé, ors remesurés, son du manual, Gruyère plus lisible, filets en U, habillage des cavernes, pilote automatique (29/11, version 2.0)
Point du 28/11 au soir avec l'équipe : « 1 + 2 + 3 + 4 + 5 pour la 2.0 ».
- **Correctif du Beak ride** (`LandingStyle._update_tail_balance`) : à l'image même d'un atterrissage, les capteurs touchent le sol mais l'état est encore « en l'air » ; l'inclinaison de départ du BEAK (38°) y était remise à 0 et le Beak ride ne commençait **jamais** en jeu (le test de la 1.99 simulait l'atterrissage déjà au sol). Vu au bot des défis figures. L'inclinaison est gardée à cette image, et elle ne compte plus comme une « pause en l'air ». Le turbo du Beak ride ne pousse plus en **montant une pente de plus de 35°** (`BEAK_TURBO_MAX_SLOPE`) : dans le Half-pipe, il emmenait Pinpouin au-delà des parois.
- **1. Ors remesurés** avec les règles 1.99 : course finale du Tutoriel, `tuto_bot` 13,20 s : or 13,5 gardé ; défis figures (`trick_bot`, figures seules / figures + Beak ride tenu) : 704 = 2700 / 3280 à 4115, 917 = 6900 / 6765 à 8290, Half-pipe = 5300 / 4165 à 4835 : ors 3500 / 7000 / 5500 gardés. Le bot du tuto fait maintenant l'atelier COMBO (figure + vrille).
- **2. Son provisoire du manual** (`tools/gen_sfx_manual.py` hors projet, même méthode que les autres sons provisoires) : `manual_boucle` (frottement fin sur la glace, plus fort au milieu de la zone d'équilibre, plus aigu au Beak ride, muet en pause en l'air ; `Player._update_sounds`) et `manual_gagne_01..03` (« ding-ding » montant à l'encaissement, `TrickScore._bank_manual`). À remplacer par un son de Léo (même nom dans `assets/sfx/`).
- **3. Gruyère plus lisible** : `GuideMarks.gd` (nouveau) dessine dans les zones de vide une **piste d'atterrissage** verte sur chaque rampe d'accueil (`CaveGenerator.entry_floors`), presque invisible au repos ; celle qui attend Pinpouin et l'**œuf de son étage** (anneau) s'allument et pulsent, avec des chevrons dans le sens de la glisse (même choix que la caméra, `GruyereGenerator.void_guide`). Aux carrefours des cavernes où la galerie du haut ne continue pas, panneau « bas-droite » au bout du rebord. Valable aussi pour le Gruyère surprise (cavernes tirées au hasard).
- **4a. Virages en pipe dans les courses générées** : `PipeBend.u_line` (calcul du virage en U du Gruyère, sorti pour servir ailleurs) ; `GroundGenerator._add_gap_pipes` pose un **filet en U** dans chaque trou entre deux îlots de Flat, Corridor et Nice Slope (bord arrondi : à bonne vitesse on décolle et on passe au-dessus comme avant ; lent, on plonge dans le U et on remonte de l'autre côté), et un autre entre le dernier îlot et le half-pipe d'arrivée (en mode enfant, un Pinpouin lent tombait dans ce trou juste après l'arche). Option de scène `gap_pipes`. Les trous de Hook you fool (`GroundGeneratorBlock`) ne changent pas. Test `upipe_200_test.gd` (hors projet) : départ à 0, 150, 400 px/s devant un trou de Flat, Corridor, Nice Slope : passé sans chute. `medal_bot`, mêmes graines : Flat 60,45 → 59,92 s, Corridor 59,55 → 60,28, Nice Slope 36,25 → 35,78 : médailles gardées. Copies du jeu refaites (`tools/copie_niveaux_jeu.gd`).
- **4b. Habillage pixel art des cavernes** (`tools/art/cavernes_2_0.py`) : **roche** bleu ardoise pour la montagne (`roche_montagne.png`, 1 pixel = 10 px), **glace des galeries** plus profonde (`glace_galerie.png`, 1 pixel = 6 px, même transparence) ; cavernes générées, cavernes taillées du créateur et montagne du Gruyère surprise (`CaveGenerator.skin_rock`, `gallery_tile`). Option « Plateformes en glace » coupée : rendu d'avant. Anciennes images gardées.
- **5. Pilote automatique du mode enfant** (`KidAssist.gd`, point 5 de l'en-tête ; option « Mode enfant : pilote automatique », activée par défaut) : après 3 s sans toucher, il joue (avance, PUMP dans les descentes plus rarement qu'un bon joueur, grappin sur les prises au-dessus des trous, figures pendant le bonus) ; le moindre appui rend la main. Il ne tombe jamais : `Player.death_guard` lui laisse poser Pinpouin de l'autre côté du trou au moment où le jeu allait compter une chute (niveaux à points de passage : repart du point de passage, puis du suivant à la 2e fois). Une course où il a sauté un passage ne compte ni pour le record, ni pour la médaille (`RaceManager.pilot_skipped`). Pas dans le tuto. Visée du grappin : `Player.pilot_aim`. Mesuré (`pilot_bot.gd`, hors projet, graine 11, aucune touche) : Flat 64,45 s (or 62, argent 77,5), Corridor 64,65 (61,5 / 76,9), Nice Slope 41,22 (37 / 46,2), Hook you fool 101,43 (84,5 / 105,6), Gruyère de glace 129,83 (120 / 150, avec un passage sauté) : entre l'or et l'argent ; Spaghetti 38,03 (or 38,5 : l'or de ce niveau couvre les terrains difficiles) ; L'Œuf et le Gruyère surprise : finis en sautant des passages (pas de record). 0 chute pendant la course partout. En mode enfant, la poussée automatique s'arrête pendant le bonus du half-pipe.
- Divers : `RaceHud._show_then_fade` ne lit plus une méta absente (erreur dans la console à chaque fin de course).
- check_all 154 fichiers, 0 échec ; suites editor_180 à beak_199 OK (editor_180 « D'ici » : échec connu au hasard, aussi en 1.97-1.99 ; ergonomie_182 OK seul, échecs seulement à 15 tests en parallèle).

## 113. Version 2.1 : nouveaux menus (8/12, version 2.1)
Refonte des menus validée par l'équipe sur 31 images AVANT / APRÈS (tableau blanc de l'équipe, revue « UX designer », maquettes 2.1). Réponses de l'équipe : multijoueur « Créer / Rejoindre, puis le salon » ; créateur « aussi ses fenêtres » ; « oui, toutes » les fenêtres en jeu ; crédits « texte provisoire, avec Lorem, Léo, Virgile et Manu comme nom de la team » ; onglet Développeur gardé sur téléphone (« ça sert de test »).
- **Boîte à outils commune** `src/ui/menu21/` : `Menu21.gd` (thème Godot commun : boutons « pilule » bleu nuit, bouton principal jaune, focus jaune, grands interrupteurs, curseurs, champs ; squelette d'écran titre / contenu / barre du bas ; bascule CHILL / SCORE ; « ◀ Retour » + roue des Options ; fenêtres ; touches dessinées ; carte de résultat ; liste et ordre des niveaux du jeu, `next_level`), `LevelCard.gd` (carte de niveau : image, nom en bas, difficulté, médaille + record, étiquette, cadre jaune au focus) et `carte.gdshader` (image « couvrante », coins arrondis, dégradé sous le nom). Police `DejaVuSans-Bold.ttf` ajoutée (même famille que DejaVuSans, licence libre). Vignettes des niveaux `sprites/ui/vignettes/` : captures du jeu (outil `thumb.gd`, hors projet), **provisoires, à redessiner par Lorem**. Aucun asset existant supprimé ; les anciens nœuds des écrans sont gardés, masqués, avec leurs variables.
- **Écran titre** : logo, SOLO (jaune, focus d'office), MULTI (pas dans le navigateur), « Reprendre : <dernier niveau> » (`Settings.last_level`, noté par `RaceManager._prepare_level`), CRÉER DES NIVEAUX, OPTIONS, liens Crédits / Quitter (PC : fenêtre « Quitter Pinpouin ? », « Rester » par défaut). Plus de « appuie sur une touche ». Les 3 images du grand Pinpouin et le logo sont réutilisés (seule leur partie dessinée est affichée).
- **Menu Solo** (`LevelSelectionScreen`, même scène, 3 pages) : hub en 4 cartes (Tutoriel avec « Commence ici ! » tant qu'il n'est pas fini, Niveaux, Glisse libre / Défis figures & Sans fin, Niveaux custom) ; grille 4 × 2 des courses (difficulté, médaille + record en Score) ; 704 / 917 / Half-pipe + grande carte Sans fin. La page reste ouverte entre deux courses (`Menu21.solo_page`) et la carte du dernier niveau a le focus.
- **Crédits** (nouvel écran `CreditsScreen`) : la team, rubriques « à compléter », musiques de FesliyanStudios (David Renda, David Fesliyan : crédit demandé par leur licence).
- **Options** : même contenu et mêmes onglets, nouveau style (onglet ouvert en jaune, chaque interrupteur avec une phrase d'explication, listes déroulantes remplacées par des boutons, volumes en %). « Flèches des joueurs » déplacé dans le salon multijoueur. Les Options s'ouvrent aussi **par-dessus la pause** (Retour / Échap les referme sans quitter la course).
- **Multijoueur** : accueil (ton nom + Créer / Rejoindre), Rejoindre (parties du Wi-Fi + code d'un ami en grosses lettres ; le code reste celui de 8 signes : un code plus court demanderait un serveur), salon (joueurs ★ hôte, invitation Internet, flèches ; l'hôte choisit sur les mêmes cartes que le Solo + Chill / Score + « Lancer la course » ; l'invité voit la course choisie en grand : `NetSession.set_lobby_choice`, rangé dans la liste des joueurs déjà envoyée à tous), classement après une course en Score.
- **Niveaux custom** : cartes avec miniature ; « + Nouveau niveau » en 1re carte ; toucher une carte → Jouer / Modifier / Partager / Supprimer (ou Jouer / Copier pour modifier en Communauté) ; « Niveaux du jeu à copier » en cartes (toucher = copie dans le créateur). Partager : une grosse action « Copier le code » + interrupteur « Avec mon fantôme ». Ajouter un code : le niveau reconnu (nom, auteur, type) s'affiche avant d'ajouter. Retour vers l'écran d'où l'on vient (`Menu21.custom_return`).
- **Créateur** : écran de départ en 3 cartes illustrées ; fenêtre « Niveau » plus grande (type en 3 gros boutons avec explication, fonds et musique en boutons, bouton OK).
- **En jeu** : aide au départ en carte (touches dessinées selon clavier / manette / écran, règles du score à part, « Ne plus afficher ») ; mode enfant en 4 étapes ; pause : Reprendre (jaune), Recommencer, Choisir un niveau, **Options**, **Menu principal** (« Quitter le jeu » retiré de la pause) ; arrivée Chill : boutons « Niveau suivant » / « Menu » sous le bandeau ; bonus Score : bandeau sombre + barre de temps ; **fin en Score : le jeu attend le joueur** (carte : médaille, temps, or, ancien record, score ; Rejouer / Niveau suivant / Niveaux) au lieu du retour automatique 4 s après le bonus (les courses de test du créateur repartent toujours seules vers l'éditeur) ; défi figures et Sans fin : même carte.
- Tests : check_all 158 fichiers, 0 échec ; suites beak_199 à caverne_184, ergonomie_182, ux_188, copie_192 OK ; partage_191 + client multijoueur OK. `mylevels_test` et `partage_191` adaptés (boutons dans la fenêtre d'une carte). Captures de contrôle PC 1920 × 1080 et téléphone 20:9.

## 114. Version 2.2 : nouvelles commandes tactiles, crédits, décors de Corridor (8/12, version 2.2)
- **Commandes tactiles** (`TouchControls.gd`, section [TACTILE 2.2]) : demande de l'équipe, « n'afficher que les boutons des actions que l'on peut faire au moment où on peut les faire », un joystick, des vrilles en tournant le joystick. Maquettes validées (une par état de Pinpouin) puis choix de l'équipe :
  - **joystick** à gauche, qui apparaît sous le pouce (tiers gauche de l'écran) : pencher = avancer / reculer ; **le faire tourner en rond = vrille** dans ce sens (départ après ~63° de tour, dure tant que le pouce tourne, s'arrête 0,18 s après) ; debout en équilibre (TAIL / BEAK, manual, Beak ride), le même geste penche Pinpouin ;
  - à droite **2 boutons** : PUMP toujours dans le coin (sous-titre « descendre » en l'air, « élan » au grappin) ; au-dessus, **un bouton qui change** : SAUT (au sol, juste après un bord, contre un mur), FIGURE en l'air (jaune), TIRER accroché au grappin (orange). L'action appuyée est retenue par doigt (relâchée même si l'état change entre-temps) ;
  - grappin : toucher l'écran (plus de bouton GRAPPIN) ; chute / étourdi : boutons presque effacés ;
  - **mode enfant** : gros ▶ « plus vite » (avancer + PUMP) et gros SAUT, sans joystick ;
  - **ancien schéma** (9 boutons) gardé : Options → Jeu → « Commandes tactiles classiques » (`Settings.touch_classic`, coupé par défaut).
  Le tuto suit : noms des gestes (« le joystick : tourne-le ↻ », « TIRER ») et cercle jaune autour du bon bouton (`ActionPrompt`, `TutorialSign`) ; le mode enfant entoure ▶ et SAUT. Anciens noms de boutons redirigés (`TouchControls._get_button`). Test `tactile22_test.gd` (hors projet, doigts simulés sur un téléphone 2400 × 1080) : joystick, SAUT → FIGURE en l'air, vrille dans les deux sens, arrêt de la vrille, grappin et TIRER, mode enfant, option classique : OK.
- **Crédits** : rôles donnés par la team (Développement : Léo, Virgile, Manu ; Dessins et animations : Lorem ; Sons et voix : Léo ; Niveaux : Léo, Manu ; Tests et Idée / direction : Lorem, Léo, Virgile, Manu).
- **Décors dans les blocs** : relevé de tous les niveaux (outil `deco_audit.gd` hors projet, 3 parties par niveau, décors comparés aux contours des solides). Seul vrai cas : **Corridor**, 16 à 18 décors par partie enfermés sous les plafonds bas → choix de l'équipe « enlever » : plus aucun décor sur les sols de Corridor (`GroundGenerator.decorations = false` ; le hasard est tiré quand même, le terrain ne change pas). Le **panneau « attention »** qui touchait le plafond est **réduit** quand le plafond est trop bas (`sol._fit_warning`, rayon vers le haut, 45 % au plus petit). Podium « FIN » gardé (sa base dans la neige est voulue).
- check_all 158 fichiers, 0 échec ; suites editor_180, ergonomie_182, gros_189, ux_188, copie_192, beak_199 OK.

## 115. Version 2.3 : boutons de fin à icônes, vrais trous entre les îlots (8/12, version 2.3)
- **Fin de course en Chill** (`RaceHud._chill_buttons21`, `_icon_button21`) : les deux gros boutons texte « Niveau suivant » / « Menu », centrés sous le bandeau BRAVO, cachaient le half-pipe. Ils deviennent **deux petits boutons ronds à icône en haut à gauche** (▶| suivant, maison = menu), fond sombre translucide comme le bouton pause, un mot discret dessous. Icônes dessinées (pas de caractère spécial). Coin libre en Chill (chrono caché), hors de la zone du joystick tactile. Mêmes actions qu'avant ; la carte de résultat en Score ne change pas.
- **Trous entre les îlots** (`GroundGenerator`) : les filets en U ajoutés en 2.0 (section 112, point 4a) « rebouchaient » les trous de Flat and fun, Corridor et Nice Slope, et celui avant le podium. Images avant / après montrées à l'équipe, choix : **enlever partout, y compris avant l'arrivée ; garder en mode enfant**. Les filets ne sont plus posés que si `Settings.kid_mode`. Test (`upipe_200_test.gd` hors projet, départ 400 / 1600 px/s) : lent en jeu normal = chute puis réapparition (Flat, Corridor ; Nice Slope passe grâce à la pente), rapide = passé ; en mode enfant, passé sans chute. Copies du créateur de ces trois niveaux refaites (`tools/copie_niveaux_jeu.gd`), sans filets.
- check_all 158 fichiers, 0 échec.

## 116. Version 2.4 : le traîneau-catapulte et le niveau « Catapultes » (8/12, version 2.4)
Idée de l'équipe (vidéo de « la plus grande catapulte humaine du monde »), maquettes validées en images (sprites, fonctionnement, niveau de test, réglages du créateur), puis codé la nuit du 8/12. Décisions : deux sortes (rail fixe / luge libre), Pinpouin garde sa vitesse (même au-dessus de la vitesse de fin), accélération constante, SAUT = sortir plus tôt, pas de figures dans la luge, une luge libre au bout ou au bord d'un trou freine et Pinpouin sort vers l'avant, traîneau du Père Noël seulement en décembre, **pas de feu de départ** (« ça arrêterait Pinpouin »).
- **`SledCatapult.gd` / `.tscn`** (`src/levels/catapult/`) : réglages `kind` ("rail" / "free"), `angle_deg` (-180 à 180, 0 = droite, 90 = haut), `length`, `end_speed`, `entry_radius`, `start_ride`. Accélération a = (v_fin² − v_entrée²) / 2L (au moins 250 px/s² si Pinpouin va déjà vite). Rail : la luge redescend vide (grisée) et se réarme ; une luge prête « respire » doucement. Luge libre : la physique normale de la glisse continue (pente, air, frottement) avec la poussée de la luge en plus ; sortie au bout de la poussée ou après 0,12 s en l'air (bord d'un trou) ; elle disparaît en nuage de neige et revient à sa place à la réapparition de Pinpouin (ou 4 s plus tard, s'il est loin). Luges prises en vol (zone d'entrée > 100 px) : petit aimant (portée ×2,6, 5 000 px/s²) vers le siège. Départ de niveau : Pinpouin assis dans la luge, elle part au premier appui ou seule après 3 s. Traînée jaune (même spectre que les boosts), son du « whoosh », « hop » à la sortie.
- **Pixel art** (`sprites/actors/traineau/`) : luge (toute l'année) et traîneau du Père Noël (décembre), vides et avec Pinpouin assis (pose « plié » existante), rail, butée du bas (simple bloc), butée de fin. Icônes du créateur (`catapulte_rail`, `catapulte_libre`, `catapulte_depart`, `palette_catapult`). Aucun asset existant modifié.
- **`Player.gd`** : `sled_ride`, `sled_mode`, `sled_enter`, `sled_exit` ; sur rail la luge déplace Pinpouin (pas de gravité ni de collision, seul SAUT compte) ; en luge libre, `free_input` remplace les commandes et `free_step` pousse après le déplacement ; une chute ou une téléportation fait d'abord sortir de la luge ; à la réapparition, les luges reviennent à leur place (groupe `sled_catapult`). `sled_flight` : vrai pendant le vol qui suit une sortie de rail.
- **Mode enfant** (`KidAssist`) : le pilote ne touche à rien dans une luge ni pendant le vol d'une catapulte (sa poussée et son grappin faisaient rater la luge suivante de l'échelle).
- **Tactile** : dans une luge, le bouton contextuel est SAUT (sortir plus tôt).
- **Niveau « Catapultes »** (`LevelCatapultes.tscn`, `CatapultLevel.gd`, `catapultes.json`) : écrit au format des niveaux dessinés (morceaux de glace et de roche, œufs, luges, points de passage) par `tools/catapulte/make_level.py`, qui **simule chaque vol** avec la physique du jeu pour poser les pentes d'atterrissage dans l'axe de la chute. Grand lancer à 65° (≈ 6 s en l'air), 3 luges sur rail à 38°, caverne (luge libre qui freine au bord d'un puits, catapulte à plat sous un plafond à prises, cheminée à 82° qui sort par le haut de la montagne), prises au sommet du vol, luge libre sur la pente, grand vide, échelle de catapultes en l'air (60°, 118°, 55°) avec prise de secours, arrivée au sommet + half-pipe (HalfPipe.tscn : bonus en Score, glisse libre en Chill). Dans la grille des niveaux (difficulté 2, vignette provisoire). `DrawnGenerator.builtin_path` construit un niveau dessiné livré avec le jeu sans toucher au niveau ouvert dans le créateur ; morceaux `rock` (habillage roche des cavernes) et `bg` (fond de galerie, sans collision).
- **Bots** (`catapult_probe.gd`, hors projet, sans toucher) : 0 chute, 45,7 s (la luge du départ part seule après 3 s) ; en partant tout de suite 43,1 s ; mode enfant 45,6 s, 0 chute. **Or : 43,5 s.** Test `catapult_rules_test.gd` : SAUT dans une luge sur rail = sortie à 2 122 px/s au lieu de 2 300, réarmement en 0,37 s, SAUT en luge libre = petit saut, luge libre partie puis revenue après une chute (Pinpouin y rentre) : OK.
- **Créateur** : objet « Traîneau-catapulte » (palette Objets). On tire la flèche au bout du rail (angle + longueur d'un seul geste ; aimant 15° en Expert) ; panneau : Rail / Libre, direction, longueur (poussée), vitesse de fin, zone d'entrée (Expert), « Départ du niveau », carte « Calculé pour toi » (accélération, temps depuis l'arrêt et en entrant à 1 000 px/s, sommet du vol). Vol dessiné en pointillés (même physique que le jeu). Codes de partage : type `catapult` reconnu, réglages bornés (`DrawnLevel.catapult_props`).
- check_all 162 fichiers, 0 échec ; beak_199, ux_188 OK ; copie de L'Œuf jouée : même départ qu'en 2.3. tactile22, mylevels, ergonomie_182 : mêmes écarts qu'avec la 2.3 dans cet environnement (sans écran, minutage), pas de régression.

## 117. Version 2.5 : le tuto refait pour le téléphone (ralenti, geste dessiné, démo fantôme, 1 à 3 mots) (8/12, version 2.5)
Retour de l'équipe : « Le tuto sur mobile est très dur à comprendre ! Des pavés de texte restent quand on veut faire l'action. » Maquettes validées en images, puis choix de l'équipe : **grand ralenti** au moment du geste (au lieu du jeu figé), **démo fantôme à chaque atelier**, **1 à 3 mots** à l'écran, présentation moderne et dynamique. Chaque atelier se déroule en 4 temps : « Regarde ! » (le fantôme), « À toi ! », le geste au ralenti, l'éclat de réussite.
- **`TutoStage.gd`** (nouveau, calque 52, tout en `_draw`, temps réel) : repère « i/13 TITRE » en haut au centre avec une pastille par atelier (✓ vert = réussi, jaune qui bat = en cours) ; grands mots au centre (« Regarde ! », « À toi ! », « Encore ! » + un petit mot d'aide, « 3, 2, 1… GO ! », « Ninja diplômé ! ») ; éclat du nom de la technique près de Pinpouin, avec des étoiles ; pendant la démo : pastille « REGARDE », « ▶▶ » (toucher = passer), boutons qui s'allument et verbe près du fantôme.
- **`GestureArt.gd`** (nouveau) : le geste DESSINÉ. Tactile : le vrai bouton bat et un doigt tape dessus, ou reste posé avec un anneau qui se remplit (« garder ») ; joystick : le doigt glisse vers la flèche (avancer) ou fait le tour d'un cercle fléché (tourner) ; grappin : cible à toucher à l'écran (ramenée au bord, sur la même droite, si la prise est hors du cadre) ; pastilles ① ② ③ pour les enchaînements du grappin. Clavier / manette : la vraie touche dessinée sous Pinpouin, qui s'enfonce en rythme (barre « garder » dessous).
- **`ActionPrompt.gd`** : ralenti à 20 % (`SLOW_SCALE`, on y glisse en 0,18 s) au lieu du gel ; **gel conservé quand Pinpouin est accroché** (forces non multipliées par delta, voir 1.55d) ; ralenti **profond** (3 %, sans glissade) pour viser une prise (sinon Pinpouin arrivait au pied du mur avant l'appui et plantait le grappin dans la paroi) ; le ralenti **continue jusqu'au sol** après l'appui pour les rotations (TAIL, BEAK, chute, vrille) : on dose au ralenti. Moment passé sans le geste : l'invite s'efface (`miss()`, signal `missed`). Aide à la visée du grappin pendant l'invite « Accroche » (vise la prise montrée, `Player.pilot_aim`, comme le pilote du mode enfant). Un petit mot peut rester un instant après le geste (`linger`). Plus de panneau ni d'invite dans la bulle.
- **`TutoGhost.gd`** (nouveau) + **`demos.json`** : le fantôme rejoue un enregistrement (30 images/s : position, rotation, image d'animation, grappin ; appuis horodatés), translucide bleu glacé avec une traînée ; caméra de démo (un peu plus près), retour en douceur vers le joueur. Le joueur attend à l'entrée (à moitié transparent). Après un échec, la démo rejoue plus lentement. Enregistré par l'outil `tools/tuto/tuto_demo_rec.gd` (ignoré par Godot, à lancer avec `godot --headless --path . -s tools/tuto/tuto_demo_rec.gd`, en temps réel) (bot « élève obéissant » qui ne fait que ce que disent les invites) ; la piste est déterministe : **si la piste du tuto change, refaire l'enregistrement**.
- **Script des ateliers** (`BateauGenerator.workshop_specs`) : verbes de 1 à 3 mots, mot de réussite (`success`), indices courts, `hold` / `step` / `after` / `intro`. « Sur les pattes » devient **TAIL** et **MANUAL** (13 ateliers) ; le NOSE MANUAL sort du tuto. COMBO : « Pompe ! » d'abord, et la vrille se lance PENDANT la figure (nouveau moment `in_trick` ; après la figure il ne restait pas assez de temps en l'air). Nouveau moment `on_feet` (MANUAL). Fenêtre du tremplin 160 -> 200 px ; « juste avant le sol » 0,22 -> 0,35 s ; chute 0,45 -> 0,6 s.
- **`TutorialCoach.gd`** : déroulé en 4 temps, démo à l'entrée et après un échec (« Encore ! »), toucher / touche = passer la démo ; ralenti et geste dessiné pendant les 2 premiers essais ; invites qui recommencent au tremplin suivant après un saut raté ; « 3, 2, 1… » en approchant de la course finale, « GO ! » en passant la ligne, « Ninja diplômé ! » à l'arrivée. Sécurités : bloqué contre le mur des falaises (mesuré au déplacement réel) ou pendu sans bouger 3 s -> nouvel essai.
- **Options** : « Tuto : figer le jeu sur les gestes » devient « Tuto : ralentir le jeu sur les gestes » (même réglage ; coupé = ni ralenti ni gel, le geste s'affiche quand même).
- **`MasterBubble.gd`** : `set_minimal()` : plus de bulle, le portrait du maître reste (clin d'œil à chaque réussite) avec le rappel « Passer ».
- **Bots** (`tuto_demo_rec.gd` avec `DEMOS=1` : démos jouées, élève qui ne fait que ce que disent les invites) : les 13 ateliers réussis **du premier coup** en réagissant en 0,13 s, 0,33 s, 0,67 s et 1 s ; mode enfant (12 ateliers) aussi. Course finale : « 3, 2, 1… GO ! » puis « Ninja diplômé ! » vus en capture. Captures téléphone (1200 × 540, tactile) et clavier vérifiées : accueil, démo, « À toi ! », chaque geste, réussites.
- check_all 166 fichiers, 0 échec.

## 118. Version 2.6 : changer les touches (Options → Touches) (9/12, version 2.6)
Demande de l'équipe : « Est-ce que dans les options tu peux mettre la possibilité de remap les touches ? »
- **Nouvel onglet « Touches »** dans les Options (entre Jeu et Affichage) : une ligne par action (Avancer, Reculer, Saut, PUMP, Figure, Tourner ↺, Tourner ↻, Grappin, Tirer), **2 cases clavier / souris et 2 cases manette**. On touche une case (elle passe en jaune, « Appuie… ») puis on appuie sur la nouvelle touche, le bouton de souris, le bouton ou la gâchette de la manette. Échap annule, Suppr / Retour arrière vide la case, un clic sur un autre bouton de l'écran annule aussi, 6 s sans rien = annulé. Noms courts dans les cases (→, Clic G, Croix ↑…), nom complet en bulle d'aide.
- **Touche déjà prise** par une autre action sur le même appareil : les deux **échangent** (message en bas). Exceptions, comme à l'origine : Tirer et Figure peuvent partager une touche (Maj), PUMP et Tourner ↻ aussi (RT).
- **Touches réservées**, refusées avec un message : Échap, Tab, F2, F3, F11, Start, Back, bouton Guide. Restent fixes aussi : la visée au stick droit et avancer / reculer au stick gauche. Les boutons tactiles ne changent pas.
- « **Tout remettre comme avant** » rend les touches d'origine (celles de `project.godot`, copiées au lancement).
- **`src/autoload/KeyBindings.gd`** (nouveau, `class_name KeyBindings`, fonctions statiques) : lecture des cases, échange, enregistrement dans `user://pinpouin.cfg`, section `[touches]` (format `k:` touche, `m:` souris, `b:` bouton de manette, `a:axe:±1`), application au lancement (`Settings._load_options` → `KeyBindings.apply_saved()`). Tient compte des clics souris retirés en tactile (`Settings._removed_mouse_events`).
- Tout le jeu suit tout de suite : panneaux et touches dessinées du tuto, carte d'aide au départ (ils lisent l'InputMap par `TutorialSign.resolve_text`).
- Test hors projet `keys_test.gd` : changement, échange, touche réservée refusée, paire compatible, case vidée, enregistrement, relecture au lancement, remise à zéro : tout OK. Captures PC et téléphone vérifiées.

## 119. Version 2.7 : plus de calage au sol à grande vitesse, curseurs au pouce, menus qui défilent au doigt (11/12, version 2.7)
Retours de l'équipe : « des ralentissements qui ne devraient pas exister, au sol après avoir pris beaucoup de vitesse » ; « sur mobile c'était difficile d'utiliser les slide bar » ; « pouvoir slide les menus en posant le doigt sur le texte ». Rapport d'enquête (doc « Rapport ralentissements à grande vitesse ») validé, puis choix : fonctionnement habituel des téléphones pour les listes, rien de changé à la souris, rond de 48 px.
- **Calage au sol** (`Player._ready`) : le sol lissé est une suite de petits segments ; à grande vitesse la capsule en touchait 4 dans la même image, Godot ne l'avançait que de quelques pixels à chaque contact et s'arrêtait à `max_slides` = 4. Pinpouin avançait alors 3 à 8 fois moins vite que sa vitesse (ex. 2 560 px/s au compteur, ~450 px/s réels pendant 0,5 s), sans que `_velocity` bouge (invisible pour le compteur et les anciennes sondes). 0,4 % des images au sol sous 1 000 px/s, 12 % au-dessus de 2 500. Correction : `max_slides` 4 -> 8 et `safe_margin` 0,08 -> 0,2 : **0 calage** (21 parties, 7 niveaux, 3 styles). 0,5 donnait aussi 0 calage mais faisait rater un trou de Gruyère au bot des médailles en boucle (111 -> 175 s) ; à 0,2 : 114 s. Bot des médailles sur 14 niveaux × 3 graines : temps proches (souvent un peu plus rapides) ; tests de mur, Beak ride, tuto : mêmes résultats. Outils hors projet : `sonde_ralentis.gd` (CAM=… pour le déplacement réel), `piste_essai.gd`.
- **`src/autoload/TouchScroll.gd`** (nouvel autoload) : lit les clics « émulés » des touchers avant les boutons. Glisser (au-delà de 10 px) dans une liste (`ScrollContainer`), même en partant d'un bouton, fait défiler la page et le bouton ne se déclenche pas (relâché envoyé loin hors de lui) ; un appui simple reste un appui ; élan après un lancer (freinage e^(-4t)), arrêté par un nouvel appui. Défilement natif de Godot neutralisé (`scroll_deadzone` immense). Vraie souris : rien ne change.
- **Curseurs au pouce** (mode tactile seulement) : rond 30 -> 48 px, barre 12 -> 18 px (`Menu21.set_touch_sliders`, thème commun mis à jour au changement de mode), zone de toucher d'au moins 64 px de haut. Appui sur un curseur = pas de saut de valeur ; glisser à l'horizontale règle la valeur à partir de sa position (avec `drag_started` / `drag_ended`, donc sons et sauvegardes comme avant) ; glisser à la verticale fait défiler la page ; bulle de la valeur au-dessus du doigt (texte de l'étiquette du curseur, ex. « 130 % »).
- Test hors projet `touch_scroll_test.gd` (vrais touchers simulés sur les Options) : 19 contrôles OK. Captures avant / après des curseurs vérifiées.

## 120. Version 2.8 : sensations (vibrations, secousses, impacts, fondus), frein doux, compteur juste contre un mur (12/12, version 2.8)
Demande de l'équipe (polish, point 2 « game feel ») : « c'est parti pour faire le 2 mais mets tout ça en option, certaines personnes pourraient ne pas aimer les vibrations etc. » Chaque effet a donc son interrupteur dans **Options → Jeu** (activé par défaut, sauf le frein doux).
- **`src/autoload/GameFeel.gd`** (nouvel autoload, après IceStyle) : n'écoute que des signaux, ne touche jamais à la physique.
  - **Vibrations** (`Settings.vibrations`) : téléphone (`Input.vibrate_handheld`, aussi dans le navigateur du téléphone) et manette (`Input.start_joy_vibration`, moteurs léger + fort). Gros atterrissage : 18 à 60 ms selon la force ; chute sur le dos 110 ms ; chute dans le vide 160 ms ; accroche du grappin 14 ms ; fin de course 30 ms, record : deux coups de 40 ms. Rallumer l'option fait une vibration d'essai. Android : permission `VIBRATE` ajoutée à l'export.
  - **Secousses de caméra** (`Settings.camera_shake`) : `AdaptiveCamera.add_shake()` ; niveau de secousse 0 à 1 qui retombe (2,2 / s), décalage 14 px d'écran × niveau² selon un bruit doux, ajouté à l'offset dans `_process` et retiré au début de `_physics_process` (le suivi et le regard en avant ne sont pas dérangés). Seulement les atterrissages à plus de 500 px/s vers le sol (jusqu'à 0,55) et les chutes sur le dos (0,45).
  - **Effets d'impact** (`Settings.impact_fx`) : Pinpouin se tasse (jusqu'à +16 % de large, −20 % de haut, autour des pattes) puis rebondit en 0,22 s ; petite gerbe de neige qui part des pattes, derrière lui (14 à 40 flocons, assez gros pour se voir dézoomé). Le tassement debout quand PUMP est tenu (1.50) ne change pas.
  - **Transitions entre les écrans** (`Settings.screen_transitions`) : sur `SceneTree.scene_changed`, l'image de l'ancien écran (encore dans la texture de la fenêtre) est posée par-dessus le nouveau et s'efface en 0,3 s (fondu enchaîné), même pendant la pause ou le ralenti du tuto ; ne bloque aucun clic. Rien en mode sans écran (bots).
- **`Player.hard_landing(normal_speed)`** (nouveau signal) : émis au vrai choc d'atterrissage (pattes, vitesse vers le sol > `landing_impact_min`), dans le bloc de l'amorti d'atterrissage ; la glisse ne change pas.
- **Frein doux à contresens** (`Settings.soft_reverse_brake`, coupé par défaut, `CanMoveState`) : flèche tenue à l'opposé du mouvement, freinage borné à 500 px/s² (frein d'origine ~1 400 px/s² à 1 800 px/s, relevé dans l'enquête « ralentissements »). Mesuré en 0,5 s à 1 800 px/s, en plus de l'air et de la glace (103 px/s) : origine −434 px/s, doux −208 px/s.
- **Compteur de vitesse** (`SpeedMeter`) : affiche la plus petite des deux, vitesse voulue (`_velocity`) et vitesse vraiment parcourue (`get_real_velocity`) ; bloqué contre un mur, il ne montre plus 836 px/s pour un Pinpouin immobile. Pas dans une luge-catapulte (elle déplace Pinpouin elle-même).
- Test hors projet `feel_test.gd` (NiceSlope, 22 s, sauts réguliers) : effets allumés = 9 gros atterrissages, 9 vibrations, secousse jusqu'à 0,44, tassement, 10 gerbes, retour à la taille normale ; tout coupé = 0 vibration, 0 secousse, 0 tassement, 0 gerbe ; frein : voir plus haut. `touch_scroll_test.gd` (2.7) : OK. check_all 169 fichiers, 0 échec. Captures (avec écran) : fondu menu → Options et gros atterrissage image par image vérifiés.
- **`export_presets.cfg`** (non versionné) refait après le changement de machine : mêmes réglages qu'avant (Windows en un seul .exe, Web sans threads, Android sans Gradle, ARM 32 + 64, API 24, plein écran immersif, permissions réseau) + `VIBRATE`.

## 121. Version 2.9 : mode sans fin bien plus varié (pics, boosts, catapultes, tunnels, grappin seul, cavernes), nouveaux bruitages, bord des îles (version 2.9)
Demande de l'équipe : « rendre le mode endless bien plus varié avec tous les nouveaux types de terrain (caverne, boost, traîneau qui nous propulse, zone à grappiner uniquement plus subtile) » et « des pics où l'on peut mourir dessus dans des cavernes ». Choix validés : les quatre éléments + propositions de level design, pics **partout** avec **réapparition**, arrivée **peu à peu**.
- **`src/levels/hazards/Spikes.gd`** (nouveau, `class_name Spikes`) : rangée de pics de glace dessinée en code (`_draw`, couleurs du style glace, aucun nouvel asset). Posée par sa base, pointes vers le haut (tournée de PI pour pendre d'un plafond). `Area2D` sans couche, masque 1 (Pinpouin). Touché → `die()` (réapparition habituelle au dernier point sûr) + voix « aïe ». **Mode enfant** : rebond de 650 px/s au lieu de la mort.
- **`EndlessGenerator.gd`**, 6 nouveaux types de tronçons, chacun introduit à son tour (`INTRO_AT`) : pics au 8ᵉ tronçon, boost au 11ᵉ, catapulte au 14ᵉ, tunnel au 17ᵉ, grappin seul au 20ᵉ, caverne au 23ᵉ. Un type tout juste arrivé revient plus souvent pendant 3 tronçons (poids 5, puis 2 ; caverne 1,5) ; jamais deux cavernes ni deux catapultes de suite.
  - **Pics** : 1 ou 2 rangées sur l'île, jamais dans la zone d'atterrissage (`_landing_margin()` : 2 600 px après un tronçon qui projette loin, 1 500 sinon), puis un saut.
  - **Boost** : 3 flèches de boost en fin d'île ; le trou est calculé avec la vraie physique (vitesse de sortie, pente du bord, gravité) → assez long pour mériter le boost, jamais impossible.
  - **Catapulte** : rail-traîneau (36°, 2 400 px/s) ; l'île d'arrivée couvre de l'atterrissage le plus court au plus long (simulation à gravité forte et faible).
  - **Tunnel** : un plafond parallèle à la pente, 340 px au-dessus du sol le plus haut, avec des rangées de pics qui pendent ; pas de décor ni de panneau « ! » sur le dessus du plafond (`sol.gd` : nouvelle option `show_warning`).
  - **Grappin seul** : un trou trop long pour être sauté, trois prises en escalier (la 2ᵉ haute, la 3ᵉ un peu plus loin) ; la plus subtile.
  - **Caverne** : une caverne du générateur de cavernes (1 entrée, 2 sorties, 3 colonnes) collée à l'île ; ses tubes sans prise reçoivent des pics (60 %) ; la chute mortelle tient compte de sa profondeur.
- **Bruitages** (choix de l'équipe sur la page d'écoute) : nouveau lot `assets/sfx_provisoire2/` (boost, combo, record, fin du bonus, réapparition, rotation, validation des menus, manual en boucle), lu avant l'ancien lot, qui reste (PUMP, grappin lâché, manual encaissé, vent, grande vitesse, ambiance : anciens). `tools/sons/gen_sfx_v2.py` les refabrique. Bouton principal (`PrimaryButton`) → « ui_ok », autres → « ui_clic ». Rotation en l'air : « rotation » espacé de 0,35 s.
- **`sol.gd`** : le bord des îles ne dépasse plus en petit trait droit sous les coins (la ligne part du vrai coin bas-gauche) ; remplissage et collision inchangés.
- Bot `endless_bot.gd`, tronçons forcés, politique grappin : pics 21/21, catapulte 20/20, caverne 12/12, tunnel 37/37, boost 47/51. Le bot rate aussi les anciens tronçons au grappin (grappin 1/15 déjà en v2.6) : il ne sait plus bien lâcher le grappin, ce n'est pas une régression du jeu ; le grappin seul est donc à valider à la main. check_all 170 fichiers, 0 échec.

## 122. Version 2.10 : tuto sans retour en arrière (copies des ateliers ratés, toboggan de secours), un seul tremplin par atelier (version 2.10)
Demande de l'équipe : « à chaque fois que le joueur loupe, on le fait revenir au début de la partie […] j'aimerais qu'à la place le joueur continue sans être respawn, en générant devant lui la partie qu'il vient de louper, en recollant bien les bouts. C'est assez frustrant. » Choix validés : chute dans le vide = **toboggan de secours sous les trous, remise en place juste avant le mur pour les falaises et la cheminée** ; **pas de démo du fantôme** après un échec (le ralenti + le geste dessiné suffisent) ; **chaque copie un peu plus facile** ; **un seul tremplin** par atelier.
- **`BateauGenerator.gd`** : la piste du tuto est posée **au fur et à mesure** (comme le Sans fin) : l'accueil et le 1er atelier au chargement, l'atelier suivant dès que l'atelier en cours est réussi (`build_workshop`), la course finale après le dernier (`build_final`).
  - Chaque morceau reprend **exactement le relief de l'ancienne piste** (même graine, même endroit du bruit : nouvelle option `noise_offset_x` de `sol.gd`, 0 partout ailleurs). Les morceaux qui se suivaient sur l'ancienne piste sont recollés sans raccord : un parcours sans échec redonne l'ancienne piste (la course finale aussi : même forme, même temps de l'or).
  - Ailleurs, un **raccord** (courbe de Hermite : même pente que le morceau d'avant au départ, même pente que le suivant à l'arrivée, aucune cassure) : 700 px entre deux ateliers, **1 800 px avant une copie** (une descente à ~7° qui rend l'élan).
  - **Copie facilitée** (`ease` 1, puis 2 au maximum) : tremplin +15 % de hauteur et +500 px pour atterrir par niveau, plafond du grappin 60 px plus bas, trou du balancier 200 px plus court et autre bord 60 px moins haut ; ralenti des invites 20 % plus fort par niveau. Panneau d'entrée « ATELIER 3 · TAIL / essai 2 ».
  - **Toboggan de secours** sous le trou du balancier (450 px sous le bord, pente 14°, passe sous l'autre bord) : il rattrape Pinpouin et l'emmène vers la copie. La limite de chute passe sous lui.
  - Le panneau « ! » de fin de sol n'apparaît plus que devant un vrai trou (`show_warning`).
  - La ligne d'arrivée est posée **dès le chargement** (hors de vue) puis déplacée au bout de la course finale : RaceManager regarde au départ s'il y a une arrivée (sinon le niveau passait en glisse libre, sans chrono).
  - Multijoueur (pas de coach) : toute la piste d'un coup, ateliers à la suite. `BateauGenerator.force_full` pour les outils.
- **`workshop_specs`** : TAIL, MANUAL, BEAK et FIGURES passent de 2 tremplins (12 000 px) à **un seul** (6 500 px).
- **`TutorialCoach.gd`** :
  - Quand décide-t-on qu'un essai est raté ? Ateliers à tremplin : 0,5 s après l'atterrissage du tremplin, s'il n'est pas réussi (sauf MANUAL posé sur les pattes : l'équilibre suit) ; balancier : tombé dans le trou (ou pendu sans élan : le grappin est lâché, le toboggan le rattrape) ; sinon : au bout de l'atelier. Un seul échec compté par essai.
  - En entrant dans la copie : « À toi ! » + « essai N », invites et ralenti depuis le début.
  - **Falaises et cheminée** : bloqué au pied d'un mur = remise en place juste avant CE mur (900 px avant le 1er, sur le palier 500 px avant le 2e de la grande falaise, 1 200 px avant la cheminée), invites de ce mur.
  - **Bogue corrigé (présent avant)** : bloqué au pied d'une falaise, Pinpouin n'était jamais vu « bloqué » (le bas de la paroi « montagne » est incliné et il y montait un peu ; et il rebondissait sans arrêt entre le sol et l'air) : ni nouvel essai, ni bouton « Passer », pour toujours. Détection jusqu'au haut de la paroi, et « n'a pas bougé de 30 px depuis 1,2 s ».
  - « Passer » pose ce qui manque (atelier suivant ou course finale) puis emmène Pinpouin.
- **Démos du fantôme** (`demos.json`, `TutoGhost.gd`) : chaque démo garde le point de départ de son atelier sur l'ancienne piste (`"o"`) et est **décalée** jusqu'à l'atelier posé (même forme) : pas besoin de les réenregistrer.
- Tests (bot `tuto_bot210.gd`, hors projet, qui passe un atelier après 5 échecs) : tuto complet jusqu'à l'arrivée (10,5 s, or) ; balancier raté exprès : 5 chutes rattrapées par le toboggan, **0 réapparition** ; mode enfant : arrivée ; piste entière d'un coup : 13 ateliers + course finale + arche. Le bot ne sait pas réussir TAIL, MANUAL, COMBO et le plafond (déjà le cas sur la 2.9 : ce n'est pas une régression) : ces ateliers ont servi à tester les copies (jusqu'à l'essai 6). check_all 170 fichiers, 0 échec.

## 123. Version 2.11 : retombée de profil sur les pattes (nouveaux dessins), équilibre debout plus dur, figures renommées (version 2.11)
Demande de l'équipe : retomber sur les pattes, de profil, à la place de l'ancienne arrivée sur la queue, avec de nouveaux dessins (poses validées sur planches, Lorem les redessinera), et « que la stabilité sur les pattes soit plus dure à garder que la stabilité sur ventre ». Choix validés : **Pinpouin vacille tout seul + le terrain et la vitesse amplifient** ; **perte vers l'avant = ventre, vers l'arrière = chute** ; **pas de récompense en plus**. Renommage : **TAIL → FEET RIDE, MANUAL → BACK FOOT, NOSE MANUAL → FRONT FOOT** (BEAK et Beak ride gardent leur nom ; points inchangés).
- **Dessins** : `sprites/pingouin/feet/` (15 images 80×80, même centre que les 64×64 du pingouin, 8 px de marge) : `feet_land_1-2`, `feet_ride_1-3`, `back_foot_lean`, `back_foot_1-3`, `back_foot_panic`, `front_foot_lean`, `front_foot_1-3`, `front_foot_panic`. **Provisoires** : Lorem peut les remplacer en gardant les mêmes noms de fichiers. Aucun ancien dessin supprimé (`glide_feet` reste, utilisé quand on quitte la pose debout).
- **`LandingStyle.gd`** :
  - `ensure_feet_anims()` ajoute ces animations au `SpriteFrames` du pingouin au démarrage (aussi visibles sur les fantômes et les joueurs en ligne, qui partagent le même `SpriteFrames`).
  - Le dessin suit l'inclinaison (`_feet_anim_for`) : < 8° FEET RIDE ; 8-22° « penché » ; 22-62° BACK FOOT / FRONT FOOT ; au-delà « panique ». Chaque dessin est déjà penché d'un certain angle (`FEET_ANIMS`) ; le sprite ne tourne que du reste. `feet_land` pendant 0,2 s à l'atterrissage.
  - **Équilibre debout** (zone FEET RIDE, |inclinaison| < 22°) : plus de redressement tout seul ; l'inclinaison grandit d'elle-même (`FEET_UNSTABLE_RATE` 0,6/s), plus une dérive lente qui change de sens (`FEET_DRIFT_DEG` 6°/s) ; les deux ×0,8 à ×1,4 selon la vitesse ; un changement de pente du sol penche Pinpouin (`FEET_TERRAIN_GAIN` 0,3 ; 0,6 au départ, trop dur au test). Dans les zones BACK FOOT / FRONT FOOT, le retour vers le milieu passe de 45 à 20°/s (`FEET_ZONE_RETURN_DEG`). Retombée bec très relevé : jusqu'à 12° de déséquilibre en arrière au départ.
  - **Mode enfant** et **Beak ride** : inchangés (pas de vacillement).
- **Renommage** : bandeaux (`TrickScore.gd`, `MANUAL_NAMES`), ateliers du tuto (`BateauGenerator.gd` : titres, panneaux, réussites), aide des touches (`KeyBindings.gd`). Le coach reconnaît les nouveaux libellés encaissés (« Back Foot 1.2 s ») et les anciens. Les noms internes (clés `tail`, `manual`, `nose`, signaux `feet`/`nose`) ne changent pas.
- Tests (scripts hors projet `feet_test.gd`, `feet_shots.gd`) : sans rien toucher, Pinpouin sort de la zone FEET RIDE en ~1,2 s, passe en FRONT FOOT puis finit sur le ventre (~4 s) ; un joueur qui corrige par petits coups tient jusqu'au décollage ; mode enfant stable ; captures : dessins bien posés sur la pente. Bot du tuto : FEET RIDE et BACK FOOT ratés comme avant (limite connue du bot depuis la 2.5), le reste passe. check_all 170 fichiers, 0 échec.

## 124. Version 2.12 : menu pause sans « Sûr ? Touche encore », trop lent = retour à l'idle (version 2.12)
Demandes de l'équipe : « Enlève le "Sûr ? Touche encore" sur les boutons » ; « Si on a une vitesse trop faible je ne veux pas qu'on puisse faire de figure back feet et front feet mais retourne à un état qui est l'idle. » Choix validés : **seuil 200 px/s** ; points déjà gagnés **encaissés** ; **FEET RIDE et Beak ride aussi** ; le « Sûr ? » du bouton Supprimer de Mes niveaux est **gardé** (effacement définitif).
- **`MenuPause.gd`** : Recommencer, Choisir un niveau (Quitter la course en multi) et Menu principal agissent **dès le 1er toucher** (`NEED_CONFIRM` = false ; l'ancien code à deux touchers reste, réactivable). La sortie du salon en multi (`before_confirm`) est toujours appelée. Mode enfant : la pause reste ouverte par un appui long.
- **`LandingStyle.gd`** (en-tête « IDLE LENT 2.12 ») : debout au sol (FEET RIDE, BACK FOOT, FRONT FOOT, Beak ride), si la vitesse reste sous **200 px/s** (`FEET_MIN_SPEED`) pendant **0,3 s** (`FEET_SLOW_TIME`, pour ne pas couper une figure au demi-tour d'un half-pipe), la figure se termine **avec ses points** (« ok », comme un redressement), l'inclinaison revient à 0 et Pinpouin quitte la posture debout (il ne redevient debout qu'au prochain atterrissage). Tant qu'il reste lent sans toucher Avancer / Reculer / PUMP, l'animation **idle** est jouée ; ensuite l'état au sol reprend son animation.
- Tests : BACK FOOT tenu puis freinage → « fin (manual, ok) après 1,50 s », idle ; passage de 0,15 s à 50 px/s puis élan rendu → la figure continue ; un toucher sur Recommencer relance le niveau. check_all 170 fichiers, 0 échec.

## 125. Version 2.13 : décors bien plantés dans la neige, Beak ride « en équilibre sur le bec » (version 2.13)
Demandes de l'équipe (capture de Flat and fun) : « les igloo et colisée sont mal placés, ils doivent être placés un peu plus enfoncés dans la neige » ; « l'animation du beak ride n'est pas bonne, c'est celle de feet ride qui est jouée. Je veux qu'il reste sur le beak lorsqu'il beak ride. » Pose choisie : **en équilibre sur le bec** (tête en bas, pattes en l'air), plusieurs dessins selon l'inclinaison, validée en images (« C'est parfait on fait ça en jeu »).
- **`IceStyle.gd` (`_snap_decoration`)** : avant, le décor était posé sur la surface la PLUS HAUTE trouvée sous lui (3 mesures) : sur une pente, tout le côté aval flottait (jusqu'à ~40 px). Maintenant 7 mesures sur la largeur du pied ; à chacune, le bas du décor à cet endroit (bord du bas de ses images, penché si le décor est tourné) est comparé à la surface, et le décor descend juste assez pour être enfoncé d'au moins `deco_sink` partout (**14 px**, avant 10).
- **Tas de neige au pied** (`_add_snow_mound`) : couché le long de la pente (avant : toujours à plat, il dépassait en l'air côté aval) ; **correctif** : ses points en double empêchaient son remplissage blanc de se dessiner (on ne voyait que son contour bleu, en trait qui flottait) ; maintenant qu'il se voit, il est plus bas (4 à 8 px) et sans contour (le trait barrait le bas de l'igloo). Vérifié en captures sur Flat and fun, Nice Slope et Corridor.
- **Beak ride** : 7 nouveaux dessins dans `sprites/pingouin/feet/` (brouillons de Claude, Lorem peut les remplacer avec les mêmes noms) : `beak_land_1-2` (le bec touche, il monte dessus, 0,2 s à l'atterrissage BEAK), `beak_lean` (moins de 33°), `beak_ride_1-3` (boucle d'équilibre, 33 à 54°), `beak_panic` (au-delà). Bout du bec sur la même ligne de sol que les pattes des autres dessins. `LandingStyle.gd` : `_beak_anim_for()`, entrées « beak_* » de `FEET_ANIMS` (le sprite ne tourne que de l'écart avec l'inclinaison du dessin). Avant (depuis la 2.11) : le vieux dessin debout penché de 38°, qui ressemblait au FEET RIDE. Règles du Beak ride inchangées (équilibre, turbo, points). Outil hors projet : `/tmp/anim2/beak.py`, `export_beak.py`.
- Tests : captures en jeu à 30°, 42° et 58° (beak_lean, beak_ride, beak_panic, bec posé sur la pente). check_all 170 fichiers, 0 échec.

## 126. Version 2.14 : vrille centrée, Boule retirée des figures, chute physique, animation retravaillée (version 2.14)
Demandes de l'équipe, après les GIF des figures : « recentrer boule, étoile ninja et carpe lors d'une vrille, le centre de l'image doit toujours être le centre de rotation » ; « comme la chute est la même que la figure boule, je ne veux plus que boule soit une figure ; pour la chute recalibre au centre et code la physique d'une chute » ; « fais attention que le bec soit cohérent avant / après la chute ou une figure » ; puis « retravaille les positions comme un véritable professionnel de l'animation » : 8 changements proposés, maquettes GIF validées avant d'être codés (tous les choix « recommandés »).
- **Vrille centrée** (`TrixState.gd`) : la vrille fait tourner le pingouin autour de son origine alors que le dessin est affiché 15 px plus haut : la figure tournait en orbite. Maintenant le dessin de la figure est recalé à chaque image : le centre de sa zone dessinée (pixels non transparents, image par image) est l'axe de rotation, posé au centre du dessin de vol au lancement (« centre du corps »). Aussi la 1re image (appliquée tout de suite, `advance(0)`) et la dernière (le dessin reste centré tant qu'il est affiché).
- **Boule retirée des figures** (`TrixState`, `Settings.TRICKS`) : figures au hasard : Toupie, Étoile ninja, Carpe. Le dessin `trick_boule` reste (roulade de chute). Démo fantôme de l'atelier COMBO : Étoile ninja à la place de la Boule (`demos.json`).
- **Chute physique** (`CrashState.gd`, en-tête « CHUTE PHYSIQUE 2.14 ») : boule centrée sur son dessin, posée sur la neige (rayon mesuré sur le dessin), **roulement sans glissement** (ω = v / R), choc avec la vitesse d'avant le contact (`Player.pre_move_velocity`) : 85 % de la vitesse le long de la pente gardée (avant ~40 %), vitesse dans le sol absorbée avec un **petit rebond** (restitution 0,3 au-delà de 250 px/s), **frottement** constant 1 600 px/s², roulade tant qu'elle roule (0,35 à 1,3 s) puis assis étourdi. Au choc, Pinpouin est à l'envers : la pente mémorisée remplace ses capteurs (qui regardent le ciel). La boule démarre tournée pour que la marque orange de son bec soit du côté où était le bec. Réglages : `ROLL_DECEL`, `ROLL_KEEP`, `BOUNCE_E`, `ROLL_MAX_TIME`.
- **Animation retravaillée** (en-tête « ANIMATION 2.14 » de `Player.gd`) : un 2e dessin libre (`fx_sprite`, hors AnimationPlayer) remplace le dessin normal pendant les transitions :
  1. **entrée en figure** : 2 images d'anticipation (il se ramasse : `tuck_1`, `tuck_2`), tournées pour que le bec aille de la direction du vol vers celle de la figure ; la figure démarre normalement (mêmes durées, mêmes points) ;
  2. **figure centrée sur le corps** (plus accrochée par le bec) ;
  3. **sortie** : pose de récupération (`wiggle1`, dessin d'origine, puis vol étiré `recover_2`), bec qui revient vers la direction du vol (`InAirState`) ;
  4. **choc de la chute** : écrasé à plat sur le dos (`impact_1`, `impact_2`) avant la boule ;
  5. **fin de la chute** : il se déroule (`unroll_1`, `unroll_2`) avant de s'asseoir, nuage plus léger ;
  6. **vrille** : 2 traînées légères (2 et 4 images de retard, 35 % et 18 %) au-delà de 5 rad/s, rotation inchangée ;
  7. **Toupie redessinée** : tourne debout, nageoires tendues (face, 3/4, profil, dos noir…), 8 dessins `toupie_1-8`, 2 tours pendant la figure (branchés au démarrage sur la figure `trick_spin`, les anciens dessins « spin » restent) ;
  8. **vol** : les deux nageoires battent ensemble (boucle de 2 images `fly_flap_2-3`, ajoutées au dessin « fly »), 5 à 12 battements/s selon la vitesse.
  Images dans `sprites/pingouin/anim214/`, faites uniquement à partir des dessins d'origine (brouillons pour Lorem, mêmes noms à garder). Outils hors projet : `/tmp/anim2/make214.py`, `mock214.py`.
- Tests : films en jeu de chaque figure (avec / sans vrille), de la chute (Nice Slope, descente) et du vol (zoom ×4) ; suivi du bec image par image ; tuto au bot (CHUTE et FIGURES réussis, pas d'erreur). check_all 170 fichiers, 0 échec.

## 127. Version 2.15 : traînées seulement à grande vitesse, Toupie d'origine, pattes du Beak ride, PUMP sans effet en montée (version 2.15)
Retours de l'équipe sur les GIF de la 2.14 : « enlève les traînées mais rajoute des traînées uniquement quand Pinpouin va très vite, proche de la vitesse maximum » ; « la toupie remets-la comme au tout début, c'est bien mieux » ; « les pattes de Pinpouin lorsqu'il fait un beak ride sont trop longues : même taille que feet ride et même forme ». Puis : « que le pump n'accélère plus en montée s'il n'a pas le grappin ; en revanche si on est grappiné on peut encore l'utiliser ». Choix validés : **dès 5° de montée** ; au grappin, **crochet devant ou au-dessus** ; jamais coincé : **avancer suffit** (la marche remonte) ; retours : **bouton PUMP grisé**, **petit son vide**, **médailles remesurées**.
- **Traînées** (`Player.gd`, `_update_fx_and_trails`) : plus de traînées de vrille. 2 copies du dessin, accrochées DERRIÈRE le sprite (sens inverse de la vitesse, 16 et 32 px), seulement à partir de **130 km/h** (`TRAIL_MIN_KMH`, 55 px = 1 m), pleine intensité à **160 km/h** (`TRAIL_FULL_KMH`). Une 1re version (positions passées) laissait les traînées 100 à 200 px derrière : remplacée.
- **Toupie** : retour aux dessins d'origine « spin » (le branchement des `toupie_1-8` est désactivé ; les images restent dans `anim214/`).
- **Beak ride** : les 7 dessins `feet/beak_*` refaits avec les pattes du FEET RIDE (même forme, même taille, sans jambe), collées aux chevilles et tournées avec le corps.
- **PUMP en montée** (en-tête « PUMP MONTÉE 2.15 » de `Player.gd`) : `pump_blocked_uphill()` : au sol, pente ≥ 5° (`PUMP_UPHILL_DEG`) qu'il est en train de monter (sens de sa vitesse le long du sol, ou de son regard s'il est presque arrêté) → `apply_pump_accel` et `apply_pump_impulse` ne font rien, sauf si le grappin tient avec le crochet devant (sens de la montée) ou au-dessus. `pump_blocked()` = mur (règle 1.54 gardée : au-delà de 75°, crochet au-dessus exigé) ou montée. En l'air, le PUMP ne change pas. Petit son « vide » (`pump` grave et très bas) quand on appuie pour rien. `TouchControls.gd` : bouton PUMP grisé (`_pump_useless()`) dans ce cas.
- **Médailles** : medal_bot (qui ne pompe que dans les descentes) avant / après : Flat 69,35 → 69,47 s, Corridor 68,47 → 68,82, Nice Slope 45,05 → 45,05, Spaghetti (graines différentes) 34,85 → 31,78 : la règle ne change pas les temps, **ors gardés**. Le bot restait pendu au grappin sous le dernier poisson avant l'arrivée (déjà en 2.14) : il lâche maintenant après 1 s immobile (outil hors projet). Bateau et Catapultes ont leurs propres bots.
- Tests : half-pipe, PUMP tenu, montées au sol : 68 images, toutes bloquées ; crochet au-dessus → débloqué sur toutes ; marche depuis l'arrêt : il avance ; descente de Nice Slope : PUMP normal (1 673 → 2 073 px/s). check_all 170 fichiers, 0 échec.

## 128. Version 2.16 : le pilote automatique du mode enfant sait grimper au grappin (version 2.16)
Demande de l'équipe : « peux-tu tenter d'apprendre au bot ce qu'il ne sait pas faire que tu as remarqué depuis le début ; et améliore le bot du mode enfant ». Le pilote 2.0 ne savait que se balancer au-dessus des trous : dans L'Œuf et les cavernes du Gruyère, il restait coincé et sautait des passages (course sans record).
- **Escalade au grappin** (`KidAssist.gd`, en-tête « ESCALADE ») : là où le niveau ne donne pas de sens et que le repère suivant de la caméra (`focus_point`) est au-dessus, ou coincé au sol depuis 1,2 s (mesuré au déplacement, pas à la vitesse qui tremble contre un mur) avec une prise visible au-dessus : il vise la prise la plus utile, s'accroche, tire ; arrivé à moins de 200 px sous la prise, il passe à la suivante, ou se balance vers le côté où il y a du sol et lâche au-dessus ; prise cachée par un mur : il recule ; rien à portée : il va vers le repère suivant.
- **Prises** : blocs « poisson » + boules de glace et œufs, trouvés par le nouveau groupe `grapple_hold` (posé par `EggGenerator`, `CaveGenerator`, `GruyereGenerator` (petites prises, et un repère au centre des œufs), `BateauGenerator`).
- **Grappin au-dessus des trous** : prise au-dessus préférée (balancier) ; lâché dès que le vol libre simulé retombe sur un sol au-delà de la prise (sauf pendant le bonus du half-pipe, où l'ancienne règle reste : sinon il passait par-dessus la paroi) ; s'accroche aussi par anticipation quand le vol en cours finit 1 500 px plus bas (bout du pont de L'Œuf) ; en vraie détresse sans prise, il vise un plafond.
- **L'Œuf** (`EggGenerator.gd`) : sur la marche et sur tout le chemin de gauche, le sens est « grimpe » (avant : « vers la gauche », il poussait contre la paroi) ; avancement corrigé dans le zigzag (on descend) et sur le pont (on va à droite) : le pilote, qui avançait bien, y était déclaré coincé et envoyé au point de passage suivant. Là où l'on grimpe, il a 15 s (comme un enfant) avant d'être aidé, au lieu de 6.
- **Record** : une course n'est plus déclarée « raccourcie » quand l'aide n'a rien sauté (au dernier point de passage).
- Mesures (pilote seul, du départ à l'arrivée, mode Score) : **L'Œuf 120,8 s sans passage sauté** (avant : 56,5 s en sautant 4 passages, 10 aides) — entre l'argent (132,5) et l'or (106) ; **Gruyère 116 à 122 s sans passage sauté** (avant : 127 s, 2 sautés) ; Gruyère surprise (tiré au hasard) : 3 aides sur 3 courses (avant : 6) ; Flat, Corridor, Catapultes, Spaghetti identiques ; Nice Slope 40,2 → 44,7 s (toujours sous l'argent).
- **Bots hors projet** (`/home/claude/tools`, pas dans le jeu) : bot des médailles en mode Score (il courait en Chill jusqu'au half-pipe), sans luge touchée pendant les catapultes (Catapultes : 42,6 s, or 43,5), plongeon sous le toit, lâcher au bon moment, ne s'accroche qu'aux prises au-dessus ; nouveau bot du tuto (`tuto_bot215.gd`) : vise l'angle d'atterrissage (FEET RIDE, BEAK, atterrissages propres), BACK FOOT par petits coups, figure puis vrille (COMBO), plafond du GRAPPIN, escalade (FALAISE, GRANDE FALAISE, CHEMINÉE) : **les 13 ateliers réussis, aucun passé** (avant : 7 passés).
- Trouvés en route, en attente de l'équipe : départ de « Hook you fool ! » (pompé, le tremplin envoie Pinpouin sur le toit, où les prises sont hors de portée) ; ors de Flat, Corridor et Nice Slope 3 à 5 s plus faciles que le bot.
- Tests : check_all 170 fichiers, 0 échec ; tuto au bot (13/13) ; pilote sur 8 courses.

## 129. Version 2.17 : menus à la manette, grappin ×2 sur R1, cavernes accrochables, visée du grappin, vignettes « profil + gros plan » (version 2.17)
Demandes de l'équipe : « configure les touches pour le menu pour une manette (pause, validation des menus…) » ; « le grappin part plus vite » ; « une flèche légère avec un arc de cercle autour de Pinpouin qui montre la direction du grappin, qu'on peut enlever ou changer dans les options » ; « grappin sur R1 » ; « dans les cavernes pouvoir grappiner le sol ». Puis (13/12) : vignettes en **profil complet**, avec un **fondu vers un gros plan qui défile et boucle** au survol ; flèche « retravaillée comme un UI designer, transparente, seulement quand on vise au joystick, réglable ». Choix validés : vitesse **× 2** ; styles **Flèche + arc (défaut), Pointillés, Petit viseur, Aucune** ; **L1 = tirer** ; cavernes : **tout, partout**.
- **Menus à la manette** (`Settings._setup_pad_menus()`, appelé au démarrage) : A ajouté à `ui_accept` (valider), B à `ui_cancel` (retour), nouvelle action `pause` = Échap + Start. `MenuPause.gd` : Start met/enlève la pause ; B ne fait que REPRENDRE (en course, B reste le PUMP). `TutorialCoach.gd` : passer la démo répond à `pause` (plus à `ui_cancel`, donc plus au B du PUMP). Croix / stick gauche : navigation de Godot (déjà là).
- **Boutons** (`project.godot`) : grappin **R1** (bouton 10, + X gardé), tirer **L1** (bouton 9, + Y gardé). Noms affichés dans le tuto : « L1 », « R1 » (`TutorialSign.gd`).
- **Grappin 2 fois plus rapide** (`Chain.gd`) : `SPEED` 50 → 100 px par image physique (6 000 px/s), même portée (1 200).
- **Cavernes** (`CaveGenerator.gd`) : `CAVE_ROCK_HOOKABLE = true` : sol, murs et plafonds de toutes les cavernes retiennent le crochet (la roche n'est plus dans `no_hook` ; à `false`, retour à la règle 1.63).
- **Visée du grappin** (nouveau `src/actors/AimIndicator.gd`, créé par `Player._ready()`) : arc fin dont les bouts s'effacent + chevron « › », translucides, avec un fin halo bleu nuit pour rester lisibles sur la neige ; ou pointillés jusqu'à la portée max ; ou petit viseur au point d'impact (jaune = ça tiendra, gris barré = surface sans prise) ; ou rien. Direction = exactement celle du lancer (`_get_aim_direction()`, ou avant + haut par défaut). Par défaut il n'apparaît **que quand on vise au joystick** (stick droit, ou glissé du bouton GRAPPIN tactile), en fondu, et s'efface 0,45 s après qu'on a lâché. Caché pendant un lancer, accroché, en luge, à la réapparition, et pour le pilote automatique. Taille constante à l'écran (÷ zoom). Options → Affichage : **Visée du grappin** (Flèche / Pointillés / Viseur / Aucune), **Au joystick / Toujours**, **Discrète / Normale / Bien visible** (`Settings.aim_indicator`, `aim_indicator_show`, `aim_indicator_opacity`).
- **Vignettes des niveaux** : `Menu21.thumb()` prend d'abord `sprites/ui/vignettes/plans/<Niveau>.png` (plan **profil complet**, style A choisi par l'équipe), montré en entier (nouveau réglage `contain` de `carte.gdshader` : départ et arrivée jamais rognés). Les anciennes vignettes restent (fond du menu principal, Infini). Au survol ou au focus (après 0,35 s, pour ne pas clignoter quand on parcourt la grille au stick), **fondu (0,45 s) vers un gros plan** (`src/ui/menu21/PlanCloseUp.gd`, petite fenêtre de rendu créée seulement pour la carte survolée) qui suit à mi-vitesse le **vrai trajet de Pinpouin** joué par le pilote automatique, avec un petit Pinpouin ; au bout, fondu au noir et **retour au début**. Données : `sprites/ui/vignettes/plans/<Niveau>.json` (contours simplifiés, prises, boosts, drapeaux, trajet ; 1 à 82 Ko), faites hors du jeu (`/home/claude/tools/plans_export.py`, trajets par `pilot_path.gd`). 13 niveaux (pas Infini).
- Tests : check_all 172 fichiers, 0 échec ; boutons simulés (A, B, Start, L1, R1, X, Y) : bonnes actions, Start → pause, B → reprise ; pilote sur 13 niveaux avec le grappin ×2 et les cavernes accrochables : tout fini sans passage sauté (Gruyère 127,6 s, Gruyère surprise 121,8 à 137,1, L'Œuf 110,5 au lieu de 120,8, **Hook you fool ! 108,6 s, fini**), Flat, Corridor, Catapultes inchangés ; captures des 3 styles de visée, du mode « au joystick » (caché sans stick) ; captures du hub Solo et de la grille (profil → gros plan) ; rebouclage du gros plan testé.

## 130. Version 2.18 : vignettes aux vraies couleurs avec repères, transparence de la visée au curseur, tuto toujours en Chill, passer le bonus (version 2.18)
Demandes de l'équipe (13/12) : « rajoute plus de détails aux miniatures des niveaux » ; « configurer la transparence de la flèche » ; « le tuto ne peut pas avoir de score » ; « quitter quand on est proche des arches en appuyant sur une touche ». Choix validés : **vraies couleurs du jeu + repères de jeu** ; **curseur de 10 à 100 %** ; **tuto toujours en Chill** ; **passer le bonus avec Entrée / Back**.
- **Vignettes** : plans « profil complet » refaits aux couleurs du jeu (ciel clair, glace bleue avec neige et fin contour foncé, roche des cavernes = `CaveGenerator.ROCK_COLOR` / `RIM_COLOR`) avec les **repères** : prises en blocs de glace (losanges), œufs, boosts (chevrons jaunes), traîneaux-catapultes (luges rouges), arche (orange), drapeaux de départ et d'arrivée. Le gros plan au survol (`PlanCloseUp.gd`) suit la même palette ; fichiers `.json` au format 2 (sorte de chaque forme : glace / caverne / plafond, catapultes, arches ; l'ancien format reste lu). Outils hors projet : `plan_dump.gd` (repère les formes des cavernes), `plans_export.py` réécrit (l'ancien : `plans_export_217.py`).
- **Visée du grappin** : l'opacité se règle au **curseur, de 10 à 100 %** (Options → Affichage, « Opacité de la visée : 75 % »), avec un **aperçu** de la flèche à côté, sur un bout de ciel et de neige ; appliquée tout de suite, enregistrée au relâchement (ou en quittant le curseur au clavier / à la manette). Remplace les 3 choix de la 2.17 (`Settings.aim_indicator_opacity`, 0,1 à 1).
- **Tuto toujours en Chill** (`Settings.is_chill()` + nouveau `is_tutorial_scene()`) : dans `LevelBateau`, ni chrono, ni points, ni médaille, ni record, ni fantôme, quel que soit le mode choisi (le choix du joueur n'est pas modifié) ; plus de médaille sur la carte Tutoriel en Score ; bulle « C'est parti ! » et panneau « COURSE FINALE ▶ » sans parler de chrono ; « Ninja diplômé ! » à l'arrivée comme avant.
- **Passer le bonus** (`RaceManager.skip_bonus()`, nouvelle action `skip_bonus` créée par `Settings._setup_pad_menus()`) : après l'arche, pendant les 30 s de figures bonus, **Entrée** (clavier, aussi celle du pavé numérique), **Back / Select** (manette) ou le bouton **« Résultats ▶ »** du bandeau (souris, doigt ; il affiche la touche de l'appareil) terminent le bonus : une figure en l'air compte, score calculé, carte de résultat. Le temps et le record, fixés à l'arche, ne changent pas. Le bouton ne prend pas le focus (A / Espace restent des sauts).
- Tests : check_all 172 fichiers, 0 échec ; tuto lancé en mode Score : Chill (pas de score), puis Flat : Score ; Entrée et Back pendant le bonus de Flat : carte de résultat tout de suite (28,5 s de bonus restantes) ; captures de la grille (profils), des gros plans (Gruyère, Catapultes), des Options (curseur + aperçu) et du bandeau du bonus (clavier / manette) ; rebouclage du gros plan.
- Remarque : le bot expert du tuto (hors projet) rate maintenant la CHEMINÉE (12 ateliers sur 13) : avec le grappin ×2 de la 2.17, son accroche réglée sur l'ancien temps lance le balancier trop tôt contre la paroi (avec l'ancienne vitesse : 13 sur 13). Le bot « débutant » qui ne suit que les invites fait pareil aux deux vitesses (cheminée ratée dans les deux cas) : pas de signe d'un tuto plus dur pour un joueur, à vérifier en jouant.

## 131. Version 2.19 : vignettes réalistes, vraie course en vidéo au survol, menu Solo « aperçu plein écran » (version 2.19)
Demandes de l'équipe (13/12) : « remets les icônes de niveau avec le fond, comme avant en réaliste » ; « quand le joueur sélectionne ou passe sa souris, un vrai Pinpouin qui montre le niveau, par exemple avec un bot de l'or » ; écran Solo « avec des boutons, plutôt comme le menu de démarrage », maquettes en images avant le code. Choix validés sur les maquettes : **disposition D (aperçu plein écran + rangée de boutons)**, **démo animée**, **vidéos enregistrées**, **meilleurs moments**.
- **Vignettes** : retour aux captures réalistes (`Menu21.thumb()` ne prend plus les plans « profil complet » des 2.17-2.18, gardés dans `sprites/ui/vignettes/plans/`, non utilisés ; `PlanCloseUp.gd` reste dans le projet, non utilisé).
- **Vraie course au survol** (`LevelCard.gd`, « [DÉMO 2.19] ») : au survol ou au focus (après 0,35 s), la carte **grossit de 5 %** et passe en fondu (0,45 s) à une **vidéo de la vraie course**, en boucle, avec une fine **barre de progression** en bas ; retour à la vignette en partant. Vidéos : `sprites/ui/demos/<Niveau>.ogv` (Theora, lu sur PC, navigateur et Android ; 512 × 288, 24 images/s, ~12 s, 0,4 à 1,3 Mo ; muettes). Rien ne tourne hors survol (le lecteur est créé puis libéré). Correctif au passage : la carte quittée gardait sa vidéo (le signal « focus perdu » arrivait alors que la carte se croyait encore sélectionnée : vérification une image plus tard).
- **Enregistrement** (outils hors projet) : `record_bot.gd` (bot des médailles, au rythme de l'or : Flat 57,3 s, Corridor 56,5 s, Nice Slope 34,2 s, Spaghetti 36,5 s, Catapultes 45,7 s) et `record_pilot.gd` (pilote automatique : Hook you fool, L'Œuf, Gruyère, Gruyère surprise, 704, 917, Half-pipe), filmés par Godot (`--write-movie`, 30 images/s, image par image), interface cachée, caméra plus serrée (zoom libre ×2) et sans le décalage « tactile » ; `demo_montage.py` choisit les **meilleurs moments** dans le journal de chaque course (grappin, vols rapides, vitesse, en évitant les réapparitions) + l'arrivée sous l'arche, et les enchaîne en fondu. Sans fin : pas de vidéo (la caméra ne suit pas Pinpouin dans ce mode pendant l'enregistrement), vignette fixe.
- **Menu Solo, disposition D** (`LevelSelectionScreen._build_hub`, « [SOLO 2.19] ») : rangée de 4 boutons en bas (▶ NIVEAUX en jaune, ★ TUTORIEL, ∞ GLISSE LIBRE / DÉFIS FIGURES, ✎ CUSTOM), au-dessus le nom du mode en grand et une ligne d'infos (« Commence ici ! » tant que le tuto n'est pas fini ; en Score : nombre de niveaux en or) ; en fond plein écran, la **démo animée du mode survolé ou sélectionné** (`hub_niveaux`, `hub_tutoriel`, `hub_libre`, `hub_custom` : 854 × 480), fondu enchaîné de 0,35 s, recadrée pour couvrir l'écran, dégradé sombre en haut et en bas pour la lisibilité ; sans vidéo, la vignette réaliste du mode. Mêmes actions qu'avant ; bascule CHILL / SCORE et Retour inchangés.
- Poids : 16 vidéos, 15 Mo en tout (APK, Windows et Web d'autant plus lourds).
- Tests : check_all 172 fichiers, 0 échec ; captures du menu Solo sur chaque bouton, de la grille avec une carte sélectionnée (une seule vidéo joue à la fois) ; vidéos présentes dans les exports (navigateur compris).

## 132. Version 2.20 : relecture de tous les textes du jeu (scénariste, narrative designer, UX writer) (version 2.20)
Demande de l'équipe (18/12) : « reprends tous les textes de Pinpouin comme un vrai scénariste, narrative designer et UX writer ; pose-moi des questions pour chaque changement ». Inventaire d'environ 1 500 textes ; règles d'écriture choisies par l'équipe, puis 83 propositions validées une par une dans une feuille partagée (« Pinpouin — relecture des textes », colonnes Ta décision / Ta version / Dans le jeu). Chaque ligne modifiée porte le commentaire `[TEXTES 2.20]` avec le texte d'avant.
- **Charte** (document du projet `claude/charte-ecriture.md`) : Pinpouin est l'élève joué par le joueur ; **« Le Maître »** (sans nom) enseigne, sage, laconique, un peu pince-sans-rire ; prémisse légère : Pinpouin veut devenir ninja des glaces ; gestes et figures en anglais (PUMP, FEET RIDE, BEAK…), tout le reste en français ; enfants dès 7-8 ans (6 mots au plus par phrase en jeu) ; tutoiement ; boutons à l'infinitif, consignes à l'impératif ; un message d'erreur dit quoi faire.
- **Tuto** : la bulle est signée LE MAÎTRE (choix 1.55b remplacé) ; accueil « Alors, Pinpouin. Tu veux devenir ninja des glaces ? » ; « Tiens ▶ pour avancer. » ; course finale « C'est parti ! Montre-moi ce que tu as appris. » (plus de NOSE ni de chrono) ; bravos du Maître (« Bien. », « Propre. », « Hm. Joli. »…) ; versions de l'équipe : « Essaie encore, jeune Pinpouin ! » (+ « Finis la figure » dessous), « La gravité gagne toujours. » (LA CHUTE), « Prends ton envol ! » (SAUT), « Reste appuyé pour rester accroché » (GRAPPIN), « Aucun sommet n'est hors de portée : grimpe ! » (CHEMINÉE) ; FEET RIDE / BEAK : « Retombe sur les pattes / sur le bec ».
- **Grands mots qui tiennent à l'écran** (`GestureArt.fit_size()`, `TutoStage._draw_big` / `_draw_burst`) : un grand mot plus long que 90 % de la largeur est écrit plus petit (avant : coupé hors de l'écran à 78 px), et l'éclat au-dessus de Pinpouin garde sa phrase entière à l'écran.
- **Course** : carte d'aide (celle qui s'affiche : `RaceManager` `card["right"]`, le texte `text` n'est qu'un mémo) : « Figures, vrilles, BEAK, combos », « Une chute fait perdre le saut », « Petit trou : saute / Grand trou : grappin, / puis lâche en montant », « Elle ne compte que si tu atterris bien » ; titre « CHILL » (au lieu de « GLISSE TRANQUILLE ») ; score des figures « BEAK ! » au lieu de « NOSE ! » (le nom interne `"Nose"` reste, lu par le tuto) ; arrivée « ARRIVÉ ! » / « Le half-pipe est à toi. » ; résultats « Pas de médaille. Bronze en … », « Ton meilleur : … » ; « Sûr ? Appuie encore » partout ; tactile : « BALANCE » au grappin (au lieu de « PENCHE »), « glisse loin : TIRER ».
- **Erreurs** : les 6 messages d'un fantôme collé abîmé deviennent « Ce fantôme ne marche pas. Demande à ton ami de le recopier. » (`RaceManager._ghost_broken`), les 13 d'un code de niveau « Ce code ne marche pas. Demande à ton ami de le recopier en entier. » (`DrawnLevel._code_broken`) ; le détail technique part dans le journal.
- **Menus, options, multi** : « Niveaux des joueurs » / « ✎ CRÉATIONS » (au lieu de custom) ; « Le plus de points en un temps donné » ; options du mode enfant, du pilote et de la vitesse raccourcies ; « Remettre les touches d'origine » ; messages du multi qui disent quoi faire ; crédits « Un jeu de l'équipe » ; texte provisoire « todo bolo » vidé (nœud caché).
- **Éditeur** : aides des outils Dessiner et Sélection plus courtes ; « Luge-catapulte » (au lieu de traîneau), « Œuf à grappin », « Variante » (au lieu de « graine ») ; « ✔ Niveau validé en … ! Or du niveau : … » (l'or peut rester un meilleur temps d'avant : les deux valeurs restent) ; mur « trop raide pour être monté en glissant ».
- **Typographie** (tous les textes affichés, hors journal) : espace fine insécable avant ! ? : ; et dans « », « … » au lieu de « ... » (glyphes présents dans DejaVu ; Roboto passe par la police de secours DejaVu).
- **Pas encore dans le jeu** (choix de l'équipe : avec le tuto court et le dojo) : « ★ DOJO », « 2 ateliers avec le Maître », leçons Balancier / Grimper, ceinture noire « Ninja diplômé ! », « Prêt à glisser ! » à la fin du tuto, nouvelle option de ralenti. Non retenus : accroche sous le logo, phrases d'ambiance sous les cartes.
- Tests : check_all 172 fichiers, 0 échec ; captures du grand mot « Essaie encore, jeune Pinpouin ! » et de l'éclat « La gravité gagne toujours. » (tiennent dans l'écran en 1280 × 720).

## 133. Version 2.21 : dojo, étape 1 — le tuto devient l'entrée du dojo, aide « texte seul », grille par gestes (version 2.21)
Décisions de l'équipe (18/12, sur la maquette « 6-dojo-niveaux-par-ceinture ») : le tuto fait partie du dojo (l'ENTRÉE : glisser, PUMP, saut) ; chaque ceinture sera un niveau d'entraînement (Blanche grappin, Jaune figure puis vrille, Orange combo, Verte feet ride / beak, Bleue back foot, Noire beak ride / plongeon) ; « dans le tuto, on ne montre au joueur ce qu'il doit faire que s'il échoue, juste avec les textes » ; grille classée par gestes. Cette version fait l'étape 1 ; l'écran du dojo et les ceintures viennent ensuite.
- **Entrée du dojo = tuto court** (`BateauGenerator.ENTRY_KEYS`, `workshop_keys`, `active_specs()`) : accueil (avancer) + PUMP + SAUT + **LE PETIT TROU** (nouvel atelier `gap` : trou de 420 px à franchir d'un saut, toboggan de secours dessous ; copies facilitées 380 puis 340 px ; réussi = posé de l'autre côté), puis la course finale. Les 11 autres ateliers restent dans `workshop_specs` (rien supprimé) pour les ceintures. Nouvel atelier **LA BOSSE** (`bump`, `_add_bump()`) codé mais pas utilisé : mesuré au bot, Pinpouin arrive à ~1 700 px/s même sans pomper (il faudrait une bosse de ~1 800 px pour qu'il cale, et le PUMP ne marche plus en montée depuis la 2.15).
- **Règle d'aide** (`TutorialCoach.DEMO_AFTER_FAILS = 3`, `_full_help()`, `ActionPrompt.text_only`) : au moment du geste, seulement le verbe et la touche près de Pinpouin, sans ralenti ni geste dessiné ; plus de démo du fantôme en entrant dans un atelier ; après 3 ratés dans l'atelier, le Maître montre (démo du fantôme au début de l'essai suivant s'il y en a une, puis ralenti + geste dessiné comme avant) ; « Passer » toujours après 5 ratés.
- **Grille des courses classée par gestes** (`Menu21.RACES`) : Nice Slope, Spaghetti, Flat and fun, Corridor, Catapultes, Hook, you fool !, Le Gruyère de glace, Gruyère surprise, L'Œuf ; « Niveau suivant » suit cet ordre, le tuto mène à Nice Slope. Menu Solo : « 3 ateliers avec le Maître, puis une course ».
- Tests : check_all 172 fichiers, 0 échec ; bot du tuto (`tuto_bot221.gd`, hors projet) : 3/3 du premier coup, aussi en mode enfant ; ratés exprès au SAUT et au PETIT TROU : démo du Maître à l'essai 4, « Passer » après 5 ratés ; captures de l'invite texte seul (« Saute ! » + la touche).

## 134. Version 2.22 : dojo, étape 2 — bouton DOJO, écran du dojo, tuto sans bout de piste ni tremplins en l'air, touche dessinée (version 2.22)
Décisions de l'équipe (18-19/12, maquettes `maquettes-dojo/` 1 à 4 validées, vidéo de l'équipe du 18/12).
- **Bouton « ★ DOJO » avec « (Tutoriel) » en petit dessous** à la place de « ★ TUTORIEL » dans le menu Solo (`LevelSelectionScreen._two_line_button`) ; titre « Dojo », sous-titre « Le tuto, puis 6 ceintures avec le Maître ». Il ouvre la nouvelle page « dojo » au lieu de lancer le tuto.
- **Écran du dojo** (`_build_dojo`, `_dojo_card`, `_dojo_show`, liste `Menu21.DOJO_BELTS`) : 7 cartes (Entrée = le tuto, puis ceintures blanche, jaune, orange, verte, bleue, noire) avec leur bandeau dessiné (aucun nouvel asset), les gestes, où on en est (« ✔ obtenue », « ▶ à toi ! », « bientôt ») ; en bas la carte choisie en détail et « ▶ ENTRER ». Les ceintures sans niveau disent « bientôt » (ENTRER grisé). Rien n'est verrouillé. Retour d'une partie du tuto : on revient sur la page du dojo.
- **Plus de tremplins dans la course finale du tuto** (`final_ramps = []`, avant [1500, 7600, 12600]) : ceux d'après le petit trou flottaient au-dessus de la piste.
- **Couloir + aiguillage** (`BateauGenerator.TRANSIT_LEN` 2 500 px, `TutorialCoach.VIEW_MARGIN`, `_tail_in_view()`) : chaque atelier est posé avec un couloir de piste derrière lui ; la suite (atelier suivant si réussi, copie facilitée si raté) se pose au bout du couloir, au plus tard quand ce bout va entrer dans l'écran. Au bot (réussi, ratés au SAUT, au PUMP, au PETIT TROU) : le bout de la piste reste toujours à plus de 1 400 px hors de l'écran. PETIT TROU : réussi, Pinpouin finit l'autre bord puis une petite marche ; tombé, un toboggan doux (`GAP_SLIDE_*`) : les deux chemins rejoignent le même couloir.
- **PETIT TROU : l'autre bord 70 px plus haut** (`GAP_RISE`) : avec le couloir, Pinpouin arrivait assez vite pour passer les 420 px sans sauter. Au bot : sans sauter = raté à chaque essai, « Passer » après 5 ; en sautant = réussi du premier coup (mode enfant aussi).
- **Aide « texte seul » : la touche dessinée** (`GestureArt` option `plain`, `ActionPrompt`) : sous le verbe, la vraie touche en touche de clavier / bouton de manette, ou le bouton tactile entouré qui bat ; toujours sans ralenti, sans doigt ni étape (ceux-là après 3 ratés).
- Tests : check_all 172 fichiers, 0 échec ; captures du menu Solo, de la page du dojo et de l'invite « Saute ! » au clavier.

## 135. Version 2.23 : nouveau tuto (Entrée du dojo), plus fun et moins monotone ; bouton DOJO corrigé (version 2.23)
Plan « 5-nouveau-tuto » validé par l'équipe le 19/12 (« la première bosse un peu moins haute, sinon nickel »).
- **Bouton « ★ DOJO / (Tutoriel) »** : les deux lignes ne se touchent plus (espace de 4 px au lieu de -4, petit texte 16 au lieu de 17), vérifié sur capture.
- **Atelier PUMP (`hills`)** : un peu de plat, une bonne descente (4 200 px, 1 100 px de dénivelé), puis 3 bosses (220, 330, 280 px de haut ; la 1re la plus basse) qui se passent même sans pomper (bot sans PUMP : toutes passées). Pièces faites de raccords lisses (`_lay_profile`, `_lay_bump` : courbes de Hermite, même rendu et collision que la piste). Descente et bosses longues : avec des bosses de 1 300 px de large, Pinpouin (~1 400 px/s) s'envolait au sommet et ne touchait plus les descentes. Aide : « Pompe ! » + la touche dans la descente ; « Lâche ! » à la 1re montée et « Pompe ! » à la 1re descente de bosse AU RALENTI (`slow` : ralenti même en texte seul) ; ensuite le texte seul (`nokey`). Réussi = avoir pompé dans 2 descentes sur 4, compté au bout de l'atelier (`finish_at_end`, `_complete()`), les invites des bosses suivantes restent.
- **Atelier SAUT (`crevasses`)** : 3 crevasses (320, 400, 480 px), l'autre bord 70 px plus haut (sans sauter, on tape le bord). Tombé : « Plouf ! » et remis 1 000 px avant la même crevasse avec son élan (`_respawn_before_gap`) ; après 3 ratés, ralenti + touche dessinée. (Le toboggan + la marche du petit trou de la 2.22 ont été essayés : à ~1 700 px/s, Pinpouin s'envolait à la marche et passait par-dessus tout l'élan de la crevasse suivante.)
- **Course finale (`FINAL_PLAN`)** : d'abord le **grand saut** (5 flèches de boost orange, tremplin, vide de 1 400 px, « Saute ! » au bord avec la touche, `launches` / `_update_launch`), qu'on a dans tous les cas, même après « Passer » ; puis la course (~49 s au bot, 70 000 px) : descente raide + 4 bosses serrées, crevasse de 520 px, double crevasse, longue descente + grosses bosses, 2e grand saut, bosses, crevasse en descente, 2e double crevasse, descente à bosses, dernière crevasse, arche. Pas de grappin. Un plat de 800 px avant chaque crevasse (sinon on arrivait en l'air au bord). Tombé dans un trou : remis tout de suite au dernier point sûr (`respawn_points`, `_course_fall_check`). Les anciens réglages (`final_length`, `final_gap_*`, `final_ramps`) restent mais ne servent plus.
- Tests (bot `tuto_bot223.gd`, hors projet) : tuto complet sans chute (course 49 s) ; mode enfant (47,6 s) ; sans PUMP : bosses passées, atelier raté 5 fois puis « Passer » ; sans sauter aux crevasses : « Plouf ! » + remise, « Passer » après 5, puis le grand saut et la course ; le bout de la piste reste toujours à plus de 1 500 px hors de l'écran ; check_all 172 fichiers, 0 échec.

## 136. Version 2.24 : la ceinture blanche (grappin) et le bandeau de couleur (version 2.24)
Plan « 3-ceinture-blanche » validé par l'équipe (18/12, épreuve « 5 accroches sans tomber »).
- **Niveau d'une ceinture** : la scène du tuto (LevelBateau.tscn) lancée avec `BateauGenerator.dojo_belt` (variable statique, réglée par la carte du dojo, `_dojo_launch` ; toute autre entrée dans le tuto la remet à "") : les ateliers de `BELT_KEYS[ceinture]`, puis l'épreuve à la place de la course finale. Ceinture blanche : GRAPPIN (accroche sous un plafond), BALANCIER, BALANCIER encore (deux à la suite), FALAISE (tirer), CHEMINÉE ; aide habituelle (texte, puis le Maître après 3 ratés).
- **Épreuve** (`TRIAL_BLANCHE`, `_build_trial_blanche`, `TutorialCoach._trial_check`) : 5 balanciers au-dessus de vrais trous (2 000 à 2 400 px), sans aucune aide, compteur « ACCROCHES 0/5 ». Tombé = « Plouf ! L'épreuve recommence. » au début de l'épreuve. Arrivé avec 5/5 : « Ceinture blanche ! », la ceinture est enregistrée (`user://pinpouin.cfg`, section `dojo`, `Menu21.DOJO_SECTION`) et la carte du dojo passe à « ✔ obtenue ».
- **Bandeau de couleur** (`src/actors/HeadBand.gd`, ajouté par Player._ready) : par-dessus le dessin d'origine (non modifié), une bande de la couleur de la dernière ceinture sur le front, et deux pans qui flottent ; la tête est retrouvée dans chaque image grâce au bec (seuls pixels orange), image par image, en cache. Sans ceinture : rien (bandeau noir d'origine). Dessin provisoire, Lorem pourra faire de vraies images.
- **Balancier** : tombé dans le trou, Pinpouin est remis 1 400 px avant le trou (`_respawn_before_hole`) au lieu d'une copie posée depuis le toboggan ; le balancier a maintenant lui aussi son couloir (sans lui, le bout de la piste se voyait pendant le balancier, et le tuto posait la copie trop tôt : l'atelier ne pouvait plus être réussi).
- Fin de l'Entrée : « Prêt à glisser ! » (texte validé, en attente du dojo) au lieu de « Ninja diplômé ! » (gardé pour la ceinture noire). Carte de l'Entrée : « Pompe dans les descentes, saute les crevasses, puis le grand saut et une course d'une minute. »
- Tests (bot `tuto_bot223.gd`, `BELT=blanche`) : GRAPPIN, 2 BALANCIERS, FALAISE réussis ; CHEMINÉE ratée par le bot (connu depuis le grappin ×2, à vérifier en jouant) puis « Passer » ; épreuve 5/5 sans chute (24,7 s), ceinture enregistrée ; tuto de l'Entrée inchangé (49 s) ; captures du bandeau (blanc, jaune) et de l'écran du dojo ; check_all 173 fichiers, 0 échec.

## 137. Version 2.25 : le grappin fait gagner de la vitesse, façon SpeedRunners (version 2.25)
Demande de l'équipe (19/12, vidéo de SpeedRunners) ; choix : « coup de fouet au lâcher » + « le balancier accélère », par défaut pour tout le monde. Plan « 6-grappin-speedrunners » validé.
- **Moins d'air accroché** : `Player.hook_air_drag_factor` (0,4) multiplie la résistance de l'air pendant le grappin (`_apply_air_drag_and_friction(delta, air_scale)`, le frottement du sol ne change pas).
- **Le balancier prend de l'élan** (`HookingInAirState.swing`) : flèche tenue dans le sens du mouvement pendant la DESCENTE de l'arc = poussée de `hook_swing_push` (300 px/s²) le long de l'arc. Rien dans la montée. Le PUMP au bas de l'arc (1.62) ne change pas.
- **Coup de fouet** (`Player.hook_whip`, appelé par `HookingInAirState.exit` quand on lâche une corde accrochée, en balancier et en l'air) : vitesse vers le haut entre 15° et 50° au-dessus de l'horizontale = +25 % (au plus 600 px/s) ; entre 28° et 38°, « PARFAIT ! » +35 % (au plus 800 px/s). Trop tôt ou trop tard : lâcher normal. Mode enfant : fenêtre 5° à 65°. Le gain n'est pas freiné par l'air pendant 0,8 s (même mécanique que le boost des figures) : traînée rose, son « boost » et texte rose qui suit Pinpouin. Signal `hook_whipped(amount, perfect)`.
- Tous les réglages au panneau F2 (11 nouvelles lignes « Grappin » / « Coup de fouet »).
- **Ancien grappin pour comparer** : options > Développeur > « Ancien grappin (2.24) » (`Settings.old_hook`, enregistré dans les options). Provisoire, à retirer si le nouveau grappin est validé.
- Tests : épreuve de la ceinture blanche 5/5 avec les deux grappins (bot : 24,77 s ancien, 23,30 s nouveau, 8 coups de fouet de +270 à +330 px/s) ; mode enfant OK ; tuto inchangé (49,08 s, pas de grappin). Les ors n'ont PAS pu être remesurés : les bots de Hook you fool (bloqué sur le toit au départ, déjà connu), du Gruyère et de L'Œuf ne s'accrochent pas ou plus (même temps avec les deux grappins) ; ors gardés, le nouveau grappin ne peut que les rendre plus faciles.

## 138. Version 2.26 : plafond du GRAPPIN, BALANCIER expliqué, coup de fouet recalibré (version 2.26)
Retour de l'équipe (vidéo de la ceinture blanche, 19/12) ; plan « 7-plafond-balancier-calibrage » validé.
- **Atelier GRAPPIN** : « on se cogne facilement » au plafond (450 px au-dessus de la piste). Plafond monté à **800 px** (3e valeur de `"roof"`) et **tremplin** de 110 px avant (`"ramps"` + nouveau `"ramp_h"`) : lancé entre ~700 et 1 800 px/s, le sommet du saut reste environ 340 à 600 px sous le plafond (calcul), à portée du grappin ; au bot (850 px/s au tremplin, PUMP tenu), Pinpouin n'est jamais passé à moins de 700 px du plafond. Invite **« Accroche » au ralenti au sommet du saut** (moment `roof_apex`, ou au sol sous le plafond s'il a raté le tremplin). La caméra garde le plafond dans le cadre (`focus_point`, du tremplin à l'accroche).
- **Atelier BALANCIER** (ceinture blanche) : nouvelles invites au ralenti (gel, accroché ; `"slow"` aussi en aide « texte seul ») : **« Tiens ▶ »** dans la descente (`swing_down`), **« Pompe en bas »** au bas de l'arc avec le sous-titre **« Pompe en bas = plus d'élan »** (`swing_bottom`, ±23° ; nouveau `"sub"` des invites, dessiné au-dessus du verbe par ActionPrompt), puis **« Lâche ! »** à l'entrée de la zone rose (`swing_release` attend aussi `hook_whip_min_deg` + 3°).
- **Schéma du balancier en transparence** (`src/actors/SwingGuide.gd`, ajouté par Player._ready) : arc autour du crochet au rayon de la corde, vert (▶), jaune (PUMP), rose (coup de fouet), blanc (PARFAIT), petit « Lâche ! ». Les zones sont exactement celles du jeu (sur un cercle, angle de la vitesse = angle de la corde). Montré pendant les ateliers BALANCIER (TutorialCoach met `forced`), jamais dans l'épreuve ni la course ; partout avec F2 « Schéma du balancier partout » (`hook_guide_everywhere`). Rien avec l'ancien grappin.
- **Calibrage du coup de fouet** (« deux fois moins qu'une figure ») : gain **fixe** +110 px/s (½ figure), PARFAIT +160 (2.25 : +25 % / +35 % de la vitesse, ≈ +300 à 1 200 px/s) ; élan ▶ 300 → 150 px/s² ; air accroché ×0,4 → ×0,7 ; **vitesse minimum 700 px/s** (pas de « PARFAIT ! » en grimpant une falaise). Réglages renommés `hook_whip_gain`, `hook_whip_perfect_gain`, `hook_whip_min_speed` (un réglage F2 de la 2.25 en % ne doit pas être relu en px/s).
- Correctif : l'invite « Accroche » du balancier attendait pour toujours quand le crochet tenait à plus de 200 px du centre du bloc (gros bloc de glace) : 400 px pour ce bloc.
- Tests : bot « élève » (hors projet, `belt_prompt_bot226.gd`, ne fait que ce que disent les invites et s'accroche seul au bloc) : GRAPPIN réussi, les 2 BALANCIERS réussis du premier coup grâce aux invites (« Tiens ▶ », « Pompe en bas », « Lâche ! » dans la zone rose : coup de fouet +110), FALAISE réussie ; bot expert : ceinture blanche 5/5 (23,6 s ; ancien grappin 24,9 s), mode enfant 23,5 s ; tuto inchangé (49,08 s).

## 139. Version 2.27 : ceinture blanche, VAGUE, BALANÇOIRE GÉANTE, SAUT DE L'ANGE ; dojo sans phrase (version 2.27)
Plans « 8-vague-et-cheminees » et « 9-plan-vague-balancoire-ange » validés par l'équipe (19/12), avec la paroi taillée le long de l'arc dessinée par l'équipe.
- **Ceinture blanche** (`BateauGenerator.BELT_KEYS`) : GRAPPIN · BALANCIER · **VAGUE** · **BALANÇOIRE GÉANTE** · **SAUT DE L'ANGE**, puis l'épreuve (inchangée). Le 2e BALANCIER est retiré ; la FALAISE et la CHEMINÉE restent dans `workshop_specs` (rien supprimé).
- **Terrain en points** (`_lay_points`, segments `"pts"` lus par `surface_y` / `_pts_y`) : pour les pentes très raides qu'un raccord de Hermite ne décrit pas bien. Même rendu que la piste, collision lissée, aucun nouvel asset.
- **LA VAGUE** (`_build_wave`) : plat, descente de 1 500 px (« Pompe ! »), quart de pipe de rayon 900 de 0° à 85°, mur de 240 px, lèvre, replat ; gros bloc de glace 300 px au-dessus du replat, 200 px après la lèvre. « Accroche » au ralenti quand Pinpouin ne monte presque plus (`wave_apex`), « Tire », « Lâche ! » au-dessus du replat (`wave_over`). Réussi : posé sur le replat. Raté (redescendu en reculant, ou pendu sans bouger) : remis avant la descente, le bloc descend de 150 px (deux fois au plus, `lower_wave_block`).
- **LA BALANÇOIRE GÉANTE** (`_build_giant`) : petite montée qui ralentit, corniche, vide, prise ronde 550 px au-dessus du bord et 600 px après. **Paroi taillée** : en bas le long de l'arc de la corde (rayon de la corde prévue + 40 px), plus haut un cercle tangent 1,5 fois plus grand (70° au plus), puis une lèvre arrondie (R 350) jusqu'au replat, 600 px au-dessus du bas de l'arc. « Pompe en bas », puis « Lâche ! » quand, lâché à ce moment, Pinpouin se poserait sur le replat (`giant_over`, `_lands_on_ledge` : la corde n'a pas toujours la longueur prévue). **Corde de longueur fixe** dans cet atelier seulement (`Player.hook_keep_rope`, pas de traction élastique sans tirer : sinon la corde raccourcissait d'environ 125 px/s à chaque passage et Pinpouin finissait collé sous la prise).
- **LE SAUT DE L'ANGE** (`_build_dive`) : descente, vide de 1 300 px, bord d'arrivée 150 px plus bas, prise ronde 650 px après le bord et 250 px au-dessus, sous une arche de roche. « Accroche » en plongeant, « Lâche ! » dans la zone rose. Mesures recalculées par simulation (plan : vide de 2 000 px, hors de portée sous ~1 300 px/s) : de 700 à 1 600 px/s, lâché entre 25° et 50°, on passe ; sans grappin on tombe.
- Prises rondes (celles des falaises) pour la balançoire et le saut de l'ange : avec le gros bloc, le crochet tenait au bord du bloc, la corde était 200 à 250 px trop courte.
- TutorialCoach : nouvelles surveillances (`wave`, `giant`, `dive`, remise `_respawn_at`), invites `wave_descent`, `wave_apex`, `wave_over`, `giant_over`, `aim:giant`, `aim:dive` ; `swing_down` / `swing_bottom` / `swing_release` servent aux trois balanciers (`_swing_key`) ; schéma du balancier en transparence aussi pour la balançoire et le saut de l'ange ; caméra qui garde la prise dans le cadre. Outil de test : `dojo_belt = "test:clé,clé"` (bots seulement).
- **Dojo** : plus de phrase sous le titre de la carte choisie (demande de l'équipe : « juste le titre »). La phrase reste dans `Menu21.DOJO_BELTS` (mise à jour pour la blanche), cachée.
- Tests : bot « élève » (`belt_prompt_bot227.gd`, ne fait que ce que disent les invites, pompe au bas de l'arc de la balançoire) : les 5 ateliers réussis du premier coup (coups de fouet au balancier, au grappin et au saut de l'ange) ; balançoire réussie au 2e essai quand le bot ne pompe qu'une fois ; bot expert : épreuve 5/5 (23,6 s) ; tuto inchangé (49,08 s).

## 140. Version 2.28 : épreuve de la blanche en 5 trous à plateformes ; ceintures JAUNE et ORANGE dans un grand half-pipe (version 2.28)
Plan « 10-epreuve-blanche-jaune-orange » validé par l'équipe (19/12, « allez on part là-dessus »).
- **Épreuve de la ceinture blanche** (`BateauGenerator.TRIAL_BLANCHE`, `_build_trial_blanche`) : demande de l'équipe, « enlève les accroches avec les 5 succès, juste 5 trous de plus en plus durs avec une ou plusieurs plateformes pour passer les gaps ». 5 trous : 1 600 px (1 plateforme), 2 200 px (1, autre bord +100), 2 800 px (2), 3 200 px (2, +150), 3 800 px (3, +200). Avant chaque trou, la descente d'élan de l'ancienne épreuve.
- **Plateformes flottantes** (`_add_platform`) : pavé de glace aux coins arrondis, même couleur que la piste, neige dessus, calque « ground » : on s'accroche dessous au grappin ou on se pose dessus. Groupes `grapple_hold` (pilote automatique) et `trial_platform`. Aucun asset nouveau (dessin en polygones).
- **Tombé** : remis au début de la descente d'élan du trou raté (`TutorialCoach._trial_retry_x`, `generator.trial_starts`), les trous passés restent comptés (avant : l'épreuve recommençait au début). Compteur « TROUS », « 5 trous, sans aide. », « Plouf ! Encore ce trou. ». Caméra (`_trial_camera`) : la prochaine plateforme (et la suivante, ou l'autre bord) reste dans le cadre du bas de la descente à l'autre bord (en capture, elles sortaient de l'écran par le haut).
- **Ceintures JAUNE et ORANGE** : nouveau niveau `LevelDojoHalfPipe.tscn` (copie du niveau Half-pipe) : half-pipe de rayon 768 et fond plat 768 (au lieu de 448 / 448), **sans les deux blocs**, sans arrivée. Taille mesurée au bot (66 s de PUMP au maximum) : 2,8 s de vol (2,3 s avant), assez pour un combo ×3 (~2,6 s). `HalfPipe.auto_width` : recalcule `map_width` avec les valeurs de la scène (sinon il garde les valeurs par défaut).
- **HalfPipeDojo.gd** (nouveau, posé dans ce niveau ; `HalfPipeDojo.belt` dit quelle ceinture) : mêmes outils que le tuto (ActionPrompt, TutoStage, SuccessCounter, MasterBubble). Jaune : FIGURE (ralenti + touche), 3 FIGURES (texte seul), VRILLE (ralenti jusqu'au sol) ; épreuve : 3 vrilles en 60 s. Orange : FIGURE + VRILLE (ralenti), COMBO ×3 (« Figure ! », « Tourne ! », « Encore ! » en texte seul), DES DEUX CÔTÉS (un combo à deux sauts de suite) ; épreuve : 3 combos ×3 en 90 s. Après 3 ratés dans un atelier « texte seul » : ralenti + geste dessiné. Temps écoulé : l'épreuve recommence. Réussie : ceinture enregistrée comme la blanche (dojo « ✔ obtenue », bandeau de la couleur), le half-pipe reste libre.
- « Combo depuis le balancier » (ancien plan de l'orange) retiré : il faudrait un bloc, et on les enlève.
- **Dojo** : les cartes JAUNE et ORANGE lancent ce niveau (`Menu21.DOJO_HALF_PIPE`, `LevelSelectionScreen._dojo_launch`) ; elles ne disent plus « bientôt ». Pas de carte d'aide au départ dans ce niveau (`RaceManager._show_start_help`).
- Tests : bot expert de la blanche, en lâchant au bon moment (plateforme suivante à portée, ou trajectoire au-dessus de l'autre bord) : les 5 trous du premier coup ; un bot qui lâche toujours au même endroit échoue au 4e trou (la difficulté monte bien). Bot du half-pipe : jaune obtenue en 49 s, orange en 45 s, aussi en mode enfant.

## 141. Version 2.29 : vague sans bloc encastré ; half-pipe des ceintures jaune et orange sans chrono, avec une arrivée pour sortir (version 2.29)
Retours de l'équipe sur la 2.28 (19/12, avec une capture).
- **LA VAGUE** (ceinture blanche) : « si l'on loupe le passage, le bloc s'encastre dans le sol ». Avant, chaque raté descendait le bloc de 150 px (`lower_wave_block`, gardée mais plus appelée) : au 2e raté il rentrait dans la lèvre. Demande : allonger la partie droite de la paroi pour qu'il faille le grappin, puis la raccourcir à chaque raté, le bloc toujours à la même hauteur au-dessus du haut. `wall_ease` : mur droit de 720 px au 1er essai (lèvre à ~1 540 px du bas ; au bot, PUMP à fond, on monte au plus à ~1 500 px), 480 px au 2e, 240 px ensuite (la vague de la 2.27). Le bloc reste 300 px au-dessus du replat, 200 px après la lèvre. Un raté pose une **copie** de la vague devant (mécanisme des copies de la 2.10) et Pinpouin est remis à son début.
- **Ceintures JAUNE et ORANGE** (`HalfPipeDojo.gd`) : plus de temps imparti (l'épreuve n'a plus de chrono : 3 vrilles / 3 combos ×3, aussi longtemps qu'on veut) ; pas d'autre remise en place que la chute. **Decks de 1 280 px** (au lieu de 512) dans `LevelDojoHalfPipe.tscn`. **ARRIVÉE** (l'arche d'origine, son faisceau jaune et « ARRIVÉE ») sur le deck de droite, aux 62 % du deck : la franchir = quitter le niveau, retour à l'écran du dojo (« À bientôt ! »). L'arche est retirée du groupe `finish_gate` (le niveau reste en glisse libre, sans chrono) et sa propre arrivée est neutralisée ; la sortie est gérée par `HalfPipeDojo._check_exit`. « Pompe ! » seulement dans une vraie pente (plus en retombant sur le deck au départ).
- Plan 11 (ceintures verte, bleue, noire) refait avec des bosses lisses (`11b-…`), pas encore codé.
- Tests : bot « élève » : la vague du premier coup (mur de 720 px) et toute la ceinture blanche ; sans grappin, la vague n'est jamais passée (essais 1 à 4) ; bot du half-pipe : jaune en 35 s, orange en 36 s ; franchir l'arrivée ramène bien à l'écran du dojo.

## 142. Version 2.30 : ceintures VERTE, BLEUE et NOIRE ; arrivée du half-pipe seulement après l'épreuve (version 2.30)
Plan « 11b-ceintures-verte-bleue-noire-bosses-lisses » (bosses lisses partout) ; « je te laisse faire les autres ceintures maintenant » (19/12).
- **Half-pipe jaune / orange** (`HalfPipeDojo.gd`) : l'arche d'arrivée (et son halo jaune) est cachée tant que l'épreuve n'est pas réussie, et la franchir ne fait rien ; on ne part que par le menu. Elle apparaît à la ceinture obtenue (« Ceinture jaune ! »).
- **Nouveau niveau `LevelDojoPiste.tscn`** (fond, ciel, Pinpouin du niveau Half-pipe) et **`PisteDojo.gd`** (piste + Maître ; `PisteDojo.belt` dit quelle ceinture) : la piste est posée devant Pinpouin, zone par zone (jamais de retour en arrière) : départ, **plat** (3 600 px, flèches de boost sauf pour la noire), **bosses** (4 × 900 px, 120 px de haut, pente ≤ 23°), **partie dure** propre à chaque ceinture (bosses de 500 à 2 400 px, 60 à 420 px de haut, pente ≤ ~35°). Atelier pas réussi = encore une zone du même genre ; réussi = la zone de l'atelier suivant.
- **Bosses lisses** : chaque bosse est un cosinus `A·(1 − cos)/2` posé sur une pente de base de 3 % : même pente au début et à la fin de chaque bosse et de chaque zone (aucun coin, ni dans les creux ni aux raccords), points tous les 10 px (moins de 1° d'un segment au suivant). Sonde au bot (60 s sans PUMP par genre de zone) : les seules pertes de vitesse au sol suivent un petit atterrissage (sommet de bosse quitté puis repris), aucune due au terrain.
- **VERTE** : FEET RIDE puis BEAK sur le plat (« Saute ! », « Bec en l'air » / « Bec en avant »), poses dans la descente des bosses (pente ≥ 4°), LES COULEURS (partie dure : bande verte = FEET RIDE, jaune = BEAK sur le dos des bosses ; l'invite donne la bonne pose). Épreuve : 6 poses en alternant (deux fois la même = « Alterne ! », une chute remet à zéro).
- **BLEUE** : BACK FOOT 1 s puis 2 s sur le plat, 1 s dans les bosses, 1,5 s dans les bosses dures, avec une **jauge d'équilibre** dessinée au-dessus de Pinpouin (`BalanceGauge.gd` : zone verte 22°-62°, rouge à 70°), seulement dans les ateliers. Épreuve : 3 s de BACK FOOT dans les bosses dures.
- **NOIRE** : BEAK RIDE 1,5 s sur le plat (sans boosts), PLONGEON (PUMP en l'air en redescendant, posé dans une descente), GRANDES BOSSES (plongeon puis Beak ride 1 s). Épreuve : **course contre le fantôme du Maître** sur une zone de 4 grandes bosses (poteaux DÉPART / ARRIVÉE) ; le fantôme est une course enregistrée au bot (`maitre_noire.json`, positions relatives à la ligne de départ), rejouée 15 % plus lentement ; au départ, Pinpouin est ramené à 1 300 px/s s'il va plus vite (le Maître est parti à cette vitesse). Perdu : une autre course est posée devant. Gagné : « Ninja diplômé ! ».
- Les équilibres (BACK FOOT, BEAK RIDE) comptent dès que la durée est atteinte (sans attendre la fin : un Beak ride peut durer très longtemps). Les ateliers « texte seul » passent au ralenti + geste dessiné après 3 ratés, comme les autres ceintures. Pas de chrono.
- **Sortie** : la ceinture obtenue, une zone de sortie est posée avec l'arrivée (arche + halo jaune) ; la franchir ramène à l'écran du dojo. Avant : seulement le menu.
- **Dojo** : les cartes VERTE, BLEUE, NOIRE lancent ce niveau (`Menu21.DOJO_PISTE`) ; plus aucune carte « bientôt ». Pas de carte d'aide au départ dans ce niveau.
- Tests (bot hors projet `pbot.gd`, qui vise l'angle de pose et tient l'équilibre) : verte en 53 à 109 s, bleue en 36 s, noire en 36 à 48 s (course gagnée en ~6 s contre 6,8 s pour le Maître) ; jaune et orange inchangées.

## 143. Version 2.31 : Pinpouin d'origine (plus de bandeau) ; ceinture visible au dojo ; Chill / Score réservés aux Niveaux et à la Glisse libre ; Toupie par défaut ; textes du tuto réécrits (version 2.31)
Décisions de l'équipe (19/12) : « on oublie de changer de couleur, enlève le bandeau aussi ; on ne verra que dans le dojo la ceinture la plus haute acquise pour le moment. Seul le Pinpouin original reste. »
- **Bandeau retiré** : `Player.gd` n'appelle plus `HeadBand.attach` ; aucun dessin par-dessus le pingouin. `HeadBand.gd` est gardé (rien de supprimé) mais plus branché. Les maquettes du masque coloré (12-…) sont abandonnées.
- **Dojo** : en haut à droite de la page du dojo, badge « TA CEINTURE » avec une petite ceinture dessinée et le nom de la **plus haute** ceinture obtenue dans l'ordre du dojo (« Pas encore » sans ceinture) : `LevelSelectionScreen.highest_belt_index`, `_dojo_rank_badge`. C'est le seul endroit où la ceinture se voit. Ceinture obtenue : « Le Maître s'incline. » (avant : « Ton bandeau change de couleur. »).
- **Chill / Score** : la bascule n'est plus montrée que sur les pages Niveaux et Glisse libre (cachée sur le hub Solo et au dojo). Les niveaux des ceintures (`LevelDojoHalfPipe`, `LevelDojoPiste`) se jouent toujours en Chill, comme le tuto (`Settings.is_dojo_scene`) ; le menu pause n'y affiche plus « Chill ». Le salon multijoueur garde sa bascule.
- **Figure par défaut : la Toupie** (`Settings.fixed_trick` = 0 par défaut au lieu de -1). « Au hasard » reste au choix (Options → Développeur, « Toupie (normal) »).
- **Textes du tuto et du dojo réécrits** (« comme un vrai pro ») : « Pompe » ne se dit plus, c'est **PUMP** partout ; le seul anglais restant : PUMP et les noms de figures. « GO ! » devient « À toi ! » (épreuves), « C'est parti ! » (course finale), « Partez ! » (course contre le Maître). Relâcher le PUMP : « Relâche ! » (« Lâche ! » reste pour le grappin). Consignes complètes et ponctuées (« Pump dans les descentes. », « Saute les crevasses. », « Accroche, balance-toi, lâche. »…), aides qui disent quoi faire (« Un peu moins fort », « Tire plus fort », « Relance à chaque mur »), « Vrille ! » au lieu de « Tourne ! ». Cartes du dojo : « PUMP · Saut », « Figure · Vrille », « COMBO », « FEET RIDE · BEAK », « BACK FOOT », « BEAK RIDE · Plongeon ». La liste complète avant → après est en commentaire `[TEXTES 2.31]` dans chaque fichier (BateauGenerator, TutorialCoach, HalfPipeDojo, PisteDojo, Menu21).
- Tests : check_all 179 fichiers, 0 échec ; tuto au bot 49,08 s (inchangé) ; ceinture jaune au bot en 34,9 s, bleue en 39,0 s ; captures du dojo (badge, pas de bascule), des Niveaux (bascule) et du hub (pas de bascule).

## 144. Version 2.32 : nouveau menu Solo (tuiles illustrées, Niveaux en grand, sans vidéo) ; crevasses du tuto plus espacées (version 2.32)
Maquettes « 13-… » (dossier `maquettes-menu-solo`) validées par l'équipe le 19/12 : disposition **B (Niveaux en grand)**, dojo de glace en **plan serré de nuit**, **aucune vidéo**.
- **Menu Solo** (`LevelSelectionScreen._build_hub`, nouvelle `_hub_tile`) : 4 tuiles illustrées à la place de la rangée de boutons ; NIVEAUX en grand à gauche (bandeau jaune), DOJO en large en haut à droite (« Tutoriel » dessous, pastille « Commence ici ! » tant que le tuto n'a jamais été fini), GLISSE LIBRE (ou DÉFIS FIGURES en Score) et CRÉATIONS dessous. Plus de nom du mode en grand ni de ligne d'infos au-dessus des boutons, plus de sous-titre « Que veux-tu faire ? » (« trop de texte »). Survol / focus : cadre jaune épais (panneau posé au-dessus de l'image) ; coins arrondis par `clip_children`. Les actions des boutons ne changent pas.
- **Plus de vidéo** dans le menu Solo, ni sur PC ni sur téléphone (« sur mobile la vidéo donne un peu mal à la tête ») : `_hub_build_background` / `_hub_select` gardées mais plus appelées ; les vidéos `sprites/ui/demos/` restent (cartes des niveaux).
- **Images des tuiles** (nouveaux fichiers `sprites/ui/menu_solo/solo_*.png`, pixel art avec la palette des décors) : NIVEAUX = Pinpouin qui file vers la vraie arche d'arrivée du jeu (240 × 180) ; DOJO = dojo de glace et de neige tassée (toit à avant-toits relevés, murs de glace en carreaux, lanterne, torii de glace, le Maître et Pinpouin, élèves), plan serré de nuit (272 × 108) ; GLISSE LIBRE = grand half-pipe, Pinpouin en Étoile ninja (320 × 180) ; CRÉATIONS = créateur minimaliste (grille, poignées du terrain, barre d'outils, bloc à poser, 240 × 180). Pinpouin et le Maître sont les vrais sprites, réduits pour rester petits face au décor. Dessinées par `tools/menu_solo/scenes.py` (Python + Pillow) ; Lorem peut les redessiner (mêmes noms).
- **Tuto, atelier SAUT** : 2 400 px entre deux crevasses (avant 1 300) ; **course finale** : l'île des deux doubles crevasses passe de 1 300 à 2 600 px (+ 800 px de plat) : « c'est un peu dur pour des nouveaux joueurs de sauter aussi vite ».
- Tests : check_all sans échec ; tuto au bot 50,08 s ; captures du menu Solo en 1280 × 720 et en 1560 × 720 (téléphone).

## 145. Version 2.33 : joystick tactile fixe ; navigation de la page Glisse libre ; glace des vrais niveaux dans les images du menu Solo (version 2.33)
Retours de l'équipe sur la 2.32 (19/12).
- **Joystick tactile** (`TouchControls._joy_move`) : il apparaît toujours là où le pouce se pose, mais **reste fixe** tant que le doigt ne se lève pas (avant : son centre suivait le pouce dès qu'il sortait du cercle, ce qui décalait le centre pendant les vrilles). Doigt levé : il disparaît ; il réapparaît au prochain appui. Un pouce hors du cercle donne la direction à fond. Le reste ne change pas.
- **Page Glisse libre, clavier et manette** (`LevelSelectionScreen._wire_free_focus`) : voisins de focus fixés à la main. Depuis 917 : ▶ Half-pipe, ◀ 704, ▼ Sans fin, ▲ la bascule CHILL / SCORE (le mode en cours). Même chose pour 704 et Half-pipe (pas de saut hors de la rangée sur les bords) ; Sans fin ▲ = 917 ; la bascule ▼ = 917. Vérifié par script (flèches simulées).
- **Images du menu Solo** (`tools/menu_solo/scenes.py`, `sprites/ui/menu_solo/`) : la glace de NIVEAUX, GLISSE LIBRE et CRÉATIONS reprend le style des vrais niveaux (IceStyle : corps bleu uni à grandes facettes discrètes, fin contour, neige du dessus tirée de `ice_surface.png`). NIVEAUX : **plus d'arche** ; une descente en courbe qui finit en tremplin, Pinpouin en plein saut au-dessus du vide (trajectoire en pointillés), une plateforme ondulée plus bas et une piste lointaine, avec le glacier en silhouette au fond. CRÉATIONS : le terrain passe en courbe douce par les poignées. Le dojo ne change pas.
- Tests : check_all sans échec ; capture du menu Solo en 1560 × 720.

## 146. Version 2.34 : 704 sans pistes qui se croisent ; plafonds de 917 plus hauts ; image NIVEAUX façon vrai niveau (version 2.34)
Retours de l'équipe sur la 2.33 (19/12).
- **Glisse libre, Chill 704** : « à un moment les plateformes s'entrecroisent ». Mesuré au script (intersection des polygones de collision, raccord de la boucle infinie compris) : les deux pistes du haut `sol4` et `sol5` se chevauchaient sur ~15 000 px (même graine, 300 px d'écart vertical), et deux blocs-prises (`StaticBody2D2`, `StaticBody2D4`) étaient enfoncés dans la piste `sol2` (le 1er bloc aussi, un peu). Corrections dans `LevelChill704.tscn` : `sol5` raccourcie (`map_width` 76 800 → 60 263, `position.x` -16 863 → -33 400 : même bout gauche, elle finit 1 200 px avant le début de `sol4`) ; blocs `StaticBody2D` descendu de 118 px, `StaticBody2D2` décalé de -350 px et descendu de 199 px, `StaticBody2D4` descendu de 238 px : chacun a 56 à 64 px de jeu sous la piste du haut et 401 à 456 px au-dessus du sol. Après correction : aucun croisement.
- **Chill 917** : « remonte un peu les plateformes au-dessus du sol, on a tendance à se les prendre avec une bosse » : les plafonds à grappin posés par `ChillLoop` passent de 450 à **750 px** au-dessus du point le plus haut de la piste (`ceiling_clearance = 750` sur le nœud BoucleInfinie de `LevelChill917.tscn` ; 704 garde 450). Mesuré : 640 à 720 px entre la piste et le dessous des plafonds (avant : 340 à 420), toujours à portée du grappin (1 200 px).
- **Image NIVEAUX du menu Solo** (`tools/menu_solo/scenes.py` → `solo_niveaux.png`, 320 × 200) : « plus proche des vrais niveaux, on a l'impression que le niveau est tout petit par rapport à Pinpouin ». Vrai fond des niveaux (`Background_clouds`, `_mountains`, `_glacier`, étirés comme dans les scènes), pistes en rubans de glace qui serpentent (glace des niveaux), Pinpouin plus petit (~22 px pour 320) en plein saut au-dessus du glacier clair.
- Tests : check_all sans échec ; scripts de mesure (croisements, place des blocs, écart des plafonds) ; capture du menu Solo.

## 147. Version 2.35 : menu principal épuré (titre seul centré, boutons sur toute la largeur) ; nouvelle image NIVEAUX « accroche en plein saut » (version 2.35)

- **Menu principal** (`src/screens/MainScreen.gd`, `_build_title21`) : maquette « I. Titre seul, centré » choisie par l'équipe (planche 17). Le titre est seul en haut, centré et plus grand (190 px minimum au lieu de 150). Dessous, les boutons prennent toute la largeur de l'écran : SOLO (70 %) + MULTI, Reprendre, puis « Créer des niveaux » et « Options » côte à côte. Le grand Pinpouin animé (3 images) reste dans la scène mais caché (`visible = false`) : rien n'est supprimé.
- **Image NIVEAUX du menu Solo** (`sprites/ui/menu_solo/solo_niveaux.png`, générée par `tools/menu_solo/scenes.py`) : version « 1. L'accroche en plein saut » choisie sur la planche 15. Fond de nuit comme Glisse libre, tremplin à gauche, Pinpouin en plein saut accroché par le grappin à un bloc de glace, réception à droite.

## 148. Version 2.36 : dessins des figures corrigés par Virgile (version 2.36)

- **Correctif de Virgile** (commit `93875b1` du 13/12, fusionné dans `0def83a`) : position et rotation des dessins `sprites/pingouin/tricks/boule2.png`, `etoile_ninja.png` et `plie.png` (Étoile ninja et Carpe ont maintenant le bec vers l'avant). Les fichiers `.import` gardent leurs uid d'origine pour ne casser aucune référence (son commit les avait régénérés).
- Aucun code à changer : depuis la 2.14, la direction du bec et le centre de chaque figure sont lus dans les pixels du dessin (`Player.beak_px_info`), les nouveaux dessins sont donc pris en compte tout seuls (vérifié au film des figures, avec et sans vrille).
- La **Toupie reste la figure par défaut** (`Settings.fixed_trick = 0`, 2.31).

## 149. Version 2.37 : ceinture blanche lisible sur téléphone (blocs habituels, caméra) ; barre de zoom tactile A / B / C (version 2.37)

Planche 18 (captures en 2400 × 1080, commandes tactiles) validée par l'équipe le 19/12.

- **Blocs de grappin** (`BateauGenerator.gd`, nouvelle fonction `_add_grip_block`) : dans la BALANÇOIRE et le SAUT DE L'ANGE, la boule de 110 px (`_add_hold`), et dans l'épreuve, les plaques fines de 150 à 260 × 44 px (`_add_platform`), sont remplacées par le bloc de glace habituel des niveaux Chill 704 / 917 (`StaticBody2DFish.tscn`, ~330 × 240 px). Le dessous du bloc est posé là où était le dessous de l'ancienne prise : le grappin s'accroche au même endroit et la corde garde sa longueur. `_add_hold` et `_add_platform` restent dans le code. Mesuré au bot : l'épreuve est réussie sans chute en visant le dessous des blocs (avec les plaques, le même bot restait bloqué au 3e trou).
- **Caméra du tuto** (`AdaptiveCamera.gd`, `TutorialCoach.gd`) :
  - en tactile, quand un point est à cadrer (`focus_point`), la caméra peut reculer jusqu'à `TOUCH_FOCUS_MIN_ZOOM` (0,36 au lieu de 0,5), avec une marge plus large (`TOUCH_FOCUS_MARGIN`), et cadre au-dessus des pouces (`TOUCH_THUMB_BAND` : 26 % du bas de l'écran) ;
  - BALANCIER, BALANÇOIRE, SAUT DE L'ANGE : le bloc ET l'autre bord du trou restent dans le cadre jusqu'au bout (`focus_point2`) ;
  - partout ailleurs dans le tuto (crevasses, course finale de l'Entrée) : en arrivant sur un trou, l'autre bord est cadré (`TutorialCoach._gap_focus`, `GAP_LOOK` = 1 300 px avant le bord) ;
  - même règle anti-« yoyo » que le zoom automatique : on recule tout de suite, on ne se resserre qu'après `zoom_in_delay` (avant, le cadre se resserrait en approchant du bloc).
- **Barre de zoom tactile** (`TouchControls.gd`, section « BARRE DE ZOOM ») : trait fin à 22 % d'opacité, qui s'allume quand on le touche ; glisser vers + = plus près, vers – = plus loin (`Settings.zoom_factor`, de 0,5 à 1,8) ; repère AUTO au milieu, aimanté ; deux appuis rapides = retour en AUTO ; un appui sur la barre ne lance jamais le grappin. Trois places au choix dans **Options → Affichage → « Barre de zoom (téléphone) »** : A bord droit au-dessus de SAUT (défaut), B bord gauche au-dessus du joystick, C en bas entre le joystick et PUMP, ou Cachée (`Settings.zoom_bar`). La barre suit la position réelle des boutons (pause, SAUT, PUMP) pour ne jamais les recouvrir. Le pincement marche aussi quand la barre est affichée (`Settings.free_zoom_active()`).

## 150. Version 2.38 : le Maître montre l'exercice dans le niveau derrière (tous les tutos) ; rappel des touches dans la pause ; zoom à la croix de la manette ; lune au-dessus des nuages (version 2.38)

Idée de Virgile, prototypes filmés (vidéos `clone-maitre-*`) et choix de l'équipe du 19/12.

- **Le Maître dans le niveau derrière** (nouveau `src/levels/tutorial/MasterClone.gd`) :
  - une SubViewport partage le monde du jeu (`world_2d`) et redessine le **même niveau**, deux fois plus petit (`COPY_SCALE` 0,5) et remonté à l'écran (`COPY_UP` 27 %), sur un calque entre le fond et le jeu (`LAYER` -50). Il défile deux fois moins vite et le vrai niveau passe devant : on comprend qu'il est derrière. Pas de brume (choix de l'équipe) ; seul le bas de la copie s'efface en douceur (`CUT_FROM` / `CUT_TO`), pour ne pas cacher les montagnes avec ses gros blocs de glace ;
  - Pinpouin, les textes, bulles, gerbes de neige et aides du tuto ne sont pas en double dans la copie (calque de rendu `HIDDEN_LAYER`) ;
  - le Maître (un Pinpouin avec un petit halo doré) rejoue un enregistrement de chaque atelier (`maitre_clone.json`, fait par un bot avec l'outil hors projet `maitre_clone_build.py`). Il reste `LEAD` (1 500 px) devant le joueur, ralentit si le joueur ralentit, l'attend au sol s'il s'arrête (jamais figé en l'air) et revient l'attendre si le joueur repart en arrière. Dans le half-pipe des ceintures jaune et orange, il refait l'atelier en boucle ;
  - partout : Entrée (`TutorialCoach`), ceinture blanche, half-pipe jaune / orange (`HalfPipeDojo`), piste verte / bleue / noire (`PisteDojo`). Caché pendant les épreuves (« sans aide »), pendant la démo du fantôme après 3 ratés, et décalé sur la copie d'un atelier raté (origine de l'atelier) ;
  - option **Options → Jeu → « Le Maître montre l'exercice (tutos) »** (`Settings.master_clone`, activée par défaut).
- **Rappel des touches dans la pause** (`MenuPause.gd`, bouton « Touches ») : la carte dessinée de l'aide au départ (`ReadingPause.open_card`, nouvelles clés `button`, `foot`, `no_never`) avec les touches de l'appareil utilisé (clavier, manette ou écran tactile), zoom et pause compris. Noms de touches en français (`TutorialSign._key_name` : Pavé + / −, Échap, Entrée).
- **Zoom à la manette** : L2 / R2 servent déjà aux rotations (et R2 au PUMP), donc nouvelles actions `zoom_in` (croix ▶, pavé +) et `zoom_out` (croix ◀, pavé −), réglables dans Options → Touches ; tenues = zoom continu, les deux ensemble = retour en auto (`AdaptiveCamera._update_gamepad_zoom`). Une touche de zoom utilisée suffit pour que le zoom s'applique (`Settings.zoom_keys_used`, pas besoin de cocher « Zoom libre »).
- **Lune** (`SkyStars.gd`, `VerticalParallax.clouds_top_screen_y`) : posée juste au-dessus du haut des nuages et derrière eux en profondeur (avant : place fixe de l'écran, devant les nuages). Elle suit le bord des nuages (zoom, sauts, chutes) ; en zoom normal, elle est au-dessus de l'écran et apparaît quand le ciel se découvre (choix de l'équipe).

## 151. Version 2.39 : nouveau mode « Avalanche ! » (Solo contre 1 à 7 bots, Multi de 2 à 8) ; le Maître du fond retiré pour l'instant (version 2.39)

Maquette vidéo validée par l'équipe le 19/12 (`maquettes-menu-solo/avalanche/avalanche-maquette-manche.mp4`), règles précisées le même soir.

- **Règles** (`src/levels/avalanche/AvalancheMode.gd`, réglages en haut du fichier) : niveau Sans fin sans arrivée, 2 à 8 Pinpouin ; une avalanche part 3 s après le GO (`AV_DELAY`), 2 200 px derrière la ligne (`AV_START_BACK`) ; elle va à 82 % puis 96 % de la vitesse du premier (`AV_K_START` → `AV_K` en 30 s), jamais moins qu'une vitesse minimale qui monte avec le temps (`AV_FLOOR0` + `AV_FLOOR_RATE`) et ne s'arrête jamais ; **à partir d'1 km**, l'écart avec le premier se réduit doucement pour être nul à **5 km** (`CLOSE_FROM_M`, `CLOSE_TO_M`). Rattrapé : le Pinpouin **surfe** 1,5 s (`SURF_TIME`, 3 s en mode enfant), porté par la neige ; repasser 160 px devant le front le **sauve**, une fois par manche ; sinon il est **emporté**. Le dernier en course gagne la manche, le premier à **3 manches** gagne la partie. Après une chute, on repart 900 px avant le trou raté à 1 400 px/s (sinon presque toujours dans l'avalanche).
- **Bots** (Solo) : de vrais Pinpouin (`Player.tscn` avec `is_bot = true`) joués par le pilote automatique du mode enfant en « mode bot » (`KidAssist.setup_bot`, `_bot_physics`) : il avance, PUMP, se balance et grimpe au grappin comme avant, et en plus saute au bord des îles et au-dessus des pics. Niveaux : Débutant / Moyen / Ninja (oublis de PUMP `BOT_LAZY`, erreur de visée `BOT_AIM_NOISE`, erreur sur le saut `BOT_JUMP_NOISE`) ou Mélangé. Noms : Flocon, Givre, Grésil, Igloo, Morse, Banquise, Glaçon. Mesuré à 7 bots : manches de 1 à 2 min, premières éliminations vers 20-40 s.
- **Une « manette » par Pinpouin** (nouveau `src/actors/PlayerInput.gd`) : Pinpouin, ses états et `LandingStyle` lisaient directement `Input` ; ils lisent maintenant `player.inp`, qui relit `Input` pour le joueur (rien ne change) et les appuis du cerveau pour un bot. Un bot n'est pas dans le groupe `player` (caméra, HUD, sensations, arrivée ne s'occupent que du joueur), il est muet (`Sfx.silent` pendant son image) et sans caméra. Vérifié aux bots : tuto 50,08 s sans chute, ceinture bleue, comme en 2.38.
- **Sans fin à plusieurs** (`EndlessGenerator.gd`) : le terrain se construit devant le premier et ne s'efface que derrière le dernier encore en course ; chaque bot a sa propre île de réapparition et sa limite de chute ; pas de compteur ni de vies pendant une partie (`AvalancheMode.active`, le Sans fin tourne en Chill sans toucher au choix du joueur).
- **Écran** (`AvalancheHud.gd`) : barre du haut (l'avalanche, chaque Pinpouin, distance du premier), manches gagnées, nom et flèche au-dessus des bots, jauge « SURF ! », « SAUVÉ ! » / « EMPORTÉ ! », voile blanc quand l'avalanche arrive sur soi, « 3, 2, 1… GO ! », « L'avalanche part ! », « 1 km : l'avalanche se rapproche ! », gagnant de la manche, fin de partie (Rejouer / Menu). **La caméra reste sur le joueur** ; éliminé, il regarde le premier ou choisit qui regarder (◀ ▶) ; contre des bots, « Passer » donne tout de suite la manche au premier.
- **Masse de neige** (`AvalancheMass.gd`) : dessinée derrière le terrain, sur le relief du Sans fin (même dessin que la maquette) ; Lorem peut la redessiner.
- **Menus** : 5e tuile **AVALANCHE !** dans le menu Solo (image `sprites/ui/menu_solo/solo_avalanche.png`, script `tools/menu_solo/scenes.py`), page de choix (1 à 7 bots, niveau) ; dans le salon Multi, carte « Avalanche ! » en premier (2 joueurs au moins), classement aux manches gagnées au retour.
- **Multi** (`NetSession.gd`, fin du fichier) : l'hôte calcule l'avalanche et l'envoie 10 fois par seconde (`_rpc_av_front`) ; chaque joueur décide lui-même s'il est emporté et le dit à tous (`_rpc_av_out`) ; l'hôte annonce chaque manche (`_rpc_av_round`), relance la suivante (`start_race(…, "avalanche:N")`) et ramène tout le monde au salon (`_rpc_av_back`). Testé avec deux jeux sur la même machine : 3 manches puis retour au salon, mêmes scores des deux côtés.
- **Le Maître du fond retiré** (demande de l'équipe : « pas satisfaits pour l'instant ») : `MasterClone.ENABLED = false`, l'interrupteur des Options est gardé en commentaire. Tout le code et les enregistrements restent dans le projet.

## 152. Version 2.40 : aide à la visée du grappin (cône de sécurité, prises d'abord, contour de la prise visée, tir rattrapé) ; nouvel onglet GRAPPIN des Options (version 2.40)

Demande de l'équipe du 20/12 (captures `20-aide-visee-grappin` validées, puis choix des compléments : « tout ça en option »).

- **Cône de sécurité** (nouveau `src/actors/HookAssist.gd`, appelé par `HookingOnGroundState` / `HookingInAirState` au tir) : si la visée ne touche rien d'accrochable (ou de la roche « no_hook » des cavernes), des rayons sont lancés degré par degré de part et d'autre ; le crochet part vers la meilleure surface accrochable trouvée. Ordre : les **prises** (blocs « poisson », boules de glace, groupe `grapple_hold`) avant les sols et les murs (sinon la pente sous Pinpouin, plus proche, gagnait) ; puis (option) les prises **devant** avant celles de derrière ; puis la plus proche de Pinpouin. Rien ne change quand la visée touche déjà quelque chose d'accrochable. Pas pour les bots d'Avalanche !.
- **Ouverture** (`Settings.hook_assist`, `hook_assist_deg()`) : **Auto** par défaut = 5° sur ordinateur, 10° sur téléphone, 20° en mode enfant ; ou Aucune / 5° / 10° / 15° / 20°.
- **Aide aussi de près** (option, `HookAssist.NEAR_MARGIN` = 40 px) : une surface à moins de 40 px de la ligne de visée compte aussi, pour les tirs courts (5° à 200 px ne font que 17 px). Mesuré à 335 px d'un bloc : 6° et 8° à côté accrochent avec la marge, ratent sans ; 10° ratent toujours.
- **Tir rattrapé** (option, `Player._update_hook_buffer`, `HookAssist.BUFFER_TIME` = 0,15 s) : un crochet lancé alors que rien d'accrochable n'était visé repart vers une surface accrochable qui arrive dans la visée pendant les 0,15 s suivantes, bouton tenu. Mesuré : en fonçant sous un bloc en visant droit vers le haut, accroché avec, raté sans.
- **Contour de la prise visée** (option, nouveau `src/actors/HookHighlight.gd`) : la prise que le grappin attraperait si l'on tirait maintenant s'entoure d'un contour jaune qui respire doucement, quel que soit le style de visée (la flèche par défaut aussi) ; un petit anneau sur un mur ou un plafond.
- **Pointillés** et **Viseur** (`AimIndicator.gd`) : les pointillés vont jusqu'à l'endroit exact où le crochet se plantera, aide comprise (jaunes avec un anneau si ça tiendra, blancs et pâles jusqu'à la portée maximale sinon) ; le viseur montre le même point. L'ancien dessin des pointillés est gardé (`_draw_dots_old`).
- **Options → GRAPPIN** (nouvel onglet) : la visée (style, quand l'afficher, opacité, venus d'AFFICHAGE) puis l'aide à la visée, « Contour de la prise visée », « Les prises devant d'abord », « Aide aussi de près », « Tir rattrapé » (tous activés par défaut).
- Vérifié : tirs réels sous un bloc du Sans fin (sans aide 2° à côté : raté ; 5° : accroché à 2° et 4,5°, raté à 8° ; 10° : accroché à 8° ; 15° : accroché à 13°) ; bot du tuto inchangé (50,08 s, aucune chute).

## 153. Version 2.41 : Avalanche ! — les Pinpouin ne s'arrêtent plus net en se rentrant dedans ; collisions au choix : Aucune (défaut) ou Bousculade (version 2.41)

Retour de l'équipe du 20/12 : « contre les bots, si je leur rentre dedans, je m'arrête net ; au début ils ont tous tendance à me rentrer dedans ».

- **Cause** : dans les scènes des niveaux, le Pinpouin du joueur a `collision_mask = 7` (réglage d'origine : il comprend le calque 1 « player », pour se poser sur d'anciens objets restés sur ce calque), alors que `Player.tscn` dit 6. Les bots (calque 1, masque 6) étaient donc des murs pour le joueur, et lui n'en était pas un pour eux. Mesuré : 1 500 → 0 px/s en rattrapant un bot par derrière.
- **Correction** (`AvalancheMode._setup_collisions`) : tous les Pinpouin d'une partie s'ignorent entre eux (`add_collision_exception_with`, dans les deux sens) ; les bots prennent le même masque que le joueur (ils se posent sur les mêmes objets que lui). Mesuré : le joueur traverse le bot à pleine vitesse (1 495 → 1 478 px/s, l'air seul).
- **Aucune collision** (par défaut, `Settings.avalanche_collision = 0`) : les autres Pinpouin (bots, joueurs en ligne) à 60 % d'opacité et dessinés derrière le tien (`GHOST_ALPHA`, `OTHERS_Z`) ; les noms des bots un rang sur deux plus haut (plus de noms superposés au départ).
- **Bousculade** (option, `_update_bumps`) : deux Pinpouin à moins de 70 px qui se rapprochent s'échangent 30 % de leur écart de vitesse (le plus rapide ralentit, le plus lent est poussé) et font un petit bond (160 px/s) ; jamais de chute ni de figure coupée ; 0,6 s avant une nouvelle bousculade entre les deux mêmes ; rien pendant les 3 premières secondes. Chaque jeu ne s'occupe que de ses Pinpouin (le joueur ; les bots en Solo), avec la position qu'il voit des autres : en Multi, chacun fait sa moitié du choc, sans serveur (vitesse des autres estimée d'une image à l'autre). Mesuré : joueur 1 495 → 1 134 px/s, bot 299 → 657, un seul choc.
- **Réglage** : page Avalanche ! du menu Solo (« Collisions : Aucune / Bousculade ») et Options → Jeu ; en Multi, le choix de l'hôte est envoyé à tous avec la manche (`"avalanche:N:C"`).
- Parties complètes à 7 bots vérifiées dans les deux modes, et en Multi (hôte + invité) avec la bousculade.

## 154. Version 2.42 : nouveaux boutons tactiles (Pinpouin fait l'action), grappin automatique (3 niveaux), guide lumineux (version 2.42)

Demandes de l'équipe du 21/12 (maquettes 21 à 32 dans `maquettes-boutons-tactiles`, validées au fil de la nuit).

- **Nouveaux boutons tactiles** (`TouchControls.gd`, section « [BOUTONS 2.42] » ; nouveau `src/ui/touch/TouchIcons.gd`) :
  - boutons **à plat** : fond sombre translucide, fin contour blanc, une couleur par action (bleu SAUT, or FIGURE, vert PUMP, orange TIRER) ; les **zones à toucher ne changent pas** (mêmes places et rayons que la 2.2) ;
  - **SAUT = une flèche vers le haut** ; en l'air, la flèche **s'enroule en anneau debout** autour de Pinpouin et devient la **FIGURE** (dessin de l'équipe : le devant de l'anneau, du côté où il regarde, descend) ; la transformation prend ~0,15 s ;
  - sur chaque bouton, **Pinpouin blanc (bec orange) fait l'action**, lentement au repos et vite quand on appuie : il saute ; il tourne autour de l'axe de son corps avec l'anneau (tour « pirouette » : il reste tourné dans sa direction un moment) ; **PUMP** = un rectangle arrondi (une pédale) où il pompe dans la pente avec le vent ; en l'air, le PUMP le montre qui descend et se pose ;
  - les icônes prennent la **posture** (ventre, pattes, bec) et la **direction** du vrai Pinpouin ; en l'air, la posture dans laquelle il retomberait (`LandingStyle.icon_pose`, même règle que les atterrissages) ; la pente du PUMP suit le sol (±0,6 rad) ;
  - les images sont les **vrais dessins du jeu** (animations « slide », « feet_ride », « beak_ride »), passés en blanc au lancement (`TouchIcons.pose_texture`, rien d'ajouté ni de supprimé dans les fichiers) ;
  - les boutons qui ne servent à rien **s'effacent** (0,2 s) : pendant une chute ; le PUMP en montée sans grappin (avant : grisé) ; ils restent touchables (un pouce dessus ne lance jamais le grappin) ;
  - **joystick à plat** (disque bleu), sans les flèches courbes autour (« enlève les tourbillons partout ») ; le mot « VRILLE ! » reste ;
  - **TIRER à l'élastique** : entre le point touché et le doigt, deux élastiques qui s'étirent et deviennent orange quand on tire (même distance qu'avant, `PULL_DISTANCE`) ; le bouton du haut montre TIRER (la corde vers la prise) ;
  - mode enfant : gros ▶ et gros SAUT dans le même style ;
  - Options → Jeu : **« Boutons tactiles : Icônes / Texte (avant 2.42) »** (`Settings.touch_look`, l'ancien dessin reste) et **« Icônes animées : Toujours / Quand j'appuie / Jamais »** (`Settings.touch_icon_anim`).
- **Grappin automatique** (nouveau `src/actors/HookAuto.gd`, Options → Grappin, `Settings.hook_auto`) :
  - **Visée auto** : on tire quand on veut, le grappin choisit la meilleure prise (devant et au-dessus d'abord) ;
  - **Tir auto** : le jeu tire seul quand Pinpouin va rater (au-dessus d'un trou en descendant : une prise au-dessus ; vol qui ne retombe sur aucun sol : prise ou plafond) ; le contour jaune s'allume sur la prise 0,3 s avant ; le joueur lâche (grappin ou SAUT) ;
  - **Tout auto** : il tient, lâche au bon moment (règles du pilote : vol qui retombe sur un sol devant, prise dépassée en remontant), passe d'une prise à la suivante, se hisse quand un sol est à côté de la prise, se balance quand il pend sans issue, lâche après 6 s coincé ; escalade quand Pinpouin est coincé au sol sous une prise ;
  - un appui du joueur sur le grappin passe toujours avant l'automatique ; pas pour les bots, ni pendant le pilote du mode enfant, ni dans le dojo (tuto et ceintures : « laisse le dojo comme il est ») ; avec l'option, **« Passer » est là tout de suite** dans les ateliers du tuto et de la ceinture blanche ;
  - les **records** faits avec portent la marque **⚓ grappin auto** (`RaceManager.hook_auto_used`, enregistrée dans le fantôme : HUD, cartes des niveaux, « Reprendre », carte de résultat) ; en **multijoueur et dans Avalanche !**, ⚓ suit le nom (`NetSession.display_name`, champ « hook_auto » de la ligne du joueur) ;
  - mesuré avec un joueur qui ne fait que glisser (▶ tenu, PUMP dans les descentes), « Tout auto » : **Hook you fool ! fini en 97,2 s, 1 chute** (sans : pas fini, 7 chutes, bloqué à 41 km) ; **Gruyère fini en 127,7 s, aucune chute** (sans : pas fini, 26 chutes) ; Flat 64,1 s et Corridor 63,7 s (sans : 64,0 et 63,6) ; Nice Slope 45,5 s (sans : 40,2 : 3 tirs dont il n'avait pas besoin) ; L'Œuf : pas mieux (ce joueur ne fait qu'aller à droite, il se perd dans le zigzag : ce n'est pas le grappin).
- **Guide lumineux** (nouveau `src/ui/race/GuideLights.gd`, Options → Jeu, `Settings.guide_lights` : Auto = en mode enfant, Toujours, Jamais) :
  - il regarde à chaque image ce que ferait un très bon joueur depuis la vraie position de Pinpouin (règles du pilote, des bots et du grappin automatique) ;
  - un **anneau doré se referme** vers le bouton et le touche pile au bon moment (il commence 0,45 s avant) ; puis un **halo** = maintenant (PUMP : tant qu'il faut tenir) ; SAUT au bord des trous ; FIGURE seulement s'il reste au moins 1,2 s de vol ; grappin : un rond doré tapote là où toucher l'écran (sur la ligne Pinpouin → prise) ;
  - **sur PC et à la manette**, la touche s'allume au-dessus de Pinpouin (« ↓ PUMP », « Espace »…) ;
  - **l'aide baisse** : 3 réussites d'affilée d'un geste = lumière discrète, 6 = plus de lumière ; elle revient au premier raté ; pas dans le tuto ni le dojo, pas pendant le pilote du mode enfant.
- Vérifié : vérification de tous les scripts (189 fichiers, aucune erreur) ; captures en jeu de chaque bouton, du guide (téléphone et PC), de l'élastique, du mode enfant et de l'ancien dessin ; bot du tuto inchangé (50,08 s, aucune chute) ; partie d'Avalanche ! contre 3 bots sans erreur.

## 155. Version 2.43 : grappin sans coup de fouet, trajectoire du lâcher, boost des figures réduit et réglable (version 2.43)

Demandes de l'équipe du 22/12 (« on veut enlever le boost coup de fouet du grappin et un peu réduire le boost des figures », puis « 2 en option », « je veux qu'on puisse régler ça dans le mode développeur avec toutes les valeurs possibles » ; captures `34-grappin-2.43-a-valider` validées).

- **Coup de fouet retiré** (`Player.gd`) : nouvelle variable `hook_whip_enabled` (0 par défaut) et `whip_on()` ; `hook_whip()` ne fait plus rien tant qu'elle vaut 0 (plus de gain au lâcher, plus de « COUP DE FOUET ! » / « PARFAIT ! »). Le code et ses réglages restent : panneau F2, « Coup de fouet (retiré en 2.43) : 1 = le remettre ». L'élan ▶ dans la descente du balancier (`hook_swing_push`) et l'air ×0,7 accroché sont gardés.
- **Schéma du balancier** (`SwingGuide.gd`) : sans coup de fouet, plus de zone rose ni blanche ni de « Lâche ! » sur l'arc ; il reste le vert (▶) et le jaune (PUMP, toute sa largeur).
- **Trajectoire du lâcher** (nouveau `src/actors/ReleaseTrajectory.gd`, Options → Grappin, `Settings.hook_trajectory`, coupée par défaut) : accroché et en l'air, des points montrent le vol si l'on lâchait maintenant (gravité + air k·v² comme le jeu, pas de 1/30 s, 4 s au plus, un rayon par pas contre les collisions de Pinpouin) ; anneau vert là où il se pose ; points qui virent à l'orange et s'effacent s'il ne se pose nulle part (vide, mur, plafond) ; tailles fixes à l'écran (la caméra recule beaucoup). Pas sur les bots.
- **Dojo** (`TutorialCoach.gd`) : les pointillés sont montrés d'office pendant BALANCIER, BALANÇOIRE GÉANTE, SAUT DE L'ANGE et LA VAGUE (à la place de la zone rose) ; l'invite « Lâche ! » du balancier n'attend plus l'angle du fouet (dès que Pinpouin passerait l'autre bord).
- **Boost des figures** : `trick_boost_base` 220 → **160** px/s, `trick_boost_per_combo` 90 → **60** px/s. Options → Développeur → **« Boost des figures »** (`OptionsScreen._build_trick_boost`) : boutons Aucun / Doux (100 / 40) / Normal (valeurs de Player.gd) / Comme en 2.42 (220 / 90) / Fort (320 / 130) et trois cases (`SpinBox`, sans maximum : `allow_greater`) pour le boost d'une figure, le boost par figure du combo et la durée. Mêmes valeurs que le panneau F2 (nouvelles fonctions `PhysicsTuner.set_param`, `get_param`, `default_of`, `reset_params` ; section « physique » du cfg) ; curseurs F2 élargis (0-1000, 0-500) et `allow_greater`.
- Vérifié : vérification de tous les scripts (190 fichiers, aucune erreur) ; bots de la ceinture blanche sans coup de fouet : BALANCIER, SAUT DE L'ANGE, BALANÇOIRE GÉANTE réussis du premier coup, épreuve des 5 trous en 24,0 s sans chute (23,8 s avec le fouet) ; LA VAGUE ratée par le bot avec et sans le fouet (limite du bot) ; grappin automatique « Tout auto » : Hook you fool ! 95,9 s / 1 chute, Gruyère 129,4 s / 0 chute ; tuto 50,08 s (inchangé) ; ors inchangés (le bot des médailles ne fait pas de figures en course) ; captures en jeu (dojo, Options).

## 156. Version 2.44 : six niveaux retouchés, boost des figures à 100 / 40, scores remis à zéro (version 2.44)

Demandes de l'équipe du 22/12 (rendus `rendus-niveaux-2.44` validés, puis retours sur ces rendus).

- **Spaghetti** (`SpaghettiGenerator.gd`, `add_spaghetti_funnel`) : les 9 spaghettis du 2e niveau se rejoignent en un TRONC (Hermite, puis replat de 4 500 px) qui mène au **half-pipe**, posé au bout ; l'**arche d'arrivée** est celle du half-pipe (deck de droite). Chaque **brin** part dans la pente de son spaghetti et finit **parallèle au tronc, 250 px au-dessus** (FUNNEL_CLEAR, 5 Pinpouin debout) : retour de l'équipe « coupe les arrivées pour que ceux qui viennent d'en bas puissent passer » ; un brin est aussi coupé dès qu'il passe à moins de 250 px d'un brin plus bas. Les brins ne se croisent jamais (vérifié à la construction). L'ancienne arche flottante (`add_spaghetti_finish`) n'est plus appelée. Or 38,5 → **43 s** (bot : 39,3 à 45,0 s, moyenne 42,3 s sur 8 parties ; une 9e partie bloquée dans les spaghettis eux-mêmes, avant la nouvelle fin).
- **Flat and fun** : nouvelle variable `GroundGenerator.tremplin_drop` (0 partout), **500** dans `LevelRandomFlat.tscn` : la pente de départ descend de 500 px ; bot qui pompe à fond : 413 px de marge sous le plafond (avant 16, il le touchait) ; temps du bot inchangé (57,5 s).
- **Le Gruyère de glace** (`GruyereGenerator.CAVES`) : zone de vide 2 refaite comme les zones 1 et 3 (4 tremplins à -15° en face de 4 rampes d'accueil à 55°, échelle de 3 œufs) ; plus de plongeon, de virage en U ni d'entrée par en dessous (leurs tubes pendaient dans le vide et se croisaient) ; `_add_u_pipe` reste dans le code. Bot « tout auto » : 130,6 s sans chute (avant 129,4 s). Vaut aussi pour le Gruyère surprise (mêmes réglages de cavernes).
- **Gruyère surprise** (`CaveGenerator._curved_ceiling`, `curved_ceilings` mis par le Gruyère surprise seulement) : les plafonds accrochables (glace à stalactites) suivent la courbe des sols au lieu d'une ligne droite ; règles, dans l'ordre : roche de 150 px sous le sol de la galerie du dessus ; galerie d'au moins 400 px (8 Pinpouin debout ; « ne bouche pas les trous ») ; jamais plus bas que l'ancien plafond droit (un plafond plus bas coupait un vol au-dessus d'un trou mortel, vu au bot) ; jamais au-dessus du sol du dessus (s'ils se touchent, fine passerelle, sans fente : des « ouvertures » essayées laissaient une fente où le bot se coinçait). Salles comprises (construites colonne par colonne quand l'option est active ; elles ne tirent aucun nombre au hasard). Prises raccrochées sous leur plafond (`_rehang_holds`). Vérifié sur 32 cavernes tirées au hasard : 0 croisement (plafonds droits : toutes), passage le plus étroit 402 px ; bot « tout auto » : 9 parties finies (113 à 164 s), dont les deux graines qui bloquaient pendant la mise au point. Gruyère de glace et cavernes du créateur inchangés.
- **L'Œuf** (`EggGenerator._add_zigzag_bends`, `_add_u_bend`) : le virage en U de 1.94 (tunnel + demi-cercle) est posé à **chaque** bout du zigzag ; côté œuf, en miroir, en bande de glace en « C ». **Cohérence visuelle** (`_unify_look`) : tout le terrain sauf l'œuf (parois, départ, toboggan, plafond courbe, half-pipe de la fente) prend la tuile pixel art des corniches (tuile_glace, calée sur le monde). Vérifié en mode normal (glisse seule, PUMP tenu, sauts répétés : zigzag descendu sans chute ni zone non prévue) et au pilote du mode enfant (fini en 99 s).
- **Glisse libre 917** : départ en (1 400, -244), dans la pente qui descend vers la droite (avant (604, -267) : on partait à gauche) ; `ChillLoop.boost_skip_before_x` = 1 400 (le 1er boost automatique, dans le creux d'avant, disparaît) ; boost posé à la main `Objects/BoostDepart` en (2 400, 395), au bas de la 1re descente.
- **Boost des figures** : 160 / 60 / 1,6 s → **100 / 40 / 1,0 s** (capture de l'équipe ; durée proposée par Claude : sur la vitesse, la durée ne change que ~5 % entre 0,5 et 2,5 s ; elle règle surtout la traînée rose). Boutons de l'onglet Développeur : Aucun, Doux (60 / 25), Normal, Comme en 2.43 (160 / 60), Comme en 2.42 (220 / 90), Fort.
- **Scores remis à zéro** (`RaceManager._reset_scores_244`, une seule fois, clé `migrations/scores_244`) : meilleurs scores (`scores_v3`), médailles, record du Sans fin effacés ; fantômes (qui portent les meilleurs temps) déplacés dans `user://fantomes_avant_2.44`. Ceintures, options, touches et niveaux créés gardés.
- Outil de test : `PINPOUIN_TEST_SEED` (variable d'environnement, jamais définie en jeu) impose la graine d'une course (bots hors projet).
- Vérifié : vérification de tous les scripts (190 fichiers, aucune erreur) ; tuto au bot 50,08 s (inchangé) ; remise à zéro des scores testée sur une sauvegarde d'essai.

## 157. Version 2.45 : nouveau barème du score (vitesse + style), bonus aussi quand l'arche est sur le half-pipe, chute du toboggan du Spaghetti (version 2.45)

Barème validé par l'équipe le 22/12 après mesures aux bots (doc `claude/bareme-score.md`).

- **Mesures** : Toupie et Étoile ninja 0,62 s en l'air, Carpe 0,82 s, un tour de vrille 0,93 s : 100 et 150 points donnent le même gain par seconde de vol (161), gardés. Les figures ne coûtent pas de temps en course (le boost compense) et Pinpouin vole presque sans arrêt : avec l'ancien barème, les figures faisaient 67 à 81 % du score et le joueur plus lent qui enchaînait les combos gagnait partout.
- **SCORE = VITESSE + STYLE** (`RaceManager`), chaque jauge vaut 3 000 à l'or :
  - `speed_points` : 3 000 × (or ÷ temps) (avant : 3 000 + 100 par seconde sous l'or, de 3 000 à 1 000 jusqu'au bronze, 0 au-delà) ;
  - `style_points` : 3 000 × √(points de figures ÷ or de style) ; points de figures = figures de la course + moitié de celles du bonus (`STYLE_BONUS_SHARE`) ; `STYLE_LINEAR_START` (0) permet d'adoucir le tout début si besoin ;
  - `STYLE_GOLD` par niveau (joueur « complet » mesuré au bot : figures sur chaque saut assez long + moitié du bonus), `STYLE_PER_GOLD_SECOND` = 90 pour les autres (L'Œuf, niveaux du créateur) ;
  - médailles inchangées (temps seul) ; `last_score` contient aussi `style`, `race_tricks`, `bonus_tricks`, `style_gold`.
- **Combo** (`TrickScore.COMBO_MULT`) : × 1 / 1,5 / 2 / 2,5 / 3 au lieu de × nombre d'éléments (5 figures : 1 500 au lieu de 2 500). Le texte reste « COMBO ×<nombre d'éléments> » (ce qu'apprennent le tuto et les ceintures).
- **Ors** : Spaghetti 43 → 45 s, Catapultes 43,5 → 46 s (règle « temps du bot + 8 % », celle que suivent déjà Flat, Corridor et Nice Slope). Défis figures (`TrickAttack.MEDAL_POINTS_GOLD`, 75 % d'un bot qui enchaîne) : 704 3 500 → 8 000, 917 7 000 → 29 500, Half-pipe 5 500 → 14 000.
- **Sauvegardes** : meilleurs scores dans la nouvelle section `scores_v4` (l'ancienne `scores_v3` est ignorée) ; médailles des trois défis figures effacées une fois (clé `migrations/defis_245`) ; médailles des courses gardées. Correctif : `_reset_scores_244` vide aussi les scores déjà chargés en mémoire.
- **Bonus du half-pipe** (`_has_bonus_half_pipe`) : vrai aussi quand l'arche est posée SUR le half-pipe (Spaghetti depuis la 2.44 : régression, plus de bonus ; Gruyère et Gruyère surprise n'en avaient jamais eu).
- **Chute** (`Player._update_fall_and_safe_position`, règle 2 « chute rapide de plus de 4 s ») : ne tue plus s'il y a un sol sous Pinpouin (`_ground_somewhere_below`). Dans le toboggan du Spaghetti 2.44, sauter du bout d'un brin sans pomper en l'air faisait voler plus de 4 s le long de la pente et comptait comme une chute.
- Carte de résultat et bandeau : « vitesse + style » et les points de figures.
- Vérifié : 190 fichiers sans erreur ; carte de résultat capturée (Flat : 3 240 + 1 640 = 4 880) ; scores calculés en jeu identiques au modèle (Spaghetti 43,17 s et 3 000 points de figures : 3 130 + 1 960) ; bonus présent sur les 7 courses ; migration testée sur une sauvegarde d'essai ; tuto au bot 50,08 s, ceinture orange (combos ×3) réussie.

## 158. Version 2.46 : nouvel écran de démarrage (splash, PRESS TO PLAY, menu 1/3 – 2/3) (version 2.46)

Design validé par l'équipe le 22/12 (maquettes 35 à 42, vidéo `boucle-splash-press-to-play-menu.mp4`).

- **`src/screens/AccueilIntro.gd`** (nouveau, ajouté par `MainScreen` par-dessus le menu, une seule fois par lancement : `already_shown`) :
  - **splash** : grand Pinpouin (sprites `main_screen_pinpouin_1/2/3`, animés comme dans le menu) posé sur le bord bas de l'écran, sur le fond gris-bleu de l'accueil (101, 124, 149) ; pas de rond ;
  - il **s'envole en arc** vers sa place au-dessus du logo, le bas du corps s'efface pendant le vol (petit shader), pendant que le logo monte devant ;
  - **accueil** : logo + Pinpouin, bouton d'origine `press_to_play_2` (`press_to_play_3` quand on appuie) et un texte selon l'appareil : « Touche l'écran pour jouer » (tactile), « Appuie sur Ⓐ pour jouer » (manette), « Appuie sur une touche pour jouer » (clavier/souris) ; il change si on change de manette ;
  - **appui** : le logo glisse vers sa place du menu, le fond uni s'efface sur la scène du menu, les boutons montent ; un appui pendant le splash le passe.
- **`MainScreen.gd`** : menu en **1/3 – 2/3** : en haut `BlocTitre` (logo + Pinpouin, mêmes sprites, découpés au même cadre que l'intro pour que le passage soit sans saut) ; en dessous `Actions` (SOLO / MULTI, Reprendre, Créer des niveaux | Options, un peu plus grands). Nouvelles fonctions `title_block_rect`, `set_intro_alpha`, `intro_done`. L'ancienne intro `SplashIntro.gd` n'est plus appelée (fichier gardé).
- **Écran de lancement** (`project.godot`) : fond de la même couleur, sans image (`boot_splash/show_image=false`, chemin de l'image gardé). **Android 12+** : le fond de l'icône adaptative, que le système utilise aussi pour son propre écran de lancement, passe à la même couleur (`assets/android/fond_splash_432.png`, réglé dans le préréglage d'export Android : `launcher_icons/adaptive_background_432x432`. Comme `export_presets.cfg` n'est pas dans le dépôt, refaire ce réglage dans Projet > Exporter > Android > Launcher Icons). L'orientation de l'icône à cet instant est décidée par Android, pas par le jeu.
- Vérifié : 191 fichiers sans erreur ; captures en jeu en 1600×900 (clavier, manette), 2340×1080 (tactile) et 1280×1024 ; ligne « Reprendre » présente ; retour au menu sans rejouer l'intro.

## 159. Version 2.47 : Pinpouin arrive en glissant, arrêt calé sur le ding du jingle (version 2.47)

Variante « G1 » choisie par l'équipe le 22/12 parmi les vidéos `44-son-cale-sur-image` (A, B, C, G1, G2, G3).

- **Constat** : le jingle de Léo (`titre_start_01`, 1,8 s) fait ~1 s de souffle de vent qui descend, puis le « clac / ding » du grappin attaque à **1,075 s**. Joué au début de l'intro, ce ding tombait pendant que Pinpouin était déjà posé et que rien ne bougeait.
- **`AccueilIntro.gd`** : au lieu de monter depuis le bas (`RISE`, gardé, plus utilisé), Pinpouin **entre par la gauche en glissant** sur le bord bas de l'écran (`GLIDE_START` 0,12 s), freine en se penchant en arrière (`GLIDE_LEAN` 6°, pivot sous l'écran, enfoncé d'autant dans le bord pour que la coupure du dessin reste cachée) et **s'arrête pile à `GLIDE_STOP` = 1,075 s**, sur le ding, avec un petit rebond amorti (`GLIDE_BOUNCE`). Une **gerbe de neige** en gros pixels part de l'arrière du ventre (`_update_snow`, `_draw_snow` ; 260 grains, plus nombreux au freinage, bouffée plus haute à l'arrêt), dessinée derrière lui. Le son n'est pas modifié : son souffle dure exactement la glissade. La suite (envol à 1,9 s, PRESS TO PLAY à 3,3 s, menu) est inchangée.
- Vérifié : 191 fichiers sans erreur ; enregistrement dans le jeu (attaque du ding à 1,071 s, Pinpouin arrêté à 1,07 s).

## 160. Version 2.48 : page « Physique » dans Options → Développeur (tous les réglages, dont la chute mortelle) ; plus de texte sous PRESS TO PLAY (version 2.48)

Liste des réglages validée par l'équipe le 22/12 (groupes A à H, « Anciens réglages » repliés en bas, atterrissages compris).

- **Accueil** (`AccueilIntro.gd`) : le texte selon l'appareil sous PRESS TO PLAY (2.46) n'est plus affiché (`SHOW_HINT = false`, code gardé) ; le bloc logo + PRESS TO PLAY se recentre.
- **`PhysicsTuner.gd`** : `DEV_GROUPS` (77 réglages : [identifiant, libellé, min, max, pas, cible, propriété]), `dev_get`, `dev_set` (appliqué tout de suite à tous les pingouins du groupe « player », mémorisé dans `pinpouin.cfg`, section `physique`, la même que le F2), `dev_default` (valeur du code, lue sur le premier pingouin, sinon sur une copie neuve du script jamais ajoutée à la scène), `dev_reset_all`, `dev_copy_text`. Cibles : Pinpouin, `LandingStyle`, `Chain`, états `in_air`, `crashing`, `hooking_in_air`, `hooking_on_ground`. `apply_to` applique les réglages de Player.gd en respectant leur type (vrai/faux, entier), puis `_apply_dev` (en différé) ceux des morceaux. `fall_death_margin` changé en jeu décale aussitôt la limite de chute du niveau.
- **`OptionsScreen.gd`** (`_build_physics_dev`) : section « Physique (tous les réglages) » sous « Boost des figures » : « Tout par défaut », « Copier les réglages » (réglages changés marqués d'une étoile avec leur valeur d'origine), groupes repliables, pour chaque réglage son nom, sa valeur d'origine, un curseur et une case sans limite.
- **Constantes devenues variables (mêmes noms, mêmes valeurs)** pour être réglables : `Player.gd` (`HARD_CAP_SPEED`, `HARD_CAP_SPEED_HOOKED`, `SMOOTH_KINK_MAX_DEG`, `PUMP_UPHILL_DEG`, `PUMP_WALL_DEG`, `WALL_JUMP_PUSH`, `DOOMED_LOOKAHEAD`), `LandingStyle.gd` (`CRASH_ANGLE_DEG`, `FEET_ANGLE_DEG`, `BEAK_START_DEG`, `MANUAL_MIN_DEG`, `MANUAL_MAX_DEG`, `TAIL_FALL_DEG`, `TAIL_TO_BELLY_DEG`, `FEET_MIN_SPEED`, `FEET_SLOW_TIME`, `FEET_UNSTABLE_RATE`, `FEET_TERRAIN_GAIN`, `BEAK_RIDE_ACCEL`, `BEAK_TURBO_MAX_SLOPE`, `MIN_AIR_TIME`), `CrashState.gd` (`ROLL_DECEL`, `ROLL_MAX_TIME`, `BOUNCE_E`, `ROLL_KEEP`, `DIZZY_TIME`), `Chain.gd` (`distance_max`, `distance_max_stretch`, `SPEED`), `HookingInAirState.gd` (`ROPE_MIN_LENGTH`, `CHAIN_PULL`, `SWING_PUMP_ACCEL`, `SWING_PUMP_MAX`), `HookingOnGroundState.gd` (`CHAIN_PULL`).
- **Nouvelle variable** `Player.ground_check_depth` (6000) : profondeur du rayon qui cherche un sol sous Pinpouin quand le niveau n'a pas de fond (règles 2 et 3 de la chute ; 6000 était écrit en dur aux deux endroits).
- Vérifié : 191 fichiers sans erreur ; les 77 valeurs d'origine lues sans pingouin = celles lues sur un pingouin en jeu (0 écart) ; réglages appliqués aussitôt (LandingStyle, chaîne, états, saut, réapparition), gardés au niveau suivant, remis par « Tout par défaut » ; captures de la page et de l'accueil.
