extends Control
# =============================================================================
#  MyLevelsScreen.gd — [MES NIVEAUX 1.46] la liste des niveaux dessinés
# -----------------------------------------------------------------------------
#  Ouvert par le bouton « Mes niveaux » de la sélection des niveaux (ce
#  bouton s'appelait « Créer un niveau » en 1.45 et ouvrait directement
#  l'éditeur). Une ligne par niveau dessiné (DrawnLevel.list_levels(), le
#  plus récent en haut) :
#    [ JOUER : nom · record · médaille ]  [ Modifier ]  [ Supprimer ]
#  - JOUER lance le niveau ; après l'arrivée on revient ICI ;
#  - Modifier ouvre l'éditeur sur ce niveau ;
#  - Supprimer demande un 2e toucher (« Sûr ? », 3 s), comme le menu pause ;
#    le fichier et les fantômes du niveau sont effacés.
#  En bas : « ◀ Retour » (sélection des niveaux) et « + Nouveau niveau ».
#  Records, médailles et fantômes se font en mode SCORE, comme pour les
#  autres courses (choix Chill / Score de l'écran de sélection) : la médaille
#  vient du temps de référence (distance ÷ RaceManager.REF_SPEED).
#  Interface construite par le code (comme l'éditeur), à l'échelle du jeu
#  (UiScaler) mais réduite si l'écran est petit.
# =============================================================================

# [PARTAGE 1.47] le même écran sert aussi aux « Niveaux de la communauté »
# (CommunityLevelsScreen.tscn, community = true) : niveaux livrés avec le jeu,
# avec leur auteur, seulement « Jouer » (ni Modifier, ni Partager, ni Supprimer).
# Dans « Mes niveaux », chaque ligne gagne un bouton « Partager » (code à
# copier, avec ou sans fantôme, ou fichier .pinpouin) et le bas de l'écran
# un bouton « Ajouter un code » (niveau reçu d'un ami).
@export var community: bool = false

const CONFIRM_DELAY := 3.0               # secondes pour confirmer une suppression
const CONFIRM_TEXT := "Sûr ?"

var _layer: CanvasLayer
var _list: Container   # [MENUS 2.1] grille de cartes (avant : VBoxContainer de lignes)
var _confirm_id := ""                    # niveau en attente de confirmation de suppression
var _confirm_time := 0.0
var _confirm_button: Button


func _ready() -> void:
	DrawnLevel.load_once()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.4, 0.486275, 0.584314, 1)   # même fond que la sélection des niveaux
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_build()
	get_viewport().size_changed.connect(_build_deferred)


func _process(delta: float) -> void:
	if _confirm_id != "":
		_confirm_time -= delta
		if _confirm_time <= 0.0:
			_confirm_id = ""
			if is_instance_valid(_confirm_button):
				_confirm_button.text = "Supprimer"


func _unhandled_input(_event: InputEvent) -> void:
	if Input.is_action_just_pressed("ui_cancel"):
		if _popup != null and is_instance_valid(_popup):
			_close_popup()   # Échap / retour : ferme d'abord la fenêtre ouverte
		else:
			_go_back()


var _rebuild_pending := false

func _build_deferred() -> void:
	if _rebuild_pending or not is_inside_tree():
		return   # (signal reçu pendant un changement d'écran : rien à faire)
	_rebuild_pending = true
	await get_tree().process_frame
	_rebuild_pending = false
	if is_inside_tree():
		_build()


## (Re)construit tout l'écran
## [MENUS 2.1] (maquettes 19 et 20 validées) : les lignes de boutons
## deviennent des CARTES avec la miniature du niveau, comme le reste du menu.
##  - Mes niveaux : la 1re carte est toujours « + Nouveau niveau » ; toucher
##    une carte ouvre une petite fenêtre Jouer / Modifier / Partager /
##    Supprimer (avant : 4 petits boutons sur chaque ligne) ; « Ajouter un
##    code reçu » en bas à droite ;
##  - Communauté : les niveaux des joueurs (auteur dessous ; toucher -> Jouer
##    / Copier pour modifier), puis « Niveaux du jeu à copier pour les
##    modifier » (toucher = copie ouverte dans le créateur).
##  Onglets « Mes niveaux / Communauté » en haut à droite (les deux écrans
##  existent toujours : même script, community vrai / faux).
func _build() -> void:
	if _layer != null and is_instance_valid(_layer):
		_layer.queue_free()
	_layer = CanvasLayer.new()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Menu21.theme()
	_layer.add_child(root)
	add_child(_layer)
	_root = root
	Menu21.background(root)
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°57
	#   avant : « Menu21.screen(root, "Niveaux custom", »
	var ui := Menu21.screen(root, "Niveaux des joueurs", "Tes niveaux dessinés. Record, médaille et fantôme en mode Score." if not community
		else "Les meilleurs niveaux dessinés par les joueurs, et ceux du jeu à copier.")
	(ui.root as MarginContainer).set_anchors_preset(Control.PRESET_FULL_RECT)
	# onglets en haut à droite : l'onglet ouvert en jaune
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	(ui.header_right as Control).add_child(tabs)
	var group := ButtonGroup.new()
	for tab in [["Mes niveaux", false, "res://src/screens/MyLevelsScreen.tscn"],
			["Communauté", true, "res://src/screens/CommunityLevelsScreen.tscn"]]:
		var tb := Menu21.button(tab[0], "primary" if tab[1] == community else "", 200, 54, 20)
		tb.toggle_mode = true
		tb.button_group = group
		tb.button_pressed = tab[1] == community
		if tab[1] != community:
			var target: String = tab[2]
			tb.pressed.connect(func(): get_tree().change_scene_to_file(target))
		tabs.add_child(tb)
	# contenu qui défile
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	(ui.body as Control).add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	scroll.add_child(col)
	_col21 = col
	_list = GridContainer.new()
	(_list as GridContainer).columns = 4 if community else 3   # Mes niveaux : 3 grandes cartes par rangée
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_list as GridContainer).add_theme_constant_override("h_separation", 20)
	(_list as GridContainer).add_theme_constant_override("v_separation", 20)
	if community:
		col.add_child(Menu21.section_label("Les meilleurs niveaux des joueurs", 22))
	col.add_child(_list)
	_fill_list()
	Menu21.nav_bar(ui.footer_left, _go_back)
	if community:
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°69
		#   avant : « "Envoie tes meilleurs niveaux à l'équipe (bouton Partager) : les plus cool arrivent ici !" »
		var info := Menu21.hint_label("Envoie tes meilleurs niveaux à l'équipe (Partager) : les plus beaux arrivent ici !", 16)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.custom_minimum_size.x = 420
		(ui.footer_right as Control).add_child(info)
	else:
		var imp := Menu21.button("Ajouter un code reçu", "light", 0, 54, 19)
		imp.pressed.connect(_open_import)
		(ui.footer_right as Control).add_child(imp)
	if Settings.controls != Settings.TOUCH and _list.get_child_count() > 0:
		var first = _list.get_child(0)
		if first is Button:
			first.grab_focus.call_deferred()

	# Échelle : celle du jeu, réduite si l'écran est petit (téléphone 20:9)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	UiScaler.apply(_layer, clampf(minf(Settings.hud_scale(), minf(vp.x / 900.0, vp.y / 520.0)), 0.6, 2.0))


var _col21: VBoxContainer = null   # [MENUS 2.1] colonne qui défile (cartes + sections)


func _fill_list() -> void:
	for c in _list.get_children():
		c.queue_free()
	if _col21 != null:
		for c in _col21.get_children():
			if c != _list and not (c is Label and _col21.get_child(0) == c and community):
				c.queue_free()
	var levels := DrawnLevel.list_official() if community else DrawnLevel.list_levels()
	if not community:
		_list.add_child(_new_card21())   # « + Nouveau niveau » : toujours la 1re carte
	elif levels.is_empty():
		_list.add_child(Menu21.hint_label("Pas encore de niveau ici.", 18, false))
	for e in levels:
		# [PARTAGE v2 1.91] miniature « silhouette » du niveau (choix de
		# l'équipe) : sol et blocs en glace sur le ciel, prises, départ, arrivée
		var data: Dictionary = DrawnLevel.official_data(e.slug) if community else DrawnLevel.level_data(e.id)
		var th: Texture2D = DrawnLevel.thumbnail(data) if not data.is_empty() else null
		var path: String = DrawnLevel.race_path_of(e)
		# petite ligne : auteur / état (validé, à valider, glisse libre, défi)
		var sub := PackedStringArray()
		if str(e.get("author", "")) != "":
			sub.append("par " + str(e.author))   # [PARTAGE 1.47] niveau reçu ou de la communauté
		# [PARTAGE v2 1.91] copie d'un niveau d'un autre : auteur d'origine cité
		var origin: Dictionary = e.get("based_on", {})
		if not origin.is_empty() and str(origin.get("author", "")) != "":
			sub.append("d'après " + str(origin.author))
		# [RÈGLES 1.90] défi figures : meilleur score en points ; glisse libre : pas de record
		var kind := str(e.get("type", "course"))
		var badge := ""
		if kind == "tricks":
			sub.append("défi figures")
			var pts: int = RaceManager.get_best_score(path)
			if pts > 0:
				badge = "%d pts" % pts
		elif kind == "free":
			sub.append("glisse libre")
		else:
			if not community:
				sub.append("validé" if DrawnLevel.entry_validated(e) else "à valider")
			var best: float = RaceManager.get_best_time(path)
			if best >= 0.0:
				badge = RaceManager.format_time(best)
		var card := Menu21.card(th, str(e.name), "  ·  ".join(sub), 24 if not community else 22)
		card.custom_minimum_size = Vector2(250, 150) if not community else Vector2(190, 120)
		card.size_flags_vertical = Control.SIZE_FILL
		var medal: int = RaceManager.get_best_medal(path)
		if medal > 0 or badge != "":
			card.medal = medal if medal > 0 else -1
			card.badge_text = badge
		var entry: Dictionary = e
		card.pressed.connect(func(): _open_actions21(entry))
		_list.add_child(card)
	if community:
		_fill_game_levels()   # [COPIES DU JEU 1.92]


## [MENUS 2.1] Carte « + Nouveau niveau » (cadre jaune, gros +).
func _new_card21() -> Button:
	var b := Button.new()
	b.name = "NouveauNiveau"
	b.text = "+\nNouveau niveau"
	b.custom_minimum_size = Vector2(250, 150)
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_stylebox_override("normal", Menu21._flat(Color(Menu21.PANEL, 0.8), 18, 5, Menu21.YEL, 10, 10))
	b.add_theme_stylebox_override("hover", Menu21._flat(Color(Menu21.PANEL, 0.95), 18, 6, Menu21.YEL, 10, 10))
	b.add_theme_color_override("font_color", Menu21.YEL)
	b.add_theme_color_override("font_hover_color", Menu21.YEL)
	b.add_theme_color_override("font_focus_color", Menu21.YEL)
	b.pressed.connect(_on_new)
	return b


## [MENUS 2.1] Fenêtre d'actions d'une carte : Jouer (jaune) / Modifier /
## Partager / Supprimer (Mes niveaux), Jouer / Copier pour modifier
## (Communauté). Mêmes fonctions qu'avant (_on_play, _on_edit…).
func _open_actions21(entry: Dictionary) -> void:
	var col := _open_popup(str(entry.name))
	var id: String = str(entry.get("id", ""))
	var play := Menu21.button("▶  Jouer", "primary", 0, 62, 24)
	col.add_child(play)
	if community:
		var slug: String = str(entry.slug)
		play.pressed.connect(func(): _on_play_official(slug))
		# [PARTAGE v2 1.91] « Copier pour modifier » : une copie à toi dans
		# « Mes niveaux », ouverte dans le créateur (l'auteur reste cité)
		var cp := Menu21.button("Copier pour modifier", "light", 0, 54, 20)
		cp.tooltip_text = "Une copie de ce niveau dans « Mes niveaux », à modifier comme tu veux (l'auteur d'origine reste cité)."
		cp.pressed.connect(func(): _on_copy_official(slug))
		col.add_child(cp)
	else:
		play.pressed.connect(func(): _on_play(id))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		col.add_child(row)
		var ed := Menu21.button("Modifier", "light", 0, 54, 20)
		ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ed.pressed.connect(func(): _on_edit(id))
		row.add_child(ed)
		var sh := Menu21.button("Partager", "", 0, 54, 20)
		sh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sh.pressed.connect(func(): _open_share(entry))
		row.add_child(sh)
		var del := Menu21.button("Supprimer", "danger", 0, 50, 18)
		del.pressed.connect(func():
			_on_delete(id, del)
			if _confirm_id == "":   # supprimé (2e toucher) : on ferme
				_close_popup())
		col.add_child(del)
	col.add_child(_popup_msg)
	var close := Menu21.button("Fermer", "link", 0, 44, 18)
	close.pressed.connect(_close_popup)
	col.add_child(close)
	if Settings.controls != Settings.TOUCH:
		play.grab_focus.call_deferred()


## [COPIES DU JEU 1.92] Sous la Communauté : « Niveaux du jeu ». Choix de
## l'équipe : TOUS les niveaux du jeu se copient, même le Gruyère et L'Œuf.
## [MENUS 2.1] une carte par niveau (vignette du niveau) : la toucher met une
## copie dans « Mes niveaux » et l'ouvre dans le créateur (le niveau du jeu
## ne change jamais). On les joue depuis le menu Solo.
func _fill_game_levels() -> void:
	var games := DrawnLevel.list_game_levels()
	if games.is_empty():
		return
	var sep := Menu21.section_label("Niveaux du jeu à copier pour les modifier", 22)
	sep.name = "NiveauxDuJeu"
	_col21.add_child(sep)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	_col21.add_child(grid)
	for g in games:
		var scene: String = g.scene
		var th: Texture2D = Menu21.thumb(scene)
		if th == null:
			var data := DrawnLevel.game_level_data(g.slug)
			th = DrawnLevel.thumbnail(data) if not data.is_empty() else null
		var card := Menu21.card(th, str(g.name), "Copier pour modifier", 20)
		card.name = "Copier_" + str(g.slug)
		card.custom_minimum_size = Vector2(190, 110)
		card.size_flags_vertical = Control.SIZE_FILL
		card.tooltip_text = "Une copie de ce niveau du jeu dans « Mes niveaux », à modifier comme tu veux (le niveau du jeu ne change pas)."
		var slug: String = g.slug
		card.pressed.connect(func(): _on_copy_game(slug))
		grid.add_child(card)


## [COPIES DU JEU 1.92] copie d'un niveau du jeu, ouverte dans le créateur
func _on_copy_game(slug: String) -> void:
	var new_id := DrawnLevel.copy_game_level(slug)
	if new_id != "" and DrawnLevel.open_level(new_id):
		get_tree().change_scene_to_file(DrawnLevel.EDITOR_SCENE)


func _button(text: String, parent: Node, min_w: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 46)
	b.add_theme_font_size_override("font_size", 19)
	parent.add_child(b)
	return b


func _on_play(id: String) -> void:
	if not DrawnLevel.open_level(id):
		_fill_list()
		return
	DrawnLevel.return_scene = DrawnLevel.LIST_SCENE   # après l'arrivée : retour à la liste
	get_tree().change_scene_to_file(DrawnLevel.LEVEL_SCENE)


## [PARTAGE 1.47] niveau de la communauté : après l'arrivée, retour à cette liste
func _on_play_official(slug: String) -> void:
	if not DrawnLevel.open_official(slug):
		return
	DrawnLevel.return_scene = DrawnLevel.COMMUNITY_SCENE
	get_tree().change_scene_to_file(DrawnLevel.LEVEL_SCENE)


## [PARTAGE v2 1.91] copie d'un niveau de la Communauté, ouverte dans le créateur
func _on_copy_official(slug: String) -> void:
	var d := DrawnLevel.official_data(slug)
	if d.is_empty():
		return
	var new_id := DrawnLevel.copy_to_mine(d)
	if DrawnLevel.open_level(new_id):
		get_tree().change_scene_to_file(DrawnLevel.EDITOR_SCENE)


func _on_edit(id: String) -> void:
	if DrawnLevel.open_level(id):
		get_tree().change_scene_to_file(DrawnLevel.EDITOR_SCENE)


func _on_new() -> void:
	DrawnLevel.new_level(DrawnLevel.next_free_name())
	get_tree().change_scene_to_file(DrawnLevel.EDITOR_SCENE)


## Supprimer : 1er toucher = « Sûr ? », 2e toucher dans les 3 s = suppression
func _on_delete(id: String, b: Button) -> void:
	if _confirm_id != id:
		if is_instance_valid(_confirm_button):
			_confirm_button.text = "Supprimer"
		_confirm_id = id
		_confirm_time = CONFIRM_DELAY
		_confirm_button = b
		b.text = CONFIRM_TEXT
		return
	_confirm_id = ""
	DrawnLevel.delete_level(id)
	_fill_list()


func _go_back() -> void:
	# [MENUS 2.1] retour là d'où l'on vient : écran titre ou menu Solo
	var target: String = Menu21.custom_return
	if target == "" or not ResourceLoader.exists(target):
		target = "res://src/screens/LevelSelectionScreen.tscn"
	get_tree().change_scene_to_file(target)


# --- [PARTAGE 1.47] Fenêtres « Partager » et « Ajouter un code » ---------------------
var _root: Control                       # Control racine (porte le thème du jeu)
var _popup: Control                      # fenêtre ouverte (fond assombri + panneau)
var _popup_msg: Label                    # message en bas de la fenêtre


## Ouvre une fenêtre centrée (fond assombri qui bloque les touchers derrière).
## Renvoie la colonne où mettre le contenu.
func _open_popup(title_text: String) -> VBoxContainer:
	_close_popup()
	_popup = ColorRect.new()
	(_popup as ColorRect).color = Color(0, 0, 0, 0.45)
	_popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_popup)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_popup.add_child(center)
	var panel := PanelContainer.new()
	# [MENUS 2.1] même fenêtre que les autres menus (Menu21.dialog)
	panel.add_theme_stylebox_override("panel", Menu21._flat(Menu21.PANEL, 26, 3, Color(1, 1, 1, 0.75), 30, 24))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(560, 0)
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var t := Label.new()
	t.text = title_text
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", Menu21.FONT_BOLD)
	t.add_theme_font_size_override("font_size", 28)
	col.add_child(t)
	_popup_msg = Label.new()
	_popup_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_popup_msg.add_theme_font_size_override("font_size", 16)
	_popup_msg.add_theme_color_override("font_color", Color(0.75, 1.0, 0.75))
	return col


func _close_popup() -> void:
	if _popup != null and is_instance_valid(_popup):
		_popup.queue_free()
	_popup = null


func _label(parent: Node, text: String, size: int = 17) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE)
	parent.add_child(l)
	return l


## « Partager » : nom de créateur, code (avec ou sans fantôme), fichier
func _open_share(entry: Dictionary) -> void:
	var col := _open_popup("Partager « %s »" % entry.name)
	var own: bool = str(entry.get("author", "")) == ""
	var author_edit := LineEdit.new()
	if own:
		_label(col, "Ton nom de créateur (affiché avec ton niveau) :")
		author_edit.text = DrawnLevel.author_name()
		author_edit.placeholder_text = "prénom ou pseudo"
		author_edit.max_length = DrawnLevel.NAME_MAX
		author_edit.custom_minimum_size = Vector2(0, 44)
		author_edit.add_theme_font_size_override("font_size", 19)
		_light_text(author_edit)
		col.add_child(author_edit)
	else:
		_label(col, "Niveau de %s : il garde son auteur." % entry.author)
	var save_author := func():
		if own and author_edit.text.strip_edges() != "":
			DrawnLevel.set_author_name(author_edit.text)
	# [VALIDATION 1.81] un niveau à toi se partage une fois VALIDÉ (fini du
	# départ à l'arrivée avec « ✔ Valider » dans l'éditeur) : décision de l'équipe
	if own and not DrawnLevel.entry_validated(entry):
		_label(col, "Pour partager ce défi, fais-le d'abord avec « ✔ Valider » dans l'éditeur : tes points deviendront l'or du niveau." if str(entry.get("type", "course")) == "tricks"
			else "Pour partager ce niveau, finis-le d'abord avec « ✔ Valider » dans l'éditeur : ton temps deviendra l'or du niveau.")
		_button("Fermer", col, 0).pressed.connect(_close_popup)
		return
	# [MENUS 2.1] (maquette 23) une seule grosse action « Copier le code » ;
	# le fantôme devient un interrupteur (avant : 2 boutons presque pareils)
	var has_ghost := DrawnLevel.has_ghost(entry)
	var ghost := Menu21.switch_row("Avec mon fantôme", "Tes amis courent contre toi" if has_ghost
		else "Fais d'abord un temps en mode Score", has_ghost)
	ghost.disabled = not has_ghost
	col.add_child(ghost)
	var b1 := Menu21.big_button("Copier le code", "à coller dans un message", "primary", Vector2(0, 76), 24)
	b1.pressed.connect(func():
		save_author.call()
		var with_ghost: bool = ghost.button_pressed and has_ghost
		_copy_code(DrawnLevel.share_code(entry.id, with_ghost), with_ghost))
	col.add_child(b1)
	# fichier .pinpouin : PC (dossier) et navigateur (téléchargement) ; pas sur téléphone
	if not Settings.is_mobile_device:
		var b3 := Menu21.button("Télécharger le fichier" if Settings.is_web else "Exporter un fichier (.pinpouin)", "light", 0, 54, 19)
		b3.pressed.connect(func():
			save_author.call()
			var path := DrawnLevel.export_file(entry.id, str(entry.name))
			if path == "":
				_popup_msg.text = "Impossible d'écrire le fichier."
			elif Settings.is_web:
				_popup_msg.text = "Fichier téléchargé : " + path
			else:
				OS.shell_open(ProjectSettings.globalize_path(DrawnLevel.EXPORT_DIR))
				_popup_msg.text = "Fichier enregistré : " + ProjectSettings.globalize_path(path))
		col.add_child(b3)
	col.add_child(_popup_msg)
	var close := Menu21.button("Fermer", "", 0, 50, 18)
	close.pressed.connect(_close_popup)
	col.add_child(close)
	if Settings.controls != Settings.TOUCH:
		b1.grab_focus.call_deferred()


func _copy_code(code: String, with_ghost: bool) -> void:
	if code == "":
		_popup_msg.text = "Ce niveau n'est pas encore enregistré."
		return
	DisplayServer.clipboard_set(code)
	_popup_msg.text = "Code copié (%d Ko%s) ! Colle-le dans un message ; ton ami le colle dans « Ajouter un code »." % [
		maxi(1, code.length() / 1024), ", avec ton fantôme" if with_ghost else ""]


## « Ajouter un code » : coller le code d'un niveau reçu
## [MENUS 2.1] (maquette 24) : dès que le code est collé, on montre le niveau
## reconnu (nom, auteur, type) AVANT de l'ajouter ; « Ajouter » est le bouton
## principal (jaune), « Coller » à côté.
func _open_import() -> void:
	var col := _open_popup("Ajouter un niveau reçu")
	_label(col, "Colle le code reçu de ton ami (il commence par PINPOUIN-NIVEAU) :")
	var box := TextEdit.new()
	box.custom_minimum_size = Vector2(0, 110)
	box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_theme_font_size_override("font_size", 14)
	col.add_child(box)
	var preview := Label.new()
	preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview.add_theme_font_override("font", Menu21.FONT_BOLD)
	preview.add_theme_font_size_override("font_size", 18)
	preview.visible = false
	col.add_child(preview)
	var types := {"course": "course", "free": "glisse libre", "tricks": "défi figures"}
	var show_preview := func():
		var txt := box.text.strip_edges()
		if txt == "":
			preview.visible = false
			return
		var res := DrawnLevel.decode_code(txt)
		preview.visible = true
		if res.ok:
			var d: Dictionary = res.data
			var who := str(d.get("author", ""))
			var kind := str(d.get("rules", {}).get("type", "course")) if d.get("rules", {}) is Dictionary else "course"
			preview.text = "✔  « %s »%s  ·  %s" % [str(d.get("name", "Niveau reçu")), (" par " + who) if who != "" else "", types.get(kind, kind)]
			preview.add_theme_color_override("font_color", Color(0.67, 0.94, 0.7))
		else:
			preview.text = "✖  " + str(res.msg)
			preview.add_theme_color_override("font_color", Color(1, 0.7, 0.5))
	box.text_changed.connect(show_preview)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var paste := Menu21.button("Coller", "light", 160, 58, 20)
	paste.pressed.connect(func():
		box.text = DisplayServer.clipboard_get()
		show_preview.call())
	row.add_child(paste)
	var addb := Menu21.button("Ajouter", "primary", 140, 58, 22)
	addb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addb.pressed.connect(func():
		var res := DrawnLevel.decode_code(box.text)
		if not res.ok:
			_popup_msg.add_theme_color_override("font_color", Color(1, 0.7, 0.5))
			_popup_msg.text = res.msg
			return
		_popup_msg.add_theme_color_override("font_color", Color(0.75, 1.0, 0.75))
		_popup_msg.text = DrawnLevel.import_level(res.data)
		_fill_list())
	row.add_child(addb)
	col.add_child(_popup_msg)
	var close := Menu21.button("Fermer", "", 0, 50, 18)
	close.pressed.connect(_close_popup)
	col.add_child(close)


## Texte blanc sur fond sombre pour les champs de saisie (le thème du jeu met
## un texte foncé, illisible sur le fond des fenêtres)
func _light_text(c: Control) -> void:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.08, 0.16)
	st.border_color = Color(1, 1, 1, 0.5)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.content_margin_left = 8
	st.content_margin_right = 8
	c.add_theme_stylebox_override("normal", st)
	c.add_theme_stylebox_override("focus", st)
	c.add_theme_color_override("font_color", Color.WHITE)
	c.add_theme_color_override("caret_color", Color.WHITE)
	c.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.45))
