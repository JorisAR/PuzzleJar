class_name WThreadGen
## Word Thread: one path through every square; read along it, the letters spell words of the
## given lengths, one after another. Built from a random full-board path (One Thread's), cut into
## word lengths, with a common word laid along each piece.
##
## {n, path: Array[int], lens: Array[int], words: Array[String], letters: Array[String] per square}


static func params(d: int, over := {}) -> Dictionary:
	var p := {
		"n": Puzzle.pick([4, 4, 4, 5, 5, 5, 6, 6, 6, 7], d),
		"share": Puzzle.pick([0.3, 0.35, 0.45, 0.5, 0.6, 0.7, 0.75, 0.85, 0.9, 1.0], d),
		"maxlen": Puzzle.pick([4, 5, 5, 5, 6, 6, 6, 7, 7, 7], d),
		"ends": d <= 3,         # show where the thread ends too
		"check": d <= 6,        # refuse steps no word could start with
	}
	p.merge(over, true)
	return p


static func make(d: int, rng: RandomNumberGenerator, over := {}) -> Dictionary:
	var p := params(d, over)
	var n: int = p.n
	var path: Array[int] = []
	for y in n:
		for i in n:
			path.append(y * n + (i if y % 2 == 0 else n - 1 - i))
	for k in n * n * 14:
		if rng.randf() < 0.5:
			path.reverse()
		ThreadGen._backbite(path, n, rng)
	var lens: Array[int] = []
	var left := n * n
	while left > 0:
		var hi := mini(p.maxlen, left)
		var L := rng.randi_range(3, hi)
		# never leave a stub shorter than 3
		if left - L in [1, 2]:
			L = left - 3 if left - 3 >= 3 and left - 3 <= hi else left
			if L > p.maxlen or L < 3:
				L = left
		lens.append(L)
		left -= L
	var words: Array[String] = []
	for L in lens:
		var w := ""
		for t in 30:
			w = Words.pick(rng, Words.answers(L, p.share))
			if not words.has(w):
				break
		words.append(w)
	var letters: Array[String] = []
	letters.resize(n * n)
	var at := 0
	for w in words:
		for ch in w:
			letters[path[at]] = ch
			at += 1
	return {"n": n, "path": path, "lens": lens, "words": words, "letters": letters,
		"ends": p.ends, "check": p.check}
