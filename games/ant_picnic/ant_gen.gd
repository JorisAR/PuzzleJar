class_name AntGen
## Lays out an Ant Picnic blanket, then keeps one that's fair at this difficulty:
## a beam search must find a winning line (so it can be won), and a casual bot that plays
## the best of a few random turns should win about as often as the difficulty asks.
## Everything is async (pass a GameScreen to spread work over frames, or null).

const CAKE_AT: Array[Vector2i] = [Vector2i(2, 7), Vector2i(3, 7)]


static func params(d: int) -> Dictionary:
	return {
		"rounds": Puzzle.pick([4, 4, 5, 5, 5, 6, 6, 6, 7, 7], d),
		"start": Puzzle.pick([2, 3, 4, 5, 5, 6, 6, 6, 6, 6], d),
		"wave": Puzzle.pick([0.8, 1.1, 1.5, 1.8, 2.0, 2.2, 2.3, 2.4, 2.4, 2.6], d),
		"soldiers": Puzzle.pick([0.0, 0.0, 0.1, 0.15, 0.2, 0.25, 0.3, 0.35, 0.4, 0.45], d),
		"rocks": Puzzle.pick([2, 2, 3, 3, 3, 3, 4, 4, 4, 4], d),
		"jams": Puzzle.pick([3, 3, 2, 2, 2, 2, 2, 2, 1, 1], d),
		"cake": Puzzle.pick([4, 4, 3, 3, 3, 2, 2, 2, 2, 2], d),
		"hp": Puzzle.pick([3, 3, 3, 3, 2, 2, 2, 2, 2, 2], d),
		"gummies": Puzzle.pick([3, 3, 3, 3, 3, 3, 3, 3, 2, 2], d),
		"move": Puzzle.pick([3, 3, 3, 3, 3, 3, 3, 2, 2, 2], d),
		"target": Puzzle.pick([0.95, 0.9, 0.82, 0.74, 0.65, 0.56, 0.47, 0.38, 0.3, 0.22], d),
		"tries": Puzzle.pick([4, 4, 6, 6, 8, 8, 10, 12, 14, 16], d),
	}


## {sim: AntSim (round 1, ants planned), rate, plan}
static func make(d: int, rng: RandomNumberGenerator, o: Dictionary, host: GameScreen) -> Dictionary:
	var p := params(d)
	p.merge(o, true)
	var clock := Time.get_ticks_msec()
	var best := {}
	var best_err := INF
	for t in int(p.tries) + 12:
		var s := build(p, rng)
		if idle_wins(s): # it has to need you
			continue
		var rate := await casual_rate(s, rng, 4, host)
		var err := absf(rate - float(p.target))
		if err < best_err or best.is_empty():
			var line := await solve(s, rng, 6, 36, host)
			if not line.is_empty():
				best = {"sim": s, "rate": rate, "plan": line}
				best_err = err
		if not best.is_empty() and (best_err <= 0.13 or t + 1 >= int(p.tries)):
			break
		if host:
			clock = await host.breathe(clock)
	if best.is_empty(): # nothing provably winnable turned up: a calm blanket always is
		p.wave = 0.0
		p.start = 1
		var s := build(p, rng)
		best = {"sim": s, "rate": 1.0, "plan": await solve(s, rng, 6, 36, host)}
	return best


static func build(p: Dictionary, rng: RandomNumberGenerator) -> AntSim:
	var W := AntSim.W
	var H := AntSim.H
	for attempt in 50:
		var s := AntSim.new()
		s.tile.resize(W * H)
		s.tile.fill(AntSim.GRASS)
		for c in CAKE_AT:
			s.tile[c.y * W + c.x] = AntSim.CAKE
		var keep := {} # around the cake and the top row stay open
		for c in CAKE_AT:
			for dd in AntSim.DIRS:
				keep[c + dd] = true
		for k in int(p.rocks):
			_drop(s, rng, AntSim.ROCK, 1, 6, keep)
		for k in int(p.jams):
			_drop(s, rng, AntSim.JAM, 1, 6, keep)
		s._make_dist()
		var open := 0
		for x in W:
			if s.dist(Vector2i(x, 0)) < 999:
				open += 1
		if open < 4:
			continue
		s.cake = int(p.cake)
		s.cake_max = s.cake
		s.move = int(p.move)
		s.rounds = int(p.rounds)
		for k in int(p.gummies):
			var g := _free(s, rng, 4, 6)
			if g.x >= 0:
				s.add_gummy(g, int(p.hp))
		for k in int(p.start):
			var a := _free(s, rng, 1, 4)
			if a.x >= 0:
				s.add_ant(a, "s" if rng.randf() < float(p.soldiers) else "a")
		for r in s.rounds:
			var n := floori(float(p.wave)) + (1 if rng.randf() < fmod(float(p.wave), 1.0) else 0)
			var cols: Array[int] = []
			for x in W:
				if s.dist(Vector2i(x, 0)) < 999:
					cols.append(x)
			var wave: Array = []
			for k in mini(n, cols.size()):
				var x: int = cols.pop_at(rng.randi_range(0, cols.size() - 1))
				wave.append([x, "s" if rng.randf() < float(p.soldiers) else "a"])
			s.spawns.append(wave)
		s.plan_all()
		return s
	var plain := AntSim.new() # can't really happen: an empty blanket
	plain.tile.resize(W * H)
	plain.tile.fill(AntSim.GRASS)
	for c in CAKE_AT:
		plain.tile[c.y * W + c.x] = AntSim.CAKE
	plain._make_dist()
	plain.add_gummy(Vector2i(2, 5), 3)
	plain.spawns = [[]]
	plain.rounds = 1
	return plain


static func _drop(s: AntSim, rng: RandomNumberGenerator, what: int, y0: int, y1: int, keep: Dictionary) -> void:
	for k in 30:
		var p := Vector2i(rng.randi_range(0, AntSim.W - 1), rng.randi_range(y0, y1))
		if not keep.has(p) and s.tile_at(p) == AntSim.GRASS:
			s.tile[p.y * AntSim.W + p.x] = what
			return


static func _free(s: AntSim, rng: RandomNumberGenerator, y0: int, y1: int) -> Vector2i:
	for k in 60:
		var p := Vector2i(rng.randi_range(0, AntSim.W - 1), rng.randi_range(y0, y1))
		if s.is_free(p):
			return p
	return Vector2i(-1, -1)


## Would the cake survive with nobody lifting a finger?
static func idle_wins(start: AntSim) -> bool:
	var z := start.clone()
	while not z.won() and not z.lost():
		for g: Dictionary in z.gummies():
			z.rest(g.id)
		z.end_turn()
	return z.won()


## Beam search over random turns. Returns the turns of a winning line from `start`
## ([[ [gid, to, aid], ... ], ...]), or [] if none turned up.
static func solve(start: AntSim, rng: RandomNumberGenerator, beam: int, samples: int, host: GameScreen) -> Array:
	var clock := Time.get_ticks_msec()
	var states: Array = [[start, []]]
	for depth in 12:
		var next: Array = []
		for st: Array in states:
			var s0: AntSim = st[0]
			for k in samples:
				var s := s0.clone()
				var turn := s.random_turn(rng)
				s.end_turn()
				if s.won():
					return (st[1] as Array) + [turn]
				if s.lost():
					continue
				next.append([s, (st[1] as Array) + [turn], s.score()])
			if host:
				clock = await host.breathe(clock)
		if next.is_empty():
			return []
		next.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
		states = next.slice(0, beam)
	return []


## Share of games a casual player wins: each round, the best of three random turns,
## judged only by how the board looks once the ants have moved.
static func casual_rate(start: AntSim, rng: RandomNumberGenerator, runs: int, host: GameScreen) -> float:
	var clock := Time.get_ticks_msec()
	var wins := 0
	for r in runs:
		var s := start.clone()
		while not s.won() and not s.lost():
			var best: AntSim = null
			for k in 3:
				var t := s.clone()
				t.random_turn(rng, 0.65)
				t.end_turn()
				if best == null or t.score() > best.score():
					best = t
			s = best
		if s.won():
			wins += 1
		if host:
			clock = await host.breathe(clock)
	return wins / float(runs)
