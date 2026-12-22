extends CharacterBody2D
# =============================================================================
#  Player.gd — le pingouin ninja
# -----------------------------------------------------------------------------
#  [MIGRATION GODOT 4.7]
#   - KinematicBody2D  -> CharacterBody2D
#   - export / onready  -> @export / @onready
#   - move_and_slide(v) -> la vitesse passe par la propriété `velocity`.
#     ATTENTION : en Godot 4 (mode "floating"), move_and_slide() NE MODIFIE
#     PLUS la vitesse après une collision (seule la position glisse).
#     En Godot 3, la vitesse renvoyée était "glissée" le long de chaque
#     normale de collision. On reproduit donc ce comportement à la main dans
#     _apply_godot3_slide() pour garder EXACTEMENT les sensations du jeu.
#
#  [FIX VITESSE -> 0]  (bug prioritaire)
#   Cause principale identifiée : les "collisions fantômes". Le sol généré est
#   un grand polygone concave que le moteur découpe en morceaux convexes.
#   Les arêtes INTERNES entre ces morceaux renvoient parfois une normale
#   quasi horizontale ; en Godot 3 `velocity.slide(normale)` annulait alors
#   toute la vitesse horizontale EN UNE SEULE FRAME.
#   Corrections (en couches, pour être robuste) :
#     1. Les sols générés utilisent maintenant des collisions en "segments"
#        (plus d'arêtes internes) -> voir sol.gd / HalfPipe.gd / Tremplin.gd.
#     2. Filtre anti-arête-fantôme ici : si une collision aux pieds donne une
#        normale incohérente avec le sol mesuré par les 2 raycasts, on utilise
#        la normale du sol à la place.
#     3. Amorti d'atterrissage : retomber "contre" une pente (fond de vallée)
#        effaçait toute la vitesse qui rentrait dans le sol (900 -> 60 px/s
#        en une frame). Une partie (landing_speed_keep = 75 %, 50 % avant la 1.24) est rendue le
#        long de la pente. Mettre landing_speed_keep à 0 = comportement d'origine.
#     4. Garde anti-NaN (le swing du grappin pouvait produire des NaN).
#     5. Diagnostic : si la vitesse s'effondre quand même, un message
#        "[SPEED DROP]" explique la cause dans la console (désactivable via
#        debug_speed_drop). Les chocs contre un plafond/mur réel restent normaux.
#   Autres causes corrigées ailleurs : conflit de touche Shift (pull/trix)
#   dans InAirState.gd, freinage "idle" trop brutal dans OnGroundState.gd.
#
#  [MORT / RESPAWN]  (nouveau)
#   Chute infinie gérée : sous le point le plus bas du niveau (+ marge), ou
#   après une chute rapide trop longue (max_fall_time), le pingouin
#   réapparaît là où il glissait au sol ~2 s avant sa chute, AVEC l'élan
#   qu'il avait à ce moment-là (pour pouvoir retenter le saut). Chaque mort
#   successive rembobine un peu plus loin. respawn_on_death = false donne
#   un "game over" (rechargement du niveau) à la place.
# =============================================================================

# --- Signaux ajoutés (mort / respawn) : utiles pour l'UI ou le son plus tard ---
signal died
signal respawned
## [ATTERRISSAGES 1.40] émis à chaque atterrissage : "feet" (debout),
## "nose" (bec en avant) ou "crash" (sur le dos). Écouté par TrickScore.
## [ATTERRISSAGES 1.41] + "belly" : à plat, sur le ventre (glisse d'origine).
signal landed(style: String)
## [SENSATIONS 2.8] Vrai choc à l'atterrissage (les pattes touchent le sol en
## arrivant vite vers lui). normal_speed = vitesse vers le sol au moment du
## choc (px/s, au moins landing_impact_min). Écouté par GameFeel (vibration,
## secousse de caméra, tassement, gerbe de neige) ; ne change rien à la glisse.
signal hard_landing(normal_speed: float)
## [ATTERRISSAGES 1.40] style d'atterrissage, posture debout / à plat ventre,
## chute en roulade et explosion de neige : voir src/actors/LandingStyle.gd
var landing: LandingStyle = null

@export var stomp_impulse: = 500.0
var facing: int = 1
var _states: StateMachine
@onready var animated_sprite = $"AnimatedSprite2D"  # [MIGRATION] nœud renommé AnimatedSprite -> AnimatedSprite2D
#var snap: Vector2 = Vector2.DOWN
#onready var floor_detector: RayCast2D = $"FloorDetector"
#onready var rotator: = $"Rotator"

@export var pump_accel_factor = 1.3

@onready var chain: = $Chain
var chain_velocity := Vector2(0,0)
@onready var chain_length = 0
@export var chain_fixed: bool = false

# from Actor
# [SANS PLAFOND 1.68] Demande de l'équipe : « enlever tous les plafonds,
# 100 % air + glace ». Ces deux plafonds (par axe) ne sont PLUS appliqués
# par défaut ; on garde les noms pour pouvoir les remettre (hard_speed_caps).
const SUPER_MAX_SPEED = Vector2(3000, 3000)
const MAX_SPEED_HOOKED = Vector2(1000,1000)
## [1.68] Plafonds proposés si on les remet (hard_speed_caps = true), sur la
## vitesse TOTALE (et plus axe par axe) : un peu au-dessus des limites
## théoriques air + glace. Chute libre : √(g/k) ≈ 4800 px/s -> 5000.
## Grappin : balancier à corde maximale (2000 px), √(2·g·2L) ≈ 2530 -> 2600.
# [DEV PHYSIQUE 2.48] HARD_CAP_SPEED : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var HARD_CAP_SPEED := 5000.0
# [DEV PHYSIQUE 2.48] HARD_CAP_SPEED_HOOKED : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var HARD_CAP_SPEED_HOOKED := 2600.0
## [1.68] false = 100 % air + glace (aucun plafond) ; true = plafonds
## HARD_CAP_SPEED / HARD_CAP_SPEED_HOOKED sur la vitesse totale.
@export var hard_speed_caps: bool = false
const MIN_SPEED_HOOKED = Vector2(200,200)
@export var max_speed: = Vector2(700, 600)  # Vector2(1000, 600) // 500 ?
@export var max_speed_chain: = Vector2(14, 20) # Vector2(50, 60)  # Vector2(1000, 600)
@export var gravity: float = 800.0

var _velocity: Vector2 = Vector2.ZERO

# from OnGroundState
@export var accel_factor_pump = 1.3
@export var velocity_max_idle = 100  # velocity min for running state
## [CHUTE PHYSIQUE 2.14] vitesse juste AVANT le dernier move_and_slide() : à
## l'image d'un atterrissage, c'est encore la vitesse qui rentre dans le sol
## (move_and_slide l'annule ensuite). CrashState s'en sert pour le rebond.
var pre_move_velocity := Vector2.ZERO
@export var max_running_velocity = 500  # velocity max for running state

var is_on_ground: bool = false
var is_almost_on_ground: bool = false
@onready var ground_detector_right: = $GroundDetectorRight
@onready var ground_detector_left: = $GroundDetectorLeft
#onready var test_raycast = $TestRaycast
@onready var coyote_timer  # initalise dans ready pour get nom de scene actuelle : = get_node("/root/LevelChill704/Player/StateMachine/CoyoteTimer")

@onready var anim_player = $AnimationPlayer

var direction: Vector2

@export var DEBUG_CAM: bool = false
@onready var camera: = $Camera2D

# [AVALANCHE 2.39] Pinpouin joué par un bot (mode « Avalanche ! ») :
#  - is_bot : posé par AvalancheMode AVANT add_child (donc avant _ready) ;
#    un bot n'est PAS dans le groupe "player" (la caméra, le HUD, l'arrivée,
#    les sensations… ne s'occupent que du vrai joueur), mais dans "avalanche_bot" ;
#    sa caméra est éteinte et il ne fait aucun bruit (Sfx.silent).
#  - inp : la « manette » de ce Pinpouin (PlayerInput.gd). Pour le joueur, elle
#    relit simplement Input (rien ne change) ; pour un bot, son cerveau appuie.
var is_bot := false
var inp := PlayerInput.new()
# [VISÉE 2.40] tir tamponné : le crochet lancé tiendra-t-il ? (posé par les
# états du grappin au tir, avec HookAssist) et depuis combien de temps il vole
var hook_will_hold := true
var hook_shot_t := 0.0
@export var running_speed = 500

# =============================================================================
#  [PHYSIQUE 1.10] Réglages de vitesse (retours de test de la 1.8)
#  Constats mesurés en simulation (pingouin lancé à 1500 px/s sur le tuto) :
#   - maintenir « avancer » FREINAIT : la vitesse était ramenée vers
#     running_speed (500), au sol comme en l'air : 1500 -> 700 px/s en 3 s ;
#   - le pump PLAFONNAIT la vitesse à max_speed × 1,4 = 980 px/s : atterrir
#     vite puis pumper faisait perdre d'un coup 500 px/s ;
#   - au-delà de 980, le pump ne donnait plus aucun boost.
#  => il valait mieux rester en l'air sans rien toucher. Nouvelles règles :
#   - « avancer » accélère jusqu'à running_speed, mais ne freine JAMAIS un
#     pingouin plus rapide qui va dans le même sens ;
#   - le pump accélère le long de la pente (beaucoup en descente, un peu en
#     montée) jusqu'à pump_max_speed, et ne fait jamais perdre de vitesse ;
#     chaque nouvel appui donne une petite impulsion (sensation de boost) ;
#   - au-dessus de ground_max_speed (sol) / air_max_speed (air), un léger
#     frottement ramène doucement la vitesse : plus de plafond brutal.
#  Toutes ces valeurs se règlent en jeu (panneau F2, cf. PhysicsTuner.gd).
# =============================================================================
## Accélération du pump (px/s²), sur terrain plat.
@export var pump_accel: float = 450.0
## Bonus en descente : × la composante de la gravité le long de la pente.
@export var pump_slope_bonus: float = 1.5
## Efficacité du pump en montée (0 = aucun effet, 1 = comme sur le plat).
@export var pump_uphill_factor: float = 0.35
## Impulsion (px/s) à chaque nouvel appui sur pump.
@export var pump_impulse: float = 90.0
## [PUMP PUISSANCE 1.68] Ce n'est plus un plafond : en dessous, le pump
## est celui d'avant (force limitée) ; au-dessus, il devient une PUISSANCE
## (gain = P ÷ v) réglée pour que, sur le plat, à cette vitesse, il compense
## juste l'air et la glace : c'est la vitesse d'ÉQUILIBRE du pump sur le
## plat. Plus vite, il donne de moins en moins mais ne s'arrête jamais.
## Ancien rôle (jusqu'à 1.67) : « le pump n'accélère plus au-delà ».
## [PHYSIQUE RÉELLE 1.49] 1450 -> 1650 : avec la résistance de l'air, la
## pente ne pousse plus au-delà de l'ancien plafond ; le pump (le geste du
## joueur) doit pouvoir rendre la vitesse d'approche d'avant aux trous du
## Sans fin (~1550-1630 px/s). Réglé aux bots : trou « grappin » 22/23.
@export var pump_max_speed: float = 1650.0
## Au sol, au-delà de cette vitesse, frottement doux.
@export var ground_max_speed: float = 1450.0
## En l'air (hors grappin), au-delà de cette vitesse, frottement doux.
@export var air_max_speed: float = 1750.0
## Part de l'excédent de vitesse perdue par seconde au-dessus des plafonds.
@export var over_speed_drag: float = 1.5
## Traînée visuelle derrière le pingouin à partir de cette vitesse (0 = jamais).
@export var speed_trail_from: float = 1200.0

# =============================================================================
#  [PHYSIQUE RÉELLE 1.49] Résistance de l'air + frottement de glisse
# -----------------------------------------------------------------------------
#  Décision de l'équipe (21/11), après l'enquête « ralentissements » (section
#  58 de MIGRATION_GODOT4.md) : partir de principes physiques plutôt que des
#  deux plafonds « doux » ci-dessus (1450 au sol, 1750 en l'air).
#  Ces plafonds freinaient fort d'un coup en touchant le sol après un saut
#  (ex. 1990 -> 1566 px/s en 1,5 s, même en descente), et freinaient pareil
#  sur le plat et dans une descente raide.
#
#  Maintenant, deux forces, comme sur une vraie piste :
#   1. RÉSISTANCE DE L'AIR, en k·v² (k par unité de masse), opposée à la
#      vitesse, la MÊME au sol et en l'air : plus de changement de règle à
#      l'atterrissage. Avec la gravité, elle crée toute seule une vitesse
#      limite qui dépend de la pente :   v_lim = √(g·sin θ / k).
#      On ne règle pas k directement (peu parlant) mais `drag_terminal_speed`,
#      la vitesse limite sur une pente de 10° (DRAG_REF_SLOPE_DEG) :
#          k = g·sin(10°) / drag_terminal_speed²
#      Avec 2000 px/s (défaut, réglé aux bots) : ~1790 px/s sur 8° (pente
#      typique mesurée aux bots), ~2440 sur 15°, ~2830 sur 20° POUR L'AIR
#      SEUL. [1.62] Avec le frottement de glisse (point 2 ci-dessous), la
#      vraie vitesse d'équilibre au sol est un peu plus basse : ~1660 sur 8°,
#      ~1880 sur 10°, ~2350 sur 15°, ~2730 sur 20° (vérifié en intégrant
#      l'équation ; c'est ce que montre le repère du compteur F3) ; sur le plat
#      on ralentit doucement (~73 px/s² à 1450 px/s, ~140 px/s² à 2000 px/s,
#      contre ~800 px/s² avec l'ancien frein après un gros saut).
#      k est recalculé à partir de `gravity` : si l'équipe change la gravité
#      dans le panneau F2, la vitesse limite affichée reste vraie.
#   2. FROTTEMENT DE GLISSE au sol (Coulomb) : décélération constante
#      μ·g·cos θ, opposée à la vitesse, qui ne la fait jamais changer de sens.
#      Très faible sur la glace (`ground_friction` = μ = 0,02 -> 16 px/s²) :
#      il sert surtout à ce que Pinpouin finisse par s'arrêter sur le plat.
#  Le grappin garde sa propre physique (HookingInAirState) : rien ici
#  pendant HOOKING, comme avant.
#  Le PUMP n'est volontairement PAS physique (il ajoute de l'énergie) : c'est
#  le geste du joueur pour garder ou prendre de la vitesse.
#  Le boost des figures [1.30] est préservé : pendant le boost, l'air ne
#  freine que la vitesse « hors boost » (voir _apply_soft_speed_caps).
#  `realistic_physics` = 0 remet exactement l'ancien système (plafonds doux
#  ci-dessus) : interrupteur dans le panneau F2 pour comparer en jouant.
#  (C'est un float et pas un bool : le panneau F2 ne règle que des nombres.)
# =============================================================================
## 1 = physique réelle (air + frottement) ; 0 = anciens plafonds doux (1.10).
@export var realistic_physics: float = 1.0
## Vitesse limite (px/s) atteinte tout seul sur une pente de 10° (règle l'air).
## Réglée aux bots (section 59 de MIGRATION_GODOT4.md) : 1600 freinait trop les
## sauts et le plat ; 2000 = ~1790 sur 8°, ~2440 sur 15°, ~2830 sur 20° (air
## seul ; avec le frottement de glisse : ~1660 / ~2350 / ~2730, voir [1.62]).
@export var drag_terminal_speed: float = 2000.0
## Coefficient de frottement de glisse au sol (μ, glace : très faible).
@export var ground_friction: float = 0.02
## Pente de référence pour drag_terminal_speed (degrés).
const DRAG_REF_SLOPE_DEG := 10.0

# =============================================================================
#  [GRAPPIN SANS FREIN 1.53] Option d'essai (panneau F2) — ACTIVÉE PAR
#  DÉFAUT depuis la 1.96 (voir le bloc [1.96] plus bas)
# -----------------------------------------------------------------------------
#  Enquête 1.48 : à l'accroche du grappin, Pinpouin perd souvent un tiers de
#  sa vitesse en une image (HookingInAirState.swing efface la vitesse dans
#  l'axe de la corde, même quand il fonce vers la prise). Avec 1, à l'image
#  de l'accroche, cette vitesse est réorientée le long du balancier au lieu
#  d'être effacée (progressivement selon l'angle d'arrivée).
#  Pas activée par défaut : aux bots, garder la vitesse changeait beaucoup
#  le comportement du grappin selon l'angle d'arrivée (Pinpouin envoyé à la
#  verticale, ou dans le bloc de glace accroché ; grappin double du Sans fin
#  7/16 au lieu de 18/19). À essayer en jouant avant de décider.
#  (Un float et pas un bool : le panneau F2 ne règle que des nombres.)
# =============================================================================
#
#  [GRAPPIN SANS FREIN PAR DÉFAUT 1.96] Choix de Manu (point du 28/11) :
#  après l'avoir essayé, il préfère que la vitesse en l'air et la vitesse à
#  l'accroche soient les mêmes, sans ralentissement. Valeur par défaut
#  passée de 0.0 à 1.0. Le seul trou qui en souffrait aux bots (grappin
#  double du Sans fin, 1/13) a été corrigé dans EndlessGenerator (2e prise
#  plus haute) ; médailles remesurées en 1.96. Le panneau F2 permet toujours
#  de revenir à l'ancien grappin (0).
## 1 = garder la vitesse à l'accroche du grappin (défaut depuis 1.96) ; 0 = ancien grappin.
@export var hook_keep_speed: float = 1.0

# =============================================================================
#  [BOOST FIGURE 1.30] Une figure réussie donne de l'élan (idée de Manu, façon
#  Alto's Odyssey). Au moment où les points d'un saut sont gagnés (atterrissage
#  propre, cf. TrickScore.bank()), le pingouin reçoit une poussée dans le sens
#  de sa vitesse, plus forte avec le combo. Pendant trick_boost_time secondes,
#  les plafonds de vitesse « doux » sont relevés d'autant (sinon le frottement
#  au-dessus de la vitesse max mangerait le boost) et la traînée devient rose.
#  Partout (courses, Chill, Sans fin). Réglable avec F2.
# =============================================================================
# [FIGURES 2.43] Demande de l'équipe (22/12) : « un peu réduire le boost des
# figures », valeurs proposées et validées : +220 -> +160 px/s pour une
# figure, +90 -> +60 par figure de combo en plus (environ un tiers de moins).
# Réglables dans Options -> Développeur -> « Boost des figures » (n'importe
# quelle valeur, enregistrée avec les réglages du panneau F2), et au F2.
#   avant : « trick_boost_base = 220.0 » et « trick_boost_per_combo = 90.0 »
# [FIGURES 2.44] Encore réduit (équipe, 22/12, capture de l'onglet
# Développeur) : +100 px/s pour une figure, +40 par figure de combo en plus,
# pendant 1,0 s (durée proposée par Claude : sur la vitesse, la durée compte
# très peu, ~5 % entre 0,5 et 2,5 s ; elle règle surtout la traînée rose, qui
# ne déborde plus sur le saut suivant).
#   avant (2.43) : 160 / 60 / 1,6 s
## Poussée pour une figure seule (px/s).
@export var trick_boost_base: float = 100.0
## Poussée en plus par figure supplémentaire du combo (px/s).
@export var trick_boost_per_combo: float = 40.0
## Durée pendant laquelle la vitesse max est relevée (s).
@export var trick_boost_time: float = 1.0
# =============================================================================
#  [GRAPPIN SPEEDRUNNERS 2.25] Le grappin fait GAGNER de la vitesse, façon
#  SpeedRunners (demande de l'équipe du 19/12, plan 6-grappin-speedrunners
#  validé) :
#   1. accroché, l'air freine moins (hook_air_drag_factor × la résistance
#      normale) ;
#   2. tenir la flèche dans le sens du mouvement pendant la DESCENTE du
#      balancier pousse Pinpouin le long de l'arc (hook_swing_push, px/s²),
#      voir HookingInAirState.swing() ;
#   3. « coup de fouet » au lâcher : lâcher en remontant vers l'avant (angle
#      de la vitesse entre hook_whip_min_deg et hook_whip_max_deg au-dessus de
#      l'horizontale) donne +hook_whip_bonus de vitesse (au plus
#      hook_whip_cap px/s) ; au milieu de la fenêtre (« PARFAIT ! »), le bonus
#      et le plafond « parfait ». Ce gain n'est pas freiné par l'air pendant
#      hook_whip_time secondes et la traînée devient rose (même mécanique que
#      le boost des figures). Voir hook_whip() plus bas.
#  Tout est réglable au panneau F2. Settings.old_hook (options > Développeur)
#  remet l'ancien grappin pour comparer (provisoire).
# =============================================================================
# [CALIBRAGE 2.26] plan « 7-plafond-balancier-calibrage » validé par l'équipe
# (19/12, « deux fois moins de boost qu'une figure ») : en 2.25 le gain était
# un POURCENTAGE de la vitesse (+25 %, soit ≈ +300 px/s à 1200 px/s : plus
# qu'une figure, +220, et de plus en plus fort en allant vite). Maintenant un
# gain FIXE : +110 px/s (½ figure), +160 au « PARFAIT ! » ; et les deux autres
# aides baissées pour qu'un balancier bien fait (élan + air + fouet) rapporte
# à peu près UNE figure au total : élan ▶ 300 -> 150 px/s², air ×0,4 -> ×0,7.
# Les anciens réglages en % (hook_whip_bonus, hook_whip_cap, …) sont
# remplacés par hook_whip_gain / hook_whip_perfect_gain (nouveaux noms : un
# réglage F2 enregistré en 2.25, en %, ne doit pas être relu comme des px/s).
## Part de la résistance de l'air gardée pendant qu'on est accroché (1 = comme avant).
@export var hook_air_drag_factor: float = 0.7
## Poussée le long de l'arc en tenant ▶/◀ dans la descente du balancier (px/s²).
@export var hook_swing_push: float = 150.0
# [GRAPPIN 2.43] COUP DE FOUET RETIRÉ (demande de l'équipe, 22/12 : « on veut
# enlever le boost coup de fouet du grappin »). Le code reste en place (pour
# comparer, ou le remettre un jour) mais il ne fait plus rien tant que
# hook_whip_enabled vaut 0 : plus de gain au lâcher, plus de « COUP DE FOUET ! »
# ni de « PARFAIT ! », plus de zone rose dans le schéma du balancier.
# L'élan ▶ dans la descente du balancier (hook_swing_push) et l'air ×0,7
# accroché sont GARDÉS (choix validé : c'est Pinpouin qui pousse, comme sur
# une balançoire, pas une prime cachée au lâcher).
# Pour le remettre : panneau F2, « Coup de fouet (retiré en 2.43) » sur 1.
## 1 = coup de fouet actif (comme en 2.25-2.42), 0 = retiré (défaut 2.43).
@export var hook_whip_enabled: float = 0.0
## Coup de fouet : gain de vitesse (px/s, la moitié du boost d'une figure).
@export var hook_whip_gain: float = 110.0
## Coup de fouet « PARFAIT ! » : gain de vitesse (px/s).
@export var hook_whip_perfect_gain: float = 160.0
## [CALIBRAGE 2.26] vitesse minimum pour un coup de fouet (px/s). Vu sur la
## vidéo de l'équipe : « PARFAIT ! » en grimpant la FALAISE presque à l'arrêt ;
## avec un gain fixe ce serait un vrai bond. En dessous : lâcher normal.
@export var hook_whip_min_speed: float = 700.0
## [CEINTURE 2.26] Schéma du balancier (SwingGuide.gd) dessiné partout, pas
## seulement dans le dojo : 1 = oui (panneau F2, pour les tests), 0 = non.
@export var hook_guide_everywhere: float = 0.0
## [CEINTURE 2.27] Corde de longueur fixe (pas de petite traction élastique
## vers le crochet, sauf en tirant). Mis à vrai par TutorialCoach pendant
## l'atelier BALANÇOIRE GÉANTE seulement : la traction élastique raccourcit
## la corde d'environ 125 px/s, et en se balançant plusieurs fois (pomper à
## chaque passage) Pinpouin finissait collé sous le bloc (vu au bot : corde
## de 540 à 330 px en 1,3 s). Partout ailleurs : faux, rien ne change.
var hook_keep_rope := false
## Fenêtre d'angle du coup de fouet (degrés au-dessus de l'horizontale) et
## fenêtre « parfait » au milieu. En mode enfant, la fenêtre normale est
## élargie à hook_whip_kid_min_deg..hook_whip_kid_max_deg.
@export var hook_whip_min_deg: float = 15.0
@export var hook_whip_max_deg: float = 50.0
@export var hook_whip_perfect_min_deg: float = 28.0
@export var hook_whip_perfect_max_deg: float = 38.0
@export var hook_whip_kid_min_deg: float = 5.0
@export var hook_whip_kid_max_deg: float = 65.0
## Durée pendant laquelle le gain du coup de fouet n'est pas freiné (s).
@export var hook_whip_time: float = 0.8
## Signal pour l'affichage (« COUP DE FOUET ! » / « PARFAIT ! »), le tuto, les bots.
signal hook_whipped(amount: float, perfect: bool)

## [GRAPPIN SPEEDRUNNERS 2.25] Nouveau grappin actif ? (faux si l'équipe a
## remis l'ancien dans les options > Développeur)
func new_hook() -> bool:
	return not Settings.old_hook

var _trick_boost_left: float = 0.0     # temps restant du boost en cours
var _trick_boost_extra: float = 0.0    # px/s ajoutés aux plafonds pendant le boost

# [BOOST 1.65] Turbo des zones de boost (BoostArea.gd, façon Trackmania) :
# une ACCÉLÉRATION (px/s²) dans le sens de la flèche, donnée tant qu'on est
# dans la zone puis pendant boost_time secondes. Voir pad_boost().
var _pad_boost_left: float = 0.0       # temps restant du turbo (s)
var _pad_boost_time: float = 0.0       # durée totale (pour l'atténuation finale)
var _pad_boost_accel: float = 0.0      # accélération du turbo (px/s²)
var _pad_boost_dir: Vector2 = Vector2.RIGHT   # sens de la flèche (monde)
var _pad_boost_ground: bool = true     # boost de sol (suit la pente) ou d'air
var _pad_boost_color: Color = Color.WHITE     # couleur de la flèche (traînée)

# =============================================================================
#  [NEIGE 1.31] Gerbe de neige et d'éclats de glace derrière Pinpouin AU SOL
#  (demande de Manu). Elle grossit avec la vitesse : 3 gerbes empilées
#  s'allument l'une après l'autre (légère, moyenne, forte) aux vitesses
#  snow_spray_speeds, et la taille / la projection des grains augmentent en
#  continu. Grains blancs (neige) et bleu clair (glace), carrés de quelques
#  pixels pour coller au pixel art. Rose pendant un boost de figure.
#  En l'air, c'est la traînée (Line2D) d'avant qui reste.
#  Dessinée en code (CPUParticles2D : marche aussi dans la version navigateur).
# =============================================================================
## Vitesses (px/s) où s'allument les gerbes légère, moyenne et forte ([] = jamais).
@export var snow_spray_speeds: Array[float] = [220.0, 650.0, 1100.0]
## Grains par gerbe (chaque gerbe en émet autant par durée de vie).
@export var snow_spray_amount: int = 28
var _sprays: Array = []                 # les 3 CPUParticles2D

# =============================================================================
#  [FIX VITESSE -> 0] Réglages du filtre anti-collision-fantôme
# =============================================================================
## Active le filtre qui ignore les normales "fantômes" des arêtes internes.
@export var ghost_collision_filter: bool = true
## Écart d'angle max (degrés) toléré entre la normale de collision et la
## normale du sol mesurée par les raycasts. Au-delà => arête fantôme.
@export var ghost_normal_max_angle_deg: float = 35.0
## Affiche "[SPEED DROP] ..." dans la console si la vitesse s'effondre.
@export var debug_speed_drop: bool = true
# Compteur de frames consécutives où le filtre a agi alors que le pingouin
# n'avançait pas : si ça dure, c'est un VRAI mur -> on arrête de filtrer.
var _ghost_filter_blocked_frames: int = 0
## Fraction (0..1) de la vitesse "écrasée" contre le sol lors d'un atterrissage
## qui est rendue le long de la pente. 0 = comportement Godot 3 d'origine.
# [1.24] 0,5 -> 0,75 (retour de Léo) : à 0,5 le pingouin perdait la moitié de
# la vitesse « écrasée » contre le sol à chaque bosse, ce qui faisait un petit
# « freeze » à répétition qui ressemblait à un bug. 0 = comportement Godot 3.
@export_range(0.0, 1.0) var landing_speed_keep: float = 0.75
# [PUMP EN L'AIR 1.27] Demande de Léo, validée par Manu (activé par défaut) :
# maintenir PUMP en l'air fait descendre plus vite, comme une gravité plus
# forte. La gravité est multipliée par air_pump_gravity tant que PUMP est
# tenu en l'air (1 = désactivé). Pas pendant le grappin (il a sa propre
# physique), ni en mode enfant (les petits appuient sur PUMP au hasard).
# Réglable en jeu dans le panneau F2 (« Gravité en pumpant en l'air »).
@export_range(1.0, 4.0) var air_pump_gravity: float = 2.0
## Vitesse d'impact minimale (px/s, perpendiculaire au sol) pour appliquer l'amorti.
@export var landing_impact_min: float = 250.0
const GHOST_FILTER_MAX_BLOCKED_FRAMES = 6

# =============================================================================
#  [MORT / RESPAWN] Réglages
# =============================================================================
## true : on réapparaît au dernier point sûr. false : on recharge le niveau (game over).
@export var respawn_on_death: bool = true
## Marge (px) sous le point le plus bas du décor avant de considérer la chute comme mortelle.
@export var fall_death_margin: float = 1500.0
## Durée max (s) d'une chute RAPIDE ininterrompue (sécurité si le niveau n'a pas de fond).
@export var max_fall_time: float = 4.0
## Vitesse verticale (px/s) à partir de laquelle on considère qu'on "tombe vite".
@export var fast_fall_speed: float = 900.0

# =============================================================================
#  [CHUTE COURTE 1.51, revue en 1.52] « Chute sans retour » : on réapparaît plus vite
# -----------------------------------------------------------------------------
#  Demande de l'équipe (21/11) : « on chute pendant longtemps, raccourcir ce
#  temps pour que ce soit moins frustrant d'attendre ». Mesuré aux bots : 3 à
#  6 s entre le moment où Pinpouin quitte le sol et la réapparition (règles 1
#  et 2 ci-dessous : passer 1500 px sous le point le plus bas du niveau, ou
#  4 s de chute rapide).
#  Règle 3 (nouvelle) : dès qu'il est CERTAIN que Pinpouin ne peut plus se
#  rattraper, on le fait réapparaître. « Certain » = tout à la fois :
#   - il est en l'air, il descend, sans grappin accroché NI en vol (un
#     grappin lancé peut encore le sauver) ;
#   - il est déjà tombé de doomed_fall_depth px sous son dernier appui (sol
#     ou grappin). À 600 px sous le bord d'un trou, les prises de grappin
#     (600 px AU-DESSUS du bord dans le Sans fin, le tuto et les niveaux
#     dessinés) sont à plus de 1200 px, la portée du grappin ;
#   - rien sous lui : un rayon vertical jusqu'au fond du niveau ne touche
#     aucun sol (s'il y a une piste plus bas, comme dans Spaghetti, il va
#     atterrir dessus : on ne fait rien) ;
#   - sa trajectoire (gravité, ~1,2 s devant lui) ne touche rien non plus
#     (il pourrait encore retomber sur une île plus basse, devant lui) ;
#     [1.52] suivie jusqu'au fond du niveau (6 s max), plus seulement 1,2 s :
#     un long saut vers une piste bien plus basse n'est pas une chute ;
#   - [1.52] aucune prise UTILE pour le grappin à portée (1200 px,
#     Chain.distance_max). Demande de l'équipe (21/11) : « ne l'active que
#     quand chaque plateforme aux alentours est trop loin pour être
#     grappinée ». Une prise est utile si s'y accrocher peut ramener
#     Pinpouin sur une piste :
#       * tout ce qui est à la hauteur du bord d'où il est parti, ou plus
#         haut : blocs de grappin, plafonds, coin du bord lui-même ;
#       * le DESSUS d'une plateforme (surface tournée vers le haut), même
#         plus basse, sur le côté : il peut s'y hisser ou y retomber.
#     Ne comptent PAS : le dessous d'une plateforme et les murs plus bas que
#     ce bord (pendu dessous ou collé au mur, on ne remonte pas). Vu en test :
#     en tombant, Pinpouin dérive souvent SOUS l'île suivante ; si son
#     dessous comptait, la règle ne se déclenchait plus jamais dans le
#     Sans fin ;
#   - et tout cela pendant doomed_confirm_time s d'affilée (pas sur 1 image).
#  Résultat mesuré aux bots : voir section 61 de MIGRATION_GODOT4.md.
#  doomed_fall_depth = 0 désactive la règle (retour au comportement 1.50).
# =============================================================================
## Profondeur (px) sous le dernier appui à partir de laquelle une chute dans
## le vide est « sans retour » (0 = règle désactivée).
@export var doomed_fall_depth: float = 600.0
## Temps (s) pendant lequel la chute doit rester « sans retour » avant la réapparition.
@export var doomed_confirm_time: float = 0.15
## [DEV PHYSIQUE 2.48] Profondeur (px) du rayon qui cherche un sol SOUS
## Pinpouin quand le niveau n'a pas de fond connu (fall_death_y = INF) :
## règle 2 (exception « un sol est dessous », 2.45) et règle 3 (« rien sous
## lui »). Avant la 2.48 : 6000 écrit en dur aux deux endroits.
@export var ground_check_depth: float = 6000.0
## Durée max (s) de trajectoire vérifiée devant le pingouin.
## [1.52] 1,2 -> 6 s (la simulation s'arrête au fond du niveau) : les longs
## sauts vers une piste beaucoup plus basse ne sont plus pris pour une chute.
# [DEV PHYSIQUE 2.48] DOOMED_LOOKAHEAD : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var DOOMED_LOOKAHEAD := 6.0
## [1.52] Nombre de rayons lancés tout autour du pingouin pour chercher une
## prise de grappin utile à portée (un tous les 11,25°, comme les 32 rayons
## de la caméra AdaptiveCamera).
const DOOMED_HOOK_RAYS := 32
var _last_support_y: float = 0.0   # hauteur du dernier appui (sol ou grappin accroché)
var _doomed_timer: float = 0.0     # depuis combien de temps la chute est « sans retour »
var last_safe_position: Vector2 = Vector2.ZERO  # dernier endroit sûr (au sol, sans grappin)
## Au respawn, on "rembobine" de ce nombre de secondes avant la dernière glisse
## au sol, et on rend la vitesse qu'on avait à ce moment-là : on peut donc
## retenter le saut avec de l'élan (sinon on réapparaît au bord du trou, à
## l'arrêt, et on retombe en boucle).
@export var respawn_rewind_time: float = 2.0
var _safe_history: Array = []      # échantillons {pos, vel, time} pris au sol
var _last_ground_time: float = 0.0
var _respawn_sample = null         # échantillon choisi pour le respawn en cours
var fall_death_y: float = INF                    # calculé au démarrage du niveau
var death_count: int = 0                         # nombre de morts (pour l'UI si besoin)
var _fall_timer: float = 0.0
var _safe_ground_timer: float = 0.0
var _respawning: bool = false


# --- [CATAPULTE 2.4] Pinpouin dans un traîneau-catapulte (SledCatapult.gd) ------
## Luge qui porte Pinpouin (null = pas dans une luge). Sur rail, c'est elle
## qui le déplace à chaque image ; en luge libre, la glisse normale continue
## et la luge ajoute sa poussée. Pas de figures ni de grappin dedans : seul
## SAUT compte (sortir plus tôt).
var sled_ride: Node = null
## "rail" ou "free" (voir SledCatapult.kind)
var sled_mode: String = ""
## Vrai pendant le vol qui suit une sortie de luge sur rail (jusqu'au sol) :
## le pilote du mode enfant (KidAssist) ne touche à rien pendant ce vol
## (sinon sa poussée et son grappin déviaient le vol, et il ratait la luge
## suivante de l'échelle de catapultes)
var sled_flight: bool = false


## Pinpouin entre dans une luge : grappin rangé, turbo coupé, son image est
## cachée (la luge montre Pinpouin assis, pose « plié »).
func sled_enter(sled: Node, mode: String) -> void:
	sled_ride = sled
	sled_mode = mode
	chain.release()
	chain_velocity = Vector2.ZERO
	_pad_boost_left = 0.0
	rotation = 0.0
	animated_sprite.visible = false
	_fall_timer = 0.0
	_doomed_timer = 0.0
	_last_support_y = global_position.y


## Pinpouin sort de la luge en `pos` avec la vitesse `vel` (dans l'axe du
## rail, ou vers l'avant pour la luge libre). Les commandes reprennent.
func sled_exit(pos: Vector2, vel: Vector2, mode: String) -> void:
	sled_ride = null
	sled_mode = ""
	animated_sprite.visible = true
	animated_sprite.modulate.a = 1.0
	if mode == "rail":
		global_position = pos
		_velocity = vel
		velocity = vel
		_states.go_to_state(self, "in_air")
		sled_flight = true
	else:
		_velocity = vel
		if not is_on_ground:
			_states.go_to_state(self, "in_air")
	_last_support_y = global_position.y   # la luge comptait comme un appui
	_fall_timer = 0.0
	_doomed_timer = 0.0
	if landing != null:
		landing.fresh_spawn = true   # pas de « TAIL ! » gratuit en sortant
	Sfx.voice("voix_hop")


func _ready():
	# [PHYSIQUE 1.10] réglages de glisse choisis dans le panneau F2 (s'il y en a)
	PhysicsTuner.apply_to(self)
	inp.bot = is_bot   # [AVALANCHE 2.39] manette du bot (sinon : les vraies touches)
	if is_bot:
		# [AVALANCHE 2.39] pas de caméra pour un bot (celle du joueur reste la seule)
		camera.enabled = false
		camera.process_mode = Node.PROCESS_MODE_DISABLED
	# [VISÉE 2.17] indicateur de visée du grappin (flèche / pointillés / viseur,
	# Options → Affichage) : voir AimIndicator.gd
	var aim := AimIndicator.new()
	aim.name = "AimIndicator"
	aim.player = self
	if not is_bot:   # [AVALANCHE 2.39] pas de flèche de visée sur les bots
		add_child(aim)
		# [VISÉE 2.40] contour de la prise que le grappin attrapera (option)
		var hl := HookHighlight.new()
		hl.name = "HookHighlight"
		hl.player = self
		add_child(hl)
		# [GRAPPIN AUTO 2.42] grappin automatique (option, Settings.hook_auto) :
		# ne fait rien tant que l'option est coupée (voir HookAuto.gd)
		var ha := HookAuto.new()
		ha.name = "HookAuto"
		ha.setup(self)
		add_child(ha)
	# [DOJO 2.23] bandeau de la dernière ceinture obtenue (HeadBand.gd ; rien
	# sans ceinture : le bandeau noir d'origine reste tel quel)
	# [CEINTURES 2.31] Décision de l'équipe (19/12) : « on oublie de changer de
	# couleur, enlève le bandeau aussi […] Seul le Pinpouin original reste ».
	# Plus aucun dessin par-dessus le pingouin : la ceinture obtenue ne se voit
	# plus que dans le dojo (badge « Ta ceinture » de LevelSelectionScreen).
	# HeadBand.gd reste dans le projet (rien de supprimé), simplement plus branché.
	#   avant : « HeadBand.attach(self) »
	SwingGuide.attach(self)   # [CEINTURE 2.26] schéma du balancier (caché sauf dans le dojo / F2)
	# [GRAPPIN 2.43] pointillés de la trajectoire du lâcher (option Options ->
	# Grappin, et forcés dans les ateliers du dojo qui apprennent à lâcher) ;
	# pas sur les bots d'Avalanche ! (personne ne les regarde)
	if not is_bot:
		ReleaseTrajectory.attach(self)
	# [MIGRATION GODOT 4.7] Reproduire la physique de Godot 3 :
	# - MOTION_MODE_FLOATING = pas de notion de "sol" moteur (le jeu utilise ses
	#   propres raycasts), exactement comme move_and_slide(v) sans up_direction en G3.
	# - wall_min_slide_angle = 0 : sinon Godot 4 STOPPE net le mouvement quand on
	#   touche une surface presque de face (< 15°) -> autre source de "vitesse 0".
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	# [CALAGE 2.7] Correction du « ralentissement à grande vitesse au sol »
	# (enquête du 11/12, rapport « Rapport ralentissements à grande vitesse »).
	# Constat : le sol lissé est une suite de petits segments (< 1°). À grande
	# vitesse, la capsule couchée de Pinpouin en touchait 4 dans la même image ;
	# à chaque contact, Godot ne l'avançait que de quelques pixels, puis il
	# s'arrêtait au bout de max_slides = 4 contacts. Résultat : Pinpouin
	# avançait 3 à 8 fois moins vite que sa vitesse (ex. 2560 px/s affichés,
	# ~450 px/s réels pendant 0,5 s), alors que _velocity restait intacte
	# (invisible pour le compteur). Ça touchait 0,4 % des images au sol sous
	# 1000 px/s et 12 % au-dessus de 2500 px/s.
	#  - max_slides : 4 -> 8 (ancienne valeur, celle de Godot 3, gardée ici
	#    pour mémoire : 4). Sécurité : s'il reste un calage, il est bien plus rare.
	max_slides = 8
	#  - safe_margin : 0,08 (défaut Godot) -> 0,2 px. C'est la petite distance que
	#    Godot garde entre le corps et ce qu'il touche. À 0,08 la capsule
	#    « accrochait » les jointures entre segments ; à 0,2 elle glisse dessus
	#    (invisible à l'écran). Aux bots (avec max_slides = 8) : 0 calage sur
	#    21 parties, contre 2,66 % des images au sol avant.
	#    Pourquoi pas 0,5 (essayé aussi, 0 calage) : le bot des médailles ratait
	#    alors un trou de Gruyère en boucle (111 s -> 175 s) ; à 0,2 il reste à
	#    114 s. 0,2 corrige le calage en changeant le moins possible le reste.
	safe_margin = 0.2

	# [ATTERRISSAGES 1.40]
	landing = LandingStyle.new()
	landing.name = "LandingStyle"
	add_child(landing)
	landing.setup(self)
	_setup_anim214()   # [ANIMATION 2.14] transitions, traînées, vol, toupie
	# [AVALANCHE 2.39] un bot n'est pas « le joueur » (voir is_bot)
	if is_bot:
		add_to_group("avalanche_bot")
	else:
		add_to_group("player")  # [NOUVEAU] permet à la caméra / l'arrivée / le niveau de retrouver le joueur
	_states = $"StateMachine"
	_states.current._enter(self)
#	coyote_timer = get_node("/root/%s/Player/StateMachine/CoyoteTimer" % get_tree().current_scene.name)
	coyote_timer = $"StateMachine/CoyoteTimer"

	# [MORT / RESPAWN] point de départ = premier point sûr ; le "fond" du niveau
	# est calculé une fois que tout le décor (généré en _ready) existe.
	last_safe_position = global_position
	_last_support_y = global_position.y   # [CHUTE COURTE 1.51] point d'appui de départ
	call_deferred("_compute_fall_death_y")

func _on_EnemyDetector_area_entered(_area):
	_velocity = calculate_stomp_velocity(_velocity, stomp_impulse)

# [AVALANCHE 2.39] image physique : pour un bot, on coupe le son le temps de
# son image (tout ce que Pinpouin, ses états et LandingStyle jouent pendant ce
# temps est muet), puis on le remet. Le joueur, lui, ne change rien.
func _physics_process(delta: float) -> void:
	if is_bot:
		Sfx.silent = true
		_physics_step(delta)
		Sfx.silent = false
	else:
		_physics_step(delta)


## Image physique de Pinpouin (ancien _physics_process, contenu inchangé).
func _physics_step(delta: float) -> void:
	if _respawning:
		return  # [MORT / RESPAWN] le pingouin est "gelé" pendant la petite animation de respawn

	# [CATAPULTE 2.4] sur un rail, c'est la luge qui déplace Pinpouin (pas de
	# gravité, pas de collision, pas de commandes à part SAUT)
	if sled_ride != null and not is_instance_valid(sled_ride):
		sled_exit(global_position, _velocity, "free")   # luge supprimée (sécurité)
	if sled_ride != null and sled_mode == "rail":
		sled_ride.rail_step(self, delta)
		velocity = _velocity
		_fall_timer = 0.0
		_doomed_timer = 0.0
		if sled_ride != null:
			_last_support_y = global_position.y
		return

	# [1.67] un capteur tourné vers le HAUT (Pinpouin à l'envers, en figure ou
	# au balancier) qui touche un plafond ne compte pas comme sol (voir
	# _ray_sees_floor) : avant, Pinpouin pouvait rester « posé » sous un
	# plafond de caverne pendant de longues secondes (vu au bot, Gruyère 1.66).
	var r_ok := _ray_sees_floor(ground_detector_right)
	var l_ok := _ray_sees_floor(ground_detector_left)
	is_on_ground = r_ok and l_ok
	is_almost_on_ground = (r_ok and !l_ok) or (!r_ok and l_ok)

	if is_on_ground or chain.hooked:
		sled_flight = false   # [CATAPULTE 2.4] fin du vol de la catapulte
	# [SAUT MUR 1.58] on retient la pente du dernier sol touché (saut coyote)
	if is_on_ground:
		var gn := _get_ground_normal()
		if gn != Vector2.ZERO:
			_last_ground_normal = gn

	_update_hook_buffer(delta)   # [VISÉE 2.40] tir tamponné
	# [CATAPULTE 2.4] luge libre : seules les commandes de la luge (SAUT)
	if sled_ride != null and sled_mode == "free":
		sled_ride.free_input(self, delta)
	else:
		handle_input(delta)

	if abs(_velocity.x) > 10:
		facing = 1 if _velocity.x > 0 else -1
	animated_sprite.flip_h = facing != 1

	# [PUMP EN L'AIR 1.27] gravité plus forte tant que PUMP est tenu en l'air
	var g: float = gravity
	if not is_on_ground and inp.is_action_pressed("pump") and not chain.hooked and not chain.flying and not Settings.kid_mode:
		g *= air_pump_gravity
	_velocity.y += g * delta

	_apply_pad_boost(delta)         # [BOOST 1.65] turbo des zones de boost
	_apply_soft_speed_caps(delta)   # [PHYSIQUE 1.10]
	# [SANS PLAFOND 1.68] plus de coupure à 3000 px/s par axe : seuls l'air
	# et la glace limitent la vitesse. Plafond sur la vitesse totale
	# seulement si hard_speed_caps (pour les remettre plus tard).
	if hard_speed_caps:
		_velocity = _velocity.limit_length(HARD_CAP_SPEED)
	# HookingInAirState : plus de plafond non plus (sauf hard_speed_caps)

	# [FIX VITESSE -> 0] garde anti-NaN : un NaN dans la vitesse "contamine"
	# tout (position, caméra...) ; on revient à la dernière valeur saine.
	_sanitize_velocity()

	# [MIGRATION GODOT 4.7] équivalent de `_velocity = move_and_slide(_velocity)`
	var velocity_before: Vector2 = _velocity
	pre_move_velocity = velocity_before   # [CHUTE PHYSIQUE 2.14] lue par CrashState (rebond)
	velocity = _velocity
	was_grounded_before_move = is_on_ground   # [GLISSE LISSE 1.53]
	move_and_slide()
	_velocity = _apply_godot3_slide(velocity_before)
	_unstick_from_ground()   # [SOL 1.9]
	# [CATAPULTE 2.4] luge libre : poussée le long du sol, sortie au bout
	if sled_ride != null and sled_mode == "free":
		sled_ride.free_step(self, delta)
	landing.update(delta)    # [ATTERRISSAGES 1.40] pattes / nose / chute
	_update_speed_trail()    # [PHYSIQUE 1.10] (en l'air seulement depuis 1.31)
	_update_snow_spray()     # [NEIGE 1.31] gerbe de neige et de glace au sol
	_update_sounds()         # [BRUITAGES 1.34] glisse, vent, atterrissage, pump

	# [FIX VITESSE -> 0] diagnostic console si la vitesse s'effondre quand même
	if debug_speed_drop:
		_report_speed_drop(velocity_before, _velocity)

	# [MORT / RESPAWN]
	_update_fall_and_safe_position(delta)


# [PHYSIQUE 1.10] Plafonds « doux » : au-dessus de la vitesse max (sol ou air),
# on retire chaque seconde over_speed_drag de l'EXCÉDENT. Pas de coupure nette.
# Le grappin garde son propre réglage (MAX_SPEED_HOOKED, dans HookingInAirState).
## [DEV 1.72] Freinage appliqué à la dernière image (px/s²), pour l'affichage
## « coefficients » sous le compteur de vitesse (SpeedMeter) : 0 = pas
## appliqué cette image-là (ex. frottement en l'air).
var last_air_decel := 0.0
var last_friction_decel := 0.0

func _apply_soft_speed_caps(delta: float) -> void:
	last_air_decel = 0.0        # [DEV 1.72] remis à zéro à chaque image
	last_friction_decel = 0.0
	if _states == null or _states.current == null:
		return
	if _states.current.sub_state_name == "HOOKING":
		# [SANS PLAFOND 1.68] au grappin aussi, la résistance de l'air (et la
		# glace si l'on glisse accroché) freine : avant, rien ne freinait et
		# seul le plafond de 1000 px/s par axe tenait la vitesse
		if realistic_physics >= 0.5:
			# [GRAPPIN SPEEDRUNNERS 2.25] l'air freine moins quand on est accroché
			_apply_air_drag_and_friction(delta, hook_air_drag_factor if new_hook() else 1.0)
		return
	# [PHYSIQUE RÉELLE 1.49] nouveau calcul (air + frottement) ; l'ancien
	# (plafonds doux) reste juste en dessous, utilisé si realistic_physics = 0
	if realistic_physics >= 0.5:
		_apply_air_drag_and_friction(delta)
		return
	var cap := ground_max_speed if is_on_ground else air_max_speed
	# [BOOST FIGURE 1.30] plafond relevé pendant le boost (et qui redescend doucement)
	if _trick_boost_left > 0.0:
		_trick_boost_left -= delta
		cap += _trick_boost_extra * clampf(_trick_boost_left / trick_boost_time, 0.0, 1.0)
	var speed := _velocity.length()
	if speed > cap:
		var new_speed := cap + (speed - cap) * (1.0 - clampf(over_speed_drag * delta, 0.0, 1.0))
		_velocity = _velocity * (new_speed / speed)


## [PHYSIQUE RÉELLE 1.49] Coefficient k de la résistance de l'air (par unité
## de masse, en 1/px), déduit de la vitesse limite voulue sur 10° de pente.
func drag_coefficient() -> float:
	if drag_terminal_speed <= 1.0:
		return 0.0
	return gravity * sin(deg_to_rad(DRAG_REF_SLOPE_DEG)) / (drag_terminal_speed * drag_terminal_speed)


## [PHYSIQUE RÉELLE 1.49] Vitesse limite sur une pente donnée (degrés, > 0 =
## descente). 0 si plat ou montée (pas de vitesse limite : l'air et le
## frottement finissent par arrêter le pingouin). Sert au compteur de vitesse
## (SpeedMeter) pour placer son repère.
##
## [1.62] Le frottement de glisse est maintenant compté. Avant, le repère
## utilisait √(g·sin θ / k), c'est-à-dire l'air seul, alors que la simulation
## (_apply_air_drag_and_friction) retire AUSSI μ·g·cos θ au sol : le repère
## était donc un peu trop haut (1790 au lieu d'environ 1660 px/s sur 8°).
## Équilibre réel, quand dv/dt = 0 :
##     g·sin θ − μ·g·cos θ − k·v² = 0   =>   v = √( g·(sin θ − μ·cos θ) / k )
## Si la pente est trop douce pour vaincre le frottement (sin θ ≤ μ·cos θ,
## soit environ 1,15° avec μ = 0,02), il n'y a pas de vitesse limite : 0.
## Note : DRAG_REF_SLOPE_DEG / drag_terminal_speed (le réglage de k) restent
## inchangés, donc la physique du jeu ne bouge pas d'un pixel : seul le
## repère affiché par le compteur devient exact.
func terminal_speed_on_slope(slope_deg: float) -> float:
	var k := drag_coefficient()
	if k <= 0.0 or slope_deg <= 0.0:
		return 0.0
	var theta := deg_to_rad(slope_deg)
	# Poussée nette le long de la pente (par unité de masse) : gravité moins
	# frottement de glisse. On ignore un ground_friction négatif (réglage F2
	# absurde) en le ramenant à 0.
	var net := gravity * (sin(theta) - maxf(ground_friction, 0.0) * cos(theta))
	if net <= 0.0:
		return 0.0
	return sqrt(net / k)


## [PHYSIQUE RÉELLE 1.49] Applique la résistance de l'air (partout) et le
## frottement de glisse (au sol) sur _velocity, avant move_and_slide().
## Appelée par _apply_soft_speed_caps (aussi pendant le grappin depuis 1.68).
## [GRAPPIN SPEEDRUNNERS 2.25] air_scale : multiplie la résistance de l'air
## seule (pas le frottement du sol). 1 partout, sauf accroché au grappin.
func _apply_air_drag_and_friction(delta: float, air_scale: float = 1.0) -> void:
	var speed := _velocity.length()
	if speed < 0.5:
		return
	var dir := _velocity / speed

	# --- Boost de figure [1.30] : la poussée reçue ne doit pas être mangée
	# tout de suite par l'air. Pendant trick_boost_time, la part « boost »
	# (qui décroît linéairement, comme l'ancien plafond relevé) n'est pas
	# freinée : l'air ne s'applique qu'à la vitesse au-delà de cette part.
	var boost_part := 0.0
	if _trick_boost_left > 0.0:
		_trick_boost_left -= delta
		boost_part = _trick_boost_extra * clampf(_trick_boost_left / trick_boost_time, 0.0, 1.0)
	var dragged_speed := maxf(speed - boost_part, 0.0)

	# --- 1. Résistance de l'air : décélération k·v², au sol comme en l'air
	var decel := drag_coefficient() * dragged_speed * dragged_speed * air_scale
	last_air_decel = decel   # [DEV 1.72] affiché sous le compteur de vitesse

	# --- 2. Frottement de glisse (au sol seulement) : μ·g·cos θ.
	# cos θ = composante verticale de la normale du sol (1 sur le plat).
	if is_on_ground and ground_friction > 0.0:
		var n := _get_ground_normal()
		var cos_theta := absf(n.y) if n != Vector2.ZERO else 1.0
		decel += ground_friction * gravity * cos_theta
		last_friction_decel = ground_friction * gravity * cos_theta   # [DEV 1.72]

	# On retire la vitesse le long du mouvement, sans jamais changer de sens
	# (un frottement arrête, il ne fait pas repartir en arrière).
	var new_speed := maxf(speed - decel * delta, 0.0)
	_velocity = dir * new_speed


# [PHYSIQUE 1.10] Traînée blanche derrière le pingouin à grande vitesse :
# donne la sensation de vitesse (surtout après un pump). Dessinée en code.
var _trail: Line2D = null

func _update_speed_trail() -> void:
	if _trail == null:
		_trail = Line2D.new()
		_trail.top_level = true
		_trail.z_index = -1
		_trail.width = 14.0
		_trail.joint_mode = Line2D.LINE_JOINT_ROUND
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.0))
		g.set_color(1, Color(1, 1, 1, 0.55))
		_trail.gradient = g
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.1))
		curve.add_point(Vector2(1, 1))
		_trail.width_curve = curve
		add_child(_trail)
	var speed := _velocity.length()
	# [NEIGE 1.31] au sol, c'est la gerbe de neige qui montre la vitesse :
	# la traînée (blanche, ou rose pendant un boost) ne s'affiche qu'en l'air
	if is_on_ground:
		if _trail.get_point_count() > 0:
			_trail.remove_point(0)   # elle s'efface en douceur à l'atterrissage
		return
	# [BOOST FIGURE 1.30] traînée rose pendant un boost de figure (et visible
	# même un peu en dessous de la vitesse habituelle de la traînée)
	var boosting := _trick_boost_left > 0.0
	# rose franc (couleur > 1 = plus opaque que la traînée blanche normale),
	# plus épaisse et plus longue pendant le boost
	_trail.modulate = Color(1.0, 0.35, 0.8, 1.6) if boosting else Color.WHITE
	# [BOOST 1.65] pendant un turbo de zone : traînée de la couleur de la flèche
	if is_pad_boosting():
		boosting = true
		var pc := _pad_boost_color
		_trail.modulate = Color(pc.r, pc.g, pc.b, 1.6)
	_trail.width = 26.0 if boosting else 14.0
	if boosting and speed_trail_from > 0.0:
		speed = maxf(speed, speed_trail_from + 840.0)
	if speed_trail_from <= 0.0 or speed < speed_trail_from:
		if _trail.get_point_count() > 0:
			_trail.remove_point(0)   # la traînée s'efface en douceur
		return
	_trail.add_point(global_position + Vector2(0, 4))
	var max_points := int(clampf((speed - speed_trail_from) / 60.0, 3.0, 14.0))
	while _trail.get_point_count() > max_points:
		_trail.remove_point(0)


# =============================================================================
#  [SOL 1.9] « Pinpouin s'enfonce dans le sol » (retour de l'équipe, Chill 704)
#  Depuis la correction du bug vitesse -> 0, les sols générés n'ont plus qu'un
#  CONTOUR de collision (segments) : leur intérieur est creux. Or un sol de
#  sol.gd n'a que ~40 px d'épaisseur, et le pingouin seulement 20 px de haut
#  (capsule couchée). S'il se retrouve à l'intérieur (cas de Chill 704 : il
#  apparaissait 20 px sous la surface), il glissait sur le bord INFÉRIEUR, à
#  l'intérieur de la glace, sans jamais remonter. En Godot 3 (sol plein), le
#  moteur le repoussait dehors.
#  Ici, à chaque image : si le pingouin touche un sol généré ET que son centre
#  est à l'intérieur du polygone de ce sol, on le remonte sur la surface (rayon
#  vertical vers le bas depuis au-dessus) et on annule sa vitesse vers le bas.
# =============================================================================
func _unstick_from_ground() -> void:
	for i in get_slide_collision_count():
		var col = get_slide_collision(i).get_collider()
		if col == null or not col.has_method("generate_curve"):
			continue
		var cp: CollisionPolygon2D = col.get_node_or_null("CollisionPolygon2D")
		if cp == null or not Geometry2D.is_point_in_polygon(cp.to_local(global_position), cp.polygon):
			continue
		# remonte sur la première surface de CE sol au-dessus du pingouin
		var space := get_world_2d().direct_space_state
		var q := PhysicsRayQueryParameters2D.create(global_position + Vector2(0, -400), global_position, collision_mask, [get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty() or hit.collider != col:
			return
		global_position.y = hit.position.y - 11.0   # 10 px = demi-hauteur de la capsule
		if _velocity.y > 0.0:
			_velocity.y = 0.0
		print("[SOL] pingouin ressorti de l'intérieur d'un sol à ", global_position.round())
		return


# =============================================================================
#  [MIGRATION GODOT 4.7] + [FIX VITESSE -> 0]
#  Reproduit le `lv = lv.slide(collision.normal)` de Godot 3 pour chaque
#  collision, en remplaçant les normales "fantômes" par la normale du sol.
# =============================================================================
## [GLISSE LISSE 1.53] Pente au-delà de laquelle une cassure n'est plus
## « lissée » (c'est un vrai choc : mur, bord de tremplin…).
# [DEV PHYSIQUE 2.48] SMOOTH_KINK_MAX_DEG : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var SMOOTH_KINK_MAX_DEG := 25.0
## [GLISSE LISSE 1.53] vrai si le pingouin touchait le sol AVANT le mouvement
## de cette image (mis à jour dans _physics_process).
var was_grounded_before_move := false
## [GLISSE 1.69] Normale du dernier VRAI contact « pieds » avec le sol (image
## précédente). Sert de référence au lissage : celle des capteurs (rayons)
## est fausse au sommet d'une bosse ou au fond d'un creux, quand les deux
## rayons touchent de part et d'autre (vu à la sonde : 24° dans le mauvais
## sens au sommet d'une vague de caverne).
var _last_floor_n := Vector2.ZERO
## [GLISSE 1.69] Au-delà de cet écart entre les normales des deux capteurs,
## leur moyenne n'est pas fiable (bosse ou creux entre les deux) : le filtre
## « arête fantôme » ne s'en sert pas.
const GHOST_RAYS_AGREE_DEG := 10.0
## [GLISSE 1.70] Coin saillant touché par le dessous plat de la capsule : la
## normale du contact doit différer de celle de la pente d'au moins
## GHOST_VERTEX_MIN_DEG (sinon rien à corriger) et de moins de
## GHOST_VERTEX_MAX_DEG (au-delà : vrai mur ou rebord, on le respecte).
const GHOST_VERTEX_MIN_DEG := 3.0
const GHOST_VERTEX_MAX_DEG := 50.0
## [GLISSE 1.70] Tolérance (px) : un contact jusqu'à 2 px sous la corde des
## capteurs compte encore comme « sur la pente ».
const GHOST_VERTEX_BELOW_PX := 2.0

func _apply_godot3_slide(v: Vector2) -> Vector2:
	var count := get_slide_collision_count()
	if count == 0:
		_ghost_filter_blocked_frames = 0
		_last_floor_n = Vector2.ZERO  # [GLISSE 1.69] aucun contact cette image
		return v

	var ground_normal := _get_ground_normal()
	var filter_used := false
	var v_in := v                       # vitesse avant impact (pour l'amorti d'atterrissage)
	var impact_normal := Vector2.ZERO   # normale du dernier contact "pieds" sur un sol praticable
	for i in count:
		var col: KinematicCollision2D = get_slide_collision(i)
		var n: Vector2 = col.get_normal()
		if _is_ghost_collision(col, n, ground_normal):
			# Arête fantôme : on glisse le long du VRAI sol (normale des raycasts)
			n = ground_normal
			filter_used = true
		if to_local(col.get_position()).y >= 3.0 and n.y < -0.5:  # contact aux pieds, pente < 60°
			impact_normal = n
		# [1.67] contre un PLAFOND (normale vers le bas), on n'enlève que la
		# vitesse qui rentre dedans : sinon la gravité était retirée à chaque
		# image en longeant un plafond qui descend, et Pinpouin restait
		# collé dessous de longues secondes (vu au bot dans le Gruyère).
		# Sols et murs : inchangés (projection complète, comme avant).
		if n.y > 0.5 and v.dot(n) >= 0.0:
			continue
		v = v.slide(n)

	# [FIX VITESSE -> 0] Amorti d'atterrissage : quand on retombe "contre" une
	# pente (fond de vallée, bosse en face), la projection pure de Godot 3
	# supprimait toute la composante qui rentre dans le sol => 900 px/s -> 60 px/s
	# en une frame. On rend une partie (landing_speed_keep) de cette vitesse
	# perdue, redirigée le long de la pente dans le sens du mouvement.
	# Ne s'applique qu'aux VRAIS impacts (composante normale > landing_impact_min),
	# jamais au simple contact de glisse (sinon : mouvement perpétuel).
	if landing_speed_keep > 0.0 and impact_normal != Vector2.ZERO:
		var normal_speed: float = -v_in.dot(impact_normal)
		var lost: float = v_in.length() - v.length()
		if normal_speed > landing_impact_min and lost > 0.0:
			# [SENSATIONS 2.8] on prévient GameFeel (effets seulement, rien sur la vitesse)
			hard_landing.emit(normal_speed)
			var dir: Vector2 = v.normalized()
			if v.length() < 1.0:
				dir = impact_normal.orthogonal()
				if dir.dot(v_in) < 0.0:
					dir = -dir
			v = dir * (v.length() + lost * landing_speed_keep)

	# [GLISSE LISSE 1.53] Petits à-coups au pied des montées (enquête 1.48 :
	# 3 à 4 % de vitesse perdue en une image, ex. 1443 -> 1376 px/s). Quand un
	# plat rejoint une montée (ou une descente s'adoucit), Pinpouin touche les
	# deux surfaces dans la même image et la projection « à la Godot 3 »
	# (v.slide sur chaque normale) enlève la vitesse qui « rentre » dans la
	# nouvelle pente. Sur une vraie piste courbe, il n'y aurait pas de perte :
	# la vitesse tourne avec la pente.
	# Donc : s'il GLISSAIT DÉJÀ (au sol à l'image d'avant) et que la pente ne
	# change que d'un petit angle (< SMOOTH_KINK_MAX_DEG), on garde la vitesse
	# qu'il avait le long de l'ANCIEN sol, dans la direction du nouveau.
	# - Ne crée pas de vitesse : on reprend seulement la vitesse le long de
	#   l'ancien sol (la gravité qui « appuie » dans le sol n'est pas comptée).
	# - Ne touche pas aux vrais atterrissages (il était en l'air), ni aux
	#   chocs contre un mur (grand angle) : ceux-là gardent leur règle.
	# [GLISSE 1.69] Retour de l'équipe : « des ralentissements au sol, même
	# lentement ; en sautant à ce moment on a un boost ». Sonde (ground_probe,
	# hors projet) dans les cavernes : pertes de 20 à 70 px/s en une image
	#  1. au sommet des bosses : la référence était la normale des CAPTEURS,
	#     fausse quand ils sont de part et d'autre de la bosse ;
	#  2. aux jonctions de segments : 2 ou 3 contacts dans la même image, la
	#     projection retire de la vitesse sur chacun.
	# On prend maintenant comme référence la normale du dernier VRAI contact
	# au sol (image précédente) ; et on lisse dès 0° (avant : > 0,5°), y
	# compris quand plusieurs segments sont touchés à la fois.
	var ref_n := _last_floor_n if _last_floor_n != Vector2.ZERO else ground_normal
	if was_grounded_before_move and impact_normal != Vector2.ZERO and ref_n != Vector2.ZERO:
		var kink_deg: float = absf(rad_to_deg(ref_n.angle_to(impact_normal)))
		if kink_deg < SMOOTH_KINK_MAX_DEG:
			var along_old: float = absf(v_in.dot(ref_n.orthogonal()))
			if v.length() > 1.0 and v.length() < along_old:
				v = v.normalized() * along_old
	# [GLISSE 1.69] mémorisée pour l'image SUIVANTE seulement : si cette image
	# n'a pas eu de contact « pieds », on l'efface (ZERO). Sans ça, une vieille
	# normale de tremplin servait encore à l'atterrissage suivant et rendait
	# de la vitesse qui n'existait pas.
	_last_floor_n = impact_normal

	# Sécurité "vrai mur" : si le filtre agit mais qu'on n'avance plus du tout
	# pendant plusieurs frames, c'est qu'il y a un véritable obstacle.
	if filter_used and get_real_velocity().length() < 0.2 * v.length():
		_ghost_filter_blocked_frames += 1
	else:
		_ghost_filter_blocked_frames = 0
	return v


# Normale moyenne du sol sous le pingouin, mesurée par les 2 raycasts.
# Renvoie Vector2.ZERO si aucun raycast ne touche.
## [1.67] Le capteur voit-il un SOL ? Non s'il est tourné vers le haut (plus
## de ~120° de rotation : la direction du rayon monte). Les half-pipes
## (parois verticales, rayon à l'horizontale) ne sont pas touchés.
func _ray_sees_floor(ray: RayCast2D) -> bool:
	if not ray.is_colliding():
		return false
	var dir := ray.global_transform.basis_xform(ray.target_position).normalized()
	return dir.y > -0.5


func _get_ground_normal() -> Vector2:
	var n := Vector2.ZERO
	if _ray_sees_floor(ground_detector_right):
		n += ground_detector_right.get_collision_normal()
	if _ray_sees_floor(ground_detector_left):
		n += ground_detector_left.get_collision_normal()
	return n.normalized() if n != Vector2.ZERO else Vector2.ZERO


# Une collision est considérée "fantôme" si :
#  - le filtre est actif et n'est pas bloqué (cf. vrai mur),
#  - un raycast voit le sol juste sous le pingouin,
#  - le contact est au niveau des pieds (moitié basse de la capsule),
#  - et la normale diffère trop de celle du sol mesuré.
func _is_ghost_collision(col: KinematicCollision2D, n: Vector2, ground_normal: Vector2) -> bool:
	if not ghost_collision_filter or ground_normal == Vector2.ZERO:
		return false
	if _ghost_filter_blocked_frames >= GHOST_FILTER_MAX_BLOCKED_FRAMES:
		return false
	var local_contact: Vector2 = to_local(col.get_position())
	if local_contact.y < 3.0:  # contact sur le côté / le haut => vrai obstacle
		return false
	# [GLISSE 1.69] capteurs en désaccord (bosse ou creux entre eux) : leur
	# normale moyenne est fausse, on ne remplace pas la vraie collision par elle
	if ground_detector_right.is_colliding() and ground_detector_left.is_colliding():
		var nr: Vector2 = ground_detector_right.get_collision_normal()
		var nl: Vector2 = ground_detector_left.get_collision_normal()
		if absf(rad_to_deg(nr.angle_to(nl))) > GHOST_RAYS_AGREE_DEG:
			return false
		# [GLISSE 1.70] Sommet d'un petit coin SAILLANT sur une pente.
		# La capsule de Pinpouin est couchée et ne tourne jamais : son dessous
		# est un segment plat de 20 px. Sur une pente (rampe à 27° des
		# cavernes, arrivée du Gruyère), le moindre point anguleux du sol
		# vient toucher ce dessous plat, et le moteur renvoie la normale de la
		# capsule, (0, -1), au lieu de celle de la pente : vitesse verticale
		# effacée d'un coup (sonde : 1836 -> 1618 px/s en une image).
		# Test : les deux capteurs sont d'accord (même pente), on trace la
		# corde entre leurs deux points d'impact. Si le contact est SUR ou
		# AU-DESSUS de cette corde, c'est un coin saillant (sommet) : fantôme,
		# on glisse avec la normale de la pente. S'il est en dessous de la
		# corde, c'est un vrai creux (pied d'une montée) : on n'y touche pas.
		if _ray_sees_floor(ground_detector_right) and _ray_sees_floor(ground_detector_left):
			var hr: Vector2 = ground_detector_right.get_collision_point()
			var hl: Vector2 = ground_detector_left.get_collision_point()
			var chord := hr - hl
			if chord.length() > 4.0:
				var chord_n := chord.orthogonal().normalized()
				if chord_n.y > 0.0:
					chord_n = -chord_n          # normale tournée vers le haut
				var above: float = (col.get_position() - hl).dot(chord_n)
				var diff: float = absf(rad_to_deg(n.angle_to(ground_normal)))
				if diff > GHOST_VERTEX_MIN_DEG and diff < GHOST_VERTEX_MAX_DEG and above > -GHOST_VERTEX_BELOW_PX:
					return true
	return abs(rad_to_deg(n.angle_to(ground_normal))) > ghost_normal_max_angle_deg


# Remplace une vitesse invalide (NaN / infini) par la dernière vitesse saine.
var _last_sane_velocity: Vector2 = Vector2.ZERO
func _sanitize_velocity() -> void:
	if is_nan(_velocity.x) or is_nan(_velocity.y) or is_inf(_velocity.x) or is_inf(_velocity.y):
		if debug_speed_drop:
			print("[SPEED DROP] vitesse NaN/inf détectée (état ", _current_state_name(), ") -> restaurée")
		_velocity = _last_sane_velocity
	else:
		_last_sane_velocity = _velocity


func _report_speed_drop(before: Vector2, after: Vector2) -> void:
	var b := before.length()
	if b < 300.0 or after.length() > 0.25 * b:
		return
	var msg := "[SPEED DROP] %d -> %d px/s | état=%s" % [int(b), int(after.length()), _current_state_name()]
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		msg += " | collision avec %s normale=%s" % [str(col.get_collider()), str(col.get_normal().snapped(Vector2(0.01, 0.01)))]
	print(msg)


func _current_state_name() -> String:
	if _states == null or _states.current == null:
		return "?"
	var s = _states.current
	return "%s/%s" % [s.get("super_state_name"), s.get("sub_state_name")]


# =============================================================================
#  [MORT / RESPAWN]
# =============================================================================
# Cherche le point le plus bas de tout le décor (sols générés, blocs, niveaux
# faits main) pour savoir à partir d'où la chute est "infinie".
func _compute_fall_death_y() -> void:
	var lowest := -INF
	for node in get_tree().current_scene.find_children("*", "CollisionPolygon2D", true, false):
		var poly: CollisionPolygon2D = node
		for p in poly.polygon:
			lowest = max(lowest, poly.to_global(p).y)
	for node in get_tree().current_scene.find_children("*", "CollisionShape2D", true, false):
		var cs: CollisionShape2D = node
		if cs.shape != null and cs.get_parent() is StaticBody2D:
			var r: Rect2 = cs.shape.get_rect()
			lowest = max(lowest, cs.to_global(r.end).y)
			lowest = max(lowest, cs.to_global(r.position).y)
	if lowest == -INF:
		fall_death_y = INF  # pas de décor trouvé : seule la règle "chute trop longue" s'applique
	else:
		fall_death_y = lowest + fall_death_margin
	print("[MORT] limite de chute du niveau : y = ", fall_death_y)


func _update_fall_and_safe_position(delta: float) -> void:
	# Mémorise un point sûr : au sol depuis un petit moment et sans grappin.
	if is_on_ground and not chain.hooked:
		_safe_ground_timer += delta
		_last_ground_time = Time.get_ticks_msec() / 1000.0
		if _safe_ground_timer > 0.25:
			# un échantillon toutes les 0.25 s environ (on garde ~10 s d'historique)
			_safe_ground_timer = 0.0
			last_safe_position = global_position
			_safe_history.append({"pos": global_position, "vel": _velocity, "time": _last_ground_time})
			if _safe_history.size() > 40:
				_safe_history.pop_front()
	else:
		_safe_ground_timer = 0.0

	# Règle 1 : on est passé sous le fond du niveau.
	if global_position.y > fall_death_y:
		die()
		return

	# Règle 2 : chute rapide ininterrompue trop longue (niveau sans fond, etc.).
	if not is_on_ground and not is_almost_on_ground and not chain.hooked and _velocity.y > fast_fall_speed:
		_fall_timer += delta
		# [CHUTE 2.45] Trouvé par le bot des profils du score (22/12) : dans le
		# toboggan de la nouvelle fin du Spaghetti (2.44), un joueur qui saute du
		# bout d'un brin SANS pomper en l'air vole plus de 4 s le long de la
		# grande pente du tronc (le sol reste ~2 000 px sous lui) : cette règle
		# le tuait alors qu'il allait bien retomber sur la piste. Désormais, tant
		# qu'un sol est sous lui (même rayon que la règle 3 : jusqu'au fond du
		# niveau, ou 6 000 px), on ne le tue pas : il va forcément s'y poser.
		# Les vrais vides (rien dessous) sont toujours détectés comme avant.
		if _fall_timer > max_fall_time and not _ground_somewhere_below():
			die()
			return
	else:
		_fall_timer = 0.0

	# Règle 3 [CHUTE COURTE 1.51] : chute « sans retour » (voir les réglages)
	if is_on_ground or is_almost_on_ground or chain.hooked:
		_last_support_y = global_position.y
		_doomed_timer = 0.0
	elif _is_doomed_fall():
		_doomed_timer += delta
		if _doomed_timer >= doomed_confirm_time:
			print("[MORT] chute sans retour (%d px sous le dernier appui)" % int(global_position.y - _last_support_y))
			die()
	else:
		_doomed_timer = 0.0


## [CHUTE 2.45] Vrai s'il y a un sol (ou n'importe quel décor) sous Pinpouin,
## jusqu'au fond du niveau (ou 6 000 px s'il n'y a pas de fond connu). Même
## rayon que le point 1 de _is_doomed_fall() ci-dessous. Sert à la règle 2
## (« chute rapide trop longue ») pour ne plus tuer un joueur qui vole
## longtemps au-dessus d'une très grande pente.
func _ground_somewhere_below() -> bool:
	var space := get_world_2d().direct_space_state
	var bottom: float = fall_death_y if fall_death_y < INF else global_position.y + ground_check_depth   # [DEV PHYSIQUE 2.48] avant : 6000
	var q := PhysicsRayQueryParameters2D.create(global_position, Vector2(global_position.x, maxf(bottom, global_position.y + 50.0)), collision_mask, [get_rid()])
	return not space.intersect_ray(q).is_empty()


## [CHUTE COURTE 1.51] Vrai si Pinpouin tombe dans le vide sans pouvoir se
## rattraper (toutes les conditions de l'en-tête « CHUTE COURTE »).
func _is_doomed_fall() -> bool:
	if doomed_fall_depth <= 0.0 or _velocity.y <= 0.0:
		return false
	if chain.flying or chain.hooked:
		return false   # un grappin lancé peut encore le sauver
	if global_position.y < _last_support_y + doomed_fall_depth:
		return false   # pas encore assez bas
	var space := get_world_2d().direct_space_state
	# 1. rien sous lui, jusqu'au fond du niveau (ou 6000 px si pas de fond connu)
	var bottom: float = fall_death_y if fall_death_y < INF else global_position.y + ground_check_depth   # [DEV PHYSIQUE 2.48] avant : 6000
	var q := PhysicsRayQueryParameters2D.create(global_position, Vector2(global_position.x, maxf(bottom, global_position.y + 50.0)), collision_mask, [get_rid()])
	if not space.intersect_ray(q).is_empty():
		return false
	# 2. sa trajectoire ne touche rien (pas de 0,05 s, même gravité que lui).
	# [1.52] suivie jusqu'au fond du niveau (au plus DOOMED_LOOKAHEAD s). La
	# résistance de l'air est volontairement ignorée : la trajectoire simulée
	# va un peu plus loin que la vraie, donc dans le doute on ne tue pas.
	var pos := global_position
	var vel := _velocity
	var step := 0.05
	var t := 0.0
	while t < DOOMED_LOOKAHEAD and pos.y < bottom:
		var next_vel := vel + Vector2(0.0, gravity * step)
		var next_pos := pos + next_vel * step
		var seg := PhysicsRayQueryParameters2D.create(pos, next_pos, collision_mask, [get_rid()])
		if not space.intersect_ray(seg).is_empty():
			return false
		pos = next_pos
		vel = next_vel
		t += step
	# 3. [1.52] aucune prise de grappin à portée
	if _has_rescue_hook_in_reach(space):
		return false
	return true


## [CHUTE COURTE 1.52] Vrai s'il existe, à portée du grappin, une prise
## UTILE qui pourrait encore sauver Pinpouin (voir l'en-tête « CHUTE
## COURTE »). Rayons de la longueur du grappin (Chain.distance_max) tout
## autour de lui, sur le même masque de collision que le grappin
## (Chain.tscn : 2, comme le sol).
func _has_rescue_hook_in_reach(space: PhysicsDirectSpaceState2D) -> bool:
	var reach: float = chain.distance_max
	var origin := global_position
	for i in DOOMED_HOOK_RAYS:
		var dir := Vector2.RIGHT.rotated(TAU * float(i) / float(DOOMED_HOOK_RAYS))
		var q := PhysicsRayQueryParameters2D.create(origin, origin + dir * reach, 2, [get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		# [CAVERNES 1.63] roche où le grappin ne s'accroche pas : pas un secours
		if hit.collider != null and hit.collider.is_in_group("no_hook"):
			continue
		# à la hauteur du bord d'où il est parti, ou plus haut : bloc, plafond,
		# coin du bord… (marge de 50 px pour le coin du bord)
		if hit.position.y <= _last_support_y + 50.0:
			return true
		# le DESSUS d'une plateforme (normale vers le haut) : il peut s'y hisser
		var n: Vector2 = hit.normal
		if n.y < -0.4:
			return true
		# sinon : dessous d'une plateforme ou mur plus bas que le bord -> inutile
	return false


## [PILOTE AUTO 2.0] Si ce Callable est valide et renvoie vrai, la chute est
## évitée : le pilote automatique du mode enfant (KidAssist) vient de poser
## Pinpouin ailleurs (« ne tombe jamais »). Vide le reste du temps.
var death_guard := Callable()

func die() -> void:
	if _respawning:
		return
	# [CATAPULTE 2.4] (sécurité) une chute pendant une luge : on en sort d'abord
	if sled_ride != null and is_instance_valid(sled_ride):
		sled_ride.force_release(self)
	if death_guard.is_valid() and death_guard.call():
		_fall_timer = 0.0
		_doomed_timer = 0.0
		_last_support_y = global_position.y
		return
	death_count += 1
	print("[MORT] chute ! (mort n°", death_count, ")")
	Sfx.play("chute")   # [BRUITAGES 1.34] « waaah » qui s'éloigne
	emit_signal("died")
	if not respawn_on_death:
		# Variante "game over" : on recharge simplement le niveau.
		get_tree().call_deferred("reload_current_scene")
		return
	_respawning = true
	_pad_boost_left = 0.0   # [BOOST 1.65] pas de turbo qui continue après une mort
	_respawn_sample = _pick_respawn_sample()
	chain.release()
	_fall_timer = 0.0
	# Petit fondu de l'image du pingouin pour que la téléportation ne soit pas brutale.
	var tween := create_tween()
	tween.tween_property(animated_sprite, "modulate:a", 0.0, 0.25)
	tween.tween_callback(_do_respawn)
	tween.tween_property(animated_sprite, "modulate:a", 1.0, 0.35)


# Choisit l'échantillon "sûr" pris environ respawn_rewind_time secondes avant
# la dernière glisse au sol (ou le plus ancien disponible).
func _pick_respawn_sample():
	# [TUTO 1.41] tuto par ateliers : retour au début de l'atelier en cours
	var tuto = get_tree().get_first_node_in_group("tutorial")
	if tuto != null:
		var ts = tuto.respawn_sample(global_position.x)
		if ts != null:
			return {"pos": ts.pos, "vel": ts.vel, "time": _last_ground_time}
	# [SANS FIN 1.32] niveau Sans fin : début de l'île d'avant le trou raté
	var endless = get_tree().get_first_node_in_group("endless")
	if endless != null:
		var s = endless.respawn_sample(global_position.x, self)   # [AVALANCHE 2.39] + qui réapparaît
		if s != null:
			return {"pos": s.pos, "vel": s.vel, "time": _last_ground_time}
	# [ŒUF 1.59] niveau à points de passage (« Le Half-Pipe de l'œuf ») :
	# réapparition au dernier point de passage atteint. Le générateur renvoie
	# null après l'arrivée (on laisse alors la règle du half-pipe ci-dessous).
	var course = get_tree().get_first_node_in_group("course_checkpoints")
	if course != null:
		var cs = course.respawn_sample(global_position)
		if cs != null:
			return {"pos": cs.pos, "vel": cs.vel, "time": _last_ground_time}
	# [BONUS 1.20] pendant les figures bonus après l'arrivée, une chute (par
	# exemple dans le trou entre la dernière île et le half-pipe) fait
	# réapparaître directement sur le deck de gauche du half-pipe, sans élan :
	# on ne repart pas avant la ligne d'arrivée et on ne perd pas le bonus.
	if RaceManager.bonus_active or RaceManager.free_ride:   # [MODES 1.25] + half-pipe libre (Chill)
		var p = RaceManager.bonus_respawn_point()
		if p != null:
			return {"pos": p, "vel": Vector2(300, 0), "time": _last_ground_time}
	if _safe_history.is_empty():
		return null
	var limit := _last_ground_time - respawn_rewind_time
	var chosen = _safe_history[0]
	for sample in _safe_history:
		if sample.time <= limit:
			chosen = sample
	return chosen


func _do_respawn() -> void:
	if _respawn_sample != null:
		global_position = _respawn_sample.pos + Vector2(0, -30)
		# On rend l'élan qu'on avait à cet endroit (limité pour rester jouable).
		_velocity = _respawn_sample.vel.limit_length(1200.0)
		# On oublie l'historique postérieur : si on meurt encore, on rembobine plus loin.
		while _safe_history.size() > 1 and _safe_history.back().time > _respawn_sample.time:
			_safe_history.pop_back()
		_last_ground_time = _respawn_sample.time
	else:
		global_position = last_safe_position + Vector2(0, -40)
		# On repart avec un petit élan dans le sens où l'on regardait.
		_velocity = Vector2(200 * facing, 0)
	rotation = 0.0
	chain_velocity = Vector2.ZERO
	_last_support_y = global_position.y   # [CHUTE COURTE 1.51] on repart d'ici
	_doomed_timer = 0.0
	_states.go_to_state(self, "in_air")
	camera.reset_smoothing()  # la caméra saute directement au pingouin
	if not is_bot:   # [AVALANCHE 2.39] un bot qui réapparaît ne fait pas de bruit ni ne réarme les luges
		Sfx.play("reapparition", -4.0)   # [BRUITAGES 1.34] petit « pop »
		get_tree().call_group("sled_catapult", "on_player_respawn")   # [CATAPULTE 2.4]
	_respawning = false
	emit_signal("respawned")


## [TUTO 1.41] Ramène le pingouin en `pos` avec la vitesse `vel`, avec le
## même petit fondu qu'une réapparition (mais sans compter de mort ni jouer
## le « waaah » de chute). Sert à la BOUCLE des ateliers du tuto : arrivé au
## bout de l'atelier sans avoir assez réussi, on recommence au début, ou on
## passe à l'atelier suivant (bouton « Passer »).
func teleport_to(pos: Vector2, vel: Vector2) -> void:
	if _respawning:
		return
	# [CATAPULTE 2.4] (sécurité) on quitte la luge avant d'être déplacé
	if sled_ride != null and is_instance_valid(sled_ride):
		sled_ride.force_release(self)
	_respawning = true
	_pad_boost_left = 0.0   # [BOOST 1.65] pas de turbo qui continue après une mort
	chain.release()
	_fall_timer = 0.0
	var tween := create_tween()
	tween.tween_property(animated_sprite, "modulate:a", 0.0, 0.2)
	tween.tween_callback(func():
		global_position = pos
		_velocity = vel
		rotation = 0.0
		chain_velocity = Vector2.ZERO
		# l'historique des points sûrs est derrière nous : on l'oublie, sinon
		# une chute juste après nous renverrait AVANT le point d'arrivée
		_safe_history.clear()
		last_safe_position = pos
		if landing != null:
			landing.fresh_spawn = true   # [TAIL 1.50] pas de « TAIL ! » gratuit en reprenant l'atelier
		_last_support_y = pos.y   # [CHUTE COURTE 1.51]
		_doomed_timer = 0.0
		_states.go_to_state(self, "in_air")
		camera.reset_smoothing()   # la caméra saute directement au pingouin
		if not is_bot:   # [AVALANCHE 2.39]
			Sfx.play("reapparition", -4.0)
		_respawning = false)
	tween.tween_property(animated_sprite, "modulate:a", 1.0, 0.3)


func _input(event):
	# [GRAPPIN 1.44] clavier + souris : on retient si la souris sert vraiment
	# (mouvement récent ou clic du grappin), voir _get_aim_direction()
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_mouse_moved_at = Time.get_ticks_msec() / 1000.0
	if event.is_action_pressed("hook"):
		_hook_by_mouse = event is InputEventMouseButton
	if Input.is_action_pressed("debug_cam_right") and DEBUG_CAM:
		camera.offset += Vector2(1000,0)
#		camera.offset += lerp(camera.offset, Vector2(1000,0), 0.1)
	elif Input.is_action_pressed("debug_cam_left")  and DEBUG_CAM:
		camera.offset -= Vector2(1000,0)
#		camera.offset += lerp(camera.offset, Vector2(-1000,0), 0.1)

	if event.is_action_pressed("toggle_debug"):
		print('cam debug: ', DEBUG_CAM)
		if DEBUG_CAM:
			DEBUG_CAM = false
			camera.zoom = Vector2(1,1)
			camera.adaptive_zoom_enabled = true  # [NOUVEAU] on rend la main au zoom intelligent
			set_process(true)
		else:
			DEBUG_CAM = true


func _process(_delta): # camera follows player velocity
	if is_bot:
		return   # [AVALANCHE 2.39] bot : sans caméra, rien d'autre à faire ici

	if DEBUG_CAM:
		# [MIGRATION GODOT 4.7] le zoom est INVERSÉ en Godot 4 :
		# zoom 10 (G3, vue très large) == zoom 0.1 (G4).
		camera.adaptive_zoom_enabled = false
		camera.zoom = Vector2(0.1, 0.1)
		set_process(false)

	# [CAMÉRA 1.5] le décalage de caméra selon la vitesse est maintenant géré
	# par AdaptiveCamera.gd ("regard vers l'avant", bien plus ample que ces
	# ±20 px). On ne garde l'ancien calcul que si cette option est coupée.
	if camera.look_ahead_enabled:
		return
	var x = _velocity.x / 2
	var y = _velocity.y / 3
	x = clamp(x, -20, 20)
	y = clamp(y, -20, 20)
	camera.offset = lerp(camera.offset, Vector2(x,y), 0.1)


func calculate_stomp_velocity(linear_velocity: Vector2, impulse: float) -> Vector2:
	var out = linear_velocity
	out.y = -impulse
	return out

func handle_input(delta: float) -> void:
	_states.current._handle_input(self, delta)
	_update_fx_and_trails(delta)   # [ANIMATION 2.14]


# =============================================================================
#  [BEC FIXE 2.14] Le bec de Pinpouin ne saute pas quand le dessin change
# -----------------------------------------------------------------------------
#  Demande de l'équipe : « fais toujours attention que le bec de Pinpouin soit
#  toujours au même endroit que ce qu'il était avant la chute ou une figure,
#  pour que ce soit cohérent ».
#  Les dessins (vol, figures, boule) n'ont pas leur bec au même endroit de
#  l'image : en changeant de dessin, le bec sautait. Outils communs :
#   - beak_px_info(tex) : centre de la zone dessinée et position du bec
#     (moyenne des pixels ORANGE du dessin) en px de l'image ;
#   - sprite_beak_world() : où est le bec à l'écran (repère du monde) avec le
#     dessin affiché maintenant (position, offset, rotations, retournement) ;
#   - beak_from_center() / drawn_center_shift() : bec et centre dessiné par
#     rapport au milieu de l'image, retournement compris.
#  TrixState (figures) et CrashState (chute) s'en servent pour poser leur
#  dessin (et les transitions « ANIMATION 2.14 », plus bas).

var _beak_info_cache := {}
func beak_px_info(tex: Texture2D) -> Dictionary:
	if tex == null:
		return {"center": Vector2(32, 32), "beak": Vector2(32, 32)}
	if _beak_info_cache.has(tex):
		return _beak_info_cache[tex]
	var size := tex.get_size()
	var info := {"center": size * 0.5, "beak": size * 0.5}
	var img := tex.get_image()
	if img != null:
		if img.is_compressed():
			img.decompress()
		var r := img.get_used_rect()
		if r.size.x > 0:
			info["center"] = Vector2(r.position) + Vector2(r.size) * 0.5
		var sum := Vector2.ZERO
		var cnt := 0
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				# orange du bec (palette : 255, 164, 47)
				if c.a > 0.5 and c.r > 0.78 and c.g > 0.4 and c.g < 0.8 and c.b < 0.43:
					sum += Vector2(x + 0.5, y + 0.5)
					cnt += 1
		info["beak"] = sum / cnt if cnt > 0 else info["center"]
	_beak_info_cache[tex] = info
	return info


func _frame_tex(anim: StringName, frame: int) -> Texture2D:
	var sf: SpriteFrames = animated_sprite.sprite_frames
	if sf == null or not sf.has_animation(anim) or sf.get_frame_count(anim) == 0:
		return null
	return sf.get_frame_texture(anim, clampi(frame, 0, sf.get_frame_count(anim) - 1))


func _flip_vec(v: Vector2) -> Vector2:
	if animated_sprite.flip_h:
		v.x = -v.x
	if animated_sprite.flip_v:
		v.y = -v.y
	return v


## Centre dessiné - milieu de l'image (px, retournement compris).
func drawn_center_shift(anim: StringName, frame: int) -> Vector2:
	var tex := _frame_tex(anim, frame)
	if tex == null:
		return Vector2.ZERO
	return _flip_vec(beak_px_info(tex)["center"] - tex.get_size() * 0.5)


## Bec - centre dessiné (px, retournement compris, avant toute rotation).
func beak_from_center(anim: StringName, frame: int) -> Vector2:
	var tex := _frame_tex(anim, frame)
	if tex == null:
		return Vector2.ZERO
	var i: Dictionary = beak_px_info(tex)
	return _flip_vec(i["beak"] - i["center"])


## Position du bec dans le monde, avec le dessin affiché en ce moment.
func sprite_beak_world() -> Vector2:
	var spr: AnimatedSprite2D = animated_sprite
	var tex := _frame_tex(spr.animation, spr.frame)
	if tex == null:
		return spr.global_position
	var local: Vector2 = spr.offset + _flip_vec(beak_px_info(tex)["beak"] - tex.get_size() * 0.5)
	if not spr.centered:
		local += tex.get_size() * 0.5
	return spr.global_transform * local


## [ANIMATION 2.14] (l'ancien « beak_comp », qui faisait glisser le dessin de
## vol après une figure, est remplacé par la pose de récupération : voir
## InAirState et l'en-tête « ANIMATION 2.14 » plus bas.)


# =============================================================================
#  [ANIMATION 2.14] Animation retravaillée (maquettes validées par l'équipe)
# -----------------------------------------------------------------------------
#  Choix de l'équipe (8 points, tous « recommandés ») :
#   1. entrée en figure : 2 images d'anticipation (il se ramasse) ;
#   2. figure centrée sur le CORPS (plus accrochée par le bec) ;
#   3. sortie : pose de récupération (wiggle1, puis vol étiré) ;
#   4. chute : écrasé sur le dos (2 images) avant la boule ;
#   5. fin de chute : il se déroule (2 images) avant de s'asseoir ;
#   6. traînées : d'abord pendant la vrille, puis (retour équipe) seulement
#      à grande vitesse, à partir de 130 km/h ;
#   7. toupie redessinée, puis (retour équipe) remise comme à l'origine ;
#   8. vol : les deux nageoires battent ensemble (2 images).
#  Les images ajoutées sont dans sprites/pingouin/anim214/ (faites à partir des
#  dessins d'origine ; Lorem peut les remplacer avec les mêmes noms).
#
#  fx_sprite : un 2e dessin, posé librement dans le monde, qui REMPLACE le
#  dessin normal pendant une transition (le dessin normal est caché). Il ne
#  dépend pas des pistes de l'AnimationPlayer. Un état qui veut l'afficher
#  appelle show_fx() à chaque image ; s'il ne le fait plus, il disparaît tout
#  seul (le dessin normal revient).
const ANIM214_DIR := "res://sprites/pingouin/anim214/"
var fx_tex := {}                 # nom -> Texture2D (images de transition)
var fx_sprite: Sprite2D = null
var _fx_frame := -1              # image de physique du dernier show_fx()
var _fx_hid_main := false        # c'est nous qui avons caché le dessin normal
var _trail_sprites := []         # 2 fantômes de la vrille
var _trail_hist := []            # [texture, Transform2D, flip_h, offset, centered] des dernières images
# [ANIMATION 2.14, retour équipe] « enlève les traînées (de la vrille) mais
# rajoute des traînées uniquement quand Pinpouin va très vite, proche de la
# vitesse maximum » : à partir de 130 km/h (même échelle que le compteur :
# 55 px = 1 m), au sol comme en l'air, plus marquées jusqu'à 160 km/h.
const TRAIL_PX_PER_METER := 55.0
const TRAIL_MIN_KMH := 130.0     # en dessous, pas de traînées
const TRAIL_FULL_KMH := 160.0    # opacité maximale à partir d'ici
# Les 2 fantômes sont collés derrière Pinpouin, à TRAIL_GAP px dans le sens
# opposé à sa vitesse (au 1er essai : 2 et 4 images de retard, mais à plus de
# 2 000 px/s ils restaient à 100-200 px derrière, comme un 2e pingouin)
const TRAIL_GAP := [16.0, 32.0]
const TRAIL_ALPHA := [0.35, 0.18]


func _setup_anim214() -> void:
	for n in ["tuck_1", "tuck_2", "recover_2", "impact_1", "impact_2", "unroll_1", "unroll_2",
			"fly_flap_2", "fly_flap_3", "toupie_1", "toupie_2", "toupie_3", "toupie_4",
			"toupie_5", "toupie_6", "toupie_7", "toupie_8"]:
		var t = load(ANIM214_DIR + n + ".png")
		if t != null:
			fx_tex[n] = t
	var wig = load("res://sprites/pingouin/wiggle/wiggle1.png")   # dessin d'origine
	if wig != null:
		fx_tex["recover_1"] = wig
	fx_sprite = Sprite2D.new()
	fx_sprite.name = "FxSprite"
	fx_sprite.top_level = true
	fx_sprite.visible = false
	fx_sprite.z_index = animated_sprite.z_index
	add_child(fx_sprite)
	for i in 2:
		# fantômes ACCROCHÉS au dessin de Pinpouin (ils le suivent exactement,
		# même après son déplacement dans l'image), dessinés derrière lui
		var g := Sprite2D.new()
		g.name = "Trail%d" % i
		g.visible = false
		g.show_behind_parent = true
		g.modulate.a = TRAIL_ALPHA[i]
		animated_sprite.add_child(g)
		_trail_sprites.append(g)
	var sf: SpriteFrames = animated_sprite.sprite_frames
	if sf == null:
		return
	# 8. vol : les 2 images de battement ajoutées au dessin « fly » (image 0 =
	# dessin d'origine, gardé ; InAirState fait la boucle 1 <-> 2)
	if sf.has_animation(&"fly") and sf.get_frame_count(&"fly") == 1 and fx_tex.has("fly_flap_2"):
		sf.add_frame(&"fly", fx_tex["fly_flap_2"])
		sf.add_frame(&"fly", fx_tex["fly_flap_3"])
	# 7. toupie : [ANIMATION 2.14, retour équipe] « la toupie remets-la comme
	# au tout début, c'est bien mieux » : la figure « trick_spin » garde ses
	# dessins d'origine (« spin », il roule à plat). Les brouillons
	# toupie_1-8 restent dans anim214/ mais ne sont plus branchés.


## Affiche l'image de transition `tex_name`, son centre dessiné en `center`
## (monde), tournée de `rot` (monde), à la place du dessin normal.
func show_fx(tex_name: String, center: Vector2, rot: float) -> void:
	if fx_sprite == null or not fx_tex.has(tex_name):
		return
	var tex: Texture2D = fx_tex[tex_name]
	fx_sprite.texture = tex
	fx_sprite.centered = true
	fx_sprite.flip_h = animated_sprite.flip_h
	fx_sprite.offset = -_flip_vec(beak_px_info(tex)["center"] - tex.get_size() * 0.5)
	fx_sprite.global_position = center
	fx_sprite.global_rotation = rot
	fx_sprite.visible = true
	if animated_sprite.visible:
		animated_sprite.visible = false
		_fx_hid_main = true
	_fx_frame = Engine.get_physics_frames()


func hide_fx() -> void:
	if fx_sprite != null:
		fx_sprite.visible = false
	if _fx_hid_main:
		animated_sprite.visible = true
		_fx_hid_main = false


## Angle (repère du dessin, avant rotation, retournement compris) de la
## direction centre dessiné -> bec d'une image de transition.
func fx_beak_angle(tex_name: String) -> float:
	if not fx_tex.has(tex_name):
		return 0.0
	var i: Dictionary = beak_px_info(fx_tex[tex_name])
	return _flip_vec(i["beak"] - i["center"]).angle()


## Hauteur de la zone dessinée d'une image de transition (px).
func fx_drawn_height(tex_name: String) -> float:
	if not fx_tex.has(tex_name):
		return 0.0
	var img: Image = (fx_tex[tex_name] as Texture2D).get_image()
	if img == null:
		return 0.0
	if img.is_compressed():
		img.decompress()
	return float(img.get_used_rect().size.y)


func _update_fx_and_trails(delta: float) -> void:
	# transition qui n'a pas été redemandée à cette image : on la retire
	if fx_sprite != null and fx_sprite.visible and _fx_frame != Engine.get_physics_frames():
		hide_fx()
	# 6. traînées de la vrille : copie du dessin visible, 2 et 4 images plus tôt
	if _trail_sprites.is_empty():
		return
	var kmh: float = _velocity.length() / TRAIL_PX_PER_METER * 3.6
	var src: Node2D = fx_sprite if (fx_sprite != null and fx_sprite.visible) else animated_sprite
	var tex: Texture2D = null
	var off := Vector2.ZERO
	var centered := true
	if src == fx_sprite:
		tex = fx_sprite.texture
		off = fx_sprite.offset
	elif animated_sprite.sprite_frames != null and animated_sprite.sprite_frames.has_animation(animated_sprite.animation):
		tex = animated_sprite.sprite_frames.get_frame_texture(animated_sprite.animation, animated_sprite.frame)
		off = animated_sprite.offset
		centered = animated_sprite.centered
	_trail_hist.append([tex, src.global_transform, animated_sprite.flip_h, off, centered])
	while _trail_hist.size() > 6:
		_trail_hist.pop_front()
	var active: bool = kmh >= TRAIL_MIN_KMH and src.visible and sled_ride == null
	# de 40 % (130 km/h) à 100 % (160 km/h) de l'opacité des fantômes
	var strength: float = clampf(0.4 + 0.6 * (kmh - TRAIL_MIN_KMH) / (TRAIL_FULL_KMH - TRAIL_MIN_KMH), 0.4, 1.0)
	# (pas pendant une transition : le dessin normal est alors caché)
	active = active and src == animated_sprite
	# direction « derrière » dans le repère du dessin (qui tourne avec Pinpouin)
	var back: Vector2 = (-_velocity.normalized()).rotated(-animated_sprite.global_rotation)
	for i in 2:
		var g: Sprite2D = _trail_sprites[i]
		if not active or tex == null:
			g.visible = false
			continue
		g.texture = tex
		g.position = back * TRAIL_GAP[i] * (0.6 + 0.4 * strength)
		g.rotation = 0.0
		g.flip_h = animated_sprite.flip_h
		g.offset = off
		g.centered = centered
		g.modulate.a = TRAIL_ALPHA[i] * strength
		g.visible = true

# [MIGRATION GODOT 4.7] `update()` existe déjà dans CanvasItem en G3 mais plus en G4 ;
# la fonction (inutilisée) est conservée telle quelle pour ne rien casser.
func update() -> void:
	_states.current._update(self)

## [GRAPPIN 1.44] souris bougée depuis moins de ce temps (s) = on vise avec elle
const MOUSE_AIM_MEMORY := 2.0
var _mouse_moved_at := -100.0     # dernier mouvement réel de la souris (s)
var _hook_by_mouse := false       # dernier grappin lancé au clic (et pas à Espace)

## [PILOTE AUTO 2.0] visée du pilote automatique du mode enfant (KidAssist) ;
## Vector2.ZERO = pas de pilote, visée normale selon les commandes
var pilot_aim := Vector2.ZERO

func _get_aim_direction() -> Vector2:
	if pilot_aim != Vector2.ZERO:
		return pilot_aim   # [PILOTE AUTO 2.0]
	match Settings.controls:
		Settings.GAMEPAD:
			return Vector2(
				Input.get_action_strength("aim_right") - Input.get_action_strength("aim_left"),
				Input.get_action_strength("aim_down") - Input.get_action_strength("aim_up")).normalized()
		Settings.TOUCH:
			# [MOBILE] visée fournie par le bouton GRAPPIN tactile (glissé du doigt).
			# Vector2.ZERO => les états de grappin utilisent la visée par défaut
			# (vers l'avant et le haut), comme quand on ne vise pas à la manette.
			return Settings.touch_aim
		Settings.KBD_MOUSE, _:
			# [GRAPPIN 1.44] retour de Léo : « des fois le grappin part vers
			# l'arrière ». Au clavier, la touche Espace visait la SOURIS, même
			# posée et oubliée dans un coin de l'écran (souvent à gauche,
			# derrière le pingouin qui file vers la droite). Maintenant :
			#  - clic du grappin, ou souris bougée depuis moins de
			#    MOUSE_AIM_MEMORY s : on vise la souris, comme avant ;
			#  - sinon (Espace, souris immobile) : visée par défaut, vers
			#    l'avant et le haut (Vector2.ZERO, comme manette sans stick).
			var mouse_recent: bool = Time.get_ticks_msec() / 1000.0 - _mouse_moved_at < MOUSE_AIM_MEMORY
			if _hook_by_mouse or mouse_recent:
				return (get_global_mouse_position() - global_position).normalized()
			return Vector2.ZERO


## [VISÉE 2.40] Tir « tamponné » (option Settings.hook_buffer, demande de
## l'équipe du 20/12) : un crochet lancé alors que rien d'accrochable n'était
## dans la visée (aide comprise) est relancé si, pendant les
## HookAssist.BUFFER_TIME s qui suivent, bouton toujours tenu, une surface
## accrochable arrive dans la visée (on a appuyé un poil trop tôt, la prise
## n'était pas encore à portée). Il repart alors de Pinpouin vers elle.
func _update_hook_buffer(delta: float) -> void:
	if is_bot or not Settings.hook_buffer or hook_will_hold or not chain.flying:
		return
	hook_shot_t += delta
	if hook_shot_t > HookAssist.BUFFER_TIME or not inp.is_action_pressed("hook"):
		return
	var aim := _get_aim_direction()
	var res: Dictionary = HookAssist.resolve(self, aim if aim != Vector2.ZERO else HookAssist.default_dir(self))
	if res.ok:
		hook_will_hold = true
		chain.shoot(res.dir)


func _on_Chain_chain_hooked(current_length):
	chain_length = current_length
	if not is_bot:   # [AVALANCHE 2.39] les bots sont muets
		Sfx.play("grappin_accroche")   # [BRUITAGES 1.34] le crochet se plante



# =============================================================================
#  [PUMP MUR 1.54] Pas de pump pour grimper un mur, sauf accroché au grappin
# -----------------------------------------------------------------------------
#  Retour de l'équipe (21/11) : en tapotant PUMP, on remontait les murs
#  verticaux du half-pipe sans élan ni grappin (mesuré : +969 px au-dessus du
#  fond en tapotant, +359 px en le tenant, 0 sans pump ; Pinpouin finissait
#  par sortir du half-pipe). Chaque appui donne une impulsion (pump_impulse)
#  et l'accélération continue s'ajoute : sur un mur, ça battait la gravité.
#  Choix de l'équipe :
#   - « mur » = surface sous Pinpouin plus raide que PUMP_WALL_DEG (75°) ;
#   - le pump n'y est bloqué qu'EN MONTÉE (en redescendant le mur, il
#     accélère comme avant : c'est le geste normal du half-pipe) ;
#   - il marche quand même si Pinpouin est « correctement agrippé » : le
#     grappin tient ET le crochet est plus haut que lui (il se hisse le long
#     du mur). Accroché au sol, l'état est HookingOnGroundState, qui n'avait
#     pas de pump : il l'appelle maintenant dans ce cas-là seulement.
#  Partout ailleurs, le pump ne change pas (même formule que PumpState 1.10).
# =============================================================================
## Pente (degrés) au-delà de laquelle la surface est un « mur » pour le pump.
# [DEV PHYSIQUE 2.48] PUMP_WALL_DEG : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var PUMP_WALL_DEG := 75.0


## [PUMP MUR 1.54] Vrai si Pinpouin est sur un mur (> PUMP_WALL_DEG) en train
## de MONTER, sans être correctement accroché (grappin qui tient, crochet
## au-dessus de lui) : le pump n'a alors aucun effet.
func pump_blocked_on_wall() -> bool:
	var n := _get_ground_normal()
	if n == Vector2.ZERO:
		return false
	# pente de la surface = angle entre sa normale et la verticale
	var slope_deg := rad_to_deg(acos(clampf(-n.y, -1.0, 1.0)))
	if slope_deg <= PUMP_WALL_DEG:
		return false          # pas un mur : pump normal
	if _velocity.y >= 0.0:
		return false          # il redescend le mur : pump normal
	if chain.hooked and chain.tip.y < global_position.y:
		return false          # bien accroché au-dessus : il peut se hisser
	return true


# =============================================================================
#  [PUMP MONTÉE 2.15] Le PUMP n'accélère plus en montée, sauf au grappin
# -----------------------------------------------------------------------------
#  Demande de l'équipe : « que le pump n'accélère plus en montée s'il n'a pas
#  le grappin ; en revanche si on est grappiné on peut encore l'utiliser ».
#  Choix validés :
#   - « montée » = pente de plus de PUMP_UPHILL_DEG (5°) qu'il est en train de
#     MONTER (sens de sa vitesse le long du sol, ou sens où il regarde s'il est
#     presque arrêté) ; les petites bosses et le quasi-plat restent pompables ;
#   - au grappin, le PUMP remarche si le crochet est DEVANT lui (dans le sens
#     de la montée) ou AU-DESSUS : il pompe en tirant vers le crochet ;
#   - jamais bloqué : la marche (touche Avancer, à petite vitesse) reste
#     possible, il remonte lentement ;
#   - retour au joueur : bouton PUMP grisé sur téléphone (TouchControls) et
#     petit son « vide » quand on pompe pour rien (_update_sounds) ;
#   - en l'air, le PUMP (descendre plus vite) ne change pas.
#  La règle des MURS (1.54) reste : au-delà de 75°, crochet au-dessus exigé.
# [DEV PHYSIQUE 2.48] PUMP_UPHILL_DEG : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var PUMP_UPHILL_DEG := 5.0


## [PUMP MONTÉE 2.15] Vrai si Pinpouin monte une pente de plus de 5° au sol,
## sans grappin qui tient devant ou au-dessus de lui.
func pump_blocked_uphill() -> bool:
	if not is_on_ground:
		return false
	var n := _get_ground_normal()
	if n == Vector2.ZERO:
		return false
	var slope_deg := rad_to_deg(acos(clampf(-n.y, -1.0, 1.0)))
	if slope_deg < PUMP_UPHILL_DEG:
		return false
	var tangent := Vector2(-n.y, n.x)                  # le long du sol, vers la droite
	var vt := _velocity.dot(tangent)
	var dir: float = signf(vt) if absf(vt) > 30.0 else float(facing)
	var move: Vector2 = tangent * dir                  # sens où il avance le long du sol
	if move.y >= 0.0:
		return false          # il descend (ou c'est plat) : pump normal
	if chain.hooked:
		var to_tip: Vector2 = chain.tip - global_position
		if to_tip.y < 0.0 or to_tip.dot(move) > 0.0:
			return false      # crochet au-dessus ou devant : il peut pomper
	return true


## [PUMP MONTÉE 2.15] PUMP sans effet : mur en montée (1.54) ou montée (2.15).
func pump_blocked() -> bool:
	return pump_blocked_on_wall() or pump_blocked_uphill()


# =============================================================================
#  [SAUT MUR 1.58] Plus d'escalade en sautant contre un mur
# -----------------------------------------------------------------------------
#  Retour de l'équipe (22/11) : collé à une paroi verticale, on pouvait
#  grimper juste en sautant (le saut d'origine, JumpingState.enter, donne
#  toujours une vitesse VERS LE HAUT de l'écran, même sur un mur ; on
#  retombe sur le mur, on ressaute… Mesuré dans le half-pipe : 489 px de
#  hauteur sans sauter, 662 à 668 px en tapotant SAUT).
#  Choix de l'équipe, comme pour le PUMP (1.54) :
#   - « mur » = surface plus raide que PUMP_WALL_DEG (75°) ;
#   - sauf si le grappin tient avec le crochet AU-DESSUS de Pinpouin ;
#   - sur un mur, SAUT « repousse du mur » : Pinpouin se décolle à
#     l'horizontale (WALL_JUMP_PUSH), en gardant sa vitesse verticale :
#     aucune hauteur gagnée. Ici, en montée comme en descente : sinon on
#     ressauterait à chaque retombée.
#  Le saut « coyote » (juste après avoir quitté le sol) suit la même règle,
#  grâce à la dernière normale de sol retenue (_last_ground_normal).
# =============================================================================
# [DEV PHYSIQUE 2.48] WALL_JUMP_PUSH : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var WALL_JUMP_PUSH := 450.0          # px/s : vitesse pour se décoller du mur
var _last_ground_normal := Vector2.UP  # normale du dernier sol touché (saut coyote)

## [SAUT MUR 1.58] Normale du mur si un saut maintenant doit seulement
## « repousser du mur » ; Vector2.ZERO si le saut normal est permis.
func wall_jump_normal() -> Vector2:
	var n: Vector2 = _get_ground_normal() if (is_on_ground or is_almost_on_ground) else Vector2.ZERO
	if n == Vector2.ZERO:
		n = _last_ground_normal      # saut coyote : on regarde le sol qu'on vient de quitter
	var slope_deg := rad_to_deg(acos(clampf(-n.y, -1.0, 1.0)))
	if slope_deg <= PUMP_WALL_DEG:
		return Vector2.ZERO          # pas un mur : saut normal
	if chain.hooked and chain.tip.y < global_position.y:
		return Vector2.ZERO          # bien accroché au-dessus : saut normal
	return n


## [PUMP MUR 1.54] Accélération du pump (formule de PumpState 1.10, inchangée),
## sauf sur un mur en montée sans grappin.
## [PUMP PUISSANCE 1.68] Puissance du pump (px²/s³, par unité de masse),
## calculée pour que, sur le plat, à pump_max_speed, le pump compense juste
## la résistance de l'air (k·v²) et la glace (μ·g) : P = (k·v² + μ·g)·v.
## Avec les réglages actuels : (94,6 + 16)·1650 ≈ 182 500.
func pump_power() -> float:
	var v := maxf(pump_max_speed, 1.0)
	return (drag_coefficient() * v * v + maxf(ground_friction, 0.0) * gravity) * v


func apply_pump_accel(delta: float) -> void:
	if pump_blocked():   # [PUMP MONTÉE 2.15] (avant : seulement les murs)
		return
	var v: Vector2 = _velocity
	var speed := v.length()
	if speed < 1.0:
		return
	var dir := v / speed
	# composante de la direction vers le bas : > 0 en descente, < 0 en montée
	var slope := clampf(dir.y, -1.0, 1.0)
	var accel: float = pump_accel
	if slope > 0.0:
		accel += gravity * slope * pump_slope_bonus
	# [PUMP PUISSANCE 1.68] Comme un moteur ou des jambes : FORCE limitée à
	# basse vitesse, PUISSANCE limitée à haute vitesse.
	#  - sous pump_max_speed : exactement le pump d'avant (450 px/s², bonus
	#    en descente). Essai d'une puissance pure (gain = P / v partout) :
	#    aux bots, le pump devenait trop faible entre 400 et 1650 px/s
	#    (Flat 64,5 -> 86 s, Sans fin : 0 saut sur 37, Hook you fool pas fini) ;
	#  - au-dessus : plus de coupure, le gain vaut P / v (≈ 110 px/s² à 1650,
	#    60 à 3000), P réglée pour que sur le PLAT, à pump_max_speed, le pump
	#    compense juste l'air et la glace (pump_power()). C'est l'air qui
	#    fixe la vitesse d'équilibre ; en descente, le pump aide encore un peu.
	if speed > pump_max_speed:
		accel = minf(accel, pump_power() / speed)
	if slope < 0.0:
		accel *= pump_uphill_factor
	_velocity = dir * (speed + accel * delta)


## [PUMP MUR 1.54] Impulsion d'un nouvel appui sur PUMP (PumpState 1.10,
## inchangée), sauf sur un mur en montée sans grappin.
func apply_pump_impulse() -> void:
	if pump_blocked():   # [PUMP MONTÉE 2.15]
		return
	var speed: float = _velocity.length()
	if speed > 1.0:
		# [PUMP PUISSANCE 1.68] sous pump_max_speed : +pump_impulse comme
		# avant ; au-dessus (avant : rien), une impulsion qui suit la même
		# loi de puissance que l'accélération : +90 × (P / v) / 450, soit
		# ~+22 px/s à 1650, ~+12 à 3000.
		var gain: float = pump_impulse
		if speed > pump_max_speed:
			gain = pump_impulse * (pump_power() / speed) / maxf(pump_accel, 1.0)
		_velocity *= (speed + gain) / speed


# [ATTERRISSAGES 1.40] Joue l'animation d'un état au sol en respectant la
# posture : debout sur les pattes (« glide_feet ») après un atterrissage bien
# droit, ou l'animation d'origine (à plat ventre) après un nose.
func play_ground_anim(anim_name: String) -> void:
	if landing != null and landing.ride_pose == "feet":
		anim_player.play("glide_feet")
	else:
		anim_player.play(anim_name)


# [BOOST FIGURE 1.30] Appelé par TrickScore.bank() quand les points d'un saut
# sont gagnés. combo = nombre de figures du saut (1 à MAX_COMBO).
func trick_boost(combo: int) -> void:
	if combo <= 0 or trick_boost_base <= 0.0:
		return
	var amount := trick_boost_base + trick_boost_per_combo * float(combo - 1)
	# direction : celle de la vitesse ; à l'arrêt, vers où regarde le pingouin
	var dir := _velocity.normalized()
	if _velocity.length() < 50.0:
		dir = Vector2(-1.0 if animated_sprite.flip_h else 1.0, 0.0)
	_velocity += dir * amount
	_trick_boost_left = trick_boost_time
	_trick_boost_extra = amount


## [GRAPPIN 2.43] Le coup de fouet est-il encore actif ? (0 par défaut depuis
## la 2.43 ; 1 au panneau F2 pour le remettre). Lu aussi par SwingGuide
## (zone rose), TutorialCoach (invite « Lâche ! ») et HookAuto.
func whip_on() -> bool:
	return hook_whip_enabled >= 0.5


## [GRAPPIN SPEEDRUNNERS 2.25] Coup de fouet au lâcher du grappin.
## Appelé par HookingInAirState.exit() au moment où le joueur lâche une corde
## accrochée, en l'air. Regarde l'angle de la vitesse : en montée vers
## l'avant dans la fenêtre => gain de vitesse. Renvoie le gain (0 = lâcher
## normal, trop tôt ou trop tard : rien n'est perdu).
func hook_whip() -> float:
	# [GRAPPIN 2.43] coup de fouet retiré par défaut : lâcher normal, toujours
	if not whip_on():
		return 0.0
	if not new_hook() or is_on_ground:
		return 0.0
	var speed := _velocity.length()
	# [CALIBRAGE 2.26] seuil 100 -> hook_whip_min_speed (700 px/s)
	if speed < hook_whip_min_speed or _velocity.y >= 0.0:
		return 0.0   # trop lent, ou il ne monte pas : lâcher normal
	# angle au-dessus de l'horizontale, quel que soit le côté (gauche/droite)
	var ang := rad_to_deg(atan2(-_velocity.y, absf(_velocity.x)))
	var lo := hook_whip_kid_min_deg if Settings.kid_mode else hook_whip_min_deg
	var hi := hook_whip_kid_max_deg if Settings.kid_mode else hook_whip_max_deg
	if ang < lo or ang > hi:
		return 0.0
	var perfect := ang >= hook_whip_perfect_min_deg and ang <= hook_whip_perfect_max_deg
	# [CALIBRAGE 2.26] gain fixe (avant : part de la vitesse, plafonnée)
	var amount := hook_whip_perfect_gain if perfect else hook_whip_gain
	if amount <= 0.0:
		return 0.0
	_velocity += _velocity / speed * amount
	# Réutilise la mécanique du boost de figure (part non freinée par l'air,
	# qui décroît linéairement, + traînée rose). Elle décroît sur
	# trick_boost_time : on règle la part de départ pour qu'elle vaille
	# `amount` au début et 0 après hook_whip_time secondes.
	var t := maxf(hook_whip_time, 0.05)
	_trick_boost_left = t
	_trick_boost_extra = amount * trick_boost_time / t
	Sfx.play("boost", -4.0, 1.25 if perfect else 1.05)
	emit_signal("hook_whipped", amount, perfect)
	_show_whip_text(perfect)
	return amount


## [GRAPPIN SPEEDRUNNERS 2.25] Petit texte rose qui monte au-dessus de
## Pinpouin (« COUP DE FOUET ! » ou « PARFAIT ! ») puis disparaît.
## Ajouté au parent du pingouin (le niveau) pour ne pas tourner avec lui.
func _show_whip_text(perfect: bool) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var label := Label.new()
	label.text = "PARFAIT !" if perfect else "COUP DE FOUET !"
	label.add_theme_font_size_override("font_size", 40 if perfect else 30)
	label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.75))
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.15))
	label.add_theme_constant_override("outline_size", 8)
	label.z_index = 50
	parent.add_child(label)
	# Le texte SUIT Pinpouin (vu au 1er essai : posé dans le niveau, il
	# restait loin derrière lui, qui part vite après le coup de fouet) et
	# monte doucement au-dessus de sa tête pendant 0,9 s.
	var follow := func(k: float) -> void:
		if is_instance_valid(label) and is_inside_tree():
			label.global_position = global_position + Vector2(-label.size.x * 0.5, -130.0 - 70.0 * k)
	follow.call(0.0)
	var tw := label.create_tween()
	tw.set_parallel(true)
	tw.tween_method(follow, 0.0, 1.0, 0.9)
	tw.tween_property(label, "modulate:a", 0.0, 0.55).set_delay(0.35)
	tw.chain().tween_callback(label.queue_free)




# =============================================================================
#  [BOOST 1.65] Turbo des zones de boost (BoostArea.gd), façon Trackmania.
#  Appelé À CHAQUE IMAGE par une zone tant que le pingouin est dedans :
#   dir    : sens de la flèche dans le monde
#   accel  : accélération en px/s² (force × BoostArea.BOOST_MAX_ACCEL)
#   time   : durée du turbo après la sortie de la zone
#   color  : couleur de la flèche (la traînée prend cette couleur)
#   ground : boost de sol (on pousse le long de la pente) ou d'air
#  Si deux zones se touchent, la plus forte l'emporte.
# =============================================================================
func pad_boost(dir: Vector2, accel: float, time: float, color: Color, ground: bool) -> void:
	if _pad_boost_left > 0.0 and accel < _pad_boost_accel:
		_pad_boost_left = maxf(_pad_boost_left, time)   # une zone plus faible prolonge seulement
		return
	_pad_boost_dir = dir.normalized()
	_pad_boost_accel = accel
	_pad_boost_left = time
	_pad_boost_time = maxf(time, 0.01)
	_pad_boost_color = color
	_pad_boost_ground = ground


## [BOOST 1.65] Applique le turbo en cours (appelé avant l'air et le frottement).
func _apply_pad_boost(delta: float) -> void:
	if _pad_boost_left <= 0.0:
		return
	_pad_boost_left -= delta
	# le turbo est plein, puis s'éteint en douceur sur le dernier tiers
	var fade := clampf(_pad_boost_left / (_pad_boost_time / 3.0), 0.0, 1.0)
	var dir := _pad_boost_dir
	if _pad_boost_ground and is_on_ground:
		# au sol : on pousse le long de la pente (jamais dans le sol ni pour
		# décoller), dans le sens de la flèche
		var n := _get_ground_normal()
		if n != Vector2.ZERO:
			var tangent := Vector2(-n.y, n.x)
			if tangent.dot(dir) < 0.0:
				tangent = -tangent
			dir = tangent
	_velocity += dir * _pad_boost_accel * fade * delta


## [BOOST 1.65] Vrai pendant un turbo (pour la traînée colorée).
func is_pad_boosting() -> bool:
	return _pad_boost_left > 0.0 and _pad_boost_accel > 0.0

# [NEIGE 1.31] Crée les 3 gerbes (une seule fois) puis les règle à chaque image.
func _make_snow_spray() -> void:
	# couleurs tirées au hasard pour chaque grain : neige blanche → glace bleue
	var colors := Gradient.new()
	colors.set_color(0, Color(1, 1, 1))
	colors.set_color(1, Color(0.30, 0.62, 0.98))      # éclat de glace bien bleu
	colors.add_point(0.45, Color(0.92, 0.97, 1.0))    # neige
	colors.add_point(0.75, Color(0.55, 0.80, 1.0))    # glace claire
	# fondu : opaque au départ, transparent en fin de vie
	# un grain = un carré blanc de 1 px (agrandi par scale_amount) : sans
	# texture, un CPUParticles2D ne dessine rien
	var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var grain := ImageTexture.create_from_image(img)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.95))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	for i in snow_spray_speeds.size():
		var p := CPUParticles2D.new()
		p.top_level = true             # les grains restent là où ils sont tombés
		p.z_index = -1                 # derrière le pingouin
		p.emitting = false
		p.amount = snow_spray_amount * (i + 1)   # 28 / 56 / 84 : de plus en plus dense
		p.lifetime = 0.45 + 0.1 * i
		p.local_coords = false
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 6.0
		p.spread = 22.0 + 6.0 * i
		p.gravity = Vector2(0, 980)
		p.damping_min = 20.0
		p.damping_max = 60.0
		p.angular_velocity_min = -180.0
		p.angular_velocity_max = 180.0
		p.texture = grain
		p.color_initial_ramp = colors
		p.color_ramp = fade
		add_child(p)
		_sprays.append(p)


func _update_snow_spray() -> void:
	if _sprays.is_empty():
		_make_snow_spray()
	var speed := _velocity.length()
	# sens de la projection : vers l'arrière et un peu vers le haut
	var back := -_velocity.normalized() if speed > 1.0 else Vector2.LEFT
	var dir := (back + Vector2(0, -1.3)).normalized()   # en panache, vers le haut
	# point de départ : sous les pattes (le pingouin suit la pente)
	var feet := global_position + Vector2(-back.x * 6.0, 14.0).rotated(rotation)
	# le pingouin bouge APRÈS ce réglage (move_and_slide) : on vise là où il
	# sera, sinon à grande vitesse la gerbe démarre loin derrière les pattes
	feet += _velocity * get_physics_process_delta_time()
	var t := clampf(speed / ground_max_speed, 0.0, 1.5)   # 0 à l'arrêt, 1 à la vitesse max
	var boosting := _trick_boost_left > 0.0
	# gerbe active seulement au sol et hors grappin / chute (pas en mode « sonné »)
	var on_snow: bool = is_on_ground and _states != null and _states.current != null \
		and _states.current.super_state_name == "ON_GROUND"
	for i in _sprays.size():
		var p: CPUParticles2D = _sprays[i]
		p.emitting = on_snow and speed >= snow_spray_speeds[i]
		p.global_position = feet
		p.direction = dir
		p.initial_velocity_min = 80.0 + 300.0 * t
		p.initial_velocity_max = 180.0 + 620.0 * t
		# taille des grains en pixels du monde (la caméra dézoome souvent ~×0,5)
		p.scale_amount_min = 5.0 + 4.0 * t + 2.0 * i
		p.scale_amount_max = 9.0 + 9.0 * t + 3.0 * i
		p.modulate = Color(1.0, 0.6, 0.9) if boosting else Color.WHITE



# =============================================================================
#  [BRUITAGES 1.34] Sons continus et petits événements du pingouin
#  (voir src/autoload/Sfx.gd). Les boucles sont redemandées à chaque image
#  avec leur volume : elles s'éteignent toutes seules quand on ne les demande
#  plus (pause, changement de niveau, pingouin figé).
# =============================================================================
var _sfx_was_ground := true
var _sfx_air_time := 0.0
var _sfx_last_vy := 0.0

func _update_sounds() -> void:
	var speed := _velocity.length()
	var dt := get_physics_process_delta_time()
	var gliding: bool = is_on_ground and _states != null and _states.current != null \
		and _states.current.super_state_name == "ON_GROUND"
	# glisse sur la glace : plus fort avec la vitesse ; « rapide » au-delà de 1100 px/s
	if gliding and speed > 60.0:
		Sfx.loop("glisse_boucle", clampf(speed / 900.0, 0.0, 1.0) * 0.55, 0.85 + clampf(speed / 1500.0, 0.0, 1.0) * 0.3)
		if speed > 1000.0:
			Sfx.loop("glisse_rapide_boucle", clampf((speed - 1000.0) / 700.0, 0.0, 1.0) * 0.5)
	# vent en l'air (après un petit moment, pour ne pas souffler à chaque bosse)
	if not is_on_ground:
		_sfx_air_time += dt
		if _sfx_air_time > 0.25:
			Sfx.loop("vent_boucle", clampf(speed / 1600.0, 0.0, 1.0) * 0.45)
			if speed > 1300.0:
				Sfx.loop("vitesse_boucle", clampf((speed - 1300.0) / 600.0, 0.0, 1.0) * 0.35)
	# [SON DU MANUAL 2.0] son PROVISOIRE (généré, en attendant celui de Léo) :
	# frottement fin de la tail ou du bec sur la glace tant qu'on tient un
	# manual, un nose manual ou un Beak ride. Plus fort quand on est bien au
	# milieu de la zone d'équilibre (42°), plus aigu au Beak ride (turbo).
	# En pause en l'air, il se tait (pas de frottement sans sol).
	if landing != null and landing.manual_time > 0.0 and not landing.manual_paused and gliding:
		var lean := absf(rad_to_deg(landing.tail_tilt))
		# 1 au milieu de la zone (42°), 0,5 sur ses bords (22° et 62°)
		var centered := 1.0 - clampf(absf(lean - 42.0) / 40.0, 0.0, 0.5)
		var ride := landing.manual_kind == "beak"
		Sfx.loop("manual_boucle", (0.55 if ride else 0.45) * centered, 1.25 if ride else 1.0)
	# fond sonore : vent arctique lointain, très doux
	Sfx.loop("ambiance_vent", 0.25)
	# atterrissage : plus fort si on tombait vite (pas en réapparaissant)
	if is_on_ground and not _sfx_was_ground and _sfx_air_time > 0.2 and not _respawning:
		var impact := clampf(_sfx_last_vy / 900.0, 0.2, 1.0)
		Sfx.play("atterrissage", linear_to_db(impact) - 2.0)
	if is_on_ground:
		_sfx_air_time = 0.0
	# pump : un « fff » à chaque appui au sol
	if is_on_ground and inp.is_action_just_pressed("pump") and not Settings.kid_mode:
		# [PUMP MONTÉE 2.15] en montée sans grappin, le pump ne fait rien :
		# petit son « vide » (le même, plus grave et très bas)
		if pump_blocked():
			Sfx.play("pump", -16.0, 0.55)
		else:
			Sfx.play("pump", -5.0)
	_sfx_was_ground = is_on_ground
	_sfx_last_vy = _velocity.y
