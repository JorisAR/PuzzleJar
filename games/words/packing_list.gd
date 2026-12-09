extends GameScreen
@warning_ignore_start("integer_division")
## Fit every word on the list into the grid. Tap a word, then a spot for it.

const CELL := Color("ffffff")
const INK := Color("3b2f22")
const GIVEN_INK := Color("a08a6a")

var b := {}
var placed := {}                  # slot -> word
var order: Array[int] = []        # slots in the order they were filled (locked ones first)
var sel := -1                     # index into b.words
var canvas: WordArt.Canvas
var _grid := Rect2()
var _u := 60.0
var _chips: Array[Rect2] = []
var _history: Array = []
var _pop := {}                    # slot -> scale
var _time := 0.0


func _setup() -> void:
	rule = "Fit every word in. Tap a word, then its spot."
	canvas = WordArt.canvas(self)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("words", "Words", ["Auto", "Few", "Some", "Lots"], [null, 6, 9, 13]),
		Rules.row("start", "Starting word", ["Auto", "Yes", "No"], [null, true, false]),
	]


func _describe(d: int) -> String:
	var p := PackGen.params(d, rules())
	return "about %d words%s" % [p.words, ", one placed" if p.start else ""]


func _start() -> void:
	b = PackGen.make(diff, rng(), rules())
	placed.clear()
	order.clear()
	for i: int in b.locked:
		placed[i] = b.slots[i].word
		order.append(i)
	sel = -1
	_history.clear()
	_pop.clear()
	_layout_play()


func _state() -> Variant:
	var out: Array = []
	for i in order:
		out.append([i, placed[i]])
	return out


func _resume(s: Variant) -> void:
	for pair: Array in s:
		var i: int = pair[0]
		if not placed.has(i):
			placed[i] = pair[1]
			order.append(i)


func _undo_stack() -> Variant:
	return _history


func _layout_play() -> void:
	canvas.position = Vector2.ZERO
	canvas.size = play.size
	if b.is_empty():
		return
	var widths: Array = []
	for w: String in b.words:
		widths.append(w.length() * 27.0 + 22.0)
	var f := WordArt.flow(widths, play.size.x, 50.0, 10.0)
	var tray_h: float = f.height
	_u = minf(minf(play.size.x / b.w, (play.size.y - tray_h - 30.0) / b.h), 78.0)
	var gs := Vector2(b.w, b.h) * _u
	var top := maxf(0.0, (play.size.y - tray_h - 30.0 - gs.y) * 0.4)
	_grid = Rect2((play.size.x - gs.x) * 0.5, top, gs.x, gs.y)
	_chips.clear()
	var ty := play.size.y - tray_h
	for r: Rect2 in f.rects:
		_chips.append(Rect2(r.position + Vector2(0, ty), r.size))


func _cell_rect(c: int) -> Rect2:
	return Rect2(_grid.position + Vector2(c % b.w, c / b.w) * _u, Vector2(_u, _u)).grow(-_u * 0.05)


func _cell_at(p: Vector2) -> int:
	var q := (p - _grid.position) / _u
	if q.x < 0 or q.y < 0 or q.x >= b.w or q.y >= b.h:
		return -1
	return int(q.y) * b.w + int(q.x)


func _letter(c: int) -> String:
	for i: int in placed:
		var k: int = b.slots[i].cells.find(c)
		if k >= 0:
			return placed[i][k]
	return b.givens.get(c, "")


func _is_placed(w: String) -> bool:
	return placed.values().has(w)


func _fits(i: int, w: String) -> bool:
	var cells: Array = b.slots[i].cells
	if placed.has(i) or cells.size() != w.length():
		return false
	for k in cells.size():
		var ch := _letter(cells[k])
		if ch != "" and ch != w[k]:
			return false
	return true


func _board_input(e: InputEvent) -> void:
	if over or paused or b.is_empty():
		return
	if not (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed):
		return
	for k in _chips.size():
		if _chips[k].grow(4).has_point(e.position) and not _is_placed(b.words[k]):
			sel = -1 if sel == k else k
			Sfx.play("tap", 1.2 if sel >= 0 else 0.9, -6.0)
			Save.buzz(4)
			return
	var c := _cell_at(e.position)
	var slots_here: Array[int] = []
	if c >= 0:
		for i in b.slots.size():
			if b.slots[i].cells.has(c):
				slots_here.append(i)
	if slots_here.is_empty():
		sel = -1
		return
	if sel >= 0:
		var w: String = b.words[sel]
		var fits: Array[int] = []
		for i in slots_here:
			if _fits(i, w):
				fits.append(i)
		if fits.is_empty():
			var right_len := false
			for i in slots_here:
				right_len = right_len or (not placed.has(i) and b.slots[i].cells.size() == w.length())
			toast("A letter there doesn't match" if right_len else "That spot isn't %d letters" % w.length())
			Sfx.play("bad", 1.3, -8.0)
			Fx.shake(canvas, 0.8)
			return
		_history.append([placed.duplicate(), order.duplicate()])
		var i: int = fits[0]
		placed[i] = w
		order.append(i)
		_pop[i] = 1.25
		sel = -1
		Sfx.note(mini(order.size(), 10), -4.0)
		Save.buzz(12)
		if placed.size() == b.slots.size():
			win(1.0)
		return
	# take the newest word here back out
	for k in range(order.size() - 1, -1, -1):
		var i := order[k]
		if slots_here.has(i):
			if b.locked.has(i):
				break
			_history.append([placed.duplicate(), order.duplicate()])
			var w: String = placed[i]
			placed.erase(i)
			order.remove_at(k)
			sel = b.words.find(w)
			Sfx.play("plop", 1.0, -6.0)
			return
	Fx.shake(canvas, 0.6)


func _on_undo() -> void:
	if _history.is_empty():
		Fx.shake(_tool_btns[0], 2.0)
		return
	var h: Array = _history.pop_back()
	placed = h[0]
	order.assign(h[1])
	sel = -1


func _on_restart() -> void:
	_history.append([placed.duplicate(), order.duplicate()])
	for k in range(order.size() - 1, -1, -1):
		if not b.locked.has(order[k]):
			placed.erase(order[k])
			order.remove_at(k)
	sel = -1
	Sfx.play("whoosh")


## Put one word where our answer has it, moving anything in its way.
func _on_hint() -> void:
	for i in b.slots.size():
		var w: String = b.slots[i].word
		if placed.get(i, "") == w:
			continue
		count_hint()
		_history.append([placed.duplicate(), order.duplicate()])
		for j in placed.keys():
			if j == i or placed[j] == w:
				placed.erase(j)
				order.erase(j)
		# clear crossing words that disagree
		for j in placed.keys():
			for k in b.slots[j].cells.size():
				var c: int = b.slots[j].cells[k]
				var at: int = b.slots[i].cells.find(c)
				if at >= 0 and w[at] != placed[j][k] and not b.locked.has(j):
					placed.erase(j)
					order.erase(j)
					break
		placed[i] = w
		order.append(i)
		_pop[i] = 1.3
		sel = -1
		Sfx.play("clink")
		if placed.size() == b.slots.size():
			win(1.0)
		return


func _process(dt: float) -> void:
	super(dt)
	if b.is_empty():
		return
	_time += dt
	for i: int in _pop.keys():
		_pop[i] = lerpf(_pop[i], 1.0, Fx.damp(10.0, dt))
	if Fx.lively():
		canvas.queue_redraw()


func _draw_board(ci: Control) -> void:
	if b.is_empty():
		return
	var cells := {}
	for s: Dictionary in b.slots:
		for c: int in s.cells:
			cells[c] = true
	var glow := {}
	if sel >= 0:
		for i in b.slots.size():
			if _fits(i, b.words[sel]):
				for c: int in b.slots[i].cells:
					glow[c] = true
	var scale_of := {}
	for i: int in _pop:
		for c: int in b.slots[i].cells:
			scale_of[c] = maxf(scale_of.get(c, 1.0), _pop[i])
	var pulse := 0.5 + 0.5 * sin(_time * 5.0)
	for c: int in cells:
		var r := _cell_rect(c)
		Ui.rrect(ci, Rect2(r.position + Vector2(0, 4), r.size), accent.darkened(0.3), _u * 0.16)
	for c: int in cells:
		var r := _cell_rect(c)
		var s: float = scale_of.get(c, 1.0)
		r = Rect2(r.get_center() - r.size * 0.5 * s, r.size * s)
		var face := CELL
		if glow.has(c):
			face = CELL.lerp(Color("ffd27a"), 0.45 + 0.45 * pulse)
		Ui.rrect(ci, r, face, _u * 0.16)
		var ch := _letter(c)
		if ch != "":
			var is_given: bool = b.givens.has(c) and not _covered(c)
			Ui.text_centered(ci, Ui.BOLD, ch.to_upper(), r.get_center(), int(_u * 0.55 * s), GIVEN_INK if is_given else INK)
	# tray
	for k in b.words.size():
		var w: String = b.words[k]
		var r := _chips[k]
		if _is_placed(w):
			Ui.rrect(ci, r, Color(ink, 0.06), 14)
			continue
		var lift := 6.0 if k == sel else 0.0
		Ui.rrect(ci, Rect2(r.position + Vector2(0, 5), r.size), accent.darkened(0.3) if k == sel else Color("d9cfbf"), 14)
		Ui.rrect(ci, Rect2(r.position - Vector2(0, lift), r.size), accent if k == sel else Color.WHITE, 14)
		Ui.text_centered(ci, Ui.BOLD, w.to_upper(), r.get_center() - Vector2(0, lift), 24, Color.WHITE if k == sel else INK)


func _covered(c: int) -> bool:
	for i: int in placed:
		if b.slots[i].cells.has(c):
			return true
	return false
