class_name LilyGen
## Builds ponds around a hidden frog layout, then repairs them until that layout
## is the only answer: find a rival solution, hand one of its cells to a
## neighbouring pond, repeat.


static func size_for(d: int) -> int:
	return Puzzle.pick([5, 5, 6, 6, 7, 7, 8, 8, 9, 9], d)


## Returns {n, reg: PackedInt32Array (pond per cell), sol: PackedInt32Array (column per row), effort}.
## Makes several valid boards, rates the reasoning each one needs, and keeps the one that
## sits where the slider says.
static func make(d: int, rng: RandomNumberGenerator, host: GameScreen = null, size := 0) -> Dictionary:
	var n := size if size > 0 else size_for(d)
	var boards: Array[Dictionary] = []
	for i in 7:
		var b := await _one(n, rng, host)
		b["effort"] = effort(n, b.reg)
		# insertion sort: stable on every platform
		var at := boards.size()
		while at > 0 and boards[at - 1].effort > b.effort:
			at -= 1
		boards.insert(at, b)
	return boards[roundi(Puzzle.k(d) * (boards.size() - 1))]


static func _one(n: int, rng: RandomNumberGenerator, host: GameScreen) -> Dictionary:
	var clock := Time.get_ticks_msec()
	while true:
		var sol := _random_frogs(n, rng)
		var reg := _grow(n, sol, rng)
		for attempt in 160:
			if host:
				clock = await host.breathe(clock)
			var rival := _rival(n, reg, sol)
			if rival.is_empty():
				return {"n": n, "reg": reg, "sol": sol}
			if not _break_rival(n, reg, sol, rival, rng):
				break
	return {}


## Plays the board with human-style deductions only:
##   free:  a row / column / pond with one spot left gets its frog
##   1 pt:  all of a pond's spots share a row or column, so nothing else there can be (or vice versa)
##   4 pt:  "if a frog went here, some row / column / pond would have nowhere left"
##  +60 if that isn't enough to finish.
static func effort(n: int, reg: PackedInt32Array) -> int:
	var units: Array[PackedInt32Array] = []
	for k in n:
		var row := PackedInt32Array()
		var col := PackedInt32Array()
		for i in n:
			row.append(k * n + i)
			col.append(i * n + k)
		units.append(row)
		units.append(col)
	for k in n:
		var pond := PackedInt32Array()
		for c in n * n:
			if reg[c] == k:
				pond.append(c)
		units.append(pond)
	var can := PackedByteArray()
	can.resize(n * n)
	can.fill(1)
	var placed := {}
	var score := 0
	while placed.size() < n:
		var moved := false
		for u in units:
			var left := _live(u, can)
			if left.size() == 1 and not placed.has(left[0]):
				_place(n, reg, left[0], can)
				placed[left[0]] = true
				moved = true
		if moved:
			continue
		# containment: the live cells of A all lie inside B, so B's other cells are out
		for a in units.size():
			var la := _live(units[a], can)
			if la.size() < 2:
				continue
			for b in units.size():
				if a == b:
					continue
				var inside := true
				for c in la:
					if not units[b].has(c):
						inside = false
						break
				if not inside:
					continue
				for c in units[b]:
					if can[c] == 1 and not la.has(c):
						can[c] = 0
						moved = true
				if moved:
					score += 1
					break
			if moved:
				break
		if moved:
			continue
		for c in n * n:
			if can[c] == 0 or placed.has(c):
				continue
			var trial := can.duplicate()
			_place(n, reg, c, trial)
			for u in units:
				if _live(u, trial).is_empty():
					can[c] = 0
					moved = true
					break
			if moved:
				score += 4
				break
		if not moved:
			return score + 60
	return score


static func _live(u: PackedInt32Array, can: PackedByteArray) -> PackedInt32Array:
	var out := PackedInt32Array()
	for c in u:
		if can[c] == 1:
			out.append(c)
	return out


static func _place(n: int, reg: PackedInt32Array, at: int, can: PackedByteArray) -> void:
	var x := at % n
	var y := floori(float(at) / n)
	for c in n * n:
		if c == at:
			continue
		var dx := absi(c % n - x)
		var dy := absi(floori(float(c) / n) - y)
		if dx == 0 or dy == 0 or reg[c] == reg[at] or (dx <= 1 and dy <= 1):
			can[c] = 0


## All solutions up to `limit`. Searches pond by pond, smallest first, which prunes
## far harder than going row by row.
static func solve(n: int, reg: PackedInt32Array, limit := 2) -> Array[PackedInt32Array]:
	var ponds: Array[PackedInt32Array] = []
	for k in n:
		ponds.append(PackedInt32Array())
	for c in n * n:
		ponds[reg[c]].append(c)
	var order: Array[PackedInt32Array] = []
	for p in ponds: # insertion sort by size, stable
		var at := order.size()
		while at > 0 and order[at - 1].size() > p.size():
			at -= 1
		order.insert(at, p)
	var out: Array[PackedInt32Array] = []
	var cur := PackedInt32Array()
	cur.resize(n)
	cur.fill(-9)
	_rec(n, order, 0, 0, 0, cur, out, limit)
	return out


static func _rec(n: int, order: Array[PackedInt32Array], k: int, rows: int, cols: int, cur: PackedInt32Array, out: Array[PackedInt32Array], limit: int) -> void:
	if k == n:
		out.append(cur.duplicate())
		return
	# a row with no reachable cell left would be caught later anyway; keep this loop tight
	for c in order[k]:
		var x := c % n
		@warning_ignore("integer_division")
		var y := c / n
		if cols & (1 << x) or rows & (1 << y):
			continue
		if y > 0 and absi(cur[y - 1] - x) == 1:
			continue
		if y < n - 1 and absi(cur[y + 1] - x) == 1:
			continue
		cur[y] = x
		_rec(n, order, k + 1, rows | (1 << y), cols | (1 << x), cur, out, limit)
		cur[y] = -9
		if out.size() >= limit:
			return


static func _rival(n: int, reg: PackedInt32Array, sol: PackedInt32Array) -> PackedInt32Array:
	for s in solve(n, reg, 2):
		if s != sol:
			return s
	return PackedInt32Array()


static func _random_frogs(n: int, rng: RandomNumberGenerator) -> PackedInt32Array:
	while true:
		var cols := range(n)
		for i in range(n - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: int = cols[i]
			cols[i] = cols[j]
			cols[j] = tmp
		var ok := true
		for i in range(1, n):
			if absi(int(cols[i]) - int(cols[i - 1])) <= 1:
				ok = false
				break
		if ok:
			return PackedInt32Array(cols)
	return PackedInt32Array()


static func _grow(n: int, sol: PackedInt32Array, rng: RandomNumberGenerator) -> PackedInt32Array:
	var reg := PackedInt32Array()
	reg.resize(n * n)
	reg.fill(-1)
	var greed: Array[float] = []
	for r in n:
		reg[r * n + sol[r]] = r
		greed.append(rng.randf_range(0.55, 1.0))
	var left := n * n - n
	while left > 0:
		var c := rng.randi_range(0, n * n - 1)
		if reg[c] != -1:
			continue
		var opts: Array[int] = []
		for nb in neighbours(n, c):
			if reg[nb] != -1:
				opts.append(reg[nb])
		if opts.is_empty():
			continue
		var pick := opts[rng.randi_range(0, opts.size() - 1)]
		if rng.randf() > greed[pick]:
			continue
		reg[c] = pick
		left -= 1
	return reg


static func _break_rival(n: int, reg: PackedInt32Array, sol: PackedInt32Array, rival: PackedInt32Array, rng: RandomNumberGenerator) -> bool:
	var opts: Array[Vector2i] = []
	for r in n:
		if rival[r] == sol[r]:
			continue
		var c := r * n + rival[r]
		for nb in neighbours(n, c):
			if reg[nb] != reg[c] and _connected_without(n, reg, c):
				opts.append(Vector2i(c, reg[nb]))
	if opts.is_empty():
		return false
	var o := opts[rng.randi_range(0, opts.size() - 1)]
	reg[o.x] = o.y
	return true


static func _connected_without(n: int, reg: PackedInt32Array, cell: int) -> bool:
	var id := reg[cell]
	var total := 0
	var start := -1
	for c in n * n:
		if c != cell and reg[c] == id:
			total += 1
			start = c
	if start == -1:
		return false
	var seen := {start: true}
	var stack: Array[int] = [start]
	while not stack.is_empty():
		var c: int = stack.pop_back()
		for nb in neighbours(n, c):
			if nb != cell and reg[nb] == id and not seen.has(nb):
				seen[nb] = true
				stack.append(nb)
	return seen.size() == total


static func neighbours(n: int, c: int) -> Array[int]:
	var out: Array[int] = []
	if c % n > 0:
		out.append(c - 1)
	if c % n < n - 1:
		out.append(c + 1)
	if c >= n:
		out.append(c - n)
	if c < n * (n - 1):
		out.append(c + n)
	return out
