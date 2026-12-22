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
	# [DÉMARRAGE 2.46] splash (Pinpouin posé sur le bord de l'écran) puis
	# écran « PRESS TO PLAY », une seule fois par lancement, par-dessus le menu
	# (parcours validé par l'équipe le 22/12, voir AccueilIntro.gd).
	#   avant (1.15-2.45) : load("res://src/screens/SplashIntro.gd").play_once(self)
	#   (fondu depuis la couleur nuit ; SplashIntro.gd est gardé, plus appelé)
	_intro_running = load("res://src/screens/AccueilIntro.gd").play_once(self)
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
## [MENU 2.46] « Bloc titre » : la bande de la toile qui contient Pinpouin ET
## le logo (lignes 66 à 174, toute la largeur). Toutes les images sont
## découpées sur cette même bande et superposées : Pinpouin retrouve sa place
## d'origine au-dessus du logo (comme sur l'écran titre de la 1.0), et
## l'écran d'accueil (AccueilIntro.gd) utilise exactement le même bloc.
const TITLE_BLOCK := Rect2(0, 66, 256, 108)

var _solo_button: Button
var _title_block: Control          # [MENU 2.46] Pinpouin + logo (1/3 du haut)
var _intro_running := false        # [DÉMARRAGE 2.46] l'accueil est par-dessus
var _root21: MarginContainer       # [DÉMARRAGE 2.46] le menu (pour le faire apparaître)


func _build_title21() -> void:
	Menu21.background(self, Menu21.THUMB_DIR + "LevelChill917.png")
	var root := MarginContainer.new()
	root.name = "Titre21"
	_root21 = root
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
	# --- [MENU 2.46] maquette M1 validée par l'équipe (22/12) : en haut, sur
	# 1/3 de la hauteur, le BLOC TITRE (Pinpouin, toujours animé, posé sur le
	# logo comme dans la 1.0) ; dessous, sur 2/3, les boutons.
	# Avant (2.35-2.45) : le logo seul (Pinpouin caché) et des boutons plus
	# petits ; (2.1-2.34) : Pinpouin à gauche. Rien n'est supprimé : les 3
	# images de Pinpouin et le logo sont les mêmes nœuds, simplement découpés
	# sur la même bande de toile et superposés.
	var right := VBoxContainer.new()
	right.name = "Boutons"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 16)
	row.add_child(right)
	var block := Control.new()
	block.name = "BlocTitre"
	block.size_flags_vertical = Control.SIZE_EXPAND_FILL
	block.size_flags_stretch_ratio = 1.0          # 1/3 ...
	block.custom_minimum_size = Vector2(0, 120)
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(block)
	_title_block = block
	var logo: TextureRect = $TextureRect
	for pic in [pic1, pic2, pic3, logo]:   # Pinpouin d'abord : son bas passe derrière le logo
		pic.reparent(block, false)
		var at := AtlasTexture.new()
		at.atlas = pic.texture
		at.region = TITLE_BLOCK
		pic.texture = at
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var actions := VBoxContainer.new()
	actions.name = "Actions"
	actions.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions.size_flags_stretch_ratio = 2.0        # ... et 2/3 pour les boutons
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 16)
	right.add_child(actions)
	$TextureButton.visible = false   # « PRESS TO PLAY » (gardé dans la scène)
	# SOLO (jaune, le plus gros) + MULTI (bleu clair)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	actions.add_child(top)
	# [MENU 2.35] boutons un peu plus hauts (ils sont deux fois plus larges)
	# [MENU 2.46] boutons plus grands (ils ont les 2/3 de l'écran) ; avant : 104 px, 48
	_solo_button = Menu21.big_button("▶  SOLO", "", "primary", Vector2(0, 150), 58)
	_solo_button.name = "Solo"
	_solo_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_solo_button.size_flags_stretch_ratio = 2.4
	_solo_button.pressed.connect(_on_TextureButton_button_up)   # même action que l'ancien bouton
	top.add_child(_solo_button)
	if not Settings.is_web:   # [WEB 1.17] pas de multijoueur dans le navigateur
		var multi := Menu21.big_button("MULTI", "2 à 8 joueurs", "light", Vector2(0, 150), 32)   # [MENU 2.46] avant : 104, 26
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
		actions.add_child(resume)
	# [MENU 2.35] Créer des niveaux | Options côte à côte (avant : l'un sous l'autre)
	var pair := HBoxContainer.new()
	pair.name = "CreerOptions"
	pair.add_theme_constant_override("separation", 14)
	actions.add_child(pair)
	var create := Menu21.big_button("✎  CRÉER DES NIVEAUX", "", "", Vector2(0, 84), 27)   # [MENU 2.46] avant : 66, 24
	create.name = "Creer"
	create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create.pressed.connect(func():
		Menu21.custom_return = "res://src/screens/MainScreen.tscn"
		get_tree().change_scene_to_file("res://src/screens/MyLevelsScreen.tscn"))
	pair.add_child(create)
	var opts := Menu21.big_button("⚙  OPTIONS", "", "", Vector2(0, 84), 27)   # [MENU 2.46] avant : 66, 24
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
	if Settings.controls != Settings.TOUCH and not _intro_will_run():
		_solo_button.grab_focus.call_deferred()
	Settings.controls_changed.connect(func(scheme):
		if scheme != Settings.TOUCH and is_instance_valid(_solo_button) and get_viewport().gui_get_focus_owner() == null:
			_solo_button.grab_focus())


# =============================================================================
#  [DÉMARRAGE 2.46] Liens avec l'écran d'accueil (AccueilIntro.gd)
# =============================================================================
## Vrai si l'accueil va être joué (1er affichage du menu depuis le lancement) :
## SOLO ne prend le focus qu'à la fin de l'intro.
func _intro_will_run() -> bool:
	return not load("res://src/screens/AccueilIntro.gd").already_shown


## Rectangle (coordonnées de l'écran) où est VRAIMENT dessiné le bloc titre
## dans le menu : le logo s'y pose à la fin du passage accueil -> menu.
func title_block_rect() -> Rect2:
	if _title_block == null or not is_instance_valid(_title_block):
		return Rect2()
	var r := _title_block.get_global_rect()
	var aspect := TITLE_BLOCK.size.x / TITLE_BLOCK.size.y
	var w := r.size.x
	var h := w / aspect
	if h > r.size.y:   # même calcul que STRETCH_KEEP_ASPECT_CENTERED
		h = r.size.y
		w = h * aspect
	return Rect2(r.position + (r.size - Vector2(w, h)) / 2.0, Vector2(w, h))


## Pendant l'intro : le bloc titre du menu reste caché (c'est celui de
## l'accueil qui vient s'y poser) ; les boutons apparaissent en montant de `dy`.
func set_intro_alpha(a: float, dy: float = 0.0) -> void:
	if _root21 == null:
		return
	_root21.modulate.a = a
	_root21.offset_top = dy
	_root21.offset_bottom = dy
	if _title_block != null:
		_title_block.self_modulate.a = 0.0
		for c in _title_block.get_children():
			c.self_modulate.a = 0.0


## Fin de l'intro : le vrai bloc titre du menu prend le relais, SOLO a le focus
## (clavier / manette).
func intro_done() -> void:
	_intro_running = false
	if _title_block != null:
		for c in _title_block.get_children():
			c.self_modulate.a = 1.0
	if Settings.controls != Settings.TOUCH and is_instance_valid(_solo_button):
		_solo_button.grab_focus()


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
