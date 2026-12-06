extends GameScreen
## Every jar hangs off one looping belt. Tap a jar to pop its top run onto the belt; a
## candy only drops into a jar that's empty or has its own colour on top. Four of a
## colour seals a jar.

enum { IN_JAR, PENDING, UP, BELT, DOWN }

const FULL := LoopGen.FULL
const UP_TIME := 0.34
const DOWN_TIME := 0.24
const BAND := 30.0              # half the belt's width
const STEP := 58.0              # most that belt positions are apart
const WINDOW: Array[int] = [0, -1, 1, 2]  # belt positions a run may use around its jar's mouth


class Candy:
	var color := 0
	var wrapped := false
	var mode := IN_JAR
	var slot := -1
	var jar: Jar                 # PENDING: leaving it. DOWN: going into it
	var skip: Jar                # just left this one, don't fall straight back in
	var from := Vector2.ZERO
	var t := 0.0
	var pos := Vector2.ZERO
	var s := 1.0
	var sq := 0.0


class Jar:
	var candies: Array[Candy] = []
	var rect := Rect2()
	var mouth := 0.0             # distance along the belt
	var off := 0.0
	var sq := 0.0
	var sealed := false
	var cork := 0.0
	var glow := 0.0


var jars: Array[Jar] = []        # in the order the belt passes them
var loose: Array[Candy] = []     # everything not resting in a jar
var slots: Array[Candy] = []     # what each belt position holds (or null)
var cap := 5
var colors := 3
var stage: Stage
var _history: Array[Dictionary] = []
var _restart_state := {}
var _scroll := 0.0
var _speed := 1.0
var _pace := 1.0                # belt speed option
var _idle := 0.0
var _len := 1.0
var _box := Rect2()              # centreline of the belt
var _cr := 34.0
var _time := 0.0
var _fill := 0.0
var _combo := 0
var _combo_t := 0.0
var _plan := {}
var _hint_jar := -1
var _hint_want := -1
var _hint_t := 0.0
var _thinking := false

const CORNER := 56.0


class Stage:
	extends Control
	var game: Control

	func _gui_input(e: InputEvent) -> void:
		game._stage_input(e)

	func _draw() -> void:
		game._draw_stage(self)


func _setup() -> void:
	rule = "Candy drops into empty jars, or onto its own colour."
	stage = Stage.new()
	stage.game = self
	play.add_child(stage)


func _start() -> void:
	jars.clear()
	loose.clear()
	slots.clear()
	_history.clear()
	_plan = {}
	_hint_jar = -1
	_pace = rules().get("speed", 1.0)
	var d := await LoopGen.make(diff, rng(), self, rules())
	if not is_inside_tree():
		return
	var st: LoopGen.State = d.state
	cap = d.cap
	colors = st.belt.size()
	var list: Array = []
	for j in st.jars.size():
		var one: Array = []
		for k in st.jars[j].size():
			one.append([st.jars[j][k], d.hidden[j][k] == 1])
		list.append(one)
	_restart_state = {"jars": list, "belt": [], "scroll": 0.0}
	_restore(_restart_state)
	_enter()


func _options() -> Array[Dictionary]:
	return [
		Rules.row("hidden", "Mystery candies", ["Auto", "None", "Some", "Lots", "All"], [null, 0.0, 0.25, 0.55, 1.0]),
		Rules.row("colors", "Colours", ["Auto", "3", "4", "5", "6", "7", "8"], [null, 3, 4, 5, 6, 7, 8]),
		Rules.row("spare", "Spare jars", ["Auto", "0", "1", "2"], [null, 0, 1, 2]),
		Rules.row("belt", "Belt room", ["Tight", "Auto", "Roomy", "Huge"], [0, null, 3, 6], 1),
		Rules.row("speed", "Belt speed", ["Slow", "Normal", "Fast"], [0.6, 1.0, 1.5], 1),
	]


func _describe(d: int) -> String:
	var p := tuned(LoopGen.params(d))
	return "%d colours%s%s" % [p.colors, ["", ", a spare jar", ", two spare jars"][p.spare], "" if p.hidden == 0.0 else ", mystery candies"]


func _enter() -> void:
	for i in jars.size():
		jars[i].off = 700.0
		var t := create_tween()
		t.tween_interval(Fx.d(0.05 * i))
		t.tween_property(jars[i], "off", 0.0, Fx.d(0.55)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- snapshots ---------------------------------------------------------------

func _snapshot() -> Dictionary:
	var list: Array = []
	for j in jars:
		var one: Array = []
		for c in j.candies:
			one.append([c.color, c.wrapped])
		list.append(one)
	var belt: Array = []
	var taken := {}
	for i in slots.size():
		if slots[i]:
			taken[i] = true
			belt.append([i, slots[i].color])
	for c in loose:
		if c.mode != PENDING:
			continue
		var i := posmod(roundi((c.jar.mouth - _scroll) / _step()), slots.size())
		while taken.has(i):
			i = (i + 1) % slots.size()
		taken[i] = true
		belt.append([i, c.color])
	return {"jars": list, "belt": belt, "scroll": _scroll}


func _restore(d: Dictionary) -> void:
	jars.clear()
	loose.clear()
	slots.clear()
	_hint_jar = -1
	for one: Array in d.jars:
		var j := Jar.new()
		for e: Array in one:
			var c := Candy.new()
			c.color = e[0]
			c.wrapped = e[1]
			j.candies.append(c)
		jars.append(j)
	_layout_play()
	_scroll = d.scroll
	for e: Array in d.belt:
		var c := Candy.new()
		c.color = e[1]
		c.mode = BELT
		c.slot = e[0] % slots.size()
		slots[c.slot] = c
		loose.append(c)
	for j in jars:
		if _complete(j):
			j.sealed = true
			j.cork = 1.0


func _state() -> Variant:
	return _snapshot()


func _resume(s: Variant) -> void:
	_restore(s)
	_enter()


# --- layout ------------------------------------------------------------------

func _layout_play() -> void:
	stage.position = Vector2.ZERO
	stage.size = play.size
	if jars.is_empty():
		return
	var w := play.size.x
	var h := play.size.y
	var n1 := floori(jars.size() / 2.0)
	var n2 := jars.size() - n1
	var jw := minf(118.0, (w - 180.0) / maxi(n1, n2) - 14.0)
	_cr = minf(jw * 0.37, ((h - 270.0) * 0.5 - 40.0) / (FULL * 2.0))
	var jh := _cr * 2.0 * FULL + 40.0
	var total := 58.0 + (BAND * 2.0 + 24.0 + jh) * 2.0 + 22.0
	var top := 58.0 + clampf((h - total) * 0.4, 0.0, 70.0)
	_box = Rect2(BAND + 4.0, top + BAND, w - BAND * 2.0 - 8.0, BAND * 2.0 + 24.0 + jh + 22.0)
	var a := _box.size.x - 2.0 * CORNER
	var b := _box.size.y - 2.0 * CORNER
	_len = 2.0 * (a + b) + TAU * CORNER
	var n := ceili(_len / STEP / 3.0) * 3 # every third one wears an arrow
	if slots.size() != n: # only a resize mid-round changes this
		var old := slots.duplicate()
		slots.clear()
		slots.resize(n)
		for c in old:
			if c:
				while slots[c.slot % n] != null:
					c.slot += 1
				c.slot = c.slot % n
				slots[c.slot] = c
	for i in jars.size():
		var row2 := i >= n1
		var k := i if not row2 else i - n1
		var m := n2 if row2 else n1
		var gap := minf(200.0, a / m)
		var x := w * 0.5 + (k - (m - 1) * 0.5) * gap * (-1.0 if row2 else 1.0)
		var y := _box.end.y if row2 else _box.position.y
		jars[i].rect = Rect2(x - jw * 0.5, y + BAND + 22.0, jw, jh)
		var along := x - (_box.position.x + CORNER)
		jars[i].mouth = along if not row2 else a + b + PI * CORNER + (a - along)


func _step() -> float:
	return _len / maxi(1, slots.size())


func _path(s: float) -> Vector2:
	var r := CORNER
	var a := _box.size.x - 2.0 * r
	var b := _box.size.y - 2.0 * r
	var q := PI * 0.5 * r
	s = fposmod(s, _len)
	if s < a:
		return _box.position + Vector2(r + s, 0)
	s -= a
	if s < q:
		return Vector2(_box.end.x - r, _box.position.y + r) + Vector2.from_angle(-PI * 0.5 + s / r) * r
	s -= q
	if s < b:
		return Vector2(_box.end.x, _box.position.y + r + s)
	s -= b
	if s < q:
		return _box.end - Vector2(r, r) + Vector2.from_angle(s / r) * r
	s -= q
	if s < a:
		return Vector2(_box.end.x - r - s, _box.end.y)
	s -= a
	if s < q:
		return Vector2(_box.position.x + r, _box.end.y - r) + Vector2.from_angle(PI * 0.5 + s / r) * r
	s -= q
	if s < b:
		return Vector2(_box.position.x, _box.end.y - r - s)
	s -= b
	return _box.position + Vector2(r, r) + Vector2.from_angle(PI + s / r) * r


func _slot_s(i: int) -> float:
	return _scroll + i * _step()


## How far past a point on the belt a slot is: -len/2..len/2.
func _past(slot_s: float, mouth: float) -> float:
	return fposmod(slot_s - mouth + _len * 0.5, _len) - _len * 0.5


func _jar_pos(j: Jar, i: int) -> Vector2:
	return Vector2(j.rect.get_center().x, j.rect.end.y - 12.0 - _cr - i * _cr * 2.0 + j.off)


# --- play --------------------------------------------------------------------

func _stage_input(e: InputEvent) -> void:
	if over or not (e is InputEventMouseButton) or e.button_index != MOUSE_BUTTON_LEFT or not e.pressed:
		return
	for i in jars.size():
		if jars[i].rect.grow_individual(8, 56, 8, 14).has_point(e.position):
			tap_jar(i)
			return


## Candies on the belt or on their way to it.
func used() -> int:
	var n := 0
	for c in loose:
		if c.mode != DOWN:
			n += 1
	return n


func _accepts(j: Jar, color: int) -> bool:
	for c in loose:
		if c.mode == PENDING and c.jar == j:
			return false
	return j.candies.is_empty() or (j.candies.size() < FULL and j.candies.back().color == color)


func _complete(j: Jar) -> bool:
	if j.candies.size() < FULL:
		return false
	for c in j.candies:
		if c.mode != IN_JAR or c.color != j.candies[0].color:
			return false
	return true


func tap_jar(i: int) -> void:
	var j := jars[i]
	if j.sealed or j.candies.is_empty():
		if j.sealed:
			_squash(j, 0.06)
			Sfx.play("clink", 1.2, -8.0)
		return
	for c in j.candies:
		if c.mode == DOWN:
			return # let it land
	if used() >= cap:
		Sfx.play("bad", 1.2)
		_squash(j, -0.1)
		toast("The belt is full")
		return
	_history.append(_snapshot())
	_hint_jar = -1
	_idle = 0.0
	var col: int = j.candies.back().color
	while not j.candies.is_empty() and j.candies.back().color == col and used() < cap:
		var c: Candy = j.candies.back()
		c.pos = _jar_pos(j, j.candies.size() - 1)
		j.candies.pop_back()
		c.wrapped = false
		c.mode = PENDING
		c.jar = j
		c.skip = j
		c.from = c.pos
		loose.append(c)
	if not j.candies.is_empty() and j.candies.back().wrapped:
		j.candies.back().wrapped = false
		_pulse(j.candies.back(), 0.2)
	_squash(j, 0.14)
	Save.buzz()


func _squash(o: Object, amt: float) -> void:
	o.sq = amt
	create_tween().tween_property(o, "sq", 0.0, Fx.d(0.45)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _pulse(c: Candy, from: float) -> void:
	c.s = from
	create_tween().tween_property(c, "s", 1.0, Fx.d(0.35)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _belt_speed() -> float:
	return 300.0 * _speed * _pace


func _process(dt: float) -> void:
	super(dt)
	if slots.is_empty() or paused:
		return
	dt = minf(dt, 0.05)
	_time += dt
	_idle += dt
	_hint_t = maxf(0.0, _hint_t - dt)
	_combo_t -= dt
	if _combo_t <= 0.0:
		_combo = 0
	# if something already has a home, don't make anyone wait for it
	var hurry := (_idle > 0.9 or _thinking) and _homebound() and not _launching()
	_speed = lerpf(_speed, 2.1 if hurry else 1.0, Fx.damp(5.0 if hurry else 14.0, dt))
	var move := _belt_speed() * dt
	_scroll = fposmod(_scroll + move, _len)
	_fill = lerpf(_fill, float(used()) / cap, Fx.damp(8.0, dt))
	for c: Candy in loose.duplicate():
		match c.mode:
			PENDING:
				_try_launch(c)
			UP:
				c.t += dt / Fx.d(UP_TIME)
				var k := minf(c.t, 1.0)
				c.pos = c.from.lerp(_path(_slot_s(c.slot)), k * k * (3.0 - 2.0 * k)) - Vector2(0, sin(PI * k) * 46.0)
				if c.t >= 1.0:
					c.mode = BELT
					_pulse(c, 0.75)
			BELT:
				c.pos = _path(_slot_s(c.slot))
				_try_drop(c, move)
			DOWN:
				c.t += dt / Fx.d(DOWN_TIME)
				var k2 := minf(c.t, 1.0)
				var to := _jar_pos(c.jar, c.jar.candies.find(c))
				c.pos = Vector2(lerpf(c.from.x, to.x, minf(1.0, k2 * 1.6)), lerpf(c.from.y, to.y, k2 * k2))
				if c.t >= 1.0:
					_land(c)
	if not over:
		_check_jam()
	stage.queue_redraw()


## Hop onto a free belt position close enough to the mouth that no other jar gets skipped.
func _try_launch(c: Candy) -> void:
	if _speed > 1.2:
		return # it's just slowing down from a hurry
	var at := floori((c.jar.mouth - _scroll - Fx.d(UP_TIME) * _belt_speed()) / _step())
	for w in WINDOW:
		var i := posmod(at + w, slots.size())
		if slots[i] == null:
			slots[i] = c
			c.slot = i
			c.mode = UP
			c.t = 0.0
			c.from = c.pos
			Sfx.play("pop", randf_range(0.95, 1.1), -2.0)
			return


func _try_drop(c: Candy, move: float) -> void:
	var s := _slot_s(c.slot)
	if c.skip and _past(s, c.skip.mouth) > 8.0:
		c.skip = null
	for j in jars:
		var d := _past(s, j.mouth)
		if d < 0.0 or d - move >= 0.0 or j == c.skip or j.sealed or not _accepts(j, c.color):
			continue
		slots[c.slot] = null
		c.slot = -1
		c.mode = DOWN
		c.jar = j
		c.from = c.pos
		c.t = 0.0
		j.candies.append(c)
		return


func _land(c: Candy) -> void:
	c.mode = IN_JAR
	loose.erase(c)
	var j := c.jar
	c.jar = null # jars point at their candies; don't point back
	c.skip = null
	_squash(j, 0.07)
	_squash(c, 0.25)
	_combo += 1
	_combo_t = 1.4
	Sfx.note(mini(_combo, 8) - 1, -5.0)
	Save.buzz(8)
	if not _complete(j):
		return
	j.sealed = true
	j.glow = 1.0
	var t := create_tween()
	t.tween_property(j, "cork", 1.0, Fx.d(0.28)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void:
		Sfx.play("plop", 1.1)
		_squash(j, 0.16))
	t.parallel().tween_property(j, "glow", 0.0, Fx.d(0.9))
	Save.buzz(20)
	Confetti.burst(self, play.position + Vector2(j.rect.get_center().x, j.rect.position.y), [Pal.CANDY[c.color], Pal.CANDY[c.color].lightened(0.4), Color.WHITE], 14, 520.0)
	if loose.is_empty() and jars.all(func(x: Jar) -> bool: return x.sealed or x.candies.is_empty()):
		win(1.0)


## Is anything on the belt certain of a home right now?
func _homebound() -> bool:
	for c in loose:
		if c.mode != BELT:
			return true
		for j in jars:
			if not j.sealed and _accepts(j, c.color):
				return true
	return false


func _launching() -> bool:
	for c in loose:
		if c.mode == PENDING or c.mode == UP:
			return true
	return false


func settled() -> bool:
	return not _homebound()


func _check_jam() -> void:
	if used() < cap or _homebound():
		return
	for j in jars:
		_squash(j, -0.08)
	lose("Belt jammed", "Nothing on the belt has a jar to go to.", not _history.is_empty())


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


func _logic() -> LoopGen.State:
	var s := LoopGen.State.new()
	s.belt.resize(colors)
	for j in jars:
		var t := PackedInt32Array()
		for c in j.candies:
			t.append(c.color)
		s.jars.append(t)
	for c in loose:
		if c.mode != DOWN:
			s.belt[c.color] += 1
			s.used += 1
	return s


func _on_hint() -> void:
	if _thinking:
		return
	_thinking = true
	var moves := _history.size()
	var waited := 0.0
	while not settled() and waited < 12.0: # it speeds up meanwhile
		await get_tree().process_frame
		if not is_inside_tree() or over:
			_thinking = false
			return
		waited += get_process_delta_time()
	var st := _logic()
	if not _plan.has(st.key()):
		_plan = await LoopGen.solve(st, cap, LoopGen.HINT_NODES, self)
	_thinking = false
	if not is_inside_tree() or over or _history.size() != moves:
		return
	if not _plan.has(st.key()):
		toast("No way through from here, try undo")
		return
	count_hint()
	_hint_jar = _plan[st.key()][0]
	_hint_want = _plan[st.key()][1]
	_hint_t = 6.0 if _hint_want >= 0 else 3.0
	if _hint_want >= 0:
		toast("Tap just before that colour comes round", 2.4)
	_squash(jars[_hint_jar], 0.18)
	Sfx.play("pop", 1.3)


# --- drawing -----------------------------------------------------------------

func _draw_stage(ci: Control) -> void:
	if slots.is_empty():
		return
	_draw_gauge(ci)
	_draw_belt(ci)
	for i in jars.size():
		_draw_jar(ci, jars[i], i == _hint_jar and _hint_t > 0.0)
	for c in loose:
		if c.mode == BELT:
			Art.candy(ci, c.pos, 27.0 * c.s, c.color)
	for c in loose:
		if c.mode == PENDING:
			Art.candy(ci, c.pos - Vector2(0, 6.0), _cr * 0.96, c.color)
		elif c.mode == UP or c.mode == DOWN:
			var k := clampf(c.t, 0.0, 1.0)
			var r := lerpf(_cr * 0.96, 27.0, k if c.mode == UP else 1.0 - k)
			var st := sin(k * PI) * 0.12
			Art.candy(ci, c.pos, r, c.color, Vector2(1.0 - st, 1.0 + st))
	for i in jars.size():
		_draw_front(ci, jars[i], i == _hint_jar and _hint_t > 0.0)


## One pip per candy the belt can carry.
func _draw_gauge(ci: Control) -> void:
	var y := 24.0
	var gap := minf(44.0, 420.0 / cap)
	var r := gap * 0.4
	var panic := clampf((_fill - 0.7) / 0.3, 0.0, 1.0) * (0.6 + 0.4 * sin(_time * 7.0))
	var w := gap * cap + 92.0
	var x := play.size.x * 0.5 - w * 0.5
	Ui.rrect(ci, Rect2(x - 24, y - 24, w + 48, 48), Color.WHITE.lerp(Color("ffd9dd"), snappedf(panic, 0.1)), 24)
	ci.draw_string(Ui.BOLD, Vector2(x, y + 9), "Belt", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Pal.INK.lerp(Pal.BAD, panic))
	var i := 0
	for c in loose:
		if c.mode != DOWN and i < cap:
			Art.candy(ci, Vector2(x + 92 + gap * (i + 0.5), y), r, c.color)
			i += 1
	while i < cap:
		ci.draw_arc(Vector2(x + 92 + gap * (i + 0.5), y), r - 2.0, 0, TAU, 24, Color("b9dfe2"), 3.5, true)
		i += 1


func _draw_belt(ci: Control) -> void:
	var panic := clampf((_fill - 0.75) / 0.25, 0.0, 1.0) * (0.5 + 0.5 * sin(_time * 7.0))
	var rail := Color("6a6491").lerp(Pal.BAD, snappedf(panic * 0.7, 0.05))
	var under := _box
	under.position.y += 7.0
	Ui.rrect(ci, _box, Color(1, 1, 1, 0.55), CORNER)
	_ring(ci, under, BAND, Color("3d3963"))
	_ring(ci, _box, BAND, rail)
	_ring(ci, _box, BAND - 7.0, Color("4d4876"))
	for i in slots.size():
		var s := _slot_s(i)
		var p := _path(s)
		if i % 3 == 0:
			var f := (_path(s + 4.0) - p).normalized()
			var n := f.orthogonal()
			ci.draw_polyline(PackedVector2Array([p - f * 5.0 + n * 9.0, p + f * 5.0, p - f * 5.0 - n * 9.0]), Color("7d77b0"), 5.0, true)
		else:
			Art.circle(ci, p, 4.0, Color("645e92"))
	# chutes: where each jar meets the belt
	for j in jars:
		var m := Vector2(j.rect.get_center().x, j.rect.position.y - 22.0 - BAND)
		var lip := Rect2(m.x - 25.0, m.y + BAND - 9.0, 50.0, 12.0)
		Ui.rrect(ci, lip, Color("3d3963"), 6)


func _ring(ci: Control, r: Rect2, half: float, col: Color) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(col, 0.0)
	s.draw_center = false
	s.border_color = col
	s.set_border_width_all(int(half * 2.0))
	s.set_corner_radius_all(int(CORNER + half))
	s.corner_detail = 16
	ci.draw_style_box(s, r.grow(half))


func _jar_xf(j: Jar) -> Transform2D:
	var pivot := Vector2(j.rect.get_center().x, j.rect.end.y + j.off)
	var sc := Vector2(1.0 + j.sq, 1.0 - j.sq)
	return Transform2D(0.0, sc, 0.0, pivot - pivot * sc)


func _draw_jar(ci: Control, j: Jar, hinted: bool) -> void:
	var r := Rect2(j.rect.position + Vector2(0, j.off), j.rect.size)
	var xf := _jar_xf(j)
	ci.draw_set_transform_matrix(xf)
	var rad := r.size.x * 0.3
	Art.ellipse(ci, Vector2(r.get_center().x, r.end.y + 4), r.size.x * 0.46, 9, Color(Pal.INK, 0.08), xf)
	var body := Color(1, 1, 1, 0.85)
	if j.sealed:
		body = Color.WHITE.lerp(Pal.CANDY[j.candies[0].color], 0.28 + 0.5 * snappedf(j.glow, 0.1))
	Ui.rrect(ci, r, body, rad)
	for i in j.candies.size():
		var c := j.candies[i]
		if c.mode != IN_JAR:
			continue
		c.pos = _jar_pos(j, i)
		Art.candy(ci, xf * c.pos, _cr * 0.96 * c.s, -1 if c.wrapped else c.color, Vector2(1.0 + c.sq, 1.0 - c.sq))
		ci.draw_set_transform_matrix(xf)
	if hinted:
		Ui.rrect(ci, r.grow(5), Color(accent, 0.18 + 0.12 * sin(_time * 8.0)), rad)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## Glass outline, rim, cork: drawn over anything flying past.
func _draw_front(ci: Control, j: Jar, hinted: bool) -> void:
	var r := Rect2(j.rect.position + Vector2(0, j.off), j.rect.size)
	ci.draw_set_transform_matrix(_jar_xf(j))
	var s := Ui.box(Color.WHITE, r.size.x * 0.3)
	s.draw_center = false
	s.set_border_width_all(4)
	s.border_color = accent if hinted else Color("c3e2e5")
	ci.draw_style_box(s, r)
	Ui.rrect(ci, Rect2(r.position.x - 3, r.position.y - 6, r.size.x + 6, 20), accent if hinted else Color("cfe9eb"), 10)
	ci.draw_line(Vector2(r.position.x + 13, r.position.y + 34), Vector2(r.position.x + 13, r.position.y + r.size.y * 0.45), Color(1, 1, 1, 0.85), 6.0, true)
	if j.cork > 0.01:
		var col := Pal.CANDY[j.candies[0].color] if not j.candies.is_empty() else accent
		var y := r.position.y - 22.0 - (1.0 - j.cork) * 30.0
		Ui.rrect(ci, Rect2(r.position.x + 8, y, r.size.x - 16, 26), Color(col.darkened(0.22), clampf(j.cork, 0, 1)), 9)
		Ui.rrect(ci, Rect2(r.position.x + 8, y, r.size.x - 16, 20), Color(col, clampf(j.cork, 0, 1)), 9)
		Icons.draw(ci, "check", Vector2(r.get_center().x, y + 10.0), 18.0, Color(1, 1, 1, clampf(j.cork, 0, 1)))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	if hinted:
		var p := Vector2(r.get_center().x, r.end.y - 40.0 - absf(sin(_time * 5.0)) * 12.0)
		if _hint_want >= 0:
			p.y = r.get_center().y
			Art.circle(ci, p, 34.0, Color.WHITE)
			Art.candy(ci, p, 25.0, _hint_want)
		else:
			Icons.draw(ci, "hint", p, 46.0, accent.darkened(0.2))
