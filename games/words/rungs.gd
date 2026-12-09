extends GameScreen
## Climb from the top word to the bottom one, changing one letter on each rung.

const KEYS: Array[String] = ["qwertyuiop", "asdfghjkl", "zxcvbnm<"]
const FACE := Color("ffffff")
const LOCKED := Color("e9e4ff")
const INK := Color("2d2a4a")
const BAD_FACE := Color("ffd9de")

var b := {}
var L := 4
var N := 4                        # steps; rows are 0..N
var rows: Array = []              # Array of Array[String] (one letter or "")
var locked: Array[bool] = []
var canvas: WordArt.Canvas
var cur := Vector2i(-1, -1)       # x = letter, y = row
var _history: Array = []
var _rows_r := Rect2()
var _keys: Array = []             # [Rect2, key]
var _press := ""                  # key under the finger
var _pop := {}                    # Vector2i -> scale
var _time := 0.0


func _setup() -> void:
	rule = "Change one letter on each rung."
	canvas = WordArt.canvas(self)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("len", "Word length", ["Auto", "3", "4", "5"], [null, 3, 4, 5]),
		Rules.row("steps", "Ladder", ["Auto", "Short", "Medium", "Long"], [null, 3, 5, 7]),
	]


func _describe(d: int) -> String:
	var p := RungsGen.params(d, rules())
	return "%d-letter words, %d steps" % [p.len, p.steps]


func _start() -> void:
	b = RungsGen.make(diff, rng(), rules())
	L = b.len
	N = b.steps
	rows.clear()
	locked.clear()
	for i in N + 1:
		var lock: bool = i == 0 or i == N or b.given.has(i)
		locked.append(lock)
		var r: Array[String] = []
		for k in L:
			r.append(b.path[i][k] if lock else "")
		rows.append(r)
	_history.clear()
	_pop.clear()
	cur = Vector2i(0, _first_open())
	_layout_play()


func _first_open() -> int:
	for i in N + 1:
		if not locked[i] and not _full(i):
			return i
	for i in N + 1:
		if not locked[i]:
			return i
	return -1


func _state() -> Variant:
	var out: Array[String] = []
	for r: Array in rows:
		out.append("".join(r.map(func(ch: String) -> String: return ch if ch != "" else ".")))
	return out


func _resume(s: Variant) -> void:
	for i in mini(rows.size(), s.size()):
		if locked[i]:
			continue
		for k in L:
			var ch: String = s[i][k]
			rows[i][k] = "" if ch == "." else ch
	cur = Vector2i(0, _first_open())


func _undo_stack() -> Variant:
	return _history


func _layout_play() -> void:
	canvas.position = Vector2.ZERO
	canvas.size = play.size
	if b.is_empty():
		return
	var kw := minf(play.size.x / 10.0, 72.0)
	var kh := kw * 1.22
	var kb_h := kh * 3 + 16.0
	_keys.clear()
	for r in 3:
		var row := KEYS[r]
		var widths: Array[float] = []
		var total := 0.0
		for ch in row:
			var w := kw * (1.5 if ch == "<" else 1.0)
			widths.append(w)
			total += w
		var x := (play.size.x - total) * 0.5
		var y := play.size.y - kb_h + r * (kh + 8.0)
		for i in row.length():
			_keys.append([Rect2(x + 3, y, widths[i] - 6, kh), row[i]])
			x += widths[i]
	var avail := play.size.y - kb_h - 24.0
	var u := minf(avail / ((N + 1) * 1.16), (play.size.x - 120.0) / L)
	u = minf(u, 92.0)
	var size := Vector2(L * u * 1.08, (N + 1) * u * 1.16)
	_rows_r = Rect2((play.size.x - size.x) * 0.5, (avail - size.y) * 0.5, size.x, size.y)


func _u() -> float:
	return _rows_r.size.x / (L * 1.08)


func _tile_rect(i: int, k: int) -> Rect2:
	var u := _u()
	return Rect2(_rows_r.position + Vector2(k * u * 1.08 + u * 0.04, i * u * 1.16), Vector2(u, u))


func _board_input(e: InputEvent) -> void:
	if over or paused or b.is_empty():
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			for kr: Array in _keys:
				if (kr[0] as Rect2).grow(3).has_point(e.position):
					_press = kr[1]
					_key(kr[1])
					return
			for i in N + 1:
				for k in L:
					if _tile_rect(i, k).grow(4).has_point(e.position):
						if locked[i]:
							Fx.shake(canvas, 0.6)
							Sfx.play("bad", 1.5, -12.0)
							return
						cur = Vector2i(k, i)
						Sfx.play("tap", 1.1, -8.0)
						return
		else:
			_press = ""


func _unhandled_key_input(e: InputEvent) -> void:
	if over or paused or b.is_empty() or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var kc: Key = e.keycode
	if kc >= KEY_A and kc <= KEY_Z:
		_key(char(kc).to_lower())
	elif kc == KEY_BACKSPACE or kc == KEY_DELETE:
		_key("<")
	elif kc == KEY_LEFT:
		_move(Vector2i(-1, 0))
	elif kc == KEY_RIGHT:
		_move(Vector2i(1, 0))
	elif kc == KEY_UP:
		_move(Vector2i(0, -1))
	elif kc == KEY_DOWN or kc == KEY_ENTER:
		_move(Vector2i(0, 1))
	else:
		return
	get_viewport().set_input_as_handled()


func _move(dv: Vector2i) -> void:
	if cur.y < 0:
		return
	var nx := clampi(cur.x + dv.x, 0, L - 1)
	var ny := cur.y + dv.y
	while ny >= 0 and ny <= N and locked[ny]:
		ny += dv.y if dv.y != 0 else 1
	if dv.y == 0:
		ny = cur.y
	if ny < 0 or ny > N:
		return
	cur = Vector2i(nx, ny)


func _full(i: int) -> bool:
	for ch: String in rows[i]:
		if ch == "":
			return false
	return true


func _empty(i: int) -> bool:
	for ch: String in rows[i]:
		if ch != "":
			return false
	return true


func _word(i: int) -> String:
	return "".join(rows[i])


## The rung above (or below) to copy from when you start typing into a blank one.
func _ghost(i: int) -> String:
	if i > 0 and _full(i - 1):
		return _word(i - 1)
	if i < N and _full(i + 1):
		return _word(i + 1)
	return ""


func _snap() -> Array:
	var s: Array = []
	for r: Array in rows:
		s.append(r.duplicate())
	return s


func _key(k: String) -> void:
	if cur.y < 0 or locked[cur.y]:
		return
	var i := cur.y
	_history.append([_snap(), cur])
	if k == "<":
		if rows[i][cur.x] == "" and cur.x > 0:
			cur.x -= 1
		rows[i][cur.x] = ""
		Sfx.play("plop", 1.2, -8.0)
		return
	if _empty(i):
		var g := _ghost(i)
		for x in g.length():
			rows[i][x] = g[x]
	rows[i][cur.x] = k
	_pop[cur] = 1.3
	Sfx.play("tap", 1.0, -6.0)
	Save.buzz(5)
	if _full(i):
		if Words.is_word(_word(i)):
			var links := 0
			for j: int in [i - 1, i + 1]:
				if j >= 0 and j <= N and _full(j) and RungsGen.one_apart(_word(j), _word(i)):
					links += 1
			if links > 0:
				Sfx.note(i + 1, -4.0)
		else:
			Sfx.play("bad", 1.3, -10.0)
		_check()
		# on to the next rung that still needs filling, same column
		for j in range(i + 1, N + 1):
			if not locked[j] and not _full(j):
				cur = Vector2i(cur.x, j)
				return
	else:
		for x in range(cur.x + 1, L):
			if rows[i][x] == "":
				cur.x = x
				return


func _link_ok(i: int) -> int:
	# 1 good, -1 bad, 0 not yet
	if not _full(i) or not _full(i + 1):
		return 0
	return 1 if RungsGen.one_apart(_word(i), _word(i + 1)) else -1


func _check() -> void:
	for i in N + 1:
		if not _full(i) or not Words.is_word(_word(i)):
			return
	for i in N:
		if _link_ok(i) != 1:
			return
	cur = Vector2i(-1, -1)
	win(1.0)


func _on_undo() -> void:
	if _history.is_empty():
		Fx.shake(_tool_btns[0], 2.0)
		return
	var h: Array = _history.pop_back()
	rows = h[0]
	cur = h[1]


func _on_restart() -> void:
	_history.append([_snap(), cur])
	for i in N + 1:
		if not locked[i]:
			for k in L:
				rows[i][k] = ""
	cur = Vector2i(0, _first_open())
	Sfx.play("whoosh")


## Fill in the first rung that differs from our ladder.
func _on_hint() -> void:
	for i in N + 1:
		if locked[i] or _word(i) == b.path[i]:
			continue
		count_hint()
		_history.append([_snap(), cur])
		for k in L:
			rows[i][k] = b.path[i][k]
			_pop[Vector2i(k, i)] = 1.4
		Sfx.play("clink")
		cur = Vector2i(cur.x if cur.x >= 0 else 0, _first_open())
		_check()
		return


func _process(dt: float) -> void:
	super(dt)
	if b.is_empty():
		return
	_time += dt
	for k: Vector2i in _pop.keys():
		_pop[k] = lerpf(_pop[k], 1.0, Fx.damp(12.0, dt))
	if Fx.lively():
		canvas.queue_redraw()


func _draw_board(ci: Control) -> void:
	if b.is_empty():
		return
	var u := _u()
	# rails
	var left := _rows_r.position.x - u * 0.3
	var right := _rows_r.end.x + u * 0.3
	for x: float in [left, right]:
		ci.draw_line(Vector2(x, _rows_r.position.y - u * 0.1), Vector2(x, _rows_r.end.y - u * 0.1), accent.darkened(0.15), u * 0.12, true)
	for i in N + 1:
		var full := _full(i)
		var word_ok := full and Words.is_word(_word(i))
		var ghost := _ghost(i) if _empty(i) and not locked[i] else ""
		# rung bar behind the tiles
		var mid := _tile_rect(i, 0).get_center().y
		ci.draw_line(Vector2(left, mid), Vector2(right, mid), Color(accent, 0.25), u * 0.1, true)
		for k in L:
			var r := _tile_rect(i, k)
			var s: float = _pop.get(Vector2i(k, i), 1.0)
			r = Rect2(r.get_center() - r.size * 0.5 * s, r.size * s)
			var ch: String = rows[i][k]
			var focus := cur == Vector2i(k, i) and not over
			if locked[i]:
				WordArt.tile(ci, r, ch, LOCKED, accent.darkened(0.35))
			elif ch == "":
				WordArt.blank(ci, r, Color.WHITE.lerp(accent, 0.1 if not focus else 0.28), ghost[k] if ghost != "" else "", Color(Pal.MUTED, 0.45))
			else:
				var changed := false
				if i > 0 and _full(i - 1) and full and rows[i - 1][k] != ch:
					changed = true
				var face := FACE if (word_ok or not full) else BAD_FACE
				WordArt.tile(ci, r, ch, face, accent.darkened(0.2) if changed else INK)
			if focus:
				var pulse := 0.6 + 0.4 * sin(_time * 6.0)
				ci.draw_rect(Rect2(r.position.x + r.size.x * 0.2, r.end.y - r.size.y * 0.12, r.size.x * 0.6, r.size.y * 0.06), Color(accent, pulse))
		# link marker between this rung and the next
		if i < N:
			var lk := _link_ok(i)
			var p := Vector2(right + u * 0.32, (_tile_rect(i, 0).get_center().y + _tile_rect(i + 1, 0).get_center().y) * 0.5)
			var col := Color(Pal.MUTED, 0.3) if lk == 0 else (Pal.GOOD if lk == 1 else Pal.BAD)
			Art.circle(ci, p, u * 0.11, col)
	# keyboard
	for kr: Array in _keys:
		var r: Rect2 = kr[0]
		var k: String = kr[1]
		var down := _press == k
		Ui.rrect(ci, Rect2(r.position + Vector2(0, 5), r.size), Color("cfcbe6"), 12)
		Ui.rrect(ci, Rect2(r.position + Vector2(0, 4 if down else 0), r.size), Color("ece9fb") if down else Color.WHITE, 12)
		var c := r.get_center() + Vector2(0, 4 if down else 0)
		if k == "<":
			_draw_back(ci, c, r.size.y * 0.22)
		else:
			Ui.text_centered(ci, Ui.BOLD, k.to_upper(), c, int(r.size.y * 0.42), INK)


func _draw_back(ci: CanvasItem, c: Vector2, s: float) -> void:
	var pts := PackedVector2Array([c + Vector2(-s * 1.6, 0), c + Vector2(-s * 0.6, -s), c + Vector2(s * 1.4, -s), c + Vector2(s * 1.4, s), c + Vector2(-s * 0.6, s)])
	ci.draw_colored_polygon(pts, INK)
	ci.draw_line(c + Vector2(-s * 0.1, -s * 0.45), c + Vector2(s * 0.8, s * 0.45), Color.WHITE, s * 0.25, true)
	ci.draw_line(c + Vector2(-s * 0.1, s * 0.45), c + Vector2(s * 0.8, -s * 0.45), Color.WHITE, s * 0.25, true)
