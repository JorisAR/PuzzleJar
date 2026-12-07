class_name PackGen
@warning_ignore_start("integer_division")
## Packing List: a criss-cross grid with no clues, and the words that go in it.
## Grown one word at a time, each crossing what's there (normal crossword spacing: words only
## touch where they cross). Then a solver tries every way to fit the list in; while there's more
## than one, a letter where two answers differ is written in.
##
## {w, h, slots: [{cells: Array[int], word: String}], words: Array[String] (tray order),
##  givens: {cell: letter}, locked: Array[int] (slots already filled in)}


static func params(d: int, over := {}) -> Dictionary:
	var p := {
		"size": Puzzle.pick([6, 7, 7, 7, 8, 8, 8, 9, 9, 9], d),
		"words": Puzzle.pick([5, 6, 7, 8, 9, 10, 11, 12, 13, 14], d),
		"share": Puzzle.pick([0.3, 0.35, 0.4, 0.5, 0.55, 0.6, 0.7, 0.8, 0.9, 1.0], d),
		"start": d <= 6,   # one word starts in place
	}
	p.merge(over, true)
	p.size = maxi(p.size, 6)
	return p


static func make(d: int, rng: RandomNumberGenerator, over := {}) -> Dictionary:
	var p := params(d, over)
	var best := {}
	for attempt in 20:
		var b := _grow(p, rng)
		if b.is_empty():
			continue
		if best.is_empty() or b.slots.size() > best.slots.size():
			best = b
		if b.slots.size() >= p.words:
			break
	_settle(best, p, rng)
	return best


static func _grow(p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var S: int = p.size
	var grid := {}      # Vector2i -> letter
	var slots: Array = [] # [cells: Array[Vector2i], word, horizontal]
	var used := {}
	var maxlen := mini(S, 7)
	var first := Words.pick(rng, Words.answers(rng.randi_range(maxi(4, maxlen - 2), maxlen), p.share))
	var y0 := S / 2
	var x0 := rng.randi_range(0, S - first.length())
	_place(grid, slots, used, first, Vector2i(x0, y0), true)
	for t in 500:
		if slots.size() >= p.words:
			break
		var L := rng.randi_range(3, maxlen)
		var w := Words.pick(rng, Words.answers(L, p.share))
		if used.has(w):
			continue
		var opts: Array = []
		for cell: Vector2i in grid:
			for i in L:
				if w[i] != grid[cell]:
					continue
				for horiz: bool in [true, false]:
					var start := cell - (Vector2i(i, 0) if horiz else Vector2i(0, i))
					var k := _fits(grid, w, start, horiz, S)
					if k > 0:
						opts.append([start, horiz, k + rng.randf()])
		if opts.is_empty():
			continue
		opts.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
		var pick: Array = opts[rng.randi_range(0, mini(2, opts.size() - 1))]
		_place(grid, slots, used, w, pick[0], pick[1])
	if slots.size() < 4:
		return {}
	# tighten to the used area
	var lo := Vector2i(S, S)
	var hi := Vector2i(-1, -1)
	for c: Vector2i in grid:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	var w2 := hi.x - lo.x + 1
	var h2 := hi.y - lo.y + 1
	var out_slots: Array = []
	for s: Array in slots:
		var cells: Array[int] = []
		for c: Vector2i in s[0]:
			cells.append((c.y - lo.y) * w2 + (c.x - lo.x))
		out_slots.append({"cells": cells, "word": s[1]})
	return {"w": w2, "h": h2, "slots": out_slots}


## How many letters it would cross, or 0 if it can't go there.
static func _fits(grid: Dictionary, w: String, start: Vector2i, horiz: bool, S: int) -> int:
	var step := Vector2i(1, 0) if horiz else Vector2i(0, 1)
	var side := Vector2i(0, 1) if horiz else Vector2i(1, 0)
	var end := start + step * (w.length() - 1)
	if start.x < 0 or start.y < 0 or end.x >= S or end.y >= S:
		return 0
	if grid.has(start - step) or grid.has(end + step):
		return 0
	var crosses := 0
	for i in w.length():
		var c := start + step * i
		if grid.has(c):
			if grid[c] != w[i]:
				return 0
			crosses += 1
		elif grid.has(c + side) or grid.has(c - side):
			return 0
	# a word that only overlaps (no new squares) isn't a new word
	return crosses if crosses < w.length() else 0


static func _place(grid: Dictionary, slots: Array, used: Dictionary, w: String, start: Vector2i, horiz: bool) -> void:
	var step := Vector2i(1, 0) if horiz else Vector2i(0, 1)
	var cells: Array[Vector2i] = []
	for i in w.length():
		grid[start + step * i] = w[i]
		cells.append(start + step * i)
	slots.append([cells, w, horiz])
	used[w] = true


## Tray order, the starting word, and letters written in until only one answer is left.
static func _settle(b: Dictionary, p: Dictionary, rng: RandomNumberGenerator) -> void:
	var words: Array[String] = []
	for s: Dictionary in b.slots:
		words.append(s.word)
	words.sort_custom(func(a: String, c: String) -> bool: return a.length() < c.length() or (a.length() == c.length() and a < c))
	b.words = words
	b.givens = {}
	b.locked = [] as Array[int]
	if p.start:
		# the longest word, so it anchors the most
		var best := 0
		for i in b.slots.size():
			if b.slots[i].cells.size() > b.slots[best].cells.size():
				best = i
		b.locked.append(best)
	for guard in 40:
		var sols := solve(b, 2)
		if sols.size() < 2:
			break
		# write in a letter the two answers disagree on
		var diff: Array[int] = []
		for c: int in sols[0]:
			if sols[0][c] != sols[1].get(c, ""):
				diff.append(c)
		var cell: int = diff[rng.randi_range(0, diff.size() - 1)]
		b.givens[cell] = letter_at(b, cell)


static func letter_at(b: Dictionary, cell: int) -> String:
	for s: Dictionary in b.slots:
		var i: int = s.cells.find(cell)
		if i >= 0:
			return s.word[i]
	return ""


## Up to `cap` full fillings ({cell: letter}) that use every word once and agree with the givens.
static func solve(b: Dictionary, cap: int) -> Array:
	var fill := {}
	for c: int in b.givens:
		fill[c] = [b.givens[c], 1]
	var left := {}
	for w: String in b.words:
		left[w] = int(left.get(w, 0)) + 1
	var open: Array[int] = []
	for i in b.slots.size():
		if b.locked.has(i):
			var s: Dictionary = b.slots[i]
			left[s.word] -= 1
			for k in s.cells.size():
				var c: int = s.cells[k]
				fill[c] = [s.word[k], int(fill.get(c, ["", 0])[1]) + 1]
		else:
			open.append(i)
	var out: Array = []
	_solve(b, open, fill, left, out, cap, [20000])
	return out


static func _solve(b: Dictionary, open: Array[int], fill: Dictionary, left: Dictionary, out: Array, cap: int, budget: Array) -> void:
	budget[0] -= 1
	if budget[0] < 0:
		return
	if open.is_empty():
		var snap := {}
		for c: int in fill:
			snap[c] = fill[c][0]
		out.append(snap)
		return
	# the slot with fewest words that fit
	var best_i := -1
	var best_c: Array[String] = []
	for k in open.size():
		var cand := _cands(b.slots[open[k]], fill, left)
		if best_i < 0 or cand.size() < best_c.size():
			best_i = k
			best_c = cand
			if cand.is_empty():
				return
	var si := open[best_i]
	open.remove_at(best_i)
	var cells: Array = b.slots[si].cells
	for w in best_c:
		left[w] -= 1
		for k in cells.size():
			var c: int = cells[k]
			fill[c] = [w[k], int(fill.get(c, ["", 0])[1]) + 1]
		_solve(b, open, fill, left, out, cap, budget)
		for c: int in cells:
			fill[c][1] -= 1
			if fill[c][1] == 0:
				fill.erase(c)
		left[w] += 1
		if out.size() >= cap or budget[0] < 0:
			break
	open.insert(best_i, si)


static func _cands(slot: Dictionary, fill: Dictionary, left: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var cells: Array = slot.cells
	for w: String in left:
		if left[w] <= 0 or w.length() != cells.size():
			continue
		var ok := true
		for k in cells.size():
			var f: Variant = fill.get(cells[k])
			if f != null and f[0] != w[k]:
				ok = false
				break
		if ok:
			out.append(w)
	return out
