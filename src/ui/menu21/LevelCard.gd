class_name LevelCard
extends Button
# =============================================================================
#  LevelCard.gd — [MENUS 2.1] une « carte » de niveau : image + nom en bas
# -----------------------------------------------------------------------------
#  Demande de l'équipe (revue du menu, maquettes 2.1) : « que dans la
#  sélection de niveau ce soit des images de niveaux avec le nom en bas de
#  l'image bien placé ». Une carte, c'est :
#    - l'image du niveau qui remplit toute la carte (coins arrondis, dégradé
#      sombre en bas : shader carte.gdshader) ;
#    - le NOM en gros, en bas à gauche, en blanc cerclé de bleu nuit ;
#    - une petite ligne sous le nom (`sub`, facultative) ;
#    - en haut à gauche : la difficulté (1 à 3 points orange) OU une
#      étiquette jaune (`tag`, ex. « Commence ici ! ») ;
#    - en haut à droite : une médaille + un texte (record, score…) ;
#    - un cadre blanc fin, qui devient JAUNE et épais quand la carte a le
#      focus (clavier / manette) : on voit toujours où l'on est.
#  C'est un vrai Button : clic, toucher, Entrée / A de la manette, signal
#  `pressed`, navigation au clavier… tout marche comme les anciens boutons.
#  Tout est construit par le code : aucun nouveau nœud à placer à la main.
# =============================================================================

const SHADER := preload("res://src/ui/menu21/carte.gdshader")

## Image du niveau (une vignette de sprites/ui/vignettes/, une miniature de
## niveau dessiné…). null = fond bleu nuit uni.
var thumb: Texture2D = null: set = set_thumb
## Nom du niveau, écrit en bas de la carte
var title_text: String = "": set = set_title_text
## Petite ligne sous le nom ("" = rien)
var sub_text: String = "": set = set_sub_text
## Difficulté : 0 = pas affichée, 1 à 3 points orange
var difficulty: int = 0: set = set_difficulty
## Étiquette jaune en haut à gauche ("" = rien). Remplace la difficulté.
var tag_text: String = "": set = set_tag_text
## Médaille en haut à droite : -1 = pas de pastille, 0 = rond gris (pas
## encore de médaille), 1 bronze, 2 argent, 3 or
var medal: int = -1: set = set_medal
## Texte à côté de la médaille (record, score…)
var badge_text: String = "": set = set_badge_text
## Carte grisée (choix indisponible)
var dimmed: bool = false: set = set_dimmed
## Taille du nom (pixels) : grandes cartes du hub = 34, grille = 24…
var title_size: int = 26: set = set_title_size
## Rayon des coins arrondis
var corner_radius: float = 18.0

var _image: TextureRect
var _title: Label
var _sub: Label
var _top_left: HBoxContainer
var _top_right: HBoxContainer
var _frame: Control        # cadre dessiné par-dessus tout (blanc / jaune)
var _built := false

# -----------------------------------------------------------------------------
# [VIGNETTES 2.17] Gros plan qui défile au survol (demande de l'équipe, 13/12)
# « fondu sur le gros plan quand on est en train de passer dessus, qui défile
# peu à peu et boucle si on arrive à la fin ». Voir PlanCloseUp.gd.
# -----------------------------------------------------------------------------
## Clé du niveau pour le gros plan ("" = pas de gros plan). Mis par
## Menu21.card() quand res://sprites/ui/vignettes/plans/<clé>.json existe.
var plan_key: String = ""
const PLAN_DELAY := 0.35   # s : on attend un peu (navigation rapide au stick : pas de clignotement)
const PLAN_FADE_IN := 0.45
const PLAN_FADE_OUT := 0.25
var _plan_image: TextureRect = null   # 2e image (même shader), par-dessus la 1re
var _plan_vp: PlanCloseUp = null      # fenêtre de rendu du gros plan (créée au survol)
var _plan_tween: Tween = null
var _plan_wait := -1.0                # > 0 : compte à rebours avant le fondu

# -----------------------------------------------------------------------------
# [DÉMO 2.19] Au survol : la VRAIE COURSE en vidéo (demande de l'équipe,
# 13/12 : « remets les vignettes réalistes avec le fond ; quand le joueur passe
# dessus, un vrai Pinpouin qui montre le niveau, par exemple un bot de l'or »).
# Vidéos enregistrées hors du jeu (bot des médailles au rythme de l'or, ou
# pilote automatique pour les niveaux qu'il ne finit pas), ~15 s des meilleurs
# moments, en boucle : res://sprites/ui/demos/<clé du niveau>.ogv (Theora,
# lu partout : PC, navigateur, Android). S'il n'y a pas de vidéo pour un
# niveau, pas d'animation (le gros plan stylisé de la 2.17, PlanCloseUp,
# n'est plus utilisé : vignettes réalistes demandées).
# La carte grossit un peu (5 %) et passe en fondu à la vidéo, avec une fine
# barre de progression en bas.
# -----------------------------------------------------------------------------
const DEMO_DIR := "res://sprites/ui/demos/"
const HOVER_SCALE := 1.05                # la carte grossit un peu au survol
var _demo: VideoStreamPlayer = null      # lecteur de la vidéo (créé au survol)
var _demo_badge: Control = null          # fine barre de progression de la vidéo
var _scale_tween: Tween = null


## Y a-t-il une vidéo de démo pour ce niveau ?
static func has_demo(key: String) -> bool:
	return key != "" and ResourceLoader.exists(DEMO_DIR + key + ".ogv")


func _init() -> void:
	# un Button sans fond ni texte : c'est la carte qui dessine tout
	text = ""
	flat = false
	focus_mode = Control.FOCUS_ALL
	clip_contents = false
	custom_minimum_size = Vector2(180, 110)
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	# 1. l'image (shader : cover + coins arrondis + dégradé)
	_image = TextureRect.new()
	_image.name = "Miniature"   # (nom cherché par les tests de « Mes niveaux »)
	_image.set_anchors_preset(Control.PRESET_FULL_RECT)
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_SCALE
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	_image.material = mat
	add_child(_image)
	# fond uni quand il n'y a pas d'image (le shader travaille sur une petite
	# texture bleu nuit créée ici)
	_image.texture = _plain_texture()
	# 1 bis. [VIGNETTES 2.17] image du gros plan, invisible tant qu'on ne
	# survole pas (sa texture est celle du PlanCloseUp, créé au survol)
	_plan_image = TextureRect.new()
	_plan_image.name = "GrosPlan"
	_plan_image.set_anchors_preset(Control.PRESET_FULL_RECT)
	_plan_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_plan_image.stretch_mode = TextureRect.STRETCH_SCALE
	_plan_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plan_image.material = mat.duplicate()
	_plan_image.modulate.a = 0.0
	_plan_image.visible = false
	add_child(_plan_image)
	# 2. nom + petite ligne, en bas à gauche
	var bottom := VBoxContainer.new()
	bottom.name = "Bas"
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_left = 14
	bottom.offset_right = -14
	bottom.offset_bottom = -10
	bottom.add_theme_constant_override("separation", 0)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	_title = Label.new()
	_title.name = "Nom"
	_title.add_theme_font_override("font", Menu21.FONT_BOLD)
	_title.add_theme_color_override("font_color", Color.WHITE)
	_title.add_theme_color_override("font_outline_color", Color(0.04, 0.055, 0.11))
	_title.add_theme_constant_override("outline_size", 6)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.clip_text = true
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_title)
	_sub = Label.new()
	_sub.name = "Ligne"
	_sub.add_theme_color_override("font_color", Menu21.MUTE)
	_sub.add_theme_color_override("font_outline_color", Color(0.04, 0.055, 0.11))
	_sub.add_theme_constant_override("outline_size", 4)
	_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_sub.clip_text = true
	_sub.visible = false
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_sub)
	# 3. pastilles du haut
	_top_left = HBoxContainer.new()
	_top_left.name = "HautGauche"
	_top_left.position = Vector2(10, 10)
	_top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_left)
	_top_right = HBoxContainer.new()
	_top_right.name = "HautDroite"
	_top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_top_right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_top_right.offset_right = -10
	_top_right.offset_top = 10
	_top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_right)
	# 4. cadre (dessiné en dernier : par-dessus l'image)
	_frame = Control.new()
	_frame.name = "Cadre"
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.draw.connect(_draw_frame)
	add_child(_frame)
	resized.connect(_on_resized)
	focus_entered.connect(_frame.queue_redraw)
	focus_exited.connect(_frame.queue_redraw)
	mouse_entered.connect(_frame.queue_redraw)
	mouse_exited.connect(_frame.queue_redraw)
	button_down.connect(_frame.queue_redraw)
	button_up.connect(_frame.queue_redraw)
	# [VIGNETTES 2.17] gros plan au survol / au focus
	focus_entered.connect(_plan_want)
	mouse_entered.connect(_plan_want)
	# [DÉMO 2.19] vérifié une image plus tard : pendant le signal focus_exited,
	# has_focus() répond encore « vrai » (la carte gardait sa vidéo)
	focus_exited.connect(_plan_unwant, CONNECT_DEFERRED)
	mouse_exited.connect(_plan_unwant, CONNECT_DEFERRED)
	set_title_size(title_size)


static var _plain: Texture2D = null

## Petite texture unie (bleu nuit) pour les cartes sans image.
static func _plain_texture() -> Texture2D:
	if _plain == null:
		var img := Image.create(16, 9, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.17, 0.23, 0.35))
		_plain = ImageTexture.create_from_image(img)
	return _plain


func _on_resized() -> void:
	var m: ShaderMaterial = _image.material
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("radius", corner_radius)
	if _plan_image != null:
		var pm: ShaderMaterial = _plan_image.material
		pm.set_shader_parameter("size", size)
		pm.set_shader_parameter("radius", corner_radius)
		if _plan_vp != null:   # la carte a changé de taille pendant le survol : on recrée
			_plan_free()
			if has_focus() or is_hovered():
				_plan_want()
	_fit_title()
	_frame.queue_redraw()


## Le nom doit tenir en entier sur la carte : s'il est trop long pour la
## largeur (petite carte, téléphone), sa taille baisse jusqu'à 65 % ; au-delà
## seulement, il est coupé avec « … ».
func _fit_title() -> void:
	if _title == null or size.x <= 0.0:
		return
	var avail := size.x - 28.0
	var fs := title_size
	var min_fs := int(title_size * 0.65)
	while fs > min_fs and Menu21.FONT_BOLD.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0 > avail:
		fs -= 1
	_title.add_theme_font_size_override("font_size", fs)


## Cadre : blanc fin au repos, blanc épais au survol, JAUNE quand la carte a
## le focus (clavier / manette) ou qu'on appuie dessus.
func _draw_frame() -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(int(corner_radius))
	sb.anti_aliasing = true
	var w := 2
	var c := Color(1, 1, 1, 0.85)
	if has_focus() or button_pressed or is_pressed():
		w = 5
		c = Menu21.YEL
	elif is_hovered() and not disabled:
		w = 4
		c = Color(1, 1, 1, 1)
	sb.set_border_width_all(w)
	sb.border_color = c
	_frame.draw_style_box(sb, Rect2(Vector2.ZERO, size))
	# petit halo jaune autour de la carte qui a le focus
	if has_focus():
		var glow := StyleBoxFlat.new()
		glow.draw_center = false
		glow.set_corner_radius_all(int(corner_radius) + 6)
		glow.set_border_width_all(3)
		glow.border_color = Color(Menu21.YEL, 0.35)
		glow.anti_aliasing = true
		_frame.draw_style_box(glow, Rect2(Vector2(-5, -5), size + Vector2(10, 10)))


# --- accesseurs : chaque changement met la carte à jour tout de suite ---------
func set_thumb(t: Texture2D) -> void:
	thumb = t
	_image.texture = t if t != null else _plain_texture()
	# petites images (miniatures « silhouette » des niveaux dessinés, 120 px) :
	# pixels nets plutôt que flous une fois agrandies
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if t != null and t.get_width() < 300 else CanvasItem.TEXTURE_FILTER_LINEAR
	var m: ShaderMaterial = _image.material
	m.set_shader_parameter("tex_size", _image.texture.get_size())
	# [VIGNETTES 2.17] les plans « profil complet » sont montrés en entier
	# (contain) : départ et arrivée ne doivent jamais être rognés
	m.set_shader_parameter("contain", 1.0 if t != null and t.resource_path.contains("/vignettes/plans/") else 0.0)


func set_title_text(t: String) -> void:
	title_text = t
	_title.text = t
	_fit_title()
	tooltip_text = ""   # (pas de bulle : le nom est écrit en gros)


func set_sub_text(t: String) -> void:
	sub_text = t
	_sub.text = t
	_sub.visible = t != ""


func set_title_size(s: int) -> void:
	title_size = s
	if _title == null:
		return
	_title.add_theme_font_size_override("font_size", s)
	_sub.add_theme_font_size_override("font_size", maxi(13, int(s * 0.6)))
	_fit_title()


func set_dimmed(on: bool) -> void:
	dimmed = on
	(_image.material as ShaderMaterial).set_shader_parameter("dim", 1.0 if on else 0.0)
	if _plan_image != null:
		(_plan_image.material as ShaderMaterial).set_shader_parameter("dim", 1.0 if on else 0.0)
	modulate = Color(1, 1, 1, 0.75) if on else Color.WHITE


func set_difficulty(d: int) -> void:
	difficulty = clampi(d, 0, 3)
	_rebuild_top_left()


func set_tag_text(t: String) -> void:
	tag_text = t
	_rebuild_top_left()


func set_medal(m: int) -> void:
	medal = m
	_rebuild_top_right()


func set_badge_text(t: String) -> void:
	badge_text = t
	_rebuild_top_right()


## En haut à gauche : étiquette jaune, sinon les points de difficulté.
func _rebuild_top_left() -> void:
	for c in _top_left.get_children():
		c.queue_free()
	if tag_text != "":
		var p := Menu21.pill(Menu21.YEL)
		var l := Label.new()
		l.text = tag_text
		l.add_theme_font_override("font", Menu21.FONT_BOLD)
		l.add_theme_font_size_override("font_size", 15)
		l.add_theme_color_override("font_color", Menu21.INK)
		p.add_child(l)
		_top_left.add_child(p)
	elif difficulty > 0:
		_top_left.add_child(Menu21.difficulty_dots(difficulty))


## En haut à droite : pastille médaille + texte.
func _rebuild_top_right() -> void:
	for c in _top_right.get_children():
		c.queue_free()
	if medal < 0 and badge_text == "":
		return
	var p := Menu21.pill(Color(0.063, 0.086, 0.157, 0.92))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(row)
	if medal >= 0:
		row.add_child(Menu21.medal_disc(medal, 20))
	if badge_text != "":
		var l := Label.new()
		l.text = badge_text
		l.add_theme_font_size_override("font_size", 15)
		l.add_theme_color_override("font_color", Color.WHITE)
		row.add_child(l)
	_top_right.add_child(p)


# --- [VIGNETTES 2.17] gros plan qui défile au survol --------------------------
## La souris arrive / la carte prend le focus : on lance le compte à rebours
## (le gros plan n'apparaît que si on reste un peu sur la carte).
func _plan_want() -> void:
	_grow(true)   # [DÉMO 2.19] la carte grossit un peu, même sans démo
	if plan_key == "" or not has_demo(plan_key) or not is_visible_in_tree():
		return
	if _plan_vp != null or _demo != null:
		_plan_fade_to(1.0, PLAN_FADE_IN)   # on revient pendant l'effacement
		return
	_plan_wait = PLAN_DELAY
	set_process(true)


## La souris part / le focus s'en va : fondu retour vers le profil complet,
## puis on libère la fenêtre de rendu (rien ne tourne pour les autres cartes).
func _plan_unwant() -> void:
	if has_focus() or is_hovered():
		return   # (ex. la souris part mais la carte garde le focus manette)
	_grow(false)
	_plan_wait = -1.0
	if _plan_vp != null or _demo != null:   # [DÉMO 2.19] la vidéo aussi
		_plan_fade_to(0.0, PLAN_FADE_OUT, true)


func _process(delta: float) -> void:
	if _plan_wait > 0.0:
		_plan_wait -= delta
		if _plan_wait <= 0.0:
			_plan_start()
	# [DÉMO 2.19] barre de progression de la vidéo
	if _demo != null and _demo_badge != null:
		_demo_badge.queue_redraw()
	if _plan_wait <= 0.0 and _plan_vp == null and _demo == null:
		set_process(false)


func _plan_start() -> void:
	if _plan_vp != null or _demo != null or size.x < 8.0 or not (has_focus() or is_hovered()):
		return
	if has_demo(plan_key):
		_demo_start()
		return
	_plan_vp = PlanCloseUp.new()
	_plan_vp.name = "GrosPlanRendu"
	add_child(_plan_vp)
	_plan_vp.setup(plan_key, Vector2i(size))
	_plan_image.texture = _plan_vp.get_texture()
	var pm: ShaderMaterial = _plan_image.material
	pm.set_shader_parameter("tex_size", Vector2(_plan_vp.size))
	pm.set_shader_parameter("contain", 0.0)
	_plan_image.visible = true
	_plan_image.modulate.a = 0.0
	_plan_fade_to(1.0, PLAN_FADE_IN)


func _plan_fade_to(a: float, d: float, free_after := false) -> void:
	if _plan_tween != null and _plan_tween.is_valid():
		_plan_tween.kill()
	_plan_tween = create_tween()
	# [DÉMO 2.19] le fondu porte sur la vidéo s'il y en a une, sinon sur le gros plan
	var target: CanvasItem = _demo if _demo != null else _plan_image
	if _demo_badge != null:
		_plan_tween.parallel().tween_property(_demo_badge, "modulate:a", a, d)
	_plan_tween.tween_property(target, "modulate:a", a, d).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if free_after:
		_plan_tween.tween_callback(_plan_free)


func _plan_free() -> void:
	if _plan_tween != null and _plan_tween.is_valid():
		_plan_tween.kill()
	_plan_image.visible = false
	_plan_image.modulate.a = 0.0
	_plan_image.texture = null
	if _plan_vp != null:
		_plan_vp.queue_free()
		_plan_vp = null
	# [DÉMO 2.19] on arrête et on libère la vidéo (rien ne tourne hors survol)
	if _demo != null:
		_demo.stop()
		_demo.queue_free()
		_demo = null
	if _demo_badge != null:
		_demo_badge.queue_free()
		_demo_badge = null


# --- [DÉMO 2.19] vidéo de la vraie course au survol ---------------------------
## Crée le lecteur vidéo par-dessus l'image (même shader : coins arrondis,
## dégradé sous le nom), le badge et la barre, puis lance le fondu.
func _demo_start() -> void:
	var stream = load(DEMO_DIR + plan_key + ".ogv")
	if stream == null:
		return
	_demo = VideoStreamPlayer.new()
	_demo.name = "DemoVideo"
	_demo.stream = stream
	_demo.loop = true                      # boucle sans fin
	_demo.volume_db = -80.0                # vidéos muettes (aucun son enregistré)
	_demo.expand = true                    # remplie toute la carte (recadrée par le shader)
	_demo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_demo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m: ShaderMaterial = (_image.material as ShaderMaterial).duplicate()
	m.set_shader_parameter("contain", 0.0)
	m.set_shader_parameter("tex_size", Vector2(1024, 576))   # taille des vidéos enregistrées
	_demo.material = m
	_demo.modulate.a = 0.0
	add_child(_demo)
	move_child(_demo, _image.get_index() + 1)   # au-dessus de l'image, sous le nom
	_demo.play()
	# badge « ▶ DÉMO » en haut à gauche + barre de progression en bas
	_demo_badge = Control.new()
	_demo_badge.name = "DemoBadge"
	_demo_badge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_demo_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_demo_badge.modulate.a = 0.0
	_demo_badge.draw.connect(_draw_demo_badge)
	add_child(_demo_badge)
	move_child(_demo_badge, _demo.get_index() + 1)
	_plan_fade_to(1.0, PLAN_FADE_IN)
	set_process(true)


## Fine barre de progression en bas de la carte (pas de badge texte : il
## cachait les pastilles de difficulté, et la vidéo qui bouge se comprend seule).
func _draw_demo_badge() -> void:
	var c := _demo_badge
	# barre de progression (position dans la boucle)
	if _demo != null and _demo.get_stream_length() > 0.1:
		var k := clampf(_demo.stream_position / _demo.get_stream_length(), 0.0, 1.0)
		var r := Rect2(16, c.size.y - 9, c.size.x - 32, 4)
		c.draw_rect(r, Color(1, 1, 1, 0.28))
		c.draw_rect(Rect2(r.position, Vector2(r.size.x * k, r.size.y)), Menu21.YEL)


## La carte grossit un peu au survol / au focus (et revient en partant).
func _grow(on: bool) -> void:
	pivot_offset = size * 0.5
	z_index = 1 if on else 0               # passe devant ses voisines
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	_scale_tween = create_tween()
	_scale_tween.tween_property(self, "scale", Vector2.ONE * (HOVER_SCALE if on else 1.0), 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
