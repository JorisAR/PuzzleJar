extends GameScreen
## Ant Picnic: keep the ants off the cake for a few rounds. Every ant shows what it will do;
## your gummies walk, then shove ants into jam, off the blanket, or into each other.
## Rules live in ant_sim.gd, levels in ant_gen.gd.

const W := AntSim.W
const H := AntSim.H
const CLOTH_A := Color("ffffff")
const CLOTH_B := Color("ffd9d2")
const BITE := Color("e8434f")

var sim: AntSim
var start_data := {}
var board: Board
var end_btn: JuicyButton
var sel := -1
var cell := 60.0
var origin := Vector2.ZERO
var _undo: Array = []            # AntSim.to_data() before each action
var _vis := {}                   # unit id -> Vector2 position in cells (eased)
var _flash := {}                 # unit id -> 0..1 hit flash
var _poofs: Array = []           # [cell pos, time, colour]
var _hint: Array = []            # [gid, to, aid, time]
var _turn := false               # the ants are moving, or the hint is thinking
var _t := 0.0


class Board:
	extends Control
	var game: Control

	func _gui_input(e: InputEvent) -> void:
		game._board_input(e)

	func _draw() -> void:
		game._draw_board(self)


func _setup() -> void:
	rule = "Shove ants into jam, off the edge, or into each other."
	board = Board.new()
	board.game = self
	play.add_child(board)
	end_btn = JuicyButton.make("End turn", "next", accent, Color.WHITE)
	end_btn.font_size = 26
	end_btn.pressed.connect(_end_turn)
	play.add_child(end_btn)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("rounds", "Rounds", ["Auto", "3", "5", "8"], [null, 3, 5, 8]),
		Rules.row("wave", "Ants per round", ["Auto", "Few", "Many", "Swarm"], [null, 0.6, 1.6, 2.6]),
		Rules.row("soldiers", "Soldier ants", ["Auto", "None", "Some", "Lots"], [null, 0.0, 0.25, 0.6]),
		Rules.row("move", "Gummy steps", ["Auto", "2", "3", "4"], [null, 2, 3, 4]),
		Rules.row("cake", "Cake slices", ["Auto", "1", "3", "6"], [null, 1, 3, 6]),
	]


func _describe(d: int) -> String:
	var p := tuned(AntGen.params(d))
	return "%d rounds, %d slices of cake, %s soldiers" % [p.rounds, p.cake, "no" if p.soldiers == 0.0 else ("some" if p.soldiers < 0.3 else "lots of")]


func _start() -> void:
	var g: Dictionary = await AntGen.make(diff, rng(), rules(), self)
	if not is_inside_tree():
		return
	sim = g.sim
	start_data = sim.to_data()
	_undo.clear()
	sel = -1
	_hint = []
	_poofs.clear()
	_snap_vis()
	_layout_play()
	Fx.pop_in(board, 0.0, 0.92, 0.35)
	Fx.pop_in(end_btn, 0.2)


func _state() -> Variant:
	return {"sim": sim.to_data(), "start": start_data}


func _resume(s: Variant) -> void:
	sim = AntSim.from_data(s.sim)
	start_data = s.start
	_snap_vis()


func _undo_stack() -> Variant:
	return _undo


func _layout_play() -> void:
	var w := play.size.x
	var h := play.size.y
	cell = floorf(minf((w - 16.0) / W, (h - 120.0) / H))
	origin = Vector2((w - cell * W) * 0.5, 4.0)
	board.position = Vector2.ZERO
	board.size = Vector2(w, h)
	Ui.place(end_btn, Rect2(w - 250.0, origin.y + cell * H + 22.0, 250.0, 80.0))
	end_btn.pivot_offset = end_btn.size * 0.5


func _snap_vis() -> void:
	_vis.clear()
	_flash.clear()
	if sim:
		for u: Dictionary in sim.units:
			_vis[u.id] = Vector2(u.p)


# --- input -------------------------------------------------------------------

func _board_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if not mb or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if over or paused or _turn or sim == null:
		return
	var q := Vector2i(((mb.position - origin) / cell).floor())
	if not AntSim.inside(q):
		_select(-1)
		return
	var u: Variant = sim.unit_at(q)
	var g: Variant = sim.by_id(sel) if sel >= 0 else null
	if g != null:
		for a: Dictionary in sim.targets(g):
			if a.p == q:
				_shove(g, a)
				return
		if q != g.p and sim.reach(g).has(q):
			_walk(g, q)
			return
		if q == g.p:
			_select(-1)
			return
	if u != null and u.k == "g":
		if u.acted:
			Fx.shake(board, 1.0)
			toast("That gummy is done this turn")
			return
		_select(u.id)
		return
	_select(-1)


func _select(id: int) -> void:
	sel = id
	if id >= 0:
		Sfx.play("tap", 1.2, -6.0)
		Save.buzz(6)


func _push() -> void:
	_undo.append(sim.to_data())
	_hint = []


func _walk(g: Dictionary, to: Vector2i) -> void:
	_push()
	sim.walk(g.id, to)
	Sfx.play("pop", 1.1, -4.0)
	Save.buzz(8)
	if sim.targets(g).is_empty():
		sim.rest(g.id)
		_select(-1)
	_after_action()


func _shove(g: Dictionary, a: Dictionary) -> void:
	_push()
	var ev := sim.shove(g.id, a.id)
	_show(ev)
	_select(-1)
	_after_action()


func _after_action() -> void:
	# everyone's done: nudge the End turn button
	if sim.gummies().all(func(x: Dictionary) -> bool: return x.acted):
		Fx.punch(end_btn, 0.12)


## Sound and pictures for one sim event.
func _show(ev: Dictionary) -> void:
	match ev.what:
		"jam":
			_poof(ev.to, Color("c2185b"))
			Sfx.play("plop", 0.8)
			Save.buzz(20)
		"off":
			_poof(ev.to, Color("8d6e63"))
			Sfx.play("whoosh", 1.2)
			Save.buzz(16)
		"bump":
			_flash[ev.id] = 1.0
			if ev.other >= 0:
				_flash[ev.other] = 1.0
			Sfx.play("thud", 1.3)
			Save.buzz(16)
			Fx.shake(board, 0.6)
		"move", "step":
			Sfx.play("tap", 0.9, -8.0)
		"bite":
			if ev.other >= 0:
				_flash[ev.other] = 1.0
			Sfx.play("bad", 1.4, -4.0)
			Save.buzz(20)
		"cake":
			_poof(ev.to, Color("ffb3c7"))
			Sfx.play("bad", 1.0)
			Save.buzz(30)
			Fx.shake(board, 2.0)
	for id: int in _vis.keys():
		var u: Variant = sim.by_id(id)
		if u == null:
			if ev.what != "jam" and ev.what != "off":
				_poof(Vector2i(_vis[id]), Color("3b2a2a") if id != ev.id else Color("8d6e63"))
			_vis.erase(id)


func _poof(p: Vector2i, col: Color) -> void:
	_poofs.append([Vector2(p), _t, col])


# --- the ants' turn ----------------------------------------------------------

func _end_turn() -> void:
	if over or paused or _turn or sim == null:
		return
	_push()
	_turn = true
	sel = -1
	end_btn.disabled = true
	for a: Dictionary in sim.ants():
		if sim.by_id(a.id) == null:
			continue
		var ev := sim.act(a)
		_show(ev)
		await get_tree().create_timer(Fx.d(0.26 if ev.what != "wait" else 0.08)).timeout
		if not is_inside_tree():
			return
		if sim.lost():
			break
	if sim.lost():
		_turn = false
		end_btn.disabled = false
		if sim.cake <= 0:
			lose("No more cake!", "The ants got the last slice in round %d of %d." % [sim.round, sim.rounds], true)
		else:
			lose("Gummies down!", "Every gummy got nibbled in round %d of %d." % [sim.round, sim.rounds], true)
		return
	var born := sim.next_round()
	for id in born:
		_vis[id] = Vector2((sim.by_id(id) as Dictionary).p) - Vector2(0, 0.8)
	if not born.is_empty():
		Sfx.play("pop", 0.8, -4.0)
	_turn = false
	end_btn.disabled = false
	if sim.won():
		for gm: Dictionary in sim.gummies():
			_flash[gm.id] = 0.6
		win(1.0, "Cake saved with %d of %d %s left  ·  %s" % [sim.cake, sim.cake_max, "slice" if sim.cake_max == 1 else "slices", Puzzle.clock(maxi(1, roundi(elapsed)))])


func _on_undo() -> void:
	if _undo.is_empty() or _turn:
		Fx.shake(_tool_btns[0], 2.0)
		return
	sim = AntSim.from_data(_undo.pop_back())
	sel = -1
	_hint = []
	_snap_vis()
	Sfx.play("whoosh", 1.2, -6.0)


func _on_restart() -> void:
	if _turn:
		return
	_push()
	sim = AntSim.from_data(start_data)
	sel = -1
	_snap_vis()
	Sfx.play("whoosh")


func _on_hint() -> void:
	if _turn:
		return
	_turn = true
	toast("Thinking…", 0.8)
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, sim.round, _undo.size()])
	var line := await AntGen.solve(sim, r, 6, 40, self)
	_turn = false
	if not is_inside_tree():
		return
	if line.is_empty() or (line[0] as Array).is_empty():
		if sim.gummies().all(func(x: Dictionary) -> bool: return x.acted):
			toast("Everyone's moved: end your turn")
		else:
			toast("No sure way from here. Try undo.", 2.2)
			Sfx.play("bad", 1.2, -6.0)
		return
	count_hint()
	var st: Array = line[0][0]
	_hint = [st[0], st[1], st[2], _t]
	sel = st[0]
	Sfx.play("pop", 1.2)


# --- drawing -----------------------------------------------------------------

func _process(dt: float) -> void:
	super(dt)
	_t += dt
	if sim == null:
		return
	var k := Fx.damp(14.0, dt)
	for u: Dictionary in sim.units:
		_vis[u.id] = (_vis.get(u.id, Vector2(u.p)) as Vector2).lerp(Vector2(u.p), k)
	for id: int in _flash.keys():
		_flash[id] = maxf(0.0, float(_flash[id]) - dt * 2.5)
	_poofs = _poofs.filter(func(p: Array) -> bool: return _t - float(p[1]) < 0.5)
	if Fx.lively(not _poofs.is_empty()):
		board.queue_redraw()


func _cc(p: Vector2) -> Vector2:
	return origin + (p + Vector2(0.5, 0.5)) * cell


func _draw_board(ci: CanvasItem) -> void:
	if sim == null:
		return
	var grid := Rect2(origin, Vector2(W, H) * cell)
	Ui.rrect(ci, Rect2(grid.position + Vector2(-10, -2), grid.size + Vector2(20, 22)), Color(0, 0, 0, 0.08), 24)
	Ui.rrect(ci, grid.grow(10), Color.WHITE, 24)
	for y in H:
		for x in W:
			var r := Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell))
			ci.draw_rect(r, CLOTH_B if (x + y) % 2 == 1 else CLOTH_A)
	# holes where ants climb out at the end of this round
	if sim.round <= sim.rounds and sim.round < sim.rounds and sim.round - 1 < sim.spawns.size():
		for s: Array in sim.spawns[sim.round - 1]:
			var c := _cc(Vector2(int(s[0]), 0))
			Art.ellipse(ci, c + Vector2(0, -cell * 0.28), cell * 0.3, cell * 0.12, Color("6d4c41"))
			Art.ellipse(ci, c + Vector2(0, -cell * 0.3), cell * 0.22, cell * 0.07, Color("3e2723"))
	var cake_c := Vector2.ZERO
	var cakes := 0
	for y in H:
		for x in W:
			var p := Vector2i(x, y)
			match sim.tile_at(p):
				AntSim.ROCK:
					_basket(ci, _cc(Vector2(p)), cell)
				AntSim.JAM:
					_jam(ci, _cc(Vector2(p)), cell)
				AntSim.CAKE:
					cake_c += _cc(Vector2(p))
					cakes += 1
	if cakes > 0:
		_cake(ci, cake_c / cakes, cell)
	var g: Variant = sim.by_id(sel) if sel >= 0 else null
	if g != null and not _turn:
		for q in sim.reach(g):
			if q != g.p:
				Ui.rrect(ci, Rect2(origin + Vector2(q) * cell, Vector2(cell, cell)).grow(-cell * 0.08), Color(accent, 0.28), cell * 0.18)
	# what every ant is about to do
	var order := 1
	for a: Dictionary in sim.ants():
		var from := _cc(_vis.get(a.id, Vector2(a.p)))
		var dv := Vector2(a.d)
		if a.bite:
			var tc := _cc(Vector2(a.p + a.d))
			Ui.rrect(ci, Rect2(tc - Vector2(cell, cell) * 0.5, Vector2(cell, cell)).grow(-cell * 0.06), Color(BITE, 0.18 + 0.08 * sin(_t * 6.0)), cell * 0.18)
			_jaws(ci, tc, cell * 0.22, dv)
		else:
			var tip := from + dv * cell * 0.62
			var side := dv.orthogonal() * cell * 0.12
			ci.draw_colored_polygon(PackedVector2Array([tip, tip - dv * cell * 0.18 + side, tip - dv * cell * 0.18 - side]), Color(Pal.INK, 0.35))
		Ui.text_centered(ci, Ui.BOLD, str(order), from + Vector2(cell * 0.33, -cell * 0.33), int(cell * 0.22), Color(Pal.INK, 0.55))
		order += 1
	# shove targets
	if g != null and not _turn:
		for a: Dictionary in sim.targets(g):
			var c := _cc(Vector2(a.p))
			var dv := Vector2(a.p - g.p)
			ci.draw_arc(c, cell * 0.46, 0, TAU, 28, Color(accent, 0.9), 4.0, true)
			var tip := c + dv * cell * 0.75
			ci.draw_line(c + dv * cell * 0.38, tip, accent, 5.0, true)
			ci.draw_colored_polygon(PackedVector2Array([tip + dv * 8.0, tip - dv * 6.0 + dv.orthogonal() * 9.0, tip - dv * 6.0 - dv.orthogonal() * 9.0]), accent)
			var res := sim.shove_result(g, a)
			if res != "move":
				var mark := tip + dv * cell * 0.22
				Art.circle(ci, mark, cell * 0.16, Color.WHITE)
				Ui.text_centered(ci, Ui.BOLD, "−1" if res == "bump" and a.hp > 1 else "✕", mark, int(cell * 0.2), BITE)
	# units
	for u: Dictionary in sim.units:
		var c := _cc(_vis.get(u.id, Vector2(u.p)))
		var hurt := float(_flash.get(u.id, 0.0))
		if u.k == "g":
			var col: Color = Pal.CANDY[[0, 1, 3, 4, 2][int(u.id) % 5]]
			if u.acted and not _turn and not over:
				col = col.lerp(Color("d8d4e8"), 0.55)
			col = col.lerp(Color.WHITE, hurt)
			if u.id == sel:
				Art.ellipse(ci, c + Vector2(0, cell * 0.32), cell * 0.4, cell * 0.12, Color(accent, 0.45))
			MarchArt.bear(ci, c + Vector2(0, -cell * 0.06 - (sin(_t * 8.0) * 2.0 if u.id == sel else 0.0)), cell * 0.36, col)
			_pips(ci, c + Vector2(0, cell * 0.42), int(u.hp), Color("ff5d73"))
		else:
			_ant(ci, c, cell * 0.42, Vector2(u.d), u.k == "s", hurt)
			if u.k == "s":
				_pips(ci, c + Vector2(0, cell * 0.42), int(u.hp), Pal.INK)
	for pf: Array in _poofs:
		var k := clampf((_t - float(pf[1])) / 0.5, 0.0, 1.0)
		var c := _cc(pf[0])
		for i in 6:
			var a := i * TAU / 6.0 + float(pf[1])
			Art.circle(ci, c + Vector2.from_angle(a) * cell * (0.15 + 0.4 * k), cell * 0.1 * (1.0 - k), pf[2])
	# hint
	if _hint.size() == 4:
		var pulse := 0.5 + 0.5 * sin((_t - float(_hint[3])) * 8.0)
		ci.draw_arc(_cc(Vector2(_hint[1])), cell * 0.44, 0, TAU, 28, Color("ffc53d", 0.5 + 0.5 * pulse), 5.0, true)
		if int(_hint[2]) >= 0:
			var a: Variant = sim.by_id(_hint[2])
			if a != null:
				ci.draw_arc(_cc(Vector2(a.p)), cell * 0.44, 0, TAU, 28, Color("ffc53d", 0.5 + 0.5 * pulse), 5.0, true)
	# round and cake
	var y := origin.y + cell * H + 62.0
	var rtxt := "Round %d of %d" % [mini(sim.round, sim.rounds), sim.rounds]
	ci.draw_string(Ui.BOLD, Vector2(origin.x, y - 6), rtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Pal.INK)
	for i in sim.cake_max:
		var p := Vector2(origin.x + 14.0 + i * 30.0, y + 22.0)
		var col := Color("ff8fb0") if i < sim.cake else Color("e4dfef")
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-11, 9), p + Vector2(11, 9), p + Vector2(0, -11)]), col)
		if i < sim.cake:
			Art.circle(ci, p + Vector2(0, -9), 3.5, BITE)


func _pips(ci: CanvasItem, c: Vector2, n: int, col: Color) -> void:
	for i in n:
		Art.circle(ci, c + Vector2((i - (n - 1) * 0.5) * cell * 0.13, 0), cell * 0.045, col)


func _jaws(ci: CanvasItem, c: Vector2, s: float, d: Vector2) -> void:
	var side := d.orthogonal()
	for k: float in [-1.0, 1.0]:
		var base := c - d * s * 0.6 + side * s * 0.55 * k
		ci.draw_colored_polygon(PackedVector2Array([base, base + d * s * 1.1 - side * s * 0.45 * k, base + d * s * 0.2 - side * s * 0.1 * k]), BITE)


func _ant(ci: CanvasItem, c: Vector2, s: float, d: Vector2, soldier: bool, hurt: float) -> void:
	var col := (Color("9b2d2d") if soldier else Color("3b2a2a")).lerp(Color.WHITE, hurt)
	var f := d if d != Vector2.ZERO else Vector2(0, 1)
	var side := f.orthogonal()
	var wob := sin(_t * 14.0 + c.x) * 0.12
	for i in 3:
		var at := c + f * s * (0.12 - i * 0.18)
		for k: float in [-1.0, 1.0]:
			var knee := at + side * s * 0.42 * k + f * s * (0.1 + wob * k * (1 if i % 2 == 0 else -1))
			ci.draw_line(at, knee, col, maxf(2.0, s * 0.07), true)
			ci.draw_line(knee, knee + side * s * 0.16 * k - f * s * 0.16, col, maxf(2.0, s * 0.06), true)
	Art.circle(ci, c - f * s * 0.42, s * (0.3 if soldier else 0.27), col)
	Art.circle(ci, c - f * s * 0.02, s * 0.17, col)
	var head := c + f * s * 0.36
	Art.circle(ci, head, s * (0.26 if soldier else 0.21), col)
	for k: float in [-1.0, 1.0]:
		var a0 := head + f * s * 0.14 + side * s * 0.08 * k
		ci.draw_line(a0, a0 + f * s * 0.26 + side * s * 0.2 * k, col, maxf(1.5, s * 0.05), true)
		Art.circle(ci, head + f * s * 0.06 + side * s * 0.1 * k, s * 0.055, Color.WHITE)
	if soldier:
		ci.draw_arc(head, s * 0.27, f.angle() + PI * 0.55, f.angle() + PI * 1.45, 10, Color("ffc53d"), s * 0.08, true)


func _basket(ci: CanvasItem, c: Vector2, s: float) -> void:
	var r := Rect2(c - Vector2(s * 0.4, s * 0.22), Vector2(s * 0.8, s * 0.56))
	ci.draw_arc(c + Vector2(0, -s * 0.18), s * 0.28, PI, TAU, 16, Color("8d5a2b"), s * 0.07, true)
	Ui.rrect(ci, Rect2(r.position + Vector2(0, s * 0.05), r.size), Color("8d5a2b"), s * 0.12)
	Ui.rrect(ci, r, Color("c98b4c"), s * 0.12)
	for i in 3:
		var y := r.position.y + r.size.y * (0.28 + i * 0.24)
		ci.draw_line(Vector2(r.position.x + 4, y), Vector2(r.end.x - 4, y), Color("a86b34"), 2.0)


func _jam(ci: CanvasItem, c: Vector2, s: float) -> void:
	Art.ellipse(ci, c + Vector2(0, s * 0.3), s * 0.38, s * 0.1, Color(0, 0, 0, 0.1))
	Ui.rrect(ci, Rect2(c - Vector2(s * 0.32, s * 0.24), Vector2(s * 0.64, s * 0.56)), Color("ad1457"), s * 0.16)
	Art.ellipse(ci, c + Vector2(0, -s * 0.22), s * 0.32, s * 0.1, Color("e91e63"))
	Art.ellipse(ci, c + Vector2(0, -s * 0.22), s * 0.22, s * 0.06, Color("f06292"))
	ci.draw_line(c + Vector2(-s * 0.2, -s * 0.06), c + Vector2(-s * 0.2, s * 0.18), Color(1, 1, 1, 0.6), s * 0.06, true)


func _cake(ci: CanvasItem, c: Vector2, s: float) -> void:
	var w := s * 1.7
	Art.ellipse(ci, c + Vector2(0, s * 0.3), w * 0.56, s * 0.16, Color("e4dfef"))
	var body := Rect2(c - Vector2(w * 0.45, s * 0.26), Vector2(w * 0.9, s * 0.52))
	Ui.rrect(ci, body, Color("f8c8a0"), s * 0.14)
	ci.draw_rect(Rect2(body.position + Vector2(0, body.size.y * 0.45), Vector2(body.size.x, s * 0.08)), Color("ff8fb0"))
	Art.ellipse(ci, c + Vector2(0, -s * 0.26), w * 0.45, s * 0.12, Color("fff4f8"))
	for i in sim.cake:
		var x := c.x + (i - (sim.cake - 1) * 0.5) * minf(s * 0.26, w * 0.8 / maxf(1.0, sim.cake))
		Art.circle(ci, Vector2(x, c.y - s * 0.3), s * 0.09, BITE)
	# bites taken out of the side
	for i in sim.cake_max - sim.cake:
		var p := body.position + Vector2(body.size.x * (0.15 + 0.7 * fmod(i * 0.37, 1.0)), body.size.y * 0.15)
		Art.circle(ci, p, s * 0.12, CLOTH_A if i % 2 == 0 else CLOTH_B)
