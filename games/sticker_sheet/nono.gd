class_name Nono
@warning_ignore_start("integer_division")
## Nonogram rules and generator. Cells: -1 unknown, 0 empty, 1 filled.
## A board is only handed out once the line solver alone can finish it, so it has
## exactly one answer and never needs a guess. Where it gets stuck we give away cells.

const SIZES: Array[int] = [5, 6, 7, 8, 10, 10, 12, 12, 13, 15]


static func size_for(d: int) -> int:
	return Puzzle.pick(SIZES, d)


## "auto" picks treats at 6-8 and critters elsewhere.
static func uses_art(d: int, pics: String) -> bool:
	return pics == "art" or (pics == "auto" and d >= 6 and d <= 8)


static func line_clue(line: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var run := 0
	for v in line:
		if v == 1:
			run += 1
		elif run > 0:
			out.append(run)
			run = 0
	if run > 0:
		out.append(run)
	return out


static func row(g: PackedInt32Array, w: int, y: int) -> PackedInt32Array:
	return g.slice(y * w, y * w + w)


static func col(g: PackedInt32Array, w: int, h: int, x: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for y in h:
		out.append(g[y * w + x])
	return out


## Everything the clues force in one line, or an empty array on a contradiction.
static func solve_line(clue: PackedInt32Array, line: PackedInt32Array) -> PackedInt32Array:
	var n := line.size()
	var k := clue.size()
	# f[i * (k + 1) + j]: cells i.. can hold clues j..
	var f := PackedByteArray()
	f.resize((n + 1) * (k + 1))
	f[n * (k + 1) + k] = 1
	for i in range(n - 1, -1, -1):
		for j in range(k, -1, -1):
			var ok := false
			if line[i] != 1 and f[(i + 1) * (k + 1) + j]:
				ok = true
			elif j < k and _block_fits(line, i, clue[j]):
				var nx := mini(i + clue[j] + 1, n)
				ok = f[nx * (k + 1) + j + 1] == 1
			f[i * (k + 1) + j] = 1 if ok else 0
	if not f[0]:
		return PackedInt32Array()
	var can_fill := PackedByteArray()
	var can_empty := PackedByteArray()
	can_fill.resize(n)
	can_empty.resize(n)
	var reach := PackedByteArray()
	reach.resize((n + 1) * (k + 1))
	reach[0] = 1
	for i in n:
		for j in k + 1:
			if not reach[i * (k + 1) + j] or not f[i * (k + 1) + j]:
				continue
			if line[i] != 1 and f[(i + 1) * (k + 1) + j]:
				can_empty[i] = 1
				reach[(i + 1) * (k + 1) + j] = 1
			if j < k and _block_fits(line, i, clue[j]):
				var e := i + clue[j]
				var nx := mini(e + 1, n)
				if f[nx * (k + 1) + j + 1]:
					for q in range(i, e):
						can_fill[q] = 1
					if e < n:
						can_empty[e] = 1
					reach[nx * (k + 1) + j + 1] = 1
	var out := line.duplicate()
	for i in n:
		if can_fill[i] and not can_empty[i]:
			out[i] = 1
		elif can_empty[i] and not can_fill[i]:
			out[i] = 0
	return out


static func _block_fits(line: PackedInt32Array, i: int, len: int) -> bool:
	if i + len > line.size():
		return false
	for q in range(i, i + len):
		if line[q] == 0:
			return false
	return i + len == line.size() or line[i + len] != 1


## Line-by-line deduction until nothing changes. Empty array on a contradiction.
static func solve(w: int, h: int, rows: Array, cols: Array, known: PackedInt32Array) -> PackedInt32Array:
	var g := known.duplicate()
	var dirty_r := {}
	var dirty_c := {}
	for y in h:
		dirty_r[y] = true
	for x in w:
		dirty_c[x] = true
	while not dirty_r.is_empty() or not dirty_c.is_empty():
		for y: int in dirty_r.keys():
			dirty_r.erase(y)
			var got := solve_line(rows[y], row(g, w, y))
			if got.is_empty():
				return got
			for x in w:
				if g[y * w + x] != got[x]:
					g[y * w + x] = got[x]
					dirty_c[x] = true
		for x: int in dirty_c.keys():
			dirty_c.erase(x)
			var got := solve_line(cols[x], col(g, w, h, x))
			if got.is_empty():
				return got
			for y in h:
				if g[y * w + x] != got[y]:
					g[y * w + x] = got[y]
					dirty_r[y] = true
	return g


## {w, h, sol: PackedInt32Array (0/1), pic, rows, cols, givens: Array[int]}
static func make(d: int, rng: RandomNumberGenerator, pics := "auto", n := 0, host: GameScreen = null) -> Dictionary:
	if n <= 0:
		n = size_for(d)
	var clock := Time.get_ticks_msec()
	var pic: Dictionary
	var best := {}
	var best_unknown := 1 << 30
	var tries := 1 if uses_art(d, pics) else 24
	for t in tries:
		if uses_art(d, pics):
			pic = Pixels.art(rng.randi_range(0, Pixels.ART.size() - 1))
			if rng.randf() < 0.5:
				pic = _mirror(pic)
		else:
			pic = Pixels.critter(n, rng)
		var b := _board(pic)
		var got := solve(b.w, b.h, b.rows, b.cols, _unknown(b.w * b.h))
		var unk := got.count(-1)
		if unk < best_unknown:
			best_unknown = unk
			best = b
		if unk == 0:
			break
		if host:
			clock = await host.breathe(clock)
	# give away cells until the line solver gets through
	var givens: Array[int] = []
	var known := _unknown(best.w * best.h)
	var got2 := solve(best.w, best.h, best.rows, best.cols, known)
	while got2.count(-1) > 0:
		var open: Array[int] = []
		for i in got2.size():
			if got2[i] == -1 and best.sol[i] == 1:
				open.append(i)
		if open.is_empty():
			for i in got2.size():
				if got2[i] == -1:
					open.append(i)
		var c: int = open[rng.randi_range(0, open.size() - 1)]
		givens.append(c)
		known[c] = best.sol[c]
		got2 = solve(best.w, best.h, best.rows, best.cols, known)
	best.givens = givens
	return best


static func _board(pic: Dictionary) -> Dictionary:
	var w: int = pic.w
	var h: int = pic.h
	var sol := PackedInt32Array()
	for v: int in pic.idx:
		sol.append(1 if v >= 0 else 0)
	var rows: Array = []
	var cols: Array = []
	for y in h:
		rows.append(line_clue(row(sol, w, y)))
	for x in w:
		cols.append(line_clue(col(sol, w, h, x)))
	return {"w": w, "h": h, "sol": sol, "pic": pic, "rows": rows, "cols": cols}


static func _unknown(n: int) -> PackedInt32Array:
	var g := PackedInt32Array()
	g.resize(n)
	g.fill(-1)
	return g


static func _mirror(pic: Dictionary) -> Dictionary:
	var w: int = pic.w
	var out := pic.duplicate()
	var idx := PackedInt32Array()
	for y in pic.h:
		for x in w:
			idx.append(pic.idx[y * w + w - 1 - x])
	out.idx = idx
	return out
