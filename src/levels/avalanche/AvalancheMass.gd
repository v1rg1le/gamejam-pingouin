extends Node2D
# =============================================================================
#  [AVALANCHE 2.39] La masse de neige de l'avalanche (dessinée par programme)
# -----------------------------------------------------------------------------
#  Même dessin que la maquette vidéo validée (19/12) : un gros corps de neige
#  qui suit le relief derrière son front, un « rouleau » de boules de neige qui
#  tournent au front et de la poudre projetée devant. Placée DERRIÈRE le terrain
#  (z_index négatif) : la piste du devant cache le bas de la masse, on la voit
#  déborder au-dessus des pentes. Lorem pourra la redessiner (pixel art) : tout
#  le dessin est dans _draw().
#  La hauteur du sol vient du générateur du Sans fin (surface des îles, et
#  ligne droite au-dessus des trous).
# =============================================================================

const BACK := 9000.0          # px de neige dessinés derrière le front
const STEPS := 70             # précision du contour
const H_FRONT := 430.0        # hauteur au front (px au-dessus du sol)
const H_BACK := 620.0         # hauteur loin derrière
const FLOOR_DEPTH := 30.0     # px sous la surface (la couche de neige du sol cache ce bord)
const COL_BODY := Color(0.93, 0.96, 1.0)
const COL_SHADE := Color(0.80, 0.87, 0.97)
const COL_PUFF := Color(0.97, 0.98, 1.0)
const COL_PUFF2 := Color(0.86, 0.91, 0.99)

var mode = null               # AvalancheMode (front_x, _gen)
var _tt := 0.0


func _ready() -> void:
	z_index = -10             # derrière le terrain et les Pinpouin


func _process(delta: float) -> void:
	_tt += delta
	queue_redraw()


## Petit hasard fixe (même valeur pour le même i), pour les boules et la poudre.
func _hash(i: int) -> float:
	var h := sin(float(i) * 12.9898) * 43758.5453
	return h - floor(h)


## Hauteur du sol à l'abscisse x (surface de l'île ; au-dessus d'un trou, une
## ligne droite entre le bord de l'île et l'île suivante).
func ground_y(x: float) -> float:
	var g = mode._gen if mode != null else null
	if g == null or g.chunks.is_empty():
		return 0.0
	var c = g.chunk_at(x)
	if c == null:
		return 0.0
	if x <= c.island_start.x:
		return g.surface_y(c, c.island_start.x)
	if x <= c.island_end.x:
		return g.surface_y(c, x)
	var u := clampf((x - c.island_end.x) / maxf(1.0, c.gap_end - c.island_end.x), 0.0, 1.0)
	return lerpf(c.island_end.y, c.landing_y, u)


func _draw() -> void:
	if mode == null:
		return
	var fx: float = mode.front_x
	var top := PackedVector2Array()
	var shade := PackedVector2Array()
	var floor_pts := PackedVector2Array()     # le dessous : juste sous la surface
	for i in STEPS + 1:
		var k := float(i) / STEPS                 # 0 loin derrière, 1 au front
		var x := fx - BACK + BACK * k
		var g := ground_y(x)
		var h := lerpf(H_BACK, H_FRONT, k) + 40.0 * sin(x * 0.004 + _tt * 1.3)
		top.append(Vector2(x, g - h))
		shade.append(Vector2(x, g - h * 0.45 + 40.0 * sin(x * 0.006 - _tt)))
		floor_pts.append(Vector2(x, g + FLOOR_DEPTH))
	var gf := ground_y(fx)
	# La glace des îles est un peu transparente : la neige ne descend pas plus
	# bas que la surface (sinon on la verrait à travers la glace)
	var body := top.duplicate()
	body.append(Vector2(fx + 120.0, gf + FLOOR_DEPTH))
	for i in range(floor_pts.size() - 1, -1, -1):
		body.append(floor_pts[i])
	draw_colored_polygon(body, COL_BODY)
	var sb := shade.duplicate()
	sb.append(Vector2(fx + 60.0, gf + FLOOR_DEPTH))
	for i in range(floor_pts.size() - 1, -1, -1):
		sb.append(floor_pts[i])
	draw_colored_polygon(sb, COL_SHADE)
	# le rouleau : des boules qui tournent au front
	for i in 26:
		var r := 80.0 + 120.0 * _hash(i)
		var a := _tt * (1.5 + _hash(i + 50)) + _hash(i + 9) * TAU
		var px := fx - 60.0 - 600.0 * _hash(i + 3) + cos(a) * 40.0
		var py := gf - 60.0 - 380.0 * _hash(i + 7) + sin(a) * 30.0
		draw_circle(Vector2(px, py), r, COL_PUFF if i % 3 else COL_PUFF2)
	# la poudre projetée devant
	for i in 60:
		var life := fmod(_tt * (0.7 + _hash(i + 100)) + _hash(i), 1.0)
		var px := fx + 30.0 + 600.0 * life * (0.4 + _hash(i + 200))
		var py := gf - 40.0 - 420.0 * _hash(i + 300) - 200.0 * sin(life * PI)
		draw_circle(Vector2(px, py), 12.0 + 26.0 * _hash(i + 400), Color(1, 1, 1, 0.85 * (1.0 - life)))
