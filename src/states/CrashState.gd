extends PlayerState
class_name CrashState
# =============================================================================
#  CrashState.gd — [ATTERRISSAGES 1.40] chute : Pinpouin atterrit sur le dos
# -----------------------------------------------------------------------------
#  Demande de Manu : « Quand il tombe sur le dos je veux qu'il tombe comme
#  s'il faisait une chute avec une roulade », avec « une petite explosion de
#  neige » pour cacher le passage dos → fesses.
#  Choix de Manu : roulade, puis assis étourdi 1 s (comme une figure ratée,
#  mais plus court).
#
#  Déroulé (déclenché par LandingStyle.gd quand le pingouin touche le sol à
#  plus de 120° de la pente ; [1.50] aussi par TrixState, figure pas finie
#  avant le sol, et par LandingStyle en tail trop penché vers l'arrière) :
#    1. explosion de neige (LandingStyle.snow_burst) au point de contact ;
#    2. roulade ROLL_TIME s : le dessin « boule » (figure Boule, déjà dans le
#       jeu) tourne sur lui-même, le pingouin se remet dans le sens de la
#       pente et perd peu à peu sa vitesse ;
#    3. puis état STAGGERED (assis, étoiles au-dessus de la tête) pendant
#       DIZZY_TIME s, avant de repartir (vitesse nulle, comme une figure ratée).
#  Les points du saut en cours sont perdus (TrickScore, « Chute ! »).
# =============================================================================

var super_state_name := "CRASH"
var sub_state_name := "CRASHING"

## Durée de la roulade (s), cachée en partie par l'explosion de neige.
## [CHUTE PHYSIQUE 2.14] n'est plus une durée fixe : c'est le MINIMUM (la
## roulade dure tant que la boule roule vraiment, voir ROLL_MAX_TIME).
const ROLL_TIME := 0.35
## Durée « assis étourdi » après la roulade (s). [ROULADE 1.50] utilisée
## aussi pour les figures ratées (qui avaient 2 s « sonné » avant).
# [DEV PHYSIQUE 2.48] DIZZY_TIME : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var DIZZY_TIME := 1.0
## Vitesse de rotation du dessin pendant la roulade (radians / s).
## [CHUTE PHYSIQUE 2.14] plus utilisée (gardée pour mémoire) : la rotation
## vient maintenant de la vitesse réelle (roulement sans glissement).
const ROLL_SPIN := 18.0

# =============================================================================
#  [CHUTE PHYSIQUE 2.14] Roulade centrée et physique
# -----------------------------------------------------------------------------
#  Demande de l'équipe : « Pour la chute recalibre au centre et code la
#  physique d'une chute. » (et la Boule n'est plus une figure : son dessin
#  sert seulement à la chute).
#  Avant : le dessin « boule » tournait à vitesse FIXE (18 rad/s) autour de
#  l'origine du sprite, 15 px sous le centre de la boule (offset (0, -15)) :
#  la boule tournait en orbite et ne collait pas à sa vitesse ; la vitesse
#  était divisée par ~5 en 0,5 s, quelle que soit la pente.
#  Maintenant :
#   - CENTRE : le centre de la boule dessinée (zone non transparente de
#     l'image) est l'axe de rotation, posé à BALL_R au-dessus du sol (la boule
#     touche la neige), dans le repère du pingouin, qui suit la pente ;
#   - ROULEMENT SANS GLISSEMENT : vitesse de rotation = vitesse le long du
#     sol / rayon (ω = v / R) ; en l'air (après un rebond), la boule garde sa
#     rotation (rien ne la freine) ;
#   - REBOND : au choc, la vitesse qui rentre dans le sol (au-delà de
#     BOUNCE_MIN) rebondit avec BOUNCE_E de restitution : un petit saut ;
#   - FROTTEMENT : la boule freine d'une décélération constante ROLL_DECEL
#     le long du sol (la gravité du jeu continue d'agir : sur une pente raide
#     elle roule plus longtemps) ;
#   - FIN : quand la boule est presque arrêtée au sol (ROLL_STOP_SPEED), après
#     au moins ROLL_TIME, ou au bout de ROLL_MAX_TIME : assis étourdi.
const BALL_R_FACTOR := 0.85      # rayon = 85 % du demi-côté du dessin (traits de vitesse autour)
const FLOOR_Y := 10.0            # (px) le sol est à ~10 px sous l'origine du pingouin
# [DEV PHYSIQUE 2.48] ROLL_DECEL : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var ROLL_DECEL := 1600.0       # (px/s²) frottement de la roulade au sol
const ROLL_STOP_SPEED := 160.0   # (px/s) en dessous : la roulade est finie
# [DEV PHYSIQUE 2.48] ROLL_MAX_TIME : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var ROLL_MAX_TIME := 1.3       # (s) durée maximale de la roulade
# [DEV PHYSIQUE 2.48] BOUNCE_E : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var BOUNCE_E := 0.3            # restitution du rebond (0 = aucun, 1 = parfait)
# [DEV PHYSIQUE 2.48] ROLL_KEEP : était une constante, devient une variable (même nom, même valeur) pour être réglable en jeu (Options -> Développeur -> Physique).
var ROLL_KEEP := 0.85          # part de la vitesse le long de la pente gardée au choc
const BOUNCE_MIN := 250.0        # (px/s) vitesse dans le sol en dessous de laquelle on ne rebondit pas
const DRAWING_OFFSET := Vector2(0, -15)   # offset habituel du dessin (Player.tscn)

var _t := 0.0
var _angle := 0.0       # rotation de la boule (rad) — [BEC FIXE 2.14] dans le repère du MONDE
var _omega := 0.0       # vitesse de rotation (rad/s)
var _ball_r := 22.0     # rayon de la boule (px), mesuré sur le dessin

# [ANIMATION 2.14] choc et fin de chute (maquettes validées par l'équipe) :
#  - « écrasé puis boule » : pendant IMPACT_TIME (2 images), Pinpouin est
#    écrasé à plat sur le dos (impact_1, impact_2 : dessin de vol retourné et
#    aplati), posé sur la neige, avant d'apparaître en boule ; la roulade
#    (physique, vitesse, rebond) tourne déjà dessous ;
#  - « il se déroule » : à la fin de la roulade, pendant UNROLL_TIME (2
#    images), il se déroule en s'asseyant (unroll_1, unroll_2 : dessin assis
#    aplati puis presque droit), avec un nuage de neige plus léger (avant : un
#    gros nuage cachait le passage boule -> assis).
const IMPACT_TIME := 2.0 / 30.0
const UNROLL_TIME := 2.0 / 30.0
var _unroll_t := -1.0   # < 0 : pas encore en train de se dérouler


func _handle_input(player: CharacterBody2D, delta: float) -> void:
	_t += delta
	var spr: AnimatedSprite2D = player.animated_sprite
	# le corps se remet dans le sens de la pente (caché par la neige)
	player.rotation = lerp_angle(player.rotation, player.landing.last_slope_rotation, 0.25)
	var grounded: bool = player.landing.on_real_floor()
	var v: Vector2 = player._velocity
	if grounded:
		var n: Vector2 = player._get_ground_normal()
		if n == Vector2.ZERO:
			n = Vector2.UP.rotated(player.landing.last_slope_rotation)
		var tangent := Vector2(-n.y, n.x)          # le long du sol, vers la droite
		var vt := v.dot(tangent)
		# frottement : on retire jusqu'à ROLL_DECEL·dt de la vitesse le long du sol
		var dv := minf(absf(vt), ROLL_DECEL * delta) * signf(vt)
		v -= tangent * dv
		vt -= dv
		# roulement sans glissement : ω = v / R (à droite = sens horaire = +)
		_omega = vt / _ball_r
	else:
		# [1.66] en l'air (rebond, plafond) : la gravité du jeu fait retomber
		# Pinpouin ; la boule garde sa rotation, un peu d'air sur la vitesse x
		v.x *= clampf(1.0 - 0.6 * delta, 0.0, 1.0)
	player._velocity = v
	_angle += _omega * delta
	_place_ball(player)
	# [ANIMATION 2.14] choc : écrasé sur le dos (à la place de la boule)
	if _t < IMPACT_TIME:
		_show_flat(player, "impact_1" if _t < IMPACT_TIME * 0.5 else "impact_2", 0.0)
	# [ANIMATION 2.14] fin : il se déroule, puis assis étourdi
	if _unroll_t >= 0.0:
		_unroll_t += delta
		if _unroll_t < UNROLL_TIME:
			_show_flat(player, "unroll_1" if _unroll_t < UNROLL_TIME * 0.5 else "unroll_2", 2.0)
			return
		# assis étourdi, avec les étoiles (StaggeredState, durée et dessin imposés)
		player._states.staggered.next_time = DIZZY_TIME
		player._states.staggered.next_anim = "staggered"
		player._states.go_to_state(player, "staggered")
		return
	var done: bool = _t >= ROLL_TIME and grounded and v.length() < ROLL_STOP_SPEED
	if done or _t >= ROLL_MAX_TIME:
		# 2e petit nuage de neige, plus léger qu'avant (0,8) : le passage boule
		# -> assis se voit maintenant (il se déroule)
		player.landing.snow_burst(player.global_position, player._velocity, 0.4)
		_unroll_t = 0.0
		_show_flat(player, "unroll_1", 2.0)


## [ANIMATION 2.14] Pose une image de transition (écrasé, déroulé) BIEN POSÉE
## sur la neige : sa zone dessinée touche le sol sous Pinpouin (pente
## mémorisée), `sink` px enfoncée, dans le sens de la pente.
func _show_flat(player: CharacterBody2D, tex: String, sink: float) -> void:
	var slope: float = player.landing.last_slope_rotation
	var h: float = player.fx_drawn_height(tex)
	var center: Vector2 = player.global_position + Vector2(0.0, FLOOR_Y + sink - h * 0.5).rotated(slope)
	player.show_fx(tex, center, slope)


## Pose la boule : son centre dessiné sur l'axe de rotation, à _ball_r
## au-dessus du sol, et la tourne.
## [BEC FIXE 2.14] centre et rotation calculés dans le repère du MONDE, avec la
## pente mémorisée sous Pinpouin (et pas avec sa rotation, qui passe de « sur
## le dos » à la pente pendant les premières images : la boule tournait et
## glissait avec elle) : la boule reste posée, son bec suit la vraie rotation.
func _place_ball(player: CharacterBody2D) -> void:
	var spr: AnimatedSprite2D = player.animated_sprite
	var tex: Texture2D = null
	if spr.sprite_frames.has_animation(&"trick_boule") and spr.sprite_frames.get_frame_count(&"trick_boule") > 0:
		tex = spr.sprite_frames.get_frame_texture(&"trick_boule", 0)
	if tex != null:
		# rayon : demi-côté de la zone dessinée (mesuré une fois)
		var img := tex.get_image()
		if img != null and _ball_r == 22.0:
			if img.is_compressed():
				img.decompress()
			var r := img.get_used_rect()
			if r.size.x > 0:
				_ball_r = minf(r.size.x, r.size.y) * 0.5 * BALL_R_FACTOR
	spr.offset = -player.drawn_center_shift(&"trick_boule", 0)   # centre du dessin = origine du sprite
	spr.position = (_ball_center_world(player) - player.global_position).rotated(-player.rotation)
	spr.rotation = _angle - player.rotation


## Centre de la boule dans le monde : _ball_r au-dessus du sol, sous Pinpouin.
func _ball_center_world(player: CharacterBody2D) -> Vector2:
	var slope: float = player.landing.last_slope_rotation
	return player.global_position + Vector2(0.0, FLOOR_Y - _ball_r).rotated(slope)


func enter(player: CharacterBody2D, _previous_state: PlayerState) -> void:
	_t = 0.0
	_angle = 0.0
	_unroll_t = -1.0
	# [BEC FIXE 2.14] où est le bec juste avant la chute : dessin affiché, ou
	# bec de la figure qu'on vient de quitter (TrixState.exit a déjà remis son
	# dessin en place)
	var beak_before: Vector2 = player.sprite_beak_world()
	if player.has_meta("beak_exit"):
		var info: Array = player.get_meta("beak_exit")
		player.remove_meta("beak_exit")
		if Engine.get_physics_frames() - int(info[1]) <= 1:
			beak_before = info[0]
	if player.has_meta("beak_comp"):
		player.remove_meta("beak_comp")
	player.anim_player.play("crash_roll")
	player.anim_player.advance(0.0)   # [CHUTE PHYSIQUE 2.14] dessin boule tout de suite
	# [CHUTE PHYSIQUE 2.14] rebond : la part de la vitesse qui rentre dans le sol
	var n: Vector2 = player._get_ground_normal()
	if n == Vector2.ZERO:
		# au choc, Pinpouin est à l'envers : ses capteurs de sol (qui tournent
		# avec lui) regardent le ciel ; on prend la pente mémorisée sous lui
		n = Vector2.UP.rotated(player.landing.last_slope_rotation)
	if n != Vector2.ZERO:
		# Choc sur le dos, avec la vitesse d'AVANT le choc (move_and_slide et
		# l'atterrissage du jeu l'ont déjà rabotée dans _velocity) :
		#  - le long de la pente : la boule garde ROLL_KEEP de sa vitesse et
		#    part en roulade (avant : il ne restait que ~40 %) ;
		#  - dans le sol : absorbée, sauf un petit rebond (BOUNCE_E) si le
		#    choc est assez fort.
		var tangent := Vector2(-n.y, n.x)
		var pre: Vector2 = player.pre_move_velocity
		var vn: float = pre.dot(n)
		var vt: float = pre.dot(tangent) * ROLL_KEEP
		var bounce := -BOUNCE_E * vn if vn < -BOUNCE_MIN else 0.0
		player._velocity = tangent * vt + n * bounce
		_omega = vt / maxf(_ball_r, 1.0)
	# [BEC FIXE 2.14] la boule démarre tournée pour que la marque orange de
	# son bec soit du côté où était le bec de Pinpouin
	_place_ball(player)
	_show_flat(player, "impact_1", 0.0)   # [ANIMATION 2.14] écrasé dès le choc
	var b: Vector2 = player.beak_from_center(&"trick_boule", 0)
	var to_beak: Vector2 = beak_before - _ball_center_world(player)
	if b.length() > 0.5 and to_beak.length() > 0.5:
		_angle = to_beak.angle() - b.angle()
	_place_ball(player)
	Sfx.play("atterrissage", 3.0, 0.8)   # [BRUITAGES 1.34] gros « pouf » grave
	# [SONS DE LÉO 1.94] la glace craque sous le choc, et Pinpouin dit « aïe »
	# (voix : seulement si l'option « Voix de Pinpouin » est activée)
	Sfx.play("glace_craquement", -4.0)
	Sfx.voice("voix_aie")


func exit(player: CharacterBody2D) -> void:
	player.animated_sprite.rotation = 0.0   # le dessin se remet droit
	# [CHUTE PHYSIQUE 2.14] dessin remis à sa place habituelle
	player.animated_sprite.position = Vector2.ZERO
	player.animated_sprite.offset = DRAWING_OFFSET
	player.rotation = player.landing.last_slope_rotation
