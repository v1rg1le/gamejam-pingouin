extends Control
# =============================================================================
#  MultiplayerLobby.gd — [MULTI] salon multijoueur en réseau local (étape 6)
# -----------------------------------------------------------------------------
#  Deux colonnes, comme l'écran des niveaux :
#   - à gauche "CRÉER UNE PARTIE" : bouton pour devenir l'hôte. Une fois la
#     partie créée, ce panneau devient le SALON : adresse IP à donner aux
#     autres, liste des joueurs, choix de la course et bouton "Lancer"
#     (l'hôte seulement ; les invités voient "En attente de l'hôte…") ;
#   - à droite "REJOINDRE" : les parties trouvées automatiquement sur le Wi-Fi
#     (un bouton par partie) et un champ pour taper l'adresse IP à la main
#     (utile si le réseau bloque la diffusion, ex. Wi-Fi d'entreprise).
#  En bas : Retour (quitte la partie et revient au choix des niveaux),
#  "Quitter la partie" (reste dans le salon), numéro de version.
#  [INTERNET 1.6] Dans le salon, l'hôte peut cliquer "Ouvrir sur Internet" :
#  un CODE DE PARTIE de 8 signes s'affiche (bouton "Copier"), à envoyer aux
#  amis qui ne sont pas sur le même Wi-Fi. Ils le tapent dans le champ de
#  "Rejoindre" (qui accepte un code OU une adresse IP).
#  Après une course, on revient ici, toujours connectés, avec le classement
#  de la dernière course affiché dans le salon.
#  Toute la logique réseau est dans l'autoload NetSession.
# =============================================================================

# Courses proposées en multijoueur (les niveaux avec arrivée ; les niveaux
# Chill n'ont pas de fin, donc pas de classement).
const RACES = [
	["Tutoriel", "res://src/levels/LevelBateau.tscn"],   # [1.24] « Tuto : Bateau » -> « Tutoriel » (Léo)
	["Flat and fun", "res://src/levels/LevelRandomFlat.tscn"],
	["Corridor", "res://src/levels/LevelRandomCorridor.tscn"],
	["Nice Slope", "res://src/levels/LevelRandomNiceSlope.tscn"],
	["Hook, you fool !", "res://src/levels/LevelRandomGap.tscn"],
	["Spaghetti", "res://src/levels/LevelRandomSpaghetti.tscn"],
	["L'Œuf", "res://src/levels/LevelEgg.tscn"],   # [MENUS 1.61] nouveau niveau, ajouté ici aussi
	["Le Gruyère de glace", "res://src/levels/LevelGruyere.tscn"],   # [GRUYÈRE 1.62] maquette de la partie 1, à tester
	["Gruyère surprise", "res://src/levels/LevelGruyereSurprise.tscn"],   # [GRUYÈRE SURPRISE 1.94] cavernes au hasard (mêmes pour tous : graine de l'hôte)
]

@onready var name_edit: LineEdit = $Margin/VBox/NameRow/NameEdit
@onready var host_header: Label = $Margin/VBox/Columns/HostPanel/VBox/HostHeader
@onready var host_button: Button = $Margin/VBox/Columns/HostPanel/VBox/HostButton
@onready var ip_label: Label = $Margin/VBox/Columns/HostPanel/VBox/IpLabel
@onready var internet_button: Button = $Margin/VBox/Columns/HostPanel/VBox/InternetButton
@onready var copy_button: Button = $Margin/VBox/Columns/HostPanel/VBox/InternetRow/CopyButton
@onready var internet_label: Label = $Margin/VBox/Columns/HostPanel/VBox/InternetRow/InternetLabel
@onready var players_label: Label = $Margin/VBox/Columns/HostPanel/VBox/PlayersLabel
@onready var level_option: OptionButton = $Margin/VBox/Columns/HostPanel/VBox/LevelOption
@onready var start_button: Button = $Margin/VBox/Columns/HostPanel/VBox/StartButton
@onready var join_panel: PanelContainer = $Margin/VBox/Columns/JoinPanel
@onready var search_label: Label = $Margin/VBox/Columns/JoinPanel/VBox/SearchLabel
@onready var hosts_list: VBoxContainer = $Margin/VBox/Columns/JoinPanel/VBox/HostsList
@onready var ip_edit: LineEdit = $Margin/VBox/Columns/JoinPanel/VBox/IpRow/IpEdit
@onready var join_button: Button = $Margin/VBox/Columns/JoinPanel/VBox/IpRow/JoinButton
@onready var status_label: Label = $Margin/VBox/StatusLabel
@onready var back_button: Button = $Margin/VBox/Bottom/BackButton
@onready var leave_button: Button = $Margin/VBox/Bottom/LeaveButton
@onready var version_label: Label = $Margin/VBox/Bottom/VersionLabel

var _connecting: bool = false   # invité : connexion en cours (pas encore dans la liste)
var mode_option: OptionButton    # [MODES 1.25] choix Chill / Score (hôte)
var _choices: Array = []         # [MULTI CRÉATEUR 1.91] ce que lance chaque ligne de la liste


## [MULTI CRÉATEUR 1.91] « Lancer » : une course du jeu, ou un niveau du
## créateur envoyé à tous les joueurs
func _on_start_pressed() -> void:
	var c: Dictionary = _choices[level_option.selected] if level_option.selected >= 0 and level_option.selected < _choices.size() else {"kind": "sep"}
	match str(c.kind):
		"race":
			NetSession.start_race(c.ref, mode_option.selected)   # [MODES 1.25]
		"mine", "off":
			NetSession.start_drawn_race(c.kind, c.ref, mode_option.selected)
		"avalanche":   # [AVALANCHE 2.39] manche 1 d'une nouvelle partie (toujours sans chrono)
			if NetSession.players.size() < 2:
				status_label.text = "Avalanche" + "\u202f" + "! se joue à 2 au moins."
				return
			NetSession.start_race(c.ref, Settings.MODE_CHILL, "avalanche:1:%d" % Settings.avalanche_collision)   # [AVALANCHE 2.41] + collisions de l'hôte
		_:
			status_label.text = "Choisis une course dans la liste."


func _ready() -> void:
	# [MENUS 1.61] largeur commune des menus (marge de 5 %) : les panneaux
	# « Créer » / « Rejoindre » (puis le SALON seul) prennent toute la largeur
	MenuLayout.fit($Margin)
	MenuLayout.widen_panels($Margin/VBox/Columns)
	# le panneau prend la hauteur de son contenu (plus de grand vide en bas)
	for panel in [$Margin/VBox/Columns/HostPanel, join_panel]:
		panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_build_results_table()
	version_label.text = "v" + str(ProjectSettings.get_setting("application/config/version", "?"))
	name_edit.text = NetSession.player_name
	name_edit.text_changed.connect(NetSession.set_player_name)
	# [MULTI CRÉATEUR 1.91] après les courses du jeu : mes niveaux (validés ou
	# en glisse libre) et ceux de la Communauté (choix de l'équipe). Chaque
	# ligne garde ce qu'il faut lancer dans _choices (même ordre que la liste).
	DrawnLevel.end_net_level()   # (sécurité : on revient toujours ici avec son propre niveau)
	_choices.clear()
	# [AVALANCHE 2.39] le mode « Avalanche ! » en premier : semer les autres sur
	# un Sans fin, l'avalanche aux trousses (2 joueurs au moins)
	level_option.add_item("Avalanche" + "\u202f" + "!")
	_choices.append({"kind": "avalanche", "ref": Menu21.ENDLESS})
	for race in RACES:
		level_option.add_item(race[0])
		_choices.append({"kind": "race", "ref": race[1]})
	var mine: Array = []
	var off: Array = []
	for e in DrawnLevel.multi_levels():
		(mine if e.kind == "mine" else off).append(e)
	for group in [["Mes niveaux", mine], ["Communauté", off]]:
		if (group[1] as Array).is_empty():
			continue
		level_option.add_separator("— %s —" % group[0])
		_choices.append({"kind": "sep"})
		for e in group[1]:
			var label: String = str(e.name)
			if e.type == "free":
				label += "  (glisse libre : 3 min de figures)"
			elif e.type == "tricks":
				label += "  (défi figures)"
			level_option.add_item(label)
			_choices.append(e)
	var start_i := clampi(NetSession.last_level_index, 0, _choices.size() - 1)
	if _choices[start_i].kind == "sep":
		start_i = 0
	level_option.selected = start_i
	level_option.item_selected.connect(func(i): NetSession.last_level_index = i)
	# [MODES 1.25] l'hôte choisit le mode de jeu pour tout le monde : copie
	# du menu des niveaux (même style), juste en dessous
	mode_option = level_option.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS)
	mode_option.name = "ModeOption"
	mode_option.clear()
	mode_option.add_item("Mode Chill (tranquille, sans chrono)")
	mode_option.add_item("Mode Score (chrono, médailles, classement)")
	level_option.get_parent().add_child(mode_option)
	level_option.get_parent().move_child(mode_option, level_option.get_index() + 1)
	if NetSession.last_mode < 0:
		NetSession.last_mode = Settings.game_mode
	mode_option.selected = NetSession.last_mode
	mode_option.item_selected.connect(func(i): NetSession.last_mode = i)

	host_button.pressed.connect(_on_host_pressed)
	join_button.pressed.connect(func(): _join(ip_edit.text))
	ip_edit.text_submitted.connect(_join)
	start_button.pressed.connect(_on_start_pressed)
	leave_button.pressed.connect(func():
		NetSession.leave()
		status_label.text = "Tu as quitté la partie.")
	back_button.pressed.connect(_go_back)
	# [INTERNET 1.6]
	internet_button.pressed.connect(func():
		internet_label.text = "Ouverture du port de ta box…"
		NetSession.open_internet()
		_refresh())
	copy_button.pressed.connect(func():
		DisplayServer.clipboard_set(NetSession.internet_code)
		status_label.text = "Code copié : envoie-le à tes amis !")
	NetSession.internet_opened.connect(func(_code): _refresh())
	NetSession.internet_failed.connect(func(reason):
		internet_label.text = ""
		status_label.text = reason + "\nSolutions : active l'UPnP dans les réglages de ta box, ou demande à un ami de créer la partie."
		_refresh())

	NetSession.players_changed.connect(_refresh)
	NetSession.hosts_changed.connect(_refresh_hosts)
	NetSession.session_ended.connect(func(reason):
		_connecting = false
		status_label.text = reason
		NetSession.pending_message = ""   # déjà affiché ici
		_refresh())
	NetSession.start_discovery()
	# message laissé par NetSession avant le changement de scène (ex. l'hôte
	# a quitté pendant la course) : on l'affiche une fois
	status_label.text = NetSession.pending_message
	NetSession.pending_message = ""
	_build21()   # [MENUS 2.1] nouveau salon (voir la section en bas) — avant _refresh()
	_refresh()
	_refresh_hosts()
	if Settings.controls != Settings.TOUCH and _page21 == "":
		(start_button if NetSession.is_host() else host_button).grab_focus()


func _exit_tree() -> void:
	NetSession.stop_discovery()


func _unhandled_input(_event: InputEvent) -> void:
	if Input.is_action_just_pressed("ui_cancel"):
		_go_back()


func _go_back() -> void:
	# [MENUS 2.1] « Retour » remonte d'un cran : Rejoindre -> accueil ;
	# classement -> salon ; salon -> on quitte la partie (accueil) ; accueil
	# -> écran titre (avant : la liste des niveaux)
	match _page21:
		"rejoindre", "classement":
			_show21("salon" if NetSession.is_active() else "accueil")
			return
		"salon":
			NetSession.leave()
			status_label.text = "Tu as quitté la partie."
			_show21("accueil")
			return
	NetSession.leave()
	get_tree().change_scene_to_file("res://src/screens/MainScreen.tscn")


func _on_host_pressed() -> void:
	var err := NetSession.host()
	if err != OK:
		status_label.text = "Impossible de créer la partie (erreur %d). Le port %d est peut-être déjà utilisé." % [err, NetSession.GAME_PORT]
	else:
		status_label.text = ""
	_refresh()


func _join(ip: String) -> void:
	ip = ip.strip_edges()
	if not ip.is_valid_ip_address():
		# [INTERNET 1.6] pas une adresse IP : c'est peut-être un code de partie
		var from_code := NetSession.code_to_ip(ip)
		if from_code == "":
			# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°65
			#   avant : « "Code invalide : vérifie les 8 signes (ex. K7QM-2XPA), ou tape une adresse comme 192.16… »
			status_label.text = "Code invalide : vérifie les 8 caractères (ex. K7QM-2XPA)."
			return
		ip = from_code
	if NetSession.join(ip) != OK:
		status_label.text = "Connexion impossible."
		return
	_connecting = true
	status_label.text = "Connexion à %s…" % ip
	_refresh()


# --- Mise à jour de l'affichage ---------------------------------------------------
func _refresh() -> void:
	var in_session := NetSession.is_active()
	# hors partie, on écoute les annonces (l'hôte arrête d'écouter en créant)
	if not in_session and not NetSession.is_discovering():
		NetSession.start_discovery()
	var joined := in_session and NetSession.players.has(NetSession.my_id())
	if joined:
		_connecting = false
		if status_label.text.begins_with("Connexion"):
			status_label.text = ""
	join_panel.visible = not in_session
	leave_button.visible = in_session
	host_button.visible = not in_session
	host_header.text = "SALON" if in_session else "CRÉER UNE PARTIE"
	name_edit.editable = not in_session   # le nom est envoyé à la connexion

	if NetSession.is_host():
		var ips: Array = NetSession.local_ips()
		ip_label.text = "Partie ouverte ! Sur le même Wi-Fi, les autres la verront dans « Rejoindre ».\nAdresse : " + (", ".join(ips) if not ips.is_empty() else "inconnue")
		if NetSession.internet_code != "":   # [INTERNET 1.6]
			ip_label.text += "\nAmis ailleurs : envoie-leur ce code."
	elif joined:
		ip_label.text = "Connecté ! L'hôte choisit la course et la lance."
	elif _connecting:
		ip_label.text = "Connexion…"
	else:
		ip_label.text = "Les autres joueurs te trouveront automatiquement s'ils sont sur le même Wi-Fi."

	# Joueurs + classement de la dernière course
	var lines := PackedStringArray()
	if joined:
		lines.append("Joueurs (%d) :" % NetSession.players.size())
		for id in NetSession.players:
			var mark := "  ★ " if id == 1 else "  • "   # ★ = l'hôte
			lines.append(mark + NetSession.display_name(id) + ("  (toi)" if id == NetSession.my_id() else ""))   # [GRAPPIN AUTO 2.42] ⚓
	# [MENUS 1.61] « Dernière course » : vrai tableau à colonnes (voir
	# _fill_results), plus dans ce texte
	players_label.text = "\n".join(lines)
	players_label.visible = not lines.is_empty()
	_fill_results(joined)

	# [INTERNET 1.6] ouverture sur Internet (hôte seulement)
	internet_button.visible = NetSession.is_host() and NetSession.internet_code == ""
	internet_button.disabled = NetSession.internet_busy
	copy_button.visible = NetSession.is_host() and NetSession.internet_code != ""
	if NetSession.is_host() and NetSession.internet_code != "":
		internet_label.text = "Code :  " + NetSession.internet_code
	elif not NetSession.internet_busy:
		internet_label.text = ""
	internet_label.get_parent().visible = internet_label.text != ""

	level_option.visible = NetSession.is_host()
	if mode_option != null:
		mode_option.visible = NetSession.is_host()   # [MODES 1.25]
	start_button.visible = NetSession.is_host()
	start_button.disabled = NetSession.players.size() < 1
	_refresh21()   # [MENUS 2.1]


func _refresh_hosts() -> void:
	for c in hosts_list.get_children():
		c.queue_free()
	var n := 0
	for ip in NetSession.found_hosts:
		var h: Dictionary = NetSession.found_hosts[ip]
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 46)
		b.text = "%s   (%d joueur%s)" % [h.name, h.players, "s" if h.players > 1 else ""]
		b.pressed.connect(_join.bind(ip))
		hosts_list.add_child(b)
		n += 1
	search_label.text = "Recherche des parties sur le Wi-Fi…" if n == 0 else "Parties trouvées :"
	_fill_hosts21()   # [MENUS 2.1]


# --- [MENUS 1.61] Tableau « Dernière course » -----------------------------------
# Demande de l'équipe (capture du salon) : points et temps alignés à droite.
# Avant, chaque ligne était un texte « 1. Nom   9990 pts  (1:16.07) » : les
# chiffres suivaient la longueur des noms et ne tombaient jamais les uns sous
# les autres. Maintenant : rang | nom | points | temps, en colonnes.
#  - points et temps alignés à droite, chiffres à largeur fixe (ils tombent
#    pile les uns sous les autres) ; points en gras (ils font le classement en
#    Score), temps en plus clair ;
#  - nom coupé avec « … » s'il est trop long (il ne pousse plus les colonnes) ;
#  - ta ligne en jaune, comme le « (toi) » de la liste des joueurs ;
#  - le tableau (décalé de 20 px, comme la liste des joueurs) ne s'étire pas au-delà de RESULTS_MAX_WIDTH : sur un écran
#    large, le nom et son score resteraient sinon trop loin l'un de l'autre.
const RESULTS_MAX_WIDTH := 760.0
var _results_box: VBoxContainer     # titre + tableau (masqué sans résultats)
var _results_grid: GridContainer


func _build_results_table() -> void:
	_results_box = VBoxContainer.new()
	_results_box.name = "ResultsBox"
	_results_box.add_theme_constant_override("separation", 6)
	var title := Label.new()
	title.text = "Dernière course :"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color.WHITE)
	_results_box.add_child(title)
	# le tableau, aligné à gauche (comme la liste des joueurs au-dessus) et
	# plafonné en largeur
	var center := HBoxContainer.new()
	_results_box.add_child(center)
	_results_grid = GridContainer.new()
	_results_grid.columns = 4
	_results_grid.add_theme_constant_override("h_separation", 26)
	_results_grid.add_theme_constant_override("v_separation", 6)
	center.add_child(_results_grid)
	_results_grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	center.add_theme_constant_override("separation", 0)
	var indent := Control.new()
	indent.custom_minimum_size.x = 12
	center.add_child(indent)
	center.move_child(indent, 0)
	center.resized.connect(func():
		_results_grid.custom_minimum_size.x = minf(center.size.x - 12.0, RESULTS_MAX_WIDTH))
	var parent := players_label.get_parent()
	parent.add_child(_results_box)
	parent.move_child(_results_box, players_label.get_index() + 1)


func _fill_results(joined: bool) -> void:
	for c in _results_grid.get_children():
		c.queue_free()
	_results_box.visible = joined and not NetSession.last_results.is_empty()
	if not _results_box.visible:
		return
	var me: String = ""
	if NetSession.players.has(NetSession.my_id()):
		me = str(NetSession.players[NetSession.my_id()].name)
	var rank := 1
	for entry in NetSession.last_results:
		var mine: bool = str(entry[0]) == me
		var color := Color(1, 0.94, 0.4) if mine else Color.WHITE
		var arrived: bool = entry[1] >= 0.0
		# rang
		_cell("%d." % rank if arrived else "–", color, HORIZONTAL_ALIGNMENT_RIGHT, false)
		# nom : prend toute la place qui reste, coupé avec « … » si trop long
		var name_cell := _cell(str(entry[0]) + ("  (toi)" if mine else ""), color, HORIZONTAL_ALIGNMENT_LEFT, false)
		name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_cell.clip_text = true
		name_cell.custom_minimum_size.x = 120
		if arrived:
			# [SCORE 1.5] classement au score ; le temps ensuite, plus clair
			_cell("%d pts" % entry[2], color, HORIZONTAL_ALIGNMENT_RIGHT, true)
			_cell(RaceManager.format_time(entry[1]), Color(color, 0.7), HORIZONTAL_ALIGNMENT_RIGHT, false)
			rank += 1
		else:
			_cell("", color, HORIZONTAL_ALIGNMENT_RIGHT, false)
			_cell("pas arrivé", Color(color, 0.7), HORIZONTAL_ALIGNMENT_RIGHT, false)


## Une case du tableau des résultats (chiffres à largeur fixe : ils s'alignent).
func _cell(text: String, color: Color, align: HorizontalAlignment, bold: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", color)
	# chiffres de même largeur (tnum) : 9990 et 7620 tombent pile l'un sous l'autre
	var f := FontVariation.new()
	f.base_font = l.get_theme_font("font")
	f.opentype_features = {"tnum": 1}
	if bold:
		f.variation_embolden = 0.6
	l.add_theme_font_override("font", f)
	_results_grid.add_child(l)
	return l


# =============================================================================
#  [MENUS 2.1] Nouveau multijoueur (maquettes 14 à 18 validées)
# -----------------------------------------------------------------------------
#  Choix de l'équipe : « Créer / Rejoindre, puis le salon ». L'ancien écran
#  (deux panneaux texte, liste déroulante des courses) reste dans la scène,
#  MASQUÉ : toute la logique réseau passe toujours par ses nœuds et ses
#  fonctions (_on_host_pressed, _join, _on_start_pressed, level_option,
#  mode_option…). Les nouvelles pages ne font qu'appeler ces fonctions.
#    "accueil"    ton nom (en haut à droite) + 2 grandes cartes :
#                 Créer une partie / Rejoindre ;
#    "rejoindre"  à gauche les parties du même Wi-Fi (elles apparaissent
#                 toutes seules, avec le niveau en cours) ; à droite le code
#                 d'un ami (Internet) en grosses lettres + Coller / Rejoindre ;
#    "salon"      à gauche les joueurs (couleur, hôte, toi), l'invitation
#                 (code Internet) et les flèches des joueurs ; à droite,
#                 pour l'HÔTE : les mêmes cartes de niveaux que le Solo (en
#                 petit) + Chill / Score en haut + gros « Lancer la course » ;
#                 pour un INVITÉ : le niveau choisi par l'hôte en grand ;
#    "classement" après une course en Score : podium (ta ligne surlignée),
#                 Retour au salon / Quitter la partie.
#  Code Internet : il reste le code de 8 signes d'avant (ex. K7QM-2XPA) : il
#  contient l'adresse de la box de l'hôte, un code plus court demanderait un
#  serveur. Il est simplement affiché en grosses cases.
# =============================================================================
var _ui21: Dictionary = {}
var _page21 := ""                    # page affichée ("" = pas encore construite)
var _hosts_box21: VBoxContainer = null
var _players_box21: VBoxContainer = null
var _invite_box21: VBoxContainer = null
var _choice_cards21: Array = []      # cartes des niveaux (hôte), même ordre que _choices
var _guest_card21: LevelCard = null
var _code_edit21: LineEdit = null
var _status21: Label = null
static var _results_seen21 := []     # classement déjà montré (pour ne pas le remontrer)
## Couleurs des joueurs dans la liste (même ordre que leur arrivée)
const PLAYER_COLORS21 := [Color(1, 0.85, 0.29), Color(0.47, 0.78, 1), Color(1, 0.55, 0.47), Color(0.6, 0.9, 0.55),
	Color(0.85, 0.6, 1), Color(1, 0.7, 0.3), Color(0.5, 0.95, 0.9), Color(0.95, 0.95, 0.95)]


func _build21() -> void:
	$Margin.visible = false
	$Background.visible = false
	Menu21.background(self)
	_ui21 = Menu21.screen(self, "Multijoueur", "Jusqu'à 8 joueurs  ·  même Wi-Fi ou Internet")
	Menu21.nav_bar(_ui21.footer_left, _go_back)
	# message d'état (connexion, erreurs…) : en bas, à droite des boutons
	_status21 = Menu21.hint_label("", 17, true)
	_status21.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status21.add_theme_color_override("font_color", Color(0.75, 1.0, 0.75))
	(_ui21.footer_left as Control).add_child(_status21)
	(_ui21.footer_left as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var page := "salon" if NetSession.is_active() else "accueil"
	# de retour d'une course en Score : le classement d'abord
	if NetSession.is_active() and not NetSession.last_results.is_empty() and NetSession.last_results != _results_seen21:
		page = "classement"
	_show21(page)


func _sync_status21() -> void:
	if _status21 != null:
		_status21.text = status_label.text


## Le message d'état est écrit à beaucoup d'endroits (status_label.text = …) :
## on le recopie dans la nouvelle barre du bas dès qu'il change.
func _process(_delta: float) -> void:
	if _status21 != null and _status21.text != status_label.text:
		_status21.text = status_label.text


## Affiche une page du multijoueur.
func _show21(page: String) -> void:
	_page21 = page
	var body: VBoxContainer = _ui21.body
	for c in body.get_children():
		c.queue_free()
	for c in (_ui21.header_right as Control).get_children():
		c.queue_free()
	for c in (_ui21.footer_right as Control).get_children():
		c.queue_free()
	_hosts_box21 = null
	_players_box21 = null
	_invite_box21 = null
	_choice_cards21.clear()
	_guest_card21 = null
	_code_edit21 = null
	match page:
		"accueil": _page_home21(body)
		"rejoindre": _page_join21(body)
		"salon": _page_lobby21(body)
		"classement": _page_results21(body)
	_refresh21()


## Mise à jour des parties qui bougent (joueurs, code Internet…), sans
## reconstruire la page (on ne perd pas le doigt ou le focus).
func _refresh21() -> void:
	if _page21 == "":
		return
	_sync_status21()
	var in_session := NetSession.is_active()
	# on a rejoint / créé une partie depuis l'accueil ou « Rejoindre » : salon
	if in_session and _page21 in ["accueil", "rejoindre"] and NetSession.players.has(NetSession.my_id()):
		_show21.call_deferred("salon")
		return
	# la partie s'est terminée (hôte parti…) : retour à l'accueil
	if not in_session and _page21 in ["salon", "classement"]:
		_show21.call_deferred("accueil")
		return
	if _players_box21 != null:
		_fill_players21()
	if _invite_box21 != null:
		_fill_invite21()
	if _guest_card21 != null:
		_fill_guest21()


# --- accueil ----------------------------------------------------------------------
func _page_home21(body: Control) -> void:
	Menu21.set_header(_ui21, "Multijoueur", "Jusqu'à 8 joueurs  ·  même Wi-Fi ou Internet")
	# ton nom, en haut à droite (le même champ qu'avant, juste déplacé)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	var nl := Menu21.hint_label("Ton nom :", 19, false)
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_row.add_child(nl)
	var ne := LineEdit.new()
	ne.text = NetSession.player_name
	ne.custom_minimum_size = Vector2(260, 50)
	ne.max_length = 20
	ne.text_changed.connect(func(t):
		name_edit.text = t
		NetSession.set_player_name(t))
	name_row.add_child(ne)
	(_ui21.header_right as Control).add_child(name_row)
	var g := GridContainer.new()
	g.columns = 2
	g.size_flags_vertical = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 30)
	body.add_child(g)
	var create := Menu21.card("LevelHalfPipe", "Créer une partie", "Tu choisis le niveau, tes amis te rejoignent", 36)
	create.pressed.connect(_on_host_pressed)
	var join := Menu21.card("LevelChill917", "Rejoindre", "Partie sur le même Wi-Fi, ou code d'un ami", 36)
	join.pressed.connect(_show21.bind("rejoindre"))
	for c in [create, join]:
		c.custom_minimum_size = Vector2(300, 220)
		g.add_child(c)
	if Settings.controls != Settings.TOUCH:
		create.grab_focus.call_deferred()


# --- rejoindre --------------------------------------------------------------------
func _page_join21(body: Control) -> void:
	Menu21.set_header(_ui21, "Rejoindre", "")
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 26)
	body.add_child(row)
	# à gauche : les parties du même Wi-Fi
	var left := PanelContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.5
	row.add_child(left)
	var lc := VBoxContainer.new()
	lc.add_theme_constant_override("separation", 12)
	left.add_child(lc)
	lc.add_child(Menu21.section_label("Parties autour de toi (même Wi-Fi)", 22))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lc.add_child(scroll)
	_hosts_box21 = VBoxContainer.new()
	_hosts_box21.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hosts_box21.add_theme_constant_override("separation", 10)
	scroll.add_child(_hosts_box21)
	_fill_hosts21()
	# à droite : le code d'un ami
	var right := PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var rc := VBoxContainer.new()
	rc.add_theme_constant_override("separation", 12)
	right.add_child(rc)
	rc.add_child(Menu21.section_label("Avec un code (Internet)", 22))
	rc.add_child(Menu21.hint_label("Ton ami lit son code dans son salon (ex. K7QM-2XPA). Une adresse comme 192.168.1.12 marche aussi.", 16))
	_code_edit21 = LineEdit.new()
	_code_edit21.placeholder_text = "XXXX-XXXX"
	_code_edit21.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit21.custom_minimum_size = Vector2(0, 76)
	_code_edit21.add_theme_font_override("font", Menu21.FONT_BOLD)
	_code_edit21.add_theme_font_size_override("font_size", 40)
	_code_edit21.text = ip_edit.text
	_code_edit21.text_changed.connect(func(t): ip_edit.text = t)
	_code_edit21.text_submitted.connect(_join)
	rc.add_child(_code_edit21)
	var go := Menu21.button("Rejoindre", "primary", 0, 64, 24)
	go.pressed.connect(func(): _join(_code_edit21.text))
	rc.add_child(go)
	var paste := Menu21.button("Coller", "", 0, 54, 20)
	paste.pressed.connect(func():
		_code_edit21.text = DisplayServer.clipboard_get().strip_edges()
		ip_edit.text = _code_edit21.text)
	rc.add_child(paste)


## Les parties trouvées sur le Wi-Fi : une ligne par partie, bouton « Entrer ».
func _fill_hosts21() -> void:
	if _hosts_box21 == null or not is_instance_valid(_hosts_box21):
		return
	for c in _hosts_box21.get_children():
		c.queue_free()
	var first := true
	for ip in NetSession.found_hosts:
		var h: Dictionary = NetSession.found_hosts[ip]
		var line := PanelContainer.new()
		line.add_theme_stylebox_override("panel", Menu21._flat(Color(0.2, 0.27, 0.41), 24, 3 if first else 2,
			Menu21.YEL if first else Color(1, 1, 1, 0.4), 22, 12))
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 12)
		line.add_child(r)
		var t := VBoxContainer.new()
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_theme_constant_override("separation", 0)
		r.add_child(t)
		var nm := Label.new()
		nm.text = "Partie de %s" % h.name
		nm.add_theme_font_override("font", Menu21.FONT_BOLD)
		nm.add_theme_font_size_override("font_size", 24)
		t.add_child(nm)
		t.add_child(Menu21.hint_label("%d / 8 joueur%s" % [h.players, "s" if h.players > 1 else ""], 16, false))
		var enter := Menu21.button("Entrer", "primary" if first else "light", 140, 52, 20)
		enter.pressed.connect(_join.bind(ip))
		r.add_child(enter)
		_hosts_box21.add_child(line)
		first = false
	var wait := Menu21.hint_label("On cherche…  (les parties apparaissent toutes seules)" if NetSession.found_hosts.is_empty()
		else "Une partie qui n'apparaît pas ? Demande son code à l'hôte (à droite).", 16)
	_hosts_box21.add_child(wait)


# --- salon ------------------------------------------------------------------------
func _page_lobby21(body: Control) -> void:
	var host: bool = NetSession.is_host()
	Menu21.set_header(_ui21, "Salon", "Ta partie" if host else "L'hôte choisit la course et la lance")
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 24)
	body.add_child(row)
	# --- à gauche : joueurs + invitation + flèches
	var left := PanelContainer.new()
	left.custom_minimum_size = Vector2(330, 0)
	row.add_child(left)
	var lc := VBoxContainer.new()
	lc.add_theme_constant_override("separation", 10)
	left.add_child(lc)
	_players_box21 = VBoxContainer.new()
	_players_box21.add_theme_constant_override("separation", 6)
	lc.add_child(_players_box21)
	_invite_box21 = VBoxContainer.new()
	_invite_box21.add_theme_constant_override("separation", 8)
	lc.add_child(_invite_box21)
	# [MENUS 2.1] « Flèches des joueurs » : venu des Options (ne sert qu'ici)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lc.add_child(sp)
	lc.add_child(Menu21.hint_label("Flèches vers les autres joueurs :", 15, false))
	lc.add_child(Menu21.segmented(["Toutes", "Voisins", "Aucune"], Settings.player_arrows,
		func(i): Settings.set_option("player_arrows", [Settings.ARROWS_ALL, Settings.ARROWS_NEIGHBOURS, Settings.ARROWS_NONE][i])))
	# --- à droite
	if host:
		# mode de jeu pour tout le monde (même bascule que le Solo)
		var cur: int = NetSession.last_mode if NetSession.last_mode >= 0 else Settings.game_mode
		(_ui21.header_right as Control).add_child(Menu21.mode_toggle(func(m):
			mode_option.selected = m
			NetSession.last_mode = m
			_announce21(), cur, false))
		mode_option.selected = cur
		NetSession.last_mode = cur
		var scroll := ScrollContainer.new()
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		row.add_child(scroll)
		var g := GridContainer.new()
		g.columns = 4
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_theme_constant_override("h_separation", 16)
		g.add_theme_constant_override("v_separation", 16)
		scroll.add_child(g)
		for i in _choices.size():
			var c: Dictionary = _choices[i]
			if str(c.kind) == "sep":
				_choice_cards21.append(null)
				continue
			var label: String = level_option.get_item_text(i)
			var card: LevelCard
			if str(c.kind) == "avalanche":   # [AVALANCHE 2.39] image de la tuile du menu Solo
				card = Menu21.card(load("res://sprites/ui/menu_solo/solo_avalanche.png"), label, "2 à 8 joueurs", 20)
			elif str(c.kind) == "race":
				card = Menu21.card(c.ref, label, "", 20)
			else:
				# niveau dessiné : sa miniature « silhouette »
				var th: Texture2D = null
				var data: Dictionary = DrawnLevel.level_data(str(c.ref)) if str(c.kind) == "mine" else DrawnLevel.official_data(str(c.ref))
				if not data.is_empty():
					th = DrawnLevel.thumbnail(data)
				card = Menu21.card(th, str(c.name), "Mes niveaux" if str(c.kind) == "mine" else "Communauté", 20)
			card.custom_minimum_size = Vector2(170, 104)
			card.size_flags_vertical = Control.SIZE_FILL
			card.toggle_mode = true
			var index := i
			card.pressed.connect(func():
				level_option.select(index)
				NetSession.last_level_index = index
				_mark_choice21()
				_announce21())
			g.add_child(card)
			_choice_cards21.append(card)
		_mark_choice21()
		_announce21()
		var start := Menu21.button("▶  Lancer la course", "primary", 300, 66, 24)
		start.pressed.connect(_on_start_pressed)
		(_ui21.footer_right as Control).add_child(start)
		if Settings.controls != Settings.TOUCH:
			start.grab_focus.call_deferred()
	else:
		var holder := VBoxContainer.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_theme_constant_override("separation", 12)
		row.add_child(holder)
		_guest_card21 = Menu21.card(null, "L'hôte choisit…", "", 40)
		_guest_card21.focus_mode = Control.FOCUS_NONE
		_guest_card21.custom_minimum_size = Vector2(300, 200)
		holder.add_child(_guest_card21)
		var wait := Menu21.section_label("L'hôte va lancer la course…", 24)
		wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		holder.add_child(wait)
		_fill_guest21()
	var leave := Menu21.button("Quitter la partie", "", 0, 54, 19)
	leave.pressed.connect(func():
		NetSession.leave()
		status_label.text = "Tu as quitté la partie."
		_show21("accueil"))
	(_ui21.footer_right as Control).add_child(leave)
	(_ui21.footer_right as Control).move_child(leave, 0)


## Hôte : la carte choisie est cochée (cadre jaune), les autres non.
func _mark_choice21() -> void:
	for i in _choice_cards21.size():
		var c = _choice_cards21[i]
		if c != null and is_instance_valid(c):
			c.set_pressed_no_signal(i == level_option.selected)
			c.queue_redraw()
			(c.get_node("Cadre") as Control).queue_redraw()


## Hôte : annonce aux invités la course et le mode choisis.
func _announce21() -> void:
	if not NetSession.is_host():
		return
	var i := level_option.selected
	if i < 0 or i >= _choices.size():
		return
	var c: Dictionary = _choices[i]
	var scene := str(c.ref) if str(c.kind) in ["race", "avalanche"] else ""   # [AVALANCHE 2.39]
	NetSession.set_lobby_choice(level_option.get_item_text(i), scene, mode_option.selected)


## Invité : la course annoncée par l'hôte, en grand.
func _fill_guest21() -> void:
	if _guest_card21 == null or not is_instance_valid(_guest_card21):
		return
	var ch: Dictionary = NetSession.lobby_choice()
	if ch.is_empty():
		_guest_card21.title_text = "L'hôte choisit…"
		_guest_card21.sub_text = ""
		return
	_guest_card21.thumb = Menu21.thumb(str(ch.scene)) if str(ch.scene) != "" else null
	_guest_card21.title_text = str(ch.name)
	var mode_txt := "mode Score" if int(ch.get("mode", 0)) == Settings.MODE_SCORE else "mode Chill"
	_guest_card21.sub_text = "Choisi par l'hôte  ·  " + mode_txt
	if str(ch.scene) != "" and int(ch.get("mode", 0)) == Settings.MODE_SCORE:
		var best: float = RaceManager.get_best_time(str(ch.scene))
		_guest_card21.medal = RaceManager.get_best_medal(str(ch.scene))
		_guest_card21.badge_text = ("ton record " + RaceManager.format_time(best)) if best >= 0.0 else ""
	else:
		_guest_card21.medal = -1
		_guest_card21.badge_text = ""


## Liste des joueurs : pastille de couleur, nom, (hôte) / (toi).
func _fill_players21() -> void:
	if _players_box21 == null or not is_instance_valid(_players_box21):
		return
	for c in _players_box21.get_children():
		c.queue_free()
	_players_box21.add_child(Menu21.section_label("Joueurs (%d / 8)" % NetSession.players.size(), 22))
	_players_box21.add_child(Menu21.hint_label("★ = l'hôte", 14, false))
	var n := 0
	for id in NetSession.players:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 12)
		var dot := Control.new()
		dot.custom_minimum_size = Vector2(26, 26)
		var col: Color = PLAYER_COLORS21[n % PLAYER_COLORS21.size()]
		dot.draw.connect(func():
			dot.draw_circle(Vector2(13, 13), 12, Color.WHITE)
			dot.draw_circle(Vector2(13, 13), 10, col))
		r.add_child(dot)
		var l := Label.new()
		# ★ = l'hôte (comme avant), « (toi) » = soi
		l.text = ("★ " if id == 1 else "") + NetSession.display_name(id) + ("  (toi)" if id == NetSession.my_id() else "")   # [GRAPPIN AUTO 2.42] ⚓
		l.add_theme_font_override("font", Menu21.FONT_BOLD)
		l.add_theme_font_size_override("font_size", 19)
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(l)
		_players_box21.add_child(r)
		n += 1


## Invitation (hôte) : visible sur le Wi-Fi + code Internet à copier.
func _fill_invite21() -> void:
	if _invite_box21 == null or not is_instance_valid(_invite_box21):
		return
	for c in _invite_box21.get_children():
		c.queue_free()
	if not NetSession.is_host():
		return
	_invite_box21.add_child(Menu21.hint_label("Sur le même Wi-Fi, tes amis voient ta partie dans « Rejoindre ».", 15))
	if NetSession.internet_code != "":
		var code := Label.new()
		code.text = NetSession.internet_code
		code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		code.add_theme_font_override("font", Menu21.FONT_BOLD)
		code.add_theme_font_size_override("font_size", 34)
		code.add_theme_color_override("font_color", Menu21.YEL)
		_invite_box21.add_child(code)
		var cp := Menu21.button("Copier le code", "light", 0, 50, 18)
		cp.pressed.connect(copy_button.pressed.emit)
		_invite_box21.add_child(cp)
	else:
		var open := Menu21.button("Ouverture…" if NetSession.internet_busy else "Ouvrir sur Internet", "", 0, 50, 18)
		open.disabled = NetSession.internet_busy
		open.tooltip_text = "Donne un code à envoyer aux amis qui ne sont pas sur ton Wi-Fi."
		open.pressed.connect(internet_button.pressed.emit)
		_invite_box21.add_child(open)


# --- classement -------------------------------------------------------------------
func _page_results21(body: Control) -> void:
	_results_seen21 = NetSession.last_results.duplicate(true)
	Menu21.set_header(_ui21, "Classement", "Dernière course  ·  mode Score")
	# [AVALANCHE 2.39] partie d'Avalanche : classement aux manches gagnées
	if not NetSession.last_results.is_empty() and NetSession.last_results[0].size() > 3 and str(NetSession.last_results[0][3]) == "avalanche":
		Menu21.set_header(_ui21, "Classement", "Dernière partie  ·  Avalanche" + "\u202f" + "!")
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(760, 0)
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var me := ""
	if NetSession.players.has(NetSession.my_id()):
		me = str(NetSession.players[NetSession.my_id()].name)
	var rank := 1
	for entry in NetSession.last_results:
		var mine: bool = str(entry[0]) == me
		var arrived: bool = entry[1] >= 0.0
		var line := PanelContainer.new()
		line.add_theme_stylebox_override("panel", Menu21._flat(Color(0.25, 0.32, 0.47) if mine else Color(0.2, 0.27, 0.41), 22,
			3 if mine else 1, Menu21.YEL if mine else Color(1, 1, 1, 0.35), 20, 10))
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 16)
		line.add_child(r)
		var medal := Menu21.medal_disc(clampi(4 - rank, 1, 3) if arrived and rank <= 3 else 0, 40)
		r.add_child(medal)
		var rk := Label.new()
		rk.text = "%d." % rank if arrived else "–"
		rk.custom_minimum_size.x = 40
		rk.add_theme_font_override("font", Menu21.FONT_BOLD)
		rk.add_theme_font_size_override("font_size", 24)
		r.add_child(rk)
		var nm := Label.new()
		nm.text = str(entry[0]) + ("  (toi)" if mine else "")
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.add_theme_font_override("font", Menu21.FONT_BOLD)
		nm.add_theme_font_size_override("font_size", 24)
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.clip_text = true
		r.add_child(nm)
		var pts := Label.new()
		pts.text = "%d pts" % entry[2] if arrived else ""
		# [AVALANCHE 2.39] partie d'Avalanche : manches gagnées, pas de temps
		var aval: bool = entry.size() > 3 and str(entry[3]) == "avalanche"
		if aval:
			pts.text = "%d manche%s" % [entry[2], "s" if int(entry[2]) > 1 else ""]
		pts.add_theme_font_override("font", Menu21.FONT_BOLD)
		pts.add_theme_font_size_override("font_size", 22)
		r.add_child(pts)
		var tm := Menu21.hint_label("" if aval else (RaceManager.format_time(entry[1]) if arrived else "pas arrivé"), 20, false)
		tm.custom_minimum_size.x = 120
		tm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.add_child(tm)
		col.add_child(line)
		if arrived:
			rank += 1
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	col.add_child(buttons)
	var back := Menu21.button("Retour au salon", "primary", 280, 62, 22)
	back.pressed.connect(_show21.bind("salon"))
	buttons.add_child(back)
	var quit := Menu21.button("Quitter la partie", "", 240, 62, 20)
	quit.pressed.connect(func():
		NetSession.leave()
		status_label.text = "Tu as quitté la partie."
		_show21("accueil"))
	buttons.add_child(quit)
	if Settings.controls != Settings.TOUCH:
		back.grab_focus.call_deferred()
