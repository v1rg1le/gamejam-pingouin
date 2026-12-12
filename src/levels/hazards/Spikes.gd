extends Node2D
class_name Spikes
# =============================================================================
#  Spikes.gd — [PICS 2.9] Rangée de pics de glace mortels
# -----------------------------------------------------------------------------
#  Demande de l'équipe (12/12) : « des pics où l'on peut mourir dessus », dans
#  les cavernes et « partout » dans le Sans fin, avec réapparition (comme une
#  chute : une vie perdue en mode Score).
#
#  - Le nœud est posé à la BASE des pics, au milieu de la rangée ; les pics
#    pointent vers le haut (-y local). Pour des pics qui pendent d'un plafond,
#    tourner le nœud de 180° (rotation = PI) ; ils suivent aussi la pente si on
#    les tourne un peu.
#  - Dessin calculé (pas d'image) : glaçons pointus clairs, ombrés à droite,
#    avec un contour sombre pour se voir sur la glace claire comme sur la roche
#    sombre des cavernes.
#  - Zone mortelle (Area2D) un peu plus petite que le dessin (6 px de marge sur
#    les côtés, les 30 % du haut seulement pour les pointes) : on meurt quand
#    on touche vraiment une pointe, pas en frôlant le bord.
#  - Mode enfant : jamais de mort ; Pinpouin est renvoyé en l'air (petit
#    rebond) au lieu de mourir, comme il ne tombe jamais dans ce mode.
# =============================================================================

## Largeur de la rangée (px) : un pic tous les SPIKE_W px.
@export var width: float = 192.0
## Hauteur des pics (px).
@export var spike_h: float = 42.0

const SPIKE_W := 24.0
const OUTLINE := Color("1b2440")
const BODY := Color("e6f3ff")
const SHADE := Color("9cc3e6")
const SHINE := Color("ffffff")
## Rebond du mode enfant (px/s, vers le « haut » des pics).
const KID_BOUNCE := 650.0

var _area: Area2D = null


func _ready() -> void:
	add_to_group("spikes")
	z_index = 5
	_area = Area2D.new()
	_area.collision_layer = 0
	_area.collision_mask = 1           # le pingouin (calque 1, comme les autres zones)
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	# zone : toute la largeur moins 6 px de chaque côté, du pied jusqu'à 70 %
	# de la hauteur (les pointes fines ne tuent pas au moindre pixel)
	rect.size = Vector2(maxf(8.0, width - 12.0), spike_h * 0.7)
	cs.shape = rect
	cs.position = Vector2(0, -spike_h * 0.35)
	_area.add_child(cs)
	add_child(_area)
	_area.body_entered.connect(_on_body_entered)
	queue_redraw()


func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player") or not body.has_method("die"):
		return
	if Settings.kid_mode:
		# mode enfant : on ne meurt pas, on rebondit « hors » des pics
		var up: Vector2 = Vector2.UP.rotated(global_rotation)
		body._velocity = body._velocity.slide(up) + up * KID_BOUNCE
		return
	Sfx.voice("voix_aie")
	body.die()


func _draw() -> void:
	var n: int = maxi(1, int(round(width / SPIKE_W)))
	var w: float = width / n
	var x0: float = -width * 0.5
	for i in n:
		var a := Vector2(x0 + i * w, 0.0)
		var b := Vector2(x0 + (i + 1) * w, 0.0)
		# petites variations de hauteur (fixes : selon la position du pic)
		var h: float = spike_h * (0.85 + 0.15 * absf(sin(float(i) * 2.3 + 1.0)))
		var tip := Vector2((a.x + b.x) * 0.5, -h)
		draw_colored_polygon(PackedVector2Array([a, b, tip]), BODY)
		# ombre sur la moitié droite
		draw_colored_polygon(PackedVector2Array([Vector2(tip.x, 0.0), b, tip]), SHADE)
		# petit reflet près de la pointe
		draw_line(tip + Vector2(-2, 6), tip + Vector2(-4, 14), SHINE, 2.0)
		draw_polyline(PackedVector2Array([a, tip, b]), OUTLINE, 2.0)
	# socle (trait sombre le long de la base)
	draw_line(Vector2(x0, 1.0), Vector2(-x0, 1.0), OUTLINE, 3.0)
