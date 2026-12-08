extends Node2D
class_name SledCatapult
# =============================================================================
#  SledCatapult.gd — [CATAPULTE 2.4] le traîneau-catapulte
# -----------------------------------------------------------------------------
#  Idée de l'équipe (08/12, vidéo de « la plus grande catapulte humaine du
#  monde ») : une luge qui catapulte Pinpouin. Maquettes validées en images
#  (traineau-catapulte-maquettes 1 à 5), puis décisions de l'équipe :
#   - DEUX SORTES, mêmes réglages :
#       « rail »  : luge sur un rail fixe (comme la vidéo). Elle attend en bas
#                   du rail ; Pinpouin entre dedans, elle l'accélère le long
#                   du rail et l'éjecte au bout, dans l'axe du rail. Puis elle
#                   redescend VIDE et se réarme.
#       « free »  : luge libre, posée sur la piste. Pinpouin entre dedans et
#                   elle part AVEC lui en suivant le sol ; au bout de sa
#                   longueur de poussée, ou au bord d'un trou, elle FREINE et
#                   Pinpouin sort vers l'avant (avec sa vitesse). Elle
#                   disparaît dans un nuage de neige et revient à sa place
#                   (tout de suite si Pinpouin réapparaît après une chute).
#   - Pinpouin GARDE SA VITESSE en entrant ; s'il va déjà plus vite que la
#     vitesse de fin, il la garde (pas de freinage).
#   - ACCÉLÉRATION CONSTANTE jusqu'à la vitesse de fin, calculée pour
#     l'atteindre pile au bout de la longueur : a = (v_fin² − v_entrée²) / 2L.
#   - SAUT pendant la luge = SORTIR PLUS TÔT (moins vite, plus tôt).
#   - PAS DE FIGURES dans la luge (ni grappin) : les commandes reprennent à
#     la sortie.
#   - PAS DE FEU DE DÉPART (l'équipe, 08/12 : « ça arrêterait Pinpouin ») :
#     une luge prête le montre en « respirant » doucement (comme les flèches
#     de boost) ; pendant qu'une luge sur rail redescend vide, elle est
#     éteinte (grisée).
#   - En DÉCEMBRE, la luge s'affiche en traîneau du Père Noël (même taille,
#     même comportement).
#   - Départ de niveau (start_ride) : Pinpouin commence assis dans la luge ;
#     elle part au premier appui (ou toute seule après START_AUTO s).
#
#  Repère : le nœud est posé au BAS du rail (là où la luge attend). Le rail
#  part dans la direction `angle_deg` (0 = vers la droite, 90 = vers le haut,
#  180 = vers la gauche, -90 = vers le bas), sur `length` px.
#
#  Comment Pinpouin est « tenu » : Player.gd a deux variables (sled_ride, la
#  luge qui le porte, et sled_mode, "rail" ou "free"). Sur rail, Player.gd
#  nous laisse le déplacer à chaque image (rail_step) ; en luge libre, la
#  physique normale de la glisse continue (pente, air, frottement…), on
#  ajoute seulement la poussée de la luge (free_step) et on remplace les
#  commandes (free_input : seul SAUT compte).
# =============================================================================

## Sorte de luge : "rail" (catapulte sur rail fixe) ou "free" (luge libre)
@export_enum("rail", "free") var kind: String = "rail"
## Direction du rail (degrés) : 0 = droite, 90 = haut, 180 = gauche, -90 = bas.
## Luge libre : seul le sens compte (droite si |angle| ≤ 90°, sinon gauche).
@export_range(-180.0, 180.0, 1.0) var angle_deg: float = 38.0
## Longueur du rail (luge libre : longueur de la poussée), en px du monde
@export var length: float = 600.0
## Vitesse de sortie (px/s) : la luge accélère jusqu'à cette vitesse
@export var end_speed: float = 2400.0
## Départ de niveau : Pinpouin commence assis dans cette luge
@export var start_ride: bool = false
## Rayon de la zone d'entrée autour du siège (px). Plus grand pour une luge
## qu'on doit attraper en plein vol (échelle de catapultes : 150)
@export var entry_radius: float = 64.0

# --- Réglages communs --------------------------------------------------------
## Luge sur rail : temps d'arrêt au bout avant de redescendre (s)
const END_PAUSE := 0.25
## Luge sur rail : vitesse de la redescente à vide (px/s)
const RETURN_SPEED := 1400.0
## Accélération minimale (px/s²) : une luge qu'on prend déjà très vite garde
## une petite poussée (sinon une luge de 2 000 px qu'on prend à 2 390 px/s
## « ne ferait rien » pendant presque 1 s)
const MIN_ACCEL := 250.0
## Départ de niveau : la luge part toute seule après ce temps sans appui (s)
const START_AUTO := 3.0
## Luge libre : en l'air depuis ce temps (s) = on est au bord d'un trou -> on sort
const FREE_EDGE_TIME := 0.12
## Luge libre : revient à sa place ce temps après avoir lâché Pinpouin (s),
## quand Pinpouin est loin (sinon : à sa réapparition)
const FREE_RESET_TIME := 4.0
## Aimant des luges prises en vol : portée (× le rayon d'entrée) et force (px/s²)
const MAGNET_FACTOR := 2.6
const MAGNET_ACCEL := 5000.0
## Hauteur du siège au-dessus du rail (px) : centre de Pinpouin assis
const SEAT_UP := 30.0

## Images (pixel art de la 2.4, voir sprites/actors/traineau/)
const TEX := {
	"luge": preload("res://sprites/actors/traineau/luge.png"),
	"luge_pin": preload("res://sprites/actors/traineau/luge_pin.png"),
	"traineau": preload("res://sprites/actors/traineau/traineau.png"),
	"traineau_pin": preload("res://sprites/actors/traineau/traineau_pin.png"),
}
const RAIL_TEX := preload("res://sprites/actors/traineau/rail.png")
const BUTEE_DEPART_TEX := preload("res://sprites/actors/traineau/butee_depart.png")
const BUTEE_FIN_TEX := preload("res://sprites/actors/traineau/butee_fin.png")
## Distance (px) entre le centre de l'image et le dessous des patins
const RUNNER_DY := {"luge": 25.0, "traineau": 31.0}

# --- État ---------------------------------------------------------------------
enum { ARMED, RIDING, END_WAIT, RETURNING, START_WAIT, FREE_GONE }
var state := ARMED
var _skin := "luge"            # "luge" ou "traineau" (décembre)
var _dir := Vector2.RIGHT      # direction du rail (unitaire)
var _s := 0.0                  # position de la luge le long du rail (px)
var _v := 0.0                  # vitesse de la luge (px/s)
var _accel := 0.0              # accélération de la course en cours (px/s²)
var _t := 0.0                  # minuteur de l'état en cours
var _player: Node = null       # Pinpouin quand il est dedans
var _cooldown := 0.0           # pas de ré-entrée juste après une sortie
var _free_dist := 0.0          # luge libre : chemin parcouru avec Pinpouin
var _free_air := 0.0           # luge libre : temps en l'air
var _free_sign := 1.0          # luge libre : sens (1 = droite, -1 = gauche)
var _pulse := 0.0
var _start_pending := false    # luge du départ : on attend d'y avoir posé Pinpouin

var _sled: Sprite2D            # la luge (vide ou avec Pinpouin assis)
var _trail: CPUParticles2D     # traînée jaune pendant l'accélération
var _rail_line: Line2D
var _area: Area2D              # zone d'entrée (autour du siège)


func _ready() -> void:
	add_to_group("sled_catapult")
	# Habillage : traîneau du Père Noël en décembre seulement (date de l'appareil)
	_skin = "traineau" if Time.get_date_dict_from_system().month == 12 else "luge"
	_dir = Vector2(cos(deg_to_rad(angle_deg)), -sin(deg_to_rad(angle_deg)))
	if kind == "free":
		_free_sign = 1.0 if absf(angle_deg) <= 90.0 else -1.0
		_dir = Vector2(_free_sign, 0.0)
	_build_visuals()
	_place_sled()
	if start_ride:
		_start_pending = true
		_take_start_player.call_deferred()


# =============================================================================
#  Dessin : rail, butées, luge, traînée
# =============================================================================
func _build_visuals() -> void:
	if kind == "rail":
		# Rail : bande de métal glacé répétée (rail.png, 64 x 14) le long de la
		# direction ; un peu sous le point de départ pour que les patins
		# reposent dessus
		_rail_line = Line2D.new()
		_rail_line.name = "Rail"
		_rail_line.texture = RAIL_TEX
		_rail_line.texture_mode = Line2D.LINE_TEXTURE_TILE
		_rail_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		_rail_line.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_rail_line.width = 14.0
		_rail_line.points = PackedVector2Array([-_dir * 30.0, _dir * (length + 20.0)])
		_rail_line.z_index = 2
		add_child(_rail_line)
		# Butée du bas (simple bloc) et butée de fin (rayée jaune / rouge)
		var low := Sprite2D.new()
		low.texture = BUTEE_DEPART_TEX
		low.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		low.scale = Vector2(2, 2)
		low.rotation = _dir.angle() - PI / 2.0 + PI
		low.position = -_dir * 44.0 + _normal() * 18.0
		low.z_index = 3
		add_child(low)
		var high := Sprite2D.new()
		high.texture = BUTEE_FIN_TEX
		high.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		high.scale = Vector2(2, 2)
		high.rotation = _dir.angle() + PI / 2.0
		high.position = _dir * (length + 30.0) + _normal() * 20.0
		high.z_index = 3
		add_child(high)
	# La luge
	_sled = Sprite2D.new()
	_sled.name = "Luge"
	_sled.texture = TEX[_skin]
	_sled.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sled.z_index = 101   # devant le décor, comme Pinpouin (z 100)
	add_child(_sled)
	# Traînée jaune (même spectre que les flèches de boost) : petits carrés
	# laissés derrière la luge pendant qu'elle accélère
	_trail = CPUParticles2D.new()
	_trail.name = "Trainee"
	_trail.emitting = false
	_trail.amount = 60
	_trail.lifetime = 0.35
	_trail.local_coords = false
	_trail.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_trail.emission_rect_extents = Vector2(2, 12)
	_trail.direction = Vector2(-1, 0)
	_trail.spread = 6.0
	_trail.initial_velocity_min = 120.0
	_trail.initial_velocity_max = 260.0
	_trail.gravity = Vector2.ZERO
	_trail.scale_amount_min = 4.0
	_trail.scale_amount_max = 7.0
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.85, 0.45, 1.0))
	grad.set_color(1, Color(0.95, 0.2, 0.0, 0.0))
	grad.add_point(0.5, Color(0.96, 0.65, 0.1, 0.9))
	_trail.color_ramp = grad
	_trail.position = Vector2(-40, 8)
	_trail.z_index = -1
	_sled.add_child(_trail)
	# Zone d'entrée autour du siège (détecte le corps de Pinpouin, couche 1)
	_area = Area2D.new()
	_area.name = "Entree"
	_area.collision_layer = 0
	_area.collision_mask = 1
	_area.monitorable = false
	var cs := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = entry_radius
	cs.shape = circle
	_area.add_child(cs)
	add_child(_area)
	_area.body_entered.connect(_on_body_entered)


## Normale « au-dessus » du rail (côté où roule la luge)
func _normal() -> Vector2:
	var n := Vector2(_dir.y, -_dir.x)
	if _dir.x < -0.001 or (absf(_dir.x) <= 0.001 and _dir.y > 0.0):
		n = -n
	return n


## Rail tourné vers la gauche : l'image est retournée (nez vers la gauche)
func _facing_left() -> bool:
	return _dir.x < -0.001


## Place la luge (et la zone d'entrée) à la position _s du rail
func _place_sled() -> void:
	if kind == "free" and state == FREE_GONE:
		return
	var base := _dir * _s
	_sled.position = base + _normal() * RUNNER_DY[_skin]
	_sled.flip_h = _facing_left()
	_sled.rotation = _dir.angle() + (PI if _facing_left() else 0.0)
	_area.position = base + _normal() * SEAT_UP


## Point du siège (centre de Pinpouin assis), en coordonnées du monde
func seat_global() -> Vector2:
	return to_global(_dir * _s + _normal() * SEAT_UP)


# =============================================================================
#  Entrée de Pinpouin
# =============================================================================
func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player") or _cooldown > 0.0:
		return
	if state != ARMED:
		return
	if body.get("sled_ride") != null or body.get("_respawning") or _start_pending:
		return
	_enter(body, false)


## Pinpouin entre dans la luge. Il garde sa vitesse (projetée sur le rail :
## arriver de travers ne compte que pour la part qui va dans le bon sens).
func _enter(p: Node, at_start: bool) -> void:
	_player = p
	var v_in: Vector2 = p._velocity
	var v0 := 0.0
	if kind == "rail":
		v0 = maxf(0.0, v_in.dot(_dir))
	else:
		v0 = absf(v_in.x) if v_in.length() > 0.0 else 0.0
	_v = v0
	# a = (v_fin² − v_entrée²) / 2L ; s'il va déjà plus vite : petite poussée
	if v0 < end_speed:
		_accel = maxf(MIN_ACCEL, (end_speed * end_speed - v0 * v0) / (2.0 * maxf(1.0, length)))
	else:
		_accel = MIN_ACCEL
	_free_dist = 0.0
	_free_air = 0.0
	_t = 0.0
	_sled.texture = TEX[_skin + "_pin"]
	p.sled_enter(self, kind)
	if kind == "rail":
		state = START_WAIT if at_start else RIDING
		p.global_position = seat_global()
		p._velocity = _dir * _v
	else:
		state = RIDING
	if not at_start:
		Sfx.play("figure_whoosh", -2.0)
	_trail.emitting = not at_start


## Départ de niveau : Pinpouin est posé dans la luge dès le début
func _take_start_player() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var p = get_tree().get_first_node_in_group("player")
	_start_pending = false
	if p == null or p.get("sled_ride") != null:
		return
	p.global_position = seat_global()
	_enter(p, true)


# =============================================================================
#  Luge sur rail : appelé par Player._physics_process à la place de sa physique
# =============================================================================
func rail_step(p: Node, delta: float) -> void:
	if state == START_WAIT:
		# Départ de niveau : on attend le premier appui (ou START_AUTO s)
		_t += delta
		p.global_position = seat_global()
		p._velocity = Vector2.ZERO
		var pressed := false
		for a in ["move_right", "move_left", "pump", "jump", "hook", "trix"]:
			if InputMap.has_action(a) and Input.is_action_just_pressed(a):
				pressed = true
		if pressed or _t >= START_AUTO:
			state = RIDING
			_t = 0.0
			_trail.emitting = true
			Sfx.play("figure_whoosh", -2.0)
		return
	# SAUT = sortir plus tôt (dans l'axe, avec la vitesse du moment)
	if Input.is_action_just_pressed("jump"):
		_eject(p)
		return
	# accélération constante jusqu'à la vitesse de fin (déjà plus vite :
	# il garde sa vitesse, la luge ne freine jamais)
	if _v < end_speed:
		_v = minf(end_speed, _v + _accel * delta)
	_s += _v * delta
	if _s >= length:
		_s = length
		_place_sled()
		p.global_position = seat_global()
		_eject(p)
		return
	_place_sled()
	p.global_position = seat_global()
	p._velocity = _dir * _v


func _eject(p: Node) -> void:
	_trail.emitting = false
	_sled.texture = TEX[_skin]
	var out_vel: Vector2 = _dir * _v
	p.sled_exit(seat_global() + _dir * 6.0, out_vel, kind)
	_player = null
	_cooldown = 0.6
	state = END_WAIT
	_t = 0.0


# =============================================================================
#  Luge libre : commandes et poussée (appelés par Player._physics_process)
# =============================================================================
## Remplace les commandes de Pinpouin : seul SAUT compte (sortir plus tôt,
## avec un petit saut)
func free_input(p: Node, _delta: float) -> void:
	if Input.is_action_just_pressed("jump"):
		_free_release(p, true)


## Après le déplacement : poussée le long du sol, luge dessinée sous
## Pinpouin, sortie au bout de la poussée ou au bord d'un trou
func free_step(p: Node, delta: float) -> void:
	if p.sled_ride != self:
		return
	var spd: float = p._velocity.length()
	_free_dist += spd * delta
	var tangent := Vector2(_free_sign, 0.0)
	var n: Vector2 = p._last_ground_normal if p.is_on_ground else Vector2.UP
	if p.is_on_ground and n != Vector2.ZERO:
		tangent = Vector2(-n.y, n.x) * _free_sign
		if tangent.x * _free_sign < 0.0:
			tangent = -tangent
		_free_air = 0.0
		if spd < end_speed:
			p._velocity += tangent * _accel * delta
	else:
		_free_air += delta
	# la luge suit Pinpouin (patins sous lui, penchée comme le sol)
	_sled.global_position = p.global_position + n * (RUNNER_DY[_skin] - SEAT_UP)
	_sled.flip_h = _free_sign < 0.0
	_sled.global_rotation = tangent.angle() + (PI if _free_sign < 0.0 else 0.0)
	_area.global_position = _sled.global_position
	if _free_dist >= length or _free_air >= FREE_EDGE_TIME:
		_free_release(p, false)


## La luge libre freine et lâche Pinpouin, qui sort vers l'avant avec sa
## vitesse (jump = sortie au SAUT : petit saut en plus)
func _free_release(p: Node, jump: bool) -> void:
	_trail.emitting = false
	var out_vel: Vector2 = p._velocity
	if jump:
		var n: Vector2 = p._last_ground_normal if p._last_ground_normal != Vector2.ZERO else Vector2.UP
		out_vel += n * 420.0
	p.sled_exit(p.global_position, out_vel, kind)
	_player = null
	_cooldown = 0.6
	_sled.texture = TEX[_skin]
	# la luge s'arrête là et disparaît dans un nuage de neige
	_puff(_sled.global_position)
	var tw := create_tween()
	tw.tween_property(_sled, "modulate:a", 0.0, 0.35)
	state = FREE_GONE
	_t = 0.0


func _puff(at: Vector2) -> void:
	var puff := CPUParticles2D.new()
	puff.one_shot = true
	puff.amount = 26
	puff.lifetime = 0.6
	puff.explosiveness = 0.9
	puff.local_coords = false
	puff.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	puff.emission_sphere_radius = 30.0
	puff.direction = Vector2.UP
	puff.spread = 180.0
	puff.initial_velocity_min = 60.0
	puff.initial_velocity_max = 160.0
	puff.gravity = Vector2(0, 120)
	puff.scale_amount_min = 6.0
	puff.scale_amount_max = 12.0
	puff.color = Color(0.94, 0.97, 1.0, 0.9)
	puff.z_index = 102
	get_parent().add_child(puff)
	puff.global_position = at
	puff.emitting = true
	get_tree().create_timer(1.2).timeout.connect(puff.queue_free)


## Pinpouin doit quitter la luge tout de suite (chute, téléportation) :
## il sort là où il est, la luge redescend / revient à sa place
func force_release(p: Node) -> void:
	_trail.emitting = false
	p.sled_exit(p.global_position, p._velocity, kind)
	_player = null
	_cooldown = 0.6
	_sled.texture = TEX[_skin]
	if kind == "rail":
		state = END_WAIT
	else:
		_sled.modulate.a = 0.0
		state = FREE_GONE
	_t = 0.0


## Remet la luge à sa place, prête (réapparition de Pinpouin, ou plus tard)
func reset_home() -> void:
	if _player != null:
		return
	_s = 0.0
	_v = 0.0
	state = ARMED
	_sled.modulate = Color(1, 1, 1, 1)
	_sled.texture = TEX[_skin]
	_sled.position = Vector2.ZERO
	_place_sled()


## Appelé (groupe « sled_catapult ») quand Pinpouin réapparaît après une chute
func on_player_respawn() -> void:
	if _player == null:
		reset_home()


# =============================================================================
#  Chaque image : redescente à vide, réarmement, « respiration » des luges prêtes
# =============================================================================
func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_t += delta if state in [END_WAIT, RETURNING, FREE_GONE] else 0.0
	match state:
		END_WAIT:
			if kind == "rail" and _t >= END_PAUSE:
				state = RETURNING
				_t = 0.0
		RETURNING:
			_s = maxf(0.0, _s - RETURN_SPEED * delta)
			_place_sled()
			if _s <= 0.0:
				state = ARMED
		FREE_GONE:
			var p = get_tree().get_first_node_in_group("player")
			var far: bool = p == null or p.global_position.distance_to(global_position) > 1500.0
			if _t >= FREE_RESET_TIME and far:
				reset_home()
	# Luge prête : elle « respire » doucement (comme les flèches de boost) ;
	# luge sur rail qui redescend : grisée (pas prête)
	_pulse += delta
	if state == ARMED:
		var k := 1.0 + 0.18 * (0.5 + 0.5 * sin(_pulse * 4.0))
		_sled.modulate = Color(k, k, k, 1.0)
	elif state in [END_WAIT, RETURNING]:
		_sled.modulate = Color(0.6, 0.65, 0.75, 1.0)
	elif state != FREE_GONE:
		_sled.modulate = Color(1, 1, 1, 1)
	# Aimant des luges prises EN VOL (zone d'entrée large, échelle de
	# catapultes) : un Pinpouin en l'air qui passe tout près et se rapproche
	# est tiré doucement vers le siège. Sans ça, un vol dévié par une figure
	# (boost), un appui en l'air ou le pilote du mode enfant ratait la luge de
	# quelques dizaines de px et retombait tout en bas.
	if state == ARMED and _cooldown <= 0.0 and not _start_pending and entry_radius > 100.0:
		var pl = get_tree().get_first_node_in_group("player")
		if pl != null and pl.get("sled_ride") == null and not pl.get("_respawning") and not pl.is_on_ground:
			var to_seat: Vector2 = seat_global() - pl.global_position
			var dist := to_seat.length()
			if dist < entry_radius * MAGNET_FACTOR and dist > 1.0 and pl._velocity.dot(to_seat) > 0.0:
				var k := 1.0 - dist / (entry_radius * MAGNET_FACTOR)
				pl._velocity += to_seat / dist * MAGNET_ACCEL * k * delta
	# un Pinpouin qui touche la luge PENDANT qu'elle se réarme y entre dès
	# qu'elle est prête (sinon il fallait ressortir de la zone et revenir)
	if state == ARMED and _cooldown <= 0.0 and not _start_pending:
		for b in _area.get_overlapping_bodies():
			if b.is_in_group("player") and b.get("sled_ride") == null and not b.get("_respawning"):
				_enter(b, false)
				break


# =============================================================================
#  Pour le créateur de niveau et les tests : chiffres de la course
# =============================================================================
## Accélération (px/s²) depuis l'arrêt
static func accel_for(end_v: float, len_px: float) -> float:
	return end_v * end_v / (2.0 * maxf(1.0, len_px))


## Hauteur max du vol après la sortie (px, sans l'air) : (v·sin a)² / 2g
static func apex_height(end_v: float, ang_deg: float, g: float = 800.0) -> float:
	var vy := end_v * sin(deg_to_rad(ang_deg))
	return maxf(0.0, vy * vy / (2.0 * g))
