class_name IsleBot
extends RefCounted
## Plays Honey Isle. It looks only at its own hand and at what everyone can see. One call, one action.
## Easy misjudges spots and never haggles; Normal and Hard save up for something and trade towards it,
## and Hard also picks on whoever is ahead.

var g: HoneyIsle
var s: Dictionary
var me := 0
var rng: RandomNumberGenerator
var level := 1
var hand: Array
var _inc: Array = []


func _init(game: HoneyIsle, state: Dictionary, seat: int, r: RandomNumberGenerator, lv: int) -> void:
	g = game
	s = state
	me = seat
	rng = r
	level = lv
	hand = s.h[me]


## null when there is nothing for this seat to do right now.
func pick() -> Variant:
	if not s.of.is_empty():
		return _reply() if int(s.of.a[me]) == 0 else null
	match int(s.ph):
		HoneyIsle.DROP:
			return _drop() if int(s.owe[me]) > 0 else null
		HoneyIsle.COTTAGE:
			return {"k": "h", "v": _best(g.cottage_spots(s, me), spot_value)}
		HoneyIsle.PATH, HoneyIsle.FREE:
			return {"k": "r", "e": _best(g.path_spots(s, me), path_value)}
		HoneyIsle.ROLL:
			if level > 0 and _ants_on_me() and g.can_play(s, me, HoneyIsle.CATCHER):
				return {"k": "play", "c": HoneyIsle.CATCHER}
			return {"k": "roll"}
		HoneyIsle.ANTS:
			return {"k": "b", "x": _best(g.ant_spots(s), _ant_value)}
		HoneyIsle.STEAL:
			return {"k": "s", "p": _best(g.victims(s), func(p: int) -> float: return threat(p) + g.hand_count(s, p) * 0.2)}
	return _main()


func _best(list: Array, value: Callable) -> int:
	var best := -1
	var top := -INF
	for x: int in list:
		var v: float = value.call(x) + rng.randf() * [5.0, 2.8, 0.1][level]
		if v > top:
			top = v
			best = x
	return best


static func pips(n: int) -> int:
	return 0 if n == 0 else 6 - absi(7 - n)


func threat(p: int) -> float:
	return float(g.points(s, p)) if level < 2 else g.points(s, p) * 2.0 + int(s.rl[p]) * 0.1


## Pips per good this seat already collects.
func _income() -> Array:
	var out := [0, 0, 0, 0, 0]
	for c in IsleMap.CORNERS:
		if int(s.co[c]) == me:
			for h: int in IsleMap.corner_hexes[c]:
				if int(s.hx[h]) != HoneyIsle.NONE:
					out[int(s.hx[h])] += pips(int(s.nu[h])) * int(s.cl[c])
	return out


## How good a corner is to live on: how often it pays, and whether it pays something we lack.
func spot_value(c: int) -> float:
	if _inc.is_empty():
		_inc = _income()
	var v := 0.0
	var seen := {}
	for h: int in IsleMap.corner_hexes[c]:
		var good := int(s.hx[h])
		if good == HoneyIsle.NONE:
			continue
		v += pips(int(s.nu[h]))
		if not seen.has(good):
			v += 0.8 + (1.6 if _inc[good] == 0 else 0.0)
		seen[good] = true
		if level == 2 and good >= HoneyIsle.WAFFLE:
			v += pips(int(s.nu[h])) * 0.25
	var hb := IsleMap.corner_harbour[c]
	if hb >= 0:
		v += 0.8 if int(s.hb[hb]) == HoneyIsle.NONE else _inc[int(s.hb[hb])] * 0.2
	return v


## A path is worth the best free corner it leads to, less the further away that is.
func path_value(e: int) -> float:
	var best := 0.0
	for c: int in IsleMap.side_ends[e]:
		if int(s.co[c]) >= 0:
			continue
		if g.roomy(s, c):
			best = maxf(best, spot_value(c))
		for n: int in IsleMap.corner_near[c]:
			if g.roomy(s, n):
				best = maxf(best, spot_value(n) * 0.62)
	if int(s.ph) != HoneyIsle.PATH and level > 0 and int(s.lp) != me:
		s.so[e] = me
		var l := g.longest(s, me)
		s.so[e] = -1
		if l > int(s.rl[me]) and l >= 4:
			best += 2.5
	return best


func _ants_on_me() -> bool:
	for c: int in IsleMap.hex_corners[int(s.ant)]:
		if int(s.co[c]) == me:
			return true
	return false


func _ant_value(h: int) -> float:
	var v := 0.0
	for c: int in IsleMap.hex_corners[h]:
		var p := int(s.co[c])
		if p == me:
			v -= 12.0
		elif p >= 0:
			v += pips(int(s.nu[h])) * int(s.cl[c]) * (0.5 + threat(p) * 0.12) + (1.0 if g.hand_count(s, p) > 0 else 0.0)
	return v


# --- the turn itself ---------------------------------------------------------------------

func _main() -> Dictionary:
	for c: int in [HoneyIsle.GRAB, HoneyIsle.PICK, HoneyIsle.PATHS, HoneyIsle.CATCHER]:
		if g.can_play(s, me, c):
			var a := _play(c)
			if not a.is_empty():
				return a
	var bakeries := g.bakery_spots(s, me) if g.built(s, me, 2) < HoneyIsle.MAX_BAKERIES else []
	var cottages := g.cottage_spots(s, me) if g.built(s, me, 1) < HoneyIsle.MAX_COTTAGES else []
	if not bakeries.is_empty() and g.has_goods(hand, HoneyIsle.COST_BAKERY):
		return {"k": "c", "v": _best(bakeries, spot_value)}
	if not cottages.is_empty() and g.has_goods(hand, HoneyIsle.COST_COTTAGE):
		return {"k": "h", "v": _best(cottages, spot_value)}
	var roads := g.path_spots(s, me) if g.paths(s, me) < HoneyIsle.MAX_PATHS else []
	var near := not cottages.is_empty()
	if not roads.is_empty() and g.has_goods(hand, HoneyIsle.COST_PATH) and (not near or g._sum(hand) > 6):
		var e := _best(roads, path_value)
		if path_value(e) > 2.0:
			return {"k": "r", "e": e}
	# what to save for: whatever is closest to being paid
	var plans: Array = []
	if near:
		plans.append(HoneyIsle.COST_COTTAGE)
	if not bakeries.is_empty():
		plans.append(HoneyIsle.COST_BAKERY)
	if not roads.is_empty() and not near:
		plans.append(HoneyIsle.COST_PATH)
	if not s.deck.is_empty():
		plans.append(HoneyIsle.COST_CARD)
	plans.sort_custom(func(a: Array, b: Array) -> bool: return _missing(a) < _missing(b))
	if rng.randf() < [0.4, 0.75, 1.0][level]:
		for p: Array in plans:
			var a := _bank_for(p)
			if not a.is_empty():
				return a
	if s.tr == "all" and int(s.on) < level and (level == 2 or rng.randf() < 0.5):
		for p: Array in plans:
			var a := _offer_for(p)
			if not a.is_empty():
				return a
	if not s.deck.is_empty() and g.has_goods(hand, HoneyIsle.COST_CARD):
		if bakeries.is_empty() or g._sum(hand) > 5 or rng.randf() < 0.5:
			return {"k": "buy"}
	return {"k": "e"}


func _missing(cost: Array) -> int:
	var n := 0
	for i in 5:
		n += maxi(0, int(cost[i]) - int(hand[i]))
	return n


func _play(c: int) -> Dictionary:
	match c:
		HoneyIsle.CATCHER:
			if _ants_on_me() or int(s.la) != me or g._sum(hand) < 4:
				return {"k": "play", "c": c}
		HoneyIsle.PATHS:
			return {"k": "play", "c": c}
		HoneyIsle.PICK:
			for cost: Array in [HoneyIsle.COST_BAKERY, HoneyIsle.COST_COTTAGE, HoneyIsle.COST_CARD]:
				var need: Array = []
				for i in 5:
					for k in maxi(0, int(cost[i]) - int(hand[i])):
						need.append(i)
				if need.size() in [1, 2]:
					return {"k": "play", "c": c, "x": need[0], "y": need[-1]}
		HoneyIsle.GRAB:
			# what left the bank and isn't in our hand is in someone else's
			var best := 0
			var top := 0
			for i in 5:
				var v := 19 - int(s.bank[i]) - int(hand[i])
				if v > top:
					top = v
					best = i
			if top >= 3:
				return {"k": "play", "c": c, "x": best}
	return {}


## A bank swap that leaves `cost` closer, using only goods the plan doesn't need.
func _bank_for(cost: Array) -> Dictionary:
	if _missing(cost) == 0 or _missing(cost) > 2:
		return {}
	for w in 5:
		if int(hand[w]) >= int(cost[w]) or int(s.bank[w]) < 1:
			continue
		for i in 5:
			var r := g.rate(s, me, i)
			if i != w and int(hand[i]) - int(cost[i]) >= r:
				var give := [0, 0, 0, 0, 0]
				var want := [0, 0, 0, 0, 0]
				give[i] = r
				want[w] = 1
				return {"k": "bt", "g": give, "w": want}
	return {}


func _offer_for(cost: Array) -> Dictionary:
	if _missing(cost) != 1:
		return {}
	var give := [0, 0, 0, 0, 0]
	var want := [0, 0, 0, 0, 0]
	var spare := -1
	for i in 5:
		if int(hand[i]) < int(cost[i]):
			want[i] = 1
		elif int(hand[i]) > int(cost[i]) and (spare < 0 or int(hand[i]) - int(cost[i]) > int(hand[spare]) - int(cost[spare])):
			spare = i
	if spare < 0:
		return {}
	give[spare] = 1
	if int(s.on) > 0: # no luck with one for one: sweeten it, or leave it
		if int(hand[spare]) - int(cost[spare]) < 2:
			return {}
		give[spare] = 2
	return {"k": "of", "g": give, "w": want}


func _reply() -> Dictionary:
	var yes := false
	if g.points(s, int(s.of.by)) < int(s.goal) - (3 if level == 2 else 2):
		var gain := 0.0
		for i in 5:
			# the first of a good is worth most, a fourth hardly anything
			for k in int(s.of.g[i]):
				gain += 1.0 / (1.0 + int(hand[i]) + k)
			for k in int(s.of.w[i]):
				gain -= 1.0 / maxf(1.0, int(hand[i]) - k)
		yes = gain > [-0.2, 0.05, 0.05][level]
	return {"k": "re", "id": int(s.of.id), "y": yes}


func _drop() -> Dictionary:
	var keep := hand.duplicate()
	var out := [0, 0, 0, 0, 0]
	var want := HoneyIsle.COST_BAKERY if _missing(HoneyIsle.COST_BAKERY) <= _missing(HoneyIsle.COST_COTTAGE) else HoneyIsle.COST_COTTAGE
	for k in int(s.owe[me]):
		var at := 0
		var top := -99
		for i in 5:
			if int(keep[i]) > 0 and int(keep[i]) - int(want[i]) > top:
				top = int(keep[i]) - int(want[i])
				at = i
		keep[at] = int(keep[at]) - 1
		out[at] += 1
	return {"k": "d", "c": out}
