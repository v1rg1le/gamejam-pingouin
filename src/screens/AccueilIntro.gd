extends Control
# =============================================================================
#  AccueilIntro.gd — [DÉMARRAGE 2.46] Splash + écran « PRESS TO PLAY »
# -----------------------------------------------------------------------------
#  Parcours validé par l'équipe le 22/12 (vidéo « boucle complète », planches
#  35 à 42) :
#   1. SPLASH : le grand Pinpouin de la 1.0 (main_screen_pinpouin_1/2/3, son
#      bandeau flotte au vent) arrive de la gauche en GLISSANT sur le bord bas
#      (2.47, variante « G1 » choisie le 22/12 : gerbe de neige, il freine en
#      se penchant en arrière et s'arrête pile sur le « ding » du jingle de
#      Léo ; avant, en 2.46, il montait depuis le bas) et reste posé sur le BORD
#      BAS de l'écran : la coupure du dessin (il est coupé net en bas) est
#      cachée par le bord. Fond = celui de l'écran d'accueil (demande de
#      l'équipe : « garde le même fond pour le splash que pour l'écran press
#      to play »). Pas de rond autour de Pinpouin (choix de l'équipe).
#   2. Il quitte le bord en arc et rétrécit jusqu'à SA place au-dessus du logo
#      (pendant le vol, le bas de son corps s'efface en fondu : shader
#      BUST_FADE) ; le logo monte devant lui.
#   3. ÉCRAN D'ACCUEIL (2.48 : sans le texte dessous, SHOW_HINT) : « PRESS TO PLAY » d'origine (press_to_play_2, et
#      press_to_play_3 quand on appuie, comme dans la 1.0) collé sous
#      « LE NINJA », et dessous un texte selon l'appareil (tutoiement, charte
#      d'écriture de l'équipe) : « Touche l'écran pour jouer » / « Appuie sur
#      une touche pour jouer » / « Appuie sur (A) pour jouer ».
#      Toute la surface réagit (toucher, clic, touche, bouton de manette).
#   4. Au toucher : le fond bleu-gris s'efface sur le décor du menu, le logo
#      (avec Pinpouin) rétrécit et monte à sa place dans le menu (1/3 du
#      haut), « PRESS TO PLAY » s'efface et les boutons du menu montent.
#  Tout cela UNE SEULE FOIS par lancement du jeu : en revenant d'un niveau ou
#  d'un autre écran, on arrive directement sur le menu (already_shown).
#  Un appui pendant le splash le passe (on arrive tout de suite sur l'accueil).
#  Ajouté par MainScreen.gd par-dessus le menu (la scène principale ne change
#  pas). Remplace l'ancienne intro SplashIntro.gd (fichier gardé, plus appelé).
#  Aucun dessin nouveau : uniquement les images d'origine de l'écran titre.
# =============================================================================

## [DÉMARRAGE 2.46] Fond de l'écran d'accueil ET du splash (le bleu-gris de
## l'écran titre de la 1.0, (101, 124, 149)) ; aussi la couleur du démarrage
## du moteur (project.godot, application/boot_splash/bg_color).
const BG := Color(101 / 255.0, 124 / 255.0, 149 / 255.0)

# --- images d'origine (toutes sur la même toile de 256 × 256 px) ---
const LOGO_TEX := "res://sprites/screens/Title_Pinpouin.png"
const PP_TEX := ["res://sprites/screens/main_screen_pinpouin_1.png",
		"res://sprites/screens/main_screen_pinpouin_2.png",
		"res://sprites/screens/main_screen_pinpouin_3.png"]
const PTP_UP := "res://sprites/screens/press_to_play_2.png"     # 1.0 : texture_normal
const PTP_DOWN := "res://sprites/screens/press_to_play_3.png"   # 1.0 : texture_pressed
## Bande de la toile qui contient Pinpouin + le logo (lignes 66 à 174) :
## c'est le « bloc titre », le même que dans le menu (MainScreen.TITLE_BLOCK).
const BLOCK := Rect2(0, 66, 256, 108)
const BUST := Rect2(114, 70, 58, 46)        # buste de Pinpouin dans la toile
const PTP_REGION := Rect2(48, 197, 166, 28) # bouton « PRESS TO PLAY » dans la toile

# --- mise en page, en unités d'un écran de référence 1600 × 900 ---
const REF := Vector2(1600, 900)
const K_ACCUEIL := 5.0        # 1 pixel du dessin = 5 unités sur l'accueil
const K_SPLASH := 12.0        # grand Pinpouin du splash (buste de 696 × 552)
const SPLASH_DX := 30.0       # un peu à droite du centre (son bec regarde à droite)
const PTP_GAP := 6.0          # « PRESS TO PLAY » juste sous « LE NINJA »
const HINT_GAP := 22.0
const HINT_SIZE := 34
## [ACCUEIL 2.48] Demande de l'équipe (22/12) : « enlève "appuie sur une
## touche pour jouer" en français sur l'écran press to play mais garde press
## to play ». Le texte selon l'appareil (2.46) n'est plus affiché ; son code
## est gardé (_build_hint, _hint_text, _pad_a) : true pour le remettre.
const SHOW_HINT := false

# --- minutage (s) ---
const RISE := 0.55            # 2.46 : Pinpouin montait depuis le bas (plus utilisé depuis la 2.47)
# [SON CALÉ 2.47] Glissade du splash, calée sur le jingle « titre_start_01 »
# de Léo (joué au même instant que le début de l'intro) : son souffle de vent
# dure ~1 s, puis le « clac / ding » du grappin attaque à 1,075 s (mesuré
# sur le fichier). Pinpouin s'arrête PILE à ce moment-là, visage plein écran.
const GLIDE_START := 0.12     # il entre dans l'écran (par la gauche)
const GLIDE_STOP := 1.075     # il s'arrête = attaque du ding dans titre_start_01
const GLIDE_LEAN := 6.0       # degrés : il se penche en arrière en freinant
const GLIDE_BOUNCE := 34.0    # petit rebond à l'arrêt (unités de référence 1600 × 900)
const SNOW_COUNT := 260       # grains de neige de la gerbe
const SNOW_LIFE := 0.7        # durée de vie d'un grain (s)
const SPLASH_END := 1.9       # fin du splash
const FLIGHT := 0.85          # vol jusqu'à sa place au-dessus du logo
const LOGO_DELAY := 0.3       # le logo commence à monter (après le début du vol)
const LOGO_TIME := 0.6
const PTP_AT := 3.3           # « PRESS TO PLAY » apparaît (rebond)
const HINT_DELAY := 0.5
const PRESS_SHOW := 0.25      # bouton enfoncé, avant le passage au menu
const TO_MENU := 0.8          # le logo va à sa place dans le menu
const BUTTONS_DELAY := 0.6    # les boutons du menu montent un peu après
const BUTTONS_TIME := 0.6
const FRAME_TIME := 0.15      # bandeau : même rythme que l'AnimationTimer de la 1.0

static var already_shown := false

var _menu: Control            # MainScreen
var _t := 0.0                 # temps depuis le début de l'intro
var _press_t := -1.0          # moment de l'appui sur l'accueil (-1 = pas encore)
var _frame := 0
var _frame_t := 0.0
var _bg: ColorRect
var _bust: TextureRect
var _logo: TextureRect
var _ptp: TextureRect
var _hint: Control
var _pp_textures: Array = []  # 3 AtlasTexture du buste (bandeau animé)
var _ptp_up: AtlasTexture
var _ptp_down: AtlasTexture
var _bust_mat: ShaderMaterial
var _target := Rect2()        # place du bloc titre dans le menu (calculée à l'appui)
# [SON CALÉ 2.47] gerbe de neige de la glissade (dessinée derrière Pinpouin)
var _snow: Control
var _snow_grains: Array = []  # [instant d'émission, écart, tirage 0-1, taille en pixels du dessin]
var _snow_draw: Array = []    # grains à dessiner à cette image : [Rect2, Color]


## Ajoute l'intro par-dessus le menu si elle n'a pas encore été jouée.
static func play_once(menu: Control) -> bool:
	if already_shown:
		return false
	already_shown = true
	var intro = load("res://src/screens/AccueilIntro.gd").new()
	intro._menu = menu
	menu.add_child(intro)
	return true


func _ready() -> void:
	name = "AccueilIntro"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # le menu dessous ne reçoit rien
	z_index = 100
	theme = Menu21.theme()   # même police que les menus (texte sous PRESS TO PLAY)
	_bg = ColorRect.new()
	_bg.color = BG
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	# [SON CALÉ 2.47] couche de la gerbe de neige, entre le fond et Pinpouin
	_snow = Control.new()
	_snow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_snow.draw.connect(_draw_snow)
	add_child(_snow)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7   # même gerbe à chaque lancement
	for i in SNOW_COUNT:
		_snow_grains.append([rng.randf_range(GLIDE_START, GLIDE_STOP + 0.03), rng.randf_range(-1.0, 1.0), rng.randf(), [1.0, 1.0, 1.5, 2.0][rng.randi() % 4]])
	# buste (dessiné AVANT le logo : son bas passe derrière, comme en 1.0)
	for p in PP_TEX:
		var at := AtlasTexture.new()
		at.atlas = load(p)
		at.region = BUST
		_pp_textures.append(at)
	_bust = _sprite(_pp_textures[0])
	_bust_mat = ShaderMaterial.new()
	_bust_mat.shader = _fade_shader()
	# bornes du fondu dans les coordonnées de la toile (le shader reçoit l'UV
	# de l'image entière de 256 px) : les 12 dernières lignes du buste
	_bust_mat.set_shader_parameter("v0", (BUST.end.y - 12.0) / 256.0)
	_bust_mat.set_shader_parameter("v1", BUST.end.y / 256.0)
	_bust.material = _bust_mat
	add_child(_bust)
	var lt := AtlasTexture.new()
	lt.atlas = load(LOGO_TEX)
	lt.region = BLOCK
	_logo = _sprite(lt)
	_logo.modulate.a = 0.0
	add_child(_logo)
	_ptp_up = AtlasTexture.new()
	_ptp_up.atlas = load(PTP_UP)
	_ptp_up.region = PTP_REGION
	_ptp_down = AtlasTexture.new()
	_ptp_down.atlas = load(PTP_DOWN)
	_ptp_down.region = PTP_REGION
	_ptp = _sprite(_ptp_up)
	_ptp.modulate.a = 0.0
	add_child(_ptp)
	_build_hint()
	Settings.controls_changed.connect(func(_s): _build_hint())
	# le menu est caché pendant l'intro (il apparaîtra en montant)
	_set_menu_alpha(0.0)
	# [SONS DE LÉO 1.94] jingle de démarrage, une seule fois au lancement du jeu
	# [SON CALÉ 2.47] il part au même instant que l'intro : son ding (1,075 s)
	# tombe pile quand Pinpouin s'arrête de glisser (GLIDE_STOP)
	Sfx.play("titre_start", -3.0, 1.0)
	_update()


## Un TextureRect « pixel art » (net, sans lissage), placé à la main.
func _sprite(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## [DÉMARRAGE 2.46] Le bas du buste s'efface en fondu pendant son vol : le
## dessin d'origine est coupé net en bas (sur l'écran titre, le logo cache
## cette coupure ; sur le splash, c'est le bord de l'écran).
## `fade` = 0 : rien ; 1 : les 12 dernières lignes passent de opaque à
## transparent. v0 / v1 : ces lignes dans l'UV de l'image (texture atlas).
static func _fade_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type canvas_item;
uniform float fade = 0.0;
uniform float v0 = 0.0;
uniform float v1 = 1.0;
void fragment() {
	float k = clamp((UV.y - v0) / max(v1 - v0, 0.0001), 0.0, 1.0);
	COLOR.a *= 1.0 - fade * k;
}
"""
	return s


## Texte sous « PRESS TO PLAY », selon l'appareil utilisé en ce moment.
func _build_hint() -> void:
	if _hint != null and is_instance_valid(_hint):
		_hint.queue_free()
	if not SHOW_HINT:   # [ACCUEIL 2.48] plus de texte sous PRESS TO PLAY
		_hint = null
		return
	var box := HBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 10)
	var f := _f()
	var size := int(round(HINT_SIZE * f))
	match Settings.controls:
		Settings.TOUCH:
			box.add_child(_hint_text("Touche l'écran pour jouer", size))
		Settings.GAMEPAD:
			box.add_child(_hint_text("Appuie sur", size))
			box.add_child(_pad_a(size))
			box.add_child(_hint_text("pour jouer", size))
		_:
			box.add_child(_hint_text("Appuie sur une touche pour jouer", size))
	box.modulate.a = 0.0
	add_child(box)
	_hint = box


func _hint_text(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_font_override("font", load("res://assets/font/DejaVuSans-Bold.ttf"))   # gras, comme sur les maquettes
	l.add_theme_color_override("font_color", Color.WHITE)
	# ombre douce bleu nuit : lisible sur le fond clair de l'accueil
	l.add_theme_color_override("font_shadow_color", Color(18 / 255.0, 22 / 255.0, 46 / 255.0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Pastille verte du bouton A (manette Xbox ; c'est le bouton « valider »).
func _pad_a(size: int) -> Control:
	var p := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(96 / 255.0, 176 / 255.0, 72 / 255.0)
	st.border_color = Color.WHITE
	st.set_border_width_all(3)
	st.set_corner_radius_all(size)
	st.content_margin_left = size * 0.32
	st.content_margin_right = size * 0.32
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = "A"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", int(size * 0.8))
	l.add_theme_color_override("font_color", Color.WHITE)
	p.add_child(l)
	return p


# =============================================================================
#  Animation (tout est recalculé à chaque image : s'adapte à tous les écrans)
# =============================================================================
## Facteur d'échelle de l'écran par rapport à l'écran de référence 1600 × 900.
func _f() -> float:
	var s := size if size.x > 0.0 else get_viewport_rect().size
	return minf(s.x / REF.x, s.y / REF.y)


## Place du bloc titre (Pinpouin + logo) sur l'écran d'accueil, centré avec
## « PRESS TO PLAY » et le texte dessous.
func _accueil_block() -> Rect2:
	var f := _f()
	var k := K_ACCUEIL * f
	var bs := BLOCK.size * k
	var total := bs.y + (PTP_GAP + PTP_REGION.size.y * K_ACCUEIL) * f
	if SHOW_HINT:   # [ACCUEIL 2.48] sans texte, le bloc se recentre sur logo + PRESS TO PLAY
		total += (HINT_GAP + HINT_SIZE * 1.3) * f
	return Rect2(Vector2((size.x - bs.x) / 2.0, (size.y - total) / 2.0), bs)


## Place du buste quand il est « posé » sur un bloc titre `b`.
static func _bust_on(b: Rect2) -> Rect2:
	var k := b.size.x / BLOCK.size.x
	return Rect2(b.position + (BUST.position - BLOCK.position) * k, BUST.size * k)


func _process(delta: float) -> void:
	_t += delta
	_frame_t += delta
	if _frame_t >= FRAME_TIME:   # bandeau qui flotte au vent (3 images)
		_frame_t = 0.0
		_frame = (_frame + 1) % 3
		_bust.texture = _pp_textures[_frame]
	_update()


func _update() -> void:
	var f := _f()
	var block := _accueil_block()
	var landed := _bust_on(block)
	# --- 1. splash : Pinpouin posé sur le bord bas de l'écran ---
	var sk := K_SPLASH * f
	var splash := Rect2(Vector2(size.x / 2.0 - BUST.size.x * sk / 2.0 + SPLASH_DX * f, size.y - BUST.size.y * sk), BUST.size * sk)
	var bust := splash
	var fade := 0.0
	if _t < SPLASH_END:
		# [SON CALÉ 2.47] glisse depuis la gauche sur le bord bas, s'arrête sur
		# le ding (GLIDE_STOP), petit rebond, puis respire (descend d'un pixel
		# du dessin de temps en temps, comme en 2.46)
		bust.position.x = _glide_x(_t, splash, f)
		var ang := _glide_lean(_t)
		# en se penchant, un coin du bas se soulève : on l'enfonce d'autant dans
		# le bord pour que la coupure du dessin reste cachée
		bust.position.y += bust.size.x * 0.5 * sin(deg_to_rad(absf(ang)))
		if _t > GLIDE_STOP + 0.3 and int(_t * 2.2) % 2 == 1:
			bust.position.y += sk
		_bust.pivot_offset = Vector2(bust.size.x * 0.5, bust.size.y * 1.2)   # pivot sous l'écran (bas du corps)
		_bust.rotation = -deg_to_rad(ang)   # négatif = le haut part vers la gauche (en arrière)
		_update_snow(splash, f, sk)
	else:
		_bust.rotation = 0.0
		if not _snow_draw.is_empty():
			_snow_draw.clear()
			_snow.queue_redraw()
		# --- 2. vol jusqu'à sa place, en arc ---
		var u := _t - SPLASH_END
		var g := _ease_in_out(u / FLIGHT)
		bust = Rect2(splash.position.lerp(landed.position, g), splash.size.lerp(landed.size, g))
		bust.position.y -= 160.0 * f * sin(PI * g)
		fade = minf(1.0, u / 0.15) * (1.0 - _ease_out((u - 0.75) / 0.3))
	# --- 3. logo : monte devant lui ---
	var lu := _t - SPLASH_END - LOGO_DELAY
	var logo := block
	logo.position.y += 220.0 * f * (1.0 - _ease_out(lu / LOGO_TIME))
	var logo_a := _ease_out(lu / 0.5)
	# --- 4. passage au menu (après l'appui) ---
	var ptp_a := 1.0
	if _press_t >= 0.0:
		var pu := _t - _press_t - PRESS_SHOW
		var tr := _ease_in_out(pu / TO_MENU)
		if _target.size.x <= 0.0:
			_target = _menu_target()
		logo = Rect2(block.position.lerp(_target.position, tr), block.size.lerp(_target.size, tr))
		bust = _bust_on(logo)
		fade = 0.0
		logo_a = 1.0
		ptp_a = 1.0 - _ease_out(pu / 0.25)
		_bg.color.a = 1.0 - tr                     # le décor du menu apparaît
		var bt := _ease_out((pu - BUTTONS_DELAY) / BUTTONS_TIME)
		_set_menu_alpha(bt, 60.0 * f * (1.0 - bt))
		if pu >= maxf(TO_MENU, BUTTONS_DELAY + BUTTONS_TIME):
			_finish()
			return
	_place(_bust, bust)
	_bust_mat.set_shader_parameter("fade", fade)
	_place(_logo, logo)
	_logo.modulate.a = logo_a
	# --- « PRESS TO PLAY » : rebondit en place, puis le texte de l'appareil ---
	var pk := block.size.x / BLOCK.size.x
	var ptp := Rect2(Vector2(block.position.x + (PTP_REGION.position.x - BLOCK.position.x) * pk, block.end.y + PTP_GAP * f), PTP_REGION.size * pk)
	var pt := _t - PTP_AT
	if pt > 0.0:
		var s := _ease_back(pt / 0.45, 2.2)
		var c := ptp.get_center()
		ptp = Rect2(c - ptp.size * s / 2.0, ptp.size * s)
	_place(_ptp, ptp)
	_ptp.modulate.a = _ease_out(pt / 0.2) * ptp_a
	_ptp.texture = _ptp_down if (_press_t >= 0.0 and _t - _press_t < PRESS_SHOW) else _ptp_up
	if _hint != null and is_instance_valid(_hint):
		var hs := _hint.get_combined_minimum_size()
		_hint.size = hs
		_hint.position = Vector2(ptp.get_center().x - hs.x / 2.0, block.end.y + (PTP_GAP + PTP_REGION.size.y * K_ACCUEIL + HINT_GAP) * f)
		# apparaît, puis respire doucement (0,55 à 1)
		var hu := pt - HINT_DELAY
		var breathe := 0.55 + 0.45 * (0.5 + 0.5 * sin(hu * TAU / 1.8))
		_hint.modulate.a = _ease_out(hu / 0.5) * breathe * ptp_a


# =============================================================================
#  [SON CALÉ 2.47] Glissade du splash et gerbe de neige
# =============================================================================
## Position x du buste pendant la glissade : part hors de l'écran à gauche,
## freine (courbe « ease out ») et s'arrête sur sa place du splash à
## GLIDE_STOP, avec un petit rebond amorti juste après.
func _glide_x(t: float, splash: Rect2, f: float) -> float:
	var from := -splash.size.x - 40.0 * f
	if t < GLIDE_STOP:
		var u := (t - GLIDE_START) / (GLIDE_STOP - GLIDE_START)
		return lerpf(from, splash.position.x, _ease_out(u))
	var a := t - GLIDE_STOP
	return splash.position.x + GLIDE_BOUNCE * f * exp(-a * 9.0) * sin(a * 14.0)


## Inclinaison (degrés, positif = en arrière) : il se penche en freinant (fin de
## la glissade), puis se redresse en oscillant après l'arrêt.
func _glide_lean(t: float) -> float:
	var u := (t - GLIDE_START) / (GLIDE_STOP - GLIDE_START)
	if t < GLIDE_STOP:
		return GLIDE_LEAN * _ease_out((u - 0.55) / 0.45) if u > 0.55 else 0.0
	var a := t - GLIDE_STOP
	return GLIDE_LEAN * exp(-a * 7.0) * cos(a * 13.0)


## Calcule les grains de neige visibles : ils partent de l'arrière du ventre,
## au point de contact avec le bord bas, vers la gauche et le haut, retombent
## et s'effacent. Il y en a plus au freinage (dernières 0,45 s) et une bouffée
## plus haute au moment de l'arrêt. Grains en gros pixels (taille et position
## arrondies au pixel du dessin : style pixel art).
func _update_snow(splash: Rect2, f: float, sk: float) -> void:
	_snow_draw.clear()
	for g in _snow_grains:
		var te: float = g[0]
		var age := _t - te
		if age < 0.0 or age > SNOW_LIFE:
			continue
		var r: float = g[2]   # tirage 0-1 du grain
		var brake := 1.0 if te > GLIDE_STOP - 0.45 else 0.35
		if r > brake:
			continue
		var sp: float = g[1]
		var x0: float = _glide_x(minf(te, GLIDE_STOP), splash, f) + 0.06 * splash.size.x + 60.0 * f * r
		var vx := -(406.0 + 312.0 * absf(sp)) * f
		var vy := -(594.0 + 656.0 * absf(sp)) * f * (1.6 if te > GLIDE_STOP - 0.12 else 1.0)
		var px := x0 + vx * age
		var py := size.y - 4.0 * f + vy * age + 1406.0 * f * age * age
		var q := sk * 0.5   # grille du pixel art
		var sz: float = g[3] * sk
		var col := Color(1.0, 0.98, 0.96) if r < 0.6 else Color(0.84, 0.92, 0.98)
		col.a = 1.0 - age / SNOW_LIFE
		_snow_draw.append([Rect2(Vector2(floorf(px / q) * q, floorf(py / q) * q), Vector2(sz, sz)), col])
	_snow.queue_redraw()


func _draw_snow() -> void:
	for d in _snow_draw:
		var rr: Rect2 = d[0]
		var cc: Color = d[1]
		_snow.draw_rect(rr, cc)


func _place(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size


# =============================================================================
#  Appuis
# =============================================================================
func _input(event: InputEvent) -> void:
	# on « mange » tous les appuis : le menu dessous ne doit pas réagir
	if Settings.is_continue_press(event):
		get_viewport().set_input_as_handled()
		if _press_t >= 0.0:
			return
		if _t < PTP_AT:
			# pendant le splash : on passe directement à l'écran d'accueil
			_t = PTP_AT
		else:
			_press_t = _t
			Sfx.play("ui_ok", -5.0, 1.0)   # même son que les gros boutons jaunes des menus
	elif event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


# =============================================================================
#  Le menu dessous (MainScreen)
# =============================================================================
## Place exacte du bloc titre dans le menu (MainScreen.title_block_rect()).
func _menu_target() -> Rect2:
	if _menu != null and is_instance_valid(_menu) and _menu.has_method("title_block_rect"):
		var r: Rect2 = _menu.title_block_rect()
		if r.size.x > 0.0:
			return Rect2(get_global_transform().affine_inverse() * r.position, r.size / get_global_transform().get_scale())
	return Rect2(Vector2(size.x * 0.3, 0), Vector2(size.x * 0.4, size.x * 0.4 * BLOCK.size.y / BLOCK.size.x))


func _set_menu_alpha(a: float, dy: float = 0.0) -> void:
	if _menu != null and is_instance_valid(_menu) and _menu.has_method("set_intro_alpha"):
		_menu.set_intro_alpha(a, dy)


func _finish() -> void:
	set_process(false)
	_set_menu_alpha(1.0, 0.0)
	if _menu != null and is_instance_valid(_menu) and _menu.has_method("intro_done"):
		_menu.intro_done()
	queue_free()


# --- courbes ---
static func _ease_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


static func _ease_in_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _ease_back(x: float, s: float = 1.7) -> float:
	x = clampf(x, 0.0, 1.0) - 1.0
	return x * x * ((s + 1.0) * x + s) + 1.0
