extends CanvasLayer
class_name TutoStage

# =============================================================================
#  [TUTO 2.5] TutoStage : LA « MISE EN SCÈNE » DU TUTO (repère, grands mots)
# -----------------------------------------------------------------------------
#  Refonte du tuto demandée par l'équipe (08/12) : présentation moderne et
#  dynamique, 1 à 3 mots maximum à l'écran, plus aucun paragraphe.
#  Ce calque dessine (tout en _draw, animé en temps réel, au-dessus du jeu) :
#   - le REPÈRE en haut au centre : « 3/13  BEAK » et une rangée de
#     pastilles (atelier réussi = ✓ vert, atelier en cours = jaune qui bat) ;
#   - les GRANDS MOTS au centre : « Regarde ! », « À toi ! », « Encore ! »,
#     « 3, 2, 1… GO ! » (petit « pop » à l'apparition, puis fondu) ;
#   - l'ÉCLAT de réussite près de Pinpouin : le nom de la technique
#     (« TAIL ! », « COMBO ×2 ! »…) grossit, monte et s'efface avec des étoiles ;
#   - pendant la DÉMO du fantôme : les boutons qui s'allument sur son chemin
#     (GestureArt) et le verbe près du fantôme, plus le petit « ▶▶ » qui dit
#     qu'un toucher passe la démo.
#  Ce calque n'est PAS agrandi par UiScaler : on dessine dans le repère des
#  boutons tactiles et de la position des personnages à l'écran, et on
#  multiplie les tailles par Settings.hud_scale() (plus gros sur téléphone).
#  Rien ici n'attrape les doigts (mouse_filter IGNORE).
# =============================================================================

const GOLD := Color(1, 0.94, 0.4)
const GREEN := Color(0.45, 1, 0.55)
const ORANGE := Color(1, 0.62, 0.3)
const NAVY := Color(0.06, 0.1, 0.22)

const BIG_TIME := 1.0       # s : durée par défaut d'un grand mot
const BURST_TIME := 1.3     # s : éclat de réussite
const LIGHT_TIME := 0.75    # s : un bouton allumé pendant la démo
const NEAR_TIME := 1.1      # s : un verbe près du fantôme

var _canvas: Control
# repère
var _tr_index := -1          # atelier en cours (-1 : repère caché)
var _tr_count := 0
var _tr_title := ""
var _tr_done: Array = []
var _tr_ms := 0              # dernier changement (petit rebond)
# effets en cours : [{kind, text, sub, color, ms, dur, node, data}]
var _fx: Array = []
var _demo_on := false        # « ▶▶ » visible (démo en cours)
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	layer = 52   # au-dessus des boutons tactiles et du geste (ActionPrompt, 51)


func _ready() -> void:
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)


# --- API (appelée par TutorialCoach) ----------------------------------------------
## Repère en haut : atelier `i` (0..n-1) sur `n`, son titre, et les ateliers déjà réussis.
func set_tracker(i: int, n: int, title: String, done: Array) -> void:
	_tr_index = i
	_tr_count = n
	_tr_title = title
	_tr_done = done.duplicate()
	_tr_ms = Time.get_ticks_msec()
	_canvas.queue_redraw()


func hide_tracker() -> void:
	_tr_index = -1
	_canvas.queue_redraw()


## Grand mot au centre de l'écran (+ un petit mot dessous, option).
func big(text: String, sub := "", dur := BIG_TIME, color := GOLD) -> void:
	_fx = _fx.filter(func(f): return f.kind != "big")   # un seul grand mot à la fois
	_fx.append({"kind": "big", "text": text, "sub": sub, "color": color, "ms": Time.get_ticks_msec(), "dur": dur})


## Éclat de réussite au-dessus de `node` (Pinpouin) : le nom de la technique.
func burst(text: String, node: Node2D, color := GOLD) -> void:
	var stars := []
	for k in 12:
		stars.append({"a": TAU * k / 12.0 + _rng.randf_range(-0.2, 0.2), "v": _rng.randf_range(160.0, 300.0)})
	_fx.append({"kind": "burst", "text": text, "color": color, "ms": Time.get_ticks_msec(), "dur": BURST_TIME,
		"node": node, "data": stars})
	Sfx.play("figure_ok", -4.0)


## Démo : le bouton de `action` s'allume un instant (le fantôme vient d'appuyer).
func light(action: String, g: Dictionary) -> void:
	var d := g.duplicate()
	d["action"] = action
	_fx = _fx.filter(func(f): return not (f.kind == "light" and f.data.action == action))
	_fx.append({"kind": "light", "ms": Time.get_ticks_msec(), "dur": LIGHT_TIME, "data": d})


## Démo : un verbe près du fantôme (`node`), quelques instants.
func say_near(text: String, node: Node2D, dur := NEAR_TIME) -> void:
	_fx = _fx.filter(func(f): return f.kind != "near")
	_fx.append({"kind": "near", "text": text, "ms": Time.get_ticks_msec(), "dur": dur, "node": node})


func set_demo(on: bool) -> void:
	_demo_on = on
	if not on:
		_fx = _fx.filter(func(f): return f.kind != "light" and f.kind != "near")
	_canvas.queue_redraw()


func clear_words() -> void:
	_fx.clear()
	_canvas.queue_redraw()


# --- animation ----------------------------------------------------------------------
func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	_fx = _fx.filter(func(f): return (now - f.ms) / 1000.0 < f.dur)
	if not _fx.is_empty() or _demo_on or _tr_index >= 0:
		_canvas.queue_redraw()


func _draw_all() -> void:
	var s: float = Settings.hud_scale()
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var now := Time.get_ticks_msec()
	if _tr_index >= 0:
		_draw_tracker(s, vs, now)
	if _demo_on:
		# pastille « REGARDE » sous le repère, tant que la démo dure (on sait
		# que ce Pinpouin bleuté n'est pas le joueur)
		var f := GestureArt.font()
		var fs := int(22 * s)
		var txt := "REGARDE"
		var tw: float = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pill := Rect2(Vector2(vs.x * 0.5 - tw * 0.5 - 18.0 * s, 92.0 * s), Vector2(tw + 36.0 * s, 36.0 * s))
		GestureArt._round_rect(_canvas, pill, 18.0 * s, Color(0.72, 0.9, 1.0, 0.9))
		_canvas.draw_string(f, pill.position + Vector2(18.0 * s, 26.0 * s), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, NAVY)
		# « ▶▶ » discret en bas au centre : toucher = passer la démo
		# (deux triangles dessinés : la police par défaut n'a pas toujours « ▶ »)
		var a := 0.55 + 0.25 * sin(now / 1000.0 * 4.0)
		var c := Vector2(vs.x * 0.5, vs.y - 40.0 * s)
		for dx in [-13.0, 9.0]:
			var o := c + Vector2(dx * s, 0)
			var tri := PackedVector2Array([o + Vector2(-9, -12) * s, o + Vector2(11, 0) * s, o + Vector2(-9, 12) * s])
			_canvas.draw_colored_polygon(tri, Color(1, 1, 1, a))
			_canvas.draw_polyline(tri + PackedVector2Array([tri[0]]), Color(NAVY, a), 2.0 * s, true)
	for f in _fx:
		var t: float = (now - f.ms) / 1000.0
		var k: float = t / f.dur
		match f.kind:
			"big":
				_draw_big(f, t, k, s, vs)
			"burst":
				_draw_burst(f, t, k, s, vs)
			"light":
				var g: Dictionary = f.data.duplicate()
				g["alpha"] = 1.0 - ease(k, 3.0)
				GestureArt.draw(_canvas, g, t)
			"near":
				var node = f.node
				if node != null and is_instance_valid(node):
					var p: Vector2 = node.get_global_transform_with_canvas().origin
					var at := Vector2(clampf(p.x, 160.0 * s, vs.x - 160.0 * s), maxf(p.y - 115.0 * s, 70.0 * s))
					var pop := 0.6 + 0.4 * ease(clampf(t / 0.2, 0.0, 1.0), 0.35)
					GestureArt.word(_canvas, f.text, at, int(38 * s), Color(GOLD, 1.0 - ease(maxf(0.0, k - 0.75) * 4.0, 1.0)), pop, int(11 * s))


func _draw_big(f: Dictionary, t: float, k: float, s: float, vs: Vector2) -> void:
	# pop : 0.4 -> 1.12 -> 1.0, puis fondu sur le dernier quart
	var pop: float
	if t < 0.16:
		pop = lerpf(0.4, 1.12, ease(t / 0.16, 0.4))
	elif t < 0.3:
		pop = lerpf(1.12, 1.0, (t - 0.16) / 0.14)
	else:
		pop = 1.0 + 0.02 * sin(t * 6.0)
	var a := 1.0 - ease(clampf((k - 0.75) * 4.0, 0.0, 1.0), 1.0)
	var at := Vector2(vs.x * 0.5, vs.y * 0.34)
	# [TEXTES 2.20] le grand mot et le petit mot dessous tiennent dans 90 % de
	# la largeur de l'écran (une phrase plus longue est écrite plus petit) ;
	# 1.12 = grossissement maximal du « pop » d'apparition
	var big_sz := GestureArt.fit_size(f.text, int(78 * s), vs.x * 0.9 / 1.12)
	GestureArt.word(_canvas, f.text, at, big_sz, Color(f.color, a), pop, int(18 * s * big_sz / (78.0 * s)))
	if f.sub != "":
		var sub_text := TutorialSign.resolve_text(f.sub)
		var sub_sz := GestureArt.fit_size(sub_text, int(34 * s), vs.x * 0.9)
		GestureArt.word(_canvas, sub_text, at + Vector2(0, 74.0 * s), sub_sz, Color(1, 1, 1, a), 1.0, int(10 * s))


func _draw_burst(f: Dictionary, t: float, k: float, s: float, vs: Vector2) -> void:
	var node = f.node
	var origin := Vector2(vs.x * 0.5, vs.y * 0.4)
	if node != null and is_instance_valid(node):
		origin = node.get_global_transform_with_canvas().origin
	# au-dessus de Pinpouin… ou dessous s'il est trop haut (le repère est en haut)
	var above := origin.y - 140.0 * s
	# [TEXTES 2.20] taille ajustée pour tenir dans 90 % de l'écran (1.25 = pop
	# maximal), puis le mot est gardé entier à l'écran : la marge suit sa
	# largeur réelle (avant : 200 px fixes, trop peu pour une phrase)
	var burst_sz := GestureArt.fit_size(f.text, int(64 * s), vs.x * 0.9 / 1.25)
	var half_w: float = GestureArt.font().get_string_size(f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, burst_sz).x * 0.5 * 1.25 + 20.0 * s
	half_w = minf(maxf(half_w, 200.0 * s), vs.x * 0.5)
	var at := Vector2(clampf(origin.x, half_w, vs.x - half_w), above if above > 150.0 * s else origin.y + 120.0 * s)
	at.y -= ease(k, 0.5) * 50.0 * s
	var pop: float = lerpf(0.5, 1.25, ease(clampf(t / 0.22, 0.0, 1.0), 0.3))
	if t > 0.22:
		pop = lerpf(1.25, 1.05, clampf((t - 0.22) / 0.25, 0.0, 1.0))
	var a := 1.0 - ease(clampf((k - 0.65) / 0.35, 0.0, 1.0), 1.0)
	# étoiles qui partent du mot
	for st in f.data:
		var d: Vector2 = Vector2(cos(st.a), sin(st.a)) * st.v * s * ease(clampf(t / 0.8, 0.0, 1.0), 0.4)
		_star(at + d, 9.0 * s * (1.0 - k), Color(f.color, a))
	GestureArt.word(_canvas, f.text, at, burst_sz, Color(f.color, a), pop, int(16 * s * burst_sz / (64.0 * s)))


func _star(c: Vector2, r: float, col: Color) -> void:
	if r <= 0.5 or col.a <= 0.01:
		return
	var pts := PackedVector2Array()
	for i in 8:
		var rr := r if i % 2 == 0 else r * 0.38
		var an := PI * 0.25 * i
		pts.append(c + Vector2(cos(an), sin(an)) * rr)
	_canvas.draw_colored_polygon(pts, col)


func _draw_tracker(s: float, vs: Vector2, now: int) -> void:
	var f := GestureArt.font()
	var txt := "%d/%d  %s" % [_tr_index + 1, _tr_count, _tr_title]
	var fs := int(26 * s)
	var tw: float = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var dot := 7.0 * s
	var gap := 20.0 * s
	var dots_w := gap * float(maxi(_tr_count - 1, 0))
	var w := maxf(tw, dots_w) + 40.0 * s
	var h := 70.0 * s
	var bounce := 1.0 + 0.08 * maxf(0.0, 1.0 - (now - _tr_ms) / 300.0)
	var top := Vector2(vs.x * 0.5 - w * 0.5, 12.0 * s)
	_canvas.draw_set_transform(Vector2(vs.x * 0.5, top.y + h * 0.5), 0.0, Vector2(bounce, bounce))
	var r := Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h))
	GestureArt._round_rect(_canvas, r, 16.0 * s, Color(NAVY, 0.82))
	GestureArt._round_rect_outline(_canvas, r, 16.0 * s, Color(GOLD, 0.9), 3.0 * s)
	_canvas.draw_string(f, Vector2(-tw * 0.5, -h * 0.5 + 32.0 * s), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD)
	var y := h * 0.5 - 17.0 * s
	var x0 := -dots_w * 0.5
	for i in _tr_count:
		var c := Vector2(x0 + gap * i, y)
		var done: bool = i < _tr_done.size() and _tr_done[i]
		if done:
			_canvas.draw_circle(c, dot + 1.0 * s, GREEN)
			_canvas.draw_polyline(PackedVector2Array([c + Vector2(-3.5, 0) * s, c + Vector2(-1, 3) * s, c + Vector2(4, -3) * s]), NAVY, 2.2 * s, true)
		elif i == _tr_index:
			var pulse := 0.5 + 0.5 * sin(now / 1000.0 * 6.0)
			_canvas.draw_circle(c, dot + 1.0 * s, Color(GOLD, 0.7 + 0.3 * pulse))
			_canvas.draw_arc(c, dot + 4.0 * s + 2.0 * s * pulse, 0.0, TAU, 20, Color(GOLD, 0.6), 2.0 * s, true)
		else:
			_canvas.draw_circle(c, dot * 0.7, Color(1, 1, 1, 0.3))
	_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
