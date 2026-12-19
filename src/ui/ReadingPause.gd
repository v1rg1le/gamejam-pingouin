extends CanvasLayer
class_name ReadingPause
# =============================================================================
#  ReadingPause.gd — [AIDE 1.7] « pause lecture » : un texte au centre de
#  l'écran, le jeu en pause, on repart en appuyant sur n'importe quelle touche
# -----------------------------------------------------------------------------
#  Demande de l'équipe (14/11) : dans le tuto, mettre le jeu en pause pour que
#  le joueur ait le temps de lire ; et une aide en début de niveau, que l'on
#  peut désactiver (écran Options).
#  Utilisé par :
#   - TutorialSign.gd : à chaque panneau du tuto (si Settings.tutorial_pause) ;
#   - RaceManager.gd  : carte d'aide au départ d'un niveau (si Settings.help_on_start).
#  Usage : ReadingPause.open(get_tree(), "titre", "texte")
#  - met le jeu en pause (le chrono s'arrête aussi : ça ne coûte pas de temps) ;
#  - reprise : touche clavier, bouton manette, clic ou toucher. Les 0,4 s
#    suivant l'ouverture sont ignorées, pour ne pas fermer le texte par
#    accident avec une touche déjà enfoncée ;
#  - les touches maintenues (ex. avancer) restent maintenues à la reprise ;
#  - jamais en multijoueur (les autres continuent de courir).
#  Aucun nouvel asset : panneau dessiné en code, mêmes couleurs que le HUD.
# =============================================================================

signal closed

const MIN_DISPLAY_TIME = 0.4   # s pendant lesquelles on ignore les appuis

static var _current = null     # une seule pause lecture à la fois

var _opened_at: float = 0.0
var _was_paused: bool = false


## Ouvre une pause lecture (ou remplace le texte de celle déjà ouverte).
## Renvoie le nœud (signal `closed` à la fermeture), ou null en multijoueur.
static func open(tree: SceneTree, title: String, text: String):
	if NetSession.in_race:
		return null
	if _current != null and is_instance_valid(_current):
		_current._set_text(title, text)
		return _current
	var node = load("res://src/ui/ReadingPause.gd").new()
	tree.root.add_child(node)
	node._set_text(title, text)
	_current = node
	return node


## [MENUS 2.1] Carte d'aide au départ « dessinée » (maquettes 25 et 31) :
## des touches dessinées au lieu d'un pavé de texte. `data` :
##   title, sub          titre jaune + petite ligne (niveau · mode)
##   rows                [[action, "{jump}"], …] : nom à gauche, touches à droite
##   right_title, right  colonne de droite (ex. « Score » et ses règles)
##   notes               lignes en dessous (Chill, Sans fin, bonus…)
##   steps               mode enfant : [[titre, phrase], …] numérotés (remplace rows)
## Même fonctionnement qu'open() : jeu en pause, n'importe quel appui repart.
static func open_card(tree: SceneTree, data: Dictionary):
	if NetSession.in_race:
		return null
	if _current != null and is_instance_valid(_current):
		_current.queue_free()
		_current = null
	var node = load("res://src/ui/ReadingPause.gd").new()
	tree.root.add_child(node)
	node._build_card(data)
	_current = node
	return node


static func is_open() -> bool:
	return _current != null and is_instance_valid(_current)


var _title: Label
var _text: Label
var _hint: Label
var _panel: PanelContainer      # [INTERFACE 1.44] pour vérifier qu'il tient à l'écran


func _init() -> void:
	layer = 70                              # au-dessus du HUD et du menu pause
	process_mode = Node.PROCESS_MODE_ALWAYS # doit vivre pendant la pause
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.15, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	_panel = panel
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.1, 0.22, 0.94)
	style.border_color = Color(1, 0.94, 0.4)
	style.set_border_width_all(4)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	_title = _label(30, Color(1, 0.94, 0.4))
	_text = _label(25, Color(1, 1, 1))
	_hint = _label(17, Color(1, 1, 1, 0.7))
	box.add_child(_title)
	box.add_child(_text)
	box.add_child(_hint)


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _ready() -> void:
	UiScaler.apply(self)   # [RESPONSIVE 1.14] texte plus gros sur téléphone
	_fit_to_screen()
	_was_paused = get_tree().paused
	get_tree().paused = true
	_opened_at = Time.get_ticks_msec() / 1000.0


## [INTERFACE 1.44] L'interface est plus grande sur téléphone (×1,15) : une
## carte d'aide longue (Sans fin, mode Score…) pourrait dépasser de l'écran.
## On garde l'agrandissement voulu, mais jamais plus que ce qui tient (94 %).
func _fit_to_screen() -> void:
	if _panel == null or not is_inside_tree():
		return
	var need: Vector2 = _panel.get_combined_minimum_size()
	var avail: Vector2 = get_viewport().get_visible_rect().size * 0.94
	if need.x <= 0.0 or need.y <= 0.0:
		return
	var s: float = minf(Settings.hud_scale(), minf(avail.x / need.x, avail.y / need.y))
	UiScaler.apply(self, maxf(s, 0.5))


func _set_text(title: String, text: String) -> void:
	_title.text = title
	_title.visible = title != ""
	_text.text = text
	var how := "Touche l'écran" if Settings.controls == Settings.TOUCH else ("Appuie sur un bouton" if Settings.controls == Settings.GAMEPAD else "Appuie sur une touche")
	_hint.text = how + " pour continuer   ·   aide désactivable dans Options"
	_opened_at = Time.get_ticks_msec() / 1000.0
	_fit_to_screen()


func _input(event: InputEvent) -> void:
	# [ENTRÉES 1.14] tri commun (Settings.is_continue_press) : les touches de
	# volume ne ferment plus la pause de lecture, et sur téléphone seul un
	# toucher compte. On laisse passer les autres événements (ex. volume).
	var is_press: bool = Settings.is_continue_press(event)
	if not is_press:
		return
	# on « mange » l'appui : il ne doit ni ouvrir le menu pause (Échap), ni
	# déclencher un saut ou le grappin à la reprise
	get_viewport().set_input_as_handled()
	if Time.get_ticks_msec() / 1000.0 - _opened_at < MIN_DISPLAY_TIME:
		return
	_on_never_link(event)   # [MENUS 2.1] « Ne plus afficher » touché ?
	close()


func close() -> void:
	get_tree().paused = _was_paused
	_current = null
	emit_signal("closed")
	queue_free()


# =============================================================================
#  [MENUS 2.1] Carte d'aide au départ (voir open_card)
# -----------------------------------------------------------------------------
#  Avant : un pavé de texte (« Avancer : Flèche droite ou D    Reculer… »)
#  qu'il fallait lire en entier. Maintenant : une ligne par action avec les
#  touches DESSINÉES (ou les boutons de la manette / de l'écran, selon
#  l'appareil, comme les panneaux du tuto), les règles du score à part, un
#  gros bouton « C'est parti ! » et un lien « Ne plus afficher » (coupe l'aide
#  au départ, réglable dans Options → Jeu).
#  Mode enfant : 4 étapes numérotées, phrases courtes.
# =============================================================================
var _never_link: Button = null   # « Ne plus afficher » (zone testée dans _input)


func _build_card(data: Dictionary) -> void:
	var box: VBoxContainer = _title.get_parent()
	_panel.theme = Menu21.theme()
	_panel.add_theme_stylebox_override("panel", Menu21._flat(Color(Menu21.PANEL, 0.97), 28, 3, Color(1, 1, 1, 0.75), 34, 26))
	box.add_theme_constant_override("separation", 12)
	_title.text = str(data.get("title", ""))
	_title.add_theme_font_override("font", Menu21.FONT_BOLD)
	_title.add_theme_font_size_override("font_size", 40)
	_title.add_theme_color_override("font_color", Menu21.YEL)
	_text.visible = false
	_hint.visible = false
	var sub := Menu21.hint_label(str(data.get("sub", "")), 18, false)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.visible = sub.text != ""
	box.add_child(sub)
	box.move_child(sub, _title.get_index() + 1)
	var steps: Array = data.get("steps", [])
	if not steps.is_empty():
		# --- mode enfant : étapes numérotées
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 14)
		box.add_child(col)
		for i in steps.size():
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 18)
			col.add_child(row)
			var n := Label.new()
			n.text = str(i + 1)
			n.custom_minimum_size = Vector2(52, 52)
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			n.add_theme_font_override("font", Menu21.FONT_BOLD)
			n.add_theme_font_size_override("font_size", 28)
			n.add_theme_color_override("font_color", Menu21.INK)
			n.add_theme_stylebox_override("normal", Menu21._flat(Menu21.BTN, 26, 3, Color.WHITE, 0, 0))
			row.add_child(n)
			var tcol := VBoxContainer.new()
			tcol.add_theme_constant_override("separation", 0)
			row.add_child(tcol)
			var t := Label.new()
			t.text = TutorialSign.resolve_text(str(steps[i][0]))
			t.add_theme_font_override("font", Menu21.FONT_BOLD)
			t.add_theme_font_size_override("font_size", 26)
			tcol.add_child(t)
			tcol.add_child(Menu21.hint_label(TutorialSign.resolve_text(str(steps[i][1])), 18, false))
	else:
		# --- actions et touches (à gauche) + score (à droite)
		var cols := HBoxContainer.new()
		cols.add_theme_constant_override("separation", 46)
		box.add_child(cols)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 20)
		grid.add_theme_constant_override("v_separation", 10)
		cols.add_child(grid)
		for r in data.get("rows", []):
			var l := Label.new()
			l.text = str(r[0])
			l.add_theme_font_override("font", Menu21.FONT_BOLD)
			l.add_theme_font_size_override("font_size", 21)
			grid.add_child(l)
			var keys := HBoxContainer.new()
			keys.add_theme_constant_override("separation", 8)
			grid.add_child(keys)
			for part in TutorialSign.resolve_text(str(r[1])).split(" ou "):
				keys.add_child(Menu21.keycap(_short_key(part), 17))
		var right: Array = data.get("right", [])
		if not right.is_empty():
			var rc := VBoxContainer.new()
			rc.add_theme_constant_override("separation", 6)
			cols.add_child(rc)
			rc.add_child(Menu21.section_label(str(data.get("right_title", "")), 24))
			for line in right:
				var l2 := Menu21.hint_label(str(line), 19, false)
				l2.add_theme_color_override("font_color", Color.WHITE)
				rc.add_child(l2)
	for note in data.get("notes", []):
		var nl := Menu21.hint_label(str(note), 18, false)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(nl)
	# gros bouton (n'importe quel appui ferme la carte, comme avant)
	var go_holder := CenterContainer.new()
	box.add_child(go_holder)
	# [PAUSE 2.38] « button » / « foot » / « no_never » : la même carte sert de
	# rappel des touches dans le menu pause (bouton « Retour », pas de lien
	# « Ne plus afficher »)
	var go := Menu21.button(str(data.get("button", "C'est parti !" if steps.is_empty() else "On y va !")), "primary", 360, 66, 26)
	go.focus_mode = Control.FOCUS_NONE
	go.mouse_filter = Control.MOUSE_FILTER_IGNORE
	go_holder.add_child(go)
	var how := "Touche l'écran" if Settings.controls == Settings.TOUCH else ("Appuie sur un bouton" if Settings.controls == Settings.GAMEPAD else "Appuie sur une touche")
	var foot := Menu21.hint_label(how + str(data.get("foot", " pour partir")), 15, false)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(foot)
	if data.get("no_never", false):
		_opened_at = Time.get_ticks_msec() / 1000.0
		_fit_to_screen.call_deferred()
		return
	var link_holder := CenterContainer.new()
	box.add_child(link_holder)
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°63
	#   avant : « "Ne plus afficher cette aide (Options → Jeu)" »
	_never_link = Menu21.button("Ne plus afficher cette aide", "link", 0, 36, 15)
	_never_link.focus_mode = Control.FOCUS_NONE
	_never_link.mouse_filter = Control.MOUSE_FILTER_IGNORE   # (zone testée à la main dans _input)
	link_holder.add_child(_never_link)
	_opened_at = Time.get_ticks_msec() / 1000.0
	_fit_to_screen.call_deferred()


## Noms de touches longs -> symboles courts pour les touches dessinées.
func _short_key(k: String) -> String:
	var map := {"Flèche droite": "→", "Flèche gauche": "←", "Flèche haut": "↑", "Flèche bas": "↓", "Espace": "Espace"}
	return map.get(k.strip_edges(), k.strip_edges())


## [MENUS 2.1] Un appui sur « Ne plus afficher » coupe l'aide au départ
## (même réglage que Options → Jeu → Aide en début de niveau).
func _on_never_link(event: InputEvent) -> bool:
	if _never_link == null or not is_instance_valid(_never_link):
		return false
	var pos := Vector2(-1, -1)
	if event is InputEventMouseButton:
		pos = event.position
	elif event is InputEventScreenTouch:
		pos = event.position
	else:
		return false
	if _never_link.get_global_rect().has_point(_to_local_canvas(pos)):
		Settings.set_option("help_on_start", false)
		return true
	return false


## Position écran -> position dans le repère des Control de ce calque (agrandi
## par UiScaler).
func _to_local_canvas(p: Vector2) -> Vector2:
	return transform.affine_inverse() * p
