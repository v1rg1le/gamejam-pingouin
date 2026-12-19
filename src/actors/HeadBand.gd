class_name HeadBand
extends Node2D
# =============================================================================
#  HeadBand.gd — [DOJO 2.23] le bandeau de la ceinture sur Pinpouin
# -----------------------------------------------------------------------------
#  Décision de l'équipe (18/12, plan du dojo) : la récompense d'une ceinture
#  est un BANDEAU DE SA COULEUR sur Pinpouin. Le dessin d'origine du pingouin
#  n'est PAS modifié (consigne : on garde tous les visuels) : ce nœud, enfant
#  de l'AnimatedSprite2D du joueur, dessine PAR-DESSUS une bande de couleur
#  sur le front et deux pans qui flottent derrière la tête.
#
#  Où est la tête ? Dans chaque image du pingouin (debout, couché, en vol,
#  figures…), le BEC est le seul endroit orange (255, 164, 47). On le cherche
#  une fois par image (mis en cache) : la bande passe juste au-dessus et
#  derrière le bec. Si une image n'a pas de bec visible (roulade, dos), on ne
#  dessine rien pour cette image.
#
#  Couleur : user://pinpouin.cfg, section Menu21.DOJO_SECTION, clé « bandeau »
#  (la dernière ceinture obtenue), couleur prise dans Menu21.DOJO_BELTS.
#  Aucune ceinture : rien n'est dessiné (le bandeau noir d'origine reste).
#  Dessins provisoires : Lorem peut faire de vraies images plus tard.
#
#  [CEINTURES 2.31] PLUS BRANCHÉ : l'équipe a décidé (19/12) que seul le
#  Pinpouin d'origine reste (ni bandeau, ni masque de couleur). Player.gd
#  n'appelle plus attach() ; refresh_all() ne trouve donc plus rien à
#  rafraîchir (sans danger). Le fichier est gardé, rien n'est supprimé.
# =============================================================================

const BEAK_COLOR := Color8(255, 164, 47)
const BAND_LEN := 9.0         # longueur de la bande sur le front (px du dessin)
const BAND_UP := 2.5          # px au-dessus du bec
const BAND_W := 2.2           # épaisseur de la bande (px du dessin)
const TAIL_LEN := 7.0         # longueur des deux pans derrière la tête

var sprite: AnimatedSprite2D = null
var color := Color(0, 0, 0, 0)
static var _beak_cache := {}  # RID de texture -> Vector2 (bec, en px de l'image) ou null


## Ajoute un bandeau au joueur (appelé par Player._ready).
static func attach(player: Node) -> void:
	var spr = player.get_node_or_null("AnimatedSprite2D")
	if spr == null or spr.has_node("HeadBand"):
		return
	var hb := HeadBand.new()
	hb.name = "HeadBand"
	hb.sprite = spr
	spr.add_child(hb)
	hb.reload_color()


## Après une ceinture obtenue : tous les bandeaux relisent leur couleur.
static func refresh_all(tree: SceneTree) -> void:
	for p in tree.get_nodes_in_group("player"):
		var spr = p.get_node_or_null("AnimatedSprite2D")
		if spr != null and spr.has_node("HeadBand"):
			spr.get_node("HeadBand").reload_color()


## Couleur du bandeau porté (transparent : aucune ceinture).
static func current_color() -> Color:
	var cfg := ConfigFile.new()
	cfg.load(RaceManager.CONFIG_PATH)
	var key := String(cfg.get_value(Menu21.DOJO_SECTION, "bandeau", ""))
	for b in Menu21.DOJO_BELTS:
		if b[0] == key:
			return b[2]
	return Color(0, 0, 0, 0)


func reload_color() -> void:
	color = current_color()
	visible = color.a > 0.0
	queue_redraw()


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


## Position du bec (px de l'image, depuis son coin haut gauche) dans `tex`.
static func _beak_in(tex: Texture2D):
	if tex == null:
		return null
	var rid := tex.get_rid()
	if _beak_cache.has(rid):
		return _beak_cache[rid]
	var found = null
	var img := tex.get_image()
	if img != null:
		if img.is_compressed():
			img.decompress()
		var sum := Vector2.ZERO
		var n := 0
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.5 and absf(c.r - BEAK_COLOR.r) < 0.08 and absf(c.g - BEAK_COLOR.g) < 0.08 and absf(c.b - BEAK_COLOR.b) < 0.1:
					sum += Vector2(x, y)
					n += 1
		if n > 0:
			found = sum / n
	_beak_cache[rid] = found
	return found


func _draw() -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	var tex: Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	var beak = _beak_in(tex)
	if beak == null:
		return
	# coin haut gauche de l'image dans le repère du sprite (centered + offset)
	var size: Vector2 = tex.get_size()
	var corner: Vector2 = (-size * 0.5 if sprite.centered else Vector2.ZERO) + sprite.offset
	var flip: float = -1.0 if sprite.flip_h else 1.0
	var to_local := func(p: Vector2) -> Vector2:
		var q: Vector2 = corner + p
		return Vector2(q.x * flip, q.y)
	# le bec regarde vers la droite de l'image : la bande part juste derrière
	var front: Vector2 = beak + Vector2(-2.0, -BAND_UP)
	var back: Vector2 = front + Vector2(-BAND_LEN, 0.0)
	var dark := color.darkened(0.35)
	draw_line(to_local.call(front), to_local.call(back), dark, BAND_W + 1.2)
	draw_line(to_local.call(front), to_local.call(back), color, BAND_W)
	# deux pans qui flottent derrière (un peu de vent)
	var t := Time.get_ticks_msec() / 1000.0
	for k in 2:
		var wave := sin(t * 9.0 + k * 1.7) * 1.2
		var end: Vector2 = back + Vector2(-TAIL_LEN, -2.0 + k * 3.0 + wave)
		draw_line(to_local.call(back), to_local.call(end), dark, BAND_W + 0.6)
		draw_line(to_local.call(back), to_local.call(end), color, BAND_W - 0.4)
