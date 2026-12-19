extends CanvasLayer
# =============================================================================
#  [MODE ENFANT 1.23] Aide de jeu pour les petits (Options → « Mode enfant »)
# -----------------------------------------------------------------------------
#  ORIGINE : le « test enfant » de la 1.22 (bot qui tapote l'écran au hasard,
#  68 parties) a montré qu'un enfant qui ne comprend pas ▶ / PUMP s'arrête sur
#  du plat ou dans un creux et reste parfois plus de 2 minutes sans avancer :
#  sur Flat, Corridor et Hook you fool !, 1 enfant sur 30 arrivait au bout.
#
#  CE QUE FAIT CE NŒUD (seulement si Settings.kid_mode est activé) :
#   1. POUSSÉE AUTOMATIQUE : au sol, si le pingouin va moins vite que
#      KID_PUSH_SPEED vers la droite et que l'enfant n'appuie pas sur ◀, il
#      est poussé doucement vers l'avant (KID_PUSH_ACCEL px/s²), comme si on
#      tenait ▶. Il ne pousse jamais au-delà de KID_PUSH_SPEED : les pentes,
#      le pump et le grappin restent les seuls moyens d'aller vite.
#   2. COUP DE POUCE DANS LES CREUX : si malgré la poussée le pingouin n'a
#      pas avancé depuis KID_STUCK_TIME secondes (creux trop profond), on lui
#      donne une petite impulsion vers l'avant et vers le haut.
#   3. AIDE VISUELLE : après KID_HINT_DELAY secondes sans avancer, des cercles
#      jaunes clignotent autour des boutons ▶ et PUMP (en tactile), ou un
#      message rappelle les touches (clavier / manette).
#   4. PONT MAGIQUE : après KID_GAP_DEATHS chutes de suite dans le même trou
#      (le test enfant tombait jusqu'à 50 fois sur « Hook you fool ! », où il
#      faut le grappin), Pinpouin réapparaît sur l'île suivante, avec un petit
#      message « Coup de pouce ! ».
#
#   5. [PILOTE AUTO 2.0] PILOTE AUTOMATIQUE (option « Mode enfant : pilote
#      automatique », activée par défaut) : souhait de l'équipe (« un bot de
#      niveau moyen qui prend le relais, ne tombe jamais, avec des temps entre
#      l'argent et l'or »). Après PILOT_DELAY s sans aucune touche (écran,
#      clavier, manette), le pilote joue à la place de l'enfant :
#       - il avance (dans le sens du niveau), PUMP dans les descentes ;
#       - une figure quand le vol est long, pendant le bonus du half-pipe
#         d'arrivée (en course, le boost des figures le rendait plus rapide
#         que l'or) ;
#       - au-dessus d'un trou, grappin sur la prise devant, lâché dans la
#         remontée du balancier (comme le bot « bon joueur » des médailles) ;
#       - il ne tombe JAMAIS : si, en l'air, plus rien ne peut le rattraper
#         (ni sol sur sa trajectoire, ni prise), il est posé tout de suite de
#         l'autre côté du trou (« Coup de pouce ! »), sans chute ni réapparition ;
#       - coincé (L'Œuf, cavernes du Gruyère : routes au grappin qu'il ne
#         sait pas faire), il passe au point de passage suivant après
#         PILOT_RESCUE_TIME s au lieu de KID_COURSE_RESCUE_TIME. Une course
#         où le pilote a sauté un passage ne compte ni pour le record, ni
#         pour la médaille (RaceManager.pilot_skipped) : elle est plus courte ;
#       - jamais dans le tuto (les ateliers sont faits pour apprendre).
#      [PILOTE AUTO 2.16] Il sait maintenant GRIMPER AU GRAPPIN (L'Œuf, cavernes
#      du Gruyère, partout où il reste coincé sous une prise) : voir l'en-tête
#      « ESCALADE » plus bas. Il ne saute un passage qu'en dernier recours.
#      Un bandeau « Pilote automatique — touche pour reprendre » reste affiché.
#      Le moindre appui de l'enfant lui rend la main tout de suite.
#      « Niveau moyen » : il PUMP moins souvent qu'un bon joueur
#      (PILOT_PUMP_MIN_VY) ; temps mesurés au bot (voir MIGRATION_GODOT4.md,
#      section 112).
#
#  Créé par RaceManager au début de chaque niveau (solo uniquement : jamais
#  en multijoueur, ce serait un avantage injuste). Le joueur garde la main sur
#  tout : la poussée s'arrête dès qu'il appuie sur ◀, qu'il est en l'air ou
#  accroché au grappin.
#  Les zones de toucher plus larges des boutons sont gérées directement dans
#  TouchControls._button_at() (même réglage Settings.kid_mode).
# =============================================================================

const KID_PUSH_SPEED := 650.0     # px/s : vitesse visée par la poussée auto (◀▶ « normal » = 500)
const KID_PUSH_ACCEL := 420.0     # px/s² : douceur de la poussée
const KID_STUCK_TIME := 4.0       # s sans avancer avant le coup de pouce
const KID_STUCK_KICK := Vector2(550, -420)   # impulsion du coup de pouce (avant + haut)
const KID_HINT_DELAY := 6.0       # s sans avancer avant d'afficher l'aide visuelle
const PROGRESS_STEP := 150.0      # px : avancer de ça « compte » comme un progrès
const KID_GAP_DEATHS := 2         # chutes de suite au même trou avant le « pont magique »
const SAME_GAP_RANGE := 400.0     # px : deux chutes dont le trou commence au même endroit = même trou
const LAND_SEARCH := 6000.0       # px : distance max où l'on cherche l'île suivante
const KID_COURSE_RESCUE_TIME := 15.0   # [ŒUF 1.59] s sans avancer avant d'aller au point de passage suivant

var player = null                 # le pingouin (Player.gd), donné par setup()
var _best_x := -INF               # x le plus à droite atteint
var _still_time := 0.0            # temps depuis le dernier progrès
var _kick_cooldown := 0.0         # évite d'enchaîner les coups de pouce
var _hint_time := 0.0             # horloge du clignotement
var _canvas: Control              # zone de dessin de l'aide visuelle
var _label: Label                 # message clavier / manette
var _gap_deaths := 0              # chutes de suite au même endroit
var _gap_x := -INF                # x du bord du trou de la dernière chute
var _gap_y := 0.0                 # hauteur de la piste au bord de ce trou
var _bridge_pending := false      # téléporter après la prochaine réapparition
var _toast: Label                 # message « Coup de pouce ! »
var _fall_from_x := -INF          # [RÈGLES 1.90] x du dernier endroit sûr avant la chute
var _toast_time := 0.0

# --- [PILOTE AUTO 2.0] ---------------------------------------------------------
const PILOT_DELAY := 3.0           # s sans toucher avant que le pilote prenne la main
const PILOT_PUMP_MIN_VY := 120.0   # PUMP seulement si l'on descend plus vite que ça (bon joueur : 30) ; 160 : Hook you fool juste au-dessus de l'argent
const PILOT_TRICK_AIR := 1.2       # s de vol prévues au moins pour lancer une figure
const PILOT_RESCUE_TIME := 6.0     # s sans avancer avant le point de passage suivant (au lieu de 15)
const PILOT_HOOK_MIN := 350.0      # distance de la prise visée (comme le bot des médailles)
const PILOT_HOOK_MAX := 1150.0
const PILOT_RELEASE_DX := 250.0    # on lâche une fois la prise dépassée de ça, en remontant
const PILOT_ACTIONS := ["move_right", "move_left", "pump", "trix", "hook", "jump"]
var pilot := false                 # le pilote joue en ce moment ?
var _idle_t := 0.0                 # temps depuis le dernier appui de l'enfant
var _pilot_badge: Label            # bandeau « Pilote automatique… »
var _hook_target = null            # prise visée au grappin (Vector2 depuis la 2.16, avant : nœud)
var _hook_t := 0.0
var _tricked := false              # figure déjà lancée pendant ce vol
var _holds: Array = []             # prises « poisson » du niveau (relevées une fois)


## [RÈGLES 1.90] Le niveau a-t-il des ponts magiques posés à la main ?
## (le générateur des niveaux du créateur, s'il en a au moins un ; sinon null)
# =============================================================================
#  [AVALANCHE 2.39] MODE BOT : le pilote joue un Pinpouin bot
# -----------------------------------------------------------------------------
#  Pour le mode « Avalanche ! » (Solo contre 1 à 7 bots), chaque bot est un vrai
#  Pinpouin (Player.tscn, is_bot = true) joué par CE pilote, qui sait déjà
#  avancer, PUMP dans les descentes, se balancer et grimper au grappin.
#  Différences avec le pilote du mode enfant :
#   - il appuie sur la manette du bot (bot_inp, PlayerInput.gd) et pas sur les
#     touches du jeu (_press / _release ci-dessous ; pour le joueur, rien ne
#     change : ce sont toujours Input.action_press / action_release) ;
#   - il joue tout de suite et tout le temps (bot_active), sans écran, sans
#     bandeau, sans « Coup de pouce ! » ni pont magique : un bot peut tomber ;
#   - il SAUTE au bord des îles du Sans fin et au-dessus des pics (le pilote du
#     mode enfant comptait sur le pont magique) ;
#   - son niveau (bot_level) : 0 Débutant (saute un peu au hasard, vise moins
#     bien, oublie souvent PUMP), 1 Moyen, 2 Ninja (PUMP comme un bon joueur,
#     vise juste, figures pendant les longs vols pour le boost).
# =============================================================================
var bot_inp: PlayerInput = null    # manette du bot (null : pilote du joueur, comme avant)
var bot_level := 1                 # 0 Débutant, 1 Moyen, 2 Ninja
var bot_active := false            # posé par AvalancheMode (GO… élimination)
var _bot_rng := RandomNumberGenerator.new()
var _bot_jump_hold := 0.0          # s restantes d'appui sur SAUT
var _bot_lazy_t := 0.0             # s restantes sans PUMP (Débutant / Moyen : il « oublie »)
var _bot_lazy_next := 1.0
var _bot_jump_off := 0.0           # décalage du saut pour l'île en cours (px, + = trop tôt)
var _bot_jump_island := -1
var _bot_tricked := false         # figure déjà lancée pendant ce vol (Ninja)
const BOT_LAZY := [0.55, 0.25, 0.0]          # part du temps sans PUMP, par niveau (le reste du temps : PUMP dès que ça descend)
const BOT_AIM_NOISE := [16.0, 6.0, 0.0]    # erreur de visée du grappin (degrés)
const BOT_JUMP_NOISE := [180.0, 70.0, 10.0]   # erreur sur le moment du saut (px)
const BOT_TRICKS := false                    # Ninja : figures pendant les longs vols (voir _bot_physics)
const BOT_PUMP_VY := [25.0, 15.0, 5.0]       # PUMP en descendant plus vite que ça (comme un joueur : presque toujours)


## Appuie sur une action : la manette du bot, ou les touches du jeu (joueur).
func _press(action: String) -> void:
	if bot_inp != null:
		bot_inp.press(action)
	else:
		Input.action_press(action)


## Lâche une action : la manette du bot, ou les touches du jeu (joueur).
func _release(action: String) -> void:
	if bot_inp != null:
		bot_inp.release(action)
	else:
		Input.action_release(action)


## [AVALANCHE 2.39] Fait de ce pilote le cerveau d'un Pinpouin bot.
func setup_bot(p, level: int, seed_value: int) -> void:
	bot_inp = p.inp
	bot_level = clampi(level, 0, 2)
	_bot_rng.seed = seed_value
	player = p
	# le cerveau joue AVANT le Pinpouin à chaque image physique (les « vient
	# d'être appuyée » de la manette sont prêts quand Pinpouin les lit)
	process_physics_priority = -10


## [AVALANCHE 2.39] Image physique du bot : manette, pilote, saut, niveau.
func _bot_physics(delta: float) -> void:
	bot_inp.begin_frame()
	if not bot_active or player.process_mode == Node.PROCESS_MODE_DISABLED or player._respawning:
		bot_inp.release_all()
		return
	if not pilot:
		pilot = true
		player.death_guard = Callable()   # un bot peut tomber (pas de pont magique)
		_hook_target = null
		_climb_target = null
	var was_hook: bool = bot_inp.is_action_pressed("hook")
	_update_pilot(delta)
	# --- PUMP selon le niveau (et « oublis » du Débutant / du Moyen) ---
	_bot_lazy_next -= delta
	if _bot_lazy_next <= 0.0:
		_bot_lazy_next = _bot_rng.randf_range(0.6, 1.6)
		_bot_lazy_t = _bot_lazy_next if _bot_rng.randf() < BOT_LAZY[bot_level] else 0.0
	_bot_lazy_t -= delta
	if player.is_on_ground and player._velocity.y > BOT_PUMP_VY[bot_level] and _bot_lazy_t <= 0.0:
		_press("pump")
	else:
		_release("pump")
	# --- visée du grappin moins juste selon le niveau (au moment de l'appui) ---
	if not was_hook and bot_inp.is_action_pressed("hook") and player.pilot_aim != Vector2.ZERO:
		player.pilot_aim = player.pilot_aim.rotated(deg_to_rad(_bot_rng.randf_range(-1.0, 1.0) * BOT_AIM_NOISE[bot_level]))
	# --- saut au bord des îles du Sans fin, et au-dessus des pics ---
	_bot_jump(delta)
	# --- Ninja : une figure pendant les longs vols (boost de figure) ---
	# (coupé : mesuré aux parties de bots le 20/12, les figures le faisaient
	# chuter plus souvent qu'elles ne le faisaient gagner ; BOT_TRICKS = true
	# pour les remettre)
	if BOT_TRICKS and bot_level == 2 and not player.is_on_ground and not player.chain.hooked and not player.chain.flying and _hook_target == null and not _bot_tricked:
		var hit := _flight(player.get_world_2d().direct_space_state)
		if hit.t > PILOT_TRICK_AIR and not hit.hold:
			_press("trix")
			_bot_tricked = true
	elif player.is_on_ground:
		_bot_tricked = false
		_release("trix")
	else:
		_release("trix")


## [AVALANCHE 2.39] Saut au bord de l'île (repris du bot de validation du Sans fin).
func _bot_jump(delta: float) -> void:
	_bot_jump_hold -= delta
	var g = get_tree().get_first_node_in_group("endless")
	if g == null:
		return
	var x: float = player.global_position.x
	var c = g.chunk_at(x)
	if c == null:
		return
	if int(c.index) != _bot_jump_island:
		_bot_jump_island = int(c.index)
		_bot_jump_off = _bot_rng.randf_range(-1.0, 1.0) * BOT_JUMP_NOISE[bot_level]
	var lead: float = maxf(70.0, player._velocity.x * 0.10) + _bot_jump_off
	var want := false
	if player.is_on_ground and x > c.island_end.x - lead and x < c.island_end.x + 10.0:
		want = true
	# pics au sol devant : petit saut juste avant
	if player.is_on_ground and not want:
		for k in g.chunks:
			for sp in k.get("spikes", []):
				if is_instance_valid(sp) and absf(sp.global_rotation) < 1.2:
					var dx: float = sp.global_position.x - sp.width * 0.5 - x
					if dx > 0.0 and dx < maxf(90.0, player._velocity.x * 0.16):
						want = true
	if want:
		_press("jump")
		_bot_jump_hold = 0.15
	elif _bot_jump_hold <= 0.0:
		_release("jump")


func _bridges():
	var g = get_tree().get_first_node_in_group("kid_bridges")
	if g == null or not g.has_method("kid_bridge_after") or DrawnLevel.bridge_points().is_empty():
		return null
	return g


func setup(p) -> void:
	player = p
	# « pont magique » : on écoute les chutes du pingouin
	player.died.connect(_on_player_died)
	player.respawned.connect(_on_player_respawned)


func _on_player_died() -> void:
	if not Settings.kid_mode or bot_inp != null:   # [AVALANCHE 2.39] pas de pont magique pour un bot
		return
	# [ŒUF 1.59] niveau à points de passage : deux chutes de suite depuis le
	# même point = on passe au point suivant (le « pont magique » de ce niveau)
	var course = get_tree().get_first_node_in_group("course_checkpoints")
	# [RÈGLES 1.90] correctif : les niveaux du créateur sont aussi dans ce
	# groupe (points de passage) mais n'ont pas de « point suivant » à la
	# L'Œuf (pas de kid_skip) : avant, le mode enfant y plantait à la 1re
	# chute. Ils passent par la règle des trous ci-dessous.
	if course != null and course.has_method("kid_skip"):
		var cp: int = course.current_checkpoint()
		_gap_deaths = _gap_deaths + 1 if is_equal_approx(_gap_x, float(cp)) else 1
		_gap_x = float(cp)
		if _gap_deaths >= KID_GAP_DEATHS:
			course.kid_skip()
			_gap_deaths = 0
			_gap_x = -INF
			_show_toast("Coup de pouce !")
		return
	# Le trou est repéré par SON BORD : depuis le dernier endroit sûr avant la
	# chute, on cherche où le sol s'arrête devant. L'endroit exact de la mort
	# (et même le dernier endroit sûr) varie beaucoup selon l'élan ; le bord du
	# trou, lui, est toujours le même.
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var x = _gap_start(space, player.last_safe_position.x, player.last_safe_position.y)
	_fall_from_x = player.last_safe_position.x
	if x == null and _bridges() != null:
		# [RÈGLES 1.90] pas de trou repéré (chute d'une galerie, d'un œuf…)
		# mais le créateur a posé des ponts magiques : on compte les chutes
		# au même endroit d'où l'on est tombé
		x = player.last_safe_position.x
	if x == null:
		_gap_deaths = 0   # pas de trou devant (chute en arrière, bout du niveau…)
		return
	# même trou que la chute précédente ?
	if absf(x - _gap_x) < SAME_GAP_RANGE:
		_gap_deaths += 1
	else:
		_gap_deaths = 1
	_gap_x = x
	_gap_y = player.last_safe_position.y
	if _gap_deaths >= KID_GAP_DEATHS:
		_bridge_pending = true
	print("[MODE ENFANT] chute à x=%d (%d de suite au même trou)" % [x, _gap_deaths])


func _on_player_respawned() -> void:
	if not _bridge_pending or bot_inp != null:   # [AVALANCHE 2.39]
		return
	_bridge_pending = false
	var landing = null
	# [RÈGLES 1.90] niveau du créateur avec des ponts magiques posés : le
	# premier pont après l'endroit d'où l'on est tombé ; sinon on cherche l'île
	# suivante comme avant
	var provider = _bridges()
	if provider != null:
		landing = provider.kid_bridge_after(_fall_from_x)
	if landing == null:
		landing = _find_landing(_gap_x, _gap_y)
	if landing == null:
		print("[MODE ENFANT] pont magique : pas de sol trouvé après x=%d" % _gap_x)
		return   # rien trouvé devant (fin de niveau…) : réapparition normale
	player.global_position = landing + Vector2(0, -60)
	player._velocity = Vector2(KID_PUSH_SPEED, 0)
	player.camera.reset_smoothing()
	_gap_deaths = 0
	_gap_x = -INF
	_best_x = player.global_position.x
	_still_time = 0.0
	_show_toast("Coup de pouce !")
	print("[MODE ENFANT] pont magique : posé en x=%d après %d chutes" % [landing.x, KID_GAP_DEATHS])


## Cherche l'île suivante : rayons verticaux tous les 64 px depuis le bord
## d'où l'on est tombé. On avance d'abord jusqu'au TROU (plus de sol), puis
## jusqu'au premier sol après le trou ; on se pose 300 px plus loin pour être
## bien sur l'île et pas au bord. Les prises de grappin flottantes, plus
## haut que la piste, ne sont pas vues (rayon limité autour de la piste).
func _gap_start(space: PhysicsDirectSpaceState2D, from_x: float, ref_y: float):
	var x := from_x
	while x < from_x + LAND_SEARCH:
		if _ground_at(space, x, ref_y) == null:
			return x
		x += 64.0
	return null


func _find_landing(from_x: float, ref_y: float):
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var x := from_x
	var in_gap := false
	while x < from_x + LAND_SEARCH:
		var hit = _ground_at(space, x, ref_y)
		if hit == null:
			in_gap = true
		elif in_gap:
			var safer = _ground_at(space, x + 300.0, ref_y)
			return safer if safer != null else hit
		x += 64.0
	return null


func _ground_at(space: PhysicsDirectSpaceState2D, x: float, ref_y: float):
	# Le rayon part un peu au-dessus de la piste (pas de 900 px : il touchait
	# les prises de grappin « poisson » posées 500 px au-dessus des trous, ou
	# le dessus des plafonds) et descend loin (les îles suivantes sont plus bas).
	var q := PhysicsRayQueryParameters2D.create(Vector2(x, ref_y - 300.0), Vector2(x, ref_y + 2500.0), player.collision_mask, [player.get_rid()])
	var r := space.intersect_ray(q)
	if r.is_empty() or r.normal.y > -0.6:   # pas de sol, ou paroi trop raide
		return null
	var body = r.collider
	if body is Node and str(body.scene_file_path).contains("StaticBody2DFish"):
		return null   # prise de grappin, pas un sol
	return r.position


func _ready() -> void:
	if bot_inp != null:
		return   # [AVALANCHE 2.39] cerveau d'un bot : pas d'écran ni de messages
	layer = 60   # au-dessus du jeu et des boutons tactiles, sous les menus
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hint)
	_canvas.visible = false   # caché tant qu'on n'a pas besoin d'aide
	add_child(_canvas)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 28)
	_label.add_theme_color_override("font_color", Color(1, 0.94, 0.4))
	_label.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.2))
	_label.add_theme_constant_override("outline_size", 8)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_label.offset_left = -400
	_label.offset_right = 400
	_label.offset_top = -150
	_label.offset_bottom = -90
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.visible = false
	add_child(_label)
	# message « Coup de pouce ! » (même style, en haut de l'écran)
	_toast = _label.duplicate()
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_left = -400
	_toast.offset_right = 400
	_toast.offset_top = 110
	_toast.offset_bottom = 160
	_toast.add_theme_font_size_override("font_size", 36)
	add_child(_toast)
	# [PILOTE AUTO 2.0] bandeau du pilote (même style, plus petit, en bas)
	_pilot_badge = _label.duplicate()
	_pilot_badge.add_theme_font_size_override("font_size", 24)
	_pilot_badge.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	_pilot_badge.offset_top = -80
	_pilot_badge.offset_bottom = -40
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°24
	#   avant : « "Pilote automatique — touche pour reprendre la main" »
	_pilot_badge.text = "Pilote auto · touche pour reprendre"
	_pilot_badge.visible = false
	add_child(_pilot_badge)


func _show_toast(text: String) -> void:
	if bot_inp != null:
		return   # [AVALANCHE 2.39] pas de message pour un bot
	_toast.text = text
	_toast.visible = true
	_toast_time = 2.0


func _physics_process(delta: float) -> void:
	if bot_inp != null:   # [AVALANCHE 2.39] cerveau d'un bot : rien d'autre
		if player != null and is_instance_valid(player) and not get_tree().paused:
			_bot_physics(delta)
		return
	if player == null or not is_instance_valid(player) or not Settings.kid_mode:
		_set_hint(false)
		return
	if get_tree().paused or player.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	_update_pilot(delta)   # [PILOTE AUTO 2.0]
	# [ŒUF 1.59] « vers l'avant » n'est pas toujours la droite : dans « Le
	# Half-Pipe de l'œuf », le bas se parcourt vers la GAUCHE et la cheminée
	# vers le haut. Le niveau le dit (groupe « course_direction ») : sens
	# (+1, -1, ou 0 = pas de poussée) et avancement le long du tour.
	var course = get_tree().get_first_node_in_group("course_direction")
	var fwd: float = 1.0
	var prog: float = player.global_position.x
	if course != null:
		fwd = course.forward_dir(player.global_position)
		prog = course.progress(player.global_position)
	# --- Progrès : a-t-on avancé ? (vers la droite, ou le long du tour) ---
	if prog > _best_x + PROGRESS_STEP:
		_best_x = prog
		_still_time = 0.0
	else:
		_still_time += delta
	_kick_cooldown = maxf(0.0, _kick_cooldown - delta)

	var hooked: bool = player.chain.hooked or player.chain.flying
	# « en arrière » = la touche du sens opposé à l'avant
	var wants_back: bool = Input.is_action_pressed("move_right" if fwd < 0.0 else "move_left")
	# --- 1. Poussée automatique (au sol, pas de grappin, pas de « en arrière ») ---
	# [2.0] pas pendant le bonus du half-pipe d'arrivée : la poussée vers la
	# droite finissait par faire sortir Pinpouin par le haut de la paroi
	# (vu au bot, mode enfant avec ou sans pilote : une chute après l'arrivée)
	if fwd != 0.0 and player.is_on_ground and not hooked and not wants_back and player._velocity.x * fwd < KID_PUSH_SPEED \
			and not RaceManager.bonus_active:
		player._velocity.x = fwd * minf(player._velocity.x * fwd + KID_PUSH_ACCEL * delta, KID_PUSH_SPEED)
	# --- 2. Coup de pouce si coincé dans un creux ---
	if fwd != 0.0 and _still_time > KID_STUCK_TIME and _kick_cooldown <= 0.0 and player.is_on_ground and not hooked and not wants_back \
			and not RaceManager.bonus_active:
		player._velocity += Vector2(KID_STUCK_KICK.x * fwd, KID_STUCK_KICK.y)
		_kick_cooldown = 2.0
	# --- [ŒUF 1.59] coincé longtemps (ex. au pied de la cheminée, où il faut
	# le grappin) : on emmène l'enfant au point de passage suivant ---
	var rescue_time := PILOT_RESCUE_TIME if pilot else KID_COURSE_RESCUE_TIME   # [PILOTE AUTO 2.0]
	# [PILOTE AUTO 2.16] là où l'on grimpe (le niveau ne donne pas de sens), le
	# pilote grimpe maintenant lui-même : on lui laisse le temps d'un enfant
	if pilot and fwd == 0.0:
		rescue_time = KID_COURSE_RESCUE_TIME
	if course != null and _still_time > rescue_time and not hooked:
		_still_time = 0.0
		var cp_before: int = course.current_checkpoint() if course.has_method("current_checkpoint") else -1
		course.kid_skip()
		# [PILOTE AUTO 2.16] seulement si un passage a VRAIMENT été sauté (au
		# dernier point de passage, kid_skip ne fait rien : la course comptait
		# quand même comme « raccourcie »)
		var skipped: bool = cp_before < 0 or course.current_checkpoint() != cp_before
		if pilot and skipped:
			RaceManager.pilot_skipped = true   # [PILOTE AUTO 2.0] passage sauté par le pilote : pas de record
		var cs = course.respawn_sample(player.global_position)
		if cs != null:
			player.teleport_to(cs.pos, cs.vel)
			_show_toast("Coup de pouce !")
	# --- 3. Aide visuelle --- (pas pendant le pilote : c'est lui qui joue)
	_set_hint(_still_time > KID_HINT_DELAY and not pilot)


func _process(delta: float) -> void:
	if bot_inp != null:
		return   # [AVALANCHE 2.39] cerveau d'un bot : pas d'écran
	if _toast_time > 0.0:
		_toast_time -= delta
		_toast.visible = _toast_time > 0.0
	if _canvas.visible:
		_hint_time += delta
		_canvas.queue_redraw()


func _set_hint(on: bool) -> void:
	var touch: bool = Settings.controls == Settings.TOUCH
	_canvas.visible = on and touch
	_label.visible = on and not touch
	if on and not touch:
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°23
		#   avant : « "Maintiens {move_right} pour avancer\net {pump} dans les descentes !" »
		_label.text = TutorialSign.resolve_text("Tiens {move_right}, et {pump} dans les descentes !")


# Cercles jaunes qui « respirent » autour de ▶ et de PUMP (positions réelles
# des boutons, lues dans TouchControls pour suivre la taille de l'écran).
func _draw_hint() -> void:
	var tc = get_node_or_null("/root/TouchControls")
	if tc == null:
		return
	var pulse := 0.5 + 0.5 * sin(_hint_time * 6.0)
	var col := Color(1, 0.94, 0.4, 0.45 + 0.5 * pulse)
	for id in ["right", "pump"]:
		var b: Dictionary = tc._get_button(id)
		if b.is_empty():
			continue
		var c: Vector2 = tc._pos(b)
		var r: float = b.r + 10.0 + 14.0 * pulse
		_canvas.draw_arc(c, r, 0.0, TAU, 48, col, 7.0, true)
		_canvas.draw_arc(c, r + 16.0, 0.0, TAU, 48, Color(col, col.a * 0.4), 4.0, true)



# =============================================================================
#  [PILOTE AUTO 2.0] Pilote automatique (voir l'en-tête, point 5)
# =============================================================================

## Un appui de l'enfant (écran, clavier, souris, manette) : on note l'heure et
## le pilote rend la main tout de suite. Les appuis du pilote lui-même passent
## par Input.action_press : ils ne créent aucun évènement, on ne les voit pas ici.
func _input(event: InputEvent) -> void:
	if bot_inp != null:
		return   # [AVALANCHE 2.39] les touches du joueur ne regardent pas les bots
	var real := false
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		real = true
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		real = event.is_pressed()
	elif event is InputEventJoypadMotion:
		real = absf(event.axis_value) > 0.4
	if not real:
		return
	_idle_t = 0.0
	if pilot:
		_stop_pilot()


func _start_pilot() -> void:
	pilot = true
	player.death_guard = _pilot_guard
	_hook_target = null
	_climb_target = null   # [PILOTE AUTO 2.16]
	_land_t = 0.0
	_tricked = false
	_holds.clear()
	_scan_holds(get_tree().current_scene)
	if _pilot_badge != null:   # [AVALANCHE 2.39] (pas de bandeau pour un bot)
		_pilot_badge.visible = true
	_show_toast("Pilote automatique !")
	print("[PILOTE AUTO] le pilote prend la main")


func _stop_pilot() -> void:
	pilot = false
	for a in PILOT_ACTIONS + ["pull"]:   # [PILOTE AUTO 2.16] « tirer » aussi
		_release(a)
	_climb_target = null
	_land_t = 0.0
	if player != null and is_instance_valid(player):
		player.pilot_aim = Vector2.ZERO
		player.death_guard = Callable()
	_hook_target = null
	if _pilot_badge != null:   # [AVALANCHE 2.39]
		_pilot_badge.visible = false
	print("[PILOTE AUTO] l'enfant reprend la main")


## Prises de grappin flottantes (« poissons », blocs de glace du Sans fin).
func _scan_holds(n: Node) -> void:
	if n == null:
		return
	for c in n.get_children():
		if str(c.scene_file_path).contains("StaticBody2DFish"):
			_holds.append(c)
		_scan_holds(c)


func _update_pilot(delta: float) -> void:
	# pendant la course, et pendant les figures bonus du half-pipe d'arrivée
	# (jamais dans le tuto : les ateliers sont faits pour apprendre les gestes)
	var on: bool = Settings.kid_autopilot and (RaceManager.racing or RaceManager.bonus_active) \
		and not RaceManager.free_ride and not RaceManager.level_path.contains("LevelBateau")
	if bot_inp != null:
		on = bot_active   # [AVALANCHE 2.39] un bot joue dès le GO, sans attendre
	_idle_t += delta
	if pilot and not on:
		_stop_pilot()
	if not pilot and on and _idle_t > PILOT_DELAY and bot_inp == null:
		_start_pilot()
	if not pilot:
		return
	# [CATAPULTE 2.4] dans une luge, ou pendant le vol qui suit une catapulte :
	# le pilote ne touche à rien (la luge vise pour lui ; pousser ou lancer
	# le grappin déviait le vol et faisait rater la luge suivante)
	if player.get("sled_ride") != null or player.get("sled_flight"):
		for a in ["move_right", "move_left", "pump", "trix", "hook"]:
			_release(a)
		_hook_target = null
		player.pilot_aim = Vector2.ZERO
		return
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var course = get_tree().get_first_node_in_group("course_direction")
	var fwd: float = 1.0
	if course != null:
		fwd = course.forward_dir(player.global_position)
	# [PILOTE AUTO 2.16] le niveau ne donne pas de sens (zigzag de L'Œuf…) :
	# on va vers le prochain repère que la caméra cadre (focus_point), s'il y en a un
	var focus = player.camera.get("focus_point") if player.camera != null else null
	var level_fwd := fwd   # sens donné par le niveau (0 = « grimpe / zigzag »)
	if fwd == 0.0 and focus != null and absf(focus.x - player.global_position.x) > 60.0:
		fwd = signf(focus.x - player.global_position.x)
	if fwd == 0.0:
		fwd = signf(player._velocity.x) if absf(player._velocity.x) > 30.0 else 1.0
	# --- [PILOTE AUTO 2.16] escalade au grappin (prend toutes les commandes) ---
	# (le repère ne sert à grimper que là où le niveau ne donne pas de sens :
	# en bas de L'Œuf, les prises des stalactites sont des balancoires)
	if not RaceManager.bonus_active and _climb_update(space, delta, focus if level_fwd == 0.0 else null, focus):
		return
	# --- avancer --- (pas pendant le bonus du half-pipe d'arrivée : en y
	# poussant dans un sens puis dans l'autre, il finissait par sortir par le
	# haut d'une paroi ; il se laisse aller et ne fait que des figures)
	if RaceManager.bonus_active:
		_release("move_right")
		_release("move_left")
	else:
		_press("move_right" if fwd > 0.0 else "move_left")
		_release("move_left" if fwd > 0.0 else "move_right")
	# --- PUMP dans les descentes (moins souvent qu'un bon joueur) ---
	# (pas dans le half-pipe du bonus : il finissait par en sortir, par le haut)
	if player.is_on_ground and player._velocity.y > PILOT_PUMP_MIN_VY and not RaceManager.bonus_active:
		_press("pump")
	else:
		_release("pump")
	# --- figures pendant les longs vols --- (seulement au bonus : en course,
	# le boost des figures rendait le pilote plus rapide que l'or)
	if player.is_on_ground or not RaceManager.bonus_active:
		_tricked = false
		_release("trix")
	elif not player.chain.hooked and not _tricked and _hook_target == null:
		var hit := _flight(space)
		if hit.t > PILOT_TRICK_AIR and not hit.hold:
			_press("trix")
			_tricked = true
	else:
		_release("trix")
	# --- grappin au-dessus des trous ---
	# [PILOTE AUTO 2.16] prises : blocs « poisson » ET boules de glace (groupe
	# « grapple_hold » : stalactites du bas de L'Œuf, cavernes…) ; une prise
	# AU-DESSUS de Pinpouin (balancier) passe avant une prise plus basse (le
	# grappin le tirerait droit dedans) ; il lâche dès que le vol libre retombe
	# sur un sol au-delà de la prise (avant : 250 px après la prise seulement).
	var over_gap: bool = not player.is_on_ground and _ground_at(space, player.global_position.x, player.global_position.y) == null
	var early_hook := false   # déclenché par le vol (pas par « pas de sol dessous »)
	# [PILOTE AUTO 2.16] ou bien le vol en cours finit beaucoup plus bas (bout
	# du pont de L'Œuf, au-dessus de la crevasse) : il faut le grappin tout de suite
	if not over_gap and not player.is_on_ground and not player.chain.hooked and _hook_target == null and player._velocity.y > 0.0:
		var f0 := _flight_landing(space)
		over_gap = not f0.ok or f0.y > player.global_position.y + 1500.0
		early_hook = over_gap
	if _hook_target == null and over_gap and not player.chain.hooked and level_fwd != 0.0:
		var best = null
		var bd := INF
		for h in _all_holds():
			var d: Vector2 = h - player.global_position
			if d.x * fwd > 100.0 and d.length() > PILOT_HOOK_MIN and d.length() < PILOT_HOOK_MAX:
				if early_hook and d.y >= -60.0:
					continue   # par anticipation : seulement une prise au-dessus (balancier)
				var sc: float = d.length() + (0.0 if d.y < -60.0 else 2000.0)
				if sc < bd:
					bd = sc
					best = h
		# [PILOTE AUTO 2.16] pas de prise : un PLAFOND devant et au-dessus
		# (le grappin tient à tout ce qui n'est pas « no_hook » : plafond de la
		# crevasse de L'Œuf, plafonds des Chill…)
		# … seulement en vraie détresse : le vol libre ne retombe sur rien, ou
		# beaucoup plus bas (sinon il s'accrochait aux toits des courses)
		var fall := _flight_landing(space) if best == null else {}
		var distress: bool = best == null and (not fall.ok or fall.get("y", 0.0) > player.global_position.y + 1500.0)
		if distress and player._velocity.y > -200.0:
			for ang in [55.0, 40.0, 70.0]:
				var dir := Vector2(cos(deg_to_rad(ang)) * fwd, -sin(deg_to_rad(ang)))
				var q := PhysicsRayQueryParameters2D.create(player.global_position, player.global_position + dir * PILOT_HOOK_MAX, player.collision_mask, [player.get_rid()])
				var r := space.intersect_ray(q)
				if not r.is_empty() and not r.collider.is_in_group("no_hook") and r.normal.y > 0.3 \
						and r.position.distance_to(player.global_position) > PILOT_HOOK_MIN:
					best = r.position
					break
		if best != null:
			_hook_target = best
			_hook_t = 0.0
			player.pilot_aim = (best - player.global_position).normalized()
			_press("hook")
	elif _hook_target != null:
		_hook_t += delta
		var past: float = (player.global_position.x - _hook_target.x) * fwd
		var land := _flight_landing(space)
		var beyond: bool = land.ok and (land.x - _hook_target.x) * fwd > -150.0 and land.ny < -0.6
		if past > 900.0 or _hook_t > 2.5 or (past > PILOT_RELEASE_DX and player._velocity.y < -100.0) or player.is_on_ground \
				or (player.chain.hooked and beyond and player._velocity.y < 200.0 and _hook_t > 0.25 and not RaceManager.bonus_active):
			# (pendant le bonus du half-pipe d'arrivée, l'ancienne règle seule : lâcher
			# « dès que ça retombe au-delà » l'éjectait par-dessus la paroi)
			_release("hook")
			_hook_target = null
			player.pilot_aim = Vector2.ZERO
	# --- ne tombe jamais : voir _pilot_guard (appelé par Player.die) ---


# =============================================================================
#  [PILOTE AUTO 2.16] ESCALADE AU GRAPPIN
# -----------------------------------------------------------------------------
#  Demande de l'équipe : « apprendre au bot ce qu'il ne sait pas faire » et
#  « améliorer le bot du mode enfant ». Le pilote 2.0 ne savait que se
#  balancer au-dessus des trous : sur le chemin de gauche de L'Œuf et dans les
#  montées des cavernes du Gruyère, il restait coincé et sautait le passage
#  (course sans record). Maintenant, comme un joueur :
#   1. QUAND grimper : là où le niveau ne donne pas de sens et que le repère
#      suivant (focus_point de la caméra) est AU-DESSUS ; ou coincé au sol
#      depuis CLIMB_STUCK_TIME s avec une prise visible au-dessus ;
#   2. il vise la prise visible au-dessus la plus utile (la plus proche du
#      repère s'il y en a un, sinon la plus proche), s'accroche et TIRE ;
#   3. arrivé à hauteur de la prise, il passe à la suivante plus haut, ou, s'il
#      n'y en a plus, il lâche et pousse vers le côté où il y a du sol à
#      hauteur pour s'y poser (plateformes de L'Œuf : la prise est au-dessus de
#      la colonne d'en face, on monte le long du bord puis on se pose) ;
#   4. une prise cachée par un mur (collé au pied de la paroi) : il recule
#      pour la voir (le grappin ne tient qu'aux prises).
#  Les prises : blocs « poisson » + boules de glace (groupe « grapple_hold »,
#  posé par les générateurs de L'Œuf, des cavernes et du tuto).
# =============================================================================
const CLIMB_STUCK_TIME := 1.2      # s coincé au sol avant de chercher une prise au-dessus
const CLIMB_RANGE := 1100.0        # portée de visée (corde : 1200 px au plus)
const CLIMB_HOLD_TIME := 3.0       # s au plus sur une même prise
const CLIMB_LAND_TIME := 1.5       # s de poussée vers le sol après la dernière prise
var _climb_target = null           # Vector2 de la prise visée, ou null
var _climb_t := 0.0
var _land_dir := 0.0               # côté où se poser après la dernière prise (0 = rien)
var _land_t := 0.0
var _stuck_ground_t := 0.0
var _stuck_sample_t := 0.0
var _stuck_sample_pos := Vector2.ZERO


## Toutes les prises du niveau (positions), relevées une fois par pilote.
func _all_holds() -> Array:
	var r := []
	for f in _holds:
		if is_instance_valid(f):
			r.append(f.global_position)
	for n in get_tree().get_nodes_in_group("grapple_hold"):
		if is_instance_valid(n):
			r.append(n.global_position)
	# [AVALANCHE 2.39] bot dans le Sans fin : les prises des tronçons créés
	# après son départ (le relevé de _scan_holds ne les connaît pas)
	if bot_inp != null:
		var g = get_tree().get_first_node_in_group("endless")
		if g != null:
			for k in g.chunks:
				for a in k.anchors:
					r.append(a)
	return r


## Prise visible au-dessus de max_y, à portée ; la plus proche du repère `focus`
## s'il y en a un, sinon la plus proche de Pinpouin. null si aucune.
func _climb_pick(space: PhysicsDirectSpaceState2D, max_y: float, focus):
	var pos: Vector2 = player.global_position
	var best = null
	var bd := INF
	for h in _all_holds():
		var d: Vector2 = h - pos
		if h.y > max_y or d.length() > CLIMB_RANGE:
			continue
		var q := PhysicsRayQueryParameters2D.create(pos, h, player.collision_mask, [player.get_rid()])
		var r := space.intersect_ray(q)
		if not r.is_empty() and r.position.distance_to(h) > 260.0:
			continue   # cachée par un mur (les boules sont un peu encastrées : 260 px de marge)
		var score: float = d.length() if focus == null else h.distance_to(focus) + d.length() * 0.3
		if score < bd:
			bd = score
			best = h
	return best


## Vrai si l'escalade a pris les commandes à cette image.
func _climb_update(space: PhysicsDirectSpaceState2D, delta: float, focus, raw_focus = null) -> bool:
	var pos: Vector2 = player.global_position
	# coincé = presque pas bougé depuis 0,5 s (la vitesse seule tremble contre un mur)
	_stuck_sample_t += delta
	if _stuck_sample_t >= 0.5:
		var moved: float = pos.distance_to(_stuck_sample_pos)
		_stuck_ground_t = _stuck_ground_t + _stuck_sample_t if moved < 60.0 else 0.0
		_stuck_sample_t = 0.0
		_stuck_sample_pos = pos
	# --- 3b. après la dernière prise : se poser sur le sol à hauteur ---
	if _land_t > 0.0:
		# toujours pendu à la prise : on se balance vers le côté du sol (corde
		# tenue, sans tirer) et on lâche une fois le sol juste dessous ; en
		# l'air, on pousse vers ce côté
		_land_t -= delta
		_release("pull")
		_press_dir(_land_dir)
		var below := PhysicsRayQueryParameters2D.create(pos, pos + Vector2(0, 700), player.collision_mask, [player.get_rid()])
		var g := space.intersect_ray(below)
		var over_ground: bool = not g.is_empty() and g.normal.y < -0.6 and not g.collider.is_in_group("grapple_hold")
		if not player.chain.hooked or over_ground or _land_t <= 0.0:
			_release("hook")
		else:
			_press("hook")
		if player.is_on_ground:
			_land_t = 0.0
		return true
	# --- 2/3. accroché (ou en train de viser) une prise ---
	if _climb_target != null:
		_climb_t += delta
		var h: Vector2 = _climb_target
		# « arrivé » : à moins de 200 px sous la prise (la corde ne remonte pas
		# plus haut ; les plateformes de L'Œuf sont 300 px sous leur prise)
		if pos.y < h.y + 200.0 or _climb_t > CLIMB_HOLD_TIME or (player.is_on_ground and _climb_t > 0.8 and not player.chain.hooked and not player.chain.flying):
			_release("pull")
			var nxt = _climb_pick(space, h.y - 80.0, focus)
			_climb_target = nxt
			_climb_t = 0.0
			if nxt != null or pos.y >= h.y + 260.0:
				_release("hook")   # vers la prise suivante (ou raté : on recommence)
			else:
				# plus de prise au-dessus : se poser à côté (corde encore tenue)
				_land_dir = _ground_side(space, pos)
				_land_t = CLIMB_LAND_TIME if _land_dir != 0.0 else 0.0
				if _land_t <= 0.0:
					_release("hook")
			player.pilot_aim = Vector2.ZERO if nxt == null else (nxt - pos).normalized()
			return nxt != null or _land_t > 0.0
		player.pilot_aim = (h - pos).normalized()
		_press("hook")
		_press("pull")
		_release("pump")
		# se balancer vers la prise suivante (zigzag), sinon ne pas pousser
		var nxt2 = _climb_pick(space, h.y - 80.0, focus)
		_press_dir(signf(nxt2.x - pos.x) if nxt2 != null else 0.0)
		return true
	# --- 1. faut-il grimper ? ---
	var want := false
	if focus != null and focus.y < pos.y - 150.0 and absf(focus.x - pos.x) < CLIMB_RANGE:
		want = true                       # le repère suivant est au-dessus
	elif _stuck_ground_t > CLIMB_STUCK_TIME:
		want = true                       # coincé au sol
	if not want or _hook_target != null:
		return false
	var c = _climb_pick(space, pos.y - 120.0, focus)
	if c == null:
		# une prise au-dessus mais cachée (collé au pied du mur) : reculer
		# coincé, rien à portée : aller vers le repère suivant (au pied de la
		# marche de L'Œuf, le niveau dit « à gauche » mais la montée est à droite)
		if player.is_on_ground and _stuck_ground_t > CLIMB_STUCK_TIME and raw_focus != null and absf(raw_focus.x - pos.x) > 100.0:
			_press_dir(signf(raw_focus.x - pos.x))
			return true
		if player.is_on_ground and _stuck_ground_t > CLIMB_STUCK_TIME:
			for h in _all_holds():
				if h.y < pos.y - 120.0 and absf(h.x - pos.x) < 400.0:
					_press_dir(-signf(h.x - pos.x))
					return true
		return false
	_climb_target = c
	_climb_t = 0.0
	player.pilot_aim = (c - pos).normalized()
	_release("hook")   # relâché une image : le prochain appui part bien
	return true


## Appuie sur ▶ (d > 0), ◀ (d < 0) ou rien (d = 0).
func _press_dir(d: float) -> void:
	_release("move_right")
	_release("move_left")
	if d > 0.0:
		_press("move_right")
	elif d < 0.0:
		_press("move_left")


## Côté (-1 / +1) où il y a un sol à hauteur (de 60 px au-dessus à 450 px sous
## Pinpouin), le plus proche ; 0 s'il n'y en a pas.
func _ground_side(space: PhysicsDirectSpaceState2D, pos: Vector2) -> float:
	for dx in [250.0, 450.0, 700.0]:
		for side in [-1.0, 1.0]:
			var a := pos + Vector2(dx * side, -60.0)
			var q := PhysicsRayQueryParameters2D.create(a, a + Vector2(0, 560), player.collision_mask, [player.get_rid()])
			var r := space.intersect_ray(q)
			if not r.is_empty() and r.normal.y < -0.6:
				return side
	return 0.0


## [PILOTE AUTO 2.16] Vol libre simulé depuis ici (sans corde, pas de 1/30 s,
## 4 s au plus) : où retombe-t-il ? {ok (un sol, pas une prise), x, ny}
func _flight_landing(space: PhysicsDirectSpaceState2D) -> Dictionary:
	var pos: Vector2 = player.global_position
	var vel: Vector2 = player._velocity
	var dt := 1.0 / 30.0
	for k in range(120):
		var nv := vel + Vector2(0, player.gravity * dt)
		var np := pos + nv * dt
		var q := PhysicsRayQueryParameters2D.create(pos, np + Vector2(0, 24), player.collision_mask, [player.get_rid()])
		var r := space.intersect_ray(q)
		if not r.is_empty():
			var hold: bool = str(r.collider.scene_file_path).contains("StaticBody2DFish") or r.collider.is_in_group("grapple_hold")
			return {"ok": not hold, "x": r.position.x, "y": r.position.y, "ny": r.normal.y}
		pos = np
		vel = nv
	return {"ok": false, "x": 0.0, "y": 0.0, "ny": 0.0}


## Vol simulé (pas de 0,05 s, gravité du pingouin, 3 s au plus) : quand la
## trajectoire touche-t-elle quelque chose (-1 : jamais) et est-ce une prise ?
func _flight(space: PhysicsDirectSpaceState2D) -> Dictionary:
	var pos: Vector2 = player.global_position
	var vel: Vector2 = player._velocity
	for k in range(60):
		var nv := vel + Vector2(0, player.gravity * 0.05)
		var np := pos + nv * 0.05
		var q := PhysicsRayQueryParameters2D.create(pos, np + Vector2(0, 20), player.collision_mask, [player.get_rid()])
		var r := space.intersect_ray(q)
		if not r.is_empty():
			return {"t": k * 0.05, "hold": str(r.collider.scene_file_path).contains("StaticBody2DFish")}
		pos = np
		vel = nv
	return {"t": -1.0, "hold": false}


## Appelé par Player.die() pendant le pilote, au moment où le jeu allait
## déclarer une chute : Pinpouin est posé de l'autre côté du trou (ou, dans les
## niveaux à points de passage, repart du point de passage, puis du suivant à
## la 2e fois au même endroit), sans chute comptée. Vrai si c'est fait.
var _guard_cp := -1
var _guard_count := 0

func _pilot_guard() -> bool:
	var course = get_tree().get_first_node_in_group("course_direction")
	var provider = _bridges()
	var landing = null
	if provider != null:
		landing = provider.kid_bridge_after(player.last_safe_position.x)
	if landing == null and course != null and course.has_method("kid_skip"):
		var cp: int = course.current_checkpoint()
		_guard_count = _guard_count + 1 if cp == _guard_cp else 1
		_guard_cp = cp
		if _guard_count >= KID_GAP_DEATHS:
			course.kid_skip()   # 2e fois au même point : on passe au suivant
			_guard_count = 0
			if course.current_checkpoint() != cp:   # [PILOTE AUTO 2.16] vraiment sauté
				RaceManager.pilot_skipped = true   # course raccourcie : pas de record
		var cs = course.respawn_sample(player.global_position)
		if cs == null:
			return false
		player.teleport_to(cs.pos, cs.vel)
		_show_toast("Coup de pouce !")
		print("[PILOTE AUTO] rattrapé : point de passage %d" % course.current_checkpoint())
		return true
	if landing == null:
		var gx = _gap_start(player.get_world_2d().direct_space_state, player.last_safe_position.x, player.last_safe_position.y)
		if gx != null:
			landing = _find_landing(gx - 64.0, player.last_safe_position.y)
	if landing == null:
		return false   # rien devant (fin de niveau…) : chute normale
	player.chain.release()
	player.global_position = landing + Vector2(0, -60)
	player._velocity = Vector2(KID_PUSH_SPEED, 0)
	player.camera.reset_smoothing()
	_best_x = player.global_position.x
	_still_time = 0.0
	_show_toast("Coup de pouce !")
	print("[PILOTE AUTO] rattrapé : posé en x=%d" % landing.x)
	return true
