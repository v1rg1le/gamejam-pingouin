extends CanvasLayer
class_name ActionPrompt
# =============================================================================
#  ActionPrompt.gd — [TUTO 1.55] « Appuie sur… » AU MOMENT de l'action
# -----------------------------------------------------------------------------
#  Demande de l'équipe (21/11) : la pause du tuto ne doit plus arriver en
#  entrant dans un atelier (on lisait la consigne avant d'en avoir besoin),
#  mais AU MOMENT où il faut faire le geste : au bord du tremplin pour
#  sauter, juste avant de toucher le sol pour le NOSE, quand la prise est
#  dans l'axe pour le grappin… Le jeu se fige et montre LE bouton à
#  utiliser, selon l'appareil :
#   - PC : la touche (« Espace », « Flèche haut »…) ;
#   - manette : le bouton (« A », « RB »…) ;
#   - téléphone : le nom du bouton tactile ET un cercle jaune qui « respire »
#     autour de ce bouton à l'écran.
#  Choix de l'équipe :
#   - on repart en appuyant sur LE bon bouton, et l'action se fait tout de
#     suite (le pingouin, figé, voit l'appui : il saute, lance le grappin…) ;
#   - seulement à la 1re tentative de chaque atelier (TutorialCoach décide).
#
#  Comment on fige le jeu : Engine.time_scale = 0. Le jeu continue de
#  tourner, mais le temps ne passe plus (delta = 0) : Pinpouin ne bouge plus,
#  et pourtant il LIT les touches. C'est ce qui permet que l'appui sur le bon
#  bouton fasse l'action immédiatement. (Une vraie pause de l'arbre, comme
#  l'ancienne pause de lecture, cachait les boutons tactiles et faisait
#  perdre l'appui.) Le temps est TOUJOURS remis à 1 en sortant (fin de
#  l'invite, changement de scène, menu « Choisir un niveau »…).
#  Comme delta vaut 0, toutes les animations de ce fichier utilisent l'heure
#  réelle (Time.get_ticks_msec), et les Tween ignorent le time_scale.
#
#  [TUTO 1.55d] CORRECTION : laisser le pingouin « tourner » pendant le gel
#  était une erreur. Certaines forces du jeu ne sont PAS multipliées par
#  delta (traction du grappin au sol, HookingOnGroundState : chain_velocity
#  ajoutée à chaque image) : pendant un gel sur « Tire ! », la vitesse
#  grimpait image après image jusqu'à 3000 px/s, et Pinpouin partait comme
#  une fusée à la reprise ; dans la cheminée, le grappin relancé partait du
#  mauvais côté. Maintenant :
#   - pendant le gel, le pingouin est ARRÊTÉ (process_mode DISABLED) ;
#   - quand le joueur appuie sur le bon bouton, on rend la main au pingouin
#     et on « rejoue » l'appui (Input.action_release puis action_press) :
#     à l'image suivante, il voit un appui tout neuf (saut, grappin…) ;
#   - comme cet appui « par le code » ne se relâche pas tout seul, on
#     surveille le vrai bouton (_input) : quand le joueur le relâche, on
#     relâche aussi l'action. (En tactile, TouchControls relâche déjà
#     l'action lui-même.)
#
#  Si l'option « Pause du tuto » est coupée (Settings.tutorial_pause), le jeu
#  ne se fige pas : l'invite s'affiche quand même, et s'en va quand le geste
#  est fait (ou au bout de UNFROZEN_TIMEOUT s).
#
#  Modes d'attente (`mode`) :
#   - "press"   : un appui sur l'action (cas normal) ;
#   - "release" : relâcher l'action (ex. lâcher le grappin au bon moment) ;
#   - "repress" : relâcher puis réappuyer (ex. relancer le grappin vers la
#                 prise suivante de la falaise).
#  Signal `done` quand le joueur a fait le geste demandé.
#
#  [TUTO 1.55b] Retour de l'équipe : le panneau au milieu de l'écran faisait
#  doublon avec la bulle de Pinpouin et cachait l'action. Quand `bubble` est
#  donné (TutorialCoach le fait), l'invite s'affiche DANS la bulle
#  (MasterBubble.show_prompt) ; le panneau du milieu ne sert plus que si
#  aucune bulle n'est donnée. Le voile léger et le cercle tactile restent.
# =============================================================================

#
#  [TUTO 2.5] GRAND RALENTI, GESTE DESSINÉ, 1 À 3 MOTS (refonte du tuto)
# -----------------------------------------------------------------------------
#  Retour de l'équipe (08/12) : « Le tuto sur mobile est très dur à
#  comprendre ! Des pavés de texte restent quand on veut faire l'action. »
#  Choix validés par l'équipe :
#   - au moment du geste, le jeu passe au GRAND RALENTI (Engine.time_scale =
#     SLOW_SCALE, 20 %) au lieu d'être figé : on voit Pinpouin arriver au
#     bord du tremplin, au-dessus du sol… et on comprend POURQUOI maintenant ;
#   - le jeu repart à pleine vitesse dès que le geste est fait ;
#   - plus de phrase : UN verbe de 1 à 3 mots près de Pinpouin (« Saute ! »,
#     « Bec en l'air », « Accroche »…), et le geste DESSINÉ (GestureArt.gd) :
#     sur téléphone, le vrai bouton bat et un doigt tape dessus (ou reste posé
#     avec un anneau qui se remplit pour « garder ») ; cercle fléché sur le
#     joystick pour tourner ; cible à toucher pour le grappin ; étapes ① ② ③
#     pour les enchaînements du grappin. Au clavier et à la manette : la vraie
#     touche dessinée sous Pinpouin, qui s'enfonce en rythme.
#   - la bulle du maître n'affiche plus l'invite (variable `bubble` gardée,
#     mais plus utilisée) ; le panneau du milieu n'est plus jamais montré.
#  Ce qui reste du GEL (1.55d) : quand Pinpouin est ACCROCHÉ au grappin, des
#  forces non multipliées par delta (traction) s'emballeraient au ralenti
#  comme pendant un gel : dans ce cas seulement, on fige comme avant
#  (time_scale 0 + pingouin arrêté + appui rejoué).
#  Au ralenti, le moment peut PASSER (on n'a pas appuyé, le tremplin est
#  derrière) : TutorialCoach appelle alors miss(), l'invite s'efface sans
#  rien dire (signal `missed`) ; elle reviendra au prochain essai.
# =============================================================================

signal done
signal missed   # [TUTO 2.5] le moment est passé sans le geste (ralenti)

const UNFROZEN_TIMEOUT := 4.0   # s : invite sans gel (option coupée)
const MIN_SHOW_TIME := 0.15     # s réelles avant d'accepter le geste (évite un appui « déjà en route »)
const SLOW_SCALE := 0.2         # [TUTO 2.5] vitesse du jeu pendant le geste (grand ralenti, 20 %)
const SLOW_IN_TIME := 0.18      # [TUTO 2.5] s réelles : on glisse de 1 à SLOW_SCALE (pas de « coup de frein »)
## [TUTO 2.5] Ralenti PROFOND (6 %) pour viser une prise : la prise n'est
## « dans l'axe » qu'un court instant, et à 20 % Pinpouin avait le temps
## d'avancer jusqu'au pied du mur avant l'appui (grappin planté dans la paroi
## sous le bord, vu au bot qui réagit en 0,7 s).
## 6 % ne suffisait pas pour un joueur qui met 1 s à réagir (bot « lent ») :
## 3 %, et on y arrive presque d'un coup (DEEP_IN_TIME), car le temps qui passe
## pendant la glissade fait aussi avancer Pinpouin.
const DEEP_SLOW_SCALE := 0.03
const DEEP_IN_TIME := 0.05
const LINGER_TIME := 1.5        # [TUTO 2.5] s : un mot « après » reste près de Pinpouin
const HOLD_SHOW_MAX := 1.6      # [TUTO 2.5] s : l'anneau « garder » reste après l'appui, tant qu'on garde
const HOLD_GOAL := 1.0          # [TUTO 2.5] s : anneau plein (≈ PUMP long, grappin tenu)

# Bouton tactile (TouchControls._buttons[].id) de chaque action
const TOUCH_BUTTON := {"move_right": "right", "move_left": "left", "jump": "jump", "pump": "pump",
	"hook": "hook", "pull": "hook", "trix": "trix", "rotate_trigo": "rot_l", "rotate_horaire": "rot_r"}

# Sur téléphone, le nom du bouton tactile à toucher (TutorialSign donne une
# phrase pour le grappin, « le doigt sur l'endroit visé », qui se lisait mal
# après « TOUCHE » : vu en capture)
# [TUTO 2.5] ces textes ne sont plus affichés (le geste est dessiné) ; gardés
# pour ne rien casser (les noms restent lisibles par d'autres scripts / outils).
# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°19 (textes plus affichés depuis 2.5, gardés à jour)
#   avant : « const TOUCH_KEY := {"hook": "GRAPPIN", "pull": "GLISSE-LE LOIN"} »
const TOUCH_KEY := {"hook": "GRAPPIN", "pull": "GLISSE LOIN"}
# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°19
#   avant : « const TOUCH_HEAD := {"pull": "GARDE LE DOIGT SUR GRAPPIN ET"} »
const TOUCH_HEAD := {"pull": "DOIGT SUR GRAPPIN,"}
const TOUCH_EXTRA := {"hook": "(ou touche directement l'endroit visé)"}
# [TACTILE 2.2] nouveau schéma : pas de bouton GRAPPIN (toucher l'écran),
# TIRER est le bouton du haut, la vrille se fait en tournant le joystick
const TOUCH_KEY_V3 := {"hook": "L'ENDROIT VISÉ", "pull": "TIRER", "rotate_trigo": "↺", "rotate_horaire": "↻"}
const TOUCH_HEAD_V3 := {"pull": "GARDE LE DOIGT ET TOUCHE", "rotate_trigo": "TOURNE LE JOYSTICK", "rotate_horaire": "TOURNE LE JOYSTICK",
	"move_right": "POUSSE", "move_left": "POUSSE"}

var bubble: MasterBubble = null  # [TUTO 1.55b] bulle où afficher l'invite ([TUTO 2.5] plus utilisée)
var action := ""                # action de l'InputMap attendue
var mode := "press"
var _text := ""                 # [TUTO 2.5] LE verbe (1 à 3 mots) montré près de Pinpouin
var _subtitle := ""             # [CEINTURE 2.26] petite phrase au-dessus du verbe (à quoi sert le geste)
var _active := false
var _frozen := false
var _started_ms := 0
var _released_once := false     # mode "repress" : relâché au moins une fois
var _player_mode := -1          # [1.55d] process_mode du pingouin avant le gel (-1 : pas figé)
var _held_by_code := ""         # [1.55d] action « rejouée », à relâcher avec le vrai bouton
## [1.55d] Cheminée : côté (-1 gauche, 1 droite) vers lequel tourner Pinpouin
## juste avant de rejouer l'appui du grappin (0 : ne rien changer). Le
## grappin lancé sans viser part du côté où il regarde ; pendu immobile sous
## une prise, il ne peut pas se retourner (il regarde du côté où il allait).
## Le tuto le tourne donc vers la prise montrée, au moment de l'appui.
var face_dir := 0

# --- [TUTO 2.5] le geste dessiné -------------------------------------------------
var hold := false               # « garder » : anneau qui se remplit
var step := 0                   # pastille ① ② ③ (0 : aucune)
var target_world = null         # point visé dans le monde (prise, plafond) ou null
var _slowed := false            # grand ralenti en cours (sinon : gel, ou rien)
var _slow_ms := 0               # début du ralenti (pour glisser vers SLOW_SCALE)
var _linger_text := ""          # mot « après » (ex. « Lâche en montée »)
var _linger_ms := -100000
var _hold_after := false        # l'anneau « garder » continue après l'appui
var _hold_ms := 0               # début de l'appui gardé
var _verb_ms := 0               # apparition du verbe (petit « pop »)
var _aim_set := Vector2.ZERO    # aide à la visée en cours (Player.pilot_aim posé par le tuto)
var sustain := false            # le ralenti continue après l'appui, jusqu'au sol (rotation dosée)
## [DOJO 2.21] Invite « texte seul » (règle d'aide du dojo) : le verbe et la
## touche près de Pinpouin, SANS ralenti, sans gel et sans geste dessiné.
## TutorialCoach la demande tant que le joueur n'a pas raté 3 fois l'atelier.
var text_only := false
var no_key := false   # [DOJO 2.23] texte seul SANS la touche dessinée (2e et 3e situation)
var _scale := SLOW_SCALE        # vitesse du ralenti de cette invite (SLOW_SCALE ou DEEP_SLOW_SCALE)
var _sustaining := false        # … et c'est en cours
var _sustain_ms := 0
const SUSTAIN_MAX := 4.0        # s réelles au plus (sécurité)

var _root: Control              # calque agrandi (UiScaler) : le panneau
var _veil: ColorRect            # voile léger : « le jeu est figé » ([TUTO 2.5] et ralenti)
var _panel: PanelContainer      # [TUTO 2.5] plus montré (gardé pour ne rien casser)
var _head: Label                # « APPUIE SUR » / « RELÂCHE » …
var _key: Label                 # LE bouton, en gros
var _sub: Label                 # ce que ça fait
var _ring_layer: CanvasLayer    # cercles autour des boutons tactiles (non agrandi) ; [TUTO 2.5] tout le dessin du geste
var _ring: Control


func _init() -> void:
	layer = 44                               # [TUTO 1.55b] SOUS la bulle (45) : le voile ne l'assombrit pas
	process_mode = Node.PROCESS_MODE_ALWAYS  # suit le menu pause (voir _process)


func _ready() -> void:
	# voile très léger pendant le ralenti / le gel : on « met en scène » le geste
	_veil = ColorRect.new()
	_veil.color = Color(0.02, 0.05, 0.15, 0.2)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE   # ne bloque jamais les doigts
	add_child(_veil)

	# ancien panneau (jamais montré depuis la 2.5, gardé pour ne rien casser)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)
	_head = _label(22, Color(1, 1, 1, 0.85))
	_key = _label(44, Color(1, 0.94, 0.4))
	_sub = _label(21, Color(1, 1, 1))
	for l in [_head, _key, _sub]:
		box.add_child(l)
	_root = UiScaler.apply(self)   # [RESPONSIVE 1.14] plus gros sur téléphone

	# [TUTO 2.5] calque du geste, au-dessus des boutons tactiles, NON agrandi :
	# même repère que TouchControls (les boutons) et que la position de
	# Pinpouin à l'écran (get_global_transform_with_canvas)
	_ring_layer = CanvasLayer.new()
	_ring_layer.layer = 51
	add_child(_ring_layer)
	_ring = Control.new()
	_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	_ring_layer.add_child(_ring)
	Settings.controls_changed.connect(func(_s): _refresh())
	_set_shown(false)


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Montre le geste attendu et passe au ralenti (ou fige si Pinpouin est accroché).
##  p_action : action de l'InputMap ; p_text : [TUTO 2.5] LE verbe (1 à 3 mots) ;
##  p_mode : "press" / "release" / "repress" ; p_freeze : false = ni ralenti ni gel ;
##  extra : [TUTO 2.5] {"hold": bool, "step": int, "target": Vector2 monde ou null}.
func show_prompt(p_action: String, p_text: String, p_mode := "press", p_freeze := true, extra := {}) -> void:
	action = p_action
	mode = p_mode
	_text = p_text
	_subtitle = String(extra.get("sub", ""))   # [CEINTURE 2.26]
	hold = bool(extra.get("hold", false))
	step = int(extra.get("step", 0))
	target_world = extra.get("target", null)
	sustain = bool(extra.get("sustain", false))
	text_only = bool(extra.get("text_only", false))   # [DOJO 2.21]
	no_key = bool(extra.get("no_key", false))          # [DOJO 2.23]
	# [DOJO 2.23] « slow » : texte seul MAIS au ralenti (plan du nouveau tuto :
	# « Lâche ! » à la 1re montée, « Pompe ! » à la 1re descente de bosse)
	if text_only and not bool(extra.get("slow", false)):
		p_freeze = false   # ni gel ni ralenti
		sustain = false
	_scale = DEEP_SLOW_SCALE if bool(extra.get("deep", false)) else SLOW_SCALE
	if extra.has("scale"):
		_scale = float(extra.scale)   # [TUTO 2.5] ralenti choisi par le moment (TutorialCoach)
	_sustaining = false
	_active = true
	_hold_after = false
	_released_once = not Input.is_action_pressed(action)
	_started_ms = Time.get_ticks_msec()
	_verb_ms = _started_ms
	_linger_ms = -100000   # [TUTO 2.5] le nouveau verbe remplace le petit mot d'avant
	_frozen = false
	_slowed = false
	if p_freeze and Settings.tutorial_pause and not NetSession.in_race:
		var p = get_tree().get_first_node_in_group("player")
		if p != null and p.chain.hooked:
			_freeze_now(p)   # [1.55d] accroché : vrai gel (forces non multipliées par delta)
		else:
			# [TUTO 2.5] grand ralenti : on glisse vers SLOW_SCALE dans _process
			_slowed = true
			_slow_ms = _started_ms
			if face_dir != 0 and p != null:
				p.facing = face_dir   # (au ralenti, Pinpouin lit l'appui lui-même : on le tourne tout de suite)
				face_dir = 0
	_refresh()
	_set_shown(true)
	Sfx.play("maitre_clin", 0.0)   # [SONS DE LÉO 1.94 bis] +6 dB, comme dans RaceHud


## [1.55d] Gel complet : le temps s'arrête et le pingouin ne « tourne » plus.
func _freeze_now(p) -> void:
	_frozen = true
	_slowed = false
	Engine.time_scale = 0.0
	if p != null and _player_mode < 0:
		_player_mode = p.process_mode
		p.process_mode = Node.PROCESS_MODE_DISABLED


## Annule l'invite (changement d'atelier, réussite, saut d'atelier…).
func cancel() -> void:
	# [TUTO 2.5] l'anneau « garder » et le petit mot « après » s'effacent aussi
	# (réussite : l'éclat de la technique prend la place)
	_hold_after = false
	_linger_ms = -100000
	if _sustaining:
		_sustaining = false
		Engine.time_scale = 1.0
	if not _active:
		return
	_active = false
	_release_aim_now()   # [TUTO 2.5]
	_unfreeze()
	_set_shown(false)


## [TUTO 2.5] Le moment est passé sans le geste (appelé par TutorialCoach).
func miss() -> void:
	if not _active:
		return
	cancel()
	emit_signal("missed")


func is_active() -> bool:
	return _active


## [TUTO 2.5] Le jeu est-il complètement figé (Pinpouin accroché) ? Au ralenti,
## le jeu continue (TutorialCoach continue alors de surveiller l'atelier).
func is_frozen() -> bool:
	return _active and _frozen


## [TUTO 2.5] Un mot court qui reste un instant près de Pinpouin (ex. « Lâche en
## montée » après « Pompe ! »), à pleine vitesse, sans rien attendre.
func linger(text: String) -> void:
	_linger_text = TutorialSign.resolve_text(text)
	_linger_ms = Time.get_ticks_msec()
	_ring.visible = true


func _unfreeze() -> void:
	if _frozen or _slowed:
		_frozen = false
		_slowed = false
		Engine.time_scale = 1.0
	_wake_player()


func _wake_player() -> void:
	if _player_mode >= 0:
		var p = get_tree().get_first_node_in_group("player") if is_inside_tree() else null
		if p != null:
			p.process_mode = _player_mode
		_player_mode = -1


func _input(event: InputEvent) -> void:
	if _held_by_code != "" and event.is_action_released(_held_by_code):
		Input.action_release(_held_by_code)
		_held_by_code = ""


func _exit_tree() -> void:
	# quoi qu'il arrive (changement de scène, menu), le temps repart à 1
	if _frozen or _slowed or _sustaining:
		Engine.time_scale = 1.0
		_frozen = false
		_slowed = false
	_wake_player()


func _set_shown(on: bool) -> void:
	_veil.visible = on and (_frozen or _slowed)
	_panel.visible = false   # [TUTO 2.5] plus de panneau (le geste est dessiné)
	_ring.visible = on or _hold_after or _linger_left() > 0.0


## (texte des anciens labels, gardé à jour pour les outils de capture)
func _refresh() -> void:
	if _head == null:
		return
	_head.text = _text
	_key.text = TutorialSign.resolve_text("{%s}" % action) if action != "" else ""
	_sub.text = ""


func _linger_left() -> float:
	return LINGER_TIME - (Time.get_ticks_msec() - _linger_ms) / 1000.0


func _process(_delta: float) -> void:
	if get_tree().paused:
		return
	_ring.visible = _active or _hold_after or _sustaining or _linger_left() > 0.0
	_veil.visible = (_active and (_frozen or _slowed)) or _sustaining
	if _ring.visible:
		_ring.queue_redraw()
	if _hold_after and (not Input.is_action_pressed(action) or (Time.get_ticks_msec() - _hold_ms) / 1000.0 > HOLD_SHOW_MAX):
		_hold_after = false
	if _sustaining:
		var ps = get_tree().get_first_node_in_group("player")
		var over: bool = ps == null or ps.is_on_ground or ps.chain.hooked \
				or (Time.get_ticks_msec() - _sustain_ms) / 1000.0 > SUSTAIN_MAX
		if over:
			_sustaining = false
			Engine.time_scale = 1.0
		else:
			Engine.time_scale = _scale
	if not _active:
		return
	var t := (Time.get_ticks_msec() - _started_ms) / 1000.0
	# [TUTO 2.5] ralenti : glisse en douceur de 1 à SLOW_SCALE ; si Pinpouin se
	# retrouve accroché pendant le ralenti, on fige (forces non multipliées par delta)
	if _slowed:
		var p = get_tree().get_first_node_in_group("player")
		if p != null and p.chain.hooked and action != "hook":
			_freeze_now(p)
		else:
			var glide: float = DEEP_IN_TIME if _scale <= DEEP_SLOW_SCALE else SLOW_IN_TIME
			var k := clampf((Time.get_ticks_msec() - _slow_ms) / 1000.0 / glide, 0.0, 1.0)
			Engine.time_scale = lerpf(1.0, _scale, ease(k, 0.5))
	# [TUTO 2.5] AIDE À LA VISÉE du grappin (tuto seulement) : au ralenti,
	# Pinpouin continue d'avancer entre l'apparition de l'invite (prise pile
	# dans l'axe) et l'appui ; à la manette / au clavier, le grappin part à
	# 45° et ratait la prise (vu au bot, balancier). Tant que l'invite
	# « Accroche » est là, on vise donc LA prise montrée (Player.pilot_aim,
	# comme le pilote automatique du mode enfant), recalculé à chaque image.
	if action == "hook" and mode != "release" and target_world != null:
		_assist_aim(target_world)
	if t < MIN_SHOW_TIME:
		if not Input.is_action_pressed(action):
			_released_once = true
		return
	var ok := false
	var pressed := Input.is_action_pressed(action)
	match mode:
		"release":
			ok = not pressed
		"repress":
			if not pressed:
				_released_once = true
			ok = _released_once and pressed
		_:
			ok = Input.is_action_just_pressed(action) or (pressed and _released_once)
			if not pressed:
				_released_once = true
	if not ok and not _frozen and not _slowed and t >= UNFROZEN_TIMEOUT:
		cancel()   # option coupée : l'invite ne reste pas indéfiniment
		return
	if ok:
		_active = false
		var was_frozen := _frozen
		# [TUTO 2.5] rotation avant le sol (TAIL, BEAK, chute, vrille) : le
		# ralenti CONTINUE jusqu'à l'atterrissage, on dose au ralenti
		var keep_slow := sustain and _slowed
		_unfreeze()
		if keep_slow:
			_sustaining = true
			_sustain_ms = Time.get_ticks_msec()
			Engine.time_scale = _scale
		if face_dir != 0:
			var pl = get_tree().get_first_node_in_group("player")
			if pl != null:
				pl.facing = face_dir
			face_dir = 0
		# [1.55d] gel : on « rejoue » l'appui pour que Pinpouin (qui était
		# arrêté) le voie. Au ralenti, il l'a déjà vu lui-même.
		if was_frozen and mode != "release":
			Input.action_release(action)
			Input.action_press(action)
			if Settings.controls != Settings.TOUCH:
				_held_by_code = action
		# [TUTO 2.5] aide à la visée : on la garde encore un instant (le
		# grappin part à l'image où Pinpouin lit l'appui), puis visée normale
		if _aim_set != Vector2.ZERO:
			_release_aim_later()
		# [TUTO 2.5] « garder » : l'anneau continue de se remplir tant qu'on garde
		if hold and mode != "release":
			_hold_after = true
			_hold_ms = Time.get_ticks_msec()
		_set_shown(false)
		emit_signal("done")


## [TUTO 2.5] Vise `target` pour le prochain lancer du grappin.
func _assist_aim(target: Vector2) -> void:
	var p = get_tree().get_first_node_in_group("player")
	if p == null or not "pilot_aim" in p:
		return
	if p.pilot_aim != Vector2.ZERO and p.pilot_aim != _aim_set:
		return   # (le pilote automatique du mode enfant vise déjà : on ne s'en mêle pas)
	_aim_set = (target - p.global_position).normalized()
	p.pilot_aim = _aim_set


## [TUTO 2.5] Rend la visée normale 0,4 s plus tard (le grappin est parti).
func _release_aim_later() -> void:
	var dir := _aim_set
	_aim_set = Vector2.ZERO
	get_tree().create_timer(0.4, true, false, true).timeout.connect(func():
		var p = get_tree().get_first_node_in_group("player") if is_inside_tree() else null
		if p != null and p.pilot_aim == dir:
			p.pilot_aim = Vector2.ZERO)


## [TUTO 2.5] Visée rendue tout de suite (invite annulée ou ratée).
func _release_aim_now() -> void:
	if _aim_set == Vector2.ZERO:
		return
	var p = get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	if p != null and p.pilot_aim == _aim_set:
		p.pilot_aim = Vector2.ZERO
	_aim_set = Vector2.ZERO


## [TUTO 2.5] Dessin : le geste (GestureArt), le verbe près de Pinpouin, le mot « après ».
func _draw_ring() -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var s: float = Settings.hud_scale()
	var anchor: Vector2 = player.get_global_transform_with_canvas().origin
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var now := Time.get_ticks_msec()
	var t := (now - _started_ms) / 1000.0
	var g := {"action": action, "mode": mode, "hold": hold, "step": step, "anchor": anchor,
		"facing": player.facing, "ui": s}
	if target_world != null:
		g["target"] = player.get_viewport().get_canvas_transform() * target_world
	if _active:
		if not text_only:   # [DOJO 2.21] texte seul : pas de geste dessiné
			GestureArt.draw(_ring, g, t)
		else:
			# [DOJO 2.22] demande de l'équipe (18/12) : « montre aussi la touche
			# pour le saut et le pump quand on lui demande de le faire ». Texte
			# seul = le verbe + LA TOUCHE DESSINÉE (la vraie touche au clavier /
			# à la manette, le bouton entouré qui bat au doigt), toujours sans
			# ralenti, sans doigt ni geste (ceux-là viennent après 3 ratés).
			g["plain"] = true
			if not no_key:   # [DOJO 2.23] « nokey » : le verbe seul
				GestureArt.draw(_ring, g, t)
		# LE verbe, au-dessus de Pinpouin (petit « pop » à l'apparition)
		var k := clampf((now - _verb_ms) / 220.0, 0.0, 1.0)
		var pop := 0.6 + 0.4 * ease(k, 0.35) + 0.08 * sin(k * PI)
		# au-dessus de Pinpouin, ou dessous s'il est tout en haut de l'écran (repère)
		var vy: float = anchor.y - 120.0 * s if anchor.y - 120.0 * s > 130.0 * s else anchor.y + 70.0 * s
		if Settings.controls != Settings.TOUCH:
			vy = maxf(anchor.y - 120.0 * s, 125.0 * s)   # (dessous : la touche dessinée)
		var at := Vector2(clampf(anchor.x, 160.0 * s, vs.x - 160.0 * s), vy)
		at.y += sin(t * 5.0) * 3.0 * s
		GestureArt.word(_ring, TutorialSign.resolve_text(_text), at, int(42 * s), GestureArt.GOLD, pop, int(12 * s))
		# [CEINTURE 2.26] sous-titre blanc, plus petit, AU-DESSUS du verbe
		# (dessous : la touche dessinée). Ex. « Pompe en bas = plus d'élan ».
		if _subtitle != "":
			GestureArt.word(_ring, TutorialSign.resolve_text(_subtitle), at - Vector2(0, 52.0 * s), int(26 * s), Color(1, 1, 1, 0.95), pop, int(9 * s))
		# [DOJO 2.22] (2.21 : la touche écrite en petit sous le verbe ; elle est
		# maintenant dessinée par GestureArt, voir plus haut)
	elif _hold_after and not text_only:   # [DOJO 2.21]
		g["fill"] = clampf((now - _hold_ms) / 1000.0 / HOLD_GOAL, 0.0, 1.0)
		GestureArt.draw(_ring, g, t)
	elif _sustaining:
		# [TUTO 2.5] ralenti jusqu'au sol : le geste reste dessiné, un peu effacé
		g["alpha"] = 0.55
		GestureArt.draw(_ring, g, t)
	var left := _linger_left()
	if left > 0.0 and _linger_text != "":
		var a := clampf(left / 0.4, 0.0, 1.0)
		var at2 := Vector2(clampf(anchor.x, 160.0 * s, vs.x - 160.0 * s), maxf(anchor.y - 110.0 * s, 70.0 * s))
		at2.y -= (LINGER_TIME - left) * 14.0 * s
		GestureArt.word(_ring, _linger_text, at2, int(32 * s), Color(1, 1, 1, a), 1.0, int(10 * s))
