extends CanvasLayer
# =============================================================================
#  TouchControls.gd — [MOBILE] boutons tactiles à l'écran (autoload)
# -----------------------------------------------------------------------------
#  - Chargé en autoload : présent dans TOUS les niveaux sans toucher aux scènes.
#  - Visible seulement si : schéma de contrôle = TOUCH (cf. Settings.gd), un
#    pingouin est présent (on est dans un niveau, pas dans un menu) et le jeu
#    n'est pas en pause.
#  - Multi-touch : chaque doigt est suivi par son index, on peut glisser à
#    droite tout en sautant / grappinant.
#  - Les boutons "appuient" directement sur les actions existantes de
#    l'InputMap (move_left, jump, hook...) via Input.action_press(), donc
#    TOUT le code du joueur et des états reste inchangé.
#  - Aucun nouvel asset : les boutons sont dessinés en code (_draw).
#
#  Disposition (écran de référence 1024 x 720, paysage) — [BOUTONS v2, 13/11] :
#    gauche : ◀ ▶ (avancer / reculer), au-dessus ↺ ↻ (rotation en l'air)
#    droite : PUMP dans le coin (le plus accessible au pouce, c'est le bouton
#             le plus utilisé), SAUT juste au-dessus, GRAPPIN à gauche du
#             PUMP, FIGURE un peu plus loin ; pause en haut à droite.
#    (proposition de l'équipe : "Pump dans le coin, Jump juste au-dessus")
#
#  GRAPPIN = mini-joystick :
#    - simple tap / appui  -> tir dans la direction par défaut (avant-haut)
#    - appui + glissé      -> tir dans la direction du glissé
#    Pour laisser le temps de glisser, le tir part quand le doigt a glissé de
#    AIM_DEADZONE px, ou au plus tard après AIM_DELAY secondes.
#    Maintenir le doigt = rester accroché (comme la touche Espace).
#
#  TIRER (action "pull") — [BOUTONS v2] plus de bouton séparé :
#    avant, il fallait maintenir GRAPPIN ET appuyer sur TIRER, deux doigts
#    sur la même zone : en pratique impossible, d'où "TIRER ne marche pas".
#    Maintenant, une fois ACCROCHÉ, on glisse le doigt LOIN du bouton GRAPPIN
#    (au-delà de PULL_DISTANCE) : on "tire sur la corde". Un cercle pointillé
#    montre la distance à franchir, la corde-flèche devient orange quand on tire.
#    Un petit glissé de visée (< PULL_DISTANCE) ne tire donc jamais par erreur.
#
#  [GRAPPIN TACTILE 1.11] TOUCHER L'ÉCRAN = VISER LÀ (retour de test de la 1.8 :
#  « le grappin sur mobile est bloqué à 45°, ça pénalise fortement le jeu ») :
#    - toucher n'importe où dans la zone de jeu (hors boutons) lance le
#      grappin VERS LE POINT TOUCHÉ (on vise directement la prise du doigt) ;
#    - maintenir le doigt = rester accroché ; relâcher = se décrocher ;
#    - une fois accroché, glisser ce doigt loin du point touché (au-delà de
#      PULL_DISTANCE) = TIRER sur la corde, comme avec le bouton ;
#    - une petite cible marque le point touché.
#    Le bouton GRAPPIN (tap = avant-haut, glissé = direction) reste disponible.
#    Réglable : free_aim_enabled (désactivé = comportement 1.10).
# =============================================================================

const AIM_DEADZONE = 28.0   # px de glissé avant de considérer qu'on vise
const AIM_DELAY = 0.12      # s : délai max avant de tirer sans visée
const BUTTON_ALPHA = 0.45   # transparence des boutons au repos
const PULL_DISTANCE = 90.0  # [BOUTONS v2] glissé (px) depuis GRAPPIN pour "tirer"
const PULL_RELEASE = 70.0   # [BOUTONS v2] en dessous : on arrête de tirer (hystérésis)

# Description des boutons : position (repère 1024x720), rayon, action, libellé.
# "slide" = on peut glisser le doigt d'un bouton de ce groupe à l'autre (◀ ▶).
var _buttons := [
	{"id": "left",   "pos": Vector2(100, 610), "r": 62, "action": "move_left",      "label": "",        "icon": "left",  "slide": true},
	{"id": "right",  "pos": Vector2(250, 610), "r": 62, "action": "move_right",     "label": "",        "icon": "right", "slide": true},
	{"id": "rot_l",  "pos": Vector2(100, 465), "r": 46, "action": "rotate_trigo",   "label": "",        "icon": "rot_l", "slide": true},
	{"id": "rot_r",  "pos": Vector2(250, 465), "r": 46, "action": "rotate_horaire", "label": "",        "icon": "rot_r", "slide": true},
	{"id": "pump",   "pos": Vector2(925, 615), "r": 74, "action": "pump",           "label": "PUMP",    "icon": "",      "slide": false},
	{"id": "jump",   "pos": Vector2(925, 450), "r": 60, "action": "jump",           "label": "SAUT",    "icon": "",      "slide": false},
	{"id": "hook",   "pos": Vector2(765, 640), "r": 62, "action": "hook",           "label": "GRAPPIN", "icon": "",      "slide": false},
	{"id": "trix",   "pos": Vector2(625, 655), "r": 44, "action": "trix",           "label": "FIGURE",  "icon": "",      "slide": false},
	{"id": "pause",  "pos": Vector2(980, 44),  "r": 30, "action": "ui_cancel",      "label": "II",      "icon": "",      "slide": false},
]

var _fingers := {}          # index du doigt -> id du bouton tenu
var _pressed_count := {}    # id du bouton -> nb de doigts dessus
var _hook_finger := -1      # doigt qui tient le bouton GRAPPIN
var _hook_origin := Vector2.ZERO
var _hook_time := 0.0
var _hook_fired := false
var _aim_vec := Vector2.ZERO  # pour dessiner la flèche de visée
var _pulling := false         # [BOUTONS v2] "pull" appuyé via le glissé du doigt
var _free_hook := false       # [GRAPPIN TACTILE 1.11] le doigt du grappin vise un point de l'écran
var free_aim_enabled := true  # [GRAPPIN TACTILE 1.11] toucher la zone de jeu = grappin vers ce point
var _canvas: Control          # nœud qui dessine tous les boutons
var _font: Font
# [MODE ENFANT 1.23] en mode enfant, le bouton pause doit être TENU un moment
# (le test enfant ouvrait la pause en tapotant, puis repartait au menu des
# niveaux malgré la double confirmation). Un anneau se remplit pendant l'appui.
const KID_PAUSE_HOLD = 1.0    # s d'appui pour ouvrir la pause en mode enfant
var _pause_finger := -1       # doigt posé sur le bouton pause (mode enfant)
var _pause_hold := 0.0        # temps d'appui écoulé
# [ZOOM LIBRE 1.72] Pincer à deux doigts dans la zone de jeu (option « Zoom
# libre ») : écarter = plus près, rapprocher = plus loin. Le 1er doigt posé
# dans la zone de jeu lance le grappin (comme avant) ; si un 2e doigt s'y pose
# moins de PINCH_WINDOW s après, c'était un pincement : on relâche le grappin
# et les deux doigts règlent le zoom (Settings.zoom_factor).
const PINCH_WINDOW := 0.3
var _pinch := {}              # index du doigt -> position (repère de référence)
var _pinch_d0 := 0.0          # écart des deux doigts au début du pincement
var _pinch_f0 := 1.0          # facteur de zoom au début du pincement
var _free_hook_ms := 0        # heure (ms) du dernier « grappin libre »
# [ZOOM 2.37] Barre de zoom (voir la section « BARRE DE ZOOM » plus bas)
var _zb_finger := -1          # doigt posé sur la barre (-1 = aucun)
var _zb_tap_ms := -10000      # heure (ms) du dernier appui sur la barre (double appui)
var _zb_release_ms := -10000  # heure (ms) où le doigt a quitté la barre (fondu)
var _free_hook_pos := Vector2.ZERO


func _ready() -> void:
	layer = 50                                  # au-dessus du jeu et de l'UI
	process_mode = Node.PROCESS_MODE_ALWAYS      # pour se cacher pendant la pause
	_font = ThemeDB.fallback_font
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE  # ne bloque jamais les menus
	_canvas.draw.connect(_draw_buttons)
	add_child(_canvas)
	Settings.controls_changed.connect(func(_s): _release_all())
	_classic_buttons = _buttons.duplicate(true)   # [TACTILE 2.2] schéma classique gardé
	visible = false


# --- Visibilité ---------------------------------------------------------------
func _should_show() -> bool:
	return Settings.controls == Settings.TOUCH \
		and not get_tree().paused \
		and get_tree().get_first_node_in_group("player") != null


func _process(delta: float) -> void:
	var show := _should_show()
	if show != visible:
		visible = show
		if not show:
			_release_all()  # on ne laisse jamais une action "coincée"
	if not visible:
		return
	_update_scheme()        # [TACTILE 2.2] classique / nouveau / enfant
	if _scheme != "classic":
		_ctx = _context()   # [TACTILE 2.2] ce que fait Pinpouin en ce moment
		_update_spin(delta)
		_icons_update(delta)   # [BOUTONS 2.42] animations et fondus des icônes

	# [BOUTONS v2] l'état accroché peut changer sans que le doigt bouge
	if _hook_finger != -1:
		_update_pull(_aim_vec.length())
	elif _pulling:
		_update_pull(0.0)

	# [MODE ENFANT 1.23] appui long sur pause : ouvre le menu au bout d'1 s
	if _pause_finger != -1:
		_pause_hold += delta
		if _pause_hold >= KID_PAUSE_HOLD:
			_pause_finger = -1
			var ev := InputEventAction.new()
			ev.action = "ui_cancel"
			ev.pressed = true
			Input.parse_input_event(ev)

	# GRAPPIN : tir différé si le doigt n'a pas (encore) glissé
	if _hook_finger != -1 and not _hook_fired:
		_hook_time += delta
		if _hook_time >= AIM_DELAY:
			_fire_hook(Vector2.ZERO)
	_canvas.queue_redraw()


# --- Entrées tactiles ---------------------------------------------------------
func _input(event: InputEvent) -> void:
	# Le tout premier toucher doit déjà fonctionner : Godot appelle _input()
	# des autoloads du DERNIER au premier, donc on reçoit l'événement AVANT
	# Settings -> on bascule nous-mêmes en mode TOUCH, puis on teste
	# _should_show() (et pas `visible`, mis à jour seulement dans _process).
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		Settings.controls = Settings.TOUCH
	# [TEST ENFANT 1.22] BUG trouvé par le bot « enfant » : un doigt posé
	# (grappin lancé, ▶ tenu…) au moment où le jeu se met en pause (carte
	# d'aide, panneau du tuto, menu pause) était relevé PENDANT la pause.
	# Ce relâchement était ignoré (boutons cachés) : à la reprise, le grappin
	# ou la flèche restait « tenu » tout seul. Désormais, un doigt qu'on
	# connaît est TOUJOURS relâché, même boutons cachés. On ne « mange » pas
	# l'événement : la carte d'aide / le menu pause le reçoivent quand même.
	if event is InputEventScreenTouch and not event.pressed and _fingers.has(event.index) and not _should_show():
		_finger_up(event.index)
		return
	if event is InputEventScreenTouch and not event.pressed and event.index == _joy_finger and not _should_show():
		_joy_up()   # [TACTILE 2.2] même précaution pour le joystick
		return
	# [ZOOM 2.37] doigt de la barre de zoom relevé : toujours traité (même
	# boutons cachés, comme les autres doigts : rien ne reste « tenu »)
	if event is InputEventScreenTouch and not event.pressed and event.index == _zb_finger:
		_zb_finger = -1
		_zb_release_ms = Time.get_ticks_msec()
		get_viewport().set_input_as_handled()
		return
	if not _should_show():
		return
	# [ZOOM 2.37] barre de zoom : appui dessus, ou glissé du doigt qui la tient
	if _zoom_bar_input(event):
		get_viewport().set_input_as_handled()
		return
	# [ZOOM LIBRE 1.72] doigts d'un pincement en cours
	if _pinch_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		var pos := _to_reference(event.position)
		if event.pressed:
			var b = _button_at(pos)
			# [GRAPPIN 1.44] retour de Léo : « des fois le grappin part vers
			# l'arrière ». Cause trouvée : un pouce qui rate de peu un bouton
			# de GAUCHE (◀ ▶ ↺ ↻, ou l'espace entre eux) touchait la « zone de
			# jeu » : le grappin partait vers ce point, donc DERRIÈRE et sous
			# Pinpouin. Maintenant, tout le pavé de gauche appartient aux
			# boutons : un toucher dedans prend le bouton le plus proche et ne
			# lance jamais le grappin.
			if b == null and _scheme == "classic":
				b = _left_pad_button(pos)
			# [TACTILE 2.2] tiers gauche de l'écran : le joystick apparaît sous le pouce
			if b == null and _scheme == "v3" and _joy_finger == -1 and _in_joy_zone(pos) and not _blocked_by_ui(pos):
				_joy_down(event.index, pos)
				get_viewport().set_input_as_handled()
				return
			if b != null:
				_finger_down(event.index, b, pos)
				get_viewport().set_input_as_handled()
			elif free_aim_enabled and _hook_finger == -1 and not PhysicsTuner.covers(pos) and not _blocked_by_ui(pos):
				# [GRAPPIN TACTILE 1.11] toucher hors des boutons : grappin vers là
				_free_hook_down(event.index, pos)
				get_viewport().set_input_as_handled()
		elif event.index == _joy_finger:
			_joy_up()   # [TACTILE 2.2]
			get_viewport().set_input_as_handled()
		elif _fingers.has(event.index):
			_finger_up(event.index)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _joy_finger:
		_joy_move(_to_reference(event.position))   # [TACTILE 2.2]
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		var pos := _to_reference(event.position)
		var held = _get_button(_fingers[event.index])
		if event.index == _hook_finger and _free_hook:
			# [GRAPPIN TACTILE 1.11] le tir est déjà parti vers le point touché :
			# le glissé ne sert plus qu'à TIRER sur la corde (glisser loin)
			_aim_vec = pos - _hook_origin
			_update_pull(_aim_vec.length())
		elif event.index == _hook_finger:
			_update_hook_aim(pos)
		# [TEST ENFANT 1.22] BUG trouvé par le bot « enfant » : un doigt
		# « grappin libre » dont le rôle a été repris par un 2e doigt posé sur
		# le bouton GRAPPIN n'a pas de bouton (dictionnaire vide) -> l'accès à
		# .slide plantait (des centaines d'erreurs par partie). get() = sûr.
		elif held.get("slide", false):
			# glisser d'un bouton à l'autre (ex. de ◀ à ▶) sans relever le doigt
			var b = _button_at(pos)
			if b != null and b.slide and b.id != held.id:
				_finger_up(event.index)
				_finger_down(event.index, b, pos)
		get_viewport().set_input_as_handled()


func _finger_down(index: int, b: Dictionary, pos: Vector2) -> void:
	_fingers[index] = b.id
	_pressed_count[b.id] = _pressed_count.get(b.id, 0) + 1
	if b.id == "pause" and Settings.kid_mode:
		# [MODE ENFANT 1.23] pas tout de suite : il faut tenir (voir _process)
		_pause_finger = index
		_pause_hold = 0.0
	elif b.id == "pause":
		# Le menu pause écoute "ui_cancel" : on simule l'appui sur Échap.
		var ev := InputEventAction.new()
		ev.action = "ui_cancel"
		ev.pressed = true
		Input.parse_input_event(ev)
	elif b.id == "hook":
		_hook_finger = index
		_free_hook = false   # [TEST ENFANT 1.22] le bouton reprend la main sur un éventuel « grappin libre »
		_hook_origin = pos
		_hook_time = 0.0
		_hook_fired = false
		_aim_vec = Vector2.ZERO
	elif b.id == "act":
		# [TACTILE 2.2] bouton du haut : SAUT, FIGURE ou TIRER selon le moment ;
		# on retient l'action appuyée pour relâcher la même (même si l'état change)
		var act := _act_action()
		_act_by_finger[index] = act
		if act != "":
			Input.action_press(act)
	else:
		for a in b.get("actions", [b.action]):   # [TACTILE 2.2] ▶ du mode enfant = avancer + PUMP
			Input.action_press(a)


# [GRAPPIN TACTILE 1.11] Doigt posé dans la zone de jeu : on calcule la
# direction pingouin -> point touché DANS LE MONDE (la caméra peut être
# dézoomée ou décalée vers l'avant) et on tire tout de suite.
func _free_hook_down(index: int, pos: Vector2) -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return
	# repère écran -> repère du monde : inverse de la transformation de la caméra
	var world_point: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * pos
	var aim: Vector2 = world_point - player.global_position
	if aim.length() < 1.0:
		return
	_fingers[index] = "hook_free"
	_free_hook_ms = Time.get_ticks_msec()   # [ZOOM LIBRE 1.72]
	_free_hook_pos = pos
	_hook_finger = index
	_hook_origin = pos
	_free_hook = true
	_aim_vec = Vector2.ZERO
	_fire_hook(aim.normalized())


# [ZOOM LIBRE 1.72] Gère les pincements ; renvoie vrai si l'événement a servi.
func _pinch_input(event: InputEvent) -> bool:
	# [ZOOM 2.37] pincer marche aussi quand la barre de zoom est affichée
	#   avant : « if not Settings.free_zoom: »
	if not Settings.free_zoom_active():
		_pinch.clear()
		return false
	if event is InputEventScreenTouch:
		var pos := _to_reference(event.position)
		if event.pressed:
			if _pinch.size() >= 2:
				return false
			# 2e doigt dans la zone de jeu juste après un « grappin libre »
			var in_play := _button_at(pos) == null and _left_pad_button(pos) == null and not PhysicsTuner.covers(pos) and not _blocked_by_ui(pos) \
				and not (_scheme == "v3" and _in_joy_zone(pos))   # [TACTILE 2.2]
			if in_play and _free_hook and _hook_finger != -1 and _fingers.get(_hook_finger, "") == "hook_free" \
					and Time.get_ticks_msec() - _free_hook_ms <= int(PINCH_WINDOW * 1000.0):
				var first := _hook_finger
				var first_pos := _free_hook_pos + _aim_vec
				_finger_up(first)          # on relâche le grappin parti par erreur
				_pinch[first] = first_pos
				_pinch[event.index] = pos
				_pinch_d0 = maxf(first_pos.distance_to(pos), 20.0)
				_pinch_f0 = Settings.zoom_factor
				return true
			return false
		if _pinch.has(event.index):
			_pinch.clear()             # un doigt relevé : fin du pincement
			return true
		return false
	if event is InputEventScreenDrag and _pinch.has(event.index):
		_pinch[event.index] = _to_reference(event.position)
		if _pinch.size() == 2:
			var p: Array = _pinch.values()
			var d: float = maxf((p[0] as Vector2).distance_to(p[1]), 20.0)
			Settings.zoom_factor = clampf(_pinch_f0 * d / _pinch_d0, Settings.ZOOM_FACTOR_MIN, Settings.ZOOM_FACTOR_MAX)
		return true
	return false


func _finger_up(index: int) -> void:
	var id = _fingers[index]
	if id == "hook_free":
		# [GRAPPIN TACTILE 1.11] doigt relevé : on se décroche (comme le bouton)
		_fingers.erase(index)
		# [TEST ENFANT 1.22] si un autre doigt a repris le grappin (bouton
		# GRAPPIN posé pendant ce temps), c'est lui qui commande désormais :
		# relever l'ancien doigt ne doit pas le décrocher.
		if _hook_finger != index:
			return
		_hook_finger = -1
		_free_hook = false
		_aim_vec = Vector2.ZERO
		_update_pull(0.0)
		_release_hook_deferred()
		return
	_fingers.erase(index)
	if index == _pause_finger:
		_pause_finger = -1   # [MODE ENFANT 1.23] relâché trop tôt : pas de pause
	_pressed_count[id] = max(0, _pressed_count.get(id, 1) - 1)
	var b = _get_button(id)
	if id == "hook":
		if not _hook_fired:
			_fire_hook(Vector2.ZERO)  # tap très court : on tire quand même
		_hook_finger = -1
		_aim_vec = Vector2.ZERO
		_update_pull(0.0)  # [BOUTONS v2] on arrête de tirer
		# relâché à la frame suivante, pour que "just_pressed" ait été vu
		_release_hook_deferred()
	elif id == "act":
		# [TACTILE 2.2] on relâche l'action appuyée par CE doigt
		var act: String = _act_by_finger.get(index, "")
		_act_by_finger.erase(index)
		if act != "" and not act in _act_by_finger.values():
			Input.action_release(act)
	elif id != "pause" and _pressed_count[id] == 0:
		for a in b.get("actions", [b.action]):
			Input.action_release(a)


func _release_hook_deferred() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if _hook_finger == -1:
		Input.action_release("hook")
		Settings.touch_aim = Vector2.ZERO


func _update_hook_aim(pos: Vector2) -> void:
	var d := pos - _hook_origin
	_aim_vec = d
	_update_pull(d.length())
	if d.length() >= AIM_DEADZONE:
		# Visée : la direction du glissé est transmise au joueur
		# (Player._get_aim_direction() lit Settings.touch_aim en mode TOUCH).
		Settings.touch_aim = d.normalized()
		if not _hook_fired:
			_fire_hook(d.normalized())


# [BOUTONS v2] Tirer = glisser loin, seulement quand le grappin est accroché.
func _update_pull(drag_length: float) -> void:
	var player = get_tree().get_first_node_in_group("player")
	var hooked: bool = player != null and player.chain.hooked
	var want := hooked and (drag_length >= PULL_DISTANCE or (_pulling and drag_length >= PULL_RELEASE))
	if want and not _pulling:
		Input.action_press("pull")
	elif not want and _pulling:
		Input.action_release("pull")
	_pulling = want


func _fire_hook(aim: Vector2) -> void:
	_hook_fired = true
	Settings.touch_aim = aim
	Input.action_press("hook")


func _release_all() -> void:
	for b in _buttons:
		for a in b.get("actions", [b.action]):
			if b.id != "pause" and InputMap.has_action(a):
				Input.action_release(a)
	# [TACTILE 2.2] actions du bouton contextuel et du joystick
	for a in ["jump", "trix", "pull", "move_left", "move_right", "rotate_trigo", "rotate_horaire"]:
		Input.action_release(a)
	_act_by_finger.clear()
	_joy_finger = -1
	_joy_vec = Vector2.ZERO
	_spin_dir = 0
	_joy_accum = 0.0
	if _pulling:
		Input.action_release("pull")
		_pulling = false
	_fingers.clear()
	_pressed_count.clear()
	_pause_finger = -1   # [MODE ENFANT 1.23]
	_zb_finger = -1      # [ZOOM 2.37]
	_hook_finger = -1
	_free_hook = false
	_aim_vec = Vector2.ZERO
	Settings.touch_aim = Vector2.ZERO


# --- Outils -------------------------------------------------------------------
# Position du doigt dans le repère 1024x720 du jeu.
# NB : en Godot 4, le Viewport convertit DÉJÀ les positions des événements
# tactiles dans ce repère (stretch "canvas_items") avant _input() : quelle que
# soit la résolution du téléphone, on n'a donc rien à recalculer ici.
func _to_reference(screen_pos: Vector2) -> Vector2:
	return screen_pos


# Position réelle d'un bouton à l'écran : les positions de _buttons sont
# données pour un écran 1024x720 ; sur un écran plus large / plus haut
# (téléphone 20:9...), les boutons de droite restent collés au bord droit et
# ceux du bas au bord bas.
func _pos(b: Dictionary) -> Vector2:
	if not b.has("pos"):
		return Vector2(-1000, -1000)   # [TACTILE 2.2] bouton absent de ce schéma (hors de l'écran)
	var vis: Vector2 = get_viewport().get_visible_rect().size
	var p: Vector2 = b.pos
	if p.x > 512.0:
		p.x += vis.x - 1024.0
	if p.y > 360.0:
		p.y += vis.y - 720.0
	return p


func _button_at(pos: Vector2):
	var best = null
	var best_d := INF
	for b in _buttons:
		var d: float = pos.distance_to(_pos(b))
		# [MODE ENFANT 1.23] zone de toucher encore plus large pour les petits
		# doigts peu précis (le test enfant ratait souvent les boutons de peu,
		# ce qui lançait le grappin à la place). 1,25 = réglage normal.
		# [GRAPPIN 1.44] 1,25 -> 1,4 : Léo et Manu lançaient « parfois » le
		# grappin en visant un bouton (questionnaire).
		var reach: float = 1.6 if Settings.kid_mode else 1.4
		if d <= b.r * reach and d < best_d:  # zone de toucher un peu plus large que le dessin
			best = b
			best_d = d
	return best


## [GRAPPIN 1.44] Pavé de gauche (◀ ▶ ↺ ↻) : rectangle qui englobe les 4
## boutons avec une marge (LEFT_PAD_MARGIN). Un toucher dedans = le bouton le
## plus proche, jamais le grappin libre. null hors du pavé.
const LEFT_PAD_MARGIN = 70.0
const LEFT_PAD_IDS = ["left", "right", "rot_l", "rot_r"]

func _left_pad_button(pos: Vector2):
	if _scheme != "classic":
		return null   # [TACTILE 2.2] pas de pavé ◀ ▶ ↺ ↻ dans les nouveaux schémas
	var rect := Rect2()
	var first := true
	for b in _buttons:
		if b.id in LEFT_PAD_IDS:
			var r := Rect2(_pos(b) - Vector2(b.r, b.r), Vector2(b.r, b.r) * 2.0)
			rect = r if first else rect.merge(r)
			first = false
	# jusqu'au bord gauche et au bord bas de l'écran (le pouce y glisse)
	var vis: Vector2 = get_viewport().get_visible_rect().size
	rect = rect.grow(LEFT_PAD_MARGIN)
	rect = rect.expand(Vector2(0, vis.y))
	if not rect.has_point(pos):
		return null
	var best = null
	var best_d := INF
	for b in _buttons:
		if b.id in LEFT_PAD_IDS:
			var d: float = pos.distance_to(_pos(b))
			if d < best_d:
				best = b
				best_d = d
	return best


func _get_button(id: String) -> Dictionary:
	# [TACTILE 2.2] le tuto et le mode enfant demandent les anciens noms de
	# boutons (« jump », « right », « rot_l »…) : dans le nouveau schéma, ils
	# désignent le bouton contextuel ou le joystick
	if _scheme != "classic":
		var alias: String = ALIASES_V3.get(id, id) if _scheme == "v3" else ALIASES_KID.get(id, id)
		if alias == "joy":
			return {"id": "joy", "pos": JOY_HOME, "r": JOY_R, "action": "", "label": "", "icon": "", "slide": false}
		id = alias
	for b in _buttons:
		if b.id == id:
			return b
	return {}


# --- Dessin -------------------------------------------------------------------
func _draw_buttons() -> void:
	_draw_zoom_bar()   # [ZOOM 2.37] (dessous des boutons : elle ne cache jamais SAUT)
	if _scheme != "classic":
		# [BOUTONS 2.42] nouveaux boutons à icônes (défaut) ou ancien dessin à
		# texte (Options → Jeu → « Boutons tactiles : texte »)
		if Settings.touch_look == Settings.TOUCH_LOOK_ICONS:
			_draw_v3_icons()
		else:
			_draw_v3()   # [TACTILE 2.2] (le reste : anneau de pause, repères du grappin, en commun)
			_draw_guide()   # [GUIDE 2.42]
	for b in (_buttons if _scheme == "classic" else []):
		var pressed: bool = _pressed_count.get(b.id, 0) > 0
		var a := 0.85 if pressed else BUTTON_ALPHA
		var fill := Color(0.08, 0.13, 0.28, a * 0.7)
		var line := Color(1, 1, 1, a)
		var c := _pos(b)
		_canvas.draw_circle(c, b.r, fill)
		_canvas.draw_arc(c, b.r, 0, TAU, 48, line, 3.0, true)
		match b.icon:
			"left":
				_draw_triangle(c, -1, b.r * 0.42, line)
			"right":
				_draw_triangle(c, 1, b.r * 0.42, line)
			"rot_l":
				_draw_rotation(c, b.r * 0.45, -1, line)
			"rot_r":
				_draw_rotation(c, b.r * 0.45, 1, line)
			_:
				var size := 30 if b.id == "pause" else (22 if b.r >= 60 else 17)
				var w := _font.get_string_size(b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
				_canvas.draw_string(_font, c + Vector2(-w * 0.5, size * 0.35), b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, line)
	# [MODE ENFANT 1.23] anneau qui se remplit pendant l'appui long sur pause
	if _pause_finger != -1:
		var pb: Dictionary = _get_button("pause")
		var frac := clampf(_pause_hold / KID_PAUSE_HOLD, 0.0, 1.0)
		_canvas.draw_arc(_pos(pb), pb.r + 8.0, -PI / 2, -PI / 2 + TAU * frac, 32, Color(1, 0.94, 0.4, 0.95), 6.0, true)
	var hook_pos: Vector2 = _pos(_get_button("hook"))
	if _free_hook:
		# [GRAPPIN TACTILE 1.11] repères dessinés autour du point touché
		hook_pos = _hook_origin
		var target_col := Color(1, 0.95, 0.4, 0.9)
		_canvas.draw_arc(hook_pos, 20.0, 0.0, TAU, 24, target_col, 3.0, true)
		_canvas.draw_circle(hook_pos, 4.0, target_col)
	# [BOUTONS v2] accroché : cercle pointillé = distance à franchir pour TIRER
	var player = get_tree().get_first_node_in_group("player")
	if _hook_finger != -1 and player != null and player.chain.hooked and _scheme != "classic" \
			and Settings.touch_look == Settings.TOUCH_LOOK_ICONS:
		_draw_pull_elastic(hook_pos)   # [BOUTONS 2.42] élastique de lance-pierre
	elif _hook_finger != -1 and player != null and player.chain.hooked:
		var ring_col := Color(1, 0.6, 0.15, 0.9) if _pulling else Color(1, 1, 1, 0.55)
		var seg := 24
		for k in seg:
			if k % 2 == 0:
				_canvas.draw_arc(hook_pos, PULL_DISTANCE, TAU * k / seg, TAU * (k + 1) / seg, 4, ring_col, 3.0, true)
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°47
		#   avant : « else "glisse loin = TIRER" »
		var t := "TIRE !" if _pulling else "glisse loin : TIRER"
		var tw := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		_canvas.draw_string(_font, hook_pos + Vector2(-tw * 0.5, -PULL_DISTANCE - 10), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ring_col)
	# flèche de visée du grappin pendant le glissé (orange quand on tire)
	# [BOUTONS 2.42] (pas avec l'élastique : il la remplace quand on est accroché)
	var elastic: bool = _scheme != "classic" and Settings.touch_look == Settings.TOUCH_LOOK_ICONS \
		and player != null and player.chain.hooked
	if _hook_finger != -1 and not elastic and _aim_vec.length() >= AIM_DEADZONE and (not _free_hook or _aim_vec.length() >= PULL_RELEASE):
		var col := Color(1, 0.6, 0.15, 0.95) if _pulling else Color(1, 0.95, 0.4, 0.9)
		var tip: Vector2 = hook_pos + _aim_vec.normalized() * clampf(_aim_vec.length(), 110.0, 160.0)
		_canvas.draw_line(hook_pos, tip, col, 5.0, true)
		_canvas.draw_circle(tip, 9.0, col)


func _draw_triangle(c: Vector2, dir: int, s: float, col: Color) -> void:
	_canvas.draw_colored_polygon(PackedVector2Array([
		c + Vector2(dir * s, 0), c + Vector2(-dir * s * 0.6, -s), c + Vector2(-dir * s * 0.6, s)]), col)


func _draw_rotation(c: Vector2, r: float, dir: int, col: Color) -> void:
	# arc de cercle + pointe de flèche (sens horaire ou trigo)
	var start := -PI * 0.75
	var end := PI * 0.75
	_canvas.draw_arc(c, r, start, end, 24, col, 4.0, true)
	var ang := end if dir > 0 else start
	var p := c + Vector2(cos(ang), sin(ang)) * r
	var tangent := Vector2(-sin(ang), cos(ang)) * dir
	var n := Vector2(cos(ang), sin(ang))
	_canvas.draw_colored_polygon(PackedVector2Array([p + tangent * 12, p + n * 8 - tangent * 4, p - n * 8 - tangent * 4]), col)


## [MODES 1.25] Vrai si ce point de l'écran est sur un bouton d'interface du
## jeu (groupe « touch_block », ex. le bouton « Menu » de l'arrivée Chill) :
## un toucher à cet endroit est pour le bouton, pas pour le grappin.
func _blocked_by_ui(pos: Vector2) -> bool:
	for c in get_tree().get_nodes_in_group("touch_block"):
		if c is Control and c.is_visible_in_tree():
			var xf: Transform2D = c.get_global_transform_with_canvas()
			if Rect2(xf.origin, c.size * xf.get_scale()).has_point(pos):
				return true
	return false


# =============================================================================
#  [TACTILE 2.2] NOUVELLES COMMANDES : joystick + 2 boutons qui suivent l'état
# -----------------------------------------------------------------------------
#  Demande de l'équipe : « n'afficher que les boutons des actions que l'on
#  peut faire au moment où on peut les faire », « un joystick pour le
#  mouvement plutôt que des flèches », « faire des vrilles en l'air en
#  tournant le joystick ». Maquettes validées (commandes-tactiles-maquettes),
#  choix de l'équipe :
#   - JOYSTICK à gauche, qui apparaît là où le pouce se pose (tiers gauche de
#     l'écran) : pencher à gauche / à droite = reculer / avancer ;
#   - en l'air, le FAIRE TOURNER EN ROND = vrille dans ce sens (la vrille part
#     après SPIN_START de tour et dure tant que le pouce continue de tourner) ;
#     debout en équilibre (TAIL / BEAK, manual, Beak ride) : le même geste
#     penche Pinpouin ;
#   - à droite, 2 boutons seulement : PUMP, toujours dans le coin, et
#     au-dessus UN bouton qui change selon le moment (choix « B ») :
#       SAUT   au sol, contre un mur et juste après avoir quitté un bord ;
#       FIGURE en l'air (jaune) ;
#       TIRER  accroché au grappin (orange) ;
#   - grappin : toucher l'écran, comme avant (pas de bouton GRAPPIN) ;
#   - chute, roulade, étourdi : boutons presque effacés (rien ne marche),
#     ils reviennent au même endroit ;
#   - mode enfant : un gros ▶ « plus vite » (avancer + PUMP) et un gros SAUT ;
#   - l'ancien schéma (9 boutons) reste au choix : Options → Jeu →
#     « Commandes tactiles classiques » (Settings.touch_classic).
#  Tout le reste du jeu ne change pas : les boutons « appuient » toujours sur
#  les actions de l'InputMap (jump, trix, pull, rotate_*, move_*, pump).
# =============================================================================

## Nouveau schéma : bouton contextuel + PUMP + pause (repère 1024 × 720)
const V3_BUTTONS := [
	{"id": "act",   "pos": Vector2(925, 455), "r": 64, "action": "jump", "label": "SAUT", "icon": "", "slide": false},
	{"id": "pump",  "pos": Vector2(925, 618), "r": 76, "action": "pump", "label": "PUMP", "icon": "", "slide": false},
	{"id": "pause", "pos": Vector2(980, 44),  "r": 30, "action": "ui_cancel", "label": "II", "icon": "", "slide": false},
]
## Mode enfant : gros ▶ « plus vite » (avancer + PUMP) et gros SAUT
const KID_BUTTONS := [
	{"id": "right", "pos": Vector2(140, 590), "r": 84, "action": "pump", "actions": ["move_right", "pump"], "label": "", "icon": "right", "slide": false},
	{"id": "act",   "pos": Vector2(895, 580), "r": 100, "action": "jump", "label": "SAUT", "icon": "", "slide": false},
	{"id": "pause", "pos": Vector2(980, 44),  "r": 30, "action": "ui_cancel", "label": "II", "icon": "", "slide": false},
]
## Anciens noms de boutons (tuto, mode enfant) -> nouveaux
const ALIASES_V3 := {"jump": "act", "trix": "act", "hook": "", "left": "joy", "right": "joy", "rot_l": "joy", "rot_r": "joy"}
## (tuto : « tirer » = le bouton du haut dans le nouveau schéma, voir ActionPrompt)
const ALIASES_KID := {"jump": "act", "pump": "right", "trix": "act", "hook": ""}

const JOY_HOME := Vector2(175, 575)   # place du joystick au repos (dessin discret)
const JOY_R := 95.0                   # rayon du joystick (repère 1024 × 720)
const JOY_DEAD := 24.0                # zone morte pour avancer / reculer
const SPIN_START := 1.1               # rad (≈ 63°, un petit quart de tour) avant de lancer la vrille
const SPIN_KEEP := 0.18               # s : la vrille continue tant que le pouce tourne (sinon elle s'arrête)

var _classic_buttons := []            # copie de la liste d'origine (schéma classique)
var _scheme := "classic"              # "classic", "v3" ou "kid"
var _ctx := "ground"                  # ground, balance, air, air_jump, hook, down
var _act_by_finger := {}              # doigt -> action appuyée par le bouton contextuel
var _joy_finger := -1
var _joy_origin := Vector2.ZERO
var _joy_vec := Vector2.ZERO
var _joy_prev_ang := NAN
var _joy_accum := 0.0                 # rotation cumulée du pouce (rad, signe = sens)
var _spin_dir := 0                    # vrille en cours : 1 = sens horaire, -1 = trigo, 0 = aucune
var _spin_idle := 0.0                 # temps depuis le dernier mouvement de rotation du pouce


## Choisit la liste de boutons : classique (option), enfant ou nouveau.
func _update_scheme() -> void:
	var want := "classic"
	if not Settings.touch_classic:
		want = "kid" if Settings.kid_mode else "v3"
	if want == _scheme:
		return
	_release_all()
	_scheme = want
	match want:
		"classic": _buttons = _classic_buttons.duplicate(true)
		"kid": _buttons = KID_BUTTONS.duplicate(true)
		_: _buttons = V3_BUTTONS.duplicate(true)


## Ce que fait Pinpouin en ce moment (pour le bouton contextuel et le dessin).
func _context() -> String:
	var player = get_tree().get_first_node_in_group("player")
	if player == null or player._states == null or player._states.current == null:
		return "ground"
	var st = player._states.current
	var sup := str(st.get("super_state_name"))
	if sup in ["CRASH", "STAGGERED"]:
		return "down"
	# [CATAPULTE 2.4] dans une luge : le bouton est SAUT (sortir plus tôt)
	if player.get("sled_ride") != null:
		return "sled"
	if player.chain.hooked:
		return "hook"
	if sup == "ON_GROUND":
		var balancing: bool = player.landing != null and player.landing.ride_pose == "feet"
		return "balance" if balancing else "ground"
	# en l'air : SAUT encore possible juste après un bord (saut « coyote »)
	# ou tout contre un mur (saut qui repousse du mur)
	var coyote: bool = player.coyote_timer != null and not player.coyote_timer.is_stopped() and player._velocity.y > 0.0
	var wall: bool = player.is_almost_on_ground and player.wall_jump_normal() != Vector2.ZERO
	if (coyote or wall) and str(st.sub_state_name) != "TRIXING":
		return "air_jump"
	return "air"


## Action du bouton contextuel selon le moment.
func _act_action() -> String:
	if _scheme == "kid":
		return "jump"
	match _ctx:
		"air": return "trix"
		"hook": return "pull"
		"down": return ""
	return "jump"


func _act_label() -> String:
	if _scheme == "kid":
		return "SAUT"
	match _ctx:
		"air": return "FIGURE"
		"hook": return "TIRER"
	return "SAUT"


# --- joystick -------------------------------------------------------------------
func _in_joy_zone(pos: Vector2) -> bool:
	var vis: Vector2 = get_viewport().get_visible_rect().size
	return pos.x < vis.x * 0.38 and pos.y > vis.y * 0.22


func _joy_down(index: int, pos: Vector2) -> void:
	_joy_finger = index
	_joy_origin = pos
	_joy_vec = Vector2.ZERO
	_joy_prev_ang = NAN
	_joy_accum = 0.0


func _joy_up() -> void:
	_joy_finger = -1
	_joy_vec = Vector2.ZERO
	_joy_prev_ang = NAN
	_joy_accum = 0.0
	_set_spin(0)
	_set_move(0)


func _joy_move(pos: Vector2) -> void:
	var v := pos - _joy_origin
	# [TACTILE 2.33] Le joystick reste FIXE tant que le doigt reste posé
	# (demande de l'équipe, 19/12 : « il a tendance à bouger et ça ne va pas,
	# typiquement pour les vrilles »). Il apparaît toujours là où le pouce se
	# pose (_joy_down), et ne bouge plus jusqu'à ce que le doigt se lève
	# (_joy_up le fait disparaître ; il réapparaît au prochain appui). Un pouce
	# qui sort du cercle donne simplement la direction à fond (le vecteur est
	# limité au rayon) : le centre ne glisse plus, les tours de vrille autour
	# de lui restent donc réguliers.
	#   avant (2.2-2.32) : « le joystick suit le pouce s'il sort du cercle » :
	#   « if v.length() > JOY_R * 1.6:
	#        _joy_origin = pos - v.normalized() * JOY_R * 1.6 »
	_joy_vec = v.limit_length(JOY_R)
	# 1. rotation du pouce autour du centre (vrille / pencher)
	if v.length() > JOY_R * 0.45:
		var a := v.angle()
		if not is_nan(_joy_prev_ang):
			var da := wrapf(a - _joy_prev_ang, -PI, PI)
			if absf(da) > 0.02:
				if signf(da) != signf(_joy_accum):
					_joy_accum = 0.0   # changement de sens : on repart de zéro
				_joy_accum += da
				var dir := 1 if da > 0.0 else -1
				if _spin_dir == dir or absf(_joy_accum) >= SPIN_START:
					_spin_idle = 0.0
					if _ctx in ["air", "air_jump", "balance"]:
						_set_spin(dir)
		_joy_prev_ang = a
	else:
		_joy_prev_ang = NAN
		_joy_accum = 0.0
	# 2. avancer / reculer (pas pendant une vrille : le pouce passe à gauche
	#    et à droite en tournant, ça ferait des à-coups)
	if _spin_dir != 0:
		_set_move(0)
	elif _joy_vec.x > JOY_DEAD:
		_set_move(1)
	elif _joy_vec.x < -JOY_DEAD:
		_set_move(-1)
	else:
		_set_move(0)


## La vrille s'arrête quand le pouce ne tourne plus depuis SPIN_KEEP s, ou
## quand Pinpouin n'est plus en l'air / en équilibre.
func _update_spin(delta: float) -> void:
	if _spin_dir == 0:
		return
	_spin_idle += delta
	if _spin_idle > SPIN_KEEP or not _ctx in ["air", "air_jump", "balance"]:
		_set_spin(0)
		_joy_accum = 0.0


## Sens horaire à l'écran (angle qui augmente, l'axe y descend) = rotate_horaire.
func _set_spin(dir: int) -> void:
	if dir == _spin_dir:
		return
	Input.action_release("rotate_horaire")
	Input.action_release("rotate_trigo")
	_spin_dir = dir
	if dir > 0:
		Input.action_press("rotate_horaire")
	elif dir < 0:
		Input.action_press("rotate_trigo")


var _move_dir := 0
func _set_move(dir: int) -> void:
	if dir == _move_dir:
		return
	Input.action_release("move_right")
	Input.action_release("move_left")
	_move_dir = dir
	if dir > 0:
		Input.action_press("move_right")
	elif dir < 0:
		Input.action_press("move_left")


# --- dessin du nouveau schéma -----------------------------------------------------
func _draw_v3() -> void:
	var down := _ctx == "down" and _scheme == "v3"
	var ghost := 0.12   # boutons presque effacés pendant une chute
	# joystick
	if _scheme == "v3":
		var spin_ctx := _ctx in ["air", "air_jump", "balance"]
		var c: Vector2 = _joy_origin if _joy_finger != -1 else _pos({"pos": JOY_HOME})
		var a: float = (0.85 if _joy_finger != -1 else 0.35) * (ghost / 0.35 if down else 1.0)
		_canvas.draw_circle(c, JOY_R, Color(0.08, 0.13, 0.28, a * 0.5))
		_canvas.draw_arc(c, JOY_R, 0, TAU, 48, Color(1, 1, 1, a), 3.0, true)
		_canvas.draw_circle(c + _joy_vec, 40.0, Color(1, 1, 1, a * 0.6))
		_canvas.draw_arc(c + _joy_vec, 40.0, 0, TAU, 32, Color(1, 1, 1, a), 3.0, true)
		if not down:
			for dx in [-1, 1]:
				_draw_triangle(c + Vector2(dx * JOY_R * 0.68, 0), dx, 13.0, Color(1, 1, 1, a))
		# en l'air / en équilibre : flèches courbes = « tourne pour la vrille »
		if spin_ctx and not down:
			var col := Color(1, 0.85, 0.3, 0.9 if _spin_dir != 0 else 0.55) if _ctx != "balance" else Color(0.55, 0.86, 1, 0.75)
			var rr := JOY_R + 18.0
			_canvas.draw_arc(c, rr, -PI * 0.92, -PI * 0.58, 16, col, 5.0, true)
			_canvas.draw_arc(c, rr, -PI * 0.42, -PI * 0.08, 16, col, 5.0, true)
			_draw_arrow_head(c, rr, -PI * 0.58, 1, col)
			_draw_arrow_head(c, rr, -PI * 0.42, -1, col)
			if _spin_dir != 0:
				# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°46 : au grappin, c'est le balancement (même mot que le tuto), pas une rotation
				#   avant : « else "PENCHE" »
				var t := "VRILLE !" if _ctx != "balance" else "BALANCE"
				var tw := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
				_canvas.draw_string(_font, c + Vector2(-tw * 0.5, -rr - 14), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
	# boutons
	for b in _buttons:
		var pressed: bool = _pressed_count.get(b.id, 0) > 0
		var a := 0.85 if pressed else BUTTON_ALPHA
		if down and b.id != "pause":
			a = ghost
		# [PUMP MONTÉE 2.15] bouton PUMP grisé quand il ne sert à rien (en
		# montée sans grappin)
		if b.id == "pump" and _pump_useless():
			a *= 0.4
		var c: Vector2 = _pos(b)
		var label: String = b.label
		var fill := Color(0.08, 0.13, 0.28, a * 0.7)
		var line := Color(1, 1, 1, a)
		var sub := ""
		if b.id == "act":
			label = _act_label()
			if label == "FIGURE" and not down:
				fill = Color(1, 0.82, 0.25, 0.55 if not pressed else 0.85)
			elif label == "TIRER" and not down:
				fill = Color(1, 0.55, 0.15, 0.55 if not pressed else 0.85)
		elif b.id == "pump" and _scheme == "v3":
			sub = {"air": "descendre", "air_jump": "descendre", "hook": "élan"}.get(_ctx, "")
		elif b.id == "right" and _scheme == "kid":
			sub = "plus vite"
		_canvas.draw_circle(c, b.r, fill)
		_canvas.draw_arc(c, b.r, 0, TAU, 48, line, 3.0, true)
		if b.icon == "right":
			_draw_triangle(c + Vector2(0, -10 if sub != "" else 0), 1, b.r * 0.38, line)
		else:
			var size := 30 if b.id == "pause" else (26 if b.r >= 80 else (22 if b.r >= 60 else 17))
			if label == "FIGURE":
				size = 20
			var w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			_canvas.draw_string(_font, c + Vector2(-w * 0.5, size * 0.35 - (8 if sub != "" else 0)), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, line)
		if sub != "":
			var sw := _font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			_canvas.draw_string(_font, c + Vector2(-sw * 0.5, b.r * 0.5), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, line)


## [PUMP MONTÉE 2.15] Vrai si le PUMP n'a aucun effet en ce moment (au sol, en
## montée sans grappin, ou sur un mur).
func _pump_useless() -> bool:
	var player = get_tree().get_first_node_in_group("player")
	return player != null and player.has_method("pump_blocked") and player.is_on_ground and player.pump_blocked()


func _draw_arrow_head(c: Vector2, r: float, ang: float, dir: int, col: Color) -> void:
	var p := c + Vector2(cos(ang), sin(ang)) * r
	var tangent := Vector2(-sin(ang), cos(ang)) * dir
	var n := Vector2(cos(ang), sin(ang))
	_canvas.draw_colored_polygon(PackedVector2Array([p + tangent * 14, p + n * 9 - tangent * 4, p - n * 9 - tangent * 4]), col)



# =============================================================================
#  [ZOOM 2.37] BARRE DE ZOOM
# -----------------------------------------------------------------------------
#  Demande de l'équipe (19/12) : « Actuellement on doit pincer pour zoomer et
#  dézoomer sur mobile, est-ce qu'on pourrait mettre une petite barre latérale
#  en transparent quand on ne l'utilise pas ? Discrète pour que le joueur ne
#  soit pas trop tenté d'appuyer dessus. On pourra l'enlever ou régler son
#  positionnement dans les options. » Maquettes planche 18 ; les trois places
#  A / B / C sont au choix dans Options → Affichage (Settings.zoom_bar).
#
#  - Au repos : un trait fin à ZB_IDLE_ALPHA d'opacité (on la devine).
#  - Doigt dessus : elle s'allume (fond sombre, curseur jaune, « AUTO » au
#    milieu, facteur affiché) ; glisser vers + = plus près, vers – = plus loin.
#    Le facteur va dans Settings.zoom_factor, comme le pincement et la molette.
#  - Repère AUTO au milieu (facteur 1, zoom automatique seul), aimanté à
#    ±ZB_SNAP ; deux appuis rapides sur la barre = retour en AUTO.
#  - Sa zone (le trait ± ZB_GRAB px) prend le doigt : un appui dessus ne lance
#    jamais le grappin. Le reste de l'écran ne change pas.
#  Tout est en coordonnées de l'écran de référence (1024 de large).
# =============================================================================
const ZB_IDLE_ALPHA := 0.22    ## opacité au repos
const ZB_GRAB := 20.0          ## demi-largeur de la zone tactile autour du trait (px)
const ZB_SNAP := 0.06          ## aimant du repère AUTO (fraction de la barre)
const ZB_DOUBLE_TAP_MS := 350  ## deux appuis plus rapprochés = retour en AUTO
const ZB_FADE_DELAY := 1.0     ## s allumée après avoir relâché, avant le fondu
const ZB_FADE_TIME := 0.35     ## s de fondu vers l'opacité de repos


## Bouts de la barre : {"plus": bout +, "minus": bout –, "vertical": bool}, ou
## {} si elle est cachée. Les bouts suivent les boutons réels (pause, SAUT,
## PUMP) pour ne jamais les recouvrir, quelle que soit la taille de l'écran.
func _zoom_bar_geom() -> Dictionary:
	if Settings.zoom_bar == Settings.ZOOM_BAR_HIDDEN:
		return {}
	var vis: Vector2 = get_viewport().get_visible_rect().size
	match Settings.zoom_bar:
		Settings.ZOOM_BAR_RIGHT:
			# A : bord droit, entre le bouton pause et le bouton du dessus (SAUT)
			var pb: Dictionary = _get_button("pause")
			var top: float = (_pos(pb).y + float(pb.get("r", 30)) + 44.0) if not pb.is_empty() else 90.0
			var ab: Dictionary = _get_button("act")
			if ab.is_empty():
				ab = _get_button("jump")   # schéma classique
			var bottom: float = (_pos(ab).y - float(ab.get("r", 60)) - 34.0) if not ab.is_empty() else vis.y * 0.5
			bottom = maxf(bottom, top + 110.0)   # au moins 110 px de course
			var x: float = vis.x - 20.0
			return {"plus": Vector2(x, top), "minus": Vector2(x, bottom), "vertical": true}
		Settings.ZOOM_BAR_LEFT:
			# B : bord gauche, sous le portrait du Maître, au-dessus du joystick
			var t: float = maxf(110.0, vis.y * 0.20)
			return {"plus": Vector2(22.0, t), "minus": Vector2(22.0, t + maxf(130.0, vis.y * 0.30)), "vertical": true}
		_:
			# C : en bas, centrée entre la zone du joystick et PUMP
			var left: float = vis.x * 0.38
			var pump: Dictionary = _get_button("pump")
			var right: float = (_pos(pump).x - float(pump.get("r", 76))) if not pump.is_empty() else vis.x * 0.8
			var cx: float = (left + right) * 0.5
			var half: float = minf(130.0, (right - left) * 0.5 - 30.0)
			var y: float = vis.y - 22.0
			return {"plus": Vector2(cx + half, y), "minus": Vector2(cx - half, y), "vertical": false}


## Position (0 = bout –, 1 = bout +) du point le plus proche sur la barre.
func _zb_t(g: Dictionary, pos: Vector2) -> float:
	var ab: Vector2 = g.plus - g.minus
	return clampf((pos - g.minus).dot(ab) / maxf(1.0, ab.length_squared()), 0.0, 1.0)


## Le doigt touche-t-il la barre (le trait ± ZB_GRAB, un peu plus aux bouts) ?
func _zb_hit(g: Dictionary, pos: Vector2) -> bool:
	var t := _zb_t(g, pos)
	var on: Vector2 = g.minus.lerp(g.plus, t)
	var along_out: float = 0.0
	var ab: Vector2 = g.plus - g.minus
	var proj: float = (pos - g.minus).dot(ab.normalized())
	if proj < 0.0:
		along_out = -proj
	elif proj > ab.length():
		along_out = proj - ab.length()
	return pos.distance_to(on) <= ZB_GRAB + 6.0 and along_out <= 24.0


## Position sur la barre -> facteur de zoom. Milieu = 1 (AUTO) ; vers + jusqu'à
## ZOOM_FACTOR_MAX, vers – jusqu'à ZOOM_FACTOR_MIN (courbes en puissance : le
## même geste fait le même effet ressenti partout).
func _zb_factor(t: float) -> float:
	if absf(t - 0.5) < ZB_SNAP:
		return 1.0
	if t < 0.5:
		return pow(Settings.ZOOM_FACTOR_MIN, (0.5 - t) / 0.5)
	return pow(Settings.ZOOM_FACTOR_MAX, (t - 0.5) / 0.5)


## Facteur de zoom -> position sur la barre (inverse de _zb_factor).
func _zb_pos_of(f: float) -> float:
	if f < 1.0:
		return 0.5 - 0.5 * log(f) / log(Settings.ZOOM_FACTOR_MIN)
	return 0.5 + 0.5 * log(f) / log(Settings.ZOOM_FACTOR_MAX)


## Appui / glissé sur la barre ; renvoie vrai si l'événement a servi.
func _zoom_bar_input(event: InputEvent) -> bool:
	var g := _zoom_bar_geom()
	if g.is_empty():
		return false
	if event is InputEventScreenTouch and event.pressed and _zb_finger == -1:
		var pos := _to_reference(event.position)
		if not _zb_hit(g, pos):
			return false
		_zb_finger = event.index
		var now := Time.get_ticks_msec()
		if now - _zb_tap_ms < ZB_DOUBLE_TAP_MS:
			Settings.zoom_factor = 1.0   # deux appuis rapides : retour en AUTO
		else:
			Settings.zoom_factor = _zb_factor(_zb_t(g, pos))
		_zb_tap_ms = now
		return true
	if event is InputEventScreenDrag and event.index == _zb_finger:
		Settings.zoom_factor = _zb_factor(_zb_t(g, _to_reference(event.position)))
		return true
	return false


## Dessin : trait fin presque transparent au repos ; allumée quand le doigt
## est dessus (puis fondu ZB_FADE_DELAY + ZB_FADE_TIME après l'avoir relâchée).
func _draw_zoom_bar() -> void:
	var g := _zoom_bar_geom()
	if g.is_empty():
		return
	var k := 1.0   # 1 = allumée, 0 = au repos
	if _zb_finger == -1:
		var since: float = (Time.get_ticks_msec() - _zb_release_ms) / 1000.0
		k = clampf(1.0 - (since - ZB_FADE_DELAY) / ZB_FADE_TIME, 0.0, 1.0)
	var a: float = lerpf(ZB_IDLE_ALPHA, 1.0, k)
	var white := Color(1, 1, 1, a)
	var dir: Vector2 = (g.plus - g.minus).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	if k > 0.0:
		# fond sombre arrondi autour de la barre (seulement allumée)
		var pad := 34.0
		var p0: Vector2 = g.minus - dir * pad
		var p1: Vector2 = g.plus + dir * pad
		_canvas.draw_line(p0, p1, Color(0.08, 0.12, 0.22, 0.62 * k), 34.0)
		_canvas.draw_circle(p0, 17.0, Color(0.08, 0.12, 0.22, 0.62 * k))
		_canvas.draw_circle(p1, 17.0, Color(0.08, 0.12, 0.22, 0.62 * k))
	_canvas.draw_line(g.minus, g.plus, white, lerpf(2.5, 3.5, k), true)
	# repère AUTO (milieu)
	var mid: Vector2 = g.minus.lerp(g.plus, 0.5)
	_canvas.draw_line(mid - nrm * 7.0, mid + nrm * 7.0, white, 2.0, true)
	# + et – aux bouts
	var fs := 22
	for e in [["+", g.plus + dir * 16.0], ["–", g.minus - dir * 16.0]]:
		var w := _font.get_string_size(e[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_canvas.draw_string(_font, e[1] + Vector2(-w * 0.5, fs * 0.35), e[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, white)
	# curseur à la valeur actuelle
	var f: float = Settings.zoom_factor if Settings.free_zoom_active() else 1.0
	var c: Vector2 = g.minus.lerp(g.plus, clampf(_zb_pos_of(f), 0.0, 1.0))
	var r: float = lerpf(6.0, 11.0, k)
	_canvas.draw_circle(c, r, Color(1.0, 0.84, 0.28, a) if k > 0.0 else white)
	_canvas.draw_arc(c, r, 0.0, TAU, 24, Color(0.1, 0.15, 0.28, a), 2.0, true)
	if k > 0.0:
		# « AUTO » à côté du repère, facteur à côté du curseur (vers l'intérieur de l'écran)
		var vis: Vector2 = get_viewport().get_visible_rect().size
		var inward: Vector2 = nrm if (mid + nrm * 10.0).distance_to(vis * 0.5) < (mid - nrm * 10.0).distance_to(vis * 0.5) else -nrm
		var lab_col := Color(1, 1, 1, 0.85 * k)
		_zb_label("AUTO", mid + inward * 32.0, 15, lab_col)
		if absf(f - 1.0) > 0.01:
			_zb_label("×%.1f" % f, c + inward * 38.0 + (Vector2(0, -24) if not g.vertical else Vector2.ZERO), 19, Color(1.0, 0.84, 0.28, k))


func _zb_label(text: String, at: Vector2, size: int, col: Color) -> void:
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_canvas.draw_string(_font, at + Vector2(-w * 0.5, size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# =============================================================================
#  [BOUTONS 2.42] NOUVEAUX BOUTONS À ICÔNES
# -----------------------------------------------------------------------------
#  Demandes et choix de l'équipe (21/12, maquettes 21 à 31 dans
#  « maquettes-boutons-tactiles ») :
#   - boutons « plus simples, comme un vrai designer » : à plat, un fond sombre
#     translucide et un fin contour blanc, une couleur par action (bleu SAUT,
#     or FIGURE, vert PUMP, orange TIRER), sans relief ni dégradé ;
#   - « la forme dit ce que fait le bouton » : SAUT = une flèche vers le haut ;
#     en l'air, la flèche s'enroule en ANNEAU DEBOUT autour de Pinpouin et
#     devient la FIGURE (dessin de l'équipe : le devant de l'anneau, du côté
#     où regarde Pinpouin, descend) ; PUMP = un rectangle arrondi (une pédale) ;
#   - sur chaque bouton, Pinpouin (blanc, bec orange) FAIT l'action, lentement
#     au repos et plus vite quand on appuie : il saute ; il tourne sur lui-même
#     avec l'anneau ; il pompe dans la pente avec le vent ; en l'air, le PUMP
#     le montre qui descend et se pose ;
#   - les icônes prennent la POSTURE (ventre, pattes, bec) et la DIRECTION du
#     vrai Pinpouin (en l'air : la posture dans laquelle il retomberait, voir
#     LandingStyle.icon_pose) ;
#   - les boutons qui ne servent à rien s'EFFACENT : pendant une chute, et le
#     PUMP en montée sans grappin (avant : grisé). Ils restent « touchables »
#     (un pouce dessus ne lance jamais le grappin par erreur) ;
#   - joystick à plat : un disque bleu sur un socle translucide (plus de
#     flèches courbes autour : « enlève les tourbillons partout ») ;
#   - TIRER au grappin : un élastique de lance-pierre entre le point touché et
#     le doigt, qui claque en orange quand on tire ;
#   - « Icônes animées » : toujours (défaut) / seulement quand on appuie /
#     jamais (Settings.touch_icon_anim) ; l'ancien dessin à texte reste au
#     choix (Settings.touch_look).
#  Les zones à toucher NE CHANGENT PAS (mêmes places, mêmes rayons que la 2.2).
# =============================================================================

const IC_DARK := Color(0.04, 0.07, 0.16)
const IC_BLUE := Color(0.30, 0.64, 1.0)
const IC_GOLD := Color(1.0, 0.76, 0.2)
const IC_TEAL := Color(0.2, 0.83, 0.6)
const IC_ORANGE := Color(1.0, 0.55, 0.18)
const IC_SWEEP := deg_to_rad(280.0)     # longueur de l'anneau-flèche (le reste = l'ouverture)
const IC_MORPH_TIME := 0.06             # constante de temps : la flèche s'enroule en ~0,15 s
const IC_FADE_TIME := 0.2               # un bouton inutile s'efface / revient en 0,2 s
## vitesses des animations (au repos, appuyé) : SAUT en sauts par seconde,
## FIGURE en radians par seconde, PUMP en battements par seconde
const IC_SPEED_JUMP := Vector2(0.5, 1.4)
const IC_SPEED_FIG := Vector2(1.6, 8.0)
const IC_SPEED_PUMP := Vector2(0.8, 2.4)

## état des animations : phase, vitesse, appui (0..1, lissé)
var _ic := {"jump": [0.0, 0.0, 0.0], "fig": [0.0, 0.0, 0.0], "pump": [0.0, 0.0, 0.0]}
var _ic_morph := 0.0        # 0 = SAUT (flèche droite), 1 = FIGURE (anneau)
var _ic_pull := 0.0         # 1 = bouton TIRER (accroché au grappin)
var _ic_a_act := 1.0        # opacité du bouton du haut (s'efface pendant une chute)
var _ic_a_pump := 1.0       # opacité du PUMP (chute, montée sans grappin)
var _ic_a_joy := 1.0        # opacité du joystick
var _ic_pose := "belly"     # posture de Pinpouin pour les icônes
var _ic_flip := false       # vrai = Pinpouin regarde vers la gauche
var _ic_slope := 0.3        # pente sous Pinpouin (rad), pour l'icône du PUMP
var _ic_air := false        # Pinpouin en l'air (le PUMP montre la chute)
var _ic_box := StyleBoxFlat.new()


## Met à jour les animations, la transformation SAUT ⇄ FIGURE et les fondus.
func _icons_update(delta: float) -> void:
	var player = get_tree().get_first_node_in_group("player")
	var act_pressed: bool = _pressed_count.get("act", 0) > 0
	var pump_pressed: bool = _pressed_count.get("pump", 0) > 0 or _pressed_count.get("right", 0) > 0
	var label := _act_label()
	_ic_step("jump", delta, act_pressed and label == "SAUT", IC_SPEED_JUMP)
	_ic_step("fig", delta, act_pressed and label == "FIGURE", IC_SPEED_FIG)
	_ic_step("pump", delta, pump_pressed, IC_SPEED_PUMP)
	var k := minf(1.0, delta / IC_MORPH_TIME)
	_ic_morph += ((1.0 if label == "FIGURE" else 0.0) - _ic_morph) * k
	_ic_pull += ((1.0 if label == "TIRER" else 0.0) - _ic_pull) * k
	# fondus : chute = boutons effacés ; PUMP inutile (montée sans grappin) = effacé
	var down := _ctx == "down"
	var kf := minf(1.0, delta / IC_FADE_TIME)
	_ic_a_act += ((0.0 if down else 1.0) - _ic_a_act) * kf
	_ic_a_pump += ((0.0 if (down or _pump_useless()) else 1.0) - _ic_a_pump) * kf
	_ic_a_joy += ((0.35 if down else 1.0) - _ic_a_joy) * kf
	if player == null:
		return
	if player.get("landing") != null and player.landing.has_method("icon_pose"):
		_ic_pose = player.landing.icon_pose()
	_ic_flip = player.facing < 0
	_ic_air = not player.is_on_ground
	if player.is_on_ground:
		var sl: float = clampf(wrapf(player.rotation, -PI, PI), -0.6, 0.6)
		_ic_slope += (sl - _ic_slope) * minf(1.0, delta / 0.1)
	else:
		_ic_slope += (0.0 - _ic_slope) * minf(1.0, delta / 0.2)   # en l'air : sol à plat sous lui


## Une animation d'icône : la vitesse rejoint en douceur celle du repos ou de
## l'appui (selon l'option « Icônes animées »).
func _ic_step(key: String, delta: float, pressed: bool, speeds: Vector2) -> void:
	var st: Array = _ic[key]
	var target: float = speeds.y if pressed else speeds.x
	match Settings.touch_icon_anim:
		Settings.ICON_ANIM_PRESSED:
			if not pressed:
				target = 0.0
		Settings.ICON_ANIM_NEVER:
			target = 0.0
	st[1] += (target - st[1]) * minf(1.0, delta / 0.25)
	st[2] += ((1.0 if pressed else 0.0) - st[2]) * minf(1.0, delta / 0.12)
	st[0] += st[1] * delta


func _ic_ease(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# --- dessin -------------------------------------------------------------------
func _draw_v3_icons() -> void:
	_draw_v3_icons_body()
	_draw_guide()   # [GUIDE 2.42]


func _draw_v3_icons_body() -> void:
	# joystick (nouveau schéma seulement ; le mode enfant n'en a pas)
	if _scheme == "v3":
		var c: Vector2 = _joy_origin if _joy_finger != -1 else _pos({"pos": JOY_HOME})
		var a: float = (0.95 if _joy_finger != -1 else 0.6) * _ic_a_joy
		_canvas.draw_circle(c, JOY_R, Color(IC_DARK, 0.3 * a))
		_canvas.draw_arc(c, JOY_R, 0, TAU, 64, Color(1, 1, 1, 0.5 * a), 2.0, true)
		var knob: Vector2 = c + _joy_vec
		_canvas.draw_circle(knob, JOY_R * 0.42, Color(IC_BLUE, 0.95 * a))
		_canvas.draw_arc(knob, JOY_R * 0.42 - 5.0, deg_to_rad(200), deg_to_rad(300), 16, Color(1, 1, 1, 0.55 * a), 4.0, true)
		if _spin_dir != 0:
			# [TACTILE 2.2] le mot reste (« VRILLE ! » / « BALANCE ») ; plus d'arcs autour
			var t := "VRILLE !" if _ctx != "balance" else "BALANCE"
			var tw := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			_canvas.draw_string(_font, c + Vector2(-tw * 0.5, -JOY_R - 14), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.9, 0.4, a))
	for b in _buttons:
		var c: Vector2 = _pos(b)
		var pressed: bool = _pressed_count.get(b.id, 0) > 0
		match b.id:
			"act":
				_draw_act_icon(c, float(b.r), pressed, _ic_a_act)
			"pump":
				_draw_pump_icon(c, float(b.r), pressed, _ic_a_pump)
			"right":   # mode enfant : ▶ « plus vite »
				_draw_plate_circle(c, b.r, pressed, _ic_a_pump)
				_draw_triangle(c + Vector2(b.r * 0.08, 0), 1, b.r * 0.4, Color(1, 1, 1, 0.95 * _ic_a_pump))
			"pause":
				_draw_plate_circle(c, b.r, pressed, 1.0)
				for dx in [-6.0, 6.0]:
					_canvas.draw_rect(Rect2(c + Vector2(dx - 2.5, -9), Vector2(5, 18)), Color(1, 1, 1, 0.95))


func _draw_plate_circle(c: Vector2, r: float, pressed: bool, a: float) -> void:
	if a <= 0.01:
		return
	_canvas.draw_circle(c, r, Color(IC_DARK, (0.5 if pressed else 0.34) * a))
	_canvas.draw_arc(c, r, 0, TAU, 64, Color(1, 1, 1, (0.9 if pressed else 0.55) * a), 2.5 if pressed else 2.0, true)


func _draw_plate_rect(c: Vector2, size: Vector2, pressed: bool, a: float) -> void:
	if a <= 0.01:
		return
	_ic_box.bg_color = Color(IC_DARK, (0.5 if pressed else 0.34) * a)
	_ic_box.border_color = Color(1, 1, 1, (0.9 if pressed else 0.55) * a)
	_ic_box.set_border_width_all(3 if pressed else 2)
	_ic_box.set_corner_radius_all(int(size.y * 0.3))
	_ic_box.anti_aliasing = true
	_canvas.draw_style_box(_ic_box, Rect2(c - size * 0.5, size))


## Pinpouin blanc dans la posture voulue. anchor_bottom : pos = bas du dessin.
func _draw_pinpouin(pos: Vector2, size: float, pose: String, flip: bool, a: float,
		rot := 0.0, squash := Vector2.ONE, anchor_bottom := false) -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player == null or a <= 0.01:
		return
	var res = TouchIcons.pose_texture(player.animated_sprite.sprite_frames, pose, size)
	if res == null:
		return
	var tex: Texture2D = res[0]
	var ts: Vector2 = tex.get_size()
	var k: float = size / maxf(ts.x, ts.y)
	var sc := Vector2(k * squash.x * (-1.0 if flip else 1.0), k * squash.y)
	_canvas.draw_set_transform(pos, rot, sc)
	var off := Vector2(-ts.x * 0.5, -ts.y if anchor_bottom else -ts.y * 0.5)
	_canvas.draw_texture(tex, off, Color(1, 1, 1, a))
	_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# --- SAUT ⇄ FIGURE (et TIRER) --------------------------------------------------
## Points de la flèche : droite vers le haut (te = 0) -> anneau DEBOUT autour
## de Pinpouin (te = 1). z = profondeur (> 0 : devant Pinpouin, < 0 : derrière).
func _arrow_points(c: Vector2, r: float, te: float, spin: float, flip: bool) -> Array:
	var rx := r * 0.3
	var ry := r * 0.74
	var d := -1.0 if flip else 1.0
	var pts := []
	var n := 40
	for i in n + 1:
		var s := float(i) / n
		var straight := Vector2(0.0, r * 0.55 - s * r * 1.0)
		# au repos : la pointe en bas devant, vers le bas (dessin de l'équipe)
		var ph: float = spin + PI * 0.5 - 0.35 - IC_SWEEP + s * IC_SWEEP
		var ring := Vector2(d * rx * cos(ph), ry * sin(ph))
		pts.append([c + straight.lerp(ring, te), cos(ph) * te])
	return pts


## Morceaux de la flèche devant (front) ou derrière Pinpouin.
func _arrow_runs(pts: Array, front: bool) -> Array:
	var runs := []
	var cur := PackedVector2Array()
	for i in pts.size():
		var ok: bool = (pts[i][1] >= 0.0) == front
		if ok:
			if cur.is_empty() and i > 0:
				cur.append(pts[i - 1][0])   # on recouvre la jonction (pas de cassure)
			cur.append(pts[i][0])
		elif not cur.is_empty():
			cur.append(pts[i][0])
			runs.append(cur)
			cur = PackedVector2Array()
	if not cur.is_empty():
		runs.append(cur)
	return runs


func _draw_run(run: PackedVector2Array, col: Color, w: float) -> void:
	if run.size() < 2:
		return
	_canvas.draw_polyline(run, col, w, true)
	_canvas.draw_circle(run[0], w * 0.5, col)
	_canvas.draw_circle(run[run.size() - 1], w * 0.5, col)


func _draw_arrow_tip(pts: Array, col: Color, w: float) -> void:
	var p2: Vector2 = pts[pts.size() - 1][0]
	var p1: Vector2 = pts[pts.size() - 4][0]
	var u := (p2 - p1).normalized()
	if u == Vector2.ZERO:
		u = Vector2.UP
	var nrm := Vector2(-u.y, u.x)
	var s := w * 1.25
	_canvas.draw_colored_polygon(PackedVector2Array([p2 + u * s * 1.1, p2 + nrm * s, p2 - nrm * s]), col)


func _draw_act_icon(c: Vector2, r: float, pressed: bool, a: float) -> void:
	if a <= 0.01:
		return
	_draw_plate_circle(c, r, pressed, a)
	if _ic_pull > 0.5 and _scheme != "kid":
		_draw_pull_icon(c, r, pressed, a * _ic_ease((_ic_pull - 0.5) * 2.0))
		return
	var fade := a * (1.0 - _ic_ease(_ic_pull * 2.0)) if _scheme != "kid" else a
	var te := _ic_ease(_ic_morph) if _scheme != "kid" else 0.0
	var col: Color = IC_BLUE.lerp(IC_GOLD, te)
	var back: Color = col.lerp(IC_DARK, 0.4)
	# FIGURE : tour « pirouette » (il reste tourné dans sa direction un moment,
	# puis fait un tour complet ; l'anneau suit le même angle)
	var p: float = _ic["fig"][0] / TAU
	var f: float = fposmod(p, 1.0)
	var spin: float = TAU * (floorf(p) + _ic_ease((f - 0.5) / 0.5)) * te
	var pts := _arrow_points(c, r, te, spin, _ic_flip)
	var w: float = lerpf(r * 0.2, r * 0.13, te)
	var tip_front: bool = pts[pts.size() - 1][1] >= 0.0
	if te > 0.01:
		for run in _arrow_runs(pts, false):
			_draw_run(run, Color(back, 0.95 * fade), w)
		if not tip_front:
			_draw_arrow_tip(pts, Color(back, 0.95 * fade), w)
	else:
		var all := PackedVector2Array()
		for q in pts:
			all.append(q[0])
		_draw_run(all, Color(col, 0.95 * fade), w)
		_draw_arrow_tip(pts, Color(col, 0.95 * fade), w)
	if te > 0.5:
		# FIGURE : Pinpouin dans sa posture tourne autour de l'axe de son corps,
		# comme l'anneau (hauteur = cos de l'angle : il passe sur le dos)
		var cs := cos(spin)
		var sy := maxf(0.22, absf(cs)) * (1.0 if cs >= 0.0 else -1.0)
		var size := r * (1.1 if _ic_pose == "belly" else 0.9)
		_draw_pinpouin(c, size, _ic_pose, _ic_flip, fade, 0.0, Vector2(1.0, sy))
	else:
		# SAUT : il s'accroupit, saute et retombe (plus haut quand on appuie)
		var u: float = fposmod(_ic["jump"][0], 1.0)
		var hgt: float = r * (0.26 + 0.12 * _ic["jump"][2])
		var y := 0.0
		var sq := Vector2.ONE
		if u < 0.15:
			var k := sin(PI * u / 0.15)
			sq = Vector2(1.0 + 0.1 * k, 1.0 - 0.2 * k)
		elif u < 0.65:
			y = -hgt * sin(PI * (u - 0.15) / 0.5)
		elif u < 0.78:
			var k2 := sin(PI * (u - 0.65) / 0.13)
			sq = Vector2(1.0 + 0.08 * k2, 1.0 - 0.15 * k2)
		var size2: float = r * (0.62 if _ic_pose != "belly" else 0.8)
		_draw_pinpouin(c + Vector2(0, r * 0.62 + y), size2, _ic_pose, _ic_flip, fade, 0.0, sq, true)
	if te > 0.01:
		for run in _arrow_runs(pts, true):
			_draw_run(run, Color(col, 0.95 * fade), w)
		if tip_front:
			_draw_arrow_tip(pts, Color(col, 0.95 * fade), w)


## TIRER (accroché au grappin) : Pinpouin en bas, la corde vers la prise en
## haut, une flèche qui va vers la prise (orange).
func _draw_pull_icon(c: Vector2, r: float, pressed: bool, a: float) -> void:
	var d := -1.0 if _ic_flip else 1.0
	var hook := c + Vector2(d * r * 0.42, -r * 0.45)
	var pin := c + Vector2(-d * r * 0.2, r * 0.28)
	var col := Color(IC_ORANGE, 0.95 * a)
	_canvas.draw_line(pin, hook, col, r * (0.13 if pressed else 0.1), true)
	_canvas.draw_circle(hook, r * 0.1, col)
	var u := (hook - pin).normalized()
	var mid := pin.lerp(hook, 0.62)
	var nrm := Vector2(-u.y, u.x)
	_canvas.draw_colored_polygon(PackedVector2Array([mid + u * r * 0.22, mid + nrm * r * 0.16, mid - nrm * r * 0.16]), col)
	_draw_pinpouin(pin, r * 0.62, _ic_pose, _ic_flip, a)


# --- PUMP -------------------------------------------------------------------------
func _draw_pump_icon(c: Vector2, r: float, pressed: bool, a: float) -> void:
	if a <= 0.01:
		return
	var size := Vector2(r * 2.3, r * 1.4)
	_draw_plate_rect(c, size, pressed, a)
	var st: Array = _ic["pump"]
	var d := -1.0 if _ic_flip else 1.0
	var half := size * 0.5 - Vector2(8, 8)    # intérieur du bouton (on n'en sort pas)
	var gy := size.y * 0.26
	if not _ic_air:
		# au sol : la pente, le vent qui file, Pinpouin qui pompe (fléchit et se tend)
		var sl := _ic_slope
		var p_a := _ic_clip_point(c, half, Vector2(-size.x, gy), sl)
		var p_b := _ic_clip_point(c, half, Vector2(size.x, gy), sl)
		_canvas.draw_line(p_a, p_b, Color(IC_TEAL, 0.95 * a), 4.0, true)
		var n := 3 + int(3.0 * st[2])
		var winds := [[0.13, 0.0], [0.37, 0.55], [0.61, 0.2], [0.83, 0.75], [0.25, 0.9], [0.5, 0.35]]
		for i in n:
			var yy: float = winds[i][0]
			var ph: float = winds[i][1]
			var x: float = d * (size.x * 0.4 - fposmod(st[0] * 0.55 + ph, 1.0) * size.x * 0.8)
			var ln: float = r * (0.3 + 0.35 * st[2]) * d
			var yw := -size.y * 0.32 + yy * size.y * 0.45
			var q1 := c + Vector2(x, yw).rotated(sl)
			var q2 := c + Vector2(x + ln, yw).rotated(sl)
			if _ic_inside(c, half, q1) and _ic_inside(c, half, q2):
				_canvas.draw_line(q1, q2, Color(1, 1, 1, (0.5 + 0.35 * st[2]) * a), 2.5, true)
		var bob: float = sin(st[0] * TAU * 0.35) * (0.05 + 0.1 * st[2])
		var foot := c + Vector2(0, gy).rotated(sl)
		var sz: float = r * (0.95 if _ic_pose != "belly" else 1.05)
		_draw_pinpouin(foot, sz, _ic_pose, _ic_flip, a, sl, Vector2(1.0 + bob * 0.5, 1.0 - bob), true)
	else:
		# en l'air : Pinpouin descend et se pose (le PUMP en l'air fait
		# redescendre plus vite), puis recommence ; plus vite quand on appuie
		_canvas.draw_line(c + Vector2(-half.x, gy), c + Vector2(half.x, gy), Color(IC_TEAL, 0.95 * a), 4.0, true)
		var u: float = fposmod(st[0] * 0.45, 1.0)
		var fall := minf(1.0, u / 0.7)
		var fy := -size.y * 0.5 * (1.0 - pow(fall, 1.6))
		var sq := Vector2.ONE
		if u >= 0.7:
			var k := sin(PI * minf(1.0, (u - 0.7) / 0.18))
			sq = Vector2(1.0 + 0.1 * k, 1.0 - 0.18 * k)
			for sd in [-1.0, 1.0]:
				_canvas.draw_circle(c + Vector2(sd * r * (0.35 + 0.3 * (u - 0.7)), gy - 4), 3.0 * (1.0 - (u - 0.7) / 0.3), Color(1, 1, 1, 0.8 * a))
		else:
			for sd in [-1.0, 1.0]:
				var top := c + Vector2(sd * r * 0.18, gy + fy - r * 0.8)
				if _ic_inside(c, half, top):
					_canvas.draw_line(top, top - Vector2(0, r * (0.2 + 0.2 * st[2])), Color(1, 1, 1, 0.6 * a), 2.5, true)
		_draw_pinpouin(c + Vector2(0, gy + fy), r * 0.8, _ic_pose, _ic_flip, a, 0.0, sq, true)


## Point local (x, y) tourné de sl autour de c, ramené dans l'intérieur du bouton.
func _ic_clip_point(c: Vector2, half: Vector2, local: Vector2, sl: float) -> Vector2:
	var dir := Vector2(1, 0).rotated(sl) * signf(local.x)   # le long de la pente, du côté de local.x
	var base := c + Vector2(0, local.y).rotated(sl)
	var p := base + Vector2(absf(local.x), 0).rotated(sl) * signf(local.x)
	if _ic_inside(c, half, p):
		return p
	# on recule le long de la pente jusqu'au bord du bouton
	var lo := 0.0
	var hi := absf(local.x)
	for _i in 12:
		var mid := (lo + hi) * 0.5
		if _ic_inside(c, half, base + dir * mid):
			lo = mid
		else:
			hi = mid
	return base + dir * lo


func _ic_inside(c: Vector2, half: Vector2, p: Vector2) -> bool:
	return absf(p.x - c.x) <= half.x and absf(p.y - c.y) <= half.y


# --- TIRER : élastique de lance-pierre ------------------------------------------
## Entre le point touché et le doigt : il s'étire, puis claque en orange quand
## on tire (au-delà de PULL_DISTANCE, comme avant).
func _draw_pull_elastic(origin: Vector2) -> void:
	var finger := origin + _aim_vec
	var col := IC_ORANGE if _pulling else Color(1, 1, 1)
	# repère discret : la distance à franchir pour tirer
	_canvas.draw_arc(origin, PULL_DISTANCE, 0, TAU, 64, Color(col, 0.35), 2.0, true)
	var v := finger - origin
	var nrm := Vector2(-v.y, v.x).normalized() if v.length() > 1.0 else Vector2(0, 1)
	for sd in [-1.0, 1.0]:
		var post: Vector2 = origin + nrm * 16.0 * sd
		_canvas.draw_line(post, finger, Color(IC_DARK, 0.8), 9.0, true)
		_canvas.draw_line(post, finger, Color(col, 0.95), 5.0, true)
		_canvas.draw_circle(post, 6.0, Color(IC_DARK, 0.9))
	_canvas.draw_circle(finger, 16.0, Color(col, 0.9))
	_canvas.draw_arc(finger, 16.0, 0, TAU, 32, Color(IC_DARK, 0.9), 3.0, true)
	var t := "TIRE !" if _pulling else "étire pour tirer"
	var tw := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_canvas.draw_string(_font, origin + Vector2(-tw * 0.5, -PULL_DISTANCE - 12), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(col, 0.95))


# =============================================================================
#  [GUIDE 2.42] GUIDE LUMINEUX SUR LES BOUTONS (voir GuideLights.gd)
# -----------------------------------------------------------------------------
#  Un anneau doré se referme vers le bouton et le touche pile au bon moment ;
#  puis un halo qui pulse = « maintenant » (PUMP : tant qu'il faut tenir).
#  Grappin : un rond doré tapote là où toucher l'écran. La lumière baisse
#  quand le joueur réussit le geste plusieurs fois de suite.
# =============================================================================
const GUIDE_GLOW := Color(1.0, 0.93, 0.45)


func _draw_guide() -> void:
	var g = GuideLights.current
	if g == null or not is_instance_valid(g) or not g.active():
		return
	var t: float = Time.get_ticks_msec() / 1000.0
	for b in _buttons:
		var acts := []
		match b.id:
			"act":
				var lab := _act_label()
				if lab == "SAUT":
					acts = ["jump"]
				elif lab == "FIGURE":
					acts = ["trix"]
			"pump", "right":
				acts = ["pump"]
		for a in acts:
			var st: Array = g.state[a]
			var s: float = g.strength(a)
			if st[0] == "" or s <= 0.0:
				continue
			var c: Vector2 = _pos(b)
			if b.id == "pump" and _scheme == "v3" and Settings.touch_look == Settings.TOUCH_LOOK_ICONS:
				_guide_rect(c, Vector2(b.r * 2.3, b.r * 1.4), st, s, t)
			else:
				_guide_circle(c, float(b.r), st, s, t)
	# grappin : là où toucher
	var hs: Array = g.state["hook"]
	var hstr: float = g.strength("hook")
	if hs[0] != "" and hstr > 0.0 and _hook_finger == -1:
		var p: Vector2 = g.tap_pos
		if hs[0] == "ring":
			var rr: float = lerpf(80.0, 26.0, _ic_ease(hs[1]))
			_canvas.draw_arc(p, rr, 0, TAU, 48, Color(GUIDE_GLOW, (0.4 + 0.55 * hs[1]) * hstr), 4.0 + 3.0 * hs[1], true)
		var bob: float = sin(t * TAU * 2.5) * 5.0 if hs[0] == "ring" else 0.0
		_canvas.draw_circle(p + Vector2(0, bob), 22.0, Color(GUIDE_GLOW, (0.55 if hs[0] == "ring" else 0.85) * hstr))
		_canvas.draw_arc(p + Vector2(0, bob), 22.0, 0, TAU, 32, Color(1, 1, 1, 0.95 * hstr), 3.0, true)


func _guide_circle(c: Vector2, r: float, st: Array, s: float, t: float) -> void:
	if st[0] == "ring":
		var rr: float = lerpf(r * 1.9, r * 1.08, _ic_ease(st[1]))
		_canvas.draw_arc(c, rr, 0, TAU, 64, Color(GUIDE_GLOW, (0.35 + 0.6 * st[1]) * s), 4.0 + 4.0 * st[1], true)
	else:
		var p := 0.5 + 0.5 * sin(t * TAU * 3.0)
		for w_a in [[18.0, 0.18], [9.0, 0.4], [4.0, 0.95]]:
			_canvas.draw_arc(c, r * 1.08 + 2.0, 0, TAU, 64, Color(GUIDE_GLOW, w_a[1] * (0.7 + 0.3 * p) * s), w_a[0], true)


var _guide_box := StyleBoxFlat.new()

func _guide_rect(c: Vector2, size: Vector2, st: Array, s: float, t: float) -> void:
	_guide_box.draw_center = false
	_guide_box.anti_aliasing = true
	if st[0] == "ring":
		var k: float = lerpf(1.6, 1.06, _ic_ease(st[1]))
		var sz := size * k
		_guide_box.set_corner_radius_all(int(sz.y * 0.3))
		_guide_box.set_border_width_all(int(4.0 + 4.0 * st[1]))
		_guide_box.border_color = Color(GUIDE_GLOW, (0.35 + 0.6 * st[1]) * s)
		_canvas.draw_style_box(_guide_box, Rect2(c - sz * 0.5, sz))
	else:
		var p := 0.5 + 0.5 * sin(t * TAU * 3.0)
		for w_a in [[14, 0.18], [8, 0.4], [4, 0.95]]:
			var sz2 := size * 1.06 + Vector2(w_a[0], w_a[0])
			_guide_box.set_corner_radius_all(int(sz2.y * 0.3))
			_guide_box.set_border_width_all(w_a[0])
			_guide_box.border_color = Color(GUIDE_GLOW, w_a[1] * (0.7 + 0.3 * p) * s)
			_canvas.draw_style_box(_guide_box, Rect2(c - sz2 * 0.5, sz2))
