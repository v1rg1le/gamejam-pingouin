class_name KeyBindings
extends RefCounted

# =============================================================================
#  [TOUCHES 2.6] Changer les touches (Options → onglet « Touches »)
# -----------------------------------------------------------------------------
#  Demande de l'équipe (09/12) : « Est-ce que dans les options tu peux mettre
#  la possibilité de remap les touches ? »
#
#  Principe :
#   - chaque action du jeu (avancer, saut, PUMP, figure, tourner, grappin,
#     tirer) a 2 CASES au clavier / souris et 2 CASES à la manette ;
#   - les touches d'origine sont celles du projet (project.godot, section
#     [input]) : on en garde une copie au lancement (capture_defaults) pour
#     pouvoir tout remettre comme avant ;
#   - un changement modifie l'InputMap tout de suite (tout le jeu suit : les
#     panneaux du tuto, la carte d'aide au départ et les touches dessinées
#     du tuto lisent l'InputMap via TutorialSign.resolve_text) et il est
#     enregistré dans user://pinpouin.cfg, section [touches] ;
#   - au lancement, Settings._load_options() appelle apply_saved().
#
#  Format enregistré (une entrée par action modifiée) :
#   touches/<action> = {"k": ["k:65", "m:1"], "p": ["b:0", "a:5:1"]}
#   k:<keycode>  touche du clavier       m:<bouton>   bouton de la souris
#   b:<bouton>   bouton de manette       a:<axe>:<±1> gâchette / stick dans un sens
#   (une case vide = chaîne vide)
#
#  Ce qui ne se change PAS (touches « système », refusées si on les choisit) :
#  Échap et Start / Back (pause, retour), Tab (passer un atelier du tuto),
#  F2 / F3 / F11 (réglages, vitesse, plein écran). La visée du grappin à la
#  manette reste au stick droit. Les boutons tactiles ne sont pas concernés.
# =============================================================================

const CFG_SECTION := "touches"
const SLOTS := 2   # cases par appareil (clavier / manette) et par action

## Actions qu'on peut changer : [action, nom affiché, petite explication]
const ACTIONS := [
	["move_right", "Avancer", "Manette : aussi le stick gauche"],
	["move_left", "Reculer", "Manette : aussi le stick gauche"],
	["jump", "Saut", ""],
	["pump", "PUMP", "Prendre de la vitesse"],
	["trix", "Figure", "En l'air"],
	["rotate_trigo", "Tourner ↺", "Bec en l'air (FEET RIDE, BACK FOOT)"],
	["rotate_horaire", "Tourner ↻", "Bec en avant (BEAK)"],
	["hook", "Grappin", "Lancer / garder"],
	["pull", "Tirer", "Accroché au grappin"],
	# [ZOOM 2.38] zoom à la manette et au clavier (demande de l'équipe : L2 / R2
	# étaient pris par les rotations, donc croix ▶ / ◀ par défaut ; pavé + / −)
	["zoom_in", "Zoom +", "Voir de plus près (les deux ensemble : zoom auto)"],
	["zoom_out", "Zoom −", "Voir plus loin (les deux ensemble : zoom auto)"],
]

## Paires qui PARTAGENT une touche d'origine sans se gêner (le jeu choisit
## selon le moment) : choisir la même touche ne les « échange » pas.
##  - Tirer et Figure : Maj (on tire accroché, on fait une figure en l'air) ;
##  - PUMP et Tourner ↻ : RT à la manette (d'origine).
const COMPATIBLE := [["pull", "trix"], ["pump", "rotate_horaire"]]

## Touches et boutons réservés (refusés)
const RESERVED_KEYS := [KEY_ESCAPE, KEY_TAB, KEY_F2, KEY_F3, KEY_F11]
const RESERVED_PAD := [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE]

static var _defaults := {}   # action -> Array d'InputEvent d'origine (copies)


## Copie des touches d'origine (une seule fois, avant d'appliquer les changements).
static func capture_defaults() -> void:
	if not _defaults.is_empty():
		return
	for a in ACTIONS:
		var list := []
		if InputMap.has_action(a[0]):
			for ev in InputMap.action_get_events(a[0]):
				list.append(ev.duplicate())
		_defaults[a[0]] = list


## Vrai pour un événement de manette (bouton ou axe), faux pour clavier / souris.
static func is_pad(ev: InputEvent) -> bool:
	return ev is InputEventJoypadButton or ev is InputEventJoypadMotion


static func _in_group(ev: InputEvent, pad: bool) -> bool:
	if pad:
		return is_pad(ev)
	return ev is InputEventKey or ev is InputEventMouseButton


## Les cases d'une action pour un appareil : tableau de SLOTS (InputEvent ou null).
static func slots(action: String, pad: bool) -> Array:
	var out := []
	if InputMap.has_action(action):
		for ev in InputMap.action_get_events(action):
			if _in_group(ev, pad) and not _is_stick_aim(ev, action):
				out.append(ev)
	# (en tactile, Settings retire les clics souris du grappin : on les montre quand même)
	if not pad and Settings._removed_mouse_events.has(action):
		for ev in Settings._removed_mouse_events[action]:
			out.append(ev)
	while out.size() < SLOTS:
		out.append(null)
	return out.slice(0, SLOTS)


## Le stick gauche (avancer / reculer à la manette) n'est pas « une case » :
## il reste toujours là, en plus des cases.
static func _is_stick_aim(ev: InputEvent, action: String) -> bool:
	return ev is InputEventJoypadMotion and ev.axis == JOY_AXIS_LEFT_X and action in ["move_right", "move_left"]


## Remplace les cases d'un appareil pour une action (InputMap + enregistrement).
static func set_slots(action: String, pad: bool, new_slots: Array, save := true) -> void:
	if not InputMap.has_action(action):
		return
	for ev in InputMap.action_get_events(action):
		if _in_group(ev, pad) and not _is_stick_aim(ev, action):
			InputMap.action_erase_event(action, ev)
	if not pad:
		Settings._removed_mouse_events.erase(action)
	for ev in new_slots:
		if ev != null:
			InputMap.action_add_event(action, ev)
	Input.action_release(action)   # pas d'action « restée appuyée » pendant le changement
	if not pad:
		# en tactile, les clics souris du grappin sont retirés (Settings) : on refait ce tri
		Settings._update_mouse_bindings()
	if save:
		_save(action)


## Met `ev` dans la case `index`. Si une autre action l'utilise déjà sur le
## même appareil, elles ÉCHANGENT leurs touches (sauf paires COMPATIBLE).
## Renvoie le nom de l'action échangée ("" si aucune).
static func assign(action: String, pad: bool, index: int, ev: InputEvent) -> String:
	var mine := slots(action, pad)
	var old = mine[index]
	var swapped := ""
	if ev != null:
		# déjà dans une autre case de la même action : on la vide
		for i in SLOTS:
			if i != index and mine[i] != null and same(mine[i], ev):
				mine[i] = null
		for a in ACTIONS:
			var other: String = a[0]
			if other == action or _compatible(action, other):
				continue
			var theirs := slots(other, pad)
			for i in SLOTS:
				if theirs[i] != null and same(theirs[i], ev):
					theirs[i] = old   # l'autre action reçoit l'ancienne touche (ou rien)
					set_slots(other, pad, theirs)
					swapped = a[1]
	mine[index] = ev
	set_slots(action, pad, mine)
	return swapped


static func _compatible(a: String, b: String) -> bool:
	for pair in COMPATIBLE:
		if (pair[0] == a and pair[1] == b) or (pair[0] == b and pair[1] == a):
			return true
	return false


## Remet toutes les touches d'origine et efface l'enregistrement.
static func reset_all() -> void:
	capture_defaults()
	for a in ACTIONS:
		for pad in [false, true]:
			var list := []
			for ev in _defaults.get(a[0], []):
				if _in_group(ev, pad) and not _is_stick_aim(ev, a[0]):
					list.append(ev.duplicate())
			set_slots(a[0], pad, list, false)
	var cfg := ConfigFile.new()
	cfg.load(Settings.OPTIONS_PATH)
	if cfg.has_section(CFG_SECTION):
		cfg.erase_section(CFG_SECTION)
	cfg.save(Settings.OPTIONS_PATH)


## Vrai si les touches actuelles sont celles d'origine.
static func is_default() -> bool:
	var cfg := ConfigFile.new()
	cfg.load(Settings.OPTIONS_PATH)
	return not cfg.has_section(CFG_SECTION)


## Au lancement : applique les touches enregistrées.
static func apply_saved() -> void:
	capture_defaults()
	var cfg := ConfigFile.new()
	if cfg.load(Settings.OPTIONS_PATH) != OK or not cfg.has_section(CFG_SECTION):
		return
	for a in ACTIONS:
		if not cfg.has_section_key(CFG_SECTION, a[0]):
			continue
		var d = cfg.get_value(CFG_SECTION, a[0])
		if not d is Dictionary:
			continue
		for pad in [false, true]:
			var key := "p" if pad else "k"
			if not d.has(key):
				continue
			var list := []
			for code in d[key]:
				list.append(decode(String(code)))
			set_slots(a[0], pad, list, false)


static func _save(action: String) -> void:
	var d := {}
	for pad in [false, true]:
		var codes := []
		for ev in slots(action, pad):
			codes.append(encode(ev))
		d["p" if pad else "k"] = codes
	var cfg := ConfigFile.new()
	cfg.load(Settings.OPTIONS_PATH)   # on garde les autres sections (records, options…)
	cfg.set_value(CFG_SECTION, action, d)
	cfg.save(Settings.OPTIONS_PATH)


# --- événements <-> texte ----------------------------------------------------------
static func encode(ev) -> String:
	if ev == null:
		return ""
	if ev is InputEventKey:
		return "k:%d" % (ev.keycode if ev.keycode != 0 else ev.physical_keycode)
	if ev is InputEventMouseButton:
		return "m:%d" % ev.button_index
	if ev is InputEventJoypadButton:
		return "b:%d" % ev.button_index
	if ev is InputEventJoypadMotion:
		return "a:%d:%d" % [ev.axis, 1 if ev.axis_value > 0.0 else -1]
	return ""


static func decode(code: String) -> InputEvent:
	var p := code.split(":")
	if p.size() < 2:
		return null
	match p[0]:
		"k":
			var k := InputEventKey.new()
			k.keycode = int(p[1])
			return k
		"m":
			var m := InputEventMouseButton.new()
			m.button_index = int(p[1])
			return m
		"b":
			var b := InputEventJoypadButton.new()
			b.button_index = int(p[1])
			b.device = -1   # toutes les manettes
			return b
		"a":
			if p.size() < 3:
				return null
			var a := InputEventJoypadMotion.new()
			a.axis = int(p[1])
			a.axis_value = 1.0 if int(p[2]) > 0 else -1.0
			a.device = -1
			return a
	return null


## Copie « propre » d'un événement reçu (on ne garde que la touche / le bouton).
static func clean(ev: InputEvent) -> InputEvent:
	return decode(encode(ev))


static func same(a: InputEvent, b: InputEvent) -> bool:
	return a != null and b != null and encode(a) == encode(b)


static func is_reserved(ev: InputEvent) -> bool:
	if ev is InputEventKey:
		return (ev.keycode if ev.keycode != 0 else ev.physical_keycode) in RESERVED_KEYS
	if ev is InputEventJoypadButton:
		return ev.button_index in RESERVED_PAD
	return false


## Nom COURT pour une case (les boutons sont étroits : « Flèche droite »
## devenait « Flèche dro ») ; le nom complet reste en bulle d'aide.
static func short_name(ev) -> String:
	var n := event_name(ev)
	return {"Flèche haut": "↑", "Flèche bas": "↓", "Flèche gauche": "←", "Flèche droite": "→",
		"Clic gauche": "Clic G", "Clic droit": "Clic D", "Clic molette": "Clic M",
		"Croix haut": "Croix ↑", "Croix bas": "Croix ↓", "Croix gauche": "Croix ←", "Croix droite": "Croix →"}.get(n, n)


## Nom lisible d'une case (« Espace », « Clic gauche », « A », « RT »…).
static func event_name(ev) -> String:
	if ev == null:
		return "—"
	if ev is InputEventKey:
		return TutorialSign._key_name(ev.keycode if ev.keycode != 0 else ev.physical_keycode)
	if ev is InputEventMouseButton:
		return {MOUSE_BUTTON_LEFT: "Clic gauche", MOUSE_BUTTON_RIGHT: "Clic droit", MOUSE_BUTTON_MIDDLE: "Clic molette",
			MOUSE_BUTTON_XBUTTON1: "Souris 4", MOUSE_BUTTON_XBUTTON2: "Souris 5"}.get(ev.button_index, "Souris %d" % ev.button_index)
	if ev is InputEventJoypadButton:
		return TutorialSign.JOY_BUTTON_NAMES.get(ev.button_index, "Bouton %d" % ev.button_index)
	if ev is InputEventJoypadMotion:
		if TutorialSign.JOY_AXIS_NAMES.has(ev.axis):
			return TutorialSign.JOY_AXIS_NAMES[ev.axis]
		var stick: String = {JOY_AXIS_LEFT_X: "Stick G", JOY_AXIS_LEFT_Y: "Stick G", JOY_AXIS_RIGHT_X: "Stick D", JOY_AXIS_RIGHT_Y: "Stick D"}.get(ev.axis, "Axe %d" % ev.axis)
		var dir: String
		if ev.axis == JOY_AXIS_LEFT_X or ev.axis == JOY_AXIS_RIGHT_X:
			dir = " ▶" if ev.axis_value > 0.0 else " ◀"
		else:
			dir = " ▼" if ev.axis_value > 0.0 else " ▲"
		return stick + dir
	return "?"
