class_name SweetGen
## Level generator + solver for Sweet Line.
##
## The model is the *settled* game: after each pop the belt is allowed to come all
## the way round, so every wanted candy leaves it. Players can always choose to
## wait for that, so a level that is solvable here is solvable for real.

const NEED := 3
const HINT_NODES := 2500


class State:
	var tubes: Array[PackedInt32Array] = []   # top of the jar is the last element
	var open_c := PackedInt32Array()          # colour per open box, -1 = none
	var open_n := PackedInt32Array()          # how many it already holds
	var queue := PackedInt32Array()
	var q := 0
	var belt := PackedInt32Array()            # count per colour
	var used := 0
	var first := -1                           # first move on the path to this state

	func copy() -> State:
		var s := State.new()
		s.tubes = tubes.duplicate()
		s.open_c = open_c.duplicate()
		s.open_n = open_n.duplicate()
		s.queue = queue
		s.q = q
		s.belt = belt.duplicate()
		s.used = used
		s.first = first
		return s

	func settle() -> void:
		var again := true
		while again:
			again = false
			for c in belt.size():
				while belt[c] > 0:
					var b := SweetGen.best_box(open_c, open_n, c)
					if b == -1:
						break
					belt[c] -= 1
					used -= 1
					open_n[b] += 1
					if open_n[b] == NEED:
						open_c[b] = queue[q] if q < queue.size() else -1
						open_n[b] = 0
						q += 1
						again = true

	func pop(t: int, cap: int) -> int:
		var tube := tubes[t].duplicate() # packed arrays are shared between copies
		if tube.is_empty():
			return 0
		var c := tube[tube.size() - 1]
		var k := 0
		while not tube.is_empty() and tube[tube.size() - 1] == c and used < cap:
			tube.remove_at(tube.size() - 1)
			belt[c] += 1
			used += 1
			k += 1
		tubes[t] = tube
		return k

	func done() -> bool:
		for t in tubes:
			if not t.is_empty():
				return false
		return true # remaining belt candies always match the remaining boxes

	func key() -> String:
		var s := ""
		for t in tubes:
			s += str(t.size()) + ","
		return s + str(open_c) + str(open_n) + str(q)


## With several boxes of one colour, the fullest (then leftmost) takes the candy.
static func best_box(open_c: PackedInt32Array, open_n: PackedInt32Array, c: int) -> int:
	var best := -1
	for i in open_c.size():
		if open_c[i] == c and open_n[i] < NEED and (best == -1 or open_n[i] > open_n[best]):
			best = i
	return best


static func params(d: int) -> Dictionary:
	return {
		"colors": Puzzle.pick([3, 3, 4, 4, 5, 5, 6, 6, 7, 8], d),
		"tubes": Puzzle.pick([3, 4, 4, 5, 5, 6, 6, 6, 6, 6], d),
		"orders": Puzzle.pick([4, 5, 6, 7, 8, 10, 11, 12, 12, 12], d),
		"open": 2 if d <= 2 else 3,
		"wrapped": Puzzle.pick([0.0, 0.0, 0.0, 0.0, 0.0, 0.12, 0.2, 0.28, 0.35, 0.42], d),
		"jam": Puzzle.pick([0.0, 0.03, 0.08, 0.15, 0.24, 0.35, 0.47, 0.6, 0.74, 0.88], d),
	}


## {state: State, cap: int, wrapped: Array[PackedByteArray], jam: float}
##
## Deals jars, finds the smallest belt the solver can manage, then widens it until a
## casual simulated player jams about as often as this difficulty asks for.
static func make(d: int, rng: RandomNumberGenerator, host: GameScreen = null, over := {}) -> Dictionary:
	var p := params(d)
	p.merge(over, true)
	p.orders = maxi(p.orders, p.colors)
	var best := {}
	var best_err := INF
	for attempt in 40:
		var s := _random_state(p, rng)
		var low := await _min_cap(s, host)
		if low == -1:
			continue
		for cap in range(low, mini(13, low + 6)):
			var jam := await _casual_jam_rate(s, cap, rng, host)
			var err := absf(jam - float(p.jam))
			if err < best_err:
				best_err = err
				best = {"state": s, "cap": cap, "jam": jam, "low": low}
			if jam < float(p.jam):
				break # more belt only gets easier from here
		if best_err < 0.07 or (attempt >= 4 and not best.is_empty()):
			break
	if p.has("belt"): # the player picked: this many more than the tightest solvable belt
		best.cap = mini(13, int(best.low) + int(p.belt))
	var wrapped: Array[PackedByteArray] = []
	var st: State = best.state
	for t in st.tubes:
		var w := PackedByteArray()
		w.resize(t.size())
		for i in t.size() - 1:
			w[i] = 1 if rng.randf() < p.wrapped else 0
		wrapped.append(w)
	best["wrapped"] = wrapped
	return best


## A casual player taps something an open box wants if they can see one, otherwise
## anything. 24 games of that is a fair feel for how forgiving a level is.
static func _casual_jam_rate(s: State, cap: int, rng: RandomNumberGenerator, host: GameScreen) -> float:
	var clock := Time.get_ticks_msec()
	var jams := 0
	for game in 24:
		if host:
			clock = await host.breathe(clock)
		var x := s.copy()
		x.settle()
		while not x.done():
			if x.used >= cap:
				jams += 1
				break
			var good: Array[int] = []
			var any: Array[int] = []
			for i in x.tubes.size():
				var t := x.tubes[i]
				if t.is_empty():
					continue
				any.append(i)
				if x.open_c.has(t[t.size() - 1]):
					good.append(i)
			var from := good if not good.is_empty() else any
			x.pop(from[rng.randi_range(0, from.size() - 1)], cap)
			x.settle()
	return jams / 24.0


static func _random_state(p: Dictionary, rng: RandomNumberGenerator) -> State:
	var s := State.new()
	var orders: Array[int] = []
	for i in int(p.orders):
		orders.append(i % int(p.colors))
	_shuffle(orders, rng)
	var bag: Array[int] = []
	for c in orders:
		for k in NEED:
			bag.append(c)
	_shuffle(bag, rng)
	for i in int(p.tubes):
		s.tubes.append(PackedInt32Array())
	for i in bag.size():
		s.tubes[i % int(p.tubes)].append(bag[i])
	s.queue = PackedInt32Array(orders)
	for i in int(p.open):
		s.open_c.append(orders[i] if i < orders.size() else -1)
		s.open_n.append(0)
	s.q = int(p.open)
	s.belt.resize(int(p.colors))
	return s


static func _shuffle(a: Array[int], rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := a[i]
		a[i] = a[j]
		a[j] = t


static func _min_cap(s: State, host: GameScreen) -> int:
	for cap in range(4, 12):
		var m := await solve(s, cap, 500, host)
		if m != -1:
			return cap
	return -1


## First move of a solution, or -1 if none was found within `limit` nodes.
static func solve(start: State, cap: int, limit: int, host: GameScreen = null) -> int:
	var clock := Time.get_ticks_msec()
	var root := start.copy()
	root.first = -1
	root.settle()
	var stack: Array[State] = [root]
	var seen := {}
	var nodes := 0
	while not stack.is_empty() and nodes < limit:
		nodes += 1
		if host and nodes % 20 == 0:
			clock = await host.breathe(clock)
		var s: State = stack.pop_back()
		var kids: Array[State] = []
		for t in s.tubes.size():
			if s.tubes[t].is_empty() or s.used >= cap:
				continue
			var k := s.copy()
			k.pop(t, cap)
			k.settle()
			if k.first == -1:
				k.first = t
			if k.done():
				return k.first
			var key := k.key()
			if not seen.has(key):
				seen[key] = true
				kids.append(k)
		# try the emptiest belt first (pushed last); ties keep jar order on every platform
		for u in range(cap, -1, -1):
			for k in kids:
				if k.used == u:
					stack.append(k)
	return -1
