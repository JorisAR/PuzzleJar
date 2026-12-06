class_name FeudAI
## The bots' brain. For each place it could hop to, and each foe, it solves for throws that
## would reach, plays them through the same prediction the aim guide uses, and scores the
## result. Skill only changes how many places it considers, which items it trusts itself
## with, and how much its hand shakes.

const I := preload("res://games/feud/feud_items.gd")
const ERR: Array[float] = [0.17, 0.14, 0.115, 0.095, 0.078, 0.062, 0.048, 0.036, 0.026, 0.016]
const SPOTS: Array[int] = [0, 2, 4, 5, 6, 7, 8, 9, 10, 12]
const TIMES: Array[float] = [0.35, 0.55, 0.8, 1.1, 1.45, 1.9, 2.4]


class Plan:
	var score := -INF
	var kind := -1
	var v := Vector2.ZERO        # velocity, or the place for spot items
	var hops: Array[Vector2] = []


## Seconds that respect pausing. False if the turn ended meanwhile.
static func _wait(g: Variant, token: int, secs: float) -> bool:
	if g.quiet:
		secs *= 0.02
	while secs > 0.0:
		if not g.is_inside_tree():
			return false
		await g.get_tree().process_frame
		if not is_instance_valid(g) or g._token != token:
			return false
		if not g.paused:
			secs -= minf(0.05, g.get_process_delta_time()) * g.warp
	return true


static func take_turn(g: Variant, u: Variant) -> void:
	var token: int = g._token
	if not await _wait(g, token, 0.9):
		return
	var plan: Plan = await _plan(g, u, token)
	if plan == null or g._token != token:
		return
	for h in plan.hops:
		g._bot_kind = I.HOP
		g._bot_aim = h
		if not await _wait(g, token, 0.45):
			return
		g._bot_kind = -1
		g.use(I.HOP, h)
		while g.phase == g.HOPPING:
			if not await _wait(g, token, 0.05):
				return
		if g._token != token or u.dead:
			return
		if not await _wait(g, token, 0.15):
			return
	if not plan.hops.is_empty():
		# landed somewhere slightly different: line the shot up again from here
		var again: Plan = await _best_from(g, u, u.p, token, true)
		if again == null or g._token != token:
			return
		again.hops = plan.hops
		plan = again
	if plan.kind < 0:
		g._say("Pass", Pal.MUTED)
		g._end_turn()
		return
	g._bot_kind = plan.kind
	var how: String = I.DEF[plan.kind].how
	var v := plan.v
	if how == "fling":
		var err := ERR[g.diff - 1]
		v = v.rotated(g._rng.randfn(0.0, err)) * (1.0 + g._rng.randfn(0.0, err * 0.7))
		v = v.limit_length(g.MAX_THROW)
	elif how == "spot" and plan.kind != I.ZIP:
		v.x += g._rng.randfn(0.0, ERR[g.diff - 1] * 260.0)
	g._bot_aim = v if how == "fling" else Vector2.ZERO
	if not await _wait(g, token, 0.85):
		return
	g._bot_kind = -1
	g.use(plan.kind, v)


static func _plan(g: Variant, u: Variant, token: int) -> Plan:
	var best: Plan = await _best_from(g, u, u.p, token, true)
	if best == null:
		return null
	var n := mini(SPOTS[g.diff - 1], 12)
	if g.hops <= 0 or n == 0 or best.score > 70.0:
		return best
	# try standing somewhere else
	var seen: Array[Vector2] = [u.p]
	for i in n:
		var up := deg_to_rad([62.0, 78.0, 45.0][floori(i / 2.0) % 3])
		var h: Vector2 = Vector2(cos(up) * (1.0 if i % 2 == 0 else -1.0), -sin(up)) * g.MAX_HOP * (1.0 if i < 6 else 0.75)
		var to: Vector2 = g.sim_hop(u.p, h)
		var fresh: bool = to != Vector2.INF and to.y < g.lava - 60.0
		for q in seen:
			fresh = fresh and q.distance_to(to) > 46.0
		if not fresh:
			continue
		seen.append(to)
		var alt: Plan = await _best_from(g, u, to, token, false)
		if alt == null:
			return null
		alt.score -= 6.0
		if alt.score > best.score:
			alt.hops = [h]
			best = alt
	if best.score < 6.0 and best.hops.is_empty(): # nothing in reach: close in
		best.hops = _approach(g, u)
	return best


## A couple of hops that bring us nearer somebody.
static func _approach(g: Variant, u: Variant) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var from: Vector2 = u.p
	for step in mini(g.hops, 2):
		var best := Vector2.ZERO
		var best_p := from
		var best_d := _nearest(g, u, from) - 20.0
		for k in 8:
			var h: Vector2 = Vector2.from_angle(-PI * 0.5 + (k - 3.5) * 0.28) * g.MAX_HOP
			var to: Vector2 = g.sim_hop(from, h)
			if to == Vector2.INF or to.y > g.lava - 70.0:
				continue
			var d := _nearest(g, u, to)
			if d < best_d and d > 150.0:
				best_d = d
				best = h
				best_p = to
		if best == Vector2.ZERO:
			break
		out.append(best)
		from = best_p
	return out


static func _nearest(g: Variant, u: Variant, q: Vector2) -> float:
	var d := INF
	for e: Variant in g.alive(1 - u.team):
		d = minf(d, e.p.distance_to(q))
	return d


## The best thing to do from `spot`. `full` looks at more items and arcs.
static func _best_from(g: Variant, u: Variant, spot: Vector2, token: int, full: bool) -> Plan:
	var d: int = g.diff
	var have: Array = g.stock[u.team]
	var kinds: Array[int] = [I.POP, I.DART]
	if d >= 3 and full:
		for k: int in [I.DRILL, I.CLUSTER, I.BOUNCE]:
			if have[k] != 0:
				kinds.append(k)
	var list: Array[Plan] = []
	var clock := Time.get_ticks_msec()
	var foes: Array = g.alive(1 - u.team)
	foes.sort_custom(func(a: Variant, b: Variant) -> bool: return a.p.distance_squared_to(spot) < b.p.distance_squared_to(spot))
	for e: Variant in foes.slice(0, 3):
		for k in kinds:
			clock = await g.breathe(clock, 7)
			if g._token != token:
				return null
			var def: Dictionary = I.DEF[k]
			var acc := Vector2(g.wind, g.SHOT_G * float(def.g))
			var top: Plan = null
			for i in TIMES.size():
				if not full and i % 2 == 1:
					continue
				var t := TIMES[i]
				var v: Vector2 = (e.p - spot) / t - acc * t * 0.5
				if v.length() > g.MAX_THROW:
					continue
				var pl := Plan.new()
				pl.kind = k
				pl.v = v
				var end: Vector2 = g.sim_shot(k, spot, v, u)
				pl.score = _worth(g, u, spot, end, def.blast, def.dmg, e.p) - (9.0 if have[k] > 0 else 0.0)
				if top == null or pl.score > top.score:
					top = pl
			if top:
				list.append(top)
	if full and d >= 4:
		_specials(g, u, spot, foes, have, list)
	if full and d >= 3 and have[I.SNACK] != 0 and u.hp < u.full * 0.4:
		var sn := Plan.new()
		sn.kind = I.SNACK
		sn.score = 30.0
		list.append(sn)
	list.sort_custom(func(a: Plan, b: Plan) -> bool: return a.score > b.score)
	if list.is_empty():
		return Plan.new() # score -INF, kind -1: pass
	# weaker bots don't always spot the best shot
	var pool := 1
	for i in range(1, mini(list.size(), 1 + floori((10 - d) / 3.0))):
		if list[i].score > maxf(4.0, list[0].score * 0.5):
			pool = i + 1
	var got: Plan = list[g._rng.randi_range(0, pool - 1)]
	if got.score < -12.0: # everything on offer hurts us more than them
		got.kind = -1
	return got


static func _specials(g: Variant, u: Variant, spot: Vector2, foes: Array, have: Array, list: Array[Plan]) -> void:
	for e: Variant in foes:
		if have[I.LASER] != 0:
			var cover := 0.0
			var y: float = e.p.y - 24.0
			while y > 0.0 and cover < 200.0:
				if g.field.depth(Vector2(e.p.x, y)) > 0.0:
					cover += 12.0
				y -= 12.0
			if cover < 140.0:
				var pl := Plan.new()
				pl.kind = I.LASER
				pl.v = e.p
				pl.score = minf(52.0, e.hp) + (24.0 if e.hp <= 52.0 else 0.0) - 22.0
				for m: Variant in g.alive(u.team):
					var at: Vector2 = spot if m == u else m.p
					if absf(at.x - e.p.x) < 70.0:
						pl.score -= 60.0
				list.append(pl)
		if have[I.NUKE] != 0 and g.field.depth(Vector2(e.p.x, 60.0)) < -10.0:
			var top: float = g.field.top_at(e.p.x)
			var pl2 := Plan.new()
			pl2.kind = I.NUKE
			pl2.v = e.p
			pl2.score = _worth(g, u, spot, Vector2(e.p.x, minf(top, g.lava) - 22.0), I.DEF[I.NUKE].blast, I.DEF[I.NUKE].dmg, e.p) - 34.0
			list.append(pl2)


## Harm done minus harm taken, with a little credit for getting close.
static func _worth(g: Variant, u: Variant, spot: Vector2, c: Vector2, radius: float, dmg: float, aim: Vector2) -> float:
	if c == Vector2.INF:
		return -20.0
	var s := 4.0 * (1.0 - clampf(c.distance_to(aim) / 400.0, 0.0, 1.0))
	for m: Variant in g.units:
		if m.dead:
			continue
		var h: float = g.harm(c, radius, dmg, spot if m == u else m.p)
		if h < 1.0:
			continue
		var real := minf(h, m.hp)
		if m.team != u.team:
			s += real + (26.0 if h >= m.hp else 0.0)
		else:
			s -= real * (1.5 if m == u else 1.2) + (45.0 if h >= m.hp else 0.0)
	return s
