extends SceneTree
# [TUTO 2.5] Enregistreur des démos du fantôme (hors projet).
# Un bot « élève obéissant » (comme tuto_prompt_bot.gd) fait EXACTEMENT ce que
# disent les invites du tuto (ralenti + geste), plus le minimum pour réussir
# (tenir le MANUAL par petits coups, une vrille d'un tour). Pour chaque
# atelier réussi du premier coup, on garde 30 fois par seconde (temps du jeu)
# la position / rotation / image du sprite et le grappin, plus les appuis.
# Sortie : OUT (défaut res://src/levels/tutorial/demos.json).
# Usage (depuis la racine du projet, en temps réel, PAS de --fixed-fps) :
#   godot --headless --path . -s tools/tuto/tuto_demo_rec.gd
# Autres usages (tests) : DEMOS=1 (démos jouées, rien n'est enregistré : mettre
# OUT=/tmp/x.json), REACT=n (images avant de répondre à une invite, 4 par défaut),
# KID=1 (mode enfant), START=i (commencer à l'atelier i), ONLY=clé (ne garder
# que cet atelier), TRACE=i (trace à partir de l'atelier i), NOROT=1.
var p = null
var coach = null
var done := false
var frames := 0
var holding := {}
var react_at := -1
var answered_ms := -1
var gt := 0.0                 # temps du jeu depuis le début du morceau
var next_sample := 0.0
var cur_key := ""
var cur_idx := -2
var cur_fails := 0
var buf_s := []
var buf_e := []
var anims := []
var prev_down := {}
var success_at := -1.0
var demos := {}
var manual_until := -1.0
var fails_by := {}
var spin := 0.0
var last_rot := 0.0
const DT := 1.0 / 30.0
const ACTIONS := ["jump", "pump", "trix", "rotate_trigo", "rotate_horaire", "hook", "pull", "move_left", "move_right"]

func _initialize() -> void:
	var st = root.get_node("Settings")
	st.game_mode = 1
	st.kid_mode = OS.get_environment("KID") == "1"
	st.help_on_start = false
	st.tutorial_pause = true
	st.controls = 1
	var cfg := ConfigFile.new()
	cfg.load("user://pinpouin.cfg")
	cfg.set_value("tutorial", "done", false)
	cfg.save("user://pinpouin.cfg")
	load("res://src/levels/tutorial/TutorialCoach.gd").record_mode = OS.get_environment("DEMOS") != "1"   # (chargé ici : les autoloads existent)
	change_scene_to_file("res://src/levels/LevelBateau.tscn")

func _physics_process(delta: float) -> bool:
	frames += 1
	var st = root.get_node("Settings")
	st.controls = 1
	if OS.get_environment("KID") == "1":
		st.kid_mode = true
	var R = root.get_node("RaceManager")
	if not R.has_meta("tb"):
		R.set_meta("tb", true)
		R.ghost_enabled = false
	if p == null or not is_instance_valid(p):
		p = get_first_node_in_group("player")
		coach = get_first_node_in_group("tutorial")
		return false
	if coach == null or not is_instance_valid(coach):
		return false
	if OS.get_environment("START") != "" and not has_meta("skipped") and frames > 30:
		set_meta("skipped", true)
		var wi := int(OS.get_environment("START"))
		var w = coach.workshops[wi]
		p.global_position = Vector2(w.x0 - 300, coach.generator.surface_y(w.x0 - 300) - 40)
		p._velocity = Vector2(1000, 0)
		coach._index = wi - 1; coach._completed = true
		p.landed.connect(func(style): print("LANDED ", style, " air=%.2f" % p.landing._air_time))
		return false
	if frames > 60 * 60 * 25 and not done:
		_save("NONFINI")
		return false
	# fin : course finale atteinte -> on enregistre et on quitte
	if coach._final_started and not done:
		_save("OK")
		return false
	_record(delta)
	if OS.get_environment("ONLY") != "" and demos.has(OS.get_environment("ONLY")) and not done:
		demos = {OS.get_environment("ONLY"): demos[OS.get_environment("ONLY")]}
		_save("OK")
		return false
	_bot(delta)
	if OS.get_environment("TRACE") != "" and frames % 15 == 0 and coach._index >= int(OS.get_environment("TRACE")):
		print("TR f=%d x=%d y=%d v=%s rot=%d gnd=%s st=%s ts=%.2f pr=%s tilt=%d pose=%s hold=%s fl=%s hk=%s tip=%s aim=%s" % [frames, p.global_position.x, p.global_position.y, p._velocity.round(), int(rad_to_deg(p.rotation)), p.is_on_ground, p._states.current.name, Engine.time_scale, coach.prompt.is_active(), int(rad_to_deg(p.landing.tail_tilt)), p.landing.ride_pose, holding.keys(), p.chain.flying, p.chain.hooked, p.chain.tip.round(), p.pilot_aim])
	return false

# --- enregistrement ----------------------------------------------------------------
func _record(delta: float) -> void:
	var idx: int = coach._index
	if idx != cur_idx and success_at >= 0.0 and cur_key != "" and not demos.has(cur_key):
		_finish_piece()   # réussite tout au bout de l'atelier : on garde ce qu'on a
	if idx != cur_idx or coach._fails != cur_fails:
		# nouvel atelier, ou nouvel essai (échec) : on recommence le morceau
		if idx != cur_idx:
			print("REC atelier ", idx + 1, " ", coach.workshops[idx].key if idx >= 0 else "accueil")
		elif coach._fails != cur_fails:
			print("REC échec, on recommence le morceau (", cur_key, ")")
			fails_by[cur_key] = coach._fails
		cur_idx = idx
		cur_fails = coach._fails
		cur_key = coach.workshops[idx].key if idx >= 0 else ""
		buf_s = []; buf_e = []; anims = []; gt = 0.0; next_sample = 0.0; success_at = -1.0
		prev_down = {}
		for a in ACTIONS:
			prev_down[a] = Input.is_action_pressed(a)
	if cur_key == "" or demos.has(cur_key) or p._respawning:
		return
	gt += delta
	for a in ACTIONS:
		var d: bool = Input.is_action_pressed(a)
		if d != prev_down[a]:
			buf_e.append([snappedf(gt, 0.001), a, 1 if d else 0])
			prev_down[a] = d
	if gt >= next_sample:
		next_sample += DT
		var spr = p.animated_sprite
		var an := String(spr.animation)
		var ai := anims.find(an)
		if ai < 0:
			anims.append(an); ai = anims.size() - 1
		var gp: Vector2 = spr.global_position
		var gs: Vector2 = spr.global_scale
		var rope := 2 if p.chain.hooked else (1 if p.chain.flying else 0)
		var tip: Vector2 = p.chain.tip
		buf_s.append([snappedf(gt, 0.001), snappedf(gp.x, 0.1), snappedf(gp.y, 0.1), snappedf(spr.global_rotation, 0.001),
			snappedf(gs.x, 0.01), snappedf(gs.y, 0.01), 1 if spr.flip_h else 0, ai, spr.frame, rope,
			snappedf(tip.x, 0.1), snappedf(tip.y, 0.1)])
	if coach._completed and success_at < 0.0:
		success_at = gt
	if success_at >= 0.0 and gt >= success_at + 0.8:
		_finish_piece()

func _finish_piece() -> void:
	# début : 1 s avant le 1er appui d'une action des invites de l'atelier
	var acts := []
	for pr in coach.workshops[cur_idx].get("prompts", []):
		acts.append(String(pr.action))
	var first := -1.0
	for e in buf_e:
		if e[2] == 1 and acts.has(e[1]) and e[1] != "move_right":
			first = e[0]; break
	var t0 := maxf(0.0, first - 1.0) if first >= 0.0 else 0.0
	# ateliers à tremplins : seulement le DERNIER saut (celui qui a réussi)
	if coach.workshops[cur_idx].has("ramps"):
		var last_jump := -1.0
		for e in buf_e:
			if e[2] == 1 and e[1] == "jump":
				last_jump = e[0]
		if last_jump >= 0.0:
			t0 = maxf(t0, last_jump - 1.6)
	var s2 := []
	for smp in buf_s:
		if smp[0] >= t0:
			var c: Array = smp.duplicate()
			c[0] = snappedf(c[0] - t0, 0.001)
			s2.append(c)
	var e2 := []
	for e in buf_e:
		if e[0] >= t0 and e[1] != "move_right":
			e2.append([snappedf(e[0] - t0, 0.001), e[1], e[2]])
	demos[cur_key] = {"anims": anims.duplicate(), "s": s2, "e": e2}
	print("REC ok ", cur_key, " : %.1f s, %d échantillons, %d appuis" % [s2[s2.size() - 1][0] if not s2.is_empty() else 0.0, s2.size(), e2.size()])

func _save(how: String) -> void:
	done = true
	var out := OS.get_environment("OUT")
	if out == "":
		out = "res://src/levels/tutorial/demos.json"
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(demos))
	f.close()
	print("RESULT ", how, " démos=", demos.keys(), " -> ", out, " échecs=", fails_by, " temps_course=", root.get_node("RaceManager").race_time)
	quit()

# --- le bot obéissant ---------------------------------------------------------------
func _bot(delta: float) -> void:
	var pr = coach.prompt
	var ls = p.landing
	# trop d'échecs : on passe l'atelier (pas de démo pour celui-là)
	if coach.bubble._skip.visible and coach._fails >= 3:
		var ev := InputEventKey.new(); ev.keycode = KEY_TAB; ev.pressed = true
		Input.parse_input_event(ev)
		print("BOT passe l'atelier ", coach._index + 1)
	if coach._final_started:
		Input.action_press("move_right")
		return
	if coach._demo_phase != "":
		return   # démo du fantôme : le joueur est tenu, on regarde
	if pr.is_active():
		if answered_ms != pr._started_ms:
			if react_at < 0:
				react_at = frames + (int(OS.get_environment("REACT")) if OS.get_environment("REACT") != "" else 4)
			if frames >= react_at:
				answered_ms = pr._started_ms
				react_at = -1
				print("BOT invite %s (%s) x=%d pos=%s cible=%s" % [pr.action, pr.mode, p.global_position.x, p.global_position.round(), pr.target_world])
				match pr.mode:
					"release":
						Input.action_release(pr.action); holding.erase(pr.action)
					"repress":
						Input.action_release(pr.action)
						set_meta("repress_at", frames + 3)
					_:
						if pr.action == "move_left":
							Input.action_release("move_right")
						if pr.action == "move_right":
							Input.action_release("move_left"); holding.erase("move_left")
						Input.action_press(pr.action)
						holding[pr.action] = true
						set_meta(pr.action + "_at", frames)
						if pr.action == "rotate_trigo" and coach._index >= 0 and coach.workshops[coach._index].key == "manual" and p.is_on_ground:
							manual_until = coach._ground_t + 1.8
		if has_meta("repress_at") and frames >= get_meta("repress_at"):
			remove_meta("repress_at"); Input.action_press(pr.action); holding[pr.action] = true; set_meta(pr.action + "_at", frames)
		return
	react_at = -1
	if has_meta("repress_at"):
		remove_meta("repress_at"); Input.action_press("hook"); holding["hook"] = true
	# dans la cheminée : on tient la direction demandée par la dernière invite
	if holding.has("move_left"):
		Input.action_release("move_right")
	else:
		Input.action_press("move_right")
	# MANUAL : petits coups pour rester dans la zone (22° à 62° en arrière)
	if manual_until > 0.0:
		var deg: float = rad_to_deg(ls.tail_tilt)
		if not p.is_on_ground or coach._ground_t > manual_until or coach._completed:
			manual_until = -1.0
			Input.action_release("rotate_trigo"); holding.erase("rotate_trigo")
		elif deg > -40.0:
			Input.action_press("rotate_trigo")
		else:
			Input.action_release("rotate_trigo")
		return
	# vrille du COMBO : un tour complet, puis on lâche
	if holding.has("rotate_horaire") and not p.is_on_ground:
		spin += absf(angle_difference(last_rot, p.rotation))
		if spin >= deg_to_rad(350.0):
			Input.action_release("rotate_horaire"); holding.erase("rotate_horaire")
	else:
		spin = 0.0
	last_rot = p.rotation
	# relâcher ce qui doit l'être (comme un joueur)
	if OS.get_environment("NOROT") != "":
		Input.action_release("rotate_trigo"); holding.erase("rotate_trigo")
	# rotation avant le sol : on lâche une fois assez tourné (TAIL / BEAK ≈ 45°)
	var key2: String = coach.workshops[coach._index].key if coach._index >= 0 else ""
	# (Pinpouin se redresse tout seul en l'air : on GARDE, en dosant autour de 50°)
	if holding.has("rotate_trigo") and key2 in ["tail", "manual"] and not p.is_on_ground:
		if p.rotation * float(p.facing) < -deg_to_rad(55.0): Input.action_release("rotate_trigo")
		else: Input.action_press("rotate_trigo")
	if holding.has("rotate_horaire") and key2 == "nose" and not p.is_on_ground:
		if p.rotation * float(p.facing) > deg_to_rad(55.0): Input.action_release("rotate_horaire")
		else: Input.action_press("rotate_horaire")
	for a in holding.keys():
		var rel := false
		match a:
			"jump", "trix": rel = true
			"move_right": rel = false
			"move_left": rel = not p.chain.hooked and p.is_on_ground
			"rotate_trigo", "rotate_horaire": rel = p.is_on_ground
			"pump": rel = not p.is_on_ground or p._velocity.y < 0
			"pull": rel = not p.chain.hooked and not p.chain.flying and p.is_on_ground
			"hook": rel = ((p.is_on_ground and not p.chain.hooked and not p.chain.flying) or coach._completed) and frames - int(get_meta("hook_at", -999)) > 40
		if rel:
			Input.action_release(a); holding.erase(a)
