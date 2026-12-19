extends Node2D
# =============================================================================
#  [DOJO 2.30] Jauge d'équilibre du BACK FOOT (ceinture bleue, pendant les ateliers)
# -----------------------------------------------------------------------------
#  Plan « 11b » : « jauge d'équilibre dessinée ». Un demi-arc au-dessus de
#  Pinpouin : la zone verte du BACK FOOT (22° à 62° en arrière,
#  LandingStyle), la zone rouge de la chute (70° et plus) et une aiguille qui
#  montre l'inclinaison du moment. Dessinée en traits (aucun asset), taille
#  constante à l'écran (le zoom de la caméra est annulé).
# =============================================================================

var tilt_deg := 0.0               ## inclinaison vers l'arrière (degrés, + = en arrière)

const R := 70.0
const ZONE_MIN := 22.0            ## comme LandingStyle (zone du BACK FOOT)
const ZONE_MAX := 62.0
const FALL := 70.0                ## au-delà : chute en arrière


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	var zoom := maxf(cam.zoom.x, 0.05) if cam != null else 1.0
	scale = Vector2.ONE / zoom
	queue_redraw()


## Angle de dessin : 0° (debout) en haut, l'arrière vers la gauche.
func _a(deg: float) -> float:
	return deg_to_rad(-90.0 - deg)


func _draw() -> void:
	draw_arc(Vector2.ZERO, R, _a(90.0), _a(-20.0), 32, Color(0.04, 0.07, 0.16, 0.6), 16.0)
	draw_arc(Vector2.ZERO, R, _a(ZONE_MAX), _a(ZONE_MIN), 24, Color(0.43, 0.85, 0.47, 0.95), 10.0)
	draw_arc(Vector2.ZERO, R, _a(90.0), _a(FALL), 12, Color(1.0, 0.45, 0.4, 0.95), 10.0)
	var a := _a(clampf(tilt_deg, -20.0, 90.0))
	var tip := Vector2(cos(a), sin(a)) * (R + 14.0)
	draw_line(Vector2.ZERO, tip, Color(1, 1, 1), 5.0)
	draw_circle(Vector2.ZERO, 7.0, Color(1, 1, 1))
