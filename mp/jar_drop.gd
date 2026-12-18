class_name JarDrop
extends MpGame
## Four in a row, dropped into a jar. State: b = 42 cells (row 0 is the top, 0 empty, 1+seat otherwise),
## t = seat to move, w = winner (-2 going, -1 draw), n = moves made, line = the winning four.

const COLS := 7
const ROWS := 6
const DIRS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, -1)]
static var _windows: Array = []


func _init() -> void:
	id = "jar_drop"
	title = "Jar Drop"
	blurb = "Drop marbles in the jar. Line up four of yours."
	accent = Color("4d9bff")
	if _windows.is_empty():
		for r in ROWS:
			for c in COLS:
				for d in DIRS:
					var er := r + d.x * 3
					var ec := c + d.y * 3
					if er < ROWS and ec >= 0 and ec < COLS:
						_windows.append([r * COLS + c, (r + d.x) * COLS + c + d.y, (r + d.x * 2) * COLS + c + d.y * 2, er * COLS + ec])


func new_state(_players: int, _rng_seed: int, first: int) -> Dictionary:
	var b: Array = []
	b.resize(COLS * ROWS)
	b.fill(0)
	return {"b": b, "t": first, "w": -2, "n": 0, "line": []}


func turn(s: Dictionary) -> int:
	return int(s.t) if int(s.w) == -2 else -1


func winner(s: Dictionary) -> int:
	return int(s.w)


func row_for(s: Dictionary, col: int) -> int:
	for r in range(ROWS - 1, -1, -1):
		if int(s.b[r * COLS + col]) == 0:
			return r
	return -1


func apply(s: Dictionary, seat: int, a: Variant) -> bool:
	if typeof(a) != TYPE_INT or a < 0 or a >= COLS or int(s.w) != -2 or int(s.t) != seat or seat < 0 or seat > 1:
		return false
	var r := row_for(s, a)
	if r < 0:
		return false
	s.b[r * COLS + a] = seat + 1
	s.n = int(s.n) + 1
	var line := _line(s.b, r, a, seat + 1)
	if not line.is_empty():
		s.w = seat
		s.line = line
	elif int(s.n) == COLS * ROWS:
		s.w = -1
	else:
		s.t = 1 - seat
	return true


func _line(b: Array, r: int, c: int, p: int) -> Array:
	for d in DIRS:
		var cells: Array = [r * COLS + c]
		for sgn in [1, -1]:
			var rr: int = r + sgn * d.x
			var cc: int = c + sgn * d.y
			while rr >= 0 and rr < ROWS and cc >= 0 and cc < COLS and int(b[rr * COLS + cc]) == p:
				cells.append(rr * COLS + cc)
				rr += sgn * d.x
				cc += sgn * d.y
		if cells.size() >= 4:
			return cells
	return []


# --- bot ------------------------------------------------------------------------------

const ORDER := [3, 2, 4, 1, 5, 0, 6]


func bot(s: Dictionary, seat: int, rng: RandomNumberGenerator, level: int) -> Variant:
	var b: Array = s.b.duplicate()
	var h: Array = []
	for c in COLS:
		h.append(row_for(s, c))
	var moves: Array = []
	for c in ORDER:
		if h[c] >= 0:
			moves.append(c)
	if moves.is_empty():
		return null
	var me := seat + 1
	# Everyone sees a win in one and a loss in one; easy bots just miss them more often.
	var sloppy: float = [0.45, 0.12, 0.0][clampi(level, 0, 2)]
	if rng.randf() >= sloppy:
		for p in [me, 3 - me]:
			for c: int in moves:
				b[h[c] * COLS + c] = p
				var hit := _hits(b, h[c], c, p)
				b[h[c] * COLS + c] = 0
				if hit:
					return c
	if level == 0:
		return moves[rng.randi() % mini(3, moves.size())]
	var depth := 3 if level == 1 else 5
	var best_c: int = moves[0]
	var best := -1000000
	for c: int in moves:
		var r: int = h[c]
		b[r * COLS + c] = me
		h[c] = r - 1
		var sc := -_negamax(b, h, 3 - me, depth - 1, -1000000, 1000000, r, c, me) + rng.randi_range(0, 2)
		h[c] = r
		b[r * COLS + c] = 0
		if sc > best:
			best = sc
			best_c = c
	return best_c


func _hits(b: Array, r: int, c: int, p: int) -> bool:
	for d in DIRS:
		var n := 1
		for sgn in [1, -1]:
			var rr: int = r + sgn * d.x
			var cc: int = c + sgn * d.y
			while rr >= 0 and rr < ROWS and cc >= 0 and cc < COLS and int(b[rr * COLS + cc]) == p:
				n += 1
				rr += sgn * d.x
				cc += sgn * d.y
		if n >= 4:
			return true
	return false


## Score for the side to move (`p`), given the last move was (lr, lc) by the other side.
func _negamax(b: Array, h: Array, p: int, depth: int, alpha: int, beta: int, lr: int, lc: int, last_p: int) -> int:
	if _hits(b, lr, lc, last_p):
		return -100000 - depth
	if depth == 0:
		return _eval(b, p)
	var any := false
	var best := -1000000
	for c: int in ORDER:
		var r: int = h[c]
		if r < 0:
			continue
		any = true
		b[r * COLS + c] = p
		h[c] = r - 1
		var sc := -_negamax(b, h, 3 - p, depth - 1, -beta, -alpha, r, c, p)
		h[c] = r
		b[r * COLS + c] = 0
		if sc > best:
			best = sc
		alpha = maxi(alpha, sc)
		if alpha >= beta:
			break
	return best if any else 0


func _eval(b: Array, p: int) -> int:
	var sc := 0
	for r in ROWS:
		if int(b[r * COLS + 3]) == p:
			sc += 3
		elif int(b[r * COLS + 3]) != 0:
			sc -= 3
	for w: Array in _windows:
		var mine := 0
		var theirs := 0
		for i: int in w:
			var v := int(b[i])
			if v == p:
				mine += 1
			elif v != 0:
				theirs += 1
		if theirs == 0:
			sc += [0, 1, 4, 16][mini(mine, 3)] if mine < 4 else 0
		elif mine == 0:
			sc -= [0, 1, 4, 16][mini(theirs, 3)]
	return sc


func make_view() -> MpView:
	return JarDropView.new()


func draw_icon(ci: CanvasItem, c: Vector2, s: float) -> void:
	var r := Rect2(c - Vector2(s * 0.42, s * 0.46), Vector2(s * 0.84, s * 0.92))
	Ui.rrect(ci, r, Color(1, 1, 1, 0.92), s * 0.16)
	var cols := [[1, 0, 1], [0, 1, 0], [1, 1, 0]]
	for y in 3:
		for x in 3:
			var p := r.position + Vector2(r.size.x * (0.2 + 0.3 * x), r.size.y * (0.22 + 0.28 * y))
			var v: int = cols[y][x]
			Art.marble(ci, p, s * 0.115, Pal.CANDY[v])
