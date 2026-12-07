class_name TumblerGen
## Tumblers: rows of words, each column spun round like a lock wheel. The first column is pinned.
## Built by picking the words and spinning every other column; kept only if one set of turns
## makes every row a common word.
##
## {rows, cols, wheels: Array[String] (one per column, top to bottom as dealt), turns: Array[int]
##  (how far to spin each column down to solve), words: Array[String]}


static func params(d: int, over := {}) -> Dictionary:
	var p := {
		"rows": Puzzle.pick([3, 3, 4, 4, 4, 5, 5, 5, 6, 6], d),
		"cols": Puzzle.pick([4, 4, 4, 5, 5, 5, 5, 6, 6, 6], d),
		"share": Puzzle.pick([0.3, 0.4, 0.4, 0.5, 0.6, 0.6, 0.75, 0.8, 0.9, 1.0], d),
	}
	p.merge(over, true)
	return p


static func make(d: int, rng: RandomNumberGenerator, over := {}) -> Dictionary:
	var p := params(d, over)
	var R: int = p.rows
	var C: int = p.cols
	var pool := Words.answers(C, p.share)
	var best := {}
	for attempt in 60:
		var words: Array[String] = []
		for t in 40:
			if words.size() == R:
				break
			var w := Words.pick(rng, pool)
			if not words.has(w):
				words.append(w)
		var wheels: Array[String] = []
		var turns: Array[int] = [0]
		for c in C:
			var col := ""
			for r in R:
				col += words[r][c]
			if c > 0:
				var k := rng.randi_range(1, R - 1)
				col = col.substr(k) + col.substr(0, k)  # spun up by k; spin down k to solve
				turns.append(k)
			wheels.append(col)
		var b := {"rows": R, "cols": C, "wheels": wheels, "turns": turns, "words": words}
		if _boring(b):
			continue
		if count(b, 2) == 1:
			return b
		best = b
	return best


## Does the scrambled board already show a word in some row? Then try again.
static func _boring(b: Dictionary) -> bool:
	var shown := 0
	for r in b.rows:
		if Words.is_word(row(b, [], r)):
			shown += 1
	return shown > 0


## Row r read across with each column spun down by `spin[c]` (missing = 0).
static func row(b: Dictionary, spin: Array, r: int) -> String:
	var s := ""
	for c in b.cols:
		var col: String = b.wheels[c]
		var k: int = spin[c] if c < spin.size() else 0
		s += col[posmod(r - k, b.rows)]
	return s


## How many ways (up to `cap`) to spin the free columns so every row is a common word.
static func count(b: Dictionary, cap: int) -> int:
	var spin: Array = [0]
	return _count(b, spin, cap)


static func _count(b: Dictionary, spin: Array, cap: int) -> int:
	var c := spin.size()
	if c == b.cols:
		for r in b.rows:
			if not Words.is_answer(row(b, spin, r)):
				return 0
		return 1
	var found := 0
	for k in b.rows:
		spin.append(k)
		var ok := true
		for r in b.rows:
			if not Words.has_prefix(row(b, spin, r).substr(0, c + 1), b.cols):
				ok = false
				break
		if ok:
			found += _count(b, spin, cap - found)
		spin.pop_back()
		if found >= cap:
			break
	return found
