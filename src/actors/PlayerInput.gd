extends RefCounted
class_name PlayerInput
# =============================================================================
#  [AVALANCHE 2.39] « Manette » propre à chaque Pinpouin
# -----------------------------------------------------------------------------
#  Avant, Pinpouin (Player.gd, ses états, LandingStyle) lisait directement les
#  touches du jeu avec Input.is_action_pressed(...). Impossible alors d'avoir
#  plusieurs Pinpouin dans le même niveau : tous auraient obéi aux mêmes touches.
#
#  Pour le mode « Avalanche ! » (bots), chaque Pinpouin a maintenant SA manette :
#   - le joueur : bot = false → tout est relu sur Input, EXACTEMENT comme avant
#     (clavier, manette, tactile, pilote automatique du mode enfant qui appuie
#     sur les touches : rien ne change) ;
#   - un bot : bot = true → les touches sont celles que son « cerveau »
#     (AvalancheBot.gd) appuie avec press() / release(). begin_frame() est
#     appelé par le cerveau au début de chaque image physique (avant Pinpouin),
#     ce qui donne les « vient d'être appuyée » / « vient d'être lâchée ».
#  Mêmes noms de fonctions qu'Input : le remplacement dans le code est simple
#  (Input.is_action_pressed("pump") → player.inp.is_action_pressed("pump")).
# =============================================================================

var bot := false
var _cur := {}    # action -> force (0..1) tenue à cette image
var _prev := {}   # idem à l'image d'avant


## Début d'une image physique du bot : ce qui était tenu devient « l'image d'avant ».
func begin_frame() -> void:
	_prev = _cur.duplicate()


## Le bot appuie sur une action (force 1 par défaut, comme une touche).
func press(action: String, strength := 1.0) -> void:
	_cur[action] = strength


## Le bot lâche une action.
func release(action: String) -> void:
	_cur.erase(action)


## Le bot lâche tout (élimination, pause…).
func release_all() -> void:
	_cur.clear()


func is_action_pressed(action: StringName) -> bool:
	if not bot:
		return Input.is_action_pressed(action)
	return _cur.has(String(action))


func is_action_just_pressed(action: StringName) -> bool:
	if not bot:
		return Input.is_action_just_pressed(action)
	return _cur.has(String(action)) and not _prev.has(String(action))


func is_action_just_released(action: StringName) -> bool:
	if not bot:
		return Input.is_action_just_released(action)
	return _prev.has(String(action)) and not _cur.has(String(action))


func get_action_strength(action: StringName) -> float:
	if not bot:
		return Input.get_action_strength(action)
	return float(_cur.get(String(action), 0.0))


func get_axis(negative: StringName, positive: StringName) -> float:
	if not bot:
		return Input.get_axis(negative, positive)
	return get_action_strength(positive) - get_action_strength(negative)
