extends GameScreen
## Draw one thread through every square from the star. Read along it, it spells the words.

const WORD_COLS: Array[Color] = [Color("ff8a5c"), Color("4d9bff"), Color("37c98b"), Color("a66bff"), Color("ffc53d"), Color("ff6fa8")]

var b := {}
var n := 4
var path: Array[int] = []
var canvas: WordArt.Canvas
var _board := Rect2()
var _chips: Array[Rect2] = []
var _starts: Array[int] = []      # where each word starts along the path
var _holding := false
var _before: Array[int] = []
var _history: Array = []
var _head := Vector2.ZERO
var _bump := Vector2.ZERO
var _refused := -1
var _wave := -1.0
var _time := 0.0


func _setup() -> void:
	rule = "One thread through every square spells the words."
	canvas = WordArt.canvas(self)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("n", "Board size", ["Auto", "4", "5", "6", "7"], [null, 4, 5, 6, 7]),
		Rules.row("check", "Spell check", ["Auto", "On", "Off"], [null, true, false]),
	]


func _describe(d: int) -> String:
	var p := WThreadGen.params(d, rules())
	return "%d × %d%s" % [p.n, p.n, "" if p.check else ", no spell check"]


func _start() -> void:
	b = WThreadGen.make(diff, rng(), rules())
	n = b.n
	_starts.clear()
	var at := 0
	for L: int in b.lens:
		_starts.append(at)
		at += L
	path = [b.path[0]]
	_history.clear()
	_wave = -1.0
	_layout_play()
	_head = _center(path[0])
	Fx.pop_in(canvas, 0.0, 0.9, 0.35)


func _state() -> Variant:
	return path.duplicate()


func _resume(s: Variant) -> void:
	path.assign(s)
	_head = _center(path.back())


func _undo_stack() -> Variant:
	return _history


func _layout_play() -> void:
	canvas.position = Vector2.ZERO
	canvas.size = play.size
	if b.is_empty():
		return
	var widths: Array = []
	for L: int in b.lens:
		widths.append(L * 28.0 + 20.0)
	var f := WordArt.flow(widths, play.size.x, 44.0, 10.0)
	_chips = f.rects
	var top: float = f.height + 16.0
	var s := minf(play.size.x, play.size.y - top)
	_board = Rect2((play.size.x - s) * 0.5, top, s, s)
	if not path.is_empty():
		_head = _center(path.back())


func _pad() -> float:
	return 20.0


func _u() -> float:
	return (_board.size.x - _pad() * 2.0) / n


func _center(c: int) -> Vector2:
	return _board.position + Vector2(_pad(), _pad()) + Vector2(c % n + 0.5, floori(float(c) / n) + 0.5) * _u()


func _cell_at(p: Vector2) -> int:
	var q := (p - _board.position - Vector2(_pad(), _pad())) / _u()
	if q.x < 0 or q.y < 0 or q.x >= n or q.y >= n:
		return -1
	return int(q.y) * n + int(q.x)


## Which word the k-th square of the thread belongs to.
func _word_of(k: int) -> int:
	for i in range(_starts.size() - 1, -1, -1):
		if k >= _starts[i]:
			return i
	return 0


func _spelled(i: int) -> String:
	var s := ""
	for k in range(_starts[i], mini(_starts[i] + b.lens[i], path.size())):
		s += b.letters[path[k]]
	return s


func _board_input(e: InputEvent) -> void:
	if over or paused or path.is_empty():
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var c := _cell_at(e.position)
			if c == -1:
				return
			_before = path.duplicate()
			_holding = true
			var at := path.find(c)
			if at >= 0:
				_truncate(at)
			else:
				_drag_to(c)
		elif _holding:
			_holding = false
			if path != _before:
				_history.append(_before)
	elif e is InputEventMouseMotion and _holding:
		var lim := _board.end - Vector2.ONE * (_pad() + 1.0)
		var c := _cell_at(e.position.clamp(_board.position + Vector2.ONE * (_pad() + 1.0), lim))
		if c >= 0 and c != path.back():
			_drag_to(c)


func _drag_to(target: int) -> void:
	for guard in n * 2:
		var h: int = path.back()
		if h == target or over or not _holding:
			return
		var at := path.find(target)
		if at >= 0 and at >= path.size() - 1 - n:
			_truncate(at)
			return
		var dx := target % n - h % n
		var dy := floori(float(target) / n) - floori(float(h) / n)
		var tries: Array[int] = []
		var sx := h + signi(dx)
		var sy := h + signi(dy) * n
		if absi(dx) >= absi(dy):
			tries.append(sx)
			if dy != 0:
				tries.append(sy)
		else:
			tries.append(sy)
			if dx != 0:
				tries.append(sx)
		var moved := false
		for t in tries:
			if _step(t):
				moved = true
				break
		if not moved:
			_refuse(tries[0])
			return


func _can(c: int) -> bool:
	return c >= 0 and c < n * n and not path.has(c) and ThreadGen.adjacent(n, path.back(), c)


func _step(c: int) -> bool:
	if not _can(c):
		return false
	var k := path.size()
	var wi := _word_of(k)
	var so_far: String = _spelled(wi) + b.letters[c]
	if b.check and so_far.length() >= 2 and not Words.has_prefix(so_far, b.lens[wi]):
		_refuse(c, "No %d-letter word starts %s" % [b.lens[wi], so_far.to_upper()])
		return true  # refused on purpose: stop the drag here
	_refused = -1
	path.append(c)
	var done: bool = k + 1 == _starts[wi] + b.lens[wi]
	if done and Words.is_word(_spelled(wi)):
		Sfx.note(wi + 1, -3.0)
		Save.buzz(14)
	elif done:
		Sfx.play("bad", 1.3, -9.0)
	else:
		Sfx.play("tap", 0.8 + 0.8 * path.size() / (n * n), -7.0)
		Save.buzz(5)
	if path.size() == n * n:
		_holding = false
		_finish()
	return true


func _finish() -> void:
	var bad: Array[String] = []
	for i in b.lens.size():
		if not Words.is_word(_spelled(i)):
			bad.append(_spelled(i).to_upper())
	if bad.is_empty():
		_wave = 0.0
		win(1.0)
	else:
		toast("%s %s not a word" % [", ".join(bad), "is" if bad.size() == 1 else "are"], 2.2)


func _refuse(c: int, why := "") -> void:
	if c == _refused:
		return
	_refused = c
	var ok := c >= 0 and c < n * n
	var dir := (_center(c) - _center(path.back())).normalized() if ok else Vector2.ZERO
	create_tween().tween_property(self, "_bump", Vector2.ZERO, Fx.d(0.35)).from(dir * _u() * 0.16).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if why != "":
		toast(why)
		Sfx.play("bad", 1.4, -8.0)
		_holding = false
		if path != _before:
			_history.append(_before)


func _truncate(at: int) -> void:
	if at >= path.size() - 1:
		return
	path.resize(at + 1)
	_refused = -1
	Sfx.play("tap", 0.7, -5.0)


func _on_undo() -> void:
	if _history.is_empty():
		Fx.shake(_tool_btns[0], 2.0)
		return
	path.assign(_history.pop_back())


func _on_restart() -> void:
	if path.size() > 1:
		_history.append(path.duplicate())
	_truncate(0)


## Back to where we agree with our thread, then lay one more word.
func _on_hint() -> void:
	count_hint()
	_history.append(path.duplicate())
	var k := 0
	while k < path.size() and path[k] == b.path[k]:
		k += 1
	path.resize(k)
	var wi := _word_of(k)
	var to: int = _starts[wi] + b.lens[wi]
	while path.size() < to and not over:
		path.append(b.path[path.size()])
	Sfx.play("clink")
	if path.size() == n * n:
		_finish()


func _process(dt: float) -> void:
	super(dt)
	if path.is_empty():
		return
	_time += dt
	if _wave >= 0.0:
		_wave += dt
	_head = _head.lerp(_center(path.back()), Fx.damp(26.0, dt))
	if Fx.lively():
		canvas.queue_redraw()


func _draw_board(ci: Control) -> void:
	if b.is_empty() or path.is_empty():
		return
	# word slots
	for i in b.lens.size():
		var r := _chips[i]
		var L: int = b.lens[i]
		var s := _spelled(i) if path.size() > _starts[i] else ""
		var done := s.length() == L
		var good := done and Words.is_word(s)
		var col: Color = WORD_COLS[i % WORD_COLS.size()]
		Ui.rrect(ci, r, col if good else (Color(Pal.BAD, 0.25) if done else Color.WHITE), 14)
		var cw := (r.size.x - 20.0) / L
		for j in L:
			var cc := Vector2(r.position.x + 10.0 + (j + 0.5) * cw, r.get_center().y)
			if j < s.length():
				Ui.text_centered(ci, Ui.BOLD, s[j].to_upper(), cc, 23, Color.WHITE if good else col.darkened(0.25))
			else:
				ci.draw_line(cc + Vector2(-cw * 0.3, 10), cc + Vector2(cw * 0.3, 10), Color(Pal.MUTED, 0.6), 3.0)
	# board
	Ui.rrect(ci, Rect2(_board.position + Vector2(0, 8), _board.size), accent.darkened(0.25), 32)
	Ui.rrect(ci, _board, Color.WHITE, 32)
	var u := _u()
	var on := {}
	for k in path.size():
		on[path[k]] = k
	for c in n * n:
		var ctr := _center(c)
		var g := u * 0.45
		var col := Color("f1eefc")
		if on.has(c):
			col = Color(WORD_COLS[_word_of(on[c]) % WORD_COLS.size()]).lightened(0.72)
		Ui.rrect(ci, Rect2(ctr - Vector2(g, g), Vector2(g, g) * 2.0), col, u * 0.2)
	# thread
	var tw := u * 0.2
	for k in path.size() - 1:
		var a := _center(path[k])
		var e := _center(path[k + 1])
		if k + 1 == path.size() - 1:
			e = _head + _bump
		var col: Color = WORD_COLS[_word_of(k + 1) % WORD_COLS.size()]
		if _word_of(k) != _word_of(k + 1):
			col = Color(Pal.MUTED, 0.35)  # a light join between words
		if _wave >= 0.0:
			col = col.lightened(0.7 * maxf(0.0, 1.0 - absf(_wave * 26.0 - k) / 3.5))
		ci.draw_line(a, e, col, tw, true)
		Art.circle(ci, a, tw * 0.5, col)
		Art.circle(ci, e, tw * 0.5, col)
	# start star and (on easy boards) the end
	var st := _center(b.path[0])
	_star(ci, st + Vector2(-u * 0.3, -u * 0.3), u * 0.13, Color("ffc53d"))
	if b.ends:
		var en := _center(b.path.back())
		Art.circle(ci, en + Vector2(u * 0.3, -u * 0.3), u * 0.09, Pal.INK)
	# letters
	for c in n * n:
		var ink_c := Pal.INK
		if on.has(c):
			ink_c = Color(WORD_COLS[_word_of(on[c]) % WORD_COLS.size()]).darkened(0.35)
		Ui.text_centered(ci, Ui.BOLD, b.letters[c].to_upper(), _center(c), int(u * 0.46), ink_c)
	if not over:
		var pulse := 1.0 + 0.06 * sin(_time * 4.0)
		var tip := _head + _bump if path.size() > 1 else _center(path[0]) + _bump
		Art.circle(ci, tip, u * 0.42 * pulse, Color(accent, 0.18))


func _star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.UP.rotated(i * PI / 5.0) * (r if i % 2 == 0 else r * 0.45))
	ci.draw_colored_polygon(pts, col)
