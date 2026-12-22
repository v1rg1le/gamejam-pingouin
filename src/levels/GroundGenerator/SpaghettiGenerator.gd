extends Node2D
# =============================================================================
#  SpaghettiGenerator.gd — niveau "LevelRandomSpaghetti"
#  [MIGRATION GODOT 4.7] syntaxe Godot 4 (@export, instantiate(), rand_from_seed...)
#  [ARRIVÉE] le `breakpoint` qui figeait le jeu a été retiré et une vraie ligne
#  d'arrivée est placée au bout des spaghettis (voir add_spaghetti_finish()) :
#  sa zone couvre la hauteur de TOUS les spaghettis, impossible de la rater.
# =============================================================================
var finish_gate_res = preload("res://src/levels/FinishGate.tscn")  # [ARRIVÉE]
var spaghetti_ends = []  # [ARRIVÉE] extrémités (fin) des spaghettis de 2e niveau

const UNIT_SIZE = 64 #Taille du joeur
const map_width = UNIT_SIZE*300 #Largeur des ilots
const max_height = UNIT_SIZE*3 #Hauteur des bosses

var sol_res = preload("res://src/levels/GroundGenerator/sol.tscn")
var player_res = preload("res://src/actors/Player.tscn")
var half_pipe_res = preload("res://src/levels/GroundGenerator/HalfPipe.tscn")
var tremplin_res = preload("res://src/levels/GroundGenerator/Tremplin.tscn")
var block_res= preload("res://src/levels/parts/StaticBody2DFish.tscn")

@export var slope_length = UNIT_SIZE*40
@export var ramp_length = UNIT_SIZE*15

#var max_gap = UNIT_SIZE * 10
@export var gap = UNIT_SIZE * 5 #Gap horizontale entre chaque ilot
#export var gap = [1000, UNIT_SIZE * 5,UNIT_SIZE * 5,UNIT_SIZE * 5] #Gap horizontale entre chaque ilot
@export var gap_offset = 7 #Gap verticale = gap_offset*UNIT_SIZE
@export var number_map: int = 4 # 2 #Nombre d'ilot sans trou généré sur la map

@export var height_ground = [200, 260, 280, 400]
@export var space_btw_grd_roof = [1300, 1100, 800, 600]


@export var slope_angle: float = 0
@export var coeff_pente: float = tan(deg_to_rad(slope_angle))

@export var random_seed: bool = false  # if true: overwrite world_seed and use a random one
@export var world_seed: String = "LEOOOOOO"
@export var noise_octaves: int = 1 #Number of OpenSimplex noise layers that are sampled to get the fractal noise. Higher values result in more detailed noise but take more time to generate.
@export var noise_period: int = 1000*0.7 #Period of the base octave. A lower period results in a higher-frequency noise (more value changes across the same distance).
@export var noise_persistence: float = 0.1 #Contribution factor of the different fractal_octaves. A persistence value of 1 means all the fractal_octaves have the same contribution, a value of 0.5 means each octave contributes half as much as the previous one.
@export var noise_lacunarity: float = 3 # Difference in period between fractal_octaves.

@export var is_boost: bool = false
@export var boost_treshold = -0.6 #if simplex_noise.get_noise_2d(x,0)<boost_treshold:
@export var is_igloo: bool = true
@export var igloo_treshold = 0.01 #ATTENTION -igloo_treshold<...<igloo_treshold


func _ready():
	var next_pos = Vector2(0,0)
	add_tremplin(Vector2(-slope_length-ramp_length-gap*4,-tan(deg_to_rad(32))*slope_length))
	# set position pinpouin dans add_tremplin()
	
	var all_end_pos = []
### GENERATION DES ILOTS
#	for i in range(number_map):
	var i = 0
	var is_final_map = (i == number_map -1)


		# au lieu de rajouter qu'un sol
		# spam plusieurs spaghettis en arc de cercle :
		#o    |
		#    /
		# __
		
		# avec differentes pentes 
	for sp in range(3):  # for X spaghettis
		var extra_start = Vector2(200, 0)
		
#				if sp == 0:
#					extra_start = Vector2(200, 0)
		if sp == 1:
			extra_start = Vector2(0, 300)
		elif sp == 2:
			extra_start = Vector2(-500, 500)
		
		coeff_pente = sp * 0.05
		
		var position_deb = next_pos + i*gap*Vector2(1,0) + i*(map_width+UNIT_SIZE)*Vector2(1,0)+i*map_width*coeff_pente*Vector2(0,0) + i*gap_offset*UNIT_SIZE*Vector2(0,1)
		all_end_pos.append(add_sol(position_deb+extra_start, i, is_final_map))
	
	print(all_end_pos)
	var iter_index = 0
	for ep in all_end_pos:
		
		print(ep)
		for sp in range(3):  # for X spaghettis
			var extra_start = Vector2(200, 0)
			
#				if sp == 0:
#					extra_start = Vector2(200, 0)
			if sp == 1:
				extra_start = Vector2(0, 300)
			elif sp == 2:
				extra_start = Vector2(-500, 500)
			
			coeff_pente = sp * 0.1 + .2 * iter_index
			
#			all_end_pos.append(add_sol(ep+extra_start, 1, false))
			var _popo = add_sol(ep+extra_start, 1, false)
			spaghetti_ends.append(_popo)  # [ARRIVÉE] on mémorise la fin de chaque spaghetti
			spaghetti_sols.append(get_child(get_child_count() - 1))  # [HALF-PIPE 2.44] le sol lui-même (vraie fin, pente)
#			if sp == 0:  # toit seulement pour spaghetti du haut
#				var _nocare = add_sol(ep + Vector2(0, -space_btw_grd_roof[1]), 1, false)
		iter_index += 1
#	breakpoint  # [MIGRATION] retiré : figeait le jeu dans le débogueur
	# print('faire une arrivee jolie + un mur/tobogan pour pas la depasser')
	# [HALF-PIPE 2.44] demande de l'équipe (22/12) : « rajouter le half-pipe à
	# la fin et mettre l'arche d'arrivée sur le half-pipe ». Avant : une ligne
	# d'arrivée flottante au bout des spaghettis (add_spaghetti_finish, gardée
	# plus bas) et un half-pipe posé 8 600 px sous le spaghetti le plus bas,
	# que personne n'atteignait. Maintenant les 9 spaghettis se REJOIGNENT
	# (comme des brins qui se tressent) en un seul toboggan qui mène au
	# half-pipe ; l'arche d'arrivée est celle du half-pipe (deck de droite),
	# comme dans Flat, Corridor et Nice Slope.
	#   avant : « add_spaghetti_finish() » puis
	#   « add_half_pipe(next_pos + number_map*gap*… + (number_map+1)*gap_offset*UNIT_SIZE*Vector2(0,1)) »
	add_spaghetti_funnel()

### FIN GENERATION DES ILOTS

				
				
# =============================================================================
#  [HALF-PIPE 2.44] Les spaghettis se rejoignent, puis le half-pipe d'arrivée
# -----------------------------------------------------------------------------
#  1. TRONC : depuis la fin du spaghetti le plus BAS, un toboggan descend en
#     courbe (Hermite) puis s'adoucit jusqu'au deck gauche du half-pipe ;
#  2. BRINS : chaque autre spaghetti, du plus bas au plus haut, continue par
#     un brin courbe qui part dans SA pente et se pose en douceur SUR le tronc
#     (même pente au point de jonction, épaisseur qui s'amincit jusqu'à 0) ;
#     un brin plus haut rejoint le tronc plus loin : les brins ne se croisent
#     pas (vérifié à la construction, sinon la jonction recule) ;
#  3. le HALF-PIPE (HalfPipe.tscn, avec son arche d'arrivée sur le deck de
#     droite) est posé au bout du tronc.
#  Même habillage que les spaghettis (glace bleue de sol.tscn, bordure de neige).
# =============================================================================
const FUNNEL_TRUNK_THICK := 260.0    # épaisseur du tronc
const FUNNEL_STRAND_THICK := 70.0    # épaisseur d'un brin (un spaghetti : 40)
const FUNNEL_MAX_DEG := 55.0         # pente moyenne max d'un brin vers sa jonction
const FUNNEL_JOIN_STEP := 450.0      # écart minimal entre deux jonctions sur le tronc
## [HALF-PIPE 2.44] Passage minimum sous un brin (px) : Pinpouin debout fait
## ~50 px ; l'équipe demande « 3 Pinpouin debout ou plus » : 5 (250 px), car on
## arrive vite et souvent en sautant.
const FUNNEL_CLEAR := 250.0
var funnel_cut_points := []                 # [HALF-PIPE 2.44] bout coupé de chaque brin
const FUNNEL_TANGENT := 0.6         # longueur des tangentes des brins (× la corde)
const FUNNEL_RUNOUT := 4500.0        # replat avant le deck (on arrive moins vite)
const ICE_FILL := Color(0.694118, 0.862745, 0.956863, 1)   # même bleu que sol.tscn
const ICE_EDGE := preload("res://sprites/levels/tiles/tile_ice_up_long1.png")
var spaghetti_sols = []   # [HALF-PIPE 2.44] les 9 sols du 2e niveau (même ordre que spaghetti_ends)
var funnel_trunk := PackedVector2Array()   # [HALF-PIPE 2.44] dessus du tronc (bots, tests)
var funnel_strands := []                    # [HALF-PIPE 2.44] dessus de chaque brin


## Vraie fin (dernier point du dessus) d'un sol et sa pente (degrés, > 0 =
## qui descend vers la droite).
func _sol_end(sol) -> Array:
	var x_end: float = float(int((sol.map_width - 1) / UNIT_SIZE) * UNIT_SIZE)
	var p: Vector2 = sol.position + Vector2(x_end, sol.top_y(x_end))
	var q: Vector2 = sol.position + Vector2(x_end - UNIT_SIZE, sol.top_y(x_end - UNIT_SIZE))
	return [p, rad_to_deg((p - q).angle())]


## Courbe d'Hermite de p0 à p1, partant avec la pente a0 et arrivant avec la
## pente a1 (degrés, > 0 = qui descend vers la droite, comme l'axe y).
func _hermite(p0: Vector2, p1: Vector2, a0: float, a1: float, steps := 40, tk := 1.0) -> PackedVector2Array:
	var d := p0.distance_to(p1) * tk   # tk < 1 : tangentes plus courtes (moins de « ventre »)
	var m0 := Vector2.from_angle(deg_to_rad(a0)) * d
	var m1 := Vector2.from_angle(deg_to_rad(a1)) * d
	var out := PackedVector2Array()
	for i in steps + 1:
		var t := float(i) / steps
		var t2 := t * t
		var t3 := t2 * t
		out.append((2*t3 - 3*t2 + 1) * p0 + (t3 - 2*t2 + t) * m0 + (-2*t3 + 3*t2) * p1 + (t3 - t2) * m1)
	return out


## Ruban de glace sous la ligne `top` (épaisseur `thick`, amincie à 0 sur les
## `taper_end` derniers px si > 0) : collision lissée, remplissage, bordure.
func _add_ribbon(top: PackedVector2Array, thick: float, taper_end := 0.0) -> void:
	var total := 0.0
	var dist := [0.0]
	for i in range(1, top.size()):
		total += top[i].distance_to(top[i - 1])
		dist.append(total)
	var poly := top.duplicate()
	for i in range(top.size() - 1, -1, -1):
		var k := 1.0
		if taper_end > 0.0:
			k = clampf((total - dist[i]) / taper_end, 0.0, 1.0)
		poly.append(top[i] + Vector2(0, maxf(thick * k, 0.0)))
	var body := StaticBody2D.new()
	body.collision_layer = 2
	var col := CollisionPolygon2D.new()
	col.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	col.polygon = SmoothCurve.smooth_closed(poly)
	body.add_child(col)
	var fill := Polygon2D.new()
	fill.color = ICE_FILL
	fill.polygon = poly
	body.add_child(fill)
	var edge := Line2D.new()          # bordure de neige, comme sol.tscn
	edge.points = top
	edge.position = Vector2(0, 28)
	edge.width = 64.0
	edge.texture = ICE_EDGE
	edge.texture_mode = Line2D.LINE_TEXTURE_TILE
	edge.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	body.add_child(edge)
	add_child(body)


## Hauteur (y) d'une ligne (x croissants) en x, ou INF hors de la ligne.
func _line_y(line: PackedVector2Array, x: float) -> float:
	for i in line.size() - 1:
		if line[i].x <= x and line[i + 1].x >= x and line[i + 1].x > line[i].x:
			return lerpf(line[i].y, line[i + 1].y, (x - line[i].x) / (line[i + 1].x - line[i].x))
	return INF


## [HALF-PIPE 2.44] Coupe un brin au premier point où son DESSOUS passe à
## moins de FUNNEL_CLEAR px au-dessus du tronc ou d'un brin plus bas.
func _cut_strand(strand: PackedVector2Array) -> PackedVector2Array:
	var below: Array = [funnel_trunk]
	below.append_array(funnel_strands)
	var out := PackedVector2Array()
	for q in strand:
		var under := q.y + FUNNEL_STRAND_THICK
		var too_close := false
		for line in below:
			var y := _line_y(line, q.x)
			if y != INF and y > q.y and y - under < FUNNEL_CLEAR:
				too_close = true
				break
		if too_close and out.size() >= 2:
			break
		out.append(q)
	return out


func _polyline_cross(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for i in a.size() - 1:
		for j in b.size() - 1:
			var x = Geometry2D.segment_intersects_segment(a[i], a[i + 1], b[j], b[j + 1])
			if x != null and x.distance_to(a[a.size() - 1]) > 40.0 and x.distance_to(b[b.size() - 1]) > 40.0:
				return true
	return false


func add_spaghetti_funnel() -> void:
	if spaghetti_sols.is_empty():
		return
	var ends := []
	for sol in spaghetti_sols:
		ends.append(_sol_end(sol))
	ends.sort_custom(func(a, b): return a[0].y > b[0].y)   # du plus bas au plus haut
	# 1. le tronc, depuis le spaghetti le plus bas
	var e0: Vector2 = ends[0][0]
	var a0: float = ends[0][1]
	var k1 := e0 + Vector2(7500.0, 2600.0)
	var k2 := k1 + Vector2(5000.0, 600.0)
	var trunk := _hermite(e0, k1, a0, 22.0)
	var t2 := _hermite(k1, k2, 22.0, 2.0)
	for i in range(1, t2.size()):
		trunk.append(t2[i])
	for i in range(1, 21):   # replat, en points tous les ~200 px (jonctions possibles)
		trunk.append(k2 + Vector2(FUNNEL_RUNOUT * i / 20.0, 0.0))
	funnel_trunk = trunk
	# 2. les brins, du plus bas au plus haut
	var join_x := e0.x + 600.0
	for k in range(1, ends.size()):
		var ek: Vector2 = ends[k][0]
		var ak: float = ends[k][1]
		var strand := PackedVector2Array()
		for i in trunk.size() - 1:
			var j: Vector2 = trunk[i]
			if j.x < join_x + FUNNEL_JOIN_STEP or j.x < ek.x + 400.0:
				continue
			var mean_deg := rad_to_deg(atan2(j.y - ek.y, j.x - ek.x))
			if mean_deg > FUNNEL_MAX_DEG:
				continue
			var tan_deg := rad_to_deg((trunk[i + 1] - j).angle())
			# le brin finit PARALLÈLE au tronc, FUNNEL_CLEAR px au-dessus (son
			# dessous) : on se laisse retomber à plat sur le tronc, et ceux qui
			# arrivent par le tronc passent dessous
			var lift := Vector2(0, -(FUNNEL_CLEAR + FUNNEL_STRAND_THICK + 10.0))
			var cand := _hermite(ek, j + lift, ak, tan_deg, 48, FUNNEL_TANGENT)
			var ok := true
			for other in funnel_strands:
				if _polyline_cross(cand, other):
					ok = false
					break
			if ok:
				strand = cand
				join_x = j.x
				break
		if strand.is_empty():
			push_warning("[HALF-PIPE 2.44] brin %d : pas de jonction trouvée (début %s, pente %d, join_x %d)" % [k, ek, ak, join_x])
			continue
		# [HALF-PIPE 2.44, retour de l'équipe] « coupe les arrivées pour que ceux
		# qui viennent d'en bas puissent passer, sinon ils heurteront un mur » :
		# le brin s'arrête là où son dessous arrive à moins de FUNNEL_CLEAR px
		# du tronc ou d'un brin plus bas (on y retombe d'un petit saut) ; dessous,
		# ceux qui arrivent par le tronc passent toujours, debout et en sautant
		var cut := _cut_strand(strand)
		funnel_cut_points.append(cut[cut.size() - 1])
		funnel_strands.append(cut)
		_add_ribbon(cut, FUNNEL_STRAND_THICK, 0.0)
		var steep := 0.0
		for i in strand.size() - 1:
			steep = maxf(steep, rad_to_deg((strand[i + 1] - strand[i]).angle()))
		print("[HALF-PIPE 2.44] brin %d : de %s à %s, pente max %d°" % [k, ek.round(), strand[strand.size() - 1].round(), steep])
	_add_ribbon(trunk, FUNNEL_TRUNK_THICK)
	# 3. le half-pipe au bout du tronc : son coin haut-gauche (deck gauche) sur
	# le dernier point du tronc
	var hp = half_pipe_res.instantiate()
	add_child(hp)
	var deck := Vector2(INF, INF)
	for q in hp.get_node("Polygon2D").polygon:
		if q.x < deck.x - 1.0 or (absf(q.x - deck.x) <= 1.0 and q.y < deck.y):
			deck = q
	hp.position = trunk[trunk.size() - 1] - deck
	print("[HALF-PIPE 2.44] tronc de %s à %s, %d brins, half-pipe en %s" % [trunk[0], trunk[trunk.size() - 1], funnel_strands.size(), hp.position])


# [ARRIVÉE] Ligne d'arrivée commune à tous les spaghettis :
# - placée un peu avant la fin du spaghetti le plus court,
# - l'arche est posée à la hauteur du spaghetti le plus haut,
# - sa zone de détection descend jusque sous le spaghetti le plus bas.
func add_spaghetti_finish():
	if spaghetti_ends.is_empty():
		return
	var min_x = INF
	var top_y = INF
	var bottom_y = -INF
	for e in spaghetti_ends:
		min_x = min(min_x, e.x)
		top_y = min(top_y, e.y)
		bottom_y = max(bottom_y, e.y)
	var gate = finish_gate_res.instantiate()
	gate.position = Vector2(min_x - 6 * UNIT_SIZE, top_y - max_height)
	gate.finish_band_below = (bottom_y - gate.position.y) + 2 * max_height + 800
	add_child(gate)
	print('[ARRIVÉE] ligne d\'arrivée spaghetti en ', gate.position)

func add_sol(position:Vector2, i, is_final_map:bool):
	# i = numero de lilot
	var sol = sol_res.instantiate()
	var next_pos = Vector2.ZERO
	sol.set_collision_layer(2)
	
	sol.coeff_pente = coeff_pente
	
	sol.noise_octaves = noise_octaves
	sol.noise_period = noise_period
	sol.noise_persistence = noise_persistence
	sol.noise_lacunarity = noise_lacunarity
	
	sol.world_seed = world_seed
	if random_seed:
		# [FANTÔMES] graine tirée du seed de course (avant : randi()) -> terrain rejouable à l'identique
		var new_seed = str(rand_from_seed(RaceManager.next_seed_index())[1])
		print('Random seed: ', new_seed)
		sol.world_seed = new_seed
	sol.is_boost = is_boost
	sol.boost_treshold = boost_treshold
	sol.is_igloo = is_igloo
	sol.igloo_treshold = igloo_treshold
	sol.is_final_map = is_final_map
	
	sol.map_width = map_width
	sol.map_height = max_height
	sol.position = position
	sol.h = height_ground[i]
#	print(sol.noise_period) 
	add_child(sol)
	next_pos = Vector2(0,0)
#	print(next_pos)
#	return next_pos
	# return end position car the next spaghettis
	var end_pos = position + Vector2(map_width, coeff_pente*map_width)
	return end_pos
	

func add_player(position :Vector2):#, rotation_degrees): #point_a:Vector2,point_b:Vector2):
	var player = player_res.instantiate()
#	var dvec = (point_b - point_a).normalized()
#	var normal = Vector2(dvec.y, -dvec.x)
	player.global_position = position
	add_child(player)
	
func add_half_pipe(position :Vector2):#, rotation_degrees): #point_a:Vector2,point_b:Vector2):
	var half_pipe = half_pipe_res.instantiate()
#	var dvec = (point_b - point_a).normalized()
#	var normal = Vector2(dvec.y, -dvec.x)
	half_pipe.global_position = position
	add_child(half_pipe)
	
func add_tremplin(position :Vector2):#, rotation_degrees): #point_a:Vector2,point_b:Vector2):
	var tremplin = tremplin_res.instantiate()
#	var dvec = (point_b - point_a).normalized()
#	var normal = Vector2(dvec.y, -dvec.x)
	tremplin.global_position = position
	add_child(tremplin)
	get_parent()._set_spawn_position(position+Vector2(300,-100))
	print('position player set by GroundGenerator when tremplin called')

#	add_child(player)  # faire un script sur LevelRandom.gd pour instancier joueur
#	get_parent().call_deferred("add_child", player)  # faire un script sur LevelRandom.gd pour instancier joueur


func add_block(position: Vector2):#, rotation_degrees): #point_a:Vector2,point_b:Vector2):
	var block = block_res.instantiate()
	print('Add block to: ',position)
	block.position = position
	add_child(block)
