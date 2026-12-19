extends Node2D
class_name PisteDojo
# =============================================================================
#  [DOJO 2.30] CEINTURES VERTE, BLEUE et NOIRE : une piste posée au fur et à
#  mesure, en ZONES (plat, bosses, partie dure), avec le Maître
# -----------------------------------------------------------------------------
#  Plan « 11b-ceintures-verte-bleue-noire-bosses-lisses » (19/12). Retour de
#  l'équipe sur le plan 11 : « dans les bosses, des bosses plus lisses, sans
#  inflexion néfaste au glissement ; de même pour la partie dure, juste des
#  bosses plus compliquées à prendre ». Puis : « je te laisse faire les autres
#  ceintures maintenant ».
#
#  Structure de chaque ceinture (choix de l'équipe) :
#    1. du PLAT pour s'entraîner, avec des flèches de boost de temps en temps
#       (sauf la noire : le Beak ride donne lui-même la vitesse) ;
#    2. des BOSSES (lisses) ;
#    3. une PARTIE DURE : des bosses plus compliquées (hautes, basses, doubles,
#       dos plus raides), toujours lisses ;
#    puis une ÉPREUVE sans aide.
#      VERTE  (Feet ride · Beak)   : 6 poses en alternant FEET RIDE / BEAK, sans chute ;
#      BLEUE  (Back foot)          : 3 s de BACK FOOT dans la partie dure ;
#      NOIRE  (Beak ride · Plongeon): battre le fantôme du Maître sur la partie dure.
#
#  LA PISTE
#  Elle est posée devant Pinpouin, zone par zone (comme le tuto depuis la
#  2.10 : jamais de retour en arrière). La zone suivante dépend de là où l'on
#  en est : atelier pas encore réussi = encore une zone du même genre ; atelier
#  réussi = la zone de l'atelier suivant ; épreuve = zones de l'épreuve ;
#  ceinture obtenue = la zone de SORTIE (l'arrivée avec son halo jaune, qui
#  ramène à l'écran du dojo ; avant la ceinture, on ne part que par le menu).
#
#  BOSSES LISSES : chaque bosse est une courbe en cosinus, y = A·(1 − cos)/2,
#  posée sur une ligne qui descend doucement (BASE_SLOPE) : la pente est la
#  même au début et à la fin de chaque bosse et de chaque zone (pas de coin
#  nulle part, ni dans les creux ni aux raccords). Pente d'une bosse au plus :
#  π·A/L (23° pour les bosses, 35° au plus dans la partie dure). Points tous
#  les 10 px : moins de 1° d'un segment au suivant (comme les sols lissés de
#  la 1.71). Aucun nouvel asset : glace et neige de la piste (comme sol.tscn).
#
#  La ceinture jouée est dans la variable statique `belt`, réglée par l'écran
#  du dojo AVANT de charger la scène (comme HalfPipeDojo.belt).
# =============================================================================

## Ceinture jouée : "verte", "bleue" ou "noire".
static var belt := "verte"

const UNIT := 64.0
const POINT_STEP := 10.0          ## px entre deux points du sol
const BASE_SLOPE := 0.03          ## la piste descend de 3 px tous les 100 px (on ne s'arrête jamais ; 5 % en 2.30 : bien trop vite au bot, ~2 600 px/s)
const GROUND_DEPTH := 900.0       ## épaisseur de glace sous le point le plus bas d'une zone
const AHEAD := 6000.0             ## on pose la zone suivante quand le bout de la piste est à moins de AHEAD px
const ICE_COLOR := Color(0.694118, 0.862745, 0.956863, 1)   # même bleu que sol.tscn
const BOOST_SCENE := preload("res://src/levels/boost/BoostArea.tscn")
const FINISH_GATE_RES := preload("res://src/levels/FinishGate.tscn")
const EXIT_SCENE := "res://src/screens/LevelSelectionScreen.tscn"
const NNBSP := "\u202f"           ## espace fine insécable (charte d'écriture 2.20)

## Bosses de chaque genre de zone : [longueur L, hauteur A] (px), dans l'ordre.
## Les bosses : 4 bosses de 900 × 120 (pente au plus 23°).
## La partie dure dépend de la ceinture (pente au plus ~35°).
const BUMPS := {
	"bosses": [[900.0, 120.0], [900.0, 120.0], [900.0, 120.0], [900.0, 120.0]],
	"dur_verte": [[1100.0, 200.0], [700.0, 90.0], [1400.0, 300.0], [600.0, 70.0], [600.0, 70.0], [1600.0, 320.0]],
	"dur_bleue": [[700.0, 110.0], [550.0, 80.0], [900.0, 170.0], [500.0, 60.0], [500.0, 60.0], [500.0, 60.0],
		[1200.0, 200.0], [1500.0, 130.0]],
	"dur_noire": [[1600.0, 320.0], [1300.0, 220.0], [2400.0, 420.0]],
	"course": [[1600.0, 320.0], [1300.0, 220.0], [2400.0, 420.0], [1600.0, 300.0]],
}
const LEAD := 400.0               ## plat (sur la pente de base) au début de chaque zone à bosses
const TAIL := 400.0               ## … et à la fin
const FLAT_LEN := 3600.0          ## longueur d'une zone de plat
const FLAT_BOOSTS := [900.0, 2400.0]   ## flèches de boost sur le plat (x dans la zone)
const COURSE_LEAD := 700.0        ## noire, épreuve : plat avant la ligne de départ
const SORTIE_LEN := 3000.0        ## zone de sortie (l'arrivée aux 50 %)

## Ateliers de chaque ceinture (même principe que HalfPipeDojo.STEPS) :
##   key   : ce qu'il faut réussir (voir _check_success_*) ;
##   zone  : genre de zone posé tant que l'atelier n'est pas réussi ;
##   need  : nombre de réussites ; help : "full" (ralenti + touche) / "text" ;
##   prompts : invites, dans l'ordre, rejouées à chaque saut (voir _moment).
# [TEXTES 2.31] Réécriture des textes du tuto et du dojo (demande de l'équipe,
# 19/12 : « retravaille les textes des tuto comme un vrai pro », « Pompe ne doit
# pas être dit, juste Pump ; s'il y a des mots anglais, on les utilise pour une
# figure ou le Pump »). Règles suivies (charte d'écriture du 18/12) : phrases
# courtes et simples, tutoiement, consignes à l'impératif, l'aide dit QUOI
# FAIRE (pas ce qui a raté), « ! » seulement pour un moment court, espace fine
# insécable avant ! ? : ; (typographie française). Le seul anglais restant :
# PUMP et les noms de figures (FEET RIDE, BACK FOOT, BEAK, COMBO…) ; « GO ! »
# devient « À toi ! », « C'est parti ! » ou « Partez ! ». Le relâchement du
# PUMP se dit « Relâche ! » ; « Lâche ! » reste pour le grappin.
# Ce qui a changé dans ce fichier (avant → après) :
#   « "after": "Petits coups" »
#     → « "after": "Par petites touches" »
#   « stage.big("GO" + NNBSP + "!", "", 0.9, TutoStage.GREEN) »
#     → « stage.big("Partez" + NNBSP + "!", "", 0.9, TutoStage.GREEN) »
const STEPS := {
	"verte": [
		{"key": "feet", "title": "FEET RIDE", "zone": "plat", "need": 1, "help": "full",
			"prompts": [{"when": "jump_flat", "action": "jump", "text": "Saute !"},
				{"when": "land_soon", "action": "rotate_trigo", "text": "Bec en l'air", "hold": true}]},
		{"key": "beak", "title": "BEAK", "zone": "plat", "need": 1, "help": "full",
			"prompts": [{"when": "jump_flat", "action": "jump", "text": "Saute !"},
				{"when": "land_soon", "action": "rotate_horaire", "text": "Bec en avant", "hold": true}]},
		{"key": "slope_land", "title": "SUR LES BOSSES", "zone": "bosses", "need": 2, "help": "text",
			"prompts": [{"when": "land_soon", "action": "rotate_trigo", "text": "Bec en l'air", "hold": true}]},
		{"key": "zones", "title": "LES COULEURS", "zone": "dur_verte", "need": 2, "help": "full",
			"prompts": [{"when": "land_zone", "action": "", "text": ""}]},
	],
	"bleue": [
		{"key": "bf", "secs": 1.0, "title": "BACK FOOT 1 s", "zone": "plat", "need": 1, "help": "full",
			"prompts": [{"when": "jump_flat", "action": "jump", "text": "Saute !"},
				{"when": "land_soon", "action": "rotate_trigo", "text": "Bec en l'air", "hold": true},
				{"when": "on_feet", "action": "rotate_trigo", "text": "Penche", "after": "Par petites touches"}]},
		{"key": "bf", "secs": 2.0, "title": "BACK FOOT 2 s", "zone": "plat", "need": 1, "help": "text",
			"prompts": [{"when": "jump_flat", "action": "jump", "text": "Saute !"},
				{"when": "on_feet", "action": "rotate_trigo", "text": "Penche"}]},
		{"key": "bf", "secs": 1.0, "in_zone": "bosses", "title": "SUR LES BOSSES", "zone": "bosses", "need": 1, "help": "text",
			"prompts": [{"when": "on_feet", "action": "rotate_trigo", "text": "Penche"}]},
		{"key": "bf", "secs": 1.5, "in_zone": "dur_bleue", "title": "BOSSES DURES", "zone": "dur_bleue", "need": 1, "help": "full",
			"prompts": [{"when": "on_feet", "action": "rotate_trigo", "text": "Penche", "after": "Par petites touches"}]},
	],
	"noire": [
		{"key": "beakride", "secs": 1.5, "title": "BEAK RIDE", "zone": "plat", "need": 1, "help": "full",
			"prompts": [{"when": "jump_flat", "action": "jump", "text": "Saute !"},
				{"when": "land_soon", "action": "rotate_horaire", "text": "Bec en avant", "hold": true}]},
		{"key": "dive", "title": "PLONGEON", "zone": "bosses", "need": 2, "help": "full",
			"prompts": [{"when": "dive", "action": "pump", "text": "Plonge !", "hold": true}]},
		{"key": "dive_ride", "title": "GRANDES BOSSES", "zone": "dur_noire", "need": 1, "help": "text",
			"prompts": [{"when": "dive", "action": "pump", "text": "Plonge !", "hold": true},
				{"when": "land_soon", "action": "rotate_horaire", "text": "Bec en avant", "hold": true}]},
	],
}

## Épreuves (sans aide, sans chrono : on recommence autant qu'on veut).
const TRIALS := {
	"verte": {"zone": "dur_verte", "need": 6, "goal": "ALTERNE", "text": "6 poses en alternant FEET RIDE et BEAK"},
	"bleue": {"zone": "dur_bleue", "need": 1, "goal": "BACK FOOT 3 s", "secs": 3.0, "text": "3 s de BACK FOOT dans les bosses dures"},
	"noire": {"zone": "course", "need": 1, "goal": "LE MAÎTRE", "text": "bats le fantôme du Maître"},
}

const HELP_AFTER_FAILS := 3       ## ratés dans un atelier « texte seul » avant le ralenti + geste dessiné
const NEXT_STEP_DELAY := 1.2      ## s entre la réussite d'un atelier et le suivant
const WELCOME_TIME := 2.4
const FEET_MIN_AIR := 0.3         ## s en l'air au moins pour compter une pose (pas un simple rebond)
const SLOPE_LAND_DEG := 4.0       ## « posé dans une descente » : pente d'au moins 4° vers le bas (8° : trop rare au bot)
const DIVE_MIN_PUMP := 0.15       ## s de PUMP en l'air (en redescendant) pour compter un plongeon
const DIVE_RIDE_WINDOW := 3.0     ## s après un plongeon pour finir un Beak ride (GRANDES BOSSES)
const LAND_SOON_TIME := 0.6       ## s avant le sol : invite « Bec en l'air / en avant »
const JUMP_COOLDOWN := 1.6        ## s entre deux invites « Saute ! » sur le plat

## [DOJO 2.30] fantôme du Maître (ceinture noire) : course enregistrée au bot
## (maitre_noire.json, positions relatives à la ligne de départ, 15 par
## seconde), rejouée un peu plus lentement (GHOST_SLOW) pour qu'un bon joueur
## puisse le battre. Sans enregistrement : temps de secours GHOST_FALLBACK_TIME.
const GHOST_FILE := "res://src/levels/tutorial/maitre_noire.json"
const GHOST_SLOW := 1.15          ## (le Maître est rejoué 15 % moins vite que le bot)
## Vitesse au départ de la course (px/s) : plus vite, Pinpouin est ramené à
## cette vitesse en passant la ligne (le Maître est parti à la même vitesse) ;
## sinon la course se jouerait sur l'élan d'avant la ligne, pas sur le plongeon
## et le Beak ride.
const RACE_START_SPEED := 1300.0
const GHOST_FALLBACK_TIME := 9.0

var bubble: MasterBubble
var counter: SuccessCounter
var prompt: ActionPrompt
var stage: TutoStage

var zones: Array = []             # [{type, x0, x1, pts (PackedVector2Array, monde), color_zones, start_x, finish_x}]
var _tail := Vector2.ZERO         # bout de la piste (x, y)
var _player = null
var _trick = null
var _steps: Array = []
var _index := -1                  # atelier en cours (-1 accueil ; _steps.size() = épreuve)
var _count := 0
var _fails := 0
var _prompt_i := 0
var _air_t := 0.0
var _ground_t := 0.0
var _jump_cd := 0.0
var _air_pump_t := 0.0            # s de PUMP tenu en redescendant pendant ce saut (plongeon)
var _last_dive_t := -100.0        # moment du dernier plongeon réussi (GRANDES BOSSES)
var _time := 0.0
var _next_t := -1.0
var _welcome_t := 0.0
var _trial_on := false
var _trial_count := 0
var _last_pose := ""              # verte, épreuve : dernière pose comptée ("feet" / "nose")
var _belt_done := false
var _sortie_built := false
var _gate_x := INF
var _gate_y := 0.0
var _prev_x := 0.0
var _leaving := false
var _gauge: Node2D = null          # bleue : jauge d'équilibre pendant les ateliers
# fantôme (noire)
var _ghost_data: Array = []
var _ghost_node: AnimatedSprite2D = null
var _race_zone = null             # zone « course » en cours
var _race_t := -1.0               # s depuis la ligne de départ (-1 : pas en course)
var _ghost_done := false
var _master_clone: MasterClone = null   ## [MAÎTRE 2.38] le Maître dans le niveau derrière
var _master_tried := false
var _race_end_shown := false


func _ready() -> void:
	add_to_group("dojo_piste")   # (bots hors projet)
	if not STEPS.has(belt):
		belt = "verte"
	_steps = STEPS[belt]
	# départ : un plat de 1 400 px et un mur invisible derrière Pinpouin
	_add_wall(Vector2(-40, -1500), Vector2(80, 3000))
	_build_zone("depart")
	_build_zone("plat" if belt != "noire" else "plat")
	if NetSession.in_race:
		return   # (pas de Maître en course réseau)
	bubble = MasterBubble.new()
	add_child(bubble)
	bubble.set_minimal(true)
	bubble.set_skip_visible(false)
	counter = SuccessCounter.new()
	add_child(counter)
	prompt = ActionPrompt.new()
	add_child(prompt)
	prompt.done.connect(_on_prompt_done)
	stage = TutoStage.new()
	add_child(stage)
	_load_ghost()


# =============================================================================
#  LA PISTE
# =============================================================================
## Pose une zone au bout de la piste.
func _build_zone(type: String) -> void:
	var pts := PackedVector2Array()
	var x0: float = _tail.x
	var y0: float = _tail.y
	var z := {"type": type, "x0": x0, "color_zones": [], "start_x": INF, "finish_x": INF, "crests": []}
	var x := x0
	var bumps: Array = []
	var lead := LEAD
	var tail := TAIL
	match type:
		"depart":
			lead = 1400.0
			tail = 0.0
		"plat":
			lead = FLAT_LEN
			tail = 0.0
		"sortie":
			lead = SORTIE_LEN
			tail = 0.0
		"course":
			lead = COURSE_LEAD
			bumps = BUMPS["course"]
		_:
			bumps = BUMPS.get(type, [])
	# plat du début (sur la pente de base)
	x = _add_line(pts, x, x0, y0, lead)
	if type == "course":
		z.start_x = x
	# les bosses : y = base − A·(1 − cos(2π·u)) / 2, u de 0 à 1 sur la longueur L
	var n := 0
	for b in bumps:
		var L: float = float(b[0])
		var A: float = float(b[1])
		var bx0 := x
		var k := 1
		var steps := int(ceil(L / POINT_STEP))
		while k <= steps:
			var u := float(k) / float(steps)
			var px := bx0 + u * L
			pts.append(Vector2(px, _base_y(x0, y0, px) - A * (1.0 - cos(TAU * u)) * 0.5))
			k += 1
		z.crests.append(bx0 + 0.5 * L)
		# verte, partie dure : zone de pose colorée sur le DOS de la bosse
		# (de 55 % à 90 % de sa longueur) : vert = FEET RIDE, jaune = BEAK
		if type == "dur_verte":
			z.color_zones.append({"x0": bx0 + 0.55 * L, "x1": bx0 + 0.9 * L, "pose": "feet" if n % 2 == 0 else "nose"})
		x = bx0 + L
		n += 1
	x = _add_line(pts, x, x0, y0, tail)
	if type == "course":
		z.finish_x = x - tail * 0.5
	z.x1 = x
	z.pts = pts
	_tail = pts[pts.size() - 1]
	_make_body(pts)
	# décor de la zone
	if type == "plat" and belt != "noire":
		for bxr in FLAT_BOOSTS:
			_add_boost(x0 + float(bxr))
	if type == "dur_bleue":
		_add_boost(x0 + LEAD + 2650.0)   # un boost au milieu des bosses serrées
	for cz in z.color_zones:
		_add_color_strip(cz)
	if type == "course":
		_add_pole(z.start_x, Color(0.55, 0.94, 0.59), "DÉPART")
		_add_pole(z.finish_x, Color(1.0, 0.85, 0.3), "ARRIVÉE")
	if type == "sortie":
		_add_exit_gate(x0 + SORTIE_LEN * 0.5)
	zones.append(z)
	print("[DOJO PISTE] zone ", type, " de x=%d à %d" % [x0, z.x1])


## Ligne droite sur la pente de base, de x sur `length` px. Renvoie le x de fin.
func _add_line(pts: PackedVector2Array, x: float, x0: float, y0: float, length: float) -> float:
	if pts.is_empty():
		pts.append(Vector2(x, _base_y(x0, y0, x)))
	var steps := int(ceil(length / POINT_STEP))
	for k in range(1, steps + 1):
		var px := x + length * float(k) / float(steps)
		pts.append(Vector2(px, _base_y(x0, y0, px)))
	return x + length


func _base_y(x0: float, y0: float, x: float) -> float:
	return y0 + BASE_SLOPE * (x - x0)


## Corps de glace d'une zone : le dessus (pts), puis le fond. Collision en
## segments (contour seul, comme les sols depuis le correctif « vitesse → 0 »).
func _make_body(pts: PackedVector2Array) -> void:
	var bottom := -INF
	for p in pts:
		bottom = maxf(bottom, p.y)
	bottom += GROUND_DEPTH
	var poly := PackedVector2Array(pts)
	poly.append(Vector2(pts[pts.size() - 1].x, bottom))
	poly.append(Vector2(pts[0].x, bottom))
	var body := StaticBody2D.new()
	body.collision_layer = 2   # calque « ground » (comme les sols)
	var col := CollisionPolygon2D.new()
	col.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	col.polygon = poly
	body.add_child(col)
	var fill := Polygon2D.new()
	fill.color = ICE_COLOR
	fill.polygon = poly
	body.add_child(fill)
	# bordure de neige, comme sol.tscn (même texture que les sols du tuto)
	var edge := Line2D.new()
	edge.texture = preload("res://sprites/levels/tiles/tile_ice_up_long1.png")
	edge.texture_mode = Line2D.LINE_TEXTURE_TILE
	edge.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	edge.width = 64.0
	edge.position = Vector2(0, 28)
	edge.points = pts
	body.add_child(edge)
	add_child(body)


func _add_wall(pos: Vector2, size: Vector2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 2
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	body.position = pos + size * 0.5
	body.add_child(shape)
	add_child(body)


func _add_boost(x: float) -> void:
	var ba = BOOST_SCENE.instantiate()
	ba.position = Vector2(x, surface_y(x) - 6.0)
	ba.boost_strength = 0.35
	ba.arrow_scale = 2.0
	ba.in_air = false
	ba.z_index = 5
	add_child(ba)


## Verte : bande colorée posée sur la neige (zone de pose de la partie dure).
func _add_color_strip(cz: Dictionary) -> void:
	# (vu en capture : posée juste sur la neige, la bande se perdait dans la
	# bordure ; elle est maintenant un peu au-dessus, avec un contour sombre)
	var pts := PackedVector2Array()
	var x: float = cz.x0
	while x <= float(cz.x1):
		pts.append(Vector2(x, surface_y(x) - 16.0))
		x += POINT_STEP * 2.0
	for k in 2:
		var line := Line2D.new()
		line.points = pts
		line.width = 28.0 if k == 0 else 18.0
		if k == 0:
			line.default_color = Color(0.04, 0.07, 0.16, 0.85)
		else:
			line.default_color = Color(0.45, 0.95, 0.5) if cz.pose == "feet" else Color(1.0, 0.86, 0.25)
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.z_index = 6 + k
		add_child(line)


## Noire, épreuve : poteau de départ / d'arrivée de la course (polygones, pas d'asset).
func _add_pole(x: float, color: Color, text: String) -> void:
	var y := surface_y(x)
	var pole := Polygon2D.new()
	pole.polygon = PackedVector2Array([Vector2(-6, 0), Vector2(6, 0), Vector2(6, -420), Vector2(-6, -420)])
	pole.color = color
	pole.position = Vector2(x, y)
	pole.z_index = 4
	add_child(pole)
	var flag := Polygon2D.new()
	flag.polygon = PackedVector2Array([Vector2(6, -420), Vector2(120, -380), Vector2(6, -340)])
	flag.color = color
	flag.position = Vector2(x, y)
	flag.z_index = 4
	add_child(flag)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 40)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.16))
	l.add_theme_constant_override("outline_size", 10)
	l.position = Vector2(x - 90, y - 500)
	l.z_index = 30
	add_child(l)


## Hauteur de la piste à l'abscisse x.
func surface_y(x: float) -> float:
	for z in zones:
		if x >= float(z.x0) and x <= float(z.x1):
			return _pts_y(z.pts, x)
	if zones.is_empty():
		return _tail.y
	if x < float(zones[0].x0):
		return float(zones[0].pts[0].y)
	return _tail.y + BASE_SLOPE * (x - _tail.x)


func _pts_y(pts: PackedVector2Array, x: float) -> float:
	var lo := 0
	var hi := pts.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if pts[mid].x <= x:
			lo = mid
		else:
			hi = mid
	var a: Vector2 = pts[lo]
	var b: Vector2 = pts[hi]
	if b.x - a.x < 0.001:
		return a.y
	return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))


## Pente de la piste en x (degrés, + = la piste descend vers la droite).
func slope_deg(x: float) -> float:
	return rad_to_deg(atan((surface_y(x + 15.0) - surface_y(x - 15.0)) / 30.0))


func zone_at(x: float):
	for z in zones:
		if x >= float(z.x0) and x < float(z.x1):
			return z
	return null


func zone_type_at(x: float) -> String:
	var z = zone_at(x)
	return "" if z == null else String(z.type)


## Genre de la prochaine zone à poser.
func _next_zone_type() -> String:
	if _belt_done:
		if not _sortie_built:
			_sortie_built = true
			return "sortie"
		return "plat"
	if _trial_on:
		return String(TRIALS[belt].zone)
	if _index < 0:
		return String(_steps[0].zone)
	if _index >= _steps.size():
		return String(TRIALS[belt].zone)
	# atelier réussi (on attend l'atelier suivant) : la zone de l'atelier suivant
	if _next_t > 0.0:
		return String(_steps[_index + 1].zone) if _index + 1 < _steps.size() else String(TRIALS[belt].zone)
	return String(_steps[_index].zone)


# =============================================================================
#  BOUCLE PRINCIPALE
# =============================================================================
func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
		if counter != null:
			counter.player = _player
			_player.landed.connect(_on_landed)
	# [MAÎTRE 2.38] le Maître montre l'atelier en cours dans le niveau derrière
	# (MasterClone), jamais pendant l'épreuve (course contre le fantôme pour la noire)
	if not _master_tried:
		_master_tried = true
		_master_clone = MasterClone.create(self, _player, belt)
	if _master_clone != null:
		_master_clone.show_key(str(_index) if _index >= 0 and _index < _steps.size() and not _trial_on else "")
	var px: float = _player.global_position.x
	# la piste continue toujours devant Pinpouin
	while _tail.x - px < AHEAD:
		_build_zone(_next_zone_type())
	# limite de « chute infinie » : sous la piste à cet endroit (la piste
	# descend tout le long : la limite calculée au chargement serait trop haut)
	_player.fall_death_y = surface_y(px) + 1400.0
	if counter == null:
		return   # (course réseau : la piste seule)
	if _trick == null and RaceManager.trick_score != null and is_instance_valid(RaceManager.trick_score):
		_trick = RaceManager.trick_score
		_trick.points_banked.connect(_on_banked)
		_trick.points_lost.connect(_on_lost)
	_check_exit(px)
	# le compteur (sous Pinpouin) s'efface pendant une invite (même place que la touche dessinée)
	counter.modulate.a = 0.0 if prompt.is_active() else 1.0
	if prompt.is_frozen():
		return
	_time += delta
	_air_t = 0.0 if _player.is_on_ground else _air_t + delta
	_ground_t = _ground_t + delta if _player.is_on_ground else 0.0
	_jump_cd = maxf(_jump_cd - delta, 0.0)
	# plongeon : PUMP tenu en l'air en redescendant
	if not _player.is_on_ground and _player._velocity.y > 0.0 and Input.is_action_pressed("pump"):
		_air_pump_t += delta
	_update_gauge()
	_check_live_ride()
	if _index < 0:
		_welcome_t += delta
		if _welcome_t >= 0.3 and not has_meta("welcomed"):
			set_meta("welcomed", true)
			stage.big("CEINTURE " + belt.to_upper(), Menu21.dojo_belt_skill(belt), WELCOME_TIME, _belt_color())
		if _welcome_t >= WELCOME_TIME:
			_enter(0)
		return
	if _belt_done:
		return
	if _next_t > 0.0:
		_next_t -= delta
		if _next_t <= 0.0:
			_enter(_index + 1)
		return
	if _trial_on:
		if belt == "noire":
			_update_race(delta, px)
		return
	_update_prompts()


func _belt_color() -> Color:
	for b in Menu21.DOJO_BELTS:
		if b[0] == belt:
			return b[2]
	return Color.WHITE


# =============================================================================
#  ATELIERS
# =============================================================================
func _enter(i: int) -> void:
	prompt.cancel()
	_index = i
	_count = 0
	_fails = 0
	_prompt_i = 0
	if i >= _steps.size():
		_start_trial()
		return
	var s: Dictionary = _steps[i]
	stage.set_tracker(i, _steps.size() + 1, String(s.title), _done_list(i))
	counter.set_goal(String(s.title), int(s.need))
	print("[DOJO PISTE] atelier ", i + 1, " : ", s.title)


func _done_list(i: int) -> Array:
	var out := []
	for k in _steps.size() + 1:
		out.append(k < i)
	return out


func _success() -> void:
	if _index < 0 or _index >= _steps.size() or _next_t > 0.0:
		return
	_count += 1
	counter.set_count(_count)
	var s: Dictionary = _steps[_index]
	if _count >= int(s.need):
		prompt.cancel()
		stage.burst(String(s.title), _player)
		_next_t = NEXT_STEP_DELAY
		print("[DOJO PISTE] atelier réussi : ", s.title)
	else:
		Sfx.play("figure_ok", -4.0)


func _fail(reason: String) -> void:
	if _index < 0 or _index >= _steps.size() or _next_t > 0.0:
		return
	_fails += 1
	counter.flash("Encore" + NNBSP + "!", Color(1.0, 0.6, 0.3))
	print("[DOJO PISTE] raté (", reason, ") n°", _fails)


func _full_help() -> bool:
	return String(_steps[_index].help) == "full" or _fails >= HELP_AFTER_FAILS


func _update_prompts() -> void:
	if _index < 0 or _index >= _steps.size() or _player._respawning:
		return
	var list: Array = _steps[_index].prompts
	if _prompt_i >= list.size() or prompt.is_active():
		return
	var p: Dictionary = list[_prompt_i]
	var action := String(p.action)
	var text := String(p.text)
	if String(p.when) == "land_zone":
		# verte, LES COULEURS : la couleur de la zone où Pinpouin va se poser
		var cz = _landing_color_zone()
		if cz == null:
			return
		action = "rotate_trigo" if cz.pose == "feet" else "rotate_horaire"
		text = "Bec en l'air" if cz.pose == "feet" else "Bec en avant"
	elif not _moment(String(p.when)):
		return
	if not GestureArt.doable(action):
		_prompt_i += 1
		return
	if Input.is_action_pressed(action) and String(p.when) != "on_feet":
		_prompt_i += 1   # il le fait déjà
		return
	var full := _full_help()
	var sustain: bool = String(p.when) in ["land_soon", "land_zone"] and full
	prompt.show_prompt(action, text.replace(" !", NNBSP + "!"), "press", full,
			{"text_only": not full, "sustain": sustain, "hold": bool(p.get("hold", false))})
	if String(p.when) == "jump_flat":
		_jump_cd = JUMP_COOLDOWN


## Le moment d'une invite est-il venu ?
func _moment(when: String) -> bool:
	var ground: bool = _player.is_on_ground
	var vel: Vector2 = _player._velocity
	match when:
		"jump_flat":
			# au sol, sur le plat (ou le départ), lancé, pas juste après un saut
			return ground and _ground_t > 0.5 and _jump_cd <= 0.0 and vel.x > 350.0 \
					and zone_type_at(_player.global_position.x) in ["plat", "depart"]
		"land_soon":
			return not ground and vel.y > 0.0 and _air_t > 0.25 and _time_to_ground() < LAND_SOON_TIME
		"on_feet":
			return ground and _ground_t > 0.2 and _player.landing.ride_pose == "feet" \
					and _player.landing.manual_time <= 0.0
		"dive":
			# en l'air, après le sommet du saut, avec encore de la hauteur
			return not ground and vel.y > 40.0 and _air_t > 0.2 and _time_to_ground() > 0.35
	return false


## Verte : zone colorée où Pinpouin va se poser (trajectoire simple), ou null.
func _landing_color_zone():
	if _player.is_on_ground or _player._velocity.y <= 0.0 or _air_t < 0.25:
		return null
	var t := _time_to_ground()
	if t > LAND_SOON_TIME + 0.2:
		return null
	var lx: float = _player.global_position.x + _player._velocity.x * t
	var z = zone_at(lx)
	if z == null:
		return null
	for cz in z.color_zones:
		if lx >= float(cz.x0) - 60.0 and lx <= float(cz.x1) + 60.0:
			return cz
	return null


func _on_prompt_done() -> void:
	_prompt_i += 1


func _time_to_ground() -> float:
	var p: Vector2 = _player.global_position
	var v: Vector2 = _player._velocity
	var step := 0.03
	for k in range(60):
		v.y += _player.gravity * step
		p += v * step
		if p.y >= surface_y(p.x) - 20.0:
			return k * step
	return 9.0


# =============================================================================
#  CE QUI COMPTE (atterrissages et points encaissés)
# =============================================================================
func _on_landed(style: String) -> void:
	if prompt.is_active():
		prompt.miss()
	_prompt_i = 0
	var px: float = _player.global_position.x
	var air: float = _player.landing._air_time
	var downhill: bool = slope_deg(px) >= SLOPE_LAND_DEG
	var dove: bool = _air_pump_t >= DIVE_MIN_PUMP
	_air_pump_t = 0.0
	if _belt_done or _index < 0:
		return
	if style == "crash":
		if _trial_on and belt == "verte":
			_trial_count = 0
			_last_pose = ""
			counter.set_count(0)
			counter.flash("Encore" + NNBSP + "!", Color(1.0, 0.6, 0.3))
		else:
			_fail("crash")
		return
	# un plongeon réussi : posé dans une descente après avoir plongé
	if dove and downhill:
		_last_dive_t = _time
	if _trial_on:
		if belt == "verte" and style in ["feet", "nose"] and air >= FEET_MIN_AIR:
			if style == _last_pose:
				counter.flash("Alterne" + NNBSP + "!", Color(1.0, 0.85, 0.3))
				return
			_last_pose = style
			_trial_add(1)
		return
	if _index >= _steps.size() or _next_t > 0.0:
		return
	var s: Dictionary = _steps[_index]
	match String(s.key):
		"feet":
			if style == "feet" and air >= FEET_MIN_AIR:
				_success()
			elif air >= FEET_MIN_AIR:
				_fail("pose")
		"beak":
			if style == "nose" and air >= FEET_MIN_AIR:
				_success()
			elif air >= FEET_MIN_AIR:
				_fail("pose")
		"slope_land":
			if style in ["feet", "nose"] and air >= FEET_MIN_AIR and downhill:
				_success()
		"zones":
			if air < FEET_MIN_AIR:
				return
			var z = zone_at(px)
			if z != null:
				for cz in z.color_zones:
					if px >= float(cz.x0) - 60.0 and px <= float(cz.x1) + 60.0:
						if style == cz.pose:
							_success()
						else:
							_fail("couleur")
						return
		"dive":
			if dove and downhill:
				_success()
			elif air > 0.6:
				_fail("dive")
	# la suite de « Bec en avant » : le Beak ride (petit mot qui reste)
	if style == "nose" and String(s.key) in ["beakride", "dive_ride"]:
		prompt.linger("Tiens bon")
	elif style == "feet" and String(s.key) == "bf":
		pass   # (« Penche » arrive juste après : invite on_feet)


func _on_lost(label: String) -> void:
	if label == "Raté !":
		_fail("figure")


## Équilibre TENU (BACK FOOT, BEAK RIDE) : compté dès que la durée demandée
## est atteinte, sans attendre la fin de l'équilibre (vu au bot : un Beak ride
## bien tenu peut durer très longtemps, et n'était encaissé qu'à la fin).
var _ride_counted := false        # cet équilibre a déjà compté


func _check_live_ride() -> void:
	var L = _player.landing
	if L.manual_time <= 0.0 or not _player.is_on_ground:
		_ride_counted = false
		return
	if _ride_counted or _belt_done or _index < 0 or _next_t > 0.0:
		return
	var kind: String = String(L.manual_kind)
	var secs: float = L.manual_time
	var px: float = _player.global_position.x
	if _trial_on:
		if belt == "bleue" and kind == "manual" and secs >= float(TRIALS[belt].secs) \
				and zone_type_at(px) == String(TRIALS[belt].zone):
			_ride_counted = true
			_trial_add(1)
		return
	if _index >= _steps.size():
		return
	var s: Dictionary = _steps[_index]
	match String(s.key):
		"bf":
			var zone_ok: bool = not s.has("in_zone") or zone_type_at(px) == String(s.in_zone)
			if kind == "manual" and secs >= float(s.secs) and zone_ok:
				_ride_counted = true
				_success()
		"beakride":
			if kind == "beak" and secs >= float(s.secs):
				_ride_counted = true
				_success()
		"dive_ride":
			if kind == "beak" and secs >= 1.0 and _time - _last_dive_t < DIVE_RIDE_WINDOW + secs:
				_ride_counted = true
				_success()


## Points encaissés : un BACK FOOT trop court dans un atelier BACK FOOT montre
## sa durée (pour savoir combien il manquait).
func _on_banked(_points: int, _total: int, _label: String) -> void:
	if _belt_done or _index < 0 or _index >= _steps.size() or _next_t > 0.0 or _trial_on:
		return
	var s: Dictionary = _steps[_index]
	if String(s.key) != "bf":
		return
	for it in _trick.last_bank_items:
		var item := String(it)
		if item.begins_with("Back Foot") and _secs_of(item) < float(s.secs):
			counter.flash("%.1f s" % _secs_of(item), Color(1.0, 0.85, 0.3))


## Durée lue dans le nom d'un équilibre encaissé (« Back Foot 1.2 s » -> 1.2).
static func _secs_of(item: String) -> float:
	var parts := item.split(" ")
	if parts.size() >= 2 and parts[parts.size() - 1] == "s":
		return float(parts[parts.size() - 2])
	return 0.0


# =============================================================================
#  ÉPREUVE
# =============================================================================
func _start_trial() -> void:
	_trial_on = true
	_trial_count = 0
	_last_pose = ""
	counter.set_goal(String(TRIALS[belt].goal), int(TRIALS[belt].need))
	stage.set_tracker(_steps.size(), _steps.size() + 1, "ÉPREUVE", _done_list(_steps.size()))
	bubble.cheer()
	stage.big("ÉPREUVE", String(TRIALS[belt].text) + ", sans aide", 2.0, TutoStage.GREEN)
	print("[DOJO PISTE] épreuve : ", TRIALS[belt].text)


func _trial_add(n: int) -> void:
	_trial_count = mini(_trial_count + n, int(TRIALS[belt].need))
	counter.set_count(_trial_count)
	stage.burst("%d / %d" % [_trial_count, int(TRIALS[belt].need)], _player)
	if _trial_count >= int(TRIALS[belt].need):
		_win()


## Noire : la course contre le fantôme du Maître, sur chaque zone « course ».
func _update_race(delta: float, px: float) -> void:
	if _race_zone == null:
		var z = zone_at(px)
		if z != null and String(z.type) == "course" and px >= float(z.start_x) and px < float(z.start_x) + 400.0:
			_race_zone = z
			_race_t = 0.0
			if _player._velocity.length() > RACE_START_SPEED:
				_player._velocity = _player._velocity.normalized() * RACE_START_SPEED
			_ghost_done = false
			_race_end_shown = false
			_spawn_ghost()
			stage.big("Partez" + NNBSP + "!", "", 0.9, TutoStage.GREEN)
			print("[DOJO PISTE] course : départ")
		return
	_race_t += delta
	var ghost_time := _ghost_time()
	_move_ghost()
	if not _ghost_done and _race_t >= ghost_time:
		_ghost_done = true
	if px >= float(_race_zone.finish_x):
		var won: bool = _race_t < ghost_time
		print("[DOJO PISTE] course : arrivée en %.2f s (Maître %.2f s) %s" % [_race_t, ghost_time, "gagné" if won else "perdu"])
		_free_ghost()
		_race_zone = null
		if won:
			_trial_add(1)
		else:
			stage.big("Le Maître gagne", "%.1f s contre %.1f s. Encore" % [_race_t, ghost_time] + NNBSP + "!", 2.0, TutoStage.ORANGE)


func _load_ghost() -> void:
	if belt != "noire" or not FileAccess.file_exists(GHOST_FILE):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(GHOST_FILE))
	if data is Dictionary and data.has("samples"):
		_ghost_data = data.samples


## Temps du Maître sur la course (s).
func _ghost_time() -> float:
	if _ghost_data.size() < 2:
		return GHOST_FALLBACK_TIME
	return float(_ghost_data[_ghost_data.size() - 1][0]) * GHOST_SLOW


func _spawn_ghost() -> void:
	_free_ghost()
	if _ghost_data.size() < 2:
		return
	var spr: AnimatedSprite2D = _player.animated_sprite
	_ghost_node = AnimatedSprite2D.new()
	_ghost_node.sprite_frames = spr.sprite_frames
	_ghost_node.scale = spr.scale
	_ghost_node.offset = spr.offset
	_ghost_node.modulate = Color(0.75, 0.9, 1.0, 0.5)
	_ghost_node.z_index = 3
	add_child(_ghost_node)
	_move_ghost()


## Place le fantôme : échantillons [t, dx, dy, rotation, dessin] relatifs à la
## ligne de départ, rejoués GHOST_SLOW fois plus lentement.
func _move_ghost() -> void:
	if _ghost_node == null or _race_zone == null:
		return
	var t := _race_t / GHOST_SLOW
	var a: Array = _ghost_data[0]
	var b: Array = a
	for i in range(1, _ghost_data.size()):
		b = _ghost_data[i]
		if float(b[0]) >= t:
			break
		a = b
	var f := 0.0
	if float(b[0]) > float(a[0]):
		f = clampf((t - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
	var sx: float = float(_race_zone.start_x)
	var origin := Vector2(sx, surface_y(sx))
	_ghost_node.global_position = origin + Vector2(lerpf(float(a[1]), float(b[1]), f), lerpf(float(a[2]), float(b[2]), f))
	_ghost_node.rotation = lerp_angle(float(a[3]), float(b[3]), f)
	var anim := StringName(String(a[4]))
	if _ghost_node.sprite_frames.has_animation(anim) and _ghost_node.animation != anim:
		_ghost_node.play(anim)


func _free_ghost() -> void:
	if _ghost_node != null and is_instance_valid(_ghost_node):
		_ghost_node.queue_free()
	_ghost_node = null


## Épreuve réussie : la ceinture est obtenue (même enregistrement que les autres).
func _win() -> void:
	_trial_on = false
	_belt_done = true
	prompt.cancel()
	_free_ghost()
	var cfg := ConfigFile.new()
	cfg.load(RaceManager.CONFIG_PATH)
	cfg.set_value(Menu21.DOJO_SECTION, belt, true)
	cfg.set_value(Menu21.DOJO_SECTION, "bandeau", belt)
	cfg.save(RaceManager.CONFIG_PATH)
	counter.set_goal("", 0)
	stage.hide_tracker()
	var title := "Ceinture %s" % belt + NNBSP + "!"
	if belt == "noire":
		title = "Ninja diplômé" + NNBSP + "!"   # (texte gardé pour la ceinture noire depuis la 2.23)
	stage.big(title, "L'arrivée est devant toi.", 2.8, TutoStage.GREEN)
	HeadBand.refresh_all(get_tree())
	print("[DOJO] ceinture obtenue : ", belt)


# =============================================================================
#  SORTIE (l'arrivée n'apparaît qu'une fois la ceinture obtenue)
# =============================================================================
func _add_exit_gate(x: float) -> void:
	var gate = FINISH_GATE_RES.instantiate()
	var y := surface_y(x)
	gate.position = Vector2(x, y - 7.0 * UNIT / 8.0)
	add_child(gate)
	gate.remove_from_group("finish_gate")   # (le niveau reste en glisse libre, sans chrono)
	gate.set("_finished", true)              # (son arrivée à elle ne sert pas : voir _check_exit)
	_gate_x = x
	_gate_y = y
	_prev_x = _player.global_position.x if _player != null else 0.0


func _check_exit(px: float) -> void:
	if _leaving or _gate_x == INF or not _belt_done:
		_prev_x = px
		return
	var crossed: bool = _prev_x < _gate_x and px >= _gate_x and _player.global_position.y < _gate_y + 200.0
	_prev_x = px
	if not crossed:
		return
	_leaving = true
	prompt.cancel()
	Menu21.solo_page = "dojo"
	stage.big("À bientôt" + NNBSP + "!", "", 1.2, TutoStage.GREEN)
	print("[DOJO PISTE] arrivée franchie : sortie du niveau")
	await get_tree().create_timer(1.2, true, false, true).timeout
	if is_inside_tree():
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file(EXIT_SCENE)


# =============================================================================
#  BLEUE : jauge d'équilibre (pendant les ateliers, pas dans l'épreuve)
# =============================================================================
## Un arc sous Pinpouin : la zone verte (22° à 62° en arrière) et une aiguille
## qui montre où il en est. Seulement debout sur les pattes, dans les ateliers
## de la ceinture bleue (le plan : « jauge d'équilibre dessinée »).
func _update_gauge() -> void:
	var show: bool = belt == "bleue" and not _trial_on and not _belt_done and _index >= 0 \
			and _player.is_on_ground and _player.landing.ride_pose == "feet"
	if _gauge == null:
		_gauge = Node2D.new()
		_gauge.set_script(preload("res://src/levels/tutorial/BalanceGauge.gd"))
		_gauge.top_level = true
		_gauge.z_index = 55
		add_child(_gauge)
	_gauge.visible = show
	if show:
		_gauge.set("tilt_deg", -rad_to_deg(_player.landing.tail_tilt))
		_gauge.global_position = _player.global_position + Vector2(0, -150)
