class_name HookAuto
extends Node
# =============================================================================
#  [GRAPPIN AUTO 2.42] GRAPPIN AUTOMATIQUE
# -----------------------------------------------------------------------------
#  Demande de l'équipe (21/12) : « une option pour rendre le grappin
#  automatique, pour un enfant ou un adulte qui aurait du mal avec le
#  grappin ». Réponses de l'équipe :
#   1. les niveaux : « le mieux que tu peux » -> trois niveaux (Options ->
#      Grappin -> « Grappin automatique », Settings.hook_auto) :
#        1 VISÉE AUTO : le joueur tire quand il veut (toucher, Espace, R1),
#          le grappin choisit seul la meilleure prise (plus besoin de viser) ;
#        2 TIR AUTO : le jeu tire seul quand Pinpouin va rater (au-dessus d'un
#          trou, ou un vol qui ne retombe sur rien) ; le joueur garde le lâcher
#          (appuyer sur le grappin ou sur SAUT = lâcher) : le coup de fouet
#          reste à lui ;
#        3 TOUT AUTO : le jeu tire, tient, tire sur la corde quand Pinpouin
#          pend sans avancer, et lâche au bon moment (règles du pilote
#          automatique : prise dépassée en remontant, ou un sol atteignable).
#   2. les records faits avec l'option portent la marque « grappin auto »
#      (RaceManager.hook_auto_used, mis à vrai dès que ce script aide) ;
#   3. en multijoueur et dans Avalanche ! : autorisé, avec l'icône ⚓ à côté
#      du nom (NetSession.display_name) ;
#   4. le dojo (tuto, ceintures) reste comme il est : pas de grappin
#      automatique dedans ; mais, option activée, on peut PASSER ses
#      ateliers tout de suite (TutorialCoach / BateauGenerator le regardent).
#  Le joueur garde toujours la main : un appui à lui sur le grappin passe
#  avant l'automatique (il tire où il vise, et l'auto attend qu'il ait lâché).
#
#  Les règles « quand tirer » et « quand lâcher » sont celles du pilote
#  automatique du mode enfant (KidAssist.gd, 2.0 et 2.16), reprises ici pour
#  le grappin seul ; le choix de la prise suit l'aide à la visée de la 2.40
#  (prises devant d'abord, prises au-dessus d'abord = balancier).
#  Pas pour les bots (ils ont déjà leur pilote) ni pendant le pilote du mode
#  enfant (il fait déjà tout).
# =============================================================================

const RANGE_MIN := 300.0        # distance mini de la prise (sinon il s'y écrase)
const RANGE_MAX := 1150.0       # portée (la corde fait 1200 px)
const PRE_AIM := 0.3            # s : le contour jaune s'allume sur la prise avant le tir auto
const RELEASE_DX := 250.0       # lâcher une fois la prise dépassée de ça, en remontant
const MAX_HOLD := 2.6           # s au plus sur une prise (tout auto)
const HANG_SPEED := 140.0       # px/s : en dessous, Pinpouin « pend sans avancer »
const HANG_TIME := 0.7          # s pendu ainsi avant de tirer sur la corde (tout auto)
const MANUAL_COOLDOWN := 0.4    # s après un lâcher du joueur avant que l'auto reprenne
const SWING_ACCEL := 420.0      # px/s² d'élan ajouté pour se balancer (tout auto, pendu sans issue)
const STUCK_TIME := 6.0         # s pendu sans issue avant de lâcher (tout auto)
const CLIMB_STUCK_TIME := 1.2   # s coincé au sol avant d'aller chercher une prise au-dessus
const QUICK_AIM := 0.06         # s : passage direct d'une prise à la suivante (tout auto)

var player = null
var _aimed := Vector2.ZERO      # visée posée par nous dans player.pilot_aim
var _auto_hold := false         # c'est nous qui tenons le grappin
var _pulling := false           # c'est nous qui tirons sur la corde
var _target = null              # prise visée (Vector2) ou null
var _pending := -1.0            # compte à rebours avant le tir auto (-1 : rien)
var _hold_t := 0.0
var _hang_t := 0.0
var _swinging := false          # tout auto : en train de se balancer (jusqu'au lâcher)
var _climbing := false          # escalade (coincé au sol, prise au-dessus)
var _stuck_t := 0.0
var _stuck_sample_t := 0.0
var _stuck_pos := Vector2.ZERO
var _manual := false            # le joueur tient le grappin lui-même
var _manual_cd := 0.0
var _holds: Array = []          # prises « poisson » relevées dans la scène
var _holds_scene: Node = null
var _prev_hook := false         # grappin appuyé à l'image d'avant (on repère nous-mêmes
var _prev_jump := false         # les appuis : les boutons tactiles appuient hors de l'image physique)


func setup(p) -> void:
	player = p
	# on joue AVANT Pinpouin à chaque image physique : un appui posé ici est
	# vu par Pinpouin dans la même image (comme le pilote des bots)
	process_physics_priority = -10


func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or get_tree().paused:
		return
	var level: int = Settings.hook_auto
	if level == Settings.HOOK_AUTO_OFF or not _allowed() or player._respawning:
		_reset()
		return
	if RaceManager.racing:
		RaceManager.hook_auto_used = RaceManager.hook_auto_used or _auto_hold or _aimed != Vector2.ZERO
	_manual_cd = maxf(0.0, _manual_cd - delta)
	var chain = player.chain
	# --- un appui du joueur sur le grappin (toucher, Espace, R1, clic) ---
	var hook_now: bool = Input.is_action_pressed("hook")
	var jump_now: bool = Input.is_action_pressed("jump")
	var hook_edge: bool = hook_now and not _prev_hook
	var jump_edge: bool = jump_now and not _prev_jump
	_prev_hook = hook_now
	_prev_jump = jump_now
	var human_press: bool = hook_edge and not _auto_hold
	if human_press:
		_manual = true
		_pending = -1.0
		if level == Settings.HOOK_AUTO_AIM and not chain.hooked:
			# VISÉE AUTO : on vise pour lui la meilleure prise
			var t = _pick_target(false)
			if t != null:
				_set_aim((t - player.global_position).normalized())
				RaceManager.hook_auto_used = RaceManager.racing or RaceManager.hook_auto_used
	if _manual:
		if not Input.is_action_pressed("hook"):
			_manual = false
			_manual_cd = MANUAL_COOLDOWN
			_clear_aim()
		return
	if level == Settings.HOOK_AUTO_AIM:
		return
	# --- TIR AUTO / TOUT AUTO ---------------------------------------------------
	if _auto_hold:
		_hold_t += delta
		# le joueur lâche (TIR AUTO), ou appuie sur SAUT : on lâche
		var human_release: bool = not hook_now or jump_edge
		# (le crochet part une ou deux images après l'appui : on lui laisse 0,2 s)
		var missed: bool = _hold_t > 0.2 and not chain.hooked and not chain.flying
		if human_release or (player.is_on_ground and _hold_t > 0.2) or missed:
			_let_go()
			return
		if level == Settings.HOOK_AUTO_FULL:
			_full_auto(delta)
		return
	# --- ESCALADE : coincé au sol (au pied d'une paroi, cheminée de L'Œuf…)
	#     avec une prise visible au-dessus : on s'y accroche (règle du pilote,
	#     KidAssist._climb_update) ; tout auto : il se hisse et se pose à côté
	if player.is_on_ground and not chain.hooked and not chain.flying:
		_update_stuck(delta)
		if _climbing and _pending >= 0.0:
			_pending -= delta
			if _target != null:
				_set_aim((_target - player.global_position).normalized())
			if _pending <= 0.0:
				_fire()
			return
		if _stuck_t > CLIMB_STUCK_TIME and _manual_cd <= 0.0 and not RaceManager.bonus_active:
			var c = _climb_pick()
			if c != null:
				_climbing = true
				_target = c
				_pending = PRE_AIM
				_set_aim((c - player.global_position).normalized())
				return
	else:
		_stuck_t = 0.0
	if player.is_on_ground or chain.hooked or chain.flying or (_manual_cd > 0.0 and _pending < 0.0):
		_pending = -1.0
		_clear_aim()
		return
	if player.get("sled_ride") != null or player.get("sled_flight"):
		return   # [CATAPULTE 2.4] la luge vise pour lui
	# faut-il tirer ? (Pinpouin va rater : trou dessous, ou un vol qui ne
	# retombe sur rien / beaucoup plus bas)
	if _pending < 0.0:
		var need := _need_level()
		if need == 0:
			return
		var t2 = _pick_target(need == 2)
		if t2 == null:
			return
		if need == 1 and t2.y > player.global_position.y - 60.0:
			return   # au-dessus d'un trou : seulement une prise au-dessus (balancier)
		# tir auto : pas vers une prise BEAUCOUP plus basse (elle le tirerait vers
		# le bas et lui ferait perdre toute sa hauteur) : on le laisse tomber
		# jusqu'à ce qu'elle soit plus près de sa hauteur (mesuré sur « Hook you
		# fool ! » : interdire toute prise plus basse faisait moins bien)
		if t2.y > player.global_position.y + 500.0:
			return
		# en montant, on n'anticipe que vers une prise DEVANT et au-dessus
		# (balancier) ; en tombant, n'importe quelle prise sauve
		var dd: Vector2 = t2 - player.global_position
		if player._velocity.y < 0.0 and (dd.x * _forward() < 60.0 or dd.y > -100.0):
			return
		_target = t2
		_pending = PRE_AIM
		_set_aim((t2 - player.global_position).normalized())   # le contour jaune s'allume dessus
		return
	_pending -= delta
	if _target != null:
		_set_aim((_target - player.global_position).normalized())
	if _pending <= 0.0:
		_fire()


## Le tir automatique (le contour jaune était déjà sur la prise).
func _fire() -> void:
	_pending = -1.0
	if OS.get_environment("HOOKAUTO_DEBUG") == "1":
		print("[GRAPPIN AUTO] tir vers ", _target, " depuis ", player.global_position.round(), " v=", player._velocity.round(), " escalade=", _climbing)
	Input.action_press("hook")
	_prev_hook = true   # (notre appui n'est pas un appui du joueur)
	_auto_hold = true
	_hold_t = 0.0
	_hang_t = 0.0
	if RaceManager.racing:
		RaceManager.hook_auto_used = true


## Coincé au sol = presque pas bougé depuis 0,5 s (repris du pilote).
func _update_stuck(delta: float) -> void:
	_stuck_sample_t += delta
	if _stuck_sample_t >= 0.5:
		var moved: float = player.global_position.distance_to(_stuck_pos)
		_stuck_t = _stuck_t + _stuck_sample_t if moved < 60.0 else 0.0
		_stuck_sample_t = 0.0
		_stuck_pos = player.global_position


## Prise visible au-dessus, à portée, la plus proche (escalade).
func _climb_pick():
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var pos: Vector2 = player.global_position
	var best = null
	var bd := INF
	for h in _all_holds():
		var d: Vector2 = h - pos
		if h.y > pos.y - 120.0 or d.length() > RANGE_MAX:
			continue
		var q := PhysicsRayQueryParameters2D.create(pos, h, player.collision_mask, [player.get_rid()])
		var r: Dictionary = space.intersect_ray(q)
		if not r.is_empty() and r.position.distance_to(h) > 260.0:
			continue
		if d.length() < bd:
			bd = d.length()
			best = h
	return best


## TOUT AUTO, accroché : lâcher au bon moment (règles du pilote), passer à
## la prise suivante quand Pinpouin pend sans avancer, sinon se hisser.
func _full_auto(delta: float) -> void:
	var chain = player.chain
	if not chain.hooked:
		return
	var tip: Vector2 = chain.tip
	var pos: Vector2 = player.global_position
	if _climbing:
		_climb_hold(delta, tip, pos)
		return
	var fwd := _forward()
	var past: float = (pos.x - tip.x) * fwd
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var land: Dictionary = _flight_landing(space)
	var beyond: bool = land.ok and (land.x - tip.x) * fwd > -150.0 and land.ny < -0.6
	if player._velocity.length() < HANG_SPEED:
		_hang_t += delta
	else:
		_hang_t = maxf(0.0, _hang_t - delta)
	# 1. le vol libre retombe sur un sol devant : on lâche (règle du pilote)
	if beyond and player._velocity.y < 200.0 and _hold_t > 0.25:
		_let_go()
		return
	# 2. prise dépassée, on remonte vers l'avant : on lâche (le bon moment pour
	#    voler loin ; [GRAPPIN 2.43] plus de coup de fouet, la règle reste la même).
	#    Corde courte : « dépassée » se mesure à la longueur de la corde.
	var rope_len: float = (pos - tip).length()
	if past > minf(RELEASE_DX, rope_len * 0.55) and player._velocity.y < -100.0 \
			and player._velocity.x * fwd > 250.0:
		_let_go()
		return
	# 3. pendu sans avancer : une prise plus loin devant ? on y passe tout de
	#    suite (lâcher, puis tir presque immédiat vers elle)
	if _hang_t > 0.5 or _hold_t > MAX_HOLD:
		var nxt = _pick_next(tip)
		if nxt != null:
			_let_go()
			_target = nxt
			_pending = QUICK_AIM
			_set_aim((nxt - pos).normalized())
			return
		# 4. rien devant : on se hisse vers la prise (s'il y a un sol à côté,
		#    le vol libre le trouvera et la règle 1 lâchera)
		if tip.y < pos.y - 120.0 and pos.y > tip.y + 220.0 and _ground_near(tip):
			if not _pulling:
				Input.action_press("pull")
				_pulling = true
			return
	# 5. pendu près de la prise, sans prise devant : on se BALANCE (comme sur
	#    une balançoire : un peu d'élan dans le sens du mouvement, vers l'avant
	#    s'il est arrêté) jusqu'à ce que la règle 1 ou 2 le lâche au bon moment.
	#    (Pas d'appui sur ◀ ▶ à la place du joueur : on ne touche pas à ses
	#    commandes, on ajoute seulement l'élan qu'un joueur donnerait.)
	if (_swinging or _hang_t > 1.0) and _pick_next(tip) == null:
		_swinging = true
		var rope: Vector2 = pos - tip
		if rope.length() > 10.0:
			var tangent := Vector2(-rope.y, rope.x).normalized()
			var along: float = player._velocity.dot(tangent)
			var dir: float = signf(along) if absf(along) > 30.0 else signf(tangent.x * fwd)
			player._velocity += tangent * dir * SWING_ACCEL * delta
			if OS.get_environment("HOOKAUTO_DEBUG") == "2" and Engine.get_physics_frames() % 30 == 0:
				print("[GRAPPIN AUTO] balance v=", player._velocity.round(), " corde=", rope.round(), " hang=", _hang_t)
	# 6. vraiment coincé (pendu sans issue depuis STUCK_TIME s) : on lâche,
	#    plutôt que de rester pendu pour toujours (le joueur réessaie)
	if _hold_t > STUCK_TIME and _hang_t > 0.0 and player._velocity.length() < 300.0:
		_let_go()
		_manual_cd = 1.0   # le temps de retomber avant un nouveau tir auto
		return
	if _pulling and (_hang_t <= 0.0 or pos.y <= tip.y + 220.0):
		Input.action_release("pull")
		_pulling = false


## TOUT AUTO, escalade : se hisser jusqu'à la prise, puis une prise plus
## haut, ou se balancer vers le sol d'à côté et lâcher au-dessus de lui.
func _climb_hold(delta: float, tip: Vector2, pos: Vector2) -> void:
	if pos.y > tip.y + 230.0:
		if not _pulling:
			Input.action_press("pull")
			_pulling = true
		if _hold_t > STUCK_TIME:
			_let_go()
		return
	if _pulling:
		Input.action_release("pull")
		_pulling = false
	# arrivé sous la prise : une prise plus haut ?
	var up = _climb_pick()
	if up != null and up.y < tip.y - 80.0:
		_let_go()
		_climbing = true
		_target = up
		_pending = QUICK_AIM
		_set_aim((up - pos).normalized())
		return
	# sinon, le sol d'à côté : on se balance vers lui et on lâche au-dessus
	var side := _ground_side(tip)
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var q := PhysicsRayQueryParameters2D.create(pos, pos + Vector2(0, 450), player.collision_mask, [player.get_rid()])
	var g: Dictionary = space.intersect_ray(q)
	var over_ground: bool = not g.is_empty() and g.normal.y < -0.6 and not g.collider.is_in_group("grapple_hold") \
		and not str(g.collider.scene_file_path).contains("StaticBody2DFish")
	if over_ground or side == 0.0 or _hold_t > STUCK_TIME:
		_let_go()
		_manual_cd = 0.6
		return
	player._velocity.x += side * SWING_ACCEL * 1.5 * delta


## Côté (-1 / +1) où il y a un sol à hauteur de la prise, le plus proche ; 0 sinon.
func _ground_side(tip: Vector2) -> float:
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	for dx in [250.0, 450.0, 700.0]:
		for side in [-1.0, 1.0]:
			var a := tip + Vector2(dx * side, -60.0)
			var q := PhysicsRayQueryParameters2D.create(a, a + Vector2(0, 510), player.collision_mask, [player.get_rid()])
			var r: Dictionary = space.intersect_ray(q)
			if not r.is_empty() and r.normal.y < -0.6 and not r.collider.is_in_group("grapple_hold") \
					and not str(r.collider.scene_file_path).contains("StaticBody2DFish"):
				return side
	return 0.0


## Prise plus loin devant que celle où l'on est accroché (passage d'une prise
## à l'autre), visible et à portée ; null sinon.
func _pick_next(tip: Vector2):
	var fwd := _forward()
	var pos: Vector2 = player.global_position
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var best = null
	var bd := INF
	for h in _all_holds():
		if (h.x - tip.x) * fwd < 150.0:
			continue
		var d: Vector2 = h - pos
		if d.length() < RANGE_MIN * 0.6 or d.length() > RANGE_MAX:
			continue
		var q := PhysicsRayQueryParameters2D.create(pos, h, player.collision_mask, [player.get_rid()])
		var r: Dictionary = space.intersect_ray(q)
		if not r.is_empty() and r.position.distance_to(h) > 260.0:
			continue
		var sc: float = d.length() + (0.0 if h.y < pos.y else 600.0)
		if sc < bd:
			bd = sc
			best = h
	if best == null:
		# pas de prise plus loin : un plafond devant et au-dessus ? (le grappin
		# tient à tout ce qui n'est pas « no_hook », comme pour le pilote)
		var c = _ceiling_ahead(pos)
		if c != null and (c.x - tip.x) * fwd > 150.0:
			best = c
	return best


## Un sol à hauteur de la prise, à côté (de 60 px au-dessus à 450 px sous
## elle, jusqu'à 700 px de côté) : se hisser sert alors à s'y poser (L'Œuf,
## cavernes). Sinon, se hisser raccourcit la corde pour rien.
func _ground_near(tip: Vector2) -> bool:
	return _ground_side(tip) != 0.0


## Plafond (ou paroi qui regarde vers le bas) devant et au-dessus, à portée.
func _ceiling_ahead(pos: Vector2):
	var fwd := _forward()
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	for ang in [55.0, 40.0, 70.0]:
		var dir := Vector2(cos(deg_to_rad(ang)) * fwd, -sin(deg_to_rad(ang)))
		var q := PhysicsRayQueryParameters2D.create(pos, pos + dir * RANGE_MAX, player.collision_mask, [player.get_rid()])
		var r: Dictionary = space.intersect_ray(q)
		if not r.is_empty() and not r.collider.is_in_group("no_hook") and r.normal.y > 0.3 \
				and r.position.distance_to(pos) > RANGE_MIN:
			return r.position
	return null


func _let_go() -> void:
	if OS.get_environment("HOOKAUTO_DEBUG") == "1":
		print("[GRAPPIN AUTO] lâche (accroché=%s, tenu %.2f s)" % [player.chain.hooked, _hold_t])
	if _auto_hold:
		Input.action_release("hook")
	if _pulling:
		Input.action_release("pull")
	_auto_hold = false
	_pulling = false
	_swinging = false
	_climbing = false
	_target = null
	_pending = -1.0
	_clear_aim()


func _reset() -> void:
	if _auto_hold or _pulling:
		_let_go()
	_manual = false
	_pending = -1.0
	_clear_aim()


## Pas dans le dojo (tuto, ceintures : « laisse le dojo comme il est »),
## pas pendant le pilote du mode enfant, pas pour un bot.
func _allowed() -> bool:
	if player.get("is_bot"):
		return false
	if Settings.is_tutorial_scene() or Settings.is_dojo_scene():
		return false
	for k in get_tree().get_nodes_in_group("kid_assist"):
		if k.get("pilot") and k.get("bot_inp") == null:
			return false
	return true


func _set_aim(dir: Vector2) -> void:
	_aimed = dir
	player.pilot_aim = dir


func _clear_aim() -> void:
	if _aimed != Vector2.ZERO and player != null and player.pilot_aim == _aimed:
		player.pilot_aim = Vector2.ZERO
	_aimed = Vector2.ZERO


## Sens de la course (le niveau le donne parfois), sinon le sens du regard.
func _forward() -> float:
	var course = get_tree().get_first_node_in_group("course_direction")
	if course != null:
		var f: float = course.forward_dir(player.global_position)
		if f != 0.0:
			return f
	# (pas le sens du regard : Pinpouin se retourne en se balançant au grappin)
	return 1.0


## Vrai si Pinpouin va rater (au-dessus d'un vide, ou vol sans retombée sûre).
func _needs_hook() -> bool:
	return _need_level() > 0


## Besoin du grappin : 0 = non ; 1 = au-dessus d'un trou en descendant (une
## PRISE devant et au-dessus aide : règle du pilote, KidAssist « over_gap ») ;
## 2 = le vol en cours ne retombe sur aucun sol, ou bien plus bas (tout ce
## qui accroche sauve, plafonds compris).
## Mesuré (joueur qui ne fait que glisser) : sans la règle 1, « Hook you
## fool ! » et le Gruyère se finissaient moins bien ; avec les PLAFONDS en
## règle 1, Flat et Corridor perdaient 1 à 4 s (tirs inutiles).
func _need_level() -> int:
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var pos: Vector2 = player.global_position
	var f: Dictionary = _flight_landing(space)
	if not f.ok or f.y > pos.y + 1500.0:
		return 2
	if player._velocity.y > 0.0 and _ground_at(space, pos.x, pos.y) == null:
		return 1
	return 0


## Meilleure prise : devant d'abord, au-dessus d'abord (balancier), visible,
## à portée. Sinon (seulement pour le tir auto) un plafond devant et au-dessus.
func _pick_target(allow_ceiling: bool):
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var pos: Vector2 = player.global_position
	var fwd := _forward()
	var best = null
	var bd := INF
	for h in _all_holds():
		var d: Vector2 = h - pos
		var dist := d.length()
		# en tombant, une prise toute proche au-dessus sauve encore (corde courte)
		var near_ok: float = RANGE_MIN * 0.5 if player._velocity.y > 0.0 and d.y < -60.0 else RANGE_MIN
		if dist < near_ok or dist > RANGE_MAX:
			continue
		var q := PhysicsRayQueryParameters2D.create(pos, h, player.collision_mask, [player.get_rid()])
		var r: Dictionary = space.intersect_ray(q)
		if not r.is_empty() and r.position.distance_to(h) > 260.0:
			continue   # cachée par un mur
		var sc: float = dist
		if d.x * fwd < 60.0:
			# derrière : en dernier recours, et jamais lancé à pleine vitesse
			# (il casserait tout l'élan : vu sur Nice Slope à 2 300 px/s)
			if player._velocity.x * fwd > 500.0:
				continue
			sc += 100000.0
		if d.y > -60.0:
			sc += 2000.0     # pas au-dessus : le grappin le tirerait droit dedans
		if sc < bd:
			bd = sc
			best = h
	if best != null or not allow_ceiling:
		return best
	return _ceiling_ahead(pos)


## Prises : blocs « poisson », boules de glace (groupe grapple_hold) et
## ancres des tronçons du Sans fin.
func _all_holds() -> Array:
	var sc := get_tree().current_scene
	if sc != _holds_scene:
		_holds_scene = sc
		_holds.clear()
		_scan(sc)
	var r := []
	for f in _holds:
		if is_instance_valid(f):
			r.append(f.global_position)
	for n in get_tree().get_nodes_in_group("grapple_hold"):
		if is_instance_valid(n):
			r.append(n.global_position)
	var g = get_tree().get_first_node_in_group("endless")
	if g != null:
		for k in g.chunks:
			for a in k.anchors:
				r.append(a)
	return r


func _scan(n: Node) -> void:
	if n == null:
		return
	for c in n.get_children():
		if str(c.scene_file_path).contains("StaticBody2DFish"):
			_holds.append(c)
		_scan(c)


## (repris de KidAssist._ground_at) sol sous x, ou null (trou, prise, paroi)
func _ground_at(space: PhysicsDirectSpaceState2D, x: float, ref_y: float):
	var q := PhysicsRayQueryParameters2D.create(Vector2(x, ref_y - 300.0), Vector2(x, ref_y + 2500.0), player.collision_mask, [player.get_rid()])
	var r: Dictionary = space.intersect_ray(q)
	if r.is_empty() or r.normal.y > -0.6:
		return null
	if r.collider is Node and str(r.collider.scene_file_path).contains("StaticBody2DFish"):
		return null
	return r.position


## (repris de KidAssist._flight_landing) vol libre simulé : où retombe-t-il ?
func _flight_landing(space: PhysicsDirectSpaceState2D) -> Dictionary:
	var pos: Vector2 = player.global_position
	var vel: Vector2 = player._velocity
	var dt := 1.0 / 30.0
	# [GRAPPIN AUTO 2.42] avec la résistance de l'air (k·v², comme le jeu) : sans
	# elle, un vol rapide passait au-dessus des longues descentes (Nice Slope) et
	# semblait ne retomber nulle part -> tirs inutiles
	var kd: float = player.drag_coefficient() if player.has_method("drag_coefficient") else 0.0
	for k in range(150):
		var sp: float = vel.length()
		if sp > 1.0:
			vel -= vel / sp * kd * sp * sp * dt
		var nv: Vector2 = vel + Vector2(0, player.gravity * dt)
		var np: Vector2 = pos + nv * dt
		var q := PhysicsRayQueryParameters2D.create(pos, np + Vector2(0, 24), player.collision_mask, [player.get_rid()])
		var r: Dictionary = space.intersect_ray(q)
		if not r.is_empty():
			var hold: bool = str(r.collider.scene_file_path).contains("StaticBody2DFish") or r.collider.is_in_group("grapple_hold")
			return {"ok": not hold, "x": r.position.x, "y": r.position.y, "ny": r.normal.y}
		pos = np
		vel = nv
	return {"ok": false, "x": 0.0, "y": 0.0, "ny": 0.0}
