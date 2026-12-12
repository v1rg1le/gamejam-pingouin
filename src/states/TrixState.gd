extends InAirState
class_name TrixState

func _handle_input(player: CharacterBody2D, delta: float) -> void:
	super._handle_input(player, delta)
	# [MIGRATION GODOT 4.7 / FIX] si l'état parent a déjà changé d'état dans cette
	# frame (saut, grappin, atterrissage...), on ne superpose pas une 2e transition.
	if player._states.current != self:
		return
	_center_on_drawing(player)   # [VRILLE CENTRÉE 2.14]
	_update_entry(player, delta)  # [ANIMATION 2.14]
#	print("trix")
	
#	if trix est fini
#		print('end trix')
#		player._states.current = player._states.on_ground/in_air
#		player._states.current._enter(player)
#		return

	# [1.66] retour de l'équipe : en pleine figure contre un PLAFOND, les
	# capteurs (qui tournent avec Pinpouin, à l'envers) touchaient le plafond :
	# le jeu croyait à un atterrissage raté, lançait la roulade et laissait
	# Pinpouin « posé » en l'air (comme sur un mur blanc invisible). On ne
	# compte plus que les vrais sols ; contre un plafond, la figure continue
	# et Pinpouin retombe normalement.
	if player.is_on_ground and player.landing.on_real_floor():
		# [ROULADE 1.50] Demande de l'équipe : toucher le sol en pleine figure
		# fait la même chute que sur le dos (neige + roulade 0,5 s + étourdi
		# 1 s, CrashState), au lieu de rester sonné 2 s arrêté net.
		# Mode enfant : pas de roulade (comme la chute sur le dos), juste
		# étourdi 1 s (StaggeredState.staggered_time, 2 -> 1 s en 1.50).
		if Settings.kid_mode:
			print('to staggered')
			player._states.go_to_state(player, "staggered")
		else:
			print('figure ratée : roulade')
			player.landing.snow_burst(player.global_position, player._velocity)
			player._states.go_to_state(player, "crashing")
#		player._states.current = player._states.staggered
#		player._states.current._enter(player)

func _update(_player: CharacterBody2D) -> void:
	pass

func enter(player: CharacterBody2D, _previous_state: PlayerState) -> void:
	Sfx.play("figure_whoosh")   # [BRUITAGES 1.34] figure lancée
#	player.animated_sprite.animation = "spin"
	# [CHUTE PHYSIQUE 2.14] demande de l'équipe : « comme la chute est la même
	# que la figure boule, je ne veux plus que boule soit une figure ». Le
	# dessin « trick_boule » reste (il sert à la roulade de chute, CrashState).
	var animations = ["trick_spin", "trick_etoile_ninja", "trick_carpe"]
	randomize()
	# [ANIMATION 2.14] dessin de vol juste avant la figure : son centre devient
	# le centre de rotation, et la direction de son bec sert à l'anticipation
	var spr0: AnimatedSprite2D = player.animated_sprite
	var fly_anim: StringName = spr0.animation if String(spr0.animation) == "fly" else &"fly"
	var fly_frame: int = spr0.frame if fly_anim == spr0.animation else 0
	_pivot_off = (DRAWING_OFFSET + player.drawn_center_shift(fly_anim, fly_frame)).rotated(player.rotation)
	_fly_beak_rel = player.beak_from_center(fly_anim, fly_frame).angle()
#	player.anim_player.play("trick_spin")
#	player.anim_player.play("trick_boule")
#	player.anim_player.play("trick_etoile_ninja")
#	player.anim_player.play("trick_carpe")

	# [DEV 1.72] Onglet « Développeur » des options : figure fixée (pour
	# tester une figure précise) ; -1 = au hasard, comme avant
	if Settings.fixed_trick >= 0 and Settings.fixed_trick < Settings.TRICKS.size():
		player.anim_player.play(Settings.TRICKS[Settings.fixed_trick][0])
	else:
		player.anim_player.play(animations[randi() % animations.size()])
	# [VRILLE CENTRÉE 2.14] appliquer tout de suite la 1re image de la figure
	# (sinon l'AnimationPlayer ne la pose qu'à l'image suivante) et la centrer :
	# avant, la 1re image de la figure s'affichait décalée
	player.anim_player.advance(0.0)
	_center_on_drawing(player)
	# [ANIMATION 2.14] anticipation : de combien le bec doit tourner pour aller
	# de la direction du vol à celle de la figure (repère du pingouin)
	var spr: AnimatedSprite2D = player.animated_sprite
	var fig_beak_rel: float = player.beak_from_center(spr.animation, spr.frame).rotated(spr.rotation).angle()
	_entry_turn = angle_difference(_fly_beak_rel, fig_beak_rel)
	_entry_t = 0.0
#	print(animations[randi() % animations.size()])

#	lancer le trix
	print('entering trix')

# Called when the node enters the scene tree for the first time.
func _ready():
	sub_state_name = "TRIXING"
	# [TEST ENFANT 1.22] MIGRATION GODOT 4 : en Godot 3, le _ready() de la
	# classe parente (InAirState) était appelé AUTOMATIQUEMENT ; en Godot 4 il
	# faut l'appeler soi-même. Sans ça, `coyote_timer` restait vide dans cet
	# état : appuyer sur SAUT ici provoquait une erreur de script qui
	# interrompait la lecture des commandes (pump en l'air ignoré, etc.).
	# Trouvé par le bot « enfant » qui tape sur SAUT n'importe quand.
	super._ready()

func exit(player: CharacterBody2D) -> void:
	pass
	# [BEC FIXE 2.14] bec de la figure à la sortie (AVANT de remettre sa
	# rotation propre à 0) : l'état suivant (vol, chute) part de là (lu par
	# InAirState / CrashState)
	if has_meta("centered"):
		player.set_meta("beak_exit", [player.sprite_beak_world(), Engine.get_physics_frames()])
		# [ANIMATION 2.14] direction du bec de la figure (repère du pingouin) :
		# la pose de récupération part de là (InAirState)
		var spr: AnimatedSprite2D = player.animated_sprite
		player.set_meta("trick_exit", [player.beak_from_center(spr.animation, spr.frame).rotated(spr.rotation).angle(), Engine.get_physics_frames()])
	player.animated_sprite.rotation_degrees = 0
	# [VRILLE CENTRÉE 2.14] on remet le dessin à sa place habituelle
	_restore_drawing(player)


# =============================================================================
#  [VRILLE CENTRÉE 2.14] La vrille tourne autour du CENTRE du dessin
# -----------------------------------------------------------------------------
#  Demande de l'équipe (GIF des figures) : « il faut recentrer boule, étoile
#  ninja et carpe lors d'une vrille. Le centre de rotation doit être celui du
#  centre de l'image. »
#  Pourquoi ça décentrait : la vrille fait tourner le PINGOUIN entier
#  (player.rotation, InAirState) autour de son origine, alors que le dessin est
#  affiché 15 px plus haut (AnimatedSprite2D.offset = (0, -15)). Le dessin
#  tournait donc en orbite autour d'un point situé sous lui. (Même chose pour
#  la rotation propre de la Boule et de l'Étoile, piste rotation_degrees.)
#  Correctif, pendant ces 3 figures seulement : l'offset passe à 0 et la
#  POSITION du dessin est recalculée à chaque image pour que son centre reste
#  exactement là où il serait sans vrille (origine + (0, -15) dans le monde).
#  Le dessin tourne donc sur lui-même. Sans vrille (rotation 0), rien ne
#  bouge par rapport à avant. La Toupie n'est pas concernée (pas demandée).
# [ANIMATION 2.14] toutes les figures (Toupie comprise, avec ses nouveaux
# dessins « toupie »)
const CENTERED_TRICKS := ["trick_spin", "trick_boule", "trick_etoile_ninja", "trick_carpe", "spin", "toupie"]
# (DRAWING_OFFSET : offset habituel du dessin, déclaré dans InAirState)
# [VRILLE CENTRÉE 2.14] la vrille tourne autour du CENTRE DU DESSIN de la
# figure (zone réellement dessinée, image par image).
# [ANIMATION 2.14] choix de l'équipe : « centre du corps + transition ». Ce
# centre de rotation est le CENTRE DU DESSIN DE VOL au moment du lancement
# (la figure ne « pend » plus sous le bec) ; c'est l'anticipation (2 images où
# il se ramasse en pivotant) qui amène le bec en douceur vers sa place dans la
# figure. (Le « bec fixe » d'avant accrochait la figure par le bec.)
var _pivot_off := Vector2(0, -2)   # centre de rotation (monde, relatif au pingouin)
# (_fly_beak_rel : direction du bec du vol, déclarée dans InAirState)
var _entry_turn := 0.0             # rotation du bec, du vol à la figure
var _entry_t := 99.0               # temps depuis le lancement
const ENTRY_TIME := 2.0 / 30.0     # 2 images (à 30 i/s) d'anticipation


## [ANIMATION 2.14] Anticipation : pendant ENTRY_TIME, à la place du dessin de
## la figure, Pinpouin « se ramasse » (tuck_1 puis tuck_2, faits depuis le
## dessin de vol), centré sur le corps, et pivote pour que SON bec aille de la
## direction du vol vers celle de la figure (1/3 puis 2/3 du chemin). La
## figure elle-même démarre normalement (même durée, mêmes points).
func _update_entry(player: CharacterBody2D, delta: float) -> void:
	if _entry_t >= ENTRY_TIME:
		return
	var k := 1 if _entry_t < ENTRY_TIME * 0.5 else 2
	var tex := "tuck_%d" % k
	var target: float = player.rotation + _fly_beak_rel + _entry_turn * float(k) / 3.0
	player.show_fx(tex, player.global_position + _pivot_off, target - player.fx_beak_angle(tex))
	_entry_t += delta


func _center_on_drawing(player: CharacterBody2D) -> void:
	var spr: AnimatedSprite2D = player.animated_sprite
	# on regarde le DESSIN affiché (et pas l'animation en cours) : à la fin
	# de l'animation, le dessin de la figure reste affiché jusqu'au sol, et
	# il doit rester centré (avant : il sautait de côté à la dernière image)
	if not CENTERED_TRICKS.has(String(spr.animation)):
		_restore_drawing(player)
		return
	# le centre du dessin de la figure est mis sur l'origine du sprite (qui
	# est aussi le centre de sa rotation propre : piste rotation_degrees)
	spr.offset = -player.drawn_center_shift(spr.animation, spr.frame)
	# puis l'origine du sprite sur le centre de rotation, en annulant la
	# rotation du pingouin (vrille) : ce point ne bouge pas à l'écran
	spr.position = _pivot_off.rotated(-player.rotation)
	set_meta("centered", true)


func _restore_drawing(player: CharacterBody2D) -> void:
	if not has_meta("centered"):
		return
	remove_meta("centered")
	player.animated_sprite.position = Vector2.ZERO
	player.animated_sprite.offset = DRAWING_OFFSET
