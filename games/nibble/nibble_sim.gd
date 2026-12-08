class_name NibbleSim
extends RefCounted
@warning_ignore_start("integer_division")
## Nibble's rules, with no drawing, so the generator, the hint search and the scene all
## play the same game.
##
## A cell can be eaten once it's on the edge or next to an eaten cell. Time runs in steps:
## each step, every seated nibbler (in arrival order) takes one bite of its own colour,
## the exposed cell that has been exposed longest, until its count runs out; then it
## leaves and frees the seat. The scene runs steps on a clock; the generator and the
## hint search `settle()` between sends, which is what a patient player sees.

var w := 0
var h := 0
var col := PackedInt32Array()       # colour per cell, -1 once eaten
var open := {}                      # colour -> {cell: true}, exposed and uneaten, oldest first
var left := 0
var cap := 4
var seats: Array = []               # [{id, c, n}] in arrival order
var next_id := 0


static func make(pw: int, ph: int, idx: PackedInt32Array, p_cap: int) -> NibbleSim:
	var s := NibbleSim.new()
	s.w = pw
	s.h = ph
	s.col = idx.duplicate()
	s.cap = p_cap
	s.left = pw * ph
	for c in pw * ph:
		if not s.open.has(idx[c]):
			s.open[idx[c]] = {}
	for c in pw * ph:
		var x := c % pw
		var y := c / pw
		if x == 0 or y == 0 or x == pw - 1 or y == ph - 1:
			s.open[idx[c]][c] = true
	return s


func clone() -> NibbleSim:
	var s := NibbleSim.new()
	s.w = w
	s.h = h
	s.col = col.duplicate()
	for k: int in open:
		s.open[k] = (open[k] as Dictionary).duplicate()
	s.left = left
	s.cap = cap
	for st: Dictionary in seats:
		s.seats.append(st.duplicate())
	s.next_id = next_id
	return s


func free_seats() -> int:
	return cap - seats.size()


## Seats a nibbler; returns its id, or -1 if every seat is taken.
func send(c: int, n: int) -> int:
	if seats.size() >= cap:
		return -1
	seats.append({"id": next_id, "c": c, "n": n})
	next_id += 1
	return next_id - 1


## One bite for every seated nibbler that can reach its colour. Returns [cell, id] per bite.
func step() -> Array:
	var ev: Array = []
	var done := false
	for st: Dictionary in seats:
		var avail: Dictionary = open.get(st.c, {})
		if avail.is_empty():
			continue
		var cell := -1
		for q: int in avail:
			cell = q
			break
		_eat(cell)
		st.n -= 1
		ev.append([cell, st.id])
		done = done or st.n <= 0
	if done:
		seats = seats.filter(func(st: Dictionary) -> bool: return st.n > 0)
	return ev


## Steps until nobody can bite. Returns [step, cell, id] for every bite.
func settle() -> Array:
	var ev: Array = []
	var k := 0
	while not seats.is_empty():
		var one := step()
		if one.is_empty():
			break
		for e: Array in one:
			ev.append([k, e[0], e[1]])
		k += 1
	return ev


func can_bite() -> bool:
	for st: Dictionary in seats:
		if not (open.get(st.c, {}) as Dictionary).is_empty():
			return true
	return false


## Every seat waiting and nobody able to bite.
func stuck() -> bool:
	return left > 0 and seats.size() >= cap and not can_bite()


func _eat(c: int) -> void:
	var k := col[c]
	(open[k] as Dictionary).erase(c)
	col[c] = -1
	left -= 1
	var x := c % w
	var y := c / w
	if x > 0: _expose(c - 1)
	if x < w - 1: _expose(c + 1)
	if y > 0: _expose(c - w)
	if y < h - 1: _expose(c + w)


func _expose(c: int) -> void:
	if col[c] >= 0:
		open[col[c]][c] = true


## How many cells of colour c one nibbler could eat right now, chaining through its own colour.
func reach(c: int) -> int:
	var seen := {}
	var todo: Array = (open.get(c, {}) as Dictionary).keys()
	for q: int in todo:
		seen[q] = true
	while not todo.is_empty():
		var q: int = todo.pop_back()
		var x := q % w
		var y := q / w
		for nb: int in [q - 1 if x > 0 else -1, q + 1 if x < w - 1 else -1, q - w if y > 0 else -1, q + w if y < h - 1 else -1]:
			if nb >= 0 and col[nb] == c and not seen.has(nb):
				seen[nb] = true
				todo.append(nb)
	return seen.size()


func exposed_colours() -> Array[int]:
	var out: Array[int] = []
	for k: int in open:
		if not (open[k] as Dictionary).is_empty():
			out.append(k)
	out.sort()
	return out
