extends CanMoveState
class_name InAirState
# =============================================================================
#  [MIGRATION GODOT 4.7] export/onready -> @export/@onready, ._f() -> super._f()
#
#  [FIX VITESSE -> 0] La touche Shift est liée à la fois à "pull" (tirer sur le
#  grappin) ET à "trix" (figure). En tirant sur le grappin en l'air, on lançait
#  donc une figure sans le vouloir : le grappin lâchait, et si on touchait le
#  sol pendant la figure => état STAGGERED => vitesse forcée à 0 pendant 2 s.
#  => On ne déclenche plus de figure pendant le grappin (ni dans la frame où
#     on vient de le lâcher).
#
#  [GRAPPIN] alignement au sol avec lerp_angle (au lieu de lerp) : après des
#  vrilles en l'air la rotation peut valoir 4π, et lerp faisait "dérouler"
#  toutes les vrilles à l'atterrissage (raycasts en travers => contacts ratés).
# =============================================================================

var sub_state_name = ""
var super_state_name = "IN AIR"

@export var rotation_speed = 8

@onready var coyote_timer  # defini dans ready (path en fonction du level lancé) # : = get_node("/root/LevelChill704/Player/StateMachine/CoyoteTimer")

func _handle_input(player: CharacterBody2D, delta: float) -> void:
	super._handle_input(player, delta)

	var input_speed = player.inp.get_action_strength("rotate_horaire") - player.inp.get_action_strength("rotate_trigo")

	if input_speed != 0:
		player.rotation = lerpf(player.rotation, player.rotation + rotation_speed * input_speed * delta, .8)
		# [SONS 2.9] « swish » de rotation en l'air (pas au grappin), au plus
		# un toutes les 0,35 s tant qu'on tourne
		if player._states.current.sub_state_name != "HOOKING":
			Sfx.play_spaced("rotation", 0.35, -9.0)
	if player.rotation != 0 and input_speed == 0:  # input_speed == 0:
		# si pas dans les etats hook
		if player._states.current.sub_state_name != "HOOKING":
			player.rotation = lerp_angle(player.rotation, 0.0, 0.02)  # aide trop a replaquer ? 0.04

	var floor_normale = Vector2.UP
	if player.is_almost_on_ground:
		if player.ground_detector_right.is_colliding():
			floor_normale = player.ground_detector_right.get_collision_normal()
		else:
			floor_normale = player.ground_detector_left.get_collision_normal()
		player.rotation = lerp_angle(player.rotation, -floor_normale.angle_to(Vector2.UP), .2)
	# [ANIMATION 2.14] (pas pendant une figure : TrixState passe aussi ici)
	if player._states.current.sub_state_name != "TRIXING":
		_update_recover(player, delta)
		_update_flap(player, delta)

	# [FIX VITESSE -> 0] pas de figure pendant le grappin (Shift = pull ET trix)
	var is_hooking = player._states.current.sub_state_name == "HOOKING" or player.inp.is_action_pressed("hook")
	if player.inp.is_action_just_pressed("trix") && player._states.current.sub_state_name != "TRIXING" && !is_hooking:
		print('to trix')
		player._states.go_to_state(player, "trixing")
		return

	# (en figure, c'est TrixState qui gère l'atterrissage -> STAGGERED, comme avant)
	if player.is_on_ground and player._states.current.sub_state_name != "TRIXING":
		print('to ground')
		player._states.go_to_state(player, "on_ground")
		return  # [GRAPPIN] ne pas enchaîner d'autres transitions dans la même frame

	if player.inp.is_action_just_pressed("hook"):
		print('to hook in air')
		player._states.go_to_state(player, "hooking_in_air")
		return

	if player.inp.is_action_just_released("hook"):
		print('unhook in air')
		player._states.hooking_in_air.exit(player)

	if player.inp.is_action_just_pressed("jump") and !coyote_timer.is_stopped() and \
		!(player._states.current.sub_state_name in ["HOOKING", "TRIXING", "JUMPING"]) and \
		player._velocity.y > 0:
		print('to coyote jump !')
		player._states.go_to_state(player, "jumping")

	# pump léger sur l'axe y en l'air
	if player.inp.is_action_just_pressed("pump") and player._velocity.y > 0:  # player going down
		player._velocity.y += player.gravity * delta * 3
		print("pump")


# =============================================================================
#  [ANIMATION 2.14] Sortie de figure et vol (maquettes validées par l'équipe)
# -----------------------------------------------------------------------------
#  Pose de récupération (choix « pose de récupération ») : à la fin d'une
#  figure, 2 images avant le vol : wiggle1 (dessin d'origine : il se déplie,
#  nageoire ouverte, tête relevée), puis le vol un peu étiré. Elles sont
#  tournées pour que leur BEC passe en douceur de la direction du bec de la
#  figure à celle du vol (2/3 puis 1/3 du chemin), centrées sur le corps (le
#  centre du dessin de vol). Remplace l'ancien glissement « beak_comp ».
#  Vol (choix « nageoires qui ondulent », puis « les deux à la même vitesse,
#  le plus simple ») : boucle de 2 images (fly_flap_2 / fly_flap_3, ajoutées
#  au dessin « fly » par Player._setup_anim214), plus rapide quand il va vite.
const RECOVER_TIME := 2.0 / 30.0
const FLAP_FPS_MIN := 5.0       # battements (images par seconde) à l'arrêt
const FLAP_FPS_MAX := 12.0      # ... et à 2 500 px/s
const DRAWING_OFFSET := Vector2(0, -15)
var _rec_t := 99.0
var _rec_turn := 0.0            # rotation du bec, de la figure au vol
var _fly_beak_rel := 0.0        # direction du bec du vol (repère du pingouin)
var _flap_t := 0.0


func _update_recover(player: CharacterBody2D, delta: float) -> void:
	if _rec_t >= RECOVER_TIME:
		return
	var k := 2 if _rec_t < RECOVER_TIME * 0.5 else 1
	var tex := "recover_1" if k == 2 else "recover_2"
	var center: Vector2 = player.global_position \
		+ (DRAWING_OFFSET + player.drawn_center_shift(&"fly", 0)).rotated(player.rotation)
	var target: float = player.rotation + _fly_beak_rel + _rec_turn * float(k) / 3.0
	player.show_fx(tex, center, target - player.fx_beak_angle(tex))
	_rec_t += delta


func _update_flap(player: CharacterBody2D, delta: float) -> void:
	var spr: AnimatedSprite2D = player.animated_sprite
	if spr.animation != &"fly" or spr.sprite_frames == null or spr.sprite_frames.get_frame_count(&"fly") < 3:
		return
	var fps: float = lerpf(FLAP_FPS_MIN, FLAP_FPS_MAX, clampf(player._velocity.length() / 2500.0, 0.0, 1.0))
	_flap_t += delta * fps
	spr.frame = 1 + (int(_flap_t) % 2)   # images 1 et 2 : les deux nageoires ensemble

func enter(player: CharacterBody2D, previous_state: PlayerState) -> void:
	if coyote_timer.is_stopped() and player._velocity.y > 0 and \
		!(previous_state.super_state_name in ["IN AIR"]):
		print("coyote ON")
		coyote_timer.start()

	player.anim_player.play("jumping")
	# [ANIMATION 2.14] retour au vol après une figure : pose de récupération
	# (voir l'en-tête plus haut ; remplace le glissement « beak_comp »)
	_rec_t = 99.0
	if player.has_meta("trick_exit"):
		var info: Array = player.get_meta("trick_exit")
		player.remove_meta("trick_exit")
		if Engine.get_physics_frames() - int(info[1]) <= 1:
			_fly_beak_rel = player.beak_from_center(&"fly", 0).angle()
			_rec_turn = angle_difference(_fly_beak_rel, float(info[0]))
			_rec_t = 0.0
			_update_recover(player, 0.0)
	if player.has_meta("beak_exit"):
		player.remove_meta("beak_exit")

func _ready():
	coyote_timer = get_parent().get_node("CoyoteTimer")
	coyote_timer.one_shot = true  # false pour que coyote_timer fonctionne bien
	# on peut niquer le game en reactivant le timer si player recoit OnGroundState (grapping + rotation contre un mur, meme a 90°)
	coyote_timer.wait_time = .33

func exit(_player: CharacterBody2D) -> void:
#	coyote_timer.stop()  # stopper lors du retour au sol
	pass
