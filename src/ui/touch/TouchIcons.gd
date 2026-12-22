class_name TouchIcons
extends RefCounted
# =============================================================================
#  [BOUTONS 2.42] Silhouettes blanches de Pinpouin pour les icônes des boutons
#  tactiles (maquettes 21 à 31, validées par l'équipe le 21/12).
# -----------------------------------------------------------------------------
#  Les icônes reprennent les VRAIS dessins de Pinpouin (rien n'est redessiné,
#  aucun fichier n'est ajouté) : on prend l'image du jeu (SpriteFrames du
#  joueur), on la passe en blanc en gardant le bec orange, avec un contour
#  sombre d'un pixel pour qu'elle se lise sur tous les fonds.
#  Une image par posture (« une seule image par position » : pas de
#  clignotement en vol) :
#    "belly" = sur le ventre (animation « slide »),
#    "feet"  = sur les pattes (« feet_ride »),
#    "beak"  = sur le bec (« beak_ride »).
#  Les images sont calculées une seule fois puis gardées (cache), agrandies
#  « au pixel près » (sans flou) à la taille demandée.
# =============================================================================

## Animation du jeu utilisée pour chaque posture (première image).
const POSE_ANIMS := {"belly": &"slide", "feet": &"feet_ride", "beak": &"beak_ride"}
## Contour (bleu nuit) autour de la silhouette
const OUTLINE := Color8(18, 26, 56)

static var _white_cache := {}     # posture -> Image blanche (taille d'origine)
static var _scaled_cache := {}    # "posture:facteur" -> ImageTexture agrandie


## Texture blanche de la posture, agrandie au pixel près d'un facteur entier
## assez grand pour la taille voulue (size = plus grand côté, en pixels).
## Renvoie [texture, facteur] ; null si l'image n'est pas disponible.
static func pose_texture(frames: SpriteFrames, pose: String, size: float):
	var img: Image = _white_image(frames, pose)
	if img == null:
		return null
	var side: int = maxi(img.get_width(), img.get_height())
	var k: int = clampi(ceili(size / float(side)), 1, 8)
	var key := "%s:%d" % [pose, k]
	if not _scaled_cache.has(key):
		var big: Image = img.duplicate()
		big.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
		_scaled_cache[key] = ImageTexture.create_from_image(big)
	return [_scaled_cache[key], k]


## Image blanche (bec orange gardé, contour d'un pixel) de la posture.
static func _white_image(frames: SpriteFrames, pose: String) -> Image:
	if _white_cache.has(pose):
		return _white_cache[pose]
	var anim: StringName = POSE_ANIMS.get(pose, &"slide")
	if frames == null or not frames.has_animation(anim) or frames.get_frame_count(anim) == 0:
		anim = &"slide"
		if frames == null or not frames.has_animation(anim):
			return null
	var tex: Texture2D = frames.get_frame_texture(anim, 0)
	if tex == null:
		return null
	var src: Image = tex.get_image()
	if src == null:
		return null
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	# on ne garde que la partie dessinée (+1 pixel tout autour pour le contour)
	var used: Rect2i = src.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return null
	var w := used.size.x + 2
	var h := used.size.y + 2
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	# 1. silhouette blanche (et bec orange)
	var solid := {}
	for y in used.size.y:
		for x in used.size.x:
			var c: Color = src.get_pixel(used.position.x + x, used.position.y + y)
			if c.a < 0.24:
				continue
			solid[Vector2i(x + 1, y + 1)] = true
			# bec : orange (rouge fort, vert moyen, peu de bleu)
			var beak: bool = c.r8 > 180 and c.g8 > 90 and c.g8 < 200 and c.b8 < 90
			out.set_pixel(x + 1, y + 1, Color8(255, 165, 40) if beak else Color.WHITE)
	# 2. contour : chaque pixel vide qui touche la silhouette
	for y in h:
		for x in w:
			if solid.has(Vector2i(x, y)):
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if solid.has(Vector2i(x, y) + d):
					out.set_pixel(x, y, OUTLINE)
					break
	_white_cache[pose] = out
	return out
