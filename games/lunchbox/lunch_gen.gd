class_name LunchGen
@warning_ignore_start("integer_division")
## Cuts a lunchbox into snack-shaped polyominoes, so every box has at least one way to
## fill it (pieces turn but never flip). Spare pieces, when asked for, are extra.

const DIMS: Array[Vector2i] = [Vector2i(4, 3), Vector2i(4, 4), Vector2i(5, 4), Vector2i(5, 5), Vector2i(6, 5),
	Vector2i(6, 6), Vector2i(7, 6), Vector2i(7, 7), Vector2i(8, 7), Vector2i(8, 8)]


static func params(d: int) -> Dictionary:
	return {
		"dims": Puzzle.pick(DIMS, d),
		"lo": Puzzle.pick([2, 3, 3, 3, 3, 3, 3, 4, 4, 4], d),
		"hi": Puzzle.pick([4, 4, 4, 5, 5, 5, 6, 6, 6, 6], d),
		"holes": Puzzle.pick([0, 0, 0, 1, 1, 2, 2, 2, 3, 3], d),
		"spares": Puzzle.pick([0, 0, 0, 0, 0, 0, 1, 1, 1, 2], d),
	}


## Turn cells a quarter clockwise k times and shift back to the origin.
static func turned(cells: Array[Vector2i], k: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = cells.duplicate()
	for t in posmod(k, 4):
		for i in out.size():
			out[i] = Vector2i(-out[i].y, out[i].x)
	return normal(out)


static func normal(cells: Array[Vector2i]) -> Array[Vector2i]:
	var mn := Vector2i(1 << 20, 1 << 20)
	for c in cells:
		mn = Vector2i(mini(mn.x, c.x), mini(mn.y, c.y))
	var out: Array[Vector2i] = []
	for c in cells:
		out.append(c - mn)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out


static func extent(cells: Array[Vector2i]) -> Vector2i:
	var mx := Vector2i.ZERO
	for c in cells:
		mx = Vector2i(maxi(mx.x, c.x), maxi(mx.y, c.y))
	return mx + Vector2i.ONE


## {w, h, holes: Array[int], pieces: [{cells (as shown at the start), rot, sol_rot, sol_at, kind, spare}]}
static func make(d: int, rng: RandomNumberGenerator, o := {}) -> Dictionary:
	var p := params(d)
	p.merge(o, true)
	var dm: Vector2i = p.dims
	var w := dm.x
	var h := dm.y
	var lo: int = p.lo
	var hi: int = p.hi
	for attempt in 400:
		var own := PackedInt32Array()
		own.resize(w * h)
		own.fill(-1)
		var holes: Array[int] = []
		var guard := 0
		while holes.size() < int(p.holes) and guard < 200:
			guard += 1
			var c := rng.randi_range(1, w - 2) + rng.randi_range(1, h - 2) * w
			var near := own[c] == -2
			for nb in Pixels._nbrs(c, w, h):
				near = near or own[nb] == -2
			if not near:
				own[c] = -2
				holes.append(c)
		var pieces: Array = []
		var ok := true
		while true:
			var start := _tightest(own, w, h, rng)
			if start < 0:
				break
			var size := rng.randi_range(lo, hi)
			var mine: Array[int] = [start]
			own[start] = pieces.size()
			while mine.size() < size:
				var cand: Array[int] = []
				var tight: Array[int] = []
				var best := 99
				for c in mine:
					for nb in Pixels._nbrs(c, w, h):
						if own[nb] != -1 or cand.has(nb):
							continue
						cand.append(nb)
						var free := _free_nbrs(own, nb, w, h)
						if free < best:
							best = free
							tight = [nb]
						elif free == best:
							tight.append(nb)
				if rng.randf() < 0.55 and not tight.is_empty():
					cand = tight
				if cand.is_empty():
					break
				var nb: int = cand[rng.randi_range(0, cand.size() - 1)]
				own[nb] = pieces.size()
				mine.append(nb)
			if mine.size() < lo:
				# fold a stub into a neighbour that has room
				var into := -1
				for c in mine:
					for nb in Pixels._nbrs(c, w, h):
						var q := own[nb]
						if q >= 0 and q != pieces.size() and (pieces[q] as Array).size() + mine.size() <= hi + 1:
							into = q
				if into < 0:
					ok = false
					break
				for c in mine:
					own[c] = into
					(pieces[into] as Array).append(c)
				continue
			pieces.append(mine)
		if not ok or _too_plain(pieces, w):
			continue
		return _finish(w, h, holes, pieces, int(p.spares), lo, hi, rng)
	assert(false, "lunchbox: no partition")
	return {}


## The open cell with the fewest open neighbours, so nothing gets walled in.
static func _tightest(own: PackedInt32Array, w: int, h: int, rng: RandomNumberGenerator) -> int:
	var best: Array[int] = []
	var bf := 99
	for c in w * h:
		if own[c] != -1:
			continue
		var f := _free_nbrs(own, c, w, h)
		if f < bf:
			bf = f
			best = [c]
		elif f == bf:
			best.append(c)
	return -1 if best.is_empty() else best[rng.randi_range(0, best.size() - 1)]


static func _free_nbrs(own: PackedInt32Array, c: int, w: int, h: int) -> int:
	var n := 0
	for nb in Pixels._nbrs(c, w, h):
		if own[nb] == -1:
			n += 1
	return n


## Too many straight bars make a dull box.
static func _too_plain(pieces: Array, w: int) -> bool:
	var bars := 0
	for pc: Array in pieces:
		var xs := {}
		var ys := {}
		for c: int in pc:
			xs[c % w] = true
			ys[c / w] = true
		if xs.size() == 1 or ys.size() == 1:
			bars += 1
	return bars * 3 > pieces.size()


static func _finish(w: int, h: int, holes: Array[int], parts: Array, spares: int, lo: int, hi: int, rng: RandomNumberGenerator) -> Dictionary:
	var pieces: Array = []
	for pc: Array in parts:
		var cells: Array[Vector2i] = []
		for c: int in pc:
			cells.append(Vector2i(c % w, c / w))
		var base := normal(cells)
		var mn := Vector2i(1 << 20, 1 << 20)
		for c in cells:
			mn = Vector2i(mini(mn.x, c.x), mini(mn.y, c.y))
		pieces.append({"base": base, "sol_at": mn, "spare": false})
	for s in spares:
		pieces.append({"base": _blob(rng.randi_range(lo, hi), rng), "sol_at": Vector2i(-1, -1), "spare": true})
	# shuffle, deal kinds, and turn each piece a random way for the tray
	for i in range(pieces.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = pieces[i]
		pieces[i] = pieces[j]
		pieces[j] = t
	var kinds: Array[int] = []
	for i in pieces.size():
		kinds.append(i % 8)
	for i in range(kinds.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = t
	for i in pieces.size():
		var pc: Dictionary = pieces[i]
		pc.kind = kinds[i]
		pc.rot = rng.randi_range(0, 3)
	return {"w": w, "h": h, "holes": holes, "pieces": pieces}


static func _blob(n: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [Vector2i.ZERO]
	while cells.size() < n:
		var c: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
		var nb: Vector2i = c + [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN][rng.randi_range(0, 3)]
		if not cells.has(nb):
			cells.append(nb)
	return normal(cells)
