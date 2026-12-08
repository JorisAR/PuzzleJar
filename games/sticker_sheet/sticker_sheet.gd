extends GameScreen
@warning_ignore_start("integer_division")
## Nonogram. Each clue counts the runs of filled squares in its row or column.
## Drag along a row or column to paint. The toggle under the board swaps fill / cross
## (right-click crosses too). Solving it peels off a coloured sticker.

enum { EMPTY, FILL, CROSS }

const PAPER := Color("f6f4fc")
const FILL_COL := Color("4b3f8f")

var w := 5
var h := 5
var sol := PackedInt32Array()
var pic := {}
var rows: Array = []
var cols: Array = []
var state := PackedByteArray()
var locked := {}
var done_r := PackedByteArray()
var done_c := PackedByteArray()
var board: Board
var toggle: ModeToggle
var mode := FILL
var show_bad := false
var auto_cross := false
var _undo: Array[PackedByteArray] = []
var _press := -1
var _target := FILL
var _paint_as := FILL
var _axis := -1
var _before := PackedByteArray()


class Board:
	extends Control
	var g: Variant
	var u := 40.0
	var grid := Vector2.ZERO
	var pop := PackedFloat32Array()
	var bad := PackedFloat32Array()
	var rt := 0.0: # sticker reveal, 0..1
		set(v):
			rt = v
			queue_redraw()
	var focus := Vector2i(-1, -1)

	func _gui_input(e: InputEvent) -> void:
		g._board_input(e)

	func _process(dt: float) -> void:
		var busy := false
		for i in pop.size():
			if pop[i] > 0.0:
				pop[i] = maxf(0.0, pop[i] - dt * 6.0)
				busy = true
			if bad[i] > 0.0:
				bad[i] = maxf(0.0, bad[i] - dt * 1.2)
				busy = true
		if busy:
			queue_redraw()

	func reveal_at(x: int, y: int) -> float:
		var spread := 1.6
		var q := float(x + y) / maxf(1.0, g.w + g.h - 2)
		return clampf(rt * (1.0 + spread) - q * spread, 0.0, 1.0) if rt > 0.0 else 0.0

	func _draw() -> void:
		if g.sol.is_empty() or g.cols.size() != g.w:
			return
		var w: int = g.w
		var h: int = g.h
		Ui.rrect(self, Rect2(Vector2(0, 8), size), Color("ddd5f3"), 30)
		Ui.rrect(self, Rect2(Vector2.ZERO, size), Color.WHITE, 30)
		var gw := Vector2(w, h) * u
		var fade := 1.0 - clampf(rt * 2.0, 0.0, 1.0)
		# clues
		var cu := u * 0.62
		var fs := int(clampf(u * 0.5, 14.0, 30.0))
		for x in w:
			var cl: PackedInt32Array = g.cols[x]
			var col := Color(Pal.MUTED, 0.35 * fade) if g.done_c[x] else Color(Pal.INK, fade)
			if focus.x == x and fade > 0.0:
				Ui.rrect(self, Rect2(grid.x + x * u + 2, 6, u - 4, grid.y - 8), Color(g.accent, 0.12), u * 0.25)
			var items: Array = Array(cl) if not cl.is_empty() else [0]
			for k in items.size():
				var cy := grid.y - (items.size() - k) * cu - 2.0
				Ui.text_centered(self, Ui.BOLD, str(items[k]), Vector2(grid.x + (x + 0.5) * u, cy + cu * 0.5), fs, col)
		for y in h:
			var cl: PackedInt32Array = g.rows[y]
			var col := Color(Pal.MUTED, 0.35 * fade) if g.done_r[y] else Color(Pal.INK, fade)
			if focus.y == y and fade > 0.0:
				Ui.rrect(self, Rect2(6, grid.y + y * u + 2, grid.x - 8, u - 4), Color(g.accent, 0.12), u * 0.25)
			var items: Array = Array(cl) if not cl.is_empty() else [0]
			for k in items.size():
				var cx := grid.x - (items.size() - k) * cu - 4.0
				Ui.text_centered(self, Ui.BOLD, str(items[k]), Vector2(cx + cu * 0.5, grid.y + (y + 0.5) * u), fs, col)
		# paper
		draw_rect(Rect2(grid, gw), PAPER.lerp(Color.WHITE, 1.0 - fade))
		if focus.x >= 0 and fade > 0.0:
			draw_rect(Rect2(grid + Vector2(focus.x * u, 0), Vector2(u, gw.y)), Color(g.accent, 0.08))
			draw_rect(Rect2(grid + Vector2(0, focus.y * u), Vector2(gw.x, u)), Color(g.accent, 0.08))
		# cells
		for i in w * h:
			var x := i % w
			var y := i / w
			var r := Rect2(grid + Vector2(x, y) * u, Vector2(u, u))
			var s: int = g.state[i]
			var k := reveal_at(x, y)
			var wrong := false
			if g.show_bad:
				wrong = (s == FILL and g.sol[i] == 0) or (s == CROSS and g.sol[i] == 1)
			if k > 0.0:
				var v: int = g.pic.idx[i]
				var pc: Color = g.pic.colors[v] if v >= 0 else (Pal.INK if v == -2 else Color.WHITE)
				var from := FILL_COL if s == FILL else Color.WHITE
				var grow := 1.0 + sin(k * PI) * 0.18
				var rr := Rect2(r.get_center() - r.size * 0.5 * grow, r.size * grow)
				draw_rect(rr.grow(0.5), from.lerp(pc, k))
				continue
			if s == FILL:
				var sc := 0.86 + pop[i] * 0.2
				var rr := Rect2(r.get_center() - r.size * 0.5 * sc, r.size * sc)
				Ui.rrect(self, rr, Pal.BAD if wrong else FILL_COL, u * 0.12)
				if g.locked.has(i):
					Art.circle(self, rr.get_center(), u * 0.08, Color(1, 1, 1, 0.55))
			elif s == CROSS:
				var hh := u * (0.16 + pop[i] * 0.06)
				var c := r.get_center()
				var cc := Pal.BAD if wrong else Color(Pal.MUTED, 0.75 if not g.locked.has(i) else 0.45)
				draw_line(c - Vector2(hh, hh), c + Vector2(hh, hh), cc, u * 0.07, true)
				draw_line(c - Vector2(hh, -hh), c + Vector2(hh, -hh), cc, u * 0.07, true)
			if bad[i] > 0.0:
				draw_rect(r, Color(Pal.BAD, bad[i] * 0.5))
		# grid lines
		if fade > 0.0:
			for x in w + 1:
				var thick := x % 5 == 0 or x == w
				draw_line(grid + Vector2(x * u, 0), grid + Vector2(x * u, gw.y), Color(Pal.INK if thick else Pal.LINE, (0.55 if thick else 1.0) * fade), 2.5 if thick else 1.0)
			for y in h + 1:
				var thick := y % 5 == 0 or y == h
				draw_line(grid + Vector2(0, y * u), grid + Vector2(gw.x, y * u), Color(Pal.INK if thick else Pal.LINE, (0.55 if thick else 1.0) * fade), 2.5 if thick else 1.0)


class ModeToggle:
	extends Control
	signal flipped
	var mode := FILL
	var accent := Pal.BRAND
	var k := 0.0:
		set(v):
			k = v
			queue_redraw()

	func set_mode(m: int) -> void:
		mode = m
		var t := Fx._tw(self, "k")
		t.tween_property(self, "k", 0.0 if m == FILL else 1.0, Fx.d(0.22)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			flipped.emit()
			accept_event()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		Ui.rrect(self, Rect2(0, 5, size.x, size.y), Pal.LINE.darkened(0.08), size.y * 0.5)
		Ui.rrect(self, r, Pal.CARD, size.y * 0.5)
		var half := size.x * 0.5
		var knob := Rect2(6 + k * half, 6, half - 12, size.y - 12)
		Ui.rrect(self, knob, accent, knob.size.y * 0.5)
		for i in 2:
			var c := Vector2(half * (i + 0.5), size.y * 0.5)
			var on := (i == 0 and mode == FILL) or (i == 1 and mode == CROSS)
			var col := Color.WHITE if on else Pal.MUTED
			var ic := c - Vector2(48, 0)
			var s := size.y * 0.16
			if i == 0:
				Ui.rrect(self, Rect2(ic - Vector2(s, s), Vector2(s, s) * 2.0), col, s * 0.35)
			else:
				draw_line(ic - Vector2(s, s), ic + Vector2(s, s), col, 5.0, true)
				draw_line(ic - Vector2(s, -s), ic + Vector2(s, -s), col, 5.0, true)
			draw_string(Ui.BOLD, c + Vector2(-26, 9), ["Fill", "Cross"][i], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, col)


func _setup() -> void:
	rule = "Clues count the filled runs in each line."
	board = Board.new()
	board.g = self
	play.add_child(board)
	toggle = ModeToggle.new()
	toggle.accent = accent
	toggle.flipped.connect(func() -> void:
		mode = CROSS if mode == FILL else FILL
		toggle.set_mode(mode)
		Sfx.play("tap", 1.1 if mode == FILL else 0.9)
		Fx.punch(toggle, 0.06))
	play.add_child(toggle)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("pics", "Pictures", ["Auto", "Critters", "Treats"], ["auto", "critter", "art"]),
		Rules.row("n", "Critter size", ["Auto", "5", "8", "10", "13", "15", "20"], [0, 5, 8, 10, 13, 15, 20]),
		Rules.row("bad", "Point out mistakes", ["Off", "On"], [false, true]),
		Rules.row("auto", "Cross out finished lines", ["Off", "On"], [false, true]),
	]


func _describe(d: int) -> String:
	var o := rules()
	if Nono.uses_art(d, o.get("pics", "auto")):
		return "A treat, about 12 × 12"
	var n: int = o.get("n", 0)
	if n <= 0:
		n = Nono.size_for(d)
	return "%d × %d critter" % [n, n]


func _start() -> void:
	_undo.clear()
	locked.clear()
	var o := rules()
	show_bad = o.get("bad", false)
	auto_cross = o.get("auto", false)
	var b: Dictionary = await Nono.make(diff, rng(), o.get("pics", "auto"), o.get("n", 0), self)
	if not is_inside_tree():
		return
	w = b.w
	h = b.h
	sol = b.sol
	pic = b.pic
	rows = b.rows
	cols = b.cols
	state.resize(w * h)
	state.fill(EMPTY)
	for c: int in b.givens:
		locked[c] = true
		state[c] = FILL if sol[c] == 1 else CROSS
	board.pop.resize(w * h)
	board.pop.fill(0.0)
	board.bad.resize(w * h)
	board.bad.fill(0.0)
	board.rt = 0.0
	board.focus = Vector2i(-1, -1)
	mode = FILL
	toggle.mode = FILL
	toggle.k = 0.0
	_check(false)
	_layout_play()
	Fx.pop_in(board, 0.0, 0.9, 0.35)
	Fx.pop_in(toggle, 0.15, 0.6, 0.3)


func _state() -> Variant:
	return [state, locked.keys()]


func _resume(s: Variant) -> void:
	state = (s[0] as PackedByteArray).duplicate()
	for c: int in s[1]:
		locked[c] = true
	_check(false)


func _undo_stack() -> Variant:
	return _undo


func _layout_play() -> void:
	if sol.is_empty():
		return
	var rc := 1
	var cc := 1
	for r: PackedInt32Array in rows:
		rc = maxi(rc, r.size())
	for c: PackedInt32Array in cols:
		cc = maxi(cc, c.size())
	var bar := 100.0
	var pad := 16.0
	var u := minf((play.size.x - pad * 2.0) / (w + rc * 0.62), (play.size.y - bar - pad * 2.0 - 10.0) / (h + cc * 0.62))
	u = minf(u, 72.0)
	board.u = u
	board.size = Vector2(pad * 2.0 + (w + rc * 0.62) * u, pad * 2.0 + (h + cc * 0.62) * u)
	board.position = Vector2((play.size.x - board.size.x) * 0.5, maxf(0.0, (play.size.y - bar - board.size.y) * 0.5 - 10.0))
	board.grid = Vector2(pad + rc * 0.62 * u, pad + cc * 0.62 * u)
	board.pivot_offset = board.size * 0.5
	toggle.size = Vector2(320, 76)
	toggle.position = Vector2((play.size.x - 320.0) * 0.5, board.position.y + board.size.y + 20.0)
	toggle.pivot_offset = toggle.size * 0.5
	board.queue_redraw()


func _cell_at(p: Vector2, clamp_it := false) -> Vector2i:
	var q := (p - board.grid) / board.u
	var c := Vector2i(floori(q.x), floori(q.y))
	if clamp_it:
		return c.clamp(Vector2i.ZERO, Vector2i(w - 1, h - 1))
	if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
		return Vector2i(-1, -1)
	return c


func _board_input(e: InputEvent) -> void:
	if over or paused:
		return
	if e is InputEventMouseButton and (e.button_index == MOUSE_BUTTON_LEFT or e.button_index == MOUSE_BUTTON_RIGHT):
		if e.pressed:
			if _press >= 0:
				return
			var c := _cell_at(e.position)
			if c.x < 0:
				return
			_press = c.y * w + c.x
			_axis = -1
			_before = state.duplicate()
			_paint_as = CROSS if e.button_index == MOUSE_BUTTON_RIGHT else mode
			_target = EMPTY if state[_press] == _paint_as else _paint_as
			board.focus = c
			_paint_to(c)
		elif _press >= 0:
			_press = -1
			board.focus = Vector2i(-1, -1)
			board.queue_redraw()
			if state != _before:
				_undo.append(_before)
				_check(true)
	elif e is InputEventMouseMotion and _press >= 0:
		var c := _cell_at(e.position, true)
		var s := Vector2i(_press % w, _press / w)
		if _axis < 0 and c != s:
			_axis = 0 if absi(c.x - s.x) >= absi(c.y - s.y) else 1
		if _axis == 0:
			c.y = s.y
		elif _axis == 1:
			c.x = s.x
		if c != board.focus:
			board.focus = c
			_paint_to(c)


## Paint from the pressed square to `c` (same row or column), undoing anything
## this stroke painted beyond it.
func _paint_to(c: Vector2i) -> void:
	var s := Vector2i(_press % w, _press / w)
	var line: Array[int] = []
	if _axis == 1:
		for y in h:
			line.append(y * w + s.x)
	else:
		for x in w:
			line.append(s.y * w + x)
	var a := mini(s.x, c.x) if _axis != 1 else mini(s.y, c.y)
	var b := maxi(s.x, c.x) if _axis != 1 else maxi(s.y, c.y)
	var changed := 0
	for i in line:
		var along := i % w if _axis != 1 else i / w
		var want: int = _before[i]
		if along >= a and along <= b and not locked.has(i):
			if i == _press:
				want = _target
			elif _target == EMPTY:
				want = EMPTY if _before[i] == _paint_as else _before[i]
			elif _before[i] == EMPTY:
				want = _target
		if state[i] != want:
			state[i] = want
			if want != EMPTY:
				board.pop[i] = 1.0
			changed += 1
	if changed > 0:
		Sfx.play("tap", 1.15 if _target == FILL else (0.95 if _target == CROSS else 0.8), -4.0)
		Save.buzz(6)
	elif locked.has(_press) and c == s:
		Fx.shake(board, 1.5)
	board.queue_redraw()


func _line_done(clue: PackedInt32Array, cells: Array[int]) -> bool:
	var line := PackedInt32Array()
	for i in cells:
		line.append(1 if state[i] == FILL else 0)
	return Nono.line_clue(line) == clue


func _row_cells(y: int) -> Array[int]:
	var out: Array[int] = []
	for x in w:
		out.append(y * w + x)
	return out


func _col_cells(x: int) -> Array[int]:
	var out: Array[int] = []
	for y in h:
		out.append(y * w + x)
	return out


func _check(loud: bool) -> void:
	done_r.resize(h)
	done_c.resize(w)
	var newly := 0
	for y in h:
		var d := _line_done(rows[y], _row_cells(y))
		if d and not done_r[y]:
			newly += 1
			if auto_cross and loud:
				_cross_rest(_row_cells(y))
		done_r[y] = 1 if d else 0
	for x in w:
		var d := _line_done(cols[x], _col_cells(x))
		if d and not done_c[x]:
			newly += 1
			if auto_cross and loud:
				_cross_rest(_col_cells(x))
		done_c[x] = 1 if d else 0
	board.queue_redraw()
	if loud and newly > 0:
		Sfx.note(mini(done_r.count(1) + done_c.count(1), 40) / 4, -6.0)
	if done_r.count(0) == 0 and done_c.count(0) == 0 and loud:
		_celebrate()


func _cross_rest(cells: Array[int]) -> void:
	for i in cells:
		if state[i] == EMPTY:
			state[i] = CROSS
			board.pop[i] = 1.0


func _celebrate() -> void:
	var t := create_tween()
	t.tween_property(board, "rt", 1.0, Fx.d(1.1)).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func() -> void: Fx.punch(board, 0.06, 0.5))
	for i in 5:
		get_tree().create_timer(Fx.d(0.12 + i * 0.16)).timeout.connect(Sfx.note.bind(i * 2, -4.0))
	Fx.fade(toggle, 0.0, 0.3)
	win(1.6, "%s  ·  %s in %s" % [pic.get("name", "Sticker"), Puzzle.name_of(diff), Puzzle.clock(maxi(1, roundi(elapsed)))])


func _on_undo() -> void:
	if _undo.is_empty():
		Fx.shake(_tool_btns[0], 2.0)
		return
	state = _undo.pop_back()
	_check(false)


func _on_restart() -> void:
	_undo.append(state.duplicate())
	for i in w * h:
		if not locked.has(i):
			state[i] = EMPTY
	_check(false)


func _on_hint() -> void:
	for i in w * h:
		if (state[i] == FILL and sol[i] == 0) or (state[i] == CROSS and sol[i] == 1):
			count_hint()
			_undo.append(state.duplicate())
			state[i] = EMPTY
			board.bad[i] = 1.0
			toast("That square was wrong")
			Sfx.play("bad", 1.3, -6.0)
			_check(false)
			return
	var known := PackedInt32Array()
	for i in w * h:
		known.append(1 if state[i] == FILL else (0 if state[i] == CROSS else -1))
	var got := Nono.solve(w, h, rows, cols, known)
	var pick: Array[int] = []
	for pass_i in 2:
		for i in w * h:
			if state[i] == EMPTY and (pass_i == 1 or (got.size() > i and got[i] != -1 and sol[i] == 1)):
				pick.append(i)
		if not pick.is_empty():
			break
	if pick.is_empty():
		return
	count_hint()
	var c: int = pick[0]
	_undo.append(state.duplicate())
	locked[c] = true
	state[c] = FILL if sol[c] == 1 else CROSS
	board.pop[c] = 1.0
	Sfx.play("pop", 1.2)
	_check(true)
