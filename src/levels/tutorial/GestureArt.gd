class_name GestureArt
extends RefCounted

# =============================================================================
#  [TUTO 2.5] GestureArt : LE GESTE DESSINÉ (au lieu d'une phrase)
# -----------------------------------------------------------------------------
#  Demande de l'équipe (08/12) : « Le tuto sur mobile est très dur à
#  comprendre ! Des pavés de texte restent quand on veut faire l'action…
#  Afficher les touches plutôt que dire, montrer le mouvement. »
#  Choix validés : grand ralenti au moment du geste, 1 à 3 mots maximum, et le
#  geste DESSINÉ sur le vrai bouton.
#
#  Ce fichier ne contient que des fonctions de dessin « statiques » : on leur
#  passe un CanvasItem (un Control qui dessine dans son _draw()), une
#  description du geste et l'heure (en secondes, temps réel) ; elles dessinent
#  une image de l'animation. Deux utilisateurs :
#   - ActionPrompt.gd : le geste attendu MAINTENANT (ralenti) ;
#   - TutoStage.gd    : les boutons qui « s'allument » pendant la démo du
#                       fantôme (Regarde !).
#
#  Le geste (`g`, un Dictionary) :
#   action  : action de l'InputMap (jump, pump, hook, pull, trix, rotate_trigo…)
#   mode    : "press" (appuyer), "release" (lever le doigt / relâcher) ou
#             "repress" (relâcher puis réappuyer)
#   hold    : true = « garder » (un anneau se remplit autour du bouton)
#   step    : 0 = rien ; 1, 2, 3 = pastille ① ② ③ (enchaînements du grappin)
#   anchor  : position de Pinpouin À L'ÉCRAN (repère des boutons tactiles)
#   target  : (option) point visé à l'écran (prise, plafond) : en tactile, le
#             grappin se lance en TOUCHANT cet endroit
#   facing  : 1 / -1 (sens de Pinpouin, pour viser sans cible)
#   fill    : (option) 0..1, remplissage réel de l'anneau « garder »
#   alpha   : (option) opacité générale (démo : les boutons s'éteignent)
#
#  Tactile (schéma v3, celui par défaut) :
#   - bouton (SAUT / FIGURE / TIRER, PUMP) : anneau qui bat + un DOIGT qui
#     tape (ou reste posé, avec l'anneau « garder » qui se remplit) ;
#   - joystick : avancer = le doigt glisse vers la flèche ; tourner = un
#     cercle fléché autour du joystick, le doigt fait le tour ;
#   - grappin : il n'y a pas de bouton, on touche l'endroit visé : une cible
#     qui bat à l'écran, avec le doigt dessus.
#  Clavier / manette : une TOUCHE dessinée sous Pinpouin (son vrai nom,
#  TutorialSign.resolve_text) qui s'enfonce en rythme.
# =============================================================================

const GOLD := Color(1, 0.94, 0.4)
const NAVY := Color(0.06, 0.1, 0.22)
const WHITE := Color(1, 1, 1)

## Action de l'InputMap -> bouton tactile (anciens noms, TouchControls fait
## la correspondance avec le schéma v3 / enfant). Même table qu'ActionPrompt.
const TOUCH_BUTTON := {"move_right": "right", "move_left": "left", "jump": "jump", "pump": "pump",
	"hook": "hook", "pull": "hook", "trix": "trix", "rotate_trigo": "rot_l", "rotate_horaire": "rot_r"}

const TAP_PERIOD := 0.9     # s : un « tap » du doigt dessiné
const HOLD_FILL_TIME := 0.9 # s : remplissage de l'anneau « garder » (dessin seul)


## Police de dessin (celle du thème par défaut du projet).
static func font() -> Font:
	return ThemeDB.fallback_font


## Le bouton tactile d'une action, ou {} (absent du schéma : rien à dessiner).
## Renvoie {"c": centre à l'écran, "r": rayon, "joy": joystick ?}.
static func touch_spot(action: String) -> Dictionary:
	var tc = Engine.get_main_loop().root.get_node_or_null("TouchControls") if Engine.get_main_loop() != null else null
	if tc == null or not TOUCH_BUTTON.has(action):
		return {}
	var bid: String = TOUCH_BUTTON[action]
	if action == "pull" and not Settings.touch_classic:
		bid = "jump"   # [TACTILE 2.2] TIRER = le bouton contextuel (même bouton que SAUT)
	var b: Dictionary = tc._get_button(bid)
	if b.is_empty():
		return {}
	return {"c": tc._pos(b), "r": float(b.r), "joy": b.get("id", "") == "joy"}


## Vrai si le geste peut être dessiné / fait avec les commandes actuelles
## (ex. : pas de joystick en mode enfant tactile -> pas de « tourne »).
static func doable(action: String) -> bool:
	if Settings.controls != Settings.TOUCH:
		return true
	if action == "hook":
		return true   # le grappin = toucher l'écran, toujours possible
	return not touch_spot(action).is_empty()


## Dessine le geste `g` à l'instant `t` (s, temps réel) sur `ci`.
static func draw(ci: CanvasItem, g: Dictionary, t: float) -> void:
	var a: float = g.get("alpha", 1.0)
	if a <= 0.01:
		return
	if Settings.controls == Settings.TOUCH:
		_draw_touch(ci, g, t, a)
	else:
		_draw_key(ci, g, t, a)


# --- tactile -----------------------------------------------------------------
static func _draw_touch(ci: CanvasItem, g: Dictionary, t: float, a: float) -> void:
	var action: String = g.action
	var spot := touch_spot(action)
	# Grappin du schéma v3 / enfant : pas de bouton, on touche l'endroit visé
	if action == "hook" and (spot.is_empty() or not Settings.touch_classic):
		var target = g.get("target", null)
		if target == null:
			# sans cible connue : en avant, en haut (45°), comme le grappin au clavier
			var anchor: Vector2 = g.get("anchor", Vector2(512, 360))
			target = anchor + Vector2(220.0 * float(g.get("facing", 1)), -220.0)
		# cible hors de l'écran (plafond au-dessus du cadre) : on la ramène au
		# bord, SUR LA MÊME DROITE depuis Pinpouin. Le grappin tactile vise une
		# DIRECTION (du pingouin vers le doigt) : toucher ce point-là marche aussi.
		var vs: Vector2 = ci.get_viewport_rect().size
		target = _clamp_on_ray(g.get("anchor", vs * 0.5), target, Rect2(Vector2(70, 120), vs - Vector2(140, 190)))
		_draw_screen_target(ci, target, g, t, a)
		return
	if spot.is_empty():
		return
	var c: Vector2 = spot.c
	var r: float = spot.r
	if g.get("plain", false):
		# [DOJO 2.22] aide « texte seul » : seulement le bouton entouré qui bat
		# (pas de doigt, pas d'étape, pas de joystick animé)
		_draw_pulse_ring(ci, c, r, t, a)
		return
	if spot.joy:
		_draw_joystick(ci, action, c, r, t, a)
		_draw_step(ci, g, c + Vector2(-r - 6.0, -r - 6.0), a)
		return
	_draw_pulse_ring(ci, c, r, t, a)
	_draw_finger_on(ci, c, r, g, t, a)
	_draw_step(ci, g, c + Vector2(-r * 0.9 - 10.0, -r * 0.9 - 10.0), a)


## Anneau jaune qui « bat » autour d'un bouton (repris de l'ancien ActionPrompt).
static func _draw_pulse_ring(ci: CanvasItem, c: Vector2, r: float, t: float, a: float) -> void:
	var pulse := 0.5 + 0.5 * sin(t * 6.0)
	var col := Color(GOLD, (0.5 + 0.5 * pulse) * a)
	var rr: float = r + 10.0 + 14.0 * pulse
	ci.draw_arc(c, rr, 0.0, TAU, 48, col, 7.0, true)
	ci.draw_arc(c, rr + 16.0, 0.0, TAU, 48, Color(col, col.a * 0.4), 4.0, true)


## Le doigt sur un bouton : tape, reste posé (garder) ou se lève (relâcher).
static func _draw_finger_on(ci: CanvasItem, c: Vector2, r: float, g: Dictionary, t: float, a: float) -> void:
	var mode: String = g.get("mode", "press")
	var hold: bool = g.get("hold", false)
	# le doigt arrive en biais depuis le bas de l'écran (côté pouce)
	var rest := c + Vector2(r * 0.15, r * 0.2)
	var away := rest + Vector2(r * 0.55, r * 0.75)
	if mode == "release":
		# lever le doigt : il quitte le bouton vers le haut, en boucle, avec une flèche ↑
		var p := fmod(t, 1.1) / 1.1
		var lift := ease(clampf(p * 1.6, 0.0, 1.0), 0.5)
		var pos := rest + Vector2(0, -r * 1.4 * lift)
		_finger(ci, pos, 1.0 - 0.6 * lift, a * (1.0 - maxf(0.0, p - 0.75) * 4.0))
		_arrow(ci, c + Vector2(r + 26.0, r * 0.2), c + Vector2(r + 26.0, -r * 0.9), Color(GOLD, a), 6.0)
		return
	if hold:
		# garder : le doigt reste posé, l'anneau blanc se remplit (vraie durée si `fill`)
		var fill: float = g.get("fill", -1.0)
		if fill < 0.0:
			fill = clampf(fmod(t, HOLD_FILL_TIME + 0.5) / HOLD_FILL_TIME, 0.0, 1.0)
		ci.draw_arc(c, r + 4.0, -PI * 0.5, -PI * 0.5 + TAU * fill, 48, Color(WHITE, 0.95 * a), 9.0, true)
		var press := clampf(fmod(t, HOLD_FILL_TIME + 0.5) * 6.0, 0.0, 1.0)
		_finger(ci, away.lerp(rest, press), 1.0, a)
		_contact(ci, rest, r, press, a)
		return
	# appuyer (ou relâcher puis réappuyer) : le doigt tape en rythme
	var ph := fmod(t, TAP_PERIOD) / TAP_PERIOD
	var down: float
	if ph < 0.35:
		down = ease(ph / 0.35, 2.2)         # descend
	elif ph < 0.55:
		down = 1.0                          # appuyé
	else:
		down = 1.0 - ease((ph - 0.55) / 0.45, 0.6)   # remonte
	_finger(ci, away.lerp(rest, down), 1.0 - 0.12 * down, a)
	_contact(ci, rest, r, down, a)


## Petite onde blanche quand le doigt touche le bouton.
static func _contact(ci: CanvasItem, at: Vector2, r: float, down: float, a: float) -> void:
	if down < 0.95:
		return
	ci.draw_circle(at, r * 0.55, Color(WHITE, 0.25 * a))
	ci.draw_arc(at, r * 0.75, 0.0, TAU, 32, Color(WHITE, 0.6 * a), 4.0, true)


## Un doigt stylisé : rond blanc bordé de bleu nuit, avec un petit reflet.
static func _finger(ci: CanvasItem, pos: Vector2, s: float, a: float) -> void:
	if a <= 0.01:
		return
	var r := 24.0 * s
	ci.draw_circle(pos + Vector2(3, 4), r, Color(0, 0, 0, 0.25 * a))   # ombre
	ci.draw_circle(pos, r + 3.0, Color(NAVY, a))
	ci.draw_circle(pos, r, Color(1, 0.93, 0.85, a))
	ci.draw_circle(pos + Vector2(-r * 0.35, -r * 0.35), r * 0.28, Color(1, 1, 1, 0.8 * a))


## Joystick (schéma v3) : avancer = glisser ; tourner = faire un cercle.
static func _draw_joystick(ci: CanvasItem, action: String, c: Vector2, r: float, t: float, a: float) -> void:
	ci.draw_arc(c, r, 0.0, TAU, 48, Color(GOLD, 0.55 * a), 5.0, true)
	match action:
		"move_right", "move_left":
			var dir := 1.0 if action == "move_right" else -1.0
			var p := fmod(t, 1.0)
			var k := ease(clampf(p / 0.6, 0.0, 1.0), 0.4)
			var to := c + Vector2(dir * r * 0.75, 0)
			_arrow(ci, c + Vector2(dir * r * 0.15, 0), c + Vector2(dir * (r + 34.0), 0), Color(GOLD, a), 9.0)
			_finger(ci, c.lerp(to, k), 1.0, a * (1.0 - maxf(0.0, p - 0.85) * 6.0))
		"rotate_trigo", "rotate_horaire":
			# [TACTILE 2.2] vrille = le pouce fait un cercle (sens écran : y vers le bas,
			# horaire = angle qui augmente). Cercle fléché de 300°, le doigt en fait le tour.
			var sgn := 1.0 if action == "rotate_horaire" else -1.0
			var rr := r * 0.72
			var a0 := -PI * 0.5
			var span := deg_to_rad(300.0) * sgn
			var pts := PackedVector2Array()
			for i in 33:
				var an := a0 + span * float(i) / 32.0
				pts.append(c + Vector2(cos(an), sin(an)) * rr)
			ci.draw_polyline(pts, Color(GOLD, a), 8.0, true)
			var end_a := a0 + span
			var tip := c + Vector2(cos(end_a), sin(end_a)) * rr
			var tangent := Vector2(-sin(end_a), cos(end_a)) * sgn
			_arrow_head(ci, tip, tangent, Color(GOLD, a), 22.0)
			var p2 := fmod(t, 1.1) / 1.1
			var fa := a0 + span * ease(p2, 0.8)
			_finger(ci, c + Vector2(cos(fa), sin(fa)) * rr, 0.9, a * (1.0 - maxf(0.0, p2 - 0.85) * 6.0))


## Point `to` ramené dans `r`, le long de la droite from -> to (from est supposé dans r).
static func _clamp_on_ray(from: Vector2, to: Vector2, r: Rect2) -> Vector2:
	if r.has_point(to):
		return to
	var d := to - from
	var k := 1.0
	if d.x > 0.001:
		k = minf(k, (r.end.x - from.x) / d.x)
	elif d.x < -0.001:
		k = minf(k, (r.position.x - from.x) / d.x)
	if d.y > 0.001:
		k = minf(k, (r.end.y - from.y) / d.y)
	elif d.y < -0.001:
		k = minf(k, (r.position.y - from.y) / d.y)
	return from + d * clampf(k, 0.15, 1.0)


## Grappin au toucher : cible qui bat à l'écran + doigt posé dessus.
static func _draw_screen_target(ci: CanvasItem, target: Vector2, g: Dictionary, t: float, a: float) -> void:
	var pulse := 0.5 + 0.5 * sin(t * 6.0)
	var col := Color(GOLD, a)
	var rr := 30.0 + 10.0 * pulse
	ci.draw_arc(target, rr, 0.0, TAU, 40, col, 6.0, true)
	ci.draw_arc(target, rr + 16.0, 0.0, TAU, 40, Color(col, 0.35 * a), 3.0, true)
	for k in 4:
		var d := Vector2.RIGHT.rotated(k * PI * 0.5)
		ci.draw_line(target + d * (rr + 6.0), target + d * (rr + 20.0), col, 5.0, true)
	var mode: String = g.get("mode", "press")
	var fake := {"mode": mode, "hold": g.get("hold", false), "fill": g.get("fill", -1.0)}
	_draw_finger_on(ci, target, 26.0, fake, t, a)
	_draw_step(ci, g, target + Vector2(-58, -58), a)


# --- clavier / manette ---------------------------------------------------------
## La touche dessinée sous Pinpouin (son vrai nom), qui s'enfonce en rythme.
static func _draw_key(ci: CanvasItem, g: Dictionary, t: float, a: float) -> void:
	var anchor: Vector2 = g.get("anchor", Vector2(512, 360))
	var s: float = g.get("ui", 1.0)
	var label := key_name(g.action)
	var f := font()
	var fs := int(30 * s)
	var tw: float = f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := maxf(tw + 36.0 * s, 64.0 * s)
	var h := 56.0 * s
	var center := anchor + Vector2(0, 92.0 * s)
	var mode: String = g.get("mode", "press")
	var hold: bool = g.get("hold", false)
	var down := 0.0
	if mode == "release":
		down = 1.0 - ease(clampf(fmod(t, 1.1) / 0.5, 0.0, 1.0), 0.5)
	elif hold:
		down = clampf(fmod(t, HOLD_FILL_TIME + 0.5) * 6.0, 0.0, 1.0)
	else:
		var ph := fmod(t, TAP_PERIOD) / TAP_PERIOD
		down = 1.0 if ph > 0.3 and ph < 0.55 else (ease(ph / 0.3, 2.0) if ph <= 0.3 else 1.0 - ease((ph - 0.55) / 0.45, 0.6))
	var depth := 9.0 * s
	var top := center + Vector2(-w * 0.5, -h * 0.5 + depth * down)
	# socle (épaisseur de la touche), puis dessus
	_round_rect(ci, Rect2(center + Vector2(-w * 0.5, -h * 0.5 + depth), Vector2(w, h)), 12.0 * s, Color(0.02, 0.04, 0.1, 0.85 * a))
	_round_rect(ci, Rect2(top, Vector2(w, h)), 12.0 * s, Color(0.93, 0.96, 1.0, a))
	_round_rect_outline(ci, Rect2(top, Vector2(w, h)), 12.0 * s, Color(GOLD, a), 4.0 * s)
	ci.draw_string(f, top + Vector2((w - tw) * 0.5, h * 0.5 + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(NAVY, a))
	# anneau « garder » : une barre qui se remplit sous la touche
	if hold and mode != "release":
		var fill: float = g.get("fill", -1.0)
		if fill < 0.0:
			fill = clampf(fmod(t, HOLD_FILL_TIME + 0.5) / HOLD_FILL_TIME, 0.0, 1.0)
		var bar := Rect2(center + Vector2(-w * 0.5, h * 0.5 + depth + 8.0 * s), Vector2(w, 8.0 * s))
		_round_rect(ci, bar, 4.0 * s, Color(NAVY, 0.7 * a))
		_round_rect(ci, Rect2(bar.position, Vector2(w * fill, bar.size.y)), 4.0 * s, Color(GOLD, a))
	if mode == "release":
		_arrow(ci, center + Vector2(w * 0.5 + 22.0 * s, 10.0 * s), center + Vector2(w * 0.5 + 22.0 * s, -h * 0.8), Color(GOLD, a), 6.0 * s)
	if not g.get("plain", false):   # [DOJO 2.22] texte seul : pas de pastille d'étape
		_draw_step(ci, g, center + Vector2(-w * 0.5 - 26.0 * s, -h * 0.5), a)


## Nom court d'une touche (le premier proposé : « Espace », « A », « RB »…).
static func key_name(action: String) -> String:
	var full := TutorialSign.resolve_text("{%s}" % action)
	return full.split(" ou ")[0]


# --- petits dessins ---------------------------------------------------------------
## Pastille ① ② ③ (étapes du grappin).
static func _draw_step(ci: CanvasItem, g: Dictionary, at: Vector2, a: float) -> void:
	var n: int = g.get("step", 0)
	if n <= 0:
		return
	var s: float = g.get("ui", 1.0)
	var r := 20.0 * s
	ci.draw_circle(at, r + 3.0, Color(NAVY, a))
	ci.draw_circle(at, r, Color(GOLD, a))
	var f := font()
	var fs := int(26 * s)
	var txt := str(n)
	var tw: float = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(f, at + Vector2(-tw * 0.5, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(NAVY, a))


static func _arrow(ci: CanvasItem, from: Vector2, to: Vector2, col: Color, w: float) -> void:
	ci.draw_line(from, to, col, w, true)
	_arrow_head(ci, to, (to - from).normalized(), col, w * 2.8)


static func _arrow_head(ci: CanvasItem, tip: Vector2, dir: Vector2, col: Color, size: float) -> void:
	var n := Vector2(-dir.y, dir.x)
	ci.draw_colored_polygon(PackedVector2Array([tip + dir * size * 0.5, tip - dir * size * 0.6 + n * size * 0.6,
		tip - dir * size * 0.6 - n * size * 0.6]), col)


static func _round_rect(ci: CanvasItem, r: Rect2, radius: float, col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(radius))
	sb.anti_aliasing = true
	ci.draw_style_box(sb, r)


static func _round_rect_outline(ci: CanvasItem, r: Rect2, radius: float, col: Color, w: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = col
	sb.set_border_width_all(int(maxf(w, 1.0)))
	sb.set_corner_radius_all(int(radius))
	sb.anti_aliasing = true
	ci.draw_style_box(sb, r)


## Texte avec contour épais, centré sur `at`, agrandi de `scale` autour de son centre.
## [TEXTES 2.20] Taille de police qui fait tenir `text` dans `max_w` pixels
## (sans dépasser `size`). Ajouté avec la relecture des textes : certains
## grands mots du tuto sont devenus des phrases (« Essaie encore, jeune
## Pinpouin ! », « La gravité gagne toujours. ») qui sortaient de l'écran à
## 78 px. On réduit la police au lieu de couper le texte. `max_w <= 0` :
## pas de limite (comportement d'avant).
static func fit_size(text: String, size: int, max_w: float) -> int:
	if max_w <= 0.0 or text == "":
		return size
	var w: float = font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if w <= max_w:
		return size
	return maxi(12, int(floor(size * max_w / w)))


static func word(ci: CanvasItem, text: String, at: Vector2, size: int, col: Color, scale := 1.0, outline := 10) -> void:
	if text == "" or col.a <= 0.01:
		return
	var f := font()
	var sz: Vector2 = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	ci.draw_set_transform(at, 0.0, Vector2(scale, scale))
	var pos := Vector2(-sz.x * 0.5, size * 0.36)
	ci.draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(NAVY, col.a))
	ci.draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
