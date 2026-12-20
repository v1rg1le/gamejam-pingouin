extends CanvasLayer
# =============================================================================
#  [AVALANCHE 2.39] L'écran du mode « Avalanche ! »
# -----------------------------------------------------------------------------
#  Repris de la maquette vidéo validée (19/12) :
#   - en haut, une barre : l'avalanche à gauche, chaque Pinpouin (point de sa
#     couleur, le tien plus gros), le premier à droite avec sa distance ;
#     « Manche n · 3 pour gagner » et le tableau des manches gagnées ;
#   - au-dessus de chaque Pinpouin : son nom et une flèche de sa couleur ; en
#     surf, la jauge « SURF ! » qui se vide ; « SAUVÉ ! » / « EMPORTÉ ! » ;
#   - un voile blanc sur le bord gauche quand l'avalanche arrive sur toi ;
#   - « 3, 2, 1… GO ! » (Solo), « L'avalanche part ! », « 1 km : elle se
#     rapproche ! », le gagnant de la manche, puis la fin de la partie ;
#   - éliminé : « Tu regardes : … » avec ◀ ▶ (et « Passer » contre des bots).
#  Tout le texte est en français (charte d'écriture : espace fine avant ! ? :).
# =============================================================================

const NB := "\u202f"           # espace fine insécable (avant ! ? :)
var mode = null                # AvalancheMode
var _canvas: Control
var _spec_box: HBoxContainer = null
var _spec_label: Label = null
var _end_shown := false
var _km_msg_t := -1.0          # « 1 km » : s restantes d'affichage


func _ready() -> void:
	layer = 15                 # au-dessus du jeu, sous la pause et les menus
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)


func _process(delta: float) -> void:
	if mode == null or not is_instance_valid(mode):
		return
	_canvas.queue_redraw()
	# « 1 km : l'avalanche se rapproche ! » (une fois par manche)
	# (le premier passe le 1er km : calculé ici, pour que les invités du Multi
	# le voient aussi — c'est l'hôte qui fait avancer l'avalanche)
	var ld: Dictionary = mode.leader()
	if _km_msg_t < 0.0 and not ld.is_empty() and mode.meters(mode.racer_x(ld)) >= mode.CLOSE_FROM_M:
		_km_msg_t = 3.0
	elif _km_msg_t > 0.0:
		_km_msg_t = maxf(0.0, _km_msg_t - delta)
	_update_spectator_ui()


# --- outils de dessin --------------------------------------------------------
func _txt(p: Vector2, s: String, size: int, col: Color, center := true, outline := 8) -> void:
	var f: Font = Menu21.FONT_BOLD
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := p - Vector2(w * 0.5 if center else 0.0, 0)
	if outline > 0:
		_canvas.draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(0.05, 0.08, 0.15, 0.9))
	_canvas.draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _to_screen(world: Vector2) -> Vector2:
	return _canvas.get_viewport().get_canvas_transform() * world


func _dots(n: int, total: int) -> String:
	var s := ""
	for i in total:
		s += "●" if i < n else "○"
	return s


# --- le dessin ---------------------------------------------------------------
func _draw_hud() -> void:
	var W := _canvas.size.x
	var H := _canvas.size.y
	var rs: Array = mode.racers()
	var me: Dictionary = mode.me()
	# --- voile blanc : l'avalanche arrive sur toi
	if not me.is_empty() and me.state != "out" and mode.is_go():
		var gap: float = mode.racer_x(me) - mode.front_x
		if gap < 2600.0:
			var a := clampf(1.0 - gap / 2600.0, 0.0, 1.0)
			var wv := W * (0.12 + 0.25 * a)
			var pts := PackedVector2Array([Vector2(0, 0), Vector2(wv, 0), Vector2(wv, H), Vector2(0, H)])
			var cols := PackedColorArray([Color(1, 1, 1, 0.75 * a), Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 0.75 * a)])
			_canvas.draw_polygon(pts, cols)
			if gap < 1300.0 and me.state == "run":
				_txt(Vector2(W * 0.5, H * 0.24), "L'AVALANCHE" + NB + "!", 40, Color(1, 1, 1), true, 10)
	# --- barre du haut
	_canvas.draw_rect(Rect2(0, 0, W, 86), Color(0.05, 0.08, 0.16, 0.55))
	_txt(Vector2(22, 38), "AVALANCHE" + NB + "!", 26, Color(1, 1, 1), false)
	_txt(Vector2(22, 68), "Manche %d  ·  %d pour gagner" % [mode.round_no, mode.WIN_ROUNDS], 17, Color(0.85, 0.9, 1), false, 5)
	var x0 := 250.0
	var x1 := W - 90.0
	var y := 44.0
	_canvas.draw_line(Vector2(x0, y), Vector2(x1, y), Color(1, 1, 1, 0.35), 6.0, true)
	var ld: Dictionary = mode.leader()
	var lx: float = mode.racer_x(ld) if not ld.is_empty() else mode.front_x + 3000.0
	var lo: float = mode.front_x
	var hi: float = maxf(lx, lo + 3000.0)
	# l'avalanche, à gauche (boule blanche)
	_canvas.draw_circle(Vector2(x0, y), 15, Color(0.95, 0.97, 1.0))
	_canvas.draw_circle(Vector2(x0 - 9, y - 6), 9, Color(0.85, 0.9, 1.0))
	for r in rs:
		if r.state == "out":
			continue
		var px := lerpf(x0, x1, clampf((mode.racer_x(r) - lo) / (hi - lo), 0.0, 1.0))
		var big: bool = r.kind == "me"
		_canvas.draw_circle(Vector2(px, y), 13 if big else 10, Color(0.05, 0.08, 0.15))
		_canvas.draw_circle(Vector2(px, y), 10 if big else 7, r.col)
	if not ld.is_empty():
		var m: float = maxf(0.0, mode.meters(lx))
		var txt := ("%d m" % int(m)) if m < 1000.0 else (("%.1f km" % (m / 1000.0)).replace(".", ","))
		_txt(Vector2(x1, 76), txt, 16, Color(1, 1, 1, 0.85), true, 4)
	# --- manches gagnées (à droite, sous la barre)
	var sy := 112.0
	var box_h := 14.0 + 20.0 * rs.size()
	_canvas.draw_rect(Rect2(W - 214.0, 94.0, 204.0, box_h), Color(0.05, 0.08, 0.16, 0.45))
	for r in rs:
		var n: int = int(mode.scores.get(r.key, 0))
		var line: String = "%s  %s" % [r.name, _dots(n, mode.WIN_ROUNDS)]
		var col: Color = r.col if r.state != "out" else Color(r.col, 0.45)
		_txt(Vector2(W - 204.0, sy), line, 15, col, false, 4)
		sy += 20.0
	# --- noms, jauges et messages au-dessus des Pinpouin
	for r in rs:
		if r.node == null or not is_instance_valid(r.node):
			continue
		var sp := _to_screen(r.node.global_position)
		if sp.x < -60 or sp.x > W + 60 or sp.y < -60 or sp.y > H + 60:
			continue
		var top := sp + Vector2(0, -58)
		if r.kind == "bot":
			# [AVALANCHE 2.41] un bot sur deux un peu plus haut : au départ
			# (et en peloton), les noms ne se chevauchent plus
			top.y -= 22.0 * float(rs.find(r) % 2)
		if r.state != "out" and r.kind == "bot":   # (les joueurs en ligne ont déjà leur nom)
			var tri := PackedVector2Array([top + Vector2(-10, -6), top + Vector2(10, -6), top + Vector2(0, 7)])
			_canvas.draw_colored_polygon(tri, r.col)
			_txt(top + Vector2(0, -13), r.name, 18, r.col, true, 6)
		if r.state == "surf":
			var gw := 90.0
			var gp := top + Vector2(-gw * 0.5, -54)
			var k: float = 1.0 - r.surf_t / mode.surf_time_for(r) if r.kind != "remote" else 1.0
			_canvas.draw_rect(Rect2(gp, Vector2(gw, 12)), Color(0.05, 0.08, 0.15, 0.85))
			_canvas.draw_rect(Rect2(gp + Vector2(2, 2), Vector2((gw - 4) * clampf(k, 0.0, 1.0), 8)), Color(1.0, 0.45, 0.35))
			_txt(top + Vector2(0, -62), "SURF" + NB + "!", 20, Color(1, 0.9, 0.5), true, 6)
			if r.kind == "me" and not r.saved:
				_txt(Vector2(W * 0.5, H * 0.32), "Repasse devant" + NB + "!", 30, Color(1, 0.9, 0.5), true, 8)
		if r.tag_t > 0.0 and r.tag != "":
			var tp := top + Vector2(0, -88)
			if r.state == "out":
				tp = _to_screen(Vector2(mode.front_x - 400.0, mode._mass.ground_y(mode.front_x) - 560.0)) if mode._mass != null else tp
			_txt(tp, r.tag, 26, r.tag_col, true, 8)
	# --- textes au centre
	if mode.countdown_left() > 0.0:
		var c := int(ceil(mode.countdown_left()))
		_txt(Vector2(W * 0.5, H * 0.42), str(c), 96, Color(1, 1, 1), true, 14)
	elif mode.is_go() and mode.t < 1.0:
		_txt(Vector2(W * 0.5, H * 0.42), "GO" + NB + "!", 96, Menu21.YEL, true, 14)
	elif mode.is_go() and mode.t > mode.AV_DELAY - 0.2 and mode.t < mode.AV_DELAY + 1.8:
		_txt(Vector2(W * 0.5, H * 0.3), "L'avalanche part" + NB + "!", 34, Color(1, 1, 1), true, 9)
	if _km_msg_t > 0.0 and not mode.round_over():
		_txt(Vector2(W * 0.5, H * 0.3), "1 km" + NB + ": l'avalanche se rapproche" + NB + "!", 30, Color(1, 1, 1), true, 9)
	if mode.round_over() and not mode.match_over():
		var w: Dictionary = mode._find(mode.winner_key())
		var nm: String = str(w.get("name", "?")).to_upper()
		_txt(Vector2(W * 0.5, H * 0.4), "MANCHE %d" % mode.round_no + NB + ": " + nm + NB + "!", 60, w.get("col", Color.WHITE), true, 12)
		var left: int = mode.WIN_ROUNDS - int(mode.scores.get(mode.winner_key(), 0))
		var sub := "Encore %d manche%s à gagner" % [left, "s" if left > 1 else ""]
		_txt(Vector2(W * 0.5, H * 0.4 + 54), sub, 26, Color(0.9, 0.95, 1), true, 8)
	if mode.spectating() and not mode.round_over():
		_txt(Vector2(W * 0.5, H * 0.2), "Emporté" + NB + "! Tu regardes la suite.", 24, Color(1, 1, 1), true, 7)


# --- spectateur : « Tu regardes : … » + ◀ ▶ (+ « Passer » contre des bots) ---
func _update_spectator_ui() -> void:
	var on: bool = mode.spectating() and not mode.round_over()
	if on and _spec_box == null:
		_spec_box = HBoxContainer.new()
		_spec_box.theme = Menu21.theme()
		_spec_box.add_theme_constant_override("separation", 12)
		_spec_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_spec_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_spec_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_spec_box.offset_top = -86
		_spec_box.offset_bottom = -22
		add_child(_spec_box)
		var prev := Menu21.button("◀", "", 64, 58, 24)
		prev.pressed.connect(func(): mode.spectate_cycle(-1))
		_spec_box.add_child(prev)
		_spec_label = Label.new()
		_spec_label.custom_minimum_size = Vector2(300, 0)
		_spec_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_spec_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_spec_label.add_theme_font_override("font", Menu21.FONT_BOLD)
		_spec_label.add_theme_font_size_override("font_size", 22)
		_spec_label.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.15))
		_spec_label.add_theme_constant_override("outline_size", 6)
		_spec_box.add_child(_spec_label)
		var nxt := Menu21.button("▶", "", 64, 58, 24)
		nxt.pressed.connect(func(): mode.spectate_cycle(1))
		_spec_box.add_child(nxt)
		if not mode.net:
			# contre des bots : on peut passer, le premier gagne la manche
			var skip := Menu21.button("Passer  ▶▶", "primary", 170, 58, 20)
			skip.pressed.connect(mode.skip_round)
			_spec_box.add_child(skip)
			if Settings.controls != Settings.TOUCH:
				skip.grab_focus.call_deferred()
	if _spec_box != null:
		_spec_box.visible = on
		var tg: Dictionary = mode.spectate_target()
		_spec_label.text = ("Tu regardes" + NB + ": " + str(tg.name)) if not tg.is_empty() else ""
		_spec_label.add_theme_color_override("font_color", tg.get("col", Color.WHITE))


## Fin de la partie : le gagnant, les manches de chacun, Rejouer / Menu (Solo).
func show_match_end() -> void:
	if _end_shown:
		return
	_end_shown = true
	if _spec_box != null:
		_spec_box.visible = false
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	var rk: Array = mode.final_ranking()
	var w: Array = rk[0] if not rk.is_empty() else ["?", "", 0]
	var me_won: bool = not mode.me().is_empty() and str(w[1]) == str(mode.me().key)
	var title := ("Tu gagnes la partie" + NB + "!") if me_won else (str(w[0]) + " gagne la partie" + NB + "!")
	var d := Menu21.dialog(holder, title, "", 520)
	var col: VBoxContainer = d.col
	for e in rk:
		var r: Dictionary = mode._find(str(e[1]))
		var l := Label.new()
		l.text = "%s   %s" % [str(e[0]), _dots(int(e[2]), mode.WIN_ROUNDS)]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", Menu21.FONT_BOLD)
		l.add_theme_font_size_override("font_size", 22)
		l.add_theme_color_override("font_color", r.get("col", Color.WHITE))
		col.add_child(l)
	if mode.net:
		col.add_child(Menu21.hint_label("Retour au salon dans un instant…", 18))
		return
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	col.add_child(row)
	var again := Menu21.button("▶  Rejouer", "primary", 200, 58, 22)
	again.pressed.connect(mode.replay)
	row.add_child(again)
	var menu := Menu21.button("Menu", "", 160, 58, 22)
	menu.pressed.connect(mode.quit_to_menu)
	row.add_child(menu)
	if Settings.controls != Settings.TOUCH:
		again.grab_focus.call_deferred()
