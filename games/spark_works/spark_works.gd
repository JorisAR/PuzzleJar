extends GameScreen
@warning_ignore_start("integer_division")
## Spark Works: turn tiles to wire up a relay machine. Rules and generator are in SparkBoard.
## Every change re-runs the machine from rest; changes play out one relay click at a time.

const STEP := 0.32              # seconds per relay click
const LIVE := Color("8ff4ff")
const COPPER := Color("a8714a")

var b: SparkBoard
var turns := PackedInt32Array()
var start_turns := PackedInt32Array()
var tiles: Array[Part] = []
var board: Control
var _undo: Array[int] = []
var _locked := {}
var _res := {}
var _told_buzz := false


class Part:
	extends Control
	var kind := 0
	var mask := 0
	var col := -1
	var nc := false
	var locked := false
	var turn := 0              # quarter turns applied (ports below are in the tile's own frame)
	var live := 0              # live ends, own frame
	var sparks := 0            # live ends that meet nothing, own frame
	var buzz := false
	var glow := 0.0:
		set(v):
			glow = v
			queue_redraw()
	var shut := 0.0:           # switch lever: 0 open, 1 closed
		set(v):
			shut = v
			queue_redraw()
	var rot := 0.0:
		set(v):
			rot = v
			queue_redraw()
	var t := randf() * 9.0

	func _process(dt: float) -> void:
		var busy := sparks != 0 or buzz or (glow > 0.02 and (kind == SparkBoard.BULB or kind == SparkBoard.COIL))
		if not busy:
			set_process(false)
			return
		t += dt
		if Fx.lively():
			queue_redraw()

	func _arm(i: int, u: float) -> Vector2:
		return Vector2.UP.rotated(i * TAU / 4.0) * (u * 0.5 - 3.0)

	func _draw() -> void:
		var u := size.x
		var c := size * 0.5
		var fixed := kind != SparkBoard.WIRE and kind != SparkBoard.GATE
		var plate := Rect2(Vector2.ONE * 3.0, size - Vector2.ONE * 6.0)
		if fixed:
			Ui.rrect(self, plate, Color("0c2127"), u * 0.12)
			for k in 4:
				var p := Vector2(0.17 if k % 2 == 0 else 0.83, 0.17 if k < 2 else 0.83) * u
				Art.circle(self, p, u * 0.025, Color("2d4d55"))
		else:
			Ui.rrect(self, plate, Color("17353e").lerp(Color("1f4a55"), snappedf(glow, 0.1) * 0.7), u * 0.2)
		var jig := Vector2(sin(t * 61.0), cos(t * 47.0)) * u * 0.012 if buzz else Vector2.ZERO
		draw_set_transform(c + jig, rot)
		# halo under live wires
		if glow > 0.02 and live:
			for i in 4:
				if live & (1 << i):
					draw_line(Vector2.ZERO if kind != SparkBoard.GATE else _arm(i, u) * 0.4, _arm(i, u), Color(LIVE, 0.12 * glow), u * 0.22, true)
		match kind:
			SparkBoard.WIRE:
				for i in 4:
					if mask & (1 << i):
						draw_line(Vector2.ZERO, _arm(i, u), _wire(i), u * 0.12, true)
				Art.circle(self, Vector2.ZERO, u * 0.06, _wire(_first(live)) if live else COPPER)
			SparkBoard.GATE:
				_draw_gate(u)
			SparkBoard.BATT:
				for i in 4:
					if mask & (1 << i):
						draw_line(Vector2.ZERO, _arm(i, u), _wire(i), u * 0.12, true)
				Ui.rrect(self, Rect2(-u * 0.25, -u * 0.17, u * 0.5, u * 0.34), Color("ffc53d"), u * 0.08)
				Ui.rrect(self, Rect2(-u * 0.25, -u * 0.17, u * 0.2, u * 0.34), Color("f0506a"), u * 0.08)
				draw_rect(Rect2(u * 0.25, -u * 0.07, u * 0.05, u * 0.14), Color("ffc53d"))
				draw_line(Vector2(-u * 0.21, 0), Vector2(-u * 0.11, 0), Color.WHITE, u * 0.035)
				draw_line(Vector2(-u * 0.16, -u * 0.05), Vector2(-u * 0.16, u * 0.05), Color.WHITE, u * 0.035)
				draw_line(Vector2(u * 0.06, 0), Vector2(u * 0.16, 0), Color("6b4a10"), u * 0.035)
			SparkBoard.BULB:
				var i := _first(mask)
				draw_line(Vector2.ZERO, _arm(i, u), _wire(i), u * 0.12, true)
				var base := _arm(i, u) * 0.42
				draw_line(base * 0.4, base, Color("8b8fa0"), u * 0.2)
				var warm := Color("ffd25e")
				if glow > 0.02:
					var pulse := 1.0 + sin(t * 3.0) * 0.04
					for k in 3:
						Art.circle(self, Vector2.ZERO, u * (0.3 + k * 0.08) * pulse, Color(warm, 0.08 * glow))
				Art.circle(self, Vector2.ZERO, u * 0.22, Color("24434b").lerp(Color("fff1b8"), glow))
				Art.circle(self, Vector2.ZERO, u * 0.13, Color("3a5f68").lerp(warm, glow))
				Art.circle(self, Vector2(-u, -u) * 0.07, u * 0.045, Color(1, 1, 1, 0.35 + 0.5 * glow))
			SparkBoard.COIL:
				var i := _first(mask)
				draw_line(Vector2.ZERO, _arm(i, u), _wire(i), u * 0.12, true)
				var cc := Pal.CANDY[col]
				if glow > 0.02:
					Art.circle(self, Vector2.ZERO, u * (0.36 + 0.03 * sin(t * 9.0)), Color(cc, 0.22 * glow))
				var body := Rect2(-u * 0.22, -u * 0.22, u * 0.44, u * 0.44)
				Ui.rrect(self, body, cc.darkened(0.55).lerp(cc, glow * 0.85 + 0.15), u * 0.1)
				for k in 4:
					var y := -u * 0.15 + k * u * 0.1
					draw_line(Vector2(-u * 0.2, y), Vector2(u * 0.2, y), Color(0, 0, 0, 0.22), u * 0.025)
				Art.glyph(self, Vector2.ZERO, u * 0.3, col, Color(1, 1, 1, 0.55 + 0.45 * glow))
		# sparks at live ends with nothing to meet
		for i in 4:
			if sparks & (1 << i):
				var p := _arm(i, u) * 0.92
				var sd := int(t * 14.0) * 7 + i
				for k in 4:
					var a := float((sd * 37 + k * 59) % 360) * PI / 180.0
					var l := u * (0.07 + float((sd + k * 13) % 5) * 0.018)
					var q := p + Vector2.from_angle(a) * l
					draw_line(p, q, Color("ffffff") if k % 2 == 0 else Color("ffe066"), u * 0.025, true)
				Art.circle(self, p, u * 0.04, Color.WHITE)
		draw_set_transform(Vector2.ZERO)
		if locked:
			Art.circle(self, Vector2(u - 18, 18), 5, Color("8ff4ff"))

	func _draw_gate(u: float) -> void:
		var ends: Array[int] = []
		for i in 4:
			if mask & (1 << i):
				ends.append(i)
		var a := _arm(ends[0], u) * 0.3
		var z := _arm(ends[1], u) * 0.3
		draw_line(a, _arm(ends[0], u), _wire(ends[0]), u * 0.12, true)
		draw_line(z, _arm(ends[1], u), _wire(ends[1]), u * 0.12, true)
		Art.circle(self, z, u * 0.06, _wire(ends[1]))
		# lever pivots on the first contact; open swings it away from the second
		var tip := a + (z - a).rotated(-0.8 * (1.0 - shut))
		var through := shut > 0.5 and live & (1 << ends[0]) and live & (1 << ends[1])
		draw_line(a, tip, LIVE.lerp(Color.WHITE, 0.3) if through else Color("c9cbd6"), u * 0.07, true)
		var cc := Pal.CANDY[col]
		if nc:
			Art.circle(self, a, u * 0.15, Color.WHITE)
			Art.circle(self, a, u * 0.115, Color("17353e"))
		Art.circle(self, a, u * 0.1, cc)
		Art.glyph(self, a, u * 0.12, col, Color(1, 1, 1, 0.75))

	func _first(m: int) -> int:
		for i in 4:
			if m & (1 << i):
				return i
		return 0

	func _wire(i: int) -> Color:
		return COPPER.lerp(LIVE, glow) if live & (1 << i) else COPPER


func _setup() -> void:
	rule = "Light every bulb. Magnets flip their switches."
	board = Control.new()
	board.mouse_filter = MOUSE_FILTER_IGNORE
	play.add_child(board)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("dims", "Board", ["Auto", "4×5", "5×6", "6×7", "6×8", "7×9"],
			[null, Vector2i(4, 5), Vector2i(5, 6), Vector2i(6, 7), Vector2i(6, 8), Vector2i(7, 9)]),
		Rules.row("relays", "Relays in a row", ["Auto", "1", "2", "3", "4", "5"], [null, 1, 2, 3, 4, 5]),
		Rules.row("traps", "Magnets to leave off", ["Auto", "None", "1", "2", "3"], [null, 0, 1, 2, 3]),
		Rules.row("spare", "Spare tiles", ["Auto", "Few", "Some", "Lots"], [null, 0.1, 0.22, 0.4]),
	]


func _describe(d: int) -> String:
	var p := SparkBoard.params(d, rules())
	var dm: Vector2i = p.dims
	var s := "%d × %d tiles  ·  %d relay%s" % [dm.x, dm.y, p.relays, "" if p.relays == 1 else "s"]
	if p.traps > 0:
		s += "  ·  %d trap%s" % [p.traps, "" if p.traps == 1 else "s"]
	return s


func _state() -> Variant:
	return [turns, _locked.keys()]


func _resume(s: Variant) -> void:
	turns = (s[0] as PackedInt32Array).duplicate()
	for i in tiles.size():
		tiles[i].turn = turns[i]
		tiles[i].rot = turns[i] * TAU / 4.0
		tiles[i].set_meta("rot_to", tiles[i].rot)
		tiles[i].locked = s[1].has(i)
		if tiles[i].locked:
			_locked[i] = true
		tiles[i].live = 0
		tiles[i].glow = 0.0
	_refresh(true)


func _undo_stack() -> Variant:
	return _undo


func _start() -> void:
	for t in tiles:
		t.queue_free()
	tiles.clear()
	_undo.clear()
	_locked.clear()
	_res = {}
	_told_buzz = false
	var g: Dictionary = await SparkBoard.make(diff, rng(), rules(), self)
	if not is_inside_tree():
		return
	b = g.board
	turns = g.turns
	start_turns = turns.duplicate()
	for i in b.w * b.h:
		var t := Part.new()
		t.kind = b.kind[i]
		t.mask = b.mask[i]
		t.col = b.col[i]
		t.nc = b.nc[i] == 1
		t.turn = turns[i]
		t.rot = turns[i] * TAU / 4.0
		t.shut = 1.0 if t.kind == SparkBoard.GATE and t.nc else 0.0
		t.gui_input.connect(_tile_input.bind(i))
		board.add_child(t)
		tiles.append(t)
	_layout_play()
	for i in tiles.size():
		var d := absi(i % b.w - b.batt % b.w) + absi(i / b.w - b.batt / b.w)
		Fx.pop_in(tiles[i], 0.05 + d * 0.05, 0.2)
	await get_tree().create_timer(Fx.d(0.35)).timeout
	if is_inside_tree():
		_refresh(true)


func _layout_play() -> void:
	if tiles.is_empty():
		return
	var u := minf(minf(play.size.x / b.w, (play.size.y - 10.0) / b.h), 176.0)
	board.size = Vector2(b.w, b.h) * u
	board.position = (play.size - board.size) * 0.5 - Vector2(0, minf(20.0, (play.size.y - board.size.y) * 0.2))
	for i in tiles.size():
		tiles[i].size = Vector2(u, u)
		tiles[i].pivot_offset = tiles[i].size * 0.5
		tiles[i].position = Vector2(i % b.w, i / b.w) * u


func _tile_input(e: InputEvent, i: int) -> void:
	if over or not (e is InputEventMouseButton) or not e.pressed:
		return
	if e.button_index == MOUSE_BUTTON_LEFT:
		turn(i, 1)
	elif e.button_index == MOUSE_BUTTON_RIGHT:
		turn(i, -1)


func turn(i: int, dir: int, record := true) -> void:
	if not b.turns_ok(i):
		Fx.shake(tiles[i], 3.0)
		return
	if _locked.has(i):
		Fx.shake(tiles[i], 4.0)
		Sfx.play("bad", 1.4, -8.0)
		return
	turns[i] = posmod(turns[i] + dir, 4)
	if record:
		_undo.append(i * 2 + (1 if dir > 0 else 0))
	_spin(i, dir)
	Sfx.play("tap", 0.9)
	Save.buzz(8)
	_refresh(false)


func _spin(i: int, quarter: int) -> void:
	var t := tiles[i]
	t.turn = turns[i]
	var to: float = t.get_meta("rot_to", t.rot) + quarter * TAU / 4.0
	t.set_meta("rot_to", to)
	Fx._tw(t, "spin").tween_property(t, "rot", to, Fx.d(0.3)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Fx.punch(t, 0.06, 0.3)
	board.move_child(t, -1)


func _own(i: int, m: int) -> int:
	return SparkBoard.rot(m, -turns[i]) if b.turns_ok(i) else m


## When did cell i last change in the run (tick index)?
func _settled_at(ticks: Array, i: int) -> int:
	var at := 0
	for k in range(1, ticks.size()):
		if ticks[k][i] != ticks[k - 1][i]:
			at = k
	return at


## Re-runs the machine. Only what changed animates, each at the tick it settles.
func _refresh(first: bool) -> void:
	var res := b.run(turns)
	_res = res
	var ticks: Array = res.ticks
	var ons: Array = res.ons
	var lead := 0.0 if first else 0.08
	var any_new_spark := false
	var span := (ticks.size() - 1) * STEP
	for i in tiles.size():
		var t := tiles[i]
		var want := _own(i, res.live[i])
		var shown_live: int = t.get_meta("live_to", -1)
		if want != shown_live:
			t.set_meta("live_to", want)
			var at := _settled_at(ticks, i) * STEP + lead
			var tw := Fx._tw(t, "lit")
			tw.tween_interval(Fx.d(at))
			tw.tween_callback(func() -> void:
				t.live = want
				t.set_process(true))
			tw.tween_property(t, "glow", 1.0 if want else 0.0, Fx.d(0.18 if want else 0.25))
			if want and (t.kind == SparkBoard.BULB or t.kind == SparkBoard.COIL):
				tw.tween_callback(_part_on.bind(t))
		elif t.live != want:
			t.live = want # a tile that just turned: same power, new frame
		if t.kind == SparkBoard.GATE:
			var shut := 1.0 if b.closed(i, res.on) else 0.0
			if not is_equal_approx(t.get_meta("shut_to", -1.0), shut):
				t.set_meta("shut_to", shut)
				var at := 0
				for k in range(1, ons.size()):
					if b.closed(i, ons[k]) != b.closed(i, ons[k - 1]):
						at = k
				var tw := Fx._tw(t, "gate")
				tw.tween_interval(Fx.d(maxf(0.0, at * STEP - 0.12 + lead)))
				tw.tween_property(t, "shut", shut, Fx.d(0.14)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				if not first:
					tw.tween_callback(Sfx.play.bind("tap", 1.6, -8.0))
		var sp := _own(i, res.sparks[i])
		if sp != t.get_meta("sparks_to", 0):
			if sp & ~int(t.get_meta("sparks_to", 0)):
				any_new_spark = true
			t.set_meta("sparks_to", sp)
			var tw := Fx._tw(t, "spark")
			tw.tween_interval(Fx.d(span + lead + 0.1))
			tw.tween_callback(func() -> void:
				t.sparks = sp
				t.set_process(true)
				t.queue_redraw())
		var bz: bool = t.col >= 0 and (int(res.buzz) >> t.col) & 1 == 1
		if bz != t.buzz:
			t.buzz = bz
			t.set_process(true)
			t.queue_redraw()
	if any_new_spark and not first:
		get_tree().create_timer(Fx.d(span + lead + 0.1)).timeout.connect(func() -> void:
			if is_inside_tree():
				Sfx.play("zap", 1.0, -10.0))
	if res.buzz and not _told_buzz and not first:
		_told_buzz = true
		toast("Buzzing! A magnet is cutting its own power.")
	if res.solved and not first:
		_celebrate(res)


func _part_on(t: Part) -> void:
	t.set_process(true)
	if t.kind == SparkBoard.COIL:
		Fx.punch(t, 0.18)
		Sfx.play("thud", 1.8, -6.0)
		return
	Fx.punch(t, 0.14)
	var n := 0
	for x in tiles:
		if x.kind == SparkBoard.BULB and x.get_meta("live_to", 0) != 0:
			n += 1
	Sfx.note(n - 1, -5.0)


## The whole machine runs once more from rest, relay by relay, while the result sheet waits.
func _celebrate(res: Dictionary) -> void:
	var ticks: Array = res.ticks
	var ons: Array = res.ons
	var dark := 0.6
	var gap := STEP * 1.5
	var end := dark + ticks.size() * gap
	win(end + 0.8)
	for i in tiles.size():
		var t := tiles[i]
		var tw := Fx._tw(t, "lit")
		tw.tween_interval(Fx.d(0.2))
		tw.tween_property(t, "glow", 0.0, Fx.d(0.2))
		var now := 0.4
		for k in ticks.size():
			var was: int = 0 if k == 0 else ticks[k - 1][i]
			if int(ticks[k][i]) == was:
				continue
			var at := dark + k * gap
			tw.tween_interval(Fx.d(at - now))
			now = at + 0.15
			var live := _own(i, ticks[k][i])
			tw.tween_callback(func() -> void:
				t.live = live
				t.set_process(true))
			tw.tween_property(t, "glow", 1.0 if live else 0.0, Fx.d(0.15))
			if live and (t.kind == SparkBoard.BULB or t.kind == SparkBoard.COIL):
				tw.tween_callback(_part_on.bind(t))
		if t.kind == SparkBoard.GATE:
			var gw := Fx._tw(t, "gate")
			gw.tween_interval(Fx.d(0.2))
			gw.tween_property(t, "shut", 1.0 if b.closed(i, 0) else 0.0, Fx.d(0.15))
			var gnow := 0.35
			for k in range(1, ons.size()):
				if b.closed(i, ons[k]) == b.closed(i, ons[k - 1]):
					continue
				var at := dark + k * gap - 0.12
				gw.tween_interval(Fx.d(at - gnow))
				gnow = at + 0.12
				gw.tween_property(t, "shut", 1.0 if b.closed(i, ons[k]) else 0.0, Fx.d(0.12))
		Fx.hop(t, 12.0, end + float(maxi(0, b.depth[i])) * 0.02)


func _on_undo() -> void:
	while not _undo.is_empty():
		var m: int = _undo.pop_back()
		if not _locked.has(m >> 1):
			turn(m >> 1, -1 if m & 1 else 1, false)
			return
	Fx.shake(_tool_btns[0], 2.0)


func _on_restart() -> void:
	_undo.clear()
	for i in tiles.size():
		if _locked.has(i) or not b.turns_ok(i):
			continue
		var d := posmod(start_turns[i] - turns[i], 4)
		if d > 2:
			d -= 4
		if d != 0:
			turns[i] = start_turns[i]
			_spin(i, d)
	_refresh(true)


## Sets the wrong machine tile nearest the battery, and pins it.
func _on_hint() -> void:
	var best := -1
	var bd := 1 << 30
	for i in tiles.size():
		if _locked.has(i) or not b.turns_ok(i) or b.depth[i] < 0:
			continue
		if SparkBoard.rot(b.mask[i], turns[i]) == b.mask[i]:
			continue
		if b.depth[i] < bd:
			bd = b.depth[i]
			best = i
	if best == -1:
		return
	count_hint()
	var k := 0
	while SparkBoard.rot(b.mask[best], turns[best] + k) != b.mask[best]:
		k += 1
	if k > 2:
		k -= 4
	turns[best] = posmod(turns[best] + k, 4)
	_spin(best, k)
	_locked[best] = true
	tiles[best].locked = true
	Sfx.play("pop", 1.2)
	_refresh(false)
