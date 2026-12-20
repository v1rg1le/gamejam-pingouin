extends Node2D
class_name AimIndicator
# =============================================================================
#  [VISÉE 2.17] Indicateur de visée du grappin, autour de Pinpouin
# -----------------------------------------------------------------------------
#  Demande de l'équipe : « une flèche légère avec un arc de cercle qui tourne
#  autour de Pinpouin pour montrer la direction dans laquelle le grappin va
#  partir », puis (13/12) : « à retravailler tel un UI designer expert, peut-
#  être en transparent, et ne s'affiche que si on utilise le joystick pour la
#  direction du grappin (réglable dans les options) ».
#
#  Principes de dessin (2e version) :
#   - LÉGER : tout est translucide (opacité réglable : discrète / normale /
#     bien visible) ; les extrémités de l'arc s'effacent en dégradé, il n'y a
#     plus de grosse flèche pleine, juste un chevron « › » à bouts ronds ;
#   - LISIBLE SUR LA NEIGE : chaque trait a un fin halo bleu nuit dessous
#     (sinon le blanc disparaît sur la glace) ;
#   - DISCRET : il apparaît en fondu quand on oriente le stick, et s'efface
#     en douceur un instant après qu'on l'a lâché (pas de clignotement) ;
#   - FIDÈLE : la direction dessinée est EXACTEMENT celle que prendront les
#     états du grappin (Player._get_aim_direction(), ou la visée par défaut
#     avant + haut quand on ne vise pas).
#
#  Réglages (Options → Affichage, dans Settings) :
#   aim_indicator          : AIM_ARROW (arc + chevron, défaut) / AIM_DOTS
#                            (pointillés jusqu'à la portée max) / AIM_RETICLE
#                            (viseur à l'endroit où le crochet se plantera) /
#                            AIM_NONE ;
#   aim_indicator_show     : AIM_SHOW_STICK (défaut : seulement quand on vise
#                            au stick droit ou au glissé du bouton GRAPPIN
#                            tactile) / AIM_SHOW_ALWAYS ;
#   aim_indicator_opacity  : curseur de 10 à 100 % (2.18 ; défaut 75 %).
#
#  Créé par Player._ready() (enfant du joueur, mais top_level : il ne tourne
#  pas avec Pinpouin). Taille constante à l'écran quel que soit le zoom.
#  Aucune collision, aucun effet sur le jeu.
# =============================================================================

var player = null                  # Player.gd (donné par Player._ready)

const ARC_RADIUS := 60.0           # rayon de l'arc (px à l'écran)
const ARC_HALF := 0.75             # demi-ouverture de l'arc (rad, ~43°)
const ARC_STEPS := 18              # morceaux de l'arc (pour le dégradé des bouts)
const STICK_DEADZONE := 0.3        # stick droit : en dessous, on ne « vise » pas
const LINGER := 0.45               # s : on garde la visée affichée après avoir lâché le stick
const FADE_IN := 10.0              # vitesse d'apparition (1/s)
const FADE_OUT := 4.0              # vitesse d'effacement (1/s)
const COL_LINE := Color(1, 1, 1)               # traits (blanc, alpha ajouté)
const COL_HALO := Color(0.06, 0.10, 0.22)      # halo sous les traits (bleu nuit)
const COL_RETICLE := Color(1.0, 0.86, 0.3)     # viseur : ça tiendra
const COL_NO_HOOK := Color(0.72, 0.76, 0.84)   # viseur : ça ne tiendra pas

var _dir := Vector2(1, -1).normalized()   # direction affichée (unitaire, lissée)
var _fade := 0.0                   # 0 = invisible, 1 = pleinement affiché
var _since_stick := 99.0           # s depuis la dernière fois qu'on visait au stick
var _reticle_pos = null            # point visé (repère local, px écran) ou null
var _reticle_ok := true            # le crochet tiendra-t-il là ?
var _reticle_hit := false          # touche-t-il quelque chose ?
var _assisted := false             # [VISÉE 2.40] l'aide à la visée a corrigé le point


func _ready() -> void:
	top_level = true
	z_index = 200      # au-dessus du décor (panneaux, igloos...), sous l'interface
	z_as_relative = false


## Vrai si le joueur est EN TRAIN d'orienter le grappin « au joystick » :
## stick droit de la manette au-delà de la zone morte, ou glissé du bouton
## GRAPPIN tactile (Settings.touch_aim, qui est un joystick virtuel).
func _aiming_with_stick() -> bool:
	match Settings.controls:
		Settings.GAMEPAD:
			var v := Vector2(
				Input.get_action_strength("aim_right") - Input.get_action_strength("aim_left"),
				Input.get_action_strength("aim_down") - Input.get_action_strength("aim_up"))
			return v.length() > STICK_DEADZONE
		Settings.TOUCH:
			return Settings.touch_aim != Vector2.ZERO
	return false


## Le grappin peut-il être lancé maintenant ? (sinon rien à montrer)
func _can_show_now() -> bool:
	if player == null or not is_instance_valid(player) or not player.visible:
		return false
	if player.chain.flying or player.chain.hooked:
		return false     # déjà lancé / accroché : la chaîne se voit d'elle-même
	if player.get("sled_ride") != null or bool(player.get("_respawning")):
		return false
	if player.get("pilot_aim") != null and player.pilot_aim != Vector2.ZERO:
		return false     # pilote automatique du mode enfant : pas d'indicateur
	return not get_tree().paused


func _process(delta: float) -> void:
	var style: int = Settings.aim_indicator
	var stick := _aiming_with_stick()
	_since_stick = 0.0 if stick else _since_stick + delta
	var wanted: bool = style != Settings.AIM_NONE and _can_show_now() \
		and (Settings.aim_indicator_show == Settings.AIM_SHOW_ALWAYS or _since_stick < LINGER)
	# fondu (rapide à l'apparition, plus doux à l'effacement)
	_fade = move_toward(_fade, 1.0 if wanted else 0.0, delta * (FADE_IN if wanted else FADE_OUT))
	visible = _fade > 0.01
	if not visible or player == null or not is_instance_valid(player):
		return
	# même direction que celle des états du grappin (on la garde telle quelle
	# pendant l'effacement après avoir lâché le stick : pas de saut vers la
	# visée par défaut au moment de disparaître)
	var d: Vector2 = player._get_aim_direction()
	if d == Vector2.ZERO and (stick or Settings.aim_indicator_show == Settings.AIM_SHOW_ALWAYS):
		d = Vector2(500 * player.facing, -500)
	if d != Vector2.ZERO:
		# très léger lissage (supprime le tremblement du stick, reste réactif)
		_dir = Vector2.from_angle(lerp_angle(_dir.angle(), d.angle(), clampf(delta * 30.0, 0.0, 1.0)))
	var origin: Vector2 = player.chain.global_position
	global_position = origin
	rotation = 0.0
	# taille constante à l'écran : on annule le zoom de la caméra
	var z := 1.0
	if player.camera != null:
		z = maxf(player.camera.zoom.x, 0.05)
	scale = Vector2.ONE / z
	_reticle_pos = null
	if style == Settings.AIM_RETICLE or style == Settings.AIM_DOTS:
		# [VISÉE 2.40] où le crochet va VRAIMENT se planter, aide à la visée
		# comprise (HookAssist.gd : même calcul que le tir) ; avant (2.17-2.39) :
		# un seul rayon dans la direction visée
		var res: Dictionary = HookAssist.resolve(player, _dir)
		_reticle_hit = res.hit
		_reticle_ok = res.ok
		_assisted = res.assisted
		_reticle_pos = (res.point - origin) * z     # en px écran, dans notre repère mis à l'échelle
	queue_redraw()


## Opacité finale d'un trait : réglage des Options × fondu × part propre au trait
func _a(part: float) -> float:
	return Settings.aim_indicator_opacity * _fade * part


func _draw() -> void:
	match Settings.aim_indicator:
		Settings.AIM_ARROW:
			_draw_arrow()
		Settings.AIM_DOTS:
			_draw_dots()
		Settings.AIM_RETICLE:
			_draw_reticle()


## Trait (polyligne d'un seul tenant : pas de surépaisseur aux jointures,
## donc pas de « grumeaux » quand c'est transparent) avec son halo sombre
## dessous pour rester lisible sur la neige claire.
func _stroke(pts: PackedVector2Array, w: float, alpha: float, col: Color = COL_LINE) -> void:
	draw_polyline(pts, Color(COL_HALO, alpha * 0.55), w + 3.5, true)
	draw_polyline(pts, Color(col, alpha), w, true)


## A : arc fin aux bouts effacés + chevron « › » posé juste à l'extérieur
func _draw_arrow() -> void:
	var a0 := _dir.angle()
	# l'arc : UNE polyligne dont chaque point a sa couleur ; l'opacité suit une
	# cloche (0 aux deux bouts, pleine au centre, face à la visée)
	var pts := PackedVector2Array()
	var halo := PackedColorArray()
	var line := PackedColorArray()
	for i in ARC_STEPS + 1:
		var t := float(i) / ARC_STEPS
		var bell := sin(PI * t)
		pts.append(Vector2.from_angle(a0 - ARC_HALF + 2.0 * ARC_HALF * t) * ARC_RADIUS)
		halo.append(Color(COL_HALO, _a(0.5 * bell)))
		line.append(Color(COL_LINE, _a(0.9 * bell)))
	draw_polyline_colors(pts, halo, 6.0, true)
	draw_polyline_colors(pts, line, 2.5, true)
	# chevron : pointe à R + 22, branches à 45° vers l'arrière
	var n := _dir.orthogonal()
	var tip := _dir * (ARC_RADIUS + 22.0)
	var back := _dir * (ARC_RADIUS + 12.0)
	_stroke(PackedVector2Array([back + n * 10.0, tip, back - n * 10.0]), 3.5, _a(1.0))


## B : [VISÉE 2.40] pointillés jusqu'à l'endroit où le crochet va se planter,
## aide à la visée comprise (demande de l'équipe du 20/12) : JAUNES et un petit
## anneau au bout si ça tiendra ; blancs, pâles, jusqu'à la portée maximale si
## rien ne tiendra (comme avant). Quand l'aide corrige, la ligne part droit
## vers la prise trouvée (et non plus dans l'axe du stick).
func _draw_dots() -> void:
	if _reticle_pos == null:
		_draw_dots_old()
		return
	var end: Vector2 = _reticle_pos
	var length := end.length()
	if length < 1.0:
		return
	var dir := end / length
	var col: Color = COL_RETICLE if _reticle_ok else COL_LINE
	var spacing := 26.0                       # px écran entre deux points
	var count := int(length / spacing)
	for i in range(2, count + 1):
		var t := float(i) / maxf(count, 1)
		var p := dir * spacing * i
		var k := 1.0 if _reticle_ok else (1.0 - t * 0.75)   # qui tient : bien net jusqu'au bout
		draw_circle(p, 5.0 * k + 1.5, Color(COL_HALO, _a(0.45 * k)))
		draw_circle(p, 3.4 * k + 1.0, Color(col, _a(0.95 * k)))
	if _reticle_ok:
		# l'anneau au point d'accroche
		draw_arc(end, 11.0, 0.0, TAU, 24, Color(COL_HALO, _a(0.55)), 6.0, true)
		draw_arc(end, 11.0, 0.0, TAU, 24, Color(col, _a(1.0)), 3.0, true)


## (2.17-2.39) pointillés jusqu'à la portée max, toujours dans l'axe de la
## visée (gardé : sert si le point d'accroche n'a pas pu être calculé)
func _draw_dots_old() -> void:
	# portée en px écran = portée monde × zoom = distance_max / scale.x
	var length: float = player.chain.distance_max / scale.x
	var count := 16
	for i in range(2, count + 1):
		var t := float(i) / count
		var p := _dir * length * t
		var k := 1.0 - t * 0.75
		draw_circle(p, 5.5 * k + 1.5, Color(COL_HALO, _a(0.45 * k)))
		draw_circle(p, 3.8 * k + 1.0, Color(COL_LINE, _a(0.95 * k)))


## C : viseur fin au point d'impact (jaune = ça tiendra, gris barré = non)
func _draw_reticle() -> void:
	if _reticle_pos == null:
		return
	var c: Vector2 = _reticle_pos
	if not _reticle_hit:
		# rien à portée : petit cercle pâle au bout de la portée
		draw_arc(c, 10.0, 0.0, TAU, 24, Color(COL_LINE, _a(0.35)), 1.5, true)
		return
	var col := COL_RETICLE if _reticle_ok else COL_NO_HOOK
	# fil pointillé très discret jusqu'au viseur
	var dist := c.length() - 24.0
	var k := 34.0
	while k < dist:
		draw_line(_dir * k, _dir * minf(k + 5.0, dist), Color(col, _a(0.3)), 1.5, true)
		k += 12.0
	# anneau en 4 arcs (comme une lunette), avec halo
	for i in 4:
		var s := PI * 0.5 * i + 0.25
		draw_arc(c, 14.0, s, s + PI * 0.5 - 0.5, 8, Color(COL_HALO, _a(0.45)), 5.0, true)
		draw_arc(c, 14.0, s, s + PI * 0.5 - 0.5, 8, Color(col, _a(1.0)), 2.5, true)
	if _reticle_ok:
		draw_circle(c, 3.0, Color(col, _a(1.0)))
	else:
		_stroke(PackedVector2Array([c + Vector2(-7, -7), c + Vector2(7, 7)]), 2.5, _a(0.9), col)
