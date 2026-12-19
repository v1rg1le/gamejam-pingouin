extends Camera2D
# =============================================================================
#  AdaptiveCamera.gd — [NOUVEAU] caméra à dézoom intelligent
# -----------------------------------------------------------------------------
#  Objectif : dézoomer quand le pingouin NE VOIT PAS la prochaine plateforme,
#  sans "respirer" en permanence (il est en l'air quasiment tout le temps,
#  un zoom qui bouge sans arrêt donne la nausée).
#
#  Principe :
#   1. Toutes les `scan_interval` secondes (pas à chaque frame), on prédit la
#      trajectoire balistique du pingouin (vitesse + gravité) et on cherche,
#      par raycasts sur le calque "ground", le point où il va atterrir.
#   2. On calcule le zoom nécessaire pour voir À LA FOIS le pingouin et ce
#      point d'atterrissage (avec une marge). Si aucun atterrissage n'est
#      trouvé (au-dessus du vide), on dézoome au maximum autorisé.
#   3. Anti-nausée :
#      - le zoom est arrondi à quelques PALIERS fixes (zoom_levels) : de
#        petites variations de trajectoire ne changent donc rien ;
#      - dézoomer est rapide (on doit voir le danger), re-zoomer est lent ET
#        retardé (zoom_in_delay) : il faut que le besoin de dézoom ait
#        disparu depuis un moment avant de revenir ;
#      - pendant le grappin, on garde le zoom courant (trajectoire non balistique) ;
#      - lissage exponentiel (amorti doux, pas de à-coups).
#
#  [CAMÉRA 1.5] (demande de l'équipe, 14/11) :
#   4. REGARD VERS L'AVANT : plus le pingouin va vite, plus la caméra regarde
#      devant lui. À pleine vitesse, il est affiché dans le quart GAUCHE de
#      l'écran (s'il va vers la droite) : on voit arriver les obstacles.
#      Avant, c'était l'inverse : le lissage de position de Godot faisait
#      "traîner" la caméra derrière lui, et il se retrouvait à DROITE.
#      => le lissage intégré est coupé, la caméra suit le pingouin exactement
#      et c'est le décalage d'avance (offset) qui est lissé, lui.
#      En chute, la vue descend un peu (on voit où on va tomber).
#   5. AU-DESSUS D'UN TROU (aucun atterrissage prévu) : la caméra lance des
#      rayons tout autour du pingouin, à la portée du grappin (distance_max de
#      Chain.gd = 1200 px), et dézoome / se recentre pour montrer TOUTES les
#      prises trouvées (palier spécial gap_zoom, plus large que les autres,
#      utilisé uniquement dans ce cas). Le pingouin reste toujours à l'écran.
#
#  [CAMÉRA DOUCE 1.72] (retour de l'équipe : « la caméra fait souvent des
#  à-coups, est-ce que tu peux lerp un peu en prévention avant un
#  agrandissement ? ») :
#   6. Le zoom, le regard vers l'avant et le suivi vertical passent par des
#      RESSORTS amortis (« smooth damp ») au lieu d'un lissage exponentiel :
#      avec l'exponentiel, la vitesse du zoom sautait d'un coup à chaque
#      nouveau palier (l'à-coup) ; un ressort démarre en douceur, accélère,
#      puis freine avant d'arriver : vitesse continue, plus d'à-coup.
#   7. Le suivi vertical n'utilise plus la marge « drag » de Godot (la vue
#      restait figée puis repartait d'un coup quand Pinpouin sortait de la
#      marge) : la hauteur de la vue suit Pinpouin avec un ressort court
#      (follow_y_time), qui gomme les petites bosses.
#   8. ZOOM LIBRE (option) : molette de la souris, stick droit en tenant le
#      clic du stick droit (R3) à la manette, pincer à deux doigts sur
#      téléphone (TouchControls). Le facteur choisi (Settings.zoom_factor)
#      multiplie le zoom automatique, qui continue de travailler. Clic molette
#      ou clic court sur R3 : retour au zoom automatique seul.
#
#  [MIGRATION GODOT 4.7] Rappel : en Godot 4, zoom < 1 = VUE PLUS LARGE
#  (c'était l'inverse en Godot 3).
#  Tout est réglable dans l'inspecteur du nœud Camera2D du Player.
# =============================================================================

## Active / désactive le dézoom intelligent (le mode debug caméra le coupe).
@export var adaptive_zoom_enabled: bool = true
## Paliers de zoom autorisés, du plus proche (1.0) au plus large.
## [FINITION 13/11] le dézoom max passe de 0.5 à 0.7 : à 0.5 le pingouin
## devenait minuscule (≈20 px de haut) et on ne le voyait plus.
@export var zoom_levels: Array[float] = [1.0, 0.85, 0.7]
## [FINITION 13/11] paliers utilisés sur téléphone / tablette (écran plus petit :
## on dézoome encore moins pour que le pingouin reste bien visible).
@export var zoom_levels_mobile: Array[float] = [1.0, 0.9, 0.8]
## Fréquence d'analyse de la trajectoire (s).
@export var scan_interval: float = 0.2
## Jusqu'où (en secondes de vol) on cherche le point d'atterrissage.
@export var prediction_time: float = 2.5
## Pas de simulation de la trajectoire (s).
@export var prediction_step: float = 0.1
## Marge d'écran (fraction) à garder autour du point d'atterrissage.
@export_range(0.0, 0.45) var screen_margin: float = 0.12
## Temps de réponse (s) pour dézoomer / re-zoomer (lissage exponentiel).
@export var zoom_out_time: float = 0.5
@export var zoom_in_time: float = 1.5
## Délai (s) pendant lequel un zoom plus serré doit rester valable avant d'y revenir.
@export var zoom_in_delay: float = 1.0
## [MOBILE] En mode tactile, décale la vue (px) : vers le bas pour que le
## pingouin apparaisse plus haut, et VERS L'AVANT (x multiplié par le sens de
## la glisse) pour qu'il reste à gauche des gros boutons de droite.
@export var touch_view_shift: Vector2 = Vector2(180, 110)
## Masque de collision du sol (calque 2 = "ground").
@export_flags_2d_physics var ground_mask: int = 2

@export_group("Regard vers l'avant (1.5)")
## [CAMÉRA 1.5] Active le regard vers l'avant (sinon : ancien comportement).
@export var look_ahead_enabled: bool = true
## Part de la demi-largeur d'écran dont la vue avance à pleine vitesse.
## 0.55 => le pingouin est à ~22 % du bord gauche de l'écran.
@export_range(0.0, 0.8) var look_ahead_fraction: float = 0.55
## Fraction utilisée en mode tactile (les gros boutons occupent les côtés).
@export_range(0.0, 0.8) var look_ahead_fraction_touch: float = 0.45
## Vitesse (px/s) à partir de laquelle la vue commence à avancer...
@export var look_ahead_min_speed: float = 150.0
## ... et vitesse (px/s) à laquelle l'avance est maximale.
@export var look_ahead_full_speed: float = 1300.0
## En chute : la vue descend de vitesse_verticale × ce facteur (px)...
@export var look_down_factor: float = 0.15
## ... au maximum de cette part de la demi-hauteur d'écran.
@export_range(0.0, 0.6) var look_down_max_fraction: float = 0.3
## Temps de réponse (s) du décalage (lissage : pas d'à-coup aux demi-tours).
@export var look_ahead_time: float = 0.8

@export_group("Caméra douce (1.72)")
## [CAMÉRA DOUCE 1.72] Ressorts amortis (sinon : lissage exponentiel d'avant).
@export var smooth_follow_enabled: bool = true
## Temps de réponse (s) du suivi vertical (petit : la vue ne traîne pas en
## chute ; assez pour gommer les bosses).
@export var follow_y_time: float = 0.12
## Au-delà de cet écart (px), la vue saute directement (réapparition).
@export var snap_distance: float = 1500.0
## Temps de réponse (s) du zoom libre (molette / stick / pincement).
@export var free_zoom_time: float = 0.12

@export_group("Dézoom au-dessus des trous (1.5)")
## [CAMÉRA 1.5] Au-dessus d'un trou, montrer les prises à portée du grappin.
@export var gap_view_enabled: bool = true
## Palier de zoom supplémentaire, autorisé UNIQUEMENT au-dessus d'un trou.
@export var gap_zoom: float = 0.55
@export var gap_zoom_mobile: float = 0.65
## Nombre de rayons lancés en cercle autour du pingouin.
@export var gap_ray_count: int = 32
## Le pingouin reste au moins à cette part de la demi-largeur du bord.
@export_range(0.0, 0.5) var gap_player_margin: float = 0.15

var _target_zoom: float = 1.0       # palier visé actuellement
var _pending_zoom_in: float = 1.0   # palier plus serré "en attente"
var _pending_since: float = 0.0     # depuis quand ce palier plus serré est valable
var _scan_timer: float = 0.0
@onready var _player = get_parent()

# [CAMÉRA 1.5]
var _in_gap: bool = false             # dernier scan : au-dessus d'un trou
var _gap_offset: Vector2 = Vector2.ZERO  # décalage pour centrer les prises du grappin
var _gap_zoom_needed: float = 1.0     # zoom qui montre toutes les prises
var _view_offset: Vector2 = Vector2.ZERO # décalage lissé appliqué à la caméra
# [CAMÉRA DOUCE 1.72] états des ressorts
var _auto_zoom := 1.0                  # zoom automatique (ressort), avant zoom libre
var _auto_zoom_vel := 0.0
var _view_offset_vel := Vector2.ZERO
var _cy := INF                         # hauteur (monde) du centre de la vue, ressort
var _cy_vel := 0.0
var _factor := 1.0                     # zoom libre lissé
var _factor_vel := 0.0
var _r3_time := -1.0                   # R3 tenu depuis (s) ; -1 = relâché
var _r3_moved := false                 # le stick a servi pendant l'appui
## [TUTO 1.55] Point du monde à garder dans le cadre (ou null). Posé par le
## tuto (TutorialCoach) dans les ateliers FALAISE : la prise du grappin est
## haut au-dessus du mur, hors de l'écran ; sans ça, l'invite « la prise est
## dans l'axe » montrait un mur blanc. Tant qu'il est posé, la caméra se
## recentre entre Pinpouin et ce point, et dézoome juste ce qu'il faut pour
## voir les deux (palier lissé comme les autres : pas de « yoyo »).
var focus_point = null
## [CAVERNES 1.64] second point à garder dans le cadre (facultatif) : dans les
## cavernes, la galerie du dessus ET celle du dessous. Le cadre englobe alors
## Pinpouin, focus_point et focus_point2.
var focus_point2 = null
const FOCUS_MARGIN := Vector2(260, 200)   # marge autour des deux points (px du monde)
const FOCUS_MIN_ZOOM := 0.5
## [ŒUF 1.60] dézoom maximum pour focus_point, réglable par le niveau (le bas
## de l'œuf demande de voir plus loin : les stalactites sont espacées). Le
## niveau le remet à FOCUS_MIN_ZOOM quand il n'en a plus besoin.
var focus_min_zoom := FOCUS_MIN_ZOOM
## [CAMÉRA TUTO 2.37] Sur téléphone (commandes tactiles), l'écran est bien
## moins haut (vue de 1024 px de large : ~460 px de haut en 20:9) et le bas
## est caché par les pouces (joystick à gauche, PUMP / SAUT à droite). Vu en
## capture dans la ceinture blanche : les prises sortaient de l'écran par le
## haut, car le dézoom s'arrêtait à FOCUS_MIN_ZOOM (0,5). En tactile, quand un
## point est à garder dans le cadre, on peut reculer jusqu'à
## TOUCH_FOCUS_MIN_ZOOM, et on cadre au-dessus de la bande des pouces.
const TOUCH_FOCUS_MIN_ZOOM := 0.36
## [CAMÉRA TUTO 2.37] part du bas de l'écran cachée par les pouces (tactile)
const TOUCH_THUMB_BAND := 0.26
## [CAMÉRA TUTO 2.37] marge autour des points à cadrer en tactile : plus large
## que FOCUS_MARGIN, car le bloc de grappin habituel (~330 × 240 px) dépasse
## de son point de visée, et l'écran du téléphone est petit.
const TOUCH_FOCUS_MARGIN := Vector2(380, 330)


func _ready() -> void:
	# [MIGRATION GODOT 4.7] en Godot 3 les marges de "drag" étaient actives par
	# défaut ; en Godot 4 il faut les activer explicitement pour garder le même ressenti.
	drag_horizontal_enabled = true
	drag_vertical_enabled = true
	# [FINITION 13/11] paliers plus serrés sur mobile
	if Settings.is_mobile_device and not zoom_levels_mobile.is_empty():
		zoom_levels = zoom_levels_mobile
		gap_zoom = gap_zoom_mobile
	zoom = Vector2.ONE * zoom_levels[0]
	_auto_zoom = zoom_levels[0]
	_factor = Settings.zoom_factor
	if smooth_follow_enabled:
		# [CAMÉRA DOUCE 1.72] plus de marge « drag » verticale : remplacée par
		# le ressort de _apply_smooth_vertical (voir l'en-tête, point 7)
		drag_vertical_enabled = false
	if look_ahead_enabled:
		# [CAMÉRA 1.5] la caméra colle au pingouin (plus de traîne horizontale,
		# qui le plaçait à droite à grande vitesse) ; c'est l'offset d'avance qui
		# est lissé. On garde la marge verticale ("drag") : la vue ne monte /
		# descend pas à chaque bosse.
		position_smoothing_enabled = false
		drag_horizontal_enabled = false


# =============================================================================
#  [SENSATIONS 2.8] Secousse de caméra (option « Secousses de caméra »)
# -----------------------------------------------------------------------------
#  GameFeel appelle add_shake() sur un gros atterrissage ou une chute. On garde
#  un « niveau de secousse » (trauma, 0 à 1) qui retombe tout seul ; le décalage
#  vaut SHAKE_MAX_PX × trauma² (petits chocs presque invisibles, gros chocs
#  nets), en pixels d'ÉCRAN (divisé par le zoom), selon un bruit doux.
#  Le décalage est AJOUTÉ à l'offset calculé par la caméra dans _process (image
#  affichée) et RETIRÉ au début de _physics_process, avant que la caméra ne
#  recalcule son offset : il ne dérange jamais le suivi ni le regard en avant.
# =============================================================================
## Décalage maximal de la secousse (pixels d'écran).
const SHAKE_MAX_PX := 14.0
## Vitesse de retombée du niveau de secousse (par seconde).
const SHAKE_DECAY := 2.2
var _shake_trauma := 0.0
var _shake_applied := Vector2.ZERO
var _shake_time := 0.0
var _shake_noise: FastNoiseLite = null


## Ajoute une secousse (amount : 0,1 = léger, 0,6 = fort). Ne fait rien si
## l'option est coupée.
func add_shake(amount: float) -> void:
	if not Settings.camera_shake:
		return
	_shake_trauma = clampf(_shake_trauma + amount, 0.0, 1.0)


func _process(delta: float) -> void:
	if _shake_trauma <= 0.0:
		return
	if _shake_noise == null:
		_shake_noise = FastNoiseLite.new()
		_shake_noise.frequency = 0.9
	_shake_time += delta * 30.0
	var amp: float = SHAKE_MAX_PX * _shake_trauma * _shake_trauma / maxf(zoom.x, 0.05)
	var s := Vector2(_shake_noise.get_noise_2d(_shake_time, 0.0), _shake_noise.get_noise_2d(0.0, _shake_time + 100.0)) * amp
	offset += s - _shake_applied
	_shake_applied = s
	_shake_trauma = maxf(0.0, _shake_trauma - SHAKE_DECAY * delta)
	if _shake_trauma <= 0.0:
		offset -= _shake_applied
		_shake_applied = Vector2.ZERO


func _physics_process(delta: float) -> void:
	# [SENSATIONS 2.8] on retire la secousse avant que le suivi ne recalcule l'offset
	if _shake_applied != Vector2.ZERO:
		offset -= _shake_applied
		_shake_applied = Vector2.ZERO
	if look_ahead_enabled and _player != null:
		if not _player.DEBUG_CAM:   # le mode debug caméra pilote l'offset à la main
			_update_view_offset(delta)   # [CAMÉRA 1.5] (inclut le décalage tactile)
	else:
		# [MOBILE] décalage doux de la vue quand les boutons tactiles sont affichés
		var wanted_shift := Vector2.ZERO
		if Settings.controls == Settings.TOUCH and _player != null:
			wanted_shift = Vector2(touch_view_shift.x * _player.facing, touch_view_shift.y)
		position = position.lerp(wanted_shift, 1.0 - exp(-delta * 1.5))  # lent : pas d'à-coup aux demi-tours

	# [CAMÉRA DOUCE 1.72] zoom libre : manette (R3 tenu + stick droit)
	_update_gamepad_zoom(delta)
	# [ZOOM 2.37] free_zoom_active() : option cochée OU barre de zoom tactile
	#   avant : « Settings.zoom_factor if Settings.free_zoom else 1.0 »
	var wanted_factor: float = Settings.zoom_factor if Settings.free_zoom_active() else 1.0
	if smooth_follow_enabled:
		_factor = _smooth_damp(_factor, wanted_factor, "_factor_vel", free_zoom_time, delta)
	else:
		_factor = wanted_factor

	if not adaptive_zoom_enabled or _player == null:
		zoom = Vector2.ONE * (zoom_levels[0] * _factor)
		return

	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = scan_interval
		_choose_target_zoom()

	var tau := zoom_out_time if _target_zoom < _auto_zoom else zoom_in_time
	if smooth_follow_enabled:
		# [CAMÉRA DOUCE 1.72] ressort amorti : départ en douceur (« en
		# prévention »), pas de saut de vitesse à chaque nouveau palier
		_auto_zoom = _smooth_damp(_auto_zoom, _target_zoom, "_auto_zoom_vel", tau * 0.4, delta)
	else:
		# Lissage exponentiel (avant 1.72) : rapide pour dézoomer, lent pour re-zoomer.
		var k := 1.0 - exp(-delta / max(0.01, tau / 3.0))
		_auto_zoom = lerpf(_auto_zoom, _target_zoom, k)
	var current := _auto_zoom * _factor
	zoom = Vector2(current, current)


# Choisit le palier de zoom à viser (avec la logique anti-nausée).
func _choose_target_zoom() -> void:
	# [TUTO 1.55] point à garder dans le cadre : zoom qui montre Pinpouin ET
	# ce point (même pendant le grappin : c'est justement là qu'on grimpe)
	if focus_point != null:
		# [CAMÉRA TUTO 2.37] marge plus large en tactile (voir TOUCH_FOCUS_MARGIN)
		var margin: Vector2 = TOUCH_FOCUS_MARGIN if Settings.controls == Settings.TOUCH else FOCUS_MARGIN
		var d: Vector2 = (focus_point - _player.global_position).abs() * 0.5 + margin
		if focus_point2 != null:
			# boîte qui contient les trois points (demi-taille + marge)
			var mn: Vector2 = _player.global_position.min(focus_point).min(focus_point2)
			var mx: Vector2 = _player.global_position.max(focus_point).max(focus_point2)
			d = (mx - mn) * 0.5 + margin
		var vs: Vector2 = get_viewport_rect().size * 0.5
		var min_z: float = focus_min_zoom
		if Settings.controls == Settings.TOUCH:
			# [CAMÉRA TUTO 2.37] tactile : le bas de l'écran est sous les pouces,
			# on ne compte que la partie visible ; et on peut reculer plus loin
			vs.y *= 1.0 - TOUCH_THUMB_BAND
			min_z = minf(focus_min_zoom, TOUCH_FOCUS_MIN_ZOOM)
		var focus_wanted: float = clampf(minf(minf(vs.x / d.x, vs.y / d.y), 1.0), min_z, 1.0)
		# [CAMÉRA TUTO 2.37] même règle anti-« yoyo » que le zoom automatique :
		# on recule tout de suite, on ne se resserre qu'après zoom_in_delay
		# (avant : le zoom suivait le cadre à chaque scan, il se resserrait en
		# s'approchant du bloc, juste au moment où il fallait voir large).
		var now_f := Time.get_ticks_msec() / 1000.0
		if focus_wanted < _target_zoom:
			_target_zoom = focus_wanted
			_pending_zoom_in = focus_wanted
			_pending_since = now_f
		elif focus_wanted > _target_zoom + 0.02:
			if absf(focus_wanted - _pending_zoom_in) > 0.05:
				_pending_zoom_in = focus_wanted
				_pending_since = now_f
			elif now_f - _pending_since >= zoom_in_delay:
				_target_zoom = focus_wanted
		return
	# Pendant le grappin la trajectoire n'est pas balistique : on ne change rien.
	if _player.chain.hooked or _player.chain.flying:
		return

	var wanted := _compute_needed_zoom()
	var now := Time.get_ticks_msec() / 1000.0

	if wanted < _target_zoom:
		# Besoin de voir plus large : on y va tout de suite.
		_target_zoom = wanted
		_pending_zoom_in = wanted
		_pending_since = now
	elif wanted > _target_zoom:
		# On pourrait re-zoomer : seulement si c'est valable depuis zoom_in_delay.
		if not is_equal_approx(wanted, _pending_zoom_in):
			_pending_zoom_in = wanted
			_pending_since = now
		elif now - _pending_since >= zoom_in_delay:
			_target_zoom = wanted
	else:
		_pending_zoom_in = wanted
		_pending_since = now


# [CAMÉRA 1.5] Décalage de la vue (offset de la Camera2D, en pixels du monde).
# NB : on passe par `offset` et non plus par `position` : la caméra est enfant
# du pingouin, qui TOURNE en l'air ; un décalage de `position` tournait avec
# lui (la vue balayait pendant les vrilles), `offset` ne tourne pas.
func _update_view_offset(delta: float) -> void:
	position = position.lerp(Vector2.ZERO, 1.0 - exp(-delta * 3.0))  # ancien décalage tactile -> 0
	var half_view: Vector2 = get_viewport_rect().size * 0.5 / zoom.x   # demi-vue en px du monde
	var target := Vector2.ZERO
	if focus_point != null:
		# [TUTO 1.55] recentrage à mi-chemin entre Pinpouin et le point
		target = (focus_point - _player.global_position) * 0.5
		if focus_point2 != null:
			# [CAVERNES 1.64] centre de la boîte des trois points
			var mn: Vector2 = _player.global_position.min(focus_point).min(focus_point2)
			var mx: Vector2 = _player.global_position.max(focus_point).max(focus_point2)
			target = (mn + mx) * 0.5 - _player.global_position
		if Settings.controls == Settings.TOUCH:
			# [CAMÉRA TUTO 2.37] tactile : on cadre au-dessus des pouces (le
			# centre de la vue descend, ce qu'il faut voir remonte à l'écran)
			target.y += half_view.y * TOUCH_THUMB_BAND
	elif _in_gap and gap_view_enabled:
		# Au-dessus d'un trou : on recentre sur les prises du grappin
		target = _gap_offset
	else:
		# Regard vers l'avant : proportionnel à la vitesse horizontale
		var vx: float = _player._velocity.x
		var k := clampf((absf(vx) - look_ahead_min_speed) / maxf(1.0, look_ahead_full_speed - look_ahead_min_speed), 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)   # courbe douce (smoothstep) : pas de seuil brutal
		var frac := look_ahead_fraction_touch if Settings.controls == Settings.TOUCH else look_ahead_fraction
		target.x = signf(vx) * k * frac * half_view.x
		# En chute : on regarde un peu plus bas (jamais vers le haut : inutile)
		target.y = clampf(_player._velocity.y * look_down_factor, 0.0, look_down_max_fraction * half_view.y)
		# Tactile : on garde le décalage historique (pingouin au-dessus des boutons,
		# et un minimum d'avance pour qu'il reste à gauche des boutons de droite)
		if Settings.controls == Settings.TOUCH:
			target.y += touch_view_shift.y
			if absf(target.x) < touch_view_shift.x:
				target.x = touch_view_shift.x * _player.facing
	# Le pingouin doit rester visible quoi qu'il arrive
	var lim := half_view * (1.0 - gap_player_margin * 2.0)
	target = target.clamp(-lim, lim)
	var tau := maxf(0.05, look_ahead_time)
	if (_in_gap and gap_view_enabled) or focus_point != null:
		tau *= 2.0   # au-dessus d'un trou : recentrage plus lent (les prises changent à chaque scan)
	if not smooth_follow_enabled:
		_view_offset = _view_offset.lerp(target, 1.0 - exp(-delta / (tau / 3.0)))
		offset = _view_offset
		return
	# [CAMÉRA DOUCE 1.72] ressort amorti (vitesse continue : pas d'à-coup quand
	# le regard change de cible, ex. arrivée au-dessus d'un trou)
	_view_offset.x = _smooth_damp(_view_offset.x, target.x, "_view_offset_vel:x", tau * 0.35, delta)
	_view_offset.y = _smooth_damp(_view_offset.y, target.y, "_view_offset_vel:y", tau * 0.35, delta)
	_apply_smooth_vertical(delta, lim)


# [CAMÉRA DOUCE 1.72] Suivi vertical par ressort (remplace la marge « drag »).
# _cy = hauteur, dans le monde, du centre de la vue ; elle suit Pinpouin (plus
# le regard vers le bas) avec un temps de réponse court. Le décalage final
# garde toujours Pinpouin à l'écran (lim).
func _apply_smooth_vertical(delta: float, lim: Vector2) -> void:
	var want_y: float = _player.global_position.y + _view_offset.y
	if _cy == INF or absf(want_y - _cy) > snap_distance:
		_cy = want_y          # premier passage ou réapparition : on saute
		_cy_vel = 0.0
	else:
		_cy = _smooth_damp(_cy, want_y, "_cy_vel", follow_y_time, delta)
	var off := Vector2(_view_offset.x, _cy - _player.global_position.y)
	offset = off.clamp(-lim, lim)


# [CAMÉRA DOUCE 1.72] Ressort critique amorti (même formule que le
# « SmoothDamp » des moteurs de jeu) : rejoint `target` en ~smooth_time
# secondes, sans dépasser, avec une vitesse qui varie en douceur. `vel_name`
# = nom de la variable qui garde la vitesse (« nom » ou « nom:x » / « nom:y »
# pour un Vector2).
func _smooth_damp(current: float, target: float, vel_name: String, smooth_time: float, delta: float) -> float:
	var parts := vel_name.split(":")
	var holder = get(parts[0])
	var vel: float = holder if parts.size() == 1 else (holder.x if parts[1] == "x" else holder.y)
	smooth_time = maxf(0.0001, smooth_time)
	var omega := 2.0 / smooth_time
	var x := omega * delta
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := current - target
	var temp := (vel + omega * change) * delta
	vel = (vel - omega * temp) * e
	var out := target + (change + temp) * e
	# pas de dépassement de la cible
	if (target - current > 0.0) == (out > target):
		out = target
		vel = (out - target) / delta if delta > 0.0 else 0.0
	if parts.size() == 1:
		set(parts[0], vel)
	else:
		var v2: Vector2 = holder
		if parts[1] == "x":
			v2.x = vel
		else:
			v2.y = vel
		set(parts[0], v2)
	return out


# [CAMÉRA DOUCE 1.72] Zoom libre à la souris : molette = plus près / plus
# loin, clic molette = retour au zoom automatique seul.
func _unhandled_input(event: InputEvent) -> void:
	if not Settings.free_zoom or not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		Settings.change_zoom_factor(1.1)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		Settings.change_zoom_factor(1.0 / 1.1)
	elif event.button_index == MOUSE_BUTTON_MIDDLE:
		Settings.zoom_factor = 1.0
	else:
		return
	get_viewport().set_input_as_handled()


# [CAMÉRA DOUCE 1.72] Zoom libre à la manette : tenir le clic du stick droit
# (R3) et pousser le stick droit vers le haut (plus près) ou le bas (plus
# loin). Un clic court sur R3 sans pousser le stick : retour au zoom auto.
func _update_gamepad_zoom(delta: float) -> void:
	# [ZOOM 2.38] touches de zoom (actions zoom_in / zoom_out, réglables dans
	# Options → Touches) : croix ▶ = plus près, croix ◀ = plus loin (pavé + / −
	# au clavier), tenues = zoom continu ; les deux ensemble = retour en auto.
	# Demande de l'équipe (19/12) : « sur manette, L2 / R2 pour zoomer ? » ;
	# elles servent déjà aux rotations (et R2 au PUMP), d'où la croix.
	var zin := Input.is_action_pressed("zoom_in")
	var zout := Input.is_action_pressed("zoom_out")
	if zin or zout:
		Settings.zoom_keys_used = true
		if zin and zout:
			Settings.zoom_factor = 1.0
		else:
			Settings.change_zoom_factor(exp((1.2 if zin else -1.2) * delta))
	if not Settings.free_zoom:
		_r3_time = -1.0
		return
	var held := false
	var axis := 0.0
	for dev in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_RIGHT_STICK):
			held = true
			axis = Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y)
	if held:
		if _r3_time < 0.0:
			_r3_time = 0.0
			_r3_moved = false
		_r3_time += delta
		if absf(axis) > 0.25:
			_r3_moved = true
			Settings.change_zoom_factor(exp(-axis * 1.5 * delta))   # haut (axe < 0) = plus près
	elif _r3_time >= 0.0:
		if not _r3_moved and _r3_time < 0.35:
			Settings.zoom_factor = 1.0
		_r3_time = -1.0


# Zoom (arrondi à un palier) qui permet de voir le prochain point d'atterrissage.
func _compute_needed_zoom() -> float:
	var landing = _predict_landing_point()
	_in_gap = landing == null and not _player.is_on_ground
	if landing == null:
		# [CAMÉRA 1.5] Au-dessus d'un trou : vue qui montre les prises du grappin
		if gap_view_enabled:
			_scan_hook_targets()
			return _gap_zoom_needed
		# Pas de plateforme en vue sur la trajectoire : vue la plus large.
		return zoom_levels[zoom_levels.size() - 1]

	var half_view: Vector2 = get_viewport_rect().size * 0.5 * (1.0 - screen_margin)
	var d: Vector2 = (landing - _player.global_position).abs()
	var needed := 1.0
	if d.x > 0.0:
		needed = min(needed, half_view.x / d.x)
	if d.y > 0.0:
		needed = min(needed, half_view.y / d.y)

	# Arrondi au palier le plus serré qui suffit (le premier <= needed).
	for z in zoom_levels:
		if z <= needed + 0.001:
			return z
	return zoom_levels[zoom_levels.size() - 1]


# [CAMÉRA 1.5] Lance gap_ray_count rayons en cercle, à la portée du grappin, et
# calcule le décalage + le zoom qui montrent toutes les prises touchées.
func _scan_hook_targets() -> void:
	var space := get_world_2d().direct_space_state
	var origin: Vector2 = _player.global_position
	var reach: float = _player.chain.distance_max   # portée du grappin (Chain.gd)
	var box := Rect2(origin, Vector2.ZERO)
	var hits := 0
	for i in gap_ray_count:
		var dir := Vector2.RIGHT.rotated(TAU * i / gap_ray_count)
		var query := PhysicsRayQueryParameters2D.create(origin, origin + dir * reach, ground_mask, [_player.get_rid()])
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			box = box.expand(hit.position)
			hits += 1
	var view: Vector2 = get_viewport_rect().size
	var widest: float = minf(gap_zoom, zoom_levels[zoom_levels.size() - 1])
	if hits == 0:
		# rien à portée : vue large, centrée un peu devant
		_gap_offset = Vector2(signf(_player._velocity.x) * view.x * 0.25 / widest, 0.0)
		_gap_zoom_needed = widest
		return
	box = box.grow(80.0)   # un peu d'air autour des prises
	# Zoom qui fait tenir la boîte dans l'écran (avec marge), arrondi au palier
	var needed := minf(view.x * (1.0 - screen_margin) / box.size.x, view.y * (1.0 - screen_margin) / box.size.y)
	_gap_zoom_needed = widest
	for z in zoom_levels:
		if z <= needed + 0.001:
			_gap_zoom_needed = z
			break
	# On centre la vue sur la boîte (le clamp de _update_view_offset garde le
	# pingouin à l'écran si toutes les prises ne tiennent pas)
	_gap_offset = box.get_center() - origin


# Simule la chute libre du pingouin et renvoie le 1er point de contact avec le
# sol (Vector2), ou null si rien n'est touché pendant `prediction_time`.
func _predict_landing_point():
	var space := get_world_2d().direct_space_state
	var pos: Vector2 = _player.global_position
	var vel: Vector2 = _player._velocity
	var g := Vector2(0, _player.gravity)
	var t := 0.0
	while t < prediction_time:
		var next_vel: Vector2 = vel + g * prediction_step
		var next_pos: Vector2 = pos + (vel + next_vel) * 0.5 * prediction_step
		var query := PhysicsRayQueryParameters2D.create(pos, next_pos, ground_mask, [_player.get_rid()])
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			return hit.position
		pos = next_pos
		vel = next_vel
		t += prediction_step
	return null
