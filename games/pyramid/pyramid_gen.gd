class_name PyramidGen
## Pairs Pyramid: a three-peak card board. A board card can go to the waste pile when nothing
## covers it and its rank is one up or one down from the waste card. Clear the board.
## Deals are kept only if a solver finds a way through, so every board is winnable.
##
## {cards: Array[int] (28 Deck cards), stock: Array[int] Deck cards, wrap: bool, solution: Array[int] (board index, or -1 for "draw")}
## stock[0] is already face up on the waste when the round starts.

const N := 28
const ROW_START: Array[int] = [0, 3, 9, 18, 28]

static var _cover: Array[int] = []      # per card: bitmask of the cards that sit on it
static var _nodes := 0
static var _dead := {}


static func params(d: int, over := {}) -> Dictionary:
	var p := {
		"stock": Puzzle.pick([23, 21, 20, 19, 18, 17, 16, 15, 14, 13], d),
		"wrap": true,
	}
	p.merge(over, true)
	return p


## Where card i sits: x in card widths from the left edge of the board, y in rows.
static func spot(i: int) -> Vector2:
	var row := 0
	while i >= ROW_START[row + 1]:
		row += 1
	var k := i - ROW_START[row]
	match row:
		0: return Vector2(1.5 + 3.0 * k + 0.5, 0)
		1: return Vector2(1.0 + 3.0 * floorf(k / 2.0) + (k % 2) + 0.5, 1)
		2: return Vector2(0.5 + 3.0 * floorf(k / 3.0) + (k % 3) + 0.5, 2)
	return Vector2(k + 0.5, 3)


static func cover_mask(i: int) -> int:
	if _cover.is_empty():
		for a in N:
			var m := 0
			var sa := spot(a)
			for b in N:
				var sb := spot(b)
				if is_equal_approx(sb.y, sa.y + 1.0) and is_equal_approx(absf(sb.x - sa.x), 0.5):
					m |= 1 << b
			_cover.append(m)
	return _cover[i]


static func exposed(i: int, gone: int) -> bool:
	var m := cover_mask(i)
	return (gone >> i) & 1 == 0 and (gone & m) == m


## Moves that can be made now: board indices, plus -1 for drawing from the stock.
static func moves(b: Dictionary, gone: int, pos: int, top: int) -> Array[int]:
	var out: Array[int] = []
	for i in N:
		if exposed(i, gone) and Deck.adjacent(Deck.rank(b.cards[i]), top, b.wrap):
			out.append(i)
	if pos < b.stock.size():
		out.append(-1)
	return out


## A winning list of moves from this position, [] if already won, or null if there isn't one
## (or the search gave up after `cap` positions, which keeps generation deterministic).
static func solve(b: Dictionary, gone: int, pos: int, top: int, cap := 3000) -> Variant:
	_nodes = 0
	_dead = {}
	var path: Array[int] = []
	var r := _dfs(b, gone, pos, top, path, cap)
	_dead = {}
	return path if r else null


static func _dfs(b: Dictionary, gone: int, pos: int, top: int, path: Array[int], cap: int) -> bool:
	if gone == (1 << N) - 1:
		return true
	var key := gone | (pos << 28) | (top << 36)
	if _dead.has(key):
		return false
	_nodes += 1
	if _nodes > cap:
		return false
	for i in N:
		if exposed(i, gone) and Deck.adjacent(Deck.rank(b.cards[i]), top, b.wrap):
			path.append(i)
			if _dfs(b, gone | (1 << i), pos, Deck.rank(b.cards[i]), path, cap):
				return true
			path.pop_back()
	if pos < b.stock.size():
		path.append(-1)
		if _dfs(b, gone, pos + 1, Deck.rank(b.stock[pos]), path, cap):
			return true
		path.pop_back()
	_dead[key] = true
	return false


## Async: pass a GameScreen so the search can give frames back between deals (or null).
static func make(d: int, rng: RandomNumberGenerator, over := {}, host: GameScreen = null) -> Dictionary:
	var p := params(d, over)
	var clock := Time.get_ticks_msec()
	var s: int = p.stock
	while true:
		for attempt in 400:
			var deck := Deck.shuffled(rng)
			var b := {"cards": deck.slice(0, N), "stock": deck.slice(N, N + s + 1), "wrap": p.wrap}
			var sol: Variant = solve(b, 0, 1, Deck.rank(b.stock[0]))
			if host:
				clock = await host.breathe(clock, 6)
			if sol != null:
				b["solution"] = sol
				return b
		s = mini(s + 2, 23) # a very tight deal that never works out: give it a little more stock
	return {}
