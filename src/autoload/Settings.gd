extends Node
# =============================================================================
#  Settings.gd — autoload : schéma de contrôle actif
# -----------------------------------------------------------------------------
#  [MIGRATION GODOT 4.7] setget -> `: set = set_controls`
#
#  [MOBILE] (nouveau)
#   - Nouveau schéma TOUCH (écran tactile), ajouté EN FIN d'enum pour que
#     KBD_MOUSE (0) et GAMEPAD (1) gardent leurs valeurs.
#   - Détection de la plateforme au démarrage : `is_mobile_device` est vrai
#     sur Android / iOS (ou navigateur mobile si un jour export Web). On
#     démarre alors directement en TOUCH.
#   - Détection en cours de jeu (utile pour les PC/tablettes tactiles) :
#       * toucher l'écran           -> TOUCH
#       * manette                   -> GAMEPAD
#       * clavier / vraie souris    -> KBD_MOUSE
#     Les clics souris "émulés" par Godot à partir d'un toucher sont ignorés
#     (device == DEVICE_ID_EMULATION), sinon chaque toucher repasserait en
#     KBD_MOUSE.
#   - En mode TOUCH, les clics souris sont retirés des actions "hook" et
#     "pull" : sinon chaque toucher (même sur le bouton SAUT) lancerait le
#     grappin via le clic émulé. Ils sont remis dès qu'on revient au PC.
#   - `touch_aim` : direction de visée du grappin fournie par les contrôles
#     tactiles (Vector2.ZERO = visée par défaut, vers l'avant et le haut).
#
#  [OPTIONS 1.7] Réglages du joueur (écran Options), mémorisés dans
#  user://pinpouin.cfg (section "options") :
#   - help_on_start  : carte d'aide (commandes + score) en début de niveau,
#                      jeu en pause jusqu'à ce qu'on appuie sur une touche ;
#   - tutorial_pause : dans le tuto, le jeu se met en pause à chaque panneau
#                      pour laisser le temps de lire ;
#                      [TUTO 1.55] il se fige maintenant AU MOMENT du geste
#                      pour montrer le bouton (ActionPrompt), plus en
#                      entrant dans un atelier. Option renommée « Tuto :
#                      figer le jeu sur les gestes » ;
#   - music_volume   : volume de la musique (0 à 1, bus audio "Music").
# =============================================================================

signal controls_changed(new_scheme)

enum {KBD_MOUSE, GAMEPAD, TOUCH}
var controls: = KBD_MOUSE: set = set_controls

## [MOBILE] true si le jeu tourne sur un appareil mobile (Android / iOS).
var is_mobile_device: bool = false
# [WEB 1.17] version jouable dans le navigateur (page itch.io). Le navigateur
# n'a ni réseau ENet (multijoueur), ni dossiers ouvrables, ni « quitter ».
var is_web: bool = OS.has_feature("web")
## [MOBILE] visée du grappin en mode tactile (mise à jour par TouchControls).
var touch_aim: Vector2 = Vector2.ZERO

# [MOBILE] actions dont on retire les clics souris en mode tactile
const MOUSE_ACTIONS_DISABLED_IN_TOUCH = ["hook", "pull"]
var _removed_mouse_events := {}   # action -> Array[InputEvent] retirés

# [OPTIONS 1.7]
signal options_changed
const OPTIONS_PATH = "user://pinpouin.cfg"   # même fichier que les records / fantômes
var help_on_start: bool = true
## [MAÎTRE 2.38] Dans les tutos (Entrée, ceintures) : le même niveau derrière,
## où le Maître montre l'exercice (MasterClone). Désactivable (Options → Jeu).
var master_clone: bool = true
var tutorial_pause: bool = true
var music_volume: float = 0.8
var sfx_volume: float = 0.8   # [BRUITAGES 1.34] volume des effets (bus audio « Sound »)
## [SONS DE LÉO 1.94] Voix de Pinpouin (« hop », « aïe », « youhou ») enregistrées
## par Léo. Activées par défaut ; Options → Son pour les couper (certains
## joueurs préfèrent un pingouin muet). Les bruitages, eux, restent.
var pinpouin_voices: bool = true
## [SENSATIONS 2.8] Effets de « ressenti » (GameFeel.gd), chacun avec son
## interrupteur dans Options → Jeu (certains joueurs n'aiment pas tout) :
## vibrations du téléphone et de la manette (atterrissage, grappin, chute, record)
var vibrations: bool = true
## [SENSATIONS 2.8] légère secousse de la caméra sur les gros atterrissages et les chutes
var camera_shake: bool = true
## [SENSATIONS 2.8] Pinpouin se tasse à l'atterrissage + petite gerbe de neige
var impact_fx: bool = true
## [SENSATIONS 2.8] fondu enchaîné entre deux écrans (menus, lancement d'un niveau)
var screen_transitions: bool = true
## [SENSATIONS 2.8] flèche tenue à contresens : frein doux (500 px/s² au plus)
## au lieu du frein d'origine (~1 400 px/s² à 1 800 px/s). Coupé par défaut :
## le jeu garde son frein d'origine tant que l'équipe n'a pas choisi.
var soft_reverse_brake: bool = false
var physics_panel: bool = false   # [PHYSIQUE 1.10] bouton ⚙ du panneau de réglage en tactile
var master_wink: bool = true      # [MAÎTRE 1.19] clin d'œil du maître ninja à chaque figure réussie
# [VITESSE 1.48] Options → « Afficher la vitesse de Pinpouin » : petit compteur
# en haut à droite (km/h + px/s + jauge avec les plafonds sol / air), voir
# src/ui/race/SpeedMeter.gd. Coupé par défaut ; F3 l'allume / l'éteint en jeu.
var show_speed: bool = false
# [MODE ENFANT 1.23] Options → « Mode enfant » : poussée automatique au sol,
# coup de pouce dans les creux, aide visuelle quand on n'avance plus, boutons
# tactiles plus faciles à toucher, carte d'aide simplifiée (voir KidAssist.gd).
# Désactivé par défaut ; jamais actif en multijoueur.
var kid_mode: bool = false
## [PILOTE AUTO 2.0] en mode enfant, un pilote prend le relais après quelques
## secondes sans toucher (voir KidAssist.gd, « PILOTE AUTOMATIQUE »)
var kid_autopilot: bool = true
## [MENUS 2.1] dernier niveau du jeu lancé en solo (bouton « Reprendre » de
## l'écran titre, carte sélectionnée en revenant à la grille). "" = aucun.
var last_level: String = ""
## [TACTILE 2.2] vrai = anciennes commandes tactiles (9 boutons) ; faux (par
## défaut) = joystick + bouton qui change (voir TouchControls.gd)
var touch_classic: bool = false
# [MODES 1.25] Deux façons de jouer (retours de Léo : « Chill > score,
# Tricks > score ») :
#  - MODE_CHILL (par défaut) : pas de chrono ni de score à l'écran, pas de
#    fantôme, l'arrivée est celle d'origine (dans le half-pipe) et le niveau
#    ne se ferme pas : on reste faire des figures autant qu'on veut ;
#  - MODE_SCORE : le jeu « compétition » (arrivée à l'arche, chrono, record,
#    fantôme, médailles bronze / argent / or, 30 s de figures bonus).
# Choisi en haut de la sélection des niveaux ; en multijoueur, c'est l'hôte
# qui choisit pour tout le monde (NetSession.race_mode).
enum { MODE_CHILL, MODE_SCORE }
var game_mode: int = MODE_CHILL
var ui_size: float = 1.0          # [RESPONSIVE 1.14] réglage « Taille de l'interface » (0,8 à 1,5)
# [FLÈCHES 1.16] flèches vers les autres joueurs en multi (choix dans Options)
enum { ARROWS_ALL, ARROWS_NEIGHBOURS, ARROWS_NONE }
var player_arrows: int = ARROWS_ALL
# [VISÉE 2.17] indicateur de visée du grappin autour de Pinpouin (Options →
# Affichage) : 0 flèche + arc (défaut), 1 pointillés, 2 petit viseur, 3 aucun
enum { AIM_ARROW, AIM_DOTS, AIM_RETICLE, AIM_NONE }
var aim_indicator: int = AIM_ARROW
# [VISÉE 2.17] quand l'afficher : 0 = seulement quand on vise au joystick
# (stick droit de la manette, ou glissé du bouton GRAPPIN tactile) — défaut,
# demande de l'équipe ; 1 = toujours (même sans viser : visée par défaut).
enum { AIM_SHOW_STICK, AIM_SHOW_ALWAYS }
var aim_indicator_show: int = AIM_SHOW_STICK
# [VISÉE 2.17] opacité de l'indicateur ; [VISÉE 2.18] réglée au curseur, de 0,1 à 1 (défaut 0,75)
var aim_indicator_opacity: float = 0.75
# [VISÉE 2.40] aide à la visée du grappin : ouverture du « cône de sécurité »
# en degrés de chaque côté de la visée. Voir HookAssist.gd. Demandes de
# l'équipe du 20/12 : angle réglable ; par défaut 5° sur PC et 10° sur
# téléphone ; 20° en mode enfant. -1 = « Auto » (ces trois valeurs selon
# l'appareil et le mode enfant), sinon le nombre de degrés choisi (0 = aucune).
const HOOK_ASSIST_CHOICES := [-1, 0, 5, 10, 15, 20]
var hook_assist: int = -1
# [VISÉE 2.40] et ses compléments (onglet GRAPPIN des Options), tous activés
# par défaut (choix de l'équipe : « tout ça en option ») :
var hook_highlight: bool = true      # contour jaune de la prise que le grappin attrapera
var hook_assist_forward: bool = true # dans le cône : les prises devant d'abord
var hook_assist_near: bool = true    # marge minimale de près (HookAssist.NEAR_MARGIN px)
var hook_buffer: bool = true         # tir « tamponné » (HookAssist.BUFFER_TIME s)
# [GRAPPIN 2.43] trajectoire du lâcher (ReleaseTrajectory.gd) : accroché, des
# pointillés montrent où Pinpouin retomberait s'il lâchait maintenant. Idée
# n° 2 retenue par l'équipe (22/12) « en option » : coupée par défaut, à
# cocher dans Options -> Grappin. (Toujours montrée dans les ateliers du dojo
# qui apprennent à lâcher, à la place de l'ancienne zone rose du coup de fouet.)
var hook_trajectory: bool = false
# [AVALANCHE 2.41] collisions entre Pinpouin dans « Avalanche ! » (demande de
# l'équipe du 20/12) : 0 = aucune (par défaut : ils se traversent, les autres
# un peu transparents), 1 = bousculade (échange de vitesse, jamais de chute).
# En Multi, c'est le choix de l'hôte qui compte. Voir AvalancheMode.gd.
const AV_COLLISION_NONE := 0
const AV_COLLISION_BUMP := 1
var avalanche_collision: int = 0
# [BOUTONS 2.42] Nouveaux boutons tactiles (maquettes 21 à 31 validées le 21/12) :
# boutons à plat, Pinpouin blanc dans sa pose et sa direction qui fait l'action
# (lentement au repos, vite quand on appuie). touch_look : 0 = icônes (défaut),
# 1 = l'ancien dessin à texte (SAUT / FIGURE / TIRER / PUMP, 2.2 à 2.41).
const TOUCH_LOOK_ICONS := 0
const TOUCH_LOOK_TEXT := 1
var touch_look: int = TOUCH_LOOK_ICONS
# [BOUTONS 2.42] animation des icônes : 0 = toujours (défaut), 1 = seulement
# quand on appuie, 2 = jamais (icônes fixes)
const ICON_ANIM_ALWAYS := 0
const ICON_ANIM_PRESSED := 1
const ICON_ANIM_NEVER := 2
var touch_icon_anim: int = ICON_ANIM_ALWAYS
# [GRAPPIN AUTO 2.42] Grappin automatique (demande de l'équipe, 21/12 : « pour
# un enfant ou un adulte qui aurait du mal avec le grappin »). Voir HookAuto.gd.
#   0 = non (défaut) ; 1 = visée auto (on tire, le grappin choisit la prise) ;
#   2 = tir auto (le jeu tire quand il le faut, on lâche soi-même) ;
#   3 = tout auto (le jeu tire, tient, tire sur la corde et lâche).
# Les records faits avec l'option portent la marque « grappin auto » ; en
# multijoueur, une icône le signale à côté du nom.
const HOOK_AUTO_OFF := 0
const HOOK_AUTO_AIM := 1
const HOOK_AUTO_FIRE := 2
const HOOK_AUTO_FULL := 3
var hook_auto: int = HOOK_AUTO_OFF
# [GUIDE 2.42] Guide lumineux (demande de l'équipe, 21/12) : les boutons (ou
# les touches, sur PC) s'allument quand le meilleur bot appuierait. Voir
# GuideLights.gd. -1 = Auto (activé en mode enfant seulement, défaut),
# 0 = jamais, 1 = toujours (pour tout le monde).
var guide_lights: int = -1


## [GUIDE 2.42] Vrai si le guide lumineux est actif (« Auto » résolu).
func guide_lights_on() -> bool:
	if guide_lights >= 0:
		return guide_lights == 1
	return kid_mode


## [VISÉE 2.40] Ouverture du cône d'aide en degrés, « Auto » résolu.
func hook_assist_deg() -> float:
	if hook_assist >= 0:
		return float(hook_assist)
	if kid_mode:
		return 20.0
	return 10.0 if is_mobile_device else 5.0
# [ZOOM 2.37] Barre de zoom des commandes tactiles (demande de l'équipe :
# « une petite barre latérale en transparent quand on ne l'utilise pas pour
# zoomer / dézoomer, discrète… on pourra l'enlever ou régler son
# positionnement dans les options » ; maquettes planche 18, choix A / B / C
# laissé au joueur). A = bord droit au-dessus de SAUT (défaut), B = bord
# gauche au-dessus du joystick, C = en bas entre le joystick et PUMP.
enum { ZOOM_BAR_RIGHT, ZOOM_BAR_LEFT, ZOOM_BAR_BOTTOM, ZOOM_BAR_HIDDEN }
var zoom_bar: int = ZOOM_BAR_RIGHT
# -----------------------------------------------------------------------------
# [OPTIONS 1.72] Nouveaux réglages (demandes de l'équipe, 23/11)
# -----------------------------------------------------------------------------
## Plein écran (PC et navigateur ; sans effet sur téléphone, déjà plein
## écran). Touche F11 en jeu comme dans les menus. Mémorisé.
var fullscreen: bool = false
## Zoom libre : molette de la souris, manette (stick droit en tenant le clic
## du stick droit R3), téléphone (pincer à deux doigts). Le facteur choisi
## s'ajoute au zoom automatique de la caméra (AdaptiveCamera). Coupé par défaut.
var free_zoom: bool = false
## Facteur du zoom libre (1 = zoom automatique seul ; > 1 = plus près ;
## < 1 = plus loin). Pas mémorisé : chaque lancement repart à 1.
var zoom_factor: float = 1.0
const ZOOM_FACTOR_MIN := 0.5
const ZOOM_FACTOR_MAX := 1.8
## [DEV 1.72] Afficher sous la vitesse la résistance de l'air et le
## frottement du sol (coefficients + freinage en cours, en gras quand le jeu
## les applique). Onglet « Développeur » des options. Coupé par défaut.
var show_coefs: bool = false
## [SORTIE 1.93] Afficher les images par seconde (en bas au milieu de l'écran, dans
## tout le jeu : menus, éditeur, niveaux). Onglet « Développeur ». Sert aux
## tests sur téléphone : « 60 i/s » = parfait, en dessous de 30 ça saccade.
## Coupé par défaut.
var show_fps: bool = false
## [GRAPPIN SPEEDRUNNERS 2.25] Revenir à l'ANCIEN grappin (celui de la 2.24 :
## l'air freine normalement accroché, pas de poussée ▶ dans la descente du
## balancier, pas de « coup de fouet » au lâcher). Demande de l'équipe :
## pouvoir comparer les deux, onglet « Développeur » des options. Coupé par
## défaut (= nouveau grappin). À retirer si le nouveau grappin est validé.
var old_hook: bool = false
var _fps_layer: CanvasLayer = null   # calque tout en haut (créé au 1er affichage)
var _fps_label: Label = null
var _fps_timer := 0.0
var _fps_frames := 0
var _fps_worst := 0.0                # image la plus longue de la demi-seconde (ms)
## [DEV 1.72] Figure de la touche FIGURE : -1 = au hasard (comme avant),
## sinon l'indice dans TRICKS. Onglet « Développeur ».
## [CEINTURES 2.31] « Je veux que la figure par défaut soit la toupie »
## (équipe, 19/12) : par défaut 0 = TRICKS[0] = « Toupie » (trick_spin).
## « Au hasard » reste au choix dans l'onglet Développeur.
##   avant : « var fixed_trick: int = -1 »
var fixed_trick: int = 0
## Les figures du jeu (animations de Player.tscn) et leur nom affiché (mêmes
## noms que TrickScore.gd). L'ordre sert d'indice pour fixed_trick.
# [CHUTE PHYSIQUE 2.14] « Boule » retirée (son dessin sert à la chute)
const TRICKS := [["trick_spin", "Toupie"], ["trick_etoile_ninja", "Étoile ninja"], ["trick_carpe", "Carpe"]]

# --- [FOND 1.75] Thèmes du fond (demande de l'équipe du 27/11 : « je les veux
# tous, en thème dans les options ») -------------------------------------------
# Deux choix indépendants, onglet « Affichage » des options :
#  - le BAS DU GLACIER : ce qu'on voit sous les falaises quand Pinpouin
#    descend (avant 1.75 : un simple aplat de la couleur de la dernière ligne) ;
#  - le CIEL LOINTAIN : un plan encore plus loin que les nuages, qu'on voit
#    quand Pinpouin monte haut (avant 1.75 : aplat de la couleur du ciel).
# Indice 0 = « D'origine » (comportement 1.74, aucune nouvelle image).
# Les images sont générées par tools/art/fond_themes.py dans la palette des
# fonds d'origine ; les images d'origine ne sont pas modifiées.
# Chaque entrée : [nom affiché, image (ou "" pour l'origine), petite description].
const BG_GLACIER_THEMES := [
	["D'origine", "", "Aplat bleu sous les falaises (comme avant la 1.75)."],
	["Falaise sans fond", "res://sprites/levels/fonds/Fond_bas_falaise.png", "La falaise continue et s'enfonce dans l'ombre."],
	["Strates et grottes bleues", "res://sprites/levels/fonds/Fond_bas_strates.png", "Couches de glace ancienne et petites grottes qui brillent."],
	["Pied du glacier sur la mer", "res://sprites/levels/fonds/Fond_bas_mer.png", "La falaise s'arrête sur une mer glacée, avec des icebergs."],
]
const BG_SKY_THEMES := [
	["D'origine", "", "Aplat bleu au-dessus des nuages (comme avant la 1.75)."],
	["Nuit étoilée", "res://sprites/levels/fonds/Fond_ciel_etoiles.png", "Le ciel fonce vers le bleu nuit, plein d'étoiles."],
	["Aurore boréale", "res://sprites/levels/fonds/Fond_ciel_aurore.png", "Étoiles et deux rideaux d'aurore vert-bleu."],
	["Voie lactée", "res://sprites/levels/fonds/Fond_ciel_voie_lactee.png", "Voie lactée, étoile filante et petite planète à anneau."],
]
## [FOND 1.75] Thème choisi pour le bas du glacier (indice dans BG_GLACIER_THEMES).
var bg_glacier_theme: int = 1
## [FOND 1.75] Thème choisi pour le ciel lointain (indice dans BG_SKY_THEMES).
var bg_sky_theme: int = 1
## [RÈGLES 1.90] « Toujours mon fond » : le joueur garde SES thèmes du fond
## (et le ciel d'origine) même dans un niveau du créateur qui en impose
## d'autres (choix de l'équipe : ambiance imposée, sauf ce réglage).
var keep_my_bg: bool = false
## [RÈGLES 1.90] Thèmes imposés par le niveau en cours (-1 = aucun : ceux du
## joueur). Posés par RaceManager._prepare_level AVANT la construction du
## niveau (VerticalParallax les lit dans son _ready).
var level_glacier_theme: int = -1
var level_sky_theme: int = -1


## [RÈGLES 1.90] Thème du bas du glacier à utiliser maintenant
func glacier_theme() -> int:
	return level_glacier_theme if level_glacier_theme >= 0 and not keep_my_bg else bg_glacier_theme


## [RÈGLES 1.90] Thème du ciel lointain à utiliser maintenant
func sky_theme() -> int:
	return level_sky_theme if level_sky_theme >= 0 and not keep_my_bg else bg_sky_theme


## [FOND 1.76] Le fond glisse pendant les grands sauts (on voit le ciel) et
## les chutes (on voit le bas du glacier). Coupé = composition fixe (1.26-1.75).
var bg_follow_jumps: bool = true
## [GLACE 1.77] Style des plateformes : 1 = glace (nouveau, IceStyle.gd),
## 0 = d'origine (deux bleus + bordure de cristaux, comme jusqu'à la 1.76).
var ground_style: int = 1
## [BALCONS 1.79] Dessous des bouts de plateforme à la sortie / à l'entrée
## des cavernes du Gruyère (voir CaveGenerator.balcony_style) : 0 = bloc
## d'origine, 1 = console, 2 = stalactites rondes (CHOIX DE L'ÉQUIPE, 27/11),
## 3 = grosse goutte, 4 = corniche.
var gruyere_balcony_style: int = 2
## [SINUEUX 1.84] Outil d'essai (développeurs) : amplitude de la vague des
## cavernes du Gruyère, pour vérifier au bot que les cavernes sinueuses se
## traversent. 0 = Gruyère normal (plat) ; jamais enregistré.
var cave_sinuous_test := 0.0
## [ŒUFS 1.79] Dessin des œufs à grappiner du Gruyère : -1 = MÉLANGE (choix
## de l'équipe, 27/11 : « tous ») — chaque œuf garde toujours le même dessin,
## les 5 dessins reviennent à tour de rôle dans l'ordre du niveau ; 0 = d'origine
## (blanc + contour), 1 = glace, 2 = tacheté, 3 = craquelé, 4 = bonnet de
## neige, 5 = bébé Pinpouin (images sprites/levels/gruyere/oeuf_*.png).
var egg_style: int = -1
const EGG_STYLES := ["", "glace", "tachete", "craquele", "neige", "bebe"]


func _ready() -> void:
	# [MOBILE] détection de la plateforme au lancement
	is_mobile_device = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	print("[MOBILE] appareil mobile : ", is_mobile_device, " | écran tactile dispo : ", DisplayServer.is_touchscreen_available())
	if is_mobile_device:
		self.controls = TOUCH
		# [MOBILE] les téléphones en paysage sont plus larges que 1024x720 :
		# en mode "expand" l'image remplit tout l'écran (pas de bandes noires
		# sur les côtés) ; on voit simplement un peu plus de niveau en largeur.
		# Sur PC on garde le réglage du projet (keep_width).
		get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	# [RESPONSIVE 1.14] … et maintenant sur PC aussi : une fenêtre plus large
	# ou plus haute que 1024 × 720 montre simplement plus de jeu, au lieu
	# d'ajouter des bandes noires. Les menus se recentrent tout seuls
	# (ancrages), le HUD reste collé aux bords.
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	_setup_pad_menus()   # [MANETTE 2.17] A valide, B revient, Start = pause
	_load_options()   # [OPTIONS 1.7]
	_add_symbol_font_fallback()   # [WEB 1.17]
	# [RESPONSIVE 1.14] _process doit tourner même en pause (changement de
	# scène depuis le menu pause) ; une fenêtre redimensionnée recalcule
	# l'échelle des menus.
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.size_changed.connect(func(): _last_scene_path = "?")


# --- [MANETTE 2.17] Menus et pause à la manette ---------------------------------
# Demande de l'équipe : « configure les touches pour le menu pour une manette :
# pause, validation des menus etc. ». Dans Godot 4.7, les actions des menus
# (ui_accept / ui_cancel) n'ont AUCUN bouton de manette par défaut : on ne
# pouvait que se déplacer dans les menus (croix / stick), sans rien valider ni
# revenir, et la pause n'avait pas de bouton. Ajouté au lancement :
#  - A (bouton du bas)   -> ui_accept : valider ;
#  - B (bouton de droite) -> ui_cancel : revenir / fermer (B reste PUMP en jeu :
#    MenuPause n'ouvre PAS la pause sur B, il la referme seulement) ;
#  - Start               -> nouvelle action « pause » (avec Échap) : ouvre /
#    ferme le menu pause.
# Ces boutons sont réservés (KeyBindings.RESERVED_PAD) : on ne peut pas les
# donner à une action du jeu dans Options → Touches (sauf A/B, déjà utilisés
# par Saut / PUMP en jeu, ce qui ne gêne pas : en jeu aucun bouton de menu
# n'a le focus).
func _setup_pad_menus() -> void:
	_add_pad_button("ui_accept", JOY_BUTTON_A)
	_add_pad_button("ui_cancel", JOY_BUTTON_B)
	if not InputMap.has_action("pause"):
		InputMap.add_action("pause")
		var esc := InputEventKey.new()
		esc.physical_keycode = KEY_ESCAPE
		InputMap.action_add_event("pause", esc)
	_add_pad_button("pause", JOY_BUTTON_START)
	# [ARRIVÉE 2.18] « Passer le bonus » après l'arche (mode Score) : Entrée
	# (et Entrée du pavé numérique) au clavier, Back / Select à la manette
	# (choix de l'équipe, 13/12 : touches libres pendant la course). Sur
	# téléphone et à la souris : bouton « Résultats » du bandeau du bonus.
	if not InputMap.has_action("skip_bonus"):
		InputMap.add_action("skip_bonus")
		for k in [KEY_ENTER, KEY_KP_ENTER]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event("skip_bonus", ev)
	_add_pad_button("skip_bonus", JOY_BUTTON_BACK)


func _add_pad_button(action: String, button: int) -> void:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and ev.button_index == button:
			return
	var b := InputEventJoypadButton.new()
	b.button_index = button
	b.device = -1   # toutes les manettes
	InputMap.action_add_event(action, b)


# --- [OPTIONS 1.7] -------------------------------------------------------------
func _load_options() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(OPTIONS_PATH) == OK:
		help_on_start = cfg.get_value("options", "help_on_start", true)
		master_clone = cfg.get_value("options", "master_clone", true)   # [MAÎTRE 2.38]
		tutorial_pause = cfg.get_value("options", "tutorial_pause", true)
		music_volume = clampf(float(cfg.get_value("options", "music_volume", 0.8)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("options", "sfx_volume", 0.8)), 0.0, 1.0)   # [BRUITAGES 1.34]
		pinpouin_voices = bool(cfg.get_value("options", "pinpouin_voices", true))   # [SONS DE LÉO 1.94]
		# [SENSATIONS 2.8] effets de ressenti (tous activés par défaut, sauf le frein doux)
		vibrations = bool(cfg.get_value("options", "vibrations", true))
		camera_shake = bool(cfg.get_value("options", "camera_shake", true))
		impact_fx = bool(cfg.get_value("options", "impact_fx", true))
		screen_transitions = bool(cfg.get_value("options", "screen_transitions", true))
		soft_reverse_brake = bool(cfg.get_value("options", "soft_reverse_brake", false))
		physics_panel = cfg.get_value("options", "physics_panel", false)
		master_wink = cfg.get_value("options", "master_wink", true)
		show_speed = cfg.get_value("options", "show_speed", false)   # [VITESSE 1.48]
		kid_mode = cfg.get_value("options", "kid_mode", false)   # [MODE ENFANT 1.23]
		kid_autopilot = bool(cfg.get_value("options", "kid_autopilot", true))   # [PILOTE AUTO 2.0]
		last_level = str(cfg.get_value("options", "last_level", ""))   # [MENUS 2.1] « Reprendre »
		touch_classic = bool(cfg.get_value("options", "touch_classic", false))   # [TACTILE 2.2]
		game_mode = clampi(int(cfg.get_value("options", "game_mode", MODE_CHILL)), MODE_CHILL, MODE_SCORE)   # [MODES 1.25]
		ui_size = clampf(float(cfg.get_value("options", "ui_size", 1.0)), 0.8, 1.5)
		player_arrows = clampi(int(cfg.get_value("options", "player_arrows", ARROWS_ALL)), ARROWS_ALL, ARROWS_NONE)
		aim_indicator = clampi(int(cfg.get_value("options", "aim_indicator", AIM_ARROW)), AIM_ARROW, AIM_NONE)   # [VISÉE 2.17]
		aim_indicator_show = clampi(int(cfg.get_value("options", "aim_indicator_show", AIM_SHOW_STICK)), AIM_SHOW_STICK, AIM_SHOW_ALWAYS)
		aim_indicator_opacity = clampf(float(cfg.get_value("options", "aim_indicator_opacity", 0.75)), 0.1, 1.0)
		hook_assist = clampi(int(cfg.get_value("options", "hook_assist", -1)), -1, 20)   # [VISÉE 2.40]
		hook_highlight = bool(cfg.get_value("options", "hook_highlight", true))
		hook_trajectory = bool(cfg.get_value("options", "hook_trajectory", false))   # [GRAPPIN 2.43]
		hook_assist_forward = bool(cfg.get_value("options", "hook_assist_forward", true))
		hook_assist_near = bool(cfg.get_value("options", "hook_assist_near", true))
		hook_buffer = bool(cfg.get_value("options", "hook_buffer", true))
		avalanche_collision = clampi(int(cfg.get_value("options", "avalanche_collision", 0)), 0, 1)   # [AVALANCHE 2.41]
		touch_look = clampi(int(cfg.get_value("options", "touch_look", TOUCH_LOOK_ICONS)), 0, 1)   # [BOUTONS 2.42]
		touch_icon_anim = clampi(int(cfg.get_value("options", "touch_icon_anim", ICON_ANIM_ALWAYS)), 0, 2)
		hook_auto = clampi(int(cfg.get_value("options", "hook_auto", HOOK_AUTO_OFF)), 0, 3)   # [GRAPPIN AUTO 2.42]
		guide_lights = clampi(int(cfg.get_value("options", "guide_lights", -1)), -1, 1)   # [GUIDE 2.42]
		zoom_bar = clampi(int(cfg.get_value("options", "zoom_bar", ZOOM_BAR_RIGHT)), ZOOM_BAR_RIGHT, ZOOM_BAR_HIDDEN)   # [ZOOM 2.37]
		# [OPTIONS 1.72]
		fullscreen = bool(cfg.get_value("options", "fullscreen", false))
		free_zoom = bool(cfg.get_value("options", "free_zoom", false))
		show_coefs = bool(cfg.get_value("options", "show_coefs", false))
		show_fps = bool(cfg.get_value("options", "show_fps", false))   # [SORTIE 1.93]
		old_hook = bool(cfg.get_value("options", "old_hook", false))   # [GRAPPIN SPEEDRUNNERS 2.25]
		# [CEINTURES 2.31] valeur par défaut : la Toupie (0) ; avant : -1 (au hasard)
		fixed_trick = clampi(int(cfg.get_value("options", "fixed_trick", 0)), -1, TRICKS.size() - 1)
		# [FOND 1.75] thèmes du fond (par défaut : falaise sans fond + nuit étoilée)
		bg_glacier_theme = clampi(int(cfg.get_value("options", "bg_glacier_theme", 1)), 0, BG_GLACIER_THEMES.size() - 1)
		bg_sky_theme = clampi(int(cfg.get_value("options", "bg_sky_theme", 1)), 0, BG_SKY_THEMES.size() - 1)
		bg_follow_jumps = bool(cfg.get_value("options", "bg_follow_jumps", true))   # [FOND 1.76]
		ground_style = clampi(int(cfg.get_value("options", "ground_style", 1)), 0, 1)   # [GLACE 1.77]
		keep_my_bg = bool(cfg.get_value("options", "keep_my_bg", false))   # [RÈGLES 1.90]
	apply_music_volume()
	# [TOUCHES 2.6] touches changées dans Options → Touches (KeyBindings.gd)
	KeyBindings.apply_saved()
	# [OPTIONS 1.72] plein écran retrouvé au lancement (pas dans le navigateur :
	# il n'y est permis qu'après un clic du joueur)
	if not is_web:
		apply_fullscreen()


## [MODES 1.25] Vrai si la partie en cours (ou à lancer) est en mode Chill.
## En multijoueur, c'est le mode choisi par l'hôte qui compte.
func is_chill() -> bool:
	if NetSession.in_race:
		return NetSession.race_mode == MODE_CHILL
	# [TUTO 2.18] « Le tuto ne peut pas avoir de score » (équipe, 13/12) : le
	# tutoriel se joue TOUJOURS en Chill, quel que soit le mode choisi (ni
	# chrono, ni points, ni médaille, ni record, ni fantôme). Le choix
	# Chill / Score du joueur n'est pas modifié : il retrouve son mode après.
	if is_tutorial_scene():
		return true
	# [CEINTURES 2.31] « l'option Chill et Score ne doit être disponible que
	# dans le menu Niveaux et Glisse libre, pas dans le tuto » (équipe, 19/12) :
	# les niveaux des ceintures (half-pipe jaune / orange, piste verte / bleue /
	# noire) font partie du tuto, ils se jouent donc toujours en Chill aussi.
	if is_dojo_scene():
		return true
	return game_mode == MODE_CHILL


## [TUTO 2.18] Vrai si la scène en cours est le tutoriel (LevelBateau).
func is_tutorial_scene() -> bool:
	if not is_inside_tree():
		return false
	var sc := get_tree().current_scene
	return sc != null and sc.scene_file_path.get_file().get_basename() == RaceManager.TUTO_LEVEL


## [CEINTURES 2.31] Vrai si la scène en cours est un niveau de ceinture du
## dojo (LevelDojoHalfPipe ou LevelDojoPiste). La ceinture blanche, elle, se
## joue dans LevelBateau : is_tutorial_scene() la couvre déjà.
func is_dojo_scene() -> bool:
	if not is_inside_tree():
		return false
	var sc := get_tree().current_scene
	return sc != null and sc.scene_file_path.get_file().get_basename() in ["LevelDojoHalfPipe", "LevelDojoPiste"]


## Change un réglage, l'applique et le mémorise.
func set_option(key: String, value) -> void:
	set(key, value)
	if key == "music_volume" or key == "sfx_volume":
		apply_music_volume()
	if key == "ui_size":   # [RESPONSIVE 1.14] appliqué tout de suite aux menus
		_last_scene_path = ""
	if key == "fullscreen":   # [OPTIONS 1.72]
		apply_fullscreen()
	if key == "free_zoom" and not value:   # [OPTIONS 1.72] zoom libre coupé : retour au zoom auto
		zoom_factor = 1.0
	if key == "hook_auto" and NetSession.has_method("announce_hook_auto"):   # [GRAPPIN AUTO 2.42] ⚓ en multi
		NetSession.announce_hook_auto()
	var cfg := ConfigFile.new()
	cfg.load(OPTIONS_PATH)   # on garde les autres sections (records, fantôme, nom…)
	cfg.set_value("options", key, value)
	cfg.save(OPTIONS_PATH)
	emit_signal("options_changed")


## [OPTIONS 1.72] Plein écran / fenêtre. Sur téléphone, rien à faire (le jeu
## y est toujours plein écran). Mode « plein écran » de Godot (fenêtre sans
## bord à la taille de l'écran : passage rapide, pas de changement de
## résolution) ; le jeu s'adapte tout seul (content_scale_aspect EXPAND).
func apply_fullscreen() -> void:
	if is_mobile_device:
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)


## [ZOOM 2.37] Le zoom libre s'applique-t-il ? Oui si l'option « Zoom libre »
## est cochée, OU en commandes tactiles quand la barre de zoom est affichée
## (la barre est faite pour ça : pas besoin d'aller cocher une option).
func free_zoom_active() -> bool:
	return free_zoom or zoom_keys_used or (controls == TOUCH and zoom_bar != ZOOM_BAR_HIDDEN)


## [ZOOM 2.38] Une touche de zoom (croix ▶ / ◀ de la manette, pavé + / −) a
## servi pendant cette partie : le zoom choisi s'applique (pas besoin d'aller
## cocher « Zoom libre »). Pas enregistré : chaque lancement repart en auto.
var zoom_keys_used := false


## [OPTIONS 1.72] Change le facteur du zoom libre (borné), si l'option est active.
## [ZOOM 2.37] « active » = free_zoom_active() (barre de zoom tactile comprise).
##   avant : « if not free_zoom: »
func change_zoom_factor(mult: float) -> void:
	if not free_zoom_active():
		return
	zoom_factor = clampf(zoom_factor * mult, ZOOM_FACTOR_MIN, ZOOM_FACTOR_MAX)


## Volume de la musique : bus "Music" (cf. default_bus_layout.tres).
func apply_music_volume() -> void:
	var bus := AudioServer.get_bus_index("Music")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(music_volume, 0.0001)))
	# [BRUITAGES 1.34] volume des effets : bus "Sound"
	var sfx_bus := AudioServer.get_bus_index("Sound")
	if sfx_bus >= 0:
		AudioServer.set_bus_volume_db(sfx_bus, linear_to_db(maxf(sfx_volume, 0.0001)))


# [FINITION 13/11] Touche "retour" d'Android : par défaut Godot FERME l'appli
# (même en pleine partie). On la désactive dans les réglages du projet
# (application/config/quit_on_go_back = false) et on la traduit ici :
#  - écran titre      -> on quitte le jeu (comportement attendu sur Android)
#  - partout ailleurs -> équivalent de Échap (pause en jeu, retour au menu
#    précédent dans la sélection des niveaux)
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var scene = get_tree().current_scene
		if scene != null and scene.scene_file_path == "res://src/screens/MainScreen.tscn":
			get_tree().quit()
		else:
			var ev := InputEventAction.new()
			ev.action = "ui_cancel"
			ev.pressed = true
			Input.parse_input_event(ev)


# --- [RESPONSIVE 1.14] Taille de l'interface ---------------------------------
# L'écran du jeu fait toujours au moins 1024 × 720 « unités », quelle que soit
# la machine. Sur un PC, 720 unités font ~25 cm de haut ; sur un téléphone en
# paysage, ~6 à 7 cm : tout le texte est 4 fois plus petit. On agrandit donc
# l'interface selon la hauteur PHYSIQUE de l'écran (pouces = pixels ÷ dpi) :
#   écran de 5 pouces de haut ou plus (tablette, PC) -> × 1
#   téléphone (~2,7 pouces)                           -> × 1,4 (maximum)
# multiplié par le réglage « Taille de l'interface » des Options.

## Échelle automatique (1 sur PC, jusqu'à 1,4 sur un petit téléphone).
## [INTERFACE 1.44] agrandissement de base de l'interface sur téléphone
const MOBILE_UI_BOOST := 1.15

func auto_ui_scale() -> float:
	if not is_mobile_device:
		return 1.0
	var screen := DisplayServer.screen_get_size()
	var dpi := float(DisplayServer.screen_get_dpi())
	if dpi <= 0.0:
		return 1.25 * MOBILE_UI_BOOST
	var inches := float(mini(screen.x, screen.y)) / dpi
	# [INTERFACE 1.44] retour de Manu (questionnaire, téléphone Android) :
	# « taille de l'interface par défaut : trop petite », textes lisibles 3/5.
	# Tout est agrandi de 15 % sur téléphone : ×1,15 à ×1,5 selon la taille
	# de l'écran (avant : ×1,0 à ×1,4). Toujours réglable dans les Options.
	return clampf((1.0 + (5.0 - inches) * 0.17) * MOBILE_UI_BOOST, 1.15, 1.5)


## Échelle du HUD et des menus EN JEU (calques agrandis par UiScaler).
func hud_scale() -> float:
	return clampf(auto_ui_scale() * ui_size, 0.7, 2.0)


## Échelle des écrans de MENU (titre, sélection, salon, options…) : on
## agrandit autant que hud_scale() le demande, mais jamais au point que le
## contenu de l'écran (taille minimale de ses conteneurs) ne tienne plus.
func menu_scale(scene: Node) -> float:
	var root := get_tree().root
	# taille de l'écran en unités, SANS agrandissement
	var view: Vector2 = root.get_visible_rect().size * root.content_scale_factor
	var need := Vector2(320, 240)
	for c in scene.get_children():
		if c is Container and c.visible:
			var m: Vector2 = c.get_combined_minimum_size()
			need = Vector2(maxf(need.x, m.x), maxf(need.y, m.y))
	var fit: float = minf(view.x / (need.x + 8.0), view.y / (need.y + 8.0))
	return clampf(hud_scale(), 0.7, maxf(fit, 0.7))


# Les écrans de menu utilisent l'agrandissement global de la fenêtre
# (content_scale_factor) ; dans les niveaux il reste à 1 pour ne pas changer
# la vue du jeu (le HUD, lui, est agrandi par UiScaler). On surveille donc la
# scène courante.
var _last_scene_path := "?"
var _menu_check_timer := 0.0

func _process(delta: float) -> void:
	_update_fps(delta)   # [SORTIE 1.93] compteur d'images par seconde (option)
	var scene = get_tree().current_scene
	var path: String = scene.scene_file_path if scene != null else ""
	var is_menu: bool = path.begins_with("res://src/screens/")
	if path == _last_scene_path:
		# un menu peut grandir (salon : liste des joueurs, parties trouvées…) :
		# on revérifie 2 fois par seconde que tout tient encore à l'écran
		if not is_menu:
			return
		_menu_check_timer -= delta
		if _menu_check_timer > 0.0:
			return
	_menu_check_timer = 0.5
	_last_scene_path = path
	var factor := 1.0
	if is_menu:
		factor = menu_scale(scene)
	var root := get_tree().root
	if absf(root.content_scale_factor - factor) < 0.02:
		return
	root.content_scale_factor = factor
	# Godot ne recale pas toujours les Control « plein écran » quand
	# l'agrandissement change : on le fait à la main, une image plus tard
	# (le temps que la nouvelle taille de l'écran soit prise en compte).
	await get_tree().process_frame
	if is_instance_valid(scene) and scene is Control and scene.anchor_right == 1.0 and scene.anchor_bottom == 1.0:
		scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scene.size = root.get_visible_rect().size
		if scene.has_method("_layout"):
			scene._layout()


# --- [ENTRÉES 1.14] « Appuie pour continuer » --------------------------------
# Retour de test : sur téléphone, l'écran titre « appuie sur une touche »
# partait aussi avec les boutons de VOLUME (Android les envoie au jeu comme des
# touches de clavier). Ces deux fonctions servent à tous les écrans
# « appuie pour continuer » (titre, fin, pause de lecture du tuto).

## Touches « système » que le joueur n'utilise jamais pour jouer : volume,
## muet, touches média, touche retour Android (gérée à part, cf. plus haut).
const SYSTEM_KEYS = [KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_VOLUMEMUTE,
	KEY_MEDIAPLAY, KEY_MEDIASTOP, KEY_MEDIANEXT,
	KEY_MEDIAPREVIOUS, KEY_BACK]

func is_system_key(event: InputEvent) -> bool:
	return event is InputEventKey and (event.keycode in SYSTEM_KEYS or event.physical_keycode in SYSTEM_KEYS)

## Vrai si `event` est un appui qui doit faire « continuer ».
## - Sur TÉLÉPHONE / TABLETTE : uniquement un toucher de l'écran, ou un bouton
##   de manette si une manette est branchée (geste toujours volontaire).
##   Les touches (volume…) et les clics souris « émulés » sont ignorés.
## - Sur PC : touche du clavier (sauf touches système), clic, bouton de
##   manette ou toucher (écran tactile de PC).
func is_continue_press(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	if is_mobile_device:
		return event is InputEventScreenTouch or event is InputEventJoypadButton
	if event is InputEventKey:
		return not is_system_key(event)
	if event is InputEventMouseButton:
		return event.device != InputEvent.DEVICE_ID_EMULATION or not DisplayServer.is_touchscreen_available()
	return event is InputEventJoypadButton or event is InputEventScreenTouch


func _input(event: InputEvent) -> void:
	# [OPTIONS 1.72] F11 : plein écran / fenêtre, partout (menus et jeu),
	# mémorisé comme la case des options
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11 and not is_mobile_device:
		set_option("fullscreen", not fullscreen)
		get_viewport().set_input_as_handled()
		return
	# [ENTRÉES 1.14] une touche de volume ne doit pas faire passer en mode
	# « clavier » (ce qui cachait les boutons tactiles en pleine course !)
	if is_system_key(event):
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		self.controls = TOUCH
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		# petite zone morte : un stick qui "dérive" ne doit pas voler le contrôle
		if event is InputEventJoypadMotion and abs(event.axis_value) < 0.3:
			return
		self.controls = GAMEPAD
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return  # [MOBILE] clic/mouvement souris généré par un toucher : on ignore
	elif event is InputEventKey or event is InputEventMouseButton:
		self.controls = KBD_MOUSE
	elif event is InputEventMouseMotion and not is_mobile_device and event.relative.length() > 4.0:
		# vraie souris qui bouge franchement (pas un simple tremblement)
		self.controls = KBD_MOUSE


func set_controls(value:int) -> void:
	if value == controls:
		return  # [MOBILE] pas de signal inutile à chaque événement
	controls = value
	_update_mouse_bindings()
	emit_signal("controls_changed", controls)


# [MOBILE] retire / remet les clics souris des actions du grappin
func _update_mouse_bindings() -> void:
	if controls == TOUCH:
		for action in MOUSE_ACTIONS_DISABLED_IN_TOUCH:
			if _removed_mouse_events.has(action) or not InputMap.has_action(action):
				continue
			var removed := []
			for ev in InputMap.action_get_events(action):
				if ev is InputEventMouseButton:
					removed.append(ev)
					InputMap.action_erase_event(action, ev)
			_removed_mouse_events[action] = removed
			# [TEST ENFANT 1.22] BUG trouvé par le bot « enfant » : sur un PC
			# tactile (ou une tablette Windows), le tout premier toucher génère
			# aussi un clic souris « émulé ». Ce clic appuie sur "hook" AVANT
			# qu'on retire les clics souris de l'action… et le relâchement du
			# clic n'est plus reconnu ensuite => "hook" restait appuyé pour
			# toujours et le grappin ne pouvait plus jamais s'accrocher.
			# On relâche donc l'action au moment où on lui retire la souris.
			Input.action_release(action)
	else:
		for action in _removed_mouse_events:
			for ev in _removed_mouse_events[action]:
				InputMap.action_add_event(action, ev)
		_removed_mouse_events.clear()
		touch_aim = Vector2.ZERO



# --- [WEB 1.17] Symboles ★ ◀ ▶ ⚙ ↺ ↻ … ------------------------------------------
# Les polices du jeu (Roboto, et la police par défaut de Godot) n'ont pas ces
# symboles. Sur PC, le système fournit une police de secours ; dans le
# NAVIGATEUR (version itch.io) il n'y en a aucune : ils s'affichaient en
# petits rectangles. On ajoute donc DejaVu Sans (police libre, licence dans
# assets/font/DejaVuSans_LICENCE.txt) comme police de secours partout.
const SYMBOL_FONT = "res://assets/font/DejaVuSans.ttf"
const GAME_FONTS = ["res://assets/font/Roboto-Medium.ttf"]

# On GARDE une référence aux polices modifiées : sinon Godot les libère dès la
# fin de la fonction, et le prochain chargement repart sans police de secours.
var _patched_fonts: Array = []

func _add_symbol_font_fallback() -> void:
	if not ResourceLoader.exists(SYMBOL_FONT):
		return
	var symbols: Font = load(SYMBOL_FONT)
	var fonts: Array = [ThemeDB.fallback_font]
	for path in GAME_FONTS:
		if ResourceLoader.exists(path):
			fonts.append(load(path))
	for f in fonts:
		if f == null or f == symbols or not ("fallbacks" in f):
			continue
		# on reconstruit un tableau typé neuf (modifier la copie renvoyée par
		# la propriété ne suffit pas)
		var fb: Array[Font] = []
		for old in f.fallbacks:
			fb.append(old)
		if not fb.has(symbols):
			fb.append(symbols)
		f.set("fallbacks", fb)
		_patched_fonts.append(f)



## [SORTIE 1.93] Compteur d'images par seconde (option « Afficher les images
## par seconde », onglet Développeur). Mis à jour 2 fois par seconde :
## « 58 i/s · pire image 21 ms ». La pire image montre les à-coups qu'une
## moyenne cache (chargement d'un morceau de niveau, gros décor…). Vert à
## 55 i/s et plus, orange de 30 à 55, rouge en dessous.
func _update_fps(delta: float) -> void:
	if not show_fps:
		if _fps_layer != null:
			_fps_layer.visible = false
		return
	if _fps_layer == null:
		_fps_layer = CanvasLayer.new()
		_fps_layer.name = "CompteurImages"
		_fps_layer.layer = 128   # au-dessus de tout (menus, HUD, pause)
		_fps_label = Label.new()
		_fps_label.position = Vector2(8, 4)
		_fps_label.add_theme_font_size_override("font_size", 18)
		_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		_fps_label.add_theme_constant_override("outline_size", 5)
		_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fps_layer.add_child(_fps_label)
		add_child(_fps_layer)
	_fps_layer.visible = true
	_fps_frames += 1
	_fps_timer += delta
	_fps_worst = maxf(_fps_worst, delta * 1000.0)
	if _fps_timer < 0.5:
		return
	var fps := _fps_frames / _fps_timer
	_fps_label.text = "%d i/s · pire image %d ms" % [roundi(fps), roundi(_fps_worst)]
	_fps_label.add_theme_color_override("font_color",
		Color(0.55, 1.0, 0.55) if fps >= 55.0 else (Color(1.0, 0.75, 0.3) if fps >= 30.0 else Color(1.0, 0.4, 0.35)))
	# en bas au milieu : en haut à gauche, il cachait le chrono des courses ;
	# en bas à gauche et à droite sont les boutons tactiles
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_fps_label.reset_size()
	_fps_label.position = Vector2((vp.x - _fps_label.size.x) * 0.5, vp.y - _fps_label.size.y - 6.0)
	_fps_timer = 0.0
	_fps_frames = 0
	_fps_worst = 0.0
