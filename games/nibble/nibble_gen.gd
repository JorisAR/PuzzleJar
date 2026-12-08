class_name NibbleGen
@warning_ignore_start("integer_division")
## Builds a Nibble level by playing it: picks nibblers one by one on a sim with fewer seats
## than the player gets, never letting the last free seat go to someone who would just wait.
## That order is then dealt into lanes (each lane keeps it), so sending fronts in that
## order always clears the picture. The spare seats are the player's room for mistakes.

const SIZES: Array[int] = [10, 12, 12, 14, 16, 16, 18, 20, 22, 24]


static func params(d: int) -> Dictionary:
	return {
		"size": Puzzle.pick(SIZES, d),
		"levels": Puzzle.pick([3, 3, 4, 4, 5, 5, 5, 6, 6, 6], d),
		"seats": Puzzle.pick([5, 5, 4, 4, 3, 3, 3, 2, 2, 2], d),
		"slack": Puzzle.pick([3, 2, 2, 1, 1, 1, 0, 0, 0, 0], d),
		"lanes": Puzzle.pick([2, 3, 3, 3, 4, 4, 4, 5, 5, 5], d),
		"count": Puzzle.pick([8, 10, 13, 16, 19, 22, 26, 30, 34, 38], d),
		"p_exp": Puzzle.pick([0.95, 0.85, 0.75, 0.6, 0.5, 0.4, 0.35, 0.3, 0.25, 0.2], d),
		"pics": "auto",
		"target": Puzzle.pick([0.97, 0.93, 0.88, 0.82, 0.75, 0.66, 0.57, 0.48, 0.4, 0.32], d),
		"tries": Puzzle.pick([2, 3, 4, 5, 6, 7, 8, 9, 10, 12], d),
	}


## {w, h, idx, colors, name, lanes: [[[c, n], ...], ...], seats, order: [[c, n], ...], deal, rate}
## Builds a few candidate deals for one picture and keeps the one a casual bot wins about
## as often as the difficulty asks (`target`).
static func make(d: int, rng: RandomNumberGenerator, o := {}) -> Dictionary:
	var ctx := _begin(d, rng, o)
	while not _try(ctx, rng):
		pass
	return _end(ctx)


## make(), spread over frames.
static func make_async(d: int, rng: RandomNumberGenerator, o: Dictionary, host: GameScreen) -> Dictionary:
	var ctx := _begin(d, rng, o)
	var clock := Time.get_ticks_msec()
	while not _try(ctx, rng):
		clock = await host.breathe(clock)
	return _end(ctx)


static func _begin(d: int, rng: RandomNumberGenerator, o: Dictionary) -> Dictionary:
	var p := params(d)
	p.merge(o, true)
	var pic := picture(int(p.size), int(p.levels), String(p.pics), rng)
	return {"p": p, "pic": pic, "best": {}, "err": INF, "t": 0}


## One more candidate; true when done.
static func _try(ctx: Dictionary, rng: RandomNumberGenerator) -> bool:
	var p: Dictionary = ctx.p
	var lv := _deal(ctx.pic, p, rng)
	lv.rate = bot_rate(ctx.pic, int(p.seats), lv.lanes, BOT_RUNS, rng)
	var err := absf(float(lv.rate) - float(p.target))
	if err < float(ctx.err):
		ctx.best = lv
		ctx.err = err
	ctx.t = int(ctx.t) + 1
	return float(ctx.err) <= 0.07 or int(ctx.t) >= int(p.tries)


static func _end(ctx: Dictionary) -> Dictionary:
	var pic: Dictionary = ctx.pic
	var best: Dictionary = ctx.best
	best.merge({"w": pic.w, "h": pic.h, "idx": pic.idx, "colors": pic.colors, "name": pic.name, "seats": ctx.p.seats})
	return best


## One playthrough order (a sim with fewer seats than the player gets, never giving the last
## free seat to someone who would wait) dealt into lanes. {lanes, order, deal}
static func _deal(pic: Dictionary, p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var w: int = pic.w
	var h: int = pic.h
	var seats: int = p.seats
	var sim := NibbleSim.make(w, h, pic.idx, maxi(1, seats - int(p.slack)))
	var un := {}
	for v: int in pic.idx:
		un[v] = int(un.get(v, 0)) + 1
	var avg := float(w * h) / float(p.count)
	var lo := maxi(1, roundi(avg * 0.5))
	var hi := maxi(lo + 1, roundi(avg * 1.6))
	var order: Array = []
	var guard := 0
	while _total(un) > 0 and guard < 5000:
		guard += 1
		var ex := sim.exposed_colours()
		var forced := sim.free_seats() <= 1
		var c: int
		var n := rng.randi_range(lo, hi)
		if forced or rng.randf() < float(p.p_exp):
			c = _weighted(ex, un, rng)
			n = mini(n, sim.reach(c) if forced else int(un[c]))
		else:
			var any: Array[int] = []
			for k: int in un:
				if int(un[k]) > 0:
					any.append(k)
			any.sort()
			c = _weighted(any, un, rng)
			n = mini(n, int(un[c]))
		var rest: int = int(un[c]) - n
		if rest > 0 and rest < lo and not forced:
			n = un[c]
		n = maxi(n, 1)
		sim.send(c, n)
		sim.settle()
		un[c] = int(un[c]) - n
		order.append([c, n])
	assert(sim.left == 0, "nibble: generator left cells")
	var k: int = p.lanes
	var lanes: Array = []
	var deal: Array[int] = []
	for i in k:
		lanes.append([])
	for i in order.size():
		var at := rng.randi_range(0, k - 1)
		# don't let one lane hog the start, or there's nothing to choose between
		if i < k:
			at = i
		(lanes[at] as Array).append(order[i])
		deal.append(at)
	return {"deal": deal, "lanes": lanes, "order": order}


const BOT_RUNS := 5
const BOT_SLIP := 0.15     # share of sends the bot makes without looking


## Share of games a casual player wins: sends a front that can eat its fill right now
## (any of them), sometimes just any front, and when nothing fits, parks a random one.
## It waits for a seat but not for eating to finish.
static func bot_rate(pic: Dictionary, seats: int, lanes: Array, runs: int, rng: RandomNumberGenerator) -> float:
	var wins := 0
	for r in runs:
		var sim := NibbleSim.make(pic.w, pic.h, pic.idx, seats)
		var ptr := PackedInt32Array()
		ptr.resize(lanes.size())
		var cool := 0
		var ok := false
		for step in 40000:
			if sim.left == 0:
				ok = true
				break
			cool -= 1
			if sim.free_seats() > 0 and cool <= 0:
				var any: Array[int] = []
				var good: Array[int] = []
				for k in lanes.size():
					if ptr[k] < (lanes[k] as Array).size():
						any.append(k)
						var it: Array = lanes[k][ptr[k]]
						if sim.reach(it[0]) >= int(it[1]):
							good.append(k)
				if not any.is_empty():
					var pick := good if not good.is_empty() and rng.randf() >= BOT_SLIP else any
					var k: int = pick[rng.randi_range(0, pick.size() - 1)]
					var it: Array = lanes[k][ptr[k]]
					ptr[k] += 1
					sim.send(it[0], it[1])
					cool = 4
			if sim.step().is_empty() and sim.stuck():
				break
		if ok:
			wins += 1
	return wins / float(runs)


static func picture(size: int, levels: int, pics: String, rng: RandomNumberGenerator) -> Dictionary:
	var art := pics == "art" or (pics == "auto" and rng.randf() < 0.5)
	if not art:
		return Pixels.swirl(size, size, levels, rng)
	var a := Pixels.art(rng.randi_range(0, Pixels.ART.size() - 1))
	var s := 1 if size < 18 else 2
	var aw: int = a.w
	var ah: int = a.h
	# one cell of sky all round, so the treat has an outside to be eaten from
	var w := aw * s + 2
	var h := ah * s + 2
	var colors: Array[Color] = (a.colors as Array[Color]).duplicate()
	var sky_a := colors.size()
	# sky and tablecloth: the two soft colours that stand out most from the treat
	var soft: Array[Color] = [Color("cfe9ff"), Color("d6f2df"), Color("fff0c2"), Color("ffd9e4"), Color("e4dcff"), Color("ffe0c7")]
	soft.sort_custom(func(x: Color, y: Color) -> bool: return _gap(x, colors) > _gap(y, colors))
	colors.append(soft[0])
	soft.remove_at(0)
	soft.sort_custom(func(x: Color, y: Color) -> bool: return _gap(x, colors) > _gap(y, colors))
	colors.append(soft[0])
	var table := h - maxi(2, h / 4)
	var idx := PackedInt32Array()
	for y in h:
		for x in w:
			var ax := (x - 1) / s if x >= 1 else -1
			var ay := (y - 1) / s if y >= 1 else -1
			var v := -1
			if ax >= 0 and ay >= 0 and ax < aw and ay < ah:
				v = a.idx[ay * aw + ax]
			if v < 0:
				v = sky_a + (1 if y >= table else 0)
			idx.append(v)
	return {"w": w, "h": h, "idx": idx, "colors": colors, "name": a.name}


## How far c is from the nearest of `cols`.
static func _gap(c: Color, cols: Array[Color]) -> float:
	var g := INF
	for k in cols:
		g = minf(g, Vector3(c.r - k.r, c.g - k.g, c.b - k.b).length())
	return g


static func _total(un: Dictionary) -> int:
	var t := 0
	for k: int in un:
		t += int(un[k])
	return t


static func _weighted(keys: Array[int], un: Dictionary, rng: RandomNumberGenerator) -> int:
	var sum := 0
	for k in keys:
		sum += int(un[k])
	var r := rng.randi_range(0, maxi(0, sum - 1))
	for k in keys:
		r -= int(un[k])
		if r < 0:
			return k
	return keys[0]


## Lanes to send, in order, to clear the picture from here; [] if none found in the budget.
static func solve(sim: NibbleSim, lanes: Array, ptr: PackedInt32Array, budget := 1500) -> Array:
	var path: Array = []
	var nodes := [0]
	sim = sim.clone()
	sim.settle()
	if _dfs(sim, lanes, ptr.duplicate(), path, nodes, budget):
		return path
	return []


static func _dfs(sim: NibbleSim, lanes: Array, ptr: PackedInt32Array, path: Array, nodes: Array, budget: int) -> bool:
	if sim.left == 0:
		return true
	if nodes[0] >= budget or sim.free_seats() == 0:
		return false
	var good: Array[int] = []
	var rest: Array[int] = []
	for k in lanes.size():
		if ptr[k] >= (lanes[k] as Array).size():
			continue
		var it: Array = lanes[k][ptr[k]]
		if int(it[1]) <= sim.reach(it[0]):
			good.append(k)
		else:
			rest.append(k)
	for k: int in good + rest:
		nodes[0] += 1
		var s2 := sim.clone()
		var it: Array = lanes[k][ptr[k]]
		s2.send(it[0], it[1])
		s2.settle()
		if s2.stuck():
			continue
		ptr[k] += 1
		path.append(k)
		if _dfs(s2, lanes, ptr, path, nodes, budget):
			return true
		ptr[k] -= 1
		path.pop_back()
		if nodes[0] >= budget:
			return false
	return false
