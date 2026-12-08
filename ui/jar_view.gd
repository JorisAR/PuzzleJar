class_name JarView
extends Control
## The marble jar. Physics is a tiny position-based solver: cheap, stable, and it
## lives in local space so the jar can be tweened freely.

class Marble:
	var p: Vector2
	var v: Vector2
	var c: Color
	var rot := 0.0
	var delay := 0.0

var radius := 22.0
var interactive := true
var lid_open := 0.0:
	set(v):
		lid_open = v
		queue_redraw()
var _m: Array[Marble] = []
var _quiet := 0.0
var _inner := Rect2(0, 0, 100, 100)
var _corner := 60.0
var _last_clink := 0.0
var _rest_g := Vector2.ZERO     # gravity when the marbles last settled


func _ready() -> void:
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var w := minf(size.x, size.y * 0.92)
	if w < 10.0:
		return
	var pad := w * 0.045
	_inner = Rect2((size.x - w) * 0.5 + pad, size.y * 0.16, w - pad * 2.0, size.y * 0.84 - pad * 2.0)
	_corner = w * 0.2
	# sized so JAR_CAP marbles fill most of the glass
	radius = sqrt(_inner.size.x * _inner.size.y * 0.56 / (Save.JAR_CAP * PI))
	for m in _m:
		m.p = m.p.clamp(Vector2(_inner.position.x, -1e5), _inner.end)
	wake()


func set_marbles(list: Array, drop := true) -> void:
	_m.clear()
	var per := maxi(1, int(_inner.size.x / (radius * 2.15)))
	for i in mini(list.size(), Save.JAR_CAP):
		var m := _new_marble(int(list[i]))
		if drop:
			m.delay = 0.15 + i * 0.035
		else:
			m.p = Vector2(_inner.position.x + radius * (1.1 + 2.1 * (i % per)) + randf(),
				_inner.end.y - radius * (1.0 + 2.0 * floorf(float(i) / per)))
			m.v = Vector2.ZERO
		_m.append(m)
	if not drop:
		for i in 70:
			_step(1.0 / 90.0, Vector2(0, 2400), true)
		for m in _m:
			m.v = Vector2.ZERO
	wake()


func drop_one(game_idx: int) -> void:
	_m.append(_new_marble(game_idx))
	wake()


func _new_marble(idx: int) -> Marble:
	var m := Marble.new()
	m.c = Games.LIST[clampi(idx, 0, Games.LIST.size() - 1)].color
	m.p = Vector2(_inner.get_center().x + randf_range(-1, 1) * radius, -radius * 3.0)
	m.v = Vector2(randf_range(-160, 160), 200)
	m.rot = randf() * TAU
	return m


func wake() -> void:
	_quiet = 0.0
	set_process(true)
	queue_redraw()


func shake() -> void:
	for m in _m:
		m.v += Vector2(randf_range(-520, 520), randf_range(-1250, -500))
	wake()
	pivot_offset = Vector2(size.x * 0.5, size.y)
	var t := create_tween()
	for a: float in [0.05, -0.04, 0.025, -0.012, 0.0]:
		t.tween_property(self, "rotation", a, Fx.d(0.09)).set_trans(Tween.TRANS_SINE)
	Sfx.play("clink", randf_range(0.8, 1.2))
	Save.buzz(18)


func _gui_input(e: InputEvent) -> void:
	if interactive and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		shake()


func _process(dt: float) -> void:
	dt = minf(dt, 1.0 / 30.0)
	var g := Vector2(0, 2400)
	var acc := Input.get_accelerometer()
	if acc.length() > 3.0:
		g = Vector2(acc.x, -acc.y).normalized() * 2400.0
	_last_clink += dt
	# Phones always report some tilt, so "quiet" means settled and the tilt hasn't moved.
	if _quiet > 0.6:
		if g.distance_to(_rest_g) < 220.0:
			return
		_quiet = 0.0
	if not get_viewport_rect().intersects(get_global_rect()):
		return
	var moving := false
	for m in _m:
		if m.delay > 0.0:
			m.delay = maxf(0.0, m.delay - dt)
			moving = true
	_step(dt * 0.5, g)
	_step(dt * 0.5, g)
	for m in _m:
		if m.v.length_squared() > 900.0:
			moving = true
			break
	_quiet = 0.0 if moving else _quiet + dt
	_rest_g = g
	queue_redraw()
	if _quiet > 0.6 and acc == Vector3.ZERO:
		set_process(false)


func _step(h: float, g: Vector2, silent := false) -> void:
	if h <= 0.0:
		return
	var n := _m.size()
	var old := PackedVector2Array()
	old.resize(n)
	for i in n:
		var m := _m[i]
		old[i] = m.p
		if m.delay <= 0.0:
			m.v += g * h
			m.p += m.v * h
	var d2 := radius * 2.0
	var lo := _inner.position.x + radius + 0.5
	var hi := _inner.end.x - radius - 0.5
	for it in 3:
		for i in n:
			var a := _m[i]
			if a.delay > 0.0:
				continue
			for j in range(i + 1, n):
				var b := _m[j]
				if b.delay > 0.0:
					continue
				var dv := b.p - a.p
				var l2 := dv.length_squared()
				if l2 < d2 * d2 and l2 > 0.0001:
					var l := sqrt(l2)
					var push := dv * ((d2 - l) * 0.5 / l)
					# two marbles flush against a wall would balance forever: tip the upper one in
					if absf(dv.x) < 1.0 and (a.p.x <= lo or a.p.x >= hi):
						var inward := radius * (0.06 if a.p.x <= lo else -0.06)
						if a.p.y < b.p.y:
							a.p.x += inward
						else:
							b.p.x += inward
					a.p -= push
					b.p += push
			_contain(a)
	for i in n:
		var m := _m[i]
		if m.delay > 0.0:
			continue
		var nv := (m.p - old[i]) / h
		# an abrupt change of velocity is a knock: bounce a little and clink
		var dvel := nv - m.v
		if dvel.length() > 500.0:
			if not silent and _last_clink > 0.05 and is_visible_in_tree():
				_last_clink = 0.0
				Sfx.play("clink", randf_range(0.85, 1.25), -14.0)
			nv += dvel * 0.28
		m.v = (nv * (1.0 - 1.2 * h)).limit_length(3000.0)
		m.rot += m.v.x * h / radius


func _contain(m: Marble) -> void:
	var lo := _inner.position.x + radius
	var hi := _inner.end.x - radius
	var bot := _inner.end.y - radius
	m.p.x = clampf(m.p.x, lo, hi)
	m.p.y = minf(m.p.y, bot)
	if m.v.y < 0.0 and m.p.y > 0.0: # shaken marbles stay under the lid; falling ones pass through
		m.p.y = maxf(m.p.y, _inner.position.y)
	var cr := _corner - radius
	if cr > 0.0 and m.p.y > bot - cr:
		for cx: float in [lo + cr, hi - cr]:
			var left := cx < _inner.get_center().x
			if (left and m.p.x < cx) or (not left and m.p.x > cx):
				var cc := Vector2(cx, bot - cr)
				var o := m.p - cc
				if o.length() > cr:
					m.p = cc + o.normalized() * cr


func _draw() -> void:
	var pad := _inner.size.x * 0.045
	var glass := Rect2(_inner.position - Vector2(pad, pad * 0.4), _inner.size + Vector2(pad * 2.0, pad * 1.4))
	var cr := _corner + pad
	Art.ellipse(self, Vector2(glass.get_center().x, glass.end.y + 2), glass.size.x * 0.45, glass.size.x * 0.045, Color(Pal.INK, 0.07))
	Ui.rrect(self, glass, Color(1, 1, 1, 0.75), cr)
	for m in _m:
		if m.delay <= 0.0:
			Art.marble(self, m.p, radius, m.c, m.rot)
	var s := Ui.box(Color.WHITE, cr)
	s.draw_center = false
	s.set_border_width_all(int(maxf(3.0, pad * 0.5)))
	s.border_color = Color("cfcbea")
	draw_style_box(s, glass)
	# highlight
	var hx := glass.position.x + pad * 1.9
	var hl := Color(1, 1, 1, 0.7)
	var y0 := glass.position.y + cr * 0.9
	var y1 := glass.position.y + glass.size.y * 0.52
	draw_line(Vector2(hx, y0), Vector2(hx, y1), hl, pad * 0.8, true)
	Art.circle(self, Vector2(hx, y0), pad * 0.4, hl)
	Art.circle(self, Vector2(hx, y1), pad * 0.4, hl)
	Art.circle(self, Vector2(hx, y1 + pad * 1.6), pad * 0.4, hl)
	# lid
	if lid_open < 0.99:
		var lw := glass.size.x * 0.8
		var lh := size.y * 0.085
		var ly := glass.position.y - lh * 0.75 - lid_open * size.y * 0.25
		var la := 1.0 - lid_open
		draw_set_transform(Vector2(size.x * 0.5 + lw * 0.5, ly + lh), lid_open * 0.5)
		var lid := Rect2(-lw, -lh, lw, lh)
		draw_style_box(Ui.box(Color(Pal.BRAND.darkened(0.15), la), lh * 0.4), Rect2(lid.position + Vector2(0, lh * 0.2), lid.size))
		draw_style_box(Ui.box(Color(Pal.BRAND, la), lh * 0.4), lid)
		draw_set_transform(Vector2.ZERO)
