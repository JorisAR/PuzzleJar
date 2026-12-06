class_name LoopGen
## Level generator + solver for Sugar Loop.
##
## Models the *settled* game: after each tap the belt may come all the way round, so
## everything with a home finds it. Jars are stored in the order the belt passes them.
## Players can always wait for that, and can pick when to tap, so a level solvable here
## is solvable for real.

const FULL := 4
const HINT_NODES := 2500


class State:
	var jars: Array[PackedInt32Array] = []   # top is the last element
	var belt := PackedInt32Array()           # waiting candies, count per colour
	var used := 0
	var prev: State                          # solver: the state this came from...
	var tapped := -1                         # ...the jar tapped there...
	var want := -1                           # ...and the colour to wait for first, -1 = any time

	func copy() -> State:
		var s := State.new()
		s.jars = jars.duplicate()
		s.belt = belt.duplicate()
		s.used = used
		return s

	func top(j: int) -> int:
		return -1 if jars[j].is_empty() else jars[j][-1]

	func run(j: int) -> int:
		var t := jars[j]
		var k := 0
		while k < t.size() and t[t.size() - 1 - k] == t[-1]:
			k += 1
		return k

	func sealed(j: int) -> bool:
		return jars[j].size() == FULL and run(j) == FULL

	func accepts(j: int, c: int) -> bool:
		return jars[j].is_empty() or (jars[j].size() < FULL and jars[j][-1] == c)

	func _add(j: int, c: int) -> void:
		var t := jars[j].duplicate() # packed arrays are shared between copies
		t.append(c)
		jars[j] = t

	func _drain(j: int, c: int) -> void:
		while belt[c] > 0 and accepts(j, c):
			belt[c] -= 1
			used -= 1
			_add(j, c)

	func done() -> bool:
		if used > 0:
			return false
		for j in jars.size():
			if not jars[j].is_empty() and not sealed(j):
				return false
		return true

	## Tap jar j. Returns every way it can settle (one, unless the jar empties while
	## several colours are waiting for it: then whoever comes round first gets in).
	func tap(j: int, cap: int) -> Array[State]:
		var out: Array[State] = []
		if jars[j].is_empty() or sealed(j):
			return out
		var c := top(j)
		var m := mini(run(j), cap - used)
		if m <= 0:
			return out
		var s := copy()
		s.jars[j] = jars[j].slice(0, jars[j].size() - m)
		var firsts: Array[int] = []
		if s.jars[j].is_empty():
			for x in s.belt.size():
				if s.belt[x] > 0:
					firsts.append(x)
		else:
			firsts.append(s.top(j))
		if firsts.is_empty():
			firsts.append(-1)
		for x in firsts:
			var k := s.copy()
			if x >= 0:
				k._drain(j, x)
			k.prev = self
			k.tapped = j
			k.want = x if firsts.size() > 1 else -1
			var left := m
			for i in range(1, k.jars.size() + 1):
				var to := (j + i) % k.jars.size()
				while left > 0 and k.accepts(to, c):
					k._add(to, c)
					left -= 1
			k.belt[c] += left
			k.used += left
			out.append(k)
		return out

	func score() -> int:
		var n := used
		for t in jars:
			for i in t.size():
				if i == 0 or t[i] != t[i - 1]:
					n += 3
		for c in belt:
			if c > 0:
				n += 2
		return n

	func key() -> String:
		return str(jars) + str(belt)


static func params(d: int) -> Dictionary:
	return {
		"colors": Puzzle.pick([3, 4, 4, 5, 5, 6, 6, 7, 7, 8], d),
		"spare": Puzzle.pick([1, 1, 0, 0, 0, 0, 0, 0, 0, 0], d),
		"hidden": Puzzle.pick([0.0, 0.0, 0.12, 0.2, 0.25, 0.32, 0.4, 0.45, 0.52, 0.6], d),
		"jam": Puzzle.pick([0.0, 0.04, 0.1, 0.18, 0.28, 0.38, 0.48, 0.6, 0.72, 0.85], d),
		"twins": Puzzle.pick([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.15, 0.25, 0.35, 0.5], d),
	}


## How many jars a deal has before spares.
static func jar_count(p: Dictionary) -> int:
	return int(p.colors) + roundi(int(p.colors) * float(p.twins))


## {state, cap, hidden: Array[PackedByteArray], jam}
static func make(d: int, rng: RandomNumberGenerator, host: GameScreen = null, over := {}) -> Dictionary:
	var p := params(d)
	p.merge(over, true)
	var best := {}
	var best_err := INF
	var n := jar_count(p) + int(p.spare)
	var budget := 300 + 80 * n
	var tries := 5 if n <= 10 else (3 if n <= 12 else 1) # big boards rarely jam as much as hard asks
	for attempt in 30:
		var s := _deal(p, rng)
		var low := await tightest(s, budget, host)
		if low == -1:
			continue
		if p.has("belt"): # the player picked the room, so no need to measure casual jams
			best = {"state": s, "cap": low + int(p.belt), "jam": -1.0, "low": low}
			break
		for cap in range(low, low + 6):
			var jam := await _casual(s, cap, rng, host)
			var err := absf(jam - float(p.jam))
			if err < best_err:
				best_err = err
				best = {"state": s, "cap": cap, "jam": jam, "low": low}
			if jam < float(p.jam):
				break # more belt only gets easier from here
		if best_err < 0.07 or (attempt >= tries and not best.is_empty()):
			break
	var hidden: Array[PackedByteArray] = []
	for t in (best.state as State).jars:
		var w := PackedByteArray()
		w.resize(t.size())
		for i in t.size() - 1:
			w[i] = 1 if rng.randf() < p.hidden else 0
		hidden.append(w)
	best["hidden"] = hidden
	return best


## The smallest belt the solver can clear the deal with, or -1. Climbs until something
## works, then tries smaller belts again with a much bigger budget, so "tightest" is as
## tight as a hard search can find, not just a quick one. It is still not a proof.
static func tightest(s: State, budget: int, host: GameScreen = null) -> int:
	# roomy belts solve almost at once, so start roomy and walk down: only the last step fails
	var low := -1
	for cap: int in [14, 24]:
		if not (await solve(s, cap, budget, host)).is_empty():
			low = cap
			break
	if low == -1:
		return -1
	var more := false
	while low > 3:
		if not (await solve(s, low - 1, budget * (3 if more else 1), host)).is_empty():
			low -= 1
		elif not more:
			more = true # one more look, much harder, before calling it
		else:
			break
	return low


static func _deal(p: Dictionary, rng: RandomNumberGenerator) -> State:
	var s := State.new()
	s.belt.resize(p.colors)
	# which colours get a second jar
	var order: Array[int] = []
	for c in int(p.colors):
		order.append(c)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := order[i]
		order[i] = order[j]
		order[j] = t
	var twins := order.slice(0, jar_count(p) - int(p.colors))
	while true:
		var bag: Array[int] = []
		for c in int(p.colors):
			for k in FULL * (2 if twins.has(c) else 1):
				bag.append(c)
		for i in range(bag.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t := bag[i]
			bag[i] = bag[j]
			bag[j] = t
		s.jars.clear()
		for j in bag.size() / FULL:
			s.jars.append(PackedInt32Array(bag.slice(j * FULL, (j + 1) * FULL)))
		var fine := true
		for j in s.jars.size():
			if s.run(j) >= 3: # nothing pre-solved
				fine = false
		if fine:
			break
	for k in int(p.spare):
		s.jars.insert(rng.randi_range(0, s.jars.size()), PackedInt32Array())
	return s


## How often a casual player jams: they tap something that visibly helps if they can
## see it, otherwise anything that isn't already sorted.
static func _casual(s: State, cap: int, rng: RandomNumberGenerator, host: GameScreen) -> float:
	var clock := Time.get_ticks_msec()
	var jams := 0.0
	var games := 24 if s.jars.size() <= 10 else 12 # big boards: fewer, longer games
	for game in games:
		var x := s.copy()
		var moves := 0
		while not x.done():
			if host:
				clock = await host.breathe(clock)
			moves += 1
			if x.used >= cap:
				jams += 1.0
				break
			if moves > 30 + 8 * x.jars.size():
				jams += 0.5
				break
			var good: Array[int] = []
			var any: Array[int] = []
			var all: Array[int] = []
			for j in x.jars.size():
				if x.jars[j].is_empty() or x.sealed(j):
					continue
				all.append(j)
				var c := x.top(j)
				var mono := x.run(j) == x.jars[j].size()
				var home := false
				for k in x.jars.size():
					if k != j and x.accepts(k, c) and not (mono and x.jars[k].is_empty()):
						home = true
				var under := -1 if mono else x.jars[j][x.jars[j].size() - 1 - x.run(j)]
				if home or (under >= 0 and x.belt[under] > 0):
					good.append(j)
				if not mono or home:
					any.append(j)
			var from := good if not good.is_empty() else (any if not any.is_empty() else all)
			var kids := x.tap(from[rng.randi_range(0, from.size() - 1)], cap)
			x = kids[rng.randi_range(0, kids.size() - 1)].copy()
	return jams / games


## A whole solution as {state key: [jar to tap, colour to wait for or -1]}, or {} if none
## was found within `limit` nodes. Greedy best-first.
static func solve(start: State, cap: int, limit: int, host: GameScreen = null) -> Dictionary:
	var clock := Time.get_ticks_msec()
	var root := start.copy()
	var buckets: Array = []
	buckets.resize(400)
	for i in buckets.size():
		buckets[i] = []
	buckets[mini(399, root.score())].append(root)
	var seen := {root.key(): true}
	var at := 0
	var nodes := 0
	while nodes < limit:
		while at < buckets.size() and buckets[at].is_empty():
			at += 1
		if at >= buckets.size():
			return {}
		nodes += 1
		if host and nodes % 20 == 0:
			clock = await host.breathe(clock)
		var s: State = buckets[at].pop_back()
		for j in s.jars.size():
			for k in s.tap(j, cap):
				if k.done():
					var plan := {}
					var x := k
					while x.prev:
						plan[x.prev.key()] = [x.tapped, x.want]
						x = x.prev
					return plan
				var key := k.key()
				if seen.has(key):
					continue
				seen[key] = true
				var sc := mini(399, k.score())
				buckets[sc].append(k)
				at = mini(at, sc)
	return {}
