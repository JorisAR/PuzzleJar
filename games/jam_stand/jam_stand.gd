class_name JamStand
extends GameScreen
## Jam Stand: walk only. Pick fruit, feed machines, carry what they make to the counter,
## build more machines and hire helpers with what customers pay. Weather changes the day:
## rain regrows the bushes but slows everyone down, a heatwave makes customers impatient
## and thirsty. The rules live in StandSim; this draws them and turns a thumb into a walk.

const CELL := StandSim.CELL
const W := StandSim.W
const HUD_H := 100.0

const LOOKS: Array[Color] = [Color("f7a8c4"), Color("9fd0ff"), Color("ffd27a"), Color("a8e6b0"), Color("c9b2ff")]


class Bit:
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var c := Color.WHITE
	var s := 5.0
	var t := 0.0
	var life := 0.6
	var kind := 0                # 0 chip, 1 ring, 2 text, 3 flying item
	var text := ""
	var item := 0
	var to := Vector2.ZERO


class Painter:
	extends Control
	var paint := Callable()

	func _draw() -> void:
		paint.call(self)


var sim: StandSim
var running := false
var cam_y := 0.0
var bits: Array[Bit] = []
var _stick := Stick.new()
var _bot: StandSim.Bot           # harness only: drives the real scene
var _time := 0.0
var _k := 1.0
var _view_h := 800.0
var _facing := 1.0
var _bob := 0.0
var _hurt := 0.0
var _stack_kick := 0.0
var _catch: Control
var _world: Painter
var _hud: Painter
var _top: Painter
var _rain: PackedVector2Array


func _setup() -> void:
	tools = []
	rule = "Walk to pick, drop, serve. Stand on coins to build."
	_catch = Control.new()
	_catch.gui_input.connect(_input_at)
	play.add_child(_catch)
	_world = Painter.new()
	_world.paint = _draw_world
	_world.clip_contents = true
	_world.mouse_filter = MOUSE_FILTER_IGNORE
	play.add_child(_world)
	_hud = Painter.new()
	_hud.paint = _draw_hud
	_hud.mouse_filter = MOUSE_FILTER_IGNORE
	play.add_child(_hud)
	_top = Painter.new()
	_top.paint = func(ci: Control) -> void:
		if not over:
			_stick.draw(ci)
	_top.mouse_filter = MOUSE_FILTER_IGNORE
	play.add_child(_top)
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in 70:
		_rain.append(Vector2(r.randf() * W, r.randf() * 1400.0))


func _options() -> Array[Dictionary]:
	return [
		Rules.row("lifo", "Stack order", ["Any item", "Top only"], [false, true]),
	]


func _describe(d: int) -> String:
	var p := StandSim.params(d)
	var m: int = p.machines
	return "%d machine%s, %s shift" % [m, "" if m == 1 else "s", Puzzle.clock(p.shift)]


func _start() -> void:
	sim = null
	bits.clear()
	var lv: Dictionary = await StandSim.make(diff, rng(), self)
	if not is_inside_tree():
		return
	sim = StandSim.new(lv, rules().get("lifo", false))
	running = false
	_stick.release()
	cam_y = 1e9
	_rule.text = rule
	_rule.modulate.a = 1.0
	_layout_play()
	toast("Serve %d customers" % sim.target, 1.8)


func _on_restart() -> void:
	load_puzzle(seed_value, diff)


# --- layout & input ----------------------------------------------------------

func _layout_play() -> void:
	_catch.position = Vector2.ZERO
	_catch.size = play.size
	_k = play.size.x / W
	_view_h = play.size.y / _k - HUD_H
	_hud.scale = Vector2.ONE * _k
	_hud.position = Vector2.ZERO
	_hud.size = Vector2(W, HUD_H)
	_world.scale = Vector2.ONE * _k
	_world.position = Vector2(0, HUD_H * _k)
	_world.size = Vector2(W, _view_h)
	_top.position = Vector2.ZERO
	_top.size = play.size


func _input_at(e: InputEvent) -> void:
	if over or paused or sim == null:
		_stick.release()
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_stick.press(e.position)
			_go()
		else:
			_stick.release()
	elif e is InputEventMouseMotion:
		_stick.move(e.position)


func _go() -> void:
	if running or over or sim == null:
		return
	running = true
	Fx.fade(_rule, 0.0, 0.3)


func _steer() -> Vector2:
	if _bot != null:
		return _bot.dir(get_process_delta_time())
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if Input.is_physical_key_pressed(KEY_A): v.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): v.x += 1.0
	if Input.is_physical_key_pressed(KEY_W): v.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S): v.y += 1.0
	if v != Vector2.ZERO:
		_go()
	return (v + _stick.vec()).limit_length(1.0)


# --- loop --------------------------------------------------------------------

func _process(dt: float) -> void:
	super(dt)
	if paused or sim == null:
		return
	dt = minf(dt, 0.05)
	_time += dt
	_hurt = maxf(0.0, _hurt - dt * 2.0)
	_stack_kick = maxf(0.0, _stack_kick - dt * 5.0)
	for b in bits:
		b.t += dt
		if b.kind == 0:
			b.v *= 1.0 - 3.0 * dt
			b.p += b.v * dt
		elif b.kind == 2:
			b.p.y -= 60.0 * dt
	bits = bits.filter(func(b: Bit) -> bool: return b.t < b.life)
	if running and not over:
		var dir := _steer()
		if absf(dir.x) > 0.1:
			_facing = signf(dir.x)
		_bob += dir.length() * dt * 14.0
		sim.step(dt, dir)
		_events()
		match sim.state:
			1:
				win(1.0, "%d served with %s to spare" % [sim.served, Puzzle.clock(maxi(0, roundi(sim.shift - sim.t)))])
			2:
				lose("Too many walkouts", "%d customers gave up waiting. Served %d of %d." % [sim.strikes, sim.served, sim.target])
			3:
				lose("Closing time", "Served %d of %d. Helpers and a shorter walk help." % [sim.served, sim.target])
	var want := clampf(sim.pos.y - _view_h * 0.55, 0.0, maxf(0.0, sim.rows * CELL - _view_h))
	if sim.rows * CELL < _view_h:
		want = -(_view_h - sim.rows * CELL) * 0.5
	cam_y = want if cam_y > 1e8 else lerpf(cam_y, want, Fx.damp(6.0, dt))
	if Fx.lively((running and not over) or not bits.is_empty()):
		_world.queue_redraw()
		_hud.queue_redraw()
		_top.queue_redraw()


func _events() -> void:
	for e: Array in sim.events:
		var at: Vector2 = e[1]
		match e[0]:
			"pick":
				Sfx.play("tap", 1.1 + randf() * 0.2, -6.0)
				_fly(e[2], at, sim.pos + Vector2(0, -40))
				_stack_kick = 1.0
			"drop":
				Sfx.play("plop", 1.2, -6.0)
				_fly(e[2], sim.pos + Vector2(0, -40), at)
			"made":
				Sfx.play("clink", 1.0, -10.0)
				_ring(at, 40.0, Color.WHITE)
			"serve":
				Sfx.play("pop", 1.1, -4.0)
				var slot: int = e[2][0]
				_text(_slot_pos(slot) + Vector2(0, -120), "+%d" % StandSim.PRICE[StandSim.ITEMS[e[2][1]].tier], Color("e0a100"))
				Save.buzz(8)
			"happy":
				Sfx.note(mini(sim.served, 9), -6.0)
				_chips(_slot_pos(e[2]) + Vector2(0, -40), accent, 12)
				_text(_slot_pos(e[2]) + Vector2(0, -150), "Thanks!", accent.darkened(0.15))
			"walkout":
				Sfx.play("bad", 1.0, -2.0)
				_hurt = 1.0
				Save.buzz(30)
				_text(_slot_pos(e[2]) + Vector2(0, -120), "Hmph!", Pal.BAD)
			"bin":
				Sfx.play("whoosh", 1.3, -8.0)
			"build":
				Sfx.play("thud", 1.0, -2.0)
				Sfx.play("bell", 1.2, -6.0)
				_ring(at, 120.0, StandSim.MACHINES[e[2]].col)
				_chips(at, StandSim.MACHINES[e[2]].col, 18)
				Save.buzz(20)
			"hire":
				Sfx.play("bell", 1.5, -4.0)
				_ring(at, 60.0, accent)
				_text(at + Vector2(0, -50), "Helper!", accent.darkened(0.15))
			"weather":
				Sfx.play("whoosh", 0.7, -2.0)
				toast(["Sunny again", "Rain! Bushes grow back fast", "Heatwave! Everyone's thirsty"][e[2]], 1.8)


func _slot_pos(slot: int) -> Vector2:
	return Vector2(CELL * (3.55 + slot * 1.3), (sim.rows - 0.45) * CELL)


func _fly(item: int, from: Vector2, to: Vector2) -> void:
	var b := Bit.new()
	b.kind = 3
	b.item = item
	b.p = from
	b.to = to
	b.life = 0.22
	bits.append(b)


func _ring(p: Vector2, r: float, c: Color) -> void:
	var b := Bit.new()
	b.kind = 1
	b.p = p
	b.s = r
	b.c = c
	b.life = 0.45
	bits.append(b)


func _text(p: Vector2, text: String, c: Color) -> void:
	var b := Bit.new()
	b.kind = 2
	b.p = p
	b.text = text
	b.c = c
	b.life = 1.0
	bits.append(b)


func _chips(p: Vector2, c: Color, count: int) -> void:
	for i in (count if not Save.calm else floori(count * 0.4)):
		var b := Bit.new()
		b.p = p
		b.v = Vector2.from_angle(randf() * TAU) * randf_range(100, 340)
		b.c = c.lightened(randf() * 0.35)
		b.s = randf_range(3, 8)
		b.life = randf_range(0.25, 0.5)
		bits.append(b)


# --- drawing: items ------------------------------------------------------------

## One item icon, about 2r across.
static func item(ci: CanvasItem, p: Vector2, r: float, id: int, t := 0.0) -> void:
	match id:
		0: MarchArt.fruit(ci, p, r * 0.85, 0, 0.0, t)
		1: MarchArt.fruit(ci, p, r * 0.8, 2, 0.0, t)
		2: MarchArt.fruit(ci, p, r * 0.85, 4, 0.0, t)
		4: MarchArt.fruit(ci, p, r * 0.85, 1, 0.0, t)
		3: # sugar cube
			Ui.rrect(ci, Rect2(p - Vector2(r * 0.75, r * 0.6), Vector2(r * 1.5, r * 1.4)), Color("d9d4e8"), r * 0.25)
			Ui.rrect(ci, Rect2(p - Vector2(r * 0.75, r * 0.8), Vector2(r * 1.5, r * 1.4)), Color.WHITE, r * 0.25)
			for o: Vector2 in [Vector2(-0.3, -0.4), Vector2(0.25, -0.1), Vector2(-0.1, 0.25)]:
				Art.circle(ci, p + o * r, r * 0.08, Color("cfc9e3"))
		5: # grape juice bottle
			Ui.rrect(ci, Rect2(p + Vector2(-r * 0.2, -r * 1.0), Vector2(r * 0.4, r * 0.5)), Color("8a5cd6"), r * 0.1)
			Ui.rrect(ci, Rect2(p + Vector2(-r * 0.55, -r * 0.55), Vector2(r * 1.1, r * 1.5)), Color("a66bff"), r * 0.35)
			Ui.rrect(ci, Rect2(p + Vector2(-r * 0.4, -r * 0.1), Vector2(r * 0.8, r * 0.5)), Color.WHITE, r * 0.12)
			Art.circle(ci, p + Vector2(0, r * 0.15), r * 0.14, Color("a66bff"))
		6: # lemonade glass
			ci.draw_line(p + Vector2(r * 0.15, -r * 0.6), p + Vector2(r * 0.5, -r * 1.1), Color("ff6b6b"), r * 0.14, true)
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.62, -r * 0.6), p + Vector2(r * 0.62, -r * 0.6), p + Vector2(r * 0.45, r * 0.85), p + Vector2(-r * 0.45, r * 0.85)]), Color("ffe08a"))
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.55, -r * 0.3), p + Vector2(r * 0.55, -r * 0.3), p + Vector2(r * 0.42, r * 0.78), p + Vector2(-r * 0.42, r * 0.78)]), Color("ffc53d"))
			Art.circle(ci, p + Vector2(-r * 0.55, -r * 0.55), r * 0.26, Color("fff176"))
		7: # jam jar
			Ui.rrect(ci, Rect2(p + Vector2(-r * 0.7, -r * 0.55), Vector2(r * 1.4, r * 1.4)), Color("e04f5f"), r * 0.35)
			Ui.rrect(ci, Rect2(p + Vector2(-r * 0.75, -r * 0.95), Vector2(r * 1.5, r * 0.45)), Color("ffffff"), r * 0.14)
			for i in 3:
				Art.circle(ci, p + Vector2(-r * 0.45 + i * r * 0.45, -r * 0.72), r * 0.09, Color("ff6b6b"))
			Ui.rrect(ci, Rect2(p + Vector2(-r * 0.45, -r * 0.15), Vector2(r * 0.9, r * 0.55)), Color("fff0ec"), r * 0.1)
		8: # blueberry tart
			Art.ellipse(ci, p + Vector2(0, r * 0.2), r * 0.95, r * 0.6, Color("c98a4b"))
			Art.ellipse(ci, p, r * 0.95, r * 0.6, Color("e8b070"))
			Art.ellipse(ci, p, r * 0.72, r * 0.42, Color("4d7bff"))
			for o: Vector2 in [Vector2(-0.3, -0.05), Vector2(0.15, -0.15), Vector2(0.3, 0.12), Vector2(-0.05, 0.15)]:
				Art.circle(ci, p + o * r, r * 0.12, Color("8fb2ff"))
		9: # sorbet cup
			Art.circle(ci, p + Vector2(-r * 0.28, -r * 0.35), r * 0.4, Color("ffe08a"))
			Art.circle(ci, p + Vector2(r * 0.28, -r * 0.35), r * 0.4, Color("c9a6ff"))
			Art.circle(ci, p + Vector2(0, -r * 0.65), r * 0.36, Color("fff6c9"))
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.75, -r * 0.15), p + Vector2(r * 0.75, -r * 0.15), p + Vector2(r * 0.5, r * 0.9), p + Vector2(-r * 0.5, r * 0.9)]), Color("4dc3ff"))
			ci.draw_line(p + Vector2(-r * 0.62, r * 0.3), p + Vector2(r * 0.62, r * 0.3), Color(1, 1, 1, 0.6), r * 0.12, true)


## A bush, tree, vine or cane patch, showing how many it has left.
static func source(ci: CanvasItem, c: Vector2, it: int, stock: int, grow: float, t := 0.0) -> void:
	var r := CELL * 0.42
	Art.ellipse(ci, c + Vector2(0, r * 0.75), r * 0.95, r * 0.3, Color(0, 0.2, 0, 0.12))
	var spots: Array[Vector2] = [Vector2(-0.38, -0.1), Vector2(0.38, -0.05), Vector2(0, 0.3)]
	match it:
		1: # lemon tree
			ci.draw_rect(Rect2(c + Vector2(-r * 0.12, 0), Vector2(r * 0.24, r * 0.7)), Color("9a6a43"))
			Art.circle(ci, c + Vector2(0, -r * 0.25), r * 0.85, Color("3fae5a"))
			Art.circle(ci, c + Vector2(-r * 0.25, -r * 0.45), r * 0.45, Color("58c372"))
			spots = [Vector2(-0.4, -0.2), Vector2(0.38, -0.35), Vector2(0.05, 0.1)]
		2: # grape vine on a post
			ci.draw_line(c + Vector2(-r * 0.8, -r * 0.6), c + Vector2(r * 0.8, -r * 0.6), Color("9a6a43"), 5.0, true)
			ci.draw_line(c + Vector2(-r * 0.7, -r * 0.6), c + Vector2(-r * 0.7, r * 0.7), Color("9a6a43"), 5.0, true)
			ci.draw_line(c + Vector2(r * 0.7, -r * 0.6), c + Vector2(r * 0.7, r * 0.7), Color("9a6a43"), 5.0, true)
			for o: Vector2 in [Vector2(-0.4, -0.6), Vector2(0.1, -0.7), Vector2(0.5, -0.55)]:
				Art.circle(ci, c + o * r, r * 0.3, Color("4bb365"))
			spots = [Vector2(-0.4, -0.05), Vector2(0.4, -0.05), Vector2(0, 0.25)]
		3: # sugar cane
			for i in 5:
				var x := (i - 2) * r * 0.32
				ci.draw_line(c + Vector2(x, r * 0.7), c + Vector2(x + sin(t * 1.5 + i) * 3.0, -r * 0.9), Color("b9d77a"), 6.0, true)
				for k in 3:
					ci.draw_line(c + Vector2(x - 3, r * (0.4 - k * 0.45)), c + Vector2(x + 3, r * (0.4 - k * 0.45)), Color("8fb556"), 2.0)
			spots = [Vector2(-0.45, 0.35), Vector2(0.45, 0.35), Vector2(0, 0.5)]
		_: # berry bush
			for o: Vector2 in [Vector2(-0.4, 0.1), Vector2(0.4, 0.1), Vector2(0, -0.25), Vector2(0, 0.25)]:
				Art.circle(ci, c + o * r, r * 0.55, Color("3fae5a"))
			Art.circle(ci, c + Vector2(-r * 0.15, -r * 0.3), r * 0.3, Color("58c372"))
	for i in mini(stock, spots.size()):
		item(ci, c + spots[i] * r, r * 0.34, it, t)
	if stock < StandSim.SRC_CAP:
		ci.draw_arc(c + Vector2(r * 0.85, -r * 0.85), 7.0, -PI * 0.5, -PI * 0.5 + TAU * grow / StandSim.REGROW, 16, Color(1, 1, 1, 0.9), 3.0, true)


# --- drawing: world ------------------------------------------------------------

func _draw_world(ci: Control) -> void:
	if sim == null:
		return
	var o := Vector2(0, -cam_y)
	var rows := sim.rows
	var y0 := maxi(0, floori(cam_y / CELL))
	var y1 := mini(rows, ceili((cam_y + _view_h) / CELL) + 1)
	# ground
	ci.draw_rect(Rect2(0, 0, W, _view_h), Color("a9dc8f"))
	for y in range(y0, y1):
		for x in StandSim.COLS:
			if (x + y) % 2 == 0:
				ci.draw_rect(Rect2(o + Vector2(x, y) * CELL, Vector2(CELL, CELL)), Color("b3e199"))
	# the shop front: path, counter, street
	ci.draw_rect(Rect2(o + Vector2(0, (rows - 3) * CELL), Vector2(W, CELL)), Color("f0dcb8"))
	ci.draw_rect(Rect2(o + Vector2(0, (rows - 2) * CELL), Vector2(W, CELL * 2)), Color("e9e4f2"))
	for c in sim.serve_cells:
		Ui.rrect(ci, Rect2(o + Vector2(c) * CELL + Vector2(3, 6), Vector2(CELL - 6, CELL - 12)), Color("fff3dc"), 10)
	var ctr := Rect2(o + Vector2(3, rows - 2) * CELL + Vector2(0, 8), Vector2(5 * CELL, CELL - 8))
	Ui.rrect(ci, ctr, Color("b97a4a"), 14)
	Ui.rrect(ci, Rect2(ctr.position, Vector2(ctr.size.x, 18)), Color("d99a66"), 10)
	for i in 6:
		var x := ctr.position.x + i * ctr.size.x / 5.0
		ci.draw_line(Vector2(x, ctr.position.y + 22), Vector2(x, ctr.end.y - 4), Color("a56a3e"), 2.0)
	# awning
	for i in 10:
		Ui.rrect(ci, Rect2(o + Vector2(3 * CELL + i * CELL * 0.5, (rows - 2) * CELL - 4), Vector2(CELL * 0.5, 14)), Color("ff7b8f") if i % 2 == 0 else Color.WHITE, 6)
	_draw_bin(ci, o + StandSim.cell_pos(sim.bin))
	# ponds and hedges
	for rk: Dictionary in sim.lv.rocks:
		for c: Vector2i in rk.cells:
			var p := o + StandSim.cell_pos(c)
			if rk.pond:
				Ui.rrect(ci, Rect2(p - Vector2.ONE * CELL * 0.5, Vector2.ONE * CELL).grow(-2), Color("7cc4f0"), 22)
				Art.ellipse(ci, p + Vector2(-8, -6), 10, 4, Color(1, 1, 1, 0.5))
			else:
				for q: Vector2 in [Vector2(-14, 8), Vector2(14, 8), Vector2(0, -8)]:
					Art.circle(ci, p + q, 20, Color("2f8f4a"))
				Art.circle(ci, p + Vector2(-6, -12), 9, Color("46a862"))
	# machines and blueprints
	for i in sim.machs.size():
		var m := sim.machs[i]
		if not m.gone:
			_draw_machine(ci, o, m)
	for s in sim.srcs:
		source(ci, o + StandSim.cell_pos(s.cell), s.item, s.stock, s.grow, _time)
	_draw_customers(ci, o)
	for h in sim.helpers:
		_draw_helper(ci, o + h.pos, h)
	_draw_player(ci, o + sim.pos)
	for b in bits:
		var k := clampf(b.t / b.life, 0.0, 1.0)
		match b.kind:
			0:
				Art.circle(ci, o + b.p, b.s * (1.0 - k), b.c)
			1:
				var e := 1.0 - pow(1.0 - k, 3.0)
				ci.draw_arc(o + b.p, maxf(1.0, b.s * e), 0, TAU, 40, Color(b.c, (1.0 - k) * 0.9), maxf(1.0, 10.0 * (1.0 - k)), true)
			2:
				var fs := int(30 * minf(1.0, 0.5 + b.t * 6.0))
				Ui.text_centered(ci, Ui.BOLD, b.text, o + b.p + Vector2(0, 2), fs, Color(Color.WHITE, (1.0 - k * k) * 0.9))
				Ui.text_centered(ci, Ui.BOLD, b.text, o + b.p, fs, Color(b.c, 1.0 - k * k))
			3:
				var p := b.p.lerp(b.to, k) - Vector2(0, sin(k * PI) * 40.0)
				item(ci, o + p, 12.0, b.item, _time)
	_draw_weather(ci)
	_draw_arrows(ci, o)


func _draw_bin(ci: Control, p: Vector2) -> void:
	Ui.rrect(ci, Rect2(p + Vector2(-18, -16), Vector2(36, 38)), Color("8b88a8"), 8)
	Ui.rrect(ci, Rect2(p + Vector2(-22, -22), Vector2(44, 10)), Color("a9a6c4"), 5)
	for i in 3:
		ci.draw_line(p + Vector2(-8 + i * 8, -6), p + Vector2(-8 + i * 8, 16), Color("75728f"), 2.0)


func _draw_machine(ci: Control, o: Vector2, m: StandSim.Mach) -> void:
	var def: Dictionary = StandSim.MACHINES[m.kind]
	var col: Color = def.col
	var base := o + Vector2(m.cell) * CELL
	if not m.built:
		# a blueprint: dashed outline, the machine faded, and a coin spot to stand on
		var area := Rect2(base + Vector2(4, 4), Vector2(CELL * 3 - 8, CELL * 2 - 8))
		Ui.rrect(ci, area, Color(col, 0.13), 18)
		var pts := [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]
		for e in 4:
			var a: Vector2 = pts[e]
			var b: Vector2 = pts[(e + 1) % 4]
			var n := int(a.distance_to(b) / 16.0)
			for j in range(0, n, 2):
				ci.draw_line(a.lerp(b, j / float(n)), a.lerp(b, (j + 1) / float(n)), Color(col.darkened(0.2), 0.7), 3.0, true)
		item(ci, base + Vector2(CELL, CELL * 0.5), 18.0, def.out, _time)
		ci.draw_string(Ui.BOLD, base + Vector2(CELL * 1.45, CELL * 0.62), def.name, HORIZONTAL_ALIGNMENT_LEFT, CELL * 1.5, 16, Color(col.darkened(0.45), 0.85))
		var cp := o + StandSim.cell_pos(sim.plot_pad(m))
		var cost := sim.build_cost()
		var k := clampf(m.paid / cost, 0.0, 1.0)
		Art.circle(ci, cp + Vector2(0, 3), 22, Color("c99a1e"))
		Art.circle(ci, cp, 22, Color("ffd34d"))
		if k > 0.0:
			ci.draw_arc(cp, 27, -PI * 0.5, -PI * 0.5 + TAU * k, 32, Color("e0a100"), 5.0, true)
		Ui.text_centered(ci, Ui.BOLD, str(ceili(cost - m.paid)), cp, 20, Color("7a5600"))
		return
	# body
	var body := Rect2(base + Vector2(4, 2), Vector2(CELL * 2 - 8, CELL - 4)).grow(m.pulse * 3.0)
	Ui.rrect(ci, Rect2(body.position + Vector2(0, 6), body.size), col.darkened(0.35), 16)
	Ui.rrect(ci, body, col, 16)
	Ui.rrect(ci, Rect2(body.position + Vector2(6, 6), Vector2(body.size.x - 12, 16)), col.lightened(0.35), 8)
	var mid := body.get_center() + Vector2(0, 6)
	match m.kind:
		0: # juicer: a spinning press
			var a := _time * 8.0 if m.busy > 0.0 else 0.0
			for j in 4:
				ci.draw_line(mid, mid + Vector2.from_angle(a + j * PI * 0.5) * 16.0, Color.WHITE, 4.0, true)
		1: # stand: stripes
			for j in 4:
				ci.draw_rect(Rect2(body.position.x + 10 + j * 26, body.position.y + 26, 13, 28), Color(1, 1, 1, 0.5))
		2: # pot: bubbles
			Art.ellipse(ci, mid, 30, 12, col.darkened(0.25))
			if m.busy > 0.0:
				for j in 3:
					Art.circle(ci, mid + Vector2(-14 + j * 14, -fposmod(_time * 30.0 + j * 9.0, 18.0)), 4.0, Color(1, 1, 1, 0.7))
		3: # oven: window
			Ui.rrect(ci, Rect2(mid - Vector2(26, 12), Vector2(52, 24)), Color("ffd27a") if m.busy > 0.0 else Color("6b4a33"), 6)
		4: # freezer: frost
			for j in 3:
				Art._ngon(ci, mid + Vector2(-22 + j * 22, 0), 7.0, 6, _time if m.busy > 0.0 else 0.0, Color(1, 1, 1, 0.75))
	if m.busy > 0.0:
		var k := 1.0 - m.busy / float(def.secs)
		var rc := base + Vector2(CELL * 2 - 14, 12)
		Art.circle(ci, rc, 13, Color.WHITE)
		ci.draw_arc(rc, 9, -PI * 0.5, -PI * 0.5 + TAU * k, 20, col.darkened(0.3), 5.0, true)
	# input pad: what it needs, and how much it has
	var ip := o + StandSim.cell_pos(sim.in_pad(m))
	Ui.rrect(ci, Rect2(ip - Vector2(28, 26), Vector2(56, 52)), Color(1, 1, 1, 0.75), 12)
	var ins: Array = def.in
	for j in ins.size():
		var it: int = ins[j]
		var p := ip + Vector2((j - (ins.size() - 1) * 0.5) * 26.0, -4)
		item(ci, p, 10.0, it, _time)
		for q in StandSim.IN_CAP:
			Art.circle(ci, p + Vector2(-4 + q * 8, 16), 3.2, col.darkened(0.2) if m.inbuf[it] > q else Color(0, 0, 0, 0.15))
	ci.draw_line(ip + Vector2(0, -32), ip + Vector2(0, -24), Color(Pal.INK, 0.4), 3.0)
	# output tray
	var op := o + StandSim.cell_pos(sim.out_pad(m))
	Ui.rrect(ci, Rect2(op - Vector2(28, 26), Vector2(56, 52)), Color("fff3dc"), 12)
	if m.tray == 0:
		item(ci, op, 11.0, def.out, _time)
		ci.draw_rect(Rect2(op - Vector2(28, 26), Vector2(56, 52)), Color(1, 1, 1, 0.55))
	for j in m.tray:
		item(ci, op + Vector2((j - (m.tray - 1) * 0.5) * 16.0, -j * 3.0), 12.0, def.out, _time)
	# helper bell (or nothing once hired)
	if m.helper < 0:
		var hp := o + StandSim.cell_pos(sim.help_pad(m))
		var cost := sim.help_cost()
		Art.circle(ci, hp + Vector2(0, 3), 20, Color(Pal.INK, 0.15))
		Art.circle(ci, hp, 20, Color.WHITE)
		ci.draw_colored_polygon(PackedVector2Array([hp + Vector2(-9, 4), hp + Vector2(9, 4), hp + Vector2(6, -9), hp + Vector2(-6, -9)]), accent)
		Art.circle(ci, hp + Vector2(0, -10), 4, accent)
		var k2 := clampf(m.help_paid / cost, 0.0, 1.0)
		if k2 > 0.0:
			ci.draw_arc(hp, 25, -PI * 0.5, -PI * 0.5 + TAU * k2, 32, accent, 5.0, true)
		Ui.text_centered(ci, Ui.BOLD, str(ceili(cost - m.help_paid)), hp + Vector2(0, 30), 16, accent.darkened(0.3))


func _draw_customers(ci: Control, o: Vector2) -> void:
	for c in sim.queue:
		var p := o + _slot_pos(c.slot)
		var col := LOOKS[c.look % LOOKS.size()]
		var bob := absf(sin(_time * 3.0 + c.slot)) * 2.0
		Art.ellipse(ci, p + Vector2(0, 18), 22, 6, Color(0, 0, 0, 0.1))
		Art.circle(ci, p + Vector2(-12, -18 - bob), 8, col.darkened(0.1))
		Art.circle(ci, p + Vector2(12, -18 - bob), 8, col.darkened(0.1))
		Art.ellipse(ci, p + Vector2(0, -bob), 22, 20, col)
		var cross := c.patience / c.full < 0.3
		for sx: float in [-1.0, 1.0]:
			Art.circle(ci, p + Vector2(sx * 8, -4 - bob), 3, Pal.INK)
			if cross:
				ci.draw_line(p + Vector2(sx * 12, -12 - bob), p + Vector2(sx * 4, -9 - bob), Pal.INK, 2.0, true)
		ci.draw_arc(p + Vector2(0, 8 - bob), 5, PI + 0.4 if cross else 0.4, TAU - 0.4 if cross else PI - 0.4, 8, Pal.INK, 2.0, true)
		# order bubble on the counter
		var bp := p + Vector2(0, -70)
		var n := c.want.size()
		var bw := 30.0 + n * 26.0
		Ui.rrect(ci, Rect2(bp - Vector2(bw * 0.5, 22), Vector2(bw, 44)), Color.WHITE, 20)
		for j in n:
			item(ci, bp + Vector2((j - (n - 1) * 0.5) * 26.0, 0), 11.0, c.want[j], _time)
		var k := clampf(c.patience / c.full, 0.0, 1.0)
		var pc := Pal.GOOD.lerp(Color("ffb020"), clampf((0.6 - k) * 3.0, 0.0, 1.0)).lerp(Pal.BAD, clampf((0.3 - k) * 4.0, 0.0, 1.0))
		Ui.rrect(ci, Rect2(bp + Vector2(-bw * 0.5 + 10, 16), Vector2((bw - 20) * k, 5)), pc, 3)


func _draw_helper(ci: Control, p: Vector2, h: StandSim.Helper) -> void:
	var bob := absf(sin(_time * 10.0 + p.x)) * 3.0 if not h.path.is_empty() else 0.0
	Art.ellipse(ci, p + Vector2(0, 14), 14, 5, Color(0, 0, 0, 0.12))
	Art.circle(ci, p - Vector2(0, bob), 14, Color("ffcf9e"))
	Ui.rrect(ci, Rect2(p + Vector2(-10, -2 - bob), Vector2(20, 12)), accent, 5)
	Art.circle(ci, p + Vector2(-5, -5 - bob), 2.2, Pal.INK)
	Art.circle(ci, p + Vector2(5, -5 - bob), 2.2, Pal.INK)
	Ui.rrect(ci, Rect2(p + Vector2(-12, -20 - bob), Vector2(24, 7)), Color.WHITE, 3)
	for j in h.carry.size():
		item(ci, p + Vector2(0, -32 - j * 14 - bob), 9.0, h.carry[j], _time)


func _draw_player(ci: Control, p: Vector2) -> void:
	var moving := _stick.on or _bot != null
	var bob := absf(sin(_bob)) * 4.0
	Art.ellipse(ci, p + Vector2(0, 18), 20, 7, Color(0, 0, 0, 0.14))
	var col := accent.lerp(Pal.BAD, snappedf(_hurt, 0.1) * 0.4)
	Art.ellipse(ci, p + Vector2(0, 2 - bob), 20, 18, col.darkened(0.15))
	Art.circle(ci, p + Vector2(0, -bob), 18, col)
	Art.circle(ci, p + Vector2(-6 + _facing * 4, -6 - bob), 4, Color.WHITE)
	Art.circle(ci, p + Vector2(6 + _facing * 4, -6 - bob), 4, Color.WHITE)
	Art.circle(ci, p + Vector2(-6 + _facing * 5, -5 - bob), 2.2, Pal.INK)
	Art.circle(ci, p + Vector2(6 + _facing * 5, -5 - bob), 2.2, Pal.INK)
	Art.circle(ci, p + Vector2(-8, -16 - bob), 6, Color(1, 1, 1, 0.35))
	# the stack on your back; the top one is the next to go in "Top only"
	var n := sim.stack.size()
	var sway := sin(_time * 4.0) * 1.5 + (sin(_bob * 0.5) * 2.0 if moving else 0.0)
	for j in n:
		var q := p + Vector2(sway * j * 0.4, -34 - j * 15 - bob - _stack_kick * 3.0)
		if j == n - 1 and sim.lifo:
			Art.circle(ci, q, 15, Color(1, 1, 1, 0.9))
		item(ci, q, 11.0, sim.stack[j], _time)
	if n >= sim.cap:
		var q2 := p + Vector2(0, -34 - n * 15 - bob)
		Ui.rrect(ci, Rect2(q2 - Vector2(24, 12), Vector2(48, 24)), Color(Pal.INK, 0.8), 12)
		Ui.text_centered(ci, Ui.BOLD, "Full", q2, 15, Color.WHITE)


func _draw_weather(ci: Control) -> void:
	match sim.weather:
		StandSim.RAIN:
			ci.draw_rect(Rect2(0, 0, W, _view_h), Color(0.3, 0.4, 0.6, 0.12))
			for d in _rain:
				var y := fposmod(d.y + _time * 900.0, _view_h + 40.0) - 20.0
				var x := fposmod(d.x - _time * 120.0, W)
				ci.draw_line(Vector2(x, y), Vector2(x - 5, y + 18), Color(1, 1, 1, 0.45), 2.0, true)
		StandSim.HEAT:
			ci.draw_rect(Rect2(0, 0, W, _view_h), Color(1.0, 0.6, 0.2, 0.08 + 0.03 * sin(_time * 3.0)))


## Off-screen things that want you: finished goods somebody ordered, and the counter.
func _draw_arrows(ci: Control, o: Vector2) -> void:
	var marks: Array = []
	for m in sim.machs:
		if m.built and m.tray > 0 and sim.wants(StandSim.MACHINES[m.kind].out):
			marks.append([StandSim.cell_pos(sim.out_pad(m)), StandSim.MACHINES[m.kind].out])
	var serve := false
	for it in sim.stack:
		if sim.wants(it):
			serve = true
	if serve:
		marks.append([StandSim.cell_pos(sim.serve_cells[2]), -1])
	for mk: Array in marks:
		var p: Vector2 = o + mk[0]
		var up := p.y < 10.0
		if not up and p.y < _view_h - 10.0:
			continue
		var y := 34.0 if up else _view_h - 34.0
		var a := Vector2(clampf(p.x, 40.0, W - 40.0), y)
		var pulse := 1.0 + sin(_time * 6.0) * 0.08
		Art.circle(ci, a, 26.0 * pulse, Color.WHITE)
		var tip := a + Vector2(0, -34 if up else 34) * pulse
		ci.draw_colored_polygon(PackedVector2Array([tip, a + Vector2(-12, -20 if up else 20), a + Vector2(12, -20 if up else 20)]), Color.WHITE)
		if mk[1] >= 0:
			item(ci, a, 13.0, mk[1], _time)
		else:
			Ui.text_centered(ci, Ui.BOLD, "!", a, 26, accent)


# --- drawing: HUD ----------------------------------------------------------------

func _draw_hud(ci: Control) -> void:
	if sim == null:
		return
	Ui.rrect(ci, Rect2(0, 6, W, HUD_H - 18), Color.WHITE, 34)
	var y := 6 + (HUD_H - 18) * 0.5
	# served of target
	Art.circle(ci, Vector2(40, y), 20, LOOKS[0])
	Art.circle(ci, Vector2(34, y - 3), 2.5, Pal.INK)
	Art.circle(ci, Vector2(46, y - 3), 2.5, Pal.INK)
	ci.draw_string(Ui.BOLD, Vector2(68, y + 11), "%d/%d" % [sim.served, sim.target], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Pal.INK)
	# walkouts left
	var lx := 176.0
	for i in sim.lives:
		Art.heart(ci, Vector2(lx + i * 26, y), 10.0, Color("ff5d73") if i < sim.lives - sim.strikes else Color("ead9e0"))
	# coins
	var cx := 186.0 + sim.lives * 26.0 + 18.0
	Art.circle(ci, Vector2(cx, y + 2), 15, Color("c99a1e"))
	Art.circle(ci, Vector2(cx, y), 15, Color("ffd34d"))
	ci.draw_string(Ui.BOLD, Vector2(cx + 22, y + 10), str(floori(sim.coins)), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("8a6400"))
	# weather and forecast
	var wx := W - 210.0
	_weather_icon(ci, Vector2(wx, y), sim.weather, 18.0)
	var f := sim.forecast()
	if not f.is_empty():
		ci.draw_string(Ui.REG, Vector2(wx + 26, y + 8), "→", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Pal.MUTED)
		_weather_icon(ci, Vector2(wx + 64, y), f[0], 14.0 + sin(_time * 8.0) * 1.5)
	# clock
	var left := maxf(0.0, sim.shift - sim.t)
	var c := Vector2(W - 52, y)
	var low := left < 20.0 and running
	ci.draw_arc(c, 26, 0, TAU, 40, Color("efe9f6"), 7.0, true)
	ci.draw_arc(c, 26, -PI * 0.5, -PI * 0.5 + TAU * left / sim.shift, 40, Pal.BAD if low else accent, 7.0, true)
	Ui.text_centered(ci, Ui.BOLD, str(ceili(left)), c, 20, Pal.BAD if low else Pal.INK)


static func _weather_icon(ci: CanvasItem, p: Vector2, kind: int, r: float) -> void:
	match kind:
		StandSim.SUN:
			for i in 8:
				var a := i * TAU / 8.0
				ci.draw_line(p + Vector2.from_angle(a) * r * 0.85, p + Vector2.from_angle(a) * r * 1.2, Color("ffb020"), 3.0, true)
			Art.circle(ci, p, r * 0.65, Color("ffc53d"))
		StandSim.RAIN:
			Art.circle(ci, p + Vector2(-r * 0.4, -r * 0.1), r * 0.5, Color("9fb6d6"))
			Art.circle(ci, p + Vector2(r * 0.3, -r * 0.25), r * 0.62, Color("b4c8e4"))
			for i in 3:
				ci.draw_line(p + Vector2(-r * 0.5 + i * r * 0.5, r * 0.45), p + Vector2(-r * 0.62 + i * r * 0.5, r * 0.9), Color("4d9bff"), 2.5, true)
		_:
			Ui.rrect(ci, Rect2(p + Vector2(-r * 0.2, -r), Vector2(r * 0.4, r * 1.5)), Color("ffe1d6"), r * 0.2)
			Art.circle(ci, p + Vector2(0, r * 0.6), r * 0.42, Color("ff5d4d"))
			ci.draw_line(p + Vector2(0, r * 0.4), p + Vector2(0, -r * 0.6), Color("ff5d4d"), r * 0.18, true)
