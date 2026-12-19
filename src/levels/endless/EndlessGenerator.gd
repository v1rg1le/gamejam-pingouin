extends Node2D
# =============================================================================
#  EndlessGenerator.gd — [SANS FIN 1.32] niveau « Sans fin » façon Alto's Odyssey
# =============================================================================
#  Idée de Manu : un niveau sans fin où le but est d'aller le plus loin possible,
#  avec des trous qu'on passe d'abord en sautant, puis au grappin « normal »,
#  puis au grappin de manière plus subtile.
#
#  Principe : le terrain est fabriqué AU FUR ET À MESURE devant le pingouin,
#  par « tronçons ». Un tronçon = une île de glace (un sol de sol.gd, en légère
#  descente pour garder de la vitesse) suivie d'un TROU d'un certain type :
#
#    SAUT            petit trou : un saut suffit (ou même la vitesse seule)
#    GRAND_SAUT      grand trou : il faut de la vitesse (PUMP) ET sauter
#    GRAPPIN         trou trop long pour sauter, une prise (poisson) au milieu
#    GRAPPIN_DOUBLE  très long trou, deux prises à enchaîner
#    GRAPPIN_MONTEE  l'île d'arrivée est PLUS HAUTE : on se balance sous la
#                    prise et on lâche dans la remontée pour être projeté
#    PLAFOND         long trou sous un plafond de glace : on s'y accroche et
#                    on avance de prise en prise
#
#  [SANS FIN VARIÉ 2.9] Demande de l'équipe (12/12) : « rendre le mode endless
#  bien plus varié avec tous les nouveaux types de terrain (caverne, boost,
#  traîneau qui nous propulse, zone à grappiner uniquement plus subtile) » +
#  des PICS mortels « partout » (réapparition comme une chute). Les nouveaux
#  tronçons arrivent PEU À PEU (choix de l'équipe) : les premiers ~800 m
#  restent comme avant, puis un nouveau type tous les ~300 m, ensuite mélangés.
#
#    PICS            île avec une ou deux rangées de pics à sauter, puis petit trou
#    BOOST           fin d'île en flèches de boost, puis un TRÈS grand trou que
#                    seul l'élan du boost (+ un saut) permet de passer
#    CATAPULTE       traîneau-catapulte sur rail au bout de l'île : il propulse
#                    au-dessus d'un immense trou ; l'île d'arrivée est posée
#                    d'après la trajectoire calculée (même physique que le jeu)
#    TUNNEL          plafond bas au-dessus de l'île, hérissé de pics : surtout
#                    ne pas sauter dedans ; petit trou à la sortie
#    GRAPPIN_SEUL    long vide, trois prises à enchaîner (une haute, une BASSE
#                    qu'on attrape en tombant, une haute) : plus subtil
#    CAVERNE         vraie caverne générée (CaveGenerator, comme le Gruyère) :
#                    une entrée, deux sorties, pics au sol de certaines galeries
#
#  La difficulté monte avec la distance : au début, que des petits sauts ;
#  les grappins arrivent peu à peu (voir _pick_type). Chaque type de trou a été
#  réglé avec des bots (outil hors projet endless_bot.gd) : un bot qui ne fait
#  que sauter doit passer les trous « saut » et ÉCHOUER aux trous « grappin »,
#  un bot qui utilise le grappin doit tous les passer.
#
#  Chute (mode Chill) : on réapparaît au DÉBUT de l'île d'avant le trou raté,
#  avec un peu d'élan (respawn_sample, appelé par Player._pick_respawn_sample).
#
#  Les tronçons loin derrière sont libérés : la mémoire reste constante.
#  Aucun asset ajouté : îles, plafonds et prises sont les scènes du jeu.
# =============================================================================

const UNIT_SIZE := 64

enum { SAUT, GRAND_SAUT, GRAPPIN, GRAPPIN_DOUBLE, GRAPPIN_MONTEE, PLAFOND,
	PICS, BOOST, CATAPULTE, TUNNEL, GRAPPIN_SEUL, CAVERNE }   # [SANS FIN VARIÉ 2.9]
const TYPE_NAMES := ["saut", "grand saut", "grappin", "grappin double", "grappin montée", "plafond",
	"pics", "boost", "catapulte", "tunnel", "grappin seul", "caverne"]
## [SANS FIN VARIÉ 2.9] tronçon (n°) à partir duquel chaque nouveau type peut
## sortir (1 tronçon ≈ 95 m) : un nouveau type tous les ~300 m.
const INTRO_AT := {PICS: 8, BOOST: 11, CATAPULTE: 14, TUNNEL: 17, GRAPPIN_SEUL: 20, CAVERNE: 23}

var sol_res = preload("res://src/levels/GroundGenerator/sol.tscn")
var fish_res = preload("res://src/levels/parts/StaticBody2DFish.tscn")
# [SANS FIN VARIÉ 2.9] pièces des nouveaux tronçons (scènes et scripts du jeu)
var boost_res = preload("res://src/levels/boost/BoostArea.tscn")
var sled_res = preload("res://src/levels/catapult/SledCatapult.tscn")
const SpikesScript = preload("res://src/levels/hazards/Spikes.gd")

## [SANS FIN 1.33] true = toujours en Chill (bouton du panneau CHILL, scène
## LevelEndlessChill.tscn) ; false = suit le choix Chill / Score des COURSES.
@export var force_chill: bool = false
var score = null             # EndlessScore (mode Score) ou null

## Pour les tests : -1 = tirage normal ; sinon, tous les trous de ce type.
@export var force_type: int = -1
## Longueur des îles (px), tirée entre ces deux valeurs.
@export var island_min: float = 3000.0
@export var island_max: float = 4600.0
## Pente des îles (descente : + = vers le bas), comme une piste de glisse.
@export var island_slope: float = 0.10
## Hauteur des bosses des îles (px).
@export var island_bumps: int = 110
## Terrain fabriqué jusqu'à cette distance devant le pingouin (px).
@export var build_ahead: float = 9000.0
## Tronçons libérés au-delà de cette distance derrière le pingouin (px).
@export var free_behind: float = 7000.0

var rng := RandomNumberGenerator.new()
var chunks: Array = []        # un dictionnaire par tronçon (voir _add_chunk)
var _count := 0               # nombre de tronçons créés depuis le départ
var _next_start := Vector2.ZERO   # où commence la prochaine île (surface, monde)
var _player = null
var last_ground_chunk = null  # dernier tronçon dont le pingouin a touché l'île


func _ready() -> void:
	add_to_group("endless")
	# graine de la course (même terrain pour un fantôme / le multi plus tard)
	rng.seed = RaceManager.race_seed if RaceManager.race_seed != 0 else randi()
	# 1re île : longue, pour prendre de l'élan
	_next_start = Vector2(0, 0)
	_add_chunk(SAUT, 6500.0)
	while _next_start.x < build_ahead:
		_add_chunk(_pick_type(), maxf(next_len_min, rng.randf_range(island_min, island_max)))
	# pingouin posé au début de la 1re île
	_player = get_parent().get_node_or_null("Player")
	if _player != null:
		_player.global_position = Vector2(250, surface_y(chunks[0], 250) - 60)
	# [SANS FIN 1.33] mode Score : compteur de mètres, 3 vies, médailles
	# [AVALANCHE 2.39] pas de compteur, de vies ni de médailles dans « Avalanche ! »
	if not force_chill and not Settings.is_chill() and _player != null and not AvalancheMode.active:
		score = preload("res://src/levels/endless/EndlessScore.gd").new()
		score.setup(_player)
		get_parent().add_child.call_deferred(score)


# -----------------------------------------------------------------------------
#  Choix du type de trou selon la distance (n° de tronçon)
# -----------------------------------------------------------------------------
func _pick_type() -> int:
	if force_type >= 0:
		return force_type
	var k := _count
	if k < 3:
		return SAUT
	# poids de chaque type : les grappins arrivent peu à peu
	var w := [
		maxf(1.0, 5.0 - k * 0.25),           # SAUT : de moins en moins
		3.0 if k >= 3 else 0.0,              # GRAND_SAUT
		4.0 if k >= 5 else 0.0,              # GRAPPIN
		2.5 if k >= 9 else 0.0,              # GRAPPIN_DOUBLE
		2.5 if k >= 12 else 0.0,             # GRAPPIN_MONTEE
		2.0 if k >= 8 else 0.0,              # PLAFOND
	]
	# [SANS FIN VARIÉ 2.9] nouveaux types : chacun arrive à son tour (INTRO_AT),
	# un peu plus souvent juste après son arrivée (pour qu'on le découvre),
	# puis à égalité avec les autres
	for ty in [PICS, BOOST, CATAPULTE, TUNNEL, GRAPPIN_SEUL, CAVERNE]:
		var since: int = k - int(INTRO_AT[ty])
		if since < 0:
			w.append(0.0)
		elif since < 3:
			w.append(5.0)                    # découverte : il sort presque à coup sûr
		else:
			w.append(2.0 if ty != CAVERNE else 1.5)
	# jamais deux fois de suite le même trou difficile
	if not chunks.is_empty() and chunks[-1].type >= GRAPPIN:
		w[chunks[-1].type] *= 0.3
	# [SANS FIN VARIÉ 2.9] jamais deux cavernes ni deux catapultes de suite
	if not chunks.is_empty() and chunks[-1].type in [CAVERNE, CATAPULTE]:
		w[chunks[-1].type] = 0.0
	var total := 0.0
	for v in w:
		total += v
	var r := rng.randf() * total
	for i in w.size():
		r -= w[i]
		if r <= 0.0:
			return i
	return SAUT


# -----------------------------------------------------------------------------
#  Un tronçon = une île + le trou qui la suit (+ prises / plafond)
# -----------------------------------------------------------------------------
func _add_chunk(gap_type: int, length: float) -> void:
	var start := _next_start
	var sol = _make_island(start, length)
	# fin réelle de l'île : dernier point de la surface (map_width - UNIT_SIZE ;
	# sol.end_x est le dernier point du CONTOUR, qui revient au coin de départ)
	var end := Vector2(sol.position.x + sol.map_width - UNIT_SIZE, sol.position.y + sol.end_y)
	# difficulté douce : les trous s'allongent un peu avec la distance (max +15 %)
	var hard := clampf(_count / 40.0, 0.0, 1.0)
	var gap := 0.0
	var dy := 0.0          # dénivelé île suivante (+ = plus bas)
	var anchors: Array = []
	var ceiling = null
	var extra: Array = []          # [SANS FIN VARIÉ 2.9] pics, boosts, luge, caverne…
	var deep_y := -INF             # [2.9] point le plus bas (caverne) pour la limite de chute
	next_len_min = 0.0
	match gap_type:
		SAUT:
			gap = rng.randf_range(450.0, 700.0) * (1.0 + 0.15 * hard)
			dy = rng.randf_range(80.0, 220.0)
		GRAND_SAUT:
			gap = rng.randf_range(950.0, 1250.0) * (1.0 + 0.15 * hard)
			dy = rng.randf_range(200.0, 380.0)
		GRAPPIN:
			# arrivée un peu plus HAUTE : même lancé à pleine vitesse, un saut
			# retombe avant (réglé aux bots : le bot « saut seul » échoue)
			gap = rng.randf_range(2300.0, 2700.0)
			dy = -rng.randf_range(150.0, 250.0)
			anchors.append(Vector2(end.x + gap * 0.5, end.y - 600.0))
		GRAPPIN_DOUBLE:
			# trop long pour un saut (> 4000 px) ; arrivée au même niveau ou un
			# peu plus bas, 2e prise près de l'arrivée (2 balanciers coûtent de la
			# vitesse : réglé aux bots)
			gap = rng.randf_range(4000.0, 4500.0)
			dy = rng.randf_range(0.0, 120.0)
			anchors.append(Vector2(end.x + gap * 0.3, end.y - 600.0))
			# [GRAPPIN SANS FREIN PAR DÉFAUT 1.96] 2e prise 1000 px au-dessus
			# de l'île (avant : 600, comme la 1re). Depuis que le grappin garde
			# la vitesse à l'accroche, Pinpouin sort du 1er balancier plus vite
			# et monte jusqu'à la hauteur de l'ancienne 2e prise (~600 px) :
			# il l'accrochait de face, la corde le TIRAIT dans le bloc de glace
			# et il tombait (bot : 1 trou passé sur 13). 400 px plus haut, il
			# arrive toujours SOUS la prise et fait un vrai balancier.
			# Mesuré au bot (endless_bot.gd, trou forcé) : 22/22 avec le
			# nouveau grappin, 21/21 avec l'ancien (option F2 à 0).
			anchors.append(Vector2(end.x + gap * 0.74, end.y - 1000.0))
		GRAPPIN_MONTEE:
			# arrivée BEAUCOUP plus haute : impossible au saut, il faut lâcher
			# la prise dans la remontée du balancier
			gap = rng.randf_range(1600.0, 1900.0)
			dy = -rng.randf_range(420.0, 520.0)
			# prise ~400 px au-dessus de l'île d'arrivée : le grappin TIRE vers
			# elle (traction) ; on lâche en la passant pour être projeté dessus
			anchors.append(Vector2(end.x + gap * 0.55, end.y + dy - 400.0))
		PLAFOND:
			gap = rng.randf_range(3800.0, 4400.0)
			dy = -rng.randf_range(100.0, 200.0)
			ceiling = _make_ceiling(Vector2(end.x - 300.0, end.y - 640.0), gap + 600.0)
		# ---------------------------------------------------- [SANS FIN VARIÉ 2.9]
		PICS:
			# une ou deux rangées de pics sur l'île (à sauter), puis un petit trou
			var nrows := 1 if hard < 0.6 else 2
			for i in nrows:
				var fx: float = lerpf(0.35, 0.75, float(i) / maxf(1.0, nrows - 1.0)) if nrows > 1 else rng.randf_range(0.45, 0.65)
				# jamais là où Pinpouin retombe du trou d'avant
				var sx: float = maxf(start.x + _landing_margin() + 300.0 * i, start.x + (end.x - start.x) * fx)
				sx = minf(sx, end.x - 600.0)
				extra.append(_spikes_on_surface(sol, sx, rng.randf_range(140.0, 220.0)))
			gap = rng.randf_range(450.0, 650.0)
			dy = rng.randf_range(80.0, 200.0)
		BOOST:
			# trois flèches de boost sur la fin de l'île, puis un TRÈS grand trou
			for i in 3:
				var bx: float = end.x - 1500.0 + i * 380.0
				var b = boost_res.instantiate()
				b.position = Vector2(bx, _surf(sol, bx))
				b.rotation = _slope_angle(sol, bx)
				b.boost_strength = 0.55
				b.arrow_scale = 2.0
				b.z_index = 5
				add_child(b)
				extra.append(b)
			# Le trou est calculé d'après le vrai bout de l'île (vu au bot : si le
			# bout descend, un trou fixe devenait impossible même avec le boost) :
			# vol depuis le bout de l'île, dans le sens de la pente, à la vitesse
			# que donnent les boosts (au moins BOOST_EXIT_SPEED), sans saut et
			# en tenant PUMP (gravité ×2) = le vol le plus court possible.
			dy = rng.randf_range(250.0, 400.0)
			var ang: float = _slope_angle(sol, end.x - 40.0)
			var v0 := Vector2(cos(ang), sin(ang)) * BOOST_EXIT_SPEED
			var k := 800.0 * sin(deg_to_rad(10.0)) / (2000.0 * 2000.0)
			var x_short := _fly_until(end, v0, end.y + dy, 1600.0, k)
			gap = clampf(x_short - end.x - 200.0, BOOST_GAP_MIN, BOOST_GAP_MAX)
		CATAPULTE:
			# traîneau sur rail au bout de l'île ; l'île d'arrivée est posée
			# d'après la trajectoire (voir _sled_landing)
			var base_x: float = end.x - 650.0
			var sled = sled_res.instantiate()
			sled.kind = "rail"
			sled.angle_deg = 36.0
			sled.length = 520.0
			sled.end_speed = 2400.0
			sled.entry_radius = 90.0
			sled.position = Vector2(base_x, _surf(sol, base_x))
			add_child(sled)
			extra.append(sled)
			var land := _sled_landing(sled.position, sled.angle_deg, sled.length, sled.end_speed)
			gap = land.x - end.x
			dy = land.y - end.y
			# l'île d'arrivée est plus longue : on peut atterrir loin dessus
			next_len_min = land.len
		TUNNEL:
			# plafond bas qui suit la pente de l'île, pics qui en pendent
			# le tunnel commence loin du bord : Pinpouin arrive du trou d'avant
			# EN L'AIR (vu au bot : il entrait dans les premiers pics en vol)
			var tx0: float = start.x + _landing_margin()
			var tx1: float = maxf(tx0 + 900.0, end.x - 500.0)
			var tun := _make_tunnel(sol, tx0, tx1)
			extra.append_array(tun)
			gap = rng.randf_range(450.0, 650.0)
			dy = rng.randf_range(80.0, 200.0)
		GRAPPIN_SEUL:
			# long vide, trois prises à enchaîner, chacune un peu plus HAUTE que
			# la précédente (après un lâcher on remonte : la prise suivante doit
			# être au-dessus, comme au grappin double). Une prise plus basse
			# avait été essayée : le balancier plongeait si bas que la règle de
			# « chute sans retour » tuait Pinpouin (vu au bot) ; abandonnée.
			# Distances réglées au bot (endless_bot.gd, tronçon forcé).
			dy = rng.randf_range(0.0, 120.0)
			# hauteurs : 1re basse (comme au grappin simple), les suivantes à
			# ~1 000 px (au bot, le lâcher de la 1re fait monter Pinpouin vers
			# -1 300 px : une 2e prise trop proche était prise par-dessus)
			# 1re et 2e prises placées comme au grappin double (validé au bot
			# 22/22), 3e prise 1 500 px plus loin, un peu plus basse que la 2e
			anchors.append(Vector2(end.x + 1275.0, end.y - 600.0))
			anchors.append(Vector2(end.x + 3145.0, end.y - 1000.0))
			anchors.append(Vector2(end.x + 3145.0 + SEUL_STEP, end.y - 1000.0 + SEUL_RISE))
			gap = 3145.0 + SEUL_STEP + rng.randf_range(950.0, 1100.0)
		CAVERNE:
			var cav := _make_cave(end)
			extra.append(cav.node)
			gap = cav.next.x - end.x
			dy = cav.next.y - end.y
			deep_y = cav.deep_y
	for a in anchors:
		var f = fish_res.instantiate()
		f.position = a
		add_child(f)
	var chunk := {
		"index": _count, "type": gap_type, "sol": sol,
		"island_start": start, "island_end": end,
		"gap_end": end.x + gap, "landing_y": end.y + dy,
		"anchors": anchors, "ceiling": ceiling,
		"nodes": [sol] + ([ceiling] if ceiling != null else []) + extra,
		"deep_y": deep_y,
		"spikes": extra.filter(func(n): return n.get_script() == SpikesScript),
	}
	for c in get_children():
		if c.get_scene_file_path().contains("StaticBody2DFish") and not c.has_meta("chunk"):
			c.set_meta("chunk", _count)
			chunk.nodes.append(c)
	chunks.append(chunk)
	_count += 1
	_next_start = Vector2(end.x + gap, end.y + dy)


## Île de glace dont la SURFACE commence exactement en `start`.
func _make_island(start: Vector2, length: float):
	var sol = sol_res.instantiate()
	sol.set_collision_layer(2)          # calque « ground », comme les autres sols
	sol.coeff_pente = island_slope
	sol.noise_octaves = 1
	sol.noise_period = 2600
	sol.noise_persistence = 0.2
	sol.noise_lacunarity = 3
	sol.world_seed = "SANSFIN_%d_%d" % [rng.seed, _count]
	sol.is_boost = false
	sol.is_igloo = true                 # quelques décorations (igloos, glaçons)
	sol.igloo_treshold = 0.01
	sol.is_final_map = false
	sol.map_width = int(length)
	sol.map_height = island_bumps
	sol.h = 300                         # îles flottantes bien épaisses
	sol.position = start
	add_child(sol)                      # _ready du sol : forme calculée ici
	# on remonte / descend l'île pour que sa surface commence pile en start.y
	var s0: float = sol.map_height * sol._noise(0.0)
	sol.position.y -= s0
	return sol


## Plafond de glace presque plat (même recette que les plafonds des Chill).
func _make_ceiling(pos: Vector2, length: float):
	var sol = sol_res.instantiate()
	sol.set_collision_layer(2)
	sol.coeff_pente = 0.0
	sol.noise_octaves = 1
	sol.noise_persistence = 0.2
	sol.noise_lacunarity = 3
	sol.world_seed = "SANSFIN_PLAFOND_%d" % _count
	sol.is_boost = false
	sol.is_igloo = false
	sol.is_final_map = false
	sol.map_width = int(length)
	sol.map_height = 24
	sol.h = 60
	sol.position = pos
	add_child(sol)
	return sol


# =============================================================================
#  [SANS FIN VARIÉ 2.9] Réglages et pièces des nouveaux tronçons
# =============================================================================
## Trou après les flèches de boost (px) : trop long sans le boost (réglé au bot).
@export var BOOST_GAP_MIN: float = 900.0
@export var BOOST_GAP_MAX: float = 1900.0
## Vitesse prudente à la sortie des boosts (mesurée au bot : ~2 500 px/s).
@export var BOOST_EXIT_SPEED: float = 2250.0
## Grappin seul : écart horizontal de la 2e à la 3e prise, et combien la 3e
## est plus basse que la 2e (px).
@export var SEUL_STEP: float = 1500.0
@export var SEUL_RISE: float = 100.0
## Hauteur libre sous les pics du tunnel, au point le plus haut du sol (px).
@export var TUNNEL_CLEAR: float = 340.0
## Longueur mini de l'île suivante (catapulte : on peut atterrir loin)
var next_len_min := 0.0


## Hauteur de la surface d'une île (nœud sol) à l'abscisse monde x.
func _surf(sol, x: float) -> float:
	var lx: float = x - sol.position.x
	return sol.position.y + sol.map_height * sol._noise(lx) + sol.coeff_pente * lx


## Angle de la pente de l'île en x (radians), pour poser pics et boosts à plat.
func _slope_angle(sol, x: float) -> float:
	return atan2(_surf(sol, x + 20.0) - _surf(sol, x - 20.0), 40.0)


## Distance (px) depuis le début de l'île où Pinpouin peut encore être en
## l'air en arrivant du trou d'avant : plus grande après un long vol.
func _landing_margin() -> float:
	if chunks.is_empty():
		return 1400.0
	var prev: int = chunks[-1].type
	if prev in [CATAPULTE, BOOST, GRAND_SAUT, GRAPPIN_MONTEE, CAVERNE]:
		return 2600.0
	return 1500.0


## Rangée de pics posée sur la surface de l'île, centrée en x.
func _spikes_on_surface(sol, x: float, w: float) -> Node2D:
	var sp = SpikesScript.new()
	sp.width = w
	sp.position = Vector2(x, _surf(sol, x) + 4.0)   # base un peu enfoncée dans la neige
	sp.rotation = _slope_angle(sol, x)
	add_child(sp)
	return sp


## Tunnel : plafond (un sol fin) qui suit la pente de l'île de x0 à x1, placé
## pour laisser TUNNEL_CLEAR px sous ses pics au point le plus haut du sol,
## avec des rangées de pics qui pendent tous les 450 à 650 px.
func _make_tunnel(sol, x0: float, x1: float) -> Array:
	var out: Array = []
	var ceil = sol_res.instantiate()
	ceil.set_collision_layer(2)
	ceil.coeff_pente = sol.coeff_pente
	ceil.noise_octaves = 1
	ceil.noise_persistence = 0.2
	ceil.noise_lacunarity = 3
	ceil.world_seed = "SANSFIN_TUNNEL_%d" % _count
	ceil.is_boost = false
	ceil.is_igloo = false
	ceil.is_final_map = false
	ceil.map_width = int(x1 - x0)
	ceil.map_height = 0                 # dessous bien droit (parallèle à la pente)
	ceil.h = 140
	# [SANS FIN 2.9] un plafond n'a ni décor (igloo, glaçons…) ni panneau « ! »
	# posés sur son dessus : ils flotteraient dans le ciel au-dessus du tunnel.
	ceil.decorations_enabled = false
	ceil.show_warning = false
	# sol le plus haut sous le tunnel, ramené au début (la pente est retirée)
	var top_rel := INF
	var xx := x0
	while xx <= x1:
		top_rel = minf(top_rel, _surf(sol, xx) - sol.coeff_pente * (xx - x0))
		xx += 32.0
	var spike_h := 42.0
	# dessous du plafond (sans le bruit, map_height = 0) = position.y + h
	ceil.position = Vector2(x0, top_rel - TUNNEL_CLEAR - spike_h - ceil.h)
	add_child(ceil)
	out.append(ceil)
	var under0: float = ceil.position.y + ceil.h
	var sx := x0 + rng.randf_range(250.0, 400.0)
	while sx < x1 - 200.0:
		var sp = SpikesScript.new()
		sp.width = rng.randf_range(120.0, 220.0)
		sp.spike_h = spike_h
		sp.rotation = PI + atan(sol.coeff_pente)      # pendent du plafond, suivent la pente
		sp.position = Vector2(sx, under0 + sol.coeff_pente * (sx - x0) - 2.0)
		add_child(sp)
		out.append(sp)
		sx += rng.randf_range(450.0, 650.0)
	return out


## Trajectoire d'un lancer de traîneau-catapulte, avec la physique du jeu
## (gravité 800, résistance de l'air k·v², Player.gd). On cherche où l'île
## d'arrivée doit commencer pour que Pinpouin y retombe dans tous les cas :
##  - le plus COURT : PUMP tenu en l'air (gravité ×2) ;
##  - le plus LONG  : gravité normale, en entrant plus vite que la luge.
## Renvoie {x, y : début de l'île (surface), len : longueur mini de l'île}.
func _sled_landing(base: Vector2, angle_deg: float, length: float, speed: float) -> Dictionary:
	var dir := Vector2(cos(deg_to_rad(angle_deg)), -sin(deg_to_rad(angle_deg)))
	var top := base + dir * length
	var drop := rng.randf_range(500.0, 900.0)          # l'île d'arrivée est plus bas
	var land_y := top.y + drop
	var k := 800.0 * sin(deg_to_rad(10.0)) / (2000.0 * 2000.0)
	var x_short := _fly_until(top, dir * speed, land_y, 1600.0, k)
	var x_long := _fly_until(top, dir * (speed + 400.0), land_y, 800.0, k)
	var start_x := x_short - 400.0
	return {"x": start_x, "y": land_y, "len": maxf(island_min, x_long - start_x + 1800.0)}


func _fly_until(p: Vector2, v: Vector2, y_stop: float, g: float, k: float) -> float:
	var dt := 1.0 / 60.0
	for i in 2000:
		var sp := v.length()
		v += (Vector2(0, g) - v * k * sp) * dt
		p += v * dt
		if v.y > 0.0 and p.y >= y_stop:
			break
	return p.x


## Caverne générée (CaveGenerator, comme le Gruyère) collée au bout de l'île :
## une entrée (étage du haut), deux sorties ; 3 colonnes. L'île suivante est
## posée sous la sortie du bas (on y retombe aussi en sortant par le haut).
## Renvoie {node, next : début de l'île suivante, deep_y : point le plus bas}.
func _make_cave(end: Vector2) -> Dictionary:
	var g := CaveGenerator.new()
	g.name = "CaverneSansFin%d" % _count
	g.cave_seed = rng.randi_range(1, 999999)
	g.entry_lanes.assign([0])
	g.exit_lanes.assign([0, 1])
	g.columns = 3
	g.balcony_style = Settings.gruyere_balcony_style
	# le couloir d'entrée commence sur le flanc : on l'aligne sur le bout de l'île
	var flank := Vector2(CaveGenerator.STUB, CaveGenerator.STUB * tan(deg_to_rad(CaveGenerator.STUB_DEG)))
	g.position = end + Vector2(60.0, 10.0) + flank
	add_child(g)                       # _ready : plan + géométrie
	var low: Vector2 = g.position + g.exit_tips[1].pos
	var next := low + Vector2(450.0, 260.0)
	var deep: float = g.position.y + g.node_pos(g.columns, 1).y + 600.0
	_cave_spikes.call_deferred(g)
	return {"node": g, "next": next, "deep_y": deep}


## Pics au sol de quelques galeries de la caverne (étage du haut, couloirs sans
## trou) : posés après la 1re image de physique, par un rayon vers le bas qui
## trouve le vrai sol de la galerie.
func _cave_spikes(g: CaveGenerator) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(g):
		return
	var space := get_world_2d().direct_space_state
	var chunk = null
	for c in chunks:
		if c.nodes.has(g):
			chunk = c
	for t in g.tubes:
		if t.l != 0 or t.get("holds", []).size() > 0 or t.get("deadly", false) or t.has("lip"):
			continue
		if rng.randf() > 0.6:
			continue
		var c0: Vector2 = g.position + g.node_pos(t.c, 0)
		var c1: Vector2 = g.position + g.node_pos(t.c + 1, 0)
		var x: float = lerpf(c0.x, c1.x, rng.randf_range(0.4, 0.6))
		var y_mid: float = lerpf(c0.y, c1.y, (x - c0.x) / (c1.x - c0.x))
		var q := PhysicsRayQueryParameters2D.create(Vector2(x, y_mid - CaveGenerator.TUNNEL_H * 0.5), Vector2(x, y_mid + 400.0), 2)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var sp = SpikesScript.new()
		sp.width = rng.randf_range(130.0, 190.0)
		sp.position = hit.position + Vector2(0, 4.0)
		sp.rotation = Vector2.UP.angle_to(hit.normal)
		add_child(sp)
		if chunk != null:
			chunk.nodes.append(sp)
			chunk.spikes.append(sp)


## Hauteur de la surface d'une île à l'abscisse monde x.
func surface_y(chunk: Dictionary, x: float) -> float:
	var sol = chunk.sol
	var lx: float = x - sol.position.x
	return sol.position.y + sol.map_height * sol._noise(lx) + sol.coeff_pente * lx


# -----------------------------------------------------------------------------
#  Au fil de la partie : fabriquer devant, libérer derrière, limite de chute
# -----------------------------------------------------------------------------
func _physics_process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		return
	var px: float = _player.global_position.x
	# [AVALANCHE 2.39] plusieurs Pinpouin (le joueur + les bots) : le terrain se
	# construit devant le PREMIER et ne s'efface que derrière le DERNIER encore
	# en course (un Pinpouin éliminé porte la méta "av_out"). Sans bots : rien
	# ne change (une seule position, celle du joueur).
	var racers: Array = [_player]
	for b in get_tree().get_nodes_in_group("avalanche_bot"):
		if is_instance_valid(b) and not b.has_meta("av_out"):
			racers.append(b)
	var ahead_x := px
	var behind_x := INF
	for r in racers:
		ahead_x = maxf(ahead_x, r.global_position.x)
		if not r.has_meta("av_out"):
			behind_x = minf(behind_x, r.global_position.x)
	if behind_x == INF:
		behind_x = ahead_x   # tout le monde éliminé (fin de manche) : rien à garder derrière
	while _next_start.x < ahead_x + build_ahead:
		_add_chunk(_pick_type(), maxf(next_len_min, rng.randf_range(island_min, island_max)))
	# [AVALANCHE 2.39] l'avalanche se dessine sur le terrain jusqu'à ~9 000 px
	# derrière son front : on garde un peu plus de terrain derrière le dernier
	var keep := free_behind + (4000.0 if AvalancheMode.active else 0.0)
	while chunks.size() > 2 and chunks[0].gap_end < behind_x - keep:
		for n in chunks[0].nodes:
			if is_instance_valid(n):
				n.queue_free()
		chunks.pop_front()
	# limite de « chute infinie » : sous le trou en cours (le décor descend sans
	# fin, le calcul automatique du pingouin au chargement ne suffit pas)
	var c = chunk_at(px)
	# île où le pingouin glisse en ce moment (pour la réapparition)
	if c != null and _player.is_on_ground and px >= c.island_start.x - 50.0 and px <= c.island_end.x + 50.0:
		last_ground_chunk = c
	if c != null:
		_player.fall_death_y = maxf(maxf(c.island_end.y, c.landing_y), c.get("deep_y", -INF)) + 1400.0
	# [AVALANCHE 2.39] même suivi pour chaque bot (son île, sa limite de chute)
	for b in racers:
		if b == _player:
			continue
		var bx: float = b.global_position.x
		var bc = chunk_at(bx)
		if bc == null:
			continue
		if b.is_on_ground and bx >= bc.island_start.x - 50.0 and bx <= bc.island_end.x + 50.0:
			b.set_meta("endless_chunk", bc)
		b.fall_death_y = maxf(maxf(bc.island_end.y, bc.landing_y), bc.get("deep_y", -INF)) + 1400.0


## Tronçon dont l'île ou le trou contient x (null si avant le départ).
func chunk_at(x: float):
	for c in chunks:
		if x <= c.gap_end:
			return c
	return chunks[-1] if not chunks.is_empty() else null


## [SANS FIN 1.32] Point de réapparition après une chute : début de l'île
## d'avant le trou raté, avec un peu d'élan (Player._pick_respawn_sample).
## [CHUTE COURTE 1.51] vitesse de départ après une réapparition (px/s)
const RESPAWN_SPEED := 1000.0

func respawn_sample(x: float, who = null):
	# l'île de départ du trou raté = la dernière île où il a glissé (en tombant,
	# le pingouin peut dériver sous l'île SUIVANTE : chunk_at(x) la donnerait,
	# et on sauterait le trou raté)
	var c = last_ground_chunk
	# [AVALANCHE 2.39] un bot : SA dernière île (pas celle du joueur)
	if who != null and who != _player:
		c = who.get_meta("endless_chunk", null)
	if c == null or not chunks.has(c):
		c = chunk_at(x)
	if c == null:
		return null
	var rx: float = c.island_start.x + 350.0
	# [AVALANCHE 2.39] dans « Avalanche ! », on repart juste avant le trou raté
	# (900 px avant le bord), plus vite (1 400 px/s) : le début de l'île serait
	# presque toujours DANS l'avalanche (une chute serait toujours éliminatoire)
	if AvalancheMode.active:
		rx = maxf(rx, c.island_end.x - 900.0)
		return {"pos": Vector2(rx, surface_y(c, rx) - 30.0), "vel": Vector2(AvalancheMode.RESPAWN_SPEED, 0.0)}
	# [CHUTE COURTE 1.51] on repart à 1000 px/s (avant : 450) : après une chute,
	# on ne « rame » plus plusieurs secondes pour retrouver de la vitesse
	# (retour de l'équipe : l'attente après une chute était frustrante)
	return {"pos": Vector2(rx, surface_y(c, rx) - 30.0), "vel": Vector2(RESPAWN_SPEED, 0.0)}
