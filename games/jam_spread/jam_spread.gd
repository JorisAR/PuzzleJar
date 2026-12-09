extends GameScreen
## Jam Spread: strawberry against blueberry on a slice of toast. Drop jam next to your own;
## every blueberry square touching it turns strawberry. Rules and the bot live in jam_board.gd.

const BERRY := [Color("e0d6c4"), Color("e8434f"), Color("5b5bd6")]
const DEEP := [Color("e0d6c4"), Color("b72a3a"), Color("3d3da8")]
const TOAST := Color("f1c98a")
const TOAST_IN := Color("f7dbaa")
const CRUST := Color("b9742f")
const HONEY := Color("ffc53d")
const BOTS := [[1, 3.0], [2, 1.5], [3, 0.6], [4, 0.0]] # Sleepy, Fair, Sharp, Ruthless: [depth, noise]

var b: JamBoard
var start_data := {}
var board: Board
var s := 30.0                    # hex radius
var mid := Vector2.ZERO
var bot_depth := 1
var bot_noise := 1.0
var _undo: Array = []            # JamBoard.to_data() before each of your moves
var _changed := {}               # cell -> [time, colour before]
var _last := -1
var _hint := -1
var _thinking := false
var _ending := false
var _t := 0.0
var _shown := [0, 0, 0]          # scores as shown (they tick up)


class Board:
	extends Control
	var game: Control

	func _gui_input(e: InputEvent) -> void:
		game._board_input(e)

	func _draw() -> void:
		game._draw_board(self)


func _setup() -> void:
	rule = "Drop jam next to yours. Touching blueberry turns strawberry."
	board = Board.new()
	board.game = self
	play.add_child(board)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("radius", "Toast", ["Auto", "Small", "Medium", "Large"], [null, 3, 4, 5]),
		Rules.row("bot", "Blueberry bot", ["Auto", "Sleepy", "Fair", "Sharp", "Ruthless"], [null, 0, 1, 2, 3]),
		Rules.row("honey", "Honey squares", ["Auto", "None", "Some", "Lots"], [null, 0, 2, 5]),
		Rules.row("holes", "Holes", ["Auto", "None", "Few", "Lots"], [null, 0, 2, 5]),
		Rules.row("first", "First drop", ["You", "Bot"], [JamBoard.YOU, JamBoard.BOT]),
	]


func _params(d: int) -> Dictionary:
	var p := tuned(JamBoard.params(d))
	if p.has("bot"):
		p.depth = BOTS[int(p.bot)][0]
		p.noise = BOTS[int(p.bot)][1]
	return p


func _describe(d: int) -> String:
	var p := _params(d)
	var how := "sleepy" if float(p.noise) >= 2.0 else ("fair" if int(p.depth) <= 2 else ("sharp" if float(p.noise) > 0.0 else "ruthless"))
	return "%s toast, %s blueberry bot%s" % [["", "", "", "Small", "Medium", "Large"][int(p.radius)], how, "" if int(p.honey) == 0 else ", honey"]


func _start() -> void:
	var p := _params(diff)
	bot_depth = int(p.depth)
	bot_noise = float(p.noise)
	b = JamBoard.layout(p, rng())
	start_data = b.to_data()
	_reset_view()
	_layout_play()
	Fx.pop_in(board, 0.0, 0.9, 0.35)


func _reset_view() -> void:
	_undo.clear()
	_changed.clear()
	_last = -1
	_hint = -1
	_thinking = false
	_ending = false
	_shown = [0, b.score(1), b.score(2)]


func _state() -> Variant:
	return {"b": b.to_data(), "start": start_data, "last": _last}


func _resume(v: Variant) -> void:
	b = JamBoard.from_data(v.b)
	start_data = v.start
	_changed.clear()
	_last = v.get("last", -1)
	_hint = -1
	_shown = [0, b.score(1), b.score(2)]
	_layout_play()


func _undo_stack() -> Variant:
	return _undo


func _layout_play() -> void:
	board.position = Vector2.ZERO
	board.size = play.size
	if b == null:
		return
	var r := float(b.R)
	var top := 92.0
	s = floorf(minf((play.size.x - 16.0) / ((2.0 * r + 1.0) * sqrt(3.0)), (play.size.y - top - 20.0) / (3.0 * r + 2.0)))
	mid = Vector2(play.size.x * 0.5, top + (play.size.y - top) * 0.5)


func _px(p: Vector2i) -> Vector2:
	return mid + Vector2(s * sqrt(3.0) * (p.x + p.y * 0.5), s * 1.5 * p.y)


func _cell_at(at: Vector2) -> int:
	var best := -1
	var bd := s * s
	for i in b.cells.size():
		var dd := _px(b.cells[i]).distance_squared_to(at)
		if dd < bd:
			bd = dd
			best = i
	return best


# --- turns -------------------------------------------------------------------

func _board_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if not mb or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if over or paused or _thinking or _ending or b == null or b.turn != JamBoard.YOU:
		return
	var i := _cell_at(mb.position)
	if i < 0:
		return
	if b.own[i] != 0 or not b.moves(JamBoard.YOU).has(i):
		Fx.shake(board, 1.2)
		Sfx.play("tap", 0.7, -8.0)
		if b.own[i] == 0:
			toast("Jam has to touch your own jam")
		return
	_undo.append(b.to_data())
	_drop(i, JamBoard.YOU)


func _drop(i: int, side: int) -> void:
	_hint = -1
	var before := b.own.duplicate()
	var f := b.play(i, side)
	_last = i
	_changed[i] = [_t, BERRY[0]]
	var k := 1
	for j in f:
		_changed[j] = [_t + 0.09 * k, BERRY[before[j]]]
		k += 1
	Sfx.play("plop", 1.15 if side == JamBoard.YOU else 0.85)
	if not f.is_empty():
		for n in f.size():
			get_tree().create_timer(Fx.d(0.09 * (n + 1))).timeout.connect(func() -> void:
				if is_inside_tree():
					Sfx.note(5 + n if side == JamBoard.YOU else 3 - n, -4.0))
		if f.size() >= 3:
			Fx.shake(board, 0.8)
	Save.buzz(8 + 3 * f.size())
	b.turn = b.next_turn(side)
	if b.turn == 0:
		_finish()


func _bot() -> void:
	_thinking = true
	var t0 := Time.get_ticks_msec()
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, b.score(1), b.score(2), _undo.size()])
	var i: int = await b.best(JamBoard.BOT, bot_depth, bot_noise, r, self)
	if not is_inside_tree():
		return
	var wait := 0.45 - (Time.get_ticks_msec() - t0) / 1000.0
	if wait > 0.0:
		await get_tree().create_timer(Fx.d(wait)).timeout
	if not is_inside_tree():
		return
	_thinking = false
	if over or b.turn != JamBoard.BOT or i < 0: # undone meanwhile
		return
	_drop(i, JamBoard.BOT)
	if b.turn == JamBoard.BOT and not b.can_move(JamBoard.YOU):
		toast("You're boxed in. Blueberry keeps going.", 1.4)


func _finish() -> void:
	_ending = true
	await get_tree().create_timer(Fx.d(0.9)).timeout
	if not is_inside_tree():
		return
	_ending = false
	var me := b.score(JamBoard.YOU)
	var bot := b.score(JamBoard.BOT)
	if me > bot:
		win(0.6, "Strawberry %d, blueberry %d  ·  %s" % [me, bot, Puzzle.clock(maxi(1, roundi(elapsed)))])
	elif me == bot:
		lose("A sticky tie", "%d each. Undo and find one more square?" % me, true)
	else:
		lose("Out-jammed!", "Blueberry wins %d to %d." % [bot, me], true)


func _on_undo() -> void:
	if _undo.is_empty() or _thinking:
		Fx.shake(_tool_btns[0], 2.0)
		return
	b = JamBoard.from_data(_undo.pop_back())
	_changed.clear()
	_last = -1
	_hint = -1
	_ending = false
	Sfx.play("whoosh", 1.2, -6.0)


func _on_restart() -> void:
	if _thinking:
		return
	_undo.append(b.to_data())
	b = JamBoard.from_data(start_data)
	_changed.clear()
	_last = -1
	_hint = -1
	_ending = false
	Sfx.play("whoosh")


func _on_hint() -> void:
	if _thinking or b.turn != JamBoard.YOU:
		return
	_thinking = true
	var i: int = await b.best(JamBoard.YOU, 3, 0.0, rng(), self)
	_thinking = false
	if not is_inside_tree() or i < 0:
		return
	count_hint()
	_hint = i
	Sfx.play("pop", 1.2)


# --- drawing -----------------------------------------------------------------

func _process(dt: float) -> void:
	super(dt)
	_t += dt
	if b == null:
		return
	if not over and not paused and not _thinking and not _ending and b.turn == JamBoard.BOT:
		_bot()
	var counting := false
	for side: int in [1, 2]:
		var want := b.score(side)
		if _shown[side] != want:
			counting = true
			if fmod(_t, 0.05) < dt:
				_shown[side] += signi(want - _shown[side])
	if Fx.lively(counting or _thinking or b.turn == JamBoard.BOT):
		board.queue_redraw()


func _hex(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 6:
		pts.append(c + Vector2.from_angle(PI / 6.0 + k * PI / 3.0) * r)
	return pts


func _draw_board(ci: CanvasItem) -> void:
	if b == null:
		return
	_draw_score(ci)
	# crust, then toast
	for p in b.cells:
		ci.draw_colored_polygon(_hex(_px(p) + Vector2(0, s * 0.12), s * 1.12), CRUST.darkened(0.2))
	for p in b.cells:
		ci.draw_colored_polygon(_hex(_px(p), s * 1.12), CRUST)
	var mine := b.moves(JamBoard.YOU) if b.turn == JamBoard.YOU and not _thinking and not over else PackedInt32Array()
	for i in b.cells.size():
		var c := _px(b.cells[i])
		ci.draw_colored_polygon(_hex(c, s * 0.97), TOAST)
		ci.draw_colored_polygon(_hex(c + Vector2(0, -s * 0.04), s * 0.8), TOAST_IN)
		if b.val[i] == 2:
			ci.draw_colored_polygon(_hex(c, s * 0.72), Color(HONEY, 0.55))
			ci.draw_polyline(_hex(c, s * 0.72) + PackedVector2Array([c + Vector2.from_angle(PI / 6.0) * s * 0.72]), Color("e0a020"), 2.0, true)
		else:
			# a few crumbs so it reads as toast
			var h := hash(b.cells[i])
			for k in 3:
				var o := Vector2(((h >> (k * 5)) & 31) / 31.0 - 0.5, ((h >> (k * 5 + 15)) & 31) / 31.0 - 0.5) * s
				Art.circle(ci, c + o, s * 0.04, Color("d9a35c"))
		if mine.has(i):
			Art.circle(ci, c, s * (0.13 + 0.03 * sin(_t * 4.0 + i)), Color(BERRY[1], 0.4))
	for i in b.cells.size():
		var c := _px(b.cells[i])
		var o := int(b.own[i])
		var ch: Array = _changed.get(i, [])
		var k := 1.0
		var col: Color = BERRY[o]
		if not ch.is_empty():
			k = clampf((_t - float(ch[0])) / 0.32, 0.0, 1.0)
			col = (ch[1] as Color).lerp(col, k)
		if o == 0 and (ch.is_empty() or k >= 1.0):
			continue
		var grow := (1.0 + 0.22 * sin(k * PI)) if not ch.is_empty() else 1.0
		if not ch.is_empty() and ch[1] == BERRY[0]:
			grow = minf(1.0, k * 1.6) * (1.0 + 0.2 * sin(minf(1.0, k * 1.3) * PI))
		_blob(ci, c, s * 0.7 * grow, col, (DEEP[o] as Color).lerp(col, 0.0), i)
	if _last >= 0 and _last < b.cells.size() and b.own[_last] != 0:
		ci.draw_arc(_px(b.cells[_last]), s * 0.86, 0, TAU, 30, Color(Color.WHITE, 0.75), 3.0, true)
	if _hint >= 0:
		var pulse := 0.5 + 0.5 * sin(_t * 8.0)
		ci.draw_arc(_px(b.cells[_hint]), s * 0.8, 0, TAU, 30, Color("ffc53d", 0.5 + 0.5 * pulse), 5.0, true)


func _blob(ci: CanvasItem, c: Vector2, r: float, col: Color, deep: Color, seed_i: int) -> void:
	if r < 1.0:
		return
	Art.circle(ci, c + Vector2(0, r * 0.12), r, deep)
	Art.circle(ci, c, r, col)
	for k in 5:
		var a := k * TAU / 5.0 + seed_i * 1.3
		Art.circle(ci, c + Vector2.from_angle(a) * r * 0.72, r * 0.42, col)
	Art.ellipse(ci, c + Vector2(-r * 0.3, -r * 0.34), r * 0.26, r * 0.15, Color(1, 1, 1, 0.55))
	Art.circle(ci, c + Vector2(r * 0.12, -r * 0.48), r * 0.07, Color(1, 1, 1, 0.5))


func _draw_score(ci: CanvasItem) -> void:
	var w := board.size.x
	var y := 40.0
	for side: int in [1, 2]:
		var right := side == 2
		var x := w * 0.5 + (-1.0 if not right else 1.0) * 120.0
		var active := b.turn == side and not over
		var r := Rect2(x - 100.0, y - 32.0, 200.0, 64.0)
		Ui.rrect(ci, r.grow(4.0 if active else 0.0), Color(BERRY[side], 0.18 if active else 0.08), 32.0)
		_blob(ci, Vector2(r.position.x + 36.0, y), 18.0 * (1.0 + (0.08 * sin(_t * 6.0) if active and (side == 1 or _thinking) else 0.0)), BERRY[side], DEEP[side], side)
		Ui.text_centered(ci, Ui.BOLD, str(_shown[side]), Vector2(r.position.x + 92.0, y), 34, DEEP[side])
		Ui.text_centered(ci, Ui.BOLD, "You" if side == 1 else "Bot", Vector2(r.position.x + 152.0, y), 22, Color(Pal.INK, 0.6))
