extends Node
class_name TutorialCoach
# =============================================================================
#  TutorialCoach.gd — [TUTO 1.41] le tuto par ATELIERS, mené par le maître
# -----------------------------------------------------------------------------
#  Demande de l'équipe (21/11) : « rajoute les nouveautés au tuto, fais-le
#  plus long, et fais refaire l'action en boucle jusqu'à ce qu'on la
#  réussisse ». Choix validés :
#   - 3 réussites pour les gestes de base, 1 ou 2 pour les gestes durs ;
#   - un bouton « Passer » après 5 échecs dans le même atelier ;
#   - les consignes données par le maître ninja, en bulles (MasterBubble) ;
#   - pour finir, une petite course chronométrée avec médaille.
#
#  Déroulé : la piste du tuto (BateauGenerator) est découpée en ATELIERS
#  posés les uns après les autres. Chaque atelier = un tronçon [x0, x1] de la
#  piste, un geste à réussir `need` fois, une consigne, des indices.
#   1. En entrant (x0) : le maître donne la consigne (jeu en pause le temps de
#      lire, si l'option des Options est active) ; le compteur « ○ ○ ○ »
#      apparaît au-dessus de Pinpouin (SuccessCounter).
#   2. Chaque réussite remplit un rond. Atelier réussi : clin d'œil du maître,
#      on continue tout droit vers l'atelier suivant.
#   3. ÉCHEC = arriver au bout (x1) sans assez de réussites, tomber dans le
#      trou, chuter sur le dos (hors atelier « chute »), ou rater une figure.
#      Au bout de l'atelier : retour au DÉBUT de l'atelier (la « boucle »),
#      avec l'élan qu'on avait en y entrant. Les réussites déjà faites restent. Chaque échec donne un indice plus
#      précis (le maître change de phrase).
#      [TUTO 2.10] Plus de boucle : une COPIE de l'atelier est posée devant
#      Pinpouin, qui continue sans être renvoyé en arrière (voir plus bas).
#   4. Après 5 échecs dans le même atelier : bouton « Passer » (Tab, Back ou
#      toucher), qui emmène au début de l'atelier suivant.
#   5. Course finale : sur la ligne de départ, RaceManager remet le chrono à 0
#      (start_tutorial_final) ; arrivée = médaille comme les autres niveaux.
#  Déjà fini une fois ? Le bouton « Passer » est là dès le départ, et le
#  premier mène directement à la course finale.
#
#  Mode enfant : 1 réussite suffit partout, « Passer » après 2 échecs, et
#  l'atelier « chute » est sauté (en mode enfant on ne chute jamais).
#  Multijoueur : pas d'ateliers (les autres courent) ; le tuto reste une
#  course du départ à l'arrivée. Le coach se retire tout seul.
#
#  [TUTO 1.55] Changements (demande de l'équipe, 21/11) :
#   - UNE réussite par atelier (need = 1 dans BateauGenerator) ;
#   - plus de pause de lecture en ENTRANT dans un atelier : la bulle donne la
#     consigne sans figer le jeu, et s'efface toute seule (MasterBubble) ;
#   - à la place, à la 1re tentative de chaque atelier, le jeu se fige AU
#     MOMENT du geste et montre le bouton à utiliser selon l'appareil
#     (ActionPrompt). Les invites de l'atelier (`prompts` de
#     BateauGenerator.workshop_specs) passent dans l'ordre ; chacune attend
#     son moment (_prompt_ready). Après un échec, plus d'invites dans cet
#     atelier : seulement l'indice du maître ;
#   - deux ateliers FALAISE avant la course finale (geste « cliff » : arriver
#     sur le dessus de la falaise). Bloqué au pied du mur = échec + boucle.
#
#  Comment on reconnaît chaque geste (aucune modification du pingouin) :
#   pump   : un appui sur PUMP au sol, tenu ≥ 0,25 s dans une descente
#            (ou chaque 0,7 s de PUMP tenu sans relâcher) ;
#   jump   : un saut (état JUMPING) suivi d'un atterrissage sans chute ;
#   feet   : atterrissage « sur les pattes » après ≥ 0,6 s en l'air
#            (signal Player.landed, LandingStyle 1.40) ;
#   nose   : atterrissage « nose » ;   crash : atterrissage « crash » ;
#   figure : un saut validé par TrickScore qui contient une figure ;
#   combo  : un saut validé avec au moins 2 éléments (figure, vrille ;
#            [BEAK RIDE 1.99] plus le nose / beak, qui ne compte plus) ;
#   hook   : accroché ≥ 1 s au plafond, en tout (balancier ou en tirant) ;
#   swing  : de retour au sol de l'AUTRE côté du trou ;
#   cliff, cliff2 : [TUTO 1.55] posé au sol SUR le dessus de la falaise
#            (grande falaise : deux murs en escalier, voir BateauGenerator).
# =============================================================================

const FAILS_BEFORE_SKIP := 5          # échecs avant le bouton « Passer »
const KID_FAILS_BEFORE_SKIP := 2      # [MODE ENFANT]
const PUMP_STROKE_TIME := 0.25        # s de PUMP dans une descente = 1 coup réussi
const PUMP_LONG_STROKE := 0.7         # s de PUMP tenu sans relâcher = 1 coup aussi
const FEET_MIN_AIR := 0.6             # s en l'air pour qu'un atterrissage compte (tremplin)
const HOOK_MIN_TIME := 1.0            # s accroché au plafond
const PULL_MIN_TIME := 0.3            # (plus utilisé depuis la 1.41b : tirer n'est plus obligatoire)
const LOOP_SPEED_MIN := 700.0         # px/s : élan minimum après un retour au début
const LOOP_SPEED_MAX := 1300.0        # px/s : élan maximum
const WELCOME_DELAY := 0.4           # s avant l'accueil du maître (Pinpouin se pose)
const DONE_SECTION := "tutorial"      # user://pinpouin.cfg : tuto déjà fini une fois ?
# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°9, ton sage et pince-sans-rire du Maître
#   avant : « ["Bien joué !", "Parfait !", "Tu progresses vite !", "Très beau !", "Bravo, petit ninja… »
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
#   « "wall": "Bloqué !" »
#     → « "wall": "Recule et relance !" »
#   « bubble.say("ÉPREUVE", "%d trous, sans aide." % generator.trial_holes.size()) »
#     → « bubble.say("ÉPREUVE", "%d trous. Cette fois, seul." % generator.trial_holes.size()) »
#   « stage.big("GO" + "\u202f" + "!", "sans aide", 1.1, TutoStage.GREEN) »
#     → « stage.big("À toi" + "\u202f" + "!", "sans aide", 1.1, TutoStage.GREEN) »
#   « var text := "C'est parti ! Montre-moi ce que tu as appris." »
#     → « var text := "Montre-moi ce que tu as appris." »
#   « stage.big("GO !", ("Or " + gold) »
#     → « stage.big("C'est parti" + "\u202f" + "!", ("Or " + gold) »
#   « "Ton bandeau change de couleur." »
#     → « "Le Maître s'incline." »
#   « "Encore ce trou." »
#     → « "Reprends ce trou." »
const BRAVO := ["Bien.", "Propre.", "Pas mal du tout.", "Tu apprends vite.", "Hm. Joli."]

var generator = null                  # BateauGenerator (piste, positions des ateliers)
var workshops: Array = []             # [{key, title, short, x0, x1, need, text, hints, ...}]
var final_x: float = 0.0              # ligne de départ de la course finale
var bubble: MasterBubble
var counter: SuccessCounter

var _player = null
var _trick = null                     # TrickScore de la course
var _index := -1                      # atelier en cours (-1 : accueil)
var _count := 0                       # réussites dans l'atelier en cours
var _fails := 0                       # échecs dans l'atelier en cours
var _completed := false               # atelier en cours réussi ?
var _entry_speed := 900.0             # élan en entrant dans l'atelier (px/s)
var _final_started := false
var _welcomed := false
var _done_before := false             # tuto déjà fini une fois (skip dès le départ)
var _prev_state = null
var _jumped := false                  # un saut est en cours (atelier « saut »)
var _stroke := 0.0                    # durée du coup de PUMP en cours (s)
var _hook_t := 0.0                    # temps accroché au plafond (s)
var _pull_t := 0.0                    # temps à tirer pendant ce temps (s)
var _hint_i := 0
var _final_hide_at := -1.0
var _welcome_wait := 0.0
# [TUTO 1.55] invites « Appuie sur… » au moment du geste
const PROMPT_LAND_SOON := 0.35        # s avant de toucher le sol : invite NOSE / pattes ([TUTO 2.5] 0,22 -> 0,35 : au ralenti, on dose la rotation)
const LIP_WINDOW := 200.0             # [TUTO 2.5] px avant le bord du tremplin : invite « Saute ! » (300 essayé : saut trop tôt, trop bas)
const PROMPT_AIM_TOL := 45.0          # px : tolérance de « la prise est dans l'axe (45°) »
const CLIFF_STUCK_TIME := 1.2         # s arrêté au pied de la falaise = échec
const SWING_STILL_SPEED := 250.0      # [TUTO 1.58] px/s : « pendu sans élan » au balancier
const SWING_STILL_TIME := 2.5         # [TUTO 1.58] s pendu sans élan = échec, on recommence
var prompt: ActionPrompt
var _prompts_on := false              # invites encore actives dans cet atelier (1re tentative)
var _prompt_i := 0                    # prochaine invite de l'atelier
var _air_t := 0.0                     # s depuis que Pinpouin a quitté le sol
var _hooked_t := 0.0                  # s accroché (invite « tire ! »)
var _stuck_t := 0.0                   # s bloqué au pied de la falaise
var _start_prompt_done := false       # invite « avance » de l'accueil

# =============================================================================
#  [TUTO 2.5] Refonte du tuto (retour de l'équipe 08/12 : « très dur à
#  comprendre sur mobile, des pavés de texte restent quand on veut faire
#  l'action ») : chaque atelier se déroule maintenant en 4 temps :
#   1. « Regarde ! » : un FANTÔME fait le geste (TutoGhost, enregistré dans
#      demos.json), les boutons s'allument sur son chemin ; le vrai Pinpouin
#      attend à l'entrée ; un toucher (ou une touche) passe la démo ;
#   2. « À toi ! » en gros au centre (≈ 0,8 s), la caméra revient au joueur ;
#   3. au moment du geste : GRAND RALENTI (ActionPrompt), le vrai bouton bat,
#      le geste est dessiné, un verbe de 1 à 3 mots près de Pinpouin ; le jeu
#      repart à pleine vitesse dès que le geste est fait ;
#   4. réussite : le nom de la technique ÉCLATE (TutoStage.burst), la
#      pastille du repère « i/13 TITRE » passe au ✓ vert.
#  Échec : « Encore ! » (+ un petit mot d'aide), puis la démo rejoue plus
#  lentement. Plus aucun paragraphe : la bulle du maître est réduite à son
#  portrait et au rappel « Passer » (MasterBubble.set_minimal).
#  Course finale : « 3, 2, 1… GO ! » en approchant de la ligne, puis
#  « Ninja diplômé ! » à l'arrivée.
# =============================================================================
const PROMPT_ATTEMPTS := 2            # [TUTO 2.5] ralenti + geste dessiné pendant les 2 premiers essais ([DOJO 2.21] plus utilisé)
## [DOJO 2.21] Règle d'aide du dojo (décision de l'équipe, 18/12) : au moment du
## geste, SEULEMENT le texte (le verbe + la touche), sans ralenti ni geste
## dessiné, et pas de démo du fantôme en entrant dans un atelier. Après
## DEMO_AFTER_FAILS ratés dans l'atelier, le Maître MONTRE : démo du fantôme
## (si l'atelier en a une) au début de l'essai suivant, puis ralenti + geste
## dessiné au moment du geste (l'aide d'avant).
const DEMO_AFTER_FAILS := 3
const BUMP_BACK_SPEED := 40.0         # [DOJO 2.21] px/s vers l'arrière sur la bosse = pas assez d'élan
const BUMP_BACK_TIME := 0.3           # [DOJO 2.21] … pendant ce temps (s)
const MISS_GRACE := 0.1               # [TUTO 2.5] s (temps du jeu) : moment passé -> l'invite s'efface
const ENCORE_TIME := 0.9              # [TUTO 2.5] s : « Encore ! » seul, avant la démo au ralenti
const GO_TIME := 0.8                  # [TUTO 2.5] s : « À toi ! » (la caméra revient au joueur)
const DEMO_ZOOM := 1.2                # [TUTO 2.5] la démo est filmée un peu plus près (fantôme bien visible)
## [TUTO 2.5] Moments où le ralenti CONTINUE après l'appui, jusqu'au sol : on
## dose la rotation (TAIL, BEAK, chute, vrille) au ralenti, c'est tout l'intérêt.
const SUSTAIN_MOMENTS := ["land_soon", "land_crash", "in_trick"]
## [TUTO 2.5] Moments COURTS (bord du tremplin, juste avant le sol, pendant la
## figure) : ralenti plus fort (12 % au lieu de 20 %), sinon un joueur qui met
## 1 s à réagir arrivait trop tard (vu au bot « lent »). Viser une prise :
## ralenti profond (ActionPrompt.DEEP_SLOW_SCALE, 6 %).
const SHORT_MOMENTS := ["lip", "land_soon", "land_crash", "in_trick"]
const SHORT_SLOW_SCALE := 0.12
const COUNTDOWN := [2100.0, 1400.0, 700.0]   # [TUTO 2.5] px avant la ligne : « 3 », « 2 », « 1 »
const DEMOS_PATH := "res://src/levels/tutorial/demos.json"
## [TUTO 2.5] Outil d'enregistrement des démos (hors projet) : pas de démo,
## pas d'attente, le bot joue tout seul.
static var record_mode := false
var stage: TutoStage                  # [TUTO 2.5] repère, grands mots, éclats
var _done_flags: Array = []           # [TUTO 2.5] ateliers réussis (pastilles ✓)
var _demos := {}                      # [TUTO 2.5] démos par atelier (clé = key)
var _ghost: TutoGhost = null          # [TUTO 2.5] fantôme en cours
var _demo_phase := ""                 # [TUTO 2.5] "", "wait" (Encore !), "watch" (Regarde !), "go" (À toi !)
var _demo_slow := false               # [TUTO 2.5] démo rejouée après un échec (plus lente)
var _demo_k := 0                      # [TUTO 2.5] prochaine invite à montrer pendant la démo
var _held_mode := -1                  # [TUTO 2.5] process_mode du joueur tenu pendant la démo (-1 : libre)
var _replay_pending := false          # [TUTO 2.5] rejouer la démo dès que Pinpouin est revenu au début
var _miss_t := 0.0                    # [TUTO 2.5] temps depuis que le moment de l'invite est passé
var _ground_t := 0.0                  # [TUTO 2.5] temps posé au sol (moment « on_feet » du MANUAL)
var _count_step := -1                 # [TUTO 2.5] décompte de la course finale déjà montré (0 = « 3 »…)
var _stuck_ref := Vector2.ZERO        # [TUTO 2.5] falaises : où Pinpouin était il y a un instant
const HOOK_STILL_TIME := 3.0          # [TUTO 2.5] s pendu sans bouger (falaises) = nouvel essai
var _still_t := 0.0                   # [TUTO 2.5] … et depuis combien de temps il n'en a pas bougé

# =============================================================================
#  [TUTO 2.10] Plus de retour en arrière après un échec (demande de l'équipe,
#  12/12 : « c'est assez frustrant »). Choix validés :
#   - la piste est posée au fur et à mesure (BateauGenerator.build_workshop) :
#     l'atelier suivant est posé dès que l'atelier en cours est réussi ;
#   - atelier raté : Pinpouin CONTINUE, et le générateur pose devant lui un
#     raccord puis une COPIE de l'atelier, un peu plus facile à chaque essai
#     (`ease` 1 puis 2) ; en entrant dans la copie : « À toi ! », et le ralenti
#     + le geste dessiné reviennent (plus de démo du fantôme après un échec) ;
#   - quand le décide-t-on ? Ateliers à tremplin (un seul tremplin depuis la
#     2.10) : à l'atterrissage du tremplin, s'il n'est pas réussi (sauf MANUAL :
#     l'équilibre se joue après l'atterrissage) ; balancier : en tombant dans
#     le trou (le toboggan de secours l'emmène vers la copie) ; sinon : au bout
#     de l'atelier (comme avant la boucle) ;
#   - falaises et cheminée : bloqué au pied d'un mur = petite remise en place
#     juste avant ce mur (pas au début de l'atelier), sans copie.
#  Sans piste au fur et à mesure (generator.lazy faux : outils hors projet),
#  l'ancienne boucle (_loop_back) reste.
# =============================================================================
const RETRY_DECIDE_DELAY := 0.5       # [TUTO 2.10] s après l'atterrissage du tremplin (le juge des figures encaisse d'abord)
const EASE_SLOW := 0.2                # [TUTO 2.10] ralenti 20 % plus fort par essai facilité
const WALL_RETRY_BACK := 900.0        # [TUTO 2.10] px avant le 1er mur d'une falaise pour la remise en place
const LEDGE_RETRY_BACK := 500.0       # [TUTO 2.10] px avant un mur suivant (sur le palier)
const CHIMNEY_RETRY_BACK := 1200.0    # [TUTO 2.10] px avant la paroi de gauche de la cheminée (avant le rocher)
var _retry = null                     # [TUTO 2.10] copie de l'atelier posée devant, pas encore atteinte
var _attempt := 0                     # [TUTO 2.10] essai en cours dans l'atelier (0 = le 1er)
var _attempt_failed := false          # [TUTO 2.10] cet essai a déjà été compté raté (un seul échec par essai)
var _decide_t := -1.0                 # [TUTO 2.10] compte à rebours de la décision après le tremplin
var _next_built_for := -1             # [TUTO 2.10] atelier pour lequel la suite est déjà posée
## [DOJO 2.22] Aiguillage au bout du couloir : si le bout de la piste posée
## arrive à moins de VIEW_MARGIN px du bord droit de l'écran et que l'atelier
## n'est ni réussi ni déjà raté, on décide « raté » maintenant (la copie se
## pose au bout du couloir, hors de l'écran). Avec un grand dézoom, la
## décision vient juste un peu plus tôt ; le joueur ne voit jamais de bout.
const VIEW_MARGIN := 400.0
## [DOJO 2.23] Nouveau tuto : suivi des situations de chaque atelier.
var _zone_done := {}                  # PUMP : descentes déjà comptées (indice -> true) ; SAUT : crevasses décidées
var _launch_asked := {}
var _trial_count := 0                 # [DOJO 2.23] épreuve d'une ceinture : balanciers passés d'affilée               # grand saut : tremplins pour lesquels « Saute ! » a déjà été montré


func _init() -> void:
	add_to_group("tutorial")   # Player._pick_respawn_sample nous trouve par ce groupe


func setup(gen, list: Array, final_line_x: float) -> void:
	generator = gen
	workshops = list
	final_x = final_line_x
	# [TUTO 2.10] ateliers pas encore posés : « infiniment loin »
	for w in workshops:
		if not w.has("x0"):
			w.x0 = INF
			w.x1 = INF


func _ready() -> void:
	if NetSession.in_race:
		# [MULTI] pas d'ateliers en course réseau : simple course jusqu'à l'arrivée
		remove_from_group("tutorial")
		queue_free()
		return
	var cfg := ConfigFile.new()
	cfg.load(RaceManager.CONFIG_PATH)
	_done_before = bool(cfg.get_value(DONE_SECTION, "done", false))
	if Settings.kid_mode:
		# [MODE ENFANT] une réussite suffit, et pas de chute en mode enfant
		for w in workshops:
			w.need = 1
		workshops = workshops.filter(func(w): return w.key != "crash")
	bubble = MasterBubble.new()
	add_child(bubble)
	bubble.skip_pressed.connect(_on_skip)
	counter = SuccessCounter.new()
	add_child(counter)
	prompt = ActionPrompt.new()   # [TUTO 1.55]
	add_child(prompt)             # [TUTO 2.5] l'invite ne passe plus par la bulle (geste dessiné)
	prompt.done.connect(_on_prompt_done)
	# [TUTO 2.5] mise en scène : repère « i/13 TITRE », grands mots, éclats
	stage = TutoStage.new()
	add_child(stage)
	bubble.set_minimal(true)      # le maître ne parle plus (portrait + « Passer »)
	_done_flags.resize(workshops.size())
	_done_flags.fill(false)
	_load_demos()
	RaceManager.race_finished.connect(_on_race_finished)
	# [TUTO 2.10] piste au fur et à mesure : le 1er atelier, juste après l'accueil
	if generator.lazy and not workshops.is_empty():
		workshops[0] = generator.build_workshop(workshops[0], 0, _label(0, 0))


# -----------------------------------------------------------------------------
#  Boucle principale
# -----------------------------------------------------------------------------
# [MAÎTRE 2.38] Le même niveau derrière, où le Maître montre l'exercice (idée
# de Virgile, choix de l'équipe du 19/12 : toujours là, juste devant, il
# ralentit ou attend le joueur). Voir MasterClone.gd. Caché pendant
# l'épreuve d'une ceinture (« sans aide ») et pendant la démo du fantôme.
var _master_clone: MasterClone = null
var _master_tried := false
func _update_master_clone() -> void:
	if not _master_tried:
		_master_tried = true
		_master_clone = MasterClone.create(self, _player, generator.dojo_belt if generator.dojo_belt != "" else "entree")
	if _master_clone == null:
		return
	var key := ""
	var origin = null
	if _demo_phase == "":
		if _final_started:
			if generator.dojo_belt == "":   # course finale de l'Entrée (pas l'épreuve d'une ceinture)
				key = "final"
				origin = Vector2(generator._final_x, generator.surface_y(generator._final_x))
		elif _index >= 0 and _index < workshops.size():
			key = String(workshops[_index].get("key", ""))
			origin = workshops[_index].get("origin", null)
	_master_clone.show_key(key, origin)


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
		counter.player = _player
		_player.landed.connect(_on_landed)
		_player.died.connect(_on_died)
		_prev_state = _player._states.current
	_update_master_clone()   # [MAÎTRE 2.38]
	# [CEINTURE 2.26] schéma du balancier en transparence pendant les ateliers
	# BALANCIER (tuto et ceinture blanche), jamais dans l'épreuve « sans aide »
	# ni dans la course finale
	# [CEINTURE 2.27] corde de longueur fixe pendant la BALANÇOIRE GÉANTE
	_player.hook_keep_rope = not _final_started and _index >= 0 and _index < workshops.size() \
			and String(workshops[_index].get("key", "")) == "giant"
	var guide = _player.get_node_or_null("SwingGuide")
	if guide != null:
		guide.forced = not _final_started and _index >= 0 and _index < workshops.size() \
				and String(workshops[_index].get("key", "")) in ["swing", "giant", "dive"]   # [CEINTURE 2.27]
	# [GRAPPIN 2.43] pointillés de la trajectoire du lâcher, montrés pendant les
	# mêmes ateliers (BALANCIER, BALANÇOIRE GÉANTE, SAUT DE L'ANGE) et la VAGUE,
	# même si l'option est coupée : ils remplacent la zone rose du coup de fouet
	# pour apprendre QUAND lâcher (quand les pointillés touchent l'autre bord).
	var traj = _player.get_node_or_null("ReleaseTrajectory")
	if traj != null:
		traj.forced = not _final_started and _index >= 0 and _index < workshops.size() \
				and String(workshops[_index].get("key", "")) in ["swing", "giant", "dive", "wave"]
	if _trick == null and RaceManager.trick_score != null and is_instance_valid(RaceManager.trick_score):
		_trick = RaceManager.trick_score
		_trick.points_banked.connect(_on_banked)
		_trick.points_lost.connect(_on_lost)
	# accueil du maître : on laisse d'abord Pinpouin se poser (dans les
	# toutes premières images, le grappin rangé est encore dessiné jusqu'au
	# point (0, 0) du niveau : une corde verticale se voyait derrière la bulle)
	if not _welcomed:
		_welcome_wait += delta
		if _welcome_wait >= WELCOME_DELAY:
			_welcomed = true
			_welcome()
	if _final_hide_at > 0.0 and RaceManager.race_time >= _final_hide_at:
		_final_hide_at = -1.0
		bubble.hide_bubble()

	# [TUTO 2.5] démo du fantôme en cours (ou « Encore ! » / « À toi ! ») :
	# le joueur attend à l'entrée, rien d'autre à suivre
	if _demo_phase != "":
		return
	# [TUTO 2.5] échec : la démo rejoue quand Pinpouin est revenu au début
	if _replay_pending and not _player._respawning:
		_replay_pending = false
		_begin_demo(true, ENCORE_TIME)
		return
	# [TUTO 1.55] jeu figé par une invite : rien à suivre (delta vaut 0)
	# (_prev_state n'est PAS mis à jour : un saut commencé pendant le gel doit
	# être vu comme un nouveau saut à la reprise, atelier « saut »)
	# [TUTO 2.5] seulement pendant un vrai GEL (Pinpouin accroché) : au grand
	# ralenti, le jeu continue et on continue de tout suivre (delta est
	# simplement plus petit).
	if prompt.is_frozen():
		return
	# temps en l'air / accroché (pour les moments des invites)
	_air_t = 0.0 if _player.is_on_ground else _air_t + delta
	_hooked_t = _hooked_t + delta if _player.chain.hooked else 0.0
	_ground_t = _ground_t + delta if _player.is_on_ground else 0.0

	var px: float = _player.global_position.x
	# limite de « chute infinie » : sous la piste à cet endroit (la piste
	# descend tout le long : la limite calculée au chargement, sous le point
	# le plus bas du niveau, ferait tomber très longtemps dans le trou)
	_player.fall_death_y = generator.ground_y_near(px) + 1400.0
	if _player._respawning:
		_prev_state = _player._states.current
		return

	# 0. [DOJO 2.23] tremplin du grand saut (début de la course finale) :
	# « Saute ! » au bord, texte + touche, sans ralenti, une fois par tremplin
	_update_launch(px)
	# 0 bis. [DOJO 2.23] tombé dans un trou de la course finale (ou sous un
	# grand saut) : remis tout de suite un peu avant, sans attendre la chute
	if _course_fall_check(px):
		return
	# 1. Course finale
	if not _final_started and px >= final_x:
		_start_final()
	if _final_started:
		_trial_check(px)   # [DOJO 2.23] épreuve d'une ceinture (rien pour l'Entrée)
		if generator.dojo_belt == "" and _player.camera != null and "focus_point" in _player.camera:
			# [CAMÉRA TUTO 2.37] course finale de l'Entrée : cadrer l'autre bord des trous
			_player.camera.focus_point = _gap_focus(px)
		return

	# 2. Bout de l'atelier sans assez de réussites : on recommence (la boucle)
	# [TUTO 1.56b] seulement une fois posé : avant, l'atelier recommençait EN
	# PLEIN VOL (« On recommence ! » pendant qu'on faisait la figure, vu dans
	# la vidéo de l'équipe), alors que le saut pouvait encore réussir
	# [DOJO 2.23] ateliers « réussi au bout » (PUMP, SAUT du nouveau tuto) :
	# au bout de l'atelier, assez de situations réussies = atelier réussi
	if _index >= 0 and not _completed and workshops[_index].get("finish_at_end", false) \
			and px >= workshops[_index].x1 and _count >= int(workshops[_index].need):
		_complete()
	if _index >= 0 and not _completed and px >= workshops[_index].x1 and _player.is_on_ground:
		if generator.lazy:
			# [TUTO 2.10] plus de retour en arrière : la copie est posée devant
			if _retry == null:
				_retry_now("loop", false)
		else:
			_fail("loop")
			_loop_back()
			return

	# 2 quater. [DOJO 2.22] le bout du couloir va entrer dans l'écran : on
	# aiguille maintenant (raté : la copie de l'atelier, au bout du couloir)
	if generator.lazy and _index >= 0 and not _completed and _retry == null and _tail_in_view():
		# [DOJO 2.23] (atelier « réussi au bout » : seulement une fois au bout)
		if not workshops[_index].get("finish_at_end", false) or px >= workshops[_index].x1:
			_retry_now("loop", false)

	# 2 bis. [TUTO 2.10] décision après l'atterrissage du tremplin
	if _decide_t > 0.0:
		_decide_t -= delta
		if _decide_t <= 0.0 and _index >= 0 and not _completed and _retry == null:
			_retry_now("loop", false)
	# 2 ter. [TUTO 2.10] entrée dans la copie de l'atelier raté
	if _retry != null and px >= _retry.x0:
		_begin_retry()

	# 3. Entrée dans l'atelier suivant (le DERNIER dont le début est passé :
	# normalement le suivant ; plusieurs d'un coup seulement si le pingouin a
	# été déplacé plus loin, ex. outil de test)
	var target := _index
	while target + 1 < workshops.size() and px >= workshops[target + 1].x0:
		target += 1
	if target > _index and (_index < 0 or _completed):
		_enter(target)

	# 4. Gestes suivis image par image
	if _index >= 0 and not _completed:
		_watch(delta)
	# 5. [TUTO 1.55] invite « Appuie sur… » si c'est le moment
	# ([TUTO 2.5] ou : le moment de l'invite en cours est-il passé ?)
	_update_prompts(delta)
	# 6. [TUTO 2.5] « 3, 2, 1… » en approchant de la course finale
	_update_countdown(px)
	_update_camera_focus()
	_prev_state = _player._states.current


# Gestes qui se reconnaissent en regardant le pingouin à chaque image.
func _watch(delta: float) -> void:
	var sm = _player._states
	var st = sm.current
	var w: Dictionary = workshops[_index]
	match w.key:
		"hills":
			# [DOJO 2.23] PUMP : une descente compte (une seule fois) quand on y a
			# pompé PUMP_STROKE_TIME s au sol en descendant
			var hx: float = _player.global_position.x
			if st.sub_state_name == "PUMPING" and _player.is_on_ground and _player._velocity.y > 10.0:
				for k in w.downs.size():
					if not _zone_done.has(k) and hx >= float(w.downs[k][0]) and hx <= float(w.downs[k][1]) + 100.0:
						_stroke += delta
						if _stroke >= PUMP_STROKE_TIME:
							_zone_done[k] = true
							_stroke = 0.0
							_success()
						break
			else:
				_stroke = 0.0
		"crevasses":
			# [DOJO 2.23] SAUT : chaque crevasse passée (au-dessus de l'autre
			# bord) = +1 ; tombé dedans = « Plouf ! » et remis un peu avant la
			# même crevasse, avec son élan (il réessaie tout de suite)
			var cx: float = _player.global_position.x
			var cy: float = _player.global_position.y
			for k in w.holes.size():
				if _zone_done.has(k):
					continue
				var hv: Vector2 = w.holes[k]
				if cx > hv.y + 60.0 and cy < generator.surface_y(cx) + 30.0:
					_zone_done[k] = true
					_success()
				elif cx > hv.x - 100.0 and cx < hv.y + 100.0 and cy > generator.surface_y(hv.x - 1.0) + 300.0:
					_fail("fall")
					_respawn_before_gap(k)
					return
		"pump":
			# un coup de PUMP = appui tenu au sol dans une descente, puis relâché
			# (la piste du tuto descend presque partout : un joueur peut garder
			# PUMP enfoncé longtemps ; chaque PUMP_LONG_STROKE s tenue compte
			# aussi pour un coup, sinon il resterait bloqué dans l'atelier)
			if st.sub_state_name == "PUMPING" and _player.is_on_ground:
				if _player._velocity.y > 10.0:
					_stroke += delta
					if _stroke >= PUMP_LONG_STROKE:
						_success()
						_stroke = 0.0
			elif _stroke > 0.0:
				if _stroke >= PUMP_STROKE_TIME:
					_success()
				_stroke = 0.0
		"jump":
			if st == sm.jumping and _prev_state != sm.jumping:
				_jumped = true
		"hook":
			# accroché au PLAFOND (pointe du grappin au-dessus du pingouin).
			# [TUTO 1.41b] Retour de l'équipe (vidéo) : « je me balance pourtant
			# ça ne marche pas ». Deux erreurs : 1) il fallait la pointe à plus
			# de 100 px au-dessus — or en se hissant ({pull}), Pinpouin arrive
			# juste sous le plafond et le chrono de l'atelier repartait à zéro ;
			# 2) tirer était obligatoire. Maintenant : 1 s accroché au plafond
			# (en se balançant OU en tirant), même en plusieurs fois.
			if _player.chain.hooked and _player.chain.tip.y < _player.global_position.y + 10.0:
				_hook_t += delta
				if _hook_t >= HOOK_MIN_TIME:
					_success()
					_hook_t = 0.0
		"cliff", "cliff2", "chimney":
			# [TUTO 1.55] réussi : posé SUR le dessus de la falaise (dernier mur)
			var ppos: Vector2 = _player.global_position
			var last_face: float = w.cliff_faces[w.cliff_faces.size() - 1]
			if _player.is_on_ground and ppos.x > last_face and ppos.y < w.cliff_top_y + 120.0:
				_success()
				return
			# bloqué au pied d'un mur (au sol, presque arrêté, pas accroché) :
			# échec + boucle, sinon on ne pourrait jamais atteindre le bout
			var stuck := false
			var stuck_face := 0
			# [TUTO 2.5] « presque arrêté » se mesure aussi au DÉPLACEMENT réel :
			# en poussant contre le mur, la vitesse voulue reste grande alors que
			# Pinpouin ne bouge plus (vu au bot : bloqué pour toujours, sans
			# échec, donc sans « Passer » ni nouvel essai)
			if ppos.distance_to(_stuck_ref) > 30.0:
				_stuck_ref = ppos
				_still_t = 0.0
			else:
				_still_t += delta
			# [TUTO 2.5] pendu au grappin sans plus bouger du tout (coincé contre
			# la paroi en tirant) : on recommence aussi, avec « Plus d'élan ! »
			if _player.chain.hooked and _still_t > HOOK_STILL_TIME:
				_still_t = 0.0
				_fail("still")
				if generator.lazy:
					_respawn_before_wall(_face_near(w, ppos.x))   # [TUTO 2.10]
				else:
					_loop_back()
				return
			var stopped: bool = absf(_player._velocity.x) < 80.0 or _still_t > 0.4
			# [TUTO 2.10] … ou n'a pas bougé de 30 px depuis CLIFF_STUCK_TIME s, même
			# en rebondissant contre la paroi (il passe alors sans arrêt du sol à
			# l'air, et le compteur « au sol et arrêté » repartait toujours de 0 :
			# vu au bot, bloqué 400 s sans nouvel essai ni bouton « Passer »)
			var jitter: bool = _still_t >= CLIFF_STUCK_TIME
			if ((_player.is_on_ground or _player.is_almost_on_ground) and stopped or jitter) and not _player.chain.hooked:
				for i in w.cliff_faces.size():
					# [TUTO 2.10] jusqu'au HAUT de la paroi (cliff_face_tops) : depuis
					# la paroi « montagne » (1.55c), le bas de la paroi est incliné
					# (78°) et Pinpouin y monte de quelques dizaines de px en
					# poussant ; avec l'ancienne limite (pied + 10 px), il n'était
					# jamais vu « bloqué » : ni nouvel essai, ni bouton « Passer »
					# (vu au bot : bloqué pour toujours au pied de la falaise)
					var face_top_x: float = float(w.get("cliff_face_tops", w.cliff_faces)[i])
					if ppos.x > w.cliff_faces[i] - 250.0 and ppos.x < face_top_x + 10.0 \
							and ppos.y > w.cliff_tops[i] + 150.0:
						stuck = true
						stuck_face = i   # [TUTO 2.10] le mur où il est bloqué
			if stuck:
				_stuck_t += delta
				if _stuck_t >= CLIFF_STUCK_TIME or jitter:
					_stuck_t = 0.0
					_fail("wall")
					if generator.lazy:
						_respawn_before_wall(stuck_face)   # [TUTO 2.10] juste avant ce mur
					else:
						_loop_back()
			else:
				_stuck_t = 0.0
		"bump":
			# [DOJO 2.21] LA BOSSE : réussi = passé le sommet, posé de l'autre
			# côté et en avançant. Raté = Pinpouin redescend en arrière sur la
			# bosse (pas assez d'élan) : il est remis avant la bosse.
			var bx: float = _player.global_position.x
			if bx > float(w.bump_x1) + 80.0 and _player.is_on_ground and _player._velocity.x > 0.0:
				_success()
				return
			if bx > float(w.bump_x0) - 300.0 and bx < float(w.bump_x1) and _player._velocity.x < -BUMP_BACK_SPEED:
				_stuck_t += delta
				if _stuck_t >= BUMP_BACK_TIME:
					_stuck_t = 0.0
					_fail("still")
					_respawn_before_bump()
			else:
				_stuck_t = 0.0
		"gap":
			# [DOJO 2.21] PETIT TROU : comme le balancier sans grappin : réussi =
			# posé (ou en l'air) au-dessus de l'autre bord ; tombé dans le trou =
			# le toboggan de secours l'emmène vers la copie (essai suivant)
			var gx: float = _player.global_position.x
			if _retry == null and gx > float(w.hole_xy.y) + 60.0 and _player.global_position.y < generator.surface_y(gx) + 30.0:
				_success()
				return
			if generator.lazy and _retry == null and gx > float(w.hole_xy.x) - 100.0 and gx < float(w.hole_xy.y) \
					and _player.global_position.y > generator.surface_y(float(w.hole_xy.x) - 1.0) + 250.0:
				_retry_now("fall", true)
				return
		"wave":
			# [CEINTURE 2.27] VAGUE : réussi = posé sur le replat (après la lèvre)
			var wp: Vector2 = _player.global_position
			var lipv: Vector2 = w.lip
			if _player.is_on_ground and wp.x > lipv.x + 40.0 and wp.y < lipv.y + 80.0:
				_success()
				return
			# raté : redescendu au pied du quart de pipe en reculant (pas assez
			# monté, pas accroché), ou pendu au bloc sans plus bouger
			var back: bool = not _player.chain.hooked and wp.x < float(w.pipe_x0) + 250.0 \
					and wp.x > float(w.desc[1]) - 200.0 and _player._velocity.x < -150.0
			if wp.distance_to(_stuck_ref) > 30.0:
				_stuck_ref = wp
				_still_t = 0.0
			else:
				_still_t += delta
			if back or (_player.chain.hooked and _still_t > HOOK_STILL_TIME):
				_still_t = 0.0
				# [VAGUE 2.28 bis] avant : le bloc descendait de 150 px (il finissait
				# encastré dans la lèvre, retour de l'équipe) et Pinpouin était remis
				# avant la descente. Maintenant : une COPIE de la vague est posée
				# devant, avec un mur droit plus court (BateauGenerator, wall_ease),
				# le bloc toujours à la même hauteur au-dessus du haut de la paroi ;
				# Pinpouin est remis au début de cette copie (son raccord rend
				# l'élan), et _begin_retry lance le nouvel essai.
				if generator.lazy:
					if _retry == null:
						_retry_now("still" if not back else "fall", false)
					if _retry != null:
						_player.teleport_to(Vector2(float(_retry.x0) + 20.0, generator.surface_y(float(_retry.x0) + 20.0) - 40.0),
								Vector2(maxf(_entry_speed, 900.0), 0.0))
						return
				_fail("still" if not back else "fall")
				_respawn_at(float(w.desc[0]) - 300.0, _entry_speed)
				return
		"giant", "dive":
			# [CEINTURE 2.27] BALANÇOIRE : réussi = posé sur le replat de sortie ;
			# SAUT DE L'ANGE : réussi = au-dessus du bord d'arrivée
			var gp: Vector2 = _player.global_position
			if w.key == "giant":
				if _player.is_on_ground and gp.x > float(w.lip_x) + 40.0 and gp.y < float(w.exit_y) + 80.0:
					_success()
					return
			elif gp.x > float(w.far_x) + 60.0 and gp.y < generator.surface_y(gp.x) + 30.0:
				_success()
				return
			# tombé dans le vide (bien sous le bord de départ, pas accroché) :
			# remis avant le bord, avec son élan d'entrée
			var edge: Vector2 = w.edge
			if gp.x > edge.x - 100.0 and gp.x < float(w.hole_xy.y) + 100.0 and gp.y > edge.y + 700.0 \
					and not _player.chain.hooked:
				_fail("fall")
				_respawn_at(maxf(float(w.x0) + 150.0, edge.x - 1500.0), maxf(_entry_speed, 900.0))
				return
			# pendu sans élan : comme le balancier, on lâche (il tombe, puis remis)
			if _player.chain.hooked and _player._velocity.length() < 80.0 and not prompt.is_active():
				_stuck_t += delta
				if _stuck_t >= SWING_STILL_TIME:
					_stuck_t = 0.0
					_player.chain.release()
			else:
				_stuck_t = 0.0
		"swing":
			# passé de l'autre côté du trou (au sol, ou encore en l'air AU-DESSUS
			# de l'autre bord). Attention : en tombant dans le trou, le pingouin
			# peut dériver SOUS l'autre bord : ça, ce n'est pas une réussite
			# (bug vu au bot : réussite comptée pendant la chute).
			var sx: float = _player.global_position.x
			var hole_end: float = w.hole_xy.y if w.has("hole_xy") else generator.hole_end()   # [TUTO 2.10] trou de CET atelier
			if _retry == null and sx > hole_end + 60.0 and _player.global_position.y < generator.surface_y(sx) + 30.0:
				_success()
				return
			# [TUTO 2.10] tombé dans le trou (bien sous le bord de départ) : le
			# toboggan de secours le rattrape et l'emmène vers la copie
			# [DOJO 2.23] tombé dans le trou : remis avant le trou, avec son élan
			# (avant : le toboggan l'emmenait vers une copie de l'atelier)
			if generator.lazy and _retry == null and w.has("hole_xy") and sx > w.hole_xy.x - 100.0 and sx < w.hole_xy.y \
					and _player.global_position.y > generator.surface_y(w.hole_xy.x - 1.0) + 250.0 and not _player.chain.hooked:
				_fail("fall")
				_respawn_before_hole()
				return
			# [TUTO 1.58] filet de sécurité (vidéo 1.57) : accroché au bloc mais
			# pendu presque immobile (pas assez d'élan pour repartir), on ne
			# laisse pas le joueur se balancer dans le vide : retour au début
			# de l'atelier, avec un indice. Pas pendant une invite figée.
			if _player.chain.hooked and _player._velocity.length() < SWING_STILL_SPEED \
					and not prompt.is_active():
				_stuck_t += delta
				if _stuck_t >= SWING_STILL_TIME:
					_stuck_t = 0.0
					_fail("still")
					if generator.lazy:
						# [TUTO 2.10] on lâche le bloc : le toboggan le rattrape (copie)
						_player.chain.release()
					else:
						_loop_back()
			else:
				_stuck_t = 0.0


# -----------------------------------------------------------------------------
#  Signaux du pingouin et du juge des figures
# -----------------------------------------------------------------------------
func _on_landed(style: String) -> void:
	if _index < 0 or _completed or _final_started:
		return
	var key: String = workshops[_index].key
	if style == "crash" and key != "crash":
		_fail("crash")
		_jumped = false
		return
	match key:
		"jump":
			if _jumped:
				_success()
		"tail":   # [TUTO 2.5] (ancien atelier « feet ») : retomber sur les pattes = TAIL
			if style == "feet" and _player.landing._air_time >= FEET_MIN_AIR:
				_success()
		"nose":
			if style == "nose":
				_success()
		"crash":
			if style == "crash":
				_success()
	_jumped = false
	# [TUTO 2.5] le petit mot qui suit l'atterrissage : debout sur les pattes en
	# tenant encore le bec en l'air -> « Lâche ! » (sinon Pinpouin bascule en
	# arrière ; au MANUAL, c'est l'invite « Tiens bon » qui suit) ; sur le bec à l'atelier BEAK -> « Tiens bon » (Beak ride)
	if style == "feet" and Input.is_action_pressed("rotate_trigo") and key == "tail":
		prompt.linger("Lâche !")
	elif style == "nose" and key == "nose":
		prompt.linger("Tiens bon")
	# [TUTO 2.5] ateliers à tremplins : un saut raté (atterri, mais pas comme
	# il fallait) -> les invites recommencent au tremplin suivant (avant, elles
	# s'arrêtaient après le 1er tremplin). Sauf au MANUAL quand on est bien
	# retombé sur les pattes : la suite (« Tiens bon ») vient justement après.
	if not _completed and workshops[_index].has("ramps") and not (key == "manual" and style == "feet"):
		_prompt_i = 0
	# [TUTO 2.10] un seul tremplin : retombé après son bord sans avoir réussi =
	# cet essai est fini, on posera la copie (un peu plus tard : le juge des
	# figures encaisse la figure / le combo à l'atterrissage). Au MANUAL, posé
	# sur les pattes, l'équilibre commence : on attend.
	if generator.lazy and not _completed and _retry == null and workshops[_index].has("ramps") \
			and not (key == "manual" and style == "feet"):
		var lips: Array = generator.ramp_lips(workshops[_index].x0, workshops[_index].x1)
		if not lips.is_empty() and _player.global_position.x > float(lips[lips.size() - 1]):
			_decide_t = RETRY_DECIDE_DELAY


func _on_banked(_points: int, _total: int, _label: String) -> void:
	if _index < 0 or _completed or _final_started:
		return
	var items: Array = _trick.last_bank_items
	match workshops[_index].key:
		"figure":
			for it in items:
				if it != "Nose" and it != "Vrille" and it != "Tail" \
						and not _is_ride(String(it)):   # [TAIL 1.50] atterrissage, pas une figure ([TUTO 2.5] ni un manual)
					_success()
					return
		"manual":
			# [TUTO 2.5] MANUAL tenu assez longtemps : TrickScore encaisse « Manual 1.2 s »
			# (pas « Nose manual », ni « Beak ride » : c'est l'équilibre EN ARRIÈRE)
			for it in items:
				# [FEET 2.11] encaissé maintenant sous le nom « Back Foot 1.2 s »
				if String(it).begins_with("Back Foot") or String(it).begins_with("Manual"):
					_success()
					return
		"combo":
			if items.size() >= 2:
				_success()


func _on_lost(label: String) -> void:
	# figure pas finie avant le sol (« Raté ! ») ; les chutes passent par _on_landed
	if label == "Raté !" and _index >= 0 and not _completed and not _final_started:
		_fail("trick")


func _on_died() -> void:
	if generator.lazy and _index >= 0 and not _completed and not _final_started:
		# [TUTO 2.10] tombé quand même (rare : le toboggan rattrape le
		# balancier) : il réapparaît au début de la copie (respawn_sample)
		if _retry == null:
			_retry_now("fall", false)
		return
	if _index >= 0 and not _completed and not _final_started:
		_fail("fall")
		# [TUTO 2.5] Pinpouin réapparaît au début de l'atelier : invites depuis
		# le début, et la démo rejoue (dès la fin de la réapparition)
		_prompt_i = 0
		_replay_pending = not record_mode


## Point de réapparition après une chute dans le vide (Player._pick_respawn_sample) :
## début de l'atelier en cours ; pendant la course finale, un peu avant le
## petit trou raté (jamais AVANT la ligne de départ : la règle habituelle,
## « 2 s en arrière », pouvait renvoyer au-dessus du grand trou du balancier).
func respawn_sample(x: float):
	if _final_started:
		# [DOJO 2.23] juste avant le dernier passage dangereux atteint (crevasse
		# ou grand saut : generator.respawn_points) ; avant (2.10-2.22) : avant
		# le seul petit trou de la course
		# [DOJO 2.23] épreuve d'une ceinture : on recommence au début
		# [ÉPREUVE 2.28] non : avant le trou en cours (plan 10 validé), le
		# compteur garde les trous déjà passés
		if generator.dojo_belt != "":
			var tx: float = _trial_retry_x()
			return {"pos": Vector2(tx, generator.surface_y(tx) - 40.0), "vel": Vector2(900.0, 0.0)}
		var rx: float = final_x + 200.0
		for r in generator.respawn_points:
			if float(r) < x and float(r) > rx:
				rx = float(r)
		return {"pos": Vector2(rx, generator.surface_y(rx) - 40.0), "vel": Vector2(1100.0, 0.0)}
	if _index < 0:
		return null
	# [TUTO 2.10] au début de la copie de l'atelier (posée si besoin)
	if generator.lazy and not _completed:
		if _retry == null:
			_retry_now("fall", false)
		if _retry != null:
			return {"pos": _start_point(_retry), "vel": _loop_velocity()}
	return {"pos": _start_point(workshops[_index]), "vel": _loop_velocity()}


# -----------------------------------------------------------------------------
#  Étapes du tuto
# -----------------------------------------------------------------------------
func _welcome() -> void:
	# [TUTO 1.55b] choix de l'équipe : c'est PINPOUIN qui parle au joueur
	# (avant : « LE MAÎTRE NINJA »)
	# [TUTO 2.5] plus de phrase d'accueil : le geste « Avance » (joystick ou
	# touche dessinés) suffit. Le texte reste mémorisé par la bulle réduite.
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°2, pose la prémisse
	#   avant : « "Salut, c'est moi, Pinpouin ! Viens, je t'apprends la glisse ninja." »
	var text := "Alors, Pinpouin. Tu veux devenir ninja des glaces ?"
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°1, le Maître parle, Pinpouin est l'élève (avant : choix 1.55b)
	#   avant : « bubble.say("PINPOUIN", text) »
	bubble.say("LE MAÎTRE", text)   # [TUTO 1.55] plus de pause de lecture ici
	counter.set_goal("", 0)
	stage.set_tracker(-1, workshops.size(), "", _done_flags)
	stage.hide_tracker()
	_update_skip()
	# [TUTO 1.55] première invite : avancer (Pinpouin est arrêté au départ)
	if not _start_prompt_done and not Input.is_action_pressed("move_right"):
		_start_prompt_done = true
		prompt.show_prompt("move_right", "Avance", "press", true, {"hold": true})
	else:
		stage.big("C'est parti !", "", 1.0)


func _enter(i: int) -> void:
	_index = i
	_count = 0
	_fails = 0
	_completed = false
	_hint_i = 0
	_jumped = false
	_stroke = 0.0
	_hook_t = 0.0
	_pull_t = 0.0
	_prompts_on = true     # [TUTO 1.55] 1re tentative : invites au moment du geste
	_prompt_i = 0
	_stuck_t = 0.0
	prompt.cancel()
	_entry_speed = clampf(_player._velocity.length(), LOOP_SPEED_MIN, LOOP_SPEED_MAX)
	_miss_t = 0.0
	_replay_pending = false
	_attempt = 0               # [TUTO 2.10]
	_attempt_failed = false
	_decide_t = -1.0
	_zone_done = {}            # [DOJO 2.23]
	var w: Dictionary = workshops[i]
	var text: String = w.text
	# [TUTO 1.55] plus de pause en entrant : on fige plutôt au moment du geste
	# [TUTO 2.5] plus de consigne dans la bulle : repère « i/13 TITRE », puis la
	# démo du fantôme (« Regarde ! ») et « À toi ! »
	bubble.say("ATELIER %d / %d · %s" % [i + 1, workshops.size(), w.title], text)
	stage.set_tracker(i, workshops.size(), w.title, _done_flags)
	_update_skip()
	print("[TUTO] atelier ", i + 1, " : ", w.key)
	# [DOJO 2.21] plus de démo du fantôme en entrant : le texte suffit ; la démo
	# vient seulement après DEMO_AFTER_FAILS ratés (voir _begin_retry)
	if not record_mode and _full_help():
		_begin_demo(false, 0.0)


## [DOJO 2.21] Vrai quand le joueur a raté assez de fois cet atelier pour que
## le Maître montre le geste (démo + ralenti + geste dessiné).
func _full_help() -> bool:
	return _fails >= DEMO_AFTER_FAILS


func _success() -> void:
	if _completed:
		return
	_count += 1
	counter.set_count(_count)
	var w: Dictionary = workshops[_index]
	print("[TUTO] réussite ", _count, "/", w.need, " (", w.key, ")")
	# [DOJO 2.23] atelier « réussi au bout » : chaque situation réussie donne
	# « +1 », l'atelier est réussi au bout (les invites des situations
	# suivantes restent : la 2e et la 3e bosse, la 3e crevasse)
	if w.get("finish_at_end", false):
		Sfx.play("figure_ok", -4.0)
		stage.burst("+1", _player)
		return
	if _count >= w.need:
		_complete()
	else:
		Sfx.play("figure_ok", -4.0)
		stage.burst("+1", _player)


## [DOJO 2.23] L'atelier en cours est réussi (sorti de _success, pour les
## ateliers « réussi au bout »).
func _complete() -> void:
	if _completed:
		return
	var w: Dictionary = workshops[_index]
	_completed = true
	prompt.cancel()   # [TUTO 1.55]
	bubble.cheer()
	# [TUTO 2.5] le nom de la technique éclate près de Pinpouin (avec le
	# « ding » de réussite) et la pastille du repère passe au ✓ vert
	stage.burst(String(w.get("success", BRAVO[_index % BRAVO.size()])), _player)
	_done_flags[_index] = true
	stage.set_tracker(_index, workshops.size(), w.title, _done_flags)
	_update_skip()
	_decide_t = -1.0
	_build_next()   # [TUTO 2.10] la suite de la piste


func _fail(reason: String) -> void:
	_attempt_failed = true   # [TUTO 2.10] cet essai est compté raté
	_fails += 1
	# [TUTO 1.55] choix de l'équipe : invites seulement à la 1re tentative
	# [TUTO 2.5] … et à la 2e : le ralenti et le geste dessiné ont remplacé
	# le texte, on les garde un essai de plus (PROMPT_ATTEMPTS)
	# [DOJO 2.21] les invites restent à chaque essai (texte seul, puis aide
	# complète après DEMO_AFTER_FAILS ratés) ; avant : coupées après 2 essais
	_prompts_on = true
	prompt.cancel()
	var w: Dictionary = workshops[_index]
	var hints: Array = w.hints
	var hint: String = hints[_hint_i % hints.size()]
	_hint_i += 1
	# [TUTO 2.5] 1 à 3 mots : un grand mot (selon la raison) et un petit mot d'aide dessous
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°10 (version de l'équipe)
	#   avant : « "trick": "Pas finie !" »
	var head: String = {"loop": "Encore !", "crash": "Aïe !", "trick": "Essaie encore, jeune Pinpouin !", "fall": "Plouf !", "wall": "Recule et relance !", "still": "Plus d'élan !"}.get(reason, "Encore !")
	# [TEXTES 2.20] n°10 (décision de l'équipe 18/12) : le grand mot d'une
	# figure pas finie est devenu « Essaie encore, jeune Pinpouin ! », qui ne dit
	# plus CE qui a raté. Le petit mot dessous le dit donc à la place de l'aide
	# habituelle de l'atelier : « Finis la figure ».
	if reason == "trick":
		hint = "Finis la figure"
	bubble.say("ATELIER %d / %d · %s" % [_index + 1, workshops.size(), w.title], head + "  " + hint)
	stage.big(head, hint, ENCORE_TIME + 0.4, TutoStage.ORANGE)
	_update_skip()
	print("[TUTO] échec ", _fails, " (", reason, ") atelier ", w.key)


# Bout de l'atelier : retour au début, avec l'élan qu'on avait en entrant.
# Les réussites déjà faites sont GARDÉES : la boucle redonne de la place pour
# finir, elle ne punit pas (3 réussites au total, pas forcément d'affilée).
func _loop_back() -> void:
	_jumped = false
	_stroke = 0.0
	_player.teleport_to(_start_point(workshops[_index]), _loop_velocity())
	# [TUTO 2.5] nouvel essai : les invites reprennent depuis le début, et la
	# démo du fantôme rejoue (plus lentement) après « Encore ! »
	_prompt_i = 0
	_miss_t = 0.0
	_replay_pending = not record_mode


func _start_point(w: Dictionary) -> Vector2:
	var x: float = w.x0 + 150.0
	return Vector2(x, generator.surface_y(x) - 40.0)


func _loop_velocity() -> Vector2:
	return Vector2(_entry_speed, 0.0)


# Bouton « Passer » : visible après assez d'échecs (ou si le tuto est déjà connu).
func _update_skip() -> void:
	var limit: int = KID_FAILS_BEFORE_SKIP if Settings.kid_mode else FAILS_BEFORE_SKIP
	var on := false
	# [GRAPPIN AUTO 2.42] « laisse le dojo comme il est, mais on pourra le
	# passer si l'option est activée » (équipe, 21/12) : avec le grappin
	# automatique, « Passer » est là tout de suite (l'auto, lui, ne joue pas
	# dans le dojo : voir HookAuto._allowed)
	var auto_hook: bool = Settings.hook_auto != Settings.HOOK_AUTO_OFF
	if _index < 0:
		on = _done_before or auto_hook
	elif not _completed:
		on = _done_before or _fails >= limit or auto_hook
	bubble.set_skip_visible(on, _index < 0)


func _on_skip() -> void:
	if _final_started or _player == null or _player._respawning:
		return
	_abort_demo()   # [TUTO 2.5] démo en cours : on l'arrête tout de suite
	_replay_pending = false
	var target: Vector2
	# [TUTO 2.10] piste au fur et à mesure : on pose ce qui manque, au bout
	# (la copie d'un essai raté, si elle était posée, est simplement sautée)
	_retry = null
	_decide_t = -1.0
	if generator.lazy:
		if (_index < 0 and _done_before) or _index + 1 >= workshops.size():
			final_x = generator.build_final()
		elif workshops[_index + 1].x0 == INF:
			workshops[_index + 1] = generator.build_workshop(workshops[_index + 1], 0, _label(_index + 1, 0))
		_next_built_for = _index
	if _index < 0 and _done_before:
		# tuto déjà connu : directement juste avant la course finale
		target = Vector2(final_x - 500.0, generator.surface_y(final_x - 500.0) - 40.0)
		_index = workshops.size() - 1
		_completed = true
	elif _index + 1 < workshops.size():
		var nx: float = workshops[_index + 1].x0 + 40.0
		target = Vector2(nx, generator.surface_y(nx) - 40.0)
		_completed = true   # pas de boucle sur l'atelier passé
	else:
		target = Vector2(final_x - 500.0, generator.surface_y(final_x - 500.0) - 40.0)
		_completed = true
	print("[TUTO] atelier passé")
	prompt.cancel()   # [TUTO 1.55]
	counter.set_goal("", 0)
	bubble.set_skip_visible(false)
	_player.teleport_to(target, Vector2(maxf(_entry_speed, 900.0), 0.0))


func _start_final() -> void:
	_final_started = true
	if _player != null and "focus_point" in _player.camera:
		_player.camera.focus_point = null   # [TUTO 1.55]
	prompt.cancel()   # [TUTO 1.55]
	counter.set_goal("", 0)
	RaceManager.start_tutorial_final()
	# [DOJO 2.23] épreuve d'une ceinture : sans aide, compteur des accroches
	if generator.dojo_belt != "":
		_trial_count = 0
		# [ÉPREUVE 2.28] « TROUS » et « 5 trous, sans aide. » (avant : « ACCROCHES »,
		# « 5 balanciers, sans tomber. »)
		counter.set_goal("TROUS", generator.trial_holes.size())
		bubble.cheer()
		bubble.say("ÉPREUVE", "%d trous. Cette fois, seul." % generator.trial_holes.size())
		bubble.set_skip_visible(false)
		stage.hide_tracker()
		stage.big("À toi" + "\u202f" + "!", "sans aide", 1.1, TutoStage.GREEN)
		_final_hide_at = 4.0
		return
	# on retient que le tuto a été fait (les ateliers deviennent « passables »)
	var cfg := ConfigFile.new()
	cfg.load(RaceManager.CONFIG_PATH)
	cfg.set_value(DONE_SECTION, "done", true)
	cfg.save(RaceManager.CONFIG_PATH)
	var gold := RaceManager.format_time(RaceManager.gold_time) if not Settings.is_chill() else ""
	# [TUTO 2.18] toujours en Chill (pas de chrono) : texte sans chrono
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°5-6, plus de NOSE ni de chrono (tuto toujours en Chill depuis la 2.18)
	#   avant : « ("C'est parti ! " if Settings.is_chill() else "Le chrono est parti ! ") + "Pump, sauts,… »
	var text := "Montre-moi ce que tu as appris."
	if gold != "":
		text += "  Or : " + gold
	bubble.cheer()
	bubble.set_top(0.0 if Settings.is_chill() else 92.0)   # sous le chrono (sauf en Chill : pas de chrono)
	bubble.say("COURSE FINALE", text)
	bubble.set_skip_visible(false)
	# [TUTO 2.5] « GO ! » en grand (après « 3, 2, 1… »), le temps de l'or dessous ;
	# le repère des ateliers laisse la place au chrono
	stage.hide_tracker()
	stage.big("C'est parti" + "\u202f" + "!", ("Or " + gold) if gold != "" else "", 1.1, TutoStage.GREEN)
	# la bulle laisse la place au chrono au bout de quelques secondes
	_final_hide_at = 4.0


# =============================================================================
#  [TUTO 1.55] Invites « Appuie sur… » au moment du geste (ActionPrompt)
# -----------------------------------------------------------------------------
#  À chaque image (jeu non figé), on regarde si la prochaine invite de
#  l'atelier a trouvé son moment (_prompt_ready). Si oui, ActionPrompt fige
#  le jeu et montre le bouton ; quand le joueur appuie, `done` arrive et on
#  passe à l'invite suivante. Une invite dont le bouton est DÉJÀ tenu (le
#  joueur fait déjà le geste) est sautée sans figer.
# =============================================================================
func _update_prompts(delta := 0.0) -> void:
	if _final_started or _index < 0 or _completed or not _prompts_on:
		return
	if _player._respawning or get_tree().paused:
		return
	var list: Array = workshops[_index].get("prompts", [])
	if _prompt_i >= list.size():
		return
	var p: Dictionary = list[_prompt_i]
	# [DOJO 2.23] invite liée à une zone (« zone:downs:1 ») ou à une crevasse
	# (« gap:2 ») déjà derrière Pinpouin : on passe à la suivante (sinon elle
	# attendrait un moment qui ne reviendra plus et bloquerait les autres)
	if _moment_passed(String(p.when), workshops[_index]):
		if prompt.is_active():
			prompt.miss()
		_prompt_i += 1
		_miss_t = 0.0
		return
	# [TUTO 2.5] invite en cours au GRAND RALENTI : le jeu continue, le moment
	# peut passer (tremplin derrière, déjà au sol…). Après MISS_GRACE s (temps
	# du jeu) hors du moment, l'invite s'efface ; elle reviendra au prochain
	# bon moment (tremplin suivant, ou nouvel essai).
	if prompt.is_active():
		if _prompt_ready(String(p.when), workshops[_index]):
			_miss_t = 0.0
		else:
			_miss_t += delta
			if _miss_t >= MISS_GRACE:
				_miss_t = 0.0
				print("[TUTO] invite ratée (moment passé) : ", p.action, " (", p.when, ")")
				prompt.miss()
		return
	# [TUTO 2.5] geste impossible avec les commandes actuelles (ex. tourner en
	# mode enfant tactile : pas de joystick) : on n'attend pas au ralenti
	if not GestureArt.doable(String(p.action)):
		_prompt_i += 1
		return
	# [TUTO 1.56b] geste déjà fait en avance : on ne le redemande pas
	if _already_done(p):
		print("[TUTO] invite sautée (déjà fait) : ", p.action, " (", p.when, ")")
		_prompt_i += 1
		return
	if not _prompt_ready(String(p.when), workshops[_index]):
		return
	var mode: String = p.get("mode", "press")
	if mode == "press" and Input.is_action_pressed(p.action) and String(p.when) != "on_feet":
		_prompt_i += 1   # il le fait déjà : pas besoin de figer
		return
	if mode == "release" and not Input.is_action_pressed(p.action):
		_prompt_i += 1   # déjà relâché
		return
	print("[TUTO] invite ", p.action, " (", p.when, ")")
	# [1.55d] cheminée : tourner Pinpouin vers la prise montrée (ActionPrompt.face_dir)
	prompt.face_dir = 0
	if String(p.when).begins_with("aim_swing:"):
		var tt = _target(workshops[_index], String(p.when).substr(10))
		if tt != null:
			prompt.face_dir = 1 if tt.x > _player.global_position.x else -1
	# [TUTO 2.5] le geste dessiné : garder ? étape ①②③ ? endroit à toucher (grappin) ?
	_miss_t = 0.0
	var extra := {"hold": p.get("hold", false), "step": p.get("step", 0), "target": _gesture_target(p),
		"sustain": String(p.when) in SUSTAIN_MOMENTS,
		"deep": String(p.when).begins_with("aim")}   # viser une prise : ralenti profond
	if String(p.when) in SHORT_MOMENTS:
		extra["scale"] = SHORT_SLOW_SCALE              # moment court : ralenti plus fort
	# [TUTO 2.10] copie facilitée : ralenti encore plus fort (plus de temps pour le geste)
	var ease: int = int(workshops[_index].get("ease", 0))
	if ease > 0:
		var base: float = float(extra.get("scale", ActionPrompt.DEEP_SLOW_SCALE if extra.deep else ActionPrompt.SLOW_SCALE))
		extra["scale"] = base * (1.0 - EASE_SLOW * ease)
	# [DOJO 2.21] texte seul (ni ralenti, ni geste dessiné) avant DEMO_AFTER_FAILS ratés
	extra["text_only"] = not _full_help()
	# [DOJO 2.23] « slow » : ralenti même en texte seul (1re montée, 1re
	# descente de bosse) ; « nokey » : le texte seul, sans la touche dessinée
	extra["slow"] = bool(p.get("slow", false))
	extra["no_key"] = bool(p.get("nokey", false)) and not _full_help()
	extra["sub"] = String(p.get("sub", ""))   # [CEINTURE 2.26] sous-titre (à quoi sert le geste)
	prompt.show_prompt(p.action, p.text, mode, p.get("freeze", true), extra)


## [TUTO 2.5] Point du monde à TOUCHER pour une invite du grappin (tactile) :
## la prise visée (aim:…), ou le plafond en avant, en haut (atelier grappin).
func _gesture_target(p: Dictionary):
	if String(p.action) != "hook" or String(p.get("mode", "press")) == "release":
		return null
	var when := String(p.when)
	if when.begins_with("aim:"):
		return _target(workshops[_index], when.substr(4))
	if when.begins_with("aim_swing:"):
		return _target(workshops[_index], when.substr(10))
	if when == "wave_apex":
		return _target(workshops[_index], "wave")   # [CEINTURE 2.27] le bloc au-dessus du replat
	# plafond : un rayon à 45° vers l'avant, en haut
	var from: Vector2 = _player.global_position
	var to: Vector2 = from + Vector2(900.0 * float(_player.facing), -900.0)
	var q := PhysicsRayQueryParameters2D.create(from, to, 2, [_player.get_rid()])
	var hit: Dictionary = _player.get_world_2d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else null


# [TUTO 1.55] Falaises : la caméra garde dans le cadre la prise du mur à
# grimper (AdaptiveCamera.focus_point), depuis un peu avant le mur jusqu'à ce
# que Pinpouin soit passé au-dessus. Partout ailleurs : rien (null).
func _update_camera_focus() -> void:
	var cam = _player.camera
	if cam == null or not "focus_point" in cam:
		return
	# [CAMÉRA TUTO 2.37] second point remis à zéro à chaque image (seuls les
	# ateliers à bloc le reposent ci-dessous, avec l'autre bord du trou)
	if "focus_point2" in cam:
		cam.focus_point2 = null
	var focus = null
	if not _final_started and _index >= 0 and workshops[_index].has("chimney_left"):
		# [TUTO 1.55d] cheminée : la prochaine prise au-dessus de Pinpouin
		var wc: Dictionary = workshops[_index]
		var py: float = _player.global_position.y
		if _player.global_position.x > wc.chimney_left - 1600.0:
			for k in range(1, 6):
				var t = wc.targets.get("c%d" % k, null)
				if t == null:
					continue
				if _player.chain.hooked and _player.chain.tip.distance_to(t) < 150.0:
					continue   # celle où il est accroché : on regarde la suivante
				if t.y < py - 60.0:
					focus = t
					break
		cam.focus_point = focus
		return
	# [CEINTURE 2.26] atelier GRAPPIN : le plafond est monté à 800 px ; vu au
	# bot, il sortait de l'écran par le haut au moment de « Accroche ». La
	# caméra garde un point du plafond (400 px devant Pinpouin) dans le cadre,
	# du tremplin jusqu'à l'accroche.
	# [CEINTURE 2.27] VAGUE, BALANÇOIRE, SAUT DE L'ANGE : la caméra garde le
	# bloc dans le cadre de l'entrée de l'atelier jusqu'à la réussite
	# [CAMÉRA TUTO 2.37] le BALANCIER aussi (avant, sa prise n'était cadrée
	# qu'au dernier moment ; sur téléphone on ne la voyait pas arriver)
	if not _final_started and _index >= 0 and String(workshops[_index].get("key", "")) in ["swing", "wave", "giant", "dive"]:
		var wb: Dictionary = workshops[_index]
		var tb = _target(wb, String(wb.key))
		var pxb: float = _player.global_position.x
		if tb != null and not _completed and pxb > float(wb.x0) + 300.0 and pxb < tb.x + 1200.0:
			cam.focus_point = tb
			# [CAMÉRA TUTO 2.37] et l'autre bord du trou (où l'on se pose) :
			# le cadre reste large jusqu'au bout, on voit où lâcher
			cam.focus_point2 = _gap_focus(pxb)
		else:
			cam.focus_point = null
			cam.focus_point2 = null
		return
	if not _final_started and _index >= 0 and workshops[_index].has("roof_y"):
		var wr: Dictionary = workshops[_index]
		var pxr: float = _player.global_position.x
		var rs0: float = float(wr.roof_start)
		if pxr > rs0 - 900.0 and pxr < rs0 + 1500.0 and not _completed:
			cam.focus_point = Vector2(pxr + 400.0, float(wr.roof_y))
		else:
			cam.focus_point = null
		return
	if not _final_started and _index >= 0 and workshops[_index].has("cliff_faces"):
		var w: Dictionary = workshops[_index]
		var px: float = _player.global_position.x
		if _player.chain.hooked:
			# accroché : on garde dans le cadre la prise où tient le grappin
			var best := INF
			for key in w.targets:
				var dd: float = w.targets[key].distance_to(_player.chain.tip)
				if dd < best and dd < 300.0:
					best = dd
					focus = w.targets[key]
			cam.focus_point = focus
			return
		for i in w.cliff_faces.size():
			var face: float = w.cliff_faces[i]
			# déjà monté sur ce mur (posé sur la marche ou le dessus : la
			# marche descend un peu, d'où la marge de 80 px) -> mur suivant
			var passed: bool = px > face + 40.0 and _player.global_position.y < w.cliff_tops[i] + 80.0
			if px > face - 1600.0 and not passed:
				focus = w.targets.get("hold%d" % (i + 1), null)
				break
	# [CAMÉRA TUTO 2.37] partout ailleurs dans le tuto : en arrivant sur un
	# trou, on cadre aussi l'autre bord (on voit où il faut sauter)
	if focus == null:
		focus = _gap_focus(_player.global_position.x)
	cam.focus_point = focus


## [CAMÉRA TUTO 2.37] Demande de l'équipe : « dans le tuto, règle la caméra
## pour qu'elle montre ce que le joueur doit faire, pour que sur mobile on
## comprenne ce qui se passe ». Du moment où le trou va arriver (GAP_LOOK px
## avant son bord) jusqu'à ce qu'il soit franchi, la caméra garde dans le
## cadre le point où l'on se pose de l'autre côté. Le zoom de la caméra est
## lissé (ressort) et ne se resserre qu'après coup : pas de « yoyo ».
const GAP_LOOK := 1300.0
func _gap_focus(px: float):
	for g in generator.gaps:
		var x0: float = float(g.x)
		var x1: float = x0 + float(g.len)
		if px > x0 - GAP_LOOK and px < x1 + 50.0:
			var land_x: float = x1 + 200.0
			return Vector2(land_x, generator.surface_y(land_x))
	return null


# =============================================================================
#  [TUTO 1.56b] Le joueur a déjà fait le geste, en avance
# -----------------------------------------------------------------------------
#  Retour de l'équipe : « des fois le jeu redemande de faire l'action parce
#  que le joueur l'a faite de manière anticipée ». Exemple : il saute AVANT le
#  bord du tremplin ; l'invite « saute au bord ! » attendait le bord… du
#  tremplin suivant, et redemandait un saut déjà fait. Maintenant, si le
#  geste de l'invite en attente est déjà fait (ou en train d'être fait), on la
#  saute sans rien afficher, et on passe à la suivante (celle du même saut).
# =============================================================================
func _already_done(p: Dictionary) -> bool:
	var when := String(p.when)
	var st = _player._states.current
	var ground: bool = _player.is_on_ground
	# rotation « vers l'avant » positive, quel que soit le sens de la glisse
	var tilt: float = _player.rotation * float(_player.facing)
	match String(p.action):
		"jump":
			# déjà en l'air après un saut (ou lancé par le tremplin)
			if when == "lip":
				# parti du tremplin ([TUTO 2.5] … vraiment : juste après le bord d'un
				# tremplin, pas un petit rebond sur une bosse après un atterrissage)
				if ground or _air_t <= 0.1:
					return false
				for lip in generator.ramp_lips(workshops[_index].x0, workshops[_index].x1):
					if _player.global_position.x > lip and _player.global_position.x - lip < 900.0:
						return true
				return false
			if when == "before_gap" or when.begins_with("gap:"):
				return not ground   # [DOJO 2.21] déjà en l'air avant le trou
			return _jumped or st == _player._states.jumping         # atelier saut : déjà sauté
		"trix":
			return st == _player._states.trixing
		"rotate_trigo":
			if when == "on_feet":
				return _player.landing.manual_time > 0.0   # [TUTO 2.5] MANUAL déjà commencé
			if when == "land_crash":
				return absf(_player.rotation) > deg_to_rad(90.0)   # déjà presque sur le dos
			# [TUTO 2.5] … ET tenu : un saut de tremplin relève un peu le bec tout
			# seul (vu au bot : invite sautée, puis Pinpouin se redressait)
			return not ground and tilt < -deg_to_rad(25.0) and Input.is_action_pressed("rotate_trigo")   # bec déjà relevé
		"rotate_horaire":
			return not ground and tilt > deg_to_rad(25.0) and Input.is_action_pressed("rotate_horaire")   # bec déjà en avant
		"hook":
			if String(p.get("mode", "press")) != "press":
				return false
			# déjà accroché À LA PRISE visée (ou au plafond de l'atelier
			# grappin) : pas la peine de le redemander. (Pas « accroché tout
			# court » : juste après un « lâche ! », le grappin tient encore une
			# image, et l'invite suivante était sautée à tort.)
			if not _player.chain.hooked:
				return false
			if when.begins_with("aim:"):
				var t = _target(workshops[_index], when.substr(4))
				# [CEINTURE 2.26] bloc du balancier : gros bloc de glace, le crochet
				# tient souvent à plus de 200 px de son centre (vu au bot « élève » :
				# accroché au bloc, l'invite « Accroche » attendait pour toujours
				# et les invites du balancier ne venaient jamais) -> 400 px
				var lim := 400.0 if when in ["aim:swing", "aim:giant", "aim:dive"] else 200.0   # [CEINTURE 2.27] blocs des nouveaux ateliers
				return t != null and _player.chain.tip.distance_to(t) < lim
			if when == "wave_apex":
				# [CEINTURE 2.27] VAGUE : déjà accroché au bloc
				var tw = _target(workshops[_index], "wave")
				return tw != null and _player.chain.tip.distance_to(tw) < 400.0
			return when == "under_roof" or when == "roof_apex"   # [CEINTURE 2.26]
		"pump":
			# [DOJO 2.23] « Lâche ! » (mode release) : déjà fait = ne pompe pas
			# (on lit la TOUCHE : en montée, le PUMP tenu ne fait rien depuis la
			# 2.15, l'état n'est donc pas « PUMPING » même touche enfoncée)
			if String(p.get("mode", "press")) == "release":
				return not Input.is_action_pressed("pump")
			return st.sub_state_name == "PUMPING"
	return false


func _on_prompt_done() -> void:
	# [TUTO 1.55b] choix de l'équipe : après l'action, la bulle redit le
	# geste en cours en UNE phrase courte (`after` de l'invite), qui
	# s'efface ensuite comme les autres textes
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°1
	#   avant : « var title := "PINPOUIN" »
	var title := "LE MAÎTRE"
	var after := ""
	if _index >= 0 and not _final_started:
		var w: Dictionary = workshops[_index]
		var list: Array = w.get("prompts", [])
		if _prompt_i < list.size():
			after = list[_prompt_i].get("after", "")
		title = "ATELIER %d / %d · %s" % [_index + 1, workshops.size(), w.title]
	elif _index < 0:
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°4
		#   avant : « "Garde {move_right} enfoncé : on y va !" »
		after = "Tiens {move_right} pour avancer."   # invite « avance » de l'accueil
		stage.burst("C'est parti !", _player)   # [TUTO 2.5] accueil réussi
		after = ""
	if after != "" and not _completed:
		bubble.say(title, after)
		prompt.linger(after)   # [TUTO 2.5] le petit mot reste un instant près de Pinpouin
	_prompt_i += 1


# Le moment de l'invite est-il venu ? (voir la liste dans BateauGenerator)
func _prompt_ready(when: String, w: Dictionary) -> bool:
	var pos: Vector2 = _player.global_position
	var vel: Vector2 = _player._velocity
	var ground: bool = _player.is_on_ground
	var st = _player._states.current
	var trixing: bool = st == _player._states.trixing
	if when.begins_with("aim:"):
		# prise devant, sur la ligne à 45° du grappin « par défaut »
		var t = _target(w, when.substr(4))
		return t != null and not _player.chain.hooked and not _player.chain.flying and _on_aim_line(pos, t)
	if when.begins_with("aim_swing:"):
		# [TUTO 1.55d] cheminée : accroché à une prise (ou en l'air), en train
		# d'aller VERS la prise suivante (le grappin relancé part du côté où
		# Pinpouin regarde), et cette prise est dans l'axe à 45°
		var t4 = _target(w, when.substr(10))
		if t4 == null or _player.chain.flying:
			return false
		if _player.chain.hooked and _player.chain.tip.distance_to(t4) < 150.0:
			return false   # déjà accroché à celle-là
		# en train d'aller vers la prise, ou presque immobile (pendu) : le
		# tuto tournera Pinpouin vers elle au moment de l'appui (face_dir)
		var side := signf(t4.x - pos.x)
		return (vel.x * side > 30.0 or vel.length() < 80.0) and _on_aim_line(pos, t4, side)
	if when.begins_with("turn:"):
		# [TUTO 1.55d] cheminée : accroché, il faut partir de l'autre côté
		# (vers la prise suivante) et Pinpouin n'y va pas encore
		var t5 = _target(w, when.substr(5))
		if t5 == null or not _player.chain.hooked or _player.chain.tip.distance_to(t5) < 150.0:
			return false
		return _hooked_t > 0.4 and vel.x * signf(t5.x - pos.x) < 60.0
	if when.begins_with("zone:"):
		# [DOJO 2.23] « zone:downs:k » / « zone:ups:k » : au sol, au début de la
		# k-ième descente (en descendant) ou montée (en montant)
		var zp: PackedStringArray = when.split(":")
		var zl: Array = w.get(zp[1], [])
		var zk := int(zp[2])
		if zk >= zl.size() or not ground:
			return false
		var za: float = float(zl[zk][0])
		var zb: float = float(zl[zk][1])
		var early: float = minf(500.0, (zb - za) * 0.6)
		if pos.x < za or pos.x > za + early:
			return false
		return vel.y > 20.0 if zp[1] == "downs" else vel.y < -20.0
	if when.begins_with("gap:"):
		# [DOJO 2.23] k-ième crevasse : au sol, juste avant le bord
		var gk := int(when.substr(4))
		var hl: Array = w.get("holes", [])
		if gk >= hl.size():
			return false
		var hx0: float = float(hl[gk].x)
		return ground and pos.x < hx0 and hx0 - pos.x < LIP_WINDOW + 120.0
	if when.begins_with("over:"):
		# accroché, et au-dessus du n-ième mur de la falaise (on peut lâcher)
		var n := int(when.substr(5)) - 1
		if not w.has("cliff_faces") or n >= w.cliff_faces.size():
			return false
		var top_x: float = w.get("cliff_face_tops", w.cliff_faces)[n]   # [1.55c] haut de la paroi
		return _player.chain.hooked and pos.x > top_x + 40.0 and pos.y < w.cliff_tops[n] - 30.0
	match when:
		"start":
			return true
		"in_trick":
			# [TUTO 2.5] COMBO : pendant la figure (la vrille peut se faire en même temps)
			return trixing and not ground and _air_t > 0.2
		"on_feet":
			# [TUTO 2.5] MANUAL : debout sur les pattes après une TAIL, posé depuis
			# un petit moment, pas encore en équilibre arrière
			return ground and _ground_t > 0.25 and _player.landing.ride_pose == "feet" \
					and _player.landing.manual_time <= 0.0
		"ground":
			return ground and pos.x > w.x0 + 400.0
		"ground_descent":
			return ground and pos.x > w.x0 + 400.0 and vel.y > 20.0
		"before_bump":
			# [DOJO 2.21] LA BOSSE : au sol, dans les 1 400 px avant le pied de la bosse
			return ground and w.has("bump_x0") and pos.x < float(w.bump_x0) and float(w.bump_x0) - pos.x < 1400.0
		"before_gap":
			# [DOJO 2.21] PETIT TROU : au sol, juste avant le bord
			return ground and w.has("hole_xy") and pos.x < float(w.hole_xy.x) and float(w.hole_xy.x) - pos.x < LIP_WINDOW + 120.0
		"lip":
			# au sol, juste avant le bord d'un tremplin de l'atelier
			if not ground:
				return false
			# [TUTO 2.5] 160 -> LIP_WINDOW (200) px : au ralenti, on voit le bord
			# arriver, et on a le temps d'appuyer avant qu'il soit passé
			for lip in generator.ramp_lips(w.x0, w.x1):
				if pos.x < lip and lip - pos.x < LIP_WINDOW:
					return true
			return false
		"takeoff":
			return not ground and _air_t > 0.1 and vel.y < 0.0 and not _player.chain.hooked
		"land_crash":
			# atelier « chute » : assez tôt pour tourner jusque sur le dos
			# (~370°/s en tenant la rotation : 0,45 s ≈ 165°)
			if ground or vel.y <= 0.0 or _air_t < 0.3:
				return false
			return _time_to_ground() < 0.6   # [TUTO 2.5] 0,45 -> 0,6 s : au ralenti, on réagit un peu après l'apparition
		"after_trick":
			# [BEAK RIDE 1.99] atelier COMBO : la figure est finie, encore en
			# l'air avec assez de temps pour un tour (vrille) avant le sol
			if ground or trixing or _air_t < 0.35:
				return false
			return _time_to_ground() > 0.9
		"land_soon":
			# en l'air, en train de redescendre, sol tout proche (et la figure
			# finie : on ne penche pas pendant une figure)
			if ground or vel.y <= 0.0 or trixing or _air_t < 0.3:
				return false
			return _time_to_ground() < PROMPT_LAND_SOON
		"roof_apex":
			# [CEINTURE 2.26] au SOMMET du saut du tremplin, sous le plafond
			# (montée presque finie : vitesse verticale > -150 px/s), ou, s'il a
			# raté le tremplin, au sol sous le plafond (comme under_roof avant)
			var rs: float = float(w.get("roof_start", generator.roof_start))
			if pos.x < rs - 400.0 or pos.x > rs + float(w.get("roof_length", generator.roof_length)):
				return false
			if not ground:
				return vel.y > -150.0 and vel.y < 250.0 and _air_t > 0.2
			return pos.x > rs + 300.0
		"swing_down":
			# [CEINTURE 2.26] accroché au bloc du balancier, encore AVANT d'être
			# passé dessous, et en train de descendre : « Tiens ▶ »
			var t4 = _target(w, _swing_key(w))
			return t4 != null and _player.chain.hooked and _player.chain.tip.distance_to(t4) < 400.0 \
					and pos.x < t4.x - 120.0 and vel.y > 60.0
		"swing_bottom":
			# [CEINTURE 2.26] au BAS de l'arc (zone où le PUMP du balancier agit,
			# HookingInAirState.SWING_PUMP_ZONE : ~45° de la verticale)
			var t5 = _target(w, _swing_key(w))
			if t5 == null or not _player.chain.hooked or _player.chain.tip.distance_to(t5) > 400.0:
				return false
			var rd: Vector2 = (pos - _player.chain.tip).normalized()
			# vrai bas de l'arc (±23°, comme la zone jaune du schéma) : avec la
			# zone du PUMP (±45°), « Pompe en bas » arrivait juste après
			# « Tiens ▶ », encore dans la descente (vu au bot « élève »)
			return rd.y > 0.92 and pos.x < t5.x + 60.0
		"wave_descent":
			# [CEINTURE 2.27] VAGUE : au sol, dans la descente avant le quart de pipe
			return ground and w.has("desc") and pos.x > float(w.desc[0]) and pos.x < float(w.desc[1]) and vel.y > 0.0
		"wave_apex":
			# [CEINTURE 2.27] VAGUE : monté dans le quart de pipe (au moins 150 px
			# au-dessus de son pied) et il ne monte presque plus (ou il est déjà
			# au-dessus de la lèvre, en l'air) : « Accroche » au ralenti
			if not w.has("pipe_x0") or _player.chain.hooked or _player.chain.flying:
				return false
			var lipw: Vector2 = w.lip
			if pos.x < float(w.pipe_x0) + 150.0 or pos.x > lipw.x + 700.0:
				return false
			return pos.y < float(w.pipe_y) - 150.0 and vel.y > -350.0
		"wave_over":
			# [CEINTURE 2.27] VAGUE : accroché, au-dessus du replat : « Lâche ! »
			var lipo: Vector2 = w.get("lip", Vector2.INF)
			return _player.chain.hooked and pos.x > lipo.x + 30.0 and pos.y < lipo.y - 20.0
		"giant_over":
			# [CEINTURE 2.27] BALANÇOIRE : accroché, monté au-dessus du replat de
			# sortie, en allant vers lui : « Lâche ! »
			# (vu au bot : la corde n'a pas toujours la longueur prévue, selon
			# l'endroit où l'on s'accroche ; on regarde donc où il retomberait :
			# lâché maintenant, se poserait-il sur le replat ?)
			return _player.chain.hooked and w.has("exit_y") and vel.x > 50.0 and vel.y < 0.0 \
					and _lands_on_ledge(float(w.lip_x) + 60.0, float(w.exit_y))
		"under_roof":
			return ground and pos.x > float(w.get("roof_start", generator.roof_start)) + 300.0   # [TUTO 2.10] plafond de CET atelier
		"hooked":
			return _player.chain.hooked and _hooked_t > 0.25
		"swing_release":
			# accroché au bloc du balancier, passé dessous, et on remonte
			# ET, lâché maintenant, il retomberait bien de l'autre côté du trou
			# (trajectoire simple : gravité seule)
			var t3 = _target(w, _swing_key(w))   # [TUTO 2.10] bloc de CET atelier
			# [CEINTURE 2.26] … et dans la zone rose du coup de fouet (vitesse
			# montante, au moins hook_whip_min_deg au-dessus de l'horizontale) :
			# lâché sur l'invite = coup de fouet.
			var ang: float = rad_to_deg(atan2(-vel.y, absf(vel.x)))
			# [GRAPPIN 2.43] sans coup de fouet (défaut), plus d'angle minimum :
			# « Lâche ! » dès que, lâché maintenant, il passe l'autre bord.
			var ang_ok: bool = (not _player.whip_on()) or ang >= _player.hook_whip_min_deg + 3.0
			return t3 != null and _player.chain.hooked and pos.x > t3.x + 150.0 and vel.y < -50.0 \
					and _clears_far_edge() and ang_ok
	return false


## [CEINTURE 2.27] Nom de la prise « balancier » de l'atelier : "swing"
## (BALANCIER), "giant" (BALANÇOIRE GÉANTE), "dive" (SAUT DE L'ANGE). Les
## invites swing_down / swing_bottom / swing_release servent aux trois.
func _swing_key(w: Dictionary) -> String:
	return String(w.get("swing_key", "swing"))


# Prise `name` de l'atelier (falaises) ou du niveau (balancier).
func _target(w: Dictionary, name: String):
	var t = w.get("targets", {}).get(name, null)
	if t == null:
		t = generator.targets.get(name, null)
	return t


# La prise `t` est-elle devant Pinpouin, sur la ligne à 45° vers le haut
# (direction du grappin lancé sans viser : Espace, bouton manette, bouton
# tactile GRAPPIN), et à portée (Chain.distance_max = 1200 px) ?
func _on_aim_line(pos: Vector2, t: Vector2, side := 0.0) -> bool:
	# side : côté du tir (0 = celui où Pinpouin regarde)
	var dx: float = (t.x - pos.x) * (side if side != 0.0 else float(_player.facing))
	var dy: float = pos.y - t.y
	return dx > 0.0 and dy > 0.0 and absf(dx - dy) < PROMPT_AIM_TOL and dx * 1.414 < 1150.0


# [TUTO 1.55] Lâché maintenant, Pinpouin passerait-il AU-DESSUS du bord
# d'arrivée du balancier ? (trajectoire simple, gravité seule, avec une
# marge : le bord d'arrivée est 200 px plus haut que le départ, et l'air
# freine un peu). Sert à dire « lâche ! » au bon moment.
func _clears_far_edge() -> bool:
	var p: Vector2 = _player.global_position
	var v: Vector2 = _player._velocity
	var w: Dictionary = workshops[_index]
	var hole_end: float = w.hole_xy.y if w.has("hole_xy") else generator.hole_end()   # [TUTO 2.10] trou de CET atelier
	var edge_x: float = hole_end + 60.0
	var edge_y: float = generator.surface_y(hole_end + 60.0)
	var step := 0.02
	for k in range(200):
		v.y += _player.gravity * step
		p += v * step * 0.97
		if p.x >= edge_x:
			return p.y < edge_y - 70.0
		if v.y > 0.0 and p.y > edge_y + 300.0:
			return false
	return false


## [CEINTURE 2.27] Lâché maintenant (trajectoire simple, gravité seule, un peu
## d'air), Pinpouin redescendrait-il à la hauteur `ledge_y` AU-DELÀ de x_min ?
## (et en passant au-dessus : il doit d'abord monter plus haut que ledge_y).
func _lands_on_ledge(x_min: float, ledge_y: float) -> bool:
	var p: Vector2 = _player.global_position
	var v: Vector2 = _player._velocity
	var step := 0.02
	var above := p.y < ledge_y - 40.0
	for k in range(250):
		v.y += _player.gravity * step
		p += v * step * 0.97
		if p.y < ledge_y - 40.0:
			above = true
		if v.y > 0.0 and p.y >= ledge_y - 35.0:
			return above and p.x > x_min
	return false


# Temps avant de toucher le sol (trajectoire simple : gravité seule), en s ;
# 9 s si rien en dessous dans les 1,5 s.
func _time_to_ground() -> float:
	var space = _player.get_world_2d().direct_space_state
	var p: Vector2 = _player.global_position
	var v: Vector2 = _player._velocity
	var step := 0.03
	for k in range(50):
		var nv := v + Vector2(0, _player.gravity * step)
		var np := p + nv * step
		var q := PhysicsRayQueryParameters2D.create(p, np + Vector2(0, 30), 2, [_player.get_rid()])
		if not space.intersect_ray(q).is_empty():
			return k * step
		p = np
		v = nv
	return 9.0


# =============================================================================
#  [TUTO 2.5] Démo du fantôme : « Regarde ! » -> « À toi ! »
# -----------------------------------------------------------------------------
#  En entrant dans un atelier (et après un échec, plus lentement), le vrai
#  Pinpouin est TENU à l'entrée (process_mode DISABLED, à moitié transparent),
#  un fantôme (TutoGhost) rejoue l'enregistrement de l'atelier, la caméra le
#  suit et les boutons s'allument quand il appuie (TutoStage.light, avec le
#  verbe de l'invite correspondante près de lui). Toucher l'écran (ou une
#  touche, un bouton de manette) passe la démo. À la fin : « À toi ! », la
#  caméra revient au joueur, et on lui rend la main.
#  Sans enregistrement pour cet atelier (fichier absent, outil d'enregistrement
#  en cours) : « À toi ! » directement.
# =============================================================================
func _load_demos() -> void:
	if record_mode or not FileAccess.file_exists(DEMOS_PATH):
		return
	var txt := FileAccess.get_file_as_string(DEMOS_PATH)
	var data = JSON.parse_string(txt)
	if data is Dictionary:
		_demos = data
		print("[TUTO] démos chargées : ", _demos.size())


## Tient le joueur (démo) ou lui rend la main.
func _hold_player(on: bool) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if on and _held_mode < 0:
		_held_mode = _player.process_mode
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		_player.modulate.a = 0.35   # on voit qu'il attend (le fantôme est la vedette)
	elif not on and _held_mode >= 0:
		_player.process_mode = _held_mode
		_held_mode = -1
		_player.modulate.a = 1.0


## Lance la démo : `slow` = rejouée après un échec ; `delay` = « Encore ! » seul d'abord.
func _begin_demo(slow: bool, delay: float) -> void:
	if _index < 0 or _final_started:
		return
	prompt.cancel()
	_demo_slow = slow
	_demo_phase = "wait"
	_hold_player(true)
	if delay > 0.0:
		get_tree().create_timer(delay, false).timeout.connect(_launch_ghost)
	else:
		_launch_ghost()


func _launch_ghost() -> void:
	if _demo_phase != "wait":
		return
	var w: Dictionary = workshops[_index]
	var d = _demos.get(w.key, null)
	if d == null or _player == null:
		_go_phase()   # pas de démo enregistrée : « À toi ! » directement
		return
	var cam: Camera2D = _player.camera
	var dur: float = float(d.s[d.s.size() - 1][0]) if d.has("s") and not d.s.is_empty() else 0.0
	# après un échec : plus lent (mais pas interminable pour les longs ateliers)
	var spd := 1.0
	if _demo_slow:
		spd = 0.55 if dur < 7.0 else 0.8
	_ghost = TutoGhost.new()
	generator.add_child(_ghost)
	_ghost.pressed.connect(_on_ghost_pressed)
	_ghost.finished.connect(_go_phase)
	# [TUTO 2.10] la démo a été enregistrée sur l'atelier posé ailleurs : on la
	# décale jusqu'à cet atelier (même forme, posé plus loin / plus bas)
	var shift := Vector2.ZERO
	if d.has("o") and w.has("origin"):
		shift = w.origin - Vector2(float(d.o[0]), float(d.o[1]))
	_ghost.play(d, _player.animated_sprite.sprite_frames, _player.animated_sprite.offset,
		cam.get_screen_center_position(), cam.zoom * DEMO_ZOOM, spd, shift)
	_demo_k = 0
	_demo_phase = "watch"
	stage.set_demo(true)
	stage.big("Regarde !", "", 1.1)


## Le fantôme appuie : on allume le bouton et on montre le verbe de l'invite
## correspondante (la prochaine invite de l'atelier avec la même action).
func _on_ghost_pressed(action: String) -> void:
	if _demo_phase != "watch" or _ghost == null:
		return
	var list: Array = workshops[_index].get("prompts", [])
	for k in range(_demo_k, list.size()):
		var p: Dictionary = list[k]
		if String(p.action) != action or String(p.get("mode", "press")) == "release":
			continue
		_demo_k = k + 1
		var node: Node2D = _ghost.sprite_node()
		var g := {"mode": "press", "hold": p.get("hold", false), "step": p.get("step", 0),
			"anchor": node.get_global_transform_with_canvas().origin, "facing": 1, "ui": Settings.hud_scale()}
		var tgt = _gesture_target_demo(p)
		if tgt != null:
			g["target"] = node.get_viewport().get_canvas_transform() * tgt
		stage.light(action, g)
		stage.say_near(TutorialSign.resolve_text(String(p.text)), node)
		return
	# relâcher le grappin (balancier, falaises) : montré au relâchement, voir _process


## Comme _gesture_target, mais pendant la démo (pas de rayon depuis le joueur tenu).
func _gesture_target_demo(p: Dictionary):
	if String(p.action) != "hook":
		return null
	var when := String(p.when)
	if when.begins_with("aim:"):
		return _target(workshops[_index], when.substr(4))
	if when.begins_with("aim_swing:"):
		return _target(workshops[_index], when.substr(10))
	return null


## Fin de la démo (ou passée) : « À toi ! », la caméra revient au joueur.
func _go_phase() -> void:
	if _demo_phase == "" or _demo_phase == "go":
		return
	_demo_phase = "go"
	stage.set_demo(false)
	var w: Dictionary = workshops[_index]
	stage.big(String(w.get("intro", "À toi !")), "", GO_TIME + 0.3)
	if _ghost != null and is_instance_valid(_ghost) and _player != null:
		_ghost.return_camera(_player.camera.get_screen_center_position(), GO_TIME * 0.6)
	get_tree().create_timer(GO_TIME, false).timeout.connect(_end_demo)


func _end_demo() -> void:
	if _demo_phase != "go":
		return
	_demo_phase = ""
	_free_ghost()
	_hold_player(false)
	_miss_t = 0.0


## Arrêt immédiat (atelier passé, course finale…).
func _abort_demo() -> void:
	if _demo_phase == "":
		return
	_demo_phase = ""
	stage.set_demo(false)
	_free_ghost()
	_hold_player(false)


func _free_ghost() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		if _player != null and is_instance_valid(_player):
			_player.camera.make_current()   # la caméra du joueur reprend
		_ghost.queue_free()
	_ghost = null


## Toucher l'écran (ou une touche / un bouton) pendant la démo : on passe.
func _input(event: InputEvent) -> void:
	if _demo_phase != "watch" or _ghost == null:
		return
	var pressed := false
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		pressed = event.pressed
	elif event is InputEventKey or event is InputEventJoypadButton:
		pressed = event.pressed and not event.is_echo() \
				and not event.is_action("pause")   # (Échap / Start : le menu pause ; [MANETTE 2.17] action « pause »)
	if pressed:
		print("[TUTO] démo passée")
		_ghost.skip()


## [TUTO 2.5] Libellés encaissés qui sont des « rides » (équilibre au sol), pas des figures.
func _is_ride(item: String) -> bool:
	# [FEET 2.11] + les nouveaux noms (Back Foot, Front Foot) ; minuscules : « Beak Ride »
	var low := item.to_lower()
	return low.begins_with("manual") or low.begins_with("nose manual") or low.begins_with("beak ride") \
		or low.begins_with("back foot") or low.begins_with("front foot")


## [TUTO 2.5] « 3 », « 2 », « 1 » en approchant de la ligne de la course finale
## (sans arrêter Pinpouin : le chrono part en passant la ligne, « GO ! »).
func _update_countdown(px: float) -> void:
	if _final_started or _index != workshops.size() - 1 or not _completed:
		return
	var d := final_x - px
	for k in COUNTDOWN.size():
		if d < COUNTDOWN[k] and _count_step < k:
			_count_step = k
			stage.big(str(3 - k), "", 0.65, TutoStage.GOLD if k < 2 else TutoStage.ORANGE)
			Sfx.play("maitre_clin", -6.0)


## [TUTO 2.5] Arrivée de la course finale : diplôme !
func _on_race_finished(_time: float, _is_record: bool, _previous_best: float) -> void:
	if not _final_started or stage == null:
		return
	# [DOJO 2.23] fin d'une ceinture : elle est obtenue (écran du dojo :
	# « ✔ obtenue ») et son bandeau va sur Pinpouin (HeadBand.gd)
	if generator.dojo_belt != "":
		if _trial_count < generator.trial_holes.size():
			return   # (arrivé sans avoir passé tous les balanciers : pas de ceinture)
		var cfg := ConfigFile.new()
		cfg.load(RaceManager.CONFIG_PATH)
		cfg.set_value(Menu21.DOJO_SECTION, generator.dojo_belt, true)
		cfg.set_value(Menu21.DOJO_SECTION, "bandeau", generator.dojo_belt)
		cfg.save(RaceManager.CONFIG_PATH)
		stage.big("Ceinture %s" % generator.dojo_belt + "\u202f" + "!", "Le Maître s'incline.", 2.6, TutoStage.GREEN)
		HeadBand.refresh_all(get_tree())
		print("[DOJO] ceinture obtenue : ", generator.dojo_belt)
		return
	# [DOJO 2.23] fin de l'Entrée (le tuto) : plan validé le 19/12, « Prêt à
	# glisser ! » (le texte de la feuille de relecture, en attente du dojo) ;
	# avant : « Ninja diplômé ! » (gardé pour la ceinture noire)
	stage.big("Prêt à glisser" + "\u202f" + "!", "", 2.4, TutoStage.GREEN)


# =============================================================================
#  [TUTO 2.10] Copies des ateliers ratés, suite de la piste, remises en place
# =============================================================================
## Texte du panneau d'entrée : « ATELIER 3 · TAIL » (+ « essai 2 » pour une copie).
func _label(i: int, attempt: int) -> String:
	var t := "ATELIER %d · %s" % [i + 1, String(workshops[i].title)]
	if attempt > 0:
		t += "\nessai %d" % (attempt + 1)
	return t


## L'essai en cours est raté : on pose la copie de l'atelier devant Pinpouin
## (au bout de la piste, ou au bout du toboggan de secours si `from_slide`).
## Un seul échec compté par essai (le « Aïe ! » d'une chute de tremplin a
## peut-être déjà été dit).
func _retry_now(reason: String, from_slide: bool) -> void:
	if _retry != null or _index < 0 or _completed or _final_started:
		return
	if not _attempt_failed:
		_fail(reason)
	_decide_t = -1.0
	var cur: Dictionary = workshops[_index]
	var ease: int = mini(_attempt + 1, 2)
	var from = cur.get("fail_exit", null) if from_slide else null
	_retry = generator.build_workshop(cur, ease, _label(_index, _attempt + 1), true, from)
	# plus d'invite sur la fin de l'essai raté : elles reviendront dans la copie
	_prompts_on = false
	prompt.cancel()
	print("[TUTO] copie de l'atelier ", cur.key, " posée (essai ", _attempt + 2, ")")


## Pinpouin entre dans la copie : nouvel essai, invites et ralenti depuis le début.
func _begin_retry() -> void:
	workshops[_index] = _retry
	_retry = null
	if _completed:
		return   # (réussi entre-temps : la copie n'est plus qu'un bout de piste)
	_attempt += 1
	_attempt_failed = false
	_zone_done = {}   # [DOJO 2.23] nouvel essai : situations à refaire
	_count = 0
	counter.set_count(0)
	_jumped = false
	_stroke = 0.0
	_hook_t = 0.0
	_stuck_t = 0.0
	_still_t = 0.0
	_prompt_i = 0
	_miss_t = 0.0
	_decide_t = -1.0
	_prompts_on = true
	_entry_speed = clampf(_player._velocity.length(), LOOP_SPEED_MIN, LOOP_SPEED_MAX)
	var w: Dictionary = workshops[_index]
	# [DOJO 2.21] après DEMO_AFTER_FAILS ratés : le Maître montre le geste
	# (démo du fantôme, plus lente) avant « À toi ! »
	if _full_help() and not record_mode:
		_begin_demo(true, 0.0)
		print("[TUTO] essai ", _attempt + 1, " de l'atelier ", w.key, " (démo du Maître)")
		return
	stage.big(String(w.get("intro", "À toi !")), "essai %d" % (_attempt + 1), GO_TIME + 0.5)
	print("[TUTO] essai ", _attempt + 1, " de l'atelier ", w.key)


## L'atelier en cours est réussi : on pose la suite (atelier suivant, ou la
## course finale après le dernier).
func _build_next() -> void:
	if not generator.lazy or _next_built_for == _index or _index < 0:
		return
	_next_built_for = _index
	if _index + 1 < workshops.size():
		if workshops[_index + 1].x0 == INF:
			workshops[_index + 1] = generator.build_workshop(workshops[_index + 1], 0, _label(_index + 1, 0))
	else:
		final_x = generator.build_final()


## [DOJO 2.23] Épreuve d'une ceinture : un trou passé (posé sur l'autre bord)
## = un de plus au compteur.
## [ÉPREUVE 2.28] tombé dans un trou = remis au début de la descente d'élan de
## CE trou (plan 10 validé : « pas tout depuis le début »), les trous déjà
## passés restent comptés. Avant (2.23-2.27) : l'épreuve recommençait au début.
func _trial_check(px: float) -> void:
	if generator.dojo_belt == "" or generator.trial_holes.is_empty():
		return
	var py: float = _player.global_position.y
	_trial_camera(px)   # [ÉPREUVE 2.28]
	for k in generator.trial_holes.size():
		var h: Vector2 = generator.trial_holes[k]
		if k == _trial_count and px > h.y + 60.0 and _player.is_on_ground and py < generator.surface_y(px) + 30.0:
			_trial_count += 1
			counter.set_count(_trial_count)
			Sfx.play("figure_ok", -4.0)
			stage.burst("%d / %d" % [_trial_count, generator.trial_holes.size()], _player)
		elif px > h.x - 50.0 and px < h.y + 50.0 and py > generator.surface_y(h.x - 1.0) + 300.0:
			var x: float = _trial_retry_x()
			_player.teleport_to(Vector2(x, generator.surface_y(x) - 40.0), Vector2(900.0, 0.0))
			stage.big("Plouf" + "\u202f" + "!", "Reprends ce trou.", 1.2, TutoStage.ORANGE)
			print("[DOJO] épreuve : tombé au trou %d, remis avant ce trou" % (k + 1))
			return


## [ÉPREUVE 2.28] Caméra de l'épreuve : les plateformes flottent 600 à 750 px
## au-dessus du bord ; vu en capture, au moment de sauter dans le trou, elles
## étaient hors de l'écran (par le haut). Du bas de la descente d'élan à
## l'autre bord, la caméra garde dans le cadre la prochaine plateforme devant
## Pinpouin (ou celle sous laquelle il se balance) et la suivante, ou l'autre
## bord du trou pour la dernière. Ce n'est pas une aide : juste voir où l'on va.
func _trial_camera(px: float) -> void:
	var cam = _player.camera
	if cam == null or not "focus_point" in cam:
		return
	cam.focus_point = null
	cam.focus_point2 = null
	var k := _trial_count
	if k >= generator.trial_holes.size() or generator.trial_plats.size() <= k:
		return
	var h: Vector2 = generator.trial_holes[k]
	if px < h.x - 900.0 or px > h.y + 100.0:
		return
	var pts: Array = generator.trial_plats[k].duplicate()
	pts.append(Vector2(h.y + 150.0, generator.surface_y(h.y + 150.0)))   # l'autre bord
	for i in pts.size():
		var c: Vector2 = pts[i]
		if c.x > px - 150.0:
			cam.focus_point = c
			if i + 1 < pts.size():
				cam.focus_point2 = pts[i + 1]
			return


## [ÉPREUVE 2.28] x où l'on est remis pendant l'épreuve : début de la descente
## d'élan du prochain trou à passer (le 1er si la liste est vide : ancienne
## épreuve, ou un niveau sans trial_starts).
func _trial_retry_x() -> float:
	var starts: Array = generator.trial_starts
	if starts.is_empty():
		return generator.trial_start
	return float(starts[clampi(_trial_count, 0, starts.size() - 1)])


## [DOJO 2.23] Tombé dans le trou du balancier : remis 1 400 px avant le
## trou avec au moins 1 100 px/s ; nouvel essai, invites depuis le début
## (après 3 ratés : démo du Maître, ralenti et geste dessiné).
func _respawn_before_hole() -> void:
	var w: Dictionary = workshops[_index]
	var x: float = maxf(float(w.x0) + 150.0, float(w.hole_xy.x) - 1400.0)
	prompt.cancel()
	_prompts_on = true
	_prompt_i = 0
	_miss_t = 0.0
	_attempt += 1
	_attempt_failed = false
	_player.teleport_to(Vector2(x, generator.surface_y(x) - 40.0), Vector2(maxf(_entry_speed, 1100.0), 0.0))
	print("[TUTO] remis avant le trou du balancier (essai ", _attempt + 1, ")")
	if _full_help() and not record_mode:
		_begin_demo(true, 0.0)


## [CEINTURE 2.27] Raté dans la VAGUE, la BALANÇOIRE ou le SAUT DE L'ANGE :
## remis en x (sur la piste) avec `speed` px/s ; nouvel essai, invites
## depuis le début (après 3 ratés : démo du Maître, ralenti, geste dessiné).
func _respawn_at(x: float, speed: float) -> void:
	prompt.cancel()
	_prompts_on = true
	_prompt_i = 0
	_miss_t = 0.0
	_stuck_t = 0.0
	_still_t = 0.0
	_attempt += 1
	_attempt_failed = false
	_player.teleport_to(Vector2(x, generator.surface_y(x) - 40.0), Vector2(speed, 0.0))
	print("[TUTO] remis en x=%d (essai %d de l'atelier %s)" % [x, _attempt + 1, workshops[_index].key])
	if _full_help() and not record_mode:
		_begin_demo(true, 0.0)


## [DOJO 2.23] Tombé dans la k-ième crevasse de l'atelier SAUT : remis
## 1 000 px avant, avec au moins 1 100 px/s d'élan ; l'invite de cette
## crevasse reviendra (après 3 ratés : ralenti + geste dessiné).
func _respawn_before_gap(k: int) -> void:
	var w: Dictionary = workshops[_index]
	var x: float = maxf(float(w.x0) + 150.0, float(w.holes[k].x) - 1000.0)
	prompt.cancel()
	_prompts_on = true
	_miss_t = 0.0
	var list: Array = w.get("prompts", [])
	for i in list.size():
		if String(list[i].when) == "gap:%d" % k:
			_prompt_i = i
	_player.teleport_to(Vector2(x, generator.surface_y(x) - 40.0), Vector2(maxf(_entry_speed, 1100.0), 0.0))
	print("[TUTO] remis avant la crevasse %d" % k)


## [DOJO 2.23] Course finale (et grands sauts) : tombé bien sous le bord d'un
## trou = remis au dernier point sûr (generator.respawn_points) avec élan.
## Renvoie vrai s'il vient d'être remis.
func _course_fall_check(px: float) -> bool:
	if not "launches" in generator or generator.launches.is_empty():
		return false
	var first: float = float(generator.launches[0].lip) - 1.0
	var py: float = _player.global_position.y
	for g in generator.gaps:
		if float(g.x) < first or px < float(g.x) - 50.0 or px > float(g.x) + float(g.len) + 50.0:
			continue
		var low: float = maxf(generator.surface_y(float(g.x) - 1.0), generator.surface_y(float(g.x) + float(g.len) + 1.0))
		if py > low + 250.0:
			# le point sûr le plus proche AVANT ce trou (avant une crevasse :
			# 900 px avant ; avant un grand saut : au début des flèches de boost)
			var rx: float = float(g.x) - 900.0
			var best := -INF
			for r in generator.respawn_points:
				if float(r) < float(g.x) and float(r) > best:
					best = float(r)
			if best > -INF:
				rx = best
			_player.teleport_to(Vector2(rx, generator.surface_y(rx) - 40.0), Vector2(1100.0, 0.0))
			stage.big("Plouf" + "\u202f" + "!", "", 0.8, TutoStage.ORANGE)
			print("[TUTO] course : remis avant le trou x=%d" % g.x)
			return true
	return false


## [DOJO 2.23] Le moment d'une invite liée à un endroit est-il derrière
## Pinpouin (zone finie, crevasse passée) ?
func _moment_passed(when: String, w: Dictionary) -> bool:
	var x: float = _player.global_position.x
	if when.begins_with("zone:"):
		var zp: PackedStringArray = when.split(":")
		var zl: Array = w.get(zp[1], [])
		var zk := int(zp[2])
		return zk < zl.size() and x > float(zl[zk][1])
	if when.begins_with("gap:"):
		var gk := int(when.substr(4))
		var hl: Array = w.get("holes", [])
		return gk < hl.size() and x > float(hl[gk].x) + 10.0
	return false


## [DOJO 2.23] Grand saut (tremplins à boost de la course finale) : au sol,
## juste avant le bord, « Saute ! » avec la touche, sans ralenti, une seule
## fois par tremplin ; pendant la course finale aussi (2e grand saut : texte
## seul). Rien si une autre invite est déjà là.
func _update_launch(px: float) -> void:
	if prompt.is_active() or not _player.is_on_ground or not "launches" in generator:
		return
	for k in generator.launches.size():
		var l: Dictionary = generator.launches[k]
		if _launch_asked.has(k):
			continue
		if px < float(l.lip) and float(l.lip) - px < LIP_WINDOW + 260.0 and px > float(l.x0) - 200.0:
			_launch_asked[k] = true
			prompt.show_prompt("jump", "Saute" + "\u202f" + "!", "press", false, {"text_only": true, "no_key": k > 0})
			print("[TUTO] invite jump (grand saut %d)" % k)
			return


## [DOJO 2.22] Le bout de la piste posée est-il presque dans l'écran (à moins
## de VIEW_MARGIN px du bord droit visible) ?
func _tail_in_view() -> bool:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return false
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var right: float = cam.get_screen_center_position().x + vs.x * 0.5 / cam.zoom.x
	return right > float(generator._tail.x) - VIEW_MARGIN


## Falaises : le mur le plus proche devant (ou sous) Pinpouin.
func _face_near(w: Dictionary, x: float) -> int:
	var k := 0
	for i in w.cliff_faces.size():
		if x > float(w.cliff_faces[i]) - 300.0:
			k = i
	return k


## [DOJO 2.21] LA BOSSE ratée (Pinpouin redescend en arrière) : remis 1 600 px
## avant le pied de la bosse, avec l'élan d'entrée de l'atelier ; nouvel essai
## (sans copie : la bosse est devant lui), invites depuis le début.
func _respawn_before_bump() -> void:
	var w: Dictionary = workshops[_index]
	var x: float = maxf(float(w.x0) + 150.0, float(w.bump_x0) - 1600.0)
	_attempt += 1
	_attempt_failed = false
	_stuck_t = 0.0
	_miss_t = 0.0
	_prompts_on = true
	_prompt_i = 0
	prompt.cancel()
	_player.teleport_to(Vector2(x, generator.surface_y(x) - 40.0), Vector2(_entry_speed, 0.0))
	print("[TUTO] remise avant la bosse (essai ", _attempt + 1, ")")
	if _full_help() and not record_mode:
		_begin_demo(true, 0.0)   # le Maître montre, après DEMO_AFTER_FAILS ratés


## Bloqué au pied du mur `face` (falaises, cheminée) : petite remise en place
## juste avant ce mur, invites depuis ce mur. Nouvel essai (sans copie).
func _respawn_before_wall(face: int) -> void:
	var w: Dictionary = workshops[_index]
	var pos: Vector2
	var speed: float = _entry_speed
	var first_prompt := 0
	if w.has("chimney_left"):
		var x: float = float(w.chimney_left) - CHIMNEY_RETRY_BACK
		pos = Vector2(x, generator.surface_y(x) - 40.0)
	elif face <= 0:
		var x0: float = float(w.cliff_faces[0]) - WALL_RETRY_BACK
		pos = Vector2(x0, generator.surface_y(x0) - 40.0)
	else:
		# sur le palier, devant le mur suivant (le palier suit la pente de la piste)
		var xl: float = float(w.cliff_faces[face]) - LEDGE_RETRY_BACK
		var top_x: float = float(w.cliff_face_tops[face - 1])
		var yl: float = float(w.cliff_tops[face - 1]) + generator.coeff_pente * (xl - top_x)
		pos = Vector2(xl, yl - 40.0)
		speed = 350.0
		first_prompt = face * 3   # les invites du mur suivant (accroche, tire, lâche)
	_attempt += 1
	_attempt_failed = false
	_stuck_t = 0.0
	_still_t = 0.0
	_miss_t = 0.0
	_prompts_on = true
	_prompt_i = first_prompt
	_player.teleport_to(pos, Vector2(speed, 0.0))
	print("[TUTO] remise en place avant le mur ", face + 1, " (", w.key, ")")
