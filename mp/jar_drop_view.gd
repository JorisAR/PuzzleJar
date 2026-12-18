class_name JarDropView
extends MpView
## Draws the jar and turns a tap on a column into a move.

var _s: Dictionary = {}
var _my := -1
var _hover := -1
var _fall_cell := -1
var _fall := 1.0
var _win := 0.0
var _cell := 80.0
var _board := Rect2()


func _ready() -> void:
	resized.connect(_fit)
	_fit()


func show_state(s: Dictionary, my_seat: int, last: Variant) -> void:
	_s = s
	_my = my_seat
	if last is Array and last.size() == 2 and not s.is_empty():
		var col := int(last[1])
		for r in JarDrop.ROWS:
			if int(s.b[r * JarDrop.COLS + col]) != 0:
				_fall_cell = r * JarDrop.COLS + col
				break
		_fall = 0.0
		var t := create_tween()
		t.tween_method(func(v: float) -> void:
			_fall = v
			queue_redraw(), 0.0, 1.0, Fx.d(0.1 + 0.055 * (_fall_cell / JarDrop.COLS + 1))).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		_fall = 1.0
	_win = 0.0
	if not s.is_empty() and int(s.w) >= 0:
		create_tween().tween_method(func(v: float) -> void:
			_win = v
			queue_redraw(), 0.0, 1.0, 0.9).set_delay(Fx.d(0.5))
	queue_redraw()


func _fit() -> void:
	var w := minf(size.x, size.y * 7.0 / 7.6)
	_cell = floorf(w / 7.0)
	var bw := _cell * 7.0
	_board = Rect2((size.x - bw) * 0.5, _cell * 1.05 + (size.y - _cell * 7.6) * 0.5, bw, _cell * 6.0)
	queue_redraw()


func _col_at(p: Vector2) -> int:
	if p.x < _board.position.x or p.x >= _board.end.x:
		return -1
	return int((p.x - _board.position.x) / _cell)


func _gui_input(e: InputEvent) -> void:
	var mm := e as InputEventMouseMotion
	if mm:
		_hover = _col_at(mm.position)
		queue_redraw()
	var mb := e as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
		var c := _col_at(mb.position)
		if c >= 0 and enabled and not _s.is_empty() and int(_s.b[c]) == 0:
			act.emit(c)
		_hover = -1
		queue_redraw()


func _draw() -> void:
	if _s.is_empty():
		return
	var mine := _my in [0, 1]
	Ui.rrect(self, _board.grow(_cell * 0.12), Color("e9e7f7"), _cell * 0.3)
	Ui.rrect(self, _board.grow(_cell * 0.12).grow(-3.0), Color("f7f6fd"), _cell * 0.28)
	var line: Array = _s.line
	for r in JarDrop.ROWS:
		for c in JarDrop.COLS:
			var i := r * JarDrop.COLS + c
			var ctr := _board.position + Vector2((c + 0.5) * _cell, (r + 0.5) * _cell)
			Art.circle(self, ctr, _cell * 0.4, Color("e3e1f0"))
			var v := int(_s.b[i])
			if v == 0:
				continue
			var p := ctr
			if i == _fall_cell and _fall < 1.0:
				p.y = lerpf(_board.position.y - _cell * 0.6, ctr.y, _fall)
			var col: Color = Pal.CANDY[(v - 1) % Pal.CANDY.size()]
			Art.marble(self, p, _cell * 0.4, col)
			if line.has(i):
				Art.circle(self, p, _cell * 0.4, Color(1, 1, 1, 0.6 * _win))
	if enabled and mine and _hover >= 0 and int(_s.b[_hover]) == 0:
		var col: Color = Pal.CANDY[_my % Pal.CANDY.size()]
		Art.marble(self, Vector2(_board.position.x + (_hover + 0.5) * _cell, _board.position.y - _cell * 0.6), _cell * 0.4, Color(col, 0.7))
	elif enabled and mine:
		# no hover on touch screens: show who is up with a nudge over the board
		var col: Color = Pal.CANDY[_my % Pal.CANDY.size()]
		Art.marble(self, Vector2(_board.get_center().x, _board.position.y - _cell * 0.6), _cell * 0.3, Color(col, 0.55))
