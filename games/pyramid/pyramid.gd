extends GameScreen
## Pairs Pyramid: clear three peaks of cards. A card that nothing covers can go onto the pile
## if it is one rank above or below the top card. Out of moves? Draw the next card.


var b := {}
var gone := 0
var pos := 1                      # next stock card to draw
var waste: Array[int] = []        # card ids on the pile: board index, or 100 + stock index
var canvas: WordArt.Canvas
var _moves: Array = []            # board index, or -1 for a draw
var _fly: Array[Dictionary] = []  # {from, card, t}
var _hint := -2                   # card (or -1 = the draw pile) the hint points at
var _hint_t := 0.0
var _shake := {}                  # board index -> time left
var _cw := 60.0
var _origin := Vector2.ZERO
var _pile := Rect2()
var _top := Rect2()
var _strip := Rect2()
var _strip_step := 0.0
var _strip_w := 0.0
var _pulse := 0.0


func _setup() -> void:
	rule = "Pile the cards one rank up or down."
	canvas = WordArt.canvas(self)


func _options() -> Array[Dictionary]:
	return [Rules.row("wrap", "King and Ace", ["Touch", "Don't touch"], [null, false])]


func _describe(d: int) -> String:
	var p := PyramidGen.params(d, rules())
	return "%d cards to draw from" % p.stock


func _start() -> void:
	b = await PyramidGen.make(diff, rng(), rules(), self)
	_reset()
	_layout_play()


func _reset() -> void:
	gone = 0
	pos = 1
	waste = [100]
	_moves.clear()
	_fly.clear()
	_hint = -2
	_shake.clear()


func _state() -> Variant:
	return _moves.duplicate()


func _resume(s: Variant) -> void:
	_reset()
	for m: int in s:
		_apply(m)
		_moves.append(m)


func _undo_stack() -> Variant:
	return _moves


func _apply(m: int) -> void:
	if m < 0:
		waste.append(100 + pos)
		pos += 1
	else:
		gone |= 1 << m
		waste.append(m)


func _unapply(m: int) -> void:
	waste.pop_back()
	if m < 0:
		pos -= 1
	else:
		gone &= ~(1 << m)


## The Deck card for a board index, or for 100 + a stock index.
func _card_of(id: int) -> int:
	return b.cards[id] if id < 100 else b.stock[id - 100]


func _top_rank() -> int:
	return Deck.rank(_card_of(waste.back()))


func _layout_play() -> void:
	canvas.position = Vector2.ZERO
	canvas.size = play.size
	if b.is_empty():
		return
	var W := play.size.x
	_cw = minf((W - 12.0) / 10.0, 74.0)
	var ch := _cw * 1.42
	var board_h := ch + 3.0 * ch * 0.58
	var bw := minf(_cw * 2.0, 150.0)
	var bh := bw * 1.42
	var mini := _cw * 0.9
	var strip_h := mini * 1.42
	var total := board_h + 34.0 + bh + 30.0 + strip_h
	var y := maxf(4.0, (play.size.y - total) * 0.3)
	_origin = Vector2((W - 10.0 * _cw) * 0.5, y)
	y += board_h + 34.0
	_pile = Rect2(W * 0.5 - bw - 18.0, y, bw, bh)
	_top = Rect2(W * 0.5 + 18.0, y, bw, bh)
	y += bh + 30.0
	_strip_w = mini
	var n := maxi(1, b.stock.size() - 1)
	_strip_step = minf(mini * 1.12, (W - 16.0 - mini) / maxf(1.0, n - 1.0))
	_strip = Rect2(8.0, y, W - 16.0, strip_h)


func _card_rect(i: int) -> Rect2:
	var s := PyramidGen.spot(i)
	var ch := _cw * 1.42
	return Rect2(_origin + Vector2((s.x - 0.5) * _cw, s.y * ch * 0.58), Vector2(_cw, ch))


func _playable(i: int) -> bool:
	return PyramidGen.exposed(i, gone) and Deck.adjacent(Deck.rank(b.cards[i]), _top_rank(), b.wrap)


func _board_input(e: InputEvent) -> void:
	if over or paused or b.is_empty():
		return
	if not (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed):
		return
	var p: Vector2 = e.position
	for i in range(PyramidGen.N - 1, -1, -1):  # bottom row sits on top
		if (gone >> i) & 1 == 0 and _card_rect(i).has_point(p):
			_tap_card(i)
			return
	if _pile.grow(10).has_point(p) or _strip.grow(8).has_point(p):
		_draw_card()


func _tap_card(i: int) -> void:
	if not PyramidGen.exposed(i, gone):
		_shake[i] = 0.3
		Sfx.play("bad", 1.2, -12.0)
		return
	if not Deck.adjacent(Deck.rank(b.cards[i]), _top_rank(), b.wrap):
		_shake[i] = 0.3
		Sfx.play("bad", 1.2, -12.0)
		toast("Needs a %s or %s" % [Deck.RANK_NAMES[_wrap(_top_rank() - 1)], Deck.RANK_NAMES[_wrap(_top_rank() + 1)]] if b.wrap else "One rank up or down")
		return
	_fly.append({"from": _card_rect(i).position, "card": b.cards[i], "t": 0.0})
	_moves.append(i)
	_apply(i)
	_hint = -2
	var run := 0
	for k in range(_moves.size() - 1, -1, -1):
		if _moves[k] < 0:
			break
		run += 1
	Sfx.note(mini(run, 9), -4.0)
	Save.buzz(10)
	_after()


func _wrap(r: int) -> int:
	return (r + 12) % 13 + 1


func _draw_card() -> void:
	if pos >= b.stock.size():
		toast("Nothing left to draw")
		Fx.shake(canvas, 1.0)
		return
	_moves.append(-1)
	_apply(-1)
	_hint = -2
	_pulse = 1.0
	Sfx.play("tap", 1.0, -4.0)
	Save.buzz(8)
	_after()


func _after() -> void:
	if gone == (1 << PyramidGen.N) - 1:
		win(0.9)
		return
	if pos >= b.stock.size() and PyramidGen.moves(b, gone, pos, _top_rank()).is_empty():
		lose("Out of moves", "No card fits the pile and the draw cards are used up.", true)


func _on_undo() -> void:
	if _moves.is_empty():
		Fx.shake(_tool_btns[0], 2.0)
		return
	_fly.clear()
	_hint = -2
	_unapply(_moves.pop_back())
	Sfx.play("tap", 0.8, -6.0)


func _on_restart() -> void:
	while not _moves.is_empty():
		_unapply(_moves.pop_back())
	_fly.clear()
	_hint = -2


func _on_hint() -> void:
	var sol: Variant = PyramidGen.solve(b, gone, pos, _top_rank(), 60000)
	if sol == null:
		toast("No way through from here: try undo")
		return
	if (sol as Array).is_empty():
		return
	count_hint()
	_hint = sol[0]
	_hint_t = 2.2
	Sfx.play("clink")


func _process(dt: float) -> void:
	super(dt)
	if b.is_empty():
		return
	var busy := not _fly.is_empty() or _pulse > 0.01 or _hint_t > 0.0 or not _shake.is_empty()
	for f in _fly:
		f.t += dt / 0.22
	_fly = _fly.filter(func(f: Dictionary) -> bool: return f.t < 1.0)
	_pulse = lerpf(_pulse, 0.0, Fx.damp(8.0, dt))
	if _hint_t > 0.0:
		_hint_t -= dt
		if _hint_t <= 0.0:
			_hint = -2
	for k in _shake.keys():
		_shake[k] -= dt
		if _shake[k] <= 0.0:
			_shake.erase(k)
	if Fx.lively(busy):
		canvas.queue_redraw()


# --- drawing -----------------------------------------------------------------

func _draw_board(ci: Control) -> void:
	if b.is_empty():
		return
	var t := Time.get_ticks_msec() / 1000.0
	for i in PyramidGen.N:
		if (gone >> i) & 1 == 1:
			continue
		var r := _card_rect(i)
		var ex := PyramidGen.exposed(i, gone)
		var ok := ex and Deck.adjacent(Deck.rank(b.cards[i]), _top_rank(), b.wrap)
		if _shake.has(i):
			r.position.x += sin(_shake[i] * 50.0) * 4.0 * _shake[i] / 0.3
		if ok and not over:
			r.position.y -= 3.0
		var glow := Color(accent, 0.0)
		if ok and not over:
			glow = Color(accent, 0.9)
		if _hint == i:
			glow = Color(Color("ffb02e"), 0.6 + 0.4 * sin(t * 9.0))
			r.position.y -= 5.0
		CardArt.face(ci, r, b.cards[i], not ex, glow)
	_pile_draw(ci)
	_strip_draw(ci)
	for f in _fly:
		var k: float = 1.0 - pow(1.0 - minf(f.t, 1.0), 3.0)
		var to := _top.position
		var r := Rect2(f.from.lerp(to, k) + Vector2(0, -sin(k * PI) * 26.0), _card_rect(0).size.lerp(_top.size, k))
		CardArt.face(ci, r, f.card)


func _pile_draw(ci: Control) -> void:
	var left: int = b.stock.size() - pos
	var pr := _pile
	pr = pr.grow(_pulse * 5.0)
	if left > 0:
		for k in mini(2, left - 1):
			CardArt.back(ci, Rect2(pr.position + Vector2(0, -(k + 1) * 4.0), pr.size), accent)
		CardArt.back(ci, pr, accent, _hint == -1)
		Ui.text_centered(ci, Ui.BOLD, str(left), pr.get_center(), int(pr.size.x * 0.4), Color.WHITE)
	else:
		Ui.rrect(ci, pr, Color(ink, 0.08), pr.size.x * 0.12)
	# the top of the pile; the one under it peeks out
	if waste.size() > 1:
		var u := waste[waste.size() - 2]
		CardArt.face(ci, Rect2(_top.position + Vector2(-14, 0), _top.size), _card_of(u), true)
	var w: int = waste.back()
	CardArt.face(ci, _top, _card_of(w))


func _strip_draw(ci: Control) -> void:
	var left: int = b.stock.size() - pos
	if left <= 0:
		return
	var mw := _strip_w
	var span: float = (left - 1) * _strip_step + mw
	var x0: float = _strip.position.x + (_strip.size.x - span) * 0.5
	for k in left:
		var id: int = 100 + pos + k
		var r := Rect2(Vector2(x0 + k * _strip_step, _strip.position.y), Vector2(mw, mw * 1.42))
		CardArt.face(ci, r, _card_of(id), false, Color(accent, 0.9) if k == 0 else Color(0, 0, 0, 0), true)
