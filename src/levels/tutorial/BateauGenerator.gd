extends Node2D
# =============================================================================
#  BateauGenerator.gd — [MAP BATEAU] niveau d'apprentissage, simple et SANS TROU
# -----------------------------------------------------------------------------
#  Réutilise les briques existantes (sol.tscn, FinishGate.tscn) mais, à la
#  différence de GroundGenerator.gd :
#   - pas de tremplin ni de trou : UNE seule longue piste continue ;
#   - légère descente régulière (coeff_pente) : on garde de la vitesse sans rien faire ;
#   - relief doux (grande période, faible hauteur) et sol épais (impossible de passer à travers) ;
#   - un mur invisible au départ : impossible de tomber en reculant ;
#   - un PLAFOND au milieu pour s'entraîner au grappin sans aucun risque ;
#   - des panneaux (TutorialSign) qui expliquent chaque commande avec les
#     touches du périphérique utilisé (clavier, manette ou tactile) ;
#   - une ligne d'arrivée posée sur la piste, bien visible.
#   - [TUTO 1.7] deux TREMPLINS d'entraînement après le plafond : les sauts de
#     la piste sont trop courts (< 1 s) pour une vrille ou un combo ; un
#     tremplin donne ~1,2 à 1,6 s de vol. Le sol continue dessous : aucun
#     risque de chute.
#  Tous les réglages sont exportés pour pouvoir ajuster le niveau dans l'éditeur.
#
#  [TUTO 1.41] Tuto par ATELIERS (demande de l'équipe, 21/11) : la piste est
#  maintenant une suite d'ateliers (PUMP, saut, pattes, nose, chute, figures,
#  combo, grappin, balancier) puis une petite COURSE FINALE chronométrée.
#  Ce fichier ne fait que CONSTRUIRE la piste (sols, tremplins, plafond, trou
#  avec un bloc de glace pour le balancier, panneaux d'entrée des ateliers,
#  ligne d'arrivée). Tout ce qui se passe pendant la partie (consignes du
#  maître, compteur de réussites, boucle, bouton « Passer ») est dans
#  TutorialCoach.gd, créé à la fin de _ready().
#  Nouveautés de la piste :
#   - les positions viennent de la liste `workshop_specs` (longueur de chaque
#     atelier, tremplins et plafond à l'intérieur) : on ajoute / allonge un
#     atelier en changeant UNE ligne, tout le reste se recale ;
#   - la piste n'est plus d'un seul morceau : elle est coupée par des TROUS
#     (`gaps`) — le grand trou du balancier, et un petit trou à sauter dans la
#     course finale. Chaque morceau est un sol (sol.tscn) ; surface_y(x) lit
#     la hauteur du bon morceau.
#  Avant la 1.41 : une seule piste continue avec 10 panneaux de texte, deux
#  tremplins et un plafond (voir l'historique git).
#  [TUTO 2.10] La piste n'est plus construite d'un coup : elle est posée
#  atelier par atelier devant Pinpouin, et un atelier raté est refait plus
#  loin (copie un peu plus facile) au lieu de renvoyer en arrière. Voir
#  « PISTE AU FUR ET À MESURE » plus bas.
# =============================================================================

const UNIT_SIZE = 64
var sol_res = preload("res://src/levels/GroundGenerator/sol.tscn")
var finish_gate_res = preload("res://src/levels/FinishGate.tscn")
var sign_script = preload("res://src/levels/tutorial/TutorialSign.gd")
var fish_res = preload("res://src/levels/parts/StaticBody2DFish.tscn")   # [TUTO 1.41] prise du balancier

## Longueur de la piste (px). [TUTO 1.41] calculée dans _ready() (ateliers +
## course finale) : la valeur ici n'est plus qu'un minimum.
@export var track_length: int = UNIT_SIZE * 400
## Pente moyenne (0.06 ≈ 3,4° de descente) : assez pour avancer seul.
@export var coeff_pente: float = 0.06
## Relief doux : bosses espacées (période) et basses (hauteur).
@export var noise_period: int = 1300
@export var bump_height: int = 110
## Épaisseur du sol (px) : bien épais, on ne peut pas le traverser.
@export var ground_thickness: int = 240
## Graine choisie par calcul parmi 400 : le départ ne fait que descendre et la
## pire montée de toute la piste ne dépasse pas ~3°.
@export var world_seed: String = "BATEAU397"
## Plafond d'entraînement au grappin : début, longueur et hauteur au-dessus de la piste.
## [TUTO 1.41] début et longueur calculés depuis l'atelier « grappin ».
@export var roof_start: int = UNIT_SIZE * 160
@export var roof_length: int = UNIT_SIZE * 120
@export var roof_height: int = 450  # visible à l'écran, mais hors de portée d'un simple saut
## [TUTO 1.7] Tremplins : positions (début de la rampe), hauteur et angle du bord.
## [TUTO 1.41] positions calculées depuis les ateliers et la course finale.
@export var ramp_positions: Array[int] = [18900, 20900]
@export var ramp_height: float = 170.0
## [TUTO 1.41] 35° -> 28° : lancé à pleine vitesse (≈ 1450 px/s), un
## tremplin à 35° faisait voler ~3700 px et passer par-dessus
## le tremplin suivant. À 28° : ~2 s de vol, assez pour une figure + un nose.
@export var ramp_lip_angle_deg: float = 28.0
## Position de la ligne d'arrivée (px depuis le début de la piste).
## [TUTO 1.41] calculée : fin de la course finale.
@export var finish_x: int = UNIT_SIZE * 380

## [TUTO 1.41] Longueur de l'accueil avant le 1er atelier (px).
@export var intro_length: int = 1800
## [TUTO 1.41] Course finale : longueur (ligne de départ -> arrivée), tremplins
## et petit trou à sauter (positions depuis la ligne de départ). Le trou est
## loin des tremplins : un vol de tremplin (~3000 px) ne doit pas finir dedans.
@export var final_length: int = 17000
# [DOJO 2.22] plus de tremplins dans la course finale (demande de l'équipe,
# 18/12 : « enlève les tremplins en l'air, ils ne sont pas utiles »). Ceux
# d'après le petit trou flottaient même au-dessus de la piste : ils étaient
# posés avant le morceau d'après le trou, sur une hauteur devinée. La liste
# reste réglable (même nom) ; avant : [1500, 7600, 12600].
@export var final_ramps: Array[int] = []
@export var final_gap_at: int = 5300
@export var final_gap_length: int = 520
@export var final_gap_drop: int = 260
## [TUTO 1.41] Grand trou du balancier : longueur et MONTÉE de l'autre bord
## (mêmes valeurs que le trou « GRAPPIN » du Sans fin, réglé aux bots : un
## saut seul retombe avant ; le bloc de glace est au milieu, 600 px plus haut).
@export var swing_gap_length: int = 2400
@export var swing_gap_rise: int = 200

# [TUTO 1.41] Les ateliers, dans l'ordre. Pour chacun :
#   key    : le geste (reconnu par TutorialCoach) ;
#   len    : longueur du tronçon (px) — au bout, on recommence si raté ;
#   need   : réussites demandées (3 pour les bases, 1-2 pour les gestes durs) ;
#   ramps  : tremplins (distance depuis le début de l'atelier) ;
#   roof   : plafond [début, longueur] ;  hole : trou [début] (balancier) ;
#   title  : nom affiché par le maître ; short : nom court du compteur ;
#   text   : LA consigne (une ou deux phrases, {action} = vraie touche ; la
#            bulle passe à la ligne toute seule) ;
#   hints  : indices de plus en plus précis, un par échec ;
#   done_text : (option) phrase du maître une fois l'atelier réussi.
#
#  [TUTO 1.55] Changements demandés par l'équipe (21/11) :
#   - UNE seule réussite par atelier (`need` = 1 partout) : on ne redemande
#     plus plusieurs fois le même geste ;
#   - `prompts` : les invites « Appuie sur… » qui figent le jeu AU MOMENT du
#     geste (1re tentative de l'atelier seulement), avec le bon bouton selon
#     l'appareil (ActionPrompt.gd). Chaque invite : action de l'InputMap,
#     `when` = le moment (reconnu par TutorialCoach._prompt_ready), `text` =
#     la phrase sous le bouton, `mode` (option) = "release" (relâcher) ou
#     "repress" (relâcher puis réappuyer), `freeze` (option, [1.55d]) = false
#     pour une invite qui ne fige PAS le jeu (se balancer dans la cheminée :
#     il faut voir le mouvement), `after` (option) = [TUTO 1.55b]
#     le rappel court que dit la bulle une fois le geste fait. Les invites
#     passent dans l'ordre ;
#   - deux ateliers FALAISE avant la course finale (`cliff` : hauteur du
#     mur, et nombre de prises 1 ou 2), voir _add_cliff().
#  [TUTO 1.56b] Retour de l'équipe (vidéo) : « pas assez de place pour faire
#  ce qui est demandé, surtout pour les figures : le saut fait partir très
#  loin ». Un vol de tremplin lancé fait 2000 à 3500 px : les ateliers à
#  tremplins sont allongés (5600 px entre deux tremplins, ~5000 px après le
#  dernier), et l'atelier ne recommence plus pendant un vol (TutorialCoach).
#  Moments (`when`) disponibles : ground, ground_descent, lip (bord d'un
#  tremplin de l'atelier), takeoff (juste après le décollage), land_soon
#  (juste avant de toucher le sol), land_crash (un peu plus tôt : le temps
#  de tourner jusque sur le dos), under_roof, hooked, aim:<prise> (la prise
#  est dans l'axe du grappin, 45° vers l'avant), swing_release, over:<n>
#  (accroché, au-dessus du n-ième mur de la falaise).
#
#  [TUTO 2.5] REFONTE (retour de l'équipe 08/12 : « le tuto sur mobile est très
#  dur à comprendre, des pavés de texte restent quand on veut faire l'action ») :
#   - plus AUCUN paragraphe : `text` d'un atelier n'est plus affiché (gardé
#     comme petit résumé), `text` d'une invite = LE verbe de 1 à 3 mots montré
#     près de Pinpouin au ralenti (« Saute ! », « Bec en l'air »…) ;
#   - `success` : le nom de la technique qui « éclate » à la réussite
#     (« TAIL ! », « COMBO ×2 ! »…) ;
#   - `hints` : petits mots (1 à 3) montrés sous « Encore ! » après un échec ;
#   - dans une invite : `hold` = « garder » (anneau qui se remplit), `step` =
#     pastille ① ② ③ (enchaînements du grappin), `after` = petit mot qui reste
#     un instant après le geste (« Lâche en montée ») ;
#   - `intro` (option) : grand mot à la place de « À toi ! » (« Deux fois ! ») ;
#   - « Sur les pattes » devient DEUX ateliers : TAIL (retomber sur les pattes)
#     et MANUAL (tenir l'équilibre en arrière par petits coups) ; le NOSE
#     MANUAL sort du tuto (il reste dans le jeu). 13 ateliers en tout.
#  Nouveaux moments : on_feet (debout sur les pattes après une TAIL, au sol) ;
#  in_trick (pendant la figure : au COMBO, la vrille se lance PENDANT la
#  figure ; après la figure, il ne restait pas assez de temps en l'air pour un
#  tour complet, vu au bot). Le COMBO commence aussi par « Pompe ! » (élan).
#  ATTENTION : la piste change (TAIL et MANUAL à la place de PATTES) : les
#  démos du fantôme (demos.json) ont été réenregistrées pour cette piste.
#  [TUTO 2.10] Choix de l'équipe (12/12) : plus de retour en arrière après un
#  échec, le tuto pose devant Pinpouin une COPIE de l'atelier raté (voir
#  « Piste au fur et à mesure » plus bas). Les ateliers TAIL, MANUAL, BEAK et
#  FIGURES n'ont plus qu'UN tremplin (le 2e servait de 2e chance : la copie
#  la remplace) : 12000 -> 6500 px, comme CHUTE et COMBO.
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
#   « "text": "Pompe !" »
#     → « "text": "Pump !" »
#   « "after": "Lâche en montée" »
#     → « "after": "Relâche en montée" »
#   « "hints": ["Dans la pente !", "Lâche en montée"] »
#     → « "hints": ["Pump dans la pente", "Relâche en montée"] »
#   « "text": "Pompe en descente", "success": "Vitesse !" »
#     → « "text": "Pump dans la descente.", "success": "Ça file !" »
#   « "text": "Saute", "success": "Propre !" »
#     → « "text": "Saute.", "success": "Propre." »
#   « "hints": ["Prends ton envol !"] »
#     → « "hints": ["Saute avant le bord"] »
#   « "text": "Retombe sur les pattes" »
#     → « "text": "Pose-toi sur les pattes." »
#   « "hints": ["Garde jusqu'au sol", "Puis lâche"] »
#     → « "hints": ["Tiens jusqu'au sol", "Puis relâche"] »
#   « "text": "Tiens bon", "success": "BACK FOOT !" »
#     → « "text": "Tiens l'équilibre.", "success": "BACK FOOT !" »
#   « "after": "Petits coups" »
#     → « "after": "Par petites touches" »
#   « "hints": ["Petits coups", "Pas trop !"] »
#     → « "hints": ["Par petites touches", "Un peu moins fort"] »
#   « "text": "Retombe sur le bec" »
#     → « "text": "Pose-toi sur le bec." »
#   « "hints": ["Garde jusqu'au sol", "Pas trop !"] »
#     → « "hints": ["Tiens jusqu'au sol", "Penche un peu moins"] »
#   « "text": "Trop loin",  »
#     → « "text": "Tourne trop. Pour voir.",  »
#   « "text": "Figure", "success": "+100" »
#     → « "text": "Fais une figure.", "success": "+100" »
#   « "hints": ["Dès le décollage", "Une seule"] »
#     → « "hints": ["Dès le décollage", "Une seule figure"] »
#   « "text": "Figure puis vrille" »
#     → « "text": "Une figure, puis une vrille." »
#   « "hints": ["Plus d'élan", "Vrille tout de suite", "Un tour complet"] »
#     → « "hints": ["Prends plus d'élan", "Vrille tout de suite", "Fais un tour complet"] »
#   « "text": "Accroche, tire", "success": "Ninja !" »
#     → « "text": "Accroche le plafond, puis tire.", "success": "Ninja !" »
#   « "hints": ["Reste appuyé pour rester accroché", "Vise le plafond"] »
#     → « "hints": ["Garde la touche enfoncée", "Vise le plafond"] »
#   « "text": "Accroche, lâche", "success": "Envolé !" »
#     → « "text": "Accroche, balance-toi, lâche.", "success": "Envolé !" »
#   « "text": "Tiens ▶" »
#     → « "text": "Avance ▶" »
#   « "text": "Pompe en bas", "sub": "Pompe en bas = plus d'élan" »
#     → « "text": "Pump en bas", "sub": "Pump en bas : plus d'élan" »
#   « "hints": ["Plus d'élan", "Lâche en montant"] »
#     → « "hints": ["Prends plus d'élan", "Lâche en montant"] »
#   « "text": "Accroche, tire, lâche" »
#     → « "text": "Accroche, tire, lâche." »
#   « "hints": ["Tire !", "Lâche en haut"] »
#     → « "hints": ["Tire plus fort", "Lâche une fois en haut"] »
#   « "text": "Deux fois" »
#     → « "text": "Même chose, deux fois." »
#   « "text": "Aucun sommet n'est hors de portée : grimpe !" »
#     → « "text": "Grimpe. Rien n'est hors de portée." »
#   « "hints": ["Relance !", "Tire !"] »
#     → « "hints": ["Relance à chaque mur", "Tire une fois en haut"] »
#   « "text": "Pompe pour passer la bosse" »
#     → « "text": "Pump pour passer la bosse." »
#   « "hints": ["Pompe avant la bosse", "Plus d'élan"] »
#     → « "hints": ["Pump avant la bosse", "Prends plus d'élan"] »
#   « "text": "Saute par-dessus le trou" »
#     → « "text": "Saute le trou." »
#   « "text": "Pompe dans les descentes", "success": "Vitesse !" »
#     → « "text": "Pump dans les descentes.", "success": "Ça file !" »
#   « "text": "Saute par-dessus les crevasses", "success": "Propre !" »
#     → « "text": "Saute les crevasses.", "success": "Propre." »
#   « "hints": ["Saute avant le bord", "Prends ton envol !"] »
#     → « "hints": ["Saute avant le bord", "Garde ta vitesse"] »
#   « "text": "Monte, accroche, tire" »
#     → « "text": "Monte, accroche, tire." »
#   « "hints": ["Pompe dans la descente", "Accroche quand tu ralentis"] »
#     → « "hints": ["Pump dans la descente", "Accroche quand tu ralentis"] »
#   « "text": "Pompe en bas pour monter" »
#     → « "text": "Pump en bas pour monter." »
#   « "hints": ["Pompe en bas !", "Lâche au-dessus du replat"] »
#     → « "hints": ["Pump en bas", "Lâche au-dessus du replat"] »
#   « "text": "Plonge, accroche, lâche" »
#     → « "text": "Plonge, accroche, lâche." »
#   « pump « Lâche ! » (×3, PUMP) »
#     → « « Relâche ! » »
var workshop_specs = [
	{"key": "pump", "len": 6500, "need": 1, "title": "PUMP", "short": "PUMP",
		"text": "Pump dans la descente.", "success": "Ça file !",
		"prompts": [{"action": "pump", "when": "ground_descent", "text": "Pump !", "hold": true, "after": "Relâche en montée"}],
		"hints": ["Pump dans la pente", "Relâche en montée"]},
	{"key": "jump", "len": 7000, "need": 1, "title": "SAUT", "short": "SAUT",
		"text": "Saute.", "success": "Propre.",
		"prompts": [{"action": "jump", "when": "ground", "text": "Saute !"}],
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°12 (version de l'équipe)
		#   avant : « "hints": ["Au sol !"] »
		"hints": ["Saute avant le bord"]},
	# [TUTO 2.5] TAIL : retomber sur les pattes, bec relevé (petit tour arrière)
	{"key": "tail", "len": 6500, "need": 1, "ramps": [800], "title": "FEET RIDE", "short": "FEET RIDE",
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°15, le but ; « Bec en l'air » reste l'invite au ralenti
		#   avant : « "text": "Bec en l'air", "success": "FEET RIDE !" »
		"text": "Pose-toi sur les pattes.", "success": "FEET RIDE !",
		"prompts": [{"action": "jump", "when": "lip", "text": "Saute !"},
			{"action": "rotate_trigo", "when": "land_soon", "text": "Bec en l'air", "hold": true}],
		"hints": ["Tiens jusqu'au sol", "Puis relâche"]},
	# [TUTO 2.5] MANUAL : après une TAIL, tenir l'équilibre en arrière par petits coups
	{"key": "manual", "len": 6500, "need": 1, "ramps": [800], "title": "BACK FOOT", "short": "BACK FOOT",
		"text": "Tiens l'équilibre.", "success": "BACK FOOT !",
		"prompts": [{"action": "jump", "when": "lip", "text": "Saute !"},
			{"action": "rotate_trigo", "when": "land_soon", "text": "Bec en l'air", "hold": true},
			{"action": "rotate_trigo", "when": "on_feet", "text": "Tiens bon", "after": "Par petites touches"}],
		"hints": ["Par petites touches", "Un peu moins fort"]},
	{"key": "nose", "len": 6500, "need": 1, "ramps": [800], "title": "BEAK", "short": "BEAK",
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°16
		#   avant : « "text": "Bec en avant", "success": "BEAK !" »
		"text": "Pose-toi sur le bec.", "success": "BEAK !",
		"prompts": [{"action": "jump", "when": "lip", "text": "Saute !"},
			{"action": "rotate_horaire", "when": "land_soon", "text": "Bec en avant", "hold": true}],
		"hints": ["Tiens jusqu'au sol", "Penche un peu moins"]},
	{"key": "crash", "len": 6500, "need": 1, "ramps": [800], "title": "LA CHUTE", "short": "CHUTE",
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°11 (version de l'équipe, raccourcie)
		#   avant : « "success": "Aïe ! Compris ?" »
		"text": "Tourne trop. Pour voir.", "success": "La gravité gagne toujours.",
		"prompts": [{"action": "jump", "when": "lip", "text": "Saute !"},
			{"action": "rotate_trigo", "when": "land_crash", "text": "Trop loin…", "hold": true}],
		"hints": ["Tourne plus longtemps"]},
	{"key": "figure", "len": 6500, "need": 1, "ramps": [800], "title": "FIGURES", "short": "FIGURE",
		"text": "Fais une figure.", "success": "+100",
		"prompts": [{"action": "jump", "when": "lip", "text": "Saute !"},
			{"action": "trix", "when": "takeoff", "text": "Figure !"}],
		"hints": ["Dès le décollage", "Une seule figure"]},
	{"key": "combo", "len": 6500, "need": 1, "ramps": [800], "title": "COMBO", "short": "COMBO",
		"text": "Une figure, puis une vrille.", "success": "COMBO ×2 !",
		"prompts": [{"action": "pump", "when": "ground_descent", "text": "Pump !", "hold": true},
			{"action": "jump", "when": "lip", "text": "Saute !"},
			{"action": "trix", "when": "takeoff", "text": "Figure…"},
			{"action": "rotate_horaire", "when": "in_trick", "text": "…vrille !", "hold": true}],
		"hints": ["Prends plus d'élan", "Vrille tout de suite", "Fais un tour complet"]},
	# [CEINTURE 2.26] retour de l'équipe (vidéo du 19/12) : « on se cogne
	# facilement » au plafond (450 px au-dessus de la piste : une bosse suffisait
	# à y coller Pinpouin). Plafond monté à 800 px (3e valeur de "roof") et
	# TREMPLIN calculé juste avant ("ramps" + "ramp_h" : 110 px, bord à 28°) :
	# lancé entre 1000 et 1800 px/s, le sommet du saut est 180 à 520 px SOUS le
	# plafond (à portée du grappin, 1200 px, sans s'y cogner). « Accroche » au
	# ralenti au sommet du saut (moment roof_apex, TutorialCoach). Avant :
	#   "roof": [400, 5000], invite "under_roof" (au sol, sous le plafond)
	{"key": "hook", "len": 6000, "need": 1, "roof": [1000, 5000, 800], "ramps": [250], "ramp_h": 110.0,
		"title": "GRAPPIN", "short": "GRAPPIN",
		"text": "Accroche le plafond, puis tire.", "success": "Ninja !",
		"prompts": [{"action": "hook", "when": "roof_apex", "text": "Accroche", "hold": true, "step": 1, "slow": true},
			{"action": "pull", "when": "hooked", "text": "Tire", "step": 2}],
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°13 (version de l'équipe)
		#   avant : « "hints": ["Garde-le !", "Vise le plafond"] »
		"hints": ["Garde la touche enfoncée", "Vise le plafond"]},
	{"key": "swing", "len": 5200, "need": 1, "hole": 1600, "title": "BALANCIER", "short": "BALANCIER",
		"text": "Accroche, balance-toi, lâche.", "success": "Envolé !",
		"prompts": [{"action": "pump", "when": "ground_descent", "text": "Pump !", "hold": true},
			{"action": "hook", "when": "aim:swing", "text": "Accroche", "hold": true, "step": 1},
			# [CEINTURE 2.26] plan « 7-plafond-balancier-calibrage » validé (19/12) :
			# le balancier expliqué au ralenti (gel quand on est accroché, comme les
			# autres invites du grappin) : ▶ dans la descente, PUMP au bas de l'arc
			# (avec un sous-titre qui dit à quoi ça sert), puis « Lâche ! » à
			# l'entrée de la zone rose du coup de fouet. Le schéma en transparence
			# (SwingGuide.gd) est montré pendant tout cet atelier. "slow" : au
			# ralenti (gel, accroché) même en aide « texte seul » de la ceinture.
			{"action": "move_right", "when": "swing_down", "text": "Avance ▶", "hold": true, "step": 2, "slow": true},
			{"action": "pump", "when": "swing_bottom", "text": "Pump en bas", "sub": "Pump en bas : plus d'élan", "hold": true, "step": 3, "slow": true},
			{"action": "hook", "when": "swing_release", "text": "Lâche !", "mode": "release", "step": 4, "slow": true}],
		"hints": ["Prends plus d'élan", "Lâche en montant"]},
	# [TUTO 1.55] FALAISE : un mur vertical de 500 px, une prise au-dessus du
	# bord. On s'accroche, on tire ({pull}) pour se hisser, on lâche au-dessus.
	{"key": "cliff", "len": 6500, "need": 1, "cliff": {"at": 2600, "steps": [500]}, "title": "FALAISE", "short": "FALAISE",
		"text": "Accroche, tire, lâche.", "success": "Au sommet !",
		"prompts": [{"action": "hook", "when": "aim:hold1", "text": "Accroche", "hold": true, "step": 1},
			{"action": "pull", "when": "hooked", "text": "Tire", "step": 2},
			{"action": "hook", "when": "over:1", "text": "Lâche !", "mode": "release", "step": 3}],
		"hints": ["Tire plus fort", "Lâche une fois en haut"]},
	# [TUTO 1.55] GRANDE FALAISE : deux murs de 500 px en escalier, avec un
	# palier entre les deux : on refait le geste deux fois de suite.
	{"key": "cliff2", "len": 8800, "need": 1, "cliff": {"at": 2800, "steps": [500, 500], "ledge": 1000}, "title": "GRANDE FALAISE", "short": "SOMMET",
		"text": "Même chose, deux fois.", "success": "Au sommet !", "intro": "Deux fois !",
		"prompts": [{"action": "hook", "when": "aim:hold1", "text": "Accroche", "hold": true, "step": 1},
			{"action": "pull", "when": "hooked", "text": "Tire", "step": 2},
			{"action": "hook", "when": "over:1", "text": "Lâche !", "mode": "release", "step": 3},
			{"action": "hook", "when": "aim:hold2", "text": "Accroche", "hold": true, "step": 1},
			{"action": "pull", "when": "hooked", "text": "Tire", "step": 2},
			{"action": "hook", "when": "over:2", "text": "Lâche !", "mode": "release", "step": 3}],
		"hints": ["Tire plus fort", "Lâche une fois en haut"]},
	# [TUTO 1.55d] CHEMINÉE (dernier atelier, demande de l'équipe) : un couloir
	# vertical entre un rocher (à gauche, on passe dessous) et un grand massif
	# (à droite). On grimpe en zigzag : prise de droite, de gauche, de droite,
	# de gauche, puis la prise au bord du sommet de droite (5 prises, choix de
	# l'équipe), on se pose sur le replat et on redescend vers la course.
	# [TUTO 2.5] se balancer : le joystick / la flèche est dessiné (pas de mot « ← »).
	{"key": "chimney", "len": 11500, "need": 1, "chimney": {"at": 2600, "width": 600, "tunnel": 340}, "title": "CHEMINÉE", "short": "CHEMINÉE",
		# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°14 (version de l'équipe)
		#   avant : « "text": "Zigzag" »
		"text": "Grimpe. Rien n'est hors de portée.", "success": "Tout en haut !",
		"prompts": [{"action": "hook", "when": "aim:c1", "text": "Accroche", "hold": true},
			{"action": "pull", "when": "hooked", "text": "Tire"},
			{"action": "move_left", "when": "turn:c2", "text": "Balance", "freeze": false},
			{"action": "hook", "when": "aim_swing:c2", "text": "Relance", "mode": "repress"},
			{"action": "move_right", "when": "turn:c3", "text": "Balance", "freeze": false},
			{"action": "hook", "when": "aim_swing:c3", "text": "Relance", "mode": "repress"},
			{"action": "move_left", "when": "turn:c4", "text": "Balance", "freeze": false},
			{"action": "hook", "when": "aim_swing:c4", "text": "Relance", "mode": "repress"},
			{"action": "move_right", "when": "turn:c5", "text": "Balance", "freeze": false},
			{"action": "hook", "when": "aim_swing:c5", "text": "Relance", "mode": "repress"},
			{"action": "pull", "when": "hooked", "text": "Tire"},
			{"action": "hook", "when": "over:1", "text": "Lâche !", "mode": "release"}],
		"hints": ["Relance à chaque mur", "Tire une fois en haut"]},
	# -------------------------------------------------------------------------
	# [DOJO 2.21] Nouveaux ateliers de l'ENTRÉE du dojo (le tuto court, plan
	# validé par l'équipe le 18/12 : « Glisser · PUMP · Saut »). Ajoutés EN
	# FIN de liste pour ne pas décaler le relief des ateliers d'origine
	# (_orig_x0 parcourt cette liste dans l'ordre).
	# BOSSE : une bosse sur la piste, trop haute pour passer sans pomper avant.
	# Réussi = passé le sommet et redescendu de l'autre côté.
	{"key": "bump", "len": 8000, "need": 1, "bump": {"at": 2000, "h": 320.0, "w": 2000.0}, "title": "LA BOSSE", "short": "BOSSE",
		"text": "Pump pour passer la bosse.", "success": "Passé !",
		"prompts": [{"action": "pump", "when": "before_bump", "text": "Pump !", "hold": true}],
		"hints": ["Pump avant la bosse", "Prends plus d'élan"]},
	# PETIT TROU : un trou court (avec un filet = toboggan de secours dessous),
	# à franchir d'un saut. Réussi = posé de l'autre côté.
	{"key": "gap", "len": 5600, "need": 1, "gap": {"at": 2400, "len": 420.0}, "title": "LE PETIT TROU", "short": "TROU",
		"text": "Saute le trou.", "success": "Hop !",
		"prompts": [{"action": "jump", "when": "before_gap", "text": "Saute !"}],
		"hints": ["Saute avant le bord", "Garde ta vitesse"]},
	# -------------------------------------------------------------------------
	# [DOJO 2.23] NOUVEAU TUTO (plan « 5-nouveau-tuto » validé par l'équipe le
	# 19/12 : « plus fun, moins monotone »). Deux ateliers seulement, chacun
	# avec PLUSIEURS situations du même geste :
	# PUMP (« hills ») : un peu de plat, une bonne descente, puis 3 bosses.
	#   La 1re bosse est un peu moins haute (retour de l'équipe : « si le
	#   joueur pompe un peu, il doit quand même passer avec l'élan ») ; toutes
	#   se passent même sans pomper (mesuré au bot). Aide : « Pompe ! » + la
	#   touche dans la descente ; à la 1re montée « Lâche ! » et à la 1re
	#   descente de bosse « Pompe ! » AU RALENTI ; ensuite le texte seul.
	#   Réussi = avoir pompé dans 2 descentes (sur 4), compté au bout.
	#   Réglages : lead (plat), descent [longueur, dénivelé], bumps
	#   [[hauteur, demi-largeur]…], flat (entre deux bosses), tail (fin).
	{"key": "hills", "len": 0, "need": 2, "finish_at_end": true, "title": "PUMP", "short": "PUMP",
		# Mesuré au bot : Pinpouin arrive à ~1 400 px/s ; avec une descente de
		# 2 600 px et des bosses de 1 300 px de large, il s'envolait au sommet
		# (la piste tournait plus vite que sa trajectoire) et ne touchait plus
		# les descentes : impossible d'y pomper. Descente et bosses allongées
		# pour qu'il reste collé à la neige (courbure < g / v²).
		"hills": {"lead": 700.0, "descent": [4200.0, 1100.0], "bumps": [[220.0, 1900.0], [330.0, 2100.0], [280.0, 2000.0]],
			"flat": 300.0, "tail": 700.0},
		"text": "Pump dans les descentes.", "success": "Ça file !",
		"prompts": [{"action": "pump", "when": "zone:downs:0", "text": "Pump !", "hold": true},
			{"action": "pump", "when": "zone:ups:0", "text": "Relâche !", "mode": "release", "slow": true},
			{"action": "pump", "when": "zone:downs:1", "text": "Pump !", "hold": true, "slow": true},
			{"action": "pump", "when": "zone:ups:1", "text": "Relâche !", "mode": "release", "nokey": true},
			{"action": "pump", "when": "zone:downs:2", "text": "Pump !", "hold": true, "nokey": true},
			{"action": "pump", "when": "zone:ups:2", "text": "Relâche !", "mode": "release", "nokey": true},
			{"action": "pump", "when": "zone:downs:3", "text": "Pump !", "hold": true, "nokey": true}],
		"hints": ["Pump dans la pente", "Relâche en montée"]},
	# SAUT (« crevasses ») : 3 crevasses de plus en plus larges (l'autre bord
	# un peu plus haut : sans sauter, on tape le bord). Tombé = un toboggan le
	# ramène sur la piste juste après. Réussi = 2 crevasses sur 3 passées,
	# compté au bout. Le grand saut (tremplin à boost) est au début de la
	# course finale : on l'a dans tous les cas, même après « Passer ».
	{"key": "crevasses", "len": 0, "need": 2, "finish_at_end": true, "title": "SAUT", "short": "SAUT",
		# [TUTO 2.32] « mets les trous plus espacés, c'est un peu dur pour des
		# nouveaux joueurs de sauter aussi vite » (équipe, 19/12) : entre deux
		# crevasses, 2 400 px au lieu de 1 300 (~1,5 s de glisse en plus pour
		# se poser, se replacer et voir arriver le trou suivant).
		#   avant : « "between": 1300.0 »
		"crevasses": {"lead": 1500.0, "gaps": [320.0, 400.0, 480.0], "between": 2400.0},
		"text": "Saute les crevasses.", "success": "Propre.",
		"prompts": [{"action": "jump", "when": "gap:0", "text": "Saute !"},
			{"action": "jump", "when": "gap:1", "text": "Saute !", "nokey": true},
			{"action": "jump", "when": "gap:2", "text": "Saute !", "nokey": true}],
		"hints": ["Saute avant le bord", "Garde ta vitesse"]},
	# -------------------------------------------------------------------------
	# [CEINTURE 2.27] Nouveaux ateliers de la ceinture blanche (plan
	# « 9-plan-vague-balancoire-ange » validé par l'équipe le 19/12). Ils
	# remplacent la FALAISE et la CHEMINÉE dans la ceinture (ces deux-là
	# restent plus haut dans la liste, rien n'est supprimé). Chacun est
	# construit par sa propre fonction (_build_wave, _build_giant,
	# _build_dive), avec des courbes calculées (_lay_points).
	# LA VAGUE (« wave ») : PUMP dans une descente, puis un quart de pipe géant
	# qui se raidit (0° → 85°, rayon r), un petit mur, la lèvre et un replat.
	# Un bloc au-dessus du replat : quand Pinpouin ne monte presque plus,
	# « Accroche », « Tire », « Lâche ! » au-dessus du replat. Réussi = posé
	# sur le replat. Retombé en bas : remis avant la descente, et le bloc
	# descend de block_down px (deux fois au plus).
	{"key": "wave", "len": 0, "need": 1, "title": "LA VAGUE", "short": "VAGUE",
		"wave": {"lead": 400.0, "descent": [1500.0, 211.0], "flat": 250.0, "r": 900.0, "deg": 85.0,
			# [VAGUE 2.28 bis] mur droit selon l'essai (wall_ease[ease]) : voir _build_wave
			"wall": 240.0, "wall_ease": [720.0, 480.0, 240.0],
			"top": 1400.0, "block_up": 300.0, "block_in": 200.0, "block_down": 150.0,
			"tail": [1500.0, 300.0]},
		"text": "Monte, accroche, tire.", "success": "Sur la crête !",
		"prompts": [{"action": "pump", "when": "wave_descent", "text": "Pump !", "hold": true},
			{"action": "hook", "when": "wave_apex", "text": "Accroche", "hold": true, "step": 1, "slow": true},
			{"action": "pull", "when": "hooked", "text": "Tire", "step": 2, "slow": true},
			{"action": "hook", "when": "wave_over", "text": "Lâche\u202f!", "mode": "release", "step": 3}],
		"hints": ["Pump dans la descente", "Accroche quand tu ralentis"]},
	# LA BALANÇOIRE GÉANTE (« giant ») : une petite montée qui ralentit, une
	# corniche, le vide, un bloc très haut. La paroi d'en face est TAILLÉE le
	# long de l'arc (demande de l'équipe : « comme je les fait au niveau de la
	# trajectoire du grappin mais plus doux, qu'on ne soit pas ralenti dans la
	# montée ») : en bas elle suit l'arc de la corde (marge `margin` px), plus
	# haut elle se redresse moins vite (rayon × r2_k, max_deg au plus), puis
	# une lèvre arrondie (lip_r) jusqu'au replat, exit_h px au-dessus du bas
	# de l'arc. « Pompe en bas » à chaque passage pour monter plus haut,
	# « Lâche ! » au-dessus du replat. Tombé : remis avant la corniche.
	{"key": "giant", "len": 0, "need": 1, "swing_key": "giant", "title": "LA BALANÇOIRE", "short": "BALANÇOIRE",
		"giant": {"lead": 300.0, "climb": [1400.0, -300.0], "edge_flat": 500.0, "up": 550.0, "dx": 600.0,
			"margin": 40.0, "from_deg": 25.0, "mid_deg": 50.0, "r2_k": 1.5, "max_deg": 70.0, "lip_r": 350.0,
			"exit_h": 600.0, "top": 900.0, "tail": [1500.0, 350.0]},
		"text": "Pump en bas pour monter.", "success": "Là-haut !",
		"prompts": [{"action": "hook", "when": "aim:giant", "text": "Accroche", "hold": true, "step": 1, "slow": true},
			{"action": "pump", "when": "swing_bottom", "text": "Pump en bas", "sub": "Pump en bas : plus d'élan", "hold": true, "step": 2, "slow": true},
			{"action": "hook", "when": "giant_over", "text": "Lâche\u202f!", "mode": "release", "step": 3, "slow": true}],
		"hints": ["Pump en bas", "Lâche au-dessus du replat"]},
	# LE SAUT DE L'ANGE (« dive ») : une descente pour prendre de la vitesse,
	# un grand vide (gap) avec une arche de roche au milieu et le bloc pendu
	# dessous (block : [dx, dy] depuis le bord), le bord d'arrivée `drop` px
	# plus bas. On plonge, « Accroche », la chute devient un balancier,
	# « Lâche ! » dans la zone rose (coup de fouet). Tombé : remis avant le bord.
	{"key": "dive", "len": 0, "need": 1, "swing_key": "dive", "title": "SAUT DE L'ANGE", "short": "ANGE",
		# Mesures recalculées (simulation, puis bot) : avec le vide de 2 000 px
		# du plan, il fallait arriver à ~1 300 px/s ET s'accrocher tôt ; vu au
		# bot (~800 px/s, corde ~400 px), le bord d'arrivée était hors de
		# portée. Vide de 1 300 px, bord 150 px plus bas, bloc 650 px après le
		# bord et 250 px au-dessus : de 700 à 1 600 px/s, lâché entre 25° et
		# 50° (zone rose) on se pose de l'autre côté ; sans grappin, on tombe
		# (au plus ~980 px de vol à 1 600 px/s).
		"dive": {"lead": 300.0, "descent": [1600.0, 260.0], "edge_flat": 400.0, "gap": 1300.0, "drop": 150.0,
			"block": [650.0, -250.0], "arch": [400.0, 900.0, 170.0, 130.0], "tail": [2600.0, 250.0]},
		"text": "Plonge, accroche, lâche.", "success": "Envolé\u202f!",
		"prompts": [{"action": "hook", "when": "aim:dive", "text": "Accroche", "hold": true, "step": 1, "slow": true},
			{"action": "hook", "when": "swing_release", "text": "Lâche\u202f!", "mode": "release", "step": 2, "slow": true}],
		"hints": ["Accroche en plongeant", "Lâche en montant"]},
]

## [DOJO 2.21] L'ENTRÉE du dojo (le tuto) n'utilise plus que ces ateliers,
## dans cet ordre : avancer (accueil), PUMP, la bosse, SAUT, le petit trou,
## puis la course finale. Les 11 autres ateliers restent dans la liste
## ci-dessus (rien n'est supprimé) : ils serviront aux niveaux des ceintures.
# [DOJO 2.21] « bump » (LA BOSSE) est codé mais PAS dans l'entrée : mesuré au
# bot, Pinpouin arrive sur la bosse à ~1 700 px/s même sans pomper (la piste
# du tuto descend), il faudrait une bosse de ~1 800 px pour qu'il cale ; et le
# PUMP ne marche plus en montée depuis la 2.15. Gardé pour un autre usage.
# [DOJO 2.23] nouveau tuto : PUMP (descente + 3 bosses) puis SAUT (3
# crevasses) ; avant (2.21-2.22) : ["pump", "jump", "gap"]
const ENTRY_KEYS := ["hills", "crevasses"]
## [DOJO 2.21] Ateliers posés par CE niveau : ENTRY_KEYS par défaut. Une
## ceinture du dojo pourra en donner une autre liste (clés de workshop_specs).
var workshop_keys: Array = ENTRY_KEYS


## [DOJO 2.21] Les lignes de workshop_specs utilisées par ce niveau, dans
## l'ordre de `workshop_keys`.
func active_specs() -> Array:
	var out := []
	for k in workshop_keys:
		for spec in workshop_specs:
			if spec.key == k:
				out.append(spec)
	return out

# Panneaux du décor : position x sur la piste + texte ({action} = touche réelle).
# [TUTO 1.41] ce ne sont plus des explications (le maître s'en charge) mais
# de simples panneaux d'entrée « ATELIER 3 · PATTES » / « COURSE FINALE »,
# remplis dans _ready() depuis les ateliers.
var signs = []

var _track  # le sol principal (pour connaître la hauteur de la piste)
# [TUTO 1.41] tous les morceaux de piste, dans l'ordre : [{x, sol}] (x = début de la surface)
var _segments: Array = []
# [TUTO 1.41] trous de la piste : [{x, len, rise}] (rise > 0 : l'autre bord est plus HAUT)
var gaps: Array = []
var _workshops: Array = []    # ateliers avec leurs positions (pour TutorialCoach)
var _final_x := 0.0           # ligne de départ de la course finale
var _swing_hole := Vector2.ZERO   # début / fin du trou du balancier (x)


# =============================================================================
#  [TUTO 2.10] PISTE AU FUR ET À MESURE (demande de l'équipe, 12/12)
# -----------------------------------------------------------------------------
#  Avant : toute la piste était construite d'un coup (ateliers bout à bout),
#  et un atelier raté renvoyait Pinpouin à son DÉBUT (téléportation), ou le
#  faisait réapparaître après une chute : « assez frustrant ».
#  Maintenant (choix validés) :
#   - la piste est posée MORCEAU PAR MORCEAU devant Pinpouin (comme le Sans
#     fin) : l'accueil, puis le 1er atelier ; l'atelier suivant est posé dès
#     que l'atelier en cours est réussi (TutorialCoach -> build_workshop) ;
#   - atelier raté : on pose devant lui un RACCORD (petite descente qui rend
#     l'élan) puis une COPIE du même atelier, un peu plus facile à chaque
#     essai (`ease` 0, 1, 2 : tremplin plus haut et plus de place pour
#     atterrir, plafond plus bas, trou du balancier plus court) ;
#   - balancier : un TOBOGGAN DE SECOURS sous le trou rattrape Pinpouin et
#     l'emmène vers la copie (plus de chute dans le vide) ;
#   - falaises et cheminée : bloqué au pied du mur = petite remise en place
#     juste avant la paroi (TutorialCoach), pas de copie.
#  Chaque morceau garde EXACTEMENT le relief qu'il avait sur l'ancienne piste
#  d'un seul tenant (sol.gd : noise_offset_x) : même graine, même endroit du
#  bruit. Deux morceaux qui se suivaient sur l'ancienne piste (accueil ->
#  PUMP -> SAUT…) sont recollés sans raccord : un parcours sans échec redonne
#  la piste d'avant (à part les 4 ateliers raccourcis, suivis d'un court
#  raccord). Les raccords sont des courbes de Hermite : même pente que le
#  morceau d'avant au départ, même pente que le morceau suivant à l'arrivée
#  (aucune cassure de pente, cf. bug vitesse -> 0).
#  En multijoueur (pas de coach), toute la piste est posée d'un coup, ateliers
#  à la suite, comme avant.
# =============================================================================
## [TUTO 2.10] Longueurs des ateliers sur l'ANCIENNE piste d'un seul tenant
## (avant la 2.10) : sert à retrouver l'endroit du relief de chaque atelier.
const ORIG_LENS := {"pump": 6500, "jump": 7000, "tail": 12000, "manual": 12000, "nose": 12000,
	"crash": 6500, "figure": 12000, "combo": 6500, "hook": 6000, "swing": 5200,
	"cliff": 6500, "cliff2": 8800, "chimney": 11500}
const LINK_LEN := 700.0          # [TUTO 2.10] raccord entre deux ateliers qui ne se suivaient pas
const RETRY_LINK_LEN := 1800.0   # [TUTO 2.10] raccord avant une copie (descente qui rend l'élan)
const LINK_SLOPE := 0.12         # [TUTO 2.10] pente moyenne d'un raccord (~7°, ça descend)
const EASE_RAMP_UP := 0.15       # [TUTO 2.10] tremplin +15 % de hauteur par essai facilité
const EASE_RAMP_ROOM := 500.0    # [TUTO 2.10] px de piste en plus pour atterrir, par essai facilité
const EASE_ROOF_DOWN := 60.0     # [TUTO 2.10] plafond du grappin 60 px plus bas, par essai facilité
const EASE_GAP_SHORT := 200.0    # [TUTO 2.10] trou du balancier 200 px plus court, par essai facilité
const EASE_GAP_RISE := 60.0      # [TUTO 2.10] … et son autre bord 60 px moins haut
const SLIDE_DROP := 450.0        # [TUTO 2.10] toboggan de secours : px sous le bord de départ du trou
const SLIDE_ANGLE_DEG := 14.0    # [TUTO 2.10] … pente du toboggan
const SLIDE_PAST := 500.0        # [TUTO 2.10] … il finit SLIDE_PAST px après le bout de l'atelier
const SLIDE_THICK := 120.0       # [TUTO 2.10] … épaisseur
# -----------------------------------------------------------------------------
#  [DOJO 2.22] COULOIR + AIGUILLAGE (vidéo de l'équipe du 18/12 : « le niveau
#  à la suite est généré quand Pinpouin arrive en bout de course » : on voyait
#  le BOUT de la piste, puis la suite apparaître d'un coup).
#  Maintenant, chaque atelier est posé AVEC un couloir de piste derrière lui
#  (TRANSIT_LEN px). La suite (atelier suivant si réussi, copie de l'atelier
#  si raté) est posée au bout du couloir, au plus tard quand ce bout va entrer
#  dans l'écran (TutorialCoach.VIEW_MARGIN) : le joueur ne voit jamais de bout.
#  PETIT TROU : réussi, Pinpouin finit l'autre bord puis saute une petite
#  marche vers le bas ; tombé, le toboggan l'emmène : les deux chemins se
#  rejoignent dans le même couloir (plus de copie posée sous la piste).
# -----------------------------------------------------------------------------
const TRANSIT_LEN := 2500.0      # [DOJO 2.22] longueur du couloir posé derrière chaque atelier
const GAP_AFTER := 1200.0        # [DOJO 2.22] PETIT TROU : longueur de l'autre bord (avant la marche)
const GAP_SLIDE_DROP := 330.0    # [DOJO 2.22] … toboggan : px sous le bord de départ du trou
const GAP_SLIDE_K := 0.12        # [DOJO 2.22] … pente du toboggan (~7°, il garde l'élan sans trop descendre)
const GAP_SLIDE_PAST := 300.0    # [DOJO 2.22] … il continue 300 px après la marche, puis le couloir
## [DOJO 2.22] PETIT TROU : l'autre bord est GAP_RISE px PLUS HAUT que le bord
## de départ. Mesuré au bot : avec le couloir (2 500 px de descente avant
## l'atelier), Pinpouin arrivait assez vite pour passer les 420 px à plat
## SANS sauter (le trou n'apprenait plus rien). Une marche de 70 px arrête
## celui qui ne saute pas (il tape le bord et part dans le toboggan) ; un
## saut (~150 px de haut) passe largement.
const GAP_RISE := 70.0
## [TUTO 2.10] Mettre à true AVANT de charger le niveau pour avoir toute la
## piste d'un coup même avec le coach (outils hors projet : copie des niveaux).
static var force_full := false

var lazy := false                ## [TUTO 2.10] piste posée au fur et à mesure (coach actif)
var instances: Array = []        ## [TUTO 2.10] tous les ateliers posés (copies comprises), dans l'ordre
var _tail := {}                  # [TUTO 2.10] bout de la piste posée : {x, y, slope, seed, off}
var _ramp_h := {}                # [TUTO 2.10] hauteur de chaque tremplin (clé = x du pied)
var _slides: Array = []          # [TUTO 2.10] toboggans de secours : [{x0, y0, x1, y1}]
var _final_built := false
var _gate = null                 # [TUTO 2.10] ligne d'arrivée (posée dès le départ, déplacée ensuite)


func _ready() -> void:
	# [TUTO 2.10] au fur et à mesure seulement si le coach va mener le tuto
	# (en multijoueur il se retire : course simple, toute la piste d'un coup)
	lazy = not NetSession.in_race and not force_full
	ramp_positions = []
	# [DOJO 2.23] niveau d'une ceinture : ses ateliers (sinon l'Entrée, le tuto)
	if NetSession.in_race:
		dojo_belt = ""
	if BELT_KEYS.has(dojo_belt):
		workshop_keys = BELT_KEYS[dojo_belt]
	# [CEINTURE 2.27] outil de test (bots hors projet) : dojo_belt = "test:clé,clé"
	# pose seulement ces ateliers (jamais utilisé par le jeu lui-même)
	elif dojo_belt.begins_with("test:"):
		workshop_keys = Array(dojo_belt.substr(5).split(","))
	# 1. L'accueil : le début de l'ancienne piste (graine principale, relief à 0)
	var intro = _add_sol(Vector2.ZERO, intro_length + UNIT_SIZE, bump_height, ground_thickness, world_seed, 0.0)
	_track = intro
	_segments.append({"x": 0.0, "sol": intro})
	_tail = {"x": float(intro_length), "y": surface_y(float(intro_length)), "slope": _slope_at(float(intro_length)),
		"seed": world_seed, "off": float(intro_length)}
	# 2. Mur invisible au départ (on ne peut pas tomber en reculant)
	_add_wall(Vector2(-40, surface_y(0) - 1500), Vector2(80, 3000))
	# 2 bis. [TUTO 2.10] La ligne d'arrivée existe DÈS LE DÉPART : au début de
	# la course, RaceManager regarde s'il y a une arrivée (sinon : niveau en
	# glisse libre, sans chrono ni arrivée). Posée très loin, hors de vue,
	# elle est déplacée au bout de la course finale quand celle-ci est posée.
	_gate = finish_gate_res.instantiate()
	_gate.position = Vector2(1.0e7, 0.0)
	add_child(_gate)
	# 3. Point de départ du joueur (LevelRandom.gd l'ajoute après ce _ready)
	get_parent()._set_spawn_position(Vector2(250, surface_y(250) - 80))
	# 4. Sans coach : toute la piste, ateliers à la suite (numérotés comme avant)
	if not lazy:
		var n := 0
		for spec in active_specs():   # [DOJO 2.21] (avant : workshop_specs, 13 ateliers)
			n += 1
			_workshops.append(build_workshop(spec, 0, "ATELIER %d · %s" % [n, spec.title]))
		build_final()
	# 5. [TUTO 1.41] le maître ninja et ses ateliers ([TUTO 2.10] il demande
	# lui-même les ateliers à poser : build_workshop / build_final)
	var coach = load("res://src/levels/tutorial/TutorialCoach.gd").new()
	# [DOJO 2.21] le coach reçoit seulement les ateliers de ce niveau (active_specs)
	coach.setup(self, _workshops if not lazy else active_specs().duplicate(true), _final_x if not lazy else INF)
	add_child(coach)


## [TUTO 2.10] Endroit de l'ANCIENNE piste où commençait l'atelier `key` (x).
func _orig_x0(key: String) -> float:
	var x := float(intro_length)
	for spec in workshop_specs:
		if spec.key == key:
			return x
		x += float(ORIG_LENS.get(spec.key, spec.len))
	return x   # après le dernier atelier : début de la course finale (moins 800 px)


## [TUTO 2.10] Début (x, ancienne piste) du 2e morceau de l'ancienne piste
## (après le grand trou du balancier) : il avait sa propre graine (« _1 »).
func _orig_seg1() -> float:
	var hole := 1600.0
	for spec in workshop_specs:
		if spec.key == "swing":
			hole = float(spec.hole)
	return _orig_x0("swing") + hole + float(swing_gap_length)


## [TUTO 2.10] Relief de l'ancienne piste à l'endroit X : [graine, décalage].
func _noise_src(orig_x: float) -> Array:
	var s1 := _orig_seg1()
	if orig_x >= s1:
		return [world_seed + "_1", orig_x - s1]
	return [world_seed, orig_x]


## [TUTO 2.10] Pente (dy/dx) de la piste posée en x.
func _slope_at(x: float) -> float:
	return (surface_y(x) - surface_y(x - 8.0)) / 8.0


## [TUTO 2.10] Pose un morceau de piste (un sol) qui commence au bout de la
## piste posée (_tail), avec le relief [graine, décalage] `src`, sur
## `width` px. Recollé directement si c'est la suite exacte du morceau
## d'avant sur l'ancienne piste, sinon après un raccord de `link` px.
## Renvoie le sol ; _tail passe au bout de ce sol.
func _lay(src: Array, width: float, link: float, warn := false):
	var contiguous: bool = String(src[0]) == String(_tail.seed) and absf(float(src[1]) - float(_tail.off)) < 1.0
	var x0: float = _tail.x if contiguous else _tail.x + link
	var sol = _add_sol(Vector2(x0, 0), int(width) + UNIT_SIZE, bump_height, ground_thickness, src[0], float(src[1]), warn)
	var y0: float = _tail.y if contiguous else _tail.y + link * LINK_SLOPE
	# on monte / descend le morceau pour que sa surface commence pile en y0
	sol.position.y = y0 - sol.map_height * sol._noise(0.0)
	if not contiguous:
		var lx := 8.0
		var s0: float = (sol.map_height * (sol._noise(lx) - sol._noise(0.0)) + sol.coeff_pente * lx) / lx
		_add_link(_tail.x, _tail.y, float(_tail.slope), x0, y0, s0, float(_tail.get("thick", ground_thickness)))
	_segments.append({"x": x0, "sol": sol})
	var x1: float = x0 + width
	_tail = {"x": x1, "y": surface_y(x1), "slope": _slope_at(x1), "seed": src[0], "off": float(src[1]) + width}
	return sol


## [TUTO 2.10] Raccord : courbe de Hermite de (xa, ya) à (xb, yb), pente `sa`
## au départ et `sb` à l'arrivée (dy/dx). Même rendu et même épaisseur que la
## piste (corps bleu glace + bordure de glace, IceStyle met la neige), collision
## en segments lissée. Enregistré dans _segments (surface_y le lit).
func _add_link(xa: float, ya: float, sa: float, xb: float, yb: float, sb: float, thick_a := -1.0) -> void:
	# [TUTO 2.10] épaisseur au départ (bout du toboggan, plus fin que la piste) :
	# elle grandit doucement jusqu'à celle de la piste (pas de marche dessous)
	var ta: float = float(ground_thickness) if thick_a <= 0.0 else thick_a
	var seg := {"x": xa, "link": true, "xa": xa, "ya": ya, "xb": xb, "yb": yb, "ma": sa * (xb - xa), "mb": sb * (xb - xa)}
	_segments.append(seg)
	var top := PackedVector2Array()
	var steps := maxi(8, int((xb - xa) / 32.0))
	for i in steps + 1:
		var x := lerpf(xa, xb, float(i) / steps)
		top.append(Vector2(x, _link_y(seg, x)))
	var poly := PackedVector2Array(top)
	for i in range(top.size() - 1, -1, -1):
		var k := smoothstep(0.0, 1.0, float(i) / float(top.size() - 1))
		poly.append(top[i] + Vector2(0, lerpf(ta, float(ground_thickness), k)))
	_add_solid(poly, top, 0)


## [TUTO 2.10] Hauteur d'un raccord en x (Hermite cubique).
func _link_y(seg: Dictionary, x: float) -> float:
	var t: float = clampf((x - seg.xa) / (seg.xb - seg.xa), 0.0, 1.0)
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * seg.ya + (t3 - 2.0 * t2 + t) * seg.ma \
		+ (-2.0 * t3 + 3.0 * t2) * seg.yb + (t3 - t2) * seg.mb


## [TUTO 2.10] Corps de glace (collision + remplissage + bordure sur `top`),
## comme les tremplins. Aucun nouvel asset.
func _add_solid(poly: PackedVector2Array, top: PackedVector2Array, z: int) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 2
	body.z_index = z
	var col := CollisionPolygon2D.new()
	col.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	col.polygon = SmoothCurve.smooth_closed(poly)
	body.add_child(col)
	var fill := Polygon2D.new()
	fill.color = Color(0.694118, 0.862745, 0.956863, 1)   # même bleu que sol.tscn
	fill.polygon = poly
	body.add_child(fill)
	_add_edge(body, top)
	add_child(body)


## [TUTO 2.10] Pose un atelier (`spec` : une ligne de workshop_specs, ou un
## atelier déjà posé à refaire) au bout de la piste. `ease` : 0 = l'atelier
## normal, 1 et 2 = copies facilitées. `label` : texte du panneau d'entrée.
## `retry` : copie d'un atelier raté (raccord plus long, qui rend l'élan).
## `from` (option) : point de départ {x, y, slope} au lieu du bout de la piste
## (balancier raté : le bout du toboggan de secours).
## Renvoie le dictionnaire de l'atelier posé (positions comprises) : c'est lui
## que TutorialCoach suit (x0, x1, prises, falaise…).
func build_workshop(spec: Dictionary, ease: int, label: String, retry := false, from = null) -> Dictionary:
	var w: Dictionary = {}
	for k in spec:   # copie de la ligne d'origine (sans les positions d'un atelier déjà posé)
		if k in ["key", "len", "need", "ramps", "ramp_h", "roof", "hole", "cliff", "chimney", "title", "short", "bump", "gap",   # [DOJO 2.21] bump, gap
				"hills", "crevasses", "finish_at_end",   # [DOJO 2.23]
				"wave", "giant", "dive", "swing_key",    # [CEINTURE 2.27]
				"text", "success", "prompts", "hints", "intro", "done_text"]:
			w[k] = spec[k].duplicate(true) if spec[k] is Array or spec[k] is Dictionary else spec[k]
	w.ease = ease
	w.targets = {}
	if from != null:
		# départ ailleurs (toboggan) : le raccord partira de là
		_tail = {"x": float(from.x), "y": float(from.y), "slope": float(from.slope), "seed": "", "off": 0.0,
			"thick": float(from.get("thick", ground_thickness))}
	var link: float = RETRY_LINK_LEN if retry else LINK_LEN
	var ox0 := _orig_x0(w.key)
	var length: float = float(w.len)
	if w.has("ramps"):
		length += EASE_RAMP_ROOM * ease   # plus de place pour atterrir
	if w.has("gap"):
		# [DOJO 2.21] PETIT TROU : morceau d'avant, trou court (même hauteur des
		# deux côtés, pas de prise), autre bord, toboggan de secours dessous.
		# Copie facilitée (essai 2, 3) : trou 40 px plus court par essai (au
		# bot, à 260 px Pinpouin passait sans sauter : 340 px au plus court).
		var g_before: float = float(w.gap.at)
		var g_len: float = maxf(340.0, float(w.gap.len) - 40.0 * ease)
		_lay(_noise_src(ox0), g_before, link, true)   # (panneau « ! » avant le trou)
		w.x0 = _tail.x - g_before
		var gx0: float = _tail.x
		var g_edge_y: float = _tail.y
		var gx1: float = gx0 + g_len
		# [DOJO 2.22] autre bord plus court (GAP_AFTER) : au bout, une petite
		# marche vers le bas rejoint le couloir commun ; avant :
		# « maxf(1200.0, float(w.len) - g_before - g_len) » (2 780 px)
		var g_after: float = GAP_AFTER if lazy else maxf(1200.0, float(w.len) - g_before - g_len)
		# l'autre bord : un morceau de piste (même graine que l'ancienne piste à
		# cet endroit) posé pour que sa surface commence à la hauteur du bord de
		# départ, comme l'autre bord du balancier
		var g_src: Array = _noise_src(ox0 + g_before + g_len)
		var sol_g = _add_sol(Vector2(gx1, 0), int(g_after) + UNIT_SIZE, bump_height, ground_thickness, g_src[0], float(g_src[1]))
		# [DOJO 2.22] bord d'arrivée GAP_RISE px plus haut (avant : à la même hauteur)
		var g_rise: float = GAP_RISE if lazy else 0.0
		sol_g.position.y = (g_edge_y - g_rise) - sol_g.map_height * sol_g._noise(0.0)
		_segments.append({"x": gx1, "sol": sol_g})
		_tail = {"x": gx1 + g_after, "y": surface_y(gx1 + g_after), "slope": _slope_at(gx1 + g_after),
			"seed": g_src[0], "off": float(g_src[1]) + g_after}
		gaps.append({"x": gx0, "len": g_len, "rise": g_rise})
		w.x1 = _tail.x
		w.hole_xy = Vector2(gx0, gx1)   # même clé que le balancier : TutorialCoach la lit
		if lazy:
			# [DOJO 2.22] toboggan doux qui devient le début du couloir commun :
			# plus de « fail_exit » (la copie se pose au bout du couloir)
			var sx1: float = w.x1 + GAP_SLIDE_PAST
			var ex: Dictionary = _add_slide(gx0 - 120.0, g_edge_y + GAP_SLIDE_DROP, sx1, GAP_SLIDE_K)
			# entre la marche et le bout du toboggan, « la piste » est le
			# toboggan : surface_y doit le savoir (caméra, invites, chute).
			# Segment de raccord sans dessin (droite : pentes égales aux bouts).
			var sy0: float = slide_y(w.x1)
			_segments.append({"x": w.x1, "link": true, "xa": w.x1, "ya": sy0, "xb": sx1, "yb": float(ex.y),
				"ma": GAP_SLIDE_K * (sx1 - w.x1), "mb": GAP_SLIDE_K * (sx1 - w.x1)})
			_tail = {"x": sx1, "y": float(ex.y), "slope": GAP_SLIDE_K, "seed": "", "off": 0.0, "thick": SLIDE_THICK}
		else:
			w.fail_exit = _add_slide(gx0 - 120.0, g_edge_y + SLIDE_DROP, w.x1 + SLIDE_PAST)
	elif w.has("hole"):
		# [TUTO 1.41] balancier : morceau d'avant le trou, trou, autre bord
		var gap_len: float = float(swing_gap_length) - EASE_GAP_SHORT * ease
		var rise: float = float(swing_gap_rise) - EASE_GAP_RISE * ease
		var before: float = float(w.hole)
		var after: float = float(w.len) - before - float(swing_gap_length)
		_lay(_noise_src(ox0), before, link, true)   # ce morceau-là prévient du trou (panneau « ! »)
		w.x0 = _tail.x - before
		var hx0: float = _tail.x
		var edge_y: float = _tail.y
		var hx1: float = hx0 + gap_len
		# autre bord : début du 2e morceau de l'ancienne piste (graine « _1 »)
		var sol_b = _add_sol(Vector2(hx1, 0), int(after) + UNIT_SIZE, bump_height, ground_thickness, world_seed + "_1", 0.0)
		sol_b.position.y = (edge_y - rise) - sol_b.map_height * sol_b._noise(0.0)
		_segments.append({"x": hx1, "sol": sol_b})
		gaps.append({"x": hx0, "len": gap_len, "rise": rise})
		_tail = {"x": hx1 + after, "y": surface_y(hx1 + after), "slope": _slope_at(hx1 + after),
			"seed": world_seed + "_1", "off": after}
		w.x1 = _tail.x
		w.hole_xy = Vector2(hx0, hx1)   # (« hole » reste la ligne d'origine : début du trou dans l'atelier)
		_swing_hole = w.hole_xy
		# bloc de glace du balancier, au milieu du trou, 600 px au-dessus du bord de départ
		var fish = fish_res.instantiate()
		fish.position = Vector2((hx0 + hx1) * 0.5, edge_y - 600.0)
		add_child(fish)
		w.targets["swing"] = fish.position + FISH_CENTER
		targets["swing"] = w.targets["swing"]
		# [TUTO 2.10] toboggan de secours sous le trou
		w.fail_exit = _add_slide(hx0 - 120.0, edge_y + SLIDE_DROP, w.x1 + SLIDE_PAST)
	elif w.has("hills"):
		_build_hills(w, ease, link)   # [DOJO 2.23] PUMP : plat, descente, 3 bosses
	elif w.has("crevasses"):
		_build_crevasses(w, ease, link)   # [DOJO 2.23] SAUT : 3 crevasses
	elif w.has("wave"):
		_build_wave(w, ease, link)        # [CEINTURE 2.27] LA VAGUE
	elif w.has("giant"):
		_build_giant(w, ease, link)       # [CEINTURE 2.27] LA BALANÇOIRE GÉANTE
	elif w.has("dive"):
		_build_dive(w, ease, link)        # [CEINTURE 2.27] LE SAUT DE L'ANGE
	else:
		_lay(_noise_src(ox0), length, link)
		w.x1 = _tail.x
		w.x0 = w.x1 - length
	var x0: float = w.x0
	w.origin = Vector2(x0, surface_y(x0))   # pour décaler la démo du fantôme
	# tremplins
	# [CEINTURE 2.26] "ramp_h" : hauteur propre aux tremplins de cet atelier
	# (atelier GRAPPIN : 110 px, saut calculé pour le plafond)
	var rh: float = float(w.get("ramp_h", ramp_height)) * (1.0 + EASE_RAMP_UP * ease)
	for r in w.get("ramps", []):
		_add_ramp(x0 + float(r), rh)
	# [DOJO 2.21] bosse de l'atelier LA BOSSE (copie facilitée : 50 px plus basse par essai)
	if w.has("bump"):
		w.bump_x0 = x0 + float(w.bump.at)
		w.bump_x1 = w.bump_x0 + float(w.bump.w)
		_add_bump(w.bump_x0, float(w.bump.h) - 50.0 * ease, float(w.bump.w))
	# plafond du grappin
	if w.has("roof"):
		w.roof_start = int(x0 + float(w.roof[0]))
		w.roof_length = int(w.roof[1])
		roof_start = w.roof_start
		roof_length = w.roof_length
		# [CEINTURE 2.26] 3e valeur de "roof" : hauteur propre à cet atelier
		var rht: float = (float(w.roof[2]) if w.roof.size() > 2 else float(roof_height)) - EASE_ROOF_DOWN * ease
		w.roof_y = surface_y(w.roof_start) - rht   # [CEINTURE 2.26] pour la caméra (TutorialCoach)
		_add_sol(Vector2(w.roof_start, surface_y(w.roof_start) - rht), w.roof_length, int(bump_height * 0.5), 60, world_seed + "_PLAFOND", 0.0)
	# falaises et cheminée (construites sur la piste posée)
	if w.has("cliff"):
		w.cliff_x = x0 + float(w.cliff.at)
		_add_cliff(w)
	elif w.has("chimney"):
		w.chimney_x = x0 + float(w.chimney.at)
		_add_chimney(w)
	# panneau d'entrée (décor seulement)
	_add_sign(x0 + 250.0, label)
	# [DOJO 2.22] le couloir derrière l'atelier (posé tout de suite : la piste
	# ne s'arrête jamais devant Pinpouin). Relief : la suite de l'ancienne
	# piste après cet atelier (recollé sans raccord quand c'est possible).
	# Pas pour le balancier (sa copie part du toboggan, sous la piste : à
	# revoir avec la ceinture blanche) ni sans coach (outils hors projet).
	# [DOJO 2.23] … balancier compris : tombé dans son trou, Pinpouin est
	# maintenant remis avant le trou (TutorialCoach._respawn_before_hole)
	# au lieu d'une copie posée depuis le toboggan ; sans couloir, le bout de
	# la piste entrait dans l'écran pendant le balancier (ceinture blanche).
	if lazy:
		_lay(_noise_src(ox0 + float(w.len)), TRANSIT_LEN, LINK_LEN)
	w.transit_x1 = _tail.x   # [DOJO 2.22] bout du couloir = là où se pose la suite
	w.exit = {"x": _tail.x, "y": _tail.y, "slope": _tail.slope}
	instances.append(w)
	print("[TUTO] atelier posé : %s (essai facilité %d) de x=%d à %d" % [w.key, ease, x0, w.x1])
	return w


# =============================================================================
#  [DOJO 2.23] Pièces du nouveau tuto (plan « 5-nouveau-tuto », 19/12)
# -----------------------------------------------------------------------------
#  Toutes faites de RACCORDS LISSES (_add_link : courbe de Hermite, même rendu
#  et même collision que la piste, aucun nouvel asset) : on décrit le profil
#  par des pas [dx, dy] (dy > 0 = ça descend) avec une pente nulle à chaque
#  point, donc un sommet de bosse ou un creux est toujours arrondi.
# =============================================================================
## Pose à la suite du bout de la piste les pas [dx, dy] (relatifs). Le 1er pas
## part avec la pente du bout de la piste (pas de cassure), les suivants
## partent et arrivent à plat. Renvoie la liste des points posés.
func _lay_profile(steps: Array) -> Array:
	var pts: Array = []
	for i in steps.size():
		var st: Array = steps[i]
		var xa: float = _tail.x
		var ya: float = _tail.y
		var sa: float = float(_tail.slope) if i == 0 else 0.0
		var xb: float = xa + float(st[0])
		var yb: float = ya + float(st[1])
		_add_link(xa, ya, sa, xb, yb, 0.0, float(_tail.get("thick", ground_thickness)))
		_tail = {"x": xb, "y": yb, "slope": 0.0, "seed": "", "off": 0.0}
		pts.append(Vector2(xb, yb))
	return pts


## Une bosse posée à la suite : montée [demi, -h] puis descente [demi, +h].
## Renvoie {up: [x0, x1], down: [x1, x2]}.
func _lay_bump(h: float, half: float) -> Dictionary:
	var x0: float = _tail.x
	_lay_profile([[half, -h]])
	var x1: float = _tail.x
	_lay_profile([[half, h]])
	return {"up": [x0, x1], "down": [x1, _tail.x]}


## [DOJO 2.23] Atelier PUMP (« hills ») : plat, bonne descente, 3 bosses.
## Zones suivies par TutorialCoach : w.downs (descentes : la grande puis le
## côté descendant de chaque bosse) et w.ups (côté montant de chaque bosse).
## Copie facilitée : bosses 40 px moins hautes par essai.
func _build_hills(w: Dictionary, ease: int, link: float) -> void:
	var hs: Dictionary = w.hills
	# raccord depuis la piste d'avant (le bout du couloir), puis le plat
	if link > 0.0:
		_lay_profile([[link, link * LINK_SLOPE]])
	w.x0 = _tail.x
	_lay_profile([[float(hs.lead), 0.0]])
	var d0: float = _tail.x
	_lay_profile([[float(hs.descent[0]), float(hs.descent[1])]])
	w.downs = [[d0, _tail.x]]
	w.ups = []
	for b in hs.bumps:
		_lay_profile([[float(hs.flat), 0.0]])
		var z: Dictionary = _lay_bump(maxf(120.0, float(b[0]) - 40.0 * ease), float(b[1]))
		w.ups.append(z.up)
		w.downs.append(z.down)
	_lay_profile([[float(hs.tail), 0.0]])
	w.x1 = _tail.x


## [DOJO 2.23] Atelier SAUT (« crevasses ») : 3 crevasses à la suite. Chaque
## crevasse : bord de départ, vrai trou, autre bord GAP_RISE px plus haut
## (sans sauter, on tape le bord), qui est directement l'élan vers la
## crevasse suivante. w.holes : [Vector2(début, fin)…] des trous.
## Tombé dans une crevasse : TutorialCoach remet Pinpouin un peu avant, avec
## son élan (_quick_respawn), et il réessaie la même crevasse.
## (Premier essai, comme le PETIT TROU de la 2.22 : autre bord court + marche
## vers le bas + toboggan dessous. Raté au bot : à ~1 700 px/s, Pinpouin
## s'envolait à la marche (600 px de chute) et volait 4 000 px, par-dessus
## tout l'élan de la crevasse suivante : impossible de sauter au bon endroit.)
## Copie facilitée : crevasses 40 px plus courtes par essai (au moins 280).
func _build_crevasses(w: Dictionary, ease: int, link: float) -> void:
	var cv: Dictionary = w.crevasses
	w.holes = []
	w.x0 = INF
	for i in cv.gaps.size():
		var run: float = float(cv.lead) if i == 0 else float(cv.between)
		# élan avant le trou : le relief de l'ancienne piste (panneau « ! » au bout)
		var ox: float = _orig_x0("jump") + 1300.0 * i
		if i == 0:
			_lay(_noise_src(ox), run, link, true)
			w.x0 = _tail.x - run
		else:
			_lay_profile([[300.0, 0.0]])   # on se pose à plat sur l'autre bord
			_lay(_noise_src(ox), run - 300.0, 200.0, true)
		var g_len: float = maxf(280.0, float(cv.gaps[i]) - 40.0 * ease)
		var gx0: float = _tail.x
		gaps.append({"x": gx0, "len": g_len, "rise": GAP_RISE})
		w.holes.append(Vector2(gx0, gx0 + g_len))
		_tail = {"x": gx0 + g_len, "y": _tail.y - GAP_RISE, "slope": 0.0, "seed": "", "off": 0.0}
	w.hole_xy = w.holes[0]   # (clé lue par l'ancien code du petit trou)
	_lay_profile([[400.0, 0.0], [900.0, 80.0]])
	w.x1 = _tail.x


# =============================================================================
#  [CEINTURE 2.27] Ateliers VAGUE, BALANÇOIRE GÉANTE, SAUT DE L'ANGE
# -----------------------------------------------------------------------------
#  Plan « 9-plan-vague-balancoire-ange » validé par l'équipe (19/12). Les
#  pentes très raides (quart de pipe à 85°, paroi taillée le long de l'arc
#  du grappin) ne se décrivent pas bien avec un raccord de Hermite : on les
#  calcule point par point (_lay_points), avec le même rendu que la piste
#  (corps de glace + bordure, IceStyle met la neige) et une collision lissée.
#  Aucun nouvel asset : les blocs sont le bloc de glace du balancier.
# =============================================================================

## [CEINTURE 2.27] Pose un morceau de terrain décrit par ses points de surface
## `top` (x croissants), plein jusqu'à `base_y` (un massif : la vague et la
## paroi taillée sont de gros rochers de glace). Enregistré dans _segments
## (surface_y lit les points, _pts_y). Le bout de la piste (_tail) passe au
## dernier point.
func _lay_points(top: Array, base_y: float) -> void:
	var pts := PackedVector2Array()
	for p in top:
		pts.append(p)
	var poly := PackedVector2Array(pts)
	poly.append(Vector2(pts[pts.size() - 1].x, base_y))
	poly.append(Vector2(pts[0].x, base_y))
	_add_solid(poly, pts, 0)
	_segments.append({"x": pts[0].x, "pts": pts})
	var last: Vector2 = pts[pts.size() - 1]
	var prev: Vector2 = pts[pts.size() - 2]
	_tail = {"x": last.x, "y": last.y, "slope": (last.y - prev.y) / maxf(last.x - prev.x, 1.0),
		"seed": "", "off": 0.0}


## [CEINTURE 2.27] Hauteur d'un morceau en points en x (interpolation
## linéaire ; au-delà des bouts : le point du bout).
func _pts_y(pts: PackedVector2Array, x: float) -> float:
	if x <= pts[0].x:
		return pts[0].y
	for i in range(1, pts.size()):
		if x <= pts[i].x:
			var a: Vector2 = pts[i - 1]
			var b: Vector2 = pts[i]
			return lerpf(a.y, b.y, (x - a.x) / maxf(b.x - a.x, 0.001))
	return pts[pts.size() - 1].y


## [CEINTURE 2.27] Un bloc de glace (le même que celui du balancier) centré
## en `center`. Renvoie le nœud (la vague le descend après un raté).
func _add_block(center: Vector2) -> Node2D:
	var fish = fish_res.instantiate()
	fish.position = center - FISH_CENTER
	add_child(fish)
	return fish


## [CEINTURE 2.27] LA VAGUE. Retient dans `w` : desc (début / fin de la
## descente où pomper), pipe_x0 / pipe_y (pied du quart de pipe), lip (la
## lèvre), targets.wave (centre du bloc), wave_block (le nœud du bloc).
func _build_wave(w: Dictionary, _ease: int, link: float) -> void:
	var c: Dictionary = w.wave
	if link > 0.0:
		_lay_profile([[link, link * LINK_SLOPE]])
	w.x0 = _tail.x
	_lay_profile([[float(c.lead), 0.0]])
	var d0: float = _tail.x
	_lay_profile([[float(c.descent[0]), float(c.descent[1])], [float(c.flat), 0.0]])
	w.desc = [d0, d0 + float(c.descent[0])]
	var bx: float = _tail.x
	var by: float = _tail.y
	var r: float = float(c.r)
	var deg: float = float(c.deg)
	var top: Array = []
	# quart de pipe : cercle de rayon r, de 0° (à plat) à `deg` (presque vertical)
	var a := 0.0
	while a <= deg + 0.01:
		var t := deg_to_rad(a)
		top.append(Vector2(bx + r * sin(t), by - r * (1.0 - cos(t))))
		a += 2.5
	# petit mur raide (même angle) jusqu'à la lèvre
	var p: Vector2 = top[top.size() - 1]
	var wall: float = float(c.wall)
	# [VAGUE 2.28 bis] retour de l'équipe (19/12, capture) : « si l'on loupe le
	# passage, le bloc s'encastre dans le sol » (avant, chaque raté descendait
	# le bloc de 150 px : au 2e raté il rentrait dans la lèvre). Demande :
	# allonger la partie droite de la paroi pour qu'il FAILLE le grappin, puis
	# la raccourcir à chaque raté, le bloc restant toujours à la même hauteur
	# au-dessus du haut de la paroi. Le mur droit dépend donc de l'essai (copie
	# de l'atelier posée devant, ease 0 / 1 / 2) :
	#   essai 1 : 720 px (lèvre à ~1 540 px du bas : mesuré au bot, PUMP à fond,
	#             on monte au plus à ~1 500 px : la lèvre est hors de portée) ;
	#   essai 2 : 480 px (~1 300 px) ; essai 3 et suivants : 240 px (~1 060 px,
	#             la vague de la 2.27).
	# Le bloc reste block_up px au-dessus du replat et block_in px après la lèvre.
	if c.has("wall_ease"):
		var we: Array = c.wall_ease
		wall = float(we[clampi(_ease, 0, we.size() - 1)])
	var lip := Vector2(p.x + wall / tan(deg_to_rad(deg)), p.y - wall)
	top.append(lip)
	# lèvre à peine arrondie, puis le replat
	top.append(lip + Vector2(18.0, -5.0))
	top.append(lip + Vector2(45.0, -7.0))
	top.append(Vector2(lip.x + float(c.top), lip.y - 7.0))
	_lay_points(top, by + 700.0)
	w.pipe_x0 = bx
	w.pipe_y = by
	w.lip = lip
	# le bloc : au-dessus du replat, un peu après la lèvre
	var center := Vector2(lip.x + float(c.block_in), lip.y - float(c.block_up))
	w.targets["wave"] = center
	w.wave_block = _add_block(center)
	_lay_profile([[float(c.tail[0]), float(c.tail[1])]])
	w.x1 = _tail.x


## [CEINTURE 2.27] La vague après un raté : le bloc descend de block_down px
## (appelé par TutorialCoach, deux fois au plus).
## [VAGUE 2.28 bis] plus appelée (le bloc s'encastrait dans la lèvre) : un raté
## pose maintenant une copie de la vague au mur plus court (wall_ease). Gardée
## pour ne rien casser.
func lower_wave_block(w: Dictionary) -> void:
	if not w.has("wave_block") or not is_instance_valid(w.wave_block):
		return
	var down: float = float(w.wave.block_down)
	w.wave_block.position.y += down
	w.targets["wave"] = w.targets["wave"] + Vector2(0.0, down)


## [CEINTURE 2.27] LA BALANÇOIRE GÉANTE. Retient dans `w` : edge (bord de la
## corniche d'arrivée), hole_xy (le vide, du bord au pied de la paroi),
## targets.giant (centre du bloc), lip_x / exit_y (haut de la paroi, le
## replat), wall_pts (la paroi, pour les tests).
func _build_giant(w: Dictionary, _ease: int, link: float) -> void:
	var c: Dictionary = w.giant
	if link > 0.0:
		_lay_profile([[link, link * LINK_SLOPE]])
	w.x0 = _tail.x
	# un peu de plat, une montée qui ralentit, le plat du bord
	_lay_profile([[float(c.lead), 0.0], [float(c.climb[0]), float(c.climb[1])], [float(c.edge_flat), 0.0]])
	var ex: float = _tail.x
	var ey: float = _tail.y
	w.edge = Vector2(ex, ey)
	# le bloc : `up` px au-dessus du bord, `dx` px après. On s'y accroche sur
	# la ligne à 45° (invite « Accroche ») : la corde fait alors ~up × √2.
	var center := Vector2(ex + float(c.dx), ey - float(c.up))
	w.targets["giant"] = center
	# prise ronde (celle des falaises), pas le gros bloc du balancier : vu au
	# bot, le crochet tenait au bord du gros bloc (≈ 380 × 250 px), la corde
	# était 200 à 250 px plus courte que prévu et Pinpouin tapait le bloc
	# [BLOCS 2.37] le bloc de glace habituel des niveaux (celui de 704 / 917)
	# à la place de la petite boule de 110 px (demande de l'équipe : « les blocs
	# de grappin trop petits »). Le DESSOUS du bloc est posé là où était le bas
	# de la boule : le grappin s'accroche au même endroit, la corde garde sa
	# longueur et la paroi taillée le long de l'arc reste juste.
	#   avant : « _add_hold(center) »
	_add_grip_block(center, center.y + HOLD_RADIUS)
	var l_ref: float = float(c.up) * sqrt(2.0)
	var bottom_y: float = center.y + l_ref                 # bas de l'arc de la corde
	var exit_y: float = bottom_y - float(c.exit_h)         # le replat de sortie
	var rw: float = l_ref + float(c.margin)                # paroi : arc de la corde + marge
	var wall: Array = []
	# 1) en bas : le long de l'arc (centre = le bloc), de from_deg à mid_deg
	var a: float = float(c.from_deg)
	while a <= float(c.mid_deg) + 0.01:
		var t := deg_to_rad(a)
		wall.append(center + Vector2(sin(t), cos(t)) * rw)
		a += 2.0
	# 2) plus haut : la paroi se redresse MOINS vite que l'arc (rayon × r2_k,
	#    cercle tangent), jusqu'à max_deg au plus, et s'arrête quand la lèvre
	#    arrondie qui suit amènerait juste à la hauteur du replat
	var p: Vector2 = wall[wall.size() - 1]
	var b: float = float(c.mid_deg)
	var r2: float = rw * float(c.r2_k)
	var c2: Vector2 = p - Vector2(sin(deg_to_rad(b)), cos(deg_to_rad(b))) * r2
	var lip_r: float = float(c.lip_r)
	while b < float(c.max_deg) and p.y - lip_r * (1.0 - cos(deg_to_rad(b))) > exit_y:
		b += 1.5
		p = c2 + Vector2(sin(deg_to_rad(b)), cos(deg_to_rad(b))) * r2
		wall.append(p)
	# … et si la pente maxi est atteinte avant la bonne hauteur : tout droit
	# à max_deg jusqu'à la hauteur où commence la lèvre
	var need_y: float = exit_y + lip_r * (1.0 - cos(deg_to_rad(b)))
	if p.y > need_y + 1.0:
		p = p + Vector2((p.y - need_y) / tan(deg_to_rad(b)), need_y - p.y)
		wall.append(p)
	# 3) la lèvre arrondie (convexe, rayon lip_r) jusqu'à l'horizontale
	var cc: Vector2 = p + Vector2(sin(deg_to_rad(b)), cos(deg_to_rad(b))) * lip_r
	var th: float = b
	while th > 0.0:
		th = maxf(0.0, th - 5.0)
		wall.append(cc - Vector2(sin(deg_to_rad(th)), cos(deg_to_rad(th))) * lip_r)
	var lip: Vector2 = wall[wall.size() - 1]
	wall.append(Vector2(lip.x + float(c.top), lip.y))
	_lay_points(wall, ey + 1500.0)
	w.wall_pts = wall
	w.lip_x = lip.x
	w.exit_y = lip.y
	var wx0: float = (wall[0] as Vector2).x
	w.hole_xy = Vector2(ex, wx0)
	gaps.append({"x": ex, "len": wx0 - ex, "rise": ey - lip.y})
	_lay_profile([[float(c.tail[0]), float(c.tail[1])]])
	w.x1 = _tail.x


## [CEINTURE 2.27] LE SAUT DE L'ANGE. Retient dans `w` : edge (bord de
## départ), hole_xy (le vide), far_x (bord d'arrivée), targets.dive (bloc).
func _build_dive(w: Dictionary, _ease: int, link: float) -> void:
	var c: Dictionary = w.dive
	if link > 0.0:
		_lay_profile([[link, link * LINK_SLOPE]])
	w.x0 = _tail.x
	_lay_profile([[float(c.lead), 0.0], [float(c.descent[0]), float(c.descent[1])], [float(c.edge_flat), 0.0]])
	var ex: float = _tail.x
	var ey: float = _tail.y
	w.edge = Vector2(ex, ey)
	# le bloc, pendu sous une arche de roche (décor solide, accrochable aussi)
	var center := Vector2(ex + float(c.block[0]), ey + float(c.block[1]))
	w.targets["dive"] = center
	# [BLOCS 2.37] bloc de glace habituel, dessous au bas de l'ancienne boule
	#   avant : « _add_hold(center)   # prise ronde (voir la balançoire : corde de la bonne longueur) »
	_add_grip_block(center, center.y + HOLD_RADIUS)
	var ar: Array = c.arch   # [début, fin, au-dessus du bloc, épaisseur]
	var ay: float = center.y - float(ar[2])
	var x_a: float = ex + float(ar[0])
	var x_b: float = ex + float(ar[1])
	var arch_top := PackedVector2Array([Vector2(x_a, ay - float(ar[3])), Vector2(x_b, ay - float(ar[3]))])
	var arch := PackedVector2Array([Vector2(x_a, ay - float(ar[3])), Vector2(x_b, ay - float(ar[3])),
		Vector2(x_b - 40.0, ay), Vector2(x_a + 40.0, ay)])
	_add_solid(arch, arch_top, 0)
	# le vide, puis le bord d'arrivée (plus bas)
	var far_x: float = ex + float(c.gap)
	w.far_x = far_x
	w.hole_xy = Vector2(ex, far_x)
	gaps.append({"x": ex, "len": float(c.gap), "rise": -float(c.drop)})
	_tail = {"x": far_x, "y": ey + float(c.drop), "slope": 0.0, "seed": "", "off": 0.0}
	_lay_profile([[float(c.tail[0]), float(c.tail[1])]])
	w.x1 = _tail.x


## [TUTO 2.10] Toboggan de secours sous le trou du balancier : de (xa, ya),
## pente SLIDE_ANGLE_DEG, jusqu'à x = xb. Renvoie son bout {x, y, slope} (le
## départ du raccord vers la copie de l'atelier).
func _add_slide(xa: float, ya: float, xb: float, slope := -1.0) -> Dictionary:
	# [DOJO 2.22] `slope` (dy/dx) : pente choisie (toboggan du PETIT TROU) ;
	# sinon SLIDE_ANGLE_DEG, comme avant
	var k := tan(deg_to_rad(SLIDE_ANGLE_DEG)) if slope < 0.0 else slope
	var top := PackedVector2Array()
	var steps := int((xb - xa) / 64.0)
	for i in steps + 1:
		var x := lerpf(xa, xb, float(i) / steps)
		top.append(Vector2(x, ya + k * (x - xa)))
	# petit rebord à l'entrée (on ne glisse pas en arrière dans le vide)
	var lip := PackedVector2Array([Vector2(xa - 40.0, ya - 90.0), Vector2(xa - 10.0, ya - 20.0)])
	var poly := PackedVector2Array(lip)
	poly.append_array(top)
	for i in range(top.size() - 1, -1, -1):
		poly.append(top[i] + Vector2(0, SLIDE_THICK))
	poly.append(Vector2(xa - 40.0, ya + SLIDE_THICK))
	_add_solid(poly, top, 0)
	_slides.append({"x0": xa, "y0": ya, "x1": xb, "y1": ya + k * (xb - xa)})
	return {"x": xb, "y": ya + k * (xb - xa), "slope": k, "thick": SLIDE_THICK}


## [TUTO 2.10] Hauteur du toboggan de secours en x (ou INF : pas de toboggan ici).
func slide_y(x: float) -> float:
	for sl in _slides:
		if x >= sl.x0 and x <= sl.x1:
			return lerpf(sl.y0, sl.y1, (x - sl.x0) / (sl.x1 - sl.x0))
	return INF


## [DOJO 2.23] La course finale du nouveau tuto (plan « 5-nouveau-tuto »,
## validé le 19/12) : d'abord le GRAND SAUT (flèches de boost, tremplin, vide)
## qui pose Pinpouin sur la course ; puis ~1 minute qui reprend ce que le
## joueur a vu, en plus dur et sans invite : descente raide et bosses
## serrées, crevasses plus larges, double crevasse, grosses bosses, un 2e
## grand saut, une crevasse en descente, l'arche. Pas de grappin.
## Les crevasses de la course sont de vrais trous (pas de toboggan) : tombé,
## Pinpouin réapparaît un peu avant (respawn_points, lu par TutorialCoach).
## Avant (2.10-2.22) : 800 px de piste, la ligne, un petit trou, l'arrivée.
## Le programme de la course : une ligne par morceau.
##   ["prof", [[dx, dy]…]]           profil lisse (dy > 0 : ça descend)
##   ["bumps", [h…], demi, plat]      bosses à la suite
##   ["gap", longueur, montée]        vraie crevasse (montée > 0 : bord d'arrivée plus haut)
##   ["launch", plat, h, vide, chute] flèches de boost sur le plat, tremplin, grand vide
##   ["line"]                         ligne de départ (la course commence ici)
##   ["gate"]                         l'arche d'arrivée
const FINAL_PLAN := [
	["launch", 1700.0, 220.0, 1400.0, 380.0],
	["prof", [[5200.0, 1500.0], [500.0, 0.0]]],
	["line"],
	# 1. descente raide + 4 bosses serrées
	["prof", [[1800.0, 750.0]]],
	["bumps", [200.0, 250.0, 230.0, 270.0], 450.0, 120.0],
	# 2. crevasse de 520 px, bord d'arrivée plus haut
	["prof", [[1700.0, 220.0]]],
	["gap", 520.0, 60.0],
	# 3. double crevasse, sans repos
	["prof", [[1500.0, 160.0]]],
	["gap", 430.0, 40.0],
	# (île entre les deux : un saut à ~1 700 px/s fait ~1 800 px de long :
	# plus courte, on retombait dans la 2e crevasse)
	# [TUTO 2.32] île allongée de 1 300 à 2 600 px (+ les 800 px de plat de
	# GAP_FLAT) : on a le temps de se poser avant de ressauter (équipe, 19/12).
	#   avant : « ["prof", [[1300.0, 20.0]]] »
	["prof", [[2600.0, 40.0]]],
	["gap", 470.0, 40.0],
	# 4. longue descente + grosses bosses
	["prof", [[900.0, 0.0], [3600.0, 1300.0]]],
	["bumps", [380.0, 430.0, 360.0], 800.0, 220.0],
	# 5. deuxième grand saut : tremplin à boost au-dessus d'un grand vide
	["launch", 1900.0, 200.0, 1200.0, 300.0],
	["prof", [[3600.0, 1000.0], [400.0, 0.0]]],
	# 6. bosses moyennes, puis une crevasse en descente (bord d'arrivée plus bas)
	["bumps", [260.0, 300.0, 260.0, 300.0, 280.0], 550.0, 160.0],
	["prof", [[1500.0, 380.0]]],
	["gap", 500.0, -150.0],
	# 6 bis. une 2e double crevasse, puis encore une longue descente à bosses
	["prof", [[1200.0, 100.0]]],
	["gap", 450.0, 50.0],
	# [TUTO 2.32] même chose pour la 2e double crevasse ; avant : 1 300 px
	["prof", [[2600.0, 40.0]]],
	["gap", 500.0, 50.0],
	["prof", [[800.0, 0.0], [3000.0, 900.0]]],
	["bumps", [300.0, 340.0, 300.0, 360.0], 900.0, 200.0],
	# 7. encore une crevasse large et une descente vers l'arrivée
	["prof", [[1800.0, 260.0]]],
	["gap", 560.0, 50.0],
	["prof", [[3000.0, 500.0]]],
	["bumps", [240.0, 280.0], 600.0, 200.0],
	["prof", [[2200.0, 300.0]]],
	["gate"],
	["prof", [[2600.0, 150.0]]],
]
const GAP_FLAT := 800.0           # [DOJO 2.23] plat posé avant chaque crevasse de la course finale
# [DOJO 2.23] force des flèches de boost avant le tremplin (orange). Au bot, à
# 0,35 (jaune) Pinpouin arrivait au 2e tremplin à ~1 000 px/s après les
# grosses bosses et tombait dans le vide.
const LAUNCH_BOOST := 0.6
const LAUNCH_ARROWS := 5          # [DOJO 2.23] … nombre de flèches sur le plat
const BOOST_SCENE := preload("res://src/levels/boost/BoostArea.tscn")
var launches: Array = []          ## [DOJO 2.23] tremplins du grand saut : [{x0, lip}] (invite « Saute ! »)
var respawn_points: Array = []    ## [DOJO 2.23] x sûrs avant chaque crevasse / grand saut de la course


func build_final() -> float:
	if _final_built:
		return _final_x
	_final_built = true
	var start_x: float = _tail.x
	# [DOJO 2.23] niveau d'une ceinture : l'épreuve à la place de la course
	var plan: Array = FINAL_PLAN if dojo_belt == "" else []
	if dojo_belt == "blanche":
		_build_trial_blanche()
	for step in plan:
		match String(step[0]):
			"prof":
				_lay_profile(step[1])
			"bumps":
				for h in step[1]:
					_lay_profile([[float(step[3]), 0.0]])
					_lay_bump(float(h), float(step[2]))
			"gap":
				# un plat avant le bord : Pinpouin y est posé (au bot, juste après
				# une descente, il était encore en l'air au bord et ne pouvait
				# pas sauter : il tapait l'autre bord à chaque fois)
				_lay_profile([[GAP_FLAT, 0.0]])
				respawn_points.append(_tail.x - GAP_FLAT + 100.0)
				var gx: float = _tail.x
				gaps.append({"x": gx, "len": float(step[1]), "rise": float(step[2])})
				_tail = {"x": gx + float(step[1]), "y": _tail.y - float(step[2]), "slope": 0.0, "seed": "", "off": 0.0}
				# l'autre bord commence par un petit plat (on s'y pose bien à plat)
				_lay_profile([[300.0, 0.0]])
			"launch":
				respawn_points.append(_tail.x + 100.0)
				var x0: float = _tail.x
				_lay_profile([[float(step[1]), 0.0]])
				var lip: float = _tail.x
				var h: float = float(step[2])
				var rw: float = 2.0 * h / tan(deg_to_rad(ramp_lip_angle_deg))
				_add_ramp(lip - rw, h)
				# flèches de boost sur le plat, avant le tremplin
				for k in LAUNCH_ARROWS:
					var bx: float = x0 + 200.0 + k * 260.0
					if bx > lip - rw - 100.0:
						break
					var ba = BOOST_SCENE.instantiate()
					ba.position = Vector2(bx, surface_y(bx) - 6.0)
					ba.boost_strength = LAUNCH_BOOST
					ba.arrow_scale = 2.5
					ba.in_air = false
					ba.z_index = 5
					add_child(ba)
				launches.append({"x0": lip - rw, "lip": lip})
				# le grand vide, puis l'atterrissage plus bas
				gaps.append({"x": lip, "len": float(step[3]), "rise": -float(step[4])})
				_tail = {"x": lip + float(step[3]), "y": _tail.y + float(step[4]), "slope": 0.0, "seed": "", "off": 0.0}
			"line":
				_final_x = _tail.x
			"gate":
				finish_x = int(_tail.x)
	if _final_x <= 0.0:
		_final_x = start_x
	track_length = int(_tail.x)
	# [TUTO 2.18] le tuto est toujours en Chill : plus de « le chrono part ici »
	# [TEXTES 2.20] relecture des textes (charte d'écriture, décision de l'équipe 18/12) : n°17, tuto toujours sans chrono
	#   avant : « "COURSE FINALE ▶" if Settings.is_chill() else "COURSE FINALE\nle chrono part ici ▶" »
	_add_sign(_final_x, "COURSE FINALE ▶" if dojo_belt == "" else "ÉPREUVE ▶")   # [DOJO 2.23]
	_gate.position = Vector2(finish_x, surface_y(finish_x))   # [TUTO 2.10] l'arche vient ici
	print("[TUTO] course finale posée : départ x=%d, arrivée x=%d (%d px)" % [_final_x, finish_x, finish_x - _final_x])
	return _final_x


# =============================================================================
#  [DOJO 2.23] CEINTURES (plan « 3-ceinture-blanche » validé par l'équipe le
#  18/12 : un niveau d'entraînement par ceinture, plusieurs situations du même
#  geste, puis une ÉPREUVE sans aide).
#  Le niveau d'une ceinture est ce même niveau (LevelBateau.tscn) lancé avec
#  `dojo_belt` réglé AVANT de charger la scène (écran du dojo) : les ateliers
#  de BELT_KEYS[ceinture], puis l'épreuve à la place de la course finale.
# =============================================================================
static var dojo_belt := ""        ## "" = l'Entrée (le tuto) ; "blanche", … = niveau de cette ceinture
## Ateliers de chaque ceinture, dans l'ordre (repris de la liste d'origine).
## Blanche : accroche sous un plafond, balancier, deux balanciers (le même
## atelier deux fois de suite), tire sur la falaise, cheminée.
# [CEINTURE 2.27] plan « 9-plan-vague-balancoire-ange » validé (19/12) :
# la VAGUE et la BALANÇOIRE GÉANTE remplacent la FALAISE et la CHEMINÉE, le
# SAUT DE L'ANGE finit la ceinture, le 2e BALANCIER est retiré (5 ateliers).
# Avant (2.24-2.26) : ["hook", "swing", "swing", "cliff", "chimney"]
const BELT_KEYS := {"blanche": ["hook", "swing", "wave", "giant", "dive"]}
## Épreuve de la ceinture blanche.
# [ÉPREUVE 2.28] plan « 10-epreuve-blanche-jaune-orange » validé (19/12) :
# demande de l'équipe, « enlève les accroches avec les 5 succès, juste 5 trous
# de plus en plus durs avec une ou plusieurs plateformes pour passer les gaps ».
# Avant (2.23-2.27) : 5 balanciers identiques sous un bloc-poisson, « 5
# accroches sans tomber », et une chute faisait recommencer l'épreuve au début.
# Maintenant : 5 trous de plus en plus longs, chacun avec 1 à 3 PLATEFORMES
# FLOTTANTES en glace (on s'accroche dessous au grappin, ou on se pose dessus) ;
# tombé = remis avant le trou raté (TutorialCoach._trial_check) ; l'épreuve est
# réussie quand on s'est posé après le 5e trou.
## Une ligne par trou :
##   elan  : longueur de la descente d'élan (pente 0,15) avant le trou ;
##   gap   : longueur du trou (px) ;
##   rise  : l'autre bord est plus HAUT de ce nombre de px ;
##   plats : plateformes [fraction du trou (x), hauteur au-dessus du bord de
##           départ, largeur].
const TRIAL_BLANCHE := [
	{"elan": 1800.0, "gap": 1600.0, "rise": 0.0, "plats": [[0.5, 600.0, 260.0]]},
	{"elan": 1500.0, "gap": 2200.0, "rise": 100.0, "plats": [[0.5, 650.0, 200.0]]},
	{"elan": 1500.0, "gap": 2800.0, "rise": 0.0, "plats": [[0.33, 600.0, 200.0], [0.70, 650.0, 200.0]]},
	{"elan": 1500.0, "gap": 3200.0, "rise": 150.0, "plats": [[0.30, 650.0, 170.0], [0.68, 700.0, 170.0]]},
	{"elan": 1500.0, "gap": 3800.0, "rise": 200.0, "plats": [[0.24, 650.0, 150.0], [0.52, 750.0, 150.0], [0.80, 700.0, 150.0]]},
]
const TRIAL_PLAT_THICK := 44.0    ## [ÉPREUVE 2.28] épaisseur d'une plateforme flottante (px)
var trial_holes: Array = []       ## [DOJO 2.23] trous de l'épreuve : [Vector2(début, fin)…]
var trial_start := 0.0            ## [DOJO 2.23] x du début de l'épreuve
var trial_starts: Array = []      ## [ÉPREUVE 2.28] x du début de la descente d'élan de chaque trou (remise après une chute)
var trial_plats: Array = []       ## [ÉPREUVE 2.28] centres des plateformes, par trou : [[Vector2…]…] (bots, caméra)


## [DOJO 2.23] Épreuve de la ceinture blanche (à la place de la course finale).
## [ÉPREUVE 2.28] 5 trous à plateformes (voir TRIAL_BLANCHE).
func _build_trial_blanche() -> void:
	_lay_profile([[900.0, 60.0]])
	_final_x = _tail.x
	trial_start = _final_x + 200.0
	for t in TRIAL_BLANCHE:
		trial_starts.append(_tail.x + 100.0)   # on sera remis ici (début de la descente) si on tombe dans ce trou
		var elan: float = float(t.elan)
		_lay_profile([[elan, elan * 0.15], [500.0, 0.0]])   # élan, puis un petit plat au bord
		var hx0: float = _tail.x
		var edge_y: float = _tail.y
		var g: float = float(t.gap)
		var hx1: float = hx0 + g
		gaps.append({"x": hx0, "len": g, "rise": float(t.rise)})
		trial_holes.append(Vector2(hx0, hx1))
		var centers: Array = []
		for pl in t.plats:
			var c := Vector2(hx0 + float(pl[0]) * g, edge_y - float(pl[1]))
			# [BLOCS 2.37] le bloc de glace habituel à la place de la plaque fine
			# (150 à 260 × 44 px) : son DESSOUS est au même endroit que celui
			# de la plaque (on s'y accroche pareil), il se voit de loin, et on
			# peut toujours se poser dessus.
			#   avant : « _add_platform(c, float(pl[2])) »
			_add_grip_block(c, c.y + TRIAL_PLAT_THICK * 0.5, true)
			centers.append(c)
		trial_plats.append(centers)
		_tail = {"x": hx1, "y": edge_y - float(t.rise), "slope": 0.0, "seed": "", "off": 0.0}
		_lay_profile([[500.0, 0.0]])   # on se pose à plat sur l'autre bord
	_lay_profile([[1500.0, 150.0]])
	finish_x = int(_tail.x)
	_lay_profile([[2500.0, 150.0]])


## [ÉPREUVE 2.28] Plateforme flottante en glace (épreuve de la blanche) :
## un pavé aux coins arrondis, même glace que la piste, neige sur le dessus.
## Calque « ground » (2) comme les sols : le grappin s'y accroche (dessous ou
## côtés) et on peut se poser dessus. Groupe grapple_hold : les bots et le
## pilote automatique la trouvent comme les autres prises.
func _add_platform(center: Vector2, width: float) -> void:
	var hw := width * 0.5
	var hh := TRIAL_PLAT_THICK * 0.5
	var r := minf(hh, 18.0)   # rayon des coins arrondis
	var pts := PackedVector2Array()
	# contour dans le sens horaire (écran) : coins arrondis par quarts de cercle
	var corners := [Vector2(hw - r, -hh + r), Vector2(hw - r, hh - r), Vector2(-hw + r, hh - r), Vector2(-hw + r, -hh + r)]
	var start_deg := [-90.0, 0.0, 90.0, 180.0]
	for i in 4:
		for k in 7:
			var ang := deg_to_rad(start_deg[i] + 15.0 * k)
			pts.append(corners[i] + Vector2(cos(ang), sin(ang)) * r)
	var body := StaticBody2D.new()
	body.add_to_group("grapple_hold")    # [PILOTE AUTO 2.16] prises trouvées par ce groupe
	body.add_to_group("trial_platform")  # [ÉPREUVE 2.28] (bots hors projet)
	body.collision_layer = 2
	body.position = center
	var col := CollisionPolygon2D.new()
	col.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	col.polygon = pts
	body.add_child(col)
	var fill := Polygon2D.new()
	fill.color = Color(0.694118, 0.862745, 0.956863, 1)   # même bleu que sol.tscn
	fill.polygon = pts
	body.add_child(fill)
	var rim := Line2D.new()
	rim.points = pts
	rim.closed = true
	rim.width = 6.0
	rim.default_color = Color(0.25, 0.55, 0.85, 1)        # bord bleu plus foncé (comme les prises rondes)
	body.add_child(rim)
	var snow := Line2D.new()                               # neige sur le dessus
	snow.points = PackedVector2Array([Vector2(-hw + 6.0, -hh), Vector2(hw - 6.0, -hh)])
	snow.width = 10.0
	snow.default_color = Color(0.96, 0.98, 1.0, 1)
	snow.begin_cap_mode = Line2D.LINE_CAP_ROUND
	snow.end_cap_mode = Line2D.LINE_CAP_ROUND
	body.add_child(snow)
	add_child(body)


## [BLOCS 2.37] Bloc de grappin « habituel » : le même bloc de glace que dans
## les niveaux Chill 704 / 917 (StaticBody2DFish.tscn, ~330 × 240 px), posé
## pour que le milieu de son dessous soit en (center.x, bottom_y). Remplace
## dans la ceinture blanche la boule de 110 px (_add_hold) et la plaque fine
## de l'épreuve (_add_platform), gardées plus bas : rien n'est supprimé.
## Groupes : grapple_hold (pilote automatique, bots) et, pour l'épreuve,
## trial_platform (comme l'ancienne plaque).
const GRIP_BLOCK_MID_X := 7.6      ## milieu (x) de la forme de collision du bloc, depuis son origine
const GRIP_BLOCK_BOTTOM := 118.0   ## dessous moyen de la forme de collision, depuis son origine (penché : 100 à 128)
func _add_grip_block(center: Vector2, bottom_y: float, trial := false) -> Node2D:
	var block = fish_res.instantiate()
	block.position = Vector2(center.x - GRIP_BLOCK_MID_X, bottom_y - GRIP_BLOCK_BOTTOM)
	block.add_to_group("grapple_hold")
	if trial:
		block.add_to_group("trial_platform")
	add_child(block)
	return block


## [TUTO 2.10] Ligne de départ de la course finale (INF tant qu'elle n'est pas posée).
func final_line_x() -> float:
	return _final_x if _final_built else INF


## Panneau d'entrée d'atelier (décor seulement : [TUTO 1.41] announce = false).
func _add_sign(x: float, text: String) -> void:
	signs.append([int(x), text])
	var sign_node := Node2D.new()
	sign_node.set_script(sign_script)
	sign_node.sign_text = text
	sign_node.announce = false
	sign_node.position = Vector2(x, surface_y(x) - 170)
	add_child(sign_node)


## [TUTO 1.41] Petit trou de la course finale : {x, len, rise} (ou null).
func final_gap():
	return gaps[-1] if _final_built and not gaps.is_empty() and gaps[-1].x > _final_x else null


## [TUTO 1.41] Fin (x) du grand trou du balancier.
func hole_end() -> float:
	return _swing_hole.y


## [TUTO 1.41] Hauteur de sol « de référence » près de x, même au-dessus d'un
## trou (on prend alors le plus BAS des deux bords) : sert à la limite de chute.
func ground_y_near(x: float) -> float:
	var y := surface_y(x)
	for g in gaps:
		if x >= g.x and x < g.x + g.len:
			y = maxf(surface_y(g.x - 1.0), surface_y(g.x + g.len))
			break
	# [TUTO 2.10] toboggan de secours dessous : la limite de chute passe sous lui
	var sy := slide_y(x)
	if sy < INF:
		y = maxf(y, sy)
	return y


# Hauteur (y) de la surface de la piste à l'abscisse x — même formule que sol.gd.
# [TUTO 1.41] piste en plusieurs morceaux : on lit le morceau qui commence
# avant x (au-dessus d'un trou : le morceau d'avant, prolongé).
func surface_y(x: float) -> float:
	var sol = _track
	var found = null
	for seg in _segments:
		if x >= seg.x:
			found = seg
	# [TUTO 2.10] raccord (courbe de Hermite) entre deux morceaux
	if found != null and found.has("link"):
		return _link_y(found, x)
	# [CEINTURE 2.27] morceau décrit par des points (vague, paroi taillée)
	if found != null and found.has("pts"):
		return _pts_y(found.pts, x)
	if found != null:
		sol = found.sol
	var lx: float = x - sol.position.x
	return sol.position.y + sol.map_height * sol._noise(lx) + sol.coeff_pente * lx


func _add_sol(pos: Vector2, width: int, height: int, thickness: int, seed_text: String, noise_off := 0.0, warn := false):
	var sol = sol_res.instantiate()
	sol.noise_offset_x = noise_off   # [TUTO 2.10] même endroit du relief que sur l'ancienne piste
	# [TUTO 2.10] chaque morceau est un sol à part : le panneau « ! » de fin de
	# sol ne doit apparaître que devant un VRAI trou (balancier, course finale)
	sol.show_warning = warn
	sol.set_collision_layer(2)   # calque "ground", comme dans GroundGenerator.gd
	sol.coeff_pente = coeff_pente
	sol.noise_octaves = 1
	sol.noise_period = noise_period
	sol.noise_persistence = 0.2
	sol.noise_lacunarity = 3
	sol.world_seed = seed_text
	sol.is_boost = false
	sol.is_igloo = true
	sol.igloo_treshold = 0.01
	sol.is_final_map = false
	sol.map_width = width
	sol.map_height = height
	sol.h = thickness
	sol.position = pos
	add_child(sol)
	return sol


# [TUTO 1.7] Tremplin posé sur la piste : profil en arc de parabole (pente 0 au
# pied, ramp_lip_angle_deg au bord) pour ne pas « casser » la vitesse à
# l'entrée ; bord vertical à l'arrivée. Même rendu que les sols (corps bleu
# glace + bordure texturée tile_ice_up_long1, aucun nouvel asset). Collision
# en SEGMENTS (contour seul), comme les sols générés : pas de collision
# « fantôme » sur les arêtes internes (cf. bug vitesse -> 0).
## [DOJO 2.21] Bosse posée SUR la piste (atelier LA BOSSE de l'entrée du
## dojo) : profil en cloche (sin²), de hauteur `h`, sur `width` px. Même rendu
## et même collision que les tremplins (corps bleu glace + bordure de glace,
## contour lissé C², calque « ground »), aucun nouvel asset.
func _add_bump(x0: float, h: float, width: float) -> void:
	var top := PackedVector2Array()
	var steps := 32
	for i in steps + 1:
		var t := float(i) / steps
		var x := x0 + t * width
		top.append(Vector2(x, surface_y(x) - h * pow(sin(PI * t), 2.0)))
	var poly := PackedVector2Array(top)
	poly.append(Vector2(x0 + width, surface_y(x0 + width) + 60))
	poly.append(Vector2(x0, surface_y(x0) + 60))
	var body := StaticBody2D.new()
	body.collision_layer = 2
	var col := CollisionPolygon2D.new()
	col.build_mode = CollisionPolygon2D.BUILD_SEGMENTS   # contour seul (cf. bug vitesse -> 0)
	col.polygon = SmoothCurve.smooth_closed(poly)
	body.add_child(col)
	var fill := Polygon2D.new()
	fill.color = Color(0.694118, 0.862745, 0.956863, 1)   # même bleu que sol.tscn
	fill.polygon = poly
	body.add_child(fill)
	var edge := Line2D.new()
	edge.texture = preload("res://sprites/levels/tiles/tile_ice_up_long1.png")
	edge.texture_mode = Line2D.LINE_TEXTURE_TILE
	edge.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	edge.width = 64.0
	edge.position = Vector2(0, 28)
	edge.points = top
	body.add_child(edge)
	add_child(body)


func _add_ramp(x0: float, height := -1.0) -> void:
	# [TUTO 2.10] hauteur propre à ce tremplin (copie facilitée : plus haut)
	var rh: float = ramp_height if height <= 0.0 else height
	ramp_positions.append(int(x0))
	_ramp_h[int(x0)] = rh
	var slope := tan(deg_to_rad(ramp_lip_angle_deg))
	var w := 2.0 * rh / slope   # longueur pour atteindre l'angle voulu au bord
	var top := PackedVector2Array()
	var steps := 16
	for i in steps + 1:
		var t := float(i) / steps
		var x := x0 + t * w
		top.append(Vector2(x, surface_y(x) - rh * t * t))
	# contour fermé : dessus de la rampe, bord vertical, puis retour sous la piste
	var poly := PackedVector2Array(top)
	poly.append(Vector2(x0 + w, surface_y(x0 + w) + 60))
	poly.append(Vector2(x0, surface_y(x0) + 60))
	var body := StaticBody2D.new()
	body.collision_layer = 2   # calque "ground" : le grappin s'y accroche aussi
	var col := CollisionPolygon2D.new()
	col.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	# [LISSAGE C² 1.71] collision lissée (SmoothCurve.gd : courbe limite C²,
	# au plus 1° d'un segment au suivant ; murs et coins nets gardés) ; le
	# dessin garde les points d'origine (écart de 1 à 3 px, invisible).
	col.polygon = SmoothCurve.smooth_closed(poly)
	body.add_child(col)
	var fill := Polygon2D.new()
	fill.color = Color(0.694118, 0.862745, 0.956863, 1)   # même bleu que sol.tscn
	fill.polygon = poly
	body.add_child(fill)
	var edge := Line2D.new()
	edge.texture = preload("res://sprites/levels/tiles/tile_ice_up_long1.png")
	edge.texture_mode = Line2D.LINE_TEXTURE_TILE
	edge.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	edge.width = 64.0
	edge.position = Vector2(0, 28)   # comme la bordure de sol.tscn
	edge.points = top
	body.add_child(edge)
	add_child(body)


# =============================================================================
#  [TUTO 1.55] FALAISES (demande de l'équipe, 21/11 : « un tuto pour grimper
#  une falaise avant la course de fin », en deux temps : une falaise simple
#  au grappin + tirer, puis une plus haute avec des prises en escalier).
# -----------------------------------------------------------------------------
#  Une falaise = des marches posées SUR la piste (la piste continue dessous :
#  aucun trou, aucun risque de chute) :
#    - un ou plusieurs murs verticaux (`steps` : hauteur de chaque mur), avec
#      entre deux murs un palier de `ledge` px ;
#    - un dessus plat de CLIFF_TOP_LENGTH px (qui garde la pente de la piste) ;
#    - une descente douce (profil en cosinus) pour rejoindre la piste.
#  Atelier FALAISE : un mur de 500 px. Atelier GRANDE FALAISE : deux murs de
#  500 px, comme un escalier (« prises en escalier ») : on grimpe le premier,
#  on se pose sur le palier, on grimpe le second.
#  (Premier essai : un seul mur de 1000 px avec une prise basse DEVANT le
#  mur. Raté aux bots : en tirant depuis le sol, Pinpouin était projeté
#  au-dessus de la prise basse et restait posé dessus.)
#  Même rendu que les tremplins (corps bleu glace + bordure de glace sur les
#  paliers et le dessus, aucun nouvel asset), collision en SEGMENTS (contour
#  seul, cf. bug vitesse -> 0). Calque 2 (« ground ») : le grappin s'y
#  accroche aussi.
#  Prises : de petites boules de glace (dessinées en code, même bleu que la
#  piste ; les gros blocs « poisson » du balancier étaient trop larges : le
#  grappin s'accrochait à leur coin, juste au-dessus du mur, et Pinpouin
#  restait pendu contre la paroi). Une prise par mur, CLIFF_HOLD_IN px APRÈS
#  le bord et CLIFF_HOLD_UP px au-dessus : un grappin lancé « par défaut »
#  (45° vers l'avant, Espace au clavier ou bouton manette sans viser) la
#  touche, et la ligne à 45° passe ~100 px au-dessus du coin du mur (pas de
#  grappin planté dans la paroi). En tirant, Pinpouin monte le long du mur
#  puis passe par-dessus le bord, vers la prise ; il lâche et se pose.
#  Les centres des prises (« hold1 », « hold2 ») et la forme de la falaise
#  (cliff_faces, cliff_tops, cliff_top_y) sont gardés dans le dictionnaire
#  de l'atelier : TutorialCoach s'en sert pour les invites et pour savoir
#  quand Pinpouin est en haut.
# =============================================================================
const CLIFF_TOP_LENGTH := 1400.0
const CLIFF_DESCENT_PER_PX := 2.2     # longueur de la descente = 2,2 × hauteur
# [TUTO 1.55c] « Plus montagne » (demande de l'équipe) : la paroi n'est plus
# un mur droit mais une suite de sections (angle en degrés depuis
# l'horizontale, part de la hauteur). Choix de l'équipe : 75° et plus, avec
# des passages à 90° et un petit surplomb à 100°. Les dernières sections
# arrondissent le haut de la paroi.
const FACE_PROFILE := [[78.0, 0.22], [90.0, 0.18], [100.0, 0.14], [84.0, 0.22], [76.0, 0.12],
	[55.0, 0.05], [35.0, 0.04], [18.0, 0.03]]
# [TUTO 1.55d] paroi de cheminée : droite (90°), juste arrondie tout en haut
# (entièrement droite : la prise du sommet, posée par _add_cliff à
# CLIFF_HOLD_IN px du haut de la paroi, tombe ainsi pile où _add_chimney l'a
# calculée ; un arrondi en haut la décalait de ~130 px, vu aux bots)
const WALL_PROFILE := [[90.0, 1.0]]
const SUMMIT_DOME := 60.0
const CLIFF_UNDER := 90.0             # px : la falaise descend sous la surface de la piste (couvre sa bordure)             # px : le sommet est bombé (arrondi), pas plat
const CLIFF_HOLD_IN := 200.0
const CLIFF_HOLD_UP := 300.0
const HOLD_RADIUS := 55.0             # rayon d'une prise de falaise
const PLAYER_HALF_H := 35.0           # centre du pingouin au-dessus du sol
# centre visuel du bloc de glace du balancier par rapport à son origine
# (StaticBody2DFish.tscn) : pour l'invite « le bloc est dans l'axe »
const FISH_CENTER := Vector2(190, -55)

## [TUTO 1.55] Centres des prises (pour les invites « dans l'axe »)
var targets := {}


func _add_cliff(w: Dictionary) -> void:
	var cx: float = w.cliff_x
	var steps_h: Array = w.cliff.steps          # hauteur de chaque marche
	var ledge: float = float(w.cliff.get("ledge", 0.0))
	var base_y := surface_y(cx)
	# [TUTO 1.55c] contour « montagne » : pour chaque marche, une paroi
	# rocheuse (FACE_PROFILE : 75° et plus, avec un passage vertical et un
	# petit surplomb à 100°), arrondie en haut ; puis un épaulement (marche
	# intermédiaire) ou le sommet bombé ; puis la descente.
	var outline := PackedVector2Array()   # tout le contour du dessus (collision + remplissage)
	var edges := []                       # morceaux qui reçoivent la bordure de glace
	var faces := []        # x du pied de chaque paroi
	var face_tops := []    # x du haut de chaque paroi (après l'arrondi)
	var tops := []         # y du haut de chaque paroi
	var x := cx
	var y := base_y
	outline.append(Vector2(x, y))
	for i in steps_h.size():
		var h := float(steps_h[i])
		faces.append(x)
		# paroi : on monte section par section (angle mesuré depuis
		# l'horizontale, côté montée : 90° = vertical, 100° = surplomb)
		var profile: Array = FACE_PROFILE if w.cliff.get("profile", "") != "wall" else WALL_PROFILE
		for sec in profile:
			var dh: float = h * float(sec[1])
			var dx: float = dh / tan(deg_to_rad(float(sec[0])))
			x += dx
			y -= dh
			outline.append(Vector2(x, y))
		face_tops.append(x)
		tops.append(y)
		# dessus : épaulement (marche intermédiaire, presque plat) ou sommet
		# bombé (SUMMIT_DOME px plus haut au milieu : « sommet arrondi »)
		var last: bool = i == steps_h.size() - 1
		var run: float = CLIFF_TOP_LENGTH if last else ledge
		var seg := PackedVector2Array([Vector2(x, y)])
		var n := 12
		for k in range(1, n + 1):
			var t := float(k) / n
			var px := x + run * t
			var py := y + coeff_pente * run * t
			if last:
				py -= SUMMIT_DOME * sin(PI * t) * float(w.cliff.get("dome", 1.0))
			seg.append(Vector2(px, py))
			outline.append(Vector2(px, py))
		y += coeff_pente * run
		x += run
		if not last:
			edges.append(seg)
		else:
			# descente douce jusqu'à la piste (profil en cosinus), dans le même
			# morceau de bordure que le sommet : une seule ligne continue
			var total_h: float = surface_y(x) - y
			var descent := maxf(total_h, 300.0) * CLIFF_DESCENT_PER_PX
			var top_end := x
			var top_end_y := y
			var n2 := 24
			for k in range(1, n2 + 1):
				var t2 := float(k) / n2
				var px2 := top_end + descent * t2
				var kk := 0.5 - 0.5 * cos(PI * t2)
				var p2 := Vector2(px2, lerpf(top_end_y, surface_y(px2), kk))
				seg.append(p2)
				outline.append(p2)
			x = top_end + descent
			edges.append(seg)
	var end_x := x
	var poly := PackedVector2Array()
	poly.append(Vector2(cx, base_y + CLIFF_UNDER))  # sous la piste (pied de la paroi)
	poly.append_array(outline)
	# [TUTO 1.55c] le dessous suit la piste (et plus une ligne droite du pied
	# à la fin de la descente) : avec les bosses et la pente de la piste, la
	# ligne droite laissait voir la bordure de la piste sous la falaise
	var bx := end_x
	while bx > cx:
		poly.append(Vector2(bx, surface_y(bx) + CLIFF_UNDER))
		bx -= 80.0
	var body := StaticBody2D.new()
	body.collision_layer = 2
	# [TUTO 1.55c] retour de l'équipe (vidéo) : la bordure de glace de la
	# piste passait À TRAVERS la falaise, et se croisait avec celle de la
	# descente (« deux bouts de terrain l'un dans l'autre »). La falaise est
	# maintenant dessinée PAR-DESSUS la piste : on ne voit plus qu'un seul
	# terrain, et la bordure de la descente rejoint celle de la piste en
	# douceur (même pente au point de rencontre).
	body.z_index = 5
	var col := CollisionPolygon2D.new()
	col.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	# [LISSAGE C² 1.71] collision lissée (SmoothCurve.gd : courbe limite C²,
	# au plus 1° d'un segment au suivant ; murs et coins nets gardés) ; le
	# dessin garde les points d'origine (écart de 1 à 3 px, invisible).
	col.polygon = SmoothCurve.smooth_closed(poly)
	body.add_child(col)
	var fill := Polygon2D.new()
	fill.color = Color(0.694118, 0.862745, 0.956863, 1)   # même bleu que sol.tscn
	fill.polygon = poly
	body.add_child(fill)
	for e in edges:
		_add_edge(body, e)   # bordure sur les épaulements, le sommet et la descente (pas sur les parois)
	add_child(body)
	# [TUTO 1.55c] l'igloo (et les autres décors de la piste) poussait en
	# plein milieu de la falaise (vu dans la vidéo de l'équipe) : les décors
	# de la piste sous la falaise sont cachés (rien n'est supprimé).
	for segm in _segments:
		if not segm.has("sol"):
			continue   # [TUTO 2.10] raccord : pas de décor
		for child in segm.sol.get_children():
			if child is Node2D and str(child.scene_file_path).contains("/decoration/") \
					and child.global_position.x > cx - 200.0 and child.global_position.x < end_x + 100.0:
				child.visible = false
	w.cliff_faces = faces
	w.cliff_face_tops = face_tops
	w.cliff_tops = tops
	w.cliff_top_y = tops[tops.size() - 1]
	w.cliff_end = end_x
	w.targets = {}
	# une prise par paroi : CLIFF_HOLD_IN px après le haut de la paroi,
	# CLIFF_HOLD_UP px au-dessus (« hold1 », « hold2 »…)
	for i in faces.size():
		if w.cliff.get("no_hold", false):
			break   # [1.56b] cheminée : ses prises sont posées par _add_chimney
		var hold := Vector2(face_tops[i] + CLIFF_HOLD_IN, tops[i] - CLIFF_HOLD_UP)
		_add_hold(hold)
		w.targets["hold%d" % (i + 1)] = hold


# Bordure de glace (même rendu que la piste) le long de `pts`.
func _add_edge(body: Node, pts: PackedVector2Array) -> void:
	if pts.size() < 2:
		return
	var edge := Line2D.new()
	edge.texture = preload("res://sprites/levels/tiles/tile_ice_up_long1.png")
	edge.texture_mode = Line2D.LINE_TEXTURE_TILE
	edge.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	edge.width = 64.0
	edge.position = Vector2(0, 28)   # comme la bordure de sol.tscn
	edge.points = pts
	body.add_child(edge)


# =============================================================================
#  [TUTO 1.55d] CHEMINÉE
# -----------------------------------------------------------------------------
#  Demande de l'équipe : avant la course, une paroi « style cheminée » où l'on
#  grimpe au grappin une fois à droite, une fois à gauche, deux fois, puis
#  une prise au bord du sommet de droite (5 prises en tout, choix de
#  l'équipe), un replat et la descente vers la course.
#  Construction (la piste continue dessous, aucun trou) :
#    - à gauche, un gros ROCHER suspendu (comme le plafond de l'atelier
#      grappin) : on glisse dessous (CHIMNEY_TUNNEL px de passage) pour
#      entrer dans la cheminée ; sa face droite est la paroi de gauche ;
#    - à droite, un grand MASSIF à paroi droite (_add_cliff, profil
#      WALL_PROFILE) avec sa prise au bord du sommet, son replat et sa descente ;
#    - entre les deux, `width` px : le couloir.
#  Les prises sont calculées DE BAS EN HAUT pour que chacune soit, depuis
#  l'endroit où Pinpouin arrive sous la précédente en tirant (CHIMNEY_HANG),
#  dans l'axe du grappin lancé sans viser (45° vers le haut, du côté où il
#  regarde) : c1 (droite) est dans l'axe depuis le sol du couloir, c2
#  (gauche) depuis sous c1, etc. ; c5 est la prise du sommet du massif, ce
#  qui fixe la hauteur du massif. Centres gardés dans w.targets (c1 à c5).
# =============================================================================
const CHIMNEY_R1_UP := 420.0          # hauteur de la 1re prise au-dessus du sol du couloir
const CHIMNEY_HANG := Vector2(60, 140) # où Pinpouin arrive sous une prise en tirant (x : vers le couloir)
const CHIMNEY_ROCK_W := 700.0         # largeur du rocher de gauche
const CHIMNEY_EMBED := 15.0           # [1.56b] centre des prises dans la paroi (px)
const CHIMNEY_EXIT_IN := 90.0         # [1.56b] prise de sortie : px après le bord du massif
const CHIMNEY_GALLERY_H := 380.0      # [1.56b] hauteur de la galerie de sortie
const CHIMNEY_GALLERY_L := 1000.0     # [1.56b] longueur du plafond après le bord du massif
const CHIMNEY_ROOF_T := 140.0         # [1.56b] épaisseur du plafond

func _add_chimney(w: Dictionary) -> void:
	var wid := float(w.chimney.width)
	var xl: float = w.chimney_x                 # paroi de gauche (face droite du rocher)
	var xr: float = xl + wid                     # paroi de droite (pied du massif)
	var floor_y := surface_y(xr)
	# [1.56b] retour de l'équipe : « les prises un peu plus DANS les murs, on
	# peut rester bloqué dedans ». Les boules dépassaient de 110 px dans le
	# couloir (Pinpouin pouvait se coincer entre une boule et la paroi d'en
	# face) : leur centre est maintenant CHIMNEY_EMBED px DANS la paroi, elles
	# ne dépassent plus que d'une quarantaine de px.
	var rx: float = xr + CHIMNEY_EMBED          # centre d'une prise de droite
	var lx: float = xl - CHIMNEY_EMBED          # centre d'une prise de gauche
	# prises de bas en haut (zigzag)
	var holds := []
	holds.append(Vector2(rx, floor_y - CHIMNEY_R1_UP))   # c1 : paroi de droite
	for k in 3:
		var right_side: bool = k % 2 == 1                   # c2 gauche, c3 droite, c4 gauche
		var prev: Vector2 = holds[holds.size() - 1]
		var hang: Vector2 = prev + Vector2(CHIMNEY_HANG.x if right_side else -CHIMNEY_HANG.x, CHIMNEY_HANG.y)
		var nx: float = rx if right_side else lx
		var d: float = absf(nx - hang.x)
		holds.append(Vector2(nx, hang.y - d))
	# [1.56b] SORTIE : une petite galerie couverte au sommet (demande de
	# l'équipe : « un point de hook à gauche et à droite à la sortie pour
	# s'ajuster, avec une petite galerie qui incite à aller à droite »).
	#  - le plafond de la galerie prolonge le rocher de gauche vers la droite,
	#    au-dessus du haut du massif (le sol de la galerie) ;
	#  - c5 (prise de DROITE de la sortie) est sous ce plafond, juste après le
	#    bord du massif, dans l'axe depuis sous c4 : en tirant, Pinpouin
	#    arrive au-dessus du sol de la galerie, il lâche et se pose ;
	#  - e0 (prise de GAUCHE de la sortie), sous le plafond au-dessus du
	#    couloir : pour s'ajuster si besoin ;
	#  - la galerie est ouverte à droite seulement : on ressort vers le
	#    replat et la descente, vers la course.
	var hang4: Vector2 = holds[3] + Vector2(CHIMNEY_HANG.x, CHIMNEY_HANG.y)
	var c5x: float = xr + CHIMNEY_EXIT_IN
	var c5 := Vector2(c5x, hang4.y - (c5x - hang4.x))
	var roof_under: float = c5.y - CHIMNEY_EMBED           # dessous du plafond (la prise y est encastrée)
	var top_r: float = roof_under + CHIMNEY_GALLERY_H        # sol de la galerie = haut du massif
	# massif de droite : paroi droite, sommet sans bosse, sans prise à lui
	w.cliff = {"at": 0, "steps": [floor_y - top_r], "profile": "wall", "dome": 0.0, "no_hold": true}
	w.cliff_x = xr
	_add_cliff(w)
	# rocher de gauche (suspendu, on passe dessous) + plafond de la galerie
	var roof_top: float = roof_under - CHIMNEY_ROOF_T
	var roof_end: float = xr + CHIMNEY_GALLERY_L
	var rock := PackedVector2Array()
	var x0 := xl - CHIMNEY_ROCK_W
	var tunnel := float(w.chimney.tunnel)
	var bx := xl
	while bx > x0:                                   # dessous : suit la piste
		rock.append(Vector2(bx, surface_y(bx) - tunnel))
		bx -= 70.0
	rock.append(Vector2(x0, surface_y(x0) - tunnel - 60.0))
	# face gauche rocheuse (penchée, quelques ressauts)
	var lh: float = (surface_y(x0) - tunnel - 60.0) - roof_top
	var left_face := [[90.0, 0.25], [150.0, 0.45], [120.0, 0.6], [230.0, 0.85], [300.0, 1.0]]
	for lf in left_face:
		rock.append(Vector2(x0 + float(lf[0]), surface_y(x0) - tunnel - 60.0 - lh * float(lf[1])))
	var top_edge := PackedVector2Array()
	var tx := x0 + 300.0
	while tx < roof_end - 60.0:                      # dessus du rocher et du plafond
		var pt := Vector2(tx, roof_top + coeff_pente * (tx - (x0 + 300.0)) * 0.3)
		rock.append(pt)
		top_edge.append(pt)
		tx += 100.0
	var end_top := Vector2(roof_end, rock[rock.size() - 1].y + 20.0)
	rock.append(end_top)                             # bout du plafond (arrondi)
	top_edge.append(end_top)
	rock.append(Vector2(roof_end + 20.0, (end_top.y + roof_under) * 0.5))
	rock.append(Vector2(roof_end - 20.0, roof_under + 10.0))
	rock.append(Vector2(xl, roof_under))             # dessous du plafond, vers la gauche
	var body := StaticBody2D.new()
	body.collision_layer = 2
	body.z_index = 5
	var col := CollisionPolygon2D.new()
	col.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	# [LISSAGE C² 1.71] collision lissée (SmoothCurve.gd : courbe limite C²,
	# au plus 1° d'un segment au suivant ; murs et coins nets gardés) ; le
	# dessin garde les points d'origine (écart de 1 à 3 px, invisible).
	col.polygon = SmoothCurve.smooth_closed(rock)
	body.add_child(col)
	var fill := Polygon2D.new()
	fill.color = Color(0.694118, 0.862745, 0.956863, 1)
	fill.polygon = rock
	body.add_child(fill)
	_add_edge(body, top_edge)
	add_child(body)
	# prises
	for k in 4:
		_add_hold(holds[k])
		w.targets["c%d" % (k + 1)] = holds[k]
	_add_hold(c5)
	w.targets["c5"] = c5
	var e0 := Vector2(xl + wid * 0.35, roof_under + CHIMNEY_EMBED)
	_add_hold(e0)
	w.targets["e0"] = e0
	w.chimney_left = xl
	w.chimney_right = xr
	w.chimney_roof = roof_under


# Une prise de falaise : boule de glace de HOLD_RADIUS px, centrée en `center`
# (calque 2 « ground » : le grappin s'y accroche). Dessin en code : disque
# du même bleu que la piste, bordure plus foncée (aucun nouvel asset).
func _add_hold(center: Vector2) -> void:
	var body := StaticBody2D.new()
	body.add_to_group("grapple_hold")   # [PILOTE AUTO 2.16] prises trouvées par ce groupe (bots)
	body.collision_layer = 2
	body.position = center
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = HOLD_RADIUS
	shape.shape = circle
	body.add_child(shape)
	var pts := PackedVector2Array()
	for i in 24:
		pts.append(Vector2.from_angle(TAU * i / 24.0) * HOLD_RADIUS)
	var fill := Polygon2D.new()
	fill.color = Color(0.694118, 0.862745, 0.956863, 1)   # même bleu que sol.tscn
	fill.polygon = pts
	body.add_child(fill)
	var rim := Line2D.new()
	rim.points = pts
	rim.closed = true
	rim.width = 8.0
	rim.default_color = Color(0.25, 0.55, 0.85, 1)        # bord bleu plus foncé
	body.add_child(rim)
	add_child(body)


## [TUTO 1.55] Bords des tremplins (x) entre x0 et x1 : invite « saute ! ».
func ramp_lips(x0: float, x1: float) -> Array:
	var out := []
	for rx in ramp_positions:
		if rx >= x0 and rx < x1:
			# [TUTO 2.10] chaque tremplin a sa hauteur (copies facilitées)
			var w := 2.0 * float(_ramp_h.get(rx, ramp_height)) / tan(deg_to_rad(ramp_lip_angle_deg))
			out.append(rx + w)
	return out


func _add_wall(pos: Vector2, size: Vector2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 2
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	shape.position = size * 0.5
	body.position = pos
	body.add_child(shape)
	add_child(body)
