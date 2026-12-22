extends Node
class_name LandingStyle
# =============================================================================
#  LandingStyle.gd — [ATTERRISSAGES 1.40] comment Pinpouin retombe au sol
# -----------------------------------------------------------------------------
#  Demande de Manu (21/11), comme en skate :
#   - atterrir bien droit       -> il glisse DEBOUT sur ses pattes (nouvelle
#                                  animation « glide_feet », avec le dessin de
#                                  Pinpouin debout déjà dans le jeu) ;
#                                  juste visuel, il reste debout jusqu'au
#                                  prochain saut (choix de Manu) ;
#   - atterrir le bec en avant  -> NOSE : il glisse à plat ventre (la glisse
#                                  d'origine), « NOSE ! » + points + petit
#                                  boost, comme une figure réussie ;
#   - atterrir sur le dos       -> CHUTE : explosion de neige, roulade en
#                                  boule, puis assis étourdi 1 s (CrashState).
#  Tolérance choisie : « généreux », chute seulement au-delà de 120° de
#  travers par rapport à la pente.
#
#  Comment on mesure : l'angle compte AVANT que le jeu ne redresse Pinpouin
#  tout seul (InAirState l'aligne sur la pente dès qu'un capteur touche le
#  sol). On garde donc, à chaque image en l'air, l'angle entre le pingouin et
#  la pente qui est sous lui (rayon vers le bas, indépendant de sa rotation),
#  et on lit la dernière valeur au moment du contact.
#  Attention : les 2 capteurs de sol (GroundDetector) tournent avec le
#  pingouin. Sur le dos, ils regardent vers le CIEL : c'est donc le contact
#  du corps avec le sol (move_and_slide) qui détecte la chute.
#
#  Créé par Player._ready() ; Player._physics_process() appelle update()
#  juste après le mouvement, AVANT que TrickScore ne valide les points de la
#  même image (le « Nose » compte donc dans le combo du saut).
# =============================================================================

## Au-delà de cet écart avec la pente (degrés), c'est la chute.
# [DEV PHYSIQUE 2.48] CRASH_ANGLE_DEG : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var CRASH_ANGLE_DEG := 120.0
## Bec en avant d'au moins cet angle (degrés) : nose.
const NOSE_ANGLE_DEG := 35.0
## Points du nose (une figure = 100) ; comptent dans le combo du saut.
const NOSE_POINTS := 50
## [ATTERRISSAGES 1.41] Bec relevé d'au moins cet angle (degrés), pattes
## vers le sol : il retombe DEBOUT. Demande de l'équipe (21/11) : « si on
## atterrit sur le ventre, on glisse sur le ventre comme avant ; on n'est
## debout que si l'on tombe sur les pattes ». Avant (1.40), tout atterrissage
## ni nose ni chute mettait Pinpouin debout.
##   bec en avant > 35°        -> nose (ventre, points)
##   entre -30° et +35°        -> ventre (glisse d'origine)
##   bec relevé de 30° à 120°  -> pattes (debout)
##   au-delà de 120°           -> chute
# [DEV PHYSIQUE 2.48] FEET_ANGLE_DEG : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var FEET_ANGLE_DEG := 30.0
## Temps en l'air minimum pour que l'atterrissage compte (s).
# [DEV PHYSIQUE 2.48] MIN_AIR_TIME : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var MIN_AIR_TIME := 0.25

# =============================================================================
#  [TAIL 1.50] Atterrissage bec relevé = « TAIL ! » + glisse en équilibre
# -----------------------------------------------------------------------------
#  Demande de l'équipe (21/11) :
#   1. « tail » doit marcher comme « nose » : un atterrissage bec relevé (la
#      glisse debout, sur les pattes) rapporte TAIL_POINTS, compte dans le
#      combo du saut et donne le petit boost de figure (TrickScore._on_landed,
#      style "feet" : le nom du signal ne change pas, le tuto s'en sert) ;
#   2. pendant la glisse en tail, on peut BASCULER avec les touches de
#      rotation (choix de l'équipe) :
#        - bec vers l'avant ({rotate_horaire} en allant à droite) : Pinpouin
#          se couche et glisse sur le VENTRE (rien à gagner : les points du
#          tail sont déjà gagnés à l'atterrissage) ;
#        - bec vers l'arrière ({rotate_trigo} en allant à droite) : il penche
#          vers le DOS ; trop penché (TAIL_FALL_DEG) = CHUTE avec la roulade
#          (CrashState) ; en relâchant avant, il se redresse tout seul.
#      Le sens « avant / arrière » suit le sens de la glisse (facing), comme
#      pour le nose (même convention qu'_on_landing).
#  `tail_tilt` (radians) : 0 = debout ; > 0 = penché vers l'avant (ventre) ;
#  < 0 = penché vers l'arrière (dos). Il ne change QUE le dessin (le corps
#  du pingouin reste collé à la pente, comme avant) : aucune influence sur la
#  physique de la glisse.
#  Mode enfant : pas de chute, l'inclinaison s'arrête juste avant.
# =============================================================================
## Points d'un atterrissage en tail (comme le nose).
const TAIL_POINTS := 50
## Vitesse à laquelle on penche en tenant une touche de rotation (degrés / s).
const TAIL_TILT_SPEED_DEG := 140.0
## Vitesse à laquelle il se redresse tout seul quand on relâche (degrés / s).
const TAIL_RETURN_SPEED_DEG := 220.0
## Penché vers l'avant d'au moins cet angle : il se couche sur le ventre.
## [NOSE MANUAL 1.98] 35 -> 70 : vers l'avant, la zone du nose manual
## (MANUAL_MIN_DEG à MANUAL_MAX_DEG) prend la place ; on ne se couche sur le
## ventre qu'au-delà, comme on ne tombe en arrière qu'au-delà de TAIL_FALL_DEG
## (même angle des deux côtés : 70°).
# [DEV PHYSIQUE 2.48] TAIL_TO_BELLY_DEG : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var TAIL_TO_BELLY_DEG := 70.0
## Penché vers l'arrière d'au moins cet angle : chute (roulade).
# [DEV PHYSIQUE 2.48] TAIL_FALL_DEG : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var TAIL_FALL_DEG := 70.0

# =============================================================================
#  [MANUAL 1.97] Le « manual » sur la tail, comme en skate
# -----------------------------------------------------------------------------
#  Idée de la feuille de route (« tenir l'équilibre sur la tail pour des
#  points »), choisie au point du 28/11. Pendant la glisse DEBOUT (après un
#  TAIL), on penche Pinpouin vers l'arrière avec {rotate_trigo} : entre
#  MANUAL_MIN_DEG et MANUAL_MAX_DEG, il est en MANUAL et gagne des points
#  tant qu'il y reste (TrickScore les compte : MANUAL_POINTS_PER_S).
#  L'équilibre est un petit jeu d'adresse :
#   - dans la zone, il se redresse tout seul, mais LENTEMENT
#     (MANUAL_RETURN_SPEED_DEG au lieu de TAIL_RETURN_SPEED_DEG) et il
#     tangue un peu (MANUAL_WOBBLE_DEG) : on garde la zone par de petits
#     appuis sur {rotate_trigo} ;
#   - trop d'appui : au-delà de TAIL_FALL_DEG, chute (règle de la 1.50,
#     inchangée) et les points du manual sont perdus ;
#   - on relâche tout : il se redresse et le manual se termine proprement
#     (points gagnés) ; s'il décolle en plein manual (bord d'un tremplin,
#     saut), le manual compte dans le combo du saut.
#  Rien ne change en dehors de la zone : relâcher la touche redresse
#  toujours Pinpouin (le tuto dit « relâche, sinon tu bascules »).
#  Mode enfant : manual possible, jamais de chute (comme avant).
#  Lu par TrickScore : manual_time (> 0 pendant un manual) et manual_end.
# =============================================================================
# [NOSE MANUAL 1.98] Demande de l'équipe (« on peut faire la même chose pour
# le nose ? ») : le même jeu d'équilibre VERS L'AVANT, bec vers le sol, avec
# {rotate_horaire} (nose manual du skate). Même zone (22° à 62°), mêmes
# points ; trop penché vers l'avant (TAIL_TO_BELLY_DEG, 70°) : il se couche
# sur le ventre, sans chute, mais les points du nose manual sont perdus.
# manual_kind dit lequel est en cours : "manual" (arrière) ou "nose" (avant).
var manual_kind := "manual"
# =============================================================================
#  [BEAK RIDE 1.99] Demandes de l'équipe (28/11, soir) :
#   - l'atterrissage NOSE s'appelle maintenant BEAK (le bec) ; au lieu de
#     coucher Pinpouin sur le ventre, il le laisse DEBOUT PENCHÉ SUR LE BEC
#     (BEAK_START_DEG, dans la zone d'équilibre vers l'avant) : c'est le
#     BEAK RIDE, le même jeu d'équilibre que le nose manual (mêmes angles,
#     mêmes points) ;
#   - le nose manual garde son nom quand on y entre DEBOUT après un TAIL ;
#   - plus de points ni de boost à l'atterrissage (TAIL, BEAK) : seuls le
#     manual, le nose manual et le Beak ride rapportent des points, et SEUL le
#     Beak ride donne de la vitesse, PENDANT qu'on le tient sans
#     l'interrompre (BEAK_RIDE_ACCEL, turbo continu comme une zone de boost,
#     traînée rose) ;
#   - un saut (ou la courbe du terrain qui fait décoller) n'interrompt pas un
#     manual / nose manual / Beak ride : le compteur se met en PAUSE en l'air
#     (manual_paused) et reprend si on retombe dans la MÊME posture (TAIL pour
#     un manual ou un nose manual, avec la même inclinaison ; BEAK pour un
#     Beak ride). Retomber à plat (ventre) : terminé, points gagnés ; chute
#     (dos, figure ratée) : perdus. S'accrocher au grappin : terminé.
# =============================================================================
## Inclinaison vers l'avant juste après un atterrissage BEAK (degrés).
# [DEV PHYSIQUE 2.48] BEAK_START_DEG : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var BEAK_START_DEG := 38.0
## Turbo du Beak ride (px/s², le long de la pente, tant qu'on tient).
# [DEV PHYSIQUE 2.48] BEAK_RIDE_ACCEL : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var BEAK_RIDE_ACCEL := 260.0
## [BEAK RIDE 2.0] pente maxi (°) où le turbo du Beak ride pousse encore
# [DEV PHYSIQUE 2.48] BEAK_TURBO_MAX_SLOPE : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var BEAK_TURBO_MAX_SLOPE := 35.0
## Couleur de la traînée pendant le Beak ride (même rose que le boost de figure).
const BEAK_RIDE_COLOR := Color(1.0, 0.45, 0.85)
## [BEAK RIDE 1.99] manual en pause (en l'air) et son inclinaison au décollage
var manual_paused := false
var _paused_tilt := 0.0
## Zone du manual : penché vers l'arrière (ou l'avant pour le nose manual)
## entre ces deux angles (degrés).
# [DEV PHYSIQUE 2.48] MANUAL_MIN_DEG : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var MANUAL_MIN_DEG := 22.0
# [DEV PHYSIQUE 2.48] MANUAL_MAX_DEG : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var MANUAL_MAX_DEG := 62.0
## Dans la zone, il se redresse tout seul à cette vitesse (degrés / s).
const MANUAL_RETURN_SPEED_DEG := 45.0
## Dans la zone, les touches de rotation le font pencher moins vite (plus précis).
const MANUAL_TILT_SPEED_DEG := 95.0
## Tangage (degrés / s, au plus) : l'équilibre n'est jamais tout à fait stable.
const MANUAL_WOBBLE_DEG := 30.0
## Points gagnés par seconde de manual (le TAIL vaut 50, une figure 100).
const MANUAL_POINTS_PER_S := 60.0
## Durée minimale d'un manual pour qu'il compte (secondes).
const MANUAL_MIN_TIME := 0.5
## Sortie de la zone tolérée pendant ce temps (une petite erreur ne casse pas le manual).
const MANUAL_GRACE := 0.25
## [MANUAL 1.97] durée du manual en cours (0 = pas de manual)
var manual_time := 0.0
## [MANUAL 1.97] fin du dernier manual, lue puis remise à "" par TrickScore :
## "ok" (redressé, points gagnés), "air" (décollé en manual : combo du saut),
## "crash" (tombé : perdus), "lost" ([NOSE MANUAL 1.98] couché sur le ventre :
## perdus, sans chute) ; manual_end_time = sa durée
var manual_end := ""
var manual_end_time := 0.0
var manual_end_kind := "manual"   # [BEAK RIDE 1.99] "manual", "nose" ou "beak"
var _manual_out := 0.0      # temps passé hors de la zone pendant le manual
var _wobble_t := 0.0

# =============================================================================
#  [FEET 2.11] Équilibre sur les pattes plus dur que sur le ventre
# -----------------------------------------------------------------------------
#  Demande de l'équipe (12/12) : « la stabilité sur les pattes doit être plus
#  dure à garder que sur le ventre, qui ne demande rien ». Choix validés :
#  A + B, avant = ventre / arrière = chute, sans récompense en plus (seuls
#  BACK FOOT et FRONT FOOT rapportent des points, comme avant).
#   A. il tangue tout seul, comme un bâton en équilibre sur le doigt : plus il
#      penche, plus il penche vite (FEET_UNSTABLE_RATE × inclinaison), avec
#      une petite dérive qui le fait partir (FEET_DRIFT_DEG, deux sinus : pas
#      de hasard, le même geste donne le même résultat, plus juste pour le
#      chrono et le fantôme) ; on le rattrape par petits appuis sur les
#      touches de rotation. Debout (FEET RIDE) il ne se redresse PLUS tout
#      seul ; dans les zones BACK FOOT / FRONT FOOT il se redresse encore,
#      mais moins fort (FEET_ZONE_RETURN_DEG au lieu de 45°/s) : au-delà
#      d'environ 33°, il bascule tout seul vers la chute (arrière) ou le
#      ventre (avant) ;
#   B. le terrain le déséquilibre : quand la pente change sous lui (bosse,
#      creux, bord de tremplin), son corps « reste en retard » et penche
#      (FEET_TERRAIN_GAIN × le changement d'angle du sol) ; plus il va vite,
#      plus il tangue (facteur de 0,8 à 1,4 selon la vitesse).
#  Réglage de départ (simulation) : sans rien toucher, il quitte la zone
#  FEET RIDE en ~4 s sur une pente calme, ~2,5 s à grande vitesse.
#  Mode enfant : rien ne change (il se redresse tout seul, comme avant).
#  Le Beak ride (debout sur le bec) garde ses règles et son dessin.
# =============================================================================
# [DEV PHYSIQUE 2.48] FEET_UNSTABLE_RATE : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var FEET_UNSTABLE_RATE := 0.6       # (1/s) l'inclinaison grandit de 60 % par seconde
const FEET_DRIFT_DEG := 6.0           # (°/s) petite dérive qui le fait partir
# [DEV PHYSIQUE 2.48] FEET_TERRAIN_GAIN : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var FEET_TERRAIN_GAIN := 0.3        # part du changement d'angle du sol qui le fait pencher   # [FEET 2.11] 0.6 au départ : chute en ~1 s au test, trop dur
const FEET_ZONE_RETURN_DEG := 20.0    # (°/s) redressement dans les zones BACK / FRONT FOOT
var _drift_t := 0.0

# -----------------------------------------------------------------------------
#  [IDLE LENT 2.12] Trop lent pour tenir debout -> retour à l'idle
# -----------------------------------------------------------------------------
#  Demande de l'équipe : « Si on a une vitesse trop faible je ne veux pas qu'on
#  puisse faire de figure back feet et front feet mais retourne à un état qui
#  est l'idle. » Choix validés : seuil 200 px/s ; les points déjà gagnés sont
#  ENCAISSÉS (comme si Pinpouin se redressait) ; FEET RIDE et Beak ride aussi.
#  - Au sol, debout (FEET RIDE, BACK FOOT, FRONT FOOT ou Beak ride), si la
#    vitesse reste sous FEET_MIN_SPEED pendant FEET_SLOW_TIME : la figure en
#    cours se termine (« ok » = points gagnés), l'inclinaison revient à 0 et
#    Pinpouin quitte la posture debout (ride_pose « belly », la posture de
#    repos du jeu ; il ne redevient « debout » qu'au prochain atterrissage).
#  - FEET_SLOW_TIME (0,3 s) évite de couper une figure quand la vitesse ne
#    fait que passer près de 0 (demi-tour en haut d'un half-pipe, bosse).
#  - Tant que Pinpouin reste lent au sol sans toucher Avancer / Reculer,
#    l'animation « idle » est jouée (_slow_idle) ; dès qu'il avance de
#    nouveau (touche, pente, PUMP) l'état au sol reprend son animation.
# [DEV PHYSIQUE 2.48] FEET_MIN_SPEED : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var FEET_MIN_SPEED := 200.0         # (px/s) en dessous : plus de figure debout
# [DEV PHYSIQUE 2.48] FEET_SLOW_TIME : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var FEET_SLOW_TIME := 0.3           # (s) durée sous le seuil avant le retour à l'idle
var _slow_t := 0.0                    # temps passé sous le seuil, debout au sol
var _slow_idle := false               # vrai : on montre l'idle tant qu'il reste lent
var _prev_ground_rot := INF

# =============================================================================
#  [FEET 2.11] Nouveaux dessins debout (maquettes validées par l'équipe le
#  12/12 ; brouillons de Claude faits à partir du vrai dessin de Pinpouin, à
#  remplacer par les dessins de Lorem : MÊMES NOMS de fichiers, 80x80, même
#  centre que les dessins 64x64 d'origine). Dossier sprites/pingouin/feet/.
#  Ajoutés à la volée aux animations du pingouin (les fantômes et les autres
#  joueurs, qui partagent ces animations, les reçoivent aussi).
#  Le dessin est choisi selon l'inclinaison (tail_tilt) ; le reste de
#  l'inclinaison est donné par une petite rotation du dessin (comme avant),
#  pour que l'inclinaison VUE reste exactement celle du jeu.
# =============================================================================
const FEET_DIR := "res://sprites/pingouin/feet/"
## nom de l'animation -> [images, images par seconde, boucle, inclinaison dessinée (°, + = vers l'avant)]
const FEET_ANIMS := {
	"feet_land": [["feet_land_1", "feet_land_2"], 10.0, false, 0.0],
	"feet_ride": [["feet_ride_1", "feet_ride_2", "feet_ride_3"], 6.0, true, 0.0],
	"back_foot_lean": [["back_foot_lean"], 1.0, true, -8.0],
	"back_foot": [["back_foot_1", "back_foot_2", "back_foot_3"], 6.0, true, -16.0],
	"back_foot_panic": [["back_foot_panic"], 1.0, true, -30.0],
	"front_foot_lean": [["front_foot_lean"], 1.0, true, 10.0],
	"front_foot": [["front_foot_1", "front_foot_2", "front_foot_3"], 6.0, true, 22.0],
	"front_foot_panic": [["front_foot_panic"], 1.0, true, 36.0],
	# [BEAK RIDE 2.13] demande de l'équipe : « l'animation du beak ride n'est
	# pas bonne, c'est celle de feet ride qui est jouée. Je veux qu'il reste
	# sur le beak lorsqu'il beak ride. » Pose validée : EN ÉQUILIBRE SUR LE
	# BEC (tête en bas, nageoires écartées, pattes en V en l'air), plusieurs
	# dessins selon l'inclinaison. Brouillons de Claude (même dossier, Lorem
	# peut les remplacer avec les mêmes noms). Le bout du bec est sur la même
	# ligne de sol que les pattes des autres dessins. Le 4e nombre est ici
	# l'inclinaison de jeu (zone 22-62°) que le dessin représente : le sprite
	# ne tourne que de l'écart (petit tangage), le dessin fait la pose.
	"beak_land": [["beak_land_1", "beak_land_2"], 10.0, false, 38.0],
	"beak_lean": [["beak_lean"], 1.0, true, 30.0],
	"beak_ride": [["beak_ride_1", "beak_ride_2", "beak_ride_3"], 6.0, true, 42.0],
	"beak_panic": [["beak_panic"], 1.0, true, 58.0],
}
const FEET_LAND_TIME := 0.2           # (s) durée de la réception sur les pattes
var _feet_land_t := 0.0


## [FEET 2.11] Ajoute les animations debout aux dessins du pingouin (une fois).
static func ensure_feet_anims(frames: SpriteFrames) -> void:
	if frames == null or frames.has_animation(&"feet_ride"):
		return
	for anim in FEET_ANIMS:
		var info: Array = FEET_ANIMS[anim]
		frames.add_animation(anim)
		frames.set_animation_speed(anim, info[1])
		frames.set_animation_loop(anim, info[2])
		for img in info[0]:
			var tex = load(FEET_DIR + img + ".png")
			if tex != null:
				frames.add_frame(anim, tex)


## Posture au sol : "feet" (debout) ou "belly" (à plat ventre, la glisse
## d'origine). Au départ du niveau : à plat ventre, comme avant.
var ride_pose := "belly"
## [BOUTONS 2.42] Posture à montrer sur les icônes des boutons tactiles
## (demande de l'équipe, 21/12 : « les icônes de Pinpouin doivent être dans la
## même direction et la même animation : sur le ventre, sur les pattes, sur le
## bec ») : "belly", "feet" ou "beak".
##  - au sol : la posture actuelle (Beak ride = "beak", debout = "feet") ;
##  - en l'air : la posture dans laquelle il RETOMBERAIT, d'après l'angle de son
##    corps par rapport à la pente en dessous, avec la même règle que
##    _on_landing (bec relevé de plus de FEET_ANGLE_DEG = pattes, bec en avant
##    de plus de NOSE_ANGLE_DEG = bec, sinon ventre). Choix proposé à l'équipe
##    et gardé (« la pose dans laquelle il retomberait »).
func icon_pose() -> String:
	if player == null:
		return "belly"
	var grounded: bool = player.is_on_ground
	if grounded:
		if ride_pose != "feet":
			return "belly"
		var anim := String(player.animated_sprite.animation)
		return "beak" if anim.begins_with("beak") else "feet"
	var forward: float = _approach_rel * player.facing   # > 0 : bec vers le bas, vers l'avant
	if forward > deg_to_rad(NOSE_ANGLE_DEG):
		return "beak"
	if forward < -deg_to_rad(FEET_ANGLE_DEG):
		return "feet"
	return "belly"


## Dernier « angle de la pente » trouvé sous le pingouin (rotation à avoir
## pour être bien posé dessus). Sert à remettre Pinpouin droit après une chute.
var last_slope_rotation := 0.0

var player = null
var _air_time := 0.0
var _approach_rel := 0.0          # écart pingouin / pente juste avant le contact (rad)
var _was_grounded := true
var _feet_visual := false         # vrai tant qu'on modifie le dessin (penché, rebond)
var _bob_t := 0.0
## [TAIL 1.50] inclinaison du dessin en tail (rad) : > 0 vers le ventre, < 0 vers le dos
var tail_tilt := 0.0
## [TAIL 1.50] vrai juste après une apparition (début de niveau, réapparition
## après une chute, retour au début d'un atelier du tuto) : le pingouin
## « tombe » à sa place, ce n'est pas un vrai saut. Sans ça, il retombait
## bec relevé sur le tremplin de départ et gagnait un « TAIL ! » gratuit
## (50 points + boost) au début de chaque niveau (vu en test).
var fresh_spawn := true
var _grain: ImageTexture = null


func setup(p) -> void:
	player = p
	if player.get("animated_sprite") != null:
		ensure_feet_anims(player.animated_sprite.sprite_frames)   # [FEET 2.11]
	# [TAIL 1.50] une réapparition est aussi une « apparition »
	if player.has_signal("respawned"):
		player.respawned.connect(func():
			fresh_spawn = true
			# [MANUAL 1.97] une réapparition efface un manual en cours (sans points)
			manual_time = 0.0
			manual_paused = false
			manual_end = "")


## Appelé par Player._physics_process, après move_and_slide.
func update(delta: float) -> void:
	if player == null or player._respawning:
		return
	var st = player._states.current
	var hooked: bool = player.chain.hooked
	# un VRAI sol seulement (surface tournée vers le haut) : à l'envers sous une
	# île, les capteurs (qui tournent avec le pingouin) touchent le DESSOUS de
	# l'île, ce qui n'est pas un atterrissage (bug vu en test : fausse chute)
	# [1.66] on_real_floor : contact SOUS Pinpouin (un plafond n'est jamais
	# un atterrissage, même si sa normale paraît tournée vers le haut)
	var grounded: bool = on_real_floor()
	if not grounded:
		_air_time += delta
		# on retient l'écart avec la pente tant que le jeu ne redresse pas
		# encore le pingouin tout seul (aucun capteur ne touche le sol)
		if not hooked:
			_approach_rel = angle_difference(_slope_rotation_below(), player.rotation)
	elif fresh_spawn:
		# [TAIL 1.50] premier contact après une apparition : ni tail, ni nose,
		# ni chute ; la posture reste celle du départ (sur le ventre)
		fresh_spawn = false
	elif not _was_grounded and _air_time >= MIN_AIR_TIME and not hooked \
			and st.super_state_name != "CRASH" and st.super_state_name != "STAGGERED":
		_on_landing(st)
	if grounded:
		_air_time = 0.0
	_was_grounded = grounded
	_update_tail_balance(delta, grounded, hooked)   # [TAIL 1.50]
	_update_slow_idle(grounded, hooked)             # [IDLE LENT 2.12]
	_update_feet_visual(delta)


## [IDLE LENT 2.12] Après un retour à l'idle (voir l'en-tête) : on montre
## l'animation « idle » tant que Pinpouin reste lent, au sol, sans toucher
## Avancer / Reculer. Sinon on rend la main à l'état au sol (son animation
## habituelle, par play_ground_anim) et on arrête de s'en occuper.
func _update_slow_idle(grounded: bool, hooked: bool) -> void:
	if not _slow_idle:
		return
	var st = player._states.current
	var anims := {"SLIDING": "sliding", "RUNNING": "running", "PUMPING": "pumping", "IDLE": "idle"}
	var moving_input: bool = absf(player.inp.get_action_strength("move_right") - player.inp.get_action_strength("move_left")) > 0.1
	var still_slow: bool = grounded and not hooked and st.super_state_name == "ON_GROUND" \
		and player._velocity.length() <= FEET_MIN_SPEED and ride_pose != "feet"
	if not still_slow or moving_input or player.inp.is_action_pressed("pump"):
		_slow_idle = false
		# on rend à l'état au sol son animation (s'il est toujours au sol)
		if st.super_state_name == "ON_GROUND" and anims.has(st.sub_state_name):
			player.play_ground_anim(anims[st.sub_state_name])
		return
	if player.anim_player.current_animation != "idle":
		player.anim_player.play("idle")
	# le dessin aussi tout de suite (l'AnimationPlayer ne le pose qu'à son tour)
	if player.animated_sprite.animation != &"idle":
		player.animated_sprite.play(&"idle")


func _on_landing(st) -> void:
	var rel := _approach_rel
	var forward: float = rel * player.facing      # > 0 : bec vers le bas, vers l'avant
	if absf(rel) > deg_to_rad(CRASH_ANGLE_DEG):
		if Settings.kid_mode:
			# [MODE ENFANT] pas de chute : Pinpouin se retrouve sur ses pattes
			player.rotation = last_slope_rotation
			_resume_or_end(false, "")
			_set_pose("feet")
			return
		if manual_time > 0.0:
			_end_manual("crash")   # [BEAK RIDE 1.99] chute : manual en pause perdu
		print("[ATTERRISSAGE] chute sur le dos (%d°)" % int(rad_to_deg(rel)))
		player.emit_signal("landed", "crash")
		snow_burst(player.global_position, player._velocity)
		player._states.go_to_state(player, "crashing")
		return
	if st.sub_state_name == "TRIXING":
		return   # figure pas finie : c'est la « figure ratée » d'avant (StaggeredState)
	if forward > deg_to_rad(NOSE_ANGLE_DEG):
		# [BEAK RIDE 1.99] « BEAK ! » (avant : NOSE, à plat ventre) : debout,
		# penché sur le bec, dans la zone d'équilibre = Beak ride. Un Beak
		# ride en pause reprend ; un manual / nose manual en pause se termine
		# (points gagnés) et le Beak ride commence.
		var resume_beak := manual_time > 0.0 and manual_paused and manual_kind == "beak"
		if manual_time > 0.0 and not resume_beak:
			_end_manual("ok")
		manual_paused = false
		_set_pose("feet")
		tail_tilt = deg_to_rad(BEAK_START_DEG)
		manual_kind = "beak"
		_feet_land_t = FEET_LAND_TIME   # [BEAK RIDE 2.13] dessins « beak_land »
		player.emit_signal("landed", "nose")   # (nom du signal gardé : le tuto s'en sert)
	elif forward < -deg_to_rad(FEET_ANGLE_DEG):
		# [ATTERRISSAGES 1.41] bec RELEVÉ (pattes vers le sol) : debout
		# [TAIL 1.50] = « TAIL ! » ([BEAK RIDE 1.99] sans points ni boost)
		# [BEAK RIDE 1.99] un manual / nose manual en pause reprend avec
		# l'inclinaison qu'il avait au décollage ; un Beak ride se termine
		tail_tilt = 0.0
		# [FEET 2.11] bec très relevé à l'atterrissage : il arrive déjà un peu
		# penché en arrière (au plus 12°), à rattraper (B : le terrain / la
		# réception déséquilibrent) ; réception jouée FEET_LAND_TIME
		if not Settings.kid_mode:
			var extra: float = -forward - deg_to_rad(FEET_ANGLE_DEG + 15.0)
			if extra > 0.0:
				tail_tilt = -minf(extra * 0.35, deg_to_rad(12.0))
		_feet_land_t = FEET_LAND_TIME
		_resume_or_end(true, "feet")
		_set_pose("feet")
		player.emit_signal("landed", "feet")
	else:
		# [ATTERRISSAGES 1.41] à plat, parallèle à la pente : sur le ventre,
		# la glisse d'origine (avant la 1.41, c'était debout)
		# [BEAK RIDE 1.99] à plat : un manual en pause se termine (points gagnés)
		_resume_or_end(false, "")
		_set_pose("belly")
		player.emit_signal("landed", "belly")


## [BEAK RIDE 1.99] À l'atterrissage, un manual en pause reprend (même
## posture : TAIL pour un manual / nose manual) ou se termine (points gagnés).
func _resume_or_end(tail_landing: bool, _style: String) -> void:
	if manual_time <= 0.0 or not manual_paused:
		manual_paused = false
		return
	manual_paused = false
	if tail_landing and manual_kind != "beak":
		tail_tilt = _paused_tilt
		print("[MANUAL] reprise (%s) après le saut" % manual_kind)
	else:
		_end_manual("ok")


func _set_pose(pose: String) -> void:
	ride_pose = pose
	# l'état au sol a peut-être déjà lancé son animation dans cette image : on
	# la relance avec la bonne posture
	var sub: String = player._states.current.sub_state_name
	var anims := {"SLIDING": "sliding", "RUNNING": "running", "PUMPING": "pumping"}
	if anims.has(sub):
		player.play_ground_anim(anims[sub])


# [TAIL 1.50] Équilibre pendant la glisse debout (voir l'en-tête « TAIL »).
# Appelé à chaque image physique par update(). Ne fait rien hors de la glisse
# debout au sol (en l'air, au grappin, pendant une chute…).
func _update_tail_balance(delta: float, grounded: bool, hooked: bool) -> void:
	var st = player._states.current
	var riding: bool = ride_pose == "feet" and grounded and not hooked \
		and st.super_state_name == "ON_GROUND" and st.sub_state_name != "HOOKING"
	if not riding and ride_pose == "feet" and not hooked and not grounded \
			and st.super_state_name == "ON_GROUND" and st.sub_state_name != "HOOKING":
		# [MANUAL 1.97] petite bosse : les capteurs quittent le sol une image
		# ou deux mais Pinpouin glisse toujours (état « au sol ») : on garde
		# l'inclinaison et le manual en pause (avant, l'inclinaison revenait
		# à 0 d'un coup : sans effet visible, mais ça cassait un manual)
		return
	if manual_time > 0.0 and (st.super_state_name == "CRASH" or st.super_state_name == "STAGGERED"):
		_end_manual("crash")   # [BEAK RIDE 1.99] figure ratée, roulade… : manual perdu
	if not riding:
		# [BEAK RIDE 1.99] on quitte la glisse debout en plein manual : en
		# l'air (saut, bord d'un tremplin, bosse), il se met en PAUSE (voir
		# l'en-tête « BEAK RIDE ») ; au grappin, il se termine (points gagnés).
		# (on regarde l'ÉTAT et pas les capteurs : à l'image du décollage,
		# les capteurs touchent parfois encore le sol)
		# [BEAK RIDE 2.0] image de l'atterrissage (voir plus bas) : rien à
		# mettre en pause, Pinpouin vient de toucher le sol
		var landing_frame: bool = grounded and not hooked and st.super_state_name == "IN AIR"
		if manual_time > 0.0 and not manual_paused and not landing_frame:
			if st.super_state_name == "IN AIR" and not hooked:
				manual_paused = true
				_paused_tilt = tail_tilt
				print("[MANUAL] pause en l'air (%s, %.2f s)" % [manual_kind, manual_time])
			else:
				_end_manual("ok")
		elif manual_paused and hooked:
			_end_manual("ok")
		# [BEAK RIDE 2.0] CORRECTIF : à l'image même de l'atterrissage, les
		# capteurs touchent le sol mais l'état est encore « en l'air » (il ne
		# passe « au sol » qu'à l'image suivante). Avant, on remettait ici
		# l'inclinaison à 0 : l'inclinaison de départ du BEAK (38°) était
		# effacée et le Beak ride ne commençait JAMAIS en jeu (vu au bot des
		# défis figures en 2.0 ; le test de la 1.99 simulait l'atterrissage
		# déjà au sol et ne le voyait pas). On garde donc l'inclinaison tant
		# que Pinpouin touche le sol sans être encore passé « au sol ».
		if not manual_paused and not landing_frame:
			tail_tilt = 0.0
		_prev_ground_rot = INF   # [FEET 2.11]
		_slow_t = 0.0            # [IDLE LENT 2.12]
		return
	if manual_paused:
		# petit saut (moins de MIN_AIR_TIME : pas un « atterrissage ») : on
		# reprend là où on en était
		manual_paused = false
		tail_tilt = _paused_tilt
	# [IDLE LENT 2.12] trop lent depuis FEET_SLOW_TIME : fin de la figure
	# (points gagnés) et retour à l'idle (voir l'en-tête « IDLE LENT 2.12 »)
	if player._velocity.length() < FEET_MIN_SPEED:
		_slow_t += delta
	else:
		_slow_t = 0.0
	if _slow_t >= FEET_SLOW_TIME:
		_slow_t = 0.0
		if manual_time > 0.0:
			_end_manual("ok")   # encaissé par TrickScore (s'il a duré assez longtemps)
		tail_tilt = 0.0
		_prev_ground_rot = INF
		_slow_idle = true
		print("[IDLE LENT] trop lent pour tenir debout -> idle")
		_set_pose("belly")
		return
	# touche « vers l'avant » / « vers l'arrière » selon le sens de la glisse :
	# en allant à droite, horaire = bec vers l'avant (comme pour le nose)
	var input: float = (player.inp.get_action_strength("rotate_horaire") - player.inp.get_action_strength("rotate_trigo")) * player.facing
	# [MANUAL 1.97] dans la zone du manual : penche moins vite, se redresse
	# lentement et tangue un peu (voir l'en-tête « MANUAL »)
	var in_zone: bool = _in_manual_zone()
	var tilt_speed := MANUAL_TILT_SPEED_DEG if in_zone else TAIL_TILT_SPEED_DEG
	var return_speed := MANUAL_RETURN_SPEED_DEG if in_zone else TAIL_RETURN_SPEED_DEG
	# [FEET 2.11] A + B (voir l'en-tête « FEET 2.11 ») ; pas en mode enfant
	# ni pendant le Beak ride (règles inchangées)
	var wobbly: bool = not Settings.kid_mode and manual_kind != "beak"
	if wobbly and in_zone:
		return_speed = FEET_ZONE_RETURN_DEG
	if absf(input) > 0.1:
		tail_tilt += input * deg_to_rad(tilt_speed) * delta
	elif not wobbly or in_zone:
		# relâché : il se redresse tout seul ([FEET 2.11] plus du tout en
		# FEET RIDE, moins fort en BACK / FRONT FOOT)
		tail_tilt = move_toward(tail_tilt, 0.0, deg_to_rad(return_speed) * delta)
	if wobbly:
		var speedf: float = 0.8 + 0.6 * clampf(player._velocity.length() / 2500.0, 0.0, 1.0)
		_drift_t += delta
		var drift := deg_to_rad(FEET_DRIFT_DEG) * (sin(_drift_t * 1.7 + 0.4) * 0.6 + sin(_drift_t * 0.9 + 2.0) * 0.4)
		tail_tilt += (FEET_UNSTABLE_RATE * speedf * tail_tilt + drift * speedf) * delta
		# B : le sol tourne sous lui (bosse, creux) -> le corps reste en retard
		var rot: float = player.rotation
		if _prev_ground_rot != INF:
			var d_rot: float = angle_difference(_prev_ground_rot, rot)
			if absf(d_rot) < 0.5:   # (pas un saut de rotation : téléportation, réapparition)
				tail_tilt -= d_rot * float(player.facing) * FEET_TERRAIN_GAIN * speedf
		_prev_ground_rot = rot
	if in_zone:
		# tangage : deux sinus de périodes différentes (pas de hasard : le
		# même geste donne le même résultat, plus juste pour le chrono)
		_wobble_t += delta
		var w := sin(_wobble_t * 3.1) * 0.6 + sin(_wobble_t * 7.3 + 1.0) * 0.4
		tail_tilt += deg_to_rad(MANUAL_WOBBLE_DEG) * w * delta
	if Settings.kid_mode:
		# [MODE ENFANT] jamais plus penché que le bord de la zone du manual :
		# il ne tombe pas, et le manual ne s'interrompt pas en tenant la touche
		tail_tilt = clampf(tail_tilt, -deg_to_rad(MANUAL_MAX_DEG - 2.0), deg_to_rad(MANUAL_MAX_DEG - 2.0))
	# [NOSE MANUAL 1.98] passer d'un côté à l'autre (arrière -> avant) termine
	# le manual en cours avant d'en commencer un autre
	var kind := "nose" if tail_tilt > 0.0 else "manual"
	if kind == "nose" and manual_kind == "beak" and (manual_time > 0.0 or _in_manual_zone()):
		kind = "beak"   # [BEAK RIDE 1.99] on reste en Beak ride tant qu'il n'est pas fini
	if manual_time > 0.0 and kind != manual_kind and _in_manual_zone():
		_end_manual("ok")
	in_zone = _in_manual_zone()
	if in_zone and manual_time <= 0.0:
		manual_kind = kind
	_update_manual(delta, in_zone)
	# [BEAK RIDE 1.99] turbo continu tant qu'on tient le Beak ride
	# [BEAK RIDE 2.0] pas de turbo en MONTANT une pente raide (plus de
	# BEAK_TURBO_MAX_SLOPE) : dans le Half-pipe, un Beak ride tenu poussait
	# Pinpouin jusqu'en haut des parois, et au-delà. En descente, sur le plat
	# et les pentes douces, rien ne change.
	var gn: Vector2 = player._get_ground_normal() if player.has_method("_get_ground_normal") else Vector2.UP
	var steep: bool = gn != Vector2.ZERO and player._velocity.y < 0.0 \
		and absf(rad_to_deg(gn.angle_to(Vector2.UP))) > BEAK_TURBO_MAX_SLOPE
	if manual_kind == "beak" and manual_time > 0.0 and in_zone and not steep and player.has_method("pad_boost"):
		var v: Vector2 = player._velocity
		var dir := v.normalized() if v.length() > 30.0 else Vector2(float(player.facing), 0.0)
		player.pad_boost(dir, BEAK_RIDE_ACCEL, 0.2, BEAK_RIDE_COLOR, true)

	# trop vers l'avant : il se couche sur le ventre (aucun point en plus)
	if tail_tilt >= deg_to_rad(TAIL_TO_BELLY_DEG):
		if manual_time > 0.0:
			_end_manual("lost")   # [NOSE MANUAL 1.98] trop penché : points du nose manual perdus
		tail_tilt = 0.0
		_set_pose("belly")
		snow_burst(player.global_position, player._velocity, 0.45)   # petit « flop » dans la neige
		Sfx.play("atterrissage", -6.0)
		return

	# trop vers l'arrière : chute (roulade), sauf en mode enfant
	if tail_tilt <= -deg_to_rad(TAIL_FALL_DEG):
		if Settings.kid_mode:
			# [MODE ENFANT] il ne tombe jamais ; [MANUAL 1.97] il reste au bord
			# de la zone du manual (avant : TAIL_FALL_DEG - 5, hors de la zone)
			tail_tilt = -deg_to_rad(MANUAL_MAX_DEG - 2.0)
			return
		print("[TAIL] perte d'équilibre vers l'arrière : chute")
		if manual_time > 0.0:
			_end_manual("crash")   # [MANUAL 1.97] points du manual perdus
		tail_tilt = 0.0
		player.emit_signal("landed", "crash")   # même effet qu'une chute sur le dos (points, tuto)
		snow_burst(player.global_position, player._velocity)
		player._states.go_to_state(player, "crashing")


## [NOSE MANUAL 1.98] Dans la zone d'un manual, en arrière ou en avant ?
func _in_manual_zone() -> bool:
	var a := absf(tail_tilt)
	return a >= deg_to_rad(MANUAL_MIN_DEG) and a <= deg_to_rad(MANUAL_MAX_DEG)


## [MANUAL 1.97] Compte le temps passé dans la zone ; une sortie de moins de
## MANUAL_GRACE ne casse pas le manual (le temps hors zone ne compte pas).
func _update_manual(delta: float, in_zone: bool) -> void:
	if in_zone:
		if manual_time <= 0.0:
			_wobble_t = 0.0
			print("[MANUAL] début")
		manual_time += delta
		_manual_out = 0.0
	elif manual_time > 0.0:
		_manual_out += delta
		if _manual_out >= MANUAL_GRACE:
			_end_manual("ok")


## [MANUAL 1.97] Fin du manual en cours (voir manual_end).
func _end_manual(how: String) -> void:
	print("[MANUAL] fin (%s, %s) après %.2f s" % [manual_kind, how, manual_time])
	manual_end = how
	manual_end_time = manual_time
	manual_end_kind = manual_kind   # [BEAK RIDE 1.99] lu par TrickScore (le nom affiché)
	manual_time = 0.0
	_manual_out = 0.0
	manual_paused = false
	if manual_kind == "beak":
		manual_kind = "nose"   # le prochain équilibre vers l'avant, debout, sera un nose manual


## Ce capteur touche-t-il un sol tourné vers le haut (pas un plafond) ?
## [1.66] Vrai si Pinpouin touche un VRAI sol (surface tournée vers le haut).
## Sert à TrixState / CrashState / StaggeredState : toucher un PLAFOND en
## pleine figure (capteurs tournés vers le haut, Pinpouin à l'envers) n'est
## pas un atterrissage.
## Vu au test : contre un plafond de caverne (segments), la normale renvoyée
## peut pointer vers le haut ; on exige donc AUSSI que le point de contact
## soit SOUS le centre de Pinpouin.
func on_real_floor() -> bool:
	var y0: float = player.global_position.y - 4.0
	for ray in [player.ground_detector_right, player.ground_detector_left]:
		if _ray_on_floor(ray) and ray.get_collision_point().y > y0:
			return true
	for i in player.get_slide_collision_count():
		var c = player.get_slide_collision(i)
		if c.get_normal().y < -0.6 and c.get_position().y > y0:
			return true
	return false


func _ray_on_floor(ray: RayCast2D) -> bool:
	return ray.is_colliding() and ray.get_collision_normal().y < -0.3


## Le corps touche-t-il un sol (et pas un mur ou un plafond) ? Sur le dos, les
## capteurs regardent en l'air : c'est le seul moyen de voir le contact.
func _body_on_floor() -> bool:
	for i in player.get_slide_collision_count():
		var n: Vector2 = player.get_slide_collision(i).get_normal()
		if n.y < -0.6:
			return true
	return false


## Rotation qu'aurait le pingouin bien posé sur la pente juste sous lui
## (même formule qu'OnGroundState). Rayon vertical, indépendant de sa rotation.
func _slope_rotation_below() -> float:
	var space = player.get_world_2d().direct_space_state
	var q := PhysicsRayQueryParameters2D.create(player.global_position,
		player.global_position + Vector2(0, 700), player.collision_mask, [player.get_rid()])
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return last_slope_rotation
	var n: Vector2 = hit.normal
	if n.y > -0.3:
		return last_slope_rotation    # paroi presque verticale : on garde l'ancienne
	last_slope_rotation = -n.angle_to(Vector2.UP)
	return last_slope_rotation


# --- Glisse debout : petit penché en arrière (comme un surfeur) et léger
#     rebond du dessin. Rien n'est modifié sur l'image elle-même. ------------
func _update_feet_visual(delta: float) -> void:
	var spr: AnimatedSprite2D = player.animated_sprite
	# [MANUAL 1.97] l'inclinaison se voit aussi quand Pinpouin, debout, va
	# lentement (animations de course / d'arrêt) : sinon un manual à petite
	# vitesse était invisible
	var tilted_feet: bool = ride_pose == "feet" and absf(tail_tilt) > 0.01 \
		and player._states.current.super_state_name == "ON_GROUND"
	if spr.animation == "glide_feet" or tilted_feet or FEET_ANIMS.has(String(spr.animation)):
		_bob_t += delta
		_feet_visual = true
		var speed: float = player._velocity.length()
		var lean := clampf(speed / 1500.0, 0.0, 1.0) * 0.22   # plus vite = plus penché
		# [FEET 2.11] dessin selon l'inclinaison (FEET RIDE, BACK FOOT, FRONT
		# FOOT, « trop penché »), la rotation ne donne plus que le reste ; le
		# Beak ride garde son dessin d'avant (debout penché sur le bec)
		var drawn := 0.0
		if ride_pose == "feet" and spr.sprite_frames.has_animation(&"feet_ride"):
			# [BEAK RIDE 2.13] Beak ride : dessins « sur le bec » (avant : le
			# vieux dessin debout penché, qui ressemblait au FEET RIDE)
			var beak: bool = manual_kind == "beak" and spr.sprite_frames.has_animation(&"beak_ride")
			var anim := _beak_anim_for(tail_tilt) if beak else _feet_anim_for(tail_tilt)
			if _feet_land_t > 0.0:
				_feet_land_t -= delta
				if anim == "feet_ride":
					anim = "feet_land"
				elif beak:
					anim = "beak_land"   # le bec touche, puis il monte dessus
			if String(spr.animation) != anim:
				spr.play(anim)
			drawn = deg_to_rad(float(FEET_ANIMS[anim][3]))
			lean *= 0.4   # les nouveaux dessins sont déjà un peu penchés
		elif FEET_ANIMS.has(String(spr.animation)):
			# [IDLE LENT 2.12] trop lent : on repasse sur le dessin d'idle
			spr.play(&"idle" if _slow_idle else &"glide_feet")
		# [TAIL 1.50] + l'inclinaison choisie au clavier (vers le ventre / le dos)
		spr.rotation = (tail_tilt - drawn - lean) * player.facing
		var crouch: bool = player.inp.is_action_pressed("pump")    # PUMP : il se tasse
		spr.scale = Vector2(1.06, 0.88) if crouch else Vector2.ONE
		spr.offset = Vector2(0, -15 + (3.0 if crouch else 0.0) + sin(_bob_t * 14.0) * 0.6)
	elif _feet_visual:
		_feet_visual = false
		if player._states.current.super_state_name != "CRASH":
			spr.rotation = 0.0
		spr.scale = Vector2.ONE
		spr.offset = Vector2(0, -15)


## [BEAK RIDE 2.13] Le dessin « sur le bec » qui correspond à l'inclinaison
## (zone du Beak ride : 22° à 62° vers l'avant).
func _beak_anim_for(tilt: float) -> String:
	var t := rad_to_deg(tilt)
	if t < 33.0: return "beak_lean"
	if t < 54.0: return "beak_ride"
	return "beak_panic"


## [FEET 2.11] Le dessin debout qui correspond à l'inclinaison (+ = avant).
func _feet_anim_for(tilt: float) -> String:
	var t := rad_to_deg(tilt)
	if t <= -MANUAL_MAX_DEG: return "back_foot_panic"
	if t <= -MANUAL_MIN_DEG: return "back_foot"
	if t <= -8.0: return "back_foot_lean"
	if t < 8.0: return "feet_ride"
	if t < MANUAL_MIN_DEG: return "front_foot_lean"
	if t < MANUAL_MAX_DEG: return "front_foot"
	return "front_foot_panic"


# --- Explosion de neige : cache la roulade (et le passage dos → fesses) ----
## at : point de départ ; vel : vitesse du pingouin (la neige part avec lui,
## sinon à grande vitesse elle reste derrière) ; size : 1 = normal.
func snow_burst(at: Vector2, vel: Vector2 = Vector2.ZERO, size: float = 1.0) -> void:
	if _grain == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_grain = ImageTexture.create_from_image(img)
	var colors := Gradient.new()
	colors.set_color(0, Color(1, 1, 1))
	colors.set_color(1, Color(0.55, 0.80, 1.0))
	colors.add_point(0.6, Color(0.9, 0.96, 1.0))
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1.0))
	fade.add_point(0.6, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	# 1) gros paquets de neige lents, juste sur le pingouin (le masquent)
	# 2) éclats rapides projetés tout autour
	var specs := [
		{"amount": 34, "life": 0.8, "vmin": 40.0, "vmax": 180.0, "smin": 22.0, "smax": 40.0, "grav": 120.0, "radius": 18.0},
		{"amount": 80, "life": 0.9, "vmin": 220.0, "vmax": 650.0, "smin": 6.0, "smax": 13.0, "grav": 980.0, "radius": 10.0},
	]
	for sp in specs:
		var p := CPUParticles2D.new()
		p.top_level = true
		p.z_index = 110                 # devant le pingouin (dessin z 100)
		p.one_shot = true
		p.explosiveness = 0.95
		p.amount = int(sp.amount * size)
		p.lifetime = sp.life
		p.local_coords = false
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = sp.radius
		# vers le haut, penché dans le sens de la glisse, et plus vite si
		# Pinpouin va vite : le nuage avance avec lui et le cache
		var fwd := vel * 0.55
		p.direction = (Vector2(0, -1) * 300.0 + fwd).normalized()
		p.spread = 100.0
		p.initial_velocity_min = sp.vmin + fwd.length() * 0.8
		p.initial_velocity_max = sp.vmax + fwd.length()
		p.gravity = Vector2(0, sp.grav)
		p.damping_min = 30.0
		p.damping_max = 90.0
		p.angular_velocity_min = -200.0
		p.angular_velocity_max = 200.0
		p.scale_amount_min = sp.smin * size
		p.scale_amount_max = sp.smax * size
		p.texture = _grain
		p.color_initial_ramp = colors
		p.color_ramp = fade
		player.get_parent().add_child(p)
		p.global_position = at + Vector2(0, -6)
		p.emitting = true
		p.get_tree().create_timer(sp.life + 0.3).timeout.connect(p.queue_free)
