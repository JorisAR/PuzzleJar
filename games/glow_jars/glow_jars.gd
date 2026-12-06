extends GameScreen
## Rotate tiles until light reaches every jar. Built from a random spanning tree,
## so every board has an answer and no loops.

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


class Tile:
	extends Control
	var mask := 0
	var is_source := false
	var is_lamp := false
	var locked := false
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
			queue_redraw()
		else:
			set_process(false)

	func _draw() -> void:
		var u := size.x
		var c := size * 0.5
		var bg := Color("2a2750").lerp(Color("37326a"), snappedf(lit, 0.1))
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
			for i in 4:
				if mask & DIRS[i]:
					var d := Vector2.UP.rotated(i * PI * 0.5) * (u * 0.5 - 3.0)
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
			Art.circle(self, Vector2(u - 18, 18), 5, Color("ffd25e"))


func _setup() -> void:
	rule = "Tap to turn. Bring light to every jar."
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
		tiles[i].rot = turns[i] * PI * 0.5
		tiles[i].locked = s[1].has(i)
		if tiles[i].locked:
			_locked[i] = true
		tiles[i].queue_redraw()
	_relight(true)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("dims", "Board", ["Auto", "3×3", "4×5", "5×6", "6×7", "6×8", "7×9"],
			[null, Vector2i(3, 3), Vector2i(4, 5), Vector2i(5, 6), Vector2i(6, 7), Vector2i(6, 8), Vector2i(7, 9)]),
		Rules.row("wrap", "Edges join up", ["Off", "On"], [false, true]),
		Rules.row("fixed", "Tiles already right", ["None", "Some", "Lots"], [0.0, 0.18, 0.36]),
	]


func _describe(d: int) -> String:
	var v: Vector2i = rules().get("dims", dims(d))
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
	var dm: Vector2i = o.get("dims", dims(diff))
	_wrap = o.get("wrap", false)
	_rule.text = "Light runs off one edge and in at the other." if _wrap else rule
	w = dm.x
	h = dm.y
	source = floori(h / 2.0) * w + floori(w / 2.0)
	mask = make_tree(w, h, source, r, _wrap)
	turns.resize(w * h)
	for i in w * h:
		turns[i] = r.randi_range(0, 3)
	for i in w * h:
		if o.has("fixed") and i != source and r.randf() < float(o.fixed):
			turns[i] = 0
			_locked[i] = true
	if _lit_set().size() == w * h: # astronomically unlikely, but keep it honest
		turns[source] = (turns[source] + 1) % 4
	start_turns = turns.duplicate()
	for i in w * h:
		var t := Tile.new()
		t.mask = mask[i]
		t.is_source = i == source
		t.is_lamp = i != source and _bits(mask[i]) == 1
		t.rot = turns[i] * PI * 0.5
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
static func make_tree(pw: int, ph: int, src: int, rng: RandomNumberGenerator, wrap := false) -> PackedInt32Array:
	var m := PackedInt32Array()
	m.resize(pw * ph)
	var active: Array[int] = [src]
	var seen := {src: true}
	while not active.is_empty():
		var at := active.size() - 1 if rng.randf() < 0.35 else rng.randi_range(0, active.size() - 1)
		var c := active[at]
		var opts: Array[int] = []
		for i in 4:
			var nb := step_to(pw, ph, c, i, wrap)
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
		var to := step_to(pw, ph, c, d, wrap)
		m[c] |= DIRS[d]
		m[to] |= DIRS[(d + 2) % 4]
		seen[to] = true
		active.append(to)
	return m


static func step_to(pw: int, ph: int, c: int, dir: int, wrap := false) -> int:
	var x := c % pw
	var y := floori(float(c) / pw)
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
	return (m & 1) + ((m >> 1) & 1) + ((m >> 2) & 1) + ((m >> 3) & 1)


static func rotated_mask(m: int, k: int) -> int:
	k = posmod(k, 4)
	return ((m << k) | (m >> (4 - k))) & 15


## {cell: distance from source} for everything connected right now.
func _lit_set() -> Dictionary:
	var out := {source: 0}
	var todo: Array[int] = [source]
	while not todo.is_empty():
		var c: int = todo.pop_front()
		var m := rotated_mask(mask[c], turns[c])
		for i in 4:
			if m & DIRS[i]:
				var nb := step_to(w, h, c, i, _wrap)
				if nb != -1 and not out.has(nb) and rotated_mask(mask[nb], turns[nb]) & DIRS[(i + 2) % 4]:
					out[nb] = out[c] + 1
					todo.append(nb)
	return out


func _layout_play() -> void:
	if tiles.is_empty():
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
	turns[i] = posmod(turns[i] + dir, 4)
	if record:
		_undo.append(i * 2 + (1 if dir > 0 else 0))
	_spin(i, dir)
	Sfx.play("tap", 0.9)
	Save.buzz(8)
	_relight(false)


func _spin(i: int, quarter: int) -> void:
	var t := tiles[i]
	var to: float = t.get_meta("rot_to", t.rot) + quarter * PI * 0.5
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
		var d := posmod(start_turns[i] - turns[i], 4)
		if d == 3:
			d = -1
		if d != 0:
			turns[i] = start_turns[i]
			_spin(i, d)
	_relight(true)


func _on_hint() -> void:
	# fix the wrong tile nearest the source, and pin it
	var best := -1
	var bd := 999
	for i in tiles.size():
		if _locked.has(i) or rotated_mask(mask[i], turns[i]) == mask[i]:
			continue
		var d := absi(i % w - source % w) + absi(floori(float(i) / w) - floori(float(source) / w))
		if d < bd:
			bd = d
			best = i
	if best == -1:
		return
	count_hint()
	var k := 0
	while rotated_mask(mask[best], turns[best] + k) != mask[best]:
		k += 1
	if k == 3:
		k = -1
	turns[best] = posmod(turns[best] + k, 4)
	_spin(best, k)
	_locked[best] = true
	tiles[best].locked = true
	Sfx.play("pop", 1.2)
	_relight(false)
