class_name JamBoard
extends RefCounted
## Jam Spread's rules, with no drawing.
##
## A hex slice of toast. You (strawberry, side 1) and the bot (blueberry, side 2) take turns
## dropping a blob of jam on an empty square next to your own jam. Every enemy square
## touching the new blob turns into yours. Honey squares count double. A side with nowhere
## to go passes; when neither can go, the bigger total wins.

const YOU := 1
const BOT := 2
const AXIAL: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]

var R := 3
var cells: Array[Vector2i] = []      # axial (q, r); holes are simply missing
var nb: Array[PackedInt32Array] = []
var own := PackedByteArray()          # 0 empty, 1 you, 2 bot
var val := PackedByteArray()          # 1, or 2 for honey
var turn := YOU
var _at := {}                         # Vector2i -> index


static func build(radius: int, holes: Array, honey: Array, starts: Array) -> JamBoard:
	var b := JamBoard.new()
	b.R = radius
	for r in range(-radius, radius + 1):
		for q in range(-radius, radius + 1):
			var p := Vector2i(q, r)
			if absi(q + r) <= radius and not holes.has(p):
				b._at[p] = b.cells.size()
				b.cells.append(p)
	b._link()
	b.own.resize(b.cells.size())
	b.val.resize(b.cells.size())
	b.val.fill(1)
	for p: Vector2i in honey:
		if b._at.has(p):
			b.val[b._at[p]] = 2
	for s: Array in starts: # [axial, side]
		if b._at.has(s[0]):
			b.own[b._at[s[0]]] = s[1]
	return b


func _link() -> void:
	nb.clear()
	for p in cells:
		var n := PackedInt32Array()
		for d in AXIAL:
			if _at.has(p + d):
				n.append(_at[p + d])
		nb.append(n)


func index_of(p: Vector2i) -> int:
	return _at.get(p, -1)


func to_data() -> Dictionary:
	return {"R": R, "cells": cells.duplicate(), "own": own, "val": val, "turn": turn}


static func from_data(v: Dictionary) -> JamBoard:
	var b := JamBoard.new()
	b.R = v.R
	for p: Vector2i in v.cells:
		b._at[p] = b.cells.size()
		b.cells.append(p)
	b._link()
	b.own = v.own
	b.val = v.val
	b.turn = v.turn
	return b


static func other(side: int) -> int:
	return BOT if side == YOU else YOU


func moves(side: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in cells.size():
		if own[i] != 0:
			continue
		for j in nb[i]:
			if own[j] == side:
				out.append(i)
				break
	return out


func can_move(side: int) -> bool:
	for i in cells.size():
		if own[i] == 0:
			for j in nb[i]:
				if own[j] == side:
					return true
	return false


func done() -> bool:
	return not can_move(YOU) and not can_move(BOT)


## Drop `side`'s jam on `i`. Returns the squares that flipped.
func play(i: int, side: int) -> PackedInt32Array:
	own[i] = side
	var flipped := PackedInt32Array()
	var foe := other(side)
	for j in nb[i]:
		if own[j] == foe:
			own[j] = side
			flipped.append(j)
	return flipped


func undo_play(i: int, side: int, flipped: PackedInt32Array) -> void:
	own[i] = 0
	var foe := other(side)
	for j in flipped:
		own[j] = foe


## Who moves after `side`: the other one, unless they're stuck.
func next_turn(side: int) -> int:
	var o := other(side)
	if can_move(o):
		return o
	if can_move(side):
		return side
	return 0


func score(side: int) -> int:
	var s := 0
	for i in cells.size():
		if own[i] == side:
			s += val[i]
	return s


## What a drop on `i` would gain `side`, counting the square itself.
func gain(i: int, side: int) -> int:
	var g := int(val[i])
	var foe := other(side)
	for j in nb[i]:
		if own[j] == foe:
			g += val[j] * 2 # it's a swing: theirs down, yours up
	return g


# --- the bot -----------------------------------------------------------------

## Best square for `side`, `depth` plies deep, with `noise` points of slop per move.
## Async so it can breathe; pass a GameScreen or null.
func best(side: int, depth: int, noise: float, rng: RandomNumberGenerator, host: GameScreen) -> int:
	var ms := moves(side)
	if ms.is_empty():
		return -1
	var clock := Time.get_ticks_msec()
	var top := -INF
	var pick := ms[0]
	var order := _ordered(ms, side)
	for i in order:
		var f := play(i, side)
		var v := -_nega(other(side), side, depth - 1, -INF, INF)
		undo_play(i, side, f)
		if noise > 0.0:
			v += rng.randfn(0.0, noise)
		if v > top:
			top = v
			pick = i
		if host:
			clock = await host.breathe(clock)
	return pick


func _ordered(ms: PackedInt32Array, side: int) -> Array:
	var a: Array = Array(ms)
	a.sort_custom(func(x: int, y: int) -> bool: return gain(x, side) > gain(y, side))
	return a


## Value for `side` (to move); `me` is only for whose score counts at the leaves.
func _nega(side: int, me: int, depth: int, alpha: float, beta: float) -> float:
	var ms := moves(side)
	if ms.is_empty():
		if not can_move(other(side)):
			var d := score(side) - score(other(side))
			return d * 100.0
		return -_nega(other(side), me, depth - 1 if depth > 0 else 0, -beta, -alpha) if depth > 0 else _eval(side)
	if depth <= 0:
		return _eval(side)
	var top := -INF
	for i in _ordered(ms, side):
		var f := play(i, side)
		var v := -_nega(other(side), me, depth - 1, -beta, -alpha)
		undo_play(i, side, f)
		top = maxf(top, v)
		alpha = maxf(alpha, v)
		if alpha >= beta:
			break
	return top


## Score difference, plus a little for room to grow.
func _eval(side: int) -> float:
	var foe := other(side)
	return score(side) - score(foe) + 0.15 * (moves(side).size() - moves(foe).size())


# --- levels ------------------------------------------------------------------

static func params(d: int) -> Dictionary:
	return {
		"radius": Puzzle.pick([3, 3, 3, 3, 3, 4, 4, 4, 4, 4], d),
		"holes": Puzzle.pick([1, 1, 2, 2, 2, 2, 3, 3, 4, 4], d),     # pairs
		"honey": Puzzle.pick([0, 1, 1, 2, 2, 2, 3, 3, 3, 3], d),     # pairs
		"depth": Puzzle.pick([1, 1, 1, 1, 2, 2, 2, 3, 3, 4], d),
		"noise": Puzzle.pick([3.0, 2.2, 1.6, 1.2, 2.2, 1.5, 0.9, 1.0, 0.4, 0.0], d),
		"first": YOU,
	}


## A point-symmetric slice: whatever one side has, the other has the mirror of.
static func layout(p: Dictionary, rng: RandomNumberGenerator) -> JamBoard:
	var r := int(p.radius)
	var starts: Array = [[Vector2i(-r, r), YOU], [Vector2i(0, r), YOU], [Vector2i(r, -r), BOT], [Vector2i(0, -r), BOT]]
	var keep := {Vector2i.ZERO: true}
	for s: Array in starts:
		keep[s[0]] = true
		for d in AXIAL:
			keep[(s[0] as Vector2i) + d] = true
	var pool: Array[Vector2i] = []
	for rr in range(-r, r + 1):
		for q in range(-r, r + 1):
			var c := Vector2i(q, rr)
			# one of each mirror pair, off the middle and away from the starts
			if absi(q + rr) <= r and not keep.has(c) and (rr > 0 or (rr == 0 and q > 0)):
				pool.append(c)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := pool[i]
		pool[i] = pool[j]
		pool[j] = t
	var holes: Array = []
	var honey: Array = []
	for k in int(p.holes):
		if pool.is_empty():
			break
		var c: Vector2i = pool.pop_back()
		holes.append_array([c, -c])
	for k in int(p.honey):
		if pool.is_empty():
			break
		var c: Vector2i = pool.pop_back()
		honey.append_array([c, -c])
	if rng.randf() < 0.5: # the very middle, sometimes
		honey.append(Vector2i.ZERO)
	var b := build(r, holes, honey, starts)
	b.turn = int(p.first)
	return b
