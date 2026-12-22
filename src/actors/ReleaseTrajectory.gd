extends Node2D
class_name ReleaseTrajectory
# =============================================================================
#  [GRAPPIN 2.43] TRAJECTOIRE DU LÂCHER (pointillés)
# -----------------------------------------------------------------------------
#  Demande de l'équipe (22/12) : enlever le coup de fouet du grappin, mais
#  rendre le grappin « plus fun à jouer ». Parmi les idées proposées, la n° 2
#  est retenue, « en option » : pendant qu'on est accroché, des pointillés
#  montrent où Pinpouin retomberait s'il lâchait MAINTENANT. Le bon moment
#  pour lâcher devient lisible pour tout le monde (enfants compris), sans
#  règle cachée ni prime de vitesse.
#
#  Ce qui est dessiné (dans le monde, ne tourne pas avec Pinpouin) :
#   - des points blancs cerclés de bleu nuit (lisibles sur la neige comme sur
#     le ciel), de plus en plus petits et transparents vers la fin ;
#   - s'il retombe sur un sol : un petit anneau vert « posé » à l'endroit ;
#   - s'il ne retombe nulle part dans les 4 secondes (le vide) ou se cogne à
#     un mur / un plafond : les points virent à l'orange et s'effacent
#     (orange = « pas maintenant »).
#
#  Le calcul refait le vol libre du jeu : gravité de Pinpouin (player.gravity)
#  et résistance de l'air k·v² (player.drag_coefficient(), la même que
#  HookAuto._flight_landing), pas de 1/30 s, 120 pas au plus (4 s), un rayon
#  par pas contre les mêmes collisions que Pinpouin (player.collision_mask).
#
#  Montré quand :
#   - l'option Settings.hook_trajectory est cochée (Options -> Grappin) ;
#   - OU `forced` est vrai : TutorialCoach le met pendant les ateliers qui
#     apprennent à lâcher (BALANCIER, BALANÇOIRE GÉANTE, SAUT DE L'ANGE,
#     VAGUE), à la place de l'ancienne zone rose du coup de fouet ;
#  et seulement accroché, en l'air, dans l'état HookingInAir.
#  Créé par Player._ready (ReleaseTrajectory.attach), pas sur les bots.
#  Aucun nouveau fichier image : tout est dessiné par programme.
# =============================================================================

const STEP := 1.0 / 30.0                 # pas de la simulation (s)
const MAX_STEPS := 120                   # 4 s de vol au plus
const DOT_EVERY := 2                     # un point tous les 2 pas (≈ 0,067 s)
const DOT_RADIUS := 6.0                  # rayon du premier point (px À L'ÉCRAN)
const DOT_OUTLINE := 2.5                 # contour bleu nuit des points (px à l'écran)
const RING_RADIUS := 18.0                # anneau de chute (px à l'écran)
const FADE_IN := 0.15                    # apparition douce après l'accroche (s)
const MIN_ROPE_TIME := 0.08              # pas de points dans les toutes premières images
const DOT_COLOR := Color(1, 1, 1)
const OUTLINE := Color(0.07, 0.10, 0.22)
const LAND_COLOR := Color(0.55, 0.94, 0.59)   # même vert que le schéma du balancier
const MISS_COLOR := Color(1.0, 0.62, 0.25)    # orange « pas maintenant »
const ALPHA := 0.85

var player = null
## Mis à vrai par TutorialCoach pendant les ateliers qui apprennent à lâcher.
var forced := false

var _points := PackedVector2Array()   # points du vol simulé (un par pas)
var _landing := Vector2.INF           # point de chute sur un sol (INF = aucun)
var _miss := false                    # vide, mur ou plafond : orange
var _alpha := 0.0                     # fondu d'apparition
var _hooked_time := 0.0


## Ajoute les pointillés au pingouin (appelé une fois par Player._ready).
static func attach(p) -> void:
	var t := ReleaseTrajectory.new()
	t.name = "ReleaseTrajectory"
	t.player = p
	t.top_level = true     # dessiné dans le repère du monde
	t.z_index = 39         # juste sous le schéma du balancier (40)
	p.add_child(t)


func _physics_process(delta: float) -> void:
	global_position = Vector2.ZERO
	if not _active():
		_hooked_time = 0.0
		_alpha = 0.0
		if not _points.is_empty():
			_points.clear()
			queue_redraw()
		return
	_hooked_time += delta
	if _hooked_time < MIN_ROPE_TIME:
		return
	_alpha = minf(1.0, _alpha + delta / FADE_IN)
	_simulate()
	queue_redraw()


## Faut-il montrer la trajectoire maintenant ?
func _active() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if not (forced or Settings.hook_trajectory):
		return false
	if player.chain == null or not player.chain.hooked or player.is_on_ground:
		return false
	var st = player._states.current if player._states != null else null
	return st != null and st == player._states.hooking_in_air


## Refait le vol libre à partir de la position et de la vitesse actuelles
## (ce qui se passerait si le joueur lâchait à cette image).
func _simulate() -> void:
	_points.clear()
	_landing = Vector2.INF
	_miss = true
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var pos: Vector2 = player.global_position
	var vel: Vector2 = player._velocity
	var kd: float = player.drag_coefficient() if player.has_method("drag_coefficient") else 0.0
	_points.append(pos)
	for k in MAX_STEPS:
		# air : k·v² dans le sens contraire de la vitesse (comme le jeu, une
		# fois la corde lâchée : plus de réduction « accroché » ×0,7)
		var sp: float = vel.length()
		if sp > 1.0:
			vel -= vel / sp * minf(kd * sp * sp * STEP, sp)
		vel.y += player.gravity * STEP
		var np: Vector2 = pos + vel * STEP
		var q := PhysicsRayQueryParameters2D.create(pos, np, player.collision_mask, [player.get_rid()])
		var r: Dictionary = space.intersect_ray(q)
		if not r.is_empty():
			_points.append(r.position)
			# sol (normale tournée vers le haut) : posé ; sinon mur / plafond
			if r.normal.y < -0.5:
				_landing = r.position
				_miss = false
			return
		pos = np
		_points.append(pos)


func _draw() -> void:
	if _points.size() < 2 or _alpha <= 0.0:
		return
	var n: int = _points.size()
	# tailles fixes À L'ÉCRAN : la caméra recule beaucoup (grands sauts, tuto
	# sur téléphone) ; en px du monde, les points devenaient minuscules.
	var zoom: float = maxf(0.05, get_viewport().get_canvas_transform().get_scale().x)
	var px: float = 1.0 / zoom          # 1 px de l'écran, en px du monde
	for i in range(DOT_EVERY, n, DOT_EVERY):
		var t: float = float(i) / float(MAX_STEPS)          # 0 au départ -> 1 au bout des 4 s
		var col: Color = DOT_COLOR
		if _miss:
			# vers l'orange au fil du vol, puis effacé : « pas maintenant »
			col = DOT_COLOR.lerp(MISS_COLOR, clampf(t * 2.5, 0.0, 1.0))
		var a: float = ALPHA * _alpha * (1.0 - 0.55 * t)
		if _miss:
			a *= clampf(1.0 - t * 1.2, 0.0, 1.0)
		if a <= 0.02:
			continue
		var rad: float = lerpf(DOT_RADIUS, DOT_RADIUS * 0.55, t) * px
		draw_circle(_points[i], rad + DOT_OUTLINE * px, Color(OUTLINE, a * 0.9))
		draw_circle(_points[i], rad, Color(col, a))
	if _landing != Vector2.INF:
		# petit anneau vert couché sur le sol : « tu te poses ici »
		var a2: float = ALPHA * _alpha
		draw_set_transform(_landing, 0.0, Vector2(1.0, 0.45))
		draw_arc(Vector2.ZERO, RING_RADIUS * px, 0.0, TAU, 32, Color(OUTLINE, a2 * 0.9), 8.0 * px, true)
		draw_arc(Vector2.ZERO, RING_RADIUS * px, 0.0, TAU, 32, Color(LAND_COLOR, a2), 4.5 * px, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
