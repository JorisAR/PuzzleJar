extends GameScreen
@warning_ignore_start("integer_division")
## Rotate tiles until light reaches every jar. Built from a random spanning tree,
## so every board has an answer and no loops. Glow Hive is the same game on hexagons
## (pointy-top, odd rows nudged right; direction i points 30 + 60i degrees clockwise from up).

const UP := 1
const RIGHT := 2
const DOWN := 4
const LEFT := 8
const DIRS: Array[int] = [UP, RIGHT, DOWN, LEFT]

var w := 4
var h := 4
var mask := PackedInt32Array()      # solved connections
var turns := PackedInt32Array()     # quarter turns currently applied
var start_turns := PackedInt32Array()
var source := 0
var tiles: Array[Tile] = []
var board: Control
var _undo: Array[int] = []
var _locked := {}
var _lit_count := 0
var _wrap := false                 # light runs off one edge and back in at the other
var hex := false
var sides := 4


class Tile:
	extends Control
	var mask := 0
	var is_source := false
	var is_lamp := false
	var locked := false
	var sides := 4
	var lit := 0.0:
		set(v):
			lit = v
			queue_redraw()
	var rot := 0.0: # drawn rotation; the tile itself stays put
		set(v):
			rot = v
			queue_redraw()
	var lit_target := 0.0
	var t := randf() * 9.0

	func _process(dt: float) -> void:
		if is_lamp and lit > 0.02:
			t += dt
			if Fx.lively():
				queue_redraw()
		else:
			set_process(false)

	func _has_point(p: Vector2) -> bool:
		if sides == 4:
			return Rect2(Vector2.ZERO, size).has_point(p)
		var q := (p - size * 0.5).abs()
		var r := size.y * 0.5
		return q.x <= size.x * 0.5 and q.y <= r - q.x / sqrt(3.0)

	func _draw() -> void:
		var u := size.x
		var c := size * 0.5
		var bg := Color("2a2750").lerp(Color("37326a"), snappedf(lit, 0.1))
		if sides == 6:
			var pts := PackedVector2Array()
			for i in 6:
				pts.append(c + Vector2.UP.rotated(i * PI / 3.0) * (size.y * 0.5 - 3.0))
			draw_colored_polygon(pts, bg)
		else:
			Ui.rrect(self, Rect2(Vector2.ONE * 3.0, size - Vector2.ONE * 6.0), bg, u * 0.2)
		var off := Color("565090")
		var on := Color("ffd25e")
		var col := off.lerp(on, lit)
		draw_set_transform(c, rot)
		for pass_i in 2:
			if pass_i == 0 and lit < 0.02:
				continue
			if pass_i == 0: # opaque halo, so overlapping arms don't double up
				Art.circle(self, Vector2.ZERO, u * 0.14, bg.lerp(on, 0.2 * lit))
			for i in sides:
				if mask & (1 << i):
					var d := Vector2.UP.rotated(i * TAU / sides + (PI / 6.0 if sides == 6 else 0.0)) * (u * 0.5 - 3.0)
					if pass_i == 0:
						draw_line(Vector2.ZERO, d, bg.lerp(on, 0.2 * lit), u * 0.28, true)
					else:
						draw_line(Vector2.ZERO, d, col, u * 0.13, true)
			if pass_i == 1:
				Art.circle(self, Vector2.ZERO, u * 0.065, col)
		draw_set_transform(Vector2.ZERO)
		if is_source:
			Art.circle(self, c, u * 0.36, Color(on, 0.16))
			Art.circle(self, c, u * 0.25, Color("ff9f45"))
			Art.circle(self, c, u * 0.19, on)
			Art.circle(self, c - Vector2(u, u) * 0.05, u * 0.06, Color(1, 1, 1, 0.9))
		elif is_lamp:
			Art.firefly_jar(self, c, u * 0.24, lit, t)
		if locked:
			Art.circle(self, Vector2(u - 18, 18) if sides == 4 else c - Vector2(0, size.y * 0.36), 5, Color("ffd25e"))


func _setup() -> void:
	hex = info.get("id", "") == "glow_hive"
	sides = 6 if hex else 4
	rule = "Tap to turn. Light every jar in the hive." if hex else "Tap to turn. Bring light to every jar."
	board = Control.new()
	board.mouse_filter = MOUSE_FILTER_IGNORE
	play.add_child(board)


static func dims(d: int) -> Vector2i:
	return Puzzle.pick([Vector2i(3, 3), Vector2i(4, 4), Vector2i(4, 5), Vector2i(5, 5), Vector2i(5, 6),
		Vector2i(5, 7), Vector2i(6, 7), Vector2i(6, 8), Vector2i(7, 8), Vector2i(7, 9)], d)


func _state() -> Variant:
	return [turns, _locked.keys()]


func _resume(s: Variant) -> void:
	turns = (s[0] as PackedInt32Array).duplicate()
	for i in tiles.size():
		tiles[i].rot = turns[i] * TAU / sides
		tiles[i].locked = s[1].has(i)
		if tiles[i].locked:
			_locked[i] = true
		tiles[i].queue_redraw()
	_relight(true)


func _undo_stack() -> Variant:
	return _undo


func _options() -> Array[Dictionary]:
	if hex:
		return [
			Rules.row("dims", "Board", ["Auto", "3×3", "4×5", "5×6", "6×7", "6×8", "7×9"],
				[null, Vector2i(3, 3), Vector2i(4, 5), Vector2i(5, 6), Vector2i(6, 7), Vector2i(6, 8), Vector2i(7, 9)]),
			Rules.row("fixed", "Tiles already right", ["None", "Some", "Lots"], [0.0, 0.18, 0.36]),
			Rules.row("giant", "Giant board", ["Off", "8×11", "9×13", "10×15"], [null, Vector2i(8, 11), Vector2i(9, 13), Vector2i(10, 15)]),
		]
	return [
		Rules.row("dims", "Board", ["Auto", "3×3", "4×5", "5×6", "6×7", "6×8", "7×9"],
			[null, Vector2i(3, 3), Vector2i(4, 5), Vector2i(5, 6), Vector2i(6, 7), Vector2i(6, 8), Vector2i(7, 9)]),
		Rules.row("wrap", "Edges join up", ["Off", "On"], [false, true]),
		Rules.row("fixed", "Tiles already right", ["None", "Some", "Lots"], [0.0, 0.18, 0.36]),
		Rules.row("giant", "Giant board", ["Off", "8×11", "9×13", "10×15"], [null, Vector2i(8, 11), Vector2i(9, 13), Vector2i(10, 15)]),
	]


func _describe(d: int) -> String:
	var v: Vector2i = rules().get("giant", rules().get("dims", dims(d)))
	return "%d × %d tiles" % [v.x, v.y]


func _start() -> void:
	for t in tiles:
		t.queue_free()
	tiles.clear()
	_undo.clear()
	_locked.clear()
	_lit_count = 0
	var r := rng()
	var o := rules()
	var dm: Vector2i = o.get("giant", o.get("dims", dims(diff)))
	_wrap = o.get("wrap", false) and not hex
	_rule.text = "Light runs off one edge and in at the other." if _wrap else rule
	w = dm.x
	h = dm.y
	source = floori(h / 2.0) * w + floori(w / 2.0)
	mask = make_tree(w, h, source, r, _wrap, hex)
	turns.resize(w * h)
	for i in w * h:
		turns[i] = r.randi_range(0, sides - 1)
	for i in w * h:
		if o.has("fixed") and i != source and r.randf() < float(o.fixed):
			turns[i] = 0
			_locked[i] = true
	if _lit_set().size() == w * h: # astronomically unlikely, but keep it honest
		turns[source] = (turns[source] + 1) % sides
	start_turns = turns.duplicate()
	for i in w * h:
		var t := Tile.new()
		t.mask = mask[i]
		t.is_source = i == source
		t.is_lamp = i != source and _bits(mask[i]) == 1
		t.sides = sides
		t.rot = turns[i] * TAU / sides
		t.locked = _locked.has(i)
		t.gui_input.connect(_tile_input.bind(i))
		board.add_child(t)
		tiles.append(t)
	_layout_play()
	for i in tiles.size():
		var d := absi(i % w - source % w) + absi(floori(float(i) / w) - floori(float(source) / w))
		Fx.pop_in(tiles[i], 0.05 + d * 0.05, 0.2)
	await get_tree().create_timer(Fx.d(0.35)).timeout
	if is_inside_tree():
		_relight(true)


## Growing-tree maze: mostly depth-first, a little random, so there are both long
## runs and plenty of dead ends (dead ends become jars).
static func make_tree(pw: int, ph: int, src: int, rng: RandomNumberGenerator, wrap := false, hx := false) -> PackedInt32Array:
	var n := 6 if hx else 4
	var m := PackedInt32Array()
	m.resize(pw * ph)
	var active: Array[int] = [src]
	var seen := {src: true}
	while not active.is_empty():
		var at := active.size() - 1 if rng.randf() < 0.35 else rng.randi_range(0, active.size() - 1)
		var c := active[at]
		var opts: Array[int] = []
		for i in n:
			var nb := step_to(pw, ph, c, i, wrap, hx)
			if nb != -1 and not seen.has(nb):
				opts.append(i)
		if opts.is_empty() or _bits(m[c]) >= 3:
			active.remove_at(at)
			if active.is_empty() and seen.size() < pw * ph:
				# the degree cap boxed us in; start again
				m.fill(0)
				seen = {src: true}
				active = [src]
			continue
		var d := opts[rng.randi_range(0, opts.size() - 1)]
		var to := step_to(pw, ph, c, d, wrap, hx)
		m[c] |= 1 << d
		m[to] |= 1 << ((d + n / 2) % n)
		seen[to] = true
		active.append(to)
	return m


static func step_to(pw: int, ph: int, c: int, dir: int, wrap := false, hx := false) -> int:
	var x := c % pw
	var y := floori(float(c) / pw)
	if hx:
		var odd := y % 2 == 1
		match dir:
			0: # NE
				x += 1 if odd else 0
				y -= 1
			1: # E
				x += 1
			2: # SE
				x += 1 if odd else 0
				y += 1
			3: # SW
				x -= 0 if odd else 1
				y += 1
			4: # W
				x -= 1
			5: # NW
				x -= 0 if odd else 1
				y -= 1
		if x < 0 or y < 0 or x >= pw or y >= ph:
			return -1
		return y * pw + x
	match dir:
		0: y -= 1
		1: x += 1
		2: y += 1
		3: x -= 1
	if wrap:
		x = posmod(x, pw)
		y = posmod(y, ph)
	if x < 0 or y < 0 or x >= pw or y >= ph:
		return -1
	return y * pw + x


static func _bits(m: int) -> int:
	var n := 0
	while m:
		n += m & 1
		m >>= 1
	return n


static func rotated_mask(m: int, k: int, n := 4) -> int:
	k = posmod(k, n)
	return ((m << k) | (m >> (n - k))) & ((1 << n) - 1)


## {cell: distance from source} for everything connected right now.
func _lit_set() -> Dictionary:
	var out := {source: 0}
	var todo: Array[int] = [source]
	while not todo.is_empty():
		var c: int = todo.pop_front()
		var m := rotated_mask(mask[c], turns[c], sides)
		for i in sides:
			if m & (1 << i):
				var nb := step_to(w, h, c, i, _wrap, hex)
				if nb != -1 and not out.has(nb) and rotated_mask(mask[nb], turns[nb], sides) & (1 << ((i + sides / 2) % sides)):
					out[nb] = out[c] + 1
					todo.append(nb)
	return out


func _layout_play() -> void:
	if tiles.is_empty():
		return
	if hex:
		var rr := minf(minf(play.size.x / ((w + 0.5) * sqrt(3.0)), (play.size.y - 10.0) / (2.0 + (h - 1) * 1.5)), 100.0)
		var hw := rr * sqrt(3.0)
		board.size = Vector2(w * hw + (hw * 0.5 if h > 1 else 0.0), 2.0 * rr + (h - 1) * 1.5 * rr)
		board.position = (play.size - board.size) * 0.5 - Vector2(0, minf(20.0, (play.size.y - board.size.y) * 0.2))
		for i in tiles.size():
			var y := floori(float(i) / w)
			tiles[i].size = Vector2(hw, 2.0 * rr)
			tiles[i].pivot_offset = tiles[i].size * 0.5
			tiles[i].position = Vector2((i % w) * hw + (hw * 0.5 if y % 2 == 1 else 0.0), y * 1.5 * rr)
		return
	var u := minf(minf(play.size.x / w, (play.size.y - 10.0) / h), 176.0)
	board.size = Vector2(w, h) * u
	board.position = (play.size - board.size) * 0.5 - Vector2(0, minf(20.0, (play.size.y - board.size.y) * 0.2))
	for i in tiles.size():
		tiles[i].size = Vector2(u, u)
		tiles[i].pivot_offset = tiles[i].size * 0.5
		tiles[i].position = Vector2(i % w, floori(float(i) / w)) * u


func _tile_input(e: InputEvent, i: int) -> void:
	if over or not (e is InputEventMouseButton) or not e.pressed:
		return
	if e.button_index == MOUSE_BUTTON_LEFT:
		turn(i, 1)
	elif e.button_index == MOUSE_BUTTON_RIGHT:
		turn(i, -1)


func turn(i: int, dir: int, record := true) -> void:
	if _locked.has(i):
		Fx.shake(tiles[i], 4.0)
		Sfx.play("bad", 1.4, -8.0)
		return
	turns[i] = posmod(turns[i] + dir, sides)
	if record:
		_undo.append(i * 2 + (1 if dir > 0 else 0))
	_spin(i, dir)
	Sfx.play("tap", 0.9)
	Save.buzz(8)
	_relight(false)


func _spin(i: int, quarter: int) -> void:
	var t := tiles[i]
	var to: float = t.get_meta("rot_to", t.rot) + quarter * TAU / sides
	t.set_meta("rot_to", to)
	Fx._tw(t, "spin").tween_property(t, "rot", to, Fx.d(0.3)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Fx.punch(t, 0.06, 0.3)
	board.move_child(t, -1)


func _relight(first: bool) -> void:
	var lit := _lit_set()
	var base := 0
	var changed := false
	for i in tiles.size():
		var target := 1.0 if lit.has(i) else 0.0
		if target == tiles[i].lit_target:
			continue
		if target == 1.0:
			base = mini(base, int(lit[i])) if changed else int(lit[i])
			changed = true
	for i in tiles.size():
		var t := tiles[i]
		var target := 1.0 if lit.has(i) else 0.0
		if target == t.lit_target:
			continue
		t.lit_target = target
		t.set_process(true)
		var tw := Fx._tw(t, "lit")
		if target == 1.0:
			var delay := (int(lit[i]) - base) * 0.045 + (0.0 if first else 0.08)
			tw.tween_interval(Fx.d(delay))
			tw.tween_property(t, "lit", 1.0, Fx.d(0.2))
			if t.is_lamp:
				tw.tween_callback(_lamp_on.bind(t))
		else:
			tw.tween_property(t, "lit", 0.0, Fx.d(0.25))
	if lit.size() == tiles.size() and not first:
		_celebrate(lit)


func _lamp_on(t: Tile) -> void:
	t.set_process(true)
	Fx.punch(t, 0.14)
	var n := 0
	for x in tiles:
		if x.is_lamp and x.lit_target > 0.5:
			n += 1
	Sfx.note(n - 1, -5.0)


func _celebrate(lit: Dictionary) -> void:
	var far := 0
	for i: int in lit:
		far = maxi(far, lit[i])
		Fx.hop(tiles[i], 14.0, 0.35 + int(lit[i]) * 0.045)
	win(0.9 + far * 0.045)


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
		if _locked.has(i):
			continue
		var d := posmod(start_turns[i] - turns[i], sides)
		if d > sides / 2:
			d -= sides
		if d != 0:
			turns[i] = start_turns[i]
			_spin(i, d)
	_relight(true)


func _on_hint() -> void:
	# fix the wrong tile nearest the source, and pin it
	var best := -1
	var bd := 999
	for i in tiles.size():
		if _locked.has(i) or rotated_mask(mask[i], turns[i], sides) == mask[i]:
			continue
		var d := absi(i % w - source % w) + absi(floori(float(i) / w) - floori(float(source) / w))
		if d < bd:
			bd = d
			best = i
	if best == -1:
		return
	count_hint()
	var k := 0
	while rotated_mask(mask[best], turns[best] + k, sides) != mask[best]:
		k += 1
	if k > sides / 2:
		k -= sides
	turns[best] = posmod(turns[best] + k, sides)
	_spin(best, k)
	_locked[best] = true
	tiles[best].locked = true
	Sfx.play("pop", 1.2)
	_relight(false)
