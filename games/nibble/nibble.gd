extends GameScreen
@warning_ignore_start("integer_division")
## Send nibblers to eat the picture from the outside in. Each eats its own colour, but only
## what it can reach; a seat stays taken until its nibbler has eaten its fill.
## The sim runs on a clock (one bite per seated nibbler per step), so seats really are busy.

const FLY := 0.16
const SPEEDS := {"normal": 0.075, "slow": 0.13, "fast": 0.035, "bite": 0.22}

var gen := {}
var sim: NibbleSim
var lanes: Array = []
var ptr := PackedInt32Array()
var moves: Array = []               # [lane, step it was sent at]
var steps := 0                     # steps that took at least one bite
var bite := 0.075                  # seconds per step
var _acc := 0.0
var _hurry := false                # a finger is held on the picture
var _last_sfx := 0.0
var colors: Array[Color] = []
var pic: Pic
var seat_bar: Control
var lane_nodes: Array[Lane] = []
var munch := {}                    # id -> Muncher
var seat_rects: Array[Rect2] = []
var _clock := 0.0
var _last_bite := 0.0


class Pic:
	extends Control
	var g: Variant
	var w := 1
	var h := 1
	var idx := PackedInt32Array()
	var gone := PackedFloat32Array()    # -1 present, else the time it was bitten
	var crumbs: Array = []              # [from, to, t0, colour]
	var back := 0.0:                    # the picture coming back after a win
		set(v):
			back = v
			queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			g._hurry = e.pressed

	func _draw() -> void:
		if idx.size() != w * h or gone.size() != w * h:
			return
		var u := size.x / w
		Ui.rrect(self, Rect2(Vector2(-10, -2), size + Vector2(20, 22)), Color(0, 0, 0, 0.08), 22)
		Ui.rrect(self, Rect2(Vector2(-10, -10), size + Vector2(20, 20)), Color.WHITE, 22)
		var now: float = g._clock
		var gap := clampf(u * 0.07, 1.0, 2.5)
		var plate := Color(g.accent, 0.07)
		for i in w * h:
			var r := Rect2(Vector2(i % w, i / w) * u, Vector2(u, u))
			var col: Color = g.colors[idx[i]]
			var k := 0.0
			if gone[i] >= 0.0 or gone[i] < -50.0:
				k = 1.0 if gone[i] < -50.0 else clampf((now - gone[i]) / 0.2, 0.0, 1.0)
				if back > 0.0:
					var q := float(i % w + i / w) / float(w + h)
					k = 1.0 - clampf(back * 2.0 - q, 0.0, 1.0)
				if k > 0.0:
					draw_rect(r.grow(-gap * 0.5), plate)
			if k >= 1.0:
				continue
			# a tile swells a little, then shrinks away
			var s := (u - gap) * (1.0 + 0.25 * sin(minf(k * 2.0, 1.0) * PI) - k)
			var t := Rect2(r.get_center() - Vector2(s, s) * 0.5, Vector2(s, s))
			var c := col.lightened(0.35 * k)
			draw_rect(t, c)
			if s > 6.0:
				draw_rect(Rect2(t.position, Vector2(s, s * 0.2)), c.lightened(0.16))
				draw_rect(Rect2(t.position + Vector2(0, s * 0.84), Vector2(s, s * 0.16)), c.darkened(0.08))
		for cr: Array in crumbs:
			var t: float = clampf((now - cr[2]) / 0.3, 0.0, 1.0)
			var p: Vector2 = (cr[0] as Vector2).lerp(cr[1], t * t) - Vector2(0, sin(t * PI) * 40.0)
			var sz := u * 0.5 * (1.0 - t * 0.6)
			draw_rect(Rect2(p - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), cr[3])


class Muncher:
	extends Control
	var col := Color.WHITE
	var n := 0
	var chew := 0.0
	var t := randf() * 5.0
	var small := false

	func _process(dt: float) -> void:
		t += dt
		var chewing := chew > 0.0
		chew = maxf(0.0, chew - dt * 3.0)
		if Fx.lively(chewing):
			queue_redraw()

	func _draw() -> void:
		Muncher.paint(self, size * 0.5, size.x * 0.42, col, n, chew, t)

	static func paint(ci: CanvasItem, c: Vector2, r: float, col: Color, n: int, chew: float, t: float, dim := false) -> void:
		var body := col if not dim else col.lerp(Color.WHITE, 0.45)
		Art.circle(ci, c + Vector2(-r * 0.62, -r * 0.7), r * 0.32, body.darkened(0.15))
		Art.circle(ci, c + Vector2(r * 0.62, -r * 0.7), r * 0.32, body.darkened(0.15))
		Art.circle(ci, c + Vector2(0, r * 0.08), r, body.darkened(0.22))
		Art.circle(ci, c, r, body)
		var blink := fposmod(t, 3.3) < 0.12
		for sx: float in [-1.0, 1.0]:
			var e := c + Vector2(sx * r * 0.36, -r * 0.3)
			if blink:
				ci.draw_line(e - Vector2(r * 0.14, 0), e + Vector2(r * 0.14, 0), Pal.INK, r * 0.07, true)
			else:
				Art.circle(ci, e, r * 0.2, Color.WHITE)
				Art.circle(ci, e + Vector2(0, r * 0.04), r * 0.11, Pal.INK)
		var open := absf(sin(t * 22.0)) * chew
		Art.ellipse(ci, c + Vector2(0, r * 0.08), r * 0.2, r * (0.05 + 0.14 * open), Pal.INK.lerp(body, 0.2))
		if n > 0:
			var fs := int(r * 0.78)
			var tc := c + Vector2(0, r * 0.58)
			for o: Vector2 in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
				Ui.text_centered(ci, Ui.BOLD, str(n), tc + o * (r / 40.0), fs, body.darkened(0.45))
			Ui.text_centered(ci, Ui.BOLD, str(n), tc, fs, Color.WHITE)


class Lane:
	extends Control
	var g: Variant
	var k := 0
	var glow := 0.0:
		set(v):
			glow = v
			queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			g._send(k)
			accept_event()

	func _draw() -> void:
		Ui.rrect(self, Rect2(Vector2.ZERO, size), Color(g.accent, 0.08 + 0.25 * glow), 26)
		var list: Array = g.lanes[k]
		var at: int = g.ptr[k]
		var r := front_r()
		var y := r * 1.25
		var peek: int = g.peek()
		for j in peek + 1:
			if at + j >= list.size():
				break
			var it: Array = list[at + j]
			var rr := r if j == 0 else r * 0.62
			if j > 0:
				y += rr * 1.0
			Muncher.paint(self, Vector2(size.x * 0.5, y), rr, g.colors[it[0]], it[1], 0.0, g._clock + k, j > 0)
			y += rr * 1.45
		if at >= list.size():
			Ui.text_centered(self, Ui.BOLD, "–", Vector2(size.x * 0.5, r * 1.2), 34, Color(Pal.MUTED, 0.5))

	func front_r() -> float:
		return minf(size.x * 0.3, 46.0)

	func front_pos() -> Vector2:
		return position + Vector2(size.x * 0.5, front_r() * 1.25)


func _setup() -> void:
	rule = "Nibble from the outside in. Seats are few!"
	pic = Pic.new()
	pic.g = self
	pic.mouse_filter = MOUSE_FILTER_STOP
	play.add_child(pic)
	seat_bar = Control.new()
	seat_bar.mouse_filter = MOUSE_FILTER_IGNORE
	seat_bar.draw.connect(_draw_seats)
	play.add_child(seat_bar)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("pics", "Pictures", ["Auto", "Treats", "Swirls"], ["auto", "art", "swirl"]),
		Rules.row("seats", "Seats", ["Auto", "3", "4", "5", "6", "2"], [null, 3, 4, 5, 6, 2]),
		Rules.row("peek", "Look ahead", ["2", "None", "1", "4"], [2, 0, 1, 4]),
		Rules.row("speed", "Eating speed", ["Normal", "Slow", "Fast", "Bite by bite"], ["normal", "slow", "fast", "bite"]),
		Rules.row("size", "Swirl size", ["Auto", "10", "16", "24", "30", "36"], [null, 10, 16, 24, 30, 36]),
		Rules.row("levels", "Swirl colours", ["Auto", "3", "4", "5", "6"], [null, 3, 4, 5, 6]),
		Rules.row("lanes", "Lanes", ["Auto", "2", "3", "4", "5", "6"], [null, 2, 3, 4, 5, 6]),
	]


func peek() -> int:
	return rules().get("peek", 2)


func _describe(d: int) -> String:
	var p := tuned(NibbleGen.params(d))
	return "%d seats, %d lanes, about %d nibblers" % [p.seats, p.lanes, p.count]


func _start() -> void:
	var o := rules()
	o.erase("peek")
	bite = SPEEDS[o.get("speed", "normal")]
	o.erase("speed")
	gen = await NibbleGen.make_async(diff, rng(), o, self)
	if not is_inside_tree():
		return
	colors = gen.colors
	lanes = gen.lanes
	for ln in lane_nodes:
		ln.queue_free()
	lane_nodes.clear()
	for k in lanes.size():
		var ln := Lane.new()
		ln.g = self
		ln.k = k
		play.add_child(ln)
		lane_nodes.append(ln)
	pic.w = gen.w
	pic.h = gen.h
	pic.idx = gen.idx
	pic.back = 0.0
	_rebuild([], 0)
	_layout_play()
	Fx.pop_in(pic, 0.0, 0.9, 0.35)
	for i in lane_nodes.size():
		Fx.pop_in(lane_nodes[i], 0.15 + i * 0.05, 0.6, 0.3)


func _state() -> Variant:
	return {"moves": moves.duplicate(true), "steps": steps}


func _resume(s: Variant) -> void:
	if s is Dictionary:
		_rebuild(s.get("moves", []), int(s.get("steps", 0)))


## Replays `m` from the start with no animation, up to `upto` steps.
func _rebuild(m: Array, upto: int) -> void:
	pic.crumbs.clear()
	for id: int in munch:
		(munch[id] as Muncher).queue_free()
	munch.clear()
	sim = NibbleSim.make(gen.w, gen.h, gen.idx, gen.seats)
	ptr.resize(lanes.size())
	ptr.fill(0)
	moves.clear()
	steps = 0
	_acc = 0.0
	var i := 0
	var guard := 0
	while guard < 100000:
		guard += 1
		while i < m.size() and int(m[i][1]) <= steps:
			_seat(int(m[i][0]))
			i += 1
		if steps >= upto and i >= m.size():
			break
		if sim.step().is_empty():
			if i >= m.size():
				break
			_seat(int(m[i][0])) # recorded out of step; carry on regardless
			i += 1
			continue
		steps += 1
	pic.gone.resize(gen.w * gen.h)
	for c in gen.w * gen.h:
		pic.gone[c] = -1.0 if sim.col[c] >= 0 else -100.0
	for k in sim.seats.size():
		var st: Dictionary = sim.seats[k]
		var mu := _muncher(st.c, st.n)
		mu.set_meta("seat", k)
		munch[st.id] = mu
	_layout_play()
	_redraw()


## Takes lane k's front nibbler into the sim. Returns its [colour, count], or [] if there's no room.
func _seat(k: int) -> Array:
	if ptr[k] >= (lanes[k] as Array).size() or sim.free_seats() == 0:
		return []
	var it: Array = lanes[k][ptr[k]]
	ptr[k] += 1
	moves.append([k, steps])
	sim.send(it[0], it[1])
	return it


func _muncher(c: int, n: int) -> Muncher:
	var mu := Muncher.new()
	mu.col = colors[c]
	mu.n = n
	mu.mouse_filter = MOUSE_FILTER_IGNORE
	play.add_child(mu)
	return mu


func _layout_play() -> void:
	if gen.is_empty():
		return
	var lanes_h := 300.0
	var seat_h := 104.0
	var side := minf(play.size.x - 24.0, play.size.y - lanes_h - seat_h - 50.0)
	var u := floorf(side / maxi(gen.w, gen.h))
	pic.size = Vector2(gen.w, gen.h) * u
	pic.position = Vector2((play.size.x - pic.size.x) * 0.5, 12.0)
	pic.pivot_offset = pic.size * 0.5
	var y := pic.position.y + pic.size.y + 26.0
	seat_bar.position = Vector2(0, y)
	seat_bar.size = Vector2(play.size.x, seat_h)
	seat_rects.clear()
	var n: int = gen.seats
	var sw := minf(124.0, (play.size.x - 12.0 * (n - 1)) / n)
	var x0 := (play.size.x - (sw * n + 12.0 * (n - 1))) * 0.5
	for i in n:
		seat_rects.append(Rect2(x0 + i * (sw + 12.0), y, sw, seat_h))
	y += seat_h + 18.0
	var k := lanes.size()
	var lw := minf(170.0, (play.size.x - 14.0 * (k - 1)) / k)
	var lx := (play.size.x - (lw * k + 14.0 * (k - 1))) * 0.5
	for i in k:
		lane_nodes[i].position = Vector2(lx + i * (lw + 14.0), y)
		lane_nodes[i].size = Vector2(lw, play.size.y - y)
		lane_nodes[i].pivot_offset = lane_nodes[i].size * 0.5
	for id: int in munch:
		var mu: Muncher = munch[id]
		_seat_muncher(mu, mu.get_meta("seat"))
	_redraw()


func _seat_muncher(mu: Muncher, seat: int) -> void:
	var r := seat_rects[seat]
	var s := minf(r.size.x, r.size.y) * 0.98
	mu.size = Vector2(s, s)
	mu.pivot_offset = mu.size * 0.5
	mu.position = r.get_center() - mu.size * 0.5 + Vector2(0, 4)


func _draw_seats() -> void:
	for r in seat_rects:
		var rr := Rect2(r.position - seat_bar.position, r.size)
		Ui.rrect(seat_bar, Rect2(rr.position + Vector2(0, 6), rr.size), Color(accent, 0.18), 24)
		Ui.rrect(seat_bar, rr, Color(accent, 0.1), 24)
		Art.ellipse(seat_bar, rr.get_center() + Vector2(0, rr.size.y * 0.3), rr.size.x * 0.36, rr.size.y * 0.1, Color(accent, 0.18))


func _redraw() -> void:
	pic.queue_redraw()
	seat_bar.queue_redraw()
	for ln in lane_nodes:
		ln.queue_redraw()


func _free_seat() -> int:
	var taken := {}
	for id: int in munch:
		taken[(munch[id] as Muncher).get_meta("seat")] = true
	for i in gen.seats:
		if not taken.has(i):
			return i
	return -1


func _send(k: int) -> void:
	if over or paused:
		return
	if ptr[k] >= (lanes[k] as Array).size():
		Fx.shake(lane_nodes[k], 3.0)
		return
	if sim.free_seats() == 0:
		Fx.shake(lane_nodes[k], 4.0)
		Fx.shake(seat_bar, 2.0)
		Sfx.play("bad", 1.3, -6.0)
		toast("No free seat yet")
		return
	var from := lane_nodes[k].front_pos()
	var it := _seat(k)
	var id: int = sim.next_id - 1
	var mu := _muncher(it[0], it[1])
	var seat := _free_seat()
	mu.set_meta("seat", seat)
	munch[id] = mu
	_seat_muncher(mu, seat)
	var to := mu.position
	var r0 := lane_nodes[k].front_r()
	mu.position = from - mu.size * 0.5
	mu.scale = Vector2.ONE * (r0 * 2.0 / (mu.size.x * 0.84))
	var t := Fx._tw(mu, "fly")
	t.set_parallel()
	t.tween_property(mu, "position", to, Fx.d(FLY)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(mu, "scale", Vector2.ONE, Fx.d(FLY)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("pop", 1.0 + 0.04 * (it[0] % 6))
	Save.buzz(8)
	Fx.punch(lane_nodes[k], 0.05)
	_redraw()


func _bite(cell: int, id: int) -> void:
	pic.gone[cell] = _clock
	var mu: Muncher = munch.get(id)
	if mu == null:
		return
	mu.n -= 1
	mu.chew = 1.0
	if pic.crumbs.size() < 40:
		var u := pic.size.x / pic.w
		var from := pic.position + Vector2(cell % pic.w + 0.5, cell / pic.w + 0.5) * u
		pic.crumbs.append([from, mu.position + mu.size * 0.5, _clock, colors[gen.idx[cell]]])
	if _clock - _last_sfx > 0.045:
		_last_sfx = _clock
		Sfx.play("tap", 1.25 + 0.04 * (mu.n % 9) + randf() * 0.08, -13.0)
	if mu.n <= 0:
		munch.erase(id)
		Fx.punch(mu, 0.2, 0.2)
		var t := Fx.pop_out(mu, 0.12, 0.22)
		t.tween_callback(mu.queue_free)
		Sfx.play("plop", 1.4, -4.0)
		Save.buzz(6)


func _process(dt: float) -> void:
	super(dt)
	_clock += dt
	if not over and not paused and sim != null and not _generating:
		var rate := bite / (4.0 if _hurry else 1.0)
		_acc += dt
		var n := 0
		while _acc >= rate and n < 8:
			n += 1
			_acc -= rate
			if sim.seats.is_empty():
				_acc = 0.0
				break
			var ev := sim.step()
			if ev.is_empty():
				_acc = 0.0
				if sim.stuck():
					lose("Too full!", "Every seat is waiting and nobody can reach a bite.", true)
				break
			steps += 1
			_last_bite = _clock
			for e: Array in ev:
				_bite(e[0], e[1])
		if sim.left == 0 and not over:
			_celebrate()
	if not pic.crumbs.is_empty():
		pic.crumbs = pic.crumbs.filter(func(cr: Array) -> bool: return _clock - float(cr[2]) < 0.3)
	var eating := _clock - _last_bite < 0.4 or not pic.crumbs.is_empty()
	if eating:
		pic.queue_redraw()
	if Fx.lively(eating):
		for ln in lane_nodes:
			ln.queue_redraw()


func _celebrate() -> void:
	Sfx.play("bell", 1.2)
	var t := create_tween()
	t.tween_interval(Fx.d(0.25))
	t.tween_property(pic, "back", 1.0, Fx.d(0.9)).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func() -> void: Fx.punch(pic, 0.05, 0.5))
	for i in lane_nodes.size():
		Fx.hop(lane_nodes[i], 12.0, 0.1 + i * 0.06)
	win(1.5, "%s  ·  %s in %s" % [gen.name, Puzzle.name_of(diff), Puzzle.clock(maxi(1, roundi(elapsed)))])


func _on_undo() -> void:
	if moves.is_empty():
		Fx.shake(_tool_btns[0], 2.0)
		return
	var m := moves.duplicate(true)
	var last: Array = m.pop_back()
	_rebuild(m, int(last[1]))
	Sfx.play("whoosh", 1.2, -6.0)


func _on_restart() -> void:
	_rebuild([], 0)


func _on_hint() -> void:
	var path := NibbleGen.solve(sim, lanes, ptr)
	if path.is_empty():
		toast("No way through from here. Try undo.")
		Sfx.play("bad", 1.2, -6.0)
		return
	count_hint()
	var ln := lane_nodes[path[0]]
	var t := Fx._tw(ln, "glow")
	for i in 3:
		t.tween_property(ln, "glow", 1.0, Fx.d(0.18))
		t.tween_property(ln, "glow", 0.0, Fx.d(0.25))
	Fx.punch(ln, 0.08)
	Sfx.play("pop", 1.2)
