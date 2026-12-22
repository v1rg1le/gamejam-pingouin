extends CanvasLayer
# =============================================================================
#  RaceHud.gd — [FANTÔMES] chrono à l'écran + résultat à l'arrivée
# -----------------------------------------------------------------------------
#  Créé par RaceManager au début d'une course (niveaux avec arrivée seulement).
#  - En haut à gauche : temps en cours et record du niveau.
#  - À l'arrivée : grand bandeau "NOUVEAU RECORD !" ou "Temps : ... (record ...)".
#  Tout est dessiné en code (aucun nouvel asset).
#  [MULTI] (étape 6) en course réseau :
#   - grand compte à rebours "3, 2, 1, GO !" au centre (show_countdown) ;
#   - en haut à droite, le classement en direct (set_ranking) : les arrivés
#     avec leur temps, puis ceux encore en course.
#  [SCORE 1.5] :
#   - sous le chrono : total des points de figures de la course ;
#   - en bas au centre : la figure / le combo EN JEU pendant le saut, puis
#     "+300 COMBO ×2" (gagné, en jaune) ou "Raté !" (perdu, en rouge) ;
#   - à l'arrivée : temps, points de vitesse + points de figures = SCORE.
# =============================================================================

var _time_label: Label
var _best_label: Label
var _result_panel: PanelContainer
var _result_label: Label
var _countdown_label: Label     # [MULTI] 3-2-1-GO
var _ranking_label: Label       # [MULTI] classement en direct
var _go_timer: float = 0.0      # [MULTI] durée d'affichage du "GO !"
var _tricks_label: Label        # [SCORE 1.5] points de figures
var _pending_label: Label       # [SCORE 1.5] figures en jeu pendant le saut
var _popup_label: Label         # [SCORE 1.5] points gagnés / perdus
var _popup_timer: float = 0.0
# [MODES 1.25] mode Chill : ni chrono, ni record, ni total de figures à l'écran
# (les figures réussies s'affichent quand même en jaune, et le maître fait
# toujours son clin d'œil). Réglé par RaceManager avant l'ajout du HUD.
var chill_mode := false
var _chill_panel: PanelContainer = null
var _chill_label: Label = null


func _ready() -> void:
	layer = 35  # au-dessus du jeu, sous le menu pause (60) et les boutons tactiles (50)
	var box := VBoxContainer.new()
	box.position = Vector2(18, 12)
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_time_label = _make_label(30, Color(1, 1, 1))
	_best_label = _make_label(17, Color(1, 0.94, 0.4))
	box.add_child(_time_label)
	box.add_child(_best_label)
	_tricks_label = _make_label(17, Color(0.75, 0.95, 1.0))   # [SCORE 1.5]
	_tricks_label.text = "Figures  0 pt"
	box.add_child(_tricks_label)

	# [SCORE 1.5] figures en jeu + points gagnés : en bas au centre (au-dessus
	# des boutons tactiles, sous le pingouin)
	_pending_label = _make_label(24, Color(1, 1, 1))
	_popup_label = _make_label(30, Color(1, 0.94, 0.4))
	for l in [_pending_label, _popup_label]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		l.offset_left = -300
		l.offset_right = 300
		add_child(l)
	_pending_label.offset_top = -205
	_pending_label.offset_bottom = -170
	_popup_label.offset_top = -170
	_popup_label.offset_bottom = -128

	_result_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.1, 0.22, 0.88)
	style.border_color = Color(1, 0.94, 0.4)
	style.set_border_width_all(4)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(22)
	_result_panel.add_theme_stylebox_override("panel", style)
	_result_panel.visible = false
	_result_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_label = _make_label(36, Color(1, 1, 1))
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_panel.add_child(_result_label)
	add_child(_result_panel)
	_result_panel.resized.connect(_center_result)

	# [MULTI] compte à rebours : très gros chiffres au centre de l'écran
	_countdown_label = _make_label(120, Color(1, 0.94, 0.4))
	_countdown_label.add_theme_constant_override("outline_size", 18)
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_countdown_label.offset_bottom = -260   # dans le haut de l'écran, pas sur le pingouin
	_countdown_label.visible = false
	add_child(_countdown_label)
	# [MULTI] classement : en haut à droite, sous le bouton pause tactile
	_ranking_label = _make_label(17, Color(1, 1, 1))
	_ranking_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ranking_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_ranking_label.offset_left = -320
	_ranking_label.offset_right = -18
	_ranking_label.offset_top = 84
	_ranking_label.visible = false
	add_child(_ranking_label)
	# [FLÈCHES 1.14] flèches vers les autres joueurs hors écran (multi seulement)
	if NetSession.in_race:
		add_child(preload("res://src/ui/race/PlayerArrows.gd").new())
	# [MODES 1.25] Chill : on cache chrono, record et total des figures
	if chill_mode:
		_time_label.visible = false
		_best_label.visible = false
		_tricks_label.visible = false
		_ranking_label.visible = false
	# [RESPONSIVE 1.14] tout le HUD est agrandi sur les petits écrans
	# (téléphone) : voir UiScaler.gd. Les nœuds créés plus tard vont dans
	# _ui_root, et les positions se calculent sur _ui_root.size.
	_ui_root = UiScaler.apply(self)


func _make_label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.14, 0.26))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# =============================================================================
#  [BANDEAUX DISCRETS 1.55] Les bandeaux d'arrivée s'effacent tout seuls
# -----------------------------------------------------------------------------
#  Retour de Manu (21/11) : le bandeau « BRAVO ! Reste faire des figures… »
#  (Chill) prend beaucoup de place pendant qu'on fait des figures dans le
#  half-pipe ; idem pour le panneau de résultat (temps, record, score) en
#  mode Score. Choix de l'équipe : on les laisse bien lisibles FADE_DELAY
#  secondes (3 s), puis ils deviennent presque transparents (FADE_ALPHA)
#  en FADE_TIME secondes. Ils ne disparaissent pas complètement : on peut
#  toujours relire en plissant les yeux, et rien n'est caché derrière.
#  Si le contenu change (ex. en multi : « 2 / 3 arrivés »), le bandeau
#  redevient bien visible 3 s pour qu'on voie la nouvelle info.
#  Le compte à rebours du BONUS HALF-PIPE (Score) n'est PAS concerné : c'est
#  une info qui change à chaque seconde, et il n'a pas de fond.
# =============================================================================
const FADE_DELAY := 3.0    # s pendant lesquelles le bandeau reste bien lisible
const FADE_TIME := 0.8     # s pour devenir transparent (fondu doux)
const FADE_ALPHA := 0.15   # opacité finale : « à peine visible »

## [BANDEAUX DISCRETS 1.55] Rend `panel` bien visible tout de suite, puis
## l'estompe jusqu'à FADE_ALPHA après FADE_DELAY s. Un nouvel appel (contenu
## mis à jour) annule le fondu en cours et recommence le délai.
func _show_then_fade(panel: Control, content: String) -> void:
	if panel == null:
		return
	# même texte qu'avant (ex. signal multi renvoyé sans changement) : on ne
	# fait pas « clignoter » le bandeau, le fondu continue / reste fini
	# [2.0] has_meta d'abord : sous Godot 4, get_meta(clé, null) sans la clé
	# affiche une erreur (null n'est pas pris comme valeur par défaut) ; vu
	# dans la console à chaque fin de course
	if panel.visible and panel.has_meta("fade_text") and panel.get_meta("fade_text") == content:
		return
	panel.set_meta("fade_text", content)
	# fondu précédent de ce même bandeau : on l'arrête (gardé en méta du nœud)
	var old_tween = panel.get_meta("fade_tween") if panel.has_meta("fade_tween") else null
	if old_tween is Tween and (old_tween as Tween).is_valid():
		(old_tween as Tween).kill()
	panel.modulate.a = 1.0          # bien lisible pendant FADE_DELAY s
	var tween := panel.create_tween()
	tween.tween_interval(FADE_DELAY)
	tween.tween_property(panel, "modulate:a", FADE_ALPHA, FADE_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	panel.set_meta("fade_tween", tween)


func _process(_delta: float) -> void:
	_time_label.text = RaceManager.format_time(RaceManager.race_time)
	# [VITESSE 1.48] le compteur de vitesse (SpeedMeter) occupe le coin en haut
	# à droite quand il est affiché : le classement multi passe alors dessous
	_ranking_label.offset_top = 160 if Settings.show_speed else 84
	_update_waiting(_delta)   # [ATTENTE 1.14]
	# [MULTI] le "GO !" reste affiché 0,8 s puis disparaît
	if _go_timer > 0.0:
		_go_timer -= _delta
		if _go_timer <= 0.0:
			_countdown_label.visible = false
	# [SCORE 1.5] le message de points s'efface au bout de 1,6 s
	if _popup_timer > 0.0:
		_popup_timer -= _delta
		_popup_label.modulate.a = clampf(_popup_timer / 0.4, 0.0, 1.0)


# --- [ATTENTE 1.14] Panneau « En attente des autres joueurs » -----------------
# Retour de test : avant le décompte, seule une petite ligne jaune sous le
# chrono disait qu'on attendait. On affiche maintenant un panneau au centre
# avec le nombre de joueurs prêts et le nom de ceux qu'on attend (liste mise
# à jour par l'hôte à chaque joueur prêt, cf. NetSession._rpc_loaded).
var _waiting_panel: PanelContainer = null
var _ui_root: Control = null   # [RESPONSIVE 1.14] racine agrandie du HUD (UiScaler)
var _waiting_label: Label = null
var _waiting_dots := 0.0

func show_waiting(on: bool) -> void:
	if on and _waiting_panel == null:
		_waiting_panel = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.1, 0.2, 0.75)
		sb.set_corner_radius_all(16)
		sb.content_margin_left = 40; sb.content_margin_right = 40
		sb.content_margin_top = 22; sb.content_margin_bottom = 22
		_waiting_panel.add_theme_stylebox_override("panel", sb)
		_waiting_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_waiting_label = _make_label(34, Color(1, 0.94, 0.4))
		_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_waiting_panel.add_child(_waiting_label)
		_ui_root.add_child(_waiting_panel)   # [RESPONSIVE 1.14] dans la racine agrandie
		_update_waiting(0.0)
	elif not on and _waiting_panel != null:
		_waiting_panel.queue_free()
		_waiting_panel = null
		_waiting_label = null


func _update_waiting(delta: float) -> void:
	if _waiting_panel == null:
		return
	_waiting_dots = fmod(_waiting_dots + delta * 2.0, 4.0)
	var ready := 0
	var missing := PackedStringArray()
	for id in NetSession.players:
		if NetSession.players[id].loaded:
			ready += 1
		else:
			missing.append(NetSession.players[id].name)
	var text := "En attente des autres joueurs" + ".".repeat(int(_waiting_dots))
	text += "\n%d / %d prêts" % [ready, NetSession.players.size()]
	if missing.size() > 0 and missing.size() <= 3:
		text += "  —  on attend " + ", ".join(missing)
	_waiting_label.text = text
	# centré, un peu au-dessus du milieu (le pingouin est au centre)
	var view: Vector2 = _ui_root.size   # [RESPONSIVE 1.14] taille en unités du HUD
	_waiting_panel.reset_size()
	_waiting_panel.position = Vector2((view.x - _waiting_panel.size.x) * 0.5, view.y * 0.22)


# [MAÎTRE 1.19] clin d'œil du maître ninja (voir MasterWink.gd). Créé à la
# première figure réussie, puis réutilisé.
var _master: Control = null

func show_master_wink() -> void:
	if _master == null or not is_instance_valid(_master):
		_master = preload("res://src/ui/race/MasterWink.gd").new()
		(_ui_root if _ui_root != null else self).add_child(_master)
	_master.play()
	# [SONS DE LÉO 1.94 bis] +2 dB au lieu de -4 (+6 dB) : choix de l'équipe à
	# l'écoute, le « ding » de figure réussie (joué en même temps) le couvrait
	Sfx.play("maitre_clin", 2.0)   # [BRUITAGES 1.34] petit « ting »


# --- [BONUS 1.20] Bandeau « BONUS HALF-PIPE » après l'arrivée ------------------
# [MENUS 2.1] (maquette 28) : avant, deux lignes de texte jaune posées sur le
# décor, difficiles à lire sur la neige. Maintenant un bandeau sur fond sombre :
# « ARRIVÉE 1:00.4 · NOUVEAU RECORD ! » puis une BARRE jaune qui se vide
# pendant les 30 s de bonus, avec « BONUS : 28 s — tes figures comptent encore ».
var _bonus_label: Label = null
var _bonus_panel: PanelContainer = null   # [MENUS 2.1] fond sombre du bandeau
var _bonus_bar: Control = null            # [MENUS 2.1] barre de temps du bonus
var _bonus_ratio := 1.0                   # [MENUS 2.1] part du bonus qui reste (0 à 1)

func show_bonus(time: float, is_record: bool, previous_best: float, seconds: float) -> void:
	if _bonus_label == null:
		_bonus_panel = PanelContainer.new()
		_bonus_panel.name = "BandeauBonus21"
		_bonus_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bonus_panel.add_theme_stylebox_override("panel", Menu21._flat(Color(0.086, 0.118, 0.204, 0.82), 22, 0, Color.TRANSPARENT, 26, 10))
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bonus_panel.add_child(box)
		_bonus_label = _make_label(28, Color(1, 0.94, 0.4))
		_bonus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_bonus_label.add_theme_font_override("font", Menu21.FONT_BOLD)
		box.add_child(_bonus_label)
		_bonus_bar = Control.new()
		_bonus_bar.custom_minimum_size = Vector2(560, 26)
		_bonus_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bonus_bar.draw.connect(_draw_bonus_bar.bind(_bonus_bar))
		box.add_child(_bonus_bar)
		# [ARRIVÉE 2.18] bouton « Résultats ▶ » : passe le bonus (RaceManager.
		# skip_bonus). La touche affichée suit l'appareil : Entrée au clavier,
		# Back à la manette ; au doigt et à la souris, on touche le bouton.
		var skip := Button.new()
		skip.name = "PasserBonus"
		skip.focus_mode = Control.FOCUS_NONE   # pas de focus : A / Espace restent des sauts
		skip.add_theme_font_override("font", Menu21.FONT_BOLD)
		skip.add_theme_font_size_override("font_size", 17)
		skip.add_theme_color_override("font_color", Color(0.05, 0.07, 0.14))
		skip.add_theme_color_override("font_hover_color", Color(0.05, 0.07, 0.14))
		skip.add_theme_color_override("font_pressed_color", Color(0.05, 0.07, 0.14))
		skip.add_theme_stylebox_override("normal", Menu21._flat(Color(1, 1, 1, 0.92), 16, 0, Color.TRANSPARENT, 16, 6))
		skip.add_theme_stylebox_override("hover", Menu21._flat(Menu21.YEL, 16, 0, Color.TRANSPARENT, 16, 6))
		skip.add_theme_stylebox_override("pressed", Menu21._flat(Menu21.YEL, 16, 0, Color.TRANSPARENT, 16, 6))
		skip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		skip.mouse_filter = Control.MOUSE_FILTER_STOP
		skip.text = _skip_bonus_text()
		skip.pressed.connect(RaceManager.skip_bonus)
		box.add_child(skip)
		(_ui_root if _ui_root != null else self).add_child(_bonus_panel)
	var head := "ARRIVÉE  " + RaceManager.format_time(time)
	if is_record:
		head += "  ·  NOUVEAU RECORD !"
		if RaceManager.hook_auto_used:   # [GRAPPIN AUTO 2.42]
			head += " ⚓"
	set_meta("bonus_head", head)
	if is_record:
		set_best(time)
	set_bonus_left(seconds)


func set_bonus_left(seconds: float) -> void:
	if _bonus_label == null:
		return
	_bonus_label.text = str(get_meta("bonus_head", ""))
	_bonus_ratio = clampf(seconds / RaceManager.BONUS_TIME, 0.0, 1.0)
	_bonus_bar.set_meta("secs", int(ceil(maxf(seconds, 0.0))))
	_bonus_bar.queue_redraw()
	var view: Vector2 = _ui_root.size if _ui_root != null else get_viewport().get_visible_rect().size
	_bonus_panel.reset_size()
	# centré en haut, mais jamais sur le chrono et le record (en haut à gauche)
	_bonus_panel.position = Vector2(maxf((view.x - _bonus_panel.size.x) * 0.5, 330.0), 24.0)


## [ARRIVÉE 2.18] Texte du bouton « passer le bonus » selon l'appareil.
func _skip_bonus_text() -> String:
	match Settings.controls:
		Settings.GAMEPAD:
			return "Résultats ▶   (Back)"
		Settings.TOUCH:
			return "Résultats ▶"
	return "Résultats ▶   (Entrée)"


## [MENUS 2.1] Barre du bonus : piste sombre, partie jaune qui se vide, texte
## « BONUS : 28 s — tes figures comptent encore » par-dessus.
func _draw_bonus_bar(bar: Control) -> void:
	if not is_instance_valid(bar):
		return
	var r := Rect2(Vector2.ZERO, bar.size)
	var track := Menu21._flat(Color(0.17, 0.23, 0.35), 13, 0, Color.TRANSPARENT, 0, 0)
	bar.draw_style_box(track, r)
	if _bonus_ratio > 0.0:
		var fill := Menu21._flat(Menu21.YEL, 13, 0, Color.TRANSPARENT, 0, 0)
		bar.draw_style_box(fill, Rect2(r.position, Vector2(maxf(26.0, r.size.x * _bonus_ratio), r.size.y)))
	var txt := "BONUS : %d s  —  tes figures comptent encore" % int(bar.get_meta("secs", 0))
	var f: Font = Menu21.FONT_BOLD
	var w: float = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	bar.draw_string_outline(f, Vector2((r.size.x - w) * 0.5, 19), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0.05, 0.07, 0.14))
	bar.draw_string(f, Vector2((r.size.x - w) * 0.5, 19), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)


func show_bonus_end() -> void:
	if _bonus_panel != null:
		_bonus_panel.queue_free()
	_bonus_panel = null
	_bonus_label = null
	_bonus_bar = null


## [TUTO 1.41] Ateliers du tuto : pas de chrono, de record ni de total des
## figures à l'écran (ils n'ont de sens que pendant la course finale). Le
## mode Chill les garde cachés de toute façon.
func set_tutorial_intro(on: bool) -> void:
	var show := not on and not chill_mode
	_time_label.visible = show
	_best_label.visible = show
	_tricks_label.visible = show


func set_best(best: float) -> void:
	if best == -2.0:   # [MULTI] code spécial envoyé par RaceManager avant le départ
		_best_label.text = "En attente des autres joueurs…"
		return
	_best_label.text = ("Record  " + RaceManager.format_time(best)) if best >= 0.0 else "Pas encore de record"
	if best >= 0.0:   # [GRAPPIN AUTO 2.42] record fait avec le grappin automatique
		_best_label.text += RaceManager.hook_auto_mark(RaceManager.level_path)
	# [MODES 1.25] + la prochaine médaille à décrocher (ou l'or, déjà eu)
	if RaceManager.gold_time > 0.0:
		var have: int = RaceManager.get_best_medal(RaceManager.level_path)
		var target: int = clampi(have + 1, 1, 3)
		var times: Array = RaceManager.medal_times()   # [bronze, argent, or]
		_best_label.text += "   ·   %s  %s" % [RaceManager.MEDAL_NAMES[target].capitalize(), RaceManager.format_time(times[target - 1])]


## [MULTI] Affiche le compte à rebours (secondes restantes ; <= 0 -> "GO !").
var _last_count := -1   # [BRUITAGES 1.34] dernier chiffre annoncé

func show_countdown(remaining: float) -> void:
	_countdown_label.visible = true
	if remaining > 0.0:
		_countdown_label.text = str(ceili(remaining))
		if ceili(remaining) != _last_count:   # [BRUITAGES 1.34] « tic » à chaque chiffre
			_last_count = ceili(remaining)
			Sfx.play("decompte_bip", 0.0, 1.0)
		_best_label.text = "Prêt ?"
	elif _go_timer <= 0.0:
		_countdown_label.text = "GO !"
		_go_timer = 0.8
		Sfx.play("decompte_go", 0.0, 1.0)   # [BRUITAGES 1.34]
		set_best(RaceManager.get_best_time(RaceManager.level_path))


## [MULTI] Classement en direct : liste [[nom, temps, score], ...] (temps -1 = en course).
## [SCORE 1.5] classé au score ; le temps reste affiché.
func set_ranking(ranking: Array) -> void:
	if chill_mode:
		return   # [MODES 1.25] pas de classement en Chill
	var lines := PackedStringArray()
	var rank := 1
	for entry in ranking:
		if entry[1] >= 0.0:
			lines.append("%d. %s   %d pts  (%s)" % [rank, entry[0], entry[2], RaceManager.format_time(entry[1])])
			rank += 1
		else:
			lines.append("%s   …" % entry[0])
	_ranking_label.text = "\n".join(lines)
	_ranking_label.visible = ranking.size() > 0


func show_result(time: float, is_record: bool, previous_best: float, score := {}) -> void:
	if is_record:
		_result_label.text = "NOUVEAU RECORD !\n" + RaceManager.format_time(time)
		if previous_best >= 0.0:
			_result_label.text += "  (-%.2f s)" % (previous_best - time)
		set_best(time)
	else:
		_result_label.text = "Temps : " + RaceManager.format_time(time) + "\nRecord : " + RaceManager.format_time(previous_best)
	_result_label.text += _score_text(score)   # [SCORE 1.5]
	_result_panel.visible = true
	_result_panel.reset_size()
	_center_result()
	_show_then_fade(_result_panel, _result_label.text)   # [BANDEAUX DISCRETS 1.55] lisible 3 s puis presque transparent


## [SCORE 1.5] Détail du score sous le temps : vitesse + figures = SCORE.
func _score_text(score: Dictionary) -> String:
	if score.is_empty():
		return ""
	# [BARÈME 2.45] course : « Vitesse + Style », avec les points de figures
	# bruts qui ont donné le style ; défi figures (TrickAttack, pas de "style") :
	# comme avant
	#   avant : var t := "\n\nVitesse %d  +  Figures %d\nSCORE  %d" % [score.speed, score.tricks, score.score]
	var t: String
	if score.has("style"):
		t = "\n\nVitesse %d  +  Style %d\nSCORE  %d\n(figures : %d pts)" % [score.speed, score.style, score.score, score.tricks]
	else:
		t = "\n\nVitesse %d  +  Figures %d\nSCORE  %d" % [score.speed, score.tricks, score.score]
	# [MODES 1.25] la médaille (remplace le rappel du « temps de référence »)
	if score.has("medal"):
		if score.medal > 0:
			t += "\nMÉDAILLE %s%s" % [RaceManager.MEDAL_NAMES[score.medal], "  (nouvelle !)" if score.get("new_medal", false) else ""]
		else:
			# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°42
			#   avant : « "\nPas de médaille  (bronze : %s)" »
			t += "\nPas de médaille. Bronze en %s" % RaceManager.format_time(score.gold_time * RaceManager.BRONZE_FACTOR)
		if score.medal < 3:
			t += "\nOr : %s" % RaceManager.format_time(score.gold_time)
	if score.is_best_score and score.best_score >= 0:
		t += "\nMeilleur score !"   # (pas affiché la toute 1re fois)
	elif not score.is_best_score and score.best_score >= 0:
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°43
		#   avant : « "\n(meilleur : %d)" »
		t += "\nTon meilleur : %d" % score.best_score
	return t


## [SCORE 1.5] Total des points de figures (en haut à gauche).
func set_trick_points(total: int) -> void:
	_tricks_label.text = "Figures  %d pts" % total


## [SCORE 1.5] Figures en jeu pendant le saut ("" = rien en jeu).
func set_pending(text: String) -> void:
	_pending_label.text = text


## [SCORE 1.5] Message bref : points gagnés (jaune) ou perdus (rouge).
func show_trick_popup(text: String, color: Color) -> void:
	_popup_label.text = text
	_popup_label.add_theme_color_override("font_color", color)
	_popup_label.modulate.a = 1.0
	_popup_timer = 1.6


## [MULTI] Résultat d'une course en réseau : la place avant tout.
func show_multi_result(time: float, rank: int, total: int, score := {}) -> void:
	var place := "1re place !" if rank == 1 else "%de place" % rank
	_result_label.text = place + "\n" + RaceManager.format_time(time) + _score_text(score)
	# d'autres joueurs encore en course ? (le classement se complète en haut à droite)
	var finished := 0
	for entry in NetSession.ranking():
		if entry[1] >= 0.0:
			finished += 1
	if finished < total:
		_result_label.text += "\nEn attente des autres…"
	_result_panel.visible = true
	_result_panel.reset_size()
	_center_result()
	_show_then_fade(_result_panel, _result_label.text)   # [BANDEAUX DISCRETS 1.55] idem en multi (revient 3 s à chaque mise à jour)


func _center_result() -> void:
	var vs: Vector2 = _ui_root.size if _ui_root != null else _result_panel.get_viewport_rect().size   # [RESPONSIVE 1.14]
	_result_panel.position = (vs - _result_panel.size) * 0.5 - Vector2(0, 80)


# --- [MODES 1.25] Arrivée en mode Chill ------------------------------------------
# Bandeau en haut : « BRAVO ! » + ce qu'on peut faire ensuite. Avec un
# half-pipe, le niveau reste ouvert : bouton « Menu » pour partir quand on veut
# (en solo ; en multi, on rentre au salon tous ensemble, cf. NetSession).
func show_chill_finish(free_ride: bool) -> void:
	if _chill_panel == null:
		_chill_panel = PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.06, 0.1, 0.22, 0.85)
		style.border_color = Color(1, 0.94, 0.4)
		style.set_border_width_all(3)
		style.set_corner_radius_all(12)
		style.set_content_margin_all(14)
		_chill_panel.add_theme_stylebox_override("panel", style)
		_chill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := VBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_chill_panel.add_child(box)
		_chill_label = _make_label(26, Color(1, 0.94, 0.4))
		_chill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(_chill_label)
		# [CHILL 1.38] le bouton « Menu » de ce bandeau est retiré (demande de
		# Manu : il ne répondait pas) ; pour partir, on passe par le menu pause
		# (Échap, bouton pause tactile ou manette), qui marche partout.
		(_ui_root if _ui_root != null else self).add_child(_chill_panel)
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°40
	#   avant : « var text := "BRAVO !  Arrivé" »
	var text := "ARRIVÉ !"
	if free_ride:
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°41
		#   avant : « text += "\nReste faire des figures autant que tu veux" »
		text += "\nLe half-pipe est à toi."
		# [MENUS 2.1] « (pour partir : menu pause) » remplacé par deux vrais
		# boutons, sous le bandeau (voir _chill_buttons21)
		if not NetSession.in_race:
			_chill_buttons21()
	if NetSession.in_race:
		var arrived := 0
		for entry in NetSession.ranking():
			if entry[1] >= 0.0:
				arrived += 1
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°44
		#   avant : « "\n%d / %d arrivés  ·  retour au salon ensemble" »
		text += "\n%d / %d arrivés · retour au salon à la fin" % [arrived, NetSession.players.size()]
	_chill_label.text = text
	_chill_panel.reset_size()
	var view: Vector2 = _ui_root.size if _ui_root != null else get_viewport().get_visible_rect().size
	_chill_panel.position = Vector2((view.x - _chill_panel.size.x) * 0.5, 60.0)
	_show_then_fade(_chill_panel, _chill_label.text)   # [BANDEAUX DISCRETS 1.55] « BRAVO ! » lisible 3 s puis presque transparent


# =============================================================================
#  [MENUS 2.1] Fins de course : boutons et carte de résultat
# -----------------------------------------------------------------------------
#  Avant : en Chill, il fallait savoir ouvrir le menu pause pour partir ; en
#  Score, le résultat restait 4 s dans le bandeau puis le jeu revenait TOUT
#  SEUL à la liste des niveaux (pas le temps de lire, pas de « Rejouer »).
#  Maintenant (maquettes 27 et 29) :
#   - Chill (half-pipe) : on peut toujours glisser autant qu'on veut ; deux
#     boutons discrets « Niveau suivant » et « Menu » sous le bandeau BRAVO ;
#   - Score : à la fin du bonus, le jeu ATTEND le joueur et montre une carte :
#     médaille en grand, temps, or, ancien record, score ; Rejouer / Niveau
#     suivant / Niveaux. (FinishGate n'appelle plus le changement de scène.)
# =============================================================================
var _chill_row21: HBoxContainer = null


func _chill_buttons21() -> void:
	if _chill_row21 != null and is_instance_valid(_chill_row21):
		return
	_chill_row21 = HBoxContainer.new()
	_chill_row21.name = "BoutonsChill21"
	_chill_row21.theme = Menu21.theme()
	_chill_row21.add_theme_constant_override("separation", 12)
	var next := Menu21.next_level(RaceManager.level_path)
	# [FIN DISCRÈTE 2.3] Demande de l'équipe (08/12) : les deux gros boutons
	# texte au milieu de l'écran (« Niveau suivant », « Menu ») cachaient le
	# half-pipe où l'on continue à glisser. Ils deviennent deux PETITS BOUTONS
	# RONDS À ICÔNE, en haut à gauche (coin vide en Chill : le chrono y est
	# caché), avec un mot très discret dessous. Mêmes actions qu'avant.
	#   ▶|  = niveau suivant      ⌂ = menu (retour à la liste des niveaux)
	# En haut à gauche, ils restent hors de la zone du joystick tactile
	# (TouchControls : x < 38 % ET y > 22 % de l'écran).
	var buttons := []
	if next != "":
		buttons.append(["next", "suivant", func(): get_tree().change_scene_to_file(next)])
	buttons.append(["home", "menu", func(): get_tree().change_scene_to_file(_back_scene21())])
	for bd in buttons:
		var col := _icon_button21(bd[0], bd[1])
		var b: Button = col.get_child(0)
		var action: Callable = bd[2]
		b.pressed.connect(func():
			get_tree().paused = false
			action.call())
		_chill_row21.add_child(col)
	(_ui_root if _ui_root != null else self).add_child(_chill_row21)
	_chill_row21.reset_size()
	_place_chill_buttons21.call_deferred()


## [FIN DISCRÈTE 2.3] Petit bouton rond à icône + mot discret dessous.
## `icon` : "next" (▶|) ou "home" (maison). Renvoie la colonne (bouton en
## enfant 0, légende en enfant 1). L'icône est DESSINÉE (draw_*) plutôt
## qu'écrite avec un caractère spécial : rendu identique partout, sans
## dépendre des glyphes de la police.
func _icon_button21(icon: String, caption: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := Button.new()
	b.name = "Icone_" + icon
	b.custom_minimum_size = Vector2(56, 56)
	b.focus_mode = Control.FOCUS_NONE   # pas de cadre de focus jaune autour
	b.add_to_group("touch_block")   # un toucher ici ne lance pas le grappin
	b.tooltip_text = "Niveau suivant" if icon == "next" else "Menu"
	# fond rond sombre et translucide (plus clair au survol, plus sombre appuyé)
	for st in [["normal", 0.55], ["hover", 0.75], ["pressed", 0.9]]:
		b.add_theme_stylebox_override(st[0], Menu21._flat(Color(Menu21.NAVY, st[1]), 28, 2, Color(1, 1, 1, 0.55), 0, 0))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	# icône blanche dessinée par-dessus le fond du bouton
	b.draw.connect(func():
		var c := b.size * 0.5
		var w := Color(1, 1, 1, 0.92)
		if icon == "next":
			# triangle « lecture » + barre verticale : ▶|
			b.draw_colored_polygon(PackedVector2Array([c + Vector2(-11, -12), c + Vector2(7, 0), c + Vector2(-11, 12)]), w)
			b.draw_rect(Rect2(c + Vector2(8, -12), Vector2(5, 24)), w)
		else:
			# petite maison : toit (triangle) + corps (rectangle) + porte creusée
			b.draw_colored_polygon(PackedVector2Array([c + Vector2(-15, -2), c + Vector2(0, -15), c + Vector2(15, -2)]), w)
			b.draw_rect(Rect2(c + Vector2(-10, -3), Vector2(20, 16)), w)
			b.draw_rect(Rect2(c + Vector2(-3, 4), Vector2(6, 9)), Color(Menu21.NAVY, 0.9)))
	col.add_child(b)
	# mot discret sous l'icône (pour qui ne devine pas le symbole)
	var l := Label.new()
	l.text = caption
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(l)
	return col


func _place_chill_buttons21() -> void:
	if _chill_row21 == null or not is_instance_valid(_chill_row21) or _chill_panel == null:
		return
	_chill_row21.reset_size()
	# [FIN DISCRÈTE 2.3] en haut à gauche (avant : centrés sous le bandeau BRAVO)
	_chill_row21.position = Vector2(18, 14)


## Écran où l'on revient (« Menu », « Niveaux ») : celui de la ligne
## d'arrivée (niveaux dessinés : « Mes niveaux » / Communauté), sinon le
## menu des niveaux.
func _back_scene21() -> String:
	var gate = get_tree().get_first_node_in_group("finish_gate")
	if gate != null and "next_scene_path" in gate and str(gate.next_scene_path) != "":
		return str(gate.next_scene_path)
	return "res://src/screens/LevelSelectionScreen.tscn"


## Carte de résultat en Score (appelée par RaceManager.show_end_card21, quand
## le score final est connu). `back_path` : écran de la ligne d'arrivée.
func show_end_card21(back_path: String) -> void:
	_result_panel.visible = false   # l'ancien bandeau laisse la place à la carte
	show_bonus_end()
	var sc: Dictionary = RaceManager.last_score
	var rec: Dictionary = RaceManager._finish_record
	var t: float = RaceManager.race_time
	var lname := Menu21.level_name(RaceManager.level_path)
	if lname == "":
		lname = DrawnLevel.current_name if DrawnLevel.current_name != "" else "Arrivée"
	var lines := []
	if float(sc.get("gold_time", 0.0)) > 0.0:
		lines.append(["Or", RaceManager.format_time(float(sc.gold_time))])
	var prev: float = float(rec.get("previous_best", -1.0))
	if prev >= 0.0:
		lines.append(["Ancien record" if rec.get("is_record", false) else "Record", RaceManager.format_time(prev)])
	if sc.has("score"):
		lines.append(["Score", "%d pts" % int(sc.score)])
		# [BARÈME 2.45] course : vitesse + style (et les points de figures qui
		# ont donné le style, bonus du half-pipe compté à moitié) ; défi
		# figures (pas de "style") : comme avant
		#   avant : lines.append(["   vitesse + figures", "%d + %d" % [...speed, ...tricks]])
		if sc.has("style"):
			lines.append(["   vitesse + style", "%d + %d" % [int(sc.get("speed", 0)), int(sc.get("style", 0))]])
			lines.append(["   figures", "%d pts" % int(sc.get("tricks", 0))])
		else:
			lines.append(["   vitesse + figures", "%d + %d" % [int(sc.get("speed", 0)), int(sc.get("tricks", 0))]])
	var highlight := ""
	if rec.get("is_record", false):
		highlight = "NOUVEAU RECORD !"
		if RaceManager.hook_auto_used:   # [GRAPPIN AUTO 2.42] marque « grappin auto »
			highlight += "  ⚓ grappin auto"
	elif sc.get("new_medal", false):
		highlight = "NOUVELLE MÉDAILLE !"
	elif sc.get("is_best_score", false) and int(sc.get("best_score", -1)) >= 0:
		highlight = "MEILLEUR SCORE !"
	var buttons := [["Rejouer", "primary", func(): get_tree().reload_current_scene()]]
	var next := Menu21.next_level(RaceManager.level_path)
	if next != "":
		buttons.append(["Niveau suivant", "light", func(): get_tree().change_scene_to_file(next)])
	buttons.append(["Niveaux", "", func(): get_tree().change_scene_to_file(back_path)])
	Menu21.result_card(_ui_root if _ui_root != null else self, {
		"title": lname, "highlight": highlight, "medal": int(sc.get("medal", 0)),
		"big": RaceManager.format_time(t), "lines": lines, "buttons": buttons})
