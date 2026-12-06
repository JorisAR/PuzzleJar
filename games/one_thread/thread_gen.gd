class_name ThreadGen
## Scrambles a snake path with the "backbite" move to get a random Hamiltonian
## path, then strings beads along it and drops walls across unused gaps.


## `over` may set n, and scale beads and walls by board size (bead_k, wall_k).
static func params(d: int, over := {}) -> Dictionary:
	var n: int = over.get("n", Puzzle.pick([4, 4, 5, 5, 6, 6, 7, 7, 8, 8], d))
	var p := {"n": n, "beads": n + 1 if d < 10 else n,
		"walls": Puzzle.pick([0, 2, 0, 4, 3, 7, 6, 11, 8, 14], d)}
	if over.has("bead_k"):
		p.beads = maxi(3, roundi(n * float(over.bead_k)))
	if over.has("wall_k"):
		p.walls = roundi(n * float(over.wall_k))
	return p


## {n, path: Array[int], beads: {cell: number}, walls: {Vector2i(a,b) with a<b: true}}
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
		_backbite(path, n, rng)
	var total := path.size()
	var count: int = p.beads
	var beads := {path[0]: 1, path[total - 1]: count}
	# evenly spaced, with jitter
	for i in range(1, count - 1):
		var mid := float(i) * (total - 1) / (count - 1)
		var j := (total - 1.0) / (count - 1) * 0.3
		beads[path[clampi(roundi(mid + rng.randf_range(-j, j)), 1, total - 2)]] = i + 1
	var used := {}
	for i in total - 1:
		used[edge(path[i], path[i + 1])] = true
	var cand: Array[Vector2i] = []
	for c in n * n:
		if c % n < n - 1 and not used.has(edge(c, c + 1)):
			cand.append(edge(c, c + 1))
		if c + n < n * n and not used.has(edge(c, c + n)):
			cand.append(edge(c, c + n))
	var walls := {}
	for i in int(p.walls):
		if cand.is_empty():
			break
		walls[cand.pop_at(rng.randi_range(0, cand.size() - 1))] = true
	return {"n": n, "path": path, "beads": beads, "walls": walls, "count": count}


static func edge(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


static func adjacent(n: int, a: int, b: int) -> bool:
	if absi(a - b) == n:
		return true
	return absi(a - b) == 1 and floori(float(a) / n) == floori(float(b) / n)


static func _backbite(path: Array[int], n: int, rng: RandomNumberGenerator) -> void:
	var tail: int = path.back()
	var opts: Array[int] = []
	for nb in LilyGen.neighbours(n, tail):
		if nb != path[path.size() - 2]:
			opts.append(nb)
	if opts.is_empty():
		return
	var at := path.find(opts[rng.randi_range(0, opts.size() - 1)])
	var rest := path.slice(at + 1)
	rest.reverse()
	path.resize(at + 1)
	path.append_array(rest)
