extends GameScreen
@warning_ignore_start("integer_division")
## Find the hidden words by drawing straight lines. Letters no word needs any more fade away;
## with falling letters on, what's above drops into the gap.

const TILE := Color("fff6e0")
const TILE_INK := Color("5a3d1e")
const USED := Color("ffe0a8")
const PICK := Color("ffb347")

var b := {}
var n := 5
var found: Array[int] = []          # word indices, in the order found
var hinted := {}                    # word index -> true (shown in the list)
var canvas: WordArt.Canvas
var _sel: Array[int] = []           # squares under the finger
var _from := -1                     # square the line started on
var _pos := {}                      # tile -> animated square position (Vector2, in squares)
var _alpha := {}                    # tile -> animated opacity
var _flash := {}                    # tile -> 0..1 glow
var _board := Rect2()
var _chips: Array[Rect2] = []
var _chip_order: Array[int] = []    # word index per chip
var _chip_pop := {}                 # word index -> pop scale
var _time := 0.0


func _setup() -> void:
	rule = "Find the hidden words in straight lines."
	canvas = WordArt.canvas(self)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("falling", "Falling letters", ["Auto", "Off", "On"], [null, false, true]),
		Rules.row("n", "Board size", ["Auto", "5", "6", "7", "8"], [null, 5, 6, 7, 8]),
	]


func _describe(d: int) -> String:
	var p := FadeGen.params(d, rules())
	return "%d × %d%s" % [p.n, p.n, ", letters fall" if p.falling else ""]


func _start() -> void:
	b = FadeGen.make(diff, rng(), rules())
	n = b.n
	rule = "Find the words. Take them out in the right order." if b.falling else "Find the hidden words in straight lines."
	_rule.text = rule
	found.clear()
	hinted.clear()
	_sel.clear()
	_from = -1
	_pos.clear()
	_alpha.clear()
	_flash.clear()
	_chip_pop.clear()
	_chip_order.clear()
	for i in b.words.size():
		_chip_order.append(i)
	_chip_order.sort_custom(func(x: int, y: int) -> bool:
		return b.words[x].w.length() < b.words[y].w.length() or (b.words[x].w.length() == b.words[y].w.length() and x < y))
	var pos := FadeGen.positions(b, {})
	for t: int in pos:
		_pos[t] = _sq(pos[t])
		_alpha[t] = 0.0
		_flash[t] = 0.0
	_layout_play()
	var tw := create_tween()
	for t: int in pos:
		tw.parallel().tween_method(func(v: float) -> void: _alpha[t] = v, 0.0, 1.0, Fx.d(0.3)).set_delay(Fx.d(0.01 * (t % n + t / n)))


func _state() -> Variant:
	return {"found": found.duplicate(), "hinted": hinted.keys()}


func _resume(s: Variant) -> void:
	found.assign(s.found)
	for i: int in s.get("hinted", []):
		hinted[i] = true
	var pos := FadeGen.positions(b, _gone())
	for t: int in _pos.keys():
		_alpha[t] = 1.0 if pos.has(t) else 0.0
		if pos.has(t):
			_pos[t] = _sq(pos[t])


func _gone() -> Dictionary:
	var g := {}
	for i in found:
		g[i] = true
	return g


func _sq(c: int) -> Vector2:
	return Vector2(c % n, c / n)


func _layout_play() -> void:
	canvas.position = Vector2.ZERO
	canvas.size = play.size
	if b.is_empty():
		return
	var cw := 30.0
	var widths: Array = []
	for i in _chip_order:
		widths.append(b.words[i].w.length() * cw + 22.0)
	var f := WordArt.flow(widths, play.size.x, 46.0, 10.0)
	_chips = f.rects
	var top: float = f.height + 18.0
	var s := minf(play.size.x, play.size.y - top)
	_board = Rect2((play.size.x - s) * 0.5, top, s, s)


func _u() -> float:
	return (_board.size.x - 24.0) / n


func _center_of(q: Vector2) -> Vector2:
	return _board.position + Vector2(12, 12) + (q + Vector2(0.5, 0.5)) * _u()


func _cell_at(p: Vector2) -> int:
	var q := (p - _board.position - Vector2(12, 12)) / _u()
	if q.x < 0 or q.y < 0 or q.x >= n or q.y >= n:
		return -1
	return int(q.y) * n + int(q.x)


func _board_input(e: InputEvent) -> void:
	if over or paused or b.is_empty():
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var c := _cell_at(e.position)
			if c >= 0 and _tile_at(c) >= 0:
				_from = c
				_sel = [c]
				Sfx.play("tap", 1.0, -8.0)
		elif _from >= 0:
			_release()
	elif e is InputEventMouseMotion and _from >= 0:
		_drag(e.position)


func _tile_at(c: int) -> int:
	var pos := FadeGen.positions(b, _gone())
	for t: int in pos:
		if pos[t] == c:
			return t
	return -1


## Snap the line to one of eight directions, as long as the finger reaches.
func _drag(p: Vector2) -> void:
	var a := _center_of(_sq(_from))
	var v := (p - a) / _u()
	var sel: Array[int] = [_from]
	if v.length() > 0.45:
		var ang := snappedf(v.angle(), PI / 4.0)
		var dir := Vector2i(roundi(cos(ang)), roundi(sin(ang)))
		var reach := roundi(v.length() / Vector2(dir).length())
		var occupied := FadeGen.positions(b, _gone()).values()
		for i in range(1, reach + 1):
			var q := Vector2i(_from % n, _from / n) + dir * i
			if q.x < 0 or q.y < 0 or q.x >= n or q.y >= n or not occupied.has(q.y * n + q.x):
				break
			sel.append(q.y * n + q.x)
	if sel != _sel:
		if sel.size() > _sel.size():
			Sfx.play("tap", 0.9 + sel.size() * 0.08, -9.0)
		_sel = sel
		Save.buzz(4)


func _release() -> void:
	var sel := _sel
	_from = -1
	_sel = []
	if sel.size() < 3:
		return
	var pos := FadeGen.positions(b, _gone())
	var at := {}
	for t: int in pos:
		at[pos[t]] = t
	var tiles: Array[int] = []
	var word := ""
	for c in sel:
		tiles.append(at[c])
		word += b.letters[at[c]]
	var back := tiles.duplicate()
	back.reverse()
	for i in b.words.size():
		if found.has(i):
			continue
		var wt: Array = b.words[i].tiles
		if wt == tiles or wt == back:
			_take(i)
			return
	var rev := word.reverse()
	for i in b.words.size():
		if not found.has(i) and (b.words[i].w == word or b.words[i].w == rev):
			toast("Right word, another spot")
			Sfx.play("bad", 1.3, -8.0)
			return
	if Words.is_word(word) or Words.is_word(rev):
		toast("%s isn't hidden here" % (word if Words.is_word(word) else rev).to_upper())
	Sfx.play("bad", 1.4, -10.0)


func _take(i: int) -> void:
	found.append(i)
	Save.buzz(16)
	Sfx.note(mini(found.size(), 10), -2.0)
	_chip_pop[i] = 1.6
	for t: int in b.words[i].tiles:
		_flash[t] = 1.0
	if found.size() == b.words.size():
		win(1.0)
		return
	if b.falling and FadeGen.findable(b, _gone()).is_empty():
		toast("Stuck! Undo and try another order", 2.4)


func _on_undo() -> void:
	if found.is_empty():
		Fx.shake(_tool_btns[0], 2.0)
		return
	found.pop_back()
	Sfx.play("plop", 1.0, -6.0)


func _on_restart() -> void:
	found.clear()
	Sfx.play("whoosh")


func _on_hint() -> void:
	var next := _next_word()
	if next < 0:
		toast("This order can't finish. Undo a word or two", 2.4)
		return
	count_hint()
	hinted[next] = true
	_chip_pop[next] = 1.5
	for t: int in b.words[next].tiles:
		_flash[t] = 1.0
	Sfx.play("clink")


## A word that can be found now and still lets the board be cleared, or -1.
func _next_word() -> int:
	var gone := _gone()
	var can := FadeGen.findable(b, gone)
	if not b.falling:
		for i in _chip_order:
			if can.has(i) and not hinted.has(i):
				return i
		return can[0] if not can.is_empty() else -1
	var budget := [3000]
	for i in can:
		gone[i] = true
		var ok := _clears(gone, budget)
		gone.erase(i)
		if ok:
			return i
	return -1


func _clears(gone: Dictionary, budget: Array) -> bool:
	if gone.size() == b.words.size():
		return true
	budget[0] -= 1
	if budget[0] < 0:
		return false
	for i in FadeGen.findable(b, gone):
		gone[i] = true
		var ok := _clears(gone, budget)
		gone.erase(i)
		if ok:
			return true
	return false


func _process(dt: float) -> void:
	super(dt)
	if b.is_empty():
		return
	_time += dt
	var pos := FadeGen.positions(b, _gone())
	for t: int in _pos:
		if pos.has(t):
			_pos[t] = _pos[t].lerp(_sq(pos[t]), Fx.damp(14.0, dt))
			if not over:
				_alpha[t] = lerpf(_alpha[t], 1.0, Fx.damp(10.0, dt))
		else:
			_alpha[t] = lerpf(_alpha[t], 0.0, Fx.damp(7.0, dt))
		_flash[t] = lerpf(_flash[t], 0.0, Fx.damp(2.5, dt))
	for i: int in _chip_pop:
		_chip_pop[i] = lerpf(_chip_pop[i], 1.0, Fx.damp(10.0, dt))
	if Fx.lively():
		canvas.queue_redraw()


func _draw_board(ci: Control) -> void:
	if b.is_empty():
		return
	# the word list
	for k in _chip_order.size():
		var i: int = _chip_order[k]
		var r := _chips[k]
		var s: float = _chip_pop.get(i, 1.0)
		r = Rect2(r.get_center() - r.size * 0.5 * s, r.size * s)
		var done := found.has(i)
		var w: String = b.words[i].w
		Ui.rrect(ci, r, accent if done else (Color("fff3dc") if hinted.has(i) else Color.WHITE), 14)
		var cw := (r.size.x - 22.0 * s) / w.length()
		for j in w.length():
			var cc := Vector2(r.position.x + 11.0 * s + (j + 0.5) * cw, r.get_center().y)
			if done or hinted.has(i) or (j == 0 and diff <= 2):
				Ui.text_centered(ci, Ui.BOLD, w[j].to_upper(), cc, int(24 * s), Color.WHITE if done else accent.darkened(0.2))
			else:
				ci.draw_line(cc + Vector2(-cw * 0.32, 10), cc + Vector2(cw * 0.32, 10), Color(Pal.MUTED, 0.6), 3.0)
	# the board
	Ui.rrect(ci, Rect2(_board.position + Vector2(0, 8), _board.size), accent.darkened(0.25), 30)
	Ui.rrect(ci, _board, accent.lightened(0.55), 30)
	var u := _u()
	for c in n * n:
		Art.circle(ci, _center_of(_sq(c)), u * 0.06, Color(accent.darkened(0.2), 0.25))
	# selection band
	if not _sel.is_empty():
		var a := _center_of(_sq(_sel[0]))
		var z := _center_of(_sq(_sel.back()))
		ci.draw_line(a, z, Color(PICK, 0.55), u * 0.86, true)
		Art.circle(ci, a, u * 0.43, Color(PICK, 0.55))
		Art.circle(ci, z, u * 0.43, Color(PICK, 0.55))
	var used := {}
	for i in found:
		for t: int in b.words[i].tiles:
			used[t] = true
	var glow := {}
	for i: int in hinted:
		if not found.has(i):
			for t: int in b.words[i].tiles:
				glow[t] = true
	for t: int in _pos:
		var al: float = _alpha[t]
		if al < 0.02:
			continue
		var ctr := _center_of(_pos[t])
		var sc: float = 1.0 + (1.0 - al) * 0.35 + _flash[t] * 0.12
		var g: float = u * 0.42 * sc
		var face := TILE
		if used.has(t) and not b.falling:
			face = USED
		if glow.has(t):
			face = face.lerp(Color("ffd27a"), 0.5 + 0.5 * sin(_time * 5.0))
		face = face.lerp(Color.WHITE, _flash[t] * 0.8)
		var lift := 3.0 if _sel.has(roundi(_pos[t].y) * n + roundi(_pos[t].x)) and _pos[t].distance_to(Vector2(roundi(_pos[t].x), roundi(_pos[t].y))) < 0.1 else 0.0
		WordArt.tile(ci, Rect2(ctr - Vector2(g, g), Vector2(g, g) * 2.0), b.letters[t], Color(face, al), Color(TILE_INK, al), lift)
