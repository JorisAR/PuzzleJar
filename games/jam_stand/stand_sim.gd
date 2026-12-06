class_name StandSim
extends RefCounted
## Jam Stand rules, with no drawing, so the generator can play levels too.
##
## Walk over things to use them: bushes give fruit, a machine's left pad takes ingredients,
## its right pad gives what it made, the counter serves customers, the bin takes the top
## item. Standing on a blueprint or a helper bell pours coins into it. Items stack on your
## back; with "Top only" the pads can only use the top item.
##
## Difficulty isn't measured by perfect paths. The generator plays each level with a
## handicapped bot (slower, wobbly, about a second to react after every stop, extra when
## the target is off screen) and sets the goal at a share of what it manages.

const CELL := 64.0
const COLS := 11
const W := COLS * CELL
const SPEED := 270.0
const RAD := 18.0
const STEP := 0.18           # one item moves per this long on a pad
const PAY_SECS := 1.2        # time to pour a whole price in
const IN_CAP := 2
const TRAY_CAP := 3
const SRC_CAP := 3
const REGROW := 6.0
const HELPER_SPEED := 0.6
const HELPER_CARRY := 2
const QUEUE := 4
const VIEW_ROWS := 14
const DT := 1.0 / 15.0       # generator's step

enum { SUN, RAIN, HEAT }
const WEATHER: Array[String] = ["Sunny", "Rain", "Heatwave"]

## Pad types in the cell index.
enum { P_NONE, P_SRC, P_IN, P_OUT, P_HELP, P_SERVE, P_BIN, P_PLOT }
## Seconds you have to stand on a pad before it does anything.
const DWELL := {P_SRC: 0.3, P_BIN: 0.45, P_PLOT: 0.35, P_HELP: 0.35}

const ITEMS: Array[Dictionary] = [
	{"name": "Strawberry", "tier": 0, "drink": false},
	{"name": "Lemon", "tier": 0, "drink": false},
	{"name": "Grape", "tier": 0, "drink": false},
	{"name": "Sugar", "tier": 0, "drink": false},
	{"name": "Blueberry", "tier": 0, "drink": false},
	{"name": "Grape juice", "tier": 1, "drink": true},
	{"name": "Lemonade", "tier": 1, "drink": true},
	{"name": "Jam", "tier": 1, "drink": false},
	{"name": "Tart", "tier": 2, "drink": false},
	{"name": "Sorbet", "tier": 2, "drink": true},
]
const PRICE: Array[int] = [3, 6, 10]
const MACHINES: Array[Dictionary] = [
	{"name": "Juicer", "in": [2], "out": 5, "secs": 3.0, "col": Color("a66bff")},
	{"name": "Lemonade stand", "in": [1, 3], "out": 6, "secs": 4.0, "col": Color("ffc53d")},
	{"name": "Jam pot", "in": [0, 3], "out": 7, "secs": 4.0, "col": Color("ff6b6b")},
	{"name": "Oven", "in": [7, 4], "out": 8, "secs": 5.0, "col": Color("e0874a")},
	{"name": "Freezer", "in": [6, 2], "out": 9, "secs": 5.0, "col": Color("4dc3ff")},
]


class Src:
	var cell := Vector2i.ZERO
	var item := 0
	var stock := 3
	var grow := 0.0


class Mach:
	var kind := 0
	var cell := Vector2i.ZERO     # left body cell; pads are the row below
	var built := false
	var gone := false             # its twin got built instead
	var twin := -1
	var paid := 0.0
	var inbuf := {}
	var busy := 0.0
	var tray := 0
	var helper := -1
	var help_paid := 0.0
	var pulse := 0.0


class Helper:
	var pos := Vector2.ZERO
	var mach := 0
	var carry: Array[int] = []
	var path: Array[Vector2] = []
	var job := 0                  # 0 idle, 1 bush, 2 tray, 3 deliver
	var ref := -1
	var item := -1
	var wait := 0.0


class Cust:
	var want: Array[int] = []
	var patience := 30.0
	var full := 30.0
	var look := 0
	var slot := 0


var lv := {}
var rows := 12
var lifo := false
var cap := 8
var target := 10
var lives := 3
var shift := 120.0
var blocked := PackedByteArray()
var srcs: Array[Src] = []
var machs: Array[Mach] = []
var helpers: Array[Helper] = []
var queue: Array[Cust] = []
var serve_cells: Array[Vector2i] = []
var bin := Vector2i.ZERO

var t := 0.0
var pos := Vector2.ZERO
var stack: Array[int] = []
var coins := 0.0
var served := 0
var strikes := 0
var built_count := 0
var state := 0                    # 0 playing, 1 won, 2 too many walkouts, 3 closing time
var weather := SUN
var last_act := -9.0
var events: Array = []            # [kind, world pos, data] since the last step

var _next := 0
var _act := 0.0
var _dwell := 0.0
var _dwell_at := Vector2i(-1, -1)
var _pads := {}
var _astar := AStarGrid2D.new()


func _init(p_lv: Dictionary, p_lifo := false) -> void:
	lv = p_lv
	lifo = p_lifo
	rows = lv.rows
	cap = lv.cap
	target = lv.get("target", 9999)
	lives = lv.lives
	shift = lv.shift
	blocked = (lv.blocked as PackedByteArray).duplicate()
	for s: Dictionary in lv.srcs:
		var o := Src.new()
		o.cell = s.cell
		o.item = s.item
		o.stock = SRC_CAP
		srcs.append(o)
	for p: Dictionary in lv.plots:
		var m := Mach.new()
		m.kind = p.kind
		m.cell = p.cell
		m.twin = p.twin
		for i: int in MACHINES[m.kind].in:
			m.inbuf[i] = 0
		machs.append(m)
	for x in range(3, 8):
		serve_cells.append(Vector2i(x, rows - 3))
	bin = Vector2i(9, rows - 3)
	pos = cell_pos(lv.start)
	coins = lv.coins
	_astar.region = Rect2i(0, 0, COLS, rows)
	_astar.cell_size = Vector2.ONE
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	for y in rows:
		for x in COLS:
			if blocked[y * COLS + x]:
				_astar.set_point_solid(Vector2i(x, y))
	_index()


# --- helpers -----------------------------------------------------------------

static func cell_pos(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * CELL


static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


func solid(c: Vector2i) -> bool:
	return c.x < 0 or c.y < 0 or c.x >= COLS or c.y >= rows or blocked[c.y * COLS + c.x] != 0


func in_pad(m: Mach) -> Vector2i:
	return m.cell + Vector2i(0, 1)


func out_pad(m: Mach) -> Vector2i:
	return m.cell + Vector2i(1, 1)


func plot_pad(m: Mach) -> Vector2i:
	return m.cell + Vector2i(1, 1)


func help_pad(m: Mach) -> Vector2i:
	return m.cell + Vector2i(2, 1)


func build_cost() -> int:
	return 5 + 5 * built_count


func help_cost() -> int:
	return 15 + 10 * helpers.size()


func pad_at(c: Vector2i) -> Vector2i:
	return _pads.get(c.y * COLS + c.x, Vector2i(P_NONE, -1))


func machine_for(item: int) -> Mach:
	for m in machs:
		if m.built and MACHINES[m.kind].out == item:
			return m
	return null


func accepts(m: Mach, item: int) -> bool:
	return m.inbuf.has(item) and m.inbuf[item] < IN_CAP


func wants(item: int) -> bool:
	for c in queue:
		if c.want.has(item):
			return true
	return false


## The next weather change, if it's due within `ahead` seconds: [kind, seconds].
func forecast(ahead := 8.0) -> Array:
	for w: Array in lv.weather:
		if w[0] > t and w[0] - t <= ahead:
			return [w[1], w[0] - t]
	return []


## A walkable path, as world points, from a cell to a cell (the start is left out).
func route(from: Vector2i, to: Vector2i) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if solid(to):
		return out
	if solid(from):
		from = _nearest_open(from)
	var ids := _astar.get_id_path(from, to)
	for i in range(1, ids.size()):
		out.append(cell_pos(ids[i]))
	return out


func _nearest_open(c: Vector2i) -> Vector2i:
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if not solid(c + Vector2i(dx, dy)):
					return c + Vector2i(dx, dy)
	return c


func _index() -> void:
	_pads.clear()
	for i in srcs.size():
		_put(srcs[i].cell, P_SRC, i)
	for i in machs.size():
		var m := machs[i]
		if m.gone:
			continue
		if m.built:
			_put(in_pad(m), P_IN, i)
			_put(out_pad(m), P_OUT, i)
			_put(help_pad(m), P_HELP, i)
		else:
			_put(plot_pad(m), P_PLOT, i)
	for c in serve_cells:
		_put(c, P_SERVE, 0)
	_put(bin, P_BIN, 0)


func _put(c: Vector2i, kind: int, i: int) -> void:
	_pads[c.y * COLS + c.x] = Vector2i(kind, i)


func _event(kind: String, at: Vector2, data: Variant = null) -> void:
	events.append([kind, at, data])


# --- stepping ----------------------------------------------------------------

func step(dt: float, dir: Vector2) -> void:
	events.clear()
	if state != 0:
		return
	t += dt
	var was := weather
	for w: Array in lv.weather:
		if w[0] <= t:
			weather = w[1]
	if weather != was:
		_event("weather", pos, weather)
	_move(dt, dir)
	_grow(dt)
	_machines(dt)
	_helpers(dt)
	_customers(dt)
	_pad(dt)
	if served >= target:
		state = 1
	elif strikes >= lives:
		state = 2
	elif t >= shift:
		state = 3


func _move(dt: float, dir: Vector2) -> void:
	var v := dir.limit_length(1.0) * SPEED * (0.85 if weather == RAIN else 1.0) * dt
	pos.x += v.x
	if _hits(pos):
		pos.x -= v.x
	pos.y += v.y
	if _hits(pos):
		pos.y -= v.y


func _hits(p: Vector2) -> bool:
	var r := RAD * 0.8
	for o: Vector2 in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r)]:
		if solid(cell_of(p + o)):
			return true
	return false


func _grow(dt: float) -> void:
	var k := 2.0 if weather == RAIN else 1.0
	for s in srcs:
		if s.stock < SRC_CAP:
			s.grow += dt * k
			if s.grow >= REGROW:
				s.grow = 0.0
				s.stock += 1


func _machines(dt: float) -> void:
	for m in machs:
		m.pulse = maxf(0.0, m.pulse - dt * 3.0)
		if not m.built:
			continue
		if m.busy > 0.0:
			m.busy -= dt
			if m.busy <= 0.0:
				m.busy = 0.0
				m.tray += 1
				m.pulse = 1.0
				_event("made", cell_pos(out_pad(m)), MACHINES[m.kind].out)
		if m.busy <= 0.0 and m.tray < TRAY_CAP:
			var ready := true
			for i: int in m.inbuf:
				if m.inbuf[i] < 1:
					ready = false
			if ready:
				for i: int in m.inbuf:
					m.inbuf[i] -= 1
				m.busy = MACHINES[m.kind].secs


func _customers(dt: float) -> void:
	var sched: Array = lv.schedule
	while _next < sched.size() and sched[_next].t <= t and queue.size() < QUEUE:
		var s: Dictionary = sched[_next]
		_next += 1
		var c := Cust.new()
		c.want.assign(s.want)
		c.full = s.patience
		c.patience = c.full
		c.look = s.look
		var used := {}
		for o in queue:
			used[o.slot] = true
		while used.has(c.slot):
			c.slot += 1
		queue.append(c)
		_event("arrive", Vector2.ZERO, c.slot)
	var drain := 1.4 if weather == HEAT else 1.0
	for c in queue.duplicate():
		c.patience -= dt * drain
		if c.patience <= 0.0:
			queue.erase(c)
			strikes += 1
			_event("walkout", Vector2.ZERO, c.slot)


func _pad(dt: float) -> void:
	var c := cell_of(pos)
	var p := pad_at(c)
	if c != _dwell_at:
		_dwell_at = c
		_dwell = 0.0
	_dwell += dt
	# things you'd regret brushing past need you to stop on them first
	if _dwell < DWELL.get(p.x, 0.0):
		return
	if p.x == P_PLOT or p.x == P_HELP:
		_pay(p, dt)
		return
	_act -= dt
	if _act > 0.0 or p.x == P_NONE:
		return
	var did := false
	match p.x:
		P_SRC:
			var s := srcs[p.y]
			if s.stock > 0 and stack.size() < cap:
				s.stock -= 1
				stack.append(s.item)
				_event("pick", cell_pos(s.cell), s.item)
				did = true
		P_IN:
			var m := machs[p.y]
			var at := _usable(func(i: int) -> bool: return accepts(m, i))
			if at >= 0:
				var it := stack[at]
				stack.remove_at(at)
				m.inbuf[it] += 1
				m.pulse = 0.6
				_event("drop", cell_pos(in_pad(m)), it)
				did = true
		P_OUT:
			var m := machs[p.y]
			if m.tray > 0 and stack.size() < cap:
				m.tray -= 1
				var it: int = MACHINES[m.kind].out
				stack.append(it)
				_event("pick", cell_pos(out_pad(m)), it)
				did = true
		P_SERVE:
			var at := _usable(wants)
			if at >= 0:
				var it := stack[at]
				stack.remove_at(at)
				_give(it)
				did = true
		P_BIN:
			if not stack.is_empty():
				_event("bin", cell_pos(bin), stack.pop_back())
				did = true
	if did:
		_act = STEP
		last_act = t


## Index in the stack of the first item `ok` takes: from the top down, or only the top.
func _usable(ok: Callable) -> int:
	for i in range(stack.size() - 1, -1, -1):
		if ok.call(stack[i]):
			return i
		if lifo:
			break
	return -1


func _give(item: int) -> void:
	var best: Cust = null
	for c in queue:
		if c.want.has(item) and (best == null or c.patience < best.patience):
			best = c
	best.want.erase(item)
	coins += PRICE[ITEMS[item].tier]
	_event("serve", Vector2.ZERO, [best.slot, item])
	if best.want.is_empty():
		queue.erase(best)
		served += 1
		coins += 2
		_event("happy", Vector2.ZERO, best.slot)


func _pay(p: Vector2i, dt: float) -> void:
	var m := machs[p.y]
	if p.x == P_PLOT:
		var cost := build_cost()
		var amt := minf(minf(coins, cost * dt / PAY_SECS), cost - m.paid)
		if amt <= 0.0:
			return
		coins -= amt
		m.paid += amt
		last_act = t
		if m.paid >= cost - 0.001:
			_build(p.y)
	elif m.helper < 0:
		var cost2 := help_cost()
		var amt2 := minf(minf(coins, cost2 * dt / PAY_SECS), cost2 - m.help_paid)
		if amt2 <= 0.0:
			return
		coins -= amt2
		m.help_paid += amt2
		last_act = t
		if m.help_paid >= cost2 - 0.001:
			var h := Helper.new()
			h.mach = p.y
			h.pos = cell_pos(help_pad(m))
			m.helper = helpers.size()
			helpers.append(h)
			_event("hire", h.pos, p.y)


func _build(i: int) -> void:
	var m := machs[i]
	m.built = true
	m.pulse = 1.0
	built_count += 1
	if m.twin >= 0:
		var tw := machs[m.twin]
		coins += tw.paid # anything poured into the other spot comes back
		tw.paid = 0.0
		tw.gone = true
	for dx in 2:
		var c := m.cell + Vector2i(dx, 0)
		blocked[c.y * COLS + c.x] = 1
		_astar.set_point_solid(c)
	# don't trap the player inside the new machine
	if solid(cell_of(pos)) or _hits(pos):
		pos = cell_pos(in_pad(m))
	_index()
	_event("build", cell_pos(m.cell) + Vector2(CELL * 0.5, 0), m.kind)


func _helpers(dt: float) -> void:
	var sp := SPEED * HELPER_SPEED * (0.85 if weather == RAIN else 1.0)
	for h in helpers:
		if not h.path.is_empty():
			var to := h.path[0] - h.pos
			var stepl := sp * dt
			if to.length() <= stepl:
				h.pos = h.path.pop_front()
			else:
				h.pos += to.normalized() * stepl
			continue
		if h.wait > 0.0:
			h.wait -= dt
			continue
		var m := machs[h.mach]
		match h.job:
			1:
				var s := srcs[h.ref]
				while s.stock > 0 and h.carry.size() < HELPER_CARRY and m.inbuf[h.item] + h.carry.size() < IN_CAP:
					s.stock -= 1
					h.carry.append(s.item)
			2:
				var o := machs[h.ref]
				while o.tray > 0 and h.carry.size() < HELPER_CARRY and m.inbuf[h.item] + h.carry.size() < IN_CAP:
					o.tray -= 1
					h.carry.append(h.item)
			3:
				var keep: Array[int] = []
				for it in h.carry:
					if accepts(m, it):
						m.inbuf[it] += 1
						m.pulse = 0.6
					else:
						keep.append(it)
				h.carry = keep
		h.job = 0
		h.wait = 0.35
		_helper_plan(h, m)


func _helper_plan(h: Helper, m: Mach) -> void:
	var here := cell_of(h.pos)
	if not h.carry.is_empty():
		h.job = 3
		h.path = route(here, in_pad(m))
		return
	for it: int in m.inbuf:
		if m.inbuf[it] >= IN_CAP:
			continue
		if ITEMS[it].tier == 0:
			var best := -1
			var bd := 1 << 30
			for i in srcs.size():
				var s := srcs[i]
				if s.item == it and s.stock > 0:
					var dd := absi(s.cell.x - here.x) + absi(s.cell.y - here.y)
					if dd < bd:
						bd = dd
						best = i
			if best >= 0:
				h.job = 1
				h.ref = best
				h.item = it
				h.path = route(here, srcs[best].cell)
				return
		else:
			for i in machs.size():
				var o := machs[i]
				if o.built and MACHINES[o.kind].out == it and o.tray > 0:
					h.job = 2
					h.ref = i
					h.item = it
					h.path = route(here, out_pad(o))
					return
	if here != help_pad(m):
		h.path = route(here, help_pad(m))
	h.wait = 0.6


# --- level building ----------------------------------------------------------

static func params(d: int) -> Dictionary:
	var k := Puzzle.k(d)
	return {
		"rows": Puzzle.pick([12, 12, 13, 14, 15, 16, 17, 18, 19, 20], d),
		"machines": Puzzle.pick([1, 2, 2, 3, 3, 3, 4, 4, 5, 5], d),
		"srcs": Puzzle.pick([3, 3, 2, 2, 2, 2, 2, 2, 2, 2], d),
		"rocks": Puzzle.pick([0, 1, 1, 2, 2, 3, 3, 4, 4, 5], d),
		"cap": Puzzle.pick([10, 10, 9, 9, 8, 8, 8, 7, 7, 6], d),
		"lives": Puzzle.pick([5, 5, 4, 4, 3, 3, 3, 3, 3, 3], d),
		"shift": Puzzle.pick([100, 105, 110, 115, 120, 125, 130, 135, 140, 150], d),
		"gap": lerpf(9.0, 6.5, k),
		"patience": lerpf(60.0, 40.0, k),
		"slack": lerpf(0.55, 0.9, k),
		"raw_menu": d <= 4,
		"heat": d >= 3,
	}


static func make(d: int, r: RandomNumberGenerator, host: GameScreen = null) -> Dictionary:
	var p := params(d)
	var lv := {}
	for attempt in 6:
		lv = _layout(d, p, r)
		var bot_seed := r.randi()
		var res := {}
		for tries in 6:
			res = await play_bot(lv, bot_seed, host)
			if res.strikes <= maxi(1, lv.lives - 2):
				break
			# too busy for a decent player: calmer customers, a little further apart
			var keep: Array = []
			for s: Dictionary in lv.schedule:
				s.patience *= 1.2
				s.t *= 1.1
				if s.t < lv.shift - 6.0:
					keep.append(s)
			lv.schedule = keep
		lv.bot = res
		if res.served >= 3:
			lv.target = maxi(3, floori(res.served * p.slack))
			return lv
	lv.target = maxi(2, floori(lv.bot.served * p.slack))
	return lv


## Plays a level to closing time with the handicapped bot. Never stops early.
static func play_bot(lv: Dictionary, bot_seed: int, host: GameScreen = null) -> Dictionary:
	var sim := StandSim.new(lv)
	sim.target = 1 << 30
	sim.lives = 1 << 30
	var bot := Bot.new(sim, bot_seed)
	var clock := Time.get_ticks_msec()
	var n := 0
	while sim.t < sim.shift:
		sim.step(DT, bot.dir(DT))
		n += 1
		if host and n % 120 == 0:
			clock = await host.breathe(clock)
	return {"served": sim.served, "strikes": sim.strikes, "built": sim.built_count, "helpers": sim.helpers.size()}


static func _layout(d: int, p: Dictionary, r: RandomNumberGenerator) -> Dictionary:
	var rows: int = p.rows
	var blocked := PackedByteArray()
	blocked.resize(COLS * rows)
	var keep := {}  # cells that must stay clear of rocks and bushes
	for x in COLS:
		blocked[(rows - 1) * COLS + x] = 1
		keep[Vector2i(x, rows - 1)] = true
		keep[Vector2i(x, rows - 2)] = true
		keep[Vector2i(x, rows - 3)] = true
	for x in range(3, 8):
		blocked[(rows - 2) * COLS + x] = 1
	for x in range(3, 8):
		keep[Vector2i(x, rows - 4)] = true
	var start := Vector2i(5, rows - 4)
	# machines, each with two spots to choose from
	var kinds := _pick_machines(p.machines, d, r)
	var plots: Array = []
	var ring := {}
	for k: int in kinds:
		var first := plots.size()
		for c in 2:
			var spot := Vector2i(-1, -1)
			for tries in 300:
				var at := Vector2i(r.randi_range(0, COLS - 3), r.randi_range(1, rows - 6))
				var ok := true
				for dy in 2:
					for dx in 3:
						var q := at + Vector2i(dx, dy)
						if ring.has(q) or keep.has(q):
							ok = false
				# the two spots for one machine shouldn't be next door
				if ok and c == 1 and plots.size() > first and absi(at.y - plots[first].cell.y) < 3:
					ok = tries > 200
				if ok:
					spot = at
					break
			if spot.x < 0:
				continue
			for dy in range(-1, 3):
				for dx in range(-1, 4):
					ring[spot + Vector2i(dx, dy)] = true
			plots.append({"kind": k, "cell": spot, "twin": -1})
		if plots.size() - first == 2:
			plots[first].twin = first + 1
			plots[first + 1].twin = first
	for q: Vector2i in ring:
		keep[q] = true
	# only what found a spot is on the menu; a dessert needs its ingredient machine too
	var placed: Array[int] = []
	for pl: Dictionary in plots:
		if not placed.has(pl.kind):
			placed.append(pl.kind)
	kinds.assign(placed.filter(func(k: int) -> bool:
		for i: int in MACHINES[k].in:
			if ITEMS[i].tier > 0 and not placed.any(func(o: int) -> bool: return MACHINES[o].out == i):
				return false
		return true))
	plots = plots.filter(func(pl: Dictionary) -> bool: return kinds.has(pl.kind))
	for i in plots.size():
		plots[i].twin = -1
	for i in plots.size():
		for j in plots.size():
			if i != j and plots[i].kind == plots[j].kind:
				plots[i].twin = j
	# what grows: the raw inputs, plus raw fruit to sell on easy levels
	var raw := {}
	for k: int in kinds:
		for i: int in MACHINES[k].in:
			if ITEMS[i].tier == 0:
				raw[i] = true
	var menu: Array[int] = []
	for k: int in kinds:
		menu.append(MACHINES[k].out)
	if p.raw_menu:
		var fruit: Array[int] = []
		for i: int in raw:
			if i != 3:
				fruit.append(i)
		if d <= 3:
			var extra: Array = [0, 1, 4].filter(func(i: int) -> bool: return not raw.has(i))
			if not extra.is_empty():
				var e: int = extra[r.randi_range(0, extra.size() - 1)]
				raw[e] = true
				fruit.append(e)
		menu.append_array(fruit)
	var srcs: Array = []
	var taken := {}
	for it: int in raw:
		for i in p.srcs:
			for tries in 200:
				var c := Vector2i(r.randi_range(0, COLS - 1), r.randi_range(0, rows - 5))
				# bushes like the far side of the field
				if c.y > rows * 0.6 and r.randf() < 0.6:
					continue
				if keep.has(c) or taken.has(c):
					continue
				taken[c] = true
				srcs.append({"cell": c, "item": it})
				break
	for s: Dictionary in srcs:
		keep[s.cell] = true
	# ponds and hedges to walk round, as long as everything stays reachable
	var must: Array[Vector2i] = [start, Vector2i(9, rows - 3)]
	for s: Dictionary in srcs:
		must.append(s.cell)
	for pl: Dictionary in plots:
		for dx in 3:
			must.append(pl.cell + Vector2i(dx, 1))
	var rocks: Array = []
	for i in p.rocks:
		var blob: Array[Vector2i] = []
		var c := Vector2i(r.randi_range(0, COLS - 1), r.randi_range(0, rows - 5))
		for j in r.randi_range(2, 4):
			if not keep.has(c) and blocked[c.y * COLS + c.x] == 0 and not blob.has(c):
				blob.append(c)
			var nb: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
			c = (c + nb[r.randi_range(0, 3)]).clamp(Vector2i.ZERO, Vector2i(COLS - 1, rows - 5))
		for q in blob:
			blocked[q.y * COLS + q.x] = 1
		if not _reach(blocked, rows, start, must):
			for q in blob:
				blocked[q.y * COLS + q.x] = 0
		elif not blob.is_empty():
			rocks.append({"cells": blob, "pond": r.randf() < 0.5})
	# weather: a change every half minute or so, announced ahead
	var weather: Array = []
	var wt := r.randf_range(18.0, 30.0)
	var cur := SUN
	while wt < p.shift - 10.0:
		var opts: Array[int] = [SUN, RAIN]
		if p.heat:
			opts.append(HEAT)
		opts.erase(cur)
		cur = opts[r.randi_range(0, opts.size() - 1)]
		weather.append([wt, cur])
		wt += r.randf_range(22.0, 38.0)
	# customers
	var sched: Array = []
	var ct := 4.0
	while ct < p.shift - 6.0:
		var hot := false
		for w: Array in weather:
			if w[0] <= ct:
				hot = w[1] == HEAT
		var n := 1 if d < 3 or r.randf() < 0.7 else 2
		var want: Array[int] = []
		for j in n:
			var wsum := 0.0
			var weights: Array[float] = []
			for it in menu:
				var wgt := 1.0
				if ITEMS[it].tier == 2:
					wgt = 1.2
				if hot and ITEMS[it].drink:
					wgt *= 3.0
				if ct < 30.0 and ITEMS[it].tier == 2:
					wgt = 0.0
				weights.append(wgt)
				wsum += wgt
			var roll := r.randf() * wsum
			var pick := menu[0]
			for k in menu.size():
				roll -= weights[k]
				if roll <= 0.0:
					pick = menu[k]
					break
			want.append(pick)
		var top := 0
		for it in want:
			top = maxi(top, ITEMS[it].tier)
		sched.append({"t": ct, "want": want, "look": r.randi_range(0, 4),
			"patience": p.patience + 10.0 * (n - 1) + 8.0 * top})
		ct += p.gap * r.randf_range(0.75, 1.25)
	return {"rows": rows, "blocked": blocked, "srcs": srcs, "plots": plots, "rocks": rocks,
		"start": start, "weather": weather, "schedule": sched, "menu": menu, "shift": p.shift,
		"cap": p.cap, "lives": p.lives, "coins": 5.0 if kinds.size() <= 2 else 15.0, "target": 9999}


static func _pick_machines(n: int, d: int, r: RandomNumberGenerator) -> Array[int]:
	var t1: Array[int] = [0, 1, 2]
	for i in range(2, 0, -1):
		var j := r.randi_range(0, i)
		var tmp := t1[i]
		t1[i] = t1[j]
		t1[j] = tmp
	if n <= 2:
		return t1.slice(0, n)
	if n == 3:
		if d >= 5 and r.randf() < 0.6:
			var t2 := r.randi_range(3, 4)
			var pre := 2 if t2 == 3 else 1
			var other: int = [0, 1, 2].filter(func(i: int) -> bool: return i != pre)[r.randi_range(0, 1)]
			return [pre, other, t2]
		return t1
	if n == 4:
		var out := t1.duplicate()
		out.append(r.randi_range(3, 4))
		return out
	return [0, 1, 2, 3, 4]


static func _reach(blocked: PackedByteArray, rows: int, from: Vector2i, must: Array[Vector2i]) -> bool:
	var seen := {from: true}
	var todo: Array[Vector2i] = [from]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = c + o
			if q.x < 0 or q.y < 0 or q.x >= COLS or q.y >= rows or seen.has(q) or blocked[q.y * COLS + q.x]:
				continue
			seen[q] = true
			todo.append(q)
	for m in must:
		if not seen.has(m):
			return false
	return true


# --- the handicapped bot -------------------------------------------------------

## Plays like a decent but human player: about 75% speed with a wobbly heading, a
## second to react after every stop, half a second more when the target is off screen.
class Bot:
	var sim: StandSim
	var rng := RandomNumberGenerator.new()
	var path: Array[Vector2] = []
	var wait := 0.0
	var speed := 0.75
	var react := 1.0
	var _stuck := 0.0
	var _settle := 0.0
	var _last := Vector2.ZERO
	var _phase := 0.0

	func _init(s: StandSim, seed_value: int) -> void:
		sim = s
		rng.seed = seed_value
		_phase = rng.randf() * TAU

	func dir(dt: float) -> Vector2:
		if wait > 0.0:
			wait -= dt
			return Vector2.ZERO
		if _settle > 0.0:
			_settle -= dt
			return Vector2.ZERO
		if path.is_empty():
			if sim.t - sim.last_act < 0.3:
				return Vector2.ZERO # still picking / paying here
			var g := plan()
			var gp := StandSim.cell_pos(g)
			wait = react + (0.5 if absf(gp.y - sim.pos.y) > VIEW_ROWS * CELL * 0.5 else 0.0)
			wait += rng.randf_range(0.0, 0.3)
			if g.x < 0:
				return Vector2.ZERO
			path = sim.route(StandSim.cell_of(sim.pos), g)
			_stuck = 0.0
			_last = sim.pos
			return Vector2.ZERO
		var to := path[0] - sim.pos
		if to.length() < 14.0:
			path.pop_front()
			if path.is_empty():
				_settle = 0.5 # stop on the pad long enough for it to work
			return Vector2.ZERO
		_stuck += dt
		if _stuck > 1.2:
			if sim.pos.distance_to(_last) < 20.0:
				path.clear()
			_stuck = 0.0
			_last = sim.pos
		var a := sin(sim.t * 1.9 + _phase) * 0.28 + rng.randf_range(-0.15, 0.15)
		return to.normalized().rotated(a) * speed

	func plan() -> Vector2i:
		var s := sim
		var wanted := {}
		var urgent: Array[int] = []
		var order := s.queue.duplicate()
		order.sort_custom(func(a: StandSim.Cust, b: StandSim.Cust) -> bool: return a.patience < b.patience)
		for c: StandSim.Cust in order:
			for it in c.want:
				wanted[it] = wanted.get(it, 0) + 1
				urgent.append(it)
		var have := {}
		for it in s.stack:
			have[it] = have.get(it, 0) + 1
		for it: int in have:
			if wanted.get(it, 0) > 0:
				return _near(s.serve_cells)
		# build what's missing, then hire help
		var cost := s.build_cost()
		if s.coins >= cost:
			var best := -1
			var bd := INF
			for i in s.machs.size():
				var m := s.machs[i]
				if m.built or m.gone:
					continue
				var dd := s.pos.distance_to(StandSim.cell_pos(m.cell))
				if wanted.has(MACHINES[m.kind].out):
					dd -= 2000.0
				if dd < bd:
					bd = dd
					best = i
			if best >= 0:
				return s.machs[best].cell + Vector2i(1, 1)
		var unbuilt := s.machs.any(func(m: StandSim.Mach) -> bool: return not m.built and not m.gone)
		if not unbuilt and s.coins >= s.help_cost():
			for m in s.machs:
				if m.built and m.helper < 0:
					return s.help_pad(m)
		# fetch for the most impatient customer first; prep ahead when it's quiet
		if urgent.is_empty():
			var sched: Array = s.lv.schedule
			for i in range(s._next, mini(s._next + 2, sched.size())):
				for it: int in sched[i].want:
					urgent.append(it)
					wanted[it] = wanted.get(it, 0) + 1
		for it in urgent:
			if have.get(it, 0) >= wanted.get(it, 0):
				continue
			var g := _fetch(it, 0)
			if g.x >= 0:
				return g
		if s.stack.size() >= s.cap:
			return s.bin
		return Vector2i(-1, -1)

	func _fetch(it: int, depth: int) -> Vector2i:
		var s := sim
		if depth > 3:
			return Vector2i(-1, -1)
		if s.stack.size() >= s.cap:
			return s.bin
		if ITEMS[it].tier == 0:
			var cells: Array[Vector2i] = []
			for o in s.srcs:
				if o.item == it and o.stock > 0:
					cells.append(o.cell)
			return _near(cells) if not cells.is_empty() else Vector2i(-1, -1)
		var m := s.machine_for(it)
		if m == null:
			return Vector2i(-1, -1)
		if m.tray > 0:
			return s.out_pad(m)
		for need: int in m.inbuf:
			if m.inbuf[need] < 1:
				if s.stack.has(need):
					return s.in_pad(m)
				var g := _fetch(need, depth + 1)
				if g.x >= 0:
					return g
		return s.out_pad(m) if m.busy > 0.0 else Vector2i(-1, -1)

	func _near(cells: Array[Vector2i]) -> Vector2i:
		var best := cells[0]
		var bd := INF
		for c in cells:
			var dd := sim.pos.distance_to(StandSim.cell_pos(c))
			if dd < bd:
				bd = dd
				best = c
		return best
