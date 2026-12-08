extends GameScreen
## One frog per row, column and pond; frogs never touch, even diagonally.
## Tap puts a cross on an empty square and clears anything else. Hold to place a frog.
## Drag paints crosses.

enum { EMPTY, MARK, FROG }

var n := 5
var reg: PackedInt32Array
var sol: PackedInt32Array
var state := PackedByteArray()
var cells: Array[Cell] = []
var board: Board
var _tint: Array[Color] = []
var _undo: Array[PackedByteArray] = []
var _locked := {}
var _press := -1
var _drag := false
var _held := 0.0             # how long the finger has stayed on _press
var _paint := EMPTY
var _blink_in := 1.0
var _auto_mark := false
var _show_bad := true


class Board:
	extends Control
	var game: Control

	func _gui_input(e: InputEvent) -> void:
		game._board_input(e)

	func _draw() -> void:
		Ui.rrect(self, Rect2(Vector2(0, 8), size), Color("cfe6da"), 34)
		Ui.rrect(self, Rect2(Vector2.ZERO, size), Color.WHITE, 34)


class Cell:
	extends Control
	var color := Color.WHITE
	var state := 0
	var bad := false
	var locked := false
	var blink := false
	var edges := [false, false, false, false] # left, top, right, bottom are pond borders
	var flash := 0.0:
		set(v):
			flash = v
			queue_redraw()
	var lift := 0.0:
		set(v):
			lift = v
			queue_redraw()
	var k := 0.0: # grow-in of the current mark/frog
		set(v):
			k = v
			queue_redraw()
	var hold := 0.0: # 0..1 while a finger is held here
		set(v):
			hold = v
			queue_redraw()

	func set_state(s: int) -> void:
		if s == state:
			return
		state = s
		k = 0.0
		var t := Fx._tw(self, "state")
		t.tween_property(self, "k", 1.0, Fx.d(0.4 if s == 2 else 0.22)).set_trans(Tween.TRANS_ELASTIC if s == 2 else Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		var gap := 3.0
		var l: float = gap if edges[0] else 0.0
		var t: float = gap if edges[1] else 0.0
		var r: float = gap if edges[2] else 0.0
		var b: float = gap if edges[3] else 0.0
		# overlap pond-mates by a hair so no seams show between cells
		var rect := Rect2(l, t, size.x - l - r, size.y - t - b).grow_individual(0.0 if edges[0] else 0.5, 0.0 if edges[1] else 0.5, 0.0 if edges[2] else 0.5, 0.0 if edges[3] else 0.5)
		var rad := int(size.x * 0.2)
		var s := StyleBoxFlat.new()
		s.bg_color = color.lerp(Color("ff9dac"), 0.8) if bad else color
		s.bg_color = s.bg_color.lerp(Color.WHITE, flash)
		s.corner_radius_top_left = rad if edges[0] and edges[1] else 0
		s.corner_radius_top_right = rad if edges[2] and edges[1] else 0
		s.corner_radius_bottom_left = rad if edges[0] and edges[3] else 0
		s.corner_radius_bottom_right = rad if edges[2] and edges[3] else 0
		draw_style_box(s, rect)
		var line := Color(color.darkened(0.3), 0.55)
		if not edges[2]:
			draw_line(Vector2(size.x - 1, size.y * 0.16), Vector2(size.x - 1, size.y * 0.84), line, 2.0)
		if not edges[3]:
			draw_line(Vector2(size.x * 0.16, size.y - 1), Vector2(size.x * 0.84, size.y - 1), line, 2.0)
		var c := size * 0.5
		var u := size.x
		if hold > 0.0 and state != 2:
			Art.circle(self, c, u * 0.36 * hold, Color(1, 1, 1, 0.35 * hold))
			draw_arc(c, u * 0.36, -PI * 0.5, -PI * 0.5 + TAU * hold, 32, Color(color.darkened(0.35), 0.8), u * 0.05, true)
		if state == 1:
			var h := u * 0.12 * k
			var sh := Vector2(0, u * 0.025)
			var dim := Color(color.darkened(0.3), 0.5)
			draw_line(c - Vector2(h, h) + sh, c + Vector2(h, h) + sh, dim, u * 0.075, true)
			draw_line(c - Vector2(h, -h) + sh, c + Vector2(h, -h) + sh, dim, u * 0.075, true)
			draw_line(c - Vector2(h, h), c + Vector2(h, h), Color.WHITE, u * 0.075, true)
			draw_line(c - Vector2(h, -h), c + Vector2(h, -h), Color.WHITE, u * 0.075, true)
		elif state == 2:
			var kk := maxf(k, 0.0)
			Art.ellipse(self, c + Vector2(0, u * 0.2), u * 0.4 * minf(kk, 1.0), u * 0.19 * minf(kk, 1.0), Color("2fa06c"))
			Art.ellipse(self, c + Vector2(0, u * 0.18), u * 0.37 * minf(kk, 1.0), u * 0.165 * minf(kk, 1.0), Color("7ddca9"))
			var base := Transform2D(0.0, Vector2(2.0 - kk if kk > 0.6 else kk * 2.3, kk), 0.0, c + Vector2(0, u * 0.02 - lift - (1.0 - minf(kk, 1.0)) * u * 0.3))
			Art.frog(self, Vector2.ZERO, u * 0.31, blink, bad, base)


func _setup() -> void:
	rule = "One frog per row, column and pond. No touching!"
	board = Board.new()
	board.game = self
	play.add_child(board)


func _start() -> void:
	for c in cells:
		c.queue_free()
	cells.clear()
	_undo.clear()
	_locked.clear()
	var r := rng()
	var o := rules()
	_auto_mark = o.get("marks", false)
	_show_bad = o.get("clash", true)
	n = o.get("size", LilyGen.size_for(diff))
	var d := await LilyGen.make(diff, r, self, n)
	if not is_inside_tree():
		return
	reg = d.reg
	sol = d.sol
	_tint = Pal.POND.duplicate()
	for i in range(_tint.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var tmp := _tint[i]
		_tint[i] = _tint[j]
		_tint[j] = tmp
	state.resize(n * n)
	state.fill(EMPTY)
	for i in n * n:
		var c := Cell.new()
		c.mouse_filter = MOUSE_FILTER_IGNORE
		c.color = _tint[reg[i]]
		var x := i % n
		var y := floori(float(i) / n)
		c.edges = [x == 0 or reg[i - 1] != reg[i], y == 0 or reg[i - n] != reg[i],
			x == n - 1 or reg[i + 1] != reg[i], y == n - 1 or reg[i + n] != reg[i]]
		board.add_child(c)
		cells.append(c)
	_layout_play()
	var gifts: Array[int] = []
	while gifts.size() < int(o.get("gift", 0)):
		var row := r.randi_range(0, n - 1)
		if not gifts.has(row):
			gifts.append(row)
			_locked[row * n + sol[row]] = true
			_put(row * n + sol[row], FROG)
			if _auto_mark:
				_rule_out(row * n + sol[row])
	Fx.pop_in(board, 0.0, 0.9, 0.35)
	for i in cells.size():
		Fx.pop_in(cells[i], 0.05 + 0.035 * (i % n + floori(float(i) / n)), 0.3)


func _state() -> Variant:
	return [state, _locked.keys()]


func _resume(s: Variant) -> void:
	for c: int in s[1]:
		_locked[c] = true
	for i in n * n:
		if s[0][i] != EMPTY:
			_put(i, s[0][i])
	_check()


func _undo_stack() -> Variant:
	return _undo


func _options() -> Array[Dictionary]:
	return [
		Rules.row("size", "Pond size", ["Auto", "5", "6", "7", "8", "9", "10"], [null, 5, 6, 7, 8, 9, 10]),
		Rules.row("marks", "Mark ruled-out squares for me", ["Off", "On"], [false, true]),
		Rules.row("clash", "Point out clashing frogs", ["On", "Off"], [true, false]),
		Rules.row("gift", "Frogs already placed", ["None", "1", "2"], [0, 1, 2]),
	]


func _describe(d: int) -> String:
	var s: int = rules().get("size", LilyGen.size_for(d))
	return "%d × %d, %s logic" % [s, s, ["simple", "simple", "some", "some", "trickier", "trickier", "deep", "deep", "devious", "devious"][d - 1]]


func _layout_play() -> void:
	if cells.is_empty():
		return
	var s := minf(play.size.x, play.size.y - 10.0)
	board.size = Vector2(s, s)
	board.position = (play.size - board.size) * 0.5 - Vector2(0, minf(24.0, (play.size.y - s) * 0.2))
	var pad := 18.0
	var u := (s - pad * 2.0) / n
	for i in cells.size():
		cells[i].position = Vector2(pad + (i % n) * u, pad + floori(float(i) / n) * u)
		cells[i].size = Vector2(u, u)
		cells[i].pivot_offset = cells[i].size * 0.5
		cells[i].queue_redraw()


func _cell_at(p: Vector2) -> int:
	if cells.is_empty():
		return -1
	var u := cells[0].size.x
	var q := (p - cells[0].position) / u
	if q.x < 0 or q.y < 0 or q.x >= n or q.y >= n:
		return -1
	return int(q.y) * n + int(q.x)


func _board_input(e: InputEvent) -> void:
	if over or paused:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press = _cell_at(e.position)
			_drag = false
			_held = 0.0
		else:
			if _press >= 0 and not _drag:
				tap(_press)
			_release()
	elif e is InputEventMouseMotion and _press >= 0:
		var c := _cell_at(e.position)
		if not _drag and c != _press and c >= 0:
			cells[_press].hold = 0.0
			_drag = true
			_paint = EMPTY if state[_press] == MARK else MARK
			_undo.append(state.duplicate())
			_paint_cell(_press)
		if _drag and c >= 0:
			_paint_cell(c)


func _paint_cell(c: int) -> void:
	if state[c] == FROG or state[c] == _paint:
		return
	_put(c, _paint)
	Sfx.play("tap", 1.2 if _paint == MARK else 0.9, -6.0)
	Save.buzz(6)


func _release() -> void:
	if _press >= 0:
		cells[_press].hold = 0.0
	_press = -1
	_drag = false
	_held = 0.0


const HOLD_SECS := 0.32


## Long press: a frog goes here.
func _hold_done(c: int) -> void:
	_release()
	if _locked.has(c):
		Fx.shake(cells[c])
		return
	if state[c] == FROG:
		return
	_place(c, FROG)


## Tap: cross out an empty square, clear anything else.
func tap(c: int) -> void:
	if _locked.has(c):
		Fx.shake(cells[c])
		return
	_place(c, MARK if state[c] == EMPTY else EMPTY)


func _place(c: int, to: int) -> void:
	_undo.append(state.duplicate())
	_put(c, to)
	match to:
		MARK:
			Sfx.play("tap", 1.2, -3.0)
		FROG:
			Sfx.play("plop", 1.3)
			Sfx.note(state.count(FROG) - 1, -6.0)
			Fx.punch(cells[c], 0.12)
			if _auto_mark:
				_rule_out(c)
		EMPTY:
			Sfx.play("tap", 0.8, -3.0)
	Save.buzz()
	_check()


func _put(c: int, s: int) -> void:
	state[c] = s
	cells[c].set_state(s)


## Mark every empty square this frog makes impossible.
func _rule_out(c: int) -> void:
	var y := floori(float(c) / n)
	for i in n * n:
		var dx := absi(i % n - c % n)
		var dy := absi(floori(float(i) / n) - y)
		if state[i] == EMPTY and (dx == 0 or dy == 0 or reg[i] == reg[c] or (dx <= 1 and dy <= 1)):
			_put(i, MARK)


func _check() -> void:
	var frogs: Array[int] = []
	for i in n * n:
		if state[i] == FROG:
			frogs.append(i)
	var bad := {}
	for i in frogs.size():
		for j in range(i + 1, frogs.size()):
			var a := frogs[i]
			var b := frogs[j]
			var dx := absi(a % n - b % n)
			var dy := absi(floori(float(a) / n) - floori(float(b) / n))
			if dx == 0 or dy == 0 or reg[a] == reg[b] or (dx <= 1 and dy <= 1):
				bad[a] = true
				bad[b] = true
	for i in n * n:
		var was := cells[i].bad
		cells[i].bad = bad.has(i) and _show_bad
		if cells[i].bad and not was:
			Fx.shake(cells[i], 8.0)
			Sfx.play("bad", 1.2, -8.0)
		cells[i].queue_redraw()
	if bad.is_empty() and frogs.size() == n:
		_celebrate(frogs)


func _celebrate(frogs: Array[int]) -> void:
	for i in frogs.size():
		var cell := cells[frogs[i]]
		var hop := cell.create_tween()
		hop.tween_interval(Fx.d(i * 0.07))
		hop.tween_property(cell, "lift", cell.size.y * 0.3, Fx.d(0.16)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop.tween_property(cell, "lift", 0.0, Fx.d(0.4)).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		get_tree().create_timer(Fx.d(i * 0.07)).timeout.connect(Sfx.note.bind(i, -4.0))
	for i in cells.size():
		var t := create_tween()
		t.tween_interval(Fx.d(0.03 * (i % n + floori(float(i) / n))))
		t.tween_property(cells[i], "flash", 0.7, Fx.d(0.1))
		t.tween_property(cells[i], "flash", 0.0, Fx.d(0.3))
	win(1.1)


func _on_undo() -> void:
	if _undo.is_empty():
		Fx.shake(_tool_btns[0], 2.0)
		return
	var prev: PackedByteArray = _undo.pop_back()
	for i in n * n:
		if not _locked.has(i):
			_put(i, prev[i])
	_check()


func _on_restart() -> void:
	_undo.append(state.duplicate())
	for i in n * n:
		if not _locked.has(i):
			_put(i, EMPTY)
	_check()


func _on_hint() -> void:
	for i in n * n:
		if state[i] == FROG and sol[floori(float(i) / n)] != i % n:
			count_hint()
			toast("This frog can't stay here")
			Fx.shake(cells[i], 12.0)
			Sfx.play("bad", 1.3, -6.0)
			return
	var rows: Array[int] = []
	for r in n:
		if state[r * n + sol[r]] != FROG:
			rows.append(r)
	if rows.is_empty():
		return
	count_hint()
	var row: int = rows.pick_random()
	var c := row * n + sol[row]
	_undo.append(state.duplicate())
	_locked[c] = true
	_put(c, FROG)
	if _auto_mark:
		_rule_out(c)
	Fx.punch(cells[c], 0.2)
	Sfx.play("pop")
	_check()


func _process(dt: float) -> void:
	super(dt)
	if _press >= 0 and not _drag and not over and not paused:
		_held += dt
		var k := clampf((_held - 0.06) / (HOLD_SECS - 0.06), 0.0, 1.0)
		if state[_press] != FROG and not _locked.has(_press):
			cells[_press].hold = k
		if _held >= HOLD_SECS:
			_hold_done(_press)
			Save.buzz(18)
	_blink_in -= dt
	if _blink_in > 0.0:
		return
	_blink_in = randf_range(0.6, 1.8)
	var frogs: Array[Cell] = []
	for c in cells:
		if c.state == FROG:
			frogs.append(c)
	if frogs.is_empty():
		return
	var f: Cell = frogs.pick_random()
	f.blink = true
	f.queue_redraw()
	await get_tree().create_timer(0.13).timeout
	if is_instance_valid(f):
		f.blink = false
		f.queue_redraw()
