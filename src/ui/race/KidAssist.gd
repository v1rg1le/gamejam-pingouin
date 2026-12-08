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
var _hook_target = null            # prise visée au grappin (nœud)
var _hook_t := 0.0
var _tricked := false              # figure déjà lancée pendant ce vol
var _holds: Array = []             # prises « poisson » du niveau (relevées une fois)


## [RÈGLES 1.90] Le niveau a-t-il des ponts magiques posés à la main ?
## (le générateur des niveaux du créateur, s'il en a au moins un ; sinon null)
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
	if not Settings.kid_mode:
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
			_show_toast("Coup de pouce !")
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
	if not _bridge_pending:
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
	_show_toast("Coup de pouce !")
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
	_pilot_badge.text = "Pilote automatique — touche pour reprendre la main"
	_pilot_badge.visible = false
	add_child(_pilot_badge)


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_time = 2.0


func _physics_process(delta: float) -> void:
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
	if course != null and _still_time > rescue_time and not hooked:
		_still_time = 0.0
		course.kid_skip()
		if pilot:
			RaceManager.pilot_skipped = true   # [PILOTE AUTO 2.0] passage sauté par le pilote : pas de record
		var cs = course.respawn_sample(player.global_position)
		if cs != null:
			player.teleport_to(cs.pos, cs.vel)
			_show_toast("Coup de pouce !")
	# --- 3. Aide visuelle --- (pas pendant le pilote : c'est lui qui joue)
	_set_hint(_still_time > KID_HINT_DELAY and not pilot)


func _process(delta: float) -> void:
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
		_label.text = TutorialSign.resolve_text("Maintiens {move_right} pour avancer\net {pump} dans les descentes !")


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
	_tricked = false
	_holds.clear()
	_scan_holds(get_tree().current_scene)
	_pilot_badge.visible = true
	_show_toast("Pilote automatique !")
	print("[PILOTE AUTO] le pilote prend la main")


func _stop_pilot() -> void:
	pilot = false
	for a in PILOT_ACTIONS:
		Input.action_release(a)
	if player != null and is_instance_valid(player):
		player.pilot_aim = Vector2.ZERO
		player.death_guard = Callable()
	_hook_target = null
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
	_idle_t += delta
	if pilot and not on:
		_stop_pilot()
	if not pilot and on and _idle_t > PILOT_DELAY:
		_start_pilot()
	if not pilot:
		return
	# [CATAPULTE 2.4] dans une luge, ou pendant le vol qui suit une catapulte :
	# le pilote ne touche à rien (la luge vise pour lui ; pousser ou lancer
	# le grappin déviait le vol et faisait rater la luge suivante)
	if player.get("sled_ride") != null or player.get("sled_flight"):
		for a in ["move_right", "move_left", "pump", "trix", "hook"]:
			Input.action_release(a)
		_hook_target = null
		player.pilot_aim = Vector2.ZERO
		return
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var course = get_tree().get_first_node_in_group("course_direction")
	var fwd: float = 1.0
	if course != null:
		fwd = course.forward_dir(player.global_position)
	if fwd == 0.0:
		fwd = signf(player._velocity.x) if absf(player._velocity.x) > 30.0 else 1.0
	# --- avancer --- (pas pendant le bonus du half-pipe d'arrivée : en y
	# poussant dans un sens puis dans l'autre, il finissait par sortir par le
	# haut d'une paroi ; il se laisse aller et ne fait que des figures)
	if RaceManager.bonus_active:
		Input.action_release("move_right")
		Input.action_release("move_left")
	else:
		Input.action_press("move_right" if fwd > 0.0 else "move_left")
		Input.action_release("move_left" if fwd > 0.0 else "move_right")
	# --- PUMP dans les descentes (moins souvent qu'un bon joueur) ---
	# (pas dans le half-pipe du bonus : il finissait par en sortir, par le haut)
	if player.is_on_ground and player._velocity.y > PILOT_PUMP_MIN_VY and not RaceManager.bonus_active:
		Input.action_press("pump")
	else:
		Input.action_release("pump")
	# --- figures pendant les longs vols --- (seulement au bonus : en course,
	# le boost des figures rendait le pilote plus rapide que l'or)
	if player.is_on_ground or not RaceManager.bonus_active:
		_tricked = false
		Input.action_release("trix")
	elif not player.chain.hooked and not _tricked and _hook_target == null:
		var hit := _flight(space)
		if hit.t > PILOT_TRICK_AIR and not hit.hold:
			Input.action_press("trix")
			_tricked = true
	else:
		Input.action_release("trix")
	# --- grappin au-dessus des trous ---
	var over_gap: bool = not player.is_on_ground and _ground_at(space, player.global_position.x, player.global_position.y) == null
	if _hook_target == null and over_gap and not player.chain.hooked:
		var best = null
		var bd := INF
		for f in _holds:
			if not is_instance_valid(f):
				continue
			var d: Vector2 = f.global_position - player.global_position
			if d.x * fwd > 100.0 and d.length() > PILOT_HOOK_MIN and d.length() < PILOT_HOOK_MAX and d.length() < bd:
				bd = d.length()
				best = f
		if best != null:
			_hook_target = best
			_hook_t = 0.0
			player.pilot_aim = (best.global_position - player.global_position).normalized()
			Input.action_press("hook")
	elif _hook_target != null:
		_hook_t += delta
		var past: float = (player.global_position.x - _hook_target.global_position.x) * fwd if is_instance_valid(_hook_target) else 1e9
		if past > 900.0 or _hook_t > 2.5 or (past > PILOT_RELEASE_DX and player._velocity.y < -100.0) or player.is_on_ground:
			Input.action_release("hook")
			_hook_target = null
			player.pilot_aim = Vector2.ZERO
	# --- ne tombe jamais : voir _pilot_guard (appelé par Player.die) ---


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
			RaceManager.pilot_skipped = true   # course raccourcie : pas de record
		var cs = course.respawn_sample(player.global_position)
		if cs == null:
			return false
		player.teleport_to(cs.pos, cs.vel)
		_show_toast("Coup de pouce !")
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
	_show_toast("Coup de pouce !")
	print("[PILOTE AUTO] rattrapé : posé en x=%d" % landing.x)
	return true
