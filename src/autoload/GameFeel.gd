extends Node
# =============================================================================
#  GameFeel.gd — [SENSATIONS 2.8] le « ressenti » du jeu
# -----------------------------------------------------------------------------
#  Demande de l'équipe (12/12) : polir le jeu avec de petits effets, « mais mets
#  tout ça en option, certaines personnes pourraient ne pas aimer les vibrations
#  etc. ». Chaque effet a donc son interrupteur dans Options → Jeu (Settings) :
#
#   - vibrations (Settings.vibrations) : téléphone (Input.vibrate_handheld) et
#     manette (Input.start_joy_vibration) ; court et léger pour un atterrissage
#     ou l'accroche du grappin, plus long pour une chute sur le dos ou dans le
#     vide, deux petits coups pour un record ;
#   - secousses de caméra (Settings.camera_shake) : AdaptiveCamera.add_shake()
#     sur les gros atterrissages et les chutes (rien sur les petits) ;
#   - effets d'impact (Settings.impact_fx) : Pinpouin se tasse (plus large,
#     moins haut, puis rebondit en 0,2 s) et une petite gerbe de neige part
#     de ses pattes ;
#   - transitions (Settings.screen_transitions) : fondu enchaîné entre deux
#     écrans : l'image de l'ancien écran reste par-dessus le nouveau et
#     s'efface en 0,3 s (menus, lancement d'un niveau, « Rejouer »).
#
#  Rien ici ne touche à la physique : on écoute seulement des signaux.
#   Player.hard_landing(normal_speed)  (nouveau en 2.8, voir Player.gd)
#   Player.landed(style)               « crash » = chute sur le dos
#   Player.died                        chute dans le vide
#   Chain.chain_hooked                 le grappin s'accroche
#   RaceManager.race_finished(time, is_record, previous_best)
#   SceneTree.scene_changed            nouvel écran
# =============================================================================

## Vitesse vers le sol (px/s) d'un atterrissage « moyen » (effet à moitié).
const IMPACT_SOFT := 500.0
## … et d'un très gros atterrissage (effet complet).
const IMPACT_HARD := 1600.0
## Hauteur des pattes sous le centre de Pinpouin (px) : le tassement se fait
## autour des pattes (elles restent posées), pas autour du ventre.
const FOOT_Y := 10.0
## Durée du fondu enchaîné entre deux écrans (s).
const TRANSITION_TIME := 0.3

var _player: Node = null              # Pinpouin du niveau en cours (ou null)
var _squash_tween: Tween = null
var _grain: ImageTexture = null       # petit carré blanc pour les flocons
var _fade_layer: CanvasLayer = null
var _fade_rect: TextureRect = null
var _fade_tween: Tween = null
## Dernières vibrations demandées [durée ms, force] (lu par les tests).
var vibration_log: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS     # fondus aussi pendant la pause
	get_tree().scene_changed.connect(_on_scene_changed)
	RaceManager.race_finished.connect(_on_race_finished)


## On cherche Pinpouin à chaque image tant qu'on ne l'a pas (il change à chaque
## niveau) et on branche ses signaux une seule fois.
func _process(_delta: float) -> void:
	if _player != null and is_instance_valid(_player):
		return
	_player = get_tree().get_first_node_in_group("player")
	if _player == null:
		return
	# certains écrans (fantômes, démo du tuto) ont des Pinpouin sans ces signaux
	if not _player.has_signal("hard_landing"):
		_player = null
		return
	_player.hard_landing.connect(_on_hard_landing)
	_player.landed.connect(_on_landed)
	_player.died.connect(_on_died)
	_player.respawned.connect(_reset_squash)
	if _player.get("chain") != null and _player.chain.has_signal("chain_hooked"):
		_player.chain.chain_hooked.connect(_on_hooked)


# =============================================================================
#  Réactions aux événements du jeu
# =============================================================================
func _on_hard_landing(normal_speed: float) -> void:
	# k : 0 pour un atterrissage à 250 px/s vers le sol, 1 pour un très gros
	var k: float = clampf((normal_speed - 250.0) / (IMPACT_HARD - 250.0), 0.0, 1.0)
	if normal_speed >= IMPACT_SOFT:
		vibrate(int(lerpf(18.0, 60.0, k)), lerpf(0.25, 0.8, k))
		_shake(lerpf(0.0, 0.55, k))
	_squash(lerpf(0.25, 1.0, k))
	_snow_puff(k)


func _on_landed(style: String) -> void:
	if style == "crash":           # chute sur le dos : roulade
		vibrate(110, 0.9)
		_shake(0.45)


func _on_died() -> void:              # chute dans le vide
	vibrate(160, 0.7)


func _on_hooked(_len = 0.0) -> void:  # le grappin s'accroche : petit « clic »
	vibrate(14, 0.35)


func _on_race_finished(_time: float, is_record: bool, _previous_best: float) -> void:
	if is_record:                      # record : deux petits coups
		vibrate(40, 0.6)
		get_tree().create_timer(0.13, true, false, true).timeout.connect(func(): vibrate(40, 0.6))
	else:
		vibrate(30, 0.4)


# =============================================================================
#  Vibrations (téléphone + manette)
# =============================================================================
## duration_ms : durée ; strength : 0 à 1. Ne fait rien si l'option est coupée.
func vibrate(duration_ms: int, strength: float) -> void:
	if not Settings.vibrations:
		return
	# journal des dernières vibrations (pour les tests automatiques ; 20 au plus)
	vibration_log.append([duration_ms, snappedf(strength, 0.01)])
	if vibration_log.size() > 20:
		vibration_log.pop_front()
	if Settings.controls == Settings.TOUCH or Settings.is_mobile_device:
		# téléphone (Android, et navigateur du téléphone : navigator.vibrate)
		Input.vibrate_handheld(duration_ms, clampf(strength, 0.05, 1.0))
	if Settings.controls == Settings.GAMEPAD:
		for pad in Input.get_connected_joypads():
			# moteur léger (weak) + moteur fort (strong) selon la force du choc
			Input.start_joy_vibration(pad, clampf(strength, 0.0, 1.0), clampf(strength * strength, 0.0, 1.0), duration_ms / 1000.0)


# =============================================================================
#  Secousse de caméra
# =============================================================================
func _shake(amount: float) -> void:
	if amount <= 0.0 or _player == null or not is_instance_valid(_player):
		return
	var cam = _player.get_node_or_null("Camera2D")
	if cam != null and cam.has_method("add_shake"):
		cam.add_shake(amount)      # (vérifie lui-même Settings.camera_shake)


# =============================================================================
#  Effets d'impact : tassement + gerbe de neige
# =============================================================================
## k : 0 à 1 (force). Pinpouin s'élargit et s'aplatit puis rebondit à sa
## taille normale. Le tassement se fait autour des pattes (FOOT_Y).
func _squash(k: float) -> void:
	if not Settings.impact_fx or _player == null or not is_instance_valid(_player):
		return
	var spr: Node2D = _player.get("animated_sprite")
	if spr == null:
		return
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	var sx: float = 1.0 + 0.16 * k
	var sy: float = 1.0 - 0.20 * k
	_set_squash(spr, Vector2(sx, sy))
	_squash_tween = create_tween()
	_squash_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_squash_tween.tween_method(func(t: float): _set_squash(spr, Vector2(lerpf(sx, 1.0, t), lerpf(sy, 1.0, t))), 0.0, 1.0, 0.22)


func _set_squash(spr: Node2D, sc: Vector2) -> void:
	if not is_instance_valid(spr):
		return
	spr.scale = sc
	spr.position.y = FOOT_Y * (1.0 - sc.y)    # les pattes restent au sol


## Remet Pinpouin à sa taille (réapparition, tween coupé).
func _reset_squash() -> void:
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	if _player != null and is_instance_valid(_player) and _player.get("animated_sprite") != null:
		_set_squash(_player.animated_sprite, Vector2.ONE)


## Petite gerbe de neige qui part des pattes, des deux côtés et vers le haut
## (derrière Pinpouin, pour ne pas le cacher). k : 0 à 1 (force).
func _snow_puff(k: float) -> void:
	if not Settings.impact_fx or _player == null or not is_instance_valid(_player):
		return
	if _grain == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_grain = ImageTexture.create_from_image(img)
	var p := CPUParticles2D.new()
	p.texture = _grain
	p.top_level = true
	p.z_index = 99                    # juste derrière Pinpouin (dessiné en 100)
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = int(lerpf(14.0, 40.0, k))
	p.lifetime = 0.55
	p.local_coords = false
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(18.0, 2.0)
	# « vers le haut » de Pinpouin (il est penché comme la pente)
	var up: Vector2 = Vector2.UP.rotated(_player.global_rotation)
	p.direction = up
	p.spread = 75.0
	p.initial_velocity_min = lerpf(120.0, 220.0, k)
	p.initial_velocity_max = lerpf(260.0, 520.0, k)
	p.gravity = Vector2(0, 900)
	p.damping_min = 40.0
	p.damping_max = 120.0
	# flocons en pixels du monde : assez gros pour se voir quand la caméra
	# est dézoomée (zoom ~0,5 à grande vitesse)
	p.scale_amount_min = 5.0
	p.scale_amount_max = lerpf(9.0, 15.0, k)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.95))
	fade.set_color(1, Color(0.75, 0.9, 1.0, 0.0))
	p.color_ramp = fade
	_player.get_parent().add_child(p)
	p.global_position = _player.global_transform * Vector2(0, FOOT_Y)
	p.global_rotation = _player.global_rotation
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.2, false).timeout.connect(p.queue_free)


# =============================================================================
#  Fondu enchaîné entre deux écrans
# =============================================================================
## Appelé juste après le changement d'écran : l'image de l'ancien écran est
## encore dans la texture de la fenêtre (rien n'a été redessiné). On la pose
## par-dessus le nouvel écran et on l'efface doucement.
func _on_scene_changed() -> void:
	if not Settings.screen_transitions:
		return
	if DisplayServer.get_name() == "headless":
		return                         # pas d'image en mode sans écran (bots, tests)
	var img: Image = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return
	if _fade_layer == null:
		_fade_layer = CanvasLayer.new()
		_fade_layer.layer = 128        # au-dessus de tout (menus, HUD, bulles)
		add_child(_fade_layer)
		_fade_rect = TextureRect.new()
		_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE   # ne bloque aucun clic
		_fade_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_fade_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_fade_layer.add_child(_fade_rect)
	_fade_rect.texture = ImageTexture.create_from_image(img)
	_fade_rect.modulate.a = 1.0
	_fade_rect.visible = true
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.set_ignore_time_scale(true)    # même pendant le ralenti du tuto
	_fade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fade_tween.tween_property(_fade_rect, "modulate:a", 0.0, TRANSITION_TIME)
	_fade_tween.tween_callback(func(): _fade_rect.visible = false; _fade_rect.texture = null)
