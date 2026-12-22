class_name GuideLights
extends CanvasLayer
# =============================================================================
#  [GUIDE 2.42] GUIDE LUMINEUX
# -----------------------------------------------------------------------------
#  Demande de l'équipe (21/12) : « pour le mode enfant (un peu plus grand),
#  juste illuminer les boutons quand il faudrait qu'il appuie, comme le
#  meilleur des bots ». Réponses : option pour TOUT LE MONDE (Options -> Jeu ->
#  « Guide lumineux » : Auto = en mode enfant, Toujours, Jamais) ; sur PC et
#  à la manette, la touche s'allume près de Pinpouin ; l'aide qui baisse quand
#  on réussit : « comme tu le sens ». Maquette validée : vidéo 32.
#
#  Ce que fait le guide :
#   - il regarde, à chaque image, ce que ferait un très bon joueur À LA PLACE
#     du joueur, depuis la VRAIE position de Pinpouin (pas une course
#     enregistrée : le conseil reste juste même si l'on s'en écarte). Ses
#     règles sont celles du pilote automatique et des bots (KidAssist.gd), et
#     celles du grappin automatique (HookAuto.gd) pour le grappin ;
#   - il s'allume UN PEU AVANT le bon moment (LEAD s, le temps de réaction
#     d'un enfant) : un anneau se referme vers le bouton et le touche pile au
#     bon moment ; puis un halo qui pulse = « maintenant » (ou « continue »,
#     pour PUMP qu'il faut tenir) ;
#   - grappin : un rond doré tapote là où toucher l'écran (sur la ligne
#     Pinpouin -> prise : toucher là vise juste) ; sur PC : la touche ;
#   - FIGURE : seulement s'il a le temps de la finir avant de retomber ;
#   - l'aide baisse : après HINT_FADE_AT réussites d'affilée d'un geste, sa
#     lumière devient discrète ; après HINT_HIDE_AT, elle disparaît ; elle
#     revient au premier raté (un moment conseillé où l'on n'a pas appuyé).
#  Le dessin sur les boutons tactiles est fait par TouchControls (il lit
#  GuideLights.current) ; ce nœud dessine les touches, sur PC et manette.
#  Pas dans le tuto ni le dojo (ils guident déjà), pas pendant le pilote du
#  mode enfant (c'est lui qui joue).
# =============================================================================

const LEAD := 0.45              # s : l'anneau commence à se refermer avant le bon moment
const WINDOW := 0.5             # s : un appui jusque-là après le bon moment = réussi
const HINT_FADE_AT := 3         # réussites d'affilée -> lumière discrète
const HINT_HIDE_AT := 6         # réussites d'affilée -> plus de lumière
const PUMP_VY := 40.0           # px/s : PUMP dès qu'on descend plus vite (bon joueur)
const TRICK_AIR := 1.2          # s de vol au moins pour conseiller une figure
const JUMP_PROBE := 1400.0      # px devant : on cherche un trou jusque-là
const ACTIONS := ["jump", "pump", "hook", "trix"]

static var current: GuideLights = null

var player = null
## état de chaque action : [sorte ("" / "ring" / "now"), avancement 0..1]
var state := {"jump": ["", 0.0], "pump": ["", 0.0], "hook": ["", 0.0], "trix": ["", 0.0]}
## point de l'écran où toucher pour le grappin (repère 1024 × 720 des boutons)
var tap_pos := Vector2.ZERO
var _streak := {"jump": 0, "pump": 0, "hook": 0, "trix": 0}   # réussites d'affilée
var _open := {}                 # action -> temps restant pour répondre au conseil « maintenant »
var _prev := {}                 # action -> appuyée à l'image d'avant
var _t := 0.0
var _canvas: Control


func setup(p) -> void:
	player = p


func _ready() -> void:
	current = self
	layer = 55   # au-dessus du jeu, sous le pilote et les menus
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_keys)
	add_child(_canvas)


func _exit_tree() -> void:
	if current == self:
		current = null


## Le guide est-il en marche en ce moment ?
func active() -> bool:
	if player == null or not is_instance_valid(player) or not Settings.guide_lights_on():
		return false
	if Settings.is_tutorial_scene() or Settings.is_dojo_scene():
		return false
	if not (RaceManager.racing or RaceManager.free_ride):
		return false
	for k in get_tree().get_nodes_in_group("kid_assist"):
		if k.get("pilot"):
			return false
	return true


## Opacité de la lumière d'une action (baisse avec les réussites d'affilée).
func strength(action: String) -> float:
	var n: int = _streak.get(action, 0)
	if n >= HINT_HIDE_AT:
		return 0.0
	if n >= HINT_FADE_AT:
		return 0.45
	return 1.0


func _physics_process(delta: float) -> void:
	_t += delta
	for a in ACTIONS:
		state[a] = ["", 0.0]
	if not active() or player._respawning:
		_canvas.queue_redraw()
		return
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var on_ground: bool = player.is_on_ground
	var hooked: bool = player.chain.hooked or player.chain.flying
	var auto_hook: bool = Settings.hook_auto >= Settings.HOOK_AUTO_FIRE
	# --- PUMP : dans les descentes (au sol), et au bas du balancier ---
	if on_ground and not hooked and player._velocity.y > PUMP_VY and not player.pump_blocked():
		state["pump"] = ["now", 1.0]
	elif player.chain.hooked and (player.global_position - player.chain.tip).normalized().y > 0.85:
		state["pump"] = ["now", 1.0]
	# --- SAUT : au bord d'un trou (comme les bots du Sans fin) ---
	if on_ground and not hooked:
		var edge = _gap_ahead(space)
		if edge != null:
			var vx: float = maxf(absf(player._velocity.x), 150.0)
			var lead_px: float = maxf(70.0, absf(player._velocity.x) * 0.10)
			var t_edge: float = (absf(edge - player.global_position.x) - lead_px) / vx
			if t_edge <= 0.05:
				state["jump"] = ["now", 1.0]
			elif t_edge < LEAD:
				state["jump"] = ["ring", 1.0 - t_edge / LEAD]
	# --- FIGURE : un long vol devant (le temps de la finir) ---
	if not on_ground and not hooked and str(player._states.current.sub_state_name) != "TRIXING":
		var air: float = _flight_time(space)
		if air > TRICK_AIR:
			state["trix"] = ["now", 1.0]
	# --- GRAPPIN : Pinpouin va rater, une prise est à portée (sauf grappin auto) ---
	var ha = player.get_node_or_null("HookAuto")
	var need: int = ha._need_level() if (ha != null and not auto_hook and not on_ground and not hooked) else 0
	if need > 0:
		var target = ha._pick_target(need == 2)
		if target != null and need == 1 and target.y > player.global_position.y - 60.0:
			target = null
		if target != null:
			var d: float = (target - player.global_position).length()
			var ok_dir: bool = target.y <= player.global_position.y + 500.0
			if ok_dir and d <= HookAuto.RANGE_MAX:
				state["hook"] = ["now", 1.0]
			elif ok_dir and d < HookAuto.RANGE_MAX + 400.0:
				state["hook"] = ["ring", 1.0 - (d - HookAuto.RANGE_MAX) / 400.0]
			var xf: Transform2D = get_viewport().get_canvas_transform()
			var ps: Vector2 = xf * player.global_position
			var ts: Vector2 = xf * target
			var dir: Vector2 = (ts - ps).normalized()
			var vis: Vector2 = get_viewport().get_visible_rect().size
			tap_pos = (ps + dir * 260.0).clamp(Vector2(60, 70), vis - Vector2(160, 80))
	_track_success(delta)
	_canvas.queue_redraw()


## Réussites : un appui pendant un conseil « maintenant », ou jusqu'à WINDOW s
## après. Pas d'appui du tout : raté, la lumière revient en entier.
func _track_success(delta: float) -> void:
	for a in ACTIONS:
		var pressed: bool = Input.is_action_pressed(a)
		var edge: bool = pressed and not _prev.get(a, false)
		_prev[a] = pressed
		var now: bool = state[a][0] == "now"
		if now and not _open.has(a):
			_open[a] = WINDOW          # nouveau conseil : on attend la réponse
		if not _open.has(a):
			continue
		if _open[a] >= 0.0 and (edge or (a == "pump" and pressed)):
			_streak[a] = _streak.get(a, 0) + 1
			_open[a] = -1.0            # répondu
		if not now:
			if _open[a] >= 0.0:
				_open[a] -= delta
				if _open[a] < 0.0:
					_streak[a] = 0     # pas de réponse : la lumière revient
					_open.erase(a)
			else:
				_open.erase(a)


## Début du prochain trou devant (x), ou null. Repris de KidAssist._gap_start.
func _gap_ahead(space: PhysicsDirectSpaceState2D):
	var fwd: float = signf(player._velocity.x) if absf(player._velocity.x) > 50.0 else float(player.facing)
	var x0: float = player.global_position.x
	var y0: float = player.global_position.y
	var x := x0
	while absf(x - x0) < JUMP_PROBE:
		x += 48.0 * fwd
		var q := PhysicsRayQueryParameters2D.create(Vector2(x, y0 - 300.0), Vector2(x, y0 + 900.0), player.collision_mask, [player.get_rid()])
		var r: Dictionary = space.intersect_ray(q)
		if r.is_empty() or r.normal.y > -0.6:
			return x
	return null


## Temps de vol avant de toucher quelque chose (-1 : jamais en 3 s).
func _flight_time(space: PhysicsDirectSpaceState2D) -> float:
	var pos: Vector2 = player.global_position
	var vel: Vector2 = player._velocity
	var kd: float = player.drag_coefficient() if player.has_method("drag_coefficient") else 0.0
	for k in range(60):
		var sp: float = vel.length()
		if sp > 1.0:
			vel -= vel / sp * kd * sp * sp * 0.05   # résistance de l'air, comme le jeu
		var nv: Vector2 = vel + Vector2(0, player.gravity * 0.05)
		var np: Vector2 = pos + nv * 0.05
		var q := PhysicsRayQueryParameters2D.create(pos, np + Vector2(0, 20), player.collision_mask, [player.get_rid()])
		var r: Dictionary = space.intersect_ray(q)
		if not r.is_empty():
			return k * 0.05
		pos = np
		vel = nv
	return 3.0


# --- PC et manette : la touche à presser, près de Pinpouin ----------------------
const KEY_SHORT := {"Flèche haut": "↑", "Flèche bas": "↓", "Flèche gauche": "←", "Flèche droite": "→"}
const KEY_OFFSETS := {"pump": Vector2(0, -78), "hook": Vector2(110, -128), "jump": Vector2(-110, -128), "trix": Vector2(0, -150)}
const KEY_WORDS := {"pump": "PUMP", "hook": "", "jump": "", "trix": "FIGURE"}
const GLOW := Color(1.0, 0.93, 0.45)


func _draw_keys() -> void:
	if Settings.controls == Settings.TOUCH or not active():
		return
	var ps: Vector2 = get_viewport().get_canvas_transform() * player.global_position
	var font: Font = ThemeDB.fallback_font
	for a in ACTIONS:
		var st: Array = state[a]
		var a_str: float = strength(a)
		if st[0] == "" or a_str <= 0.0:
			continue
		var key: String = TutorialSign.resolve_text("{%s}" % a).split(" ou ")[0]
		key = KEY_SHORT.get(key, key)
		var word: String = KEY_WORDS[a]
		var label := key + ("  " + word if word != "" else "")
		var fs := 22
		var tw: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var w: float = maxf(44.0, tw + 26.0)
		var h := 44.0
		var k: float = st[1]
		var alpha: float = (0.5 + 0.5 * k if st[0] == "ring" else 1.0) * a_str
		var sc: float = lerpf(0.8, 1.0, k) if st[0] == "ring" else 1.0 + 0.06 * sin(_t * TAU * 3.0)
		var c: Vector2 = ps + KEY_OFFSETS[a]
		_canvas.draw_set_transform(c, 0.0, Vector2(sc, sc))
		var r := Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h))
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(9)
		sb.bg_color = Color(0.04, 0.07, 0.16, 0.8 * alpha)
		_canvas.draw_style_box(sb, Rect2(r.position + Vector2(0, 4), r.size))
		sb.bg_color = Color(1, 1, 1, 0.95 * alpha)
		sb.border_color = Color(GLOW, alpha)
		sb.set_border_width_all(4 if st[0] == "now" else 2)
		_canvas.draw_style_box(sb, r)
		_canvas.draw_string(font, Vector2(-tw * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.06, 0.09, 0.2, alpha))
		_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
