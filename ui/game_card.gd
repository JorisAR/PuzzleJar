class_name GameCard
extends BaseButton
## Home-screen tile with a small looping illustration of its game.

var info := {}
var wide := false
var pick := false              # today's pick
var banner := false            # header of the start sheet: just a picture
var _t := randf() * 10.0
var _p := 0.0
var _tw: Tween
var _seen := 0.0


func _ready() -> void:
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	clip_contents = false
	mouse_filter = MOUSE_FILTER_IGNORE if banner else MOUSE_FILTER_PASS # PASS lets a drag scroll the page
	if banner:
		return
	button_down.connect(func() -> void: _go(1.0, 0.08))
	button_up.connect(func() -> void: _go(0.0, 0.4))
	mouse_entered.connect(func() -> void: _go(-0.4, 0.2))
	mouse_exited.connect(func() -> void: _go(0.0, 0.25))


func _go(to: float, dur: float) -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_method(func(v: float) -> void:
		_p = v
		pivot_offset = size * 0.5
		scale = Vector2.ONE * (1.0 - 0.045 * v), _p, to, Fx.d(dur)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(dt: float) -> void:
	_t += dt * (0.4 if Save.calm else 1.0)
	_seen += dt
	# The home page has twenty-odd of these: only animate the ones on screen, at ~30 fps.
	if _seen < 1.0 / 30.0:
		return
	_seen = 0.0
	# Past a few seconds without a touch the pictures hold still, so an idle home page draws nothing.
	if Fx.lively() and (banner or get_viewport_rect().intersects(get_global_rect())):
		queue_redraw()


func _draw() -> void:
	var col: Color = info.color
	var dark: bool = info.get("dark", false)
	Ui.rrect(self, Rect2(0, 8, size.x, size.y), col.darkened(0.2) if not dark else Color("0f0e24"), 34)
	Ui.rrect(self, Rect2(Vector2.ZERO, size), col if not dark else Pal.NIGHT, 34)
	var art: Rect2
	if wide:
		art = Rect2(size.x - size.y * 1.25, 0, size.y * 1.15, size.y)
	else:
		art = Rect2(0, 6, size.x, size.y - 78)
	_art(art)
	var x := 30.0 if wide else 24.0
	var title_fs := 44 if wide else 30
	var y := size.y * 0.5 + (8 if pick else -14) if wide else size.y - 46.0
	if pick:
		var pill := Rect2(x, y - 84, 152, 36)
		Ui.rrect(self, pill, Color(1, 1, 1, 0.24), 18)
		Ui.text_centered(self, Ui.BOLD, "Today's pick", pill.get_center(), 20, Color.WHITE)
	draw_string(Ui.BOLD, Vector2(x, y), info.title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_fs, Color.WHITE)
	draw_string(Ui.REG, Vector2(x, y + 32), info.tag if wide else _status(), HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color(1, 1, 1, 0.92))
	if wide:
		draw_string(Ui.BOLD, Vector2(x, y + 70), _status(), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)


func _status() -> String:
	var n := Save.solved_count(info.id)
	var s := Puzzle.name_of(Save.diff_of(info.id)) + ("" if n == 0 else "  ·  %d solved" % n)
	if wide and int(Save.best.get(info.id, 0)) > 0:
		s += "  ·  best %d" % Save.best[info.id]
	return s


func _art(r: Rect2) -> void:
	var c := r.get_center()
	var u := minf(r.size.x * 0.62, r.size.y * 1.12)
	match info.id:
		"lilypad":
			_art_lily(c, u)
		"sweet_line":
			_art_belt(c, u)
		"jam_roll":
			_art_jam(c, u)
		"one_thread":
			_art_thread(c, u)
		"glow_jars":
			_art_glow(c, u)
		"sugar_loop":
			_art_loop(c, u)
		"clack":
			_art_clack(c, u)
		"gummy_march":
			_art_gummy(c, u)
		"jam_stand":
			_art_stand(c, u)
		"hold_out":
			_art_hold(c, u * 0.82)
		"dig_out":
			_art_dig(c, u * 0.82)
		"fuse_feud":
			_art_feud(c, u * 0.82)
		"ant_picnic":
			_art_ants(c, u)
		"jam_spread":
			_art_spread(c, u)
		"sticker_sheet":
			_art_sticker(c, u)
		"lunchbox":
			_art_lunch(c, u)
		"nibble":
			_art_nibble(c, u)
		"glow_hive":
			_art_hive(c, u)
		"spark_works":
			_art_spark(c, u)
		"fade_words":
			_art_fade(c, u)
		"tumblers":
			_art_tumble(c, u)
		"rungs":
			_art_rungs(c, u)
		"word_thread":
			_art_wthread(c, u)
		"packing_list":
			_art_pack(c, u)
		"pairs_pyramid":
			_art_pyramid(c, u)


func _art_lily(c: Vector2, u: float) -> void:
	for i in 3:
		var x := c.x + (i - 1) * u * 0.5
		var pad := Vector2(x, c.y + u * 0.2)
		Art.ellipse(self, pad, u * 0.22, u * 0.085, Color("2a9c6b"))
		Art.ellipse(self, pad - Vector2(0, u * 0.012), u * 0.2, u * 0.07, Color("7be0b0"))
	# one frog hopping between pads
	var cyc := fposmod(_t * 0.7, 4.0)
	var seq: Array[int] = [0, 1, 2, 1, 0]
	var i0 := int(cyc)
	var k := clampf((cyc - i0 - 0.4) / 0.6, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var fx := lerpf(seq[i0], seq[i0 + 1], k) - 1.0
	var up := sin(k * PI)
	var sq := 1.0 + up * 0.12
	var base := Transform2D(0.0, Vector2(1.0 / sq, sq), 0.0, Vector2(c.x + fx * u * 0.5, c.y + u * 0.07 - up * u * 0.22))
	Art.frog(self, Vector2.ZERO, u * 0.16, fposmod(_t, 3.1) < 0.14, false, base)


func _art_belt(c: Vector2, u: float) -> void:
	var w := u * 1.5
	var y := c.y + u * 0.16
	Ui.rrect(self, Rect2(c.x - w * 0.5, y, w, u * 0.17), Color("c9483b"), u * 0.085)
	for i in 6:
		var x := c.x - w * 0.44 + i * w * 0.176
		Art.circle(self, Vector2(x, y + u * 0.085), u * 0.04, Color("ff9d91"))
	for i in 4:
		var k := fposmod(_t * 0.16 + i * 0.25, 1.0)
		var x2 := c.x - w * 0.42 + k * w * 0.84
		var s := minf(1.0, minf(k, 1.0 - k) * 9.0)
		var hop := absf(sin(_t * 4.0 + i)) * u * 0.03
		Art.candy(self, Vector2(x2, y - u * 0.13 - hop), u * 0.13 * s, [1, 2, 3, 4][i])


func _art_jam(c: Vector2, u: float) -> void:
	var sway := sin(_t * 0.9) * u * 0.28
	var p := c + Vector2(sway, u * 0.06)
	var rot := sway / (u * 0.25)
	var r := u * 0.26
	Art.ellipse(self, p + Vector2(0, r * 1.06), r * 0.85, r * 0.16, Color(0, 0, 0, 0.14))
	var bits := [Pal.CANDY[2], Color("ffe9c9"), Pal.CANDY[3], Pal.CANDY[1], Color("ffd9a0"), Color.WHITE, Pal.CANDY[5]]
	for i in bits.size():
		var a := rot + i * TAU / bits.size()
		Art.circle(self, p + Vector2.from_angle(a) * r * 1.02, r * (0.2 + 0.09 * (i % 3)), bits[i])
	Art.circle(self, p, r, Color("8f1f50"))
	Art.circle(self, p - Vector2(0, r * 0.04), r * 0.94, Color("a82a63"))
	for i in 6:
		Art.circle(self, p + Vector2.from_angle(rot + i * 1.05 + 0.4) * r * (0.35 + 0.28 * (i % 2)), r * 0.08, Color("f6b7d0"))
	Art.circle(self, p + Vector2(-r * 0.35, -r * 0.42), r * 0.17, Color(1, 1, 1, 0.65))


func _art_thread(c: Vector2, u: float) -> void:
	var g := u * 0.22
	var pts: Array[Vector2] = []
	for q: Vector2 in [Vector2(-2, 1), Vector2(-2, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Vector2(0, -1), Vector2(2, -1), Vector2(2, 1)]:
		pts.append(c + q * g)
	for y in 3:
		for x in 5:
			Art.circle(self, c + Vector2(x - 2, y - 1) * g, g * 0.16, Color(1, 1, 1, 0.25))
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	var k := fposmod(_t * 0.22, 1.5)
	var left := total * minf(k, 1.0)
	var head := pts[0]
	for i in pts.size() - 1:
		var seg := pts[i].distance_to(pts[i + 1])
		var e := pts[i].lerp(pts[i + 1], clampf(left / seg, 0.0, 1.0))
		draw_line(pts[i], e, Color.WHITE, g * 0.36, true)
		Art.circle(self, pts[i], g * 0.18, Color.WHITE)
		head = e
		left -= seg
		if left <= 0.0:
			break
	Art.circle(self, head, g * 0.3, Color("ffd45e"))
	Art.circle(self, pts[0], g * 0.3, Color("ffd45e"))


func _blob(p: Vector2, r: float) -> void:
	Art.circle(self, p, r * 1.12, Color("5a3413"))
	Art.circle(self, p, r, Color("ffd84d"))
	for sx: float in [-1.0, 1.0]:
		Art.circle(self, p + Vector2(sx * r * 0.36, -r * 0.12), r * 0.27, Color.WHITE)
		Art.circle(self, p + Vector2(sx * r * 0.36, -r * 0.2), r * 0.14, Color("3a2412"))


func _art_hold(c: Vector2, u: float) -> void:
	for i in 3:
		var k := fposmod(_t * 0.4 + i * 0.37, 1.0)
		var x := c.x + (i - 1) * u * 0.42
		var y := lerpf(c.y - u * 0.5, c.y + u * 0.16, k)
		if k < 0.86:
			Art.circle(self, Vector2(x, y), u * 0.075, Color("2a1f57"))
			Art.circle(self, Vector2(x - u * 0.025, y - u * 0.03), u * 0.018, Color(1, 1, 1, 0.8))
		else:
			var e := (k - 0.86) / 0.14
			Art.circle(self, Vector2(x, c.y + u * 0.16), u * 0.2 * e, Color(1.0, 0.85, 0.5, 1.0 - e))
	Ui.rrect(self, Rect2(c.x - u * 0.62, c.y + u * 0.24, u * 0.5, u * 0.15), Color("ffb37c"), u * 0.05)
	Ui.rrect(self, Rect2(c.x + u * 0.02, c.y + u * 0.2, u * 0.62, u * 0.19), Color("f0935f"), u * 0.05)
	_blob(Vector2(c.x + u * 0.3, c.y + u * 0.1 - absf(sin(_t * 2.6)) * u * 0.12), u * 0.1)


func _art_dig(c: Vector2, u: float) -> void:
	Ui.rrect(self, Rect2(c.x - u * 0.66, c.y - u * 0.1, u * 1.32, u * 0.56), Color("7d4424"), u * 0.1)
	var cut := Color("4a2716")
	Art.circle(self, Vector2(c.x - u * 0.2, c.y - u * 0.08), u * 0.17, cut)
	Art.circle(self, Vector2(c.x - u * 0.08, c.y + u * 0.12), u * 0.16, cut)
	Art.circle(self, Vector2(c.x + u * 0.34, c.y + u * 0.22), u * 0.13, cut)
	_blob(Vector2(c.x - u * 0.1, c.y + u * 0.13), u * 0.09)
	Art.circle(self, Vector2(c.x + u * 0.34, c.y + u * 0.22), u * (0.1 + 0.015 * sin(_t * 3.0)), Color(1.0, 0.85, 0.45, 0.4))
	Ui.rrect(self, Rect2(c.x + u * 0.29, c.y + u * 0.19, u * 0.1, u * 0.1), Color.WHITE, u * 0.03)
	Ui.rrect(self, Rect2(c.x + u * 0.3, c.y + u * 0.155, u * 0.08, u * 0.03), Color("6a4bd8"), u * 0.01)
	var k := fposmod(_t * 0.5, 1.0)
	Art.circle(self, Vector2(c.x - u * 0.2, lerpf(c.y - u * 0.55, c.y - u * 0.12, k)), u * 0.07, Color("2a1f57"))


func _art_feud(c: Vector2, u: float) -> void:
	Ui.rrect(self, Rect2(c.x - u * 0.72, c.y + u * 0.16, u * 0.5, u * 0.3), Color("a3481a"), u * 0.09)
	Ui.rrect(self, Rect2(c.x + u * 0.24, c.y - u * 0.02, u * 0.5, u * 0.48), Color("a3481a"), u * 0.09)
	Ui.rrect(self, Rect2(c.x - u * 0.72, c.y + u * 0.14, u * 0.5, u * 0.08), Color("ffc08a"), u * 0.04)
	Ui.rrect(self, Rect2(c.x + u * 0.24, c.y - u * 0.04, u * 0.5, u * 0.08), Color("ffc08a"), u * 0.04)
	var a := Vector2(c.x - u * 0.47, c.y + u * 0.02)
	var b := Vector2(c.x + u * 0.49, c.y - u * 0.16)
	var k := fposmod(_t * 0.36, 1.0)
	for i in 9:
		var q := (i + 1) / 10.0
		Art.circle(self, a.lerp(b, q) - Vector2(0, sin(q * PI) * u * 0.42), u * 0.018, Color(1, 1, 1, 0.55))
	_blob(a, u * 0.12)
	var hit := clampf((k - 0.7) / 0.3, 0.0, 1.0)
	var bot := b + Vector2(0, -sin(hit * PI) * u * 0.07)
	draw_line(bot - Vector2(0, u * 0.1), bot - Vector2(0, u * 0.2), Color("2f3658"), u * 0.025, true)
	Art.circle(self, bot - Vector2(0, u * 0.21), u * 0.032, Color("ff5d73"))
	Ui.rrect(self, Rect2(bot.x - u * 0.13, bot.y - u * 0.12, u * 0.26, u * 0.23), Color("2f3658"), u * 0.07)
	Ui.rrect(self, Rect2(bot.x - u * 0.11, bot.y - u * 0.1, u * 0.22, u * 0.18), Color("9db0e4"), u * 0.055)
	Ui.rrect(self, Rect2(bot.x - u * 0.085, bot.y - u * 0.055, u * 0.17, u * 0.08), Color("232842"), u * 0.04)
	for sx: float in [-1.0, 1.0]:
		Art.circle(self, bot + Vector2(sx * u * 0.04, -u * 0.015), u * 0.021, Color("7ff0ff"))
	if k < 0.7:
		var q2 := k / 0.7
		var at := a.lerp(b, q2) - Vector2(0, sin(q2 * PI) * u * 0.42)
		Art.circle(self, at, u * 0.06, Color("2a1f57"))
		Art.circle(self, at - Vector2(u * 0.02, u * 0.022), u * 0.016, Color(1, 1, 1, 0.8))
	else:
		draw_arc(b, u * 0.28 * hit, 0, TAU, 36, Color(1.0, 0.9, 0.6, 1.0 - hit), u * 0.05 * (1.0 - hit) + 0.5, true)


func _art_ants(c: Vector2, u: float) -> void:
	var cs := u * 0.17
	var o := c - Vector2(cs * 3.0, cs * 2.0)
	Ui.rrect(self, Rect2(o - Vector2(cs, cs) * 0.15, Vector2(cs * 6.3, cs * 4.3)), Color.WHITE, cs * 0.3)
	for y in 4:
		for x in 6:
			draw_rect(Rect2(o + Vector2(x, y) * cs, Vector2(cs, cs)), Color("ffd9d2") if (x + y) % 2 == 1 else Color.WHITE)
	# cake
	var cc := c + Vector2(cs * 1.2, cs * 0.9)
	Ui.rrect(self, Rect2(cc - Vector2(cs * 0.8, cs * 0.3), Vector2(cs * 1.6, cs * 0.55)), Color("f8c8a0"), cs * 0.15)
	draw_rect(Rect2(cc + Vector2(-cs * 0.8, -cs * 0.05), Vector2(cs * 1.6, cs * 0.08)), Color("ff8fb0"))
	Art.ellipse(self, cc - Vector2(0, cs * 0.3), cs * 0.8, cs * 0.14, Color("fff4f8"))
	Art.circle(self, cc - Vector2(0, cs * 0.36), cs * 0.1, Color("e8434f"))
	# jam pot
	var jp := c + Vector2(-cs * 2.0, -cs * 1.0)
	Ui.rrect(self, Rect2(jp - Vector2(cs * 0.3, cs * 0.22), Vector2(cs * 0.6, cs * 0.52)), Color("ad1457"), cs * 0.15)
	Art.ellipse(self, jp - Vector2(0, cs * 0.2), cs * 0.3, cs * 0.09, Color("e91e63"))
	# a gummy shoves an ant towards the jam, over and over
	var k := fposmod(_t * 0.5, 1.0)
	var push := clampf((k - 0.3) / 0.3, 0.0, 1.0)
	var gp := c + Vector2(cs * 0.2 - push * cs * 0.35, -cs * 0.55)
	var ap := c + Vector2(-cs * 0.75 - push * cs * 1.0, -cs * 0.95 + push * 0.0)
	if k > 0.6:
		ap = jp
	if k < 0.85:
		var col := Color("3b2a2a")
		for i in 3:
			var at := ap + Vector2(cs * (0.1 - i * 0.15), 0)
			draw_line(at, at + Vector2(0, cs * 0.25), col, maxf(1.5, cs * 0.05), true)
			draw_line(at, at - Vector2(0, cs * 0.25), col, maxf(1.5, cs * 0.05), true)
		Art.circle(self, ap + Vector2(cs * 0.3, 0), cs * 0.17, col)
		Art.circle(self, ap, cs * 0.12, col)
		Art.circle(self, ap - Vector2(cs * 0.28, 0), cs * 0.15, col)
	else:
		var q := (k - 0.85) / 0.15
		for i in 6:
			Art.circle(self, jp + Vector2.from_angle(i * TAU / 6.0) * cs * (0.2 + 0.4 * q), cs * 0.08 * (1.0 - q), Color("c2185b"))
	MarchArt.bear(self, gp, cs * 0.42, Color("37c98b"))


func _art_spread(c: Vector2, u: float) -> void:
	var hs := u * 0.2
	var cells: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(0, 1)]
	var k := fposmod(_t * 0.4, 1.0)
	for p in cells:
		var at := c + Vector2(hs * sqrt(3.0) * (p.x + p.y * 0.5), hs * 1.5 * p.y)
		var pts := PackedVector2Array()
		for i in 6:
			pts.append(at + Vector2.from_angle(PI / 6.0 + i * PI / 3.0) * hs * 1.08)
		draw_colored_polygon(pts, Color("b9742f"))
	for p in cells:
		var at := c + Vector2(hs * sqrt(3.0) * (p.x + p.y * 0.5), hs * 1.5 * p.y)
		var pts := PackedVector2Array()
		for i in 6:
			pts.append(at + Vector2.from_angle(PI / 6.0 + i * PI / 3.0) * hs * 0.94)
		draw_colored_polygon(pts, Color("f1c98a"))
		# blueberry around the edge; the strawberry drop in the middle turns its neighbours
		var col := Color("5b5bd6")
		var r := hs * 0.66
		if p == Vector2i(0, 0):
			r *= minf(1.0, k * 4.0)
			col = Color("e8434f")
		elif p.x + p.y == 0 and p.y != 0 or p == Vector2i(1, 0) or p == Vector2i(-1, 0):
			var f := clampf((k - 0.3) * 4.0, 0.0, 1.0)
			col = col.lerp(Color("e8434f"), f)
			r *= 1.0 + 0.2 * sin(f * PI)
		elif p == Vector2i(0, 1) or p == Vector2i(0, -1):
			var f := clampf((k - 0.45) * 4.0, 0.0, 1.0)
			col = col.lerp(Color("e8434f"), f)
			r *= 1.0 + 0.2 * sin(f * PI)
		if r > 1.0:
			Art.circle(self, at, r, col)
			Art.circle(self, at + Vector2(-r * 0.3, -r * 0.35), r * 0.2, Color(1, 1, 1, 0.5))


func _art_loop(c: Vector2, u: float) -> void:
	for i in 3:
		var x := c.x + (i - 1) * u * 0.36
		var j := Rect2(x - u * 0.12, c.y - u * 0.14, u * 0.24, u * 0.5)
		Ui.rrect(self, j, Color(1, 1, 1, 0.3), u * 0.08)
		for k in i + 1:
			Art.candy(self, Vector2(x, j.end.y - u * 0.1 - k * u * 0.155), u * 0.08, [1, 2, 5][i])
	var w := u * 1.3
	Ui.rrect(self, Rect2(c.x - w * 0.5, c.y - u * 0.34, w, u * 0.12), Color("0d7f89"), u * 0.06)
	for i in 3:
		var k2 := fposmod(_t * 0.2 + i / 3.0, 1.0)
		var s := minf(1.0, minf(k2, 1.0 - k2) * 9.0)
		Art.candy(self, Vector2(lerpf(c.x - w * 0.45, c.x + w * 0.45, k2), c.y - u * 0.32), u * 0.075 * s, [5, 1, 2][i])


func _art_stand(c: Vector2, u: float) -> void:
	# a jam pot popping out jars, and a shopkeeper carrying a wobbly stack
	var body := Rect2(c.x - u * 0.5, c.y - u * 0.05, u * 0.5, u * 0.3)
	Ui.rrect(self, Rect2(body.position + Vector2(0, u * 0.04), body.size), Color("c4434f"), u * 0.07)
	Ui.rrect(self, body, Color("ff6b6b"), u * 0.07)
	Art.ellipse(self, body.get_center() + Vector2(0, u * 0.03), u * 0.16, u * 0.06, Color("c4434f"))
	var k := fposmod(_t * 0.7, 1.0)
	var jar := body.get_center() + Vector2(0, -u * (0.16 + 0.14 * sin(minf(1.0, k * 2.0) * PI)))
	JamStand.item(self, jar, u * 0.1, 7, _t)
	var p := Vector2(c.x + u * 0.3, c.y + u * 0.2 - absf(sin(_t * 6.0)) * u * 0.02)
	Art.circle(self, p, u * 0.13, Color.WHITE)
	Art.circle(self, p + Vector2(-u * 0.04, -u * 0.025), u * 0.022, Pal.INK)
	Art.circle(self, p + Vector2(u * 0.04, -u * 0.025), u * 0.022, Pal.INK)
	for i in 3:
		JamStand.item(self, p + Vector2(sin(_t * 3.0) * i * 2.0, -u * (0.24 + i * 0.12)), u * 0.075, [0, 3, 7][i], _t)


func _art_gummy(c: Vector2, u: float) -> void:
	# a gate, a lemon taking jelly beans, and a little squad underneath
	var k := fposmod(_t * 0.8, 1.0)
	var gate := Rect2(c.x - u * 0.5, c.y - u * 0.06, u * 0.44, u * 0.15)
	Ui.rrect(self, gate, Color(Pal.CANDY[2], 0.9), u * 0.06)
	Ui.rrect(self, gate.grow(-u * 0.02), Color(Pal.CANDY[2].lightened(0.55), 0.85), u * 0.05)
	MarchArt.fruit(self, gate.get_center(), u * 0.045, 2, 0.0, _t)
	var lemon := Vector2(c.x + u * 0.18, c.y - u * 0.3 + sin(_t * 3.0) * u * 0.01)
	MarchArt.fruit(self, lemon, u * 0.12, 2, 0.5 if k > 0.75 else 0.0, _t)
	var sq := Vector2(c.x + u * 0.18, c.y + u * 0.32)
	for i in 3:
		var bean_y := lerpf(sq.y - u * 0.1, lemon.y + u * 0.1, fposmod(k + i / 3.0, 1.0))
		MarchArt.bean(self, Vector2(sq.x + (i - 1) * u * 0.02, bean_y), Pal.CANDY[2])
	for p: Vector2 in [Vector2(-0.09, -0.02), Vector2(0.09, -0.02), Vector2(0, 0.03)]:
		MarchArt.bear(self, sq + p * u, u * 0.05, Pal.CANDY[2], _t * 9.0 + p.x * 40.0)


func _art_clack(c: Vector2, u: float) -> void:
	var k := fposmod(_t * 0.45, 1.0)
	var hit := Vector2(c.x + u * 0.16, c.y - u * 0.08)
	Art.marble(self, Vector2(c.x - u * 0.36, c.y - u * 0.17), u * 0.1, Pal.CANDY[3], 0.4)
	Art.marble(self, Vector2(c.x + u * 0.48, c.y + u * 0.12), u * 0.13, Pal.CANDY[4], 1.0)
	if k < 0.55:
		var e := 1.0 - pow(1.0 - k / 0.55, 2.0)
		var from := Vector2(c.x - u * 0.2, c.y + u * 0.36)
		var p := from.lerp(hit + Vector2(-u * 0.1, u * 0.14), e)
		for i in range(1, 4):
			Art.circle(self, p.lerp(from, i * 0.16), u * (0.05 - i * 0.011), Color(1, 1, 1, 0.35))
		Art.marble(self, hit, u * 0.1, Pal.CANDY[2], 0.0)
		Art.marble(self, p, u * 0.1, Pal.CANDY[2], _t * 3.0)
	else:
		var e2 := (k - 0.55) / 0.45
		draw_arc(hit, u * (0.14 + 0.2 * e2), 0, TAU, 40, Color(1, 1, 1, 1.0 - e2), u * 0.035 * (1.0 - e2) + 0.5, true)
		Art.marble(self, hit, u * (0.14 + 0.05 * sin(minf(1.0, e2 * 2.5) * PI)), Pal.CANDY[1], 0.0)


func _art_glow(c: Vector2, u: float) -> void:
	for i in 3:
		var x := c.x + (i - 1) * u * 0.4
		var lit := clampf(sin(_t * 1.1 + i * 1.4) * 1.4 + 0.6, 0.0, 1.0)
		draw_line(Vector2(x, c.y + u * 0.4), Vector2(x, c.y + u * 0.2), Color("4a4690").lerp(Color("ffc94d"), lit), u * 0.06, true)
		Art.firefly_jar(self, Vector2(x, c.y + u * 0.02), u * 0.165, lit, _t + i)


func _art_spark(c: Vector2, u: float) -> void:
	# battery -> magnet; the magnet pulls its switch shut and the bulb comes on
	var k := fposmod(_t * 0.45, 1.0)
	var mag := clampf((k - 0.15) * 8.0, 0.0, 1.0) * clampf((0.9 - k) * 12.0, 0.0, 1.0)
	var shut := clampf((k - 0.32) * 8.0, 0.0, 1.0) * clampf((0.9 - k) * 12.0, 0.0, 1.0)
	var live := Color("8ff4ff")
	var copper := Color("a8714a")
	var y0 := c.y - u * 0.16
	var y1 := c.y + u * 0.26
	var bx := c.x - u * 0.62
	var lw := u * 0.045
	# top loop: battery to magnet
	draw_line(Vector2(bx, y0), Vector2(c.x + u * 0.1, y0), copper.lerp(live, mag), lw, true)
	# bottom run: battery to switch to bulb
	draw_line(Vector2(bx, y0), Vector2(bx, y1), live, lw, true)
	draw_line(Vector2(bx, y1), Vector2(c.x - u * 0.12, y1), live, lw, true)
	draw_line(Vector2(c.x + u * 0.12, y1), Vector2(c.x + u * 0.5, y1), copper.lerp(live, shut), lw, true)
	Ui.rrect(self, Rect2(bx - u * 0.1, y0 - u * 0.15, u * 0.2, u * 0.3), Color("ffc53d"), u * 0.04)
	Ui.rrect(self, Rect2(bx - u * 0.1, y0 - u * 0.15, u * 0.2, u * 0.1), Color("f0506a"), u * 0.04)
	var cc := Pal.CANDY[0]
	Ui.rrect(self, Rect2(c.x + u * 0.1, y0 - u * 0.12, u * 0.24, u * 0.24), cc.darkened(0.5).lerp(cc, mag), u * 0.05)
	Art.glyph(self, Vector2(c.x + u * 0.22, y0), u * 0.16, 0, Color(1, 1, 1, 0.8))
	var a := Vector2(c.x - u * 0.12, y1)
	var tip := a + Vector2(u * 0.24, 0).rotated(-0.8 * (1.0 - shut))
	draw_line(a, tip, Color.WHITE, u * 0.035, true)
	Art.circle(self, a, u * 0.05, cc)
	var bulb := Vector2(c.x + u * 0.5, y1 - u * 0.12)
	if shut > 0.01:
		for i in 3:
			Art.circle(self, bulb, u * (0.14 + i * 0.05), Color(1.0, 0.85, 0.4, 0.1 * shut))
	Art.circle(self, bulb, u * 0.11, Color("24434b").lerp(Color("fff1b8"), shut))


func _art_sticker(c: Vector2, u: float) -> void:
	# a little heart nonogram filling itself in, then peeling up as a sticker
	var rows := ["0110110", "1111111", "1111111", "0111110", "0011100", "0001000"]
	var g := u * 0.15
	var o := c - Vector2(3.5, 3.0) * g + Vector2(0, u * 0.04)
	var k := fposmod(_t * 0.35, 1.0)
	var lift := clampf((k - 0.7) / 0.2, 0.0, 1.0)
	Ui.rrect(self, Rect2(o - Vector2(g, g) * 0.3, Vector2(7.6, 6.6) * g), Color(1, 1, 1, 0.3), g * 0.4)
	var n := 0
	for y in 6:
		for x in 7:
			if rows[y][x] != "1":
				continue
			n += 1
			if float(n) / 30.0 > k * 1.5:
				continue
			var p := o + Vector2(x, y) * g - Vector2(0, lift * u * 0.05 * (1.0 - y / 6.0))
			draw_rect(Rect2(p + Vector2(1, 1), Vector2(g, g) - Vector2(2, 2)), Color.WHITE.lerp(Color("ff6b9a"), lift))


func _art_lunch(c: Vector2, u: float) -> void:
	var g := u * 0.17
	var box := Rect2(c - Vector2(2.0, 1.5) * g - Vector2(g, g) * 0.25, Vector2(4.5, 3.5) * g)
	Ui.rrect(self, Rect2(box.position + Vector2(0, 5), box.size), Color(0, 0, 0, 0.15), g * 0.4)
	Ui.rrect(self, box, Color("f7f3e8"), g * 0.4)
	var o := c - Vector2(2.0, 1.5) * g
	var placed := [[Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)], [Vector2(2, 0), Vector2(3, 0), Vector2(3, 1), Vector2(2, 1)],
		[Vector2(1, 1), Vector2(0, 2), Vector2(1, 2)]]
	var cols := [Color("ffd23f"), Color("5cc36b"), Color("ff8c2e"), Color("a66bff")]
	for i in placed.size():
		for q: Vector2 in placed[i]:
			Ui.rrect(self, Rect2(o + q * g, Vector2(g, g)).grow(-2), cols[i], g * 0.2)
	# the last piece slides in and turns
	var k := fposmod(_t * 0.45, 1.0)
	var e := clampf(k / 0.6, 0.0, 1.0)
	e = 1.0 - pow(1.0 - e, 3.0)
	var at := (o + Vector2(2, 2) * g).lerp(o + Vector2(2.6, 4.2) * g, 1.0 - e)
	draw_set_transform(at + Vector2(g, g * 0.5), (1.0 - e) * PI * 0.5)
	for q: Vector2 in [Vector2(0, 0), Vector2(1, 0)]:
		Ui.rrect(self, Rect2(q * g - Vector2(g, g * 0.5), Vector2(g, g)).grow(-2), cols[3], g * 0.2)
	draw_set_transform(Vector2.ZERO)


func _art_nibble(c: Vector2, u: float) -> void:
	var n := 7
	var g := u * 0.12
	var o := c - Vector2(n, n) * g * 0.5 - Vector2(u * 0.22, u * 0.06)
	var k := fposmod(_t * 0.3, 1.0)
	var eaten := int(k * 1.6 * 4.0)
	for y in n:
		for x in n:
			var ring := mini(mini(x, y), mini(n - 1 - x, n - 1 - y))
			if ring < eaten:
				continue
			var col := Color("cfe9ff") if ring == 0 else (Color("ffd23f") if ring == 1 else (Color("ff6b6b") if ring == 2 else Color("4d9bff")))
			draw_rect(Rect2(o + Vector2(x, y) * g, Vector2(g, g)).grow(-0.5), col)
	var mc := c + Vector2(u * 0.42, u * 0.12)
	_mini_muncher(mc, u * 0.12, Color("ff6b6b"))


func _mini_muncher(p: Vector2, r: float, col: Color) -> void:
	Art.circle(self, p + Vector2(-r * 0.6, -r * 0.7), r * 0.32, col.darkened(0.15))
	Art.circle(self, p + Vector2(r * 0.6, -r * 0.7), r * 0.32, col.darkened(0.15))
	Art.circle(self, p, r, col)
	for sx: float in [-1.0, 1.0]:
		Art.circle(self, p + Vector2(sx * r * 0.36, -r * 0.25), r * 0.2, Color.WHITE)
		Art.circle(self, p + Vector2(sx * r * 0.36, -r * 0.21), r * 0.1, Pal.INK)
	Art.ellipse(self, p + Vector2(0, r * 0.25), r * 0.2, r * (0.06 + 0.12 * absf(sin(_t * 12.0))), Pal.INK)


func _art_hive(c: Vector2, u: float) -> void:
	var r := u * 0.15
	var hw := r * sqrt(3.0)
	var cells := [Vector2(-1, 0), Vector2(0, 0), Vector2(1, 0), Vector2(-0.5, -1), Vector2(0.5, -1), Vector2(-0.5, 1), Vector2(0.5, 1)]
	for i in cells.size():
		var p: Vector2 = c + Vector2(cells[i].x * hw, cells[i].y * r * 1.5)
		var lit := clampf(sin(_t * 1.3 - i * 0.6) * 1.5 + 0.5, 0.0, 1.0)
		var pts := PackedVector2Array()
		for k in 6:
			pts.append(p + Vector2.UP.rotated(k * PI / 3.0) * (r - 2.0))
		draw_colored_polygon(pts, Color("2a2750").lerp(Color("4a4690"), lit * 0.6))
		if i == 1:
			Art.circle(self, p, r * 0.45, Color("ff9f45"))
			Art.circle(self, p, r * 0.32, Color("ffd25e"))
		else:
			draw_line(p, p.lerp(c, 0.5), Color("565090").lerp(Color("ffd25e"), lit), r * 0.22, true)
			Art.circle(self, p, r * 0.22, Color("565090").lerp(Color("ffd25e"), lit))


func _mini_tile(p: Vector2, g: float, ch: String, face: Color, ink: Color) -> void:
	var r := Rect2(p - Vector2(g, g) * 0.5, Vector2(g, g)).grow(-g * 0.06)
	Ui.rrect(self, Rect2(r.position + Vector2(0, g * 0.07), r.size), face.darkened(0.25), g * 0.2)
	Ui.rrect(self, r, face, g * 0.2)
	Ui.text_centered(self, Ui.BOLD, ch, r.get_center(), int(g * 0.55), ink)


func _art_fade(c: Vector2, u: float) -> void:
	# a line sweeps across CAT, then those letters fade away
	var rows := ["CAT", "ORE", "WAX"]
	var g := u * 0.24
	var k := fposmod(_t * 0.4, 1.0)
	var sweep := clampf(k / 0.35, 0.0, 1.0)
	var fade := clampf((k - 0.45) / 0.25, 0.0, 1.0)
	var o := c - Vector2(g, g) + Vector2(0, u * 0.03)
	if sweep > 0.0 and fade < 1.0:
		var a := o
		var b := o + Vector2(g * 2.0 * sweep, 0)
		draw_line(a, b, Color(1, 1, 1, 0.45 * (1.0 - fade)), g * 0.9, true)
		Art.circle(self, a, g * 0.45, Color(1, 1, 1, 0.45 * (1.0 - fade)))
		Art.circle(self, b, g * 0.45, Color(1, 1, 1, 0.45 * (1.0 - fade)))
	for y in 3:
		for x in 3:
			var al := 1.0 - (fade if y == 0 else 0.0)
			if al <= 0.02:
				continue
			_mini_tile(o + Vector2(x, y) * g, g * (1.0 + (1.0 - al) * 0.3), rows[y][x], Color(Color("fff6e0"), al), Color(Color("5a3d1e"), al))


func _art_tumble(c: Vector2, u: float) -> void:
	var g := u * 0.22
	var cols := ["CDB", "AOU", "TGN"]
	var o := c - Vector2(g, g)
	Ui.rrect(self, Rect2(o - Vector2(g * 0.75, g * 0.8), Vector2(g * 4.5, g * 3.6)), Color(0, 0, 0, 0.15), g * 0.4)
	for x in 3:
		var spin := 0.0 if x == 0 else fposmod(_t * (0.5 + x * 0.2), 3.0)
		for i in 3:
			for wrap: int in [-1, 0]:
				var y := fposmod(i + spin, 3.0) + wrap * 3
				var a := clampf(1.0 - maxf(-0.5 - y, y - 2.5) * 2.6, 0.0, 1.0)
				if a > 0.02:
					_mini_tile(o + Vector2(x * g * 1.05, y * g), g, cols[x][i], Color(Color("f4fbfb"), a), Color(Color("1f3f42"), a))


func _art_pyramid(c: Vector2, u: float) -> void:
	var w := u * 0.2
	var h := w * 1.4
	var flip := int(fposmod(_t * 0.8, 6.0))
	var ranks := ["A", "K", "2", "3", "Q", "4"]
	var k := 0
	for row in 3:
		for i in row + 1:
			var p := Vector2(c.x + (i - row * 0.5) * w * 1.15 - w * 0.5, c.y - h * 1.3 + row * h * 0.55)
			var r := Rect2(p, Vector2(w, h))
			Ui.rrect(self, Rect2(r.position + Vector2(0, 2), r.size), Color(0, 0, 0, 0.18), w * 0.15)
			Ui.rrect(self, r, Color("fffdf6"), w * 0.15)
			var red := k % 2 == 0
			Ui.text_centered(self, Ui.BOLD, ranks[k], r.get_center() - Vector2(0, h * 0.04), int(w * 0.6), Color("e8455b") if red else Pal.INK)
			k += 1
	var pr := Rect2(Vector2(c.x - w * 1.6, c.y + h * 0.7), Vector2(w, h))
	Ui.rrect(self, pr, Color("fffdf6"), w * 0.15)
	Ui.rrect(self, pr.grow(-w * 0.1), Color("a77c0e"), w * 0.1)
	var tr := Rect2(Vector2(c.x + w * 0.6, c.y + h * 0.7), Vector2(w, h))
	Ui.rrect(self, tr, Color("fffdf6"), w * 0.15)
	Ui.text_centered(self, Ui.BOLD, ranks[flip % 6], tr.get_center(), int(w * 0.6), Pal.INK)


func _art_rungs(c: Vector2, u: float) -> void:
	var words := ["COLD", "CORD", "WORD", "WARD", "WARM"]
	var g := u * 0.15
	var shown := int(fposmod(_t * 0.9, 7.0))
	var x0 := c.x - g * 2.0
	for x: float in [x0 - g * 0.6, x0 + g * 4.6]:
		draw_line(Vector2(x, c.y - g * 3.0), Vector2(x, c.y + g * 2.6), Color(1, 1, 1, 0.6), g * 0.2, true)
	for i in words.size():
		var y := c.y - g * 2.3 + i * g * 1.15
		draw_line(Vector2(x0 - g * 0.6, y), Vector2(x0 + g * 4.6, y), Color(1, 1, 1, 0.3), g * 0.15, true)
		if i > 0 and i < 4 and i > shown:
			continue
		for k in 4:
			var ch: String = words[i][k]
			var diff: bool = i > 0 and words[i - 1][k] != ch
			_mini_tile(Vector2(x0 + (k + 0.5) * g * 1.0, y), g, ch, Color.WHITE, Color("6c5ce7") if diff else Pal.INK)


func _art_wthread(c: Vector2, u: float) -> void:
	var letters := "SUNTEBAMP"
	var order := [0, 1, 2, 5, 4, 3, 6, 7, 8]
	var g := u * 0.24
	var o := c - Vector2(g, g)
	Ui.rrect(self, Rect2(o - Vector2(g, g) * 0.7, Vector2(g, g) * 3.4), Color.WHITE, g * 0.4)
	var k := fposmod(_t * 0.45, 1.3)
	var cnt := clampi(int(k * 9.0) + 1, 1, 9)
	var cols := [Color("ff8a5c"), Color("4d9bff"), Color("37c98b")]
	for i in cnt - 1:
		var a: int = order[i]
		var b: int = order[i + 1]
		var col: Color = cols[i / 3] if i % 3 != 2 else Color(0.5, 0.5, 0.6, 0.4)
		draw_line(o + Vector2(a % 3, a / 3) * g, o + Vector2(b % 3, b / 3) * g, col, g * 0.22, true)
	for i in 9:
		Ui.text_centered(self, Ui.BOLD, letters[i], o + Vector2(i % 3, i / 3) * g, int(g * 0.5), Pal.INK)


func _art_pack(c: Vector2, u: float) -> void:
	var g := u * 0.17
	var o := c - Vector2(g * 2.0, g * 2.2)
	var fixed := {Vector2i(0, 1): "S", Vector2i(1, 1): "U", Vector2i(1, 0): "B", Vector2i(1, 2): "S"}
	var drop := ["A", "N", "T"]
	for q: Vector2i in fixed:
		_mini_tile(o + Vector2(q) * g, g, fixed[q], Color.WHITE, Pal.INK)
	# ANT slides in down the right side, onto the N
	var k := fposmod(_t * 0.45, 1.0)
	var e := clampf(k / 0.5, 0.0, 1.0)
	e = 1.0 - pow(1.0 - e, 3.0)
	var at := Vector2(2, 0)
	for i in 3:
		var q := o + (at + Vector2(0, i)) * g + Vector2(g * 2.5 * (1.0 - e), 0)
		_mini_tile(q, g, drop[i], Color("ffd27a"), Pal.INK)
