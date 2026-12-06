class_name MarchGen
## Gummy March levels: gate pairs, fruit waves, then a boss with flavour layers, laid out
## along a track that scrolls toward the squad.
##
## Every gate pair spans the whole track, so a level is a fixed number of left/right choices.
## A coarse model of play (bears, flavour, a damage budget per wave, a greedy boss fight) runs
## over every route at once, merging routes that reach the same bears and flavour. Fruit
## toughness is then tuned until the share of winning routes matches the difficulty, and at
## least one route always wins in the model. Pumping gates by shooting them isn't modelled,
## so it's pure bonus.

const W := 640.0
const LINE := 900.0          # squad's screen y; a track thing at y arrives when scroll == y
const RANGE := 540.0         # how far shots fly
const SPEED := 140.0         # track px/s before the Pace option
const ROW := 78.0
const FIRE := 0.09           # seconds between shots
const BOSS_EFF := 0.6        # gates keep pulling you off the boss
const BOSS_R := 96.0
const BOSS_STOP := 500.0     # boss parks this far above the squad
const BOSS_GAP := 600.0      # track px between boss gate pairs
const CAP := 999

## Base toughness and how many bears a fruit eats if it gets through.
const KINDS: Array[Dictionary] = [
	{"r": 22.0, "hp": 1.5, "bite": 1},
	{"r": 33.0, "hp": 4.0, "bite": 3},
	{"r": 48.0, "hp": 12.0, "bite": 7},
]
## Index = flavour = Pal.CANDY colour.
const FLAVOURS: Array[String] = ["Strawberry", "Blueberry", "Lemon", "Lime", "Grape"]


## Damage per second for a squad of n. Sublinear, so flavour matters more than headcount.
static func dps(n: int) -> float:
	return 2.0 + 4.0 * sqrt(maxf(0.0, n))


static func params(d: int) -> Dictionary:
	return {
		"segments": Puzzle.pick([5, 5, 6, 6, 7, 7, 8, 8, 9, 9], d),
		"flavours": Puzzle.pick([3, 3, 3, 4, 4, 4, 4, 5, 5, 5], d),
		"layers": Puzzle.pick([2, 2, 2, 3, 3, 3, 4, 4, 4, 5], d),
		"chip": lerpf(0.4, 0.12, Puzzle.k(d)),           # wrong-flavour damage share
		"eff": lerpf(0.5, 0.8, Puzzle.k(d)),             # share of fire the model expects to land
		"win": Puzzle.pick([0.8, 0.6, 0.45, 0.35, 0.27, 0.2, 0.14, 0.09, 0.05, 0.02], d),
		"mid": Puzzle.pick([0.1, 0.15, 0.2, 0.25, 0.28, 0.3, 0.32, 0.34, 0.35, 0.36], d),
		"big": Puzzle.pick([0.0, 0.0, 0.05, 0.08, 0.1, 0.12, 0.15, 0.17, 0.2, 0.22], d),
		"mix": lerpf(0.25, 0.6, Puzzle.k(d)),            # chance a wave changes flavour halfway
		"start": 8,
	}


static func gate(k: String, v: int) -> Dictionary:
	return {"k": k, "v": v}


static func gate_text(g: Dictionary) -> String:
	match g.k:
		"add":
			return ("+%d" if g.v >= 0 else "−%d") % absi(g.v)
		"mul":
			return "×%d" % g.v
	return FLAVOURS[g.v]


## (bears, flavour) after walking through g.
static func through(n: int, f: int, g: Dictionary) -> Vector2i:
	match g.k:
		"add":
			return Vector2i(clampi(n + g.v, 0, CAP), f)
		"mul":
			return Vector2i(clampi(n * g.v, 0, CAP), f)
	return Vector2i(n, g.v)


# --- building ----------------------------------------------------------------

static func make(d: int, r: RandomNumberGenerator, host: GameScreen = null) -> Dictionary:
	var p := params(d)
	var clock := Time.get_ticks_msec()
	for attempt in 12:
		var lv := _layout(p, r)
		# boss toughness follows what a good route can bring to it
		lv.boss.hp = 0.0
		var pre := evaluate(lv, 0.1, false)
		if pre.best <= 0:
			continue
		lv.boss.hp = dps(roundi(pre.best * 0.5)) * 3.2
		if host:
			clock = await host.breathe(clock)
		var lo := 0.05
		if evaluate(lv, lo).frac <= 0.0:
			continue
		var hi := 8.0
		for i in 14:
			var mid := (lo + hi) * 0.5
			if evaluate(lv, mid).frac > p.win:
				lo = mid
			else:
				hi = mid
			if host:
				clock = await host.breathe(clock)
		lv.m = lo
		var e := evaluate(lv, lo)
		lv.frac = e.frac
		lv.wins = e.wins
		lv.routes = e.routes
		return lv
	# every layout failed: fall back to a gentle one so the player still gets a level
	var easy := _layout(params(1), r)
	easy.boss.hp = dps(10) * 2.0
	easy.m = 0.05
	var e2 := evaluate(easy, 0.05)
	easy.frac = e2.frac
	easy.wins = e2.wins
	easy.routes = e2.routes
	return easy


static func _layout(p: Dictionary, r: RandomNumberGenerator) -> Dictionary:
	var nf: int = p.flavours
	var lv := {"gates": [], "fruit": [], "waves": [], "boss": {}, "chip": p.chip, "eff": p.eff,
		"start_n": p.start, "start_f": r.randi_range(0, nf - 1), "m": 1.0}
	var y := 620.0
	var segs: int = p.segments
	var guess: int = lv.start_f      # what the player probably is by now
	for s in segs:
		var prog := s / float(maxi(1, segs - 1))
		var main := r.randi_range(0, nf - 1)
		if s == 0 and r.randf() < 0.5:
			main = guess
		var other := (main + r.randi_range(1, nf - 1)) % nf
		lv.gates.append({"y": y, "g": _pair(r, prog, main, other, guess), "boss": false})
		var start := y + r.randf_range(240.0, 340.0)
		var rows := r.randi_range(3, 5) + roundi(prog * 2.0)
		var split := rows if r.randf() >= p.mix else rows - maxi(1, rows / 2)
		var ids: Array[int] = []
		for i in rows:
			var fy := start + i * ROW
			var fl := main if i < split else other
			var count := r.randi_range(1, 3)
			for j in count:
				var roll := r.randf()
				var kind := 2 if roll < p.big else (1 if roll < p.big + p.mid else 0)
				if kind == 2 and count > 2:
					kind = 1
				var x := r.randf_range(90.0, W - 90.0) if count == 1 else lerpf(100.0, W - 100.0, j / float(count - 1)) + r.randf_range(-24.0, 24.0)
				var ff := fl
				if nf >= 4 and r.randf() < 0.1:
					ff = r.randi_range(0, nf - 1)  # the odd stray
				ids.append(lv.fruit.size())
				lv.fruit.append({"x": x, "y": fy + r.randf_range(-10.0, 10.0), "f": ff, "kind": kind,
					"hp0": KINDS[kind].hp * (1.0 + 1.3 * prog)})
		lv.waves.append({"start": start, "end": start + (rows - 1) * ROW + 10.0, "ids": ids})
		y = start + (rows - 1) * ROW + r.randf_range(300.0, 400.0)
		guess = main
	# the boss rolls in, parks, then creeps toward the squad while gate pairs keep coming
	var layers: Array[int] = []
	var nl: int = p.layers
	for i in nl:
		var c := r.randi_range(0, nf - 1)
		while not layers.is_empty() and c == layers[-1]:
			c = r.randi_range(0, nf - 1)
		layers.append(c)
	var secs := 6.0 + 6.0 * nl
	var park := y + 200.0
	var bg: Array = []
	var pairs: Array = []
	var count := ceili(secs * SPEED / BOSS_GAP) + 2
	for j in count:
		var a := layers[j % nl]
		var b := layers[(j + 1 + r.randi_range(0, maxi(0, nl - 2))) % nl]
		if b == a:
			b = (a + r.randi_range(1, nf - 1)) % nf
		var roll := r.randf()
		var gb := gate("fl", b)
		if roll < 0.2:
			gb = gate("add", r.randi_range(3, 8))
		elif roll < 0.3:
			gb = gate("add", -r.randi_range(2, 6))
		var pair := [gate("fl", a), gb]
		if r.randf() < 0.5:
			pair.reverse()
		var gy := park + 260.0 + j * BOSS_GAP
		bg.append(gy)
		pairs.append({"y": gy, "g": pair, "boss": true})
		lv.gates.append(pairs[-1])
	lv.boss = {"park": park, "y": park + BOSS_STOP, "layers": layers, "secs": secs,
		"creep": (BOSS_STOP - BOSS_R - 40.0) / secs, "hp": 0.0, "gate_ys": bg, "pairs": pairs}
	return lv


## One gate pair. The model decides whether it's kind or cruel; this just makes it a real choice.
static func _pair(r: RandomNumberGenerator, prog: float, main: int, other: int, guess: int) -> Array:
	var small := roundi(lerpf(3.0, 9.0, prog)) + r.randi_range(0, 3)
	var big := roundi(lerpf(6.0, 18.0, prog)) + r.randi_range(0, 5)
	var hurt := roundi(lerpf(2.0, 10.0, prog)) + r.randi_range(0, 3)
	var pair: Array
	var roll := r.randf()
	if main == guess:
		# already the right flavour: grow, but how?
		if roll < 0.5:
			pair = [gate("add", big), gate("mul", 2)]
		elif roll < 0.8:
			pair = [gate("add", small), gate("fl", other)]
		else:
			pair = [gate("add", -hurt), gate("fl", other)]
	elif roll < 0.4:
		pair = [gate("fl", main), gate("add", big)]          # switch, or grow and stay wrong?
	elif roll < 0.6:
		pair = [gate("fl", main), gate("mul", 2)]
	elif roll < 0.8:
		pair = [gate("fl", main), gate("fl", other)]          # the wave turns halfway: pick your half
	else:
		pair = [gate("fl", other), gate("add", -hurt)]        # a trap either way
	if r.randf() < 0.5:
		pair.reverse()
	return pair


# --- model -------------------------------------------------------------------

## Runs every route at once. frac = share of routes that win; best = most bears anyone
## brings to the boss.
static func evaluate(lv: Dictionary, m: float, boss := true) -> Dictionary:
	var states := {lv.start_n * 8 + lv.start_f: 1.0}
	var prev_end := 0.0
	var waves: Array = lv.waves
	var segs := waves.size()
	for s in segs:
		var g: Array = lv.gates[s].g
		var next := {}
		for key: int in states:
			for side in 2:
				var o := through(key / 8, key % 8, g[side])
				if o.x <= 0:
					continue
				var k2 := o.x * 8 + o.y
				next[k2] = next.get(k2, 0.0) + states[key]
		var w: Dictionary = waves[s]
		states = {}
		for key: int in next:
			var left := _wave(key / 8, key % 8, w, lv, m, prev_end)
			if left > 0:
				var k3 := left * 8 + key % 8
				states[k3] = states.get(k3, 0.0) + next[key]
		prev_end = w.end
	var routes := pow(2.0, segs)
	var best := 0
	var won := 0.0
	for key: int in states:
		best = maxi(best, key / 8)
		if not boss or boss_ok(key / 8, key % 8, lv, m):
			won += states[key]
	return {"frac": won / routes, "best": best, "wins": won, "routes": routes}


## Bears left after a wave, given a damage budget for the time it's in range.
static func _wave(n: int, f: int, w: Dictionary, lv: Dictionary, m: float, prev_end: float) -> int:
	var t: float = (w.end - maxf(prev_end, w.start - RANGE)) / SPEED
	var budget: float = dps(n) * t * lv.eff
	var bites := 0
	var opts: Array = []
	for i: int in w.ids:
		var fr: Dictionary = lv.fruit[i]
		var bite: int = KINDS[fr.kind].bite
		bites += bite
		var share: float = 1.0 if fr.f == f else lv.chip
		if share <= 0.0:
			continue
		var cost: float = fr.hp0 * m / share
		opts.append(Vector3(bite / cost, cost, bite))
	opts.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x > b.x)
	for o: Vector3 in opts:
		if o.y <= budget:
			budget -= o.y
			bites -= int(o.z)
	return n - bites


## Greedy boss fight: at each pair, take the colour of the current layer if you need it,
## keep it (taking bears instead) if you have it, else lean toward the next layer.
static func boss_ok(n: int, f: int, lv: Dictionary, m: float) -> bool:
	var b: Dictionary = lv.boss
	var layers: Array = b.layers
	var chip: float = lv.chip
	var layer := 0
	var hp: float = b.hp * m
	var t := 0.0
	var ys: Array = b.gate_ys
	var gi := 0
	var gates: Array = b.pairs
	while t < b.secs:
		var until: float = b.secs
		if gi < ys.size():
			until = minf(until, (ys[gi] - b.park) / SPEED)
		var span := until - t
		while span > 0.0:
			var rate: float = dps(n) * lv.eff * BOSS_EFF * (1.0 if f == layers[layer] else chip)
			if rate <= 0.0:
				break
			var need := hp / rate
			if need > span:
				hp -= rate * span
				break
			span -= need
			layer += 1
			hp = b.hp * m
			if layer >= layers.size():
				return true
		t = until
		if gi >= gates.size() or t >= b.secs:
			break
		var want: int = layers[layer]
		var then: int = layers[mini(layer + 1, layers.size() - 1)]
		var pick := Vector2i(n, f)
		var top := -99
		for g: Dictionary in gates[gi].g:
			var sc := 0
			if g.k == "fl":
				sc = 3 if g.v == want else (1 if g.v == then else 0)
			elif g.v > 0:
				sc = 4 if f == want else 2
			else:
				sc = -1
			if sc > top:
				top = sc
				pick = through(n, f, g)
		n = pick.x
		f = pick.y
		gi += 1
		if n <= 0:
			return false
	return false
