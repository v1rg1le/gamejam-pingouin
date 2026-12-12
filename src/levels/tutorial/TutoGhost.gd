extends Node2D
class_name TutoGhost

# =============================================================================
#  [TUTO 2.5] TutoGhost : le FANTÔME qui montre le geste (« Regarde ! »)
# -----------------------------------------------------------------------------
#  Choix validé par l'équipe (08/12) : « démo fantôme à chaque atelier ».
#  En entrant dans un atelier, un Pinpouin translucide fait le geste à la
#  place du joueur (le vrai Pinpouin attend à l'entrée), la caméra le suit et
#  les boutons s'allument sur son chemin (TutoStage.light). Un toucher (ou une
#  touche) passe la démo. Après un échec, la démo rejoue plus lentement.
#
#  D'où viennent les mouvements ? D'un ENREGISTREMENT (fichier
#  res://src/levels/tutorial/demos.json, fait par l'outil hors projet
#  tuto_demo_rec.gd) : un bot réussit chaque atelier, et on garde 30 fois par
#  seconde la position, la rotation, l'image d'animation et le grappin de
#  Pinpouin, plus les appuis (action + instant). La piste du tuto est
#  DÉTERMINISTE (même graine, BateauGenerator) : les positions enregistrées
#  sont donc valables telles quelles (coordonnées du monde). Si la piste du
#  tuto change, il faut refaire l'enregistrement (voir MIGRATION_GODOT4.md).
#
#  Format d'un atelier dans demos.json :
#   "anims"  : noms des animations (les échantillons donnent leur numéro) ;
#   "s"      : échantillons [t, x, y, rot, sx, sy, flip, anim, frame, rope, tx, ty]
#              (t en s depuis le début du morceau ; sprite en coordonnées monde ;
#              rope : 0 rien, 1 grappin lancé, 2 accroché ; tx, ty : bout du grappin) ;
#   "e"      : appuis [t, action, 1 appuyé / 0 relâché].
# =============================================================================

signal finished                   # fin du morceau (ou passée)
signal pressed(action: String)    # le fantôme vient d'appuyer sur `action`

const ALPHA := 0.72               # opacité du fantôme
const TINT := Color(0.72, 0.9, 1.0)   # bleu glacé (on voit tout de suite que ce n'est pas le joueur)
const FADE := 0.3                 # s : apparition / disparition
const TRAIL_LEN := 14             # points de la traînée
const ROPE_COLOR := Color(0.85, 0.78, 0.62)

var samples: Array = []
var shift := Vector2.ZERO         # [TUTO 2.10] décalage des positions enregistrées
var events: Array = []
var anims: Array = []
var speed := 1.0                  # 1 = vitesse réelle ; 0.5 = ralenti (après un échec)
var t := 0.0
var duration := 0.0
var cam: Camera2D                 # caméra de la démo (la caméra du joueur reprend à la fin)
var _i := 0
var _ev := 0
var _sprite: AnimatedSprite2D
var _rope: Line2D
var _trail: Line2D
var _done := false
var _playing := false


## Lance le morceau `d` (un atelier de demos.json).
##  frames / offset : apparence du VRAI Pinpouin (costume compris) ;
##  cam_from : centre actuel de la caméra du joueur (la démo part de là, en douceur) ;
##  zoom / limits : réglages de la caméra du joueur, recopiés.
## [TUTO 2.10] p_shift : décalage ajouté à toutes les positions enregistrées
## (l'atelier est maintenant posé au fur et à mesure : la démo, enregistrée
## sur l'atelier posé ailleurs, est déplacée jusqu'à lui ; même forme).
func play(d: Dictionary, frames: SpriteFrames, offset: Vector2, cam_from: Vector2, zoom: Vector2, p_speed := 1.0, p_shift := Vector2.ZERO) -> void:
	shift = p_shift
	top_level = true
	global_position = Vector2.ZERO
	z_index = 99   # juste sous le vrai Pinpouin (100)
	samples = d.get("s", [])
	events = d.get("e", [])
	anims = d.get("anims", [])
	speed = p_speed
	duration = float(samples[samples.size() - 1][0]) if not samples.is_empty() else 0.0
	t = 0.0
	_i = 0
	_ev = 0
	# traînée (derrière), corde du grappin, puis le fantôme
	_trail = Line2D.new()
	_trail.width = 26.0
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	var grad := Gradient.new()
	grad.set_color(0, Color(TINT, 0.0))
	grad.set_color(1, Color(TINT, 0.35))
	_trail.gradient = grad
	add_child(_trail)
	_rope = Line2D.new()
	_rope.width = 5.0
	_rope.default_color = Color(ROPE_COLOR, ALPHA)
	_rope.visible = false
	add_child(_rope)
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = frames
	_sprite.offset = offset
	_sprite.modulate = Color(TINT, 0.0)
	add_child(_sprite)
	# caméra de la démo : part du centre de la caméra du joueur, puis glisse
	cam = Camera2D.new()
	cam.zoom = zoom
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 3.5
	add_child(cam)
	cam.global_position = cam_from
	cam.make_current()
	cam.reset_smoothing()
	_playing = true
	_apply()


## Arrête le morceau tout de suite (toucher = passer).
func skip() -> void:
	if not _playing:
		return
	_playing = false
	_finish()


func is_playing() -> bool:
	return _playing


## La caméra de la démo revient en douceur vers `to` (centre de la caméra du
## joueur) en `time` s ; le fantôme s'efface.
func return_camera(to: Vector2, time: float) -> void:
	if cam == null:
		return
	cam.position_smoothing_enabled = false
	var tw := create_tween().set_parallel(true)
	tw.tween_property(cam, "global_position", to, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _sprite != null:
		tw.tween_property(_sprite, "modulate:a", 0.0, minf(time, FADE))
	if _trail != null:
		tw.tween_property(_trail, "modulate:a", 0.0, minf(time, FADE))
	if _rope != null:
		tw.tween_property(_rope, "modulate:a", 0.0, minf(time, FADE))


## Position actuelle du fantôme (pour placer un mot près de lui).
func sprite_node() -> Node2D:
	return _sprite


func _process(delta: float) -> void:
	if not _playing:
		return
	t += delta * speed
	# appuis passés : on les annonce (TutoStage allume le bouton)
	while _ev < events.size() and float(events[_ev][0]) <= t:
		var e: Array = events[_ev]
		if int(e[2]) == 1:
			emit_signal("pressed", String(e[1]))
		_ev += 1
	_apply()
	if t >= duration:
		_playing = false
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	emit_signal("finished")


## Place le fantôme à l'instant `t` (interpolation entre deux échantillons).
func _apply() -> void:
	if samples.size() < 2 or _sprite == null:
		return
	while _i + 1 < samples.size() - 1 and float(samples[_i + 1][0]) <= t:
		_i += 1
	var a: Array = samples[_i]
	var b: Array = samples[mini(_i + 1, samples.size() - 1)]
	var span := maxf(float(b[0]) - float(a[0]), 0.0001)
	var k := clampf((t - float(a[0])) / span, 0.0, 1.0)
	var pos := Vector2(lerpf(a[1], b[1], k), lerpf(a[2], b[2], k)) + shift   # [TUTO 2.10] + décalage
	_sprite.global_position = pos
	_sprite.global_rotation = lerp_angle(float(a[3]), float(b[3]), k)
	_sprite.scale = Vector2(a[4], a[5])
	_sprite.flip_h = int(a[6]) == 1
	var ai: int = int(a[7])
	if ai >= 0 and ai < anims.size() and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(anims[ai]):
		if _sprite.animation != StringName(anims[ai]):
			_sprite.animation = anims[ai]
		_sprite.frame = int(a[8])
	# apparition / disparition en fondu
	var fade_in := clampf(t / FADE, 0.0, 1.0)
	var fade_out := clampf((duration - t) / FADE, 0.0, 1.0)
	_sprite.modulate.a = ALPHA * minf(fade_in, fade_out)
	# corde du grappin
	var rope: int = int(a[9])
	_rope.visible = rope > 0
	if rope > 0:
		_rope.points = PackedVector2Array([pos, Vector2(a[10], a[11]) + shift])
		_rope.modulate.a = minf(fade_in, fade_out)
	# traînée : les dernières positions
	var pts := _trail.points
	pts.append(pos)
	if pts.size() > TRAIL_LEN:
		pts.remove_at(0)
	_trail.points = pts
	_trail.modulate.a = minf(fade_in, fade_out)
	# la caméra suit le fantôme (un peu en avant de lui)
	if cam != null and cam.position_smoothing_enabled:
		var ahead := Vector2(b[1], b[2]) - Vector2(a[1], a[2])
		cam.global_position = pos + (ahead / span * 0.25 if span > 0.001 else Vector2.ZERO)
