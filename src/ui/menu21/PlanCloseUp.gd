extends SubViewport
class_name PlanCloseUp
# =============================================================================
#  [VIGNETTES 2.17] Gros plan d'un niveau qui défile, au survol d'une carte
# -----------------------------------------------------------------------------
#  Demande de l'équipe (13/12) : sur les cartes de niveau, montrer le PROFIL
#  COMPLET du niveau (image fixe), puis, quand on passe dessus (souris ou
#  focus clavier/manette), « fondu sur le gros plan, qui défile peu à peu et
#  boucle si on arrive à la fin ».
#
#  Ce nœud est une petite fenêtre de rendu (SubViewport) créée par LevelCard
#  au survol et détruite quand on s'en va. Sa texture est affichée par un
#  2e TextureRect de la carte, avec le même shader (coins arrondis, dégradé
#  sous le nom) : le fondu se fait sur ce TextureRect.
#
#  D'où viennent les données ? res://sprites/ui/vignettes/plans/<Niveau>.json,
#  fabriqué hors du jeu (outil plans_export.py) à partir de la vraie
#  géométrie du niveau :
#   - solids / lines : contours simplifiés du terrain (unités du jeu) ;
#   - holds / boosts / start / fin : prises (poissons, œufs), boosts, drapeaux ;
#   - path (+ path_dt) : le TRAJET RÉEL de Pinpouin joué par le pilote
#     automatique du mode enfant (un point toutes les path_dt secondes). Le
#     gros plan suit ce trajet au ralenti, avec un petit Pinpouin dessiné ;
#   - sinon track : une piste « sol » en x (niveaux sans trajet enregistré).
#  Le style reprend le brouillon C validé (fond nuit, glace claire, prises
#  orange, boosts jaunes), sans l'arrière-plan détaillé du jeu.
#
#  Performances : le terrain est dessiné UNE fois (en coordonnées du monde)
#  par un Node2D ; seule la Camera2D bouge ensuite. Les triangulations sont
#  gardées en cache par niveau (static) : repasser sur une carte est gratuit.
# =============================================================================

const PLAN_DIR := "res://sprites/ui/vignettes/plans/"
const VIEW_H_UNITS := 4000.0     # hauteur de monde visible dans la carte (≈ 1,5 écran de jeu)
const PLAY_SPEED := 0.5          # trajet rejoué à mi-vitesse (« peu à peu »)
const TRACK_SPEED := 700.0       # unités/s quand il n'y a qu'une piste
const LOOP_FADE := 0.3           # s : fondu au noir pour reboucler au début
const COL_ICE := Color(0.91, 0.96, 1.0)
const COL_EDGE := Color(0.50, 0.72, 0.93)
const COL_HOLD := Color(1.0, 0.62, 0.2)
const COL_EGG := Color(0.95, 0.95, 1.0)
const COL_BOOST := Color(1.0, 0.85, 0.1)
const COL_SKY_TOP := Color(0.10, 0.14, 0.27)
const COL_SKY_BOTTOM := Color(0.20, 0.28, 0.46)

static var _cache := {}          # niveau -> données lues + triangulées

var level := ""                  # clé du niveau (ex. "LevelRandomGap")
var _d := {}                     # données du niveau (voir _load)
var _cam: Camera2D
var _world: Node2D               # terrain (dessiné une fois)
var _penguin: Node2D             # petit Pinpouin qui suit le trajet
var _sky: ColorRect              # fond nuit (dans un CanvasLayer derrière tout)
var _black: ColorRect            # voile noir du rebouclage
var _t := 0.0                    # temps de lecture (s de jeu)
var _loop_fade := 0.0            # > 0 : fondu de rebouclage en cours (voir _process)
var _zoom := 0.1


## Y a-t-il un gros plan pour ce niveau ?
static func has_plan(key: String) -> bool:
	return key != "" and FileAccess.file_exists(PLAN_DIR + key + ".json")


## À appeler juste après new() : niveau + taille de la carte en pixels.
func setup(key: String, px_size: Vector2i) -> void:
	level = key
	size = Vector2i(maxi(px_size.x, 16), maxi(px_size.y, 16))
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	transparent_bg = false
	disable_3d = true
	canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	msaa_2d = Viewport.MSAA_2X     # traits lisses (le terrain n'est pas du pixel-art ici)
	_d = _load(key)
	_zoom = float(size.y) / VIEW_H_UNITS
	# fond nuit fixe (CanvasLayer -1 : ne bouge pas avec la caméra)
	var back := CanvasLayer.new()
	back.layer = -1
	add_child(back)
	_sky = ColorRect.new()
	_sky.size = Vector2(size)
	_sky.draw.connect(_draw_sky)
	back.add_child(_sky)
	# terrain + prises (coordonnées du monde)
	_world = Node2D.new()
	_world.draw.connect(_draw_world)
	add_child(_world)
	_penguin = Node2D.new()
	_penguin.draw.connect(_draw_penguin)
	add_child(_penguin)
	_cam = Camera2D.new()
	_cam.zoom = Vector2(_zoom, _zoom)
	add_child(_cam)
	_cam.make_current()
	# voile noir du rebouclage (par-dessus tout)
	var front := CanvasLayer.new()
	front.layer = 1
	add_child(front)
	_black = ColorRect.new()
	_black.size = Vector2(size)
	_black.color = Color(0.03, 0.04, 0.08, 0.0)
	front.add_child(_black)
	_t = 0.0
	_place(0.0)
	_cam.reset_smoothing()


## Lit le .json du niveau (une seule fois, gardé en cache) et prépare les
## polygones (PackedVector2Array) + leurs triangles.
static func _load(key: String) -> Dictionary:
	if _cache.has(key):
		return _cache[key]
	var out := {"solids": [], "lines": [], "holds": [], "boosts": [], "path": PackedVector2Array(),
		"path_dt": 0.133, "track": PackedVector2Array(), "start": null, "fin": null}
	var f := FileAccess.open(PLAN_DIR + key + ".json", FileAccess.READ)
	if f == null:
		_cache[key] = out
		return out
	var j = JSON.parse_string(f.get_as_text())
	if typeof(j) != TYPE_DICTIONARY:
		_cache[key] = out
		return out
	for flat in j.get("solids", []):
		var poly := _pts(flat)
		# triangulation une fois pour toutes ; si elle échoue (contour qui se
		# recoupe après simplification), on dessinera seulement le contour
		var tri := Geometry2D.triangulate_polygon(poly)
		out.solids.append({"poly": poly, "tri": tri})
	for flat in j.get("lines", []):
		out.lines.append(_pts(flat))
	out.holds = j.get("holds", [])
	out.boosts = j.get("boosts", [])
	if j.get("start") != null:
		out.start = Vector2(j.start[0], j.start[1])
	if j.get("fin") != null:
		out.fin = Vector2(j.fin[0], j.fin[1])
	out.path = _pts(j.get("path", []))
	out.path_dt = float(j.get("path_dt", 0.133))
	out.track = _pts(j.get("track", []))
	_cache[key] = out
	return out


## [x0, y0, x1, y1, ...] -> PackedVector2Array
static func _pts(flat) -> PackedVector2Array:
	var a := PackedVector2Array()
	var i := 0
	while i + 1 < flat.size():
		a.append(Vector2(flat[i], flat[i + 1]))
		i += 2
	return a


func _process(delta: float) -> void:
	if _d.is_empty():
		return
	# Rebouclage en 3 temps : on assombrit (voile noir 0 -> 1), on revient au
	# début du trajet, puis on éclaircit (1 -> 0). _loop_fade compte de
	# 2*LOOP_FADE à 0 : la 1re moitié assombrit, la 2de éclaircit.
	if _loop_fade > 0.0:
		var before := _loop_fade
		_loop_fade = maxf(_loop_fade - delta, 0.0)
		if before > LOOP_FADE and _loop_fade <= LOOP_FADE:
			_t = 0.0                 # milieu du fondu (écran noir) : retour au début
			_place(0.0)
		_black.color.a = 1.0 - absf(_loop_fade - LOOP_FADE) / LOOP_FADE
		if _loop_fade > LOOP_FADE:
			return                   # pendant l'assombrissement, l'image reste figée
	_t += delta
	if _place(_t) and _loop_fade <= 0.0:
		_loop_fade = 2.0 * LOOP_FADE     # bout du trajet atteint : on reboucle


## Place la caméra (et Pinpouin) au temps t. Renvoie true si on est au bout.
func _place(t: float) -> bool:
	var path: PackedVector2Array = _d.path
	var view_w := float(size.x) / _zoom
	if path.size() >= 2:
		var f := t * PLAY_SPEED / float(_d.path_dt)
		var i := int(f)
		if i >= path.size() - 1:
			return true
		var p := path[i].lerp(path[i + 1], f - i)
		var v := path[mini(i + 3, path.size() - 1)] - path[maxi(i - 2, 0)]
		_penguin.position = p
		_penguin.rotation = clampf(atan2(v.y, absf(v.x) + 1.0), -0.7, 0.7) * signf(v.x if v.x != 0.0 else 1.0)
		_penguin.scale = Vector2(-1 if v.x < -20.0 else 1, 1) / _zoom
		# caméra : Pinpouin au tiers gauche (on voit ce qui arrive), lissée en
		# hauteur pour ne pas sautiller à chaque bosse
		var target := p + Vector2(view_w * 0.16 * (-1.0 if v.x < -20.0 else 1.0), -VIEW_H_UNITS * 0.06)
		_cam.position = target if t == 0.0 else _cam.position.lerp(target, 0.08)
		return false
	var track: PackedVector2Array = _d.track
	_penguin.visible = false
	if track.size() >= 2:
		var x := track[0].x + t * TRACK_SPEED
		if x >= track[track.size() - 1].x:
			return true
		var j := 0
		while j < track.size() - 2 and track[j + 1].x < x:
			j += 1
		var y := lerpf(track[j].y, track[j + 1].y, clampf((x - track[j].x) / maxf(track[j + 1].x - track[j].x, 1.0), 0.0, 1.0))
		var target := Vector2(x + view_w * 0.3, y)
		_cam.position = target if t == 0.0 else _cam.position.lerp(target, 0.08)
		return false
	if _d.start != null:
		_cam.position = _d.start
	return false


## Fond nuit en dégradé + une silhouette de montagnes très simple (un seul
## plan, volontairement discret : le terrain doit ressortir)
func _draw_sky() -> void:
	var w := float(size.x)
	var h := float(size.y)
	_sky.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([COL_SKY_TOP, COL_SKY_TOP, COL_SKY_BOTTOM, COL_SKY_BOTTOM]))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(level)
	var hills := PackedVector2Array([Vector2(0, h)])
	for i in 9:
		hills.append(Vector2(i * w / 8.0 + rng.randf_range(-20, 20), h * rng.randf_range(0.35, 0.6)))
	hills.append(Vector2(w, h))
	_sky.draw_colored_polygon(hills, Color(1, 1, 1, 0.06))


## Terrain (dessiné une fois, coordonnées du monde ; épaisseurs ÷ zoom pour
## qu'elles fassent toujours ~3 px à l'écran)
func _draw_world() -> void:
	var lw := 3.0 / _zoom
	for s in _d.solids:
		var poly: PackedVector2Array = s.poly
		var tri: PackedInt32Array = s.tri
		if tri.size() >= 3:
			_world.draw_polygon(poly, PackedColorArray([COL_ICE]), PackedVector2Array(), null)
		var closed := poly.duplicate()
		closed.append(poly[0])
		_world.draw_polyline(closed, COL_EDGE, lw, true)
	for l in _d.lines:
		_world.draw_polyline(l, COL_EDGE, lw, true)
	for h in _d.holds:
		_world.draw_circle(Vector2(h[0], h[1]), 7.0 / _zoom, COL_EGG if int(h[2]) == 1 else COL_HOLD)
	var b := 7.0 / _zoom
	for bo in _d.boosts:
		var c := Vector2(bo[0], bo[1])
		_world.draw_colored_polygon(PackedVector2Array([c + Vector2(-b, -2 * b), c + Vector2(b, -b), c + Vector2(-b, 0)]), COL_BOOST)
	if _d.start != null:
		_flag(_d.start, false)
	if _d.fin != null:
		_flag(_d.fin, true)


## Petit drapeau (vert au départ, damier à l'arrivée), taille écran constante
func _flag(p: Vector2, chk: bool) -> void:
	var s := 1.6 / _zoom
	_world.draw_line(p, p + Vector2(0, -26 * s), Color.WHITE, 2.0 * s)
	if chk:
		for i in 4:
			for j in 3:
				_world.draw_rect(Rect2(p + Vector2(i * 5, -26 + j * 5) * s, Vector2(5, 5) * s),
					Color(0.1, 0.1, 0.1) if (i + j) % 2 else Color.WHITE)
	else:
		_world.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -26) * s, p + Vector2(16, -21) * s, p + Vector2(0, -16) * s]), Color(0.35, 0.85, 0.45))


## Pinpouin simplifié (comme sur les plans) : corps, ventre, bec, bandeau ninja.
## Dessiné en px écran (le nœud est mis à l'échelle 1/zoom dans _place).
func _draw_penguin() -> void:
	var c := _penguin
	c.draw_set_transform(Vector2(0, -12), 0.0, Vector2(1.0, 1.25))
	c.draw_circle(Vector2.ZERO, 11.0, Color(0.08, 0.09, 0.14))
	c.draw_set_transform(Vector2(3, -10), 0.0, Vector2(1.0, 1.3))
	c.draw_circle(Vector2.ZERO, 7.0, Color(0.97, 0.97, 1.0))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	c.draw_colored_polygon(PackedVector2Array([Vector2(9, -22), Vector2(17, -20), Vector2(9, -18)]), Color(1, 0.62, 0.15))
	c.draw_rect(Rect2(-11, -27, 20, 4), Color(0.85, 0.15, 0.2))
