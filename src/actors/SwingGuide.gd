extends Node2D
class_name SwingGuide
# =============================================================================
#  [CEINTURE 2.26] SCHÉMA DU BALANCIER, en transparence autour de la prise
# -----------------------------------------------------------------------------
#  Demande de l'équipe (19/12) : « explique avec le schéma que tu m'avais
#  montré avant, en transparent, au joueur, pour qu'il comprenne quand
#  relâcher avec le grappin pour avoir un boost ». Plan
#  « 7-plafond-balancier-calibrage » validé.
#
#  Pendant qu'on est accroché en BALANCIER (crochet au-dessus de Pinpouin),
#  on dessine, dans le monde, un arc de cercle centré sur le crochet, au
#  rayon de la corde :
#   - VERT   : la descente, où tenir ▶ donne de l'élan (Player.hook_swing_push) ;
#   - JAUNE  : le bas de l'arc, où le PUMP donne de l'élan (balançoire 1.62) ;
#   - ROSE   : la fenêtre du COUP DE FOUET (Player.hook_whip_min_deg à
#              hook_whip_max_deg ; élargie en mode enfant) ;
#   - BLANC  : au milieu du rose, la fenêtre « PARFAIT ! ».
#  Sur un cercle, la vitesse est perpendiculaire à la corde : l'angle de la
#  vitesse au-dessus de l'horizontale (celui que regarde Player.hook_whip)
#  est égal à l'angle de la corde avec la verticale. Les zones du schéma sont
#  donc exactement celles du jeu.
#
#  Montré seulement quand quelqu'un le demande :
#   - le tuto / la ceinture blanche (TutorialCoach met `forced` à vrai pendant
#     les ateliers BALANCIER ; pas dans l'épreuve « sans aide ») ;
#   - le panneau F2 (Player.hook_guide_everywhere = 1 : partout, pour les tests).
#  Rien de dessiné avec l'ancien grappin (options > Développeur).
#  Créé par Player._ready (SwingGuide.attach), aucun nouveau fichier image.
# =============================================================================

const ALPHA := 0.5                          # 50 % de transparence (plan validé)
const GREEN := Color(0.55, 0.94, 0.59)
const YELLOW := Color(1.0, 0.85, 0.30)
const PINK := Color(1.0, 0.43, 0.70)
const WHITE := Color(1, 1, 1)
const BACK_FROM := -70.0                     # début de la zone verte (degrés, côté arrière)
const BOTTOM_HALF := 22.0                    # demi-largeur de la zone jaune dessinée (degrés)

var player = null
## Mis à vrai par TutorialCoach pendant les ateliers BALANCIER.
var forced := false


## Ajoute le schéma au pingouin (appelé une fois par Player._ready).
static func attach(p) -> void:
	var g := SwingGuide.new()
	g.name = "SwingGuide"
	g.player = p
	g.top_level = true     # dessiné dans le repère du monde (ne tourne pas avec Pinpouin)
	g.z_index = 40
	p.add_child(g)


func _process(_delta: float) -> void:
	global_position = Vector2.ZERO
	queue_redraw()


## Faut-il dessiner maintenant ? (accroché, en balancier, nouveau grappin)
func _active() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if not (forced or float(player.hook_guide_everywhere) >= 0.5):
		return false
	if not player.new_hook() or player.chain == null or not player.chain.hooked:
		return false
	var st = player._states.current if player._states != null else null
	if st == null or st != player._states.hooking_in_air:
		return false
	return not st.mode_pull          # balancier seulement (crochet au-dessus)


func _draw() -> void:
	if not _active():
		return
	var tip: Vector2 = player.chain.tip
	var r: float = player.global_position.distance_to(tip)
	if r < 120.0:
		return
	# côté « avant » : celui où va Pinpouin (sens de sa vitesse, sinon son regard)
	var f: float = signf(player._velocity.x)
	if f == 0.0:
		f = 1.0 if player.facing >= 0 else -1.0
	var kid: bool = Settings.kid_mode
	var lo: float = player.hook_whip_kid_min_deg if kid else player.hook_whip_min_deg
	var hi: float = player.hook_whip_kid_max_deg if kid else player.hook_whip_max_deg
	var w: float = 10.0
	_arc(tip, r, f, -80.0, 80.0, Color(1, 1, 1, 0.25 * ALPHA), 3.0)        # tout l'arc, très discret
	_arc(tip, r, f, BACK_FROM, -BOTTOM_HALF, Color(GREEN, ALPHA), w)       # descente : ▶
	# [GRAPPIN 2.43] coup de fouet retiré (Player.whip_on() faux) : plus de
	# zone rose ni de « PARFAIT ! » ni de « Lâche ! » sur l'arc. Il reste le
	# vert (▶ dans la descente) et le jaune (PUMP en bas, toute sa largeur) ;
	# le moment de lâcher est montré par les pointillés de la trajectoire
	# (ReleaseTrajectory.gd, forcée elle aussi pendant ces ateliers).
	if not player.whip_on():
		_arc(tip, r, f, -BOTTOM_HALF, BOTTOM_HALF, Color(YELLOW, ALPHA), w)   # bas : PUMP
		return
	_arc(tip, r, f, -BOTTOM_HALF, minf(BOTTOM_HALF, lo - 2.0), Color(YELLOW, ALPHA), w)   # bas : PUMP
	_arc(tip, r, f, lo, hi, Color(PINK, ALPHA + 0.1), w + 4.0)            # coup de fouet
	_arc(tip, r, f, player.hook_whip_perfect_min_deg, player.hook_whip_perfect_max_deg,
		Color(WHITE, ALPHA + 0.2), w + 4.0)                                  # PARFAIT
	# petit repère « Lâche ! » au début du rose (texte du monde, discret)
	var font: Font = ThemeDB.fallback_font
	var at: Vector2 = _point(tip, r, f, (lo + hi) * 0.5) + Vector2(18.0 * f, -12.0)
	if f < 0.0:
		at.x -= 110.0
	draw_string_outline(font, at, "Lâche\u202f!", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 6, Color(0.1, 0.05, 0.15, ALPHA))
	draw_string(font, at, "Lâche\u202f!", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(PINK, ALPHA + 0.3))


## Point de l'arc à `deg` degrés de la verticale (positif = côté avant).
func _point(tip: Vector2, r: float, f: float, deg: float) -> Vector2:
	var a := deg_to_rad(deg)
	return tip + Vector2(sin(a) * f, cos(a)) * r


func _arc(tip: Vector2, r: float, f: float, d0: float, d1: float, col: Color, width: float) -> void:
	if d1 <= d0:
		return
	var pts := PackedVector2Array()
	var n: int = maxi(4, int((d1 - d0) / 3.0))
	for i in n + 1:
		pts.append(_point(tip, r, f, lerpf(d0, d1, float(i) / n)))
	draw_polyline(pts, col, width, true)
