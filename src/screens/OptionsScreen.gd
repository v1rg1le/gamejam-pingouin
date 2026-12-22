extends Control
# =============================================================================
#  OptionsScreen.gd — [OPTIONS 1.7] écran des réglages
# -----------------------------------------------------------------------------
#  Ouvert depuis la sélection des niveaux (bouton "Options").
#  Colonne gauche "AIDE ET SON" (tout est mémorisé dans user://pinpouin.cfg) :
#   - Aide en début de niveau : carte des commandes + du score, jeu en pause
#     au départ de chaque niveau (Settings.help_on_start) ;
#   - Pause pour lire les panneaux du tuto (Settings.tutorial_pause) ;
#   - Courir contre mon fantôme (RaceManager.ghost_enabled, même réglage que
#     l'interrupteur du menu des niveaux) ;
#   - Volume de la musique (Settings.music_volume) ;
#   - [PHYSIQUE 1.10] Panneau de réglage physique : bouton ⚙ en jeu en mode
#     tactile (au clavier, F2 ouvre le panneau dans tous les cas).
#  Colonne droite "ÉCHANGER DES FANTÔMES" (marche aussi sur téléphone) :
#   - une ligne par course où l'on a un record : bouton "Copier" -> le
#     fantôme est mis dans le presse-papiers sous forme de texte, à envoyer
#     par message à un ami ;
#   - "Coller le fantôme d'un ami" : lit le presse-papiers et ajoute le
#     fantôme (RaceManager.import_ghost_text) ;
#   - "Dossier des fantômes" (PC seulement) : comme dans le menu des niveaux.
#
#  [OPTIONS 1.72] Demande de l'équipe : « ranger le menu des options, comme
#  un vrai UX designer, par catégorie, avec des onglets sur le côté ».
#  Les réglages sont maintenant répartis en ONGLETS à gauche :
#    JEU          mode enfant, aide au début, clin d'œil, tuto figé, fantôme
#    AFFICHAGE    plein écran (F11), taille de l'interface, zoom libre,
#                 flèches des joueurs (multi)
#    SON          musique, effets
#    FANTÔMES     échange de fantômes (l'ancienne colonne de droite)
#    DÉVELOPPEUR  panneau physique (F2), vitesse (F3), air et frottement sous
#                 la vitesse, figure fixée pour la touche FIGURE
#  Les nœuds de la scène (et les variables qui les désignent) sont gardés : ils
#  sont simplement déplacés dans les pages des onglets par _build_tabs(), à la
#  fin de _ready(). Clavier / manette : haut / bas dans les onglets, droite
#  pour entrer dans la page, gauche pour revenir aux onglets.
# =============================================================================

## [OPTIONS 1.72] Onglets, dans l'ordre : [clé, titre affiché]
# [TOUCHES 2.6] onglet « Touches » (changer les touches du clavier et de la manette)
const TABS := [["jeu", "JEU"], ["touches", "TOUCHES"], ["grappin", "GRAPPIN"], ["affichage", "AFFICHAGE"], ["son", "SON"], ["fantomes", "FANTÔMES"], ["dev", "DÉVELOPPEUR"]]
## [OPTIONS 1.72] Dernier onglet ouvert (gardé tant que le jeu tourne)
static var _last_tab := "jeu"
var _pages := {}          # clé -> VBoxContainer de la page
var _tab_buttons := {}    # clé -> Button de l'onglet

# Courses qui peuvent avoir un fantôme (mêmes niveaux que le menu "COURSES")
const RACES = [
	["Tutoriel", "res://src/levels/LevelBateau.tscn"],   # [1.24] « Tuto : Bateau » -> « Tutoriel » (Léo)
	["Flat and fun", "res://src/levels/LevelRandomFlat.tscn"],
	["Corridor", "res://src/levels/LevelRandomCorridor.tscn"],
	["Nice Slope", "res://src/levels/LevelRandomNiceSlope.tscn"],
	["Hook, you fool !", "res://src/levels/LevelRandomGap.tscn"],
	["Spaghetti", "res://src/levels/LevelRandomSpaghetti.tscn"],
	["L'Œuf", "res://src/levels/LevelEgg.tscn"],   # [MENUS 1.61] nouveau niveau, ajouté ici aussi
	["Le Gruyère de glace", "res://src/levels/LevelGruyere.tscn"],   # [GRUYÈRE 1.62] maquette de la partie 1, à tester
	["Sans fin", "res://src/levels/LevelEndless.tscn"],   # [FANTÔME SANS FIN 1.36] défi à distance
]

@onready var help_on_start: CheckButton = $Margin/VBox/Columns/GamePanel/VBox/HelpOnStart
@onready var tutorial_pause: CheckButton = $Margin/VBox/Columns/GamePanel/VBox/TutorialPause
@onready var ghost_enabled: CheckButton = $Margin/VBox/Columns/GamePanel/VBox/GhostEnabled
@onready var physics_panel: CheckButton = $Margin/VBox/Columns/GamePanel/VBox/PhysicsPanel   # [PHYSIQUE 1.10]
@onready var music_slider: HSlider = $Margin/VBox/Columns/GamePanel/VBox/MusicSlider
@onready var ghost_list: VBoxContainer = $Margin/VBox/Columns/GhostPanel/VBox/GhostList
@onready var paste_button: Button = $Margin/VBox/Columns/GhostPanel/VBox/PasteButton
@onready var folder_button: Button = $Margin/VBox/Columns/GhostPanel/VBox/FolderButton
@onready var status_label: Label = $Margin/VBox/StatusLabel
@onready var back_button: Button = $Margin/VBox/Bottom/BackButton
@onready var version_label: Label = $Margin/VBox/Bottom/VersionLabel


func _ready() -> void:
	# [MENUS 1.61] largeur commune des menus (marge de 5 %) : les deux
	# panneaux se partagent toute la largeur
	MenuLayout.fit($Margin)
	MenuLayout.widen_panels($Margin/VBox/Columns)
	version_label.text = "v" + str(ProjectSettings.get_setting("application/config/version", "?"))
	# --- Aide et son
	help_on_start.button_pressed = Settings.help_on_start
	help_on_start.toggled.connect(func(v): Settings.set_option("help_on_start", v))
	tutorial_pause.button_pressed = Settings.tutorial_pause
	tutorial_pause.toggled.connect(func(v): Settings.set_option("tutorial_pause", v))
	ghost_enabled.button_pressed = RaceManager.ghost_enabled
	ghost_enabled.toggled.connect(RaceManager.set_ghost_enabled)
	# [PHYSIQUE 1.10] affiche le bouton ⚙ en jeu (tactile) ; F2 marche toujours au clavier
	physics_panel.button_pressed = Settings.physics_panel
	physics_panel.toggled.connect(func(v): Settings.set_option("physics_panel", v))
	# [MAÎTRE 1.19] « Clin d'œil du maître » : même style que les autres
	# interrupteurs (copie du bouton « Aide en début de niveau »), juste après lui
	var wink: CheckButton = help_on_start.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS)   # sans copier ses signaux
	wink.name = "MasterWink"
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°20
	#   avant : « "Clin d'œil du maître ninja" »
	wink.text = "Clin d'œil du Maître"
	help_on_start.get_parent().add_child(wink)
	help_on_start.get_parent().move_child(wink, help_on_start.get_index() + 1)
	wink.button_pressed = Settings.master_wink
	wink.toggled.connect(func(v): Settings.set_option("master_wink", v))
	# [2.39] interrupteur retiré avec le Maître du fond (MasterClone.ENABLED = false).
	# Code d'origine gardé en commentaire pour le remettre plus tard :
	## [MAÎTRE 2.38] le Maître montre l'exercice dans le niveau derrière (tutos),
	## même style, juste après le clin d'œil (choix de l'équipe : désactivable)
	#var mclone: CheckButton = help_on_start.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS)
	#mclone.name = "MasterClone"
	#mclone.text = "Le Maître montre l'exercice (tutos)"
	#mclone.tooltip_text = "Dans le tuto et au dojo, le Maître fait l'exercice juste devant toi,\nsur le même niveau, dessiné plus loin derrière."
	#help_on_start.get_parent().add_child(mclone)
	#help_on_start.get_parent().move_child(mclone, wink.get_index() + 1)
	#mclone.button_pressed = Settings.master_clone
	#mclone.toggled.connect(func(v): Settings.set_option("master_clone", v))
	# [MODE ENFANT 1.23] même style, juste au-dessus de l'aide (le plus visible)
	var kid: CheckButton = help_on_start.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS)
	kid.name = "KidMode"
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°58
	#   avant : « kid.text = "Mode enfant (avance tout seul + aide)" »
	kid.text = "Mode enfant"
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°59
	#   avant : « "Pinpouin avance tout seul au sol, reçoit un coup de pouce dans les creux,\nles boutons… »
	kid.tooltip_text = "Pinpouin avance tout seul et ne tombe jamais.\n▶ et PUMP clignotent quand il faut les toucher.\nBoutons plus gros. Pas en multijoueur."
	help_on_start.get_parent().add_child(kid)
	help_on_start.get_parent().move_child(kid, help_on_start.get_index())
	kid.button_pressed = Settings.kid_mode
	kid.toggled.connect(func(v): Settings.set_option("kid_mode", v))
	# [PILOTE AUTO 2.0] juste sous le mode enfant (qu'il complète)
	var pilot: CheckButton = help_on_start.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS)
	pilot.name = "KidAutopilot"
	pilot.text = "Mode enfant : pilote automatique"
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°60
	#   avant : « "Si l'enfant ne touche plus à rien pendant 3 secondes, un pilote\nprend le relais : il … »
	pilot.tooltip_text = "Après 3 s sans toucher, un pilote joue à sa place.\nIl rend la main dès qu'on touche à quelque chose."
	help_on_start.get_parent().add_child(pilot)
	help_on_start.get_parent().move_child(pilot, kid.get_index() + 1)
	pilot.button_pressed = Settings.kid_autopilot
	pilot.disabled = not Settings.kid_mode
	pilot.toggled.connect(func(v): Settings.set_option("kid_autopilot", v))
	kid.toggled.connect(func(v): pilot.disabled = not v)
	# [VITESSE 1.48] « Afficher la vitesse de Pinpouin » : même style (copie du
	# bouton « Aide en début de niveau »), juste sous « Panneau de réglage
	# physique » (les deux options « pour regarder sous le capot »)
	var speed: CheckButton = help_on_start.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS)
	speed.name = "ShowSpeed"
	speed.text = "Afficher la vitesse de Pinpouin"
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°64
	#   avant : « "Compteur en haut à droite : km/h, px/s et une jauge.\nLa jauge devient orange quand Pi… »
	speed.tooltip_text = "Compteur en haut à droite. La jauge devient orange\nquand Pinpouin va trop vite et que le jeu le freine.\nF3 l'allume ou l'éteint en jeu."
	physics_panel.get_parent().add_child(speed)
	physics_panel.get_parent().move_child(speed, physics_panel.get_index() + 1)
	speed.button_pressed = Settings.show_speed
	speed.toggled.connect(func(v): Settings.set_option("show_speed", v))
	music_slider.value = Settings.music_volume
	music_slider.value_changed.connect(func(v): Settings.set_option("music_volume", v))
	_add_sfx_slider()       # [BRUITAGES 1.34] juste sous la musique
	_add_ui_size_slider()   # [RESPONSIVE 1.14]
	_add_arrows_choice()    # [FLÈCHES 1.16]
	# --- Fantômes
	_fill_ghost_list()
	paste_button.pressed.connect(_on_paste)
	folder_button.visible = not Settings.is_mobile_device and not Settings.is_web   # [WEB 1.17]
	folder_button.pressed.connect(func():
		OS.shell_open(ProjectSettings.globalize_path(RaceManager.GHOST_DIR)))
	back_button.pressed.connect(_go_back)
	_build_tabs()   # [OPTIONS 1.72] rangement en onglets (voir l'en-tête)
	_style21()      # [MENUS 2.1] nouveau style (voir la section en bas)
	if Settings.controls != Settings.TOUCH:
		_tab_buttons[_last_tab].grab_focus()


func _fill_ghost_list() -> void:
	for c in ghost_list.get_children():
		c.queue_free()
	var n := 0
	for race in RACES:
		var best: float = RaceManager.get_best_time(race[1])
		var endless: bool = race[1].ends_with("LevelEndless.tscn")
		# [FANTÔME SANS FIN 1.36] Sans fin : le fantôme garde -mètres (pas un temps)
		if (best < 0.0) != endless or (endless and best == -1.0 and RaceManager.load_best_ghost(race[1]) == null):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var l := Label.new()
		l.text = "%s   %s" % [race[0], ("%d m" % -int(best)) if endless else RaceManager.format_time(best)]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("font_size", 17)
		l.add_theme_color_override("font_color", Color(1, 1, 1))
		var b := Button.new()
		b.text = "Copier"
		b.custom_minimum_size = Vector2(100, 38)
		b.pressed.connect(_on_copy.bind(race[1], race[0]))
		row.add_child(l)
		row.add_child(b)
		ghost_list.add_child(row)
		n += 1
	if n == 0:
		var l := Label.new()
		l.text = "Pas encore de record : termine une course !"
		l.add_theme_font_size_override("font_size", 16)
		l.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
		ghost_list.add_child(l)


func _on_copy(level_path: String, race_name: String) -> void:
	var text := RaceManager.export_ghost_text(level_path)
	if text == "":
		status_label.text = "Pas de fantôme pour cette course."
		return
	DisplayServer.clipboard_set(text)
	status_label.text = "Fantôme « %s » copié (%d Ko de texte) : colle-le dans un message pour ton ami." % [race_name, ceili(text.length() / 1024.0)]


func _on_paste() -> void:
	var text := DisplayServer.clipboard_get()
	if text.strip_edges() == "":
		status_label.text = "Le presse-papiers est vide : copie d'abord le message de ton ami."
		return
	status_label.text = RaceManager.import_ghost_text(text)
	_fill_ghost_list()


# =============================================================================
#  [TOUCHES 2.6] Onglet « Touches » : changer les touches
# -----------------------------------------------------------------------------
#  Demande de l'équipe (09/12) : « mettre la possibilité de remap les
#  touches ». Une ligne par action (Avancer, Reculer, Saut, PUMP, Figure,
#  Tourner ↺ / ↻, Grappin, Tirer) avec 2 cases CLAVIER / SOURIS et 2 cases
#  MANETTE. On touche une case, elle devient jaune (« Appuie… ») et la
#  touche (ou le bouton, la gâchette) suivante prend sa place :
#   - Échap annule, Suppr / Retour arrière vide la case ;
#   - une touche déjà prise par une autre action : les deux ÉCHANGENT
#     (message en bas de l'écran) ;
#   - touches système refusées : Échap, Tab, F2, F3, F11, Start, Back ;
#   - au bout de 6 s sans rien, on annule.
#  « Tout remettre comme avant » rend les touches d'origine.
#  Le travail sur l'InputMap et l'enregistrement : KeyBindings.gd.
# =============================================================================
const LISTEN_DELAY := 0.25   # s : on ignore l'appui qui vient d'ouvrir la case
const LISTEN_TIMEOUT := 6.0  # s : sans rien, on annule
var _key_buttons := []       # [{button, action, pad, index}]
var _listen := {}            # case en attente d'une touche ({} : aucune)
var _listen_ms := 0


func _build_keys_page(page: VBoxContainer) -> void:
	page.add_child(_hint("Touche une case puis appuie sur la nouvelle touche. Échap : annuler · Suppr : vider la case."))
	# en-tête des colonnes
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(_keys_cell_label("", 230))
	head.add_child(_keys_cell_label("CLAVIER / SOURIS", 2 * 150 + 10))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(14, 0)
	head.add_child(gap)
	head.add_child(_keys_cell_label("MANETTE", 2 * 130 + 10))
	page.add_child(head)
	for a in KeyBindings.ACTIONS:
		var row := HBoxContainer.new()
		row.name = "Keys_" + str(a[0])
		row.add_theme_constant_override("separation", 10)
		# nom + petite explication
		var names := VBoxContainer.new()
		names.custom_minimum_size = Vector2(230, 0)
		names.add_theme_constant_override("separation", 0)
		var n := Label.new()
		n.text = a[1]
		n.add_theme_font_override("font", Menu21.FONT_BOLD)
		n.add_theme_font_size_override("font_size", 19)
		names.add_child(n)
		if a[2] != "":
			var h := Label.new()
			h.text = a[2]
			h.add_theme_font_size_override("font_size", 14)
			h.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
			names.add_child(h)
		row.add_child(names)
		for pad in [false, true]:
			if pad:
				var g := Control.new()
				g.custom_minimum_size = Vector2(14, 0)
				row.add_child(g)
			for i in KeyBindings.SLOTS:
				var b := Button.new()
				b.custom_minimum_size = Vector2(130 if pad else 150, 46)
				b.add_theme_font_size_override("font_size", 17)
				b.clip_text = true
				b.pressed.connect(_start_listen.bind(b, String(a[0]), pad, i))
				row.add_child(b)
				_key_buttons.append({"button": b, "action": String(a[0]), "pad": pad, "index": i})
		page.add_child(row)
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°62
	#   avant : « "Fixes : Échap / Start (pause et retour), Tab / Back (passer un atelier du tuto), F2, F… »
	page.add_child(_hint("Touches fixes : Échap / Start (pause, retour), Tab / Back (passer), F2, F3, F11. Manette : viser au stick droit."))
	var reset := Button.new()
	reset.name = "KeysReset"
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°61
	#   avant : « reset.text = "Tout remettre comme avant" »
	reset.text = "Remettre les touches d'origine"
	reset.custom_minimum_size = Vector2(0, 50)
	reset.add_theme_font_size_override("font_size", 18)
	reset.pressed.connect(func():
		_stop_listen()
		KeyBindings.reset_all()
		_refresh_keys()
		status_label.text = "Touches d'origine remises.")
	page.add_child(reset)
	_refresh_keys()


func _keys_cell_label(text: String, width: float) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(width, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", Menu21.FONT_BOLD)
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	return l


## Remet le texte de toutes les cases (un échange peut en changer plusieurs).
func _refresh_keys() -> void:
	for k in _key_buttons:
		var b: Button = k.button
		var ev = KeyBindings.slots(k.action, k.pad)[k.index]
		b.text = KeyBindings.short_name(ev)
		b.tooltip_text = KeyBindings.event_name(ev)
		b.remove_theme_stylebox_override("normal")
		b.remove_theme_color_override("font_color")
		b.modulate = Color(1, 1, 1, 0.55) if ev == null else Color.WHITE


func _start_listen(b: Button, action: String, pad: bool, index: int) -> void:
	_stop_listen()
	_listen = {"button": b, "action": action, "pad": pad, "index": index}
	_listen_ms = Time.get_ticks_msec()
	b.text = "Appuie…" if not pad else "Bouton…"
	b.modulate = Color.WHITE
	b.add_theme_stylebox_override("normal", Menu21._flat(Menu21.YEL, 12, 0, Color.TRANSPARENT, 8, 6))
	b.add_theme_color_override("font_color", Menu21.INK)
	status_label.text = ("Appuie sur un bouton de la manette" if pad else "Appuie sur une touche (ou un bouton de la souris)") \
		+ " pour « %s »." % _action_label(action)


func _hits_other_button(_pos: Vector2) -> bool:
	var c := get_viewport().gui_get_hovered_control()
	if c == null:
		return false
	var b: Control = c
	while b != null and not b is BaseButton:
		b = b.get_parent() as Control
	return b != null and (_listen.is_empty() or b != _listen.button)


func _stop_listen() -> void:
	if _listen.is_empty():
		return
	_listen = {}
	_refresh_keys()


func _action_label(action: String) -> String:
	for a in KeyBindings.ACTIONS:
		if a[0] == action:
			return a[1]
	return action


func _process(_delta: float) -> void:
	if not _listen.is_empty() and (Time.get_ticks_msec() - _listen_ms) / 1000.0 > LISTEN_TIMEOUT:
		_stop_listen()
		status_label.text = "Rien n'a changé."


## La case attend une touche : on prend le prochain appui (avant tout le reste).
func _input(event: InputEvent) -> void:
	if _listen.is_empty():
		return
	# un clic (ou un toucher) sur un AUTRE bouton de l'écran : on annule
	# l'attente et on laisse le clic faire son effet (autre case, onglet,
	# Retour…) ; sinon on ne pourrait plus en sortir qu'au clavier
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.pressed \
			and (event.device == InputEvent.DEVICE_ID_EMULATION or _hits_other_button(event.position))):
		_stop_listen()
		status_label.text = ""
		return
	var pressed := false
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		pressed = event.pressed and not event.is_echo()
	elif event is InputEventJoypadMotion:
		pressed = absf(event.axis_value) > 0.6
	if not pressed:
		if not event is InputEventMouseMotion:
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	if (Time.get_ticks_msec() - _listen_ms) / 1000.0 < LISTEN_DELAY:
		return   # (l'appui qui vient d'ouvrir la case)
	var action: String = _listen.action
	var pad: bool = _listen.pad
	var index: int = _listen.index
	if event is InputEventKey and event.keycode == KEY_ESCAPE:
		_stop_listen()
		status_label.text = "Rien n'a changé."
		return
	if event is InputEventKey and (event.keycode == KEY_DELETE or event.keycode == KEY_BACKSPACE):
		_listen = {}
		KeyBindings.assign(action, pad, index, null)
		_refresh_keys()
		status_label.text = "Case vidée."
		return
	# le bon appareil pour cette colonne
	if pad != KeyBindings.is_pad(event):
		return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
			MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		return   # (la molette sert au zoom libre)
	if KeyBindings.is_reserved(event):
		status_label.text = "« %s » est réservée au jeu (pause, retour, plein écran…). Choisis-en une autre." % KeyBindings.event_name(event)
		return
	var ev := KeyBindings.clean(event)
	_listen = {}
	var swapped := KeyBindings.assign(action, pad, index, ev)
	_refresh_keys()
	if swapped != "":
		status_label.text = "« %s » est maintenant pour %s (échangée avec %s)." % [KeyBindings.event_name(ev), _action_label(action), swapped]
	else:
		status_label.text = "« %s » : %s." % [KeyBindings.event_name(ev), _action_label(action)]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		# [MENUS 2.1] ouvertes depuis la pause, les Options « mangent » Échap :
		# sinon le menu pause (en dessous) se fermerait en même temps
		get_viewport().set_input_as_handled()
		_go_back()


## [MENUS 2.1] Vrai quand les Options sont ouvertes PAR-DESSUS le menu pause
## (bouton « Options » de la pause) : « Retour » ferme alors juste la fenêtre
## et on retrouve la pause, sans quitter la course.
var overlay_mode := false
signal closed


func _go_back() -> void:
	if overlay_mode:
		closed.emit()
		queue_free()
		return
	# [MENUS 2.1] retour à l'écran qui a ouvert les Options (écran titre, menu
	# Solo, salon multi…), retenu par Menu21.options_return
	var target: String = Menu21.options_return
	if target == "" or not ResourceLoader.exists(target) or target.ends_with("OptionsScreen.tscn"):
		target = "res://src/screens/MainScreen.tscn"
	get_tree().change_scene_to_file(target)


# [RESPONSIVE 1.14] Réglage « Taille de l'interface » (80 % à 150 %).
# L'interface est déjà agrandie automatiquement sur les petits écrans
# (Settings.auto_ui_scale) ; ce curseur la multiplie, au goût de chacun.
# Créé par code sous le curseur de musique (même style), pour ne pas
# toucher à la scène. Appliqué au relâchement du curseur (sinon l'écran
# changerait de taille sous le doigt pendant qu'on le fait glisser).
# [BRUITAGES 1.34] « Volume des effets » : curseur créé par code sous celui de
# la musique (même style). Un petit son d'essai au relâchement.
func _add_sfx_slider() -> void:
	var box: VBoxContainer = music_slider.get_parent()
	var title: Label = box.get_node("MusicTitle").duplicate()
	title.text = "Volume des effets"
	title.name = "SfxTitle"   # [OPTIONS 1.72] noms pour le rangement en onglets
	var slider := HSlider.new()
	slider.name = "SfxSlider"
	slider.custom_minimum_size = music_slider.custom_minimum_size
	slider.min_value = music_slider.min_value
	slider.max_value = music_slider.max_value
	slider.step = music_slider.step
	slider.value = Settings.sfx_volume
	box.add_child(title)
	box.add_child(slider)
	slider.value_changed.connect(func(v): Settings.set_option("sfx_volume", v))
	slider.drag_ended.connect(func(_c): Sfx.play("figure_ok"))


func _add_ui_size_slider() -> void:
	var box: VBoxContainer = music_slider.get_parent()
	var title: Label = box.get_node("MusicTitle").duplicate()
	title.name = "UiSizeTitle"   # [OPTIONS 1.72]
	var slider := HSlider.new()
	slider.name = "UiSizeSlider"
	slider.custom_minimum_size = music_slider.custom_minimum_size
	slider.min_value = 0.8
	slider.max_value = 1.5
	slider.step = 0.05
	slider.value = Settings.ui_size
	box.add_child(title)
	box.add_child(slider)
	var refresh := func(v: float):
		title.text = "Taille de l'interface : %d %%" % int(round(v * 100.0))
	refresh.call(slider.value)
	slider.value_changed.connect(refresh)
	slider.drag_ended.connect(func(_changed): Settings.set_option("ui_size", slider.value))
	# clavier / manette : pas de « drag », on applique quand on quitte le curseur
	slider.focus_exited.connect(func():
		if absf(slider.value - Settings.ui_size) > 0.001:
			Settings.set_option("ui_size", slider.value))


# [FLÈCHES 1.16] Choix « Flèches des joueurs (multi) » : Toutes / Devant et
# derrière / Aucune. Liste déroulante créée par code sous la taille de
# l'interface, appliquée et mémorisée tout de suite (Settings.player_arrows).
func _add_arrows_choice() -> void:
	var box: VBoxContainer = music_slider.get_parent()
	var title: Label = box.get_node("MusicTitle").duplicate()
	title.text = "Flèches des joueurs (multi)"
	title.name = "ArrowsTitle"   # [OPTIONS 1.72]
	var choice := OptionButton.new()
	choice.name = "ArrowsChoice"
	choice.custom_minimum_size = Vector2(0, 40)
	choice.add_item("Toutes", Settings.ARROWS_ALL)
	choice.add_item("Devant et derrière seulement", Settings.ARROWS_NEIGHBOURS)
	choice.add_item("Aucune", Settings.ARROWS_NONE)
	choice.select(choice.get_item_index(Settings.player_arrows))
	choice.item_selected.connect(func(index): Settings.set_option("player_arrows", choice.get_item_id(index)))
	box.add_child(title)
	box.add_child(choice)


# =============================================================================
#  [OPTIONS 1.72] Rangement en onglets latéraux
# =============================================================================
func _build_tabs() -> void:
	var columns: HBoxContainer = $Margin/VBox/Columns
	var game_box: VBoxContainer = $Margin/VBox/Columns/GamePanel/VBox
	var ghost_box: VBoxContainer = $Margin/VBox/Columns/GhostPanel/VBox
	var panel_style: StyleBox = $Margin/VBox/Columns/GamePanel.get_theme_stylebox("panel")
	var header_model: Label = game_box.get_node("GameHeader")

	# --- nouveaux réglages (même style que les autres interrupteurs)
	var fullscreen := _new_switch("Fullscreen", "Plein écran (touche F11)", Settings.fullscreen,
		func(v): Settings.set_option("fullscreen", v),
		"Le jeu occupe tout l'écran. F11 marche aussi en jeu et dans les menus.")
	fullscreen.visible = not Settings.is_mobile_device   # téléphone : déjà plein écran
	var free_zoom := _new_switch("FreeZoom", "Zoom libre", Settings.free_zoom,
		func(v): Settings.set_option("free_zoom", v),
		"S'ajoute au zoom automatique de la caméra.")
	var zoom_help := _hint("Souris : molette (clic molette = zoom auto).\nManette : tenir le stick droit enfoncé (R3) et le pousser\nvers le haut ou le bas (clic court sur R3 = zoom auto).\nTéléphone : pincer à deux doigts dans la zone de jeu.")
	var coefs := _new_switch("ShowCoefs", "Afficher l'air et le frottement sous la vitesse", Settings.show_coefs,
		func(v): Settings.set_option("show_coefs", v),
		"Coefficients de la résistance de l'air (k) et du frottement de la glace (μ),\navec le freinage en cours. En gras quand le jeu l'applique.")
	# [SORTIE 1.93] compteur d'images par seconde, pour les tests sur téléphone
	var fps := _new_switch("ShowFps", "Afficher les images par seconde", Settings.show_fps,
		func(v): Settings.set_option("show_fps", v),
		"En haut à gauche, partout dans le jeu. 60 i/s = parfait ;\nen dessous de 30, ça saccade : note le niveau et l'endroit.")
	# [GRAPPIN SPEEDRUNNERS 2.25] interrupteur provisoire pour comparer avec
	# l'ancien grappin (à retirer si le nouveau est validé par l'équipe)
	var old_hook := _new_switch("OldHook", "Ancien grappin (2.24)", Settings.old_hook,
		func(v): Settings.set_option("old_hook", v),
		"Sans l'élan du balancier (▶ dans la descente), et l'air freine comme avant. Pour comparer.")
	# [GRAPPIN 2.43] (le coup de fouet est retiré pour tous : il n'est plus cité ici)
	#   avant : « Sans l'élan du balancier (▶ dans la descente) ni le coup de fouet\nau lâcher, et l'air freine comme avant. Pour comparer. »
	var trick_title: Label = game_box.get_node("MusicTitle").duplicate()
	trick_title.name = "TrickTitle"
	trick_title.text = "Touche FIGURE"
	var trick_choice := OptionButton.new()
	trick_choice.name = "TrickChoice"
	trick_choice.custom_minimum_size = Vector2(0, 40)
	# [CEINTURES 2.31] la Toupie est maintenant la figure par défaut : « (normal) »
	# passe de « Au hasard » à « Toupie ».
	#   avant : « trick_choice.add_item("Au hasard (normal)", 0) »
	trick_choice.add_item("Au hasard", 0)
	for i in Settings.TRICKS.size():
		trick_choice.add_item(Settings.TRICKS[i][1] + (" (normal)" if i == 0 else ""), i + 1)
	trick_choice.select(Settings.fixed_trick + 1)
	trick_choice.item_selected.connect(func(index): Settings.set_option("fixed_trick", trick_choice.get_item_id(index) - 1))

	# --- mise en page : [onglets] [page]
	var layout := HBoxContainer.new()
	layout.name = "Tabs"
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 18)
	var vbox: VBoxContainer = $Margin/VBox
	vbox.add_child(layout)
	vbox.move_child(layout, columns.get_index())
	columns.visible = false   # vidée ci-dessous (nœuds déplacés), gardée pour la scène

	var tab_panel := PanelContainer.new()
	tab_panel.add_theme_stylebox_override("panel", panel_style)
	tab_panel.custom_minimum_size = Vector2(230, 0)
	layout.add_child(tab_panel)
	var tab_list := VBoxContainer.new()
	tab_list.add_theme_constant_override("separation", 8)
	tab_panel.add_child(tab_list)

	var page_panel := PanelContainer.new()
	page_panel.add_theme_stylebox_override("panel", panel_style)
	page_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(page_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page_panel.add_child(scroll)

	var group := ButtonGroup.new()
	for t in TABS:
		var b := Button.new()
		b.name = "Tab_" + t[0]
		b.text = t[1]
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(0, 52)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 20)
		tab_list.add_child(b)
		_tab_buttons[t[0]] = b
		var page := VBoxContainer.new()
		page.name = "Page_" + t[0]
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 12)
		var h: Label = header_model.duplicate()
		h.text = t[1]
		page.add_child(h)
		scroll.add_child(page)
		_pages[t[0]] = page
		b.pressed.connect(_show_tab.bind(t[0]))
		# manette / clavier : arriver sur un onglet l'ouvre déjà
		b.focus_entered.connect(_show_tab.bind(t[0]))

	# --- contenu de chaque page (les nœuds existants sont déplacés)
	_move(["KidMode", "HelpOnStart", "MasterWink", "TutorialPause", "GhostEnabled"], game_box, _pages["jeu"])
	# [AVALANCHE 2.41] collisions entre Pinpouin dans « Avalanche ! » (aussi sur
	# la page du mode en Solo ; en Multi, c'est le choix de l'hôte qui compte)
	var av_title: Label = game_box.get_node("MusicTitle").duplicate()
	av_title.name = "AvalancheCollisionTitle"
	av_title.text = "Avalanche" + "\u202f" + "! : collisions entre Pinpouin"
	var av_choice := OptionButton.new()
	av_choice.name = "AvalancheCollisionChoice"
	av_choice.custom_minimum_size = Vector2(0, 40)
	av_choice.add_item("Aucune", 0)
	av_choice.add_item("Bousculade", 1)
	av_choice.select(Settings.avalanche_collision)
	av_choice.item_selected.connect(func(index): Settings.set_option("avalanche_collision", index))
	_pages["jeu"].add_child(av_title)
	_pages["jeu"].add_child(av_choice)
	_pages["jeu"].add_child(_hint("Aucune : on se traverse (les autres un peu transparents). Bousculade : on se pousse, sans jamais tomber. En Multi, c'est le choix de l'hôte."))
	# [GUIDE 2.42] guide lumineux (demande de l'équipe du 21/12) : les boutons,
	# ou les touches sur PC, s'allument quand il faut appuyer. Pour tout le
	# monde ; « Auto » = seulement en mode enfant (défaut)
	var guide_title: Label = game_box.get_node("MusicTitle").duplicate()
	guide_title.name = "GuideTitle"
	guide_title.text = "Guide lumineux"
	var guide_choice := OptionButton.new()
	guide_choice.name = "GuideChoice"
	guide_choice.custom_minimum_size = Vector2(0, 40)
	guide_choice.add_item("Auto", 0)       # -1 : en mode enfant seulement
	guide_choice.add_item("Toujours", 1)   #  1
	guide_choice.add_item("Jamais", 2)     #  0
	guide_choice.select({-1: 0, 1: 1, 0: 2}[Settings.guide_lights])
	guide_choice.item_selected.connect(func(index): Settings.set_option("guide_lights", [-1, 1, 0][index]))
	_pages["jeu"].add_child(guide_title)
	_pages["jeu"].add_child(guide_choice)
	_pages["jeu"].add_child(_hint("Le bouton (ou la touche, sur ordinateur) s'allume quand il faut appuyer : un anneau se referme, appuie quand il touche le bouton. Moins de lumière quand tu réussis. Auto : en mode enfant seulement."))
	_pages["affichage"].add_child(fullscreen)
	_move(["UiSizeTitle", "UiSizeSlider"], game_box, _pages["affichage"])
	_pages["affichage"].add_child(free_zoom)
	_pages["affichage"].add_child(zoom_help)
	# [ZOOM 2.37] barre de zoom des commandes tactiles : où l'afficher (A / B /
	# C de la planche 18) ou la cacher. Choix de l'équipe : « dans les options
	# on puisse choisir entre A, B ou C ». Défaut : A, bord droit.
	var zb_title: Label = game_box.get_node("MusicTitle").duplicate()
	zb_title.name = "ZoomBarTitle"
	zb_title.text = "Barre de zoom (téléphone)"
	var zb_choice := OptionButton.new()
	zb_choice.name = "ZoomBarChoice"
	zb_choice.custom_minimum_size = Vector2(0, 40)
	zb_choice.add_item("A · Bord droit, au-dessus de SAUT", Settings.ZOOM_BAR_RIGHT)
	zb_choice.add_item("B · Bord gauche, au-dessus du joystick", Settings.ZOOM_BAR_LEFT)
	zb_choice.add_item("C · En bas, entre le joystick et PUMP", Settings.ZOOM_BAR_BOTTOM)
	zb_choice.add_item("Cachée", Settings.ZOOM_BAR_HIDDEN)
	zb_choice.select(zb_choice.get_item_index(Settings.zoom_bar))
	zb_choice.item_selected.connect(func(index): Settings.set_option("zoom_bar", zb_choice.get_item_id(index)))
	zb_choice.tooltip_text = "Un trait fin presque transparent, qui s'allume quand tu le touches.\nGlisse vers + pour voir de plus près, vers – pour voir plus loin.\nRepère AUTO au milieu ; touche deux fois la barre pour revenir en AUTO."
	_pages["affichage"].add_child(zb_title)
	_pages["affichage"].add_child(zb_choice)
	_pages["affichage"].add_child(_hint("Glisse sur la barre : + plus près, – plus loin.\nDeux appuis rapides : retour au zoom automatique."))
	_move(["ArrowsTitle", "ArrowsChoice"], game_box, _pages["affichage"])
	# [GLACE 1.77] style des plateformes (glace / d'origine)
	_pages["affichage"].add_child(_new_switch("GroundStyle", "Plateformes en glace", Settings.ground_style == 1,
		func(v): Settings.set_option("ground_style", 1 if v else 0),
		"Une seule glace pour toutes les plateformes, avec un dessus clair.\nCoupé : les deux bleus et la bordure de cristaux d'origine.\nS'applique au prochain niveau lancé."))
	# [FOND 1.76] le fond glisse pendant les grands sauts et les chutes
	_pages["affichage"].add_child(_new_switch("BgFollowJumps", "Le fond suit les sauts et les chutes", Settings.bg_follow_jumps,
		func(v): Settings.set_option("bg_follow_jumps", v),
		"En haut d'un grand saut, on voit le ciel ; en bas d'une chute, le bas du glacier.\nCoupé : le fond reste fixe à l'écran."))
	# [FOND 1.75] thèmes du fond : bas du glacier et ciel lointain
	_add_theme_choice(_pages["affichage"], game_box, "BgGlacier", "Fond : bas du glacier",
		Settings.BG_GLACIER_THEMES, Settings.bg_glacier_theme, "bg_glacier_theme")
	_add_theme_choice(_pages["affichage"], game_box, "BgSky", "Fond : ciel lointain (au-dessus des nuages)",
		Settings.BG_SKY_THEMES, Settings.bg_sky_theme, "bg_sky_theme")
	# [RÈGLES 1.90] les niveaux du créateur peuvent imposer leur fond et leur
	# ciel (choix de l'équipe) : ce réglage garde toujours ceux du joueur
	_pages["affichage"].add_child(_new_switch("KeepMyBg", "Toujours mon fond", Settings.keep_my_bg,
		func(v): Settings.set_option("keep_my_bg", v),
		"Les niveaux du créateur peuvent choisir leur fond et l'heure du ciel.\nActivé : tu gardes toujours tes thèmes ci-dessus et le ciel de jour."))
	# [VISÉE 2.17] indicateur de visée du grappin (demande de l'équipe : « une
	# flèche légère avec un arc de cercle qui tourne autour de Pinpouin… on
	# pourra l'enlever ou avoir plusieurs choix ») : AimIndicator.gd
	var aim_title: Label = game_box.get_node("MusicTitle").duplicate()
	aim_title.name = "AimTitle"
	aim_title.text = "Visée du grappin"
	var aim_choice := OptionButton.new()
	aim_choice.name = "AimChoice"
	aim_choice.custom_minimum_size = Vector2(0, 40)
	aim_choice.add_item("Flèche", Settings.AIM_ARROW)
	aim_choice.add_item("Pointillés", Settings.AIM_DOTS)
	aim_choice.add_item("Viseur", Settings.AIM_RETICLE)
	aim_choice.add_item("Aucune", Settings.AIM_NONE)
	aim_choice.select(aim_choice.get_item_index(Settings.aim_indicator))
	aim_choice.item_selected.connect(func(index): Settings.set_option("aim_indicator", aim_choice.get_item_id(index)))
	_pages["grappin"].add_child(aim_title)   # [VISÉE 2.40] onglet GRAPPIN
	_pages["grappin"].add_child(aim_choice)   # [VISÉE 2.40] onglet GRAPPIN
	# [VISÉE 2.17] quand l'afficher (défaut : seulement quand on vise au
	# joystick) et son opacité (défaut : normale, un peu transparente)
	var aim_show := OptionButton.new()
	aim_show.name = "AimShowChoice"
	aim_show.custom_minimum_size = Vector2(0, 40)
	aim_show.add_item("Au joystick", Settings.AIM_SHOW_STICK)
	aim_show.add_item("Toujours", Settings.AIM_SHOW_ALWAYS)
	aim_show.select(aim_show.get_item_index(Settings.aim_indicator_show))
	aim_show.item_selected.connect(func(index): Settings.set_option("aim_indicator_show", aim_show.get_item_id(index)))
	aim_show.tooltip_text = "Au joystick : la visée n'apparaît que quand tu orientes le grappin\nau stick droit (ou en glissant le bouton GRAPPIN sur mobile).\nToujours : elle montre aussi la visée par défaut (avant + haut)."
	_pages["grappin"].add_child(aim_show)   # [VISÉE 2.40] onglet GRAPPIN
	# [VISÉE 2.18] opacité au CURSEUR, de 10 à 100 % (demande de l'équipe,
	# 13/12 ; remplace les 3 choix Discrète / Normale / Bien visible de la 2.17),
	# avec un petit aperçu de la flèche à côté (sur un bout de ciel et de neige)
	var alpha_title: Label = game_box.get_node("MusicTitle").duplicate()
	alpha_title.name = "AimOpacityTitle"
	var alpha_row := HBoxContainer.new()
	alpha_row.name = "AimOpacityRow"
	alpha_row.add_theme_constant_override("separation", 14)
	var alpha_slider := HSlider.new()
	alpha_slider.name = "AimOpacitySlider"
	alpha_slider.custom_minimum_size = music_slider.custom_minimum_size
	alpha_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	alpha_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	alpha_slider.min_value = 0.1
	alpha_slider.max_value = 1.0
	alpha_slider.step = 0.05
	alpha_slider.value = Settings.aim_indicator_opacity
	var preview := Control.new()
	preview.name = "AimOpacityPreview"
	preview.custom_minimum_size = Vector2(96, 64)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.draw.connect(func(): _draw_aim_preview(preview, alpha_slider.value))
	alpha_row.add_child(alpha_slider)
	alpha_row.add_child(preview)
	var alpha_refresh := func(v: float):
		alpha_title.text = "Opacité de la visée : %d %%" % int(round(v * 100.0))
		Settings.aim_indicator_opacity = v   # appliqué tout de suite (aperçu, et en jeu depuis la pause)
		preview.queue_redraw()
	alpha_refresh.call(alpha_slider.value)
	alpha_slider.value_changed.connect(alpha_refresh)
	# enregistré au relâchement (souris / doigt) ou en quittant le curseur
	# (clavier / manette), pour ne pas écrire le fichier à chaque cran
	alpha_slider.drag_ended.connect(func(_c): Settings.set_option("aim_indicator_opacity", alpha_slider.value))
	alpha_slider.focus_exited.connect(func(): Settings.set_option("aim_indicator_opacity", alpha_slider.value))
	_pages["grappin"].add_child(alpha_title)   # [VISÉE 2.40] onglet GRAPPIN
	_pages["grappin"].add_child(alpha_row)   # [VISÉE 2.40] onglet GRAPPIN
	# [VISÉE 2.40] onglet GRAPPIN (demande de l'équipe du 20/12 : « tout ça en
	# option dans le menu Options, range-les du mieux que tu peux ») : la visée
	# (ci-dessus, venue d'AFFICHAGE) puis l'aide à la visée et ses compléments
	var assist_title: Label = game_box.get_node("MusicTitle").duplicate()
	assist_title.name = "HookAssistTitle"
	assist_title.text = "Aide à la visée"
	var assist_choice := OptionButton.new()
	assist_choice.name = "HookAssistChoice"
	assist_choice.custom_minimum_size = Vector2(0, 40)
	for deg in Settings.HOOK_ASSIST_CHOICES:
		var label := "Auto" if deg < 0 else ("Aucune" if deg == 0 else "%d°" % deg)
		assist_choice.add_item(label, deg + 1)   # (les id d'OptionButton commencent à 0)
	assist_choice.select(maxi(0, assist_choice.get_item_index(Settings.hook_assist + 1)))
	assist_choice.item_selected.connect(func(index): Settings.set_option("hook_assist", assist_choice.get_item_id(index) - 1))
	assist_choice.tooltip_text = "Si tu vises à quelques degrés d'une prise, le grappin s'y accroche quand même.\nAuto : 5° sur ordinateur, 10° sur téléphone, 20° en mode enfant."
	_pages["grappin"].add_child(assist_title)
	_pages["grappin"].add_child(assist_choice)
	_pages["grappin"].add_child(_hint("Auto : 5° sur ordinateur, 10° sur téléphone, 20° en mode enfant."))
	_pages["grappin"].add_child(_new_switch("HookHighlight", "Contour de la prise visée", Settings.hook_highlight,
		func(v): Settings.set_option("hook_highlight", v),
		"La prise que le grappin attrapera s'allume en jaune, quel que soit le style de visée."))
	_pages["grappin"].add_child(_new_switch("HookAssistForward", "Les prises devant d'abord", Settings.hook_assist_forward,
		func(v): Settings.set_option("hook_assist_forward", v),
		"Dans l'aide à la visée, une prise dans le sens de la course passe avant une prise derrière."))
	_pages["grappin"].add_child(_new_switch("HookAssistNear", "Aide aussi de près", Settings.hook_assist_near,
		func(v): Settings.set_option("hook_assist_near", v),
		"Les tirs courts sont aidés aussi (cavernes, plafonds bas), pas seulement les tirs lointains."))
	_pages["grappin"].add_child(_new_switch("HookBuffer", "Tir rattrapé", Settings.hook_buffer,
		func(v): Settings.set_option("hook_buffer", v),
		"Appuyé un poil trop tôt ? Si une prise arrive dans la visée juste après, le grappin y va."))
	# [GRAPPIN 2.43] trajectoire du lâcher en pointillés (idée n° 2 retenue par
	# l'équipe le 22/12, « en option » : coupée par défaut). Voir ReleaseTrajectory.gd.
	_pages["grappin"].add_child(_new_switch("HookTrajectory", "Trajectoire du lâcher", Settings.hook_trajectory,
		func(v): Settings.set_option("hook_trajectory", v),
		"Accroché, des pointillés montrent où Pinpouin retombera si tu lâches maintenant.\nAnneau vert : il se pose là. Orange : pas maintenant (le vide, un mur)."))
	# [GRAPPIN AUTO 2.42] grappin automatique (demande de l'équipe du 21/12 :
	# « pour un enfant ou un adulte qui aurait du mal avec le grappin ») ; les
	# records faits avec portent la marque ⚓, et ⚓ suit le nom en multijoueur
	var auto_title: Label = game_box.get_node("MusicTitle").duplicate()
	auto_title.name = "HookAutoTitle"
	auto_title.text = "Grappin automatique"
	var auto_choice := OptionButton.new()
	auto_choice.name = "HookAutoChoice"
	auto_choice.custom_minimum_size = Vector2(0, 40)
	for item in [["Non", 0], ["Visée auto", 1], ["Tir auto", 2], ["Tout auto", 3]]:
		auto_choice.add_item(item[0], item[1])
	auto_choice.select(Settings.hook_auto)
	auto_choice.item_selected.connect(func(index): Settings.set_option("hook_auto", index))
	_pages["grappin"].add_child(auto_title)
	_pages["grappin"].add_child(auto_choice)
	_pages["grappin"].add_child(_hint("Visée auto : tu tires, le grappin choisit la prise. Tir auto : il tire tout seul quand il le faut, tu lâches (grappin ou SAUT). Tout auto : il fait tout. Records marqués ⚓, et ⚓ à côté de ton nom en multijoueur. Pas dans le dojo (on peut le passer)."))
	_move(["MusicTitle", "MusicSlider", "SfxTitle", "SfxSlider"], game_box, _pages["son"])
	# [SONS DE LÉO 1.94] voix de Pinpouin (hop, aïe, youhou), activées par défaut.
	# Un « hop » d'essai quand on les rallume, pour entendre ce que ça change.
	var on_voices := func(v: bool) -> void:
		Settings.set_option("pinpouin_voices", v)
		if v:
			Sfx.voice("voix_hop")
	_pages["son"].add_child(_new_switch("PinpouinVoices", "Voix de Pinpouin", Settings.pinpouin_voices,
		on_voices,
		"« Hop » sur les gros sauts, « aïe » quand il tombe sur le dos,\n« youhou » sur les records, l'or et les gros combos.\nCoupé : Pinpouin ne parle plus, les bruitages restent."))
	_move(["GhostHelp", "GhostList", "PasteButton", "FolderButton"], ghost_box, _pages["fantomes"])
	_pages["dev"].add_child(_hint("Pour régler et tester le jeu. Tout est coupé par défaut."))
	_move(["PhysicsPanel", "ShowSpeed"], game_box, _pages["dev"])
	_pages["dev"].add_child(coefs)
	_pages["dev"].add_child(fps)   # [SORTIE 1.93]
	_pages["dev"].add_child(old_hook)   # [GRAPPIN SPEEDRUNNERS 2.25]
	_pages["dev"].add_child(trick_title)
	_pages["dev"].add_child(trick_choice)
	_build_trick_boost(_pages["dev"], trick_title)   # [FIGURES 2.43] (même style de titre que « Touche FIGURE »)
	_build_physics_dev(_pages["dev"], trick_title)   # [DEV PHYSIQUE 2.48] tous les réglages de la physique
	_build_keys_page(_pages["touches"])   # [TOUCHES 2.6]

	# clavier / manette : depuis une page, « gauche » revient à son onglet
	for key in _pages:
		for c in _pages[key].get_children():
			if c is Control and c.focus_mode != Control.FOCUS_NONE:
				c.focus_neighbor_left = c.get_path_to(_tab_buttons[key])
	_show_tab(_last_tab)


# =============================================================================
#  [FIGURES 2.43] « Boost des figures » (onglet Développeur)
# -----------------------------------------------------------------------------
#  Demande de l'équipe (22/12) : le boost des figures passe de +220 / +90 à
#  +160 / +60 px/s, « mais je veux qu'on puisse régler ça dans le mode
#  développeur (avec le choix de mettre toutes les valeurs possibles) ».
#   - 5 boutons de valeurs toutes prêtes (Aucun, Doux, Normal = 2.43, 2.42, Fort) ;
#   - 3 cases où taper N'IMPORTE QUELLE valeur (pas de maximum) : boost d'une
#     figure, boost en plus par figure du combo, durée du boost ;
#  Les valeurs sont celles du panneau F2 (PhysicsTuner : mêmes noms de
#  variables de Player.gd, même section "physique" du cfg) : changer ici
#  change le F2 et inversement. « Normal » oublie le réglage (retour aux
#  valeurs de Player.gd, utile si on les change dans une prochaine version).
#  Les records et fantômes faits avec d'autres valeurs restent valables comme
#  souvenirs, mais ne sont plus comparables en temps (comme avec le F2).
# =============================================================================
## [nom du bouton, boost d'une figure, en plus par figure du combo] (px/s)
## (-1 = « Normal » : valeurs d'origine de Player.gd)
# [FIGURES 2.44] « Normal » vaut maintenant 100 / 40 (l'ancien « Doux ») :
# Doux passe à 60 / 25, et « Comme en 2.43 » rejoint la liste.
#   avant : Aucun, Doux (100 / 40), Normal, Comme en 2.42 (220 / 90), Fort (320 / 130)
const TRICK_BOOST_PRESETS := [
	["Aucun", 0.0, 0.0],
	["Doux", 60.0, 25.0],
	["Normal", -1.0, -1.0],
	["Comme en 2.43", 160.0, 60.0],
	["Comme en 2.42", 220.0, 90.0],
	["Fort", 320.0, 130.0],
]
## [variable de Player.gd, libellé, pas de la case]
const TRICK_BOOST_FIELDS := [
	["trick_boost_base", "Boost d'une figure (px/s)", 1.0],
	["trick_boost_per_combo", "En plus par figure du combo (px/s)", 1.0],
	["trick_boost_time", "Durée du boost (s)", 0.05],
]


func _build_trick_boost(page: VBoxContainer, title_model: Label) -> void:
	var title: Label = title_model.duplicate()   # même style de titre
	title.name = "TrickBoostTitle"
	title.text = "Boost des figures"
	page.add_child(title)
	# les cases d'abord (les boutons de valeurs prêtes les remplissent)
	var boxes := {}
	var fields := VBoxContainer.new()
	fields.name = "TrickBoostFields"
	fields.add_theme_constant_override("separation", 6)
	for fd in TRICK_BOOST_FIELDS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var l := Label.new()
		l.text = fd[1]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var box := SpinBox.new()
		box.name = "TrickBoost_" + str(fd[0])
		box.min_value = 0.0
		box.max_value = 100000.0      # bien au-delà de tout ce qui a un sens…
		box.allow_greater = true      # … et même plus : « toutes les valeurs possibles »
		box.step = fd[2]
		box.custom_minimum_size = Vector2(170, 44)
		box.select_all_on_focus = true
		box.value = PhysicsTuner.get_param(fd[0])
		box.value_changed.connect(func(v: float) -> void:
			PhysicsTuner.set_param(fd[0], v))
		row.add_child(box)
		fields.add_child(row)
		boxes[fd[0]] = box
	# boutons de valeurs toutes prêtes
	var presets := HFlowContainer.new()
	presets.name = "TrickBoostPresets"
	presets.add_theme_constant_override("h_separation", 8)
	presets.add_theme_constant_override("v_separation", 8)
	for pr in TRICK_BOOST_PRESETS:
		var b := Button.new()
		b.text = pr[0]
		b.custom_minimum_size = Vector2(0, 44)
		b.pressed.connect(func() -> void:
			if float(pr[1]) < 0.0:
				# « Normal » : on oublie le réglage (valeurs de Player.gd), durée comprise
				PhysicsTuner.reset_params(["trick_boost_base", "trick_boost_per_combo", "trick_boost_time"])
			else:
				PhysicsTuner.set_param("trick_boost_base", float(pr[1]))
				PhysicsTuner.set_param("trick_boost_per_combo", float(pr[2]))
			for key in boxes:
				boxes[key].set_value_no_signal(PhysicsTuner.get_param(key)))
		presets.add_child(b)
	page.add_child(presets)
	page.add_child(fields)
	page.add_child(_hint("Normal (2.44) : +%d px/s pour une figure, +%d par figure de combo en plus, pendant %s s. En 2.43 : +160 et +60 (1,6 s) ; avant : +220 et +90. Tape la valeur que tu veux, sans limite. Mêmes réglages que le panneau F2." % [
		int(PhysicsTuner.default_of("trick_boost_base")), int(PhysicsTuner.default_of("trick_boost_per_combo")),
		str(PhysicsTuner.default_of("trick_boost_time")).replace(".", ",")]))



# =============================================================================
#  [DEV PHYSIQUE 2.48] « Physique » (onglet Développeur)
# -----------------------------------------------------------------------------
#  Demande de l'équipe (22/12) : régler dans le jeu TOUS les paramètres de la
#  physique, dont ceux qui décident qu'une chute est mortelle. Liste validée
#  le 22/12 : groupes A à H, plus « Anciens réglages » (ancienne physique,
#  coup de fouet) en bas. La liste elle-même est dans PhysicsTuner.DEV_GROUPS.
#   - chaque groupe se déplie d'un appui sur son titre (tous repliés au début :
#     la page reste courte) ;
#   - chaque réglage : son nom, sa valeur d'origine, un curseur ET une case où
#     taper n'importe quelle valeur (le curseur s'arrête à ses bornes, la case
#     non) ; appliqué tout de suite au pingouin s'il y en a un en jeu (Options
#     ouvertes depuis la pause) et mémorisé pour les prochaines parties ;
#   - « Par défaut » remet tout aux valeurs du code ; « Copier » met tout en
#     texte dans le presse-papiers (réglages changés marqués d'une étoile) ;
#  Mêmes valeurs que le panneau F2 (même section "physique" du cfg).
# =============================================================================
func _build_physics_dev(page: VBoxContainer, title_model: Label) -> void:
	var title: Label = title_model.duplicate()   # même style de titre
	title.name = "PhysicsDevTitle"
	title.text = "Physique (tous les réglages)"
	page.add_child(title)
	page.add_child(_hint("Appliqué tout de suite et gardé pour les prochaines parties. Le curseur a des bornes, la case accepte toutes les valeurs. Les records faits avec d'autres réglages ne sont plus comparables en temps."))
	var tools := HBoxContainer.new()
	tools.name = "PhysicsDevTools"
	tools.add_theme_constant_override("separation", 10)
	page.add_child(tools)
	var rows := {}   # identifiant -> [curseur, case]
	var reset := Button.new()
	reset.text = "Tout par défaut"
	reset.custom_minimum_size = Vector2(0, 44)
	reset.pressed.connect(func() -> void:
		PhysicsTuner.dev_reset_all()
		for id in rows:
			rows[id][0].set_value_no_signal(PhysicsTuner.dev_get(id))
			rows[id][1].set_value_no_signal(PhysicsTuner.dev_get(id)))
	tools.add_child(reset)
	var copy := Button.new()
	copy.text = "Copier les réglages"
	copy.custom_minimum_size = Vector2(0, 44)
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(PhysicsTuner.dev_copy_text())
		copy.text = "Copié !")
	tools.add_child(copy)
	for g in PhysicsTuner.DEV_GROUPS:
		# titre du groupe = bouton qui déplie / replie
		var head := Button.new()
		head.toggle_mode = true
		head.text = "▸  " + str(g[0])
		head.alignment = HORIZONTAL_ALIGNMENT_LEFT
		head.custom_minimum_size = Vector2(0, 46)
		page.add_child(head)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		box.visible = false
		page.add_child(box)
		head.toggled.connect(func(on: bool) -> void:
			box.visible = on
			head.text = ("▾  " if on else "▸  ") + str(g[0]))
		for e in g[1]:
			var id: String = e[0]
			var d := PhysicsTuner.dev_default(id)
			var l := Label.new()
			l.text = "%s   (origine : %s)" % [e[1], _num(d)]
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_font_size_override("font_size", 16)
			box.add_child(l)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			var slider := HSlider.new()
			slider.min_value = e[2]
			slider.max_value = e[3]
			slider.step = e[4]
			slider.allow_greater = true
			slider.allow_lesser = true
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slider.custom_minimum_size = Vector2(0, 40)
			slider.value = PhysicsTuner.dev_get(id)
			row.add_child(slider)
			var spin := SpinBox.new()
			spin.min_value = -100000.0
			spin.max_value = 100000.0
			spin.allow_greater = true
			spin.allow_lesser = true
			spin.step = 0.001 if float(e[4]) < 0.01 else 0.01   # on tape la valeur exacte
			spin.custom_minimum_size = Vector2(170, 40)
			spin.select_all_on_focus = true
			spin.value = PhysicsTuner.dev_get(id)
			row.add_child(spin)
			box.add_child(row)
			rows[id] = [slider, spin]
			slider.value_changed.connect(func(v: float) -> void:
				spin.set_value_no_signal(v)
				PhysicsTuner.dev_set(id, v))
			spin.value_changed.connect(func(v: float) -> void:
				slider.set_value_no_signal(v)
				PhysicsTuner.dev_set(id, v))


## Nombre lisible : entier si c'est un entier, sinon jusqu'à 3 décimales, virgule française.
func _num(v: float) -> String:
	if absf(v - roundf(v)) < 0.0001:
		return str(int(roundf(v)))
	return String.num(v, 3).replace(".", ",")

## Ouvre la page `key` (et coche son onglet).
func _show_tab(key: String) -> void:
	_last_tab = key
	for k in _pages:
		_pages[k].visible = k == key
	_tab_buttons[key].button_pressed = true
	# « droite » depuis l'onglet : premier réglage de la page
	for c in _pages[key].get_children():
		if c is Control and c.visible and c.focus_mode != Control.FOCUS_NONE:
			_tab_buttons[key].focus_neighbor_right = _tab_buttons[key].get_path_to(c)
			break


## Déplace des nœuds (par nom) de `from` vers `to`, dans l'ordre donné.
func _move(names: Array, from: Node, to: Node) -> void:
	for n in names:
		var node := from.get_node_or_null(n)
		if node != null:
			node.reparent(to, false)


## Interrupteur au style des autres (copie de « Aide en début de niveau »).
func _new_switch(node_name: String, text: String, value: bool, on_toggle: Callable, tip := "") -> CheckButton:
	var c: CheckButton = help_on_start.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS)
	c.name = node_name
	c.text = text
	c.tooltip_text = tip
	c.button_pressed = value
	c.toggled.connect(on_toggle)
	return c


## [FOND 1.75] Choix d'un thème du fond : titre, liste déroulante, aperçu de
## l'image (pixels nets, comme en jeu) et petite description. Le choix est
## mémorisé tout de suite ; il s'applique au prochain niveau lancé.
## `themes` : Settings.BG_GLACIER_THEMES ou BG_SKY_THEMES ([nom, image, texte]).
func _add_theme_choice(page: VBoxContainer, game_box: Node, node_name: String, title: String,
		themes: Array, current: int, option_key: String) -> void:
	var t: Label = game_box.get_node("MusicTitle").duplicate()   # même style de titre
	t.name = node_name + "Title"
	t.text = title
	page.add_child(t)
	var choice := OptionButton.new()
	choice.name = node_name + "Choice"
	choice.custom_minimum_size = Vector2(0, 40)
	for i in themes.size():
		choice.add_item(themes[i][0], i)
	choice.select(clampi(current, 0, themes.size() - 1))
	page.add_child(choice)
	# aperçu : l'image du thème, bande de 320 px de large agrandie ×2
	var preview := TextureRect.new()
	preview.name = node_name + "Preview"
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.custom_minimum_size = Vector2(0, 150)
	page.add_child(preview)
	var info := _hint("")
	page.add_child(info)
	var show := func(index: int) -> void:
		var path: String = themes[index][1]
		preview.texture = load(path) if path != "" and ResourceLoader.exists(path) else null
		preview.visible = preview.texture != null
		info.text = themes[index][2]
	show.call(choice.selected)
	choice.item_selected.connect(func(index):
		Settings.set_option(option_key, choice.get_item_id(index))
		show.call(index))


## Petit texte d'aide sous un réglage.
func _hint(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	return l


# =============================================================================
#  [MENUS 2.1] Nouveau style des Options (maquettes 9 à 13 validées)
# -----------------------------------------------------------------------------
#  Les onglets et tous les réglages sont gardés tels quels (mêmes nœuds, mêmes
#  signaux, mêmes réglages enregistrés). On change seulement leur allure :
#   - thème commun des menus 2.1 (Menu21.theme) et fond flou d'un niveau ;
#   - onglets à gauche : gros boutons, l'onglet ouvert en jaune ;
#   - chaque interrupteur devient une LIGNE : nom en gras + une phrase
#     d'explication (la 1re ligne de son ancienne bulle d'aide) + grand
#     interrupteur ; toute la ligne se touche ;
#   - les listes déroulantes (fonds, touche FIGURE) deviennent des boutons
#     visibles d'un coup (Menu21.segmentize) ;
#   - les curseurs de volume affichent leur valeur en % ;
#   - « Flèches des joueurs » ne sert qu'en multijoueur : ce réglage est
#     maintenant dans l'écran Multijoueur (salon). Ici il est masqué.
#  L'onglet Développeur reste visible partout, téléphone compris (décision
#  de l'équipe : il sert aux tests sur mobile).
# =============================================================================
## Explications courtes sous chaque interrupteur (les bulles d'aide d'origine
## restent : elles s'affichent toujours au survol de la souris).
var SHORT_HINTS := {   # [TACTILE 2.2] (var : complété par code)
	"KidMode": "Avance tout seul, coup de pouce dans les creux, jamais de chute",
	"HookHighlight": "La prise que le grappin attrapera s'allume en jaune",   # [VISÉE 2.40]
	"HookTrajectory": "Accroché : où tu retombes si tu lâches maintenant",   # [GRAPPIN 2.43]
	"HookAssistForward": "Une prise devant passe avant une prise derrière",
	"HookAssistNear": "Les tirs courts sont aidés aussi (cavernes, plafonds)",
	"HookBuffer": "Appuyé un poil trop tôt : le grappin va quand même à la prise",
	"KidAutopilot": "En mode enfant : prend le relais après 3 s sans toucher",
	"HelpOnStart": "Rappel des commandes avant de partir",
	"MasterWink": "Après une figure réussie",
	"TutorialPause": "Ralenti et geste dessiné au bon moment",   # [TUTO 2.5] (avant : « Le jeu s'arrête et montre le bon bouton »)
	"GhostEnabled": "Mode Score : ton meilleur temps glisse avec toi",
	"Fullscreen": "Le jeu occupe tout l'écran",
	"FreeZoom": "Molette, stick droit ou pincer à deux doigts",
	"PhysicsPanel": "Pour régler la glisse en direct",
	"ShowSpeed": "Compteur en haut à droite",
	"ShowFps": "En haut à gauche ; moins de 30 = ça saccade",
	"ShowCoefs": "Résistance de l'air (k) et frottement de la glace (μ)",
	"GroundStyle": "Coupé : rendu d'origine",
	"BgFollowJumps": "En haut d'un grand saut, on voit le ciel",
	"KeepMyBg": "Même dans les niveaux du créateur",
	"PinpouinVoices": "Hop, aïe, youhou…",
}


func _style21() -> void:
	theme = Menu21.theme()
	$Background.visible = false
	Menu21.background(self)
	var header: Label = $Margin/VBox/Header
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.add_theme_font_override("font", Menu21.FONT_BOLD)
	header.add_theme_font_size_override("font_size", 42)
	header.add_theme_color_override("font_outline_color", Color(0.04, 0.055, 0.11))
	header.add_theme_constant_override("outline_size", 6)
	var tabs_row: HBoxContainer = $Margin/VBox.get_node("Tabs")
	var tab_panel: PanelContainer = tabs_row.get_child(0)
	var page_panel: PanelContainer = tabs_row.get_child(1)
	tab_panel.add_theme_stylebox_override("panel", Menu21._flat(Color(Menu21.PANEL_DARK, 0.85), 24, 0, Color.TRANSPARENT, 12, 12))
	page_panel.add_theme_stylebox_override("panel", Menu21._flat(Color(Menu21.PANEL, 0.94), 24, 2, Color(1, 1, 1, 0.3), 26, 18))
	tab_panel.custom_minimum_size.x = 240
	# onglets : texte « Jeu », « Affichage »… ; l'onglet ouvert en jaune
	for key in _tab_buttons:
		var b: Button = _tab_buttons[key]
		b.text = "  " + str(b.text).capitalize()
		b.custom_minimum_size = Vector2(0, 58)
		b.add_theme_font_size_override("font_size", 20)
		b.add_theme_stylebox_override("pressed", Menu21._flat(Menu21.YEL, 26, 0, Color.TRANSPARENT, 22, 10))
		b.add_theme_stylebox_override("hover_pressed", Menu21._flat(Menu21.YEL.lightened(0.08), 26, 0, Color.TRANSPARENT, 22, 10))
		b.add_theme_stylebox_override("normal", Menu21._flat(Color(0, 0, 0, 0), 26, 0, Color.TRANSPARENT, 22, 10))
		b.add_theme_stylebox_override("hover", Menu21._flat(Color(1, 1, 1, 0.1), 26, 0, Color.TRANSPARENT, 22, 10))
		b.add_theme_color_override("font_pressed_color", Menu21.INK)
		b.add_theme_color_override("font_hover_pressed_color", Menu21.INK)
	# « Flèches des joueurs (multi) » : déplacé dans le salon multijoueur
	for n in ["ArrowsTitle", "ArrowsChoice"]:
		var node: Node = _pages["affichage"].get_node_or_null(n)
		if node != null:
			node.visible = false
	# [TACTILE 2.2] choix du schéma des commandes tactiles (onglet Jeu)
	var classic := _new_switch("TouchClassic", "Commandes tactiles classiques", Settings.touch_classic,
		func(v): Settings.set_option("touch_classic", v),
		"Les 9 boutons d'avant (◀ ▶ ↺ ↻, SAUT, PUMP, GRAPPIN, FIGURE). Coupé : joystick + 2 boutons qui changent selon le moment.")
	_pages["jeu"].add_child(classic)
	SHORT_HINTS["TouchClassic"] = "Coupé : joystick + 2 boutons qui changent selon le moment"
	# [BOUTONS 2.42] nouveaux boutons à icônes (défaut) ou ancien dessin à texte,
	# et l'animation des icônes (Pinpouin qui fait l'action)
	var look_title: Label = _pages["jeu"].get_node("AvalancheCollisionTitle").duplicate()
	look_title.name = "TouchLookTitle"
	look_title.text = "Boutons tactiles"
	var look_choice := OptionButton.new()
	look_choice.name = "TouchLookChoice"
	look_choice.custom_minimum_size = Vector2(0, 40)
	look_choice.add_item("Icônes", 0)
	look_choice.add_item("Texte (avant 2.42)", 1)
	look_choice.select(Settings.touch_look)
	look_choice.item_selected.connect(func(index): Settings.set_option("touch_look", index))
	_pages["jeu"].add_child(look_title)
	_pages["jeu"].add_child(look_choice)
	var anim_title: Label = look_title.duplicate()
	anim_title.name = "TouchAnimTitle"
	anim_title.text = "Icônes animées"
	var anim_choice := OptionButton.new()
	anim_choice.name = "TouchAnimChoice"
	anim_choice.custom_minimum_size = Vector2(0, 40)
	anim_choice.add_item("Toujours", 0)
	anim_choice.add_item("Quand j'appuie", 1)
	anim_choice.add_item("Jamais", 2)
	anim_choice.select(Settings.touch_icon_anim)
	anim_choice.item_selected.connect(func(index): Settings.set_option("touch_icon_anim", index))
	_pages["jeu"].add_child(anim_title)
	_pages["jeu"].add_child(anim_choice)
	_pages["jeu"].add_child(_hint("Sur chaque bouton, Pinpouin fait l'action : lentement au repos, vite quand tu appuies."))
	# [SENSATIONS 2.8] effets de ressenti (GameFeel.gd), chacun coupable à part
	# (demande de l'équipe : « certaines personnes pourraient ne pas aimer les
	# vibrations etc. »). Tous activés par défaut, sauf le frein doux.
	var feel := [
		["FeelVibrations", "Vibrations", "vibrations",
			"Le téléphone ou la manette vibre un peu : atterrissage, accroche du grappin, chute, record.",
			"Téléphone et manette : atterrissage, grappin, chute, record"],
		["FeelShake", "Secousses de caméra", "camera_shake",
			"L'écran tremble légèrement sur les gros atterrissages et les chutes (rien sur les petits).",
			"Légères, seulement sur les gros chocs"],
		["FeelImpact", "Effets d'impact", "impact_fx",
			"À l'atterrissage, Pinpouin se tasse un instant et un peu de neige gicle de ses pattes.",
			"Pinpouin se tasse, la neige gicle"],
		["FeelTransitions", "Transitions entre les écrans", "screen_transitions",
			"Fondu enchaîné entre deux écrans (menus, lancement d'un niveau). Coupé : changement immédiat.",
			"Fondu entre les menus et au lancement"],
		["FeelSoftBrake", "Frein doux à contresens", "soft_reverse_brake",
			"Tenir la flèche à l'opposé du mouvement freine en douceur.\nCoupé : frein d'origine, très fort (un réflexe après un demi-tour peut arrêter Pinpouin net).",
			"Coupé : frein d'origine, très fort"],
	]
	for f in feel:
		var key: String = f[2]
		var sw := _new_switch(f[0], f[1], bool(Settings.get(key)),
			func(v): Settings.set_option(key, v), f[3])
		_pages["jeu"].add_child(sw)
		SHORT_HINTS[f[0]] = f[4]
	# petit essai quand on rallume les vibrations : on sent ce que ça fait
	var try_vibration := func(v: bool) -> void:
		if v:
			GameFeel.vibrate(60, 0.7)
	_pages["jeu"].get_node("FeelVibrations").toggled.connect(try_vibration)
	# réglages de chaque page
	for key in _pages:
		var page: VBoxContainer = _pages[key]
		page.add_theme_constant_override("separation", 10)
		var first_label := true
		for c in page.get_children():
			if c is CheckButton:
				Menu21.restyle_switch(c, SHORT_HINTS.get(str(c.name), ""))
			elif c is OptionButton and c.visible:
				Menu21.segmentize(c)
			elif c is Label and first_label:
				# titre de la page (copie de « AIDE ET SON ») : l'onglet jaune
				# dit déjà où l'on est, on le masque (gardé dans la page)
				first_label = false
				c.visible = false
			elif c is Label and str(c.name).ends_with("Title"):
				c.add_theme_font_override("font", Menu21.FONT_BOLD)
				c.add_theme_font_size_override("font_size", 19)
				c.add_theme_color_override("font_color", Color.WHITE)
	# l'aide détaillée du zoom libre : remplacée par l'explication courte
	for c in _pages["affichage"].get_children():
		if c is Label and str(c.text).begins_with("Souris :"):
			c.visible = false
	# volumes : la valeur en % à droite du titre
	for sl in [music_slider, _pages["son"].get_node_or_null("SfxSlider")]:
		if sl != null:
			Menu21.slider_value_label(sl, func(v): return "%d %%" % int(round(v * 100.0)))
	# bas de l'écran : Retour au style des autres menus
	back_button.custom_minimum_size = Vector2(150, 54)
	back_button.add_theme_font_size_override("font_size", 21)
	status_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.75))
	if overlay_mode:
		$Margin/VBox/Bottom/VersionLabel.visible = false


## [VISÉE 2.18] Aperçu de la flèche de visée (même dessin qu'AimIndicator.gd :
## arc aux bouts effacés + chevron, halo bleu nuit) sur un petit bout de ciel
## et de neige, à l'opacité choisie.
func _draw_aim_preview(c: Control, alpha: float) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("cbdbfc")
	sb.set_corner_radius_all(10)
	c.draw_style_box(sb, r)
	# un peu de neige en bas, comme sur la piste
	c.draw_rect(Rect2(4, r.size.y - 18, r.size.x - 8, 14), Color("ebf5fe"))
	c.draw_rect(Rect2(4, r.size.y - 6, r.size.x - 8, 2), Color("85bce5"))
	var o := Vector2(24, r.size.y - 18)            # « Pinpouin » (petit rond)
	c.draw_circle(o, 6.0, Color(0.08, 0.09, 0.14))
	var dir := Vector2(1, -0.8).normalized()
	var R := 34.0
	var halo := Color(0.06, 0.10, 0.22)
	var pts := PackedVector2Array()
	var cols_h := PackedColorArray()
	var cols_l := PackedColorArray()
	for i in 13:
		var t := i / 12.0
		var bell := sin(PI * t)
		pts.append(o + Vector2.from_angle(dir.angle() - 0.75 + 1.5 * t) * R)
		cols_h.append(Color(halo, alpha * 0.5 * bell))
		cols_l.append(Color(1, 1, 1, alpha * 0.9 * bell))
	c.draw_polyline_colors(pts, cols_h, 5.0, true)
	c.draw_polyline_colors(pts, cols_l, 2.2, true)
	var n := dir.orthogonal()
	var tip := o + dir * (R + 14.0)
	var back := o + dir * (R + 7.0)
	var chev := PackedVector2Array([back + n * 6.0, tip, back - n * 6.0])
	c.draw_polyline(chev, Color(halo, alpha * 0.55), 5.5, true)
	c.draw_polyline(chev, Color(1, 1, 1, alpha), 3.0, true)
