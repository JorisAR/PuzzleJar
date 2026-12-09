extends GameScreen
## Spin the wheels until every row reads as a word. The first wheel is pinned.

const WHEEL := Color("2f6f73")
const FACE := Color("f4fbfb")
const INK := Color("1f3f42")
const GOOD := Color("7fe0b0")

var b := {}
var R := 3
var C := 4
var spin: Array[int] = []
var canvas: WordArt.Canvas
var _off: Array[float] = []         # animated spin per wheel (in rows)
var _drag_col := -1
var _drag_y := 0.0
var _drag_base := 0
var _drag_moved := false
var _history: Array = []
var _row_glow: Array[float] = []
var _was_word: Array[bool] = []
var _grid := Rect2()


func _setup() -> void:
	rule = "Spin the wheels until every row is a word."
	canvas = WordArt.canvas(self)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("rows", "Rows", ["Auto", "3", "4", "5", "6"], [null, 3, 4, 5, 6]),
		Rules.row("cols", "Word length", ["Auto", "4", "5", "6"], [null, 4, 5, 6]),
	]


func _describe(d: int) -> String:
	var p := TumblerGen.params(d, rules())
	return "%d words of %d letters" % [p.rows, p.cols]


func _start() -> void:
	b = TumblerGen.make(diff, rng(), rules())
	R = b.rows
	C = b.cols
	spin.clear()
	_off.clear()
	for c in C:
		spin.append(0)
		_off.append(-1.5 if c > 0 else 0.0)
	_history.clear()
	_row_glow.clear()
	_was_word.clear()
	for r in R:
		_row_glow.append(0.0)
		_was_word.append(false)
	_drag_col = -1
	_layout_play()


func _state() -> Variant:
	return spin.duplicate()


func _resume(s: Variant) -> void:
	spin.assign(s)
	_refresh(false)


func _undo_stack() -> Variant:
	return _history


func _layout_play() -> void:
	canvas.position = Vector2.ZERO
	canvas.size = play.size
	if b.is_empty():
		return
	var u := minf((play.size.x - 40.0) / C, (play.size.y - 120.0) / (R + 1.2))
	u = minf(u, 120.0)
	var size := Vector2(C * u, R * u)
	_grid = Rect2((play.size - size) * 0.5 + Vector2(0, 10), size)


func _u() -> float:
	return _grid.size.x / C


func _board_input(e: InputEvent) -> void:
	if over or paused or b.is_empty():
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var c := floori((e.position.x - _grid.position.x) / _u())
			var inside: bool = e.position.y > _grid.position.y - _u() * 0.5 and e.position.y < _grid.end.y + _u() * 0.5
			if c < 0 or c >= C or not inside:
				return
			if c == 0:
				toast("The first wheel is pinned")
				Fx.shake(canvas, 1.0)
				return
			_drag_col = c
			_drag_y = e.position.y
			_drag_base = spin[c]
			_drag_moved = false
		elif _drag_col >= 0:
			var c := _drag_col
			_drag_col = -1
			if not _drag_moved:
				# a tap turns one notch: down on the lower half, up on the upper half
				_turn(c, spin[c] + (1 if e.position.y > _grid.get_center().y else -1))
			else:
				_turn(c, roundi(_off[c]))
	elif e is InputEventMouseMotion and _drag_col >= 0:
		var dy: float = (e.position.y - _drag_y) / _u()
		if absf(dy) > 0.15:
			_drag_moved = true
		if _drag_moved:
			var prev := roundi(_off[_drag_col])
			_off[_drag_col] = _drag_base + dy
			if roundi(_off[_drag_col]) != prev:
				Sfx.play("tap", 1.2, -10.0)
				Save.buzz(3)


## Settle wheel c at `to` notches (kept as a running number so it spins the short way).
func _turn(c: int, to: int) -> void:
	var before := spin.duplicate()
	spin[c] = to
	if posmod(before[c], R) != posmod(to, R):
		var snap: Array[int] = []
		snap.assign(before)
		for i in C:
			snap[i] = posmod(snap[i], R)
		_history.append(snap)
		Sfx.play("tap", 0.9, -5.0)
	_refresh(true)


func _norm() -> Array:
	var s: Array = []
	for c in C:
		s.append(posmod(spin[c], R))
	return s


func _refresh(loud: bool) -> void:
	var s := _norm()
	var all := true
	for r in R:
		var ok := Words.is_word(TumblerGen.row(b, s, r))
		if ok and not _was_word[r] and loud:
			_row_glow[r] = 1.0
			Sfx.note(r + 2, -4.0)
			Save.buzz(12)
		_was_word[r] = ok
		all = all and ok
	if all and loud:
		win(1.0)


func _on_undo() -> void:
	if _history.is_empty():
		Fx.shake(_tool_btns[0], 2.0)
		return
	var s: Array = _history.pop_back()
	for c in C:
		# keep the running count close so the wheel turns the short way back
		var d := posmod(s[c] - spin[c], R)
		spin[c] += d if d <= R / 2.0 else d - R
	_refresh(false)


func _on_restart() -> void:
	_history.append(_norm())
	for c in C:
		var d := posmod(-spin[c], R)
		spin[c] += d if d <= R / 2.0 else d - R
	_refresh(false)


## Set the first wrong wheel right.
func _on_hint() -> void:
	var s := _norm()
	for c in range(1, C):
		if s[c] != b.turns[c]:
			count_hint()
			_history.append(s)
			var d := posmod(b.turns[c] - spin[c], R)
			spin[c] += d if d <= R / 2.0 else d - R
			Sfx.play("clink")
			_refresh(true)
			return


func _process(dt: float) -> void:
	super(dt)
	if b.is_empty():
		return
	for c in C:
		if c != _drag_col:
			_off[c] = lerpf(_off[c], spin[c], Fx.damp(16.0, dt))
	for r in R:
		_row_glow[r] = lerpf(_row_glow[r], 0.0, Fx.damp(3.0, dt))
	if Fx.lively():
		canvas.queue_redraw()


func _draw_board(ci: Control) -> void:
	if b.is_empty():
		return
	var u := _u()
	var g := _grid
	var pad := u * 0.16
	var frame := g.grow_individual(pad, pad * 1.6, pad, pad * 1.6)
	Ui.rrect(ci, Rect2(frame.position + Vector2(0, 10), frame.size), accent.darkened(0.35), 30)
	Ui.rrect(ci, frame, accent.darkened(0.12), 30)
	# rows that read as words
	var s := _norm()
	for r in R:
		var rr := Rect2(g.position.x - pad * 0.5, g.position.y + r * u + u * 0.06, g.size.x + pad, u * 0.88)
		if _was_word[r]:
			Ui.rrect(ci, rr, GOOD.lerp(Color.WHITE, _row_glow[r] * 0.6), u * 0.24)
	for c in C:
		var col: String = b.wheels[c]
		var x := g.position.x + (c + 0.5) * u
		# the wheel's drum
		var drum := Rect2(x - u * 0.44, g.position.y - pad * 0.6, u * 0.88, g.size.y + pad * 1.2)
		Ui.rrect(ci, drum, Color(WHEEL, 0.35) if c > 0 else Color(Color.BLACK, 0.18), u * 0.2)
		for i in R:
			for wrap in [-1, 0, 1]:
				var y: float = fposmod(i + _off[c], R) + wrap * R
				# letters beyond the window fade as they roll round
				var a := clampf(1.0 - maxf(-0.5 - y, y - (R - 0.5)) * 2.4, 0.0, 1.0)
				if a <= 0.01:
					continue
				var squash := 1.0 - 0.45 * clampf(maxf(-y, y - (R - 1)), 0.0, 1.0)
				var ctr := Vector2(x, g.position.y + (y + 0.5) * u)
				var h := u * 0.4 * squash
				var face := FACE if c > 0 else Color("fff1c4")
				WordArt.tile(ci, Rect2(ctr - Vector2(u * 0.4, h), Vector2(u * 0.8, h * 2.0)), col[i], Color(face, a), Color(INK, a))
		if c == 0:
			var pin := Vector2(x, g.position.y - pad * 1.05)
			Art.circle(ci, pin, u * 0.1, Color("ffd34d"))
			Art.circle(ci, pin, u * 0.05, Color("b8860b"))
	# arrows hint which way taps turn
	var hint_a := 0.35 if _history.is_empty() and not over else 0.0
	if hint_a > 0.0:
		for c in range(1, C):
			var x := g.position.x + (c + 0.5) * u
			_arrow(ci, Vector2(x, g.position.y - pad * 2.4), -1.0, u * 0.12, Color(ink, hint_a))
			_arrow(ci, Vector2(x, g.end.y + pad * 2.4), 1.0, u * 0.12, Color(ink, hint_a))


func _arrow(ci: CanvasItem, p: Vector2, dir: float, s: float, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-s, -s * 0.5 * dir), p + Vector2(s, -s * 0.5 * dir), p + Vector2(0, s * 0.6 * dir)]), col)
