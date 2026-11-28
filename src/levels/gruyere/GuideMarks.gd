extends Node2D
class_name GuideMarks
# =============================================================================
#  GuideMarks.gd — [LISIBILITÉ 2.0] repères lumineux des ZONES DE VIDE du Gruyère
# -----------------------------------------------------------------------------
#  Demande de la feuille de route (« Gruyère de glace : lisibilité des zones de
#  vide — où atterrir, quel œuf prendre »), faite en 2.0.
#
#  Entre deux cavernes, Pinpouin saute d'un tremplin et doit retomber sur une
#  RAMPE D'ACCUEIL (l'entrée de la caverne suivante), ou prendre l'ŒUF de son
#  étage pour monter. En jeu, au dézoom, on ne savait pas bien où viser.
#
#  Ce nœud dessine, par-dessus le décor (décor seul, aucune collision) :
#   - sur chaque rampe d'accueil, une « piste d'atterrissage » : un trait clair
#     posé sur la neige, à peine visible au repos ;
#   - quand Pinpouin est dans une zone de vide, la piste qui l'attend (celle
#     de son étage ou la plus proche en dessous, comme la caméra la choisit :
#     GruyereGenerator._void_focus) et l'œuf de son étage s'allument et
#     PULSENT doucement (anneau autour de l'œuf) ;
#   - de petites flèches (chevrons) dans le sens de la glisse sur la piste
#     allumée.
#  Tout est calculé à partir des données du générateur (zones, rampes, œufs),
#  donc valable aussi pour les cavernes tirées au hasard du Gruyère surprise.
#  Option : aucune (repères très discrets hors des zones de vide).
# =============================================================================

## Couleur des repères : vert clair (« atterris ici »). Un bleu glace se
## perdait sur la glace (vu en capture) ; un contour sombre sous le trait
## le détache du fond clair comme du ciel de nuit.
const COLOR := Color(0.55, 1.0, 0.6)
const OUTLINE := Color(0.05, 0.12, 0.2)
## Opacité d'une piste au repos (hors zone de vide ou pas pour cet étage).
const IDLE_ALPHA := 0.22
## Opacité mini / maxi d'une piste ou d'un anneau allumé (pulsation).
const LIT_ALPHA_MIN := 0.35
const LIT_ALPHA_MAX := 0.8
## Période de la pulsation (s).
const PULSE_PERIOD := 1.1
## Épaisseur du trait de la piste (px du niveau) et décalage au-dessus du sol.
const STRIP_WIDTH := 40.0   # (vu au dézoom 0,13 : 16 px ne se voyaient pas)
const STRIP_LIFT := 40.0
## Écart entre deux chevrons sur une piste allumée (px).
const CHEVRON_GAP := 420.0
## Rayon de l'anneau autour de l'œuf (l'œuf fait 260 × 340 px).
const RING_R := 230.0

## Pistes : Array de PackedVector2Array (coordonnées du niveau), par zone.
## zones[i] = {"rect": Rect2, "strips": {étage: PackedVector2Array}}
var zones: Array = []
## Générateur (pour _void_focus : quelle piste et quel œuf pour Pinpouin).
var generator = null

var _t := 0.0
var _lit_strip := PackedVector2Array()   # piste allumée cette image
var _lit_egg = null                      # centre de l'œuf allumé (ou null)


func _ready() -> void:
	z_index = 7   # au-dessus des œufs (6) et du sol, sous Pinpouin
	set_process(true)


func _process(delta: float) -> void:
	_t += delta
	var before_strip := _lit_strip
	var before_egg = _lit_egg
	_lit_strip = PackedVector2Array()
	_lit_egg = null
	var p = get_tree().get_first_node_in_group("player")
	if p != null and generator != null and not p._respawning:
		var pos: Vector2 = p.global_position
		for i in zones.size():
			if not zones[i].rect.has_point(pos):
				continue
			# même choix que la caméra : la rampe qui attend Pinpouin et l'œuf
			# de son étage (voir GruyereGenerator._void_focus)
			var pick: Dictionary = generator.void_guide(i, pos)
			if pick.has("lane") and zones[i].strips.has(pick.lane):
				_lit_strip = zones[i].strips[pick.lane]
			# l'œuf n'est utile que tant qu'on ne l'a pas dépassé
			if pick.get("egg") != null and pos.x < pick.egg.x + 200.0:
				_lit_egg = pick.egg
			break
	# on redessine à chaque image quand quelque chose pulse, sinon seulement
	# si le choix a changé (le dessin au repos est fixe)
	if not _lit_strip.is_empty() or _lit_egg != null or before_egg != null or before_strip.size() != _lit_strip.size():
		queue_redraw()


func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(_t * TAU / PULSE_PERIOD)
	var lit_a := lerpf(LIT_ALPHA_MIN, LIT_ALPHA_MAX, pulse)
	# toutes les pistes, au repos
	for z in zones:
		for l in z.strips:
			var pts: PackedVector2Array = z.strips[l]
			if pts == _lit_strip:
				continue
			_draw_strip(pts, Color(COLOR, IDLE_ALPHA), false)
	# la piste allumée
	if not _lit_strip.is_empty():
		_draw_strip(_lit_strip, Color(COLOR, lit_a), true)
	# l'anneau de l'œuf à prendre (deux cercles : un large et pâle, un fin)
	if _lit_egg != null:
		draw_arc(_lit_egg, RING_R + 24.0 * pulse, 0.0, TAU, 48, Color(COLOR, lit_a * 0.45), 22.0, true)
		draw_arc(_lit_egg, RING_R, 0.0, TAU, 48, Color(OUTLINE, lit_a * 0.6), 26.0, true)
		draw_arc(_lit_egg, RING_R, 0.0, TAU, 48, Color(COLOR, lit_a), 14.0, true)


## Trait posé au-dessus de la rampe (décalé vers le haut, perpendiculaire au
## sol) ; allumé : chevrons « > » dans le sens de la glisse.
func _draw_strip(pts: PackedVector2Array, col: Color, chevrons: bool) -> void:
	if pts.size() < 2:
		return
	var lifted := PackedVector2Array()
	for i in pts.size():
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, pts.size() - 1)]
		var n := (b - a).normalized().orthogonal()   # (y vers le bas) : vers le haut si la rampe va à droite
		if n.y > 0.0:
			n = -n
		lifted.append(pts[i] + n * STRIP_LIFT)
	draw_polyline(lifted, Color(OUTLINE, col.a * 0.6), STRIP_WIDTH + 14.0, true)
	draw_polyline(lifted, col, STRIP_WIDTH, true)
	if not chevrons:
		return
	# chevrons réguliers le long de la piste, 120 px au-dessus d'elle
	var walked := CHEVRON_GAP * 0.5
	var acc := 0.0
	for i in lifted.size() - 1:
		var a := lifted[i]
		var b := lifted[i + 1]
		var seg := a.distance_to(b)
		while walked <= acc + seg and seg > 0.0:
			var at := a.lerp(b, (walked - acc) / seg)
			var d := (b - a) / seg
			var up := d.orthogonal()
			if up.y > 0.0:
				up = -up
			var c := at + up * 120.0
			draw_polyline(PackedVector2Array([c - d * 70.0 + up * 60.0, c + d * 20.0, c - d * 70.0 - up * 60.0]), col, 22.0, true)
			walked += CHEVRON_GAP
		acc += seg
