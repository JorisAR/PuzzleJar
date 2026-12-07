class_name FadeGen
@warning_ignore_start("integer_division")
## Fade Words boards. Two kinds:
##  - still: words lie in straight lines and may cross; every letter is in at least one word.
##    A letter fades once every word through it is found. Built by laying a few long words that
##    cross, then covering whatever is left with lines through the first uncovered square.
##  - falling: words never share letters; found letters vanish and the ones above drop.
##    Built backwards from an empty box: each word is pushed in where it is straight at that
##    moment, which can bend words pushed in earlier. Taking them out in the reverse order
##    straightens each one just in time, so the board can always be cleared.
##
## Result: {n, falling, letters: Array[String] per tile, words: [{w, tiles}], order: Array[int],
##          cols: Array (falling: tile ids per column, bottom up)}.
## Tiles are numbered by their starting square (row-major, top row first) in both kinds.

const DIRS_STILL: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]


static func params(d: int, over := {}) -> Dictionary:
	var p := {
		"n": Puzzle.pick([5, 5, 6, 6, 6, 6, 7, 7, 7, 8], d),
		"falling": d >= 5,
		"share": Puzzle.pick([0.25, 0.3, 0.4, 0.5, 0.35, 0.45, 0.55, 0.7, 0.85, 1.0], d),
		"dirs": Puzzle.pick([2, 2, 3, 4, 2, 3, 4, 4, 4, 4], d),     # 2: across+down, 3: +one diagonal, 4: all
		"back": d >= 8 or (d == 4),                                 # words may read backwards
		"maxlen": Puzzle.pick([5, 5, 6, 6, 5, 6, 6, 7, 7, 7], d),
	}
	p.merge(over, true)
	p.maxlen = mini(p.maxlen, p.n)
	return p


static func make(d: int, rng: RandomNumberGenerator, over := {}) -> Dictionary:
	var p := params(d, over)
	# short searches, many restarts: a stuck search rarely recovers
	for attempt in 300:
		var b := _falling(p, rng) if p.falling else _still(p, rng)
		if not b.is_empty():
			b.n = p.n
			b.falling = p.falling
			return b
	push_error("FadeGen gave up")
	return {}


# --- still -------------------------------------------------------------------

static func _still(p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var n: int = p.n
	var letters: Array[String] = []
	letters.resize(n * n)
	letters.fill("")
	var cover := PackedInt32Array()
	cover.resize(n * n)
	var words: Array = []
	var used := {}
	var dirs := DIRS_STILL.slice(0, p.dirs)
	# a few long words that cross each other
	var spines := maxi(2, n / 2)
	for t in 80:
		if words.size() >= spines:
			break
		var L := rng.randi_range(maxi(3, p.maxlen - 1), p.maxlen)
		var dir: Vector2i = dirs[rng.randi_range(0, dirs.size() - 1)]
		var at := rng.randi_range(0, n * n - 1)
		var cells := _line(n, at, dir, L, rng.randf() < 0.5 and p.back)
		if cells.is_empty() or not _shares_ok(cells, words):
			continue
		var crosses := 0
		for c in cells:
			crosses += 1 if letters[c] != "" else 0
		if not words.is_empty() and crosses == 0 and t < 60:
			continue
		var w := _fit(cells, letters, p, used, rng)
		if w != "":
			_put(w, cells, letters, cover, words, used)
	var budget := [400]
	if not _cover(n, p, dirs, letters, cover, words, used, rng, budget):
		return {}
	var order: Array[int] = []
	for i in words.size():
		order.append(i)
	return {"letters": letters, "words": words, "order": order, "cols": []}


static func _cover(n: int, p: Dictionary, dirs: Array, letters: Array[String], cover: PackedInt32Array,
		words: Array, used: Dictionary, rng: RandomNumberGenerator, budget: Array) -> bool:
	var c := cover.find(0)
	if c < 0:
		return true
	budget[0] -= 1
	if budget[0] < 0:
		return false
	var cands: Array = []
	for dir: Vector2i in dirs:
		for L in range(3, p.maxlen + 1):
			for o in L:
				var cells := _line(n, c - (dir.y * n + dir.x) * o, dir, L, false)
				if cells.is_empty() or cells[o] != c:
					continue
				var fresh := 0
				for q in cells:
					fresh += 1 if cover[q] == 0 else 0
				# mostly fresh squares, a little random, long words a touch preferred
				cands.append([cells, fresh * 2.0 + rng.randf() * 3.0])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var tried := 0
	for cand: Array in cands:
		if tried >= 14:
			break
		var cells: Array[int] = cand[0]
		if p.back and rng.randf() < 0.5:
			cells.reverse()
		if not _shares_ok(cells, words):
			continue
		tried += 1
		var w := _fit(cells, letters, p, used, rng)
		if w == "":
			continue
		var was: Array[String] = []
		for q in cells:
			was.append(letters[q])
		_put(w, cells, letters, cover, words, used)
		if _cover(n, p, dirs, letters, cover, words, used, rng, budget):
			return true
		# undo
		words.pop_back()
		used.erase(w)
		for i in cells.size():
			letters[cells[i]] = was[i]
			cover[cells[i]] -= 1
		if budget[0] < 0:
			return false
	return false


## Squares of a line, or [] if it leaves the board.
static func _line(n: int, start: int, dir: Vector2i, L: int, rev: bool) -> Array[int]:
	var out: Array[int] = []
	if start < 0 or start >= n * n:
		return out
	var x := start % n
	var y := start / n
	for i in L:
		var q := Vector2i(x, y) + dir * i
		if q.x < 0 or q.y < 0 or q.x >= n or q.y >= n:
			return [] as Array[int]
		out.append(q.y * n + q.x)
	if rev:
		out.reverse()
	return out


## Two straight words may cross in one square, never run along each other.
static func _shares_ok(cells: Array[int], words: Array) -> bool:
	for wd: Dictionary in words:
		var k := 0
		for c in cells:
			if wd.tiles.has(c):
				k += 1
		if k > 1:
			return false
	return true


static func _fit(cells: Array[int], letters: Array[String], p: Dictionary, used: Dictionary, rng: RandomNumberGenerator) -> String:
	var pat := ""
	for c in cells:
		pat += letters[c] if letters[c] != "" else "."
	var pool := Words.answers(cells.size(), p.share)
	var list: PackedStringArray
	if pat.replace(".", "") == "":
		list = pool
	else:
		list = Words.matching(pool, pat)
		if list.size() < 3 and p.share < 1.0:
			list.append_array(Words.matching(Words.answers(cells.size()), pat))
	for t in 6:
		var w := Words.pick(rng, list)
		if w != "" and not used.has(w):
			return w
	return ""


static func _put(w: String, cells: Array[int], letters: Array[String], cover: PackedInt32Array, words: Array, used: Dictionary) -> void:
	for i in cells.size():
		letters[cells[i]] = w[i]
		cover[cells[i]] += 1
	words.append({"w": w, "tiles": cells.duplicate()})
	used[w] = true


# --- falling -----------------------------------------------------------------

## Placement is [kind, x0, y0, L, s] with y counted from the bottom.
## kind 0: across at height y0 over columns x0.., 1: up column x0 from y0, 2: diagonal (slope s).
static func _falling(p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var n: int = p.n
	var cols: Array = []
	for x in n:
		cols.append([])
	var placed: Array = []  # [placement, tile ids in reading order]
	var budget := [250]
	if not _grow(n, p, cols, placed, rng, budget):
		return {}
	# name tiles by where they ended up, top row first
	var id_of := {}
	for x in n:
		for y in n:
			id_of[cols[x][y]] = (n - 1 - y) * n + x
	var letters: Array[String] = []
	letters.resize(n * n)
	var words: Array = []
	var used := {}
	for pl: Array in placed:
		var tiles: Array[int] = []
		for t: int in pl[1]:
			tiles.append(id_of[t])
		var w := ""
		for k in 20:
			w = Words.pick(rng, Words.answers(tiles.size(), p.share))
			if not used.has(w):
				break
		used[w] = true
		for i in tiles.size():
			letters[tiles[i]] = w[i]
		words.append({"w": w, "tiles": tiles})
	var final_cols: Array = []
	for x in n:
		var col: Array[int] = []
		for y in n:
			col.append(id_of[cols[x][y]])
		final_cols.append(col)
	var order: Array[int] = []
	for i in range(words.size() - 1, -1, -1):
		order.append(i)
	return {"letters": letters, "words": words, "order": order, "cols": final_cols}


static func _grow(n: int, p: Dictionary, cols: Array, placed: Array, rng: RandomNumberGenerator, budget: Array) -> bool:
	# the shortest column must be filled by something; ties at random
	var low := -1
	var best := n + 1
	for x in n:
		var hx: int = cols[x].size()
		if hx < best or (hx == best and rng.randf() < 0.5):
			best = hx
			low = x
	if best == n:
		return true
	budget[0] -= 1
	if budget[0] < 0:
		return false
	var cands: Array = []
	var dirs: int = p.dirs
	for L in range(3, p.maxlen + 1):
		# up the column
		if best + L <= n:
			for y0 in best + 1:
				cands.append([1, low, y0, L, 0])
		# across
		if dirs >= 1:
			for x0 in range(low - L + 1, low + 1):
				if x0 < 0 or x0 + L > n:
					continue
				var lo := n
				for x in range(x0, x0 + L):
					lo = mini(lo, cols[x].size())
				if lo >= n:
					continue
				var full := false
				for x in range(x0, x0 + L):
					full = full or cols[x].size() >= n
				if full:
					continue
				for y0 in lo + 1:
					cands.append([0, x0, y0, L, 0])
		# diagonals
		if dirs >= 3:
			for s: int in [1, -1]:
				if dirs == 3 and s == -1:
					continue
				for x0 in range(low - L + 1, low + 1):
					if x0 < 0 or x0 + L > n:
						continue
					for y0 in n:
						var ok := true
						for i in L:
							var hx: int = cols[x0 + i].size()
							var y := y0 + i * s
							if y < 0 or y > hx or hx >= n:
								ok = false
								break
						if ok:
							cands.append([2, x0, y0, L, s])
	# shuffle, then lean toward longer words and tucking under existing letters
	var scored: Array = []
	for c: Array in cands:
		scored.append([c, rng.randf() + c[3] * 0.08])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var tried := 0
	for sc: Array in scored:
		if tried >= 10:
			break
		var pl: Array = sc[0]
		var ids := _insert(cols, pl, placed.size() * 16)
		if not _sane(n, cols):
			_remove(cols, ids)
			continue
		tried += 1
		var reading := ids.duplicate()
		if pl[0] == 1:
			reading.reverse() # read down the column
		if p.back and rng.randf() < 0.4:
			reading.reverse()
		placed.append([pl, reading])
		if _grow(n, p, cols, placed, rng, budget):
			return true
		placed.pop_back()
		_remove(cols, ids)
		if budget[0] < 0:
			return false
	return false


## Inserts fresh tile ids for a placement; returns them, left to right / bottom to top.
static func _insert(cols: Array, pl: Array, base: int) -> Array[int]:
	var ids: Array[int] = []
	var L: int = pl[3]
	for i in L:
		var id := base + i
		ids.append(id)
		match pl[0]:
			0: cols[pl[1] + i].insert(pl[2], id)
			1: cols[pl[1]].insert(pl[2] + i, id)
			2: cols[pl[1] + i].insert(pl[2] + i * pl[4], id)
	return ids


static func _remove(cols: Array, ids: Array[int]) -> void:
	for col: Array in cols:
		for id in ids:
			col.erase(id)


## A column still short by 1 or 2 must have room for an across word to pass through it.
static func _sane(n: int, cols: Array) -> bool:
	for x in n:
		var r: int = n - cols[x].size()
		if r < 0:
			return false
		if r == 0 or r >= 3:
			continue
		var a := x
		while a > 0 and cols[a - 1].size() < n:
			a -= 1
		var b := x
		while b < n - 1 and cols[b + 1].size() < n:
			b += 1
		if b - a + 1 < 3:
			return false
	return true


# --- play helpers (shared with the scene and the checks) ----------------------

## Where each live tile is, as squares (top row first), after taking out `gone` words.
static func positions(b: Dictionary, gone: Dictionary) -> Dictionary:
	var n: int = b.n
	var out := {}
	if not b.falling:
		var alive := {}
		for i in b.words.size():
			if not gone.has(i):
				for t: int in b.words[i].tiles:
					alive[t] = true
		for t: int in alive:
			out[t] = t
		return out
	var dead := {}
	for i: int in gone:
		for t: int in b.words[i].tiles:
			dead[t] = true
	for x in n:
		var y := 0
		for t: int in b.cols[x]:
			if dead.has(t):
				continue
			out[t] = (n - 1 - y) * n + x
			y += 1
	return out


## Squares in a straight unbroken line, one step apart.
static func straight(n: int, cells: Array) -> bool:
	if cells.size() < 2:
		return true
	var a: int = cells[0]
	var b: int = cells[1]
	var step := Vector2i(b % n - a % n, b / n - a / n)
	if step == Vector2i.ZERO or absi(step.x) > 1 or absi(step.y) > 1:
		return false
	for i in range(1, cells.size()):
		var p: int = cells[i - 1]
		var q: int = cells[i]
		if Vector2i(q % n - p % n, q / n - p / n) != step:
			return false
	return true


## Words that can be found right now.
static func findable(b: Dictionary, gone: Dictionary) -> Array[int]:
	var pos := positions(b, gone)
	var out: Array[int] = []
	for i in b.words.size():
		if gone.has(i):
			continue
		var cells: Array[int] = []
		for t: int in b.words[i].tiles:
			cells.append(pos[t])
		if straight(b.n, cells):
			out.append(i)
	return out
