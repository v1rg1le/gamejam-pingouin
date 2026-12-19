extends ParallaxBackground
# =============================================================================
#  VerticalParallax.gd — [NOUVEAU] parallax vertical propre pour les fonds
# -----------------------------------------------------------------------------
#  Problème d'origine : les ParallaxLayer avaient motion_scale.y = 1, donc les
#  fonds étaient "collés" au monde verticalement. Dès que le niveau descendait
#  ou montait de quelques milliers de pixels, les fonds sortaient de l'écran.
#  Mettre motion_scale.y à 0 les colle à l'écran, mais on perd toute
#  sensation de profondeur verticale.
#
#  Solution :
#   - L'horizontal reste EXACTEMENT géré comme avant par Godot (motion_scale.x).
#   - Le vertical est piloté ici : chaque plan se décale d'une fraction du
#     déplacement vertical de la caméra, proportionnelle à sa profondeur
#     (on réutilise motion_scale.x : 0.9 = plan proche, 0.7 = plan lointain),
#     ce qui conserve la perspective entre les plans.
#   - Ce décalage est "adouci" par une tangente hyperbolique (tanh) : il suit
#     la caméra sur les petits mouvements puis sature à `max_vertical_shift`.
#     Résultat : les fonds ne quittent JAMAIS l'écran, même après une chute
#     de 10 000 px, et le mouvement reste fluide (pas de butée brutale).
#   - Le cadrage de référence est celui que les graphistes avaient réglé dans
#     l'éditeur pour une caméra à la hauteur `reference_camera_y` (y = 0 par
#     défaut, là où les niveaux ont été dessinés). Avant, un niveau qui
#     démarrait plus haut (tremplin à y = -1600) n'affichait déjà aucun fond.
#   - Garde-fou : le plan le plus bas (glacier) ne remonte jamais au-dessus
#     du bas de l'écran, et le plan le plus haut ne descend jamais sous le haut
#     de l'écran -> on ne voit plus de "vide" gris sous le décor.
#   - Les fonds ignorent le zoom de la caméra adaptative (un paysage lointain
#     ne change pas de taille quand on dézoome), ce qui évite aussi de voir
#     leurs bords quand la caméra s'élargit.
#  Script à poser sur le nœud ParallaxBackground d'un niveau (déjà fait pour
#  tous les niveaux existants).
#
#  [FOND 1.8] (demande de l'équipe, 14/11 : « pas de coupure nette, une boucle
#  infinie qui suit les pentes et s'adapte à la forme du niveau ») :
#   1. BOUCLE HORIZONTALE INFINIE : chaque plan reçoit un motion_mirroring.x
#      égal à la largeur de son motif (largeur de l'image × échelle du sprite,
#      320 × 10 = 3200 px pour les fonds actuels). Godot répète alors le plan
#      à l'infini ; comme l'image est elle-même répétée (texture_repeat), le
#      raccord est invisible. Avant : chaque plan s'arrêtait au bout de sa
#      région (70 000 px), ce qui coupait le fond sur les niveaux longs
#      (ex. le tuto Bateau, vers x = 14 000).
#   2. LE FOND SUIT LES PENTES : la hauteur de référence n'est plus fixe. Elle
#      suit la caméra en douceur (moyenne glissante, follow_time ≈ 3 s) :
#        - sur une longue descente ou montée, le fond « accompagne » le niveau
#          et garde la même composition à l'écran (glacier en bas, ciel en
#          haut), au lieu de rester bloqué en butée ;
#        - sur les mouvements rapides (sauts, chutes, grappin), l'écart avec
#          cette référence donne toujours l'effet de profondeur entre les
#          plans (le proche bouge plus que le lointain).
#      follow_time = 0 revient à l'ancien comportement (référence fixe).
#   3. PLUS DE BORD NET EN HAUT ET EN BAS DES IMAGES : chaque image de fond
#      s'arrêtait sur une ligne droite (bas du ciel, bas des montagnes…). Dès
#      que le parallax décalait un peu les plans, on voyait ces coupures.
#      On PROLONGE donc chaque image, sans nouvel asset : la dernière ligne
#      entièrement opaque de l'image est étirée vers le bas (et, pour le plan
#      le plus lointain, la première ligne vers le haut). Ces prolongements
#      sont des Sprite2D enfants, dessinés DERRIÈRE l'image d'origine
#      (show_behind_parent), qui reste intacte. Les falaises du glacier se
#      prolongent ainsi naturellement vers le bas, le ciel vers le haut.
# =============================================================================

## Active le parallax vertical (sinon : fonds fixes verticalement à l'écran).
@export var vertical_parallax_enabled: bool = true
## Part du déplacement vertical de la caméra répercutée sur le plan le plus proche.
@export_range(0.0, 1.0) var vertical_strength: float = 0.15
## Décalage vertical maximum (px écran) du plan le plus proche.
@export var max_vertical_shift: float = 220.0
## Les fonds ne suivent pas le zoom de la caméra.
@export var ignore_zoom: bool = true
## Hauteur de caméra (monde) pour laquelle les fonds sont exactement à leur
## place "éditeur". Le décalage vertical est calculé par rapport à elle.
@export var reference_camera_y: float = 0.0
## [FOND 1.8] Temps (s) que met la référence verticale à rejoindre la caméra :
## le fond suit les pentes du niveau. 0 = référence fixe (ancien comportement).
@export var follow_time: float = 3.0
## [FOND 1.8] Boucle horizontale infinie des plans (motion_mirroring).
@export var infinite_horizontal: bool = true
## [FOND 1.8] Prolonge les images vers le haut / le bas (plus de bord net).
@export var extend_vertically: bool = true
## [FOND 1.9] Parallaxe « lisible » (retour de l'équipe sur la 1.8 : fond
## dégradé, « veines grises qui bougent à peine ») :
##  - les images sont agrandies de façon UNIFORME (×5 en largeur comme en
##    hauteur, au lieu de ×10 en largeur et ×5 en hauteur, qui étirait le
##    pixel-art en longues traînées horizontales) ;
##  - les vitesses de défilement suivent la profondeur réelle des plans : le
##    plus au fond (glacier) défile lentement, le plus en avant (montagnes)
##    plus vite. Avant, elles étaient de 0,7 à 0,9 : les fonds défilaient
##    presque aussi vite que la piste, sans effet de profondeur.
@export var readable_parallax: bool = true
## Vitesses de défilement, du plan le plus au fond au plus en avant.
@export var parallax_speeds: Array[float] = [0.2, 0.35, 0.5]
## Force de l'effet vertical en mode lisible (remplace vertical_strength).
@export_range(0.0, 1.0) var readable_vertical_strength: float = 0.3

## [FOND 1.8] Décalage (px écran) de toute la composition : > 0 la descend.
@export var anchor_offset: float = 0.0
## [FOND 1.8] Longueur des prolongements, en pixels de l'image d'origine
## (× l'échelle du sprite : 2000 × 5 = 10 000 px à l'écran).
@export var extension_rows: float = 2000.0

# --- [FOND 1.26] Mise en page « à la Alto's Odyssey » (lot 3, retour de Léo) ---
# Constat (captures sur Nice Slope, Spaghetti, Corridor) : les 3 images
# glissaient en hauteur à des vitesses différentes, et la grande bande sombre
# du bas de l'image des nuages apparaissait entre les montagnes et la brume
# (« bande noire » à bord droit) ; le cadrage calé sur le bas du glacier
# cachait aussi presque toutes les montagnes.
# Nouvelle mise en page (alto_layout = true) :
#  - COMPOSITION FIXE À L'ÉCRAN : chaque image est placée à une hauteur
#    choisie (en lignes de pixels de l'image, alto_rows) dans un écran de
#    180 lignes, centré verticalement ; le décor ne suit plus les pentes ;
#  - ORDRE DES PLANS : nuages au fond, glacier (brume + falaises) au milieu,
#    montagnes devant -> la brume passe au pied des montagnes et la bande
#    sombre des nuages reste cachée derrière ;
#  - ÉCHELLE ENTIÈRE ×4 (art_scale) : 180 lignes d'image = 720 px d'écran,
#    pixels nets, et tout le dessin tient à l'écran (nuages, sommets, brume,
#    falaises) ;
#  - à peine de mouvement vertical : un léger décalage selon la profondeur
#    pendant les sauts et les chutes (alto_vertical_strength, plafonné à
#    alto_max_shift px), qui revient en douceur (alto_follow_time) ;
#  - prolongements : ciel vers le haut (nuages), falaises vers le bas
#    (glacier) : jamais de vide, même sur un écran très haut ;
#  - légère « brume de profondeur » sur le plan le plus lointain (alto_haze).
# Aucune image n'est modifiée. alto_layout = false remet la version 1.9.
@export var alto_layout: bool = true
@export var art_scale: float = 4.0
## Ligne d'écran (sur 180) où se place le HAUT de chaque image.
## [FOND 1.69] glacier -100 -> -70 : passé DEVANT les montagnes, sa brume
## cachait presque tout ; 30 lignes plus bas, elle s'arrête au pied des
## montagnes (essai à -55 : la bande sombre du bas des nuages réapparaît).
@export var alto_rows := {"clouds": -10.0, "glacier": -70.0, "mountains": -78.0}
## Ordre d'affichage (z_index) : du plus lointain au plus proche.
## [FOND 1.69] Retour de l'équipe : « les montagnes, plus loin que le
## glacier, bougent plus vite que lui : ce devrait être l'inverse ». Le
## glacier (brume + falaises, en bas de l'écran) est le plan le plus PROCHE :
## il passe maintenant DEVANT les montagnes (sa brume au pied des montagnes)
## et va le plus vite. (1.26 : montagnes devant, -120, glacier -123.)
@export var alto_z := {"clouds": -126, "mountains": -123, "glacier": -120}
## [FOND 1.69] Vitesse horizontale de chaque plan (1 = avance avec le
## terrain, 0 = collé à l'écran), du plus lointain au plus proche. Avant, la
## vitesse était donnée selon l'ordre d'affichage (parallax_speeds), ce qui
## donnait aux montagnes la vitesse du premier plan.
@export var alto_speeds := {"clouds": 0.2, "mountains": 0.35, "glacier": 0.5}
@export var alto_vertical_strength: float = 0.06
@export var alto_max_shift: float = 40.0
@export var alto_follow_time: float = 0.8
@export_range(0.0, 1.0) var alto_haze: float = 0.12
const ALTO_SCREEN_ROWS := 180.0
# -----------------------------------------------------------------------------
# [FOND 1.74] « Thalès complet » : le dézoom est une caméra qui RECULE
# -----------------------------------------------------------------------------
# Retour de l'équipe : « là où on glisse, ça va encore moins vite que le
# glacier du fond ; plus on s'éloigne, plus les couches doivent aller
# lentement : c'est Thalès, non ? ». Oui : en perspective, un objet à la
# distance Z se déplace à l'écran de f·T/Z quand la caméra se décale de T
# (théorème de Thalès) : vitesse à l'écran ∝ 1 / distance.
# Le bug : les fonds ignoraient le zoom de la caméra (scroll_ignore_camera_zoom)
# pour garder leur taille, donc aussi pour leur VITESSE, alors que la piste,
# elle, ralentit à l'écran quand on dézoome. Au zoom 0,4 (trous, cavernes) la
# piste défilait à 0,4 et le glacier toujours à 0,5 : il passait devant.
# Correction (choix B de l'équipe) : le dézoom est traité comme une caméra
# qui recule d'une distance D (piste à la distance 1, glacier 2, montagnes
# ~2,9, nuages 5 : Z = 1 / alto_speeds). Au zoom z de la caméra :
#     D = 1 / z - 1          (la piste est vue z fois plus petite)
#     taille d'un plan  = Z / (Z + D)   (1 au zoom normal)
#     vitesse à l'écran = 1 / (Z + D)   par pixel de déplacement de la caméra
# Au zoom 0,33 : piste ×0,33, glacier ×0,5, montagnes ×0,59, nuages ×0,71 ;
# l'ordre des vitesses (piste > glacier > montagnes > nuages) est TOUJOURS
# respecté. Les plans rétrécissent vers le centre de l'écran (point de
# fuite) ; leurs prolongements (ciel en haut, falaises en bas) évitent tout
# vide. Le défilement est cumulé image par image (pas recalculé à partir de
# la position absolue de la caméra, sinon le fond sauterait quand le zoom
# change). Les images ne sont pas modifiées, seulement leur échelle à l'écran.
## [FOND 1.74] false = comportement 1.73 (vitesse fixe, taille fixe).
@export var thales_dolly: bool = true
## [FOND 1.74] Zoom de la caméra qui correspond à la vue « normale » (1.0).
@export var dolly_reference_zoom: float = 1.0
## [FOND 1.74] Ligne d'HORIZON (sur 180) : point de fuite vers lequel les plans
## rétrécissent quand la caméra recule (pied des montagnes = haut de la brume
## du glacier). Avec le centre de l'écran comme point de fuite, le bas sombre
## des nuages apparaissait entre les montagnes et la brume.
@export var dolly_horizon_row: float = 75.0
var _alto_dist := {}         # ParallaxLayer -> distance Z (piste = 1)
var _alto_scroll := {}       # ParallaxLayer -> défilement cumulé (px, échelle 1)
var _alto_period := {}       # ParallaxLayer -> période de l'image (px, échelle 1)
var _alto_last_cx = null     # centre de la vue (monde), image précédente
var _dolly_root: Node2D = null   # [FOND 1.74] porte les images (repère = écran)
var _alto_sprites := {}      # ParallaxLayer -> [Sprite2D, nom, profondeur 0..1]
var _alto_follow = null

var _follow_y = null         # [FOND 1.8] hauteur de caméra moyenne (suit les pentes)

var _ref_cam_y = null        # = reference_camera_y (gardé en variable pour lisibilité)
var _base_offsets := {}      # ParallaxLayer -> motion_offset.y d'origine
var _orig_y := {}            # ParallaxLayer -> position.y d'origine (éditeur)
var _bounds := {}            # ParallaxLayer -> Rect2 du sprite dans le repère du plan
var _bottom_layer = null     # plan dont le bas est le plus bas (sert de "sol" du décor)
var _top_layer = null        # plan dont le haut est le plus haut (ciel)


func _ready() -> void:
	scroll_ignore_camera_zoom = ignore_zoom
	if alto_layout:
		_setup_alto()   # [FOND 1.26]
		return
	if readable_parallax:
		_apply_readable_parallax()   # [FOND 1.9] avant toute mesure
	for child in get_children():
		if child is ParallaxLayer:
			_base_offsets[child] = child.motion_offset.y
			# [MIGRATION GODOT 4.7] la répétition de texture n'est plus une option
			# d'import mais une propriété du nœud : sans elle, les fonds (région de
			# 7000 px sur une image de 320 px) s'affichaient étirés / tronqués.
			child.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			# Position "éditeur" du plan : si la caméra a déjà fait défiler le
			# fond avant ce _ready (joueur placé dans la scène), on retire ce défilement.
			_orig_y[child] = child.position.y - (scroll_offset.y + scroll_base_offset.y) * child.motion_scale.y - child.motion_offset.y
			_bounds[child] = _layer_bounds(child)
			# Le vertical est désormais calculé dans _process()
			child.motion_scale.y = 0.0
			# [FOND 1.8] boucle horizontale infinie
			if infinite_horizontal:
				var period := _layer_period(child)
				if period > 0.0:
					child.motion_mirroring.x = period
	# [FOND 1.8] prolongements haut / bas (après le calcul des _bounds d'origine)
	if extend_vertically:
		_extend_all()
	# Repère les plans extrêmes (bas / haut) pour le garde-fou anti-vide
	for layer in _bounds:
		var r: Rect2 = _bounds[layer]
		if r.size == Vector2.ZERO:
			continue
		if _bottom_layer == null or _orig_y[layer] + r.end.y > _orig_y[_bottom_layer] + _bounds[_bottom_layer].end.y:
			_bottom_layer = layer
		if _top_layer == null or _orig_y[layer] + r.position.y < _orig_y[_top_layer] + _bounds[_top_layer].position.y:
			_top_layer = layer


# [FOND 1.9] Échelle uniforme + vitesses de défilement selon la profondeur.
# L'ordre de profondeur est celui des z_index des images (glacier -126 au fond,
# nuages -123, montagnes -120 devant), pas l'ordre dans l'arbre.
func _apply_readable_parallax() -> void:
	var layers := []
	for child in get_children():
		if child is ParallaxLayer:
			var spr = null
			for c in child.get_children():
				if c is Sprite2D:
					spr = c
					break
			layers.append([spr.z_index if spr != null else 0, child, spr])
	layers.sort_custom(func(a, b): return a[0] < b[0])
	for i in layers.size():
		var layer: ParallaxLayer = layers[i][1]
		var spr = layers[i][2]
		layer.motion_scale.x = parallax_speeds[mini(i, parallax_speeds.size() - 1)]
		if spr != null and absf(spr.scale.x) != absf(spr.scale.y):
			spr.scale.x = signf(spr.scale.x) * absf(spr.scale.y)
	vertical_strength = readable_vertical_strength


# [FOND 1.8] Prolonge les images de fond. L'ordre d'affichage des plans est
# donné par leur z_index (dans les niveaux : glacier -126 au fond, nuages -123,
# montagnes -120 devant), pas par leur ordre dans l'arbre :
#  - chaque image dont la RÉGION coupe le dessin en ligne droite (ex. le bas
#    des nuages, coupé à la ligne 180 alors que le dessin s'arrête à 200 par
#    un bord ondulé) retrouve son bord naturel : la région est agrandie
#    jusqu'au bout du dessin, sans rien déplacer à l'écran ;
#  - une image qui touche son bord HAUT par une ligne pleine (le ciel) est
#    prolongée vers le haut avec sa couleur dominante ;
#  - le plan le plus au fond (le glacier) est prolongé vers le bas (sa
#    dernière ligne étirée : les falaises continuent) et vers le haut
#    (couleur de sa brume), pour qu'aucun vide n'apparaisse jamais derrière.
func _extend_all() -> void:
	var sprites := []
	for layer in _base_offsets:
		for c in layer.get_children():
			if c is Sprite2D and c.texture != null:
				sprites.append(c)
	if sprites.is_empty():
		return
	var back: Sprite2D = sprites[0]
	for spr in sprites:
		if spr.z_index < back.z_index:
			back = spr
	for spr in sprites:
		_extend_sprite(spr, spr == back)


func _extend_sprite(spr: Sprite2D, is_back: bool) -> void:
	var img: Image = spr.texture.get_image()
	if img == null:
		return
	if img.is_compressed():
		img = img.duplicate()
		img.decompress()
	var w := img.get_width()
	var h := img.get_height()
	if not spr.region_enabled:
		return
	var used := img.get_used_rect()          # lignes réellement dessinées
	var reg: Rect2 = spr.region_rect
	# 1. Région coupée en plein dessin -> on la rallonge jusqu'au bord du dessin
	#    (seulement dans l'image, sans répétition verticale)
	if reg.end.y < used.end.y and reg.end.y > used.position.y:
		var grow := used.end.y - reg.end.y
		reg.size.y += grow
		spr.region_rect = reg
		if spr.centered:
			spr.position.y += grow * 0.5 * spr.scale.y   # le haut reste au même endroit
	if reg.position.y > used.position.y and reg.position.y < used.end.y:
		var grow_up := reg.position.y - used.position.y
		reg.position.y -= grow_up
		reg.size.y += grow_up
		spr.region_rect = reg
		if spr.centered:
			spr.position.y -= grow_up * 0.5 * spr.scale.y
	var rect: Rect2 = spr.get_rect()
	# lignes de l'image affichées par la région
	var r0 := clampi(int(ceil(reg.position.y)), 0, h - 1)
	var r1 := clampi(int(floor(reg.end.y)) - 1, 0, h - 1)
	var top_row := -1
	var bottom_row := -1
	for r in range(r0, r1 + 1):
		if _row_opaque(img, r):
			if top_row < 0:
				top_row = r
			bottom_row = r
	# 2. Vers le haut : si l'image touche son haut par une ligne pleine (ciel),
	#    ou pour le plan du fond (couleur de la 1re ligne pleine)
	if top_row >= 0 and (top_row <= used.position.y + 1 or is_back):
		_add_extension(spr, reg, top_row, rect.position.y + (top_row - reg.position.y), false, rect, img)
	# 3. Vers le bas : plan du fond uniquement (sinon il cacherait les plans
	#    situés derrière lui)
	if is_back and bottom_row >= 0:
		_add_extension(spr, reg, bottom_row, rect.position.y + (bottom_row + 1 - reg.position.y), true, rect, img)


## [FOND 1.75] `rows` : longueur du prolongement en lignes d'image (-1 =
## extension_rows, comme avant). Sert à garder un court raccord bleu au-dessus
## des nuages quand le ciel lointain est affiché derrière.
func _add_extension(spr: Sprite2D, reg: Rect2, row: int, edge_y: float, downward: bool, rect: Rect2, img: Image, rows: float = -1.0) -> void:
	var n_rows: float = extension_rows if rows < 0.0 else rows
	var ext := Sprite2D.new()
	ext.name = "Prolongement" + ("Bas" if downward else "Haut")
	ext.texture = spr.texture
	ext.centered = false
	ext.region_enabled = true
	# [FOND 1.9] un seul pixel de la couleur dominante de la ligne, étiré : un
	# aplat uni. (En 1.8, la ligne entière était étirée vers le bas : ça
	# faisait les longues « veines grises » verticales signalées par l'équipe.)
	var x := _dominant_pixel_x(img, row)
	ext.region_rect = Rect2(x, row, 1, 1)
	ext.scale = Vector2(reg.size.x, n_rows)
	ext.position = Vector2(rect.position.x, edge_y - (0.0 if downward else n_rows))
	ext.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	ext.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ext.show_behind_parent = true   # l'image d'origine reste dessinée par-dessus
	spr.add_child(ext)


func _dominant_pixel_x(img: Image, r: int) -> int:
	var counts := {}
	var first := {}
	for x in img.get_width():
		var c := img.get_pixel(x, r)
		counts[c] = counts.get(c, 0) + 1
		if not first.has(c):
			first[c] = x
	var best = null
	for c in counts:
		if best == null or counts[c] > counts[best]:
			best = c
	return first[best]


func _row_opaque(img: Image, r: int) -> bool:
	for x in img.get_width():
		if img.get_pixel(x, r).a < 0.99:
			return false
	return true


# [FOND 1.8] Largeur (px du plan) après laquelle le motif se répète : largeur de
# l'image × échelle si l'image est répétée dans la région du sprite, sinon
# largeur du sprite entier. 0 si le plan n'a pas d'image.
func _layer_period(layer: Node) -> float:
	for c in layer.get_children():
		if c is Sprite2D and c.texture != null:
			var tex_w: float = c.texture.get_size().x
			var reg_w: float = c.region_rect.size.x if c.region_enabled else tex_w
			var w: float = tex_w if reg_w > tex_w else reg_w
			return absf(w * c.scale.x)
	return 0.0


# Rectangle (dans le repère du ParallaxLayer) réellement VISIBLE de ses Sprite2D :
# on ignore les lignes transparentes de l'image (ex. le haut de
# Background_glacier.png est vide), sinon le garde-fou croirait le bas de
# l'écran couvert alors qu'on y voit le vide.
func _layer_bounds(layer: Node) -> Rect2:
	var rect := Rect2()
	var first := true
	for c in layer.get_children():
		if c is Sprite2D and c.texture != null:
			var tex_size: Vector2 = c.texture.get_size()
			var used := Rect2(Vector2.ZERO, tex_size)
			var img: Image = c.texture.get_image()
			if img != null:
				used = Rect2(img.get_used_rect())
			var reg: Rect2 = c.region_rect if c.region_enabled else Rect2(Vector2.ZERO, tex_size)
			var y0: float = max(reg.position.y, used.position.y)
			var y1: float = min(reg.end.y, used.end.y)
			if y1 <= y0:
				continue
			var full: Rect2 = c.get_rect()  # rectangle local du sprite (taille de la région)
			var visible_local := Rect2(full.position.x, full.position.y + (y0 - reg.position.y), full.size.x, y1 - y0)
			var r: Rect2 = c.transform * visible_local
			rect = r if first else rect.merge(r)
			first = false
	return rect


func _process(_delta: float) -> void:
	if alto_layout:
		_process_alto(_delta)   # [FOND 1.26]
		return
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var center_y: float = cam.get_screen_center_position().y
	var half_h: float = get_viewport().get_visible_rect().size.y * 0.5
	if _ref_cam_y == null:
		_ref_cam_y = reference_camera_y

	# [FOND 1.8] la référence suit la caméra en douceur (le fond suit les pentes)
	if _follow_y == null:
		_follow_y = center_y
	if follow_time > 0.0:
		_follow_y = lerpf(_follow_y, center_y, 1.0 - exp(-_delta / follow_time))
	var dy: float = center_y - (_follow_y if follow_time > 0.0 else _ref_cam_y)  # > 0 : la caméra est descendue
	var offsets := {}
	for layer in _base_offsets:
		# Décalage qui reproduit le cadrage "éditeur" quand la caméra est à la
		# hauteur de référence (avec motion_scale.y = 1, le plan était placé
		# à -haut_de_la_caméra).
		var offset_y: float = half_h - _ref_cam_y
		if vertical_parallax_enabled:
			var depth: float = clamp(layer.motion_scale.x, 0.05, 1.0)  # proche ~0.9, loin ~0.7
			var limit: float = max_vertical_shift * depth
			var raw: float = -dy * vertical_strength * depth
			offset_y += limit * tanh(raw / limit)  # douce saturation
		offsets[layer] = offset_y

	# Garde-fou anti-vide : même correction pour tous les plans (la
	# composition et la perspective entre plans restent intactes).
	var correction := 0.0
	var view_h := half_h * 2.0
	if extend_vertically and _bottom_layer != null:
		# [FOND 1.8] composition FIXE à l'écran : le bas de l'image du glacier
		# (plan le plus bas) est calé sur le bas de l'écran — c'est la mise en
		# page que le garde-fou produisait déjà la plupart du temps. Les plans
		# gardent leur disposition d'origine entre eux ; seul l'écart caméra /
		# référence (sauts, chutes) les fait bouger, chacun selon sa profondeur.
		# Les images étant prolongées, ces mouvements ne montrent jamais de bord.
		var b = _bottom_layer
		var anchor: float = view_h - (_base_offsets[b] + (half_h - _ref_cam_y) + _orig_y[b] + _bounds[b].end.y) + anchor_offset
		for layer in offsets:
			layer.motion_offset.y = _base_offsets[layer] + offsets[layer] + anchor
		return
	if _bottom_layer != null:
		var bottom: float = _base_offsets[_bottom_layer] + offsets[_bottom_layer] + _orig_y[_bottom_layer] + _bounds[_bottom_layer].end.y
		if bottom < view_h:
			correction = view_h - bottom          # on redescend le décor
	if correction == 0.0 and _top_layer != null:
		var top: float = _base_offsets[_top_layer] + offsets[_top_layer] + _orig_y[_top_layer] + _bounds[_top_layer].position.y
		if top > 0.0:
			correction = -top                     # on remonte le décor
	for layer in offsets:
		layer.motion_offset.y = _base_offsets[layer] + offsets[layer] + correction



# --- [FOND 1.26] Mise en page « à la Alto » ------------------------------------
func _alto_name(spr: Sprite2D) -> String:
	var path: String = spr.texture.resource_path.get_file().to_lower()
	for key in alto_rows:
		if path.contains(key):
			return key
	return ""


func _setup_alto() -> void:
	var found := []
	for layer in get_children():
		if not layer is ParallaxLayer:
			continue
		layer.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		for c in layer.get_children():
			if c is Sprite2D and c.texture != null:
				var key := _alto_name(c)
				if key != "":
					found.append([layer, c, key])
				break
	# vitesse horizontale selon la profondeur (du plus lointain au plus proche)
	found.sort_custom(func(a, b): return alto_z[a[2]] < alto_z[b[2]])
	for i in found.size():
		var layer: ParallaxLayer = found[i][0]
		var spr: Sprite2D = found[i][1]
		var key: String = found[i][2]
		var h: float = spr.texture.get_size().y
		# image entière en hauteur (lignes 0..h), répétée en largeur comme avant
		spr.region_enabled = true
		spr.region_rect = Rect2(spr.region_rect.position.x, 0.0, spr.region_rect.size.x, h)
		spr.centered = false
		spr.scale = Vector2(signf(spr.scale.x) * art_scale, art_scale)
		spr.position = Vector2(spr.position.x, 0.0)
		spr.z_index = alto_z[key]
		# [FOND 1.69] vitesse selon la PROFONDEUR du plan (alto_speeds), plus
		# selon son rang d'affichage
		var spd: float = alto_speeds.get(key, parallax_speeds[mini(i, parallax_speeds.size() - 1)])
		layer.motion_scale = Vector2(spd, 0.0)
		if thales_dolly:
			# [FOND 1.74] défilement horizontal calculé ici (voir l'en-tête) :
			# la bande de l'image (région de 7000 px × art_scale, répétée par la
			# texture) couvre largement l'écran. L'image quitte son
			# ParallaxLayer pour un simple nœud placé en coordonnées d'écran
			# (_dolly_root) : le ParallaxBackground recalculait la place de ses
			# plans à chaque mouvement de caméra selon le zoom, après notre
			# placement, et l'image tremblait / se décalait au dézoom.
			_alto_dist[layer] = 1.0 / maxf(spd, 0.01)
			_alto_period[layer] = _layer_period(layer)
			_alto_scroll[layer] = 0.0
			layer.motion_scale = Vector2.ZERO
			layer.motion_mirroring = Vector2.ZERO
			if _dolly_root == null:
				_dolly_root = Node2D.new()
				_dolly_root.name = "DollyPlans"
				# la répétition de texture était héritée du ParallaxLayer
				_dolly_root.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
				add_child(_dolly_root)
			spr.reparent(_dolly_root, false)
		elif infinite_horizontal:
			var period := _layer_period(layer)
			if period > 0.0:
				layer.motion_mirroring.x = period
		var depth: float = float(i + 1) / float(found.size())   # 0 = loin, 1 = proche
		_alto_sprites[layer] = [spr, key, depth]
		var img: Image = spr.texture.get_image()
		if img != null and img.is_compressed():
			img = img.duplicate()
			img.decompress()
		if img == null:
			continue
		var used := img.get_used_rect()
		var reg: Rect2 = spr.region_rect
		var rect: Rect2 = spr.get_rect()
		# prolongements : ciel vers le haut (nuages), falaises vers le bas (glacier)
		if key == "clouds":
			# [LUNE 2.38] on retient le haut du dessin des nuages : la lune se
			# place juste au-dessus (voir clouds_top_screen_y et SkyStars)
			_clouds_spr = spr
			_clouds_top_local = rect.position.y + used.position.y
			# [FOND 1.75] avec un ciel lointain, plus d'aplat bleu au-dessus des
			# nuages : le ciel lointain le remplace. Son bas (SKY_JOIN_ROWS
			# lignes de la couleur du haut des nuages) passe DERRIÈRE les nuages :
			# quand les deux plans glissent l'un par rapport à l'autre (dézoom,
			# sauts), c'est lui qui apparaît, jamais un vide.
			var sky_tex := _theme_texture(Settings.BG_SKY_THEMES, Settings.sky_theme())   # [RÈGLES 1.90] thème imposé par le niveau ?
			if sky_tex == null:
				_add_extension(spr, reg, used.position.y, rect.position.y + used.position.y, false, rect, img)
			# brume de profondeur : le plan le plus lointain tire vers le ciel
			spr.modulate = Color(1, 1, 1).lerp(Color(0.80, 0.86, 1.0), alto_haze)
			if sky_tex != null:
				_add_far_sky(spr, reg, rect.position.y + used.position.y, sky_tex)
		elif key == "glacier":
			# [FOND 1.75] bas du glacier dessiné (thème choisi dans les options)
			# au lieu de l'aplat ; l'aplat continue ensuite sous la nouvelle image
			var low_tex := _theme_texture(Settings.BG_GLACIER_THEMES, Settings.glacier_theme())   # [RÈGLES 1.90]
			if low_tex != null:
				_add_glacier_bottom(spr, reg, rect.position.y + used.end.y, low_tex)
			else:
				_add_extension(spr, reg, used.end.y - 1, rect.position.y + used.end.y, true, rect, img)


# --- [LUNE 2.38] Haut des nuages à l'écran ---------------------------------------
# Demande de l'équipe (19/12) : « la lune dans la nuit, mets-la au-dessus des
# nuages sur l'axe des y, et en profondeur la lune doit passer derrière les
# nuages ». La lune (SkyStars) lit ici où est le haut du dessin des nuages à
# l'écran, à chaque image (il bouge avec le zoom, les sauts et les chutes).
var _clouds_spr: Sprite2D = null   ## image des nuages (fond « Thalès »)
var _clouds_top_local := 0.0       ## haut du dessin des nuages, dans le repère de l'image


## Hauteur à l'écran (px) du haut du dessin des nuages, ou NAN si inconnue
## (fond sans image de nuages : la lune garde alors son ancienne place).
func clouds_top_screen_y() -> float:
	if _clouds_spr == null or not is_instance_valid(_clouds_spr):
		return NAN
	return (_clouds_spr.get_global_transform_with_canvas() * Vector2(0.0, _clouds_top_local)).y


# --- [FOND 1.75] Thèmes du fond : bas du glacier et ciel lointain --------------
# Demande de l'équipe (27/11) : « continue le glacier plus bas » et « au-dessus
# des nuages, un plan encore beaucoup plus loin : le ciel, voire les étoiles ».
# Les trois propositions de chaque ont été gardées comme thèmes au choix
# (Settings.BG_GLACIER_THEMES / BG_SKY_THEMES, onglet Affichage des options).
## Lignes du bas du ciel lointain cachées derrière les nuages (son bas a la
## couleur du haut des nuages : il sert de raccord quand les plans glissent).
const SKY_JOIN_ROWS := 30.0
## Distance du ciel lointain (piste = 1, nuages = 5) : il défile deux fois
## moins vite que les nuages (Thalès : vitesse ∝ 1 / distance).
@export var far_sky_distance: float = 10.0


## Image du thème `index` (null pour « D'origine » ou si l'image manque).
func _theme_texture(themes: Array, index: int) -> Texture2D:
	if index <= 0 or index >= themes.size():
		return null
	var path: String = themes[index][1]
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path)


## Pose l'image du bas du glacier juste sous les falaises (enfant de l'image
## du glacier : elle suit exactement sa place, sa taille et son défilement).
## La 1re ligne de la nouvelle image continue la dernière ligne des falaises
## (elle a été générée à partir d'elle). Sous la nouvelle image, l'aplat de
## sa dernière ligne (très sombre) prend le relais : jamais de vide.
func _add_glacier_bottom(spr: Sprite2D, reg: Rect2, edge_y: float, tex: Texture2D) -> void:
	var low := Sprite2D.new()
	low.name = "BasDuGlacier"
	low.texture = tex
	low.centered = false
	low.region_enabled = true
	var th: float = tex.get_size().y
	# même départ horizontal que la région du glacier : les colonnes de glace
	# (crevasses, reflets) tombent pile sous celles des falaises
	low.region_rect = Rect2(reg.position.x, 0.0, reg.size.x, th)
	low.position = Vector2(spr.get_rect().position.x, edge_y)
	low.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	low.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.add_child(low)
	var img: Image = tex.get_image()
	if img != null and img.is_compressed():
		img = img.duplicate()
		img.decompress()
	if img != null:
		var lrect: Rect2 = low.get_rect()
		_add_extension(low, low.region_rect, int(th) - 1, lrect.position.y + th, true, lrect, img)


## Ajoute le ciel lointain AU-DESSUS des nuages, comme un plan à part, plus
## loin que tous les autres (far_sky_distance) : il a sa propre taille et sa
## propre vitesse dans le fond « Thalès » (voir _process_alto). Au-dessus de
## l'image, l'aplat de sa 1re ligne (bleu nuit) monte à l'infini.
func _add_far_sky(clouds_spr: Sprite2D, clouds_reg: Rect2, clouds_top_y: float, tex: Texture2D) -> void:
	var th: float = tex.get_size().y
	var sky := Sprite2D.new()
	sky.name = "CielLointain"
	sky.texture = tex
	sky.centered = false
	sky.region_enabled = true
	sky.region_rect = Rect2(0.0, 0.0, clouds_reg.size.x, th)
	sky.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	sky.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sky.z_index = int(alto_z["clouds"]) - 1          # derrière les nuages
	# brume un peu plus forte que les nuages : c'est le plan le plus lointain
	sky.modulate = Color(1, 1, 1).lerp(Color(0.80, 0.86, 1.0), alto_haze * 1.5)
	var img: Image = tex.get_image()
	if img != null and img.is_compressed():
		img = img.duplicate()
		img.decompress()
	if thales_dolly and _dolly_root != null:
		# plan à part : une couche vide sert de « clé » dans les tables du fond
		var key_layer := ParallaxLayer.new()
		key_layer.name = "CielLointain"
		key_layer.motion_scale = Vector2.ZERO
		add_child(key_layer)
		sky.scale = Vector2(art_scale, art_scale)
		_dolly_root.add_child(sky)
		_alto_dist[key_layer] = maxf(far_sky_distance, 1.0)
		_alto_period[key_layer] = tex.get_size().x * art_scale
		_alto_scroll[key_layer] = 0.0
		# le bas de l'image touche le haut du dessin des nuages
		alto_rows["ciel_lointain"] = float(alto_rows["clouds"]) + clouds_top_y - th + SKY_JOIN_ROWS
		_alto_sprites[key_layer] = [sky, "ciel_lointain", 0.0]   # profondeur 0 : ne bouge pas en hauteur
	else:
		# fond sans « Thalès » : simple enfant des nuages, posé au-dessus d'eux
		sky.position = Vector2(clouds_spr.get_rect().position.x, clouds_top_y - th + SKY_JOIN_ROWS)
		sky.z_index = 0
		sky.z_as_relative = true
		sky.show_behind_parent = true
		clouds_spr.add_child(sky)
	if img != null:
		_add_extension(sky, sky.region_rect, 0, 0.0, false, sky.get_rect(), img)


# --- [FOND 1.76] Le fond suit les grands sauts et les chutes ---------------------
# Demande de l'équipe (27/11) : « faire glisser le fond quand Pinpouin monte ou
# descend beaucoup : le ciel apparaît en haut d'un grand saut, le glacier en
# bas d'une chute ». Jusqu'ici la composition restait fixe à l'écran (1.26).
# Principe : on mémorise la hauteur de la caméra « au sol » (référence) ; elle
# rejoint vite la caméra tant que Pinpouin glisse (slide_ground_time), et très
# lentement quand il est en l'air ou au grappin (slide_air_time). L'écart
# caméra / référence = hauteur gagnée ou perdue depuis le dernier appui. Toute
# la composition (ciel, nuages, montagnes, glacier) glisse alors D'UN SEUL
# BLOC à l'écran, comme un plan lointain (Thalès : écart / (distance + recul
# de la caméra)) :
#   - saut vers le haut -> le fond descend, le ciel lointain apparaît ;
#   - chute -> le fond monte, le bas du glacier apparaît.
# Un seul bloc : les plans ne se séparent pas entre eux (sinon on reverrait la
# « bande noire » du bas des nuages entre les montagnes et la brume, 1.26).
# Glissement plafonné en douceur (tanh) à slide_max_frac de la hauteur
# d'écran. Une longue descente AU SOL ne fait presque rien bouger (la
# référence suit). Option « Le fond suit les sauts et les chutes »
# (Settings.bg_follow_jumps, onglet Affichage) ; coupée = composition fixe.
## [FOND 1.76] Force du glissement : px d'écran par px de hauteur, divisés
## par (slide_distance + recul de la caméra).
@export var slide_strength: float = 1.0
## [FOND 1.76] Distance « vue » du bloc du fond (3 = comme les montagnes) :
## au zoom normal, 1000 px de saut font glisser le fond de ~330 px.
@export var slide_distance: float = 3.0
## [FOND 1.76] Temps (s) pour que la référence rejoigne la caméra au sol / en l'air.
@export var slide_ground_time: float = 0.5
@export var slide_air_time: float = 2.5
## [FOND 1.76] Écart de hauteur (px du monde) ignoré : seules les GRANDES
## chutes font glisser le fond (sur Nice Slope, en l'air les 3/4 du temps en
## descendant, il restait sinon décalé en permanence).
@export var slide_dead_zone: float = 700.0
## [FOND 1.76] Même chose vers le haut (sauts), plus petit.
@export var slide_dead_zone_up: float = 200.0
## [FOND 1.76] Glissement plus fort vers le haut (montées courtes).
@export var slide_up_boost: float = 1.6
## [FOND 1.76] Glissement maximum, en part de la hauteur d'écran.
@export_range(0.0, 1.0) var slide_max_frac: float = 0.6
var _slide_ref = null        # hauteur de référence de la caméra (monde)
var _slide_last_cy = null    # hauteur de la caméra à l'image précédente
var _slide_player = null     # le pingouin (pour savoir s'il touche le sol)
var _slide := 0.0            # glissement actuel du fond (px d'écran, > 0 = vers le bas)


## [FOND 1.76] Calcule le glissement du fond (voir l'en-tête ci-dessus).
func _update_slide(cam: Camera2D, delta: float, d: float, view_h: float) -> float:
	if cam == null or not Settings.bg_follow_jumps:
		_slide_ref = null
		return 0.0
	var cy: float = cam.get_screen_center_position().y
	# téléportation (réapparition, début de niveau) : on repart de là
	if _slide_ref == null or (_slide_last_cy != null and absf(cy - _slide_last_cy) > 1500.0):
		_slide_ref = cy
	_slide_last_cy = cy
	if _slide_player == null or not is_instance_valid(_slide_player):
		_slide_player = get_tree().get_first_node_in_group("player")
	var grounded := true
	if _slide_player != null and "is_on_ground" in _slide_player:
		grounded = _slide_player.is_on_ground
	var tau: float = slide_ground_time if grounded else slide_air_time
	_slide_ref = lerpf(_slide_ref, cy, 1.0 - exp(-delta / maxf(tau, 0.01)))
	# > 0 : la caméra est AU-DESSUS de sa référence (grand saut) -> fond vers le bas
	var gained: float = _slide_ref - cy
	# zone morte : les petits sauts et les descentes ordinaires ne bougent
	# pas le fond (sinon, sur Nice Slope, en l'air les 3/4 du temps, il
	# restait décalé en permanence)
	# Les montées sont plus rares et plus courtes que les chutes : zone morte
	# plus petite et glissement plus fort vers le haut (on veut voir le ciel
	# au sommet d'un grand saut).
	if gained > 0.0:
		gained = maxf(gained - slide_dead_zone_up, 0.0) * slide_up_boost
	else:
		gained = minf(gained + slide_dead_zone, 0.0)
	var raw: float = gained * slide_strength / maxf(slide_distance + d, 0.2)
	var cap: float = maxf(slide_max_frac * view_h, 1.0)
	return cap * tanh(raw / cap)


func _process_alto(delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	var view_h: float = get_viewport().get_visible_rect().size.y
	# composition de 180 lignes × art_scale, centrée verticalement
	var top: float = (view_h - ALTO_SCREEN_ROWS * art_scale) * 0.5
	# léger mouvement vertical pendant les sauts / chutes, qui revient tout seul
	var dy := 0.0
	if cam != null:
		var cy: float = cam.get_screen_center_position().y
		if _alto_follow == null:
			_alto_follow = cy
		_alto_follow = lerpf(_alto_follow, cy, 1.0 - exp(-delta / maxf(alto_follow_time, 0.01)))
		dy = cy - _alto_follow
	# [FOND 1.74] recul de la caméra (D) et déplacement horizontal de la vue
	var view: Vector2 = get_viewport().get_visible_rect().size
	var d := 0.0
	var dx := 0.0
	if cam != null and thales_dolly:
		var z: float = cam.zoom.x / maxf(dolly_reference_zoom, 0.01)
		d = maxf(1.0 / maxf(z, 0.05) - 1.0, -0.6)   # zoom > 1 (plus près) : D < 0, borné
		var cx: float = cam.get_screen_center_position().x
		if _alto_last_cx != null:
			dx = cx - _alto_last_cx
		_alto_last_cx = cx
	# [FOND 1.76] toute la composition glisse d'un bloc (grands sauts / chutes)
	_slide = _update_slide(cam, delta, d, view_h)
	top += _slide
	for layer in _alto_sprites:
		var spr: Sprite2D = _alto_sprites[layer][0]
		var key: String = _alto_sprites[layer][1]
		var depth: float = _alto_sprites[layer][2]
		var limit: float = alto_max_shift * depth
		var shift: float = limit * tanh(-dy * alto_vertical_strength * depth / maxf(limit, 0.01))
		var target: float = top + float(alto_rows[key]) * art_scale + shift
		if thales_dolly and _alto_dist.has(layer):
			# [FOND 1.74] taille et vitesse selon la distance du plan (Thalès)
			var zd: float = _alto_dist[layer]
			var f: float = zd / (zd + d)          # taille (1 au zoom normal)
			var k: float = 1.0 / (zd + d)         # px d'écran par px de caméra
			spr.scale = Vector2(signf(spr.scale.x) * art_scale * f, art_scale * f)
			# défilement cumulé, mesuré à l'échelle 1 (puis ramené dans une période)
			var per: float = _alto_period[layer]
			_alto_scroll[layer] += dx * k / f
			if per > 0.0:
				_alto_scroll[layer] = fposmod(_alto_scroll[layer], per)
			# rétrécit vers le point de fuite (centre de l'écran en largeur, ligne
			# d'horizon en hauteur) : le point de l'image sous le centre reste
			# sous le centre ; l'origine de la bande
			# est placée 2 périodes à gauche pour toujours couvrir l'écran
			var x0: float = view.x * 0.5 - (_alto_scroll[layer] + 2.0 * per) * f
			var horizon: float = top + dolly_horizon_row * art_scale
			target = horizon + (target - horizon) * f
			# placement direct (repère du nœud = écran)
			spr.position = Vector2(x0, target)
			continue
		# position réelle du haut de l'image à l'écran -> on corrige l'écart
		var actual: float = spr.get_global_transform_with_canvas().origin.y
		layer.motion_offset.y += target - actual
