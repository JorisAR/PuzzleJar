class_name SparkBoard
extends RefCounted
@warning_ignore_start("integer_division")
## Spark Works rules and generator (no drawing).
##
## A grid of tiles. Wires and switches turn; the battery, bulbs and magnets are bolted down.
## Power runs from the battery through tile ends that meet. A powered magnet flips every
## switch of its colour: plain switches close, ringed ones open. The machine is re-run from
## rest in ticks (all magnets off, then whatever got power, and so on) until it settles.
## Solved = it settles, every bulb is lit, and no live wire end points at nothing.
##
## Directions are 0..3 clockwise from up; masks use bit 1 << dir (as in Glow Jars).

enum { WIRE, GATE, BATT, BULB, COIL }

const MAX_TICKS := 40
const SOLVE_BUDGET := 60000     # solver nodes per candidate board; boards it can't finish are dropped

var w := 0
var h := 0
var kind := PackedInt32Array()
var mask := PackedInt32Array()   # shape in the solved position (turn 0)
var col := PackedInt32Array()    # magnet colour of coils and switches, -1 otherwise
var nc := PackedByteArray()      # 1 = ringed switch: closed until its magnet gets power
var stage := PackedInt32Array()  # generator: relay stage of machine cells, -1 spare, -2 trap magnet
var depth := PackedInt32Array()  # steps from the battery along the solved machine, -1 off it
var batt := 0
var coils := PackedInt32Array()  # cell of each colour's magnet
var relays := 0                  # colours 0..relays-1 are on when solved; the rest are traps


# --- shapes ------------------------------------------------------------------

static func bits(m: int) -> int:
	var n := 0
	while m:
		n += m & 1
		m >>= 1
	return n


static func rot(m: int, k: int) -> int:
	k = posmod(k, 4)
	return ((m << k) | (m >> (4 - k))) & 15


func step(c: int, d: int) -> int:
	var x := c % w
	var y := c / w
	match d:
		0: y -= 1
		1: x += 1
		2: y += 1
		3: x -= 1
	if x < 0 or y < 0 or x >= w or y >= h:
		return -1
	return y * w + x


func turns_ok(c: int) -> bool:
	return kind[c] == WIRE or kind[c] == GATE


func shape_now(turns: PackedInt32Array) -> PackedInt32Array:
	var cm := PackedInt32Array()
	cm.resize(w * h)
	for c in w * h:
		cm[c] = rot(mask[c], turns[c]) if turns_ok(c) else mask[c]
	return cm


func closed(c: int, on: int) -> bool:
	return ((on >> col[c]) & 1 == 1) != (nc[c] == 1)


# --- running the machine -----------------------------------------------------

## Live ends of every cell (board directions) for one set of magnets.
func flood(cm: PackedInt32Array, on: int) -> PackedInt32Array:
	var live := PackedInt32Array()
	live.resize(w * h)
	var q: Array[int] = []
	for d in 4:
		if cm[batt] & (1 << d):
			live[batt] |= 1 << d
			q.append(batt * 4 + d)
	while not q.is_empty():
		var e: int = q.pop_back()
		var c := e >> 2
		var d := e & 3
		var nb := step(c, d)
		if nb != -1:
			var od := (d + 2) % 4
			if cm[nb] & (1 << od) and not live[nb] & (1 << od):
				live[nb] |= 1 << od
				q.append(nb * 4 + od)
		if kind[c] == GATE and not closed(c, on):
			continue
		for f in 4:
			if cm[c] & (1 << f) and not live[c] & (1 << f):
				live[c] |= 1 << f
				q.append(c * 4 + f)
	return live


## Runs the machine from rest. {ticks: [live per tick], ons: [magnets used in each tick],
## stable, live, on, sparks, buzz (colours still flipping), lit (bulbs lit), bulbs, solved}
func run(turns: PackedInt32Array) -> Dictionary:
	var cm := shape_now(turns)
	var ticks: Array[PackedInt32Array] = []
	var ons: Array[int] = []
	var seen := {}
	var on := 0
	var stable := false
	var buzz := 0
	for i in MAX_TICKS:
		var live := flood(cm, on)
		seen[on] = ons.size()
		ticks.append(live)
		ons.append(on)
		var nxt := 0
		for k in coils.size():
			if live[coils[k]] != 0:
				nxt |= 1 << k
		if nxt == on:
			stable = true
			break
		if seen.has(nxt):
			for j in range(seen[nxt], ons.size()):
				buzz |= ons[j] ^ nxt
			break
		on = nxt
	var last: PackedInt32Array = ticks[-1]
	var sparks := PackedInt32Array()
	sparks.resize(w * h)
	var any_spark := false
	var lit := 0
	var bulbs := 0
	for c in w * h:
		if kind[c] == BULB:
			bulbs += 1
			if last[c]:
				lit += 1
		if not last[c]:
			continue
		for d in 4:
			if last[c] & (1 << d):
				var nb := step(c, d)
				if nb == -1 or not cm[nb] & (1 << ((d + 2) % 4)):
					sparks[c] |= 1 << d
					any_spark = true
	return {"ticks": ticks, "ons": ons, "stable": stable, "live": last, "on": ons[-1], "sparks": sparks,
		"buzz": buzz, "lit": lit, "bulbs": bulbs, "solved": stable and lit == bulbs and not any_spark}


# --- generator ---------------------------------------------------------------

static func dims(d: int) -> Vector2i:
	return Puzzle.pick([Vector2i(4, 4), Vector2i(4, 5), Vector2i(5, 5), Vector2i(5, 6), Vector2i(5, 6),
		Vector2i(6, 7), Vector2i(6, 7), Vector2i(6, 8), Vector2i(7, 8), Vector2i(7, 9)], d)


static func relays_of(d: int) -> int:
	return Puzzle.pick([1, 1, 2, 2, 3, 3, 3, 4, 4, 5], d)


static func traps_of(d: int) -> int:
	return Puzzle.pick([0, 0, 1, 1, 1, 2, 2, 2, 3, 3], d)


static func spare_of(d: int) -> float:
	return Puzzle.pick([0.12, 0.15, 0.2, 0.24, 0.27, 0.3, 0.32, 0.34, 0.36, 0.38], d)


static func baits_of(d: int) -> int:
	return Puzzle.pick([0, 0, 0, 1, 1, 2, 2, 3, 3, 4], d)


## Settings for difficulty d with the player's options laid over them.
static func params(d: int, o: Dictionary) -> Dictionary:
	var p := {"dims": dims(d), "relays": relays_of(d), "traps": traps_of(d), "spare": spare_of(d), "baits": baits_of(d)}
	p.merge(o, true)
	p.traps = mini(p.traps, 8 - p.relays)
	return p


## Builds a working machine and scrambles it, until the solver agrees it's a fair one: every way
## to solve it needs the whole relay chain (and no trap magnet), and from Medium up there is
## only one. Cramped boards drop a trap, then a relay, after enough failed tries.
## {board, turns, tries, nodes (solver work on the board kept)}
static func make(d: int, rng: RandomNumberGenerator, o := {}, host: GameScreen = null) -> Dictionary:
	var p := params(d, o)
	var dm: Vector2i = p.dims
	var r: int = p.relays
	var tr: int = p.traps
	var unique := d >= 5
	var tries := 0
	var clock := Time.get_ticks_msec()
	while true:
		tries += 1
		if tries % 30 == 0:
			if tr > 0:
				tr -= 1
			elif r > 1:
				r -= 1
			elif unique:
				unique = false
		if host:
			clock = await host.breathe(clock)
		var b := _try(dm.x, dm.y, r, tr, p.spare, p.baits, rng)
		if b == null:
			continue
		var turns := PackedInt32Array()
		turns.resize(dm.x * dm.y)
		for i in 8:
			for c in turns.size():
				turns[c] = rng.randi_range(0, 3) if b.turns_ok(c) else 0
			if not b.run(turns).solved:
				break
		var sv := b.solve(turns, 3, SOLVE_BUDGET)
		if not sv.complete or sv.solutions.is_empty():
			continue
		if unique and sv.solutions.size() > 1:
			continue
		var want := (1 << r) - 1
		var fair := true
		for f: Array in sv.solutions:
			fair = fair and f[0] == want
		if fair and not b.run(turns).solved:
			return {"board": b, "turns": turns, "tries": tries, "nodes": sv.nodes}
	return {}


func _link(a: int, d: int) -> int:
	var nb := step(a, d)
	mask[a] |= 1 << d
	mask[nb] |= 1 << ((d + 2) % 4)
	return nb


func _grows(c: int) -> bool:
	return (kind[c] == WIRE or kind[c] == BATT) and bits(mask[c]) < 3


func _free_dirs(c: int) -> Array[int]:
	var out: Array[int] = []
	for d in 4:
		var nb := step(c, d)
		if nb != -1 and stage[nb] == -1:
			out.append(d)
	return out


## Growing tree, as in Glow Jars: mostly depth-first so there are long runs and dead ends.
func _grow(s: int, active: Array[int], quota: int, rng: RandomNumberGenerator) -> int:
	var n := 0
	while n < quota and not active.is_empty():
		var at := active.size() - 1 if rng.randf() < 0.35 else rng.randi_range(0, active.size() - 1)
		var c := active[at]
		var opts := _free_dirs(c)
		if opts.is_empty() or not _grows(c):
			active.remove_at(at)
			continue
		var nb := _link(c, opts[rng.randi_range(0, opts.size() - 1)])
		kind[nb] = WIRE
		stage[nb] = s
		active.append(nb)
		n += 1
	return n


static func _try(pw: int, ph: int, r: int, tr: int, spare: float, baits: int, rng: RandomNumberGenerator) -> SparkBoard:
	var b := SparkBoard.new()
	b.w = pw
	b.h = ph
	var n := pw * ph
	b.kind.resize(n)
	b.mask.resize(n)
	b.col.resize(n)
	b.col.fill(-1)
	b.nc.resize(n)
	b.stage.resize(n)
	b.stage.fill(-1)
	b.depth.resize(n)
	b.depth.fill(-1)
	b.relays = r
	b.coils.resize(r + tr)
	b.batt = rng.randi_range(1, ph - 2) * pw + rng.randi_range(1, pw - 2)
	b.kind[b.batt] = BATT
	b.stage[b.batt] = 0
	var body := n - roundi(n * spare) - 1 - 2 * r - tr
	var wts: Array[float] = []
	var sum := 0.0
	for s in r + 1:
		wts.append(rng.randf_range(0.75, 1.25))
		sum += wts[s]
	var active: Array[int] = [b.batt]
	for s in r + 1:
		var quota := maxi(3, floori(body * wts[s] / sum))
		var got := b._grow(s, active, quota, rng)
		if s > 0 and got < 2:
			return null
		if s == r:
			break
		# this stage's magnet hangs off this stage
		var spots: Array[Vector2i] = []
		for c in n:
			if b.stage[c] == s and b._grows(c):
				for d in b._free_dirs(c):
					spots.append(Vector2i(c, d))
		if spots.is_empty():
			return null
		var sp := spots[rng.randi_range(0, spots.size() - 1)]
		var coil := b._link(sp.x, sp.y)
		b.kind[coil] = COIL
		b.col[coil] = s
		b.stage[coil] = s
		b.coils[s] = coil
		# its switch opens the way into the next stage
		var gates: Array[Vector3i] = []
		var wsum := 0
		for c in n:
			if b.stage[c] < 0 or b.stage[c] > s or not b._grows(c):
				continue
			for d in b._free_dirs(c):
				var x := b.step(c, d)
				for d2 in b._free_dirs(x):
					if d2 == (d + 2) % 4:
						continue
					var y := b.step(x, d2)
					var room := 0
					for d3 in 4:
						var z := b.step(y, d3)
						if z != -1 and z != x and b.stage[z] == -1:
							room += 1
					if room == 0:
						continue
					gates.append(Vector3i(c, d, d2))
					wsum += 3 if b.stage[c] == s else 1
		if gates.is_empty():
			return null
		var pick := rng.randi_range(0, wsum - 1)
		var g := gates[0]
		for v in gates:
			pick -= 3 if b.stage[v.x] == s else 1
			if pick < 0:
				g = v
				break
		var gx := b._link(g.x, g.y)
		b.kind[gx] = GATE
		b.col[gx] = s
		b.stage[gx] = s
		var gy := b._link(gx, g.z)
		b.kind[gy] = WIRE
		b.stage[gy] = s + 1
		active = [gy]
	for c in n:
		if b.kind[c] == WIRE and b.stage[c] >= 0 and bits(b.mask[c]) == 1:
			b.kind[c] = BULB
	var last_bulb := false
	var bulbs := 0
	for c in n:
		if b.kind[c] == BULB:
			bulbs += 1
			last_bulb = last_bulb or b.stage[c] == r
	if not last_bulb or bulbs < 2:
		return null
	b._measure()
	# traps: a magnet nobody should power, whose ringed switch sits on the way to some bulbs
	for t in tr:
		var k := r + t
		var cands: Array[int] = []
		for c in n:
			if b.kind[c] == WIRE and b.depth[c] > 1 and bits(b.mask[c]) == 2 and b._feeds_bulb(c):
				cands.append(c)
		if cands.is_empty():
			return null
		var gc := cands[rng.randi_range(0, cands.size() - 1)]
		b.kind[gc] = GATE
		b.col[gc] = k
		b.nc[gc] = 1
		var spots: Array[Vector2i] = []
		for c in n:
			if b.stage[c] != -1:
				continue
			for d in 4:
				var nb := b.step(c, d)
				if nb != -1 and b.stage[nb] >= 0 and b.turns_ok(nb):
					spots.append(Vector2i(c, d))
		if spots.is_empty():
			return null
		var sp := spots[rng.randi_range(0, spots.size() - 1)]
		b.kind[sp.x] = COIL
		b.col[sp.x] = k
		b.mask[sp.x] = 1 << sp.y
		b.stage[sp.x] = -2
		b.coils[k] = sp.x
	# spare tiles look like the machine's own wires
	var shapes: Array[int] = []
	for c in n:
		if b.kind[c] == WIRE and b.stage[c] >= 0:
			shapes.append(b.mask[c])
	if shapes.is_empty():
		shapes = [5, 3, 7]
	var free: Array[int] = []
	for c in n:
		if b.stage[c] == -1:
			free.append(c)
			b.kind[c] = WIRE
			b.mask[c] = rot(shapes[rng.randi_range(0, shapes.size() - 1)], rng.randi_range(0, 3))
	for i in mini(baits, free.size()):
		var c: int = free.pop_at(rng.randi_range(0, free.size() - 1))
		b.kind[c] = GATE
		b.col[c] = rng.randi_range(0, r + tr - 1)
		b.nc[c] = 1 if rng.randf() < 0.5 else 0
		b.mask[c] = rot([5, 3][rng.randi_range(0, 1)], rng.randi_range(0, 3))
	var zero := PackedInt32Array()
	zero.resize(n)
	var res := b.run(zero)
	if not res.solved or res.ticks.size() != r + 1:
		return null
	return b


## Steps from the battery along the solved machine.
func _measure() -> void:
	depth.fill(-1)
	depth[batt] = 0
	var q: Array[int] = [batt]
	while not q.is_empty():
		var c: int = q.pop_front()
		for d in 4:
			if mask[c] & (1 << d):
				var nb := step(c, d)
				if nb != -1 and depth[nb] == -1 and mask[nb] & (1 << ((d + 2) % 4)):
					depth[nb] = depth[c] + 1
					q.append(nb)


## Is there a bulb past this cell (away from the battery)?
func _feeds_bulb(c: int) -> bool:
	var q: Array[int] = [c]
	while not q.is_empty():
		var x: int = q.pop_back()
		if kind[x] == BULB:
			return true
		for d in 4:
			if mask[x] & (1 << d):
				var nb := step(x, d)
				if nb != -1 and depth[nb] == depth[x] + 1:
					q.append(nb)
	return false


# --- solver (checks and tuning) ------------------------------------------------

var _nodes := 0
var _found: Array = []          # [on, shapes] per solution
var _budget := 0
var _limit := 0


## Every working machine, up to `limit`: tries each set of magnets that could be on, and grows
## the live part from the battery one tile at a time. Tiles never reached don't matter, so they
## aren't told apart. {solutions: [[on, shape per cell (-1 = doesn't matter)]], nodes, complete}
func solve(turns: PackedInt32Array, limit := 8, budget := 400000) -> Dictionary:
	_nodes = 0
	_found = []
	_budget = budget
	_limit = limit
	for on in 1 << coils.size():
		var shape := PackedInt32Array()
		shape.resize(w * h)
		for c in w * h:
			shape[c] = -1 if turns_ok(c) else mask[c]
		var live := PackedInt32Array()
		live.resize(w * h)
		var pend: Array[int] = []
		if not _light(shape, live, pend, batt, mask[batt], on):
			continue
		_rec(shape, live, pend, on)
		if _found.size() >= _limit or _nodes >= _budget:
			break
	# keep only machines that really get there when run from rest
	var real: Array = []
	for f: Array in _found:
		var t := turns.duplicate()
		for c in w * h:
			if f[1][c] >= 0 and turns_ok(c):
				var k := 0
				while rot(mask[c], k) != f[1][c]:
					k += 1
				t[c] = k
		if run(t).solved:
			real.append(f)
	return {"solutions": real, "nodes": _nodes, "complete": _nodes < _budget and _found.size() < _limit}


## Marks ports of c live (and everything they carry to inside c). False on a contradiction.
func _light(shape: PackedInt32Array, live: PackedInt32Array, pend: Array[int], c: int, ports: int, on: int) -> bool:
	var add := ports & ~live[c]
	if add == 0:
		return true
	if kind[c] == COIL and not (on >> col[c]) & 1:
		return false
	if kind[c] != GATE or closed(c, on):
		add = shape[c] & ~live[c]
	live[c] |= add
	for d in 4:
		if add & (1 << d):
			var nb := step(c, d)
			if nb == -1:
				return false
			pend.append(c * 4 + d)
	return true


func _rec(shape: PackedInt32Array, live: PackedInt32Array, pend: Array[int], on: int) -> void:
	_nodes += 1
	if _nodes >= _budget or _found.size() >= _limit:
		return
	# settle everything that doesn't need a choice
	var best := -1
	var best_opts: Array[int] = []
	var i := 0
	while i < pend.size():
		var e := pend[i]
		var c := e >> 2
		var d := e & 3
		var nb := step(c, d)
		var od := (d + 2) % 4
		if shape[nb] >= 0:
			pend.remove_at(i)
			if not shape[nb] & (1 << od):
				return
			if not _light(shape, live, pend, nb, 1 << od, on):
				return
			i = 0
			continue
		i += 1
	if not pend.is_empty() and not _can_reach(shape, live, on):
		return
	if pend.is_empty():
		for c in w * h:
			if kind[c] == BULB and not live[c]:
				return
			if kind[c] == COIL and ((on >> col[c]) & 1 == 1) != (live[c] != 0):
				return
		_found.append([on, shape.duplicate()])
		return
	# branch on the open end whose tile has the fewest ways to meet it
	for e in pend:
		var nb := step(e >> 2, e & 3)
		var opts := _fits(shape, live, nb, on)
		if best == -1 or opts.size() < best_opts.size():
			best = e
			best_opts = opts
			if opts.size() <= 1:
				break
	var nb := step(best >> 2, best & 3)
	var od := ((best & 3) + 2) % 4
	for m in best_opts:
		if not m & (1 << od):
			continue
		var s2 := shape.duplicate()
		var l2 := live.duplicate()
		var p2 := pend.duplicate()
		s2[nb] = m
		if _light(s2, l2, p2, nb, 1 << od, on):
			_rec(s2, l2, p2, on)


## Shapes cell nb could take that agree with the decided tiles around it (live ones especially).
func _fits(shape: PackedInt32Array, live: PackedInt32Array, nb: int, on: int) -> Array[int]:
	var out: Array[int] = []
	var need := 0
	for d in 4:
		var m := step(nb, d)
		if m != -1 and live[m] & (1 << ((d + 2) % 4)):
			need |= 1 << d
	var whole := kind[nb] != GATE or closed(nb, on)
	for k in 4:
		var s := rot(mask[nb], k)
		if out.has(s) or (s & need) != need:
			continue
		var ok := true
		if whole:
			for d in 4:
				if s & (1 << d):
					var m := step(nb, d)
					if m == -1 or (shape[m] >= 0 and not shape[m] & (1 << ((d + 2) % 4))):
						ok = false
		if ok:
			out.append(s)
	return out


## Could every bulb and every magnet that should be on still get power? Generous: an undecided
## tile is assumed to turn whichever way helps, but an open switch never passes power across.
func _can_reach(shape: PackedInt32Array, live: PackedInt32Array, on: int) -> bool:
	var seen := PackedByteArray()
	seen.resize(w * h)
	var q: Array[int] = []
	for c in w * h:
		if live[c]:
			seen[c] = 1
			q.append(c)
	while not q.is_empty():
		var c: int = q.pop_back()
		var out := 15
		if shape[c] >= 0:
			out = live[c] if live[c] else shape[c]
		elif kind[c] == GATE and not closed(c, on):
			out = 0
		for d in 4:
			if not out & (1 << d):
				continue
			var nb := step(c, d)
			if nb == -1 or seen[nb]:
				continue
			if shape[nb] >= 0 and not shape[nb] & (1 << ((d + 2) % 4)):
				continue
			if kind[nb] == COIL and not (on >> col[nb]) & 1:
				continue
			seen[nb] = 1
			q.append(nb)
	for c in w * h:
		if not seen[c] and (kind[c] == BULB or (kind[c] == COIL and (on >> col[c]) & 1)):
			return false
	return true
