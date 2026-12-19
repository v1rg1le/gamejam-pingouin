extends Node2D
# =============================================================================
#  SkyStars.gd — [CIEL 1.35] étoiles et lune de la nuit (dessinées en code)
# =============================================================================
#  Posé dans le ParallaxBackground (calque du fond) par SkyCycle : il ne défile
#  pas avec le niveau, comme un vrai ciel très lointain. Les étoiles sont de
#  petits carrés (pixel art) dans la moitié haute de l'écran, qui scintillent ;
#  la lune est un disque clair avec un croissant d'ombre. Tout est invisible
#  le jour (night = 0) et apparaît en fondu avec la nuit (night = 1).
#
#  [LUNE 2.38] Demande de l'équipe (19/12) : « la lune, mets-la au-dessus des
#  nuages sur l'axe des y, et en profondeur elle doit passer derrière les
#  nuages ». Avant, elle était dessinée à une place fixe de l'écran (82 % de
#  la largeur, 16 % de la hauteur) et DEVANT les nuages : on la voyait posée
#  sur eux. Maintenant elle est dessinée par un nœud à part (_moon), juste
#  au-dessus du haut du dessin des nuages (VerticalParallax.clouds_top_screen_y),
#  et derrière eux en profondeur (z = MOON_Z, comme le ciel lointain, dessiné
#  après lui) : quand le fond glisse (sauts, chutes, zoom), elle suit le haut
#  des nuages, et si les nuages montent elle passe derrière eux.
# =============================================================================

var night := 0.0:
	set(v):
		night = v
		visible = night > 0.01
		queue_redraw()

const STAR_COUNT := 90
## [LUNE 2.38] profondeur de la lune : derrière les nuages (-126), au même plan
## que le ciel lointain (-127), dessinée après lui (elle passe devant le ciel)
const MOON_Z := -127
## [LUNE 2.38] hauteur du centre de la lune au-dessus du haut des nuages, en
## rayons de lune (1,6 : le disque est entier au-dessus, le halo passe derrière)
const MOON_ABOVE := 1.6
## [LUNE 2.38] fond qui sait où sont les nuages (VerticalParallax), posé par SkyCycle
var parallax: Node = null
var _moon: Node2D = null
var _stars: Array = []           # [position relative (0..1), taille, phase]
var _time := 0.0


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 917                # toujours le même ciel
	for i in STAR_COUNT:
		_stars.append([Vector2(rng.randf(), pow(rng.randf(), 1.4) * 0.55),
			2.0 if rng.randf() < 0.8 else 4.0, rng.randf() * TAU])
	visible = false
	# [LUNE 2.38] la lune a son propre nœud (sa propre profondeur)
	_moon = Node2D.new()
	_moon.name = "Lune"
	_moon.z_as_relative = false
	_moon.z_index = MOON_Z
	_moon.draw.connect(_draw_moon)
	add_child(_moon)


func _process(delta: float) -> void:
	if visible:
		_time += delta
		queue_redraw()
		if _moon != null:
			_moon.queue_redraw()   # [LUNE 2.38] elle suit les nuages à chaque image


func _draw() -> void:
	var size := get_viewport().get_visible_rect().size
	for s in _stars:
		var twinkle := 0.6 + 0.4 * sin(_time * 2.3 + s[2])
		var p: Vector2 = (s[0] as Vector2) * size
		draw_rect(Rect2(p.floor(), Vector2(s[1], s[1])), Color(1, 1, 0.92, night * twinkle))
	# [LUNE 2.38] la lune est dessinée par _moon (_draw_moon), plus ici


## [LUNE 2.38] Pleine lune à droite, avec deux halos doux, juste au-dessus du
## haut des nuages (avant : en haut à droite de l'écran, devant les nuages).
func _draw_moon() -> void:
	var size := get_viewport().get_visible_rect().size
	var r := minf(size.x, size.y) * 0.045
	var c := Vector2(size.x * 0.82, size.y * 0.16)   # ancienne place (si les nuages sont inconnus)
	if parallax != null and is_instance_valid(parallax) and parallax.has_method("clouds_top_screen_y"):
		var top: float = parallax.clouds_top_screen_y()
		if not is_nan(top):
			c.y = top - r * MOON_ABOVE
	_moon.draw_circle(c, r * 2.2, Color(1, 1, 0.9, 0.05 * night))
	_moon.draw_circle(c, r * 1.5, Color(1, 1, 0.9, 0.10 * night))
	_moon.draw_circle(c, r, Color(0.98, 0.97, 0.88, night))
	_moon.draw_circle(c + Vector2(-r * 0.3, r * 0.15), r * 0.22, Color(0.85, 0.85, 0.78, night))   # petites taches
	_moon.draw_circle(c + Vector2(r * 0.35, -r * 0.25), r * 0.15, Color(0.85, 0.85, 0.78, night))
