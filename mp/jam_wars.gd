class_name JamWars
extends MpGame
## Risk on a picnic table. 2-4 players, 24 lands, four regions with a bonus for holding all of one.
## A turn: place the armies you earn, attack as often as you like, then (optionally) move some once.
##
## State: o owner per land, a armies per land, t seat to move, ph phase (0 place, 1 attack, 2 move), pool armies
## still to place, rs dice generator state, rd round, w winner (-2 going, -1 draw), ac attacks this turn,
## log the last attack. Actions: {k:"p", to, n} place, {k:"a", f, to, all} attack (all = until it is
## decided), {k:"f", f, to, n} move, {k:"e"} end the phase. Dice come from `rs`, so a move is a pure
## function of the state and every device that replays it agrees.

const BOT_LIMIT := [3, 7, 12]


func _init() -> void:
	id = "jam_wars"
	title = "Jam Wars"
	blurb = "Roll dice, take lands, own the table."
	min_players = 2
	max_players = 4
	default_players = 2
	bot_delay = Vector2(0.22, 0.4)
	gen = 2
	accent = Color("37c98b")
	RiskMap.ensure()


func make_view() -> MpView:
	return RiskView.new()


func options() -> Array[Dictionary]:
	return [
		Rules.row("rounds", "Length", ["12 rounds", "24 rounds", "To the end"], [12, 24, 80], 1),
		Rules.row("armies", "Armies at the start", ["Few", "Normal", "Many"], [8, 16, 26], 1),
	]


func new_state(players: int, rng_seed: int, first: int, o := {}) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = rng_seed
	var lands: Array = range(RiskMap.N)
	for i in range(lands.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t: Variant = lands[i]
		lands[i] = lands[j]
		lands[j] = t
	var own: Array = []
	var a: Array = []
	own.resize(RiskMap.N)
	a.resize(RiskMap.N)
	for i in RiskMap.N:
		own[lands[i]] = i % players
		a[lands[i]] = 1
	for p in players:
		var mine: Array = []
		for i in RiskMap.N:
			if own[i] == p:
				mine.append(i)
		for k in int(o.get("armies", 16)) - (players - 2):
			a[mine[r.randi_range(0, mine.size() - 1)]] += 1
	var s := {"o": own, "mr": int(o.get("rounds", 24)), "a": a, "t": first, "ph": 0, "pool": 0, "rs": r.randi() & 0x7fffffff, "rd": 1, "w": -2, "ac": 0, "log": {}, "n": players}
	s.pool = _income(s, first)
	return s


func turn(s: Dictionary) -> int:
	return int(s.t) if int(s.w) == -2 else -1


func winner(s: Dictionary) -> int:
	return int(s.w)


func seat_info(s: Dictionary, seat: int) -> String:
	var lands := 0
	var armies := 0
	for i in RiskMap.N:
		if int(s.o[i]) == seat:
			lands += 1
			armies += int(s.a[i])
	return "out" if lands == 0 else "%d lands · %d armies" % [lands, armies]


func standing(s: Dictionary) -> Array:
	var size := func(p: int) -> int:
		var sc := 1000000 if p == int(s.w) else 0
		for i in RiskMap.N:
			if int(s.o[i]) == p:
				sc += 100 + int(s.a[i])
		return sc
	var seats: Array = range(int(s.n))
	seats.sort_custom(func(x: int, y: int) -> bool: return size.call(x) > size.call(y))
	return seats


func _income(s: Dictionary, seat: int) -> int:
	var lands := 0
	for i in RiskMap.N:
		if int(s.o[i]) == seat:
			lands += 1
	var n := maxi(3, lands / 3)
	for r in 4:
		var all := true
		for i in RiskMap.region_lands(r):
			if int(s.o[i]) != seat:
				all = false
				break
		if all:
			n += RiskMap.BONUS[r]
	return n


func _roll(s: Dictionary) -> int:
	s.rs = (int(s.rs) * 1103515245 + 12345) & 0x7fffffff
	return ((int(s.rs) >> 16) % 6) + 1


func _alive(s: Dictionary, seat: int) -> bool:
	for i in RiskMap.N:
		if int(s.o[i]) == seat:
			return true
	return false


func _end_turn(s: Dictionary) -> void:
	var n := int(s.n)
	var seat := int(s.t)
	for k in n:
		var nxt := (seat + 1 + k) % n
		if _alive(s, nxt):
			if nxt <= seat:
				s.rd = int(s.rd) + 1
			s.t = nxt
			break
	s.ph = 0
	s.ac = 0
	s.pool = _income(s, int(s.t))
	if int(s.rd) > int(s.mr):
		_by_size(s)


func _by_size(s: Dictionary) -> void:
	var best := -1
	var who := -1
	var tie := false
	for p in int(s.n):
		var sc := 0
		for i in RiskMap.N:
			if int(s.o[i]) == p:
				sc += 100 + int(s.a[i])
		if sc > best:
			best = sc
			who = p
			tie = false
		elif sc == best:
			tie = true
	s.w = -1 if tie else who


func _check_win(s: Dictionary) -> void:
	var left := -1
	for p in int(s.n):
		if _alive(s, p):
			if left >= 0:
				return
			left = p
	s.w = left


func apply(s: Dictionary, seat: int, act: Variant) -> bool:
	if typeof(act) != TYPE_DICTIONARY or int(s.w) != -2 or int(s.t) != seat:
		return false
	var k: Variant = act.get("k")
	var ph := int(s.ph)
	if k == "p":
		var to: Variant = act.get("to")
		var n: Variant = act.get("n")
		if ph != 0 or typeof(to) != TYPE_INT or typeof(n) != TYPE_INT or to < 0 or to >= RiskMap.N:
			return false
		if int(s.o[to]) != seat or n < 1 or n > int(s.pool):
			return false
		s.a[to] = int(s.a[to]) + n
		s.pool = int(s.pool) - n
		if int(s.pool) == 0:
			s.ph = 1
		return true
	if k == "a":
		var f: Variant = act.get("f")
		var to: Variant = act.get("to")
		if ph != 1 or typeof(f) != TYPE_INT or typeof(to) != TYPE_INT or f < 0 or f >= RiskMap.N or to < 0 or to >= RiskMap.N:
			return false
		if int(s.o[f]) != seat or int(s.o[to]) == seat or int(s.a[f]) < 2 or not RiskMap.adj[f].has(to):
			return false
		_attack(s, seat, f, to, act.get("all") == true)
		return true
	if k == "f":
		var f: Variant = act.get("f")
		var to: Variant = act.get("to")
		var n: Variant = act.get("n")
		if ph != 2 or typeof(f) != TYPE_INT or typeof(to) != TYPE_INT or typeof(n) != TYPE_INT or f < 0 or f >= RiskMap.N or to < 0 or to >= RiskMap.N or f == to:
			return false
		if int(s.o[f]) != seat or int(s.o[to]) != seat or n < 1 or n > int(s.a[f]) - 1 or not connected(s, f, to):
			return false
		s.a[f] = int(s.a[f]) - n
		s.a[to] = int(s.a[to]) + n
		_end_turn(s)
		return true
	if k == "e":
		if ph == 1:
			s.ph = 2
			return true
		if ph == 2:
			_end_turn(s)
			return true
	return false


func _attack(s: Dictionary, seat: int, f: int, to: int, all: bool) -> void:
	var al_total := 0
	var dl_total := 0
	var ad: Array = []
	var dd: Array = []
	var won := false
	while true:
		var na := mini(3, int(s.a[f]) - 1)
		var nd := mini(2, int(s.a[to]))
		ad = []
		dd = []
		for i in na:
			ad.append(_roll(s))
		for i in nd:
			dd.append(_roll(s))
		ad.sort()
		ad.reverse()
		dd.sort()
		dd.reverse()
		var al := 0
		var dl := 0
		for i in mini(na, nd):
			if ad[i] > dd[i]:
				dl += 1
			else:
				al += 1
		s.a[f] = int(s.a[f]) - al
		s.a[to] = int(s.a[to]) - dl
		al_total += al
		dl_total += dl
		if int(s.a[to]) == 0:
			won = true
			var m := clampi(maxi(na, int(s.a[f]) / 2), 1, int(s.a[f]) - 1)
			var loser := int(s.o[to])
			s.a[f] = int(s.a[f]) - m
			s.a[to] = m
			s.o[to] = seat
			if not _alive(s, loser):
				_check_win(s)
			break
		if not all or int(s.a[f]) < 2:
			break
	s.ac = int(s.ac) + 1
	s.log = {"by": seat, "f": f, "to": to, "ad": ad, "dd": dd, "al": al_total, "dl": dl_total, "won": won}


## Own lands you can walk between without leaving your own territory.
func connected(s: Dictionary, a: int, b: int) -> bool:
	var seat := int(s.o[a])
	var seen := {a: true}
	var todo: Array = [a]
	while not todo.is_empty():
		var c: int = todo.pop_back()
		if c == b:
			return true
		for n: int in RiskMap.adj[c]:
			if not seen.has(n) and int(s.o[n]) == seat:
				seen[n] = true
				todo.append(n)
	return false


# --- bots ------------------------------------------------------------------------------

func bot(s: Dictionary, seat: int, rng: RandomNumberGenerator, level: int) -> Variant:
	level = clampi(level, 0, 2)
	match int(s.ph):
		0:
			return _bot_place(s, seat, rng, level)
		1:
			return _bot_attack(s, seat, rng, level)
	return _bot_move(s, seat, level)


func _enemy_ns(s: Dictionary, land: int) -> Array:
	var out: Array = []
	for n: int in RiskMap.adj[land]:
		if int(s.o[n]) != int(s.o[land]):
			out.append(n)
	return out


## How close `seat` is to owning a whole region by taking `land` (0..1).
func _region_gain(s: Dictionary, seat: int, land: int) -> float:
	var r: int = RiskMap.region[land]
	var lands := RiskMap.region_lands(r)
	var mine := 0
	for i in lands:
		if int(s.o[i]) == seat:
			mine += 1
	return float(mine + (1 if int(s.o[land]) != seat else 0)) / lands.size() * RiskMap.BONUS[r] / 4.0


func _bot_place(s: Dictionary, seat: int, rng: RandomNumberGenerator, level: int) -> Variant:
	var best := -1
	var best_sc := -1000.0
	for i in RiskMap.N:
		if int(s.o[i]) != seat:
			continue
		var foes := _enemy_ns(s, i)
		var sc := rng.randf() * (6.0 if level == 0 else 1.0)
		if not foes.is_empty():
			var weakest := 99
			var strongest := 0
			for e: int in foes:
				weakest = mini(weakest, int(s.a[e]))
				strongest = maxi(strongest, int(s.a[e]))
			sc += 4.0 + float(s.a[i]) * 0.6 - float(weakest) * 0.5
			if level >= 1:
				sc += maxf(0.0, strongest - int(s.a[i])) * 0.4
			if level >= 2:
				for e: int in foes:
					sc += _region_gain(s, seat, e) * 2.0
		sc -= 0.0 if not foes.is_empty() else 5.0
		if sc > best_sc:
			best_sc = sc
			best = i
	return {"k": "p", "to": best, "n": int(s.pool)}


func _bot_attack(s: Dictionary, seat: int, rng: RandomNumberGenerator, level: int) -> Variant:
	if int(s.ac) >= BOT_LIMIT[level] or (level == 0 and rng.randf() < 0.18):
		return {"k": "e"}
	var best: Variant = null
	var best_sc := -1000.0
	for f in RiskMap.N:
		if int(s.o[f]) != seat or int(s.a[f]) < 2:
			continue
		for e: int in _enemy_ns(s, f):
			var mine := int(s.a[f]) - 1
			var theirs := int(s.a[e])
			var edge := mine - theirs
			var need: int = [1, 0, -1][level]
			if edge < need and not (level == 2 and theirs <= 2 and mine >= 2):
				continue
			var sc := float(edge) + rng.randf() * 0.5
			if level >= 1:
				sc += _region_gain(s, seat, e) * 3.0
				var last := true
				for i in RiskMap.N:
					if i != e and int(s.o[i]) == int(s.o[e]):
						last = false
						break
				if last:
					sc += 3.0
			if sc > best_sc:
				best_sc = sc
				best = {"k": "a", "f": f, "to": e, "all": true}
	return best if best != null else {"k": "e"}


func _bot_move(s: Dictionary, seat: int, level: int) -> Variant:
	if level == 0:
		return {"k": "e"}
	var src := -1
	for i in RiskMap.N:
		if int(s.o[i]) == seat and int(s.a[i]) >= 2 and _enemy_ns(s, i).is_empty() and (src < 0 or int(s.a[i]) > int(s.a[src])):
			src = i
	if src < 0:
		return {"k": "e"}
	var dst := -1
	var dst_sc := -1.0
	for i in RiskMap.N:
		if int(s.o[i]) != seat or i == src:
			continue
		var foes := _enemy_ns(s, i)
		if foes.is_empty() or not connected(s, src, i):
			continue
		var sc := 0.0
		for e: int in foes:
			sc += float(s.a[e])
		sc -= float(s.a[i])
		if sc > dst_sc:
			dst_sc = sc
			dst = i
	if dst < 0:
		return {"k": "e"}
	return {"k": "f", "f": src, "to": dst, "n": int(s.a[src]) - 1}


func draw_icon(ci: CanvasItem, c: Vector2, s: float) -> void:
	var pts := [Vector2(-0.34, -0.3), Vector2(0.05, -0.38), Vector2(0.36, -0.12), Vector2(-0.12, 0.05), Vector2(0.28, 0.34), Vector2(-0.36, 0.34)]
	var own := [0, 1, 0, 2, 1, 0]
	for e: Array in [[0, 1], [1, 2], [0, 3], [1, 3], [2, 4], [3, 4], [3, 5], [5, 4]]:
		ci.draw_line(c + pts[e[0]] * s, c + pts[e[1]] * s, Color(1, 1, 1, 0.7), s * 0.035, true)
	for i in pts.size():
		var col: Color = Pal.CANDY[own[i]]
		Art.circle(ci, c + pts[i] * s, s * 0.115, Color(1, 1, 1, 0.95))
		Art.circle(ci, c + pts[i] * s, s * 0.09, col)
