class_name HoneyIsle
extends MpGame
## Settle an island: the classic dice, trade and build game for 2-4, with our own names for things.
## Rules only; the board's shape is in IsleMap, the bots in IsleBot, the picture in IsleView.
##
## State (short keys, it goes over the wire):
##   hx hex -> good (5 = beach), nu hex -> number, hb harbour -> good (5 = any), ant hex the ants sit on
##   co corner -> owner or -1, cl corner -> 0 / 1 cottage / 2 bakery, so side -> owner or -1
##   h seat -> five counts, dc seat -> five surprise cards, dn those bought this turn, deck, bank, kn ants chased
##   ph phase, t seat to move, n players, rd turns so far, w winner, goal, od setup step, sv last setup corner
##   di dice, gn seat -> what the last roll gave, owe seat -> goods to drop, bk phase to go back to after the ants
##   fr free paths left, dv played a surprise this turn, of offer on the table, on offers made this turn
##   rl seat -> longest path, lp / la who holds Longest path / Most catchers, rs dice state, fd fair dice left
##   log last few things that happened: [what, seat, ...]
## Hidden from the others: hands, surprise cards, the deck and the dice state (see `view_state`).

enum { COTTAGE, PATH, ROLL, DROP, ANTS, STEAL, MAIN, FREE }
enum { CINNAMON, CARAMEL, FLOSS, WAFFLE, CRYSTAL, NONE }
enum { CATCHER, STAR, PATHS, PICK, GRAB }

const GOODS: Array[String] = ["Cinnamon", "Caramel", "Floss", "Waffle", "Crystal"]
const CARDS: Array[String] = ["Ant catcher", "Star", "Two paths", "Pick two", "Grab all"]
const CARD_TEXT: Array[String] = [
	"Move the ants and take a good from someone there.",
	"Worth 1 point. It counts by itself.",
	"Build two paths for free.",
	"Take any two goods from the bank.",
	"Name a good. Everyone hands you all of theirs.",
]
const COST_PATH: Array[int] = [1, 1, 0, 0, 0]
const COST_COTTAGE: Array[int] = [1, 1, 1, 1, 0]
const COST_BAKERY: Array[int] = [0, 0, 0, 2, 3]
const COST_CARD: Array[int] = [0, 0, 1, 1, 1]
const MAX_PATHS := 15
const MAX_COTTAGES := 5
const MAX_BAKERIES := 4
const MAX_ROUNDS := 100    ## a game nobody can finish goes to whoever is ahead
const CLASSIC_HEX: Array[int] = [4, 2, 0, 3, 1, 2, 1, 3, 0, 5, 0, 4, 0, 4, 3, 2, 1, 3, 2]
const CLASSIC_NUM: Array[int] = [10, 2, 9, 12, 6, 4, 10, 9, 11, 0, 3, 8, 8, 3, 4, 5, 5, 6, 11]
const CLASSIC_HARBOUR: Array[int] = [5, 3, 4, 5, 2, 5, 5, 1, 0]


func _init() -> void:
	id = "honey_isle"
	title = "Honey Isle"
	blurb = "Settle the island: trade, build, be first to the goal."
	max_players = 4
	default_players = 3
	hidden = true
	accent = Color("e8a317")
	bot_delay = Vector2(0.22, 0.38)
	IsleMap.ensure()


func options() -> Array[Dictionary]:
	return [
		Rules.row("goal", "Points to win", ["7", "8", "10", "12"], [7, 8, 10, 12], 2),
		Rules.row("board", "Island", ["Shuffled", "Classic"], ["shuffled", "classic"]),
		Rules.row("trade", "Trading", ["Everyone", "No bot offers", "Bank only"], ["all", "people", "bank"]),
		Rules.row("dice", "Dice", ["Random", "Fair"], ["random", "fair"]),
		Rules.row("ants", "Ants", ["Normal", "Friendly"], ["normal", "friendly"]),
	]


func make_view() -> MpView:
	return IsleView.new()


# --- setting up ------------------------------------------------------------------------

func new_state(players: int, rng_seed: int, first: int, o := {}) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = rng_seed
	var hx: Array = Array(CLASSIC_HEX.duplicate(), TYPE_NIL, "", null)
	var nu: Array = Array(CLASSIC_NUM.duplicate(), TYPE_NIL, "", null)
	var hb: Array = Array(CLASSIC_HARBOUR.duplicate(), TYPE_NIL, "", null)
	if o.get("board", "shuffled") == "shuffled":
		_shuffle(hx, r)
		_shuffle(hb, r)
		nu = _numbers(hx, r)
	var deck: Array = []
	for k in 5:
		for i in [14, 5, 2, 2, 2][k]:
			deck.append(k)
	_shuffle(deck, r)
	var s := {"hx": hx, "nu": nu, "hb": hb, "ant": hx.find(NONE), "co": _filled(IsleMap.CORNERS, -1), "cl": _filled(IsleMap.CORNERS, 0),
		"so": _filled(IsleMap.SIDES, -1), "h": [], "dc": [], "dn": _filled(5, 0), "deck": deck, "bank": _filled(5, 19), "kn": _filled(players, 0),
		"ph": COTTAGE, "t": first, "n": players, "rd": 0, "w": -2, "goal": int(o.get("goal", 10)), "od": 0, "sv": -1, "st": first,
		"di": [0, 0], "gn": [], "owe": _filled(players, 0), "bk": MAIN, "fr": 0, "dv": 0, "of": {}, "on": 0, "oi": 0,
		"rl": _filled(players, 0), "lp": -1, "la": -1, "rs": r.randi() & 0x7fffffff, "fd": [], "fair": 1 if o.get("dice", "random") == "fair" else 0,
		"nice": 1 if o.get("ants", "normal") == "friendly" else 0, "tr": str(o.get("trade", "all")), "log": []}
	for p in players:
		s.h.append(_filled(5, 0))
		s.dc.append(_filled(5, 0))
	return s


func _filled(n: int, v: Variant) -> Array:
	var a: Array = []
	a.resize(n)
	a.fill(v)
	return a


func _shuffle(a: Array, r: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t


## Number tokens with no two of 6 and 8 side by side.
func _numbers(hx: Array, r: RandomNumberGenerator) -> Array:
	var bag: Array = [2, 3, 3, 4, 4, 5, 5, 6, 6, 8, 8, 9, 9, 10, 10, 11, 11, 12]
	while true:
		_shuffle(bag, r)
		var out: Array = []
		var k := 0
		for h in IsleMap.HEXES:
			if hx[h] == NONE:
				out.append(0)
			else:
				out.append(bag[k])
				k += 1
		var fine := true
		for h in IsleMap.HEXES:
			if out[h] in [6, 8]:
				for b: int in IsleMap.hex_near[h]:
					if out[b] in [6, 8]:
						fine = false
		if fine:
			return out
	return []


# --- who and how much -------------------------------------------------------------------

func turn(s: Dictionary) -> int:
	return int(s.t) if int(s.w) == -2 else -1


func actors(s: Dictionary) -> Array:
	var out: Array = []
	if int(s.w) != -2:
		return out
	if int(s.ph) == DROP:
		for p in int(s.n):
			if int(s.owe[p]) > 0:
				out.append(p)
	elif not s.of.is_empty():
		for p in int(s.n):
			if int(s.of.a[p]) == 0:
				out.append(p)
	else:
		out.append(int(s.t))
	return out


## Whoever made an offer may also take it back.
func can_act(s: Dictionary, seat: int) -> bool:
	return actors(s).has(seat) or (int(s.w) == -2 and not s.of.is_empty() and int(s.of.by) == seat)


## Answers and drops stand on their own: they are right or wrong whatever else has happened meanwhile.
func any_time(a: Variant) -> bool:
	return typeof(a) == TYPE_DICTIONARY and a.get("k") in ["re", "d"]


## Nobody waits for ever on someone who isn't looking: an unanswered offer is a no.
func timeout(s: Dictionary) -> Dictionary:
	if not s.of.is_empty() and not actors(s).is_empty():
		return {"secs": 12.0, "seat": actors(s)[0], "a": {"k": "re", "id": int(s.of.id), "y": false}}
	return {}


func winner(s: Dictionary) -> int:
	return int(s.w)


func _sum(a: Array) -> int:
	var n := 0
	for v: int in a:
		n += v
	return n


## How many goods a seat holds. Other people's hands arrive as [-count].
func hand_count(s: Dictionary, p: int) -> int:
	return -int(s.h[p][0]) if s.h[p].size() == 1 else _sum(s.h[p])


func card_count(s: Dictionary, p: int) -> int:
	if s.dc[p].size() == 1:
		return -int(s.dc[p][0])
	return _sum(s.dc[p]) + (_sum(s.dn) if p == int(s.t) else 0)


## Points everyone can see; with `all`, hidden stars too (only known for your own seat).
func points(s: Dictionary, p: int, all := false) -> int:
	var n := 0
	for c in IsleMap.CORNERS:
		if int(s.co[c]) == p:
			n += int(s.cl[c])
	n += 2 if int(s.lp) == p else 0
	n += 2 if int(s.la) == p else 0
	if all and s.dc[p].size() == 5:
		n += int(s.dc[p][STAR])
		if p == int(s.t) and s.dn.size() == 5:
			n += int(s.dn[STAR])
	return n


func seat_info(s: Dictionary, seat: int) -> String:
	if int(s.w) != -2:
		return "%d points" % points(s, seat, true)
	return "%d/%d pts · %d goods" % [points(s, seat, true), int(s.goal), hand_count(s, seat)]


func standing(s: Dictionary) -> Array:
	var seats: Array = range(int(s.n))
	seats.sort_custom(func(a: int, b: int) -> bool:
		if a == int(s.w) or b == int(s.w):
			return a == int(s.w) and b != a
		return points(s, a, true) > points(s, b, true))
	return seats


## What `seat` is allowed to know. Everything is shown once the game is over.
func view_state(s: Dictionary, seat: int) -> Dictionary:
	var v := s.duplicate(true)
	v.rs = 0
	v.fd = []
	if not s.deck.is_empty() and int(s.deck[0]) >= 0:
		v.deck = [-s.deck.size()]
	if int(s.w) != -2:
		return v
	for p in int(s.n):
		if p != seat:
			v.h[p] = [-hand_count(s, p)] # also right when `s` is such a view already
			v.dc[p] = [-card_count(s, p)]
	if seat != int(s.t):
		v.dn = []
	for e: Array in v.log:
		if e[0] == "steal" and seat != int(e[1]) and seat != int(e[2]):
			e[3] = NONE
	return v


# --- where things may go ------------------------------------------------------------------

func has_goods(hand: Array, cost: Array) -> bool:
	if hand.size() != 5:
		return false
	for i in 5:
		if int(hand[i]) < int(cost[i]):
			return false
	return true


func built(s: Dictionary, p: int, level: int) -> int:
	var n := 0
	for c in IsleMap.CORNERS:
		if int(s.co[c]) == p and int(s.cl[c]) == level:
			n += 1
	return n


func paths(s: Dictionary, p: int) -> int:
	return s.so.count(p)


func roomy(s: Dictionary, c: int) -> bool:
	if int(s.co[c]) >= 0:
		return false
	for b: int in IsleMap.corner_near[c]:
		if int(s.co[b]) >= 0:
			return false
	return true


func cottage_spots(s: Dictionary, p: int) -> Array:
	var out: Array = []
	for c in IsleMap.CORNERS:
		if not roomy(s, c):
			continue
		var joined := int(s.ph) == COTTAGE # the first two go anywhere
		for e: int in IsleMap.corner_sides[c]:
			if int(s.so[e]) == p:
				joined = true
		if joined:
			out.append(c)
	return out


func bakery_spots(s: Dictionary, p: int) -> Array:
	var out: Array = []
	for c in IsleMap.CORNERS:
		if int(s.co[c]) == p and int(s.cl[c]) == 1:
			out.append(c)
	return out


func path_spots(s: Dictionary, p: int) -> Array:
	var out: Array = []
	for e in IsleMap.SIDES:
		if int(s.so[e]) < 0 and _path_fits(s, p, e):
			out.append(e)
	return out


func _path_fits(s: Dictionary, p: int, e: int) -> bool:
	if int(s.ph) == PATH:
		return IsleMap.side_ends[e].has(int(s.sv))
	for c: int in IsleMap.side_ends[e]:
		if int(s.co[c]) == p:
			return true
		if int(s.co[c]) >= 0:
			continue # someone else's house blocks the way
		for e2: int in IsleMap.corner_sides[c]:
			if int(s.so[e2]) == p:
				return true
	return false


## Where the ants may go next. Friendly ants leave anyone with 2 points or fewer alone, if they can.
func ant_spots(s: Dictionary) -> Array:
	var all: Array = []
	var kind: Array = []
	for h in IsleMap.HEXES:
		if h == int(s.ant):
			continue
		all.append(h)
		var ok := true
		for c: int in IsleMap.hex_corners[h]:
			if int(s.co[c]) >= 0 and int(s.co[c]) != int(s.t) and points(s, int(s.co[c])) <= 2:
				ok = false
		if ok:
			kind.append(h)
	return kind if int(s.nice) == 1 and not kind.is_empty() else all


## Who the ants' new spot lets you take a good from.
func victims(s: Dictionary) -> Array:
	var out: Array = []
	for c: int in IsleMap.hex_corners[int(s.ant)]:
		var p := int(s.co[c])
		if p >= 0 and p != int(s.t) and not out.has(p) and hand_count(s, p) > 0:
			out.append(p)
	return out


## What the bank wants for one good: 4, or 3 / 2 with the right harbour.
func rate(s: Dictionary, p: int, good: int) -> int:
	var best := 4
	for c in IsleMap.CORNERS:
		var h := IsleMap.corner_harbour[c]
		if h >= 0 and int(s.co[c]) == p:
			if int(s.hb[h]) == NONE:
				best = mini(best, 3)
			elif int(s.hb[h]) == good:
				best = 2
	return best


## Would the bank take `give` for `want`?
func bank_ok(s: Dictionary, p: int, give: Array, want: Array) -> bool:
	var lots := 0
	for i in 5:
		if (int(give[i]) > 0 and int(want[i]) > 0) or int(want[i]) > int(s.bank[i]):
			return false
		var r := rate(s, p, i)
		if int(give[i]) % r != 0:
			return false
		lots += int(give[i]) / r
	return lots > 0 and lots == _sum(want) and has_goods(s.h[p], give)


func can_play(s: Dictionary, p: int, card: int) -> bool:
	if int(s.w) != -2 or int(s.t) != p or int(s.dv) == 1 or not s.of.is_empty() or card == STAR:
		return false
	if s.dc[p].size() != 5 or int(s.dc[p][card]) < 1:
		return false
	if card == PATHS and (int(s.ph) != MAIN or paths(s, p) >= MAX_PATHS or path_spots(s, p).is_empty()):
		return false
	return int(s.ph) == MAIN or (int(s.ph) == ROLL and card == CATCHER)


# --- playing --------------------------------------------------------------------------------

func _int_in(a: Dictionary, key: String, n: int) -> int:
	var v: Variant = a.get(key)
	return v if typeof(v) == TYPE_INT and v >= 0 and v < n else -1


## Five whole numbers of 0 or more, or [].
func _five(v: Variant) -> Array:
	if typeof(v) != TYPE_ARRAY or v.size() != 5:
		return []
	for x: Variant in v:
		if typeof(x) != TYPE_INT or x < 0 or x > 95:
			return []
	return v


func _note(s: Dictionary, e: Array) -> void:
	s.log.append(e)
	if s.log.size() > 6:
		s.log.pop_front()


func _pay(s: Dictionary, p: int, cost: Array) -> void:
	for i in 5:
		s.h[p][i] = int(s.h[p][i]) - int(cost[i])
		s.bank[i] = int(s.bank[i]) + int(cost[i])


func _give(s: Dictionary, p: int, good: int, n: int) -> void:
	n = mini(n, int(s.bank[good]))
	s.bank[good] = int(s.bank[good]) - n
	s.h[p][good] = int(s.h[p][good]) + n


func _rand(s: Dictionary, n: int) -> int:
	s.rs = (int(s.rs) * 1103515245 + 12345) & 0x7fffffff
	return (int(s.rs) >> 12) % n


func apply(s: Dictionary, seat: int, a: Variant) -> bool:
	if typeof(a) != TYPE_DICTIONARY or int(s.w) != -2 or seat < 0 or seat >= int(s.n):
		return false
	var k: String = a.k if typeof(a.get("k")) == TYPE_STRING else ""
	if k == "d":
		return _drop(s, seat, a)
	if k == "re":
		return _answer(s, seat, a)
	if k == "no":
		if s.of.is_empty() or int(s.of.by) != seat:
			return false
		s.of = {}
		return true
	if seat != int(s.t) or not s.of.is_empty():
		return false
	var ok := false
	match int(s.ph):
		COTTAGE:
			ok = k == "h" and _setup_cottage(s, seat, _int_in(a, "v", IsleMap.CORNERS))
		PATH:
			ok = k == "r" and _setup_path(s, seat, _int_in(a, "e", IsleMap.SIDES))
		ROLL:
			if k == "roll":
				_roll(s)
				ok = true
			elif k == "play" and _int_in(a, "c", 5) == CATCHER:
				ok = _play(s, seat, a)
		ANTS:
			ok = k == "b" and _move_ants(s, _int_in(a, "x", IsleMap.HEXES))
		STEAL:
			var from := _int_in(a, "p", int(s.n))
			ok = k == "s" and victims(s).has(from)
			if ok:
				_steal(s, seat, from)
		FREE:
			ok = k == "r" and _build_path(s, seat, _int_in(a, "e", IsleMap.SIDES), true)
		MAIN:
			ok = _main(s, seat, k, a)
	if ok:
		_check_win(s)
	return ok


func _main(s: Dictionary, seat: int, k: String, a: Dictionary) -> bool:
	match k:
		"r":
			return _build_path(s, seat, _int_in(a, "e", IsleMap.SIDES), false)
		"h":
			var v := _int_in(a, "v", IsleMap.CORNERS)
			if v < 0 or not has_goods(s.h[seat], COST_COTTAGE) or built(s, seat, 1) >= MAX_COTTAGES or not cottage_spots(s, seat).has(v):
				return false
			_pay(s, seat, COST_COTTAGE)
			s.co[v] = seat
			s.cl[v] = 1
			_note(s, ["cottage", seat])
			_measure(s)
			return true
		"c":
			var v := _int_in(a, "v", IsleMap.CORNERS)
			if v < 0 or not has_goods(s.h[seat], COST_BAKERY) or built(s, seat, 2) >= MAX_BAKERIES or not bakery_spots(s, seat).has(v):
				return false
			_pay(s, seat, COST_BAKERY)
			s.cl[v] = 2
			_note(s, ["bakery", seat])
			return true
		"buy":
			if s.deck.is_empty() or not has_goods(s.h[seat], COST_CARD):
				return false
			_pay(s, seat, COST_CARD)
			var c := int(s.deck.pop_back())
			s.dn[c] = int(s.dn[c]) + 1
			_note(s, ["buy", seat])
			return true
		"play":
			return _play(s, seat, a)
		"bt":
			var g := _five(a.get("g"))
			var w := _five(a.get("w"))
			if g.is_empty() or w.is_empty() or not bank_ok(s, seat, g, w):
				return false
			_pay(s, seat, g)
			for i in 5:
				_give(s, seat, i, int(w[i]))
			_note(s, ["bank", seat, g.duplicate(), w.duplicate()])
			return true
		"of":
			return _offer(s, seat, _five(a.get("g")), _five(a.get("w")))
		"e":
			_end_turn(s)
			return true
	return false


func _setup_cottage(s: Dictionary, seat: int, v: int) -> bool:
	if v < 0 or not roomy(s, v):
		return false
	s.co[v] = seat
	s.cl[v] = 1
	s.sv = v
	if int(s.od) >= int(s.n): # the second one brings its goods along
		for h: int in IsleMap.corner_hexes[v]:
			if int(s.hx[h]) != NONE:
				_give(s, seat, int(s.hx[h]), 1)
	s.ph = PATH
	return true


func _setup_path(s: Dictionary, seat: int, e: int) -> bool:
	if e < 0 or not path_spots(s, seat).has(e):
		return false
	s.so[e] = seat
	s.od = int(s.od) + 1
	s.sv = -1
	var n := int(s.n)
	if int(s.od) >= n * 2:
		s.ph = ROLL
		s.t = s.st
		_measure(s)
		return true
	# round the table once, then back again
	var step := int(s.od) if int(s.od) < n else n * 2 - 1 - int(s.od)
	s.t = (int(s.st) + step) % n
	s.ph = COTTAGE
	return true


func _roll(s: Dictionary) -> void:
	var d1 := 0
	var d2 := 0
	if int(s.fair) == 1:
		if s.fd.is_empty(): # all 36 throws once each, then shuffled again
			s.fd = range(36)
		var at := _rand(s, s.fd.size())
		var v := int(s.fd[at])
		s.fd.remove_at(at)
		d1 = v / 6 + 1
		d2 = v % 6 + 1
	else:
		d1 = _rand(s, 6) + 1
		d2 = _rand(s, 6) + 1
	s.di = [d1, d2]
	s.gn = []
	_note(s, ["roll", int(s.t), d1 + d2])
	if d1 + d2 == 7:
		s.bk = MAIN
		s.ph = ANTS
		for p in int(s.n):
			var have := _sum(s.h[p])
			s.owe[p] = have / 2 if have > 7 else 0
			if have > 7:
				s.ph = DROP
		return
	s.ph = MAIN
	var due: Array = []
	for p in int(s.n):
		due.append(_filled(5, 0))
	for h in IsleMap.HEXES:
		if int(s.nu[h]) != d1 + d2 or h == int(s.ant):
			continue
		for c: int in IsleMap.hex_corners[h]:
			if int(s.co[c]) >= 0:
				due[int(s.co[c])][int(s.hx[h])] += int(s.cl[c])
	for g in 5:
		var want := 0
		var who := 0
		for p in int(s.n):
			want += due[p][g]
			who += 1 if due[p][g] > 0 else 0
		for p in int(s.n):
			# a bank that can't pay everyone pays no one, unless only one is asking
			due[p][g] = 0 if want > int(s.bank[g]) and who > 1 else mini(due[p][g], int(s.bank[g]))
	for p in int(s.n):
		for g in 5:
			_give(s, p, g, due[p][g])
	s.gn = due


func _drop(s: Dictionary, seat: int, a: Dictionary) -> bool:
	var c := _five(a.get("c"))
	if int(s.ph) != DROP or c.is_empty() or int(s.owe[seat]) == 0 or _sum(c) != int(s.owe[seat]) or not has_goods(s.h[seat], c):
		return false
	_pay(s, seat, c)
	s.owe[seat] = 0
	_note(s, ["drop", seat, _sum(c)])
	if _sum(s.owe) == 0:
		s.ph = ANTS
	return true


func _move_ants(s: Dictionary, x: int) -> bool:
	if x < 0 or not ant_spots(s).has(x):
		return false
	s.ant = x
	var v := victims(s)
	if v.size() > 1:
		s.ph = STEAL
	elif v.size() == 1:
		_steal(s, int(s.t), v[0])
	else:
		_note(s, ["ants", int(s.t)])
		s.ph = s.bk
	return true


func _steal(s: Dictionary, seat: int, from: int) -> void:
	var at := _rand(s, _sum(s.h[from]))
	for g in 5:
		at -= int(s.h[from][g])
		if at < 0:
			s.h[from][g] = int(s.h[from][g]) - 1
			s.h[seat][g] = int(s.h[seat][g]) + 1
			_note(s, ["steal", seat, from, g])
			break
	s.ph = s.bk


func _build_path(s: Dictionary, seat: int, e: int, free: bool) -> bool:
	if e < 0 or paths(s, seat) >= MAX_PATHS or not path_spots(s, seat).has(e):
		return false
	if not free:
		if not has_goods(s.h[seat], COST_PATH):
			return false
		_pay(s, seat, COST_PATH)
	s.so[e] = seat
	_note(s, ["path", seat])
	_measure(s)
	if free:
		s.fr = int(s.fr) - 1
		if int(s.fr) <= 0 or paths(s, seat) >= MAX_PATHS or path_spots(s, seat).is_empty():
			s.fr = 0
			s.ph = MAIN
	return true


func _play(s: Dictionary, seat: int, a: Dictionary) -> bool:
	var c := _int_in(a, "c", 5)
	if c < 0 or not can_play(s, seat, c):
		return false
	var x := _int_in(a, "x", 5)
	var y := _int_in(a, "y", 5)
	if (c == PICK and (x < 0 or y < 0)) or (c == GRAB and x < 0):
		return false
	s.dc[seat][c] = int(s.dc[seat][c]) - 1
	s.dv = 1
	_note(s, ["play", seat, c, x])
	match c:
		CATCHER:
			s.kn[seat] = int(s.kn[seat]) + 1
			if int(s.kn[seat]) >= 3 and (int(s.la) < 0 or int(s.kn[seat]) > int(s.kn[int(s.la)])):
				s.la = seat
			s.bk = s.ph
			s.ph = ANTS
		PATHS:
			s.fr = mini(2, MAX_PATHS - paths(s, seat))
			s.ph = FREE
		PICK:
			_give(s, seat, x, 1)
			_give(s, seat, y, 1)
		GRAB:
			for p in int(s.n):
				if p != seat:
					s.h[seat][x] = int(s.h[seat][x]) + int(s.h[p][x])
					s.h[p][x] = 0
	return true


## Puts a swap to the table. Anyone who can't pay has said no already; the first yes gets it.
func _offer(s: Dictionary, seat: int, g: Array, w: Array) -> bool:
	if g.is_empty() or w.is_empty() or s.tr == "bank" or _sum(g) == 0 or _sum(w) == 0 or not has_goods(s.h[seat], g):
		return false
	for i in 5:
		if int(g[i]) > 0 and int(w[i]) > 0:
			return false
	var ans: Array = []
	for p in int(s.n):
		ans.append(0 if p != seat and has_goods(s.h[p], w) else 2)
	s.on = int(s.on) + 1
	if ans.has(0):
		s.oi = int(s.oi) + 1
		s.of = {"by": seat, "g": g.duplicate(), "w": w.duplicate(), "a": ans, "id": int(s.oi)}
	else:
		_note(s, ["nodeal", seat])
	return true


func _answer(s: Dictionary, seat: int, a: Dictionary) -> bool:
	if s.of.is_empty() or typeof(a.get("id")) != TYPE_INT or a.id != int(s.of.id) or typeof(a.get("y")) != TYPE_BOOL or int(s.of.a[seat]) != 0:
		return false
	var by := int(s.of.by)
	if a.y:
		for i in 5:
			s.h[by][i] = int(s.h[by][i]) - int(s.of.g[i]) + int(s.of.w[i])
			s.h[seat][i] = int(s.h[seat][i]) + int(s.of.g[i]) - int(s.of.w[i])
		_note(s, ["deal", by, seat, s.of.g, s.of.w])
		s.of = {}
		return true
	s.of.a[seat] = 2
	if not s.of.a.has(0):
		_note(s, ["nodeal", by])
		s.of = {}
	return true


func _end_turn(s: Dictionary) -> void:
	var p := int(s.t)
	for i in 5:
		s.dc[p][i] = int(s.dc[p][i]) + int(s.dn[i])
		s.dn[i] = 0
	s.dv = 0
	s.on = 0
	s.gn = []
	s.t = (p + 1) % int(s.n)
	s.rd = int(s.rd) + 1
	s.ph = ROLL
	if int(s.rd) >= MAX_ROUNDS * int(s.n):
		var order := standing(s)
		s.w = -1 if points(s, order[0], true) == points(s, order[1], true) else order[0]


func _check_win(s: Dictionary) -> void:
	if int(s.w) == -2 and int(s.ph) != COTTAGE and int(s.ph) != PATH and points(s, int(s.t), true) >= int(s.goal):
		s.w = int(s.t)


# --- longest path ------------------------------------------------------------------------------

func _measure(s: Dictionary) -> void:
	var best := 0
	for p in int(s.n):
		s.rl[p] = longest(s, p)
		best = maxi(best, int(s.rl[p]))
	if best < 5:
		s.lp = -1
		return
	if int(s.lp) >= 0 and int(s.rl[int(s.lp)]) == best:
		return # a tie leaves it where it is
	s.lp = s.rl.find(best) if s.rl.count(best) == 1 else -1


func longest(s: Dictionary, p: int) -> int:
	var best := 0
	var used := {}
	var starts := {}
	for e in IsleMap.SIDES:
		if int(s.so[e]) == p:
			for c: int in IsleMap.side_ends[e]:
				starts[c] = true
	for c: int in starts:
		best = maxi(best, _walk(s, p, c, used))
	return best


func _walk(s: Dictionary, p: int, c: int, used: Dictionary) -> int:
	if not used.is_empty() and int(s.co[c]) >= 0 and int(s.co[c]) != p:
		return 0
	var best := 0
	for e: int in IsleMap.corner_sides[c]:
		if int(s.so[e]) == p and not used.has(e):
			used[e] = true
			best = maxi(best, 1 + _walk(s, p, IsleMap.other_end(e, c), used))
			used.erase(e)
	return best


func bot(s: Dictionary, seat: int, rng: RandomNumberGenerator, level: int) -> Variant:
	return IsleBot.new(self, s, seat, rng, clampi(level, 0, 2)).pick()


func draw_icon(ci: CanvasItem, c: Vector2, s: float) -> void:
	var goods := [WAFFLE, FLOSS, CINNAMON, CARAMEL, CRYSTAL, WAFFLE, FLOSS]
	var r := s * 0.19
	for i in 7:
		var p := c if i == 0 else c + Vector2.from_angle(TAU * i / 6.0) * r * 1.8
		IsleArt.hexagon(ci, p, r * 0.98, Color.WHITE)
		IsleArt.hexagon(ci, p, r * 0.86, IsleArt.LAND[goods[i]])
	IsleArt.house(ci, c, s * 0.15, Pal.CANDY[0], 1)
