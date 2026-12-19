extends Node
class_name MasterClone

# =============================================================================
#  [MAÎTRE 2.38] MasterClone : le MÊME NIVEAU, DERRIÈRE, où le Maître montre
#  l'exercice
# -----------------------------------------------------------------------------
#  Idée de Virgile, demandée par l'équipe (19/12) : « dans le tuto, montrer un
#  clone du niveau derrière, en parallaxe, où le Maître montre ce qu'on veut
#  que le joueur fasse. Il faut qu'on comprenne que la plateforme où est le
#  Maître est derrière. » Prototypes filmés et choix de l'équipe (19/12) :
#   - « juste le même niveau derrière en arrière-plan avec le Maître qui
#     montre l'exercice. Pas de brume » ;
#   - « toujours : il est juste devant, et ralentit si le joueur ralentit, de
#     manière à ce qu'il soit toujours à l'écran. Ou attend le joueur » ;
#   - pour tous les tutos (Entrée, ceintures), désactivable dans les options
#     (Settings.master_clone, Options → Jeu).
#
#  Comment c'est fait :
#   1. Une SubViewport partage le MONDE du jeu (world_2d) : elle redessine le
#      vrai niveau, sans le copier, avec sa propre caméra. Cette caméra est
#      centrée comme la vraie, mais avec un zoom COPY_SCALE fois plus petit
#      et décalée vers le haut (COPY_UP) : le niveau « derrière » est plus
#      petit, plus haut à l'écran (vers les montagnes) et défile deux fois
#      moins vite. Le vrai niveau passe devant lui : on comprend qu'il est
#      plus loin.
#   2. L'image de cette SubViewport est posée sur un calque (CanvasLayer
#      LAYER) entre le fond (ParallaxBackground, -100) et le jeu (0).
#   3. Ce qui ne doit pas être en double dans la copie (Pinpouin, textes,
#      bulles, gerbes de neige, panneaux et aides du tuto) est rangé dans le
#      calque de rendu HIDDEN_LAYER, que la SubViewport ne dessine pas.
#   4. Le Maître est un Pinpouin dessiné par-dessus la copie, à sa place
#      dans le niveau du fond, avec un petit halo doré pour le repérer sur
#      téléphone. Ses mouvements viennent d'un ENREGISTREMENT (un bot réussit
#      chaque atelier, outil hors projet maitre_clone_rec.gd) :
#      res://src/levels/tutorial/maitre_clone.json, un morceau par atelier
#      (clé), dans le format de TutoGhost.
#   5. Rythme (mode "follow", pistes qui avancent) : le Maître vise à rester
#      LEAD px devant le joueur ; il ralentit quand il est trop loin devant,
#      s'arrête s'il le faut (seulement au sol, jamais figé en l'air) et
#      revient l'attendre si le joueur repart en arrière (chute, réapparition).
#      Mode "loop" (half-pipe : on ne va nulle part) : il rejoue l'atelier en
#      boucle.
#  Le contrôleur du tuto appelle show_key(clé, décalage) à chaque image (ou
#  show_key("") pour le cacher : épreuves sans aide, démo du fantôme, accueil).
# =============================================================================

const DATA_PATH := "res://src/levels/tutorial/maitre_clone.json"
const LAYER := -50                ## calque d'affichage : devant le fond (-100), derrière le jeu (0)
const HIDDEN_LAYER := 2           ## calque de rendu des choses à ne pas dessiner dans la copie (bit 2)
const COPY_SCALE := 0.5           ## taille du niveau du fond par rapport au vrai (0,5 : deux fois plus loin)
const COPY_UP := 0.27             ## décalage du niveau du fond vers le haut (fraction de la hauteur d'écran)
const LEAD := 1500.0              ## px d'avance du Maître sur le joueur (dans le niveau)
const CATCH_UP := 900.0           ## px d'écart pour +100 % / -100 % de vitesse
const MAX_SPEED := 1.5            ## vitesse max du Maître (× l'enregistrement) quand il rattrape
const AIR_MIN_SPEED := 0.6        ## en l'air ou au grappin, il ne s'arrête pas (jamais figé en l'air)
const REWIND_GAP := 2500.0        ## trop loin devant (le joueur est revenu en arrière) : il revient
const FADE := 0.4                 ## s d'apparition / disparition
## [MAÎTRE 2.38] le bas de la copie s'efface en douceur (fraction de la hauteur
## d'écran, de CUT_FROM à CUT_TO) : ses gros blocs de glace (corps du
## half-pipe, dessous de la piste) cachaient les montagnes. Pas de brume
## (choix de l'équipe) : la copie garde ses vraies couleurs, seul son bas
## disparaît, sous les bords où marche le Maître.
const CUT_FROM := 0.5
const CUT_TO := 0.78
const HALO_ALPHA := 0.5           ## petit halo doré derrière le Maître
const ROPE_COLOR := Color(0.95, 0.88, 0.7)
## scripts dont les nœuds ne doivent pas apparaître dans la copie (aides et textes du tuto)
const HIDDEN_SCRIPTS := ["TutorialSign.gd", "GestureArt.gd", "ActionPrompt.gd", "BalanceGauge.gd",
	"SuccessCounter.gd", "TutoGhost.gd", "AimIndicator.gd", "MasterBubble.gd", "TutoStage.gd"]

static var _all_data = null       ## tout maitre_clone.json (lu une seule fois)

var mode := "follow"              ## "follow" (piste qui avance) ou "loop" (half-pipe)
var _data := {}                   ## enregistrements de ce tuto : {"anims": [...], "keys": {clé: {"o", "s"}}}
var _player = null
var _sv: SubViewport = null
var _cam: Camera2D = null
var _layer: CanvasLayer = null
var _disp: Sprite2D = null
var _spr: AnimatedSprite2D = null
var _halo: Sprite2D = null
var _rope: Line2D = null
var _key := ""                    ## atelier montré ("" : caché)
var _shift := Vector2.ZERO        ## décalage de l'atelier (copie d'un atelier raté posée plus loin)
var _mt := 0.0                    ## temps du Maître dans le morceau de l'atelier (s)
var _alpha := 0.0                 ## apparition / disparition


## Crée le Maître pour le tuto `belt` ("entree", "blanche", "jaune", …).
## Renvoie null si l'option est coupée, s'il n'y a pas d'enregistrement, ou
## en multijoueur. `p_mode` : "follow" ou "loop".
## [2.39] RETIRÉ DU JEU POUR L'INSTANT (décision de l'équipe du 19/12 au soir :
## « On n'est pas satisfait pour l'instant »). Tout le code et les enregistrements
## (maitre_clone.json) sont GARDÉS : pour le remettre, passer ENABLED à true
## et décommenter l'interrupteur dans OptionsScreen.gd (bloc [MAÎTRE 2.38]).
const ENABLED := false

static func create(parent: Node, player, belt: String, p_mode := "follow") -> MasterClone:
	# [2.39] interrupteur général : tant que ENABLED vaut false, aucun tuto ni
	# ceinture ne crée le Maître du fond (les appels restent en place, inoffensifs)
	if not ENABLED:
		return null
	if not Settings.master_clone or player == null or NetSession.in_race:
		return null
	if _all_data == null:
		_all_data = {}
		if FileAccess.file_exists(DATA_PATH):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
			if parsed is Dictionary:
				_all_data = parsed
	if not _all_data.has(belt):
		return null
	var mc := MasterClone.new()
	mc.name = "MaitreDuFond"
	mc.mode = p_mode
	mc._data = _all_data[belt]
	mc._player = player
	parent.add_child(mc)
	return mc


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var vis: Vector2 = get_viewport().get_visible_rect().size
	# 1. la vue du niveau « derrière » : le même monde, sa propre caméra
	_sv = SubViewport.new()
	_sv.name = "VueDuFond"
	_sv.world_2d = get_viewport().world_2d
	_sv.transparent_bg = true
	_sv.size = Vector2i(vis)
	_sv.canvas_cull_mask = 0xFFFFF & ~HIDDEN_LAYER
	_sv.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_sv)
	_cam = Camera2D.new()
	_sv.add_child(_cam)
	_cam.make_current()
	# 2. le calque où elle est posée (entre le fond et le jeu) + le Maître
	_layer = CanvasLayer.new()
	_layer.name = "CalqueDuFond"
	_layer.layer = LAYER
	add_child(_layer)
	_disp = Sprite2D.new()
	_disp.centered = false
	_disp.texture = _sv.get_texture()
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float cut_from = 0.5;
uniform float cut_to = 0.78;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.a *= 1.0 - smoothstep(cut_from, cut_to, UV.y);
	COLOR = c * COLOR;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("cut_from", CUT_FROM)
	mat.set_shader_parameter("cut_to", CUT_TO)
	_disp.material = mat
	_layer.add_child(_disp)
	_halo = Sprite2D.new()
	_halo.texture = _halo_texture()
	_layer.add_child(_halo)
	_rope = Line2D.new()
	_rope.width = 2.0
	_rope.default_color = ROPE_COLOR
	_layer.add_child(_rope)
	_spr = AnimatedSprite2D.new()
	_spr.sprite_frames = _player.animated_sprite.sprite_frames
	_spr.offset = _player.animated_sprite.offset
	_layer.add_child(_spr)
	_layer.visible = false
	# 3. ce qui ne va pas dans la copie : maintenant, et tout ce qui arrivera
	_classify_tree(get_tree().current_scene)
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if get_tree() != null and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


## Montre l'atelier `key`, ou cache le Maître si key == "". `origin` : où
## cet atelier est posé maintenant (origine de l'atelier du tuto) ; le Maître
## est décalé de (origin - origine enregistrée) : une copie d'un atelier raté,
## posée plus loin, est montrée au bon endroit. null = pas de décalage.
func show_key(key: String, origin = null) -> void:
	if key != "" and not _data.get("keys", {}).has(key):
		key = ""
	var shift := Vector2.ZERO
	if key != "" and origin != null:
		var o: Array = _data.keys[key].get("o", [0.0, 0.0])
		shift = Vector2(origin) - Vector2(float(o[0]), float(o[1]))
	if key != _key or shift.distance_to(_shift) > 1.0:
		_key = key
		_shift = shift
		_mt = _start_time()


# --- ce qui ne doit pas être en double dans la copie --------------------------
func _classify_tree(n: Node) -> void:
	if n == null:
		return
	_classify(n)
	for c in n.get_children():
		_classify_tree(c)


func _on_node_added(n: Node) -> void:
	_classify(n)


func _classify(n: Node) -> void:
	if not (n is CanvasItem) or _layer == null or _layer.is_ancestor_of(n):
		return
	var hide: bool = n is Control or n is CPUParticles2D or n is GPUParticles2D
	if not hide and _player != null and is_instance_valid(_player) and (n == _player or _player.is_ancestor_of(n)):
		hide = true
	if not hide and n.get_script() != null:
		hide = String(n.get_script().resource_path).get_file() in HIDDEN_SCRIPTS
	if hide:
		(n as CanvasItem).visibility_layer = HIDDEN_LAYER


# --- le Maître ----------------------------------------------------------------
func _samples() -> Array:
	return _data.keys[_key].s if _key != "" else []


## Échantillon interpolé à l'instant `tt` du morceau.
func _sample(tt: float) -> Array:
	var s: Array = _samples()
	if s.is_empty():
		return []
	var lo := 0
	var hi := s.size() - 1
	while lo < hi:
		var mid := (lo + hi) / 2
		if float(s[mid][0]) < tt:
			lo = mid + 1
		else:
			hi = mid
	return s[lo]


## Instant du morceau où le Maître doit être quand on (re)commence : LEAD px
## devant le joueur (mode "follow"), le début sinon.
func _start_time() -> float:
	if _key == "" or mode != "follow" or _player == null:
		return 0.0
	var target: float = _player.global_position.x + LEAD - _shift.x
	for r in _samples():
		if float(r[1]) >= target:
			return float(r[0])
	var s: Array = _samples()
	return float(s[s.size() - 1][0]) if not s.is_empty() else 0.0


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _player.camera == null:
		return
	var showing: bool = _key != "" and Settings.master_clone and _player.camera.is_current()
	_alpha = move_toward(_alpha, 1.0 if showing else 0.0, delta / FADE)
	_layer.visible = _alpha > 0.0
	_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _layer.visible else SubViewport.UPDATE_DISABLED
	if not _layer.visible or _key == "":
		return
	var s: Array = _samples()
	if s.size() < 2:
		return
	var dur: float = float(s[s.size() - 1][0])
	# --- rythme du Maître
	if mode == "loop":
		_mt = fposmod(_mt + delta, maxf(dur, 0.1))
	else:
		var a0: Array = _sample(_mt)
		var a1: Array = _sample(_mt + 0.25)
		var mx: float = float(a0[1]) + _shift.x
		var err: float = _player.global_position.x + LEAD - mx
		var speed: float = clampf(1.0 + err / CATCH_UP, 0.0, MAX_SPEED)
		# en l'air (il monte ou descend vite) ou au grappin : il ne s'arrête jamais
		var airborne: bool = absf(float(a1[2]) - float(a0[2])) > 25.0 or int(a0[9]) > 0
		if airborne:
			speed = maxf(speed, AIR_MIN_SPEED)
		if err < -REWIND_GAP:
			_mt = _start_time()   # le joueur est revenu en arrière : il revient l'attendre
		else:
			_mt = minf(_mt + delta * speed, dur)
	# --- la vue du fond : centrée comme la vraie caméra, plus petite, plus haute
	var vis: Vector2 = get_viewport().get_visible_rect().size
	if Vector2(_sv.size) != vis:
		_sv.size = Vector2i(vis)
	var zs: float = _player.camera.zoom.x * COPY_SCALE
	_cam.zoom = Vector2(zs, zs)
	_cam.global_position = _player.camera.get_screen_center_position() + Vector2(0.0, COPY_UP * vis.y / zs)
	_disp.modulate.a = _alpha
	# --- le Maître, à sa place dans le niveau du fond
	var a: Array = _sample(_mt)
	var pos := Vector2(float(a[1]), float(a[2])) + _shift
	var screen: Vector2 = vis * 0.5 + (pos - _cam.global_position) * zs
	_spr.position = screen
	_spr.rotation = float(a[3])
	_spr.scale = Vector2(float(a[4]), float(a[5])) * zs
	_spr.flip_h = int(a[6]) == 1
	var anims: Array = _data.get("anims", [])
	var ai: int = int(a[7])
	if ai >= 0 and ai < anims.size() and _spr.sprite_frames != null and _spr.sprite_frames.has_animation(anims[ai]):
		if _spr.animation != StringName(anims[ai]):
			_spr.animation = anims[ai]
		_spr.frame = int(a[8])
	# en boucle : fondu à la fin et au début du morceau (pas de saut d'image)
	var k: float = _alpha
	if mode == "loop":
		k *= clampf(minf(_mt, dur - _mt) / FADE, 0.0, 1.0)
	_spr.modulate.a = k
	_halo.position = screen
	_halo.scale = Vector2.ONE * 2.4 * zs
	_halo.modulate.a = k
	_rope.visible = int(a[9]) > 0
	if _rope.visible:
		var tip: Vector2 = vis * 0.5 + (Vector2(float(a[10]), float(a[11])) + _shift - _cam.global_position) * zs
		_rope.points = PackedVector2Array([screen, tip])
		_rope.modulate.a = k


## Petit halo doré (dégradé rond), fait une fois.
static var _halo_tex: Texture2D = null
static func _halo_texture() -> Texture2D:
	if _halo_tex != null:
		return _halo_tex
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
			img.set_pixel(x, y, Color(1.0, 0.95, 0.75, clampf(1.0 - d, 0.0, 1.0) * HALO_ALPHA))
	_halo_tex = ImageTexture.create_from_image(img)
	return _halo_tex
