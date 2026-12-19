class_name JarDrop
extends MpGame
## Four (or five) in a row, dropped into a jar. State: c x r cells in b (row 0 is the top, 0 empty, 1+seat
## otherwise), k = how many make a line, t = seat to move, w = winner (-2 going, -1 draw), n = moves made,
## line = the winning cells, last = the cell just filled.

const DIRS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, -1)]
static var _windows := {}     # "c/r/k" -> every possible line


func _init() -> void:
	id = "jar_drop"
	title = "Jar Drop"
	blurb = "Drop marbles in the jar. Line up four of yours."
	accent = Color("4d9bff")
	gen = 2


func options() -> Array[Dictionary]:
	return [
		Rules.row("board", "Jar size", ["Small", "Classic", "Wide"], [[6, 5], [7, 6], [9, 7]], 1),
		Rules.row("line", "In a row", ["Four", "Five"], [4, 5]),
	]


func new_state(_players: int, _rng_seed: int, first: int, o := {}) -> Dictionary:
	var dim: Array = o.get("board", [7, 6])
	var b: Array = []
	b.resize(dim[0] * dim[1])
	b.fill(0)
	return {"b": b, "c": dim[0], "r": dim[1], "k": int(o.get("line", 4)), "t": first, "w": -2, "n": 0, "line": [], "last": -1}


static func _lines(cols: int, rows: int, k: int) -> Array:
	var key := "%d/%d/%d" % [cols, rows, k]
	if not _windows.has(key):
		var out: Array = []
		for r in rows:
			for c in cols:
				for d in DIRS:
					var er := r + d.x * (k - 1)
					var ec := c + d.y * (k - 1)
					if er < rows and ec >= 0 and ec < cols:
						var w: Array = []
						for i in k:
							w.append((r + d.x * i) * cols + c + d.y * i)
						out.append(w)
		_windows[key] = out
	return _windows[key]


func turn(s: Dictionary) -> int:
	return int(s.t) if int(s.w) == -2 else -1


func winner(s: Dictionary) -> int:
	return int(s.w)


func row_for(s: Dictionary, col: int) -> int:
	for r in range(int(s.r) - 1, -1, -1):
		if int(s.b[r * int(s.c) + col]) == 0:
			return r
	return -1


func apply(s: Dictionary, seat: int, a: Variant) -> bool:
	if typeof(a) != TYPE_INT or a < 0 or a >= int(s.c) or int(s.w) != -2 or int(s.t) != seat or seat < 0 or seat > 1:
		return false
	var r := row_for(s, a)
	if r < 0:
		return false
	s.last = r * int(s.c) + a
	s.b[s.last] = seat + 1
	s.n = int(s.n) + 1
	var line := _line(s, r, a, seat + 1)
	if not line.is_empty():
		s.w = seat
		s.line = line
	elif int(s.n) == s.b.size():
		s.w = -1
	else:
		s.t = 1 - seat
	return true


func _line(s: Dictionary, r: int, c: int, p: int) -> Array:
	var cols := int(s.c)
	var rows := int(s.r)
	for d in DIRS:
		var cells: Array = [r * cols + c]
		for sgn in [1, -1]:
			var rr: int = r + sgn * d.x
			var cc: int = c + sgn * d.y
			while rr >= 0 and rr < rows and cc >= 0 and cc < cols and int(s.b[rr * cols + cc]) == p:
				cells.append(rr * cols + cc)
				rr += sgn * d.x
				cc += sgn * d.y
		if cells.size() >= int(s.k):
			return cells
	return []


# --- bot ------------------------------------------------------------------------------

func bot(s: Dictionary, seat: int, rng: RandomNumberGenerator, level: int) -> Variant:
	return Brain.new(s).pick(seat + 1, rng, clampi(level, 0, 2))


## Alpha-beta over a copy of the board.
class Brain:
	var b: Array
	var cols: int
	var rows: int
	var k: int
	var h: Array = []        # column -> lowest free row
	var order: Array = []    # middle columns first
	var lines: Array

	func _init(s: Dictionary) -> void:
		b = s.b.duplicate()
		cols = int(s.c)
		rows = int(s.r)
		k = int(s.k)
		lines = JarDrop._lines(cols, rows, k)
		for c in cols:
			var r := rows - 1
			while r >= 0 and int(b[r * cols + c]) != 0:
				r -= 1
			h.append(r)
			order.append(c)
		order.sort_custom(func(x: int, y: int) -> bool: return absf(x - (cols - 1) * 0.5) < absf(y - (cols - 1) * 0.5))

	func pick(me: int, rng: RandomNumberGenerator, level: int) -> Variant:
		var moves := order.filter(func(c: int) -> bool: return h[c] >= 0)
		if moves.is_empty():
			return null
		# Everyone sees a win in one and a loss in one; easy bots just miss them more often.
		if rng.randf() >= [0.45, 0.12, 0.0][level]:
			for p in [me, 3 - me]:
				for c: int in moves:
					var at: int = h[c] * cols + c
					b[at] = p
					var hit := hits(h[c], c, p)
					b[at] = 0
					if hit:
						return c
		if level == 0:
			return moves[rng.randi() % mini(3, moves.size())]
		var depth := 3 if level == 1 else (5 if cols <= 7 else 4)
		var best_c: int = moves[0]
		var best := -1000000
		for c: int in moves:
			var r: int = h[c]
			b[r * cols + c] = me
			h[c] = r - 1
			var sc := -search(3 - me, depth - 1, -1000000, 1000000, r, c, me) + rng.randi_range(0, 2)
			h[c] = r
			b[r * cols + c] = 0
			if sc > best:
				best = sc
				best_c = c
		return best_c

	func hits(r: int, c: int, p: int) -> bool:
		for d in DIRS:
			var n := 1
			for sgn in [1, -1]:
				var rr: int = r + sgn * d.x
				var cc: int = c + sgn * d.y
				while rr >= 0 and rr < rows and cc >= 0 and cc < cols and int(b[rr * cols + cc]) == p:
					n += 1
					rr += sgn * d.x
					cc += sgn * d.y
			if n >= k:
				return true
		return false

	## Score for the side to move (`p`), given the last move was (lr, lc) by the other side.
	func search(p: int, depth: int, alpha: int, beta: int, lr: int, lc: int, last_p: int) -> int:
		if hits(lr, lc, last_p):
			return -100000 - depth
		if depth == 0:
			return value(p)
		var any := false
		var best := -1000000
		for c: int in order:
			var r: int = h[c]
			if r < 0:
				continue
			any = true
			b[r * cols + c] = p
			h[c] = r - 1
			var sc := -search(3 - p, depth - 1, -beta, -alpha, r, c, p)
			h[c] = r
			b[r * cols + c] = 0
			best = maxi(best, sc)
			alpha = maxi(alpha, sc)
			if alpha >= beta:
				break
		return best if any else 0

	func value(p: int) -> int:
		var sc := 0
		var mid := cols / 2
		for r in rows:
			var v := int(b[r * cols + mid])
			sc += 3 if v == p else (0 if v == 0 else -3)
		for w: Array in lines:
			var mine := 0
			var theirs := 0
			for i: int in w:
				var v := int(b[i])
				if v == p:
					mine += 1
				elif v != 0:
					theirs += 1
			# the nearer a line is to done the more it counts: 16, 4, 1 for one, two, three to go
			if theirs == 0 and mine > 0 and mine < k:
				sc += [16, 4, 1, 0][mini(k - mine - 1, 3)]
			elif mine == 0 and theirs > 0 and theirs < k:
				sc -= [16, 4, 1, 0][mini(k - theirs - 1, 3)]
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
