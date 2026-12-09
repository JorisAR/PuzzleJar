extends GameScreen
## Drag one continuous thread through every square, meeting the beads in order.

const C0 := Color("4a8ff5")
const C1 := Color("8e6bf7")

var n := 4
var solution: Array[int] = []
var beads := {}
var walls := {}
var bead_count := 4
var path: Array[int] = []
var board: Board
var _fill := PackedFloat32Array()     # per cell, animated visited amount
var _bead_s := {}                     # per bead cell, animated scale
var _head := Vector2.ZERO             # animated thread tip
var _holding := false
var _history: Array = []
var _before_drag: Array[int] = []
var _bump := Vector2.ZERO             # nudge when a move is refused
var _refused := -1
var _wave := -1.0
var _time := 0.0


class Board:
	extends Control
	var game: Control

	func _gui_input(e: InputEvent) -> void:
		game._board_input(e)

	func _draw() -> void:
		game._draw_board(self)


func _setup() -> void:
	rule = "Fill every square. Meet the beads in order."
	board = Board.new()
	board.game = self
	play.add_child(board)


func _start() -> void:
	var d := ThreadGen.make(diff, rng(), rules())
	n = d.n
	solution.assign(d.path)
	beads = d.beads
	walls = d.walls
	bead_count = d.count
	path = [solution[0]]
	_history.clear()
	_wave = -1.0
	_fill.resize(n * n)
	_fill.fill(0.0)
	_bead_s.clear()
	for c: int in beads:
		_bead_s[c] = 0.0
	_layout_play()
	_head = _center(path[0])
	Fx.pop_in(board, 0.0, 0.85, 0.4)
	var t := create_tween()
	for i in range(1, bead_count + 1):
		for c: int in beads:
			if beads[c] == i:
				var cell := c
				t.tween_callback(_pop_bead.bind(cell, 0.0))
				t.tween_interval(Fx.d(0.05))


func _pop_bead(cell: int, from: float) -> void:
	create_tween().tween_method(func(v: float) -> void: _bead_s[cell] = v, from, 1.0, Fx.d(0.4)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _state() -> Variant:
	return path.duplicate()


func _resume(s: Variant) -> void:
	path.assign(s)
	_head = _center(path.back())


func _undo_stack() -> Variant:
	return _history


func _options() -> Array[Dictionary]:
	return [
		Rules.row("n", "Board size", ["Auto", "4", "5", "6", "7", "8", "10"], [null, 4, 5, 6, 7, 8, 10]),
		Rules.row("wall_k", "Walls", ["Auto", "None", "Some", "Lots", "Maze"], [null, 0.0, 0.8, 1.8, 3.2]),
		Rules.row("bead_k", "Beads", ["Few", "Auto", "Many", "Fewest"], [0.6, null, 1.8, 0.25], 1),
	]


func _describe(d: int) -> String:
	var p := ThreadGen.params(d, rules())
	return "%d × %d%s" % [p.n, p.n, "" if p.walls == 0 else ", %d walls" % p.walls]


func _layout_play() -> void:
	var s := minf(play.size.x, play.size.y - 10.0)
	board.size = Vector2(s, s)
	board.position = (play.size - board.size) * 0.5 - Vector2(0, minf(24.0, (play.size.y - s) * 0.2))
	if not path.is_empty():
		_head = _center(path.back())


func _pad() -> float:
	return 22.0

func _u() -> float:
	return (board.size.x - _pad() * 2.0) / n

func _center(c: int) -> Vector2:
	return Vector2(_pad(), _pad()) + Vector2(c % n + 0.5, floori(float(c) / n) + 0.5) * _u()

func _cell_at(p: Vector2) -> int:
	var q := (p - Vector2(_pad(), _pad())) / _u()
	if q.x < 0 or q.y < 0 or q.x >= n or q.y >= n:
		return -1
	return int(q.y) * n + int(q.x)


func _board_input(e: InputEvent) -> void:
	if over or path.is_empty():
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var c := _cell_at(e.position)
			if c == -1:
				return
			_before_drag = path.duplicate()
			_holding = true
			var at := path.find(c)
			if at >= 0:
				_truncate(at)
			else:
				_drag_to(c)
		elif _holding:
			_holding = false
			if path != _before_drag:
				_history.append(_before_drag)
	elif e is InputEventMouseMotion and _holding:
		# clamp so a thumb sliding off the edge keeps drawing along it
		var lim := board.size.x - _pad() - 1.0
		var c := _cell_at(e.position.clamp(Vector2.ONE * (_pad() + 1.0), Vector2.ONE * lim))
		if c >= 0 and c != path.back():
			_drag_to(c)


## Walk toward the target one square at a time so fast swipes don't skip.
func _drag_to(target: int) -> void:
	for guard in n * 2:
		var h: int = path.back()
		if h == target or over:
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


func _next_bead() -> int:
	var best := 0
	for c in path:
		if beads.has(c):
			best = maxi(best, beads[c])
	return best + 1


func _can(c: int) -> bool:
	if c < 0 or c >= n * n or path.has(c) or not ThreadGen.adjacent(n, path.back(), c):
		return false
	if walls.has(ThreadGen.edge(path.back(), c)):
		return false
	if beads.has(c):
		if beads[c] != _next_bead():
			return false
		if beads[c] == bead_count and path.size() < n * n - 1:
			return false
	return true


func _step(c: int) -> bool:
	if not _can(c):
		return false
	_refused = -1
	path.append(c)
	if beads.has(c):
		_pop_bead(c, 1.5)
		Sfx.note(beads[c] - 1, -2.0)
		Save.buzz(14)
	else:
		Sfx.play("tap", 0.8 + 0.8 * path.size() / (n * n), -7.0)
		Save.buzz(5)
	if path.size() == n * n:
		_holding = false
		_wave = 0.0
		win(1.0)
	return true


func _refuse(c: int) -> void:
	if c == _refused:
		return
	_refused = c
	var dir := (_center(c) - _center(path.back())).normalized() if c >= 0 and c < n * n else Vector2.ZERO
	create_tween().tween_property(self, "_bump", Vector2.ZERO, Fx.d(0.35)).from(dir * _u() * 0.16).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if c >= 0 and c < n * n and beads.has(c) and not path.has(c):
		_pop_bead(c, 0.7)
		if beads[c] == bead_count and beads[c] == _next_bead():
			toast("Fill the other squares first")
		else:
			toast("Bead %d comes next" % _next_bead())
		Sfx.play("bad", 1.4, -8.0)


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


## Snap back to the last point we agree with the stored solution, then add three squares.
func _on_hint() -> void:
	count_hint()
	_history.append(path.duplicate())
	var k := 0
	while k < path.size() and path[k] == solution[k]:
		k += 1
	path.resize(k)
	for i in 3:
		if path.size() < n * n and not over:
			_step(solution[path.size()])


func _process(dt: float) -> void:
	super(dt)
	if path.is_empty():
		return
	_time += dt
	if _wave >= 0.0:
		_wave += dt
	var on := {}
	for c in path:
		on[c] = true
	for i in _fill.size():
		_fill[i] = lerpf(_fill[i], 1.0 if on.has(i) else 0.0, Fx.damp(14.0, dt))
	_head = _head.lerp(_center(path.back()), Fx.damp(26.0, dt))
	if Fx.lively():
		board.queue_redraw()


func _col(i: int) -> Color:
	return C0.lerp(C1, float(i) / maxf(1.0, n * n - 1.0))


func _draw_board(ci: Control) -> void:
	Ui.rrect(ci, Rect2(Vector2(0, 8), ci.size), Color("cfdcf5"), 34)
	Ui.rrect(ci, Rect2(Vector2.ZERO, ci.size), Color.WHITE, 34)
	if path.is_empty():
		return
	var u := _u()
	for c in n * n:
		var f := _fill[c]
		var ctr := _center(c)
		var g := u * 0.45
		Ui.rrect(ci, Rect2(ctr - Vector2(g, g), Vector2(g, g) * 2.0), Color("edf2fc").lerp(Color("d5e2fd"), snappedf(f, 0.1)), u * 0.2)
		if f < 0.95:
			Art.circle(ci, ctr, u * 0.055 * (1.0 - f), Color("b9c8e8"))
	# walls
	for w: Vector2i in walls:
		var a := _center(w.x)
		var b := _center(w.y)
		var m := (a + b) * 0.5
		var along := (b - a).orthogonal().normalized() * u * 0.4
		ci.draw_line(m - along, m + along, Pal.INK, u * 0.085, true)
		Art.circle(ci, m - along, u * 0.0425, Pal.INK)
		Art.circle(ci, m + along, u * 0.0425, Pal.INK)
	# thread
	var tw := u * 0.36
	for i in path.size():
		var col := _col(i)
		if _wave >= 0.0: # a glint runs down the finished thread
			col = col.lightened(0.75 * maxf(0.0, 1.0 - absf(_wave * 26.0 - i) / 3.5))
		var p := _center(path[i])
		if i == path.size() - 1:
			break
		var e := _center(path[i + 1])
		if i + 1 == path.size() - 1:
			e = _head + _bump
		ci.draw_line(p, e, col, tw, true)
		Art.circle(ci, p, tw * 0.5, col)
		Art.circle(ci, e, tw * 0.5, col)
	var tip := _head + _bump if path.size() > 1 else _center(path[0]) + _bump
	var pulse := 1.0 + 0.05 * sin(_time * 4.0)
	Art.circle(ci, tip, tw * 0.5, _col(path.size() - 1))
	if not over:
		Art.circle(ci, tip, u * 0.34 * pulse, Color(_col(path.size() - 1), 0.22))
		Art.circle(ci, tip, u * 0.1, Color.WHITE)
	# beads
	for c: int in beads:
		var s: float = _bead_s.get(c, 1.0)
		if s <= 0.01:
			continue
		var hit := path.has(c)
		var r := u * 0.29 * s
		var ctr2 := _center(c)
		Art.circle(ci, ctr2 + Vector2(0, r * 0.12), r, Pal.INK.darkened(0.3) if not hit else _col(path.find(c)).darkened(0.25))
		Art.circle(ci, ctr2, r, Pal.INK if not hit else Color.WHITE)
		Ui.text_centered(ci, Ui.BOLD, str(beads[c]), ctr2, int(r * 1.1), Color.WHITE if not hit else _col(path.find(c)).darkened(0.15))
