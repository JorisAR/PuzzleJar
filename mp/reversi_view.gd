class_name ReversiView
extends MpView
## The Reversi board. Tap a square; legal squares show a dot on your turn; flipped discs turn over.

var _s: Dictionary = {}
var _prev: Array = []
var _my := -1
var _flip := 1.0
var _flipped: Dictionary = {}
var _board := Rect2()
var _game := Reversi.new()


func _ready() -> void:
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var side := minf(size.x, size.y - 70.0) - 24.0
	_board = Rect2((size.x - side) * 0.5, 12.0 + maxf(0.0, size.y - 70.0 - side) * 0.35, side, side)
	queue_redraw()


func show_state(s: Dictionary, my_seat: int, last: Variant) -> void:
	_my = my_seat
	_flipped = {}
	if last is Array and not _prev.is_empty():
		for i in mini(_prev.size(), s.b.size()):
			if int(_prev[i]) != 0 and int(_prev[i]) != int(s.b[i]):
				_flipped[i] = int(_prev[i])
		if not _flipped.is_empty():
			_flip = 0.0
			create_tween().tween_method(func(v: float) -> void:
				_flip = v
				queue_redraw(), 0.0, 1.0, Fx.d(0.28))
	_prev = s.b.duplicate()
	_s = s
	queue_redraw()


func _z() -> int:
	return int(_s.get("z", 8))


func _cell_at(p: Vector2) -> int:
	if not _board.has_point(p):
		return -1
	var cs := _board.size.x / _z()
	return int((p.y - _board.position.y) / cs) * _z() + int((p.x - _board.position.x) / cs)


func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and enabled and not _s.is_empty():
		var i := _cell_at(mb.position)
		if i >= 0 and not _game.flips(_s.b, i, _my + 1).is_empty():
			act.emit(i)


func _draw() -> void:
	if _s.is_empty():
		return
	var z := _z()
	var cs := _board.size.x / z
	Ui.rrect(self, _board.grow(cs * 0.12), Color("e9e7f7"), cs * 0.3)
	Ui.rrect(self, _board, Color("c9ecdc"), cs * 0.2)
	for i in z:
		for j in z:
			var r := Rect2(_board.position + Vector2(j, i) * cs, Vector2(cs, cs)).grow(-2.0)
			Ui.rrect(self, r, Color("b6e2cd") if (i + j) % 2 == 0 else Color("c9ecdc"), cs * 0.1)
	var legal: Array = _game.legal(_s.b, _my + 1) if enabled and _my >= 0 and int(_s.dots) == 1 else []
	for i in z * z:
		var c := _board.position + Vector2(i % z + 0.5, i / z + 0.5) * cs
		var v := int(_s.b[i])
		if v != 0:
			var col: Color = color_of(v - 1)
			if _flipped.has(i) and _flip < 1.0:
				var old: Color = color_of(int(_flipped[i]) - 1)
				var sx := maxf(absf(cos(PI * _flip)), 0.06)
				var pts := PackedVector2Array()
				for k in 28:
					var an := TAU * k / 28.0
					pts.append(c + Vector2(cos(an) * cs * 0.4 * sx, sin(an) * cs * 0.4))
				draw_colored_polygon(pts, (old if _flip < 0.5 else col).darkened(0.15))
			else:
				Art.marble(self, c, cs * 0.4, col)
			if i == int(_s.last):
				draw_arc(c, cs * 0.46, 0.0, TAU, 32, Color(1, 1, 1, 0.9), 4.0, true)
		elif legal.has(i):
			Art.circle(self, c, cs * 0.11, Color(Pal.INK, 0.32))
	var note := ""
	if int(_s.ps) >= 0 and int(_s.w) == -2:
		note = "%s had no move and passed" % name_of(int(_s.ps)) if int(_s.ps) != _my else "You had no move: passed"
	if note != "":
		Ui.text_centered(self, Ui.REG, note, Vector2(size.x * 0.5, _board.end.y + 32.0), 24, Pal.MUTED)
