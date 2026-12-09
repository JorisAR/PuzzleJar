extends GameScreen
## Tap a jar to pop its top run onto the belt. The belt feeds matching boxes.
## Three candies close a box. Don't let the belt fill up with the wrong things.

enum { IN_JAR, FLYING, ON_BELT, TO_BOX, GONE }

const FLY_TIME := 0.36
const BOX_TIME := 0.24


class Candy:
	var color := 0
	var wrapped := false
	var mode := IN_JAR
	var slot := -1
	var box: Box
	var from := Vector2.ZERO
	var t := 0.0          # flight progress; negative = waiting its turn
	var pos := Vector2.ZERO
	var s := 1.0
	var hole := 0


class Jar:
	var candies: Array[Candy] = []
	var rect := Rect2()
	var off := 0.0
	var sq := 0.0


class Box:
	var color := -1
	var got := 0          # reserved, including candies mid-hop
	var landed := 0
	var slot := 0
	var off := 0.0
	var sq := 0.0
	var lid := 0.0
	var ready := false
	var alpha := 1.0


var jars: Array[Jar] = []
var boxes: Array[Box] = []      # one per open position, null when the queue is empty
var leaving: Array[Box] = []
var queue := PackedInt32Array()
var q := 0
var slots: Array[Candy] = []    # what each belt carrier holds (or null)
var loose: Array[Candy] = []    # everything not in a jar
var per_jar := 4
var stage: Stage
var _history: Array[Dictionary] = []
var _restart_state := {}
var _scroll := 0.0
var _speed := 1.0
var _pace := 1.0                # belt speed option
var _track := Rect2()
var _tr := 80.0                 # track corner radius
var _len := 1.0
var _cr := 26.0                 # candy radius
var _box_size := Vector2(180, 110)
var _box_y := 0.0
var _press_jar := -1
var _fill_vis := 0.0
var _combo := 0
var _combo_t := 0.0
var _time := 0.0
var _hint_jar := -1
var _hint_t := 0.0
var _thinking := false


class Stage:
	extends Control
	var game: Control

	func _gui_input(e: InputEvent) -> void:
		game._stage_input(e)

	func _draw() -> void:
		game._draw_stage(self)


func _setup() -> void:
	rule = "Tap a jar to send its top candies down the line."
	stage = Stage.new()
	stage.game = self
	play.add_child(stage)


func _start() -> void:
	_clear()
	_pace = rules().get("speed", 1.0)
	var d := await SweetGen.make(diff, rng(), self, rules())
	if not is_inside_tree():
		return
	var st: SweetGen.State = d.state
	var tubes: Array = []
	for i in st.tubes.size():
		var list: Array = []
		for k in st.tubes[i].size():
			list.append([st.tubes[i][k], d.wrapped[i][k] == 1])
		tubes.append(list)
	var empty: Array = []
	empty.resize(d.cap)
	empty.fill(-1)
	var bx: Array = []
	for c in st.open_c:
		bx.append([c, 0])
	_restart_state = {"tubes": tubes, "slots": empty, "boxes": bx, "q": st.q}
	queue = st.queue
	per_jar = 0
	for t in tubes:
		per_jar = maxi(per_jar, t.size())
	_restore(_restart_state)
	_layout_play()
	_enter()


func _state() -> Variant:
	return _snapshot()


func _resume(s: Variant) -> void:
	_restore(s)
	_enter()


func _undo_stack() -> Variant:
	return _history


func _options() -> Array[Dictionary]:
	return [
		Rules.row("wrapped", "Mystery candies", ["Auto", "None", "Some", "Lots", "All"], [null, 0.0, 0.2, 0.45, 1.0]),
		Rules.row("colors", "Colours", ["Auto", "3", "4", "5", "6", "7", "8"], [null, 3, 4, 5, 6, 7, 8]),
		Rules.row("tubes", "Jars", ["Auto", "3", "4", "5", "6", "8"], [null, 3, 4, 5, 6, 8]),
		Rules.row("open", "Open boxes", ["Auto", "2", "3"], [null, 2, 3]),
		Rules.row("belt", "Belt room", ["Tight", "Auto", "Roomy", "Huge"], [0, null, 2, 5], 1),
		Rules.row("speed", "Belt speed", ["Slow", "Normal", "Fast", "Frantic"], [0.6, 1.0, 1.5, 2.3], 1),
	]


func _describe(d: int) -> String:
	var p := tuned(SweetGen.params(d))
	return "%d colours, %d jars%s" % [p.colors, p.tubes, "" if p.wrapped == 0.0 else ", mystery candies"]


func _enter() -> void:
	for i in jars.size():
		jars[i].off = 500.0
		var t := create_tween()
		t.tween_interval(Fx.d(0.06 * i))
		t.tween_property(jars[i], "off", 0.0, Fx.d(0.55)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in boxes.size():
		if boxes[i]:
			_drop_box(boxes[i], 0.15 + i * 0.08)


func _clear() -> void:
	jars.clear()
	boxes.clear()
	leaving.clear()
	loose.clear()
	slots.clear()
	_history.clear()
	_hint_jar = -1


# --- snapshots ---------------------------------------------------------------

func _snapshot() -> Dictionary:
	var tubes: Array = []
	for j in jars:
		var list: Array = []
		for c in j.candies:
			list.append([c.color, c.wrapped])
		tubes.append(list)
	var sl: Array = []
	for c in slots:
		sl.append(c.color if c else -1)
	var bx: Array = []
	for b in boxes:
		bx.append([b.color, b.got] if b else [-1, 0])
	return {"tubes": tubes, "slots": sl, "boxes": bx, "q": q}


func _restore(d: Dictionary) -> void:
	jars.clear()
	boxes.clear()
	leaving.clear()
	loose.clear()
	slots.clear()
	_hint_jar = -1
	for list: Array in d.tubes:
		var j := Jar.new()
		for e: Array in list:
			var c := Candy.new()
			c.color = e[0]
			c.wrapped = e[1]
			j.candies.append(c)
		jars.append(j)
	for i in d.slots.size():
		var col: int = d.slots[i]
		if col < 0:
			slots.append(null)
			continue
		var c := Candy.new()
		c.color = col
		c.mode = ON_BELT
		c.slot = i
		slots.append(c)
		loose.append(c)
	for i in d.boxes.size():
		var e: Array = d.boxes[i]
		if e[0] < 0:
			boxes.append(null)
			continue
		var b := Box.new()
		b.color = e[0]
		b.got = e[1]
		b.landed = e[1]
		b.slot = i
		b.ready = true
		boxes.append(b)
	q = d.q
	_layout_play()
	for c in loose:
		c.pos = _slot_pos(c.slot)
	# a snapshot can catch a box whose last candy was still in the air
	for b: Box in boxes.duplicate():
		if b and b.got >= SweetGen.NEED:
			_close(b)


# --- layout ------------------------------------------------------------------

func _layout_play() -> void:
	stage.position = Vector2.ZERO
	stage.size = play.size
	if slots.is_empty():
		return
	var w := play.size.x
	var h := play.size.y
	var jar_gap := 18.0
	var nj := jars.size()
	var jw := minf(124.0, (w - jar_gap * (nj - 1)) / nj)
	var jar_h := clampf(h * 0.48, 230.0, 480.0)
	_cr = minf(jw * 0.37, (jar_h - 34.0) / (per_jar * 2.0 + 0.3))
	jar_h = _cr * 2.0 * per_jar + 44.0
	var bw := minf(206.0, (w - 24.0) / maxi(1, boxes.size()) - 12.0)
	_box_size = Vector2(bw, 108)
	var free := h - jar_h - 108.0 - 46.0 - 178.0
	var pad := clampf(free / 4.0, 8.0, 46.0)
	_box_y = 46.0 + pad + maxf(0.0, free - pad * 4.0) * 0.3
	var ty := _box_y + 108.0 + 22.0
	_track = Rect2(4, ty, w - 8, 178)
	_tr = 178.0 * 0.5 - 30.0
	var a := _track.size.x - 60.0 - 2.0 * _tr
	_len = 2.0 * a + TAU * _tr
	var x0 := (w - (jw * nj + jar_gap * (nj - 1))) * 0.5
	var jy := minf(h - jar_h - 4.0, ty + 178.0 + pad * 1.4 + 20.0)
	for i in nj:
		jars[i].rect = Rect2(x0 + i * (jw + jar_gap), jy, jw, jar_h)


func _path(s: float) -> Vector2:
	var r := _tr
	var a := _track.size.x - 60.0 - 2.0 * r
	var x0 := _track.position.x + 30.0 + r
	var top := _track.position.y + 30.0
	var bot := top + 2.0 * r
	s = fposmod(s, _len)
	if s < a:
		return Vector2(x0 + s, bot)
	s -= a
	if s < PI * r:
		return Vector2(x0 + a, top + r) + Vector2.from_angle(PI * 0.5 - s / r) * r
	s -= PI * r
	if s < a:
		return Vector2(x0 + a - s, top)
	s -= a
	return Vector2(x0, top + r) + Vector2.from_angle(-PI * 0.5 - s / r) * r


func _slot_pos(i: int, ahead := 0.0) -> Vector2:
	return _path(_scroll + ahead + i * _len / slots.size())


func _on_top(p: Vector2) -> bool:
	return absf(p.y - (_track.position.y + 30.0)) < 1.0


func _box_rect(b: Box) -> Rect2:
	var n := boxes.size()
	var gap := (play.size.x - n * _box_size.x) / (n + 1)
	return Rect2(Vector2(gap + b.slot * (_box_size.x + gap), _box_y + b.off), _box_size)


func _hole(b: Box, i: int) -> Vector2:
	var r := _box_rect(b)
	return Vector2(r.position.x + r.size.x * (0.5 + (i - 1) * 0.29), r.position.y + r.size.y * 0.56)


func _jar_pos(j: Jar, i: int) -> Vector2:
	return Vector2(j.rect.get_center().x, j.rect.end.y - 12.0 - _cr - i * _cr * 2.0 + j.off)


# --- play --------------------------------------------------------------------

func _stage_input(e: InputEvent) -> void:
	if over or not (e is InputEventMouseButton) or e.button_index != MOUSE_BUTTON_LEFT or not e.pressed:
		return
	for i in jars.size():
		if jars[i].rect.grow_individual(6, 40, 6, 30).has_point(e.position):
			tap_jar(i)
			return


func free_slots() -> int:
	return slots.count(null)


func tap_jar(i: int) -> void:
	var j := jars[i]
	if j.candies.is_empty():
		return
	if free_slots() == 0:
		Sfx.play("bad", 1.2)
		_squash(j, -0.1)
		toast("Belt is full, wait a moment")
		return
	_history.append(_snapshot())
	_hint_jar = -1
	var col: int = j.candies.back().color
	var k := 0
	while not j.candies.is_empty() and j.candies.back().color == col and free_slots() > 0:
		var c: Candy = j.candies.back()
		c.pos = _jar_pos(j, j.candies.size() - 1)
		j.candies.pop_back()
		c.wrapped = false
		c.mode = FLYING
		c.from = c.pos
		c.t = -k * 0.07
		c.slot = _nearest_free(Vector2(j.rect.get_center().x, _track.end.y - 30.0), k)
		slots[c.slot] = c
		loose.append(c)
		k += 1
	if not j.candies.is_empty():
		var top: Candy = j.candies.back()
		if top.wrapped:
			top.wrapped = false
			_pulse(top, 0.2)
	_squash(j, 0.14)
	Save.buzz()


func _nearest_free(p: Vector2, order: int) -> int:
	var best := -1
	var bd := INF
	var ahead := (FLY_TIME + order * 0.07) * _belt_speed()
	for i in slots.size():
		if slots[i] == null:
			var dist := _slot_pos(i, ahead).distance_squared_to(p)
			if dist < bd:
				bd = dist
				best = i
	return best


func _squash(o: Object, amt: float) -> void:
	o.sq = amt
	create_tween().tween_property(o, "sq", 0.0, Fx.d(0.45)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _pulse(c: Candy, from: float) -> void:
	c.s = from
	create_tween().tween_property(c, "s", 1.0, Fx.d(0.35)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _belt_speed() -> float:
	return _len / 6.2 * _speed * _pace


func _process(dt: float) -> void:
	super(dt)
	if slots.is_empty() or paused:
		return
	dt = minf(dt, 0.05)
	_time += dt
	_hint_t = maxf(0.0, _hint_t - dt)
	_combo_t -= dt
	if _combo_t <= 0.0:
		_combo = 0
	# nobody likes waiting: hurry when the player has nothing to tap
	var jars_empty := jars.all(func(j: Jar) -> bool: return j.candies.is_empty())
	var hurry := jars_empty or free_slots() == 0
	_speed = lerpf(_speed, 2.4 if hurry else 1.0, Fx.damp(5.0, dt))
	_scroll = fposmod(_scroll + _belt_speed() * dt, _len)
	var used := slots.size() - free_slots()
	_fill_vis = lerpf(_fill_vis, float(used) / slots.size(), Fx.damp(8.0, dt))

	for c in loose:
		match c.mode:
			FLYING:
				c.t += dt / Fx.d(FLY_TIME)
				if c.t <= 0.0:
					continue
				if c.t - dt / Fx.d(FLY_TIME) <= 0.0:
					Sfx.play("pop", randf_range(0.95, 1.1), -2.0)
				var k := minf(c.t, 1.0)
				var e := k * k * (3.0 - 2.0 * k)
				c.pos = c.from.lerp(_slot_pos(c.slot), e) - Vector2(0, sin(PI * k) * 70.0)
				if c.t >= 1.0:
					c.mode = ON_BELT
					_pulse(c, 0.75)
			ON_BELT:
				c.pos = _slot_pos(c.slot)
				_try_box(c)
			TO_BOX:
				c.t += dt / Fx.d(BOX_TIME)
				var k2 := minf(c.t, 1.0)
				c.pos = c.from.lerp(_hole(c.box, c.hole), k2) - Vector2(0, sin(PI * k2) * 46.0)
				if c.t >= 1.0:
					_land(c)
	loose = loose.filter(func(c: Candy) -> bool: return c.mode != GONE)
	if not over:
		_check_jam()
	if Fx.lively(loose.any(func(c: Candy) -> bool: return c.mode != ON_BELT)):
		stage.queue_redraw()


func _try_box(c: Candy) -> void:
	if not _on_top(c.pos):
		return
	var oc := PackedInt32Array()
	var on := PackedInt32Array()
	for b in boxes:
		oc.append(b.color if b and b.ready else -1)
		on.append(b.got if b else 0)
	var i := SweetGen.best_box(oc, on, c.color)
	if i == -1:
		return
	var b := boxes[i]
	if absf(c.pos.x - _box_rect(b).get_center().x) > 34.0:
		return
	c.mode = TO_BOX
	c.box = b
	c.hole = b.got
	b.got += 1
	c.from = c.pos
	c.t = 0.0
	slots[c.slot] = null
	c.slot = -1


func _land(c: Candy) -> void:
	c.mode = GONE
	var b := c.box
	b.landed += 1
	_squash(b, 0.1)
	_combo += 1
	_combo_t = 1.6
	Sfx.note(mini(_combo, 8) - 1, -3.0)
	Save.buzz(8)
	if b.landed == SweetGen.NEED:
		_close(b)


func _close(b: Box) -> void:
	b.ready = false
	var i := b.slot
	boxes[i] = null
	leaving.append(b)
	var t := create_tween()
	t.tween_property(b, "lid", 1.0, Fx.d(0.2)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void:
		Sfx.play("plop", 1.1)
		_squash(b, 0.16))
	t.tween_interval(Fx.d(0.16))
	t.tween_property(b, "off", -190.0, Fx.d(0.3)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(b, "alpha", 0.0, Fx.d(0.3))
	t.tween_callback(func() -> void: leaving.erase(b))
	if q < queue.size():
		var nb := Box.new()
		nb.color = queue[q]
		nb.slot = i
		boxes[i] = nb
		_drop_box(nb, 0.5)
	q += 1
	if boxes.all(func(x: Box) -> bool: return x == null):
		win(1.0)


func _drop_box(b: Box, delay: float) -> void:
	b.ready = false
	b.off = -60.0
	b.alpha = 0.0
	var t := create_tween()
	t.tween_interval(Fx.d(delay))
	t.tween_property(b, "off", 0.0, Fx.d(0.35)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(b, "alpha", 1.0, Fx.d(0.15))
	t.tween_callback(func() -> void: b.ready = true)


func _check_jam() -> void:
	if free_slots() > 0:
		return
	for c in loose:
		if c.mode != ON_BELT:
			return
	for b in boxes:
		if b and not b.ready:
			return
	if not leaving.is_empty():
		return
	for c in slots:
		for b in boxes:
			if b and b.color == c.color and b.got < SweetGen.NEED:
				return
	for j in jars:
		_squash(j, -0.08)
	lose("Belt jammed", "Nothing on the belt fits an open box.", not _history.is_empty())


func _on_undo() -> void:
	if _history.is_empty():
		Fx.shake(_tool_btns[0], 2.0)
		return
	_restore(_history.pop_back())
	for j in jars:
		_squash(j, -0.05)


func _on_restart() -> void:
	_history.clear()
	_restore(_restart_state)
	_enter()


func _on_hint() -> void:
	if _thinking:
		return
	_thinking = true
	var s := SweetGen.State.new()
	for j in jars:
		var t := PackedInt32Array()
		for c in j.candies:
			t.append(c.color)
		s.tubes.append(t)
	s.belt.resize(Pal.CANDY.size())
	for c in slots:
		if c:
			s.belt[c.color] += 1
			s.used += 1
	for b in boxes:
		s.open_c.append(b.color if b else -1)
		s.open_n.append(b.got if b else 0)
	s.queue = queue
	s.q = q
	var m := await SweetGen.solve(s, slots.size(), SweetGen.HINT_NODES, self)
	_thinking = false
	if not is_inside_tree() or over:
		return
	if m == -1:
		toast("No way through from here, try undo")
		return
	count_hint()
	_hint_jar = m
	_hint_t = 3.0
	_squash(jars[m], 0.18)
	Sfx.play("pop", 1.3)


# --- drawing -----------------------------------------------------------------

func _draw_stage(ci: Control) -> void:
	if slots.is_empty():
		return
	_draw_queue(ci)
	_draw_belt(ci)
	for b in boxes:
		if b:
			_draw_box(ci, b)
	for b in leaving:
		_draw_box(ci, b)
	for i in jars.size():
		_draw_jar(ci, jars[i], i == _hint_jar and _hint_t > 0.0)
	for c in loose:
		if c.mode == ON_BELT:
			Art.candy(ci, c.pos, minf(_cr, 27.0) * c.s, c.color)
	for c in loose:
		if c.mode == FLYING or c.mode == TO_BOX:
			var r := lerpf(_cr, minf(_cr, 27.0), clampf(c.t, 0.0, 1.0))
			var st := sin(clampf(c.t, 0.0, 1.0) * PI) * 0.12
			Art.candy(ci, c.pos, r, c.color, Vector2(1.0 - st, 1.0 + st))


func _draw_queue(ci: Control) -> void:
	var left := queue.size() - q
	var y := 18.0
	if left <= 0:
		return
	var shown := mini(left, 5)
	var x := play.size.x * 0.5 - (shown * 38.0 + 70.0) * 0.5
	ci.draw_string(Ui.BOLD, Vector2(x, y + 8), "Next", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Pal.MUTED)
	for i in shown:
		Art.candy(ci, Vector2(x + 84 + i * 38.0, y), 15.0 - i * 1.2, queue[q + i])
	if left > shown:
		ci.draw_string(Ui.BOLD, Vector2(x + 84 + shown * 38.0 - 10, y + 8), "+%d" % (left - shown), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Pal.MUTED)


func _draw_belt(ci: Control) -> void:
	var panic := clampf((_fill_vis - 0.7) / 0.3, 0.0, 1.0)
	var pulse := panic * (0.5 + 0.5 * sin(_time * 7.0))
	var rail := Color("6a6491").lerp(Pal.BAD, snappedf(pulse * 0.7, 0.05))
	var t := _track
	Ui.rrect(ci, Rect2(t.position + Vector2(0, 7), t.size), Color("3d3963"), t.size.y * 0.5)
	Ui.rrect(ci, t, rail, t.size.y * 0.5)
	Ui.rrect(ci, t.grow(-7), Color("4d4876"), t.size.y * 0.5 - 7)
	Ui.rrect(ci, t.grow(-53), rail, t.size.y * 0.5 - 53)
	Ui.rrect(ci, t.grow(-59), info.bg, t.size.y * 0.5 - 59)
	# tread marks between carriers
	var treads := slots.size() * 4
	for i in treads:
		if i % 4 != 0:
			Art.circle(ci, _path(_scroll + i * _len / treads), 3.2, Color("645e92"))
	for i in slots.size():
		var p := _slot_pos(i)
		Art.circle(ci, p, 21.0, Color("3d3963"))
		Art.circle(ci, p, 17.0, Color("5b558a"))
	var used := slots.size() - free_slots()
	var txt := "%d / %d" % [used, slots.size()]
	Ui.text_centered(ci, Ui.BOLD, txt, t.get_center(), 30 + int(pulse * 4), Pal.INK.lerp(Pal.BAD, panic))


func _draw_box(ci: Control, b: Box) -> void:
	var r := _box_rect(b)
	var sc := Vector2(1.0 + b.sq, 1.0 - b.sq)
	var col := Pal.CANDY[b.color]
	ci.draw_set_transform(r.get_center() - r.get_center() * sc, 0.0, sc)
	ci.draw_style_box(Ui.box(Color(col.darkened(0.25), b.alpha), 26), Rect2(r.position + Vector2(0, 7), r.size))
	ci.draw_style_box(Ui.box(Color(col.lightened(0.62), b.alpha), 26), r)
	ci.draw_style_box(Ui.box(Color(col, b.alpha), 12), Rect2(r.position + Vector2(r.size.x * 0.2, 0), Vector2(r.size.x * 0.6, 12)))
	for i in SweetGen.NEED:
		var h := _hole(b, i)
		ci.draw_set_transform(r.get_center() - r.get_center() * sc, 0.0, sc)
		if i < b.landed:
			Art.candy(ci, h, 25, b.color)
		else:
			Art.circle(ci, h, 25, Color(col.lightened(0.32), b.alpha))
			Art.glyph(ci, h, 24, b.color, Color(col.darkened(0.08), b.alpha))
	ci.draw_set_transform(r.get_center() - r.get_center() * sc, 0.0, sc)
	if b.lid > 0.01:
		var lh := r.size.y * b.lid
		ci.draw_style_box(Ui.box(Color(col, b.alpha), 26), Rect2(r.position, Vector2(r.size.x, lh)))
		if b.lid > 0.7:
			Icons.draw(ci, "check", r.get_center(), 46, Color(1, 1, 1, b.alpha))
	ci.draw_set_transform(Vector2.ZERO)


func _draw_jar(ci: Control, j: Jar, hinted: bool) -> void:
	var r := Rect2(j.rect.position + Vector2(0, j.off), j.rect.size)
	if hinted:
		r.position.y -= absf(sin(_time * 5.0)) * 12.0
	var pivot := Vector2(r.get_center().x, r.end.y)
	var sc := Vector2(1.0 + j.sq, 1.0 - j.sq)
	var xf := Transform2D(0.0, sc, 0.0, pivot - pivot * sc)
	ci.draw_set_transform_matrix(xf)
	var rad := r.size.x * 0.3
	Art.ellipse(ci, Vector2(pivot.x, r.end.y + 4), r.size.x * 0.46, 9, Color(Pal.INK, 0.08), xf)
	Ui.rrect(ci, r, Color(1, 1, 1, 0.8), rad)
	for i in j.candies.size():
		var c := j.candies[i]
		c.pos = _jar_pos(j, i)
		var p := xf * c.pos
		if hinted:
			p.y += r.position.y - j.rect.position.y - j.off
		Art.candy(ci, p, _cr * 0.96 * c.s, -1 if c.wrapped else c.color)
		ci.draw_set_transform_matrix(xf)
	var s := Ui.box(Color.WHITE, rad)
	s.draw_center = false
	s.set_border_width_all(4)
	s.border_color = accent if hinted else Color("e6cfcb")
	ci.draw_style_box(s, r)
	Ui.rrect(ci, Rect2(r.position.x - 3, r.position.y - 8, r.size.x + 6, 22), accent if hinted else Color("f3ddd9"), 11)
	ci.draw_line(Vector2(r.position.x + 13, r.position.y + 34), Vector2(r.position.x + 13, r.position.y + r.size.y * 0.45), Color(1, 1, 1, 0.85), 6.0, true)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
