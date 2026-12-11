extends Node
# =============================================================================
#  TouchScroll.gd — [TACTILE 2.7] défilement au doigt + curseurs au pouce
# -----------------------------------------------------------------------------
#  Demande de l'équipe (11/12) : « sur mobile c'était difficile d'utiliser les
#  slide bar » et « pouvoir slide les menus en posant le doigt sur le texte et
#  en glissant ». Choix validés :
#   - fonctionnement habituel des téléphones : on pose le doigt n'importe où
#     dans une liste (texte, vide OU bouton), on glisse -> la page défile, et
#     le bouton touché au départ n'est PAS pressé ;
#   - un simple appui (sans glisser) reste un appui normal ;
#   - un élan : la page lancée continue puis ralentit toute seule ; un nouvel
#     appui l'arrête ;
#   - sur un curseur : glisser à l'horizontale règle la valeur À PARTIR de sa
#     position (plus de saut à l'endroit touché), glisser à la verticale fait
#     défiler la page ; une bulle montre la valeur au-dessus du doigt ;
#   - curseurs plus gros (rond 48 px, barre 18 px, zone de toucher 64 px de
#     haut) seulement en mode tactile : sur PC rien ne change ;
#   - à la souris (PC), rien ne change : la molette suffit.
#
#  Comment ça marche :
#   Godot transforme chaque toucher en clic souris « émulé »
#   (device = InputEvent.DEVICE_ID_EMULATION). Ce script lit ces clics dans
#   _input(), c'est-à-dire AVANT les boutons et les listes :
#     1. appui    : on note le point de départ, la liste (ScrollContainer) et
#                   le curseur (HSlider) sous le doigt. L'appui sur un curseur
#                   est gardé pour nous (le curseur ne saute pas) ; l'appui
#                   ailleurs passe normalement aux boutons ;
#     2. glisser  : au-delà de DRAG_START px, on décide : défilement de la
#                   liste ou réglage du curseur. Pour un défilement, on
#                   « annule » le bouton appuyé en lui envoyant un relâché
#                   très loin hors de lui (il ne se déclenche donc pas), puis
#                   on garde pour nous tous les mouvements du doigt ;
#     3. relâché  : élan (défilement) ou fin de réglage (curseur).
#   Le défilement tactile propre à Godot est neutralisé (scroll_deadzone
#   immense) pour ne pas défiler deux fois.
#  Rien ici ne touche à la course : on n'agit que si un ScrollContainer ou un
#  HSlider est sous le doigt.
# =============================================================================

## Distance (px de l'écran du jeu) avant de décider entre appui et glisser.
const DRAG_START := 10.0
## Freinage de l'élan : la vitesse est multipliée par e^(-FLING_FRICTION·t).
const FLING_FRICTION := 4.0
## En dessous de cette vitesse (px/s), l'élan s'arrête.
const FLING_MIN_SPEED := 40.0
## Plafond de la vitesse de lancer (px/s), pour éviter les sauts énormes.
const FLING_MAX_SPEED := 6000.0
## Hauteur mini de la zone de toucher d'un curseur en mode tactile (px).
const SLIDER_TOUCH_HEIGHT := 64.0
## Défilement natif de Godot coupé : il ne dépasse jamais cette « zone morte ».
const NATIVE_DEADZONE_OFF := 100000
## Groupes où l'on range les listes et les curseurs rencontrés.
const GROUP_SCROLL := "touch_scroll_lists"
const GROUP_SLIDER := "touch_scroll_sliders"

# --- état du doigt en cours ---------------------------------------------------
var _active := false                  # un doigt est posé et suivi
var _start := Vector2.ZERO            # point de départ (écran du jeu)
var _mode := ""                       # "" = on attend ; "scroll" ; "slider" ; "none"
var _list: ScrollContainer = null     # liste sous le doigt (ou null)
var _slider: HSlider = null           # curseur sous le doigt (ou null)
var _slider_value0 := 0.0             # valeur du curseur au moment du glisser
var _scroll_pos := Vector2.ZERO       # position de défilement en flottant
var _velocity := Vector2.ZERO         # vitesse du doigt (px/s), pour l'élan
var _last_motion_ms := 0              # heure du dernier mouvement
# --- élan après le relâché ------------------------------------------------------
var _fling_list: ScrollContainer = null
var _fling_velocity := Vector2.ZERO
var _fling_pos := Vector2.ZERO
# --- bulle de valeur des curseurs ----------------------------------------------
var _bubble_layer: CanvasLayer = null
var _bubble: PanelContainer = null
var _bubble_label: Label = null


func _ready() -> void:
	# toujours actif, même quand le jeu est en pause (menu pause, options)
	process_mode = Node.PROCESS_MODE_ALWAYS
	# chaque liste / curseur créé plus tard est rangé dans son groupe
	get_tree().node_added.connect(_on_node_added)
	# … et ceux qui existent déjà (écran de départ)
	for n in get_tree().root.find_children("*", "ScrollContainer", true, false):
		_on_node_added(n)
	for n in get_tree().root.find_children("*", "HSlider", true, false):
		_on_node_added(n)
	# tailles des curseurs selon le mode (tactile ou non), et à chaque changement
	Settings.controls_changed.connect(func(_c): _apply_slider_sizes())
	_apply_slider_sizes()


## Range chaque liste et chaque curseur dans son groupe dès qu'il apparaît.
func _on_node_added(n: Node) -> void:
	if n is ScrollContainer:
		n.add_to_group(GROUP_SCROLL)
		# défilement natif de Godot coupé : c'est ce script qui défile
		(n as ScrollContainer).scroll_deadzone = NATIVE_DEADZONE_OFF
	elif n is HSlider:
		n.add_to_group(GROUP_SLIDER)
		_size_slider(n as HSlider, _is_touch())


func _is_touch() -> bool:
	return Settings.controls == Settings.TOUCH


## Curseurs plus gros en mode tactile : thème commun (rond, barre) + hauteur
## mini de chaque curseur (zone de toucher). Hors tactile : tailles d'avant.
func _apply_slider_sizes() -> void:
	var touch := _is_touch()
	Menu21.set_touch_sliders(touch)
	for s in get_tree().get_nodes_in_group(GROUP_SLIDER):
		_size_slider(s, touch)


func _size_slider(s: HSlider, touch: bool) -> void:
	# la hauteur d'origine est gardée dans une méta, pour la remettre sur PC
	if not s.has_meta("touch_orig_h"):
		s.set_meta("touch_orig_h", s.custom_minimum_size.y)
	var orig: float = s.get_meta("touch_orig_h")
	s.custom_minimum_size.y = maxf(orig, SLIDER_TOUCH_HEIGHT) if touch else orig


# =============================================================================
#  Lecture des touchers (clics émulés), avant les boutons
# =============================================================================
func _input(event: InputEvent) -> void:
	# seulement les clics « émulés » d'un toucher : la vraie souris n'est pas
	# concernée (choix : sur PC, la molette suffit)
	if not (event is InputEventMouse) or event.device != InputEvent.DEVICE_ID_EMULATION:
		return
	# nos propres événements d'annulation (_cancel_press) : on ne les relit pas
	if event.has_meta("touch_scroll_cancel"):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_on_press(event.position)
		else:
			_on_release()
	elif event is InputEventMouseMotion and _active:
		_on_motion(event)


func _on_press(pos: Vector2) -> void:
	_fling_list = null            # un nouvel appui arrête l'élan
	_active = false
	_mode = ""
	_list = _find_list(pos)
	_slider = _find_slider(pos)
	if _list == null and _slider == null:
		return                    # rien à faire défiler ni à régler : appui normal
	_active = true
	_start = pos
	_velocity = Vector2.ZERO
	_last_motion_ms = Time.get_ticks_msec()
	if _slider != null:
		# l'appui ne va PAS au curseur : il ne saute plus à l'endroit touché
		get_viewport().set_input_as_handled()


func _on_motion(ev: InputEventMouseMotion) -> void:
	var d: Vector2 = ev.position - _start
	if _mode == "":
		if d.length() < DRAG_START:
			# pas encore décidé ; si l'appui est à nous (curseur), le mouvement aussi
			if _slider != null:
				get_viewport().set_input_as_handled()
			return
		_decide(d)
	match _mode:
		"scroll":
			_scroll_by(ev.relative)
			get_viewport().set_input_as_handled()
		"slider":
			_slide_to(d.x)
			get_viewport().set_input_as_handled()
		_:
			pass


## Premier vrai glisser : défilement ou réglage du curseur ?
func _decide(d: Vector2) -> void:
	var horizontal := absf(d.x) >= absf(d.y)
	if _slider != null and horizontal:
		_mode = "slider"
		_slider_value0 = _slider.value
		_slider.emit_signal("drag_started")   # comme un vrai glisser (sons, sauvegarde)
		_show_bubble()
		return
	if _list != null and _list_can_scroll(_list, horizontal):
		_mode = "scroll"
		_scroll_pos = Vector2(_list.scroll_horizontal, _list.scroll_vertical)
		if _slider == null:
			# le bouton (ou autre) appuyé au départ ne doit pas se déclencher
			_cancel_press.call_deferred()
		return
	_mode = "none"
	if _slider != null:
		_active = false           # glisser vertical sur un curseur sans liste : rien


## Annule l'appui en cours dans les menus : un mouvement puis un relâché très
## loin, hors de tout bouton. Le bouton touché voit le doigt partir hors de lui
## et ne se déclenche pas (comme sur un téléphone).
func _cancel_press() -> void:
	var far := Vector2(-100000, -100000)
	var mm := InputEventMouseMotion.new()
	mm.position = far
	mm.global_position = far
	mm.button_mask = MOUSE_BUTTON_MASK_LEFT
	# « émulé » comme un toucher : sinon Settings croirait à une vraie souris
	# et repasserait le jeu en mode clavier
	mm.device = InputEvent.DEVICE_ID_EMULATION
	mm.set_meta("touch_scroll_cancel", true)
	get_viewport().push_input(mm)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = false
	mb.device = InputEvent.DEVICE_ID_EMULATION
	mb.position = far
	mb.global_position = far
	mb.set_meta("touch_scroll_cancel", true)
	get_viewport().push_input(mb)


func _on_release() -> void:
	if not _active:
		return
	var mode := _mode
	_active = false
	_mode = ""
	match mode:
		"scroll":
			get_viewport().set_input_as_handled()   # le relâché ne clique rien
			# élan : seulement si le doigt bougeait encore au moment du relâché
			if Time.get_ticks_msec() - _last_motion_ms < 100 and _velocity.length() > FLING_MIN_SPEED:
				_fling_list = _list
				_fling_velocity = _velocity.limit_length(FLING_MAX_SPEED)
				_fling_pos = _scroll_pos
		"slider":
			get_viewport().set_input_as_handled()
			_slider.emit_signal("drag_ended", not is_equal_approx(_slider.value, _slider_value0))
			_hide_bubble()
		_:
			if _slider != null:
				# simple appui sur un curseur : rien (pas de saut de valeur)
				get_viewport().set_input_as_handled()


# =============================================================================
#  Défilement et élan
# =============================================================================
func _scroll_by(rel: Vector2) -> void:
	if not is_instance_valid(_list):
		return
	# le mouvement du doigt, ramené à l'échelle de la liste
	var local_rel: Vector2 = _list.get_global_transform_with_canvas().affine_inverse().basis_xform(rel)
	# vitesse lissée (pour l'élan), en px/s
	var now := Time.get_ticks_msec()
	var dt := maxf((now - _last_motion_ms) / 1000.0, 1.0 / 240.0)
	_last_motion_ms = now
	_velocity = _velocity.lerp(-local_rel / dt, 0.4)
	_scroll_pos -= local_rel
	_scroll_pos = _apply_scroll(_list, _scroll_pos)


## Écrit la position dans la liste (bornée) et renvoie la position bornée.
func _apply_scroll(s: ScrollContainer, p: Vector2) -> Vector2:
	var vb := s.get_v_scroll_bar()
	var hb := s.get_h_scroll_bar()
	if s.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		p.y = clampf(p.y, 0.0, maxf(vb.max_value - vb.page, 0.0))
		s.scroll_vertical = int(round(p.y))
	if s.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		p.x = clampf(p.x, 0.0, maxf(hb.max_value - hb.page, 0.0))
		s.scroll_horizontal = int(round(p.x))
	return p


func _process(delta: float) -> void:
	if _fling_list == null:
		return
	if not is_instance_valid(_fling_list) or not _fling_list.is_visible_in_tree():
		_fling_list = null
		return
	var before := _fling_pos
	_fling_pos = _apply_scroll(_fling_list, _fling_pos + _fling_velocity * delta)
	_fling_velocity *= exp(-FLING_FRICTION * delta)
	# arrêt : trop lent, ou bloqué au bout de la liste
	if _fling_velocity.length() < FLING_MIN_SPEED or before.is_equal_approx(_fling_pos):
		_fling_list = null


# =============================================================================
#  Curseurs : réglage relatif + bulle de valeur
# =============================================================================
## dx = déplacement horizontal du doigt depuis l'appui (écran du jeu).
func _slide_to(dx: float) -> void:
	if not is_instance_valid(_slider):
		return
	# largeur utile de la piste, à l'échelle du curseur (moins le rond)
	var scale_x: float = _slider.get_global_transform_with_canvas().get_scale().x
	var grab_w: float = _slider.get_theme_icon("grabber").get_width() if _slider.has_theme_icon("grabber") else 0.0
	var usable: float = maxf((_slider.size.x - grab_w) * scale_x, 1.0)
	var span: float = _slider.max_value - _slider.min_value
	_slider.value = clampf(_slider_value0 + dx / usable * span, _slider.min_value, _slider.max_value)
	_update_bubble()


func _show_bubble() -> void:
	if _bubble == null:
		_bubble_layer = CanvasLayer.new()
		_bubble_layer.layer = 120            # au-dessus des menus
		add_child(_bubble_layer)
		_bubble = PanelContainer.new()
		_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bubble.theme = Menu21.theme()
		_bubble.add_theme_stylebox_override("panel", Menu21.theme().get_stylebox("panel", "TooltipPanel"))
		_bubble_label = Label.new()
		_bubble_label.add_theme_font_override("font", Menu21.FONT_BOLD)
		_bubble_label.add_theme_font_size_override("font_size", 22)
		_bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_bubble.add_child(_bubble_label)
		_bubble_layer.add_child(_bubble)
	_bubble.visible = true
	_update_bubble()


func _hide_bubble() -> void:
	if _bubble != null:
		_bubble.visible = false


## Texte et place de la bulle : au-dessus du rond du curseur.
func _update_bubble() -> void:
	if _bubble == null or not _bubble.visible or not is_instance_valid(_slider):
		return
	_bubble_label.text = _slider_text(_slider)
	_bubble.reset_size()
	var xf := _slider.get_global_transform_with_canvas()
	var ratio: float = 0.0
	if _slider.max_value > _slider.min_value:
		ratio = (_slider.value - _slider.min_value) / (_slider.max_value - _slider.min_value)
	var grab_w: float = _slider.get_theme_icon("grabber").get_width() if _slider.has_theme_icon("grabber") else 0.0
	var local := Vector2(grab_w * 0.5 + ratio * (_slider.size.x - grab_w), 0.0)
	var p: Vector2 = xf * local
	# au-dessus du doigt (le pouce cache le curseur), sans sortir de l'écran
	var vp := get_viewport().get_visible_rect().size
	var pos := p - Vector2(_bubble.size.x * 0.5, _bubble.size.y + 70.0)
	pos.x = clampf(pos.x, 4.0, vp.x - _bubble.size.x - 4.0)
	pos.y = maxf(pos.y, 4.0)
	_bubble.position = pos


## Le texte de la valeur : celui de l'étiquette du curseur si elle existe
## (Menu21.slider_value_label : « <nom>_Valeur », ou l'étiquette juste avant
## dans l'éditeur), sinon un pourcentage ou le nombre.
func _slider_text(s: HSlider) -> String:
	var parent := s.get_parent()
	if parent != null:
		var named := parent.get_node_or_null(str(s.name) + "_Valeur")
		if named is Label:
			return (named as Label).text
		var i := s.get_index()
		if i > 0 and parent.get_child(i - 1) is Label:
			var t: String = (parent.get_child(i - 1) as Label).text
			# « Taille de l'interface : 130 % » -> « 130 % » (la partie après « : »)
			if t.contains(":"):
				return t.get_slice(":", t.get_slice_count(":") - 1).strip_edges()
			# étiquette courte qui contient déjà la valeur (éditeur : « Pente 12° »)
			if t.length() <= 24 and _has_digit(t):
				return t
	if s.min_value == 0.0 and s.max_value == 1.0:
		return "%d %%" % int(round(s.value * 100.0))
	return str(snappedf(s.value, s.step if s.step > 0.0 else 0.01))


# =============================================================================
#  Recherche de la liste / du curseur sous le doigt
# =============================================================================
func _has_digit(t: String) -> bool:
	for c in t:
		if c >= "0" and c <= "9":
			return true
	return false


## La liste la plus « profonde » (la plus imbriquée) sous le point, qui peut
## défiler dans au moins un sens.
func _find_list(pos: Vector2) -> ScrollContainer:
	var best: ScrollContainer = null
	var best_depth := -1
	for n in get_tree().get_nodes_in_group(GROUP_SCROLL):
		var s := n as ScrollContainer
		if s == null or not s.is_visible_in_tree():
			continue
		if not (_list_can_scroll(s, true) or _list_can_scroll(s, false)):
			continue
		if not _has_point(s, pos):
			continue
		var depth := _depth(s)
		if depth > best_depth:
			best = s
			best_depth = depth
	return best


## Le curseur sous le point (visible, réglable).
func _find_slider(pos: Vector2) -> HSlider:
	for n in get_tree().get_nodes_in_group(GROUP_SLIDER):
		var s := n as HSlider
		if s == null or not s.is_visible_in_tree() or not s.editable:
			continue
		if s.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if _has_point(s, pos):
			return s
	return null


## La liste peut-elle défiler dans ce sens (contenu plus grand que la vue) ?
func _list_can_scroll(s: ScrollContainer, horizontal: bool) -> bool:
	if horizontal:
		if s.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
			return false
		var hb := s.get_h_scroll_bar()
		return hb.max_value - hb.page > 0.5
	if s.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
		return false
	var vb := s.get_v_scroll_bar()
	return vb.max_value - vb.page > 0.5


## Le point (écran du jeu) est-il dans le rectangle du contrôle ?
func _has_point(c: Control, pos: Vector2) -> bool:
	var local: Vector2 = c.get_global_transform_with_canvas().affine_inverse() * pos
	return Rect2(Vector2.ZERO, c.size).has_point(local)


func _depth(n: Node) -> int:
	var d := 0
	while n != null:
		d += 1
		n = n.get_parent()
	return d
