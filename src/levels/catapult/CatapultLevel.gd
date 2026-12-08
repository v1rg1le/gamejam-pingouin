extends "res://src/levels/drawn/DrawnGenerator.gd"
# =============================================================================
#  CatapultLevel.gd — [CATAPULTE 2.4] niveau de test « Catapultes »
# -----------------------------------------------------------------------------
#  Le niveau est écrit au format des niveaux dessinés (catapultes.json, à
#  côté de ce fichier) : morceaux de glace et de roche, prises (œufs),
#  traîneaux-catapultes, points de passage, départ et arrivée. Il a été
#  construit par un petit programme qui SIMULE chaque vol avec la physique
#  du jeu (gravité 800 px/s², air k·v²) pour poser chaque pente d'atterrissage
#  pile sous la fin du vol (outil hors projet make_level.py).
#  Plan validé par l'équipe (maquette 5, 08/12) :
#   1. grand lancer à 65° (≈ 6 s en l'air : figures), on retombe dans une
#      pente, puis 3 luges sur rail à 38° d'affilée ;
#   2. caverne : luge libre qui freine au bord d'un puits, catapulte à plat
#      dans un tunnel bas (prises au plafond), cheminée presque verticale qui
#      sort par le haut de la montagne ;
#   3. prises au sommet du vol, plateforme haute avec luge libre sur la
#      pente, grand vide, échelle de catapultes en l'air (60°, 118°, 55°) avec
#      prise de secours, arrivée au sommet puis half-pipe.
#  Ce script ajoute seulement le half-pipe d'arrivée (le même que les courses
#  générées : HalfPipe.tscn, groupe « half_pipe » pour le bonus en Score et
#  la glisse libre en Chill).
# =============================================================================

const LEVEL_JSON := "res://src/levels/catapult/catapultes.json"
const HALF_PIPE_RES := preload("res://src/levels/GroundGenerator/HalfPipe.tscn")


func _ready() -> void:
	builtin_path = LEVEL_JSON
	super._ready()
	var data = JSON.parse_string(FileAccess.get_file_as_string(LEVEL_JSON))
	if data is Dictionary and data.has("half_pipe"):
		var hp = HALF_PIPE_RES.instantiate()
		hp.with_finish = false   # l'arrivée (arche) est déjà posée par le niveau
		hp.position = Vector2(float(data.half_pipe[0]), float(data.half_pipe[1]))
		add_child(hp)
