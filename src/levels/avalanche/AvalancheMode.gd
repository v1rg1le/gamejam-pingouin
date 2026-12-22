extends Node
class_name AvalancheMode
# =============================================================================
#  [AVALANCHE 2.39] Mode « Avalanche ! » — semer ses adversaires
# -----------------------------------------------------------------------------
#  Demande de l'équipe (19/12, maquette vidéo validée) :
#   - 2 à 8 joueurs : en Multi (en ligne / Wi-Fi) ou en Solo contre 1 à 7 bots
#     (le joueur choisit combien et leur niveau) ;
#   - un niveau Sans fin (« un peu de tout »), SANS arrivée ;
#   - une avalanche suit les joueurs : elle part 3 s après le GO, va presque à la
#     vitesse du premier (96 %) et ne s'arrête jamais (vitesse minimale qui
#     monte avec le temps) ; À PARTIR D'1 KM, elle réduit lentement l'écart avec
#     le premier, pour être sur lui au bout de 5 km ;
#   - un joueur rattrapé SURFE sur l'avalanche 1,5 s (jauge) : s'il repasse
#     devant (boost de figure, grappin…), il est sauvé — une seule fois par
#     manche ; sinon il est emporté ;
#   - le dernier encore en course gagne la manche ; le premier à 3 manches
#     gagne la partie ;
#   - la caméra reste toujours sur le joueur ; éliminé, il regarde le premier
#     ou choisit qui regarder (◀ ▶) ; contre des bots, « Passer » donne tout de
#     suite le gagnant (le premier de la course à ce moment-là).
#
#  Qui fait quoi :
#   - RaceManager ajoute ce nœud au niveau Sans fin quand AvalancheMode.active ;
#   - ce nœud crée les bots (vrais Pinpouin, Player.tscn avec is_bot = true,
#     joués par KidAssist en « mode bot »), la masse de neige (AvalancheMass) et
#     l'écran (AvalancheHud), fait avancer l'avalanche et compte les manches ;
#   - en Multi, l'hôte est l'arbitre : il calcule l'avalanche et l'envoie aux
#     autres (NetSession._rpc_av_front) ; chaque joueur décide lui-même s'il est
#     rattrapé (sa propre physique) et le dit à tous (NetSession._rpc_av_out) ;
#     l'hôte annonce les manches (NetSession._rpc_av_round) et la fin.
#  Les scores de la partie vivent dans des variables « static » : elles restent
#  quand le niveau est rechargé pour la manche suivante.
# =============================================================================

# --- Réglages (modifiables ici) ---------------------------------------------
const WIN_ROUNDS := 3              # manches à gagner
const PX_PER_M := 55.0             # même échelle que le Sans fin (EndlessScore)
const AV_DELAY := 3.0              # s entre le GO et le départ de l'avalanche
const AV_START_BACK := 2200.0      # px derrière la ligne de départ, au départ
const AV_K := 0.96                 # vitesse = 96 % de celle du premier…
const AV_K_START := 0.82           # … en commençant à 82 % au départ de l'avalanche,
const AV_K_RAMP := 30.0            # pour arriver aux 96 % en 30 s (premières éliminations
                                   # vers 15-20 s, pas dès 8 s : réglé aux bots, 20/12)
const AV_FLOOR0 := 650.0           # … mais jamais moins que ça (px/s) au départ,
const AV_FLOOR_RATE := 6.0         # vitesse minimale qui monte de 6 px/s chaque seconde
const CLOSE_FROM_M := 1000.0       # à partir d'1 km, l'écart avec le premier se réduit…
const CLOSE_TO_M := 5000.0         # … pour être nul à 5 km
const CLOSE_EASE := 1.5            # douceur du rapprochement (1/s)
const SURF_TIME := 1.5             # s de surf avant d'être emporté
const KID_SURF_TIME := 3.0         # mode enfant : surf plus long (il ne tombe jamais)
const ESCAPE_MARGIN := 160.0       # px devant le front pour être « sauvé »
const LOST_BEHIND := 1500.0        # px derrière le front : emporté tout de suite
const RESPAWN_SPEED := 1400.0      # px/s après une chute (EndlessGenerator.respawn_sample)
const COUNTDOWN := 3.0             # Solo : « 3, 2, 1… GO ! »
const BANNER_TIME := 3.5           # s d'affichage du gagnant de la manche
const NET_FRONT_RATE := 0.1        # Multi : l'hôte envoie l'avalanche 10 fois par seconde
# [AVALANCHE 2.41] collisions entre Pinpouin (Settings.avalanche_collision)
const GHOST_ALPHA := 0.6           # « aucune » : les autres un peu transparents…
const OTHERS_Z := 99               # … et dessinés derrière le tien (Pinpouin : z 100)
const BUMP_RADIUS := 70.0          # « bousculade » : deux Pinpouin à moins de 70 px se touchent
const BUMP_SHARE := 0.3            # ils s'échangent 30 % de leur écart de vitesse
const BUMP_POP := 160.0            # petit bond vers le haut (px/s)
const BUMP_COOLDOWN := 0.6         # s avant une nouvelle bousculade entre les deux mêmes
const BUMP_START := 3.0            # rien pendant les 3 premières secondes (départ groupé)

## Noms et couleurs des bots (pas de vrais noms : des choses de la banquise)
const BOT_NAMES := ["Flocon", "Givre", "Grésil", "Igloo", "Morse", "Banquise", "Glaçon"]
const BOT_COLORS := [Color(1.0, 0.45, 0.42), Color(0.45, 0.72, 1.0), Color(0.5, 0.95, 0.55),
	Color(1.0, 0.62, 0.25), Color(0.8, 0.55, 1.0), Color(0.4, 0.95, 0.95), Color(1.0, 0.6, 0.85)]
const ME_COLOR := Color(1.0, 0.85, 0.25)
const LEVEL_NAMES := ["Débutant", "Moyen", "Ninja", "Mélangé"]

# --- État de la PARTIE (static : survit au rechargement du niveau) ----------
static var active := false         # le prochain Sans fin est une partie d'Avalanche
static var net := false            # partie en Multi (sinon : Solo contre des bots)
static var bot_count := 3          # Solo : 1 à 7 bots
static var bot_level := 1          # 0 Débutant, 1 Moyen, 2 Ninja, 3 Mélangé
static var scores := {}            # clé du joueur -> manches gagnées
static var round_no := 1           # manche en cours (1, 2, 3…)
static var prev_game_mode := -1    # mode Chill / Score du joueur, remis en sortant
static var instance: AvalancheMode = null   # la partie en cours (callbacks réseau)
static var test_autoplay := false  # (tests) le joueur est joué par un bot Ninja
static var collision_mode := 0     # [AVALANCHE 2.41] 0 aucune, 1 bousculade (voir Settings)


## Solo : nouvelle partie contre `count` bots de niveau `level`.
static func start_solo(count: int, level: int) -> void:
	active = true
	net = false
	bot_count = clampi(count, 1, 7)
	bot_level = clampi(level, 0, 3)
	scores = {}
	round_no = 1
	collision_mode = Settings.avalanche_collision   # [AVALANCHE 2.41]
	_force_chill()
	Engine.get_main_loop().change_scene_to_file(Menu21.ENDLESS)


## Multi : appelé par NetSession au lancement de chaque manche (kind =
## "avalanche:N", N = n° de manche ; 1 = nouvelle partie).
static func net_round_start(kind: String) -> void:
	active = kind.begins_with("avalanche")
	if not active:
		return
	net = true
	bot_count = 0
	var n := int(kind.get_slice(":", 1)) if kind.contains(":") else 1
	# [AVALANCHE 2.41] "avalanche:N:C" : C = collisions choisies par l'hôte
	collision_mode = int(kind.get_slice(":", 2)) if kind.get_slice_count(":") > 2 else 0
	if n <= 1:
		scores = {}
	round_no = maxi(1, n)
	_force_chill()


## En revenant aux menus : la partie est finie, on remet le mode du joueur.
static func leave() -> void:
	if not active:
		return
	active = false
	net = false
	if prev_game_mode >= 0:
		Settings.game_mode = prev_game_mode
	prev_game_mode = -1


## Pas de chrono, de vies, de fantôme ni de médailles pendant une partie : le
## Sans fin tourne en Chill (sans enregistrer ce choix dans les Options).
static func _force_chill() -> void:
	if prev_game_mode < 0:
		prev_game_mode = Settings.game_mode
	Settings.game_mode = Settings.MODE_CHILL


# --- État de la MANCHE (ce nœud, recréé à chaque manche) --------------------
var _player = null                 # le Pinpouin du joueur
var _gen = null                    # EndlessGenerator
var _racers: Array = []            # un dictionnaire par concurrent (voir _add_racer)
var _out_order: Array = []         # clés dans l'ordre des éliminations
var _mass: Node2D = null           # la masse de neige (AvalancheMass)
var _hud = null                    # l'écran (AvalancheHud)
var _start_x := 0.0
var front_x := 0.0                 # bord avant de l'avalanche (x monde)
var av_speed := 0.0                # sa vitesse (px/s)
var _lead_v := 0.0                 # vitesse lissée du premier
var _prev_lead_x := NAN
var _gap1 := -1.0                  # écart avalanche / premier au passage du 1er km
var _countdown := -1.0             # Solo : s restantes avant le GO
var _go := false                   # la manche a commencé
var t := 0.0                       # s depuis le GO
var _round_over := false
var _banner_t := 0.0
var _winner_key := ""
var _match_over := false
var _net_front := NAN              # Multi (invité) : dernier front reçu de l'hôte
var _net_speed := 0.0
var _net_send_t := 0.0
var spectate_key := ""             # éliminé : qui l'on regarde ("" = le premier)
var _spec_cam: Camera2D = null


func _ready() -> void:
	instance = self
	name = "AvalancheMode"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_player = get_tree().get_first_node_in_group("player")
	_gen = get_tree().get_first_node_in_group("endless")
	_start_x = _player.global_position.x if _player != null else 250.0
	front_x = _start_x - AV_START_BACK
	# --- le joueur
	var my_key := _my_key()
	_add_racer(my_key, _my_name(), ME_COLOR, _player, "me")
	# --- Solo : les bots, posés juste derrière le joueur sur la 1re île
	if not net:
		for i in bot_count:
			_spawn_bot(i)
	if test_autoplay:
		_autoplay_player()
	_setup_collisions()
	# --- la masse de neige, derrière le terrain (le décor du devant la cache en bas)
	_mass = preload("res://src/levels/avalanche/AvalancheMass.gd").new()
	_mass.mode = self
	get_parent().add_child.call_deferred(_mass)
	# --- l'écran
	_hud = preload("res://src/levels/avalanche/AvalancheHud.gd").new()
	_hud.mode = self
	get_parent().add_child.call_deferred(_hud)
	# --- Solo : « 3, 2, 1… GO ! » (en Multi, c'est le décompte de l'hôte)
	if not net:
		_countdown = COUNTDOWN
		_freeze_all(true)
	print("[AVALANCHE] manche %d : %d concurrents (%s)" % [round_no, _racers.size(), "Multi" if net else "Solo, bots " + LEVEL_NAMES[bot_level]])


func _exit_tree() -> void:
	if instance == self:
		instance = null


# =============================================================================
#  Concurrents
# =============================================================================
func _my_key() -> String:
	return ("p%d" % NetSession.my_id()) if net else "me"


func _my_name() -> String:
	# [GRAPPIN AUTO 2.42] ⚓ après le nom quand on joue avec le grappin automatique
	var mark: String = (" " + NetSession.HOOK_AUTO_ICON) if Settings.hook_auto != Settings.HOOK_AUTO_OFF else ""
	if net:
		return (NetSession.player_name if NetSession.player_name != "" else "Toi") + mark
	return "Toi" + mark


## Un concurrent : clé (scores), nom, couleur, nœud (Player ou RemotePenguin),
## sorte ("me", "bot", "remote"), état ("run", "surf", "out").
func _add_racer(key: String, n: String, col: Color, node, kind: String, brain = null) -> Dictionary:
	var r := {"key": key, "name": n, "col": col, "node": node, "kind": kind, "brain": brain,
		"state": "run", "surf_t": 0.0, "saved": false, "tag": "", "tag_t": 0.0, "tag_col": Color.WHITE}
	_racers.append(r)
	if not scores.has(key):
		scores[key] = 0
	return r


func _spawn_bot(i: int) -> void:
	var bot = load("res://src/actors/Player.tscn").instantiate()
	bot.is_bot = true                  # avant add_child : lu dans Player._ready
	# caméra éteinte AVANT d'entrer dans l'arbre (sinon Godot peut essayer d'en
	# faire la caméra courante au changement de manche)
	var bcam: Camera2D = bot.get_node_or_null("Camera2D")
	if bcam != null:
		bcam.enabled = false
	bot.name = "Bot%d" % (i + 1)
	var x := _start_x - 40.0 - 26.0 * (i + 1)
	var y: float = (_gen.surface_y(_gen.chunks[0], x) - 60.0) if _gen != null else _player.global_position.y
	get_parent().add_child(bot)
	bot.global_position = Vector2(x, y)
	bot.last_safe_position = bot.global_position
	# le cerveau : le pilote automatique en « mode bot »
	var brain = preload("res://src/ui/race/KidAssist.gd").new()
	var lvl: int = bot_level if bot_level < 3 else [0, 1, 2, 1, 2, 0, 1][i % 7]   # Mélangé
	brain.setup_bot(bot, lvl, randi())
	brain.name = "Cerveau%d" % (i + 1)
	get_parent().add_child(brain)
	_add_racer("bot%d" % i, BOT_NAMES[i % BOT_NAMES.size()], BOT_COLORS[i % BOT_COLORS.size()], bot, "bot", brain)


## [AVALANCHE 2.41] Collisions entre Pinpouin.
## Le Pinpouin du joueur garde, dans les niveaux, un masque de collision qui
## comprend le calque « player » (réglage d'origine des scènes, collision_mask
## = 7, pour se poser sur d'anciens objets restés sur ce calque) : il HEURTAIT
## les bots (calque « player ») et s'arrêtait net en leur rentrant dedans par
## derrière (mesuré : 1 500 → 0 px/s), pendant qu'eux le traversaient
## (masque 6). Correction : tous les Pinpouin d'une partie s'ignorent entre
## eux (add_collision_exception_with), et les bots prennent le même masque
## que le joueur (ils se posent sur les mêmes objets que lui). Le contact
## entre Pinpouin n'existe donc plus que par la « bousculade » (_update_bumps),
## si elle est choisie.
func _setup_collisions() -> void:
	var bodies: Array = []
	for r in _racers:
		if r.kind in ["me", "bot"] and is_instance_valid(r.node):
			bodies.append(r.node)
	for i in bodies.size():
		for j in range(i + 1, bodies.size()):
			bodies[i].add_collision_exception_with(bodies[j])
			bodies[j].add_collision_exception_with(bodies[i])
	for r in _racers:
		if r.kind == "bot" and is_instance_valid(r.node):
			r.node.collision_mask = _player.collision_mask
			if collision_mode == Settings.AV_COLLISION_NONE:
				r.node.modulate.a = GHOST_ALPHA
				r.node.z_index = OTHERS_Z


var _bump_cd := {}                 # « clé1|clé2 » -> s restantes avant une autre bousculade

## [AVALANCHE 2.41] Bousculade : deux Pinpouin qui se touchent s'échangent
## BUMP_SHARE de leur écart de vitesse (le plus rapide ralentit, le plus lent
## est poussé) et font un petit bond. Jamais de chute : seule la vitesse
## change. Chaque jeu ne s'occupe que de SES Pinpouin (le joueur, et les bots
## en Solo), avec la position qu'il voit des autres : en Multi, les deux
## joueurs font chacun leur moitié du choc, sans serveur.
func _update_bumps(delta: float) -> void:
	for k in _bump_cd.keys():
		_bump_cd[k] -= delta
		if _bump_cd[k] <= 0.0:
			_bump_cd.erase(k)
	# vitesse de chacun (estimée pour les autres joueurs du Multi)
	for r in _racers:
		var x := racer_x(r)
		if r.kind == "remote":
			r["vx"] = lerpf(float(r.get("vx", 0.0)), (x - float(r.get("px", x))) / maxf(delta, 0.0001), 0.3)
		elif is_instance_valid(r.node):
			r["vx"] = r.node._velocity.x
		r["px"] = x
	if collision_mode != Settings.AV_COLLISION_BUMP or t < BUMP_START:
		return
	var al := alive()
	for i in al.size():
		for j in range(i + 1, al.size()):
			var a: Dictionary = al[i]
			var b: Dictionary = al[j]
			var la: bool = a.kind in ["me", "bot"]
			var lb: bool = b.kind in ["me", "bot"]
			if not la and not lb:
				continue
			if not is_instance_valid(a.node) or not is_instance_valid(b.node):
				continue
			var pa: Vector2 = a.node.global_position
			var pb: Vector2 = b.node.global_position
			if pa.distance_to(pb) > BUMP_RADIUS:
				continue
			var key: String = a.key + "|" + b.key
			if _bump_cd.has(key):
				continue
			var va: float = a.vx
			var vb: float = b.vx
			# seulement s'ils se rapprochent (sinon ils se séparent déjà)
			if (pb.x - pa.x) * (va - vb) <= 0.0:
				continue
			_bump_cd[key] = BUMP_COOLDOWN
			var dv := (vb - va) * BUMP_SHARE
			if la:
				_bump_one(a, dv)
			if lb:
				_bump_one(b, -dv)


func _bump_one(r: Dictionary, dv: float) -> void:
	var p = r.node
	if p._respawning or p.sled_ride != null:
		return
	p._velocity.x += dv
	p._velocity.y = minf(p._velocity.y, -BUMP_POP)
	if r.kind == "me":
		Sfx.play("atterrissage", -6.0, 1.3)
		GameFeel.vibrate(70, 0.4)


## (tests) le joueur est joué par un cerveau Ninja, comme un bot.
func _autoplay_player() -> void:
	_player.inp.bot = true
	var brain = preload("res://src/ui/race/KidAssist.gd").new()
	brain.setup_bot(_player, 2, 7)
	get_parent().add_child.call_deferred(brain)
	_racers[0]["brain"] = brain


## Multi : les autres joueurs (RemotePenguin), ajoutés dès leur 1er état reçu.
func _sync_remotes() -> void:
	for id in RaceManager._remotes:
		var node = RaceManager._remotes[id]
		if node == null or not is_instance_valid(node):
			continue
		var key := "p%d" % id
		if _find(key).is_empty():
			var n: String = NetSession.display_name(id)   # [GRAPPIN AUTO 2.42] « nom ⚓ »
			var r := _add_racer(key, n, _remote_color(id), node, "remote")
			if collision_mode == Settings.AV_COLLISION_NONE:
				node.modulate.a = GHOST_ALPHA   # [AVALANCHE 2.41] les autres, un peu transparents
				node.z_index = OTHERS_Z
			if _go and t > AV_DELAY and node.global_position.x < front_x:
				r.state = "out"   # arrivé en retard, déjà derrière l'avalanche
	# joueurs partis : éliminés
	for r in _racers:
		if r.kind == "remote" and r.state != "out" and not is_instance_valid(r.node):
			_eliminate(r, false)


static func _remote_color(id: int) -> Color:
	var cols: Array = preload("res://src/ui/race/RemotePenguin.gd").COLORS
	return cols[id % cols.size()]


func _find(key: String) -> Dictionary:
	for r in _racers:
		if r.key == key:
			return r
	return {}


func racers() -> Array:
	return _racers


func alive() -> Array:
	return _racers.filter(func(r): return r.state != "out")


func me() -> Dictionary:
	return _racers[0] if not _racers.is_empty() else {}


func racer_x(r: Dictionary) -> float:
	if r.node == null or not is_instance_valid(r.node):
		return -INF
	return r.node.global_position.x


## Le premier encore en course (ou {}).
func leader() -> Dictionary:
	var best := {}
	var bx := -INF
	for r in alive():
		var x := racer_x(r)
		if x > bx:
			bx = x
			best = r
	return best


func meters(x: float) -> float:
	return (x - _start_x) / PX_PER_M


func is_go() -> bool:
	return _go


func countdown_left() -> float:
	return _countdown


func round_over() -> bool:
	return _round_over


func winner_key() -> String:
	return _winner_key


func match_over() -> bool:
	return _match_over


func surf_time_for(r: Dictionary) -> float:
	return KID_SURF_TIME if (r.kind == "me" and Settings.kid_mode) else SURF_TIME


func _freeze_all(on: bool) -> void:
	for r in _racers:
		if r.kind in ["me", "bot"] and is_instance_valid(r.node):
			if on:
				_put_on_ground(r.node)
			r.node.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
		if r.brain != null and is_instance_valid(r.brain):
			r.brain.bot_active = not on


## Avant le décompte : Pinpouin posé sur la piste, grappin rangé (même chose
## que RaceManager._freeze_player_for_start en Multi : figé dès sa 1re image,
## il restait en l'air avec la chaîne du grappin pendue sous lui).
func _put_on_ground(p) -> void:
	if p.chain != null:
		p.chain.visible = false
	var space: PhysicsDirectSpaceState2D = p.get_world_2d().direct_space_state
	var q := PhysicsRayQueryParameters2D.create(p.global_position + Vector2(0, -200), p.global_position + Vector2(0, 4000), p.collision_mask, [p.get_rid()])
	var hit := space.intersect_ray(q)
	if hit.is_empty() or hit.normal.y > -0.5:
		return
	p.global_position = hit.position + hit.normal * 11.0
	p.rotation = hit.normal.angle() + PI / 2.0
	p._velocity = Vector2.ZERO


# =============================================================================
#  Image par image
# =============================================================================
func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if net:
		_sync_remotes()
	# --- départ
	if not _go:
		if net:
			if RaceManager.racing:
				_start_go()
		else:
			_countdown -= delta
			if _countdown <= 0.0:
				_countdown = -1.0
				_freeze_all(false)
				_start_go()
		return
	t += delta
	_update_front(delta)
	_update_bumps(delta)   # [AVALANCHE 2.41]
	if not _round_over:
		_update_racers(delta)
		if not net or NetSession.is_host():
			_check_round_end()
	else:
		_banner_t += delta
		if _banner_t >= BANNER_TIME and not _match_over:
			_after_banner()
	_update_spectator(delta)
	for r in _racers:
		r.tag_t = maxf(0.0, r.tag_t - delta)


func _start_go() -> void:
	_go = true
	t = 0.0
	for r in _racers:
		if r.brain != null and is_instance_valid(r.brain):
			r.brain.bot_active = true


## L'avalanche : Solo et hôte la calculent ; un invité suit celle de l'hôte.
func _update_front(delta: float) -> void:
	var prev := front_x
	if net and not NetSession.is_host():
		if not is_nan(_net_front):
			# entre deux paquets : on avance à la vitesse annoncée, en se
			# recalant doucement sur la dernière position reçue
			_net_front += _net_speed * delta
			front_x = lerpf(front_x + _net_speed * delta, _net_front, 1.0 - exp(-6.0 * delta))
	else:
		var ld := leader()
		var lx: float = racer_x(ld) if not ld.is_empty() else front_x
		if is_nan(_prev_lead_x):
			_prev_lead_x = lx
		var lv := clampf((lx - _prev_lead_x) / maxf(delta, 0.0001), 0.0, 4000.0)
		_prev_lead_x = lx
		_lead_v = lerpf(_lead_v, lv, 1.0 - exp(-delta / 0.8))
		if t >= AV_DELAY:
			var k_lead := lerpf(AV_K_START, AV_K, clampf((t - AV_DELAY) / AV_K_RAMP, 0.0, 1.0))
			var v := maxf(AV_FLOOR0 + AV_FLOOR_RATE * (t - AV_DELAY), k_lead * _lead_v)
			front_x += v * delta
			# à partir d'1 km : l'écart avec le premier fond peu à peu (nul à 5 km)
			var d := meters(lx)
			if d >= CLOSE_FROM_M and not ld.is_empty():
				if _gap1 < 0.0:
					_gap1 = maxf(lx - front_x, 0.0)
				var k := clampf(1.0 - (d - CLOSE_FROM_M) / (CLOSE_TO_M - CLOSE_FROM_M), 0.0, 1.0)
				var target := lx - _gap1 * k
				if target > front_x:
					front_x = lerpf(front_x, target, 1.0 - exp(-CLOSE_EASE * delta))
		if net:
			_net_send_t -= delta
			if _net_send_t <= 0.0:
				_net_send_t = NET_FRONT_RATE
				NetSession.av_send_front(front_x, av_speed)
	av_speed = (front_x - prev) / maxf(delta, 0.0001)


## Rattrapé ? surf ? sauvé ? emporté ? (chacun décide pour SES Pinpouin :
## le Solo pour tous, en Multi chaque joueur pour lui-même)
func _update_racers(delta: float) -> void:
	if t < AV_DELAY:
		return
	for r in _racers:
		if r.state == "out":
			continue
		var x := racer_x(r)
		var local: bool = r.kind in ["me", "bot"]
		if not local:
			# Multi : on montre seulement le surf des autres (c'est leur jeu qui décide)
			r.state = "surf" if x < front_x else "run"
			continue
		match r.state:
			"run":
				if x < front_x:
					r.state = "surf"
					r.surf_t = 0.0
					if r.kind == "me":
						GameFeel.vibrate(220, 0.7)
			"surf":
				r.surf_t += delta
				var p = r.node
				# porté par la neige : il ne recule pas plus vite que l'avalanche
				if is_instance_valid(p) and not p._respawning and p.sled_ride == null:
					p._velocity.x = maxf(p._velocity.x, av_speed * 0.97)
				if x > front_x + ESCAPE_MARGIN and not r.saved:
					r.state = "run"
					r.saved = true
					_tag(r, "SAUVÉ\u202f!", Color(1.0, 0.55, 0.85))
				elif r.surf_t >= surf_time_for(r) or x < front_x - LOST_BEHIND:
					_eliminate(r, true)


func _tag(r: Dictionary, text: String, col: Color) -> void:
	r.tag = text
	r.tag_col = col
	r.tag_t = 1.8


## Emporté : le Pinpouin disparaît dans la neige ; le joueur devient spectateur.
func _eliminate(r: Dictionary, announce: bool) -> void:
	if r.state == "out":
		return
	r.state = "out"
	_out_order.append(r.key)
	_tag(r, "EMPORTÉ\u202f!", Color.WHITE)
	if r.brain != null and is_instance_valid(r.brain):
		r.brain.bot_active = false
	if r.kind == "remote" and is_instance_valid(r.node):
		r.node.modulate.a = 0.0   # Multi : son Pinpouin disparaît aussi chez nous
	if r.kind in ["me", "bot"] and is_instance_valid(r.node):
		var p = r.node
		p.set_meta("av_out", true)
		p.chain.release()
		var tw: Tween = p.create_tween()
		tw.tween_property(p, "modulate:a", 0.0, 0.5)
		# (référence faible : si la manche suivante est lancée pendant le fondu,
		# le Pinpouin est déjà libéré, et le fondu ne doit plus y toucher)
		var wr: WeakRef = weakref(p)
		tw.tween_callback(func():
			var q = wr.get_ref()
			if q != null:
				q.visible = false
				q.process_mode = Node.PROCESS_MODE_DISABLED)
	if r.kind == "me":
		GameFeel.vibrate(400, 0.9)
		if net and announce:
			NetSession.av_report_out()
	print("[AVALANCHE] %s emporté (manche %d, t=%.1f s)" % [r.name, round_no, t])


## Solo / hôte : un seul encore en course → il gagne la manche.
func _check_round_end() -> void:
	if _racers.size() < 2:
		# seul (Multi abandonné par les autres) : la manche ne finit qu'à sa chute
		if not alive().is_empty():
			return
	var al := alive()
	if al.size() > 1:
		return
	var w: String = al[0].key if al.size() == 1 else (_out_order[-1] if not _out_order.is_empty() else _racers[0].key)
	_declare_round(w)


## « Passer » (Solo, joueur éliminé, il ne reste que des bots) : le premier
## de la course à ce moment-là gagne la manche, tout de suite.
func skip_round() -> void:
	if net or _round_over:
		return
	var ld := leader()
	if ld.is_empty():
		return
	_declare_round(ld.key)


func _declare_round(w: String) -> void:
	scores[w] = int(scores.get(w, 0)) + 1
	var over: bool = int(scores[w]) >= WIN_ROUNDS
	if net:
		NetSession.av_round_end(w, scores, over)   # → on_net_round chez tous (et ici)
	else:
		_show_round(w, over)


func _show_round(w: String, over: bool) -> void:
	_round_over = true
	_winner_key = w
	_banner_t = 0.0
	_match_over = false
	_pending_match_over = over
	var r := _find(w)
	print("[AVALANCHE] manche %d gagnée par %s (%s)" % [round_no, r.get("name", w), str(scores)])


var _pending_match_over := false

## Après le bandeau : manche suivante, ou fin de la partie.
func _after_banner() -> void:
	if _pending_match_over:
		_match_over = true
		if _hud != null and is_instance_valid(_hud):
			_hud.show_match_end()
		if net and NetSession.is_host():
			get_tree().create_timer(6.0).timeout.connect(func(): NetSession.av_back_to_lobby(final_ranking()))
		return
	_banner_t = -INF   # une seule fois
	round_no += 1
	if net:
		if NetSession.is_host():
			NetSession.start_race(Menu21.ENDLESS, Settings.MODE_CHILL, "avalanche:%d:%d" % [round_no, collision_mode])
	else:
		get_tree().reload_current_scene()


## Classement de la partie : [[nom, clé, manches], …], le plus de manches d'abord.
func final_ranking() -> Array:
	var arr := []
	for r in _racers:
		arr.append([r.name, r.key, int(scores.get(r.key, 0))])
	arr.sort_custom(func(a, b): return a[2] > b[2])
	return arr


## Solo : nouvelle partie, mêmes bots.
func replay() -> void:
	scores = {}
	round_no = 1
	get_tree().reload_current_scene()


## Solo : retour au menu Solo.
func quit_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://src/screens/LevelSelectionScreen.tscn")


# =============================================================================
#  Spectateur (joueur éliminé)
# =============================================================================
func spectating() -> bool:
	return not _racers.is_empty() and _racers[0].state == "out"


func spectate_target() -> Dictionary:
	var r := _find(spectate_key)
	if r.is_empty() or r.state == "out":
		return leader()
	return r


## ◀ / ▶ : concurrent précédent / suivant (parmi ceux encore en course).
func spectate_cycle(dir: int) -> void:
	var al := alive()
	if al.is_empty():
		return
	var cur := spectate_target()
	var i: int = maxi(0, al.find(cur))
	spectate_key = al[(i + dir + al.size()) % al.size()].key


func _update_spectator(delta: float) -> void:
	if not spectating():
		return
	if _spec_cam == null:
		_spec_cam = Camera2D.new()
		_spec_cam.zoom = _player.camera.zoom if _player.camera != null else Vector2(0.6, 0.6)
		_spec_cam.global_position = _player.global_position
		get_parent().add_child(_spec_cam)
		_spec_cam.make_current()
	var tgt := spectate_target()
	if not tgt.is_empty() and is_instance_valid(tgt.node):
		_spec_cam.global_position = _spec_cam.global_position.lerp(tgt.node.global_position + Vector2(300, -120), 1.0 - exp(-5.0 * delta))
	if _spec_cam.is_inside_tree() and not _spec_cam.is_current():
		_spec_cam.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if not spectating() or _round_over:
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("move_left"):
		spectate_cycle(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("move_right"):
		spectate_cycle(1)
		get_viewport().set_input_as_handled()


# =============================================================================
#  Multi (appelé par NetSession)
# =============================================================================
static func on_net_front(f: float, v: float) -> void:
	if instance != null and not NetSession.is_host():
		if is_nan(instance._net_front):
			instance.front_x = f
		instance._net_front = f
		instance._net_speed = v


static func on_net_out(id: int) -> void:
	if instance == null:
		return
	var r := instance._find("p%d" % id)
	if not r.is_empty() and r.state != "out":
		instance._eliminate(r, false)


static func on_net_round(w: String, sc: Dictionary, over: bool) -> void:
	scores = sc.duplicate()
	if instance != null:
		instance._show_round(w, over)
