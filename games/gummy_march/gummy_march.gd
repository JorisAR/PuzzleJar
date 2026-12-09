extends GameScreen
## Gummy March: drag your gummy squad left and right. Every gate pair spans the track, so you
## always walk through one. Flavour gates change what your shots pop; number gates change how
## many bears you have, and shots that hit a number gate pump it up. Fruit that gets through
## eats bears. At the end a big fruit with flavour layers parks and creeps closer while gate
## pairs keep coming: be the right flavour for each layer.

const W := MarchGen.W
const LINE := MarchGen.LINE
const H := LINE + 70.0           # track height on the stage
const TOP := 96.0                # HUD strip above it
const SHOT_V := 1300.0
const GATE_H := 60.0
const HOME := 320.0              # fruit this close start walking at the squad
const BITE_Y := LINE - 30.0


class Fruit:
	var x := 0.0
	var y := 0.0                 # track y
	var f := 0
	var kind := 0
	var hp := 1.0
	var max_hp := 1.0
	var r := 22.0
	var bite := 1
	var hurt := 0.0
	var dead := false


class Door:
	var k := "add"
	var v := 0
	var prog := 0.0
	var need := 1.0
	var pulse := 0.0


class Pair:
	var y := 0.0
	var sides: Array[Door] = []
	var boss := false
	var done := false
	var took := -1
	var fade := 0.0


class Shot:
	var p := Vector2.ZERO
	var went := 0.0
	var f := 0


class Bit:
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var c := Color.WHITE
	var s := 5.0
	var t := 0.0
	var life := 0.6
	var kind := 0                # 0 chip, 1 ring, 2 text
	var text := ""


class Painter:
	extends Control
	var paint := Callable()

	func _draw() -> void:
		paint.call(self)


var lv := {}
var n := 8
var f := 0
var sx := W * 0.5
var tx := W * 0.5
var scroll := 0.0
var speed := MarchGen.SPEED
var chip := 0.3
var running := false
var fruits: Array[Fruit] = []
var pairs: Array[Pair] = []
var shots: Array[Shot] = []
var bits: Array[Bit] = []
var dmg := 1.0
var boss_layer := 0
var boss_hp := 1.0
var boss_max := 1.0
var boss_y := -999.0
var boss_x := W * 0.5
var boss_t := 0.0
var boss_hurt := 0.0
var boss_parked := false
var boss_dead := false
var kills := 0

var _time := 0.0
var _fire := 0.0
var _shake := 0.0
var _flash := 0.0             # squad flavour change
var _hurt := 0.0              # squad got bitten
var _n_vis := 8.0
var _tink := 0.0
var _k := 1.0
var _touch := false
var _from_x := 0.0
var _tx0 := 0.0
var _catch: Control
var _stage: Control


func _setup() -> void:
	tools = []
	rule = "Drag to steer. Match the flavour, pick your gates."
	_catch = Control.new()
	_catch.gui_input.connect(_input_at)
	play.add_child(_catch)
	var st := Painter.new()
	st.paint = _draw_stage
	st.mouse_filter = MOUSE_FILTER_IGNORE
	_stage = st
	play.add_child(_stage)


func _options() -> Array[Dictionary]:
	return [
		Rules.row("pace", "Pace", ["Relaxed", "Normal", "Brisk"], [0.8, 1.0, 1.2], 1),
	]


func _describe(d: int) -> String:
	var p := MarchGen.params(d)
	return "%d gate pairs, a %d-layer boss" % [p.segments, p.layers]


func _start() -> void:
	lv = {}
	fruits.clear()
	pairs.clear()
	shots.clear()
	bits.clear()
	var made: Dictionary = await MarchGen.make(diff, rng(), self)
	if not is_inside_tree():
		return
	lv = made
	var pace: float = rules().get("pace", 1.0)
	speed = MarchGen.SPEED * pace
	chip = lv.chip
	n = lv.start_n
	_n_vis = n
	f = lv.start_f
	sx = W * 0.5
	tx = sx
	scroll = 0.0
	running = false
	kills = 0
	_fire = 0.0
	_touch = false
	var m: float = lv.m
	for d: Dictionary in lv.fruit:
		var fr := Fruit.new()
		fr.x = d.x
		fr.y = d.y
		fr.f = d.f
		fr.kind = d.kind
		fr.max_hp = d.hp0 * m
		fr.hp = fr.max_hp
		fr.r = MarchGen.KINDS[d.kind].r
		fr.bite = MarchGen.KINDS[d.kind].bite
		fruits.append(fr)
	for g: Dictionary in lv.gates:
		var p := Pair.new()
		p.y = g.y
		p.boss = g.boss
		var prog := clampf(g.y / maxf(1.0, lv.boss.park), 0.0, 1.0)
		for s: Dictionary in g.g:
			var sd := Door.new()
			sd.k = s.k
			sd.v = s.v
			sd.need = (6.0 if s.k == "add" else 60.0) * (1.0 + prog * 1.5) * maxf(0.4, m)
			p.sides.append(sd)
		pairs.append(p)
	boss_layer = 0
	boss_max = lv.boss.hp * m
	boss_hp = boss_max
	boss_y = -999.0
	boss_t = 0.0
	boss_parked = false
	boss_dead = false
	_rule.text = rule
	_rule.modulate.a = 1.0
	_layout_play()


func _on_restart() -> void:
	load_puzzle(seed_value, diff)


# --- layout & input ----------------------------------------------------------

func _layout_play() -> void:
	_catch.position = Vector2.ZERO
	_catch.size = play.size
	_k = minf(play.size.x / W, play.size.y / (TOP + H))
	_stage.scale = Vector2.ONE * _k
	_stage.size = Vector2(W, TOP + H)
	_stage.position = Vector2((play.size.x - W * _k) * 0.5, maxf(0.0, (play.size.y - (TOP + H) * _k) * 0.4))


func _input_at(e: InputEvent) -> void:
	if over or paused:
		_touch = false
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_touch = e.pressed
		_from_x = e.position.x
		_tx0 = tx
		if e.pressed:
			_go()
	elif e is InputEventMouseMotion and _touch:
		steer(_tx0 + (e.position.x - _from_x) / _k * 1.25)


## Where the squad should head (stage x). The harness drives this too.
func steer(x: float) -> void:
	tx = clampf(x, 46.0, W - 46.0)


func _go() -> void:
	if running or over or lv.is_empty():
		return
	running = true
	Fx.fade(_rule, 0.0, 0.3)


# --- simulation --------------------------------------------------------------

func _process(dt: float) -> void:
	super(dt)
	if paused or lv.is_empty():
		return
	dt = minf(dt, 0.04)
	_time += dt
	_shake = lerpf(_shake, 0.0, Fx.damp(9.0, dt))
	_flash = maxf(0.0, _flash - dt * 2.5)
	_hurt = maxf(0.0, _hurt - dt * 3.0)
	_tink = maxf(0.0, _tink - dt)
	_n_vis = lerpf(_n_vis, n, Fx.damp(10.0, dt))
	boss_hurt = maxf(0.0, boss_hurt - dt * 6.0)
	for b in bits:
		b.t += dt
		if b.kind == 0:
			b.v *= 1.0 - 3.0 * dt
			b.p += b.v * dt
		elif b.kind == 2:
			b.p.y -= 70.0 * dt
	bits = bits.filter(func(b: Bit) -> bool: return b.t < b.life)
	if not over:
		var key := 0.0
		if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A):
			key -= 1.0
		if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D):
			key += 1.0
		if key != 0.0:
			_go()
			steer(tx + key * 760.0 * dt)
	sx = lerpf(sx, tx, Fx.damp(16.0, dt))
	if running and not over:
		_step(dt)
	if Fx.lively((running and not over) or not bits.is_empty()):
		_stage.queue_redraw()


func _step(dt: float) -> void:
	scroll += speed * dt
	for fr in fruits:
		fr.hurt = maxf(0.0, fr.hurt - dt * 6.0)
	for p in pairs:
		for s in p.sides:
			s.pulse = maxf(0.0, s.pulse - dt * 4.0)
		if p.done:
			p.fade = minf(1.0, p.fade + dt * 2.5)
	if not boss_dead:
		_fire += dt
		dmg = MarchGen.dps(n) * MarchGen.FIRE
		while _fire >= MarchGen.FIRE:
			_fire -= MarchGen.FIRE
			var s := Shot.new()
			var spread := minf(6.0 + sqrt(float(n)) * 3.0, 34.0)
			s.p = Vector2(sx + randf_range(-spread, spread), LINE - 34.0)
			s.f = f
			shots.append(s)
	_move_shots(dt)
	_gates()
	if over:
		return
	_fruit(dt)
	if over:
		return
	_boss(dt)


func sy_of(track_y: float) -> float:
	return LINE - (track_y - scroll)


func _move_shots(dt: float) -> void:
	var keep: Array[Shot] = []
	for s in shots:
		var y0 := s.p.y
		var y1 := y0 - SHOT_V * dt
		s.went += y0 - y1
		# whatever this shot reaches first: the lowest thing in its path
		var best := -INF
		var hit: Variant = null
		for fr in fruits:
			if fr.dead:
				continue
			var fy := sy_of(fr.y)
			if fy < -60.0:
				break # fruit is in track order, the rest are further away
			if absf(fr.x - s.p.x) < fr.r + 4.0 and fy - fr.r <= y0 and fy + fr.r * 0.6 >= y1 and fy + fr.r > best:
				best = fy + fr.r
				hit = fr
		for p in pairs:
			if p.done:
				continue
			var gy := sy_of(p.y)
			if gy < -40.0:
				break
			var side := p.sides[0 if s.p.x < W * 0.5 else 1]
			if side.k != "fl" and gy - GATE_H * 0.5 <= y0 and gy + GATE_H * 0.5 >= y1 and gy + GATE_H * 0.5 > best:
				best = gy + GATE_H * 0.5
				hit = side
		if boss_y > -MarchGen.BOSS_R and not boss_dead and absf(boss_x - s.p.x) < MarchGen.BOSS_R * 0.9:
			var by := boss_y + MarchGen.BOSS_R * 0.7
			if by >= y1 and boss_y - MarchGen.BOSS_R <= y0 and by > best:
				best = by
				hit = self
		if hit is Fruit:
			_hit_fruit(hit, s)
		elif hit is Door:
			_pump(hit, s)
		elif hit == self:
			_hit_boss(s)
		elif s.went < MarchGen.RANGE:
			s.p.y = y1
			keep.append(s)
	shots = keep


func _hit_fruit(fr: Fruit, s: Shot) -> void:
	var good := fr.f == s.f
	fr.hp -= dmg * (1.0 if good else chip)
	fr.hurt = 1.0 if good else 0.4
	var at := Vector2(fr.x, sy_of(fr.y))
	if not good and _tink <= 0.0:
		_tink = 0.12
		Sfx.play("clink", randf_range(1.4, 1.6), -14.0)
		_chips(at + Vector2(0, fr.r * 0.6), Color("c9c5dc"), 2)
	if fr.hp > 0.0:
		return
	fr.dead = true
	kills += 1
	_chips(at, Pal.CANDY[fr.f], 6 + fr.kind * 5)
	if fr.kind > 0:
		_ring(at, fr.r * 1.8, Pal.CANDY[fr.f])
	Sfx.play("pop", [1.35, 1.0, 0.75][fr.kind] * randf_range(0.94, 1.06), -6.0 + fr.kind * 2.0)
	Save.buzz(4 + fr.kind * 4)


func _pump(sd: Door, s: Shot) -> void:
	sd.prog += dmg
	sd.pulse = maxf(sd.pulse, 0.35)
	while sd.prog >= sd.need:
		sd.prog -= sd.need
		sd.v += 1
		sd.need *= 1.3
		sd.pulse = 1.0
		Sfx.note(clampi(sd.v if sd.k == "add" else sd.v * 2, 0, 10), -10.0)
		_text(Vector2(s.p.x, s.p.y - 20.0), "+1", Pal.GOOD if sd.v > 0 else Pal.MUTED)


func _hit_boss(s: Shot) -> void:
	var want: int = lv.boss.layers[boss_layer]
	var good := s.f == want
	boss_hp -= dmg * (1.0 if good else chip)
	boss_hurt = maxf(boss_hurt, 1.0 if good else 0.35)
	if not good and _tink <= 0.0:
		_tink = 0.12
		Sfx.play("clink", randf_range(1.2, 1.35), -12.0)
	if boss_hp > 0.0:
		return
	var at := Vector2(boss_x, boss_y)
	_ring(at, MarchGen.BOSS_R * 2.2, Pal.CANDY[want])
	_chips(at, Pal.CANDY[want], 26)
	_shake = 10.0
	boss_layer += 1
	Save.buzz(30)
	if boss_layer >= lv.boss.layers.size():
		boss_dead = true
		Sfx.play("boom", 1.2, -2.0)
		_chips(at, Color.WHITE, 30)
		_text(at, "Squashed!", accent.darkened(0.1))
		for p in pairs:
			p.done = true
		win(1.4, "%d bears made it in %s" % [n, Puzzle.clock(maxi(1, roundi(elapsed)))])
		return
	boss_hp = boss_max
	Sfx.play("thud", 1.1)
	_text(at + Vector2(0, -MarchGen.BOSS_R - 20.0), MarchGen.FLAVOURS[lv.boss.layers[boss_layer]] + " next!", Pal.CANDY[lv.boss.layers[boss_layer]].darkened(0.2))


func _gates() -> void:
	for p in pairs:
		if p.done:
			continue
		if p.y > scroll:
			break
		p.done = true
		p.took = 0 if sx < W * 0.5 else 1
		var sd := p.sides[p.took]
		var at := Vector2(W * (0.25 + 0.5 * p.took), LINE - 70.0)
		var o := MarchGen.through(n, f, {"k": sd.k, "v": sd.v})
		if o.y != f:
			f = o.y
			_flash = 1.0
			Sfx.play("zap", 1.0, -4.0)
			_ring(Vector2(sx, LINE), 90.0, Pal.CANDY[f])
			_text(at, MarchGen.FLAVOURS[f] + "!", Pal.CANDY[f].darkened(0.25))
		elif o.x != n:
			var dn := o.x - n
			_text(at, ("+%d" if dn > 0 else "−%d") % absi(dn), Pal.GOOD if dn > 0 else Pal.BAD)
			if dn > 0:
				Sfx.play("bell", 1.0 + minf(0.6, dn / 30.0), -6.0)
				_ring(Vector2(sx, LINE), 70.0, Pal.GOOD)
			else:
				Sfx.play("bad", 1.1, -6.0)
				_hurt = 1.0
		n = o.x
		Save.buzz(12)
		if n <= 0:
			_squished()
			return


func _fruit(dt: float) -> void:
	for fr in fruits:
		if fr.dead:
			continue
		var fy := sy_of(fr.y)
		if fy < -80.0:
			break
		if fy > LINE - HOME:
			fr.x = move_toward(fr.x, sx, 170.0 * dt)
		if fy >= BITE_Y:
			fr.dead = true
			n = maxi(0, n - fr.bite)
			_hurt = 1.0
			_shake = 6.0 + fr.bite
			_text(Vector2(fr.x, LINE - 80.0), "−%d" % fr.bite, Pal.BAD)
			_chips(Vector2(fr.x, BITE_Y), Pal.CANDY[fr.f], 10)
			Sfx.play("plop", 0.8, -2.0)
			Save.buzz(20)
			if n <= 0:
				_squished()
				return


func _boss(dt: float) -> void:
	if boss_dead:
		return
	var b: Dictionary = lv.boss
	if not boss_parked:
		boss_y = sy_of(b.y)
		if scroll >= b.park:
			boss_parked = true
			Sfx.play("siren", 0.8, -10.0)
	else:
		boss_y += b.creep * (speed / MarchGen.SPEED) * dt
	if boss_y > -MarchGen.BOSS_R:
		boss_t += dt
		boss_x = W * 0.5 + sin(boss_t * 0.7) * 160.0
	if boss_y + MarchGen.BOSS_R * 0.85 >= BITE_Y:
		_shake = 14.0
		lose("Overrun!", "The big %s got to your bears." % MarchGen.FLAVOURS[b.layers[boss_layer]].to_lower())


func _squished() -> void:
	_shake = 12.0
	lose("Squished!", "The sour bunch got everyone. Try another route.")


# --- bits --------------------------------------------------------------------

func _ring(p: Vector2, r: float, c: Color) -> void:
	var b := Bit.new()
	b.kind = 1
	b.p = p
	b.s = r
	b.c = c
	b.life = 0.45
	bits.append(b)


func _text(p: Vector2, text: String, c: Color) -> void:
	var b := Bit.new()
	b.kind = 2
	b.p = p
	b.text = text
	b.c = c
	b.life = 0.9
	bits.append(b)


func _chips(p: Vector2, c: Color, count: int) -> void:
	for i in (count if not Save.calm else floori(count * 0.4)):
		var b := Bit.new()
		b.p = p
		b.v = Vector2.from_angle(randf() * TAU) * randf_range(100, 380)
		b.c = c.lightened(randf() * 0.35)
		b.s = randf_range(3, 8)
		b.life = randf_range(0.25, 0.5)
		bits.append(b)


# --- drawing -----------------------------------------------------------------

func _draw_stage(ci: Control) -> void:
	if lv.is_empty():
		return
	var o := Vector2(0, TOP) + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * (0.3 if Save.calm else 1.0)
	_draw_track(ci, o)
	for p in pairs:
		var gy := sy_of(p.y)
		if gy < -50.0:
			break
		if gy < H + 40.0 and p.fade < 1.0:
			_draw_pair(ci, o, p, gy)
	_draw_boss(ci, o)
	for fr in fruits:
		if fr.dead:
			continue
		var fy := sy_of(fr.y)
		if fy < -60.0:
			break
		Art.ellipse(ci, o + Vector2(fr.x, fy + fr.r * 0.9), fr.r * 0.8, fr.r * 0.22, Color(Pal.INK, 0.08))
		var bob := sin(_time * 7.0 + fr.y * 0.05) * 2.0
		MarchArt.fruit(ci, o + Vector2(fr.x, fy + bob), fr.r, fr.f, fr.hurt, _time)
		if fr.hp < fr.max_hp and fr.kind > 0:
			var bw := fr.r * 1.4
			var bar := Rect2(o + Vector2(fr.x - bw * 0.5, fy - fr.r - 14.0), Vector2(bw, 6.0))
			Ui.rrect(ci, bar, Color(Pal.INK, 0.15), 3)
			Ui.rrect(ci, Rect2(bar.position, Vector2(bw * fr.hp / fr.max_hp, 6.0)), Pal.CANDY[fr.f].darkened(0.1), 3)
	for s in shots:
		MarchArt.bean(ci, o + s.p, Pal.CANDY[s.f])
	_draw_squad(ci, o)
	for b in bits:
		var k := clampf(b.t / b.life, 0.0, 1.0)
		match b.kind:
			0:
				Art.circle(ci, o + b.p, b.s * (1.0 - k), b.c)
			1:
				var e := 1.0 - pow(1.0 - k, 3.0)
				ci.draw_arc(o + b.p, maxf(1.0, b.s * e), 0, TAU, 40, Color(b.c, (1.0 - k) * 0.9), maxf(1.0, 12.0 * (1.0 - k)), true)
			2:
				var fs := int(34 * minf(1.0, 0.5 + b.t * 6.0))
				Ui.text_centered(ci, Ui.BOLD, b.text, o + b.p + Vector2(0, 3), fs, Color(Color.WHITE, (1.0 - k * k) * 0.9))
				Ui.text_centered(ci, Ui.BOLD, b.text, o + b.p, fs, Color(b.c, 1.0 - k * k))
	# hide whatever is still sliding in above the track
	ci.draw_rect(Rect2(-60.0, -600.0, W + 120.0, TOP + 600.0), info.get("bg", Pal.BG))
	_draw_hud(ci)


func _draw_track(ci: Control, o: Vector2) -> void:
	var base := Color("fdf1f6")
	Ui.rrect(ci, Rect2(o, Vector2(W, H)), base, 40)
	# soft bands roll past so the march feels like movement
	var band := 180.0
	var y := fposmod(scroll, band * 2.0) - band * 2.0
	while y < H:
		var r := Rect2(o.x + 18.0, o.y + maxf(y, 0.0), W - 36.0, minf(y + band, H) - maxf(y, 0.0))
		if r.size.y > 0.0:
			ci.draw_rect(r, Color("f9e4ee"))
		y += band * 2.0
	# candy-cane rails
	for x0: float in [0.0, W - 18.0]:
		ci.draw_rect(Rect2(o + Vector2(x0, 30.0), Vector2(18.0, H - 60.0)), Color.WHITE)
		var sy := fposmod(scroll, 36.0)
		var yy := 30.0 + sy - 36.0
		while yy < H - 30.0:
			var a := maxf(yy, 30.0)
			var b := minf(yy + 14.0, H - 30.0)
			if b > a:
				ci.draw_rect(Rect2(o + Vector2(x0, a), Vector2(18.0, b - a)), Color("ff7b8f"))
			yy += 36.0
	# the middle: which gate you'll take
	var dash := 26.0
	var d0 := fposmod(scroll, dash * 2.0) - dash * 2.0
	while d0 < H - 40.0:
		var a2 := maxf(d0, 40.0)
		var b2 := minf(d0 + dash, H - 40.0)
		if b2 > a2:
			ci.draw_line(o + Vector2(W * 0.5, a2), o + Vector2(W * 0.5, b2), Color("efd2df"), 4.0, true)
		d0 += dash * 2.0
	# how far shots reach
	var reach := LINE - 34.0 - MarchGen.RANGE
	for i in range(0, int(W - 60.0), 22):
		Art.circle(ci, o + Vector2(30.0 + i, reach), 2.0, Color("ecc9d9"))


func _gate_color(sd: Door) -> Color:
	match sd.k:
		"fl":
			return Pal.CANDY[sd.v]
		"mul":
			return Color("f5a623") if sd.v >= 2 else Color("b8b4d0")
	return Pal.GOOD if sd.v >= 0 else Pal.BAD


func _draw_pair(ci: Control, o: Vector2, p: Pair, gy: float) -> void:
	for i in 2:
		var sd := p.sides[i]
		var col := _gate_color(sd)
		var a := 1.0 - p.fade
		var grow := 0.0
		if p.done:
			a *= 1.0 if i == p.took else 0.4
			grow = p.fade * 18.0 if i == p.took else 0.0
		var pulse := sd.pulse * 6.0
		var r := Rect2(o + Vector2(i * W * 0.5 + 16.0, gy - GATE_H * 0.5), Vector2(W * 0.5 - 32.0, GATE_H)).grow(grow + pulse)
		Ui.rrect(ci, Rect2(r.position + Vector2(0, 5), r.size), Color(col.darkened(0.3), 0.35 * a), 24)
		Ui.rrect(ci, r, Color(col, 0.92 * a), 24)
		Ui.rrect(ci, r.grow(-6.0), Color(col.lightened(0.55), 0.8 * a), 19)
		var c := r.get_center()
		var ink_c := Color(col.darkened(0.42), a)
		if sd.k == "fl":
			var name := MarchGen.FLAVOURS[sd.v]
			var tw := Ui.BOLD.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			var x0 := c.x - (tw + 80.0) * 0.5
			MarchArt.fruit(ci, Vector2(x0 + 17.0, c.y), 17.0, sd.v, 0.0, _time)
			Ui.text_centered(ci, Ui.BOLD, name, Vector2(x0 + 44.0 + tw * 0.5, c.y), 22, ink_c)
			Art.glyph(ci, Vector2(x0 + tw + 66.0, c.y), 26.0, sd.v, ink_c)
		else:
			Ui.text_centered(ci, Ui.BOLD, MarchGen.gate_text({"k": sd.k, "v": sd.v}), c, 38, ink_c)
			if sd.prog > 0.0 and not p.done:
				var bw := r.size.x - 60.0
				var bar := Rect2(r.position.x + 30.0, r.end.y - 14.0, bw, 6.0)
				Ui.rrect(ci, bar, Color(col.darkened(0.3), 0.25 * a), 3)
				Ui.rrect(ci, Rect2(bar.position, Vector2(bw * clampf(sd.prog / sd.need, 0.0, 1.0), 6.0)), Color(col.darkened(0.2), a), 3)
	# jelly posts
	var a2 := 1.0 - p.fade
	for x: float in [10.0, W * 0.5, W - 10.0]:
		Art.circle(ci, o + Vector2(x, gy + 4.0), 13.0, Color(Pal.INK, 0.12 * a2))
		Art.circle(ci, o + Vector2(x, gy), 12.0, Color(Color.WHITE, a2))
		Art.circle(ci, o + Vector2(x, gy), 6.0, Color(accent, a2))


func _draw_boss(ci: Control, o: Vector2) -> void:
	if boss_dead or boss_y < -MarchGen.BOSS_R * 1.4:
		return
	var layers: Array = lv.boss.layers
	var c := o + Vector2(boss_x, boss_y)
	var R := MarchGen.BOSS_R
	Art.ellipse(ci, c + Vector2(0, R * 0.95), R * 0.8, R * 0.18, Color(Pal.INK, 0.1))
	# layers still to go show as rims around the current one
	var rest := layers.size() - boss_layer
	for i in range(rest - 1, 0, -1):
		var li: int = layers[boss_layer + i]
		var rr := R * (1.0 + i * 0.09)
		Art.circle(ci, c, rr, Pal.CANDY[li].darkened(0.1))
		Art.circle(ci, c, rr - 4.0, Pal.CANDY[li])
	var cur: int = layers[boss_layer]
	var wob := 1.0 + sin(_time * 5.0) * 0.02 + boss_hurt * 0.05
	MarchArt.fruit(ci, c + Vector2(0, (1.0 - wob) * R), R * 0.86 * wob, cur, boss_hurt * 0.6, _time)
	# hp ring
	var k := clampf(boss_hp / maxf(0.001, boss_max), 0.0, 1.0)
	ci.draw_arc(c, R * (1.0 + rest * 0.09) + 10.0, -PI * 0.5, -PI * 0.5 + TAU * k, 64, Pal.CANDY[cur].darkened(0.25), 8.0, true)


func _draw_squad(ci: Control, o: Vector2) -> void:
	var col := Pal.CANDY[f].lerp(Color.WHITE, snappedf(_flash, 0.1) * 0.6)
	col = col.lerp(Pal.BAD, snappedf(_hurt, 0.1) * 0.5)
	var shown := mini(n, 30)
	var s := 15.0
	var spots: Array[Vector2] = []
	for i in shown:
		var rr := 13.0 * sqrt(i + 0.3)
		var a := i * 2.39996
		spots.append(Vector2(cos(a) * rr * 1.25, sin(a) * rr * 0.55))
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	var c := o + Vector2(sx, LINE)
	Art.ellipse(ci, c + Vector2(0, s * 1.1), 30.0 + sqrt(float(shown)) * 12.0, 12.0 + sqrt(float(shown)) * 3.0, Color(Pal.INK, 0.08))
	var walk := _time * 11.0 if running and not over else 0.0
	for i in spots.size():
		var p := spots[i]
		var bob := absf(sin(walk + i * 1.7)) * 3.0
		MarchArt.bear(ci, c + p - Vector2(0, bob), s, col, walk + i * 1.7)
	# headcount
	var txt := str(roundi(_n_vis))
	var top := c + Vector2(0, -36.0 - sqrt(float(shown)) * 7.0)
	var tw := Ui.BOLD.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 30.0
	Ui.rrect(ci, Rect2(top - Vector2(tw * 0.5, 20.0) + Vector2(0, 3), Vector2(tw, 40)), Color(Pal.INK, 0.12), 20)
	Ui.rrect(ci, Rect2(top - Vector2(tw * 0.5, 20.0), Vector2(tw, 40)), Color.WHITE, 20)
	Ui.text_centered(ci, Ui.BOLD, txt, top, 28, Pal.CANDY[f].darkened(0.3))


func _draw_hud(ci: Control) -> void:
	Ui.rrect(ci, Rect2(0, 0, W, TOP - 16.0), Color.WHITE, 36)
	var y := (TOP - 16.0) * 0.5
	MarchArt.bear(ci, Vector2(42, y + 2), 15.0, Pal.CANDY[f])
	ci.draw_string(Ui.BOLD, Vector2(68, y + 11), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Pal.INK)
	MarchArt.fruit(ci, Vector2(158, y), 17.0, f, 0.0, _time)
	ci.draw_string(Ui.BOLD, Vector2(184, y + 9), MarchGen.FLAVOURS[f], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Pal.CANDY[f].darkened(0.3))
	var layers: Array = lv.boss.layers
	var x0 := 350.0
	var x1 := W - 34.0
	if boss_parked or boss_y > 0.0:
		# boss layers, left to right
		var step := minf(56.0, (x1 - x0) / maxf(1.0, layers.size()))
		for i in layers.size():
			var c := Vector2(x1 - (layers.size() - 1 - i) * step - 16.0, y)
			var li: int = layers[i]
			if i < boss_layer:
				Art.circle(ci, c, 14.0, Color("ece8f4"))
				Ui.text_centered(ci, Ui.BOLD, "✓", c, 18, Pal.MUTED)
			else:
				MarchArt.fruit(ci, c, 15.0 if i > boss_layer else 18.0, li, 0.0, _time)
				if i == boss_layer:
					ci.draw_arc(c, 25.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(boss_hp / boss_max, 0.0, 1.0), 32, Pal.CANDY[li].darkened(0.2), 5.0, true)
		return
	# progress toward the boss
	var bar := Rect2(x0, y - 9.0, x1 - x0 - 40.0, 18.0)
	Ui.rrect(ci, bar, Color("f6e3ee"), 9)
	var k := clampf(scroll / maxf(1.0, lv.boss.park), 0.0, 1.0)
	if k > 0.02:
		Ui.rrect(ci, Rect2(bar.position, Vector2(maxf(18.0, bar.size.x * k), 18.0)), accent, 9)
	MarchArt.fruit(ci, Vector2(x1 - 14.0, y), 18.0, layers[0], 0.0, _time)
