class_name RungsGen
## Rungs: climb from one word to another, changing one letter per rung.
## Picks a start word, walks the one-letter-change graph of common words outward, and takes an
## end word exactly `steps` away (so the ladder is a shortest one). Rungs are given away until
## only one ladder of common words fits.
##
## {len, steps, path: Array[String] (start .. end), given: Array[int] (rung indices shown)}

static var _graphs := {}  # "len/share" -> {words, nbrs}


static func params(d: int, over := {}) -> Dictionary:
	var p := {
		"len": Puzzle.pick([3, 4, 4, 4, 4, 5, 4, 5, 4, 5], d),
		"steps": Puzzle.pick([3, 3, 4, 5, 5, 4, 6, 5, 7, 6], d),
		"share": Puzzle.pick([0.5, 0.6, 0.7, 0.8, 0.9, 1.0, 1.0, 1.0, 1.0, 1.0], d),
		"ends": Puzzle.pick([0.3, 0.35, 0.4, 0.45, 0.5, 0.55, 0.6, 0.6, 0.7, 0.7], d),  # how common the ends are
	}
	p.merge(over, true)
	if p.len == 3:
		p.steps = mini(p.steps, 4)
	return p


static func graph(L: int, share: float) -> Dictionary:
	var key := "%d/%.2f" % [L, share]
	if _graphs.has(key):
		return _graphs[key]
	var words := Words.answers(L, share)
	var buckets := {}
	for i in words.size():
		for k in L:
			var b := words[i].substr(0, k) + "_" + words[i].substr(k + 1)
			if not buckets.has(b):
				buckets[b] = PackedInt32Array()
			buckets[b].append(i)
	var nbrs: Array[PackedInt32Array] = []
	nbrs.resize(words.size())
	for i in words.size():
		var out := PackedInt32Array()
		for k in L:
			var b := words[i].substr(0, k) + "_" + words[i].substr(k + 1)
			for j in buckets[b]:
				if j != i:
					out.append(j)
		nbrs[i] = out
	var g := {"words": words, "nbrs": nbrs}
	_graphs[key] = g
	return g


static func make(d: int, rng: RandomNumberGenerator, over := {}) -> Dictionary:
	var p := params(d, over)
	var L: int = p.len
	var g := graph(L, p.share)
	var words: PackedStringArray = g.words
	var nbrs: Array[PackedInt32Array] = g.nbrs
	var ends_n := roundi(Words.answers(L).size() * p.ends)
	var fallback := {}
	for attempt in 300:
		var steps: int = p.steps
		var s := rng.randi_range(0, mini(ends_n, words.size()) - 1)
		if nbrs[s].is_empty():
			continue
		var dist := _bfs(nbrs, s)
		var far: Array[int] = []
		for i in mini(ends_n, words.size()):
			if dist[i] == steps:
				far.append(i)
		if far.is_empty():
			continue
		var e: int = far[rng.randi_range(0, far.size() - 1)]
		var back := _bfs(nbrs, e)
		# one shortest ladder at random
		var path: Array[int] = [s]
		while path.back() != e:
			var opts: Array[int] = []
			for j in nbrs[path.back()]:
				if dist[j] == dist[path.back()] + 1 and back[j] == steps - dist[j]:
					opts.append(j)
			path.append(opts[rng.randi_range(0, opts.size() - 1)])
		var given: Array[int] = []
		while _ways(nbrs, dist, back, path, given, steps, 2) > 1:
			var best := -1
			var best_n := 1 << 30
			for k in range(1, steps):
				if given.has(k):
					continue
				given.append(k)
				var w := _ways(nbrs, dist, back, path, given, steps, 1 << 20)
				given.pop_back()
				if w < best_n:
					best_n = w
					best = k
			given.append(best)
		given.sort()
		var out_words: Array[String] = []
		for i in path:
			out_words.append(words[i])
		var b := {"len": L, "steps": steps, "path": out_words, "given": given}
		# don't give away more than about a third of the rungs
		if given.size() <= maxi(1, (steps - 1) / 3):
			return b
		if fallback.is_empty() or given.size() < fallback.given.size():
			fallback = b
	return fallback


static func _bfs(nbrs: Array[PackedInt32Array], s: int) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(nbrs.size())
	dist.fill(-1)
	dist[s] = 0
	var q := PackedInt32Array([s])
	var h := 0
	while h < q.size():
		var a := q[h]
		h += 1
		for b in nbrs[a]:
			if dist[b] < 0:
				dist[b] = dist[a] + 1
				q.append(b)
	return dist


## Shortest ladders that agree with the given rungs.
static func _ways(nbrs: Array[PackedInt32Array], dist: PackedInt32Array, back: PackedInt32Array, path: Array[int],
		given: Array[int], steps: int, cap: int) -> int:
	var layer := {path[0]: 1}
	for k in range(1, steps + 1):
		var nxt := {}
		for a: int in layer:
			for b in nbrs[a]:
				if dist[b] != k or back[b] != steps - k:
					continue
				if (given.has(k) or k == steps) and b != path[k]:
					continue
				nxt[b] = mini(cap, int(nxt.get(b, 0)) + layer[a])
		layer = nxt
	var total := 0
	for a: int in layer:
		total += layer[a]
	return mini(total, cap)


## Do two words differ in exactly one place?
static func one_apart(a: String, b: String) -> bool:
	if a.length() != b.length():
		return false
	var diff := 0
	for i in a.length():
		if a[i] != b[i]:
			diff += 1
	return diff == 1
