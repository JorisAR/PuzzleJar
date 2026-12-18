class_name Reversi
extends MpGame
## Reversi (Othello) with candy discs. State: b = 64 cells (0 empty, 1+seat), t = seat to move, w = winner
## (-2 going, -1 draw), ps = seat that just had to pass (or -1), last = the cell just played, n = moves made.
## A player with no move is skipped by the rules themselves, so the action is always just a cell number.

const DIRS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1)]
## Corners are gold, the squares beside them are traps.
const WEIGHT: Array[int] = [
	100, -20, 10, 5, 5, 10, -20, 100,
	-20, -50, -2, -2, -2, -2, -50, -20,
	10, -2, 1, 1, 1, 1, -2, 10,
	5, -2, 1, 0, 0, 1, -2, 5,
	5, -2, 1, 0, 0, 1, -2, 5,
	10, -2, 1, 1, 1, 1, -2, 10,
	-20, -50, -2, -2, -2, -2, -50, -20,
	100, -20, 10, 5, 5, 10, -20, 100,
]


func _init() -> void:
	id = "reversi"
	title = "Reversi"
	blurb = "Trap their discs between yours and flip them."
	accent = Color("22b8c9")
	bot_delay = Vector2(0.5, 0.9)


func new_state(_players: int, _rng_seed: int, first: int) -> Dictionary:
	var b: Array = []
	b.resize(64)
	b.fill(0)
	b[27] = 2 if first == 0 else 1 # d4/e5 belong to the second player, e4/d5 to the first
	b[36] = b[27]
	b[28] = 1 if first == 0 else 2
	b[35] = b[28]
	return {"b": b, "t": first, "w": -2, "ps": -1, "last": -1, "n": 0}


func turn(s: Dictionary) -> int:
	return int(s.t) if int(s.w) == -2 else -1


func winner(s: Dictionary) -> int:
	return int(s.w)


func count(s: Dictionary, seat: int) -> int:
	var n := 0
	for v: int in s.b:
		if v == seat + 1:
			n += 1
	return n


func seat_info(s: Dictionary, seat: int) -> String:
	return "%d discs" % count(s, seat)


## Cells that would be flipped by `p` (1 or 2) playing at `cell`; empty if it is not a legal move.
func flips(b: Array, cell: int, p: int) -> Array:
	var out: Array = []
	if int(b[cell]) != 0:
		return out
	var r := cell / 8
	var c := cell % 8
	for d in DIRS:
		var line: Array = []
		var rr := r + d.x
		var cc := c + d.y
		while rr >= 0 and rr < 8 and cc >= 0 and cc < 8 and int(b[rr * 8 + cc]) == 3 - p:
			line.append(rr * 8 + cc)
			rr += d.x
			cc += d.y
		if not line.is_empty() and rr >= 0 and rr < 8 and cc >= 0 and cc < 8 and int(b[rr * 8 + cc]) == p:
			out.append_array(line)
	return out


func legal(b: Array, p: int) -> Array:
	var out: Array = []
	for i in 64:
		if int(b[i]) == 0 and not flips(b, i, p).is_empty():
			out.append(i)
	return out


func apply(s: Dictionary, seat: int, a: Variant) -> bool:
	if typeof(a) != TYPE_INT or a < 0 or a > 63 or int(s.w) != -2 or int(s.t) != seat or seat < 0 or seat > 1:
		return false
	var f := flips(s.b, a, seat + 1)
	if f.is_empty():
		return false
	s.b[a] = seat + 1
	for i: int in f:
		s.b[i] = seat + 1
	s.n = int(s.n) + 1
	s.last = a
	s.ps = -1
	var other := 1 - seat
	if not legal(s.b, other + 1).is_empty():
		s.t = other
	elif not legal(s.b, seat + 1).is_empty():
		s.ps = other # they pass, you go again
	else:
		var mine := count(s, seat)
		var theirs := count(s, other)
		s.w = seat if mine > theirs else (other if theirs > mine else -1)
	return true


# --- bot -------------------------------------------------------------------------------

func bot(s: Dictionary, seat: int, rng: RandomNumberGenerator, level: int) -> Variant:
	var moves := legal(s.b, seat + 1)
	if moves.is_empty():
		return null
	var p := seat + 1
	if level == 0:
		# easy: mostly random, but never refuses a corner
		for m: int in moves:
			if WEIGHT[m] == 100 and rng.randf() < 0.7:
				return m
		return moves[rng.randi() % moves.size()]
	var depth := 2 if level == 1 else 3
	var best: int = moves[0]
	var best_sc := -1000000
	for m: int in moves:
		var b: Array = s.b.duplicate()
		b[m] = p
		for i: int in flips(s.b, m, p):
			b[i] = p
		var sc := -_search(b, 3 - p, depth - 1, -1000000, 1000000, false) + rng.randi_range(0, 2)
		if sc > best_sc:
			best_sc = sc
			best = m
	return best


## Score for the side to move (`p`).
func _search(b: Array, p: int, depth: int, alpha: int, beta: int, passed: bool) -> int:
	var moves := legal(b, p)
	if moves.is_empty():
		if passed:
			return _final(b, p)
		return -_search(b, 3 - p, depth, -beta, -alpha, true)
	if depth == 0:
		return _eval(b, p, moves.size())
	var best := -1000000
	for m: int in moves:
		var nb: Array = b.duplicate()
		nb[m] = p
		for i: int in flips(b, m, p):
			nb[i] = p
		var sc := -_search(nb, 3 - p, depth - 1, -beta, -alpha, false)
		best = maxi(best, sc)
		alpha = maxi(alpha, sc)
		if alpha >= beta:
			break
	return best


func _final(b: Array, p: int) -> int:
	var d := 0
	for v: int in b:
		d += 1 if v == p else (-1 if v != 0 else 0)
	return d * 1000


func _eval(b: Array, p: int, my_moves: int) -> int:
	var sc := 0
	for i in 64:
		var v := int(b[i])
		if v == p:
			sc += WEIGHT[i]
		elif v != 0:
			sc -= WEIGHT[i]
	sc += (my_moves - legal(b, 3 - p).size()) * 4
	return sc


func make_view() -> MpView:
	return ReversiView.new()


func draw_icon(ci: CanvasItem, c: Vector2, s: float) -> void:
	var r := Rect2(c - Vector2(s * 0.42, s * 0.42), Vector2(s * 0.84, s * 0.84))
	Ui.rrect(ci, r, Color(1, 1, 1, 0.92), s * 0.16)
	for y in 2:
		for x in 2:
			var p := r.position + r.size * Vector2(0.3 + 0.4 * x, 0.3 + 0.4 * y)
			Art.marble(ci, p, s * 0.15, Pal.CANDY[(x + y) % 2])
