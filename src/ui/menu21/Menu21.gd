class_name Menu21
extends RefCounted
# =============================================================================
#  Menu21.gd — [MENUS 2.1] boîte à outils commune des nouveaux menus
# -----------------------------------------------------------------------------
#  Origine : revue des menus « comme un vrai UX designer » (tableau blanc de
#  l'équipe), puis 31 images AVANT / APRÈS validées par l'équipe. Pour que
#  TOUS les écrans se ressemblent (titre, solo, niveaux, options, multi,
#  niveaux custom, créateur, menus en jeu), ils sont construits avec les
#  mêmes briques, rangées ici :
#    theme()           thème Godot commun (boutons « pilule », panneaux bleu
#                      nuit, grands interrupteurs, curseurs, champs de texte)
#    background()      fond flou d'un niveau + voile bleu nuit
#    screen()          squelette d'un écran : titre en haut, contenu, barre du bas
#    header()          grand titre + sous-titre
#    mode_toggle()     bascule CHILL / SCORE (en haut à droite)
#    nav_bar()         « ◀ Retour » + roue des Options, en bas à gauche
#    card()            une carte de niveau (voir LevelCard.gd)
#    big_button()      gros bouton à 1 ou 2 lignes (titre, hub)
#    switch_row()      réglage on / off : nom + phrase d'explication + interrupteur
#    slider_row()      réglage à curseur avec sa valeur en %
#    segmented()       choix « en boutons » (remplace les listes déroulantes)
#    dialog()          fenêtre de confirmation (fond assombri + panneau)
#    keycap()          touche de clavier dessinée (aide au départ)
#    medal_disc()      pastille ronde de médaille
#    result_card()     carte de fin de course (médaille, gros chiffre, boutons)
#  Couleurs : celles des maquettes (bleu nuit, bleu clair des anciens boutons,
#  jaune « Pinpouin » pour l'action principale et le focus).
#  Aucune image n'est nécessaire : tout est dessiné par le code, sauf les
#  vignettes des niveaux (sprites/ui/vignettes/, provisoires : captures du
#  jeu, à remplacer par les dessins de Lorem).
# =============================================================================

# --- Couleurs (mêmes valeurs que les maquettes) ------------------------------
const NAVY := Color(0.118, 0.165, 0.267)        # fond des écrans
const PANEL := Color(0.169, 0.227, 0.349)       # panneaux, boutons secondaires
const PANEL_DARK := Color(0.063, 0.086, 0.157)  # creux (champs, pistes)
const BTN := Color(0.4, 0.706, 0.824)           # bleu clair des anciens boutons
const YEL := Color(1.0, 0.847, 0.29)            # action principale + focus
const INK := Color(0.09, 0.098, 0.184)          # texte sur fond clair
const MUTE := Color(0.69, 0.769, 0.871)         # texte secondaire
const ORANGE := Color(0.941, 0.604, 0.227)      # difficulté
const RED := Color(0.86, 0.33, 0.28)            # bouton « danger »
## Couleurs des médailles : [aucune, bronze, argent, or]
const MEDAL_COLORS := [Color(0.35, 0.4, 0.52), Color(0.8, 0.5, 0.2), Color(0.8, 0.84, 0.9), Color(1.0, 0.78, 0.16)]

const FONT := preload("res://assets/font/DejaVuSans.ttf")
const FONT_BOLD := preload("res://assets/font/DejaVuSans-Bold.ttf")   # [MENUS 2.1] ajoutée (même famille, licence libre)
const THUMB_DIR := "res://sprites/ui/vignettes/"
const MENU_BG := "res://sprites/ui/vignettes/fond_menu.png"

## Écran où revient la roue des Options (et « Retour » des Options) : le
## dernier écran de menu qui l'a ouverte.
static var options_return := "res://src/screens/MainScreen.tscn"
## Page ouverte du menu Solo ("hub", "niveaux", "libre") : gardée tant que le
## jeu tourne, pour revenir sur la bonne grille après une course. L'écran
## titre la remet sur "hub" (bouton SOLO).
static var solo_page := "hub"
## Écran où revient « Retour » des Niveaux custom (« Mes niveaux » /
## Communauté) : l'écran titre (bouton CRÉER DES NIVEAUX) ou le menu Solo
## (carte « Niveaux custom »).
static var custom_return := "res://src/screens/LevelSelectionScreen.tscn"


# =============================================================================
#  Thème commun
# =============================================================================
static var _theme: Theme = null
## [TACTILE 2.7] curseurs en taille « pouce » (mode tactile) ou normale.
static var _touch_sliders := false
## [TACTILE 2.7] rond du curseur (px) : normal / tactile.
const SLIDER_GRABBER := 30
const SLIDER_GRABBER_TOUCH := 48
## [TACTILE 2.7] demi-épaisseur de la barre (px) : 6 -> barre de 12 ; 9 -> 18.
const SLIDER_HALF_BAR := 6
const SLIDER_HALF_BAR_TOUCH := 9

## Le thème des menus 2.1 (créé une seule fois). Variantes de bouton :
##   « PrimaryButton » (jaune, l'action principale de l'écran),
##   « LightButton »   (bleu clair), « DangerButton » (rouge),
##   « LinkButton21 »  (texte seul, liens discrets « Crédits », « Plus tard »).
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 18
	# --- boutons : « pilules » bleu nuit cerclées de blanc
	_button_styles(t, "Button", PANEL, Color.WHITE, Color(1, 1, 1, 0.85))
	t.set_font("font", "Button", FONT_BOLD)
	t.set_font_size("font_size", "Button", 19)
	for v in [["PrimaryButton", YEL, INK, Color(1, 1, 1, 0.9)], ["LightButton", BTN, INK, Color(1, 1, 1, 0.85)],
			["DangerButton", RED, Color.WHITE, Color(1, 1, 1, 0.85)]]:
		t.set_type_variation(v[0], "Button")
		_button_styles(t, v[0], v[1], v[2], v[3])
	t.set_type_variation("LinkButton21", "Button")
	for st in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		t.set_stylebox(st, "LinkButton21", _flat(Color(0, 0, 0, 0), 12, 0, Color.TRANSPARENT, 10, 6))
	t.set_stylebox("focus", "LinkButton21", _focus_box(12))
	t.set_color("font_color", "LinkButton21", MUTE)
	t.set_color("font_hover_color", "LinkButton21", Color.WHITE)
	t.set_color("font_focus_color", "LinkButton21", Color.WHITE)
	t.set_color("font_pressed_color", "LinkButton21", YEL)
	t.set_font("font", "LinkButton21", FONT)
	# --- OptionButton (listes déroulantes encore utilisées) : comme un bouton
	_button_styles(t, "OptionButton", PANEL, Color.WHITE, Color(1, 1, 1, 0.85))
	t.set_font("font", "OptionButton", FONT_BOLD)
	# menu qui s'ouvre : fond bleu nuit, texte blanc
	t.set_stylebox("panel", "PopupMenu", _flat(PANEL_DARK, 14, 2, Color(1, 1, 1, 0.6), 8, 8))
	t.set_stylebox("hover", "PopupMenu", _flat(Color(1, 1, 1, 0.12), 10, 0, Color.TRANSPARENT, 6, 4))
	t.set_color("font_color", "PopupMenu", Color.WHITE)
	t.set_color("font_hover_color", "PopupMenu", YEL)
	t.set_font_size("font_size", "PopupMenu", 18)
	# --- panneaux
	t.set_stylebox("panel", "PanelContainer", _flat(Color(PANEL, 0.94), 24, 2, Color(1, 1, 1, 0.3), 22, 18))
	t.set_stylebox("panel", "Panel", _flat(Color(PANEL, 0.94), 24, 2, Color(1, 1, 1, 0.3), 0, 0))
	# --- textes
	t.set_color("font_color", "Label", Color.WHITE)
	# --- interrupteurs (CheckButton) : grand bouton glissant 64 × 36
	t.set_icon("checked", "CheckButton", _switch_icon(true, false))
	t.set_icon("unchecked", "CheckButton", _switch_icon(false, false))
	t.set_icon("checked_disabled", "CheckButton", _switch_icon(true, true))
	t.set_icon("unchecked_disabled", "CheckButton", _switch_icon(false, true))
	for st in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		t.set_stylebox(st, "CheckButton", _flat(Color(0, 0, 0, 0), 14, 0, Color.TRANSPARENT, 10, 8))
	t.set_stylebox("hover", "CheckButton", _flat(Color(1, 1, 1, 0.06), 14, 0, Color.TRANSPARENT, 10, 8))
	t.set_stylebox("focus", "CheckButton", _focus_box(14))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "CheckButton", Color.WHITE)
	t.set_font("font", "CheckButton", FONT_BOLD)
	t.set_font_size("font_size", "CheckButton", 19)
	# --- curseurs : piste sombre, partie remplie bleu clair, gros bouton blanc
	t.set_stylebox("slider", "HSlider", _flat(PANEL_DARK, 6, 0, Color.TRANSPARENT, 0, 6))
	t.set_stylebox("grabber_area", "HSlider", _flat(BTN, 6, 0, Color.TRANSPARENT, 0, 6))
	t.set_stylebox("grabber_area_highlight", "HSlider", _flat(YEL, 6, 0, Color.TRANSPARENT, 0, 6))
	t.set_icon("grabber", "HSlider", _circle_icon(30, Color.WHITE, Color(0, 0, 0, 0)))
	t.set_icon("grabber_highlight", "HSlider", _circle_icon(30, Color.WHITE, YEL))
	t.set_icon("grabber_disabled", "HSlider", _circle_icon(30, Color(1, 1, 1, 0.4), Color(0, 0, 0, 0)))
	# [TACTILE 2.7] en mode tactile, curseurs plus gros (voir set_touch_sliders)
	_slider_sizes(t, _touch_sliders)
	t.set_stylebox("focus", "HSlider", _focus_box(10))
	# --- champs de texte : creux sombre, texte blanc
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, _flat(PANEL_DARK, 16, 2, Color(1, 1, 1, 0.55), 14, 8))
		t.set_stylebox("focus", type, _flat(PANEL_DARK, 16, 3, YEL, 14, 8))
		t.set_stylebox("read_only", type, _flat(Color(PANEL_DARK, 0.6), 16, 2, Color(1, 1, 1, 0.3), 14, 8))
		t.set_color("font_color", type, Color.WHITE)
		t.set_color("caret_color", type, YEL)
		t.set_color("font_placeholder_color", type, Color(1, 1, 1, 0.45))
		t.set_color("selection_color", type, Color(YEL, 0.35))
	t.set_font_size("font_size", "LineEdit", 20)
	# --- barres de défilement fines
	for type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", type, _flat(Color(0, 0, 0, 0.15), 6, 0, Color.TRANSPARENT, 4, 4))
		t.set_stylebox("grabber", type, _flat(Color(1, 1, 1, 0.45), 6, 0, Color.TRANSPARENT, 4, 4))
		t.set_stylebox("grabber_highlight", type, _flat(Color(1, 1, 1, 0.7), 6, 0, Color.TRANSPARENT, 4, 4))
		t.set_stylebox("grabber_pressed", type, _flat(YEL, 6, 0, Color.TRANSPARENT, 4, 4))
	# --- bulles d'aide
	t.set_stylebox("panel", "TooltipPanel", _flat(PANEL_DARK, 10, 2, Color(1, 1, 1, 0.5), 10, 6))
	t.set_color("font_color", "TooltipLabel", Color.WHITE)
	_theme = t
	return t


## Les 6 styles d'un type de bouton : fond `bg`, texte `fg`, contour `edge`.
static func _button_styles(t: Theme, type: String, bg: Color, fg: Color, edge: Color) -> void:
	t.set_stylebox("normal", type, _flat(bg, 26, 2, edge, 22, 10))
	t.set_stylebox("hover", type, _flat(bg.lightened(0.12), 26, 3, Color.WHITE, 22, 10))
	t.set_stylebox("pressed", type, _flat(bg.darkened(0.15), 26, 3, YEL, 22, 10))
	t.set_stylebox("hover_pressed", type, _flat(bg.darkened(0.1), 26, 3, YEL, 22, 10))
	t.set_stylebox("disabled", type, _flat(Color(bg, 0.45), 26, 2, Color(edge, 0.3), 22, 10))
	t.set_stylebox("focus", type, _focus_box(26))
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, type, fg)
	t.set_color("font_disabled_color", type, Color(fg, 0.5))
	t.set_color("icon_normal_color", type, fg)
	t.set_color("icon_hover_color", type, fg)
	t.set_color("icon_focus_color", type, fg)
	t.set_color("icon_pressed_color", type, fg)


## Cadre jaune du focus (dessiné PAR-DESSUS le bouton : centre vide).
static func _focus_box(r: int) -> StyleBoxFlat:
	var s := _flat(Color(0, 0, 0, 0), r, 4, YEL, 0, 0)
	s.draw_center = false
	s.expand_margin_left = 3
	s.expand_margin_right = 3
	s.expand_margin_top = 3
	s.expand_margin_bottom = 3
	return s


## StyleBoxFlat arrondi : fond, rayon, épaisseur et couleur du contour, marges intérieures.
static func _flat(bg: Color, radius: int, border: int, border_color: Color, mx: float, my: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_color
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	s.anti_aliasing = true
	s.corner_detail = 10
	return s


## Image d'un interrupteur 64 × 36 (allumé : bleu clair, bouton à droite).
static func _switch_icon(on: bool, off_dim: bool) -> Texture2D:
	var w := 64
	var h := 36
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var track := BTN if on else Color(0.2, 0.25, 0.36)
	var edge := Color(1, 1, 1, 0.85)
	var knob := Color.WHITE
	if off_dim:
		track = Color(track, 0.4)
		edge = Color(edge, 0.35)
		knob = Color(1, 1, 1, 0.45)
	var r := h * 0.5
	var kx := (w - r) if on else r
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			# distance à la « pilule » (segment de r à w-r, rayon r)
			var cx := clampf(p.x, r, w - r)
			var d := p.distance_to(Vector2(cx, r))
			var c := Color(0, 0, 0, 0)
			if d <= r - 2.0:
				c = track
			elif d <= r:
				c = edge
			var dk := p.distance_to(Vector2(kx, r))
			if dk <= r - 5.0:
				c = knob
			if c.a > 0.0:
				# bord adouci (anticrénelage simple)
				var aa := clampf(r - d + 0.5, 0.0, 1.0)
				c.a *= aa
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


## Disque plein de diamètre `d` (bouton des curseurs), contour `ring`.
static func _circle_icon(d: int, fill: Color, ring: Color) -> Texture2D:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r := d * 0.5
	for y in d:
		for x in d:
			var dist := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(r, r))
			if dist <= r:
				var c := ring if dist > r - 4.0 and ring.a > 0.0 else fill
				c.a *= clampf(r - dist + 0.5, 0.0, 1.0)
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


# =============================================================================
#  Squelette d'écran
# =============================================================================

## Fond d'un menu : image floue d'un niveau (couvre tout l'écran) + voile
## bleu nuit à 62 %. Ajouté en PREMIER enfant de `parent`.
static func background(parent: Control, tex_path: String = MENU_BG) -> Control:
	var holder := Control.new()
	holder.name = "Fond21"
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := TextureRect.new()
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.texture = load(tex_path) if ResourceLoader.exists(tex_path) else null
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(tr)
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(NAVY, 0.62)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(veil)
	parent.add_child(holder)
	parent.move_child(holder, 0)
	return holder


## Squelette d'un écran 2.1, ajouté à `parent` (la scène) :
##   [ titre + sous-titre ............................ (coin haut droit) ]
##   [ contenu (prend toute la place)                                    ]
##   [ ◀ Retour  ⚙ ............................... (coin bas droit)      ]
## Renvoie un dictionnaire : root (MarginContainer plein écran, porte le
## thème), header_left, header_right, body, footer_left, footer_right.
## Le root est un Container : Settings.menu_scale() le mesure, donc l'écran
## n'est jamais agrandi au point de déborder (téléphones).
static func screen(parent: Control, title_text: String, sub_text: String = "") -> Dictionary:
	var root := MarginContainer.new()
	root.name = "Menu21"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = theme()
	for side in ["left", "right"]:
		root.add_theme_constant_override("margin_" + side, 40)
	root.add_theme_constant_override("margin_top", 22)
	root.add_theme_constant_override("margin_bottom", 16)
	parent.add_child(root)
	var col := VBoxContainer.new()
	col.name = "Colonne"
	col.add_theme_constant_override("separation", 18)
	root.add_child(col)
	var head := HBoxContainer.new()
	head.name = "Haut"
	head.add_theme_constant_override("separation", 20)
	col.add_child(head)
	var hl := VBoxContainer.new()
	hl.name = "Titre"
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hl.add_theme_constant_override("separation", 0)
	head.add_child(hl)
	header(hl, title_text, sub_text)
	var hr := HBoxContainer.new()
	hr.name = "HautDroite"
	hr.alignment = BoxContainer.ALIGNMENT_END
	head.add_child(hr)
	var body := VBoxContainer.new()
	body.name = "Contenu"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	col.add_child(body)
	var foot := HBoxContainer.new()
	foot.name = "Bas"
	foot.add_theme_constant_override("separation", 14)
	col.add_child(foot)
	var fl := HBoxContainer.new()
	fl.name = "BasGauche"
	fl.add_theme_constant_override("separation", 12)
	foot.add_child(fl)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(spacer)
	var fr := HBoxContainer.new()
	fr.name = "BasDroite"
	fr.alignment = BoxContainer.ALIGNMENT_END
	fr.add_theme_constant_override("separation", 14)
	foot.add_child(fr)
	return {"root": root, "header_left": hl, "header_right": hr, "body": body,
		"footer_left": fl, "footer_right": fr, "title": hl.get_child(0)}


## Grand titre (gras, MAJUSCULES) + sous-titre gris-bleu.
static func header(parent: Control, title_text: String, sub_text: String = "") -> void:
	var t := Label.new()
	t.name = "GrandTitre"
	t.text = title_text.to_upper()
	t.add_theme_font_override("font", FONT_BOLD)
	t.add_theme_font_size_override("font_size", 42)
	t.add_theme_color_override("font_color", Color.WHITE)
	t.add_theme_color_override("font_outline_color", Color(0.04, 0.055, 0.11))
	t.add_theme_constant_override("outline_size", 6)
	parent.add_child(t)
	var s := Label.new()
	s.name = "SousTitre"
	s.text = sub_text
	s.visible = sub_text != ""
	s.add_theme_font_size_override("font_size", 19)
	s.add_theme_color_override("font_color", MUTE)
	parent.add_child(s)


## Change le titre / sous-titre d'un écran construit avec screen().
static func set_header(ui: Dictionary, title_text: String, sub_text: String = "") -> void:
	var hl: Control = ui.header_left
	(hl.get_node("GrandTitre") as Label).text = title_text.to_upper()
	var s: Label = hl.get_node("SousTitre")
	s.text = sub_text
	s.visible = sub_text != ""


## Bascule CHILL / SCORE (deux gros boutons dans une pilule sombre). Le mode
## choisi est jaune. `on_change` reçoit le nouveau mode (Settings.MODE_*).
## Le choix est mémorisé dans Settings.game_mode, comme avant.
## `save` : faux dans le salon multijoueur (le mode choisi pour la partie ne
## change pas celui du Solo).
static func mode_toggle(on_change: Callable = Callable(), current: int = -1, save: bool = true) -> PanelContainer:
	var holder := PanelContainer.new()
	holder.name = "ChillScore"
	holder.add_theme_stylebox_override("panel", _flat(PANEL_DARK, 34, 2, Color(1, 1, 1, 0.8), 5, 5))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	holder.add_child(row)
	var group := ButtonGroup.new()
	var cur: int = Settings.game_mode if current < 0 else current
	var buttons := []
	for m in [[Settings.MODE_CHILL, "CHILL", "balade, sans chrono"], [Settings.MODE_SCORE, "SCORE", "chrono et médailles"]]:
		var b := Button.new()
		b.name = "Mode" + str(m[1]).capitalize()
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = cur == m[0]
		b.custom_minimum_size = Vector2(160, 54)
		b.text = "%s\n%s" % [m[1], m[2]]
		b.add_theme_font_size_override("font_size", 15)
		# éteint : transparent, texte blanc ; allumé : jaune, texte encre
		b.add_theme_stylebox_override("normal", _flat(Color(0, 0, 0, 0), 28, 0, Color.TRANSPARENT, 14, 4))
		b.add_theme_stylebox_override("hover", _flat(Color(1, 1, 1, 0.1), 28, 0, Color.TRANSPARENT, 14, 4))
		b.add_theme_stylebox_override("pressed", _flat(YEL, 28, 0, Color.TRANSPARENT, 14, 4))
		b.add_theme_stylebox_override("hover_pressed", _flat(YEL.lightened(0.1), 28, 0, Color.TRANSPARENT, 14, 4))
		for c in ["font_color", "font_hover_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color.WHITE)
		b.add_theme_color_override("font_pressed_color", INK)
		b.add_theme_color_override("font_hover_pressed_color", INK)
		var mode: int = m[0]
		b.pressed.connect(func():
			if save and Settings.game_mode != mode:
				Settings.set_option("game_mode", mode)
			for other in buttons:
				(other as Button).add_theme_color_override("font_focus_color", INK if other.button_pressed else Color.WHITE)
			if on_change.is_valid():
				on_change.call(mode))
		b.add_theme_color_override("font_focus_color", INK if b.button_pressed else Color.WHITE)
		buttons.append(b)
		row.add_child(b)
	return holder


## « ◀ Retour » (+ roue des Options si `gear`), en bas à gauche : la place du
## pouce gauche sur téléphone. Sous les boutons, une petite aide rappelle
## qu'Échap, B (manette) et le retour Android font la même chose.
static func nav_bar(footer_left: Control, back: Callable, gear: bool = true, back_text: String = "Retour") -> Button:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	footer_left.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var b := Button.new()
	b.name = "Retour"
	b.text = "◀  " + back_text
	b.custom_minimum_size = Vector2(150, 54)
	b.add_theme_font_size_override("font_size", 21)
	b.pressed.connect(back)
	row.add_child(b)
	if gear:
		var g := Button.new()
		g.name = "Roue"
		g.text = "⚙"
		g.tooltip_text = "Options"
		g.custom_minimum_size = Vector2(54, 54)
		g.add_theme_font_size_override("font_size", 28)
		g.add_theme_color_override("font_color", Color(0.55, 0.8, 1.0))
		g.add_theme_color_override("font_hover_color", Color(0.7, 0.9, 1.0))
		g.add_theme_color_override("font_focus_color", Color(0.7, 0.9, 1.0))
		g.pressed.connect(func():
			var tree := g.get_tree()
			options_return = tree.current_scene.scene_file_path
			tree.change_scene_to_file("res://src/screens/OptionsScreen.tscn"))
		row.add_child(g)
	var hint := Label.new()
	hint.text = "Échap / B / retour Android" if not Settings.is_mobile_device else ""
	hint.visible = hint.text != ""
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(MUTE, 0.8))
	box.add_child(hint)
	return b


## Gros bouton à une ou deux lignes (titre en gras + petite ligne). `kind` :
## "" (bleu nuit), "primary" (jaune), "light" (bleu clair), "danger" (rouge).
static func big_button(title_text: String, sub_text: String = "", kind: String = "", min_size: Vector2 = Vector2(0, 64), font_size: int = 26) -> Button:
	var b := Button.new()
	b.text = title_text if sub_text == "" else "%s\n%s" % [title_text, sub_text]
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font_size)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	match kind:
		"primary": b.theme_type_variation = "PrimaryButton"
		"light": b.theme_type_variation = "LightButton"
		"danger": b.theme_type_variation = "DangerButton"
		"link": b.theme_type_variation = "LinkButton21"
	return b


## Petit bouton (raccourci de big_button, taille de texte normale).
static func button(text: String, kind: String = "", min_w: float = 0.0, h: float = 50.0, font_size: int = 19) -> Button:
	return big_button(text, "", kind, Vector2(min_w, h), font_size)


## Carte de niveau (voir LevelCard.gd). `thumb_name` : nom d'une vignette de
## sprites/ui/vignettes/ (ex. "LevelGruyere") ou une Texture2D.
static func card(thumb_name, title_text: String, sub_text: String = "", title_size: int = 26) -> LevelCard:
	var c := LevelCard.new()
	if thumb_name is Texture2D:
		c.thumb = thumb_name
	elif str(thumb_name) != "":
		c.thumb = thumb(str(thumb_name))
		# [VIGNETTES 2.17] gros plan qui défile au survol, si le plan existe ;
		# [DÉMO 2.19] vidéo de la vraie course en priorité
		var key := str(thumb_name)
		key = key.get_file().get_basename() if key.contains("/") else key
		key = key.trim_suffix("_large")   # grande carte « Sans fin » : même démo
		if LevelCard.has_demo(key):
			c.plan_key = key
	c.title_text = title_text
	c.sub_text = sub_text
	c.title_size = title_size
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


## Vignette d'un niveau du jeu (nom de scène sans extension, ou chemin
## complet d'une scène). null si l'image n'existe pas.
static func thumb(level: String) -> Texture2D:
	var key := level.get_file().get_basename() if level.contains("/") else level
	# [VIGNETTES 2.19] retour aux vignettes RÉALISTES (captures du jeu, avec le
	# fond) : demande de l'équipe (13/12). Les plans « profil complet » des
	# 2.17-2.18 restent dans sprites/ui/vignettes/plans/ (non utilisés).
	var p := THUMB_DIR + key + ".png"
	if ResourceLoader.exists(p):
		return load(p)
	return null


## Pilule (petit panneau arrondi) d'une couleur, pour les pastilles des cartes.
static func pill(color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _flat(color, 16, 0, Color.TRANSPARENT, 10, 3))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER   # jamais étirée en hauteur dans une rangée
	return p


## Points de difficulté (1 à 3 points orange sur 3) dans une pilule sombre.
static func difficulty_dots(n: int) -> PanelContainer:
	var p := pill(Color(PANEL_DARK, 0.92))
	var dots := Control.new()
	dots.custom_minimum_size = Vector2(54, 18)
	dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dots.draw.connect(func():
		for i in 3:
			dots.draw_circle(Vector2(9 + i * 18, 9), 6.5, ORANGE if i < n else Color(0.28, 0.33, 0.45)))
	p.add_child(dots)
	return p


## Pastille ronde de médaille (0 = gris : pas encore de médaille).
static func medal_disc(m: int, d: float = 22.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(d, d)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var r := d * 0.5
		c.draw_circle(Vector2(r, r), r, Color.WHITE)
		c.draw_circle(Vector2(r, r), r - 2.0, MEDAL_COLORS[clampi(m, 0, 3)])
		if m > 0:   # petit reflet, comme une vraie médaille
			c.draw_circle(Vector2(r * 0.7, r * 0.7), r * 0.22, Color(1, 1, 1, 0.45)))
	return c


# =============================================================================
#  Réglages (Options, créateur)
# =============================================================================

## Ligne de réglage on / off : nom en gras, phrase d'explication en dessous,
## grand interrupteur à droite. Toute la ligne se clique. Renvoie le
## CheckButton (signal `toggled`).
static func switch_row(title_text: String, hint: String, value: bool, on_toggle: Callable = Callable()) -> CheckButton:
	var c := CheckButton.new()
	c.text = title_text if hint == "" else "%s\n%s" % [title_text, hint]
	c.button_pressed = value
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.custom_minimum_size = Vector2(0, 58)
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if on_toggle.is_valid():
		c.toggled.connect(on_toggle)
	return c


## Met en forme un CheckButton existant comme une ligne de réglage : nom en
## gras (le texte du bouton) + une phrase d'explication en gris juste
## dessous (`hint`, sinon la 1re phrase de son ancienne bulle d'aide).
## L'explication est un Label frère placé juste après le bouton ; le toucher
## bascule aussi l'interrupteur. Utilisé par les Options pour transformer les
## anciens interrupteurs sans les recréer (mêmes nœuds, mêmes signaux).
static func restyle_switch(c: CheckButton, hint: String = "") -> void:
	if c.has_meta("restyled21"):
		return
	c.set_meta("restyled21", true)
	if hint == "":
		var tip := c.tooltip_text.strip_edges().replace("\n", " ")
		var dot := tip.find(". ")
		hint = tip.substr(0, dot + 1) if dot > 0 else tip
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.custom_minimum_size = Vector2(0, 46)
	c.remove_theme_font_size_override("font_size")
	for col in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		c.remove_theme_color_override(col)
	if hint == "":
		return
	var l := hint_label(hint, 15)
	l.name = str(c.name) + "_Explication"
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.add_theme_constant_override("line_spacing", 0)
	# petit retrait pour s'aligner sous le texte du bouton
	var holder := MarginContainer.new()
	holder.name = str(c.name) + "_Aide"
	holder.add_theme_constant_override("margin_left", 10)
	holder.add_theme_constant_override("margin_right", 90)
	holder.add_theme_constant_override("margin_top", -10)
	holder.add_child(l)
	l.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not c.disabled:
			c.button_pressed = not c.button_pressed)
	holder.visible = c.visible
	c.visibility_changed.connect(func(): holder.visible = c.visible)
	var parent := c.get_parent()
	if parent != null:
		parent.add_child(holder)
		parent.move_child(holder, c.get_index() + 1)


## Choix « en boutons » : une rangée de boutons à bascule (un seul allumé, en
## jaune). Remplace les listes déroulantes : tout se voit d'un coup, et un
## doigt touche plus facilement un bouton qu'une liste.
static func segmented(options: Array, selected: int, on_select: Callable, min_w: float = 0.0) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	var group := ButtonGroup.new()
	for i in options.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.text = str(options[i])
		b.button_pressed = i == selected
		b.custom_minimum_size = Vector2(min_w, 46)
		b.add_theme_font_size_override("font_size", 17)
		b.add_theme_stylebox_override("pressed", _flat(YEL, 26, 2, Color.WHITE, 18, 8))
		b.add_theme_stylebox_override("hover_pressed", _flat(YEL.lightened(0.08), 26, 3, Color.WHITE, 18, 8))
		b.add_theme_color_override("font_pressed_color", INK)
		b.add_theme_color_override("font_hover_pressed_color", INK)
		var index := i
		b.pressed.connect(func(): on_select.call(index))
		flow.add_child(b)
	return flow


## Remplace une liste déroulante (OptionButton) existante par des boutons
## segmented(), juste à côté. La liste est gardée (masquée) : son choix et son
## signal `item_selected` restent valables pour le code existant.
static func segmentize(choice: OptionButton, min_w: float = 0.0) -> HFlowContainer:
	var names := []
	for i in choice.item_count:
		names.append(choice.get_item_text(i))
	var flow := segmented(names, choice.selected, func(i):
		choice.select(i)
		choice.item_selected.emit(i), min_w)
	flow.name = str(choice.name) + "_Boutons"
	var parent := choice.get_parent()
	parent.add_child(flow)
	parent.move_child(flow, choice.get_index() + 1)
	choice.visible = false
	return flow


## [TACTILE 2.7] Appelé par TouchScroll quand on passe en mode tactile (ou
## qu'on le quitte) : rond 48 px et barre 18 px au pouce, 30 px / 12 px sinon.
## Le thème est partagé par tous les menus : ils se mettent à jour tout seuls.
static func set_touch_sliders(touch: bool) -> void:
	if touch == _touch_sliders and _theme != null:
		return
	_touch_sliders = touch
	if _theme != null:
		_slider_sizes(_theme, touch)


## [TACTILE 2.7] Écrit dans le thème les tailles du curseur (rond + barre),
## mêmes couleurs que d'habitude.
static func _slider_sizes(t: Theme, touch: bool) -> void:
	var d := SLIDER_GRABBER_TOUCH if touch else SLIDER_GRABBER
	var half := SLIDER_HALF_BAR_TOUCH if touch else SLIDER_HALF_BAR
	t.set_stylebox("slider", "HSlider", _flat(PANEL_DARK, half, 0, Color.TRANSPARENT, 0, half))
	t.set_stylebox("grabber_area", "HSlider", _flat(BTN, half, 0, Color.TRANSPARENT, 0, half))
	t.set_stylebox("grabber_area_highlight", "HSlider", _flat(YEL, half, 0, Color.TRANSPARENT, 0, half))
	t.set_icon("grabber", "HSlider", _circle_icon(d, Color.WHITE, Color(0, 0, 0, 0)))
	t.set_icon("grabber_highlight", "HSlider", _circle_icon(d, Color.WHITE, YEL))
	t.set_icon("grabber_disabled", "HSlider", _circle_icon(d, Color(1, 1, 1, 0.4), Color(0, 0, 0, 0)))


## Ligne « titre ........ valeur » au-dessus d'un curseur existant : la valeur
## (ex. « 80 % ») suit le curseur. `fmt` : Callable(valeur) -> texte.
static func slider_value_label(slider: HSlider, fmt: Callable) -> Label:
	var l := Label.new()
	l.name = str(slider.name) + "_Valeur"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_override("font", FONT_BOLD)
	l.add_theme_font_size_override("font_size", 18)
	l.text = fmt.call(slider.value)
	slider.value_changed.connect(func(v): l.text = fmt.call(v))
	var parent := slider.get_parent()
	parent.add_child(l)
	parent.move_child(l, slider.get_index())
	slider.custom_minimum_size.y = maxf(slider.custom_minimum_size.y, 36)
	return l


## Petit texte gris sous un réglage. `wrap` : retour à la ligne automatique
## (à couper quand le texte est dans une RANGÉE : sinon Godot lui donne une
## largeur nulle et l'écrit lettre par lettre en colonne).
static func hint_label(text: String, size: int = 15, wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", MUTE)
	return l


## Titre de section (jaune, gras).
static func section_label(text: String, size: int = 20) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", FONT_BOLD)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", YEL)
	return l


# =============================================================================
#  Fenêtres
# =============================================================================

## Fenêtre au centre de l'écran, fond assombri qui bloque les touchers
## derrière. Renvoie {overlay, panel, col} : on ajoute le contenu dans `col`.
## `layer_parent` : le Control où poser la fenêtre (plein écran).
static func dialog(layer_parent: Control, title_text: String, text: String = "", width: float = 560.0) -> Dictionary:
	var ov := ColorRect.new()
	ov.name = "Fenetre21"
	ov.color = Color(0.03, 0.05, 0.1, 0.66)
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	ov.theme = theme()
	layer_parent.add_child(ov)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(PANEL, 26, 3, Color(1, 1, 1, 0.75), 30, 26))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(width, 0)
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	var t := Label.new()
	t.text = title_text
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", FONT_BOLD)
	t.add_theme_font_size_override("font_size", 30)
	col.add_child(t)
	if text != "":
		var l := hint_label(text, 18)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(l)
	return {"overlay": ov, "panel": panel, "col": col, "title": t}


## Fenêtre « Quitter Pinpouin ? » (PC seulement) : « Rester » a le focus
## d'office (Entrée ne quitte pas par accident), « Quitter » ferme le jeu.
## Remplace l'ancien bouton « Sûr ? Clique encore ».
static func confirm_quit(layer_parent: Control) -> void:
	if layer_parent.get_node_or_null("Fenetre21") != null:
		return
	var d := dialog(layer_parent, "Quitter Pinpouin ?", "Tes records et tes niveaux sont enregistrés.", 520)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	(d.col as VBoxContainer).add_child(row)
	var stay := button("Rester", "primary", 200, 64, 24)
	var quit := button("Quitter", "", 200, 64, 24)
	row.add_child(stay)
	row.add_child(quit)
	var ov: Control = d.overlay
	stay.pressed.connect(ov.queue_free)
	quit.pressed.connect(func(): ov.get_tree().quit())
	stay.grab_focus.call_deferred()


## Ferme la fenêtre 2.1 ouverte dans `layer_parent` (Échap). Vrai si une
## fenêtre était ouverte.
static func close_dialog(layer_parent: Control) -> bool:
	var ov := layer_parent.get_node_or_null("Fenetre21")
	if ov == null:
		return false
	ov.queue_free()
	return true


## Une touche de clavier dessinée (aide au départ) : texte court dans un
## petit bloc clair avec une ombre en bas.
static func keycap(text: String, size: int = 18) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _flat(Color(0.92, 0.95, 1.0), 8, 0, Color.TRANSPARENT, 9, 2)
	sb.border_width_bottom = 4
	sb.border_color = Color(0.55, 0.62, 0.75)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FONT_BOLD)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	p.add_child(l)
	p.custom_minimum_size = Vector2(34, 0)
	return p


# =============================================================================
#  Carte de fin (course en Score, défi figures, Sans fin)
# =============================================================================

## Carte de résultat au centre de l'écran (en jeu) : titre, ligne jaune
## (« NOUVEAU RECORD ! »), grande médaille, gros chiffre (temps, points,
## distance), lignes « nom ...... valeur », puis les boutons.
## info = {title, highlight, medal (-1 = pas de médaille), big, lines:[[nom, valeur]],
##         buttons:[[texte, kind, Callable]], note}
## Les boutons sont dans le groupe « touch_block » (un toucher ne lance pas
## le grappin) et relancent le jeu s'il était en pause.
static func result_card(parent: Control, info: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "CarteResultat"
	panel.theme = theme()
	var border: Color = MEDAL_COLORS[int(info.get("medal", 0))] if int(info.get("medal", -1)) > 0 else Color(1, 1, 1, 0.75)
	panel.add_theme_stylebox_override("panel", _flat(Color(PANEL, 0.97), 28, 4, border, 34, 24))
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(480, 0)
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	var t := Label.new()
	t.text = str(info.get("title", ""))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", FONT_BOLD)
	t.add_theme_font_size_override("font_size", 30)
	col.add_child(t)
	if str(info.get("highlight", "")) != "":
		var h := Label.new()
		h.text = str(info.highlight)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.add_theme_font_override("font", FONT_BOLD)
		h.add_theme_font_size_override("font_size", 20)
		h.add_theme_color_override("font_color", YEL)
		col.add_child(h)
	if int(info.get("medal", -1)) >= 0:
		var mc := CenterContainer.new()
		mc.add_child(medal_disc(int(info.medal), 74))
		col.add_child(mc)
	if str(info.get("big", "")) != "":
		var b := Label.new()
		b.text = str(info.big)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_font_override("font", FONT_BOLD)
		b.add_theme_font_size_override("font_size", 52)
		col.add_child(b)
	if str(info.get("note", "")) != "":
		var n := hint_label(str(info.note), 17, false)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(n)
	var lines: Array = info.get("lines", [])
	if not lines.is_empty():
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 30)
		grid.add_theme_constant_override("v_separation", 4)
		var gc := CenterContainer.new()
		gc.add_child(grid)
		col.add_child(gc)
		for ln in lines:
			var k := Label.new()
			k.text = str(ln[0])
			k.add_theme_font_size_override("font_size", 19)
			k.add_theme_color_override("font_color", MUTE)
			var v := Label.new()
			v.text = str(ln[1])
			v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			v.add_theme_font_override("font", FONT_BOLD)
			v.add_theme_font_size_override("font_size", 19)
			grid.add_child(k)
			grid.add_child(v)
	var buttons: Array = info.get("buttons", [])
	if not buttons.is_empty():
		var gap := Control.new()
		gap.custom_minimum_size.y = 6
		col.add_child(gap)
		var row := HFlowContainer.new()
		row.alignment = FlowContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("h_separation", 14)
		row.add_theme_constant_override("v_separation", 10)
		col.add_child(row)
		var first: Button = null
		for bd in buttons:
			var btn := button(str(bd[0]), str(bd[1]), 170, 58, 21)
			btn.add_to_group("touch_block")   # un toucher ici ne lance pas le grappin
			var action: Callable = bd[2]
			btn.pressed.connect(func():
				btn.get_tree().paused = false
				action.call())
			row.add_child(btn)
			if first == null:
				first = btn
		# focus clavier / manette : 1 s APRÈS l'apparition seulement, sinon la
		# touche Espace ou A, encore enfoncée pour sauter, « appuierait » tout
		# de suite sur le 1er bouton (Rejouer) sans que le joueur l'ait voulu
		if first != null and Settings.controls != Settings.TOUCH:
			parent.get_tree().create_timer(1.0, true, false, true).timeout.connect(func():
				if is_instance_valid(first) and first.is_visible_in_tree():
					first.grab_focus())
	parent.add_child(panel)
	# centrage : refait à chaque changement de taille (les textes à retour à
	# la ligne n'ont leur vraie hauteur qu'après une 1re mise en page)
	var recenter := func():
		if not is_instance_valid(panel):
			return
		panel.reset_size()
		var view: Vector2 = parent.size if parent is Control and parent.size.x > 0.0 else panel.get_viewport_rect().size
		panel.position = ((view - panel.size) * 0.5).floor()
		panel.pivot_offset = panel.size * 0.5
	recenter.call()
	recenter.call_deferred()
	panel.get_tree().process_frame.connect(recenter, CONNECT_ONE_SHOT)
	# apparition douce (petit zoom), comme une carte que l'on pose
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.9, 0.9)
	panel.modulate.a = 0.0
	var tw := panel.create_tween()
	tw.set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.2)
	return panel


# =============================================================================
#  Niveaux du jeu : ordre, noms, difficulté (sélection, « Niveau suivant »)
# =============================================================================

## Les courses avec arrivée, dans l'ordre de la grille « Niveaux » :
## [scène, nom affiché, difficulté 1-3]. Ajouter un niveau = ajouter une
## ligne ici (+ sa vignette dans sprites/ui/vignettes/).
const RACES := [
	# [DOJO 2.21] ordre du « skill gating » (validé par l'équipe le 18/12,
	# mesuré aux bots) : d'abord les courses qui se finissent en glissant
	# (▶ seul : Nice Slope, Spaghetti ; + PUMP : Flat, Corridor ; luges :
	# Catapultes), puis celles qui demandent le grappin (Hook, you fool !,
	# les deux Gruyère), puis celle où il faut grimper (L'Œuf, TIRER).
	# « Niveau suivant » suit cet ordre ; le tuto mène à Nice Slope.
	# Ancien ordre (2.4 à 2.20) : Flat, Corridor, Nice Slope, Hook you fool,
	# Spaghetti, L'Œuf, Gruyère, Gruyère surprise, Catapultes.
	["res://src/levels/LevelRandomNiceSlope.tscn", "Nice Slope", 1],
	["res://src/levels/LevelRandomSpaghetti.tscn", "Spaghetti", 2],
	["res://src/levels/LevelRandomFlat.tscn", "Flat and fun", 1],
	["res://src/levels/LevelRandomCorridor.tscn", "Corridor", 1],
	# [CATAPULTE 2.4] niveau de test des traîneaux-catapultes
	["res://src/levels/LevelCatapultes.tscn", "Catapultes", 2],
	["res://src/levels/LevelRandomGap.tscn", "Hook, you fool !", 2],
	["res://src/levels/LevelGruyere.tscn", "Le Gruyère de glace", 3],
	["res://src/levels/LevelGruyereSurprise.tscn", "Gruyère surprise", 3],
	["res://src/levels/LevelEgg.tscn", "L'Œuf", 3],
]
## Les terrains sans arrivée (glisse libre en Chill, défis figures en Score) :
## [scène, nom, petite ligne (ambiance)]
const FREE_RIDES := [
	["res://src/levels/LevelChill704.tscn", "704", "Matin"],
	["res://src/levels/LevelChill917.tscn", "917", "Couchant"],
	["res://src/levels/LevelHalfPipe.tscn", "Half-pipe", "Nuit"],
]
const TUTORIAL := "res://src/levels/LevelBateau.tscn"
const ENDLESS := "res://src/levels/LevelEndless.tscn"
## [DOJO 2.22] Les cartes du dojo (maquette « 2-ecran-dojo » validée par
## l'équipe le 18/12) : l'Entrée (le tuto) puis les 6 ceintures, dans l'ordre
## conseillé par le Maître. Une ligne par carte :
##   [clé, nom (MAJUSCULES), couleur du bandeau, gestes (lignes « · »),
##    phrase de la carte détaillée, scène du niveau ("" = pas encore construit)].
## Ajouter le niveau d'une ceinture = remplir sa scène ici (2.23 : la blanche).
## [DOJO 2.23] Section de user://pinpouin.cfg : ceintures obtenues (clé =
## la ceinture, true) et « bandeau » = la couleur portée par Pinpouin.
const DOJO_SECTION := "dojo"
## [DOJO 2.28] niveau des ceintures jaune et orange (grand half-pipe, HalfPipeDojo.gd)
const DOJO_HALF_PIPE := "res://src/levels/LevelDojoHalfPipe.tscn"
## [DOJO 2.30] niveau des ceintures verte, bleue et noire (piste en zones, PisteDojo.gd)
const DOJO_PISTE := "res://src/levels/LevelDojoPiste.tscn"
# [TEXTES 2.31] Réécriture des textes du tuto et du dojo (demande de l'équipe,
# 19/12 : « retravaille les textes des tuto comme un vrai pro », « Pompe ne doit
# pas être dit, juste Pump ; s'il y a des mots anglais, on les utilise pour une
# figure ou le Pump »). Règles suivies (charte d'écriture du 18/12) : phrases
# courtes et simples, tutoiement, consignes à l'impératif, l'aide dit QUOI
# FAIRE (pas ce qui a raté), « ! » seulement pour un moment court, espace fine
# insécable avant ! ? : ; (typographie française). Le seul anglais restant :
# PUMP et les noms de figures (FEET RIDE, BACK FOOT, BEAK, COMBO…) ; « GO ! »
# devient « À toi ! », « C'est parti ! » ou « Partez ! ». Le relâchement du
# PUMP se dit « Relâche ! » ; « Lâche ! » reste pour le grappin.
# Ce qui a changé dans ce fichier (avant → après) :
#   « "Glisser, PUMP · Saut",⏎ "Pompe dans les descentes, saute les crevasses, puis le grand saut et une course d'une minute." »
#     → « "PUMP · Saut",⏎ "PUMP dans les descentes, sauts au-dessus des crevasses, puis une course d'une minute." »
#   « "Figure · puis Vrille" »
#     → « "Figure · Vrille" »
#   « "ORANGE", Color(1.0, 0.59, 0.24), "Combo" »
#     → « "ORANGE", Color(1.0, 0.59, 0.24), "COMBO" »
#   « "Feet ride · Beak" »
#     → « "FEET RIDE · BEAK" »
#   « "Back foot" »
#     → « "BACK FOOT" »
#   « "Beak ride · Plongeon" »
#     → « "BEAK RIDE · Plongeon" »
const DOJO_BELTS := [
	["entree", "ENTRÉE", Color(0.59, 0.78, 0.94), "PUMP · Saut",
		"PUMP dans les descentes, sauts au-dessus des crevasses, puis une course d'une minute.", TUTORIAL],   # [DOJO 2.23] nouveau tuto ; avant : « 3 ateliers avec le Maître (PUMP, saut, petit trou), puis une course. »
	# [DOJO 2.23] la blanche a son niveau : le tuto lancé avec
	# BateauGenerator.dojo_belt = "blanche" (même scène, autres ateliers)
	["blanche", "BLANCHE", Color(0.96, 0.96, 0.96), "Grappin",
		# [DOJO 2.27] nouveaux ateliers (avant : « Accroche, balancier, tire, cheminée. … ») ;
		# phrase plus montrée dans le dojo depuis la 2.27 (juste le titre).
		# [ÉPREUVE 2.28] épreuve : 5 trous à plateformes (avant : « 5 balanciers sans tomber »)
		"Accroche, balancier, vague, balançoire géante, saut de l'ange. L'épreuve : 5 trous de plus en plus durs.", TUTORIAL],
	# [DOJO 2.28] jaune et orange ont leur niveau : un grand half-pipe sans les
	# deux blocs (plan 10 validé), HalfPipeDojo.belt dit quelle ceinture jouer.
	# Avant : « Petit et grand tremplin. L'épreuve : 3 vrilles en 60 s dans le
	# half-pipe. » et « Figure + vrille, combo ×3, combo depuis le balancier.
	# L'épreuve : au half-pipe. » (pas de niveau : « bientôt »).
	["jaune", "JAUNE", Color(1.0, 0.847, 0.29), "Figure · Vrille",
		"Figure, 3 figures, vrille, dans un grand half-pipe. L'épreuve : 3 vrilles en 60 s.", DOJO_HALF_PIPE],
	["orange", "ORANGE", Color(1.0, 0.59, 0.24), "COMBO",
		"Figure + vrille, combo ×3, un combo sur chaque mur. L'épreuve : 3 combos ×3 en 90 s.", DOJO_HALF_PIPE],
	# [DOJO 2.30] verte, bleue, noire ont leur niveau : une piste en zones
	# (plat, bosses lisses, bosses dures), PisteDojo.belt dit laquelle jouer
	# (plan 11b). Avant : « bientôt ».
	["verte", "VERTE", Color(0.43, 0.78, 0.47), "FEET RIDE · BEAK",
		"Se poser debout, puis sur le bec, sur le plat puis dans les bosses. L'épreuve : alterner les deux, 6 fois.", DOJO_PISTE],
	["bleue", "BLEUE", Color(0.35, 0.59, 0.9), "BACK FOOT",
		"Tenir l'équilibre 1 puis 2 s, puis dans les bosses. L'épreuve : 3 s dans les bosses dures.", DOJO_PISTE],
	["noire", "NOIRE", Color(0.16, 0.16, 0.19), "BEAK RIDE · Plongeon",
		"Turbo sur le bec, plonger dans les bosses. L'épreuve : battre le fantôme du Maître.", DOJO_PISTE],
]


## [DOJO 2.28] Geste(s) d'une ceinture (« Figure · puis Vrille »…), "" si inconnue.
static func dojo_belt_skill(key: String) -> String:
	for b in DOJO_BELTS:
		if b[0] == key:
			return String(b[3])
	return ""


## Nom affiché d'un niveau du jeu ("" si inconnu).
static func level_name(path: String) -> String:
	for list in [RACES, FREE_RIDES]:
		for r in list:
			if r[0] == path:
				return r[1]
	if path == TUTORIAL:
		return "Tutoriel"
	if path.contains("LevelEndless"):
		return "Sans fin"
	return ""


## Niveau suivant dans la grille (« Niveau suivant » des fins de course) :
## la course d'après (le Tutoriel mène à la 1re course), "" après la dernière.
static func next_level(path: String) -> String:
	if path == TUTORIAL:
		return RACES[0][0]
	for i in RACES.size():
		if RACES[i][0] == path:
			return RACES[i + 1][0] if i + 1 < RACES.size() else ""
	for i in FREE_RIDES.size():
		if FREE_RIDES[i][0] == path:
			return FREE_RIDES[i + 1][0] if i + 1 < FREE_RIDES.size() else ""
	return ""
