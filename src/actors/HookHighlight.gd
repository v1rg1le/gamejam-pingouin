extends Node2D
class_name HookHighlight
# =============================================================================
#  [VISÉE 2.40] Contour de la prise que le grappin attrapera
# -----------------------------------------------------------------------------
#  Demande de l'équipe (20/12, option « Contour de la prise visée », activée
#  par défaut) : la prise (bloc de glace, boule de glace) que le grappin
#  attraperait si l'on tirait MAINTENANT s'entoure d'un fin contour jaune qui
#  « respire » doucement, quel que soit le style de visée (la flèche par
#  défaut aussi). On voit ainsi quand l'aide à la visée va nous sauver, et
#  quand on est trop loin (pas de contour). Sur un mur ou un plafond (pas une
#  prise), juste un petit anneau au point d'accroche.
#  Même calcul que le tir (HookAssist.resolve) : ce qui s'allume est ce que le
#  crochet attrapera. Rien quand le grappin est déjà lancé ou accroché.
#  Créé par Player._ready (pas pour les bots).
# =============================================================================

const COL := Color(1.0, 0.86, 0.3)        # jaune « ça tiendra » (comme le viseur)
const COL_HALO := Color(0.06, 0.10, 0.22) # halo bleu nuit dessous (lisible sur la neige)
const WIDTH := 4.0                        # px à l'écran (taille constante, quel que soit le zoom)

var player = null
var _t := 0.0
var _polys: Array = []      # contours à dessiner (repère du monde)
var _ring = null            # ou un anneau (Vector2 du monde)


func _ready() -> void:
	top_level = true
	z_index = 190
	z_as_relative = false


func _process(delta: float) -> void:
	_t += delta
	_polys.clear()
	_ring = null
	visible = false
	if not Settings.hook_highlight or player == null or not is_instance_valid(player) or not player.visible:
		return
	if player.chain.flying or player.chain.hooked or player._respawning or player.get("sled_ride") != null:
		return
	if get_tree().paused or player.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	var aim: Vector2 = player._get_aim_direction()
	var res: Dictionary = HookAssist.resolve(player, aim if aim != Vector2.ZERO else HookAssist.default_dir(player))
	if not res.ok:
		return
	visible = true
	global_position = Vector2.ZERO
	if res.hold and res.collider != null:
		for c in res.collider.get_children():
			if c is CollisionPolygon2D and not (c as CollisionPolygon2D).polygon.is_empty():
				var pts := PackedVector2Array()
				for v in (c as CollisionPolygon2D).polygon:
					pts.append(c.global_transform * v)
				pts.append(pts[0])
				_polys.append(pts)
			elif c is CollisionShape2D and c.shape is CircleShape2D:
				_ring = [c.global_position, (c.shape as CircleShape2D).radius * c.global_scale.x]
	if _polys.is_empty() and _ring == null:
		_ring = [res.point, 14.0 / _zoom()]
	queue_redraw()


func _zoom() -> float:
	var cam := get_viewport().get_camera_2d()
	return maxf(cam.zoom.x, 0.05) if cam != null else 1.0


func _draw() -> void:
	var z := _zoom()
	var pulse := 0.75 + 0.25 * sin(_t * 5.0)
	var w := WIDTH / z
	for pts in _polys:
		draw_polyline(pts, Color(COL_HALO, 0.5 * pulse), w + 3.0 / z, true)
		draw_polyline(pts, Color(COL, 0.9 * pulse), w, true)
	if _ring != null:
		draw_arc(_ring[0], _ring[1], 0.0, TAU, 32, Color(COL_HALO, 0.5 * pulse), w + 3.0 / z, true)
		draw_arc(_ring[0], _ring[1], 0.0, TAU, 32, Color(COL, 0.9 * pulse), w, true)
