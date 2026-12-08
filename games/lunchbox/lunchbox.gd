extends GameScreen
@warning_ignore_start("integer_division")
## Pack every snack into the lunchbox so no space is left. Drag to move, tap to turn.

const KIND_COL: Array[Color] = [Color("f2d29b"), Color("ffd23f"), Color("5cc36b"), Color("ff8c2e"),
	Color("a66bff"), Color("ff5d6c"), Color("c98a4b"), Color("fbfaf5")]

var w := 4
var h := 3
var holes: Array[int] = []
var data: Array = []                # from LunchGen
var pieces: Array[Piece] = []
var box: Box
var u := 60.0                      # box cell size
var tu := 36.0                     # tray cell size
var grid := Vector2.ZERO           # box grid origin in play
var slots: Array[Vector2] = []     # tray slot centres
var _undo: Array = []
var _drag: Piece
var _grab := Vector2.ZERO          # grab point in cell units
var _down := Vector2.ZERO
var _moved := false
var _from := []                    # [rot, at] when the drag started


class Piece:
	extends Control
	var g: Variant
	var idx := 0
	var cells: Array[Vector2i] = []
	var kind := 0
	var rot := 0
	var at := Vector2i(-1, -1)
	var locked := false
	var u := 40.0:
		set(v):
			u = v
			size = Vector2(LunchGen.extent(cells)) * u if not cells.is_empty() else Vector2.ZERO
			queue_redraw()

	func _has_point(p: Vector2) -> bool:
		return cells.has(Vector2i(floori(p.x / u), floori(p.y / u)))

	func _gui_input(e: InputEvent) -> void:
		g._piece_input(self, e)

	func _draw() -> void:
		var col: Color = KIND_COL[kind]
		var gap := u * 0.06
		for pass_i in 2:
			for c in cells:
				var l := not cells.has(c + Vector2i.LEFT)
				var t := not cells.has(c + Vector2i.UP)
				var r := not cells.has(c + Vector2i.RIGHT)
				var b := not cells.has(c + Vector2i.DOWN)
				var rect := Rect2(Vector2(c) * u, Vector2(u, u)).grow_individual(
					-gap if l else 0.5, -gap if t else 0.5, -gap if r else 0.5, -gap if b else 0.5)
				var s := StyleBoxFlat.new()
				var rad := int(u * 0.22)
				s.corner_radius_top_left = rad if l and t else 0
				s.corner_radius_top_right = rad if r and t else 0
				s.corner_radius_bottom_left = rad if l and b else 0
				s.corner_radius_bottom_right = rad if r and b else 0
				if pass_i == 0:
					s.bg_color = col.darkened(0.25)
					draw_style_box(s, Rect2(rect.position + Vector2(0, u * 0.06), rect.size))
				else:
					s.bg_color = col
					draw_style_box(s, rect)
		for c in cells:
			_motif(Vector2(c) * u + Vector2(u, u) * 0.5)
		if locked:
			var c0 := Vector2(cells[0]) * u + Vector2(u, u) * 0.5
			Art.circle(self, c0 - Vector2(0, u * 0.28), u * 0.08, Pal.BAD)

	func _motif(c: Vector2) -> void:
		var r := u * 0.5
		match kind:
			0: # sandwich: crust dots
				Ui.rrect(self, Rect2(c - Vector2(r, r) * 0.55, Vector2(r, r) * 1.1), Color("fff1d2"), r * 0.25)
			1: # cheese holes
				Art.circle(self, c + Vector2(-r * 0.25, -r * 0.2), r * 0.17, Color("e6b422"))
				Art.circle(self, c + Vector2(r * 0.3, r * 0.25), r * 0.12, Color("e6b422"))
			2: # cucumber slice
				Art.circle(self, c, r * 0.48, Color("c9f2b0"))
				Art.circle(self, c, r * 0.12, Color("8fd67a"))
			3: # carrot stick lines
				for i in 3:
					var y := c.y + (i - 1) * r * 0.36
					draw_line(Vector2(c.x - r * 0.3, y), Vector2(c.x + r * 0.3, y), Color("e06a10"), r * 0.1, true)
			4: # grapes
				for q: Vector2 in [Vector2(-0.25, -0.2), Vector2(0.25, -0.2), Vector2(0, 0.25)]:
					Art.circle(self, c + q * r, r * 0.26, Color("8a4fe8"))
					Art.circle(self, c + q * r - Vector2(r, r) * 0.08, r * 0.07, Color(1, 1, 1, 0.6))
			5: # strawberry seeds
				for q: Vector2 in [Vector2(-0.3, -0.25), Vector2(0.3, -0.1), Vector2(-0.05, 0.3), Vector2(0.05, -0.4)]:
					Art.ellipse(self, c + q * r, r * 0.06, r * 0.1, Color("ffe27a"))
			6: # cookie chips
				for q: Vector2 in [Vector2(-0.3, -0.2), Vector2(0.25, -0.3), Vector2(0.1, 0.3), Vector2(-0.25, 0.3)]:
					Art.circle(self, c + q * r, r * 0.1, Color("6b3b22"))
			7: # rice ball with nori
				Ui.rrect(self, Rect2(c + Vector2(-r * 0.3, r * 0.05), Vector2(r * 0.6, r * 0.45)), Color("2d3a3a"), r * 0.08)


class Box:
	extends Control
	var g: Variant
	var ghost: Array[Vector2i] = []
	var ghost_ok := false

	func _draw() -> void:
		var u: float = g.u
		var gr: Vector2 = g.grid - position
		var inner := Rect2(gr, Vector2(g.w, g.h) * u)
		var acc: Color = g.accent
		Ui.rrect(self, Rect2(Vector2(0, 10), size), acc.darkened(0.3), 34)
		Ui.rrect(self, Rect2(Vector2.ZERO, size), acc, 34)
		Ui.rrect(self, inner.grow(6), acc.darkened(0.18), 22)
		Ui.rrect(self, inner.grow(2), Color("f7f3e8"), 18)
		for i in g.w * g.h:
			var r := Rect2(gr + Vector2(i % g.w, i / g.w) * u, Vector2(u, u)).grow(-u * 0.08)
			if g.holes.has(i):
				Art.circle(self, r.get_center() + Vector2(0, u * 0.04), u * 0.36, Color("d9d2bd"))
				Art.circle(self, r.get_center(), u * 0.36, Color("ffffff"))
				Art.circle(self, r.get_center(), u * 0.26, Color("e8434f"))
				Art.circle(self, r.get_center() - Vector2(u, u) * 0.08, u * 0.06, Color(1, 1, 1, 0.6))
			else:
				Ui.rrect(self, r, Color("ece5d2"), u * 0.16)
		for c in ghost:
			var r := Rect2(gr + Vector2(c) * u, Vector2(u, u)).grow(-u * 0.1)
			Ui.rrect(self, r, Color(Pal.INK, 0.14) if ghost_ok else Color(Pal.BAD, 0.0), u * 0.16)


func _setup() -> void:
	rule = "Fill the lunchbox. Drag to move, tap to turn."
	box = Box.new()
	box.g = self
	box.mouse_filter = MOUSE_FILTER_IGNORE
	play.add_child(box)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("dims", "Box", ["Auto", "4×4", "5×5", "6×6", "7×7", "8×8", "10×10"],
			[null, Vector2i(4, 4), Vector2i(5, 5), Vector2i(6, 6), Vector2i(7, 7), Vector2i(8, 8), Vector2i(10, 10)]),
		Rules.row("spares", "Spare snacks", ["Auto", "None", "1", "2", "3", "5"], [null, 0, 1, 2, 3, 5]),
		Rules.row("holes", "Sauce cups", ["Auto", "None", "2", "4", "6"], [null, 0, 2, 4, 6]),
	]


func _describe(d: int) -> String:
	var p := tuned(LunchGen.params(d))
	var dm: Vector2i = p.dims
	var s := "%d × %d box" % [dm.x, dm.y]
	if int(p.spares) > 0:
		s += ", %d spare" % p.spares
	return s


func _start() -> void:
	for pc in pieces:
		pc.queue_free()
	pieces.clear()
	_undo.clear()
	_drag = null
	box.ghost = []
	var o := rules()
	var b := LunchGen.make(diff, rng(), o)
	w = b.w
	h = b.h
	holes = b.holes
	data = b.pieces
	for i in data.size():
		var dd: Dictionary = data[i]
		var pc := Piece.new()
		pc.g = self
		pc.idx = i
		pc.kind = dd.kind
		pc.rot = dd.rot
		pc.cells = LunchGen.turned(dd.base, dd.rot)
		play.add_child(pc)
		pieces.append(pc)
	_layout_play()
	Fx.pop_in(box, 0.0, 0.9, 0.35)
	for i in pieces.size():
		Fx.pop_in(pieces[i], 0.15 + i * 0.04, 0.3)


func _state() -> Variant:
	var out: Array = []
	for pc in pieces:
		out.append([pc.rot, pc.at.x, pc.at.y, pc.locked])
	return out


func _resume(s: Variant) -> void:
	for i in mini(pieces.size(), (s as Array).size()):
		var pc := pieces[i]
		var v: Array = s[i]
		pc.rot = v[0]
		pc.cells = LunchGen.turned(data[i].base, pc.rot)
		pc.at = Vector2i(v[1], v[2])
		pc.locked = v[3]
	_layout_play()


func _undo_stack() -> Variant:
	return _undo


func _layout_play() -> void:
	if pieces.is_empty():
		return
	var pad := 26.0
	u = minf(minf((play.size.x - pad * 2.0) / w, play.size.y * 0.5 / h), 100.0)
	var bs := Vector2(w, h) * u + Vector2(pad, pad) * 2.0
	box.size = bs
	box.position = Vector2((play.size.x - bs.x) * 0.5, 0.0)
	box.pivot_offset = bs * 0.5
	grid = box.position + Vector2(pad, pad)
	# tray: shelf-pack one square slot per piece, shrinking until it all fits
	var top := bs.y + 24.0
	var room := Rect2(0, top, play.size.x, play.size.y - top)
	tu = u * 0.7
	for tries in 30:
		slots = _pack(room, tu)
		if not slots.is_empty():
			break
		tu *= 0.92
	for pc in pieces:
		_place_visual(pc, false)
	box.queue_redraw()


func _pack(room: Rect2, cu: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var x := 0.0
	var y := 0.0
	var row_h := 0.0
	var gap := cu * 0.35
	var rows: Array = [[]]
	for pc in pieces:
		var e := LunchGen.extent(pc.cells)
		var s := maxi(e.x, e.y) * cu + gap
		if x + s > room.size.x and x > 0.0:
			y += row_h
			x = 0.0
			row_h = 0.0
			rows.append([])
		(rows[-1] as Array).append([x, s])
		out.append(Vector2(x + s * 0.5, y + s * 0.5))
		x += s
		row_h = maxf(row_h, s)
	if y + row_h > room.size.y:
		return []
	# centre each row and the whole block
	var k := 0
	var top := room.position.y + (room.size.y - (y + row_h)) * 0.3
	for r: Array in rows:
		var wsum := 0.0
		for q: Array in r:
			wsum += q[1]
		var off := (room.size.x - wsum) * 0.5
		for q: Array in r:
			out[k] += Vector2(room.position.x + off, top)
			k += 1
	return out


func _place_visual(pc: Piece, animate := true) -> void:
	var to_u := u if pc.at.x >= 0 else tu
	var to_pos: Vector2
	if pc.at.x >= 0:
		to_pos = grid + Vector2(pc.at) * u
	else:
		to_pos = slots[pc.idx] - Vector2(LunchGen.extent(pc.cells)) * tu * 0.5
	if not animate:
		pc.u = to_u
		pc.position = to_pos
		return
	var t := Fx._tw(pc, "move")
	t.set_parallel()
	t.tween_property(pc, "position", to_pos, Fx.d(0.22)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(pc, "u", to_u, Fx.d(0.22)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _taken(except: Piece) -> Dictionary:
	var out := {}
	for pc in pieces:
		if pc == except or pc.at.x < 0:
			continue
		for c in pc.cells:
			out[pc.at + c] = pc
	return out


func _fits(cells: Array[Vector2i], at: Vector2i, except: Piece) -> bool:
	var taken := _taken(except)
	for c in cells:
		var q := at + c
		if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or holes.has(q.y * w + q.x) or taken.has(q):
			return false
	return true


func _snap(pc: Piece) -> Vector2i:
	var q := (pc.position - grid) / u
	return Vector2i(roundi(q.x), roundi(q.y))


func _piece_input(pc: Piece, e: InputEvent) -> void:
	if over or paused:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed and _drag == null:
			if pc.locked:
				Fx.shake(pc, 3.0)
				Sfx.play("bad", 1.4, -8.0)
				return
			_drag = pc
			_grab = e.position / pc.u
			_down = _finger()
			_moved = false
			_from = [pc.rot, pc.at]
			play.move_child(pc, -1)
			Sfx.play("tap", 1.1, -6.0)
		elif not e.pressed and _drag == pc:
			_drag = null
			box.ghost = []
			box.queue_redraw()
			if _moved:
				_drop(pc)
			else:
				_turn(pc, e.position)
	elif e is InputEventMouseMotion and _drag == pc:
		var f := _finger()
		if not _moved and f.distance_to(_down) > 14.0:
			_moved = true
			Fx._tw(pc, "move").kill()
			pc.at = Vector2i(-1, -1)
			var t := Fx._tw(pc, "grow")
			t.tween_property(pc, "u", u, Fx.d(0.12))
		if _moved:
			pc.position = f - _grab * pc.u - Vector2(0, u * 0.3)
			var g := _snap(pc)
			box.ghost_ok = _fits(pc.cells, g, pc)
			box.ghost = []
			if box.ghost_ok:
				for c in pc.cells:
					box.ghost.append(g + c)
			box.queue_redraw()


func _finger() -> Vector2:
	return play.get_local_mouse_position()


func _drop(pc: Piece) -> void:
	var g := _snap(pc)
	if _fits(pc.cells, g, pc):
		pc.at = g
		Sfx.play("plop", 1.2)
		Save.buzz(10)
		_place_visual(pc)
		Fx.punch(pc, 0.08)
	else:
		pc.at = Vector2i(-1, -1)
		Sfx.play("whoosh", 1.3, -8.0)
		_place_visual(pc)
	_record(pc)
	_check()


func _turn(pc: Piece, local: Vector2) -> void:
	var tap := Vector2i(floori(local.x / pc.u), floori(local.y / pc.u))
	if not pc.cells.has(tap):
		tap = pc.cells[0]
	var raw: Array[Vector2i] = []
	for c in pc.cells:
		raw.append(Vector2i(-c.y, c.x))
	var mn := Vector2i(1 << 20, 1 << 20)
	for c in raw:
		mn = Vector2i(mini(mn.x, c.x), mini(mn.y, c.y))
	var tap_new := Vector2i(-tap.y, tap.x) - mn
	var turned := LunchGen.normal(raw)
	var was_at := pc.at
	pc.rot = (pc.rot + 1) % 4
	pc.cells = turned
	pc.u = pc.u # resize to the new extent
	if was_at.x >= 0:
		var nat := was_at + tap - tap_new
		if _fits(turned, nat, pc):
			pc.at = nat
		else:
			pc.at = Vector2i(-1, -1)
	_place_visual(pc, false)
	if pc.at.x >= 0 or was_at.x < 0:
		# spin round the square under the finger
		pc.pivot_offset = (Vector2(tap_new) + Vector2(0.5, 0.5)) * pc.u
		pc.rotation = -PI * 0.5
		var t := Fx._tw(pc, "rot")
		t.tween_property(pc, "rotation", 0.0, Fx.d(0.2)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_place_visual(pc)
	Sfx.play("tap", 0.9)
	Save.buzz(8)
	_record(pc)
	_check()


func _record(pc: Piece) -> void:
	if _from.is_empty() or (_from[0] == pc.rot and _from[1] == pc.at):
		return
	_undo.append([pc.idx, _from[0], _from[1]])
	_from = []


func _check() -> void:
	var need := w * h - holes.size()
	var have := 0
	for pc in pieces:
		if pc.at.x >= 0:
			have += pc.cells.size()
	if have == need:
		_celebrate()


func _celebrate() -> void:
	var i := 0
	for pc in pieces:
		if pc.at.x >= 0:
			Fx.hop(pc, 16.0, 0.05 + i * 0.05)
			get_tree().create_timer(Fx.d(0.05 + i * 0.05)).timeout.connect(Sfx.note.bind(i, -5.0))
			i += 1
	Fx.punch(box, 0.05, 0.5)
	win(0.9 + i * 0.05)


func _put_piece(pc: Piece, rot: int, at: Vector2i) -> void:
	pc.rot = rot
	pc.cells = LunchGen.turned(data[pc.idx].base, rot)
	pc.at = at
	pc.u = pc.u
	pc.rotation = 0.0
	_place_visual(pc)


func _on_undo() -> void:
	while not _undo.is_empty():
		var m: Array = _undo.pop_back()
		var pc := pieces[m[0]]
		if pc.locked:
			continue
		if m[2].x >= 0 and not _fits(LunchGen.turned(data[pc.idx].base, m[1]), m[2], pc):
			continue
		_put_piece(pc, m[1], m[2])
		Sfx.play("tap", 0.8)
		return
	Fx.shake(_tool_btns[0], 2.0)


func _on_restart() -> void:
	_undo.clear()
	for pc in pieces:
		if not pc.locked:
			_put_piece(pc, data[pc.idx].rot, Vector2i(-1, -1))


func _on_hint() -> void:
	for pc in pieces:
		var dd: Dictionary = data[pc.idx]
		if dd.spare or pc.locked:
			continue
		if pc.at.x >= 0 and _cells_at(pc.cells, pc.at) == _cells_at(LunchGen.normal(dd.base), dd.sol_at):
			continue
		count_hint()
		var want := _cells_at(LunchGen.normal(dd.base), dd.sol_at)
		for other in pieces:
			if other == pc or other.at.x < 0:
				continue
			for c in other.cells:
				if want.has(other.at + c):
					_put_piece(other, other.rot, Vector2i(-1, -1))
					break
		_put_piece(pc, 0, dd.sol_at)
		pc.locked = true
		pc.queue_redraw()
		play.move_child(pc, -1)
		Sfx.play("pop", 1.2)
		Fx.punch(pc, 0.15)
		_check()
		return


func _cells_at(cells: Array[Vector2i], at: Vector2i) -> Dictionary:
	var out := {}
	for c in cells:
		out[c + at] = true
	return out
