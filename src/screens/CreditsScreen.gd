extends Control
# =============================================================================
#  CreditsScreen.gd — [MENUS 2.1] écran des crédits (nouveau)
# -----------------------------------------------------------------------------
#  Demande de l'équipe (avant / après des menus) : un écran Crédits, avec
#  « Lorem, Léo, Virgile et Manu » comme nom de la team qui a créé le jeu.
#  Rôles de chacun : donnés par la team le 08/12 (CREDITS ci-dessous, une
#  ligne = [rubrique, noms]).
#  Les deux musiques viennent de FesliyanStudios.com, qui demande de créditer
#  leurs auteurs (« 8 Bit Surf » : David Renda ; « A Bit Of Hope » : David
#  Fesliyan, noms lus dans les fichiers de assets/musics) : les lignes sont là.
#  Ouvert par le lien « Crédits » de l'écran titre ; Retour / Échap y ramène.
# =============================================================================

const TEAM := "Lorem   ·   Léo   ·   Virgile   ·   Manu"
## [rubrique, qui] — rôles donnés par la team le 08/12
const CREDITS := [
	["Développement", "Léo · Virgile · Manu"],
	["Dessins et animations", "Lorem"],
	["Sons et voix", "Léo"],
	["Niveaux", "Léo · Manu"],
	["Tests", "Lorem · Léo · Virgile · Manu"],
	["Idée et direction", "Lorem · Léo · Virgile · Manu"],
]
const OTHER_LINES := [
	"Musique « 8 Bit Surf » de David Renda — FesliyanStudios.com",
	"Musique « A Bit Of Hope » de David Fesliyan — FesliyanStudios.com",
	"Moteur : Godot Engine (licence MIT)  ·  Police DejaVu (licence libre)",
	"Code écrit avec l'aide de Claude (Anthropic)",
]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Menu21.background(self)
	var ui := Menu21.screen(self, "Crédits")
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(ui.body as Control).add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(760, 0)
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	# logo (partie dessinée de l'image du titre, comme sur l'écran titre)
	var logo := TextureRect.new()
	var at := AtlasTexture.new()
	at.atlas = load("res://sprites/screens/Title_Pinpouin.png")
	at.region = Rect2(4, 87, 244, 86)
	logo.texture = at
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(0, 110)
	col.add_child(logo)
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°68
	#   avant : « "Un jeu créé par la team" »
	var by := Menu21.hint_label("Un jeu de l'équipe", 18)
	by.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(by)
	var team := Label.new()
	team.text = TEAM
	team.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	team.add_theme_font_override("font", Menu21.FONT_BOLD)
	team.add_theme_font_size_override("font_size", 32)
	col.add_child(team)
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	col.add_child(gap)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 14)
	col.add_child(grid)
	for c in CREDITS:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		cell.add_child(Menu21.section_label(c[0], 18))
		cell.add_child(Menu21.hint_label(c[1], 16))
		grid.add_child(cell)
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 8
	col.add_child(gap2)
	for line in OTHER_LINES:
		var l := Menu21.hint_label(line, 16)
		l.add_theme_color_override("font_color", Color.WHITE if line.begins_with("Musique") else Menu21.MUTE)
		col.add_child(l)
	var back := Menu21.nav_bar(ui.footer_left, _go_back, false)
	if Settings.controls != Settings.TOUCH:
		back.grab_focus.call_deferred()


func _unhandled_input(_event: InputEvent) -> void:
	if Input.is_action_just_pressed("ui_cancel"):
		_go_back()


func _go_back() -> void:
	get_tree().change_scene_to_file("res://src/screens/MainScreen.tscn")
