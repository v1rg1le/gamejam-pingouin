extends Node2D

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
## [NIVEAUX 2.44] Décalage vers le BAS de la pente de départ (px). 0 = comme
## avant (Corridor, Nice Slope…). Demande de l'équipe (22/12) pour Flat and
## fun : « baisser la première pente pour qu'on ne se cogne pas au plafond de
## la suite même si on pump à fond ». Réglé dans LevelRandomFlat.tscn.
@export var tremplin_drop: float = 0.0
@export var gap = UNIT_SIZE * 5 #Gap horizontale entre chaque ilot
#export var gap = [1000, UNIT_SIZE * 5,UNIT_SIZE * 5,UNIT_SIZE * 5] #Gap horizontale entre chaque ilot
@export var gap_offset = 7 #Gap verticale = gap_offset*UNIT_SIZE
@export var number_map: int = 4 # 2 #Nombre d'ilot sans trou généré sur la map

@export var height_ground = [200, 260, 280, 400]
@export var space_btw_grd_roof = [1300, 1100, 800, 600]
## [DÉCORS 2.2] faux = aucun décor (igloos, glaçons, buissons, colisée) sur les
## sols de ce niveau (Corridor). Les panneaux et l'arche restent.
@export var decorations: bool = true


@export var slope_angle: float = 0
@export var coeff_pente: float = tan(deg_to_rad(slope_angle))

@export var random_seed: bool = false  # if true: overwrite world_seed and use a random one
@export var world_seed: String = "LEOOOOOO"
@export var noise_octaves: int = 1 #Number of OpenSimplex noise layers that are sampled to get the fractal noise. Higher values result in more detailed noise but take more time to generate.
@export var noise_period: int = 1000*0.7 #Period of the base octave. A lower period results in a higher-frequency noise (more value changes across the same distance).
@export var noise_persistence: float = 0.1 #Contribution factor of the different fractal_octaves. A persistence value of 1 means all the fractal_octaves have the same contribution, a value of 0.5 means each octave contributes half as much as the previous one.
@export var noise_lacunarity: float = 3 # Difference in period between fractal_octaves.

## [VIRAGES 2.0] « Filet en U » sous chaque trou entre deux îlots (voir
## _add_gap_pipes). Coupé : les trous d'origine (on y tombe).
## [TROUS 2.3] Depuis la 2.3, les filets ne sont posés QU'EN MODE ENFANT
## (Settings.kid_mode) : en jeu normal, les vrais trous sont de retour.
@export var gap_pipes: bool = true
## îlots du SOL (pas les plafonds), dans l'ordre, pour les filets en U
var _ground_sols: Array = []
const BOOST_SCENE := preload("res://src/levels/boost/BoostArea.tscn")
const EDGE_TEXTURE := preload("res://sprites/levels/tiles/tile_ice_up_long1.png")

@export var is_boost: bool = false
@export var boost_treshold = -0.6 #if simplex_noise.get_noise_2d(x,0)<boost_treshold:
@export var is_igloo: bool = true
@export var igloo_treshold = 0.01 #ATTENTION -igloo_treshold<...<igloo_treshold


#func sum_gap(index):
#	# return sum of all gaps
#	var ss = 0
#	for idx in range(index):
#		ss += gap[idx]
#	return ss

func _ready():
	var next_pos = Vector2(0,0)
	
#	add_tremplin(Vector2(tan(deg2rad(32))*slope_length,-slope_length-ramp_length))
	# [NIVEAUX 2.44] tremplin_drop : la pente de départ descend de ce nombre de
	# px (Flat and fun : on se cognait au plafond de la 1re île en pompant à fond)
	add_tremplin(Vector2(-slope_length-ramp_length-gap,-tan(deg_to_rad(32))*slope_length + tremplin_drop))
	# set position pinpouin dans add_tremplin()
	
### GENERATION DES ILOTS
	for i in range(number_map):
		var is_final_map = (i == number_map -1)
#		print(is_final_map)
		if i == 0:
#			add_player(next_pos + UNIT_SIZE*Vector2(3,-5)
#			  +Vector2(-slope_length-ramp_length-gap,-tan(deg2rad(32))*slope_length)
#			)
			# send spawn position to LevelRandom
#			get_parent()._set_spawn_position(next_pos + UNIT_SIZE*Vector2(3,-5))
#			get_parent()._set_spawn_position(next_pos)
#			add_player(next_pos + UNIT_SIZE*Vector2(3,-5))
			next_pos = add_sol(next_pos, i, false)
			_ground_sols.append(get_child(get_child_count() - 1))   # [VIRAGES 2.0]
			var _nocare = add_sol(next_pos + Vector2(0, -space_btw_grd_roof[i]), i, false)  # add roof to grab on
		else:
			var fuck_position = next_pos + i*gap*Vector2(1,0) + i*(map_width+UNIT_SIZE)*Vector2(1,0)+i*map_width*coeff_pente*Vector2(0,1) + i*gap_offset*UNIT_SIZE*Vector2(0,1)
#			var fuck_position = next_pos + sum_gap(i)*Vector2(1,0) + i*(map_width+UNIT_SIZE)*Vector2(1,0)+i*map_width*coeff_pente*Vector2(0,1) + i*gap_offset*UNIT_SIZE*Vector2(0,1)
			next_pos = add_sol(fuck_position, i, is_final_map)
			_ground_sols.append(get_child(get_child_count() - 1))   # [VIRAGES 2.0]
			var _nocare = add_sol(fuck_position + Vector2(0, -space_btw_grd_roof[i]), i, is_final_map)
			
#			if gap[i] >= max_gap:  # max_gap
#				# genere des blocs pour hook
#				var end_of_previous = fuck_position.x - gap[i]
#				# determine number of block to put
#				var space_btw_block = 600
#				# -1 car trop facile sinon
#				var n_block = floor(gap[i] / space_btw_block) -1  
#				# split empty space to put them
#				print('Gap: ', gap[i])
#				print('Number of blocks: ', n_block)
#				for nb in range(1,n_block+1):
#					add_block(Vector2(end_of_previous,0) + Vector2(nb*gap[i]/(n_block+1), fuck_position.y-500))
			
	# [TROUS 2.3] Demande de l'équipe (08/12) : les trous entre les îlots de
	# Flat and fun, Corridor et Nice Slope (et celui juste avant l'arrivée)
	# avaient été « rebouchés » en 2.0 par les filets en U. Choix de l'équipe :
	# on REMET LES VRAIS TROUS (on y tombe -> réapparition au dernier point),
	# SAUF en mode enfant où les filets restent (les petits ne tombent jamais).
	# L'option de scène gap_pipes garde son sens : coupée = jamais de filet.
	if gap_pipes and Settings.kid_mode:
		call_deferred("_add_gap_pipes")   # [VIRAGES 2.0] (après le _ready des îlots)
### FIN GENERATION DES ILOTS
	if gap_offset == 0:
		add_half_pipe(next_pos + number_map*gap*Vector2(1,0) + number_map*(map_width+UNIT_SIZE)*Vector2(1,0)
				+number_map*map_width*coeff_pente*Vector2(0,1) + (number_map+1)*2*UNIT_SIZE*Vector2(0,1))
#		add_half_pipe(next_pos + Vector2(sum_gap(number_map)-gap[0],0)*Vector2(1,0) + number_map*(map_width+UNIT_SIZE)*Vector2(1,0)
#				+number_map*map_width*coeff_pente*Vector2(0,1) + (number_map+1)*2*UNIT_SIZE*Vector2(0,1))
#		breakpoint
	else:
		add_half_pipe(next_pos + number_map*gap*Vector2(1,0) + number_map*(map_width+UNIT_SIZE)*Vector2(1,0)
				+number_map*map_width*coeff_pente*Vector2(0,1) + (number_map+1)*gap_offset*UNIT_SIZE*Vector2(0,1))
#		add_half_pipe(next_pos + Vector2(sum_gap(number_map)-gap[0],0)*Vector2(1,0) + number_map*(map_width+UNIT_SIZE)*Vector2(1,0)
#				+number_map*map_width*coeff_pente*Vector2(0,1) + (number_map+1)*gap_offset*UNIT_SIZE*Vector2(0,1))
				
				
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
#		breakpoint
	sol.is_boost = is_boost
	sol.boost_treshold = boost_treshold
	sol.is_igloo = is_igloo
	sol.igloo_treshold = igloo_treshold
	sol.is_final_map = is_final_map
	sol.decorations_enabled = decorations   # [DÉCORS 2.2]
	
	sol.map_width = map_width
	sol.map_height = max_height
	sol.position = position
	sol.h = height_ground[i]
#	print(sol.noise_period) 
	add_child(sol)
	next_pos = Vector2(0,0)
#	print(next_pos)
	return next_pos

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


# =============================================================================
#  [VIRAGES 2.0] FILETS EN U SOUS LES TROUS
# -----------------------------------------------------------------------------
#  Feuille de route « Virages en pipe (PipeBend) dans les courses générées
#  (Flat, Corridor…) », fait en 2.0. Entre deux îlots, il y avait un trou : on
#  le sautait sans y penser à bonne vitesse, et on y mourait en arrivant lent.
#  Maintenant, un morceau de pipe en U est posé DANS le trou :
#   - bord arrondi au bout de l'îlot (le sol tourne vers le bas : à bonne
#     vitesse on décolle et on passe au-dessus, comme avant) ;
#   - descente, fond, montée (PipeBend.u_line, même calcul que le virage en U
#     du Gruyère) avec des boosts dans la montée (PipeBend.boosts_along) ;
#   - bord arrondi en haut de la montée, qui ramène sur le début de l'îlot
#     suivant.
#  Lent, on plonge dans le U et on ressort de l'autre côté au lieu de tomber.
#  Les trous de « Hook, you fool ! » (GroundGeneratorBlock) ne changent pas.
#  Option de la scène : gap_pipes (coupée = trous d'origine).
# =============================================================================
const PIPE_HEADING := 55.0     # cap de la descente et de la montée (degrés)
const PIPE_LIP_R := 100.0      # rayon des bords arrondis (haut du U) ; 160 ne laissait pas la place au U dans les trous de Corridor (448 px)
const PIPE_THICK := 260.0      # épaisseur de la glace sous la ligne du U


func _add_gap_pipes() -> void:
	for i in range(_ground_sols.size() - 1):
		var a = _ground_sols[i]
		var b = _ground_sols[i + 1]
		# bout de l'îlot a et début de l'îlot b (dessus de la courbe, voir
		# sol.generate_curve : un point tous les UNIT_SIZE de 0 à
		# map_width - UNIT_SIZE ; end_x ne convient pas, c'est le dernier point
		# du contour, revenu en bas à gauche)
		var xa: float = float(a.map_width - UNIT_SIZE)
		var p0: Vector2 = a.position + Vector2(xa, a.top_y(xa))
		var ha: float = rad_to_deg((Vector2(xa, a.top_y(xa)) - Vector2(xa - UNIT_SIZE, a.top_y(xa - UNIT_SIZE))).angle())
		var p1: Vector2 = b.position + Vector2(0.0, b.top_y(0.0))
		var hb: float = rad_to_deg((Vector2(UNIT_SIZE, b.top_y(UNIT_SIZE)) - Vector2(0.0, b.top_y(0.0))).angle())
		# [2.0] cap de descente : PIPE_HEADING d'abord ; si l'îlot suivant est
		# beaucoup plus bas (Nice Slope : 448 px), une descente à 55° prend
		# trop de place en largeur : on essaie plus raide (65, 75, 82°)
		var u := {}
		var lip0 := PackedVector2Array()
		var lip1s := PackedVector2Array()
		for hd in [PIPE_HEADING, 65.0, 75.0, 82.0]:
			# bord arrondi de départ : du cap de l'îlot vers la descente
			lip0 = PipeBend.arc(p0, ha, hd - ha, PIPE_LIP_R)
			# bord arrondi d'arrivée : de la montée vers le cap de l'îlot b,
			# calculé depuis l'origine puis déplacé pour finir pile sur p1
			var lip1 := PipeBend.arc(Vector2.ZERO, -PIPE_HEADING, hb + PIPE_HEADING, PIPE_LIP_R)
			var shift: Vector2 = p1 - lip1[lip1.size() - 1]
			lip1s = PackedVector2Array()
			for q in lip1:
				lip1s.append(q + shift)
			u = PipeBend.u_line(lip0[lip0.size() - 1], hd, lip1s[0], -PIPE_HEADING, 900.0, 60.0, 400.0)
			if not u.is_empty():
				break
		if u.is_empty():
			push_warning("[VIRAGES 2.0] pas de filet en U au trou %d (trop étroit)" % i)
			continue
		var line := PipeBend.join([lip0, u.line, lip1s])
		_add_pipe_body(line)
		for bz in PipeBend.boosts_along(u.line, 300.0, 2.0, 120.0):
			var ba = BOOST_SCENE.instantiate()
			ba.position = bz.pos
			ba.rotation_degrees = bz.rot
			ba.boost_strength = bz.strength
			ba.arrow_scale = bz.scale
			ba.in_air = bz.air
			ba.z_index = 5
			add_child(ba)
		print("[VIRAGES 2.0] filet en U au trou %d : rayon %d, profondeur %d" % [i, u.radius, _lowest_y(line) - p0.y])
	_add_final_gap_pipe()


## [VIRAGES 2.0] Même filet entre le dernier îlot et le half-pipe d'arrivée :
## vu au pilote automatique du mode enfant, un Pinpouin qui arrive lentement
## (moins de ~700 px/s) passe l'arche puis tombe dans ce trou, contre la paroi
## du deck (y compris sans pilote, en mode enfant). Le U ramène sur le deck.
func _add_final_gap_pipe() -> void:
	if _ground_sols.is_empty():
		return
	var hp: Node2D = null
	for c in get_children():
		if c.is_in_group("half_pipe"):
			hp = c
	if hp == null:
		return
	var poly: PackedVector2Array = hp.get_node("Polygon2D").polygon
	if poly.size() < 2:
		return
	var a = _ground_sols[_ground_sols.size() - 1]
	var xa: float = float(a.map_width - UNIT_SIZE)
	var p0: Vector2 = a.position + Vector2(xa, a.top_y(xa))
	var ha: float = rad_to_deg((Vector2(xa, a.top_y(xa)) - Vector2(xa - UNIT_SIZE, a.top_y(xa - UNIT_SIZE))).angle())
	var p1: Vector2 = to_local(hp.to_global(poly[1]))   # coin haut-gauche du deck gauche
	var u := {}
	var lip0 := PackedVector2Array()
	for hd in [PIPE_HEADING, 65.0, 75.0, 82.0]:
		lip0 = PipeBend.arc(p0, ha, hd - ha, PIPE_LIP_R)
		u = PipeBend.u_line(lip0[lip0.size() - 1], hd, p1, -PIPE_HEADING, 900.0, 60.0, 900.0)
		if not u.is_empty():
			break
	if u.is_empty():
		push_warning("[VIRAGES 2.0] pas de filet en U avant le half-pipe (p0 %s, p1 %s)" % [p0, p1])
		return
	var line := PipeBend.join([lip0, u.line])
	_add_pipe_body(line)
	for bz in PipeBend.boosts_along(u.line, 300.0, 2.0, 120.0):
		var ba = BOOST_SCENE.instantiate()
		ba.position = bz.pos
		ba.rotation_degrees = bz.rot
		ba.boost_strength = bz.strength
		ba.arrow_scale = bz.scale
		ba.in_air = bz.air
		ba.z_index = 5
		add_child(ba)
	print("[VIRAGES 2.0] filet en U avant le half-pipe : rayon %d, montée %d" % [u.radius, p0.y - p1.y])


func _lowest_y(line: PackedVector2Array) -> float:
	var y := -INF
	for q in line:
		y = maxf(y, q.y)
	return y


## Glace sous la ligne du U (collision lissée comme les autres sols, dessin
## repris par IceStyle comme toutes les plateformes, bordure de neige dessus).
func _add_pipe_body(line: PackedVector2Array) -> void:
	var poly := line.duplicate()
	for k in range(line.size() - 1, -1, -1):
		poly.append(line[k] + Vector2(0, PIPE_THICK))
	var body := StaticBody2D.new()
	body.collision_layer = 2
	body.z_index = 1
	var col := CollisionPolygon2D.new()
	col.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	col.polygon = SmoothCurve.smooth_closed(poly)
	body.add_child(col)
	var fill := Polygon2D.new()
	fill.color = Color(0.36, 0.52, 0.70)
	fill.polygon = poly
	body.add_child(fill)
	var edge := Line2D.new()
	edge.texture = EDGE_TEXTURE
	edge.texture_mode = Line2D.LINE_TEXTURE_TILE
	edge.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	edge.width = 64.0
	edge.position = Vector2(0, 28)
	edge.points = line
	body.add_child(edge)
	add_child(body)
