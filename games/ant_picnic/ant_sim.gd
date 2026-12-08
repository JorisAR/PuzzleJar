class_name AntSim
extends RefCounted
## Ant Picnic's rules, with no drawing, so the generator, the solver, the hint and the scene
## all play the same game.
##
## A round: your gummies each move (up to `move` squares) and then may shove one ant next
## to them a square away. Then every ant does what its arrow said, in order: step one square
## that way, or bite whatever is there (gummy, ant or cake). Arrows keep their direction when
## an ant is shoved, so a shove can turn a bite onto another ant. Then new ants climb out
## of the marked holes along the top and plan their next move.
## Ants die in jam (shoved or walked in), off the blanket, or when out of health; a bump
## into anything solid costs the ant one health (and the ant it bumped, too).
## Survive `rounds` rounds with some cake left.

enum { GRASS, ROCK, JAM, CAKE }
const W := 6
const H := 8
const DIRS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1)]

var tile := PackedByteArray()
var cake := 4
var cake_max := 4
var move := 3
var units: Array = []          # {id, k: "g"/"a"/"s", p: Vector2i, hp, d: Vector2i, bite: bool, moved, acted}
var round := 1
var rounds := 5
var spawns: Array = []         # per round: [[column, kind], ...], climbing out at the end of that round
var next_id := 0
var _dist := PackedInt32Array() # steps to the cake, ignoring units (tiles never change)


func clone() -> AntSim:
	var s := AntSim.new()
	s.tile = tile
	s.cake = cake
	s.cake_max = cake_max
	s.move = move
	s.units = units.duplicate(true)
	s.round = round
	s.rounds = rounds
	s.spawns = spawns
	s.next_id = next_id
	s._dist = _dist
	return s


func to_data() -> Dictionary:
	return {"tile": tile, "cake": cake, "cake_max": cake_max, "move": move, "units": units.duplicate(true),
		"round": round, "rounds": rounds, "spawns": spawns.duplicate(true), "next_id": next_id}


static func from_data(v: Dictionary) -> AntSim:
	var s := AntSim.new()
	s.tile = v.tile
	s.cake = v.cake
	s.cake_max = v.cake_max
	s.move = v.move
	s.units = (v.units as Array).duplicate(true)
	s.round = v.round
	s.rounds = v.rounds
	s.spawns = (v.spawns as Array).duplicate(true)
	s.next_id = v.next_id
	s._make_dist()
	return s


# --- board -------------------------------------------------------------------

static func inside(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < W and p.y < H


func tile_at(p: Vector2i) -> int:
	return tile[p.y * W + p.x]


func unit_at(p: Vector2i) -> Variant:
	for u: Dictionary in units:
		if u.p == p:
			return u
	return null


func by_id(id: int) -> Variant:
	for u: Dictionary in units:
		if u.id == id:
			return u
	return null


func is_free(p: Vector2i) -> bool:
	return inside(p) and tile_at(p) == GRASS and unit_at(p) == null


func gummies() -> Array:
	return units.filter(func(u: Dictionary) -> bool: return u.k == "g")


func ants() -> Array:
	return units.filter(func(u: Dictionary) -> bool: return u.k != "g")


func lost() -> bool:
	return cake <= 0 or gummies().is_empty()


func won() -> bool:
	return round > rounds and not lost()


func dist(p: Vector2i) -> int:
	return _dist[p.y * W + p.x]


func _make_dist() -> void:
	_dist = PackedInt32Array()
	_dist.resize(W * H)
	_dist.fill(999)
	var todo: Array[Vector2i] = []
	for i in W * H:
		if tile[i] == CAKE:
			_dist[i] = 0
			todo.append(Vector2i(i % W, i / W))
	var at := 0
	while at < todo.size():
		var p := todo[at]
		at += 1
		for d in DIRS:
			var q := p + d
			if inside(q) and _dist[q.y * W + q.x] == 999 and tile_at(q) == GRASS:
				_dist[q.y * W + q.x] = _dist[p.y * W + p.x] + 1
				todo.append(q)


# --- your turn ---------------------------------------------------------------

## Squares a gummy can walk to this turn (its own square included).
func reach(g: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = [g.p]
	if g.moved or g.acted:
		return out
	var seen := {g.p: 0}
	var at := 0
	while at < out.size():
		var p := out[at]
		at += 1
		if int(seen[p]) >= move:
			continue
		for d in DIRS:
			var q := p + d
			if not seen.has(q) and is_free(q):
				seen[q] = int(seen[p]) + 1
				out.append(q)
	return out


func walk(id: int, to: Vector2i) -> void:
	var g: Dictionary = by_id(id)
	g.p = to
	g.moved = true


## Ants a gummy could shove right now.
func targets(g: Dictionary) -> Array:
	var out: Array = []
	if g.acted:
		return out
	for d in DIRS:
		var u: Variant = unit_at(g.p + d)
		if u != null and u.k != "g":
			out.append(u)
	return out


## What a shove would do: "move", "jam", "off" or "bump".
func shove_result(g: Dictionary, a: Dictionary) -> String:
	var to: Vector2i = a.p + (a.p - g.p)
	if not inside(to):
		return "off"
	if tile_at(to) == JAM:
		return "jam"
	if tile_at(to) != GRASS or unit_at(to) != null:
		return "bump"
	return "move"


## Returns an event: {what, id, from, to, other}.
func shove(gid: int, aid: int) -> Dictionary:
	var g: Dictionary = by_id(gid)
	var a: Dictionary = by_id(aid)
	g.acted = true
	g.moved = true
	var to: Vector2i = a.p + (a.p - g.p)
	var ev := {"what": shove_result(g, a), "id": aid, "from": a.p, "to": to, "other": -1}
	match ev.what:
		"off", "jam":
			a.p = to
			_kill(a)
		"bump":
			var b: Variant = unit_at(to)
			if b != null and b.k != "g":
				ev.other = b.id
				_hurt(b)
			_hurt(a)
		"move":
			a.p = to
	return ev


func rest(gid: int) -> void:
	var g: Dictionary = by_id(gid)
	g.acted = true
	g.moved = true


# --- their turn --------------------------------------------------------------

## Every ant acts in order. Returns events: {what, id, from, to, other}.
func ants_act() -> Array:
	var ev: Array = []
	for a: Dictionary in ants():
		if by_id(a.id) == null: # bitten to death earlier this round
			continue
		ev.append(act(a))
		if lost():
			break
	return ev


func act(a: Dictionary) -> Dictionary:
	var to: Vector2i = a.p + a.d
	var ev := {"what": "wait", "id": a.id, "from": a.p, "to": to, "other": -1}
	if a.bite:
		ev.what = "bite"
		if inside(to) and tile_at(to) == CAKE:
			cake -= 1
			ev.what = "cake"
		else:
			var u: Variant = unit_at(to) if inside(to) else null
			if u != null:
				ev.other = u.id
				_hurt(u)
	elif inside(to) and tile_at(to) == JAM and unit_at(to) == null:
		a.p = to
		_kill(a)
		ev.what = "jam"
	elif is_free(to):
		a.p = to
		ev.what = "step"
	return ev


## New ants climb out, everyone plans, gummies get their moves back.
## Returns the ids that arrived.
func next_round() -> Array[int]:
	var born: Array[int] = []
	if round >= rounds: # that was the last one: the picnic's saved
		round += 1
		return born
	if round - 1 < spawns.size():
		for s: Array in spawns[round - 1]:
			var p := Vector2i(int(s[0]), 0)
			if is_free(p):
				born.append(add_ant(p, String(s[1])))
	round += 1
	for u: Dictionary in units:
		u.moved = false
		u.acted = false
	plan_all()
	return born


func add_ant(p: Vector2i, k: String) -> int:
	units.append({"id": next_id, "k": k, "p": p, "hp": 2 if k == "s" else 1, "d": Vector2i(0, 1), "bite": false,
		"moved": false, "acted": false})
	next_id += 1
	return next_id - 1


func add_gummy(p: Vector2i, hp: int) -> int:
	units.append({"id": next_id, "k": "g", "p": p, "hp": hp, "d": Vector2i.ZERO, "bite": false, "moved": false, "acted": false})
	next_id += 1
	return next_id - 1


func plan_all() -> void:
	for a: Dictionary in ants():
		plan(a)


## Head for the cake; bite whatever's in the way if it's cake or a gummy.
func plan(a: Dictionary) -> void:
	var best := Vector2i(0, 1)
	var bd := 9999
	for d in DIRS:
		var q: Vector2i = a.p + d
		if not inside(q):
			continue
		var t := tile_at(q)
		var v := 0 if t == CAKE else (dist(q) if t == GRASS else 9998)
		if v < bd:
			bd = v
			best = d
	a.d = best
	var q2: Vector2i = a.p + best
	var u: Variant = unit_at(q2)
	a.bite = tile_at(q2) == CAKE or (u != null and u.k == "g")


## Your whole turn is over: ants act, then the next round starts (unless it's over).
func end_turn() -> Array:
	var ev := ants_act()
	if not lost():
		next_round()
	return ev


func _hurt(u: Dictionary) -> void:
	u.hp -= 1
	if u.hp <= 0:
		_kill(u)


func _kill(u: Dictionary) -> void:
	units.erase(u)


# --- for bots ----------------------------------------------------------------

## Higher is better for you. Looks at the board after the ants have acted.
func score() -> float:
	if lost():
		return -1e6 + round * 1000.0
	if won():
		return 1e6 + cake * 1000.0
	var s := cake * 1000.0
	for u: Dictionary in units:
		if u.k == "g":
			s += 90.0 + u.hp * 50.0
		else:
			s -= 40.0 + u.hp * 30.0
			var dd := dist(u.p)
			s -= maxf(0.0, 7.0 - dd) * 12.0
			if u.bite and inside(u.p + u.d) and tile_at(u.p + u.d) == CAKE:
				s -= 450.0
	return s


## One random full turn for the gummies that haven't acted: [[gid, to, aid], ...].
## Leans towards shoving, since that's what wins.
func random_turn(rng: RandomNumberGenerator, lean := 0.8) -> Array:
	var plan_out: Array = []
	var order := gummies().filter(func(g: Dictionary) -> bool: return not g.acted)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = order[i]
		order[i] = order[j]
		order[j] = t
	for g: Dictionary in order:
		var opts: Array = []   # [to, aid]
		var shoves: Array = []
		for p in reach(g):
			var was: Vector2i = g.p
			g.p = p
			for a: Dictionary in targets(g):
				shoves.append([p, a.id])
			g.p = was
			opts.append([p, -1])
		var pick: Array = shoves[rng.randi_range(0, shoves.size() - 1)] if not shoves.is_empty() and rng.randf() < lean \
			else opts[rng.randi_range(0, opts.size() - 1)]
		do_step(g.id, pick[0], pick[1])
		plan_out.append([g.id, pick[0], pick[1]])
	return plan_out


## One gummy's move: walk to `to`, then shove `aid` (or rest, if -1).
func do_step(gid: int, to: Vector2i, aid: int) -> void:
	var g: Dictionary = by_id(gid)
	if g.p != to:
		walk(gid, to)
	if aid >= 0 and by_id(aid) != null:
		shove(gid, aid)
	else:
		rest(gid)
