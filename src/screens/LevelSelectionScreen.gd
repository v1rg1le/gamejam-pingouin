extends Control
# =============================================================================
#  LevelSelectionScreen.gd — écran de sélection des niveaux
# -----------------------------------------------------------------------------
#  [FINITION 13/11] nouvelle mise en page (l'ancienne scène est conservée dans
#  src/screens/archive/LevelSelectionScreen_v1.tscn) :
#   - titre en haut, panneau "COURSES" (niveaux avec arrivée, le tuto en
#     premier) et panneau "CHILL" (niveaux sans fin, avec l'étiquette CHILL
#     d'origine, dans le bon sens) ;
#   - navigation complète au clavier / à la manette : le tuto a le focus au
#     démarrage, flèches / stick pour se déplacer, Entrée / A pour lancer ;
#   - bouton "Retour" (utile sur mobile, où il n'y a pas de touche Échap) ;
#   - numéro de version lu dans les réglages du projet (application/config/version).
#  [FANTÔMES] (étape 5) :
#   - le record de chaque course est affiché sur son bouton ;
#   - interrupteur "Courir contre mon fantôme" (mémorisé entre les parties) ;
#   - sur PC, bouton "Dossier des fantômes" : ouvre le dossier où sont rangés
#     les fichiers .ghost (pour en envoyer un à un ami, ou déposer le sien).
#  [OPTIONS 1.7] bouton "Options" -> src/screens/OptionsScreen.tscn
#  [MULTI] (étape 6) bouton "Multijoueur" -> salon réseau local
#   (src/screens/MultiplayerLobby.tscn).
#  [MENU UNIQUE 1.37] demande de Manu : plus de panneau « CHILL » à droite.
#   Tous les niveaux sont dans le panneau COURSES, rangés sur deux colonnes
#   (nœud « Grid », un GridContainer) pour que la liste tienne sur un écran de
#   téléphone sans tout rétrécir. Le choix Chill / Score s'applique à tous.
#   - 704, 917 et Half-pipe n'ont pas d'arrivée : ils restent en glisse libre
#     dans les deux modes (RaceManager les traite déjà ainsi) ; en Score, leur
#     bouton l'indique (« · glisse libre »).
#   - « ∞ Sans fin ∞ » suit le mode (Chill = sans vies, Score = vies + mètres) :
#     l'ancien bouton « Sans fin » du panneau CHILL faisait doublon.
#   - L'ancien panneau CHILL n'est pas supprimé, seulement masqué (visible =
#     false dans la scène) : son étiquette CHILL d'origine et le bouton vers
#     LevelEndlessChill.tscn y restent, prêts à resservir.
#  [MENUS 1.61] nouveau plan de l'équipe (croquis) : un seul grand panneau,
#   - en haut, « MODE : ○ CHILL / ● SCORE » avec une phrase sous chaque choix ;
#   - trois colonnes : « Autres modes » (Tutoriel, Sans fin, Niveaux custom),
#     « Niveaux » (les 6 courses avec arrivée, dont L'Œuf) et « Défis
#     figures » (704, 917, Half-pipe) — ce dernier titre devient « Glisse
#     libre » en Chill (pas de défi chronométré dans ce mode) ;
#   - « Niveaux custom » ouvre « Mes niveaux », qui a deux onglets (Mes
#     niveaux / Communauté) ; le bouton « Niveaux de la communauté » reste
#     dans la scène mais masqué ;
#   - fantôme (interrupteur + dossier) : déplacés dans Options (ils y étaient
#     déjà) ; les nœuds restent ici, masqués ;
#   - le logo « Pinpouin » passe en bas à droite, à côté du numéro de version ;
#   - en Score, chaque bouton montre son record sur une 2e ligne ;
#   - largeur : règle commune des menus (MenuLayout : marge de 5 %).
#  Les boutons de niveau restent des ChangeSceneButton : on ajoute un niveau
#  en dupliquant un bouton de « Grid » dans l'éditeur et en changeant
#  next_scene_path.
# =============================================================================

@onready var first_button: Button = $Margin/VBox/Columns/RacesPanel/VBox/Cols/LeftCol/ButtonBateau   # [MENUS 1.61] colonne « Autres modes »
@onready var back_button: Button = $Margin/VBox/Bottom/BackButton
@onready var version_label: Label = $Margin/VBox/Bottom/VersionLabel
@onready var ghost_toggle: CheckButton = $Margin/VBox/Bottom/GhostToggle
@onready var ghost_folder_button: Button = $Margin/VBox/Bottom/GhostFolderButton
@onready var multi_button: Button = $Margin/VBox/Bottom/MultiButton   # [MULTI]
@onready var options_button: Button = $Margin/VBox/Bottom/OptionsButton   # [OPTIONS 1.7]
@onready var races_box: VBoxContainer = $Margin/VBox/Columns/RacesPanel/VBox
@onready var races_grid: GridContainer = $Margin/VBox/Columns/RacesPanel/VBox/Cols/MidCol/Grid   # [MENUS 1.61] colonne « Niveaux »
@onready var left_col: VBoxContainer = $Margin/VBox/Columns/RacesPanel/VBox/Cols/LeftCol     # [MENUS 1.61]
@onready var right_col: VBoxContainer = $Margin/VBox/Columns/RacesPanel/VBox/Cols/RightCol   # [MENUS 1.61]
@onready var right_header: Label = $Margin/VBox/Columns/RacesPanel/VBox/Cols/RightCol/RightHeader
@onready var right_sub: Label = $Margin/VBox/Columns/RacesPanel/VBox/Cols/RightCol/RightSub

## [MENU UNIQUE 1.37] Niveaux sans ligne d'arrivée : toujours en glisse libre,
## même quand le mode Score est choisi (pas de chrono, de record ni de médaille).
const FREE_RIDE_LEVELS := [
	"res://src/levels/LevelChill704.tscn",
	"res://src/levels/LevelChill917.tscn",
	"res://src/levels/LevelHalfPipe.tscn",
]


func _ready() -> void:
	# [RESPONSIVE 1.14] le grand titre « Pinpouin le ninja » se réduit quand
	# l'écran est peu haut (téléphone en paysage, interface agrandie) : il
	# prend la place qui reste au-dessus des listes, sans déborder.
	# [MENUS 1.61] le logo est maintenant un petit logo en bas à droite (plan
	# de l'équipe) : la place libérée en haut va aux colonnes de niveaux.
	var title: TextureRect = $Margin/VBox/Bottom/Title
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# [MENUS 1.61] largeur commune des menus : marge de 5 % de chaque côté
	MenuLayout.fit($Margin)
	MenuLayout.widen_panels($Margin/VBox/Columns)
	version_label.text = "v" + str(ProjectSettings.get_setting("application/config/version", "?"))
	back_button.pressed.connect(_go_back)
	multi_button.pressed.connect(func():   # [MULTI] vers le salon multijoueur
		get_tree().change_scene_to_file(NetSession.LOBBY_SCENE))
	options_button.pressed.connect(func():   # [OPTIONS 1.7] aide, son, échange de fantômes
		get_tree().change_scene_to_file("res://src/screens/OptionsScreen.tscn"))
	# [MODES 1.25] choix du mode (Chill / Score) en haut de la liste des
	# courses, puis records et médailles sur les boutons (mode Score seulement)
	_build_mode_switch()
	_refresh_mode()
	# [FANTÔMES] interrupteur fantôme + dossier (PC uniquement : sur téléphone on
	# ne peut pas ouvrir un dossier de l'appli dans un explorateur de fichiers)
	ghost_toggle.button_pressed = RaceManager.ghost_enabled
	ghost_toggle.toggled.connect(RaceManager.set_ghost_enabled)
	# (visibilité du bouton « Dossier des fantômes » : voir _refresh_mode, [MODES 1.25])
	# [WEB 1.17] pas de multijoueur dans le navigateur (ENet / UDP indisponibles)
	if Settings.is_web:
		multi_button.visible = false
	ghost_folder_button.pressed.connect(func():
		OS.shell_open(ProjectSettings.globalize_path(RaceManager.GHOST_DIR)))
	# [MENUS 2.1] « Quitter le jeu » est maintenant sur l'écran titre, avec une
	# vraie fenêtre de confirmation (Menu21.confirm_quit) : plus ici.
	# _add_quit_button()   # [QUITTER 1.73] (fonction gardée plus bas, plus appelée)
	# [MENUS 2.1] Nouveau menu en cartes (voir la section [MENUS 2.1] en bas).
	# L'ancien panneau (trois colonnes de boutons texte) reste dans la scène,
	# MASQUÉ : ses nœuds et toutes les variables ci-dessus restent valables.
	$Margin.visible = false
	$Background.visible = false
	_build_menu21()
	# Si le joueur passe au clavier/manette en cours de route, on lui donne un focus
	Settings.controls_changed.connect(func(scheme):
		if scheme != Settings.TOUCH and get_viewport().gui_get_focus_owner() == null:
			_focus_first())


func _unhandled_input(_event: InputEvent) -> void:
	if Input.is_action_just_pressed("ui_cancel"):
		_go_back()


func _go_back() -> void:
	# [MENUS 2.1] depuis une grille (Niveaux, Glisse libre), « Retour » revient
	# au hub Solo ; depuis le hub, à l'écran titre
	if _page != "hub":
		_show_page("hub")
		return
	var error = get_tree().change_scene_to_file("res://src/screens/MainScreen.tscn")
	if error != 0:
		print("ERROR: ", error)


# --- [MODES 1.25] Choix du mode : Chill / Score ---------------------------------
# Deux boutons à bascule (un seul enfoncé à la fois) juste sous « COURSES ».
#  - Chill : pas de chrono ni de score, pas de fantôme, on reste dans le
#    half-pipe d'arrivée autant qu'on veut ;
#  - Score : chrono, record, fantôme, médailles, 30 s de figures bonus.
# Le choix est mémorisé (Settings.game_mode, Chill par défaut). Les records,
# scores et médailles ne s'affichent sur les boutons qu'en mode Score.
var _chill_button: Button
var _score_button: Button
var _mode_hint: Label

func _build_mode_switch() -> void:
	# [MENUS 1.61] plan de l'équipe : « MODE : » à gauche, puis deux choix
	# radio l'un sous l'autre, chacun suivi d'une courte explication. Toute la
	# ligne est cliquable (le bouton radio porte aussi le nom du mode).
	var row := HBoxContainer.new()
	row.name = "ModeRow"
	row.add_theme_constant_override("separation", 22)
	var title := Label.new()
	title.text = "MODE :"
	title.add_theme_font_override("font", preload("res://assets/font/Roboto-Medium.ttf"))
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	var choices := VBoxContainer.new()
	choices.add_theme_constant_override("separation", 2)
	row.add_child(choices)
	var group := ButtonGroup.new()
	_chill_button = _mode_button("CHILL", group, choices, "Pas de score ni de limite de temps")
	_score_button = _mode_button("SCORE", group, choices, "Score, chrono et médailles  ·  défis figures chronométrés")
	races_box.add_child(row)
	races_box.move_child(row, 1)   # juste après le titre « COURSES » (masqué)
	# trait fin sous le choix du mode, comme sur le croquis (sépare les colonnes)
	var line := HSeparator.new()
	line.modulate = Color(1, 1, 1, 0.35)
	races_box.add_child(line)
	races_box.move_child(line, 2)
	_mode_hint = right_sub   # [MENUS 1.61] l'explication du mode est maintenant à côté de chaque choix
	_chill_button.button_pressed = Settings.game_mode == Settings.MODE_CHILL
	_score_button.button_pressed = Settings.game_mode == Settings.MODE_SCORE
	_chill_button.pressed.connect(func():
		Settings.set_option("game_mode", Settings.MODE_CHILL)
		_refresh_mode())
	_score_button.pressed.connect(func():
		Settings.set_option("game_mode", Settings.MODE_SCORE)
		_refresh_mode())


## [MENUS 1.61] un choix radio : rond + NOM du mode (CheckBox d'un
## ButtonGroup) puis son explication, en plus petit.
func _mode_button(text: String, group: ButtonGroup, parent: Control = null, hint: String = "") -> Button:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	var b := CheckBox.new()
	b.text = text
	b.button_group = group
	b.custom_minimum_size = Vector2(150, 36)
	b.add_theme_font_size_override("font_size", 22)
	for c in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color.WHITE if c != "font_pressed_color" and c != "font_hover_pressed_color" else Color(1, 0.94, 0.4))
	# pas de fond de bouton : un vrai choix « radio » (rond + nom), comme sur le
	# croquis ; un léger fond au survol / au focus clavier pour qu'on voie où on est
	for st_name in ["normal", "pressed", "disabled"]:
		b.add_theme_stylebox_override(st_name, StyleBoxEmpty.new())
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(1, 1, 1, 0.10)
	hover.set_corner_radius_all(8)
	for st_name in ["hover", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(st_name, hover)
	line.add_child(b)
	var l := Label.new()
	l.text = hint
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color(0.88, 0.93, 1, 0.9))
	line.add_child(l)
	if parent != null:
		parent.add_child(line)
	return b


func _refresh_mode() -> void:
	var score_mode: bool = Settings.game_mode == Settings.MODE_SCORE
	# [MENU UNIQUE 1.37] textes valables pour toute la liste (704, 917 et Half-pipe compris)
	# le fantôme n'existe qu'en mode Score
	# [MENUS 1.61] fantôme : réglé dans Options (choix de l'équipe), plus ici
	ghost_toggle.visible = false
	ghost_folder_button.visible = false
	# [MENUS 1.61] colonne de droite : défi chronométré en Score, glisse libre en Chill
	right_header.text = "Défis figures" if score_mode else "Glisse libre"
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°52-53
	#   avant : « right_sub.text = "Un max de points dans le temps imparti" if score_mode else "Pas d'arr… »
	right_sub.text = "Le plus de points en un temps donné" if score_mode else "Pas d'arrivée : glisse et fais des figures"
	# [MENU UNIQUE 1.37] les boutons sont maintenant dans la grille « Grid »
	# (séparateurs « · » resserrés et boutons élargis à 380 px dans la scène :
	# sur deux colonnes, la médaille au bout du bouton mordait sur « pts »)
	for b in _level_buttons():
		if not b.has_meta("base_text"):
			b.set_meta("base_text", b.text)
		b.text = b.get_meta("base_text")
		# [MENUS 1.61] en Score, le record va sur une 2e ligne (colonnes plus
		# étroites qu'avant) : tous les boutons de niveau ont alors la même
		# hauteur, record ou pas
		var two_lines: bool = score_mode and not b.next_scene_path.begins_with("res://src/screens/")
		b.custom_minimum_size.y = 64 if two_lines else 52
		var before: String = b.text
		var badge = b.get_node_or_null("MedalBadge")
		if badge == null:
			badge = preload("res://src/ui/MedalBadge.gd").new()
			badge.name = "MedalBadge"
			badge.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
			badge.offset_left = -38
			badge.offset_right = -8
			badge.offset_top = -15
			badge.offset_bottom = 15
			b.add_child(badge)
		badge.medal = 0
		if not score_mode:
			continue
		# [CRÉATEUR 1.45] le bouton « Créer un niveau » ouvre un ÉCRAN (l'éditeur),
		# pas un niveau : ni record, ni score, ni médaille à afficher dessus
		if b.next_scene_path.begins_with("res://src/screens/"):
			continue
		# [MENU UNIQUE 1.37] pas d'arrivée = pas de chrono ni de médaille, même en Score
		if b.next_scene_path in FREE_RIDE_LEVELS:
			# [DÉFI FIGURES 1.43] en Score : défi chronométré de figures
			if TrickAttack.has_challenge(b.next_scene_path):
				var mins: int = int(TrickAttack.TIME_LIMITS[b.next_scene_path.get_file().get_basename()]) / 60
				var line := "%d min" % mins
				var bs: int = RaceManager.get_best_score(b.next_scene_path)
				line += ("  ·  record %d pts" % bs) if bs >= 0 else "  ·  pas encore de score"
				b.text = before + "\n" + line
				badge.medal = RaceManager.get_best_medal(b.next_scene_path)
			else:
				b.text = before + "\nglisse libre"
			continue
		# [SANS FIN 1.33] record en mètres (pas de chrono ni de points)
		if b.next_scene_path.ends_with("LevelEndless.tscn"):
			var bm: int = preload("res://src/levels/endless/EndlessScore.gd").get_best_meters()
			b.text = before + "\n" + (("record " + preload("res://src/levels/endless/EndlessScore.gd").format_meters(bm)) if bm > 0 else "pas encore de record")
			badge.medal = RaceManager.get_best_medal(b.next_scene_path)
			continue
		# [FANTÔMES] record de temps et [SCORE] meilleur score du niveau
		var best: float = RaceManager.get_best_time(b.next_scene_path)
		var best_score: int = RaceManager.get_best_score(b.next_scene_path)
		var rec := PackedStringArray()
		if best >= 0.0:
			rec.append(RaceManager.format_time(best) + RaceManager.hook_auto_mark(b.next_scene_path, true))   # [GRAPPIN AUTO 2.42]
		if best_score >= 0:
			rec.append("%d pts" % best_score)
		b.text = before + "\n" + ("  ·  ".join(rec) if not rec.is_empty() else "pas encore de record")
		badge.medal = RaceManager.get_best_medal(b.next_scene_path)


## [MENUS 1.61] Tous les boutons de niveau des trois colonnes (ceux qui
## ouvrent un niveau ou un écran), dans l'ordre d'affichage.
func _level_buttons() -> Array:
	var out := []
	for col in [left_col, races_grid, right_col]:
		for b in col.get_children():
			if b is Button and b.visible and "next_scene_path" in b and b.next_scene_path != "":
				out.append(b)
	return out


# =============================================================================
#  [QUITTER 1.73] Bouton « Quitter le jeu » dans le menu principal
# -----------------------------------------------------------------------------
#  Demande de l'équipe : il n'y avait pas de moyen de quitter le jeu depuis le
#  menu (seulement dans le menu pause, en pleine course).
#  - Même style que « Options » (copie du bouton), juste après lui en bas.
#  - PC seulement : masqué dans le navigateur (on ne peut pas fermer un
#    onglet) et sur téléphone (on quitte une appli avec le geste « accueil »),
#    comme « Quitter le jeu » du menu pause.
#  - Confirmation comme dans le menu pause : 1er clic -> « Sûr ? Clique
#    encore » (rouge foncé, lisible sur le bouton bleu clair) pendant 3 s ; 2e clic -> le jeu se ferme.
# =============================================================================
const QUIT_CONFIRM_DELAY := 3.0
var _quit_armed := false

func _add_quit_button() -> void:
	if Settings.is_web or Settings.is_mobile_device:
		return
	var b: Button = options_button.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS)
	b.name = "QuitButton"
	b.text = "  Quitter le jeu  "
	options_button.get_parent().add_child(b)
	options_button.get_parent().move_child(b, options_button.get_index() + 1)
	b.pressed.connect(_on_quit_pressed.bind(b))


func _on_quit_pressed(b: Button) -> void:
	if not _quit_armed:
		_quit_armed = true
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°45
		#   avant : « b.text = "  Sûr ? Clique encore  " »
		b.text = "  Sûr ? Appuie encore  "
		b.add_theme_color_override("font_color", Color(0.75, 0.15, 0.05))
		b.add_theme_color_override("font_hover_color", Color(0.75, 0.15, 0.05))
		b.add_theme_color_override("font_focus_color", Color(0.75, 0.15, 0.05))
		get_tree().create_timer(QUIT_CONFIRM_DELAY).timeout.connect(func():
			if is_instance_valid(b):
				_quit_armed = false
				b.text = "  Quitter le jeu  "
				b.remove_theme_color_override("font_color")
				b.remove_theme_color_override("font_hover_color")
				b.remove_theme_color_override("font_focus_color"))
		return
	get_tree().quit()


# =============================================================================
#  [MENUS 2.1] Nouveau menu Solo en CARTES (maquettes 2 à 6 validées)
# -----------------------------------------------------------------------------
#  Retour de l'équipe (revue UX + tableau blanc) : 16 petits boutons texte sur
#  un écran, c'était trop dense, surtout sur téléphone. Le même écran a
#  maintenant trois « pages » (on reste dans la même scène : pas de
#  chargement, et FinishGate / le menu pause ramènent toujours ici) :
#    "hub"     SOLO · Que veux-tu faire ?  4 grandes cartes illustrées :
#              Tutoriel (badge « Commence ici ! » tant qu'il n'est pas fini),
#              Niveaux, Glisse libre & Sans fin (« Défis figures » en Score),
#              Niveaux custom ;
#    "niveaux" grille 4 × 2 des courses : image, nom en bas, difficulté en
#              haut à gauche, médaille + record en haut à droite (Score) ;
#    "libre"   704 / 917 / Half-pipe + une grande carte « Sans fin ».
#  La bascule CHILL / SCORE est en haut à droite de chaque page (même
#  réglage qu'avant : Settings.game_mode). Retour / Échap : grille -> hub ->
#  écran titre. La page ouverte est gardée (variable statique) : après une
#  course, on revient sur la grille, la carte du niveau joué sélectionnée.
# =============================================================================
var _page := "hub"                 # page ouverte (copie de Menu21.solo_page, gardée entre deux courses)
var _ui21: Dictionary = {}         # squelette de l'écran (Menu21.screen)
var _cards21: Array = []           # cartes de la page affichée
# [CEINTURES 2.31] Demande de l'équipe (19/12) : « l'option Chill et Score ne
# doit être disponible que dans le menu Niveaux et Glisse libre, pas dans le
# tuto ». La bascule CHILL / SCORE (en haut à droite) est donc cachée sur le
# hub et sur la page du dojo. À la place, la page du dojo montre en haut à
# droite la ceinture la plus haute obtenue : c'est le SEUL endroit où elle se
# voit désormais (« on ne verra que dans le dojo la ceinture la plus haute
# acquise », le bandeau sur Pinpouin est retiré).
var _mode21: Control = null        # la bascule CHILL / SCORE (Menu21.mode_toggle)
var _rank21: Control = null        # badge « Ta ceinture » (page du dojo seulement)


func _build_menu21() -> void:
	Menu21.background(self)
	_ui21 = Menu21.screen(self, "Solo")
	# [CEINTURES 2.31] on garde la bascule dans une variable : elle n'est plus
	# montrée que sur les pages « niveaux » et « libre » (voir _show_page).
	#   avant : « (_ui21.header_right as Control).add_child(Menu21.mode_toggle(func(_m): … )) »
	_mode21 = Menu21.mode_toggle(func(_m):
		_refresh_mode()          # anciens boutons (masqués), gardés à jour
		_show_page(_page))       # records / médailles / textes des cartes
	(_ui21.header_right as Control).add_child(_mode21)
	Menu21.nav_bar(_ui21.footer_left, _go_back)
	# page d'arrivée : celle d'avant (après une course), sinon le hub
	_page = Menu21.solo_page
	if _page not in ["hub", "niveaux", "libre", "dojo", "avalanche"]:   # [DOJO 2.22] + page du dojo ; [AVALANCHE 2.39] + Avalanche
		_page = "hub"
	_show_page(_page)


## Affiche une page ("hub", "niveaux" ou "libre").
func _show_page(page: String) -> void:
	_page = page
	Menu21.solo_page = page   # retrouvée en revenant d'une course
	var body: VBoxContainer = _ui21.body
	for c in body.get_children():
		c.queue_free()
	for c in (_ui21.footer_right as Control).get_children():
		c.queue_free()
	_cards21.clear()
	_hub_free()   # [SOLO 2.19] la démo plein écran n'existe que sur le hub
	# [CEINTURES 2.31] Chill / Score seulement pour les courses et la glisse libre
	if _mode21 != null and is_instance_valid(_mode21):
		_mode21.visible = page in ["niveaux", "libre"]
	# [CEINTURES 2.31] badge de la plus haute ceinture : seulement au dojo
	if _rank21 != null and is_instance_valid(_rank21):
		_rank21.queue_free()
	_rank21 = null
	if page == "dojo":
		_rank21 = _dojo_rank_badge()
		(_ui21.header_right as Control).add_child(_rank21)
	var score_mode: bool = Settings.game_mode == Settings.MODE_SCORE
	match page:
		"hub":
			# [MENU SOLO 2.32] plus de sous-titre : « trop de texte » (équipe, 19/12)
			#   avant : « Menu21.set_header(_ui21, "Solo", "Que veux-tu faire ?") »
			Menu21.set_header(_ui21, "Solo", "")
			_build_hub(body, score_mode)
		"niveaux":
			# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°54
			#   avant : « Menu21.set_header(_ui21, "Niveaux", "Courses avec une arrivée") »
			Menu21.set_header(_ui21, "Niveaux", "Des courses avec une arrivée")
			_build_races(body, score_mode)
		"avalanche":
			# [AVALANCHE 2.39] choix du nombre de bots et de leur niveau
			Menu21.set_header(_ui21, "Avalanche" + "\u202f" + "!", "Sème les bots. Le premier à 3 manches gagne.")
			_build_avalanche(body)
		"dojo":
			# [DOJO 2.22] l'écran du dojo (le tuto en est l'Entrée)
			Menu21.set_header(_ui21, "Dojo", "Le Maître t'attend. Une ceinture à la fois.")
			_build_dojo(body)
		"libre":
			if score_mode:
				# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°52
				#   avant : « Menu21.set_header(_ui21, "Défis figures", "Le plus de points dans le temps imparti") »
				Menu21.set_header(_ui21, "Défis figures", "Le plus de points en un temps donné")
			else:
				# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°53
				#   avant : « Menu21.set_header(_ui21, "Glisse libre", "Pas d'arrivée : glisse et figures sans fin") »
				Menu21.set_header(_ui21, "Glisse libre", "Pas d'arrivée : glisse et fais des figures")
			_build_free(body, score_mode)
	_focus_first.call_deferred()


## Focus clavier / manette : la carte du dernier niveau joué, sinon la 1re.
func _focus_first() -> void:
	if Settings.controls == Settings.TOUCH or _cards21.is_empty():
		return
	for c in _cards21:
		if is_instance_valid(c) and c.has_meta("level") and c.get_meta("level") == Settings.last_level:
			c.grab_focus()
			return
	if is_instance_valid(_cards21[0]):
		_cards21[0].grab_focus()


## Grille de cartes (n colonnes) qui prend toute la place du contenu.
func _grid(body: Control, columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.size_flags_vertical = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 24)
	body.add_child(g)
	return g


## Lance un niveau (et le note comme « dernier niveau » pour « Reprendre »).
## [DOJO 2.23] Script du niveau du tuto (pas de class_name) : sa variable
## statique `dojo_belt` dit quelle ceinture lancer.
const BATEAU_GEN := preload("res://src/levels/tutorial/BateauGenerator.gd")
## [DOJO 2.28] Script du half-pipe des ceintures jaune et orange (sa variable
## statique `belt` dit quelle ceinture jouer). Préchargé (comme BATEAU_GEN)
## plutôt que lu par son class_name : le cache des classes n'est pas toujours
## à jour hors de l'éditeur.
const HP_DOJO := preload("res://src/levels/tutorial/HalfPipeDojo.gd")
## [DOJO 2.30] Script de la piste des ceintures verte, bleue et noire (même idée).
const PISTE_DOJO := preload("res://src/levels/tutorial/PisteDojo.gd")

func _launch(path: String) -> void:
	BATEAU_GEN.dojo_belt = ""   # [DOJO 2.23] hors des cartes du dojo, le tuto est l'Entrée
	var err := get_tree().change_scene_to_file(path)
	if err != 0:
		print("ERROR: ", err)


# --- page « hub » ---------------------------------------------------------------
# [SOLO 2.19] Disposition D choisie par l'équipe (13/12, maquette
# « solo-D-apercu-plein-ecran ») : à la place des 4 cartes, une RANGÉE DE
# BOUTONS en bas (même style que l'écran titre : NIVEAUX en jaune, les autres
# en bleu nuit) et, en fond plein écran, la DÉMO ANIMÉE du mode survolé
# (souris) ou sélectionné (clavier / manette) : vraie course enregistrée
# (sprites/ui/demos/hub_*.ogv), avec un fondu enchaîné d'un mode à l'autre.
# Au-dessus des boutons : le nom du mode en grand et une ligne d'infos.
# Sans vidéo, la vignette réaliste du mode sert de fond fixe.
# Les boutons gardent les mêmes actions que les anciennes cartes.
const HUB_FADE := 0.35                 # s : fondu enchaîné entre deux démos
var _hub_bg: Control = null            # fond plein écran (démo + dégradé)
var _hub_video: VideoStreamPlayer = null
var _hub_still: TextureRect = null     # image fixe (si pas de vidéo)
var _hub_title: Label = null           # nom du mode en grand
var _hub_sub: Label = null             # ligne d'infos sous le nom
var _hub_modes: Array = []             # [{title, sub, demo, thumb}]
var _hub_index := -1                   # mode affiché


func _build_hub(body: Control, score_mode: bool) -> void:
	# Tutoriel : « Commence ici ! » tant qu'il n'a jamais été fini
	var cfg := ConfigFile.new()
	cfg.load(RaceManager.CONFIG_PATH)
	var tuto_done: bool = bool(cfg.get_value(TutorialCoach.DONE_SECTION, "done", false))
	var gold := 0
	for r in Menu21.RACES:
		if RaceManager.get_best_medal(r[0]) >= 3:
			gold += 1
	var n_races: int = Menu21.RACES.size()
	_hub_modes = [
		{"title": "Niveaux", "button": "▶  NIVEAUX", "kind": "primary", "image": "solo_niveaux", "label": "NIVEAUX", "demo": "hub_niveaux", "thumb": "LevelGruyere",
			"sub": ("%d courses : chrono, médailles, fantôme  ·  Or %d / %d" % [n_races, gold, n_races]) if score_mode else "%d courses avec une arrivée" % n_races,
			"go": _show_page.bind("niveaux")},
		# [DOJO 2.22] demande de l'équipe (18/12) : le tuto est dans le dojo ;
		# bouton « ★ DOJO » avec « (Tutoriel) » écrit en plus petit dessous,
		# pour qu'un nouveau joueur trouve où commencer. Il ouvre la page du
		# dojo (avant : lançait directement le tuto).
		#   avant : « "title": "Tutoriel", "button": "★  TUTORIEL" »,
		#   sous-titre 2.21 : « 3 ateliers avec le Maître, puis une course »
		{"title": "Dojo", "button": "★  DOJO", "small": "(Tutoriel)", "kind": "", "image": "solo_dojo", "label": "DOJO", "tag": "Tutoriel",
			"badge": ("Commence ici" + "\u202f" + "!") if not tuto_done else "", "demo": "hub_tutoriel", "thumb": "LevelBateau",
			"sub": ("Commence ici !  ·  " if not tuto_done else "") + "Le tuto, puis 6 ceintures avec le Maître",
			"go": _show_page.bind("dojo")},
		{"title": "Défis figures" if score_mode else "Glisse libre", "button": "∞  " + ("DÉFIS FIGURES" if score_mode else "GLISSE LIBRE"), "kind": "", "image": "solo_libre", "label": "DÉFIS FIGURES" if score_mode else "GLISSE LIBRE", "demo": "hub_libre", "thumb": "LevelChill704",
			"sub": "704, 917, Half-pipe  ·  ∞ Sans fin",
			"go": _show_page.bind("libre")},
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°57
		#   avant : « {"title": "Niveaux custom", "button": "✎  CUSTOM" »
		{"title": "Niveaux des joueurs", "button": "✎  CRÉATIONS", "kind": "", "image": "solo_creations", "label": "CRÉATIONS", "demo": "hub_custom", "thumb": "LevelGruyereSurprise",
			"sub": "Mes niveaux  ·  Communauté  ·  Créer le tien",
			"go": func():
				Menu21.custom_return = "res://src/screens/LevelSelectionScreen.tscn"
				get_tree().change_scene_to_file("res://src/screens/MyLevelsScreen.tscn")},
		# [AVALANCHE 2.39] nouveau mode : semer 1 à 7 bots sur un Sans fin,
		# l'avalanche aux trousses (3 manches gagnées pour remporter la partie)
		{"title": "Avalanche !", "button": "❄  AVALANCHE", "kind": "", "image": "solo_avalanche", "label": "AVALANCHE" + "\u202f" + "!", "tag": "contre des bots",
			"sub": "Sème les bots, l'avalanche aux trousses",
			"go": _show_page.bind("avalanche")},
	]
	# [MENU SOLO 2.32] Nouvelle disposition, maquette « 13b-menu-solo-niveaux-
	# en-grand » validée par l'équipe (19/12) :
	#   - plus de grand titre ni de ligne d'infos au-dessus des boutons (« avoir
	#     deux fois Niveaux écrit me semble beaucoup ») : chaque bouton est une
	#     TUILE avec une IMAGE (pixel art, sprites/ui/menu_solo/) et son nom,
	#     écrit une seule fois ;
	#   - NIVEAUX en grand à gauche, DOJO en large en haut à droite, GLISSE
	#     LIBRE et CRÉATIONS dessous ;
	#   - AUCUNE VIDÉO, ni sur PC ni sur téléphone (« sur mobile la vidéo donne
	#     un peu mal à la tête ») : le fond du menu reste fixe.
	# Avant (2.19-2.31) : rangée de 4 boutons en bas, nom du mode en grand et
	# démo vidéo plein écran du mode survolé (_hub_build_background,
	# _hub_select : gardées dans ce fichier, plus appelées).
	var grid := HBoxContainer.new()
	grid.name = "TuilesSolo"
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("separation", 22)
	body.add_child(grid)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 22)
	var bottom := HBoxContainer.new()
	bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom.add_theme_constant_override("separation", 22)
	# où va chaque tuile : 0 = grande à gauche, 1 = large en haut à droite,
	# 2 et 3 = en bas à droite
	for i in _hub_modes.size():
		var mo: Dictionary = _hub_modes[i]
		if i >= 2 and _hub_modes.size() > 4:
			mo["font"] = 20   # [AVALANCHE 2.39] 3 tuiles dans la rangée du bas
		var t := _hub_tile(mo)
		match i:
			0:
				grid.add_child(t)
				grid.add_child(right)
			1:
				# [MENU SOLO 2.32] la tuile du dojo un peu plus haute que celles
				# du bas (le dojo, le torii et les élèves restent dans le cadre)
				t.size_flags_stretch_ratio = 1.25
				right.add_child(t)
				right.add_child(bottom)
			_:
				bottom.add_child(t)
		if i == 1:
			t.set_meta("level", Menu21.TUTORIAL)   # focus après le tuto
		t.pressed.connect(mo.go)
		_cards21.append(t)


## [AVALANCHE 2.39] Page « Avalanche ! » : combien de bots (1 à 7), leur niveau
## (Débutant, Moyen, Ninja, ou Mélangé), les règles en trois lignes, et
## « C'est parti ! ». Les choix restent pour la partie suivante (AvalancheMode).
func _build_avalanche(body: Control) -> void:
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(center)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(620, 0)
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)
	var pic := TextureRect.new()
	pic.texture = load(SOLO_IMG_DIR + "solo_avalanche.png")
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(0, 170)
	col.add_child(pic)
	col.add_child(Menu21.section_label("Combien de bots" + "\u202f" + "?"))
	var counts := []
	for i in range(1, 8):
		counts.append(str(i))
	var count_row := Menu21.segmented(counts, AvalancheMode.bot_count - 1, func(i): AvalancheMode.bot_count = i + 1, 64)
	col.add_child(count_row)
	col.add_child(Menu21.section_label("Leur niveau"))
	col.add_child(Menu21.segmented(AvalancheMode.LEVEL_NAMES, AvalancheMode.bot_level, func(i): AvalancheMode.bot_level = i, 130))
	# [AVALANCHE 2.41] collisions entre Pinpouin (aucune par défaut, ou bousculade)
	col.add_child(Menu21.section_label("Collisions"))
	col.add_child(Menu21.segmented(["Aucune", "Bousculade"], Settings.avalanche_collision, func(i): Settings.set_option("avalanche_collision", i), 170))
	var rules := Menu21.hint_label("L'avalanche te suit et ne s'arrête jamais. Rattrapé, tu surfes dessus un instant : repasse devant, sinon elle t'emporte. Le dernier en course gagne la manche.", 17)
	col.add_child(rules)
	var go := Menu21.button("▶  C'est parti" + "\u202f" + "!", "primary", 300, 66, 24)
	go.pressed.connect(func(): AvalancheMode.start_solo(AvalancheMode.bot_count, AvalancheMode.bot_level))
	(_ui21.footer_right as Control).add_child(go)
	_cards21.append(go)


## [MENU SOLO 2.32] Dossier des images des tuiles (pixel art dessiné par
## tools/menu_solo/scenes.py ; Lorem peut les redessiner : mêmes noms).
const SOLO_IMG_DIR := "res://sprites/ui/menu_solo/"

## [MENU SOLO 2.32] Une tuile du menu Solo : l'image en haut (agrandie en
## pixels nets, recadrée pour remplir la tuile), le nom dans un bandeau en bas
## (jaune pour NIVEAUX, l'action principale ; bleu nuit pour les autres), une
## petite ligne en option (« Tutoriel » sous DOJO) et une pastille jaune en
## haut à droite (« Commence ici ! » tant que le tuto n'a jamais été fini).
## Survol / focus (souris, clavier, manette) : cadre jaune épais.
## C'est un Button : clic, toucher, Entrée et A le lancent comme avant.
func _hub_tile(mo: Dictionary) -> Button:
	var primary: bool = String(mo.get("kind", "")) == "primary"
	var b := Button.new()
	b.name = "Tuile" + String(mo.label).capitalize().replace(" ", "")
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# l'image et le bandeau sont découpés par la forme du bouton (coins
	# arrondis) : CLIP_CHILDREN_AND_DRAW de Godot 4
	b.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	b.focus_mode = Control.FOCUS_ALL
	b.text = ""
	# cadre : fin et pâle au repos, jaune et épais au survol / focus
	# Le fond du bouton (forme arrondie, sert de masque) ; le CADRE est un
	# panneau posé par-dessus l'image (sinon l'image le cache) : fin et pâle
	# au repos, jaune et épais au survol / focus.
	var shape := StyleBoxFlat.new()
	shape.bg_color = Menu21.PANEL_DARK
	shape.set_corner_radius_all(18)
	for st in ["normal", "pressed", "hover", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, shape)
	var rest := StyleBoxFlat.new()
	rest.draw_center = false
	rest.set_corner_radius_all(18)
	rest.set_border_width_all(2)
	rest.border_color = Menu21.YEL if primary else Color(1, 1, 1, 0.45)
	var lit := rest.duplicate() as StyleBoxFlat
	lit.set_border_width_all(6)
	lit.border_color = Menu21.YEL
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	# l'image (pixel art : filtre au plus proche, pas de flou)
	var img := TextureRect.new()
	img.size_flags_vertical = Control.SIZE_EXPAND_FILL
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path: String = SOLO_IMG_DIR + String(mo.image) + ".png"
	if ResourceLoader.exists(path):
		img.texture = load(path)
	col.add_child(img)
	# le bandeau du nom
	var band := PanelContainer.new()
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bs := StyleBoxFlat.new()
	bs.bg_color = Menu21.YEL if primary else Menu21.PANEL
	bs.corner_radius_bottom_left = 16
	bs.corner_radius_bottom_right = 16
	bs.content_margin_top = 8
	bs.content_margin_bottom = 8
	band.add_theme_stylebox_override("panel", bs)
	col.add_child(band)
	var txt := VBoxContainer.new()
	txt.alignment = BoxContainer.ALIGNMENT_CENTER
	txt.add_theme_constant_override("separation", -4)
	txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(txt)
	var name_l := Label.new()
	name_l.text = String(mo.label)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.add_theme_font_override("font", Menu21.FONT_BOLD)
	# [AVALANCHE 2.39] trois tuiles en bas maintenant : leur nom un peu plus petit
	# (« GLISSE LIBRE » était coupé) ; "font" donné par _build_hub
	name_l.add_theme_font_size_override("font_size", int(mo.get("font", 34 if primary else 26)))
	name_l.add_theme_color_override("font_color", Menu21.INK if primary else Color.WHITE)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt.add_child(name_l)
	if String(mo.get("tag", "")) != "":
		var tag := Label.new()
		tag.text = String(mo.tag)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.add_theme_font_size_override("font_size", 15)
		tag.add_theme_color_override("font_color", Menu21.INK if primary else Menu21.MUTE)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt.add_child(tag)
	# la pastille « Commence ici ! »
	if String(mo.get("badge", "")) != "":
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ps := StyleBoxFlat.new()
		ps.bg_color = Menu21.YEL
		ps.set_corner_radius_all(16)
		ps.content_margin_left = 14
		ps.content_margin_right = 14
		ps.content_margin_top = 3
		ps.content_margin_bottom = 3
		pill.add_theme_stylebox_override("panel", ps)
		var pl := Label.new()
		pl.text = String(mo.badge)
		pl.add_theme_font_override("font", Menu21.FONT_BOLD)
		pl.add_theme_font_size_override("font_size", 16)
		pl.add_theme_color_override("font_color", Menu21.INK)
		pill.add_child(pl)
		pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		pill.offset_left = -12
		pill.offset_right = -12
		pill.offset_top = 12
		b.add_child(pill)
	# le cadre, au-dessus de tout (survol souris, focus clavier / manette)
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", rest)
	b.add_child(frame)
	var light := func(on: bool):
		frame.add_theme_stylebox_override("panel", lit if (on or b.has_focus() or b.is_hovered()) else rest)
	b.mouse_entered.connect(light.bind(true))
	b.mouse_exited.connect(func(): light.call(b.has_focus()))
	b.focus_entered.connect(light.bind(true))
	b.focus_exited.connect(func(): light.call(b.is_hovered()))
	return b


## Fond plein écran du hub : image fixe + vidéo + dégradé sombre (haut et bas)
## pour que le titre, la bascule et les boutons restent lisibles.
func _hub_build_background() -> void:
	_hub_free()
	_hub_bg = Control.new()
	_hub_bg.name = "FondDemo"
	_hub_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hub_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hub_bg.clip_contents = true
	add_child(_hub_bg)
	move_child(_hub_bg, 1)                 # juste au-dessus du fond du menu (Fond21)
	_hub_still = TextureRect.new()
	_hub_still.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hub_still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hub_still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_hub_still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hub_bg.add_child(_hub_still)
	var shade := TextureRect.new()
	shade.name = "Degrade"
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.45, 0.72, 1.0])
	g.colors = PackedColorArray([Color(0.05, 0.07, 0.13, 0.62), Color(0.05, 0.07, 0.13, 0.0), Color(0.05, 0.07, 0.13, 0.0),
		Color(0.05, 0.07, 0.13, 0.75), Color(0.05, 0.07, 0.13, 0.92)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	shade.texture = gt
	_hub_bg.add_child(shade)
	_hub_bg.resized.connect(_hub_layout_video)


## Affiche le mode i : texte + démo (fondu enchaîné depuis la précédente).
func _hub_select(i: int, instant := false) -> void:
	if i == _hub_index or i < 0 or i >= _hub_modes.size() or _hub_bg == null:
		return
	_hub_index = i
	var mo: Dictionary = _hub_modes[i]
	_hub_title.text = mo.title
	_hub_sub.text = mo.sub
	_hub_still.texture = Menu21.thumb(mo.thumb)
	var path: String = LevelCard.DEMO_DIR + str(mo.demo) + ".ogv"
	var old := _hub_video
	_hub_video = null
	if ResourceLoader.exists(path):
		var v := VideoStreamPlayer.new()
		v.stream = load(path)
		v.loop = true
		v.volume_db = -80.0
		v.expand = true
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.modulate.a = 0.0 if not instant else 1.0
		_hub_bg.add_child(v)
		_hub_bg.move_child(v, 1)           # au-dessus de l'image fixe, sous le dégradé
		_hub_video = v
		_hub_layout_video()
		v.play()
		if not instant:
			var tw := v.create_tween()
			tw.tween_property(v, "modulate:a", 1.0, HUB_FADE)
	if old != null and is_instance_valid(old):
		var tw2 := old.create_tween()
		tw2.tween_property(old, "modulate:a", 0.0, HUB_FADE)
		tw2.tween_callback(old.queue_free)


## La vidéo (16:9) couvre tout l'écran, recadrée au centre si besoin
## (téléphones plus allongés, écrans 4:3…).
func _hub_layout_video() -> void:
	if _hub_bg == null:
		return
	var s: Vector2 = _hub_bg.size
	var k := maxf(s.x / 16.0, s.y / 9.0)
	var vs := Vector2(16.0, 9.0) * k
	for c in _hub_bg.get_children():
		if c is VideoStreamPlayer:
			c.size = vs
			c.position = (s - vs) * 0.5


func _hub_free() -> void:
	if _hub_bg != null and is_instance_valid(_hub_bg):
		_hub_bg.queue_free()
	_hub_bg = null
	_hub_video = null
	_hub_index = -1


## [DOJO 2.22] Bouton du hub sur deux lignes : le nom en grand et, dessous,
## une petite ligne entre parenthèses (« ★ DOJO » / « (Tutoriel) »). Le texte
## du bouton est vidé et remplacé par deux étiquettes centrées (même police
## que les autres boutons ; elles laissent passer la souris).
func _two_line_button(btn: Button, big: String, small: String) -> void:
	btn.text = ""
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	# [DOJO 2.22b] retour de l'équipe (19/12) : « (Tutoriel) » touchait
	# « ★ DOJO ». Un vrai espace entre les deux lignes (avant : -4 px, les
	# deux textes se chevauchaient) ; le petit texte est un peu plus petit et
	# le bloc reste centré dans le bouton de 86 px (4 px : mesuré à l'écran,
	# la police laisse déjà un peu de marge autour des lettres).
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(col)
	var a := Label.new()
	a.text = big
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	a.add_theme_font_override("font", Menu21.FONT_BOLD)
	a.add_theme_font_size_override("font_size", 28)
	a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(a)
	var b := Label.new()
	b.text = small
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", 16)   # [DOJO 2.22b] avant : 17
	b.add_theme_color_override("font_color", Menu21.MUTE)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(b)


# --- [DOJO 2.22] page « dojo » ----------------------------------------------------
# Maquette « 2-ecran-dojo » validée par l'équipe (18/12) : une rangée de 7
# cartes (l'Entrée = le tuto, puis les ceintures blanche à noire), chacune
# avec son bandeau de couleur, ses gestes et où on en est ; en bas, la carte
# choisie en détail avec « ▶ ENTRER ». Rien n'est verrouillé : le Maître
# conseille seulement l'ordre. Les ceintures sans niveau (pas encore
# construites : Menu21.DOJO_BELTS, scène vide) disent « bientôt » et leur
# bouton ENTRER est grisé. La ceinture blanche arrive en 2.23.
var _dojo_title: Label = null       # nom de la carte choisie (panneau du bas)
var _dojo_desc: Label = null        # sa phrase
var _dojo_go: Button = null         # « ▶ ENTRER »
var _dojo_go_cb := Callable()       # ce que fait ENTRER pour la carte choisie

func _build_dojo(body: Control) -> void:
	var cfg := ConfigFile.new()
	cfg.load(RaceManager.CONFIG_PATH)
	var tuto_done: bool = bool(cfg.get_value(TutorialCoach.DONE_SECTION, "done", false))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.size_flags_stretch_ratio = 0.35
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(spacer)
	var row := HBoxContainer.new()
	row.name = "Ceintures"
	row.add_theme_constant_override("separation", 16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	# la première carte « à faire » (qui a déjà un niveau) est mise en avant
	var next_i := -1
	for i in Menu21.DOJO_BELTS.size():
		var belt: Array = Menu21.DOJO_BELTS[i]
		var done: bool = tuto_done if belt[0] == "entree" else bool(cfg.get_value(Menu21.DOJO_SECTION, belt[0], false))   # [DOJO 2.23]
		if not done and String(belt[5]) != "" and next_i < 0:
			next_i = i
	for i in Menu21.DOJO_BELTS.size():
		var belt: Array = Menu21.DOJO_BELTS[i]
		var path: String = belt[5]
		var done: bool = tuto_done if belt[0] == "entree" else bool(cfg.get_value(Menu21.DOJO_SECTION, belt[0], false))   # [DOJO 2.23]
		var status := "✔  obtenue" if done else ("▶  à toi !" if i == next_i else ("à faire" if path != "" else "bientôt"))
		var c := _dojo_card(belt, i > 0, status, done, i == next_i)
		if path != "":
			c.set_meta("level", path)   # focus sur cette carte en revenant du tuto
		# [DOJO 2.23] lancer la carte = le niveau avec la bonne ceinture
		var go: Callable = _dojo_launch.bind(String(belt[0]), path) if path != "" else Callable()
		c.pressed.connect(func():
			if path != "":
				go.call()
			else:
				_dojo_show(belt, go))
		c.focus_entered.connect(_dojo_show.bind(belt, go))
		c.mouse_entered.connect(_dojo_show.bind(belt, go))
		row.add_child(c)
		_cards21.append(c)
	# la carte choisie, en détail
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Menu21.PANEL_DARK, 0.92)
	sb.border_color = Color(Menu21.MUTE, 0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 28
	sb.content_margin_right = 20
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", sb)
	body.add_child(panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	panel.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	_dojo_title = Label.new()
	_dojo_title.add_theme_font_override("font", Menu21.FONT_BOLD)
	_dojo_title.add_theme_font_size_override("font_size", 28)
	v.add_child(_dojo_title)
	_dojo_desc = Label.new()
	_dojo_desc.add_theme_font_size_override("font_size", 19)
	_dojo_desc.add_theme_color_override("font_color", Menu21.MUTE)
	_dojo_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_dojo_desc)
	# [DOJO 2.27] demande de l'équipe (19/12) : « pas de texte explicatif,
	# juste le titre dans le dojo ». La phrase reste remplie (Menu21.DOJO_BELTS,
	# rien de supprimé) mais n'est plus montrée sous le titre.
	_dojo_desc.visible = false
	_dojo_go = Menu21.big_button("▶  ENTRER", "", "primary", Vector2(260, 70), 28)
	_dojo_go.focus_mode = Control.FOCUS_NONE   # (au clavier / à la manette, on entre avec la carte elle-même)
	_dojo_go.pressed.connect(func():
		if _dojo_go_cb.is_valid():
			_dojo_go_cb.call())
	h.add_child(_dojo_go)
	(_ui21.footer_right as Control).add_child(Menu21.hint_label("Rien n'est verrouillé : le Maître conseille seulement l'ordre.", 17, false))
	var first: Array = Menu21.DOJO_BELTS[maxi(next_i, 0)]
	_dojo_show(first, _dojo_launch.bind(String(first[0]), String(first[5])) if String(first[5]) != "" else Callable())


## [CEINTURES 2.31] Indice (dans Menu21.DOJO_BELTS) de la plus haute ceinture
## obtenue, -1 si aucune. L'Entrée (le tuto, indice 0) n'est pas une ceinture.
## « La plus haute » = la plus loin dans l'ordre du dojo (blanche → noire),
## pas la dernière obtenue : rien n'est verrouillé, on peut les faire dans le
## désordre.
static func highest_belt_index() -> int:
	var cfg := ConfigFile.new()
	cfg.load(RaceManager.CONFIG_PATH)
	var best := -1
	for i in range(1, Menu21.DOJO_BELTS.size()):
		if bool(cfg.get_value(Menu21.DOJO_SECTION, String(Menu21.DOJO_BELTS[i][0]), false)):
			best = i
	return best


## [CEINTURES 2.31] Badge du haut à droite de la page du dojo : une petite
## ceinture dessinée (aucun nouvel asset) à la couleur de la plus haute
## ceinture obtenue, « TA CEINTURE » et son nom. Sans ceinture : « Pas encore »
## avec une ceinture grise.
func _dojo_rank_badge() -> PanelContainer:
	var i := highest_belt_index()
	var holder := PanelContainer.new()
	holder.name = "TaCeinture"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Menu21.PANEL_DARK, 0.92)
	sb.border_color = Color(Menu21.MUTE, 0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 16
	sb.content_margin_right = 20
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	holder.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(h)
	# la ceinture dessinée (même dessin que sur les cartes, en plus petit)
	var colr: Color = Menu21.DOJO_BELTS[i][2] if i >= 0 else Color(Menu21.MUTE, 0.5)
	var band := Control.new()
	band.custom_minimum_size = Vector2(64, 40)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.draw.connect(func():
		var w := 56.0
		var x0 := (band.size.x - w) * 0.5
		var y0 := band.size.y * 0.5 - 9.0
		var edge := Color(0.02, 0.03, 0.08) if colr.v > 0.3 else Color(0.6, 0.62, 0.7)
		band.draw_rect(Rect2(x0 - 2, y0 - 2, w + 4, 14), edge)
		band.draw_rect(Rect2(x0, y0, w, 10), colr)
		var mid := band.size.x * 0.5
		band.draw_colored_polygon(PackedVector2Array([Vector2(mid - 3, y0 + 9), Vector2(mid - 12, y0 + 24), Vector2(mid - 4, y0 + 24)]), colr)
		band.draw_colored_polygon(PackedVector2Array([Vector2(mid + 3, y0 + 9), Vector2(mid + 12, y0 + 24), Vector2(mid + 4, y0 + 24)]), colr))
	h.add_child(band)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var k := Label.new()
	k.text = "TA CEINTURE"
	k.add_theme_font_size_override("font_size", 14)
	k.add_theme_color_override("font_color", Menu21.MUTE)
	v.add_child(k)
	var n := Label.new()
	n.text = String(Menu21.DOJO_BELTS[i][1]) if i >= 0 else "Pas encore"
	n.add_theme_font_override("font", Menu21.FONT_BOLD)
	n.add_theme_font_size_override("font_size", 24)
	v.add_child(n)
	for l in [k, n]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return holder


## [DOJO 2.22] Une carte de ceinture : bandeau dessiné, « CEINTURE », nom,
## gestes (en jaune), et en bas où on en est. `hot` : la carte conseillée.
func _dojo_card(belt: Array, is_belt: bool, status: String, done: bool, hot: bool) -> Button:
	var c := Button.new()
	c.custom_minimum_size = Vector2(150, 250)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_top = 18
	col.offset_bottom = -16
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(col)
	# le bandeau (dessiné : aucun nouvel asset), noué au milieu
	var band := Control.new()
	band.custom_minimum_size = Vector2(0, 46)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var colr: Color = belt[2]
	band.draw.connect(func():
		var w := minf(band.size.x * 0.62, 130.0)
		var x0 := (band.size.x - w) * 0.5
		var edge := Color(0.02, 0.03, 0.08) if colr.v > 0.3 else Color(0.6, 0.62, 0.7)
		band.draw_rect(Rect2(x0 - 2, 6, w + 4, 18), edge)
		band.draw_rect(Rect2(x0, 8, w, 14), colr)
		var mid := band.size.x * 0.5
		band.draw_colored_polygon(PackedVector2Array([Vector2(mid - 4, 22), Vector2(mid - 18, 44), Vector2(mid - 6, 44)]), colr)
		band.draw_colored_polygon(PackedVector2Array([Vector2(mid + 4, 22), Vector2(mid + 18, 44), Vector2(mid + 6, 44)]), colr))
	col.add_child(band)
	var k := Label.new()
	k.text = "CEINTURE" if is_belt else " "
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	k.add_theme_font_size_override("font_size", 14)
	k.add_theme_color_override("font_color", Menu21.MUTE)
	col.add_child(k)
	var n := Label.new()
	n.text = String(belt[1])
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.add_theme_font_override("font", Menu21.FONT_BOLD)
	n.add_theme_font_size_override("font_size", 24)
	col.add_child(n)
	var g := Label.new()
	g.text = String(belt[3]).replace(" · ", "\n")
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.add_theme_font_override("font", Menu21.FONT_BOLD)
	g.add_theme_font_size_override("font_size", 17)
	g.add_theme_color_override("font_color", Menu21.YEL)
	col.add_child(g)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(fill)
	var st := Label.new()
	st.text = status
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	st.add_theme_font_override("font", Menu21.FONT_BOLD if (done or hot) else Menu21.FONT)
	st.add_theme_font_size_override("font_size", 18)
	st.add_theme_color_override("font_color", Color(0.55, 0.94, 0.59) if done else (Menu21.YEL if hot else Menu21.MUTE))
	col.add_child(st)
	for l in [k, n, g, st]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## [DOJO 2.23] Lance le niveau d'une carte du dojo : l'Entrée (le tuto) ou
## une ceinture (même scène, BATEAU_GEN.dojo_belt dit laquelle).
func _dojo_launch(key: String, path: String) -> void:
	_launch(path)   # (remet dojo_belt à "")
	BATEAU_GEN.dojo_belt = "" if key == "entree" else key   # la scène se charge à l'image suivante
	# [DOJO 2.28] ceintures du grand half-pipe (jaune, orange) : même idée,
	# la variable statique HalfPipeDojo.belt dit laquelle jouer
	if path == Menu21.DOJO_HALF_PIPE:
		BATEAU_GEN.dojo_belt = ""
		HP_DOJO.belt = key
	if path == Menu21.DOJO_PISTE:   # [DOJO 2.30]
		BATEAU_GEN.dojo_belt = ""
		PISTE_DOJO.belt = key


## [DOJO 2.22] Panneau du bas : la carte choisie, et ce que fait ENTRER.
func _dojo_show(belt: Array, go: Callable) -> void:
	if _dojo_title == null or not is_instance_valid(_dojo_title):
		return
	var head: String = ("Ceinture " + String(belt[1]).to_lower()) if belt[0] != "entree" else "Entrée, le tuto"
	_dojo_title.text = "%s  ·  %s" % [head, String(belt[3]).replace(" · ", ", ")]
	_dojo_desc.text = String(belt[4])
	_dojo_go_cb = go
	_dojo_go.disabled = not go.is_valid()
	_dojo_go.text = "▶  ENTRER" if go.is_valid() else "Bientôt"


# --- page « niveaux » -----------------------------------------------------------
func _build_races(body: Control, score_mode: bool) -> void:
	var g := _grid(body, 4)
	for r in Menu21.RACES:
		var c := Menu21.card(r[0], r[1], "", 24)
		c.difficulty = r[2]
		c.custom_minimum_size = Vector2(200, 120)
		if score_mode:
			_set_race_badge(c, r[0])
		c.set_meta("level", r[0])
		c.pressed.connect(_launch.bind(r[0]))
		g.add_child(c)
		_cards21.append(c)
	# légende de la difficulté, en bas à droite
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 16)
	for d in [[1, "facile"], [2, "moyen"], [3, "difficile"]]:
		legend.add_child(Menu21.difficulty_dots(d[0]))
		legend.add_child(Menu21.hint_label(d[1], 16, false))
	(_ui21.footer_right as Control).add_child(legend)


## Pastille du haut à droite d'une course en Score : médaille + record
## (temps), ou un simple rond gris quand il n'y a pas encore de record (un
## long texte cachait les points de difficulté sur les petites cartes).
func _set_race_badge(c: LevelCard, path: String) -> void:
	var best: float = RaceManager.get_best_time(path)
	c.medal = RaceManager.get_best_medal(path)
	c.badge_text = (RaceManager.format_time(best) + RaceManager.hook_auto_mark(path, true)) if best >= 0.0 else ""   # [GRAPPIN AUTO 2.42] ⚓


# --- page « libre » -------------------------------------------------------------
func _build_free(body: Control, score_mode: bool) -> void:
	var g := _grid(body, 3)
	g.size_flags_stretch_ratio = 1.6
	for r in Menu21.FREE_RIDES:
		var sub: String = r[2]
		var c := Menu21.card(r[0], r[1], "", 28)
		if score_mode and TrickAttack.has_challenge(r[0]):
			var mins: int = int(TrickAttack.TIME_LIMITS[r[0].get_file().get_basename()]) / 60
			sub = "%s  ·  %d min" % [r[2], mins]
			var bs: int = RaceManager.get_best_score(r[0])
			c.medal = RaceManager.get_best_medal(r[0])
			c.badge_text = ("%d pts" % bs) if bs >= 0 else ""
		c.sub_text = sub
		c.custom_minimum_size = Vector2(220, 130)
		c.set_meta("level", r[0])
		c.pressed.connect(_launch.bind(r[0]))
		g.add_child(c)
		_cards21.append(c)
	# la grande carte « Sans fin » (il est infini : il mérite la place)
	var endless := Menu21.card("LevelEndless_large", "∞  Sans fin  ∞",
		"Va le plus loin possible : 3 vies, médailles à 1 / 3 / 5 km" if score_mode else "Un terrain qui ne finit jamais, sans vies", 32)
	endless.custom_minimum_size = Vector2(300, 110)
	endless.size_flags_stretch_ratio = 1.0
	if score_mode:
		var es = preload("res://src/levels/endless/EndlessScore.gd")
		var bm: int = es.get_best_meters()
		endless.medal = RaceManager.get_best_medal(Menu21.ENDLESS)
		endless.badge_text = ("record " + es.format_meters(bm)) if bm > 0 else "pas encore de record"
	endless.set_meta("level", Menu21.ENDLESS)
	endless.pressed.connect(_launch.bind(Menu21.ENDLESS))
	body.add_child(endless)
	_cards21.append(endless)
	# [NAV 2.33] chemins de focus fixés à la main (clavier, croix, joystick)
	_wire_free_focus.call_deferred(g.get_children(), endless)


## [NAV 2.33] Navigation de la page « Glisse libre » au clavier (flèches) et à
## la manette (croix / joystick), demandée par l'équipe (19/12) : depuis 917,
## ▶ va sur Half-pipe, ◀ sur 704, ▼ sur Sans fin, ▲ sur la bascule CHILL /
## SCORE. Même logique pour les trois cartes du haut ; Sans fin ▲ revient sur
## la carte du milieu ; la bascule ▼ descend sur la carte du milieu. Avant,
## Godot devinait le voisin à l'écran et partait parfois ailleurs (Retour,
## autre carte). Chaque bord sans voisin reste sur place (pas de saut
## inattendu vers le bas de l'écran).
func _wire_free_focus(top: Array, endless: Control) -> void:
	if top.is_empty() or not is_instance_valid(endless):
		return
	# les deux boutons CHILL / SCORE de la bascule (s'ils sont affichés)
	var modes: Array = []
	if _mode21 != null and is_instance_valid(_mode21) and _mode21.visible:
		for b in _mode21.find_children("*", "Button", true, false):
			modes.append(b)
	var mid: Control = top[top.size() / 2]
	for i in top.size():
		var c: Control = top[i]
		if not is_instance_valid(c):
			continue
		c.focus_neighbor_left = (top[i - 1] as Control).get_path() if i > 0 else c.get_path()
		c.focus_neighbor_right = (top[i + 1] as Control).get_path() if i < top.size() - 1 else c.get_path()
		c.focus_neighbor_bottom = endless.get_path()
		# ▲ : le bouton du mode en cours (sinon le premier) de la bascule
		var up: Control = c
		for b in modes:
			if (b as Button).button_pressed:
				up = b
		if up == c and not modes.is_empty():
			up = modes[0]
		c.focus_neighbor_top = up.get_path()
	endless.focus_neighbor_top = mid.get_path()
	endless.focus_neighbor_left = endless.get_path()
	endless.focus_neighbor_right = endless.get_path()
	for b in modes:
		(b as Control).focus_neighbor_bottom = mid.get_path()
