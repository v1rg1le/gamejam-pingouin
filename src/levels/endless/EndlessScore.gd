extends CanvasLayer
# =============================================================================
#  EndlessScore.gd — [SANS FIN 1.33] mode Score du niveau Sans fin
# =============================================================================
#  Demande de Manu : en Score, le but est d'aller le plus loin possible.
#   - compteur de MÈTRES en haut au centre (comme Alto's Odyssey), record dessous ;
#   - 3 VIES, affichées en têtes de Pinpouin en haut à gauche : chaque chute
#     en coûte une (on réapparaît avant le trou raté), à la 3e c'est fini ;
#   - MÉDAILLES à la distance : bronze 1 km, argent 3 km, or 5 km
#     (meilleure médaille et record gardés, affichés au menu).
#  Créé par EndlessGenerator quand le mode Score est choisi.
#  Les figures restent affichées par le HUD habituel (RaceHud, sans chrono).
# =============================================================================

const LIVES := 3
## Pixels par mètre : réglé aux bots pour que l'or (5 km) corresponde à une
## bonne partie d'un « bon joueur » (bot qui saute et utilise bien le grappin).
const PX_PER_METER := 55.0   # [1.34] réglé aux bots avec la physique par défaut (1.33 : 40)
## Distances des médailles (mètres) : bronze, argent, or.
const MEDAL_METERS := [1000, 3000, 5000]
const MEDAL_NAMES := ["", "BRONZE", "ARGENT", "OR"]
const MEDAL_COLORS := [Color.WHITE, Color(0.85, 0.55, 0.3), Color(0.82, 0.86, 0.92), Color(1, 0.84, 0.25)]
const LEVEL_KEY := "res://src/levels/LevelEndless.tscn"   # clé du record / de la médaille
const SAVE_SECTION := "endless"

var player = null
var lives := LIVES
var meters := 0
var best := 0              # record (mètres) avant cette partie
var over := false          # partie terminée
var _start_x := 0.0
var _max_x := 0.0
var _ui_root: Control = null
var _dist_label: Label
var _best_label: Label
var _next_label: Label
var _ghost_label: Label        # [FANTÔME SANS FIN 1.36] « Fantôme : 120 m devant »
var _ghost_tick := 0.0
var _heads: Array = []
var _over_panel: PanelContainer = null
var _new_ghost := false        # [FANTÔME SANS FIN 1.36] cette partie est devenue le fantôme


func setup(p) -> void:
	player = p
	_start_x = p.global_position.x
	_max_x = _start_x
	p.died.connect(_on_died)


func _ready() -> void:
	layer = 36                      # au-dessus du jeu, sous le menu pause (60)
	best = get_best_meters()
	# --- distance : en haut au centre
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.offset_left = -220
	top.offset_right = 220
	top.offset_top = 8
	top.add_theme_constant_override("separation", -4)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_dist_label = _make_label(40, Color.WHITE)
	_best_label = _make_label(18, Color(1, 0.94, 0.4))
	_next_label = _make_label(16, Color(0.75, 0.95, 1.0))
	# [FANTÔME SANS FIN 1.36] écart avec le fantôme (souvent hors de l'écran)
	_ghost_label = _make_label(16, Color(0.55, 0.8, 1.0))
	for l in [_dist_label, _best_label, _next_label, _ghost_label]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		top.add_child(l)
	_best_label.text = "Record  " + format_meters(best) if best > 0 else "Premier essai !"
	# --- vies : 3 têtes de Pinpouin en haut à gauche (découpées dans le sprite
	# du pingouin, aucune image ajoutée)
	var lives_box := HBoxContainer.new()
	lives_box.position = Vector2(18, 14)
	lives_box.add_theme_constant_override("separation", 6)
	lives_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lives_box)
	var head := AtlasTexture.new()
	head.atlas = load("res://sprites/pingouin/Ninja-Chinstrap_idle.png")
	head.region = Rect2(25, 5, 26, 24)          # la tête avec le bandeau ninja
	for i in LIVES:
		var tr := TextureRect.new()
		tr.texture = head
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # pixel art net
		tr.custom_minimum_size = Vector2(52, 48)
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lives_box.add_child(tr)
		_heads.append(tr)
	_ui_root = UiScaler.apply(self)   # [RESPONSIVE] agrandi sur téléphone
	_update_labels()


func _make_label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.14, 0.26))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _physics_process(_delta: float) -> void:
	if over or player == null or not is_instance_valid(player):
		return
	_update_ghost_gap(_delta)
	# distance = point le plus loin atteint (une chute ne fait pas reculer le compteur)
	_max_x = maxf(_max_x, player.global_position.x)
	var m := int((_max_x - _start_x) / PX_PER_METER)
	if m != meters:
		var before := medal_for(meters)
		meters = m
		_update_labels()
		var now := medal_for(meters)
		if now > before:
			_flash_medal(now)


func _update_labels() -> void:
	_dist_label.text = format_meters(meters)
	var next := ""
	for i in MEDAL_METERS.size():
		if meters < MEDAL_METERS[i]:
			next = "%s à %s" % [MEDAL_NAMES[i + 1].capitalize(), format_meters(MEDAL_METERS[i])]
			break
	var got := medal_for(meters)
	_next_label.text = ("Médaille : %s" % MEDAL_NAMES[got].capitalize() if got > 0 else "") \
		+ ("   ·   " if got > 0 and next != "" else "") + next
	if meters > best and best > 0:
		_best_label.text = "NOUVEAU RECORD !"
	for i in _heads.size():
		_heads[i].modulate = Color.WHITE if i < lives else Color(0.25, 0.3, 0.4, 0.45)


# --- vies --------------------------------------------------------------------
func _on_died() -> void:
	if over:
		return
	lives -= 1
	_update_labels()
	# petite secousse de la tête perdue
	if lives >= 0 and lives < _heads.size():
		var t := create_tween()
		t.tween_property(_heads[lives], "scale", Vector2(1.4, 1.4), 0.12)
		t.tween_property(_heads[lives], "scale", Vector2.ONE, 0.2)
	if lives <= 0:
		_game_over()


func _game_over() -> void:
	over = true
	get_tree().create_timer(0.9).timeout.connect(func(): Sfx.play("bonus_fin"))   # [BRUITAGES 1.34]
	var medal := medal_for(meters)
	var record := meters > best
	if record:
		_save_best_meters(meters)
	if medal > RaceManager.get_best_medal(LEVEL_KEY):
		RaceManager._save_best_medal(LEVEL_KEY, medal)
	# [FANTÔME SANS FIN 1.36] la partie devient le fantôme si elle est allée le plus loin
	_new_ghost = RaceManager.save_endless_ghost(meters)
	# le pingouin s'arrête après son fondu de chute
	get_tree().create_timer(0.3).timeout.connect(func():
		if is_instance_valid(player):
			player.process_mode = Node.PROCESS_MODE_DISABLED)
	_show_over_panel(medal, record)


func _show_over_panel(medal: int, record: bool) -> void:
	# [MENUS 2.1] (maquette 30) même carte de fin que les courses : distance en
	# grand, médaille, prochain objectif ; « Rejouer » (même terrain, contre
	# le fantôme) est le bouton principal, c'est ce qu'on fait le plus.
	var note := ""
	if record:
		note = "NOUVEAU RECORD"
	# [FANTÔME SANS FIN 1.36]
	var ghost_m: int = RaceManager.endless_ghost_meters()
	if _new_ghost:
		note += ("  ·  " if note != "" else "") + "C'est ton nouveau fantôme !"
	elif ghost_m > 0 and meters < ghost_m:
		note += ("  ·  " if note != "" else "") + "Fantôme : %s (encore %s)" % [format_meters(ghost_m), format_meters(ghost_m - meters)]
	var lines := []
	if not record and best > 0:
		lines.append(["Record", format_meters(best)])
	if medal < MEDAL_METERS.size():
		lines.append(["Prochaine médaille (%s)" % MEDAL_NAMES[medal + 1].to_lower(), format_meters(MEDAL_METERS[medal])])
	# [FANTÔME SANS FIN 1.36] « Rejouer » = même terrain contre le fantôme ;
	# « Nouveau terrain » = terrain neuf, sans fantôme
	var buttons := [["Rejouer (même terrain)", "primary", func():
				RaceManager.endless_replay_seed = RaceManager.race_seed
				get_tree().reload_current_scene()],
			["Nouveau terrain", "light", func():
				RaceManager.endless_new_terrain = true
				get_tree().reload_current_scene()],
			["Menu", "", func(): get_tree().change_scene_to_file("res://src/screens/LevelSelectionScreen.tscn")]]
	_over_panel = Menu21.result_card(_ui_root if _ui_root != null else self, {
		"title": "PLUS DE VIES !", "highlight": "", "medal": medal, "big": format_meters(meters),
		"note": note, "lines": lines, "buttons": buttons})


# --- médailles -----------------------------------------------------------------
static func medal_for(m: int) -> int:
	var medal := 0
	for i in MEDAL_METERS.size():
		if m >= MEDAL_METERS[i]:
			medal = i + 1
	return medal


func _flash_medal(medal: int) -> void:
	Sfx.play("record")   # [BRUITAGES 1.34]
	get_tree().create_timer(0.8).timeout.connect(func(): Sfx.voice("voix_joie"))   # [SONS DE LÉO 1.94]
	var l := _make_label(44, MEDAL_COLORS[medal])
	l.text = "MÉDAILLE %s !" % MEDAL_NAMES[medal]
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.offset_left = -300
	l.offset_right = 300
	l.offset_top = -140
	l.offset_bottom = -80
	(_ui_root if _ui_root != null else self).add_child(l)
	var t := create_tween()
	t.tween_interval(1.4)
	t.tween_property(l, "modulate:a", 0.0, 0.6)
	t.tween_callback(l.queue_free)


static func format_meters(m: int) -> String:
	if m < 1000:
		return "%d m" % m
	if m % 1000 == 0:
		return "%d km" % (m / 1000)          # « 1 km », pas « 1,00 km »
	return ("%.2f km" % (m / 1000.0)).replace(".", ",")


# --- record (fichier d'options de RaceManager) --------------------------------
static func get_best_meters() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(RaceManager.CONFIG_PATH) != OK:
		return 0
	return int(cfg.get_value(SAVE_SECTION, "best_meters", 0))


func _save_best_meters(m: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(RaceManager.CONFIG_PATH)
	cfg.set_value(SAVE_SECTION, "best_meters", m)
	cfg.save(RaceManager.CONFIG_PATH)



# [FANTÔME SANS FIN 1.36] Écart avec le fantôme, en mètres, 4 fois par seconde.
# Le fantôme du Sans fin est vite hors de l'écran (devant ou derrière) : ce
# texte dit où il est. Il s'efface quand le fantôme a fini sa partie.
func _update_ghost_gap(delta: float) -> void:
	_ghost_tick -= delta
	if _ghost_tick > 0.0:
		return
	_ghost_tick = 0.25
	var g = RaceManager._ghost_node
	if g == null or not is_instance_valid(g) or g.modulate.a < 0.05:
		_ghost_label.text = ""
		return
	var gap := int((g.global_position.x - player.global_position.x) / PX_PER_METER)
	if absi(gap) < 15:
		_ghost_label.text = "Fantôme : à côté de toi !"
	elif gap > 0:
		_ghost_label.text = "Fantôme : %s devant" % format_meters(gap)
	else:
		_ghost_label.text = "Fantôme : %s derrière" % format_meters(-gap)
