extends Node
class_name HalfPipeDojo
# =============================================================================
#  [DOJO 2.28] CEINTURES JAUNE et ORANGE : le Maître dans un half-pipe
# -----------------------------------------------------------------------------
#  Plan « 10-epreuve-blanche-jaune-orange » validé par l'équipe (19/12) :
#  « fais la ceinture jaune et orange avec le half-pipe sans les deux rochers
#  habituels, pour se concentrer uniquement sur les figures, avec un half-pipe
#  plus grand ». Taille choisie : rayon 768 px, fond plat 768 px (mesuré au
#  bot : 2,8 s de vol au lieu de 2,3 s dans le half-pipe actuel ; un combo ×3
#  demande environ 2,6 s en l'air).
#
#  Ce nœud est posé dans LevelDojoHalfPipe.tscn. La ceinture jouée est dans la
#  variable statique `belt`, réglée par l'écran du dojo AVANT de charger la
#  scène (comme BateauGenerator.dojo_belt pour la blanche).
#
#  Même principe que les autres ceintures (TutorialCoach) :
#    - des ATELIERS, l'un après l'autre, avec le Maître : au bon moment du saut,
#      le verbe (1 à 3 mots) et la touche dessinée (ActionPrompt), au grand
#      ralenti pour les ateliers « nouveau geste », en texte seul ensuite ;
#    - puis une ÉPREUVE sans aide :
#        jaune  : 3 vrilles ;
#        orange : 3 combos ×3.
#    - réussie : la ceinture est obtenue (écran du dojo : « ✔ obtenue ») et son
#      bandeau va sur Pinpouin (HeadBand.gd). Le half-pipe reste libre ensuite.
#  [DOJO 2.28 bis] retour de l'équipe (19/12) : « laisse le joueur faire autant
#  de figures qu'il veut (pas de temps imparti, même pour les figures demandées,
#  et pas de respawn à part si le joueur tombe). Il passera l'arrivée, avec le
#  halo jaune habituel, s'il veut quitter la zone. Plateforme plate du
#  half-pipe plus grande, l'arrivée sur le bord (pas totalement) pour éviter
#  que le joueur sorte sans le vouloir. »
#    - plus de chrono dans l'épreuve (avant : 60 s / 90 s, puis tout recommençait) ;
#    - decks de 1 280 px au lieu de 512 (LevelDojoHalfPipe.tscn) ;
#    - ARRIVÉE (l'arche FinishGate et son faisceau jaune) sur le deck de droite,
#      aux 62 % du deck en partant du half-pipe : la franchir = quitter le
#      niveau (retour à l'écran du dojo).
#  [DOJO 2.30] retour de l'équipe : « ne montre le halo jaune que si le joueur a
#  réussi l'épreuve ; il ne peut pas sortir par l'arrivée s'il n'a pas fini,
#  juste par le menu ». L'arche est posée cachée et ne s'ouvre (visible,
#  franchissable) qu'une fois la ceinture obtenue (_win) ; avant, seul le menu
#  pause permet de partir.
#  Les réussites se lisent dans le juge des figures (TrickScore.last_bank_items,
#  au moment où les points sont encaissés, donc à l'atterrissage).
# =============================================================================

## Ceinture jouée : "jaune" ou "orange" (réglée par l'écran du dojo).
static var belt := "jaune"

## Ateliers de chaque ceinture, dans l'ordre.
##   key    : ce qu'il faut réussir (voir _on_banked) ;
##   title  : nom affiché dans le repère du haut et dans l'éclat de réussite ;
##   need   : nombre de réussites ;
##   help   : "full" = ralenti + geste dessiné ; "text" = le verbe et la touche,
##            à pleine vitesse (après HELP_AFTER_FAILS ratés : "full") ;
##   prompts: invites, dans l'ordre, à chaque saut :
##            when : "rise" (on vient de décoller, on monte encore),
##                   "in_trick" (pendant une figure),
##                   "after_trick" (figure finie, encore en l'air) ;
##            action / text : l'action de l'InputMap et le verbe ;
##            sustain : le ralenti continue jusqu'au sol (rotation dosée).
# [TEXTES 2.31] Réécriture des textes du tuto et du dojo (demande de l'équipe,
# 19/12 : « retravaille les textes des tuto comme un vrai pro », « Pompe ne doit
# pas être dit, juste Pump ; s'il y a des mots anglais, on les utilise pour une
# figure ou le Pump »). Règles suivies (charte d'écriture du 18/12) : phrases
# courtes et simples, tutoiement, consignes à l'impératif, l'aide dit QUOI
# FAIRE (pas ce qui a raté), « ! » seulement pour un moment court, espace fine
# insécable avant ! ? : ; (typographie française). Le seul anglais restant :
# PUMP et les noms de figures (FEET RIDE, BACK FOOT, BEAK, COMBO…) ; « GO ! »
# devient « À toi ! », « C'est parti ! » ou « Partez ! ». Le relâchement du
# PUMP se dit « Relâche ! » ; « Lâche ! » reste pour le grappin.
# Ce qui a changé dans ce fichier (avant → après) :
#   « "Pompe" + NNBSP + "!" »
#     → « "Pump" + NNBSP + "!" »
#   « "text": "Tourne !" »
#     → « "text": "Vrille !" »
#   « {"when": "after_trick", "action": "trix", "text": "Encore !"} »
#     → « {"when": "after_trick", "action": "trix", "text": "Encore une !"} »
#   « stage.big("GO" + NNBSP + "!", String(TRIALS[belt].text) + ", sans aide" »
#     → « stage.big("À toi" + NNBSP + "!", String(TRIALS[belt].text) + ", sans aide" »
#   « "Ton bandeau change de couleur." »
#     → « "Le Maître s'incline." »
const STEPS := {
	"jaune": [
		{"key": "figure", "title": "FIGURE", "need": 1, "help": "full",
			"prompts": [{"when": "rise", "action": "trix", "text": "Figure !"}]},
		{"key": "figure", "title": "3 FIGURES", "need": 3, "help": "text",
			"prompts": [{"when": "rise", "action": "trix", "text": "Figure !"}]},
		{"key": "spin", "title": "VRILLE", "need": 1, "help": "full",
			"prompts": [{"when": "rise", "action": "rotate_horaire", "text": "Vrille !", "sustain": true}]},
	],
	"orange": [
		{"key": "combo2", "title": "FIGURE + VRILLE", "need": 1, "help": "full",
			"prompts": [{"when": "rise", "action": "trix", "text": "Figure !"},
				{"when": "in_trick", "action": "rotate_horaire", "text": "Vrille !", "sustain": true}]},
		{"key": "combo3", "title": "COMBO ×3", "need": 1, "help": "text",
			"prompts": [{"when": "rise", "action": "trix", "text": "Figure !"},
				{"when": "in_trick", "action": "rotate_horaire", "text": "Vrille !"},
				{"when": "after_trick", "action": "trix", "text": "Encore une !"}]},
		{"key": "both", "title": "DES DEUX CÔTÉS", "need": 2, "help": "text",
			"prompts": [{"when": "rise", "action": "trix", "text": "Combo !"}]},
	],
}

## Épreuve de chaque ceinture : quoi compter, combien, en combien de secondes.
## [DOJO 2.28 bis] plus de temps imparti (« time » retiré : 60 s / 90 s en 2.28).
const TRIALS := {
	"jaune": {"what": "spin", "need": 3, "goal": "VRILLES", "text": "3 vrilles"},
	"orange": {"what": "combo3", "need": 3, "goal": "COMBOS ×3", "text": "3 combos ×3"},
}
const FINISH_GATE_RES := preload("res://src/levels/FinishGate.tscn")
const GATE_DECK_FRAC := 0.62    ## [DOJO 2.28 bis] l'arrivée aux 62 % du deck de droite (depuis le half-pipe)
const EXIT_SCENE := "res://src/screens/LevelSelectionScreen.tscn"

const HELP_AFTER_FAILS := 3     ## ratés dans un atelier « texte seul » avant le ralenti + geste dessiné
const RISE_MIN_AIR := 0.08      ## s en l'air avant l'invite « rise » (le décollage est bien fini)
const RISE_MAX_VY := -100.0     ## px/s : il faut encore MONTER (vitesse vers le haut) pour l'invite « rise »
const NEXT_STEP_DELAY := 1.2    ## s entre la réussite d'un atelier et le suivant (l'éclat se lit)
const WELCOME_TIME := 2.4       ## s du grand titre de la ceinture au départ
const NNBSP := "\u202f"         ## espace fine insécable (typographie française, charte 2.20)

var bubble: MasterBubble
var counter: SuccessCounter
var prompt: ActionPrompt
var stage: TutoStage

var _player = null
var _trick = null               # TrickScore du niveau (juge des figures)
var _steps: Array = []          # ateliers de la ceinture jouée
var _index := -1                # atelier en cours (-1 : accueil ; _steps.size() : épreuve)
var _count := 0                 # réussites dans l'atelier en cours
var _fails := 0                 # ratés dans l'atelier en cours
var _prompt_i := 0              # prochaine invite de ce saut
var _air_t := 0.0               # s depuis que Pinpouin a quitté le sol
var _next_t := -1.0             # compte à rebours avant l'atelier suivant
var _welcome_t := 0.0
var _pump_hint := false         # « Pump ! » déjà montré au départ ([TEXTES 2.31] avant : « Pompe ! »)
var _trial_on := false
var _trial_count := 0
var _belt_done := false         # ceinture obtenue (le half-pipe est libre ensuite)
var _gate = null                # [DOJO 2.28 bis] l'arche d'arrivée (sortie du niveau)
var _gate_x := INF              # x de la ligne d'arrivée
var _gate_y := 0.0              # y du deck sous l'arche
var _leaving := false
var _prev_x := 0.0
var _master_clone: MasterClone = null   ## [MAÎTRE 2.38] le Maître dans le half-pipe derrière
var _master_tried := false


func _ready() -> void:
	add_to_group("dojo_half_pipe")   # (bots hors projet)
	if NetSession.in_race:
		queue_free()   # [MULTI] jamais en course réseau
		return
	if not STEPS.has(belt):
		belt = "jaune"
	_steps = STEPS[belt]
	bubble = MasterBubble.new()
	add_child(bubble)
	bubble.set_minimal(true)          # le Maître ne parle pas (portrait seul), comme dans le tuto
	bubble.set_skip_visible(false)
	counter = SuccessCounter.new()
	add_child(counter)
	prompt = ActionPrompt.new()
	add_child(prompt)
	prompt.done.connect(_on_prompt_done)
	stage = TutoStage.new()
	add_child(stage)


# -----------------------------------------------------------------------------
#  Boucle principale
# -----------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
		counter.player = _player
		_player.landed.connect(_on_landed)
	# [MAÎTRE 2.38] le Maître refait l'atelier en cours, en boucle, dans le
	# half-pipe derrière (MasterClone, mode "loop"), jamais pendant l'épreuve
	if not _master_tried:
		_master_tried = true
		_master_clone = MasterClone.create(self, _player, belt, "loop")
	if _master_clone != null:
		_master_clone.show_key(str(_index) if _index >= 0 and _index < _steps.size() and not _trial_on else "")
	if _trick == null and RaceManager.trick_score != null and is_instance_valid(RaceManager.trick_score):
		_trick = RaceManager.trick_score
		_trick.points_banked.connect(_on_banked)
		_trick.points_lost.connect(_on_lost)
	# le compteur (sous Pinpouin) s'efface pendant une invite : la touche
	# dessinée se pose au même endroit (vu en capture : « VR[E]LLE »)
	counter.modulate.a = 0.0 if prompt.is_active() else 1.0
	if _gate == null:
		_add_exit_gate()
	_check_exit()
	if prompt.is_frozen():
		return
	_air_t = 0.0 if _player.is_on_ground else _air_t + delta
	# accueil : le grand titre de la ceinture, puis « Avance »
	if _index < 0:
		_welcome_t += delta
		if _welcome_t >= 0.3 and not has_meta("welcomed"):
			set_meta("welcomed", true)
			var title: String = "CEINTURE " + belt.to_upper()
			stage.big(title, Menu21.dojo_belt_skill(belt), WELCOME_TIME, Color(1.0, 0.85, 0.3) if belt == "jaune" else Color(1.0, 0.6, 0.25))
		if _welcome_t >= WELCOME_TIME:
			_enter(0)
		return
	if _belt_done:
		return
	# « Pompe ! » une fois au départ, dans la première descente (texte seul)
	# ([DOJO 2.28 bis] seulement dans une vraie pente : Pinpouin penché de plus
	# de 20°, pas en retombant sur le deck au départ)
	if not _pump_hint and _player.is_on_ground and _player._velocity.y > 150.0 and absf(_player.rotation) > 0.35:
		_pump_hint = true
		prompt.show_prompt("pump", "Pump" + NNBSP + "!", "press", false, {"text_only": true})
	# atelier suivant après une réussite (laisser lire l'éclat)
	if _next_t > 0.0:
		_next_t -= delta
		if _next_t <= 0.0:
			_enter(_index + 1)
		return
	if _trial_on:
		return   # [DOJO 2.28 bis] épreuve sans chrono : tout se passe dans _on_banked
	_update_prompts()


# -----------------------------------------------------------------------------
#  Ateliers
# -----------------------------------------------------------------------------
func _enter(i: int) -> void:
	prompt.cancel()
	_index = i
	_count = 0
	_fails = 0
	_prompt_i = 0
	if i >= _steps.size():
		_start_trial()
		return
	var s: Dictionary = _steps[i]
	stage.set_tracker(i, _steps.size() + 1, String(s.title), _done_list(i))
	counter.set_goal(String(s.title), int(s.need))
	print("[DOJO HP] atelier ", i + 1, " : ", s.title)


## Ateliers déjà réussis (pastilles du repère du haut).
func _done_list(i: int) -> Array:
	var out := []
	for k in _steps.size() + 1:
		out.append(k < i)
	return out


func _success() -> void:
	_count += 1
	counter.set_count(_count)
	var s: Dictionary = _steps[_index]
	if _count >= int(s.need):
		prompt.cancel()
		stage.burst(String(s.title), _player)
		_next_t = NEXT_STEP_DELAY
		print("[DOJO HP] atelier réussi : ", s.title)


func _fail(reason: String) -> void:
	if _index < 0 or _index >= _steps.size() or _next_t > 0.0:
		return
	_fails += 1
	# « both » (un combo sur chaque mur, de suite) : un raté remet la série à zéro
	if String(_steps[_index].key) == "both":
		_count = 0
		counter.set_count(0)
	var word := "Plus tôt" + NNBSP + "!" if reason == "trick" else "Encore" + NNBSP + "!"
	counter.flash(word, Color(1.0, 0.6, 0.3))
	print("[DOJO HP] raté (", reason, ") n°", _fails)


## Aide complète (ralenti + geste dessiné) dans cet atelier ?
func _full_help() -> bool:
	var s: Dictionary = _steps[_index]
	return String(s.help) == "full" or _fails >= HELP_AFTER_FAILS


## Invites du saut en cours (une seule à la fois ; elles recommencent au saut suivant).
func _update_prompts() -> void:
	if _index < 0 or _index >= _steps.size() or _player._respawning:
		return
	var list: Array = _steps[_index].prompts
	if _prompt_i >= list.size() or prompt.is_active():
		return
	var p: Dictionary = list[_prompt_i]
	if not _moment(String(p.when)):
		return
	if not GestureArt.doable(String(p.action)):   # (ex. tourner en mode enfant tactile)
		_prompt_i += 1
		return
	var full := _full_help()
	var extra := {"text_only": not full, "sustain": bool(p.get("sustain", false)) and full}
	prompt.show_prompt(String(p.action), String(p.text).replace(" !", NNBSP + "!"), "press", full, extra)


## Le moment d'une invite est-il venu ?
func _moment(when: String) -> bool:
	if _player.is_on_ground or _player.chain.hooked:
		return false
	var st: String = String(_player._states.current.name)
	match when:
		"rise":
			return _air_t >= RISE_MIN_AIR and _player._velocity.y < RISE_MAX_VY and st != "TrixState"
		"in_trick":
			return st == "TrixState"
		"after_trick":
			return st != "TrixState" and _trick != null and not _trick._pending.is_empty()
	return false


func _on_prompt_done() -> void:
	_prompt_i += 1


## Atterrissage : les invites recommencent au prochain saut ; une chute est un raté.
func _on_landed(style: String) -> void:
	if prompt.is_active():
		prompt.miss()
	_prompt_i = 0
	if style == "crash":
		_fail("crash")


## Figure pas finie avant le sol (« Raté ! ») : un raté (« Plus tôt ! »).
func _on_lost(label: String) -> void:
	if label == "Raté !":
		_fail("trick")


# -----------------------------------------------------------------------------
#  Ce que vaut un saut encaissé
# -----------------------------------------------------------------------------
## Une figure (pas un atterrissage ni un équilibre) ?
static func is_figure(item: String) -> bool:
	if item in ["Vrille", "Tail", "Nose"]:
		return false
	for pre in ["Manual", "Nose manual", "Beak", "Back Foot", "Front Foot"]:
		if item.begins_with(pre):
			return false
	return true


## Éléments du combo d'un saut (figures et vrilles).
static func combo_size(items: Array) -> int:
	var n := 0
	for it in items:
		if String(it) == "Vrille" or is_figure(String(it)):
			n += 1
	return n


static func spins(items: Array) -> int:
	return items.count("Vrille")


func _on_banked(_points: int, _total: int, _label: String) -> void:
	if _belt_done or _index < 0 or _next_t > 0.0:
		return
	var items: Array = _trick.last_bank_items
	if _trial_on:
		var add := 0
		match String(TRIALS[belt].what):
			"spin":
				add = spins(items)
			"combo3":
				add = 1 if combo_size(items) >= 3 else 0
		if add > 0:
			_trial_count = mini(_trial_count + add, int(TRIALS[belt].need))
			counter.set_count(_trial_count)
			stage.burst("%d / %d" % [_trial_count, int(TRIALS[belt].need)], _player)
			if _trial_count >= int(TRIALS[belt].need):
				_win()
		return
	if _index >= _steps.size():
		return
	var has_fig := false
	for it in items:
		if is_figure(String(it)):
			has_fig = true
	match String(_steps[_index].key):
		"figure":
			if has_fig:
				_success()
		"spin":
			if spins(items) > 0:
				_success()
		"combo2":
			if has_fig and spins(items) > 0:
				_success()
		"combo3":
			if combo_size(items) >= 3:
				_success()
		"both":
			# un combo (2 éléments ou plus) à chaque saut, deux sauts de suite
			if combo_size(items) >= 2:
				_success()
			else:
				_fail("plain")


# -----------------------------------------------------------------------------
#  Épreuve (sans aide, chronométrée)
# -----------------------------------------------------------------------------
func _start_trial() -> void:
	_trial_on = true
	_trial_count = 0
	counter.set_goal(String(TRIALS[belt].goal), int(TRIALS[belt].need))
	stage.set_tracker(_steps.size(), _steps.size() + 1, "ÉPREUVE", _done_list(_steps.size()))
	bubble.cheer()
	stage.big("À toi" + NNBSP + "!", String(TRIALS[belt].text) + ", sans aide", 1.6, TutoStage.GREEN)
	print("[DOJO HP] épreuve : ", TRIALS[belt].text)


# -----------------------------------------------------------------------------
#  [DOJO 2.28 bis] Arrivée = sortie du niveau
# -----------------------------------------------------------------------------
## Pose l'arche d'arrivée (FinishGate : arche d'origine + faisceau jaune +
## « ARRIVÉE ») sur le deck de droite. Elle ne sert que de repère : on la
## retire du groupe « finish_gate » (sinon RaceManager ferait de ce niveau une
## course chronométrée) et on neutralise son arrivée à elle (_finished) ; la
## sortie est gérée ici (_check_exit).
func _add_exit_gate() -> void:
	var hp = get_tree().get_first_node_in_group("half_pipe")
	if hp == null:
		_gate = false   # (pas de half-pipe : pas d'arrivée)
		return
	var right_deck_x: float = hp.deck_length + 2.0 * hp.height + hp.flat_bottom_length
	var deck_y: float = -hp.height - hp.deck_length_start
	var pos := Vector2(right_deck_x + GATE_DECK_FRAC * hp.deck_length, deck_y - 7.0 * 64.0 / 8.0)
	var gate = FINISH_GATE_RES.instantiate()
	gate.position = pos
	hp.add_child(gate)
	gate.remove_from_group("finish_gate")
	gate.set("_finished", true)
	gate.visible = _belt_done   # [DOJO 2.30] cachée tant que l'épreuve n'est pas réussie
	_gate = gate
	_gate_x = hp.global_position.x + pos.x
	_gate_y = hp.global_position.y + deck_y
	_prev_x = _player.global_position.x


## Pinpouin franchit la ligne de l'arche (de gauche à droite, au-dessus du
## deck ou en l'air au-dessus) : on quitte le niveau, retour à l'écran du dojo.
func _check_exit() -> void:
	if _leaving or _gate_x == INF:
		return
	var x: float = _player.global_position.x
	if not _belt_done:
		_prev_x = x   # [DOJO 2.30] arrivée fermée avant la ceinture : on passe dessous sans rien
		return
	var crossed: bool = _prev_x < _gate_x and x >= _gate_x and _player.global_position.y < _gate_y + 200.0
	_prev_x = x
	if not crossed:
		return
	_leaving = true
	prompt.cancel()
	Menu21.solo_page = "dojo"   # on retrouve l'écran du dojo
	stage.big("À bientôt" + NNBSP + "!", "", 1.2, TutoStage.GREEN)
	print("[DOJO HP] arrivée franchie : sortie du niveau")
	await get_tree().create_timer(1.2, true, false, true).timeout
	if is_inside_tree():
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file(EXIT_SCENE)


## Épreuve réussie : la ceinture est obtenue (même enregistrement que la blanche).
func _win() -> void:
	_trial_on = false
	_belt_done = true
	prompt.cancel()
	var cfg := ConfigFile.new()
	cfg.load(RaceManager.CONFIG_PATH)
	cfg.set_value(Menu21.DOJO_SECTION, belt, true)
	cfg.set_value(Menu21.DOJO_SECTION, "bandeau", belt)
	cfg.save(RaceManager.CONFIG_PATH)
	counter.set_goal("", 0)
	stage.hide_tracker()
	stage.big("Ceinture %s" % belt + NNBSP + "!", "Le Maître s'incline.", 2.6, TutoStage.GREEN)
	# [DOJO 2.30] l'arrivée apparaît (halo jaune) : on peut sortir par là
	if _gate is Node2D and is_instance_valid(_gate):
		_gate.visible = true
	HeadBand.refresh_all(get_tree())
	print("[DOJO] ceinture obtenue : ", belt)
