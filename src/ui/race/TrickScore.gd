extends Node
# =============================================================================
#  TrickScore.gd — [SCORE 1.5] points de figures pendant une course
# -----------------------------------------------------------------------------
#  Demande de l'équipe (14/11) : un score qui compte À LA FOIS le temps du
#  parcours ET des bonus pour les figures. Ce nœud s'occupe des figures ; le
#  score final est calculé par RaceManager à l'arrivée :
#
#      SCORE = points de vitesse + points de figures
#      points de vitesse : 3000 au temps de référence du niveau, ± 100 par
#      seconde d'avance / de retard (RaceManager, barème 1.13)
#  [BARÈME 2.45] depuis la 2.45 : SCORE = VITESSE + STYLE (RaceManager,
#  speed_points / style_points) ; les points comptés ici deviennent le STYLE
#  (3 000 × racine(points ÷ or de style du niveau)).
#
#  Barème des figures (tout est regroupé dans les constantes ci-dessous) :
#   - FIGURE réussie (l'animation de figure va jusqu'au bout) : TRICK_POINTS
#   - VRILLE (un tour complet du pingouin en l'air, touches de rotation) :
#     SPIN_POINTS par tour
#   - COMBO : plusieurs éléments dans le MÊME saut => le total du saut est
#     multiplié par COMBO_MULT[nombre d'éléments] (×1,5 / ×2 / ×2,5 / ×3,
#     MAX_COMBO éléments au plus). [BARÈME 2.45] avant : multiplié par le
#     nombre d'éléments lui-même (×2, ×3, ×4, ×5).
#   - Les points d'un saut sont « en jeu » tant qu'on est en l'air : ils sont
#     gagnés à l'ATTERRISSAGE propre (ou en passant la ligne d'arrivée).
#     Atterrir pendant une figure (pingouin sonné) ou tomber dans le vide :
#     les points du saut sont perdus.
#
#  Aucune modification des états du pingouin : on se contente d'OBSERVER la
#  machine à états (player._states) à chaque image, comme le ferait un juge.
#  Créé par RaceManager au début d'une course (niveaux avec arrivée).
# =============================================================================

signal points_banked(points: int, total: int, label: String)
signal points_lost(label: String)
signal pending_changed(text: String)
## [BEAK RIDE 1.99] petit message sans points (« TAIL ! », « BEAK ! ») à
## l'atterrissage : dit au joueur qu'il peut enchaîner sur un manual / Beak ride
signal announce(text: String)

const TRICK_POINTS = 100
const SPIN_POINTS = 150
## [VRILLE 1.18] tolérance (degrés) pour valider un tour complet. Retour de
## l'équipe : un salto n'était parfois pas compté car il ne faisait que ~350°,
## notamment en partant d'une pente montante (le pingouin décolle déjà
## incliné, puis atterrit à plat sur une pente différente). Un tour compte
## désormais à partir de 360° - SPIN_TOLERANCE_DEG (340°), le 2e à 700°, etc. (20° validés par l'équipe ; 40° était trop généreux)
const SPIN_TOLERANCE_DEG = 20.0
const MAX_COMBO = 5
## [BARÈME 2.45] Multiplicateur du combo selon le nombre d'éléments du saut
## (index = nombre d'éléments, 0 et 1 = pas de combo). Choix de l'équipe du
## 22/12 (doc `claude/bareme-score.md`) : l'ancien « × nombre d'éléments »
## faisait grandir le combo AU CARRÉ (5 figures = 500 × 5 = 2 500 points,
## autant que 25 s de course ; un saut de 4 s au bout du Spaghetti valait
## 4 500 points). Avec +0,5 par élément, enchaîner reste nettement payant
## (5 figures = 1 500) sans qu'un seul saut décide de toute la course.
## Le NOMBRE d'éléments (combo) sert toujours aux sons, au boost de figure,
## au tuto et aux ceintures (« combo ×3 » = 3 éléments) : seul le calcul
## des points change.
const COMBO_MULT := [1.0, 1.0, 1.5, 2.0, 2.5, 3.0]

# Noms affichés des 4 animations de figure existantes (Player.tscn)
const TRICK_NAMES = {
	"trick_spin": "Toupie",
	"trick_boule": "Boule",
	"trick_etoile_ninja": "Étoile ninja",
	"trick_carpe": "Carpe",
}

var player = null
var total: int = 0                 # points de figures gagnés dans cette course
var tricks_done: int = 0           # nombre de figures + vrilles validées (stats)

var _pending: Array = []           # éléments du saut en cours : [[nom, points], ...]
var _prev_state = null             # état de la machine à états à l'image précédente
var _current_trick: String = ""    # nom de la figure en cours
var _spin_accum: float = 0.0       # rotation cumulée (rad) depuis le décollage
var _spins_counted: int = 0        # tours complets déjà comptés dans ce saut
var _prev_rotation: float = 0.0
var _last_deaths: int = 0
## [TUTO 1.41] noms des éléments du dernier saut validé (ex. ["Toupie", "Nose"]) :
## les ateliers du tuto s'en servent pour savoir QUOI a été réussi.
var last_bank_items: Array = []


func setup(p) -> void:
	player = p
	_prev_state = p._states.current
	_prev_rotation = p.rotation
	_last_deaths = p.death_count
	# [ATTERRISSAGES 1.40] nose = points (dans le combo du saut) ; chute = perdus
	if p.has_signal("landed"):
		p.landed.connect(_on_landed)


func _physics_process(_delta: float) -> void:
	# [BONUS 1.20] on compte aussi pendant le bonus du half-pipe d'arrivée
	if player == null or not is_instance_valid(player) or not (RaceManager.racing or RaceManager.bonus_active or RaceManager.free_ride):   # [MODES 1.25]
		return
	var sm = player._states
	var st = sm.current

	# 1. Chute dans le vide (respawn) : le saut en cours est perdu
	if player.death_count != _last_deaths:
		_last_deaths = player.death_count
		_lose("Chute…")
		_reset_spin()

	# 2. Début de figure : on note laquelle (l'animation vient d'être choisie)
	if st == sm.trixing and _prev_state != sm.trixing:
		_current_trick = TRICK_NAMES.get(str(player.anim_player.current_animation), "Figure")

	# 3. Figure terminée en l'air (TrixState -> InAirState, cf. StateMachine)
	if _prev_state == sm.trixing and st == sm.in_air:
		_add(_current_trick, TRICK_POINTS)

	# 4. Atterrissage pendant une figure : pingouin sonné, points perdus
	if st == sm.staggered and _prev_state != sm.staggered:
		_lose("Raté !")
		_reset_spin()
	# [ROULADE 1.50] une figure ratée part maintenant en roulade (CrashState)
	# avant d'être étourdi : on perd les points TOUT DE SUITE, au contact
	if st == sm.crashing and _prev_state == sm.trixing:
		_lose("Raté !")
		_reset_spin()

	# 5. Vrilles : rotation cumulée en l'air (hors grappin, qui fait tourner
	#    le pingouin tout seul)
	var rot: float = player.rotation
	if st.super_state_name == "IN AIR" and st.sub_state_name != "HOOKING":
		_spin_accum += angle_difference(_prev_rotation, rot)
		var turns := int((absf(_spin_accum) + deg_to_rad(SPIN_TOLERANCE_DEG)) / TAU)   # [VRILLE 1.18] avec tolérance
		while _spins_counted < turns:
			_spins_counted += 1
			_add("Vrille", SPIN_POINTS)
			Sfx.play("vrille", -4.0)   # [BRUITAGES 1.34]
	_prev_rotation = rot

	# 5 bis. [MANUAL 1.97] manual sur la tail (LandingStyle) : durée affichée
	#    pendant qu'on le tient ; à la fin, points gagnés tout de suite
	#    (redressé), ajoutés au saut (décollé en manual : combo), ou perdus
	#    (chute : déjà géré par _on_landed("crash"))
	_check_manual()

	# 6. Atterrissage propre : les points du saut sont gagnés
	if st.super_state_name == "ON_GROUND" and _prev_state != null and _prev_state.super_state_name != "ON_GROUND":
		bank()
		_reset_spin()

	_prev_state = st


## [ATTERRISSAGES 1.40] Appelé par le pingouin à chaque atterrissage, dans la
## même image que l'atterrissage et AVANT la validation des points (étape 6) :
## le « Nose » s'ajoute donc aux figures du saut et compte dans le combo.
func _on_landed(style: String) -> void:
	if not (RaceManager.racing or RaceManager.bonus_active or RaceManager.free_ride):
		return
	# [BEAK RIDE 1.99] demande de l'équipe : plus de points (ni de boost, ni
	# de place dans le combo) pour l'atterrissage lui-même ; seul son nom
	# s'affiche. Les points viennent du manual / nose manual / Beak ride
	# qu'on tient ensuite (_check_manual). (Avant : +50, dans le combo.)
	if style == "nose":
		emit_signal("announce", "BEAK !")
	elif style == "feet":
		emit_signal("announce", "FEET RIDE !")   # [FEET 2.11] (ex-TAIL)
	elif style == "crash":
		_lose("Chute !")
		_reset_spin()


## [MANUAL 1.97] Suit le manual de LandingStyle (voir ses en-têtes « MANUAL »
## et « BEAK RIDE ») : durée affichée pendant qu'on le tient (« en l'air »
## pendant une pause) ; à la fin, points gagnés tout de suite, SANS boost et
## hors combo ([BEAK RIDE 1.99] : le Beak ride donne sa vitesse pendant le
## ride, pas à la fin), ou perdus (chute, couché sur le ventre).
# [FEET 2.11] noms choisis par l'équipe : MANUAL -> BACK FOOT, NOSE MANUAL ->
# FRONT FOOT (BEAK RIDE ne change pas) ; les clés internes restent les mêmes
const MANUAL_NAMES := {"manual": "BACK FOOT", "nose": "FRONT FOOT", "beak": "BEAK RIDE"}
var _manual_shown := -1   # dixièmes de seconde déjà affichés (évite de renvoyer le même texte)
func _check_manual() -> void:
	var ls = player.landing if "landing" in player else null
	if ls == null:
		return
	if ls.manual_time > 0.0:
		var tenths := int(ls.manual_time * 10.0) * 2 + (1 if ls.manual_paused else 0)
		if tenths != _manual_shown:
			_manual_shown = tenths
			emit_signal("pending_changed", "%s %.1f s  +%d%s" % [MANUAL_NAMES.get(ls.manual_kind, "BACK FOOT"), ls.manual_time,
				_manual_points(ls.manual_time), "  (en l'air)" if ls.manual_paused else ""])
		return
	if ls.manual_end == "":
		return
	var how: String = ls.manual_end
	var secs: float = ls.manual_end_time
	var kind: String = ls.manual_end_kind
	ls.manual_end = ""
	_manual_shown = -1
	emit_signal("pending_changed", "")
	if how == "lost" and secs >= LandingStyle.MANUAL_MIN_TIME:
		emit_signal("points_lost", "Trop penché !")   # [NOSE MANUAL 1.98] couché sur le ventre
	if how == "crash" or how == "lost" or secs < LandingStyle.MANUAL_MIN_TIME:
		return
	_bank_manual(MANUAL_NAMES.get(kind, "BACK FOOT"), secs)


## [BEAK RIDE 1.99] Points d'un manual / nose manual / Beak ride terminé :
## comptés à part (pas dans le combo d'un saut), sans boost de figure.
func _bank_manual(label_name: String, secs: float) -> void:
	var pts := _manual_points(secs)
	total += pts
	tricks_done += 1
	last_bank_items.clear()
	last_bank_items.append("%s %.1f s" % [label_name.capitalize(), secs])
	# [SON DU MANUAL 2.0] « ding-ding » montant provisoire (manual_gagne_01..03,
	# généré) à la place du son de figure réussie, pour bien distinguer
	# l'équilibre tenu d'une figure en l'air
	Sfx.play("manual_gagne", -4.0)
	emit_signal("points_banked", pts, total, "+%d  %s !" % [pts, label_name])


## [MANUAL 1.97] Points d'un manual de `secs` secondes (arrondis à 5).
func _manual_points(secs: float) -> int:
	return int(round(secs * LandingStyle.MANUAL_POINTS_PER_S / 5.0)) * 5


## Valide les points en jeu (atterrissage, ou ligne d'arrivée franchie en l'air).
func bank() -> void:
	if _pending.is_empty():
		return
	var sum := 0
	for item in _pending:
		sum += item[1]
	var combo := mini(_pending.size(), MAX_COMBO)
	# [BARÈME 2.45] points = somme × COMBO_MULT (avant : somme × combo),
	# arrondis à l'entier (somme de 100 / 150 : ×1,5 tombe toujours juste
	# à 5 près, ex. figure + vrille = 250 × 1,5 = 375)
	var points := int(round(sum * float(COMBO_MULT[combo])))
	total += points
	tricks_done += _pending.size()
	var label := "+%d" % points
	if combo > 1:
		# [BARÈME 2.45] on garde « COMBO ×<nombre d'éléments> » (×2 = 2
		# éléments enchaînés) : c'est ce que le tuto et les ceintures
		# apprennent (« COMBO ×2 ! », « 3 combos ×3 »). Le multiplicateur de
		# points (×1,5, ×2…) se voit dans le nombre affiché juste avant.
		label += "  COMBO ×%d" % combo
	# [TUTO 1.41] on garde les noms (lus par TutorialCoach via points_banked)
	last_bank_items.clear()
	for item in _pending:
		last_bank_items.append(item[0])
	# [ATTERRISSAGES 1.40] « NOSE ! » quand le saut finit sur le bec
	for item in _pending:
		if item[0] == "Nose":
			# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°37, nom BEAK depuis la 1.99 (le nom interne "Nose" reste, lu par le tuto)
			#   avant : « label += "  NOSE !" »
			label += "  BEAK !"
			break
		if item[0] == "Tail":   # [TAIL 1.50]
			label += "  FEET RIDE !"   # [FEET 2.11]
			break
	for item in _pending:
		if str(item[0]).begins_with("Manual"):   # [MANUAL 1.97]
			label += "  BACK FOOT !"   # [FEET 2.11]
			break
		if str(item[0]).begins_with("Nose manual"):   # [NOSE MANUAL 1.98]
			label += "  FRONT FOOT !"   # [FEET 2.11]
			break
	_pending.clear()
	# [BRUITAGES 1.34] « ding » de figure réussie ; un combo monte d'un cran par figure
	# [SONS DE LÉO 1.94 bis] -5 dB au lieu de -2 : laisse passer le clin d'œil du
	# maître, joué en même temps (choix de l'équipe à l'écoute)
	Sfx.play("figure_ok", -5.0)
	if combo > 1:
		Sfx.play("combo", -3.0, 1.0 + 0.12 * (combo - 2))
	if combo == 3:
		Sfx.voice("voix_joie", -2.0)   # [SONS DE LÉO 1.94] 3e figure enchaînée : « youhou ! »
	# [BOOST FIGURE 1.30] la figure réussie donne de l'élan au pingouin
	if player != null and is_instance_valid(player) and player.has_method("trick_boost"):
		player.trick_boost(combo)
	emit_signal("pending_changed", "")
	emit_signal("points_banked", points, total, label)


func _add(trick_name: String, points: int) -> void:
	_pending.append([trick_name, points])
	var names := PackedStringArray()
	for item in _pending:
		names.append(item[0])
	var text := " + ".join(names)
	if _pending.size() > 1:
		text += "  ×%d" % mini(_pending.size(), MAX_COMBO)
	emit_signal("pending_changed", text)


func _lose(reason: String) -> void:
	if _pending.is_empty():
		return
	_pending.clear()
	emit_signal("pending_changed", "")
	emit_signal("points_lost", reason)


func _reset_spin() -> void:
	_spin_accum = 0.0
	_spins_counted = 0
