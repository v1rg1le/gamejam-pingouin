extends Control

@onready var pic1 = get_node("TextureRectAnim")
@onready var pic2 = get_node("TextureRectAnim2")
@onready var pic3 = get_node("TextureRectAnim3")

# [ACCUEIL 1.9] Retour de l'équipe : « sur mobile, la disposition de l'écran
# d'accueil est cassée, le bouton se retrouve dans Pinpouin ».
# Cause : toutes les images de l'écran sont des carrés de 256 × 256 px (même
# canevas, superposés), mais elles n'étaient pas agrandies de la même façon :
#  - le titre et le pingouin animé en mode « couvrir l'écran » (stretch 6) :
#    sur un écran large de téléphone (20/9), ils sont fortement agrandis et
#    rognés en haut et en bas ;
#  - le bouton « appuie pour jouer » en mode « tenir dans l'écran » (stretch 5) :
#    plus petit et centré.
# Résultat : le bouton ne tombait plus sous le titre mais en plein dessus.
# Correction : on place NOUS-MÊMES les 5 images au même endroit et à la même
# taille, calculées pour que la zone utile du dessin (lignes 60 à 235 du
# canevas : pingouin, titre et bouton) tienne toujours dans l'écran, centrée,
# quel que soit son format (PC 1024 × 720, téléphone 20/9, tablette 4/3…).
const CANVAS = 256.0                       # taille des images de l'écran titre
const USEFUL_TOP = 60.0                    # 1re ligne utile du dessin
const USEFUL_BOTTOM = 235.0                # dernière ligne utile (bas du bouton)


func _ready():
	# [MENUS 2.1] Nouvel écran titre (maquette 1 validée par l'équipe) : avant,
	# on voyait le logo + « PRESS TO PLAY », puis on tombait directement sur la
	# liste des niveaux (Multijoueur, Options, Quitter cachés tout en bas).
	# Maintenant toutes les grandes portes sont ici, sur un seul écran :
	#   à droite : le logo, SOLO (jaune, sélectionné d'office) + MULTI,
	#              « Reprendre : <dernier niveau> » (1 toucher pour rejouer),
	#              CRÉER DES NIVEAUX, OPTIONS, puis les liens Crédits / Quitter ;
	#   à gauche : le grand Pinpouin animé (mêmes 3 images qu'avant).
	# Les anciens nœuds sont gardés : le titre et les 3 images de Pinpouin sont
	# simplement replacés (on n'affiche que la partie dessinée de leur canevas
	# de 256 × 256), le bouton « PRESS TO PLAY » est masqué.
	_build_title21()
	# [DÉMARRAGE 1.15] intro « Pinpouin prêt au départ » au lancement du jeu
	# ([1.24] réduite à un fondu depuis la couleur nuit : voir SHOW_INTRO_IMAGE)
	# (une seule fois), juste après l'écran de démarrage « logo nuit »
	load("res://src/screens/SplashIntro.gd").play_once(self)
	get_viewport().size_changed.connect(_layout)


## [ACCUEIL 1.9] Ancien placement des 5 images superposées. [MENUS 2.1] les
## images sont maintenant dans des conteneurs (voir _build_title21) : plus rien
## à calculer à la main. La fonction reste (Settings l'appelle après un
## changement d'échelle des menus).
func _layout() -> void:
	pass


# =============================================================================
#  [MENUS 2.1] Construction de l'écran titre
# =============================================================================
## Partie dessinée des images de 256 × 256 (mesurée sur les fichiers) :
const PINPOUIN_REGION := Rect2(112, 68, 62, 50)    # buste de Pinpouin (3 images)
const LOGO_REGION := Rect2(4, 87, 244, 86)         # logo « Pinpouin le ninja »

var _solo_button: Button


func _build_title21() -> void:
	Menu21.background(self, Menu21.THUMB_DIR + "LevelChill917.png")
	var root := MarginContainer.new()
	root.name = "Titre21"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = Menu21.theme()
	for side in ["left", "right"]:
		root.add_theme_constant_override("margin_" + side, 44)
	root.add_theme_constant_override("margin_top", 24)
	root.add_theme_constant_override("margin_bottom", 18)
	add_child(root)
	# [MENU 2.35] Maquette « I. Titre seul, centré » choisie par l'équipe (19/12,
	# planche 17 : « c'est le plus épuré ») : le titre seul, centré et plus
	# grand, en haut ; dessous, les boutons sur TOUTE la largeur de l'écran
	# (SOLO 70 % + MULTI, Reprendre, Créer des niveaux | Options, liens).
	# Avant (2.1-2.34) : Pinpouin à gauche, titre et boutons dans la moitié
	# droite. Le grand Pinpouin animé (3 images) reste dans la scène, caché :
	# rien n'est supprimé.
	var row := VBoxContainer.new()
	row.name = "Colonne"
	row.add_theme_constant_override("separation", 14)
	root.add_child(row)
	# --- Pinpouin : gardé (les 3 images, toujours animées), mais caché
	var left := Control.new()
	left.name = "ZonePinpouin"
	left.visible = false   # [MENU 2.35] avant : zone de gauche, 220 px minimum
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left)
	for pic in [pic1, pic2, pic3]:
		pic.reparent(left, false)
		var at := AtlasTexture.new()
		at.atlas = pic.texture
		at.region = PINPOUIN_REGION
		pic.texture = at
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		# Pinpouin posé en bas à gauche, un peu plus petit que la zone
		pic.anchor_left = 0.06
		pic.anchor_right = 0.94
		pic.anchor_top = 0.38
		pic.anchor_bottom = 0.96
		pic.offset_left = 0
		pic.offset_right = 0
		pic.offset_top = 0
		pic.offset_bottom = 0
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# --- [MENU 2.35] titre puis boutons, sur toute la largeur
	var right := VBoxContainer.new()
	right.name = "Boutons"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 16)
	row.add_child(right)
	var logo: TextureRect = $TextureRect
	logo.reparent(right, false)
	var lt := AtlasTexture.new()
	lt.atlas = logo.texture
	lt.region = LOGO_REGION
	logo.texture = lt
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# [MENU 2.35] titre plus grand (il a toute la largeur) ; avant : 150 px et 0,9
	logo.custom_minimum_size = Vector2(0, 190)
	logo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	logo.size_flags_stretch_ratio = 1.3
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$TextureButton.visible = false   # « PRESS TO PLAY » (gardé dans la scène)
	# SOLO (jaune, le plus gros) + MULTI (bleu clair)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	right.add_child(top)
	# [MENU 2.35] boutons un peu plus hauts (ils sont deux fois plus larges)
	_solo_button = Menu21.big_button("▶  SOLO", "", "primary", Vector2(0, 104), 48)
	_solo_button.name = "Solo"
	_solo_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_solo_button.size_flags_stretch_ratio = 2.4
	_solo_button.pressed.connect(_on_TextureButton_button_up)   # même action que l'ancien bouton
	top.add_child(_solo_button)
	if not Settings.is_web:   # [WEB 1.17] pas de multijoueur dans le navigateur
		var multi := Menu21.big_button("MULTI", "2 à 8 joueurs", "light", Vector2(0, 104), 26)
		multi.name = "Multi"
		multi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		multi.pressed.connect(func(): get_tree().change_scene_to_file(NetSession.LOBBY_SCENE))
		top.add_child(multi)
	# « Reprendre » : le dernier niveau du jeu lancé (s'il y en a un)
	var last: String = Settings.last_level
	if last != "" and ResourceLoader.exists(last) and Menu21.level_name(last) != "":
		var txt := "↻  Reprendre : " + Menu21.level_name(last)
		var info := "Chill" if Settings.game_mode == Settings.MODE_CHILL else "Score"
		if Settings.game_mode == Settings.MODE_SCORE:
			var best: float = RaceManager.get_best_time(last)
			if best >= 0.0:
				info += "  ·  ★ " + RaceManager.format_time(best) + RaceManager.hook_auto_mark(last, true)   # [GRAPPIN AUTO 2.42]
		var resume := Menu21.big_button(txt, info, "", Vector2(0, 66), 21)
		resume.name = "Reprendre"
		resume.add_theme_stylebox_override("normal", Menu21._flat(Color(Menu21.PANEL_DARK, 0.9), 26, 2, Color(1, 1, 1, 0.7), 22, 6))
		resume.pressed.connect(func(): get_tree().change_scene_to_file(last))
		right.add_child(resume)
	# [MENU 2.35] Créer des niveaux | Options côte à côte (avant : l'un sous l'autre)
	var pair := HBoxContainer.new()
	pair.name = "CreerOptions"
	pair.add_theme_constant_override("separation", 14)
	right.add_child(pair)
	var create := Menu21.big_button("✎  CRÉER DES NIVEAUX", "", "", Vector2(0, 66), 24)
	create.name = "Creer"
	create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create.pressed.connect(func():
		Menu21.custom_return = "res://src/screens/MainScreen.tscn"
		get_tree().change_scene_to_file("res://src/screens/MyLevelsScreen.tscn"))
	pair.add_child(create)
	var opts := Menu21.big_button("⚙  OPTIONS", "", "", Vector2(0, 66), 24)
	opts.name = "Options"
	opts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opts.pressed.connect(func():
		Menu21.options_return = "res://src/screens/MainScreen.tscn"
		get_tree().change_scene_to_file("res://src/screens/OptionsScreen.tscn"))
	pair.add_child(opts)
	# liens discrets : Crédits · Quitter (PC seulement) · version
	var links := HBoxContainer.new()
	links.add_theme_constant_override("separation", 10)
	right.add_child(links)
	var credits := Menu21.button("Crédits", "link", 0, 44, 19)
	credits.name = "Credits"
	credits.pressed.connect(func(): get_tree().change_scene_to_file("res://src/screens/CreditsScreen.tscn"))
	links.add_child(credits)
	if not Settings.is_web and not Settings.is_mobile_device:
		var quit := Menu21.button("Quitter", "link", 0, 44, 19)
		quit.name = "Quitter"
		quit.pressed.connect(func(): Menu21.confirm_quit(self))
		links.add_child(quit)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	links.add_child(sp)
	var version := Menu21.hint_label("v" + str(ProjectSettings.get_setting("application/config/version", "?")), 15, false)
	version.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	links.add_child(version)
	if Settings.controls != Settings.TOUCH:
		_solo_button.grab_focus.call_deferred()
	Settings.controls_changed.connect(func(scheme):
		if scheme != Settings.TOUCH and is_instance_valid(_solo_button) and get_viewport().gui_get_focus_owner() == null:
			_solo_button.grab_focus())


func _unhandled_input(event: InputEvent) -> void:
	# [MENUS 2.1] plus de « appuie sur une touche pour jouer » : les boutons
	# sont là tout de suite (SOLO a le focus : Entrée / A lance le Solo).
	# Échap / B / retour Android : ferme la fenêtre ouverte, sinon (PC)
	# propose de quitter le jeu.
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if Menu21.close_dialog(self):
			return
		if not Settings.is_web and not Settings.is_mobile_device:
			Menu21.confirm_quit(self)


func _on_TextureButton_button_up():
	Menu21.solo_page = "hub"   # [MENUS 2.1] SOLO ouvre toujours le hub
	var error = get_tree().change_scene_to_file("res://src/screens/LevelSelectionScreen.tscn")
	if error != 0:
		print("ERROR: ", error)


func do_fucking_animation_pinpouin():
	# de l'importance de faire les dessins dans la meme resolution
	# @Lory-Ann Lehmann
	if pic1.visible:
		pic1.visible = false
		pic2.visible = true
	elif pic2.visible:
		pic2.visible = false
		pic3.visible = true
	elif pic3.visible:
		pic3.visible = false
		pic1.visible = true

func _on_AnimationTimer_timeout():
	do_fucking_animation_pinpouin()
