extends Control

# cache the scene tree node in a var
@onready var scene_tree: = get_tree()
@onready var pause_overlay: ColorRect = get_node("PauseOverlay")

var paused: = false: set = set_paused


# [MULTI] (étape 6) en course réseau, le menu pause s'adapte :
#  - le jeu n'est PAS mis en pause (les autres continuent de courir, et notre
#    chrono doit rester juste) : le menu s'affiche simplement par-dessus ;
#  - "Recommencer" est masqué (le pingouin réapparaît déjà tout seul après
#    une chute, et recharger le niveau désynchroniserait la course) ;
#  - "Choisir un niveau" devient "Quitter la course" : on quitte la partie
#    réseau et on revient au salon multijoueur.
func _ready() -> void:
	# [BOUTONS HUD 1.39] BUG : ce nœud couvre tout l'écran (ancres 0 → 1) et,
	# comme tout Control, il « attrape » la souris par défaut (mouse_filter =
	# STOP), MÊME quand le menu pause est caché (seul PauseOverlay est masqué).
	# Il est sur le calque 60, au-dessus du HUD (calque 36) : il mangeait
	# donc les clics destinés aux boutons du HUD (« Rejouer / Nouveau terrain
	# / Menu » de la fin du Sans fin, ancien bouton « Menu » de l'arrivée
	# Chill). On le laisse traverser : quand la pause est ouverte, c'est
	# PauseOverlay (plein écran, STOP par défaut) qui reçoit les clics.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# [WEB 1.17] dans le navigateur, « Quitter le jeu » ne peut rien fermer : masqué
	# [TEST ENFANT 1.22] … et sur téléphone / tablette aussi : un enfant qui
	# tapote partout fermait l'appli dans plus d'une partie sur deux ! Sur
	# mobile on quitte une appli avec le geste « retour » / « accueil »
	# (iOS interdit même aux applis de se fermer toutes seules).
	if Settings.is_web or Settings.is_mobile_device:
		pause_overlay.get_node("VBoxContainer/QuitButton").visible = false
	# [MODE ENFANT 1.23] « Choisir un niveau » a « étirer en hauteur » dans sa
	# propre scène (ChangeSceneButton.tscn) : sans « Quitter le jeu » en
	# dessous, il prenait toute la place restante (bouton 2 fois trop haut).
	# Ici, il garde la même hauteur que les autres boutons.
	pause_overlay.get_node("VBoxContainer/ChangeSceneButton").size_flags_vertical = Control.SIZE_FILL
	# [TEST ENFANT 1.22] boutons « qui font perdre la partie » : il faut les
	# toucher DEUX fois (le 1er toucher affiche « Sûr ? Touche encore »).
	# Différé : en multi, « Choisir un niveau » est d'abord renommé plus bas.
	_setup_confirm_buttons.call_deferred()
	# [RESPONSIVE 1.14] le calque « UserInterface » (parent du menu pause) est
	# agrandi sur les petits écrans (voir UiScaler.gd). Différé : on ne
	# déplace pas un nœud pendant son propre _ready().
	if get_parent() is CanvasLayer:
		UiScaler.apply.call_deferred(get_parent())
	_add_tuto_skip_button()   # [TUTO 1.58]
	_style21()                # [MENUS 2.1] nouveau menu pause (voir en bas)
	if not NetSession.in_race:
		return
	var box := pause_overlay.get_node("VBoxContainer")
	box.get_node("RestartButton").visible = false
	var change_button = box.get_node("ChangeSceneButton")
	change_button.text = "Quitter la course"
	change_button.next_scene_path = NetSession.LOBBY_SCENE
	# [TEST ENFANT 1.22] on quitte la session réseau seulement quand le
	# départ est CONFIRMÉ (2e toucher), juste avant de partir vers le salon
	# (avant : dès l'appui, même si on ne confirmait pas).
	change_button.set_meta("before_confirm", NetSession.leave)

func _unhandled_input(event: InputEvent) -> void:
	# [MANETTE 2.17] Start (action « pause ») ouvre / ferme ; B (ui_cancel à la
	# manette) ne fait que REFERMER : en jeu, B est le PUMP. Échap, le bouton
	# pause tactile et le retour Android passent toujours par ui_cancel.
	var pad_cancel: bool = event is InputEventJoypadButton and event.is_action_pressed("ui_cancel")
	if event.is_action_pressed("pause") or (event.is_action_pressed("ui_cancel") and (not pad_cancel or paused)):
		self.paused = not paused  # self eplicite pour que GODOT utilise la fonction set_paused
		# [MIGRATION GODOT 4.7] SceneTree.set_input_as_handled() n'existe plus :
		# c'est maintenant le Viewport qui marque l'événement comme traité.
		get_viewport().set_input_as_handled()  # pour ne pas propager l'event dans les autres programmes

# --- [TUTO 1.58] « Passer cet atelier » dans le menu pause -----------------
# Retour de l'équipe (vidéo 1.57) : le bouton « Passer » sous la bulle de
# Pinpouin prenait de la place et on cliquait dessus par erreur en visant le
# grappin. Choix de l'équipe : il passe dans le menu pause. La ligne n'est
# visible que dans le tuto, quand « Passer » est permis (tuto déjà fini une
# fois, ou assez d'échecs dans l'atelier : règle de TutorialCoach inchangée).
var _tuto_skip_button: Button = null


func _add_tuto_skip_button() -> void:
	var box := pause_overlay.get_node("VBoxContainer")
	var resume: Button = box.get_node_or_null("ResumeButton")
	_tuto_skip_button = Button.new()
	_tuto_skip_button.name = "TutoSkipButton"
	_tuto_skip_button.custom_minimum_size = Vector2(300, 50)
	_tuto_skip_button.visible = false
	_tuto_skip_button.pressed.connect(_on_tuto_skip_pressed)
	box.add_child(_tuto_skip_button)
	if resume != null:
		box.move_child(_tuto_skip_button, resume.get_index() + 1)   # juste sous « Reprendre »


# Le coach du tuto (groupe « tutorial »), s'il y en a un dans ce niveau.
func _tuto_bubble():
	var coach = get_tree().get_first_node_in_group("tutorial")
	if coach == null or not ("bubble" in coach) or coach.bubble == null:
		return null
	return coach.bubble


func _refresh_tuto_skip_button() -> void:
	if _tuto_skip_button == null:
		return
	var bubble = _tuto_bubble()
	var on: bool = bubble != null and bubble.skip_available()
	_tuto_skip_button.visible = on
	if on:
		_tuto_skip_button.text = bubble.skip_label()


func _on_tuto_skip_pressed() -> void:
	var bubble = _tuto_bubble()
	self.paused = false          # on ferme le menu pause d'abord…
	if bubble != null:
		bubble.request_skip.call_deferred()   # …puis on passe l'atelier, jeu relancé


func set_paused(value: bool) -> void:
	paused = value
	if value:
		_refresh_tuto_skip_button()   # [TUTO 1.58]
		_refresh21()                  # [MENUS 2.1] sous-titre + carte recentrée
	elif _options21 != null and is_instance_valid(_options21):
		_options21.queue_free()       # [MENUS 2.1] Options ouvertes : fermées avec la pause
	_reset_confirm_buttons()   # [TEST ENFANT 1.22] on repart toujours de zéro
	scene_tree.paused = value and not NetSession.in_race   # [MULTI] pas de vraie pause en réseau
	pause_overlay.visible = value
	# [FINITION 13/11] navigation clavier / manette : le bouton "Resume" prend
	# le focus à l'ouverture de la pause (inutile en tactile).
	if value and Settings.controls != Settings.TOUCH:
		var resume = pause_overlay.get_node_or_null("VBoxContainer/ResumeButton")
		if resume != null:
			resume.grab_focus()


# --- [TEST ENFANT 1.22] Confirmation des boutons « dangereux » --------------
# Le « test enfant » (bot qui tapote l'écran au hasard) ouvrait souvent le
# menu pause puis touchait Recommencer / Choisir un niveau / Quitter le jeu
# sans le vouloir : partie perdue, voire appli fermée.
# Désormais ces boutons demandent un 2e toucher dans les 3 secondes :
#   1er toucher -> le texte devient « Sûr ? Touche encore » (en orange)
#   2e toucher  -> l'action d'origine (inchangée) est lancée
# Les scripts des boutons (QuitButton.gd, RestartButton.gd,
# ChangeSceneButton.gd) ne sont PAS modifiés : on débranche simplement leur
# signal « button_up » branché dans les .tscn et on le rebranche ici, derrière
# la confirmation. « Reprendre » reste immédiat.
const NEED_CONFIRM := false               # [SANS CONFIRMATION 2.12] false = action dès le 1er toucher
const CONFIRM_DELAY := 3.0                 # secondes pour confirmer
# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°45, même verbe partout
#   avant : « const CONFIRM_TEXT := "Sûr ? Touche encore" »
const CONFIRM_TEXT := "Sûr ? Appuie encore"
var _confirm_buttons := []                 # boutons protégés
var _confirm_armed: Button = null          # bouton qui attend son 2e toucher
var _confirm_time := 0.0                   # temps restant pour confirmer


func _setup_confirm_buttons() -> void:
	var box := pause_overlay.get_node("VBoxContainer")
	# nom du nœud -> méthode d'origine branchée dans le .tscn
	var guarded := {"RestartButton": "_on_RestartButton_button_up",
		"ChangeSceneButton": "_on_PlayButton_button_up",
		"QuitButton": "_on_QuitButton_button_up"}
	for node_name in guarded:
		var b: Button = box.get_node_or_null(node_name)
		if b == null:
			continue
		var original := Callable(b, guarded[node_name])
		if b.button_up.is_connected(original):
			b.button_up.disconnect(original)
		b.set_meta("original_text", b.text)
		b.button_up.connect(_on_guarded_button_up.bind(b, original))
		_confirm_buttons.append(b)


func _on_guarded_button_up(b: Button, original: Callable) -> void:
	# [SANS CONFIRMATION 2.12] demande de l'équipe : « Enlève le "Sûr ? Touche
	# encore" sur les boutons ». Recommencer, Choisir un niveau et Menu principal
	# agissent maintenant dès le 1er toucher. On garde le même branchement (et
	# l'éventuel « before_confirm », ex. quitter la session réseau en multi)
	# pour ne rien casser ; l'ancien code à 2 touchers reste en dessous,
	# réactivable en passant NEED_CONFIRM à true.
	# (Le mode enfant reste protégé : la pause s'y ouvre par un appui long.)
	if not NEED_CONFIRM:
		if b.has_meta("before_confirm"):
			b.get_meta("before_confirm").call()
		original.call()
		return
	if _confirm_armed != b:
		# 1er toucher : on demande confirmation (un seul bouton armé à la fois)
		_reset_confirm_buttons()
		_confirm_armed = b
		_confirm_time = CONFIRM_DELAY
		b.text = CONFIRM_TEXT
		b.add_theme_color_override("font_color", Color(1, 0.6, 0.2))
		b.add_theme_color_override("font_hover_color", Color(1, 0.6, 0.2))
		return
	# 2e toucher dans les temps : action d'origine
	_reset_confirm_buttons()
	if b.has_meta("before_confirm"):
		b.get_meta("before_confirm").call()   # ex. quitter la session réseau
	original.call()


func _reset_confirm_buttons() -> void:
	_confirm_armed = null
	for b in _confirm_buttons:
		if is_instance_valid(b):
			b.text = b.get_meta("original_text")
			b.remove_theme_color_override("font_color")
			b.remove_theme_color_override("font_hover_color")


# Le menu pause tourne pendant la pause (process_mode du nœud) : on compte le
# délai de confirmation avec le temps réel du jeu en pause.
func _process(delta: float) -> void:
	if _confirm_armed == null:
		return
	_confirm_time -= delta
	if _confirm_time <= 0.0:
		_reset_confirm_buttons()


# =============================================================================
#  [MENUS 2.1] Nouveau menu pause (maquette 26 validée)
# -----------------------------------------------------------------------------
#  Avant : 4 boutons fins, et « Quitter le jeu » fermait tout (on perdait la
#  partie par erreur). Maintenant :
#    PAUSE
#    <niveau> · <mode> · <temps>
#    [ Reprendre ]          (jaune, le plus gros, focus d'office)
#    [ Recommencer ]
#    [ Choisir un niveau ]  (revient sur la grille, carte du niveau sélectionnée)
#    [ Options ]            (s'ouvrent PAR-DESSUS la pause : son, zoom…)
#    [ Menu principal ]     (écran titre)
#  « Quitter le jeu » n'est plus dans la pause (le jeu se quitte depuis
#  l'écran titre, avec une vraie confirmation) : le nœud est gardé, masqué.
#  Les boutons qui font perdre la partie gardent la double confirmation du
#  [TEST ENFANT 1.22] (« Sûr ? Touche encore »). Les boutons et leurs scripts
#  sont ceux d'avant : on change seulement leur style, et on en ajoute deux.
#  Un panneau arrondi (« Carte21 ») est dessiné derrière la colonne de
#  boutons ; il suit sa taille.
# =============================================================================
var _card21: Panel = null
var _sub21: Label = null
var _options21: Control = null


func _style21() -> void:
	theme = Menu21.theme()
	pause_overlay.color = Color(0.03, 0.05, 0.1, 0.62)
	var box: VBoxContainer = pause_overlay.get_node("VBoxContainer")
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size = Vector2(380, 0)
	# panneau arrondi derrière la colonne
	_card21 = Panel.new()
	_card21.name = "Carte21"
	_card21.mouse_filter = Control.MOUSE_FILTER_STOP
	_card21.add_theme_stylebox_override("panel", Menu21._flat(Color(Menu21.PANEL, 0.97), 28, 3, Color(1, 1, 1, 0.75), 0, 0))
	pause_overlay.add_child(_card21)
	pause_overlay.move_child(_card21, 0)
	box.resized.connect(_place21)
	pause_overlay.resized.connect(_place21)
	# titre + sous-titre (niveau · mode · temps)
	var title: Label = box.get_node("PauseTitle")
	title.add_theme_font_override("font", Menu21.FONT_BOLD)
	title.add_theme_font_size_override("font_size", 44)
	title.custom_minimum_size.y = 56
	_sub21 = Menu21.hint_label("", 17, false)
	_sub21.name = "SousTitre21"
	_sub21.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_sub21)
	box.move_child(_sub21, title.get_index() + 1)
	# boutons d'origine : plus gros, « Reprendre » en jaune
	for n in ["ResumeButton", "RestartButton", "ChangeSceneButton", "QuitButton"]:
		var b: Button = box.get_node_or_null(n)
		if b == null:
			continue
		b.custom_minimum_size = Vector2(380, 58)
		b.add_theme_font_size_override("font_size", 22)
		b.size_flags_vertical = Control.SIZE_FILL
	(box.get_node("ResumeButton") as Button).theme_type_variation = "PrimaryButton"
	(box.get_node("ResumeButton") as Button).custom_minimum_size.y = 66
	(box.get_node("ResumeButton") as Button).add_theme_font_size_override("font_size", 26)
	(box.get_node("RestartButton") as Button).theme_type_variation = "LightButton"
	(box.get_node("QuitButton") as Button).visible = false   # plus de « Quitter le jeu » dans la pause
	if _tuto_skip_button != null:
		_tuto_skip_button.custom_minimum_size = Vector2(380, 54)
	# « Options » : par-dessus la pause, sans quitter la course
	var opts := Menu21.button("Options", "", 380, 58, 22)
	opts.name = "OptionsButton21"
	opts.pressed.connect(_open_options21)
	box.add_child(opts)
	box.move_child(opts, box.get_node("ChangeSceneButton").get_index() + 1)
	# [PAUSE 2.38] « Touches » : rappel des commandes de l'appareil utilisé
	# (demande de l'équipe, 19/12 : « dans le menu pause, un rappel des touches
	# disponibles pour le joueur s'il le souhaite »)
	var keys_btn := Menu21.button("Touches", "", 380, 58, 22)
	keys_btn.name = "KeysButton21"
	keys_btn.pressed.connect(_open_keys_card)
	box.add_child(keys_btn)
	box.move_child(keys_btn, opts.get_index() + 1)
	# « Menu principal » : écran titre (double confirmation, comme les autres)
	var home := Menu21.button("Menu principal", "", 380, 58, 22)
	home.name = "HomeButton21"
	home.set_meta("original_text", home.text)
	home.button_up.connect(_on_guarded_button_up.bind(home, func():
		get_tree().paused = false
		get_tree().change_scene_to_file("res://src/screens/MainScreen.tscn")))
	_confirm_buttons.append(home)
	box.add_child(home)
	box.move_child(home, keys_btn.get_index() + 1)
	if NetSession.in_race:
		home.visible = false   # en réseau : on part par « Quitter la course » (retour au salon)


## Sous-titre « niveau · mode · temps » et carte recentrée, à chaque ouverture.
func _refresh21() -> void:
	if _sub21 == null:
		return
	var parts := PackedStringArray()
	var lp: String = RaceManager.level_path
	var lname := Menu21.level_name(lp)
	if lname == "" and lp != "":
		lname = DrawnLevel.current_name   # niveau dessiné (créateur)
	if lname != "":
		parts.append(lname)
	# [CEINTURES 2.31] pas de « Chill » / « Score » dans le tuto ni au dojo :
	# ces modes n'existent que pour les Niveaux et la Glisse libre (équipe, 19/12)
	#   avant : « parts.append("Chill" if Settings.is_chill() else "Score") » (toujours)
	if not (Settings.is_tutorial_scene() or Settings.is_dojo_scene()):
		parts.append("Chill" if Settings.is_chill() else "Score")
	if RaceManager.racing and not Settings.is_chill():
		parts.append(RaceManager.format_time(RaceManager.race_time))
	_sub21.text = "  ·  ".join(parts)
	_place21.call_deferred()


## Le panneau suit la colonne de boutons (marge de 34 / 26 px), le tout centré.
func _place21() -> void:
	if _card21 == null:
		return
	var box: VBoxContainer = pause_overlay.get_node("VBoxContainer")
	box.reset_size()
	var view: Vector2 = pause_overlay.size
	box.position = ((view - box.size) * 0.5).floor()
	_card21.position = box.position - Vector2(34, 26)
	_card21.size = box.size + Vector2(68, 52)


## [PAUSE 2.38] Rappel des touches : la carte dessinée de l'aide au départ
## (ReadingPause.open_card), avec les touches de l'appareil utilisé (clavier,
## manette ou écran tactile) ; n'importe quel appui revient à la pause.
func _open_keys_card() -> void:
	var rows: Array
	var device := "Clavier"
	var notes := ["Touches réglables dans Options → Touches"]
	if Settings.controls == Settings.TOUCH:
		device = "Écran tactile"
		rows = [["Avancer / reculer", "Joystick ▶ ou Joystick ◀"], ["Sauter", "SAUT"], ["PUMP (descentes)", "PUMP"],
			["Grappin", "Touche l'écran"], ["Tirer", "TIRER"], ["Figure", "FIGURE"], ["Tourner", "Tourne le joystick"]]
		if Settings.zoom_bar != Settings.ZOOM_BAR_HIDDEN:
			rows.append(["Zoom", "Barre de zoom ou Pince"])
		else:
			rows.append(["Zoom", "Pince à deux doigts"])
		rows.append(["Pause", "Bouton II"])
		notes = ["Barre de zoom : Options → Affichage"]
	else:
		if Settings.controls == Settings.GAMEPAD:
			device = "Manette"
		rows = [["Avancer", "{move_right}"], ["Reculer", "{move_left}"], ["Sauter", "{jump}"],
			["PUMP (descentes)", "{pump}"], ["Grappin", "{hook}"], ["Tirer", "{pull}"],
			["Figure", "{trix}"], ["Tourner", "{rotate_trigo} ou {rotate_horaire}"],
			["Zoom + / −", "{zoom_in} ou {zoom_out}"], ["Pause", "{pause}"]]
		if Settings.controls != Settings.GAMEPAD:
			rows.insert(rows.size() - 1, ["Zoom (souris)", "Molette"])
	ReadingPause.open_card(get_tree(), {"title": "TOUCHES", "sub": device, "rows": rows, "notes": notes,
		"button": "Retour", "foot": " pour revenir", "no_never": true})


func _open_options21() -> void:
	if _options21 != null and is_instance_valid(_options21):
		return
	_options21 = load("res://src/screens/OptionsScreen.tscn").instantiate()
	_options21.overlay_mode = true
	_options21.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_overlay.add_child(_options21)
	_options21.closed.connect(func():
		var resume = pause_overlay.get_node_or_null("VBoxContainer/OptionsButton21")
		if resume != null and Settings.controls != Settings.TOUCH:
			resume.grab_focus())
