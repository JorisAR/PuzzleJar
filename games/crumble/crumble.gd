extends GameScreen
## Bomb survival, two ways.
##   Hold Out: last until the storm ends while the ground under you falls apart.
##   Dig Out:  you can't dig, but the bombs can. Lure them down to the buried jar.
##
## Fling controls: drag back anywhere and let go; time slows while you aim.
## Thumb controls: drag sideways to run, flick up to jump.

const G := 1500.0
const BOMB_G := 820.0
const R := 22.0                 # blob radius
const W := 720.0
const HOLD_H := 1120.0
const LAVA := 1078.0
const MAX_FLING := 1020.0
const STEP := 1.0 / 90.0
const MAX_PIECES := 12
const ENDLESS := 600.0
const S := preload("res://games/crumble/storm.gd")


class Bomb:
	var type := 0
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var r := 16.0
	var fuse := -1.0             # counting down once >= 0
	var ang := 0.0
	var touched := false
	var drilling := false
	var trail := 0.0
	var land := Vector2.INF      # predicted landing point
	var kicked := 0.0
	var dead := false


class Warn:
	var type := 0
	var x := 0.0
	var t := 0.0
	var aim := false
	var jitter := 0.0


class Bit:
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var c := Color.WHITE
	var s := 4.0
	var t := 0.0
	var life := 0.6
	var kind := 0                # 0 chip, 1 smoke, 2 ring, 3 text
	var a := 0.0
	var text := ""


class Gem:
	var p := Vector2.ZERO
	var t := 0.0
	var heart := false


var dig := false
var field: CrumbleField
var pieces: Array[CrumblePiece] = []
var bombs: Array[Bomb] = []
var warns: Array[Warn] = []
var bits: Array[Bit] = []
var gems: Array[Gem] = []
var events: Array[Dictionary] = []
var next_event := 0
var clock := 0.0
var time_total := 30.0
var world_h := HOLD_H
var goal := Vector2.ZERO
var start_y := 0.0

var pos := Vector2.ZERO
var vel := Vector2.ZERO
var hearts := 3
var hearts_max := 3
var endless := false
var score := 0.0
var mult := 1.0
var invuln := 0.0
var bot := Vector2.ZERO          # test harness: fling on the next step
var god := false                 # test harness
var prof := 0                    # microseconds spent in the last _process

var _mult_t := 0.0
var _ground_t := 0.0             # time since last touching something standable
var _wall_t := 1.0
var _wall_n := Vector2.ZERO
var _air := 1
var _stuck := 0.0
var _sq := 0.0
var _blink := 2.0
var _running := false
var _ended := false
var _acc := 0.0
var _real := 0.0
var _scale_t := 1.0
var _slow := 1.0                 # slow-motion charge
var _hitstop := 0.0
var _shake := 0.0
var _flash := 0.0
var _island_t := 0.0
var _gem_t := 4.0
var _gem_rng := RandomNumberGenerator.new()
var _heart_given := false
var _cam := 0.0
var _sky: Array = S.SKIES[0]
var _boom_ph := 0.0

# laser and nuke are one-at-a-time set pieces
var _laser := -1.0               # seconds since it started, -1 = off
var _laser_dir := 1.0
var _laser_burn := 0.0
var _nuke := -1.0
var _nuke_p := Vector2.ZERO
var _banner := ""
var _banner_t := 0.0
var _covered := false
var _siren := 0.0

# touch
var _touch := false
var _from := Vector2.ZERO
var _at := Vector2.ZERO
var _axis := 0.0
var _stick := Stick.new()        # thumb controls

var _arena: Control
var _world: Node2D
var _terrain: Sprite2D
var _piece_root: Node2D
var _over_draw: Node2D
var _bar: Panel
var _hud: Control
var _mat: ShaderMaterial


class Painter:
	extends Control
	var paint := Callable()

	func _draw() -> void:
		paint.call(self)


class Painter2D:
	extends Node2D
	var paint := Callable()

	func _draw() -> void:
		paint.call(self)


# --- setup -------------------------------------------------------------------

func _setup() -> void:
	dig = info.id == "dig_out"
	tools = []
	rule = _rule_text()
	var arena := Painter.new()
	arena.paint = _draw_sky
	arena.clip_contents = true
	arena.mouse_filter = MOUSE_FILTER_STOP
	arena.gui_input.connect(_arena_input)
	_arena = arena
	add_child(_arena)
	move_child(_arena, 0)
	_world = Node2D.new()
	_arena.add_child(_world)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://games/crumble/terrain.gdshader")
	_terrain = Sprite2D.new()
	_terrain.centered = false
	_terrain.scale = Vector2.ONE * CrumbleField.CELL
	_terrain.material = _mat
	_terrain.texture_filter = TEXTURE_FILTER_LINEAR
	_world.add_child(_terrain)
	_piece_root = Node2D.new()
	_world.add_child(_piece_root)
	var o := Painter2D.new()
	o.paint = _draw_over
	_over_draw = o
	_world.add_child(_over_draw)
	_bar = Panel.new()
	_bar.mouse_filter = MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("panel", Ui.box(Color(1, 1, 1, 0.93), 40, 16, 0.16))
	add_child(_bar)
	move_child(_bar, 1)
	var hud := Painter.new()
	hud.paint = _draw_hud
	hud.mouse_filter = MOUSE_FILTER_IGNORE
	_hud = hud
	add_child(_hud)


func _rule_text() -> String:
	if Save.thumb:
		return "Drag to run, flick up to jump."
	return "Drag back and let go to fling."


func _describe(d: int) -> String:
	var deep: bool = info.id == "dig_out" # also asked before _setup, by the start sheet
	var p := tuned(S.params(deep, d))
	if deep:
		return "%d m down, %s" % [roundi(p.depth / 20.0), "no clock" if p.time >= ENDLESS else "%d seconds" % int(p.time)]
	var extra := ""
	if p.nukes > 0:
		extra = ", lasers and nukes"
	elif p.lasers > 0:
		extra = ", sky laser"
	if p.time >= ENDLESS:
		return "Endless%s" % extra
	return "Last %d seconds%s" % [int(p.time), extra]


func _options() -> Array[Dictionary]:
	if info.id == "dig_out":
		return [
			Rules.row("time", "Clock", ["Auto", "60 s", "90 s", "150 s", "Off"], [null, 60.0, 90.0, 150.0, ENDLESS]),
			Rules.row("depth", "Depth", ["Auto", "25 m", "40 m", "60 m", "80 m"], [null, 500.0, 800.0, 1200.0, 1600.0]),
			Rules.row("hearts", "Hearts", ["1", "3", "5"], [1, 3, 5], 1),
			Rules.row("pace", "Bombs", ["Fewer", "Normal", "More"], [0.6, 1.0, 1.5], 1),
		]
	return [
		Rules.row("time", "Storm length", ["Auto", "20 s", "40 s", "60 s", "90 s", "Endless"], [null, 20.0, 40.0, 60.0, 90.0, ENDLESS]),
		Rules.row("world", "World", ["Any", "Tower", "Islands", "Hill", "Bridge"], [null, 0, 1, 2, 3]),
		Rules.row("hearts", "Hearts", ["1", "3", "5"], [1, 3, 5], 1),
		Rules.row("pace", "Bombs", ["Fewer", "Normal", "More"], [0.6, 1.0, 1.5], 1),
		Rules.row("lasers", "Sky lasers", ["Auto", "None", "Some", "Lots"], [null, 0, 1, 3]),
		Rules.row("nukes", "Nukes", ["Auto", "None", "Some", "Lots"], [null, 0, 1, 3]),
	]


func _sheet_extra(s: Sheet) -> void:
	s.add_toggle("Thumb controls", Save.thumb, func(v: bool) -> void:
		Save.set_setting("thumb", v)
		if _rule:
			_rule.text = _rule_text())


func _start() -> void:
	for pc in pieces:
		pc.sprite.queue_free()
	pieces.clear()
	bombs.clear()
	warns.clear()
	bits.clear()
	gems.clear()
	var r := rng()
	var p := tuned(S.params(dig, diff))
	time_total = p.time
	endless = time_total >= ENDLESS
	hearts_max = p.get("hearts", 3)
	clock = 0.0
	next_event = 0
	_sky = S.SKIES[r.randi_range(0, S.SKIES.size() - 1)]
	_mat.set_shader_parameter("shade", (_sky[0] as Color).lerp(Color.BLACK, 0.15))
	world_h = HOLD_H if not dig else snappedf(420.0 + p.depth + 340.0, CrumbleField.CELL)
	var f := CrumbleField.new(Vector2(W, world_h))
	if dig:
		goal = S.build_dig(f, p.depth, r)
	else:
		var kind := r.randi_range(0, S.WORLD_NAMES.size() - 1)
		S.build_hold(f, p.get("world", kind), r)
	await get_tree().process_frame
	if not is_inside_tree():
		return
	f.seal()
	for group in f.find_loose(): # a cave can cut something free: tidy it away before we start
		f.extract(group)
	f.loose = false
	events = S.schedule(dig, diff, r, p)
	_gem_rng.seed = r.randi()
	field = f
	field.upload()
	_terrain.texture = field.tex
	_arena.queue_redraw()
	pos = Vector2(360, field.top_at(360) - R - 40.0)
	start_y = pos.y
	vel = Vector2.ZERO
	hearts = hearts_max
	score = 0.0
	mult = 1.0
	invuln = 0.0
	_air = 1
	_stuck = 0.0
	_running = false
	_ended = false
	_acc = 0.0
	_slow = 1.0
	_scale_t = 1.0
	_hitstop = 0.0
	_shake = 0.0
	_flash = 0.0
	_gem_t = 4.0
	_heart_given = false
	_laser = -1.0
	_nuke = -1.0
	_banner_t = 0.0
	_touch = false
	_axis = 0.0
	_layout_play()
	_cam = _cam_target()
	_rule.text = _rule_text()
	_rule.modulate.a = 1.0


func _layout_play() -> void:
	Ui.place(_arena, Rect2(Vector2.ZERO, size))
	Ui.place(_hud, Rect2(Vector2.ZERO, size))
	Ui.place(_bar, Rect2(column.position - Vector2(10, 10), Vector2(column.size.x + 20, 206)))
	_cam = _cam_target()


func _sc() -> float:
	return minf(1.0, size.x / W)


func _view_h() -> float:
	return size.y / _sc()


func _cam_target() -> float:
	if not dig:
		return HOLD_H - _view_h()
	return clampf(pos.y - _view_h() * 0.52, -400.0, world_h - 60.0 - _view_h())


func _to_world(p: Vector2) -> Vector2:
	return (p - _world.position) / _sc()


func _on_restart() -> void:
	load_puzzle(seed_value, diff)


# --- input -------------------------------------------------------------------

func _arena_input(e: InputEvent) -> void:
	if over or paused or field == null:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_touch = true
			_stick.press(e.position)
			_from = e.position
			_at = e.position
		elif _touch:
			_touch = false
			_axis = 0.0
			if not Save.thumb:
				_release_fling(_pull())
	elif e is InputEventMouseMotion and _touch:
		_at = e.position
		if Save.thumb:
			_stick.move(e.position)
			_axis = _stick.vec().x
			var o := _at - _from # _from.y rides the lowest point, so a flick up always reads as one
			if o.y < -46.0:
				_from.y = _at.y
				_jump()
			elif o.y > 0.0:
				_from.y = _at.y


func _pull() -> Vector2:
	var d := (_from - _at) / _sc()
	if d.length() < 22.0:
		return Vector2.ZERO
	return (d * 5.6).limit_length(MAX_FLING)


func _can_fling() -> bool:
	return _ground_t < 0.12 or _air > 0


func _release_fling(v: Vector2) -> void:
	if v == Vector2.ZERO or over:
		return
	_go_live()
	if not _can_fling():
		Sfx.play("tap", 0.6)
		return
	if _ground_t >= 0.12:
		_air -= 1
		_ring(pos, 34.0, Color(1, 1, 1, 0.8))
	vel = v
	_ground_t = 1.0
	_wall_t = 1.0
	_sq = 0.28
	Sfx.play("pop", remap(v.length(), 200, MAX_FLING, 0.8, 1.3), -3.0)
	Save.buzz(10)


func _jump() -> void:
	_go_live()
	if not _can_fling():
		return
	if _ground_t >= 0.12:
		_air -= 1
		_ring(pos, 30.0, Color(1, 1, 1, 0.8))
	if _wall_t < 0.15 and _ground_t >= 0.0 and absf(_wall_n.x) > 0.7:
		vel.x = _wall_n.x * 420.0
	vel.y = -690.0
	_ground_t = 1.0
	_wall_t = 1.0
	_sq = 0.25
	Sfx.play("pop", 1.1, -4.0)
	Save.buzz(8)


func _go_live() -> void:
	if not _running and not _ended:
		_running = true
		Fx.fade(_rule, 0.0, 0.3)


func _key_axis() -> float:
	var v := Input.get_axis("ui_left", "ui_right")
	if Input.is_physical_key_pressed(KEY_A): v -= 1.0
	if Input.is_physical_key_pressed(KEY_D): v += 1.0
	return clampf(v, -1.0, 1.0)


func _unhandled_key_input(e: InputEvent) -> void:
	if not over and not paused and e.is_pressed() and not e.is_echo() and e is InputEventKey:
		if e.physical_keycode in [KEY_SPACE, KEY_W, KEY_UP]:
			_jump()


# --- loop --------------------------------------------------------------------

func _process(dt: float) -> void:
	super(dt)
	if field == null or paused:
		return
	if not Fx.lively((_running and not _ended) or bot != Vector2.ZERO): # waiting for the first move, or long over
		return
	var t0 := Time.get_ticks_usec()
	dt = minf(dt, 0.05)
	_real += dt
	var aiming := _touch and not Save.thumb and not over and _pull() != Vector2.ZERO and _can_fling()
	_slow = clampf(_slow + (-dt / 1.3 if aiming and _running else dt / 2.2), 0.0, 1.0)
	var want := 1.0
	if aiming and _slow > 0.0:
		want = 0.2
	if _hitstop > 0.0:
		_hitstop -= dt
		want = 0.06
		_scale_t = 0.06
	_scale_t = lerpf(_scale_t, want, Fx.damp(16.0, dt))
	_acc += dt * _scale_t
	var n := 0
	while _acc >= STEP and n < 6:
		_acc -= STEP
		n += 1
		_sim(STEP)
	if n == 6:
		_acc = 0.0
	if field.loose:
		_island_t -= dt
		if _island_t <= 0.0:
			_island_t = 0.09
			_break_loose()
	field.upload()
	for pc in pieces:
		pc.sync()
	_cam = lerpf(_cam, _cam_target(), Fx.damp(6.0, dt))
	_shake = lerpf(_shake, 0.0, Fx.damp(7.0, dt))
	_flash = maxf(0.0, _flash - dt * 2.2)
	_sq = lerpf(_sq, 0.0, Fx.damp(9.0, dt))
	_banner_t = maxf(0.0, _banner_t - dt)
	var jitter := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * (0.3 if Save.calm else 1.0)
	_world.scale = Vector2.ONE * _sc()
	_world.position = Vector2((size.x - W * _sc()) * 0.5, -_cam * _sc()) + jitter
	if dig:
		_arena.queue_redraw()
	_over_draw.queue_redraw()
	_hud.queue_redraw()
	prof = Time.get_ticks_usec() - t0


func _sim(dt: float) -> void:
	if _running and not _ended:
		clock += dt
		_mult_t -= dt
		if _mult_t <= 0.0:
			mult = maxf(1.0, mult - dt * 1.5)
		score += 10.0 * mult * dt
		_storm(dt)
		if not dig:
			_pickups(dt)
		if clock >= time_total and not endless:
			_finish(not dig)
	invuln = maxf(0.0, invuln - dt)
	_step_player(dt)
	for b in bombs:
		_step_bomb(b, dt)
	bombs = bombs.filter(func(b: Bomb) -> bool: return not b.dead)
	_step_pieces(dt)
	if _laser >= 0.0:
		_step_laser(dt)
	if _nuke >= 0.0:
		_step_nuke(dt)
	for b in bits:
		b.t += dt
		if b.kind == 0:
			b.v.y += 1100.0 * dt
			b.a += b.v.x * 0.02 * dt
		elif b.kind == 1:
			b.v *= 1.0 - 2.4 * dt
		b.p += b.v * dt
	if not bits.is_empty() and bits[0].t > bits[0].life:
		bits = bits.filter(func(b: Bit) -> bool: return b.t < b.life)


# --- storm -------------------------------------------------------------------

func _storm(dt: float) -> void:
	if endless and next_event >= events.size() and not events.is_empty():
		next_event = 0 # round again
		for e in events:
			e.t += ENDLESS
	while next_event < events.size() and clock >= events[next_event].t:
		var e := events[next_event]
		next_event += 1
		match int(e.type):
			S.LASER:
				_laser = 0.0
				_laser_dir = 1.0 if e.x < 0.5 else -1.0
				_say("SKY LASER  ·  GET UNDER SOMETHING")
			S.NUKE:
				_nuke = 0.0
				_nuke_p = Vector2(lerpf(230.0, 490.0, e.x), _cam - 90.0)
				_say("NUKE  ·  PUT A WALL BETWEEN YOU")
			_:
				var wn := Warn.new()
				wn.type = e.type
				wn.aim = e.aim
				wn.jitter = (e.x - 0.5) * 200.0
				wn.x = lerpf(40.0, W - 40.0, e.x)
				if wn.aim:
					var at_x := pos.x + vel.x * 0.4
					if dig: # lean toward the jar, so there's always a way forward
						at_x = lerpf(at_x, goal.x, 0.35)
					wn.x = clampf(at_x + wn.jitter, 30.0, W - 30.0)
				warns.append(wn)
	for wn in warns:
		wn.t += dt
		if wn.t >= 0.75:
			_spawn(wn)
	warns = warns.filter(func(x: Warn) -> bool: return x.t < 0.75)


func _say(text: String) -> void:
	_banner = text
	_banner_t = 2.6
	Sfx.play("siren")
	Save.buzz(60)


func _spawn(wn: Warn) -> void:
	var b := Bomb.new()
	b.type = wn.type
	b.r = S.DEF[wn.type].r
	var y := _cam - 50.0
	if dig and field.top_at(wn.x) < y:
		y = -80.0 # it has to fall down the shaft like everything else
	b.p = Vector2(wn.x, y)
	b.v = Vector2(0, 420.0 if wn.type == S.DART else 160.0)
	bombs.append(b)


func _pickups(dt: float) -> void:
	_gem_t -= dt
	if _gem_t <= 0.0:
		_gem_t = 5.5
		var g := Gem.new()
		var x := _gem_rng.randf_range(90, W - 90)
		var y := field.top_at(x)
		g.p = Vector2(x, clampf((y if y < LAVA else 640.0) - 62.0, 200.0, 940.0))
		if not _heart_given and hearts < hearts_max and clock > time_total * 0.5:
			g.heart = true
			_heart_given = true
		gems.append(g)
		if gems.size() > 3:
			gems.pop_front()
	for g in gems:
		g.t += dt
		if g.p.distance_squared_to(pos) < 50.0 * 50.0:
			g.t = 99.0
			if g.heart:
				hearts = mini(hearts_max, hearts + 1)
				_float("+1", pos, Color("ff6b8a"))
			else:
				_bump_mult(0.5)
				_points(100)
			Sfx.note(mini(8, int(mult * 2.0)), -2.0)
			_ring(g.p, 40.0, Color("ffe27a"))
	gems = gems.filter(func(x: Gem) -> bool: return x.t < 9.0)


func _bump_mult(v: float) -> void:
	mult = minf(5.0, mult + v)
	_mult_t = 4.0


func _points(v: float) -> void:
	var got := v * mult
	score += got
	_float("+%d" % roundi(got), pos - Vector2(0, 30), Color("ffe27a"))


# --- the blob ----------------------------------------------------------------

func _step_player(dt: float) -> void:
	if bot != Vector2.ZERO:
		var b := bot
		bot = Vector2.ZERO
		_release_fling(b)
	_ground_t += dt
	_wall_t += dt
	var axis := clampf(_axis + _key_axis(), -1.0, 1.0)
	if over or _ended:
		axis = 0.0
	if axis != 0.0:
		_go_live()
		var grip := 2900.0 if _ground_t < 0.1 else 1700.0
		vel.x = move_toward(vel.x, axis * 350.0, grip * dt)
	vel.y += G * dt
	if _wall_t < 0.08 and vel.y > 90.0: # cling and slide
		vel.y = lerpf(vel.y, 90.0, minf(1.0, 14.0 * dt))
	vel = vel.limit_length(1250.0)
	var steps := maxi(1, ceili(vel.length() * dt / 7.0))
	for i in steps:
		pos += vel * dt / steps
		if pos.x < R:
			pos.x = R
			_contact(Vector2.RIGHT, 0.0, axis, dt)
		elif pos.x > W - R:
			pos.x = W - R
			_contact(Vector2.LEFT, 0.0, axis, dt)
		var c := field.hit_circle(pos, R)
		if c.z > 0.0:
			var n := Vector2(c.x, c.y)
			pos += n * minf(c.z, 9.0)
			_contact(n, 0.0, axis, dt / steps)
		for pc in pieces:
			var h := pc.hit_circle(pos, R)
			if h.z > 0.0:
				var pn := Vector2(h.x, h.y)
				pos += pn * minf(h.z, 10.0)
				var slam := pc.point_vel(pos - pn * R).dot(pn) - vel.dot(pn)
				if slam > 420.0 and pn.y > 0.25 and pc.cells > 90:
					_hurt(1, pn * 300.0)
				_contact(pn, pc.point_vel(pos - pn * R).dot(pn), axis, dt / steps)
				if pn.y < -0.6:
					pos.x += pc.vel.x * dt / steps
	if field.depth(pos) > 12.0:
		_stuck += dt
		if _stuck > 0.4:
			# squeezed solid: pop free, at a price
			_stuck = 0.0
			_hurt(1, Vector2(0, -500))
			_chips(field.carve(pos, 58.0), pos, 300.0)
			pos.y -= 10.0
	else:
		_stuck = 0.0
	if not dig and pos.y > LAVA - R * 0.5:
		pos.y = LAVA - R * 0.5
		_hurt(1, Vector2.ZERO)
		vel = Vector2(clampf((360.0 - pos.x) * 1.2, -260, 260), -1080.0)
		_air = 1
		Sfx.play("plop", 0.6)
	if pos.y < -600.0:
		vel.y = maxf(vel.y, 0.0)
	if dig and not _ended and _running and pos.distance_to(goal) < 46.0:
		_finish(true)


func _contact(n: Vector2, surf: float, axis: float, dt: float) -> void:
	var vn := vel.dot(n) - surf
	if vn < 0.0:
		if vn < -420.0:
			_sq = clampf(-vn / 1600.0, 0.0, 0.4)
			Sfx.play("plop", 1.5, -14.0)
		vel -= n * vn * (1.28 if vn < -380.0 else 1.0)
	if n.y < -0.45:
		_ground_t = 0.0
		_air = 1
		if axis == 0.0:
			vel.x *= 1.0 - minf(1.0, 7.5 * dt)
	elif absf(n.x) > 0.7:
		_wall_t = 0.0
		_wall_n = n
		_ground_t = minf(_ground_t, 0.02)
		_air = 1


func _hurt(dmg: int, kick: Vector2) -> void:
	if kick != Vector2.ZERO:
		vel = kick
	if invuln > 0.0 or _ended or not _running:
		return
	invuln = 1.8
	_hitstop = 0.1
	_shake = maxf(_shake, 16.0)
	Sfx.play("bad", 0.9)
	Save.buzz(50)
	mult = 1.0
	if god:
		return
	hearts -= dmg
	for i in 10:
		_chip(pos, Vector2.from_angle(randf() * TAU) * randf_range(120, 420), Color("ffd84d"), randf_range(4, 8))
	if hearts <= 0:
		hearts = 0
		_finish(false)


func _finish(won_it: bool) -> void:
	if _ended:
		return
	_ended = true
	_running = false
	_touch = false
	var key := Save.best_key(info.id, opts)
	var best: int = Save.best.get(key, 0)
	if won_it:
		score += hearts * 250.0
		for b in bombs:
			_ring(b.p, 40.0, Color.WHITE)
		bombs.clear()
		warns.clear()
	var pts := roundi(score)
	var tag := ""
	if pts > best:
		Save.best[key] = pts
		tag = "  ·  new best!" if best > 0 else ""
	if won_it:
		win(0.9, "%s points%s" % [_comma(pts), tag])
	elif dig:
		lose("Out of time" if hearts > 0 else "Blown away", "%d of %d m dug  ·  %s points%s" % [maxi(0, roundi((pos.y - start_y) / 20.0)), roundi((goal.y - start_y) / 20.0), _comma(pts), tag])
	elif endless:
		lose("Blown away", "%d seconds  ·  %s points%s" % [int(clock), _comma(pts), tag])
	else:
		lose("Blown away", "%d of %d seconds  ·  %s points%s" % [int(clock), int(time_total), _comma(pts), tag])
	Save.flush()


static func _comma(v: int) -> String:
	var s := str(v)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out


# --- bombs -------------------------------------------------------------------

func _step_bomb(b: Bomb, dt: float) -> void:
	if b.dead:
		return
	b.kicked = maxf(0.0, b.kicked - dt)
	if b.drilling:
		b.fuse -= dt
		var next := b.p + Vector2(0, 230.0 * dt)
		if field.mat_at(next + Vector2(0, b.r)) == CrumbleField.Mat.METAL and field.solid(next + Vector2(0, b.r)):
			b.fuse = -1.0
		b.p = next
		b.trail += 230.0 * dt
		if b.trail > 13.0:
			b.trail = 0.0
			_chips(field.carve(b.p, 19.0), b.p, 200.0, 3)
		b.ang += 22.0 * dt
		if b.fuse <= 0.0 or b.p.y > world_h:
			_explode(b)
		return
	b.v.y = minf(b.v.y + BOMB_G * dt, 760.0 if b.type != S.DART else 900.0)
	var steps := maxi(1, ceili(b.v.length() * dt / 8.0))
	for i in steps:
		b.p += b.v * dt / steps
		if b.p.x < b.r:
			b.p.x = b.r
			b.v.x = absf(b.v.x) * 0.7
		elif b.p.x > W - b.r:
			b.p.x = W - b.r
			b.v.x = -absf(b.v.x) * 0.7
		var c := field.hit_circle(b.p, b.r)
		if c.z <= 0.0:
			for pc in pieces:
				c = pc.hit_circle(b.p, b.r)
				if c.z > 0.0:
					break
		if c.z > 0.0:
			var n := Vector2(c.x, c.y)
			b.p += n * minf(c.z, 8.0)
			_bomb_touch(b, n)
			if b.dead or b.drilling:
				return
	b.ang += b.v.x * dt / b.r
	if b.fuse >= 0.0:
		b.fuse -= dt
		if b.fuse < 0.0:
			_explode(b)
			return
	# the kick
	if b.kicked <= 0.0 and b.p.distance_squared_to(pos) < (b.r + R) * (b.r + R) and not _ended:
		if b.type == S.DART or b.type == S.MINI:
			_explode(b)
			return
		var n2 := (b.p - pos).normalized()
		var hit := vel.length()
		b.v = n2 * maxf(340.0, hit * 1.05) + Vector2(0, -150.0)
		b.kicked = 0.25
		vel = vel * 0.82 - n2 * 40.0
		if b.fuse < 0.0 and S.DEF[b.type].fuse > 0.0:
			b.fuse = S.DEF[b.type].fuse
		if hit > 200.0:
			_hitstop = 0.035
			_bump_mult(0.25)
			_points(20)
		Sfx.play("tap", 0.7)
		Save.buzz(12)
	if not dig and b.p.y > LAVA:
		b.dead = true
		_ring(b.p, 26.0, Color("ffd08a"))
		Sfx.play("plop", 0.7, -8.0)
	elif b.p.y > world_h + 60.0:
		b.dead = true


func _bomb_touch(b: Bomb, n: Vector2) -> void:
	match b.type:
		S.DART, S.MINI, S.GUM:
			_explode(b)
			return
		S.DRILL:
			if n.y < -0.4 and not b.drilling:
				b.drilling = true
				b.fuse = S.DEF[S.DRILL].fuse * (1.5 if dig else 1.0)
				b.v = Vector2.ZERO
				Sfx.play("drill", 1.0, -4.0)
				return
	if not b.touched:
		b.touched = true
		Sfx.play("tap", 0.5, -8.0)
		if b.fuse < 0.0:
			b.fuse = S.DEF[b.type].fuse
	var vn := b.v.dot(n)
	if vn < 0.0:
		var e := 0.88 if b.type == S.BOUNCE else 0.32
		if b.type == S.BOUNCE and vn < -120.0:
			Sfx.play("plop", 1.8, -12.0)
		b.v -= n * vn * (1.0 + (e if vn < -70.0 else 0.0))
		b.v *= 0.985 if b.type != S.BOUNCE else 1.0


func _explode(b: Bomb) -> void:
	b.dead = true
	if b.type == S.GUM:
		field.add(b.p, S.DEF[S.GUM].blast, CrumbleField.Mat.GUM)
		Sfx.play("plop", 0.8)
		for i in 10:
			_chip(b.p, Vector2.from_angle(randf() * TAU) * randf_range(80, 300), Color("ff9ccb"), randf_range(4, 9))
		_ring(b.p, 70.0, Color("ff9ccb"))
		# never entomb the player in candy
		if pos.distance_to(b.p) < S.DEF[S.GUM].blast + R:
			var out := (pos - b.p).normalized() if pos.distance_to(b.p) > 1.0 else Vector2.UP
			pos = b.p + out * (S.DEF[S.GUM].blast + R + 1.0)
			vel = out * 260.0 + Vector2(0, -200)
		return
	_blast(b.p, _radius(b.type))
	if b.type == S.CLUSTER:
		for i in 5:
			var m := Bomb.new()
			m.type = S.MINI
			m.r = S.DEF[S.MINI].r
			m.p = b.p + Vector2(0, -6)
			m.v = Vector2((i - 2) * 130.0, -430.0 + absf(i - 2) * 50.0)
			m.kicked = 0.2
			_pending.append(m)


var _pending: Array[Bomb] = []


## Dig Out's bombs bite deeper: they're your shovel.
func _radius(type: int) -> float:
	return float(S.DEF[type].blast) * (lerpf(1.5, 1.15, Puzzle.k(diff)) if dig else 1.0)


func _blast(c: Vector2, radius: float) -> void:
	_boom_ph += 1.7
	var dist := c.distance_to(pos)
	var cover := field.blocked(c, pos, 26.0)
	var dir := (pos - c).normalized() if dist > 1.0 else Vector2.UP
	if dist < radius * 0.9 + 8.0 and not cover:
		_hurt(1, dir * 560.0 + Vector2(0, -220))
	elif dist < radius * 1.9 and _running:
		if not cover:
			vel += dir * 260.0 * (1.0 - dist / (radius * 1.9))
		if invuln <= 0.0:
			_bump_mult(0.5)
			_points(40)
	_chips(field.carve(c, radius, _boom_ph), c, 520.0)
	for pc in pieces:
		var off := pc.pos - c
		if off.length() < radius * 1.6 + pc.reach:
			if pc.carve(c, radius) > 0 and pc.cells < 26:
				pc.age = -99.0
			var away := off.normalized()
			pc.push(c + away * minf(off.length(), radius), away * pc.mass * 260.0)
	for o in bombs:
		if not o.dead:
			var d := o.p.distance_to(c)
			if d < radius + 10.0 and d > 0.5 and o.fuse != 0.0:
				o.fuse = minf(o.fuse, 0.14) if o.fuse >= 0.0 else 0.14
			if d < radius * 2.0 and d > 0.5:
				o.v += (o.p - c) / d * 420.0 * (1.0 - d / (radius * 2.0))
	_ring(c, radius * 1.25, Color("fff1c9"))
	for i in 7:
		_smoke(c + Vector2.from_angle(randf() * TAU) * radius * randf() * 0.6, radius * randf_range(0.25, 0.45))
	var close := clampf(1.0 - dist / 900.0, 0.15, 1.0)
	_shake = maxf(_shake, radius * 0.16 * close)
	_hitstop = maxf(_hitstop, 0.03 if radius < 100.0 else 0.12)
	Sfx.play("boom", clampf(80.0 / radius, 0.45, 1.5) * randf_range(0.93, 1.07), lerpf(-12.0, 0.0, close))
	Save.buzz(int(10 + radius * 0.15 * close))


# --- set pieces --------------------------------------------------------------

const LASER_WARN := 1.9
const LASER_SWEEP := 3.0
const LASER_HALF := 46.0


func _laser_x() -> float:
	var k := clampf((_laser - LASER_WARN) / LASER_SWEEP, 0.0, 1.0)
	var x := lerpf(-70.0, W + 70.0, k)
	return x if _laser_dir > 0.0 else W - x


## You can't outrun it: the only way to live is to have something over your head.
func _step_laser(dt: float) -> void:
	_laser += dt
	_covered = _roof_over(pos)
	if _laser < LASER_WARN:
		return
	if _laser > LASER_WARN + LASER_SWEEP:
		_laser = -1.0
		return
	var x := _laser_x()
	_shake = maxf(_shake, 4.0)
	_laser_burn -= dt
	if _laser_burn <= 0.0:
		_laser_burn = 0.045
		for k in 3:
			var lx := x + (k - 1) * LASER_HALF * 0.66
			var y := field.top_at(lx)
			if y < world_h:
				field.carve(Vector2(lx, y + 2.0), 21.0, _laser * 9.0)
				_chip(Vector2(lx, y), Vector2(randf_range(-140, 140), randf_range(-380, -120)), Color("ffd9f0"), 4.0)
				_smoke(Vector2(lx, y), 12.0)
		Sfx.play("zap", randf_range(0.95, 1.05), -10.0)
	for b in bombs:
		if absf(b.p.x - x) < LASER_HALF and not b.dead and not _roof_over(b.p):
			b.fuse = 0.0
	if absf(pos.x - x) < LASER_HALF + R * 0.5 and not _covered:
		_hurt(1, Vector2(_laser_dir * 260.0, -320.0))


func _roof_over(p: Vector2) -> bool:
	var wall := 0.0
	var y := p.y - R
	while y > maxf(0.0, p.y - 1000.0):
		if field.depth(Vector2(p.x, y)) > 0.0:
			wall += 6.0
			if wall >= 12.0:
				return true
		y -= 6.0
	for pc in pieces:
		if pc.pos.y < p.y and absf(pc.pos.x - p.x) < pc.reach and pc.depth(Vector2(p.x, pc.pos.y)) > 4.0:
			return true
	return false


## Drifts down on a parachute, then flattens anything it can see.
func _step_nuke(dt: float) -> void:
	_nuke += dt
	_covered = field.blocked(_nuke_p, pos, 22.0)
	_siren -= dt
	if _siren <= 0.0:
		_siren = 0.62
		Sfx.play("siren", 1.0 + _nuke * 0.05, -8.0)
	_nuke_p.y += lerpf(260.0, 150.0, clampf(_nuke / 2.0, 0.0, 1.0)) * dt
	_nuke_p.x += sin(_nuke * 2.0) * 16.0 * dt
	var landed := field.hit_circle(_nuke_p, 26.0).z > 0.0 or _nuke_p.y > LAVA - 40.0
	if not landed and _nuke < 7.5:
		return
	_nuke = -1.0
	_flash = 1.0
	if not _covered:
		_hurt(2, (pos - _nuke_p).normalized() * 760.0)
	elif _running:
		_bump_mult(1.0)
		_points(150)
	var at := _nuke_p
	invuln = maxf(invuln, 0.35) # cover means cover: the crater itself won't also get you
	_blast(at, 205.0)
	_ring(at, 520.0, Color.WHITE)
	_shake = 34.0
	Sfx.play("boom", 0.4, 3.0)


# --- pieces ------------------------------------------------------------------

func _break_loose() -> void:
	for group in field.find_loose():
		if pieces.size() >= MAX_PIECES:
			_weld(0)
		var pc := field.extract(group)
		if pc == null:
			for i in mini(5, group.size() + 1):
				var b := group[randi() % group.size()]
				@warning_ignore("integer_division")
				var at := Vector2(b % field.bw, b / field.bw) * 16.0 + Vector2(8, 8)
				_chip(at, Vector2(randf_range(-80, 80), randf_range(-100, 40)), CrumbleField.CHIP[field.mat_at(at)], 5.0)
			continue
		pc.make_sprite(_piece_root, _mat)
		pc.sync()
		pieces.append(pc)


func _step_pieces(dt: float) -> void:
	var i := 0
	while i < pieces.size():
		var pc := pieces[i]
		pc.step(dt, field, 1050.0)
		if pc.knocked and pc.cells > 120:
			_shake = maxf(_shake, minf(12.0, pc.cells * 0.008))
			Sfx.play("thud", clampf(700.0 / pc.cells, 0.5, 1.3), -8.0)
			for k in 4:
				_smoke(pc.pos + Vector2(randf_range(-1, 1) * pc.reach, pc.reach * 0.5), 12.0)
		for b in bombs:
			if not b.dead and pc.vel.length() > 260.0 and pc.hit_circle(b.p, b.r).z > 0.0 and b.fuse < 0.0 and S.DEF[b.type].fuse > 0.0:
				b.fuse = S.DEF[b.type].fuse
		var sunk := not dig and pc.pos.y - pc.reach * 0.4 > LAVA
		if pc.age < -50.0 or sunk or pc.pos.y > world_h + 300.0 or absf(pc.pos.x - W * 0.5) > W:
			if sunk:
				for k in 5:
					_smoke(Vector2(pc.pos.x + randf_range(-1, 1) * pc.reach, LAVA), 16.0)
				Sfx.play("plop", 0.5, -6.0)
			pc.sprite.queue_free()
			pieces.remove_at(i)
			continue
		if pc.rest > 0.4 or pc.age > 9.0:
			_weld(i)
			continue
		i += 1
	if not _pending.is_empty():
		bombs.append_array(_pending)
		_pending.clear()


func _weld(i: int) -> void:
	var pc := pieces[i]
	field.weld(pc)
	pc.sprite.queue_free()
	pieces.remove_at(i)


# --- particles ---------------------------------------------------------------

func _room() -> bool:
	return bits.size() < (60 if Save.calm else 150)


func _chip(p: Vector2, v: Vector2, c: Color, s: float) -> void:
	if not _room():
		return
	var b := Bit.new()
	b.p = p
	b.v = v
	b.c = c
	b.s = s
	b.life = randf_range(0.5, 1.0)
	b.a = randf() * TAU
	bits.append(b)


func _chips(gone: PackedInt32Array, c: Vector2, power: float, most := 16) -> void:
	for m in gone.size():
		if gone[m] <= 0:
			continue
		for i in mini(most, ceili(gone[m] / 18.0)):
			var d := Vector2.from_angle(randf() * TAU)
			_chip(c + d * randf_range(4, 30), d * power * randf_range(0.2, 1.0) + Vector2(0, -power * 0.35), CrumbleField.CHIP[m], randf_range(4, 10))


func _smoke(p: Vector2, s: float) -> void:
	if not _room():
		return
	var b := Bit.new()
	b.kind = 1
	b.p = p
	b.v = Vector2(randf_range(-70, 70), randf_range(-110, 20))
	b.s = s
	b.life = randf_range(0.4, 0.8)
	b.c = [Color("fff3d6"), Color("ffcf8a"), Color("6a5a78")].pick_random()
	bits.append(b)


func _ring(p: Vector2, s: float, c: Color) -> void:
	var b := Bit.new()
	b.kind = 2
	b.p = p
	b.s = s
	b.life = 0.32
	b.c = c
	bits.append(b)


func _float(text: String, p: Vector2, c: Color) -> void:
	var b := Bit.new()
	b.kind = 3
	b.p = p
	b.v = Vector2(0, -70)
	b.text = text
	b.life = 0.8
	b.c = c
	bits.append(b)


# --- drawing -----------------------------------------------------------------

func _draw_sky(ci: Control) -> void:
	var s := ci.size
	var top: Color = _sky[0]
	var mid: Color = _sky[1]
	var low: Color = _sky[2]
	var my := s.y * 0.58
	ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x, my), Vector2(0, my)]), PackedColorArray([top, top, mid, mid]))
	ci.draw_polygon(PackedVector2Array([Vector2(0, my), Vector2(s.x, my), s, Vector2(0, s.y)]), PackedColorArray([mid, mid, low, low]))
	var par := _cam * 0.12 if dig else 0.0
	for layer in 3:
		var c := top.lerp(mid, 0.35 + layer * 0.2)
		var base := s.y * (0.5 + layer * 0.12) - par * (layer + 1)
		var pts := PackedVector2Array([Vector2(0, s.y)])
		for i in 25:
			var x := s.x * i / 24.0
			pts.append(Vector2(x, base + sin(x * 0.006 * (layer + 1) + layer * 2.1) * 46.0 + sin(x * 0.017 + layer) * 18.0))
		pts.append(s)
		ci.draw_colored_polygon(pts, Color(c, 0.55))
	if dig: # underground backdrop
		var gy := (430.0 - _cam) * _sc()
		if gy < s.y:
			var x0 := (s.x - W * _sc()) * 0.5
			ci.draw_rect(Rect2(x0, gy, W * _sc(), s.y - gy), Color("4a3340"))
			for i in 40:
				var wx := fposmod(i * 197.3, W)
				var wy := 460.0 + fposmod(i * 331.7, world_h - 460.0)
				var by := (wy - _cam * 0.9 - 43.0) * _sc()
				if by > gy + 40.0:
					Art.circle(ci, Vector2(x0 + wx * _sc(), by), 10.0 + (i % 4) * 7.0, Color("5a4150"))


func _draw_over(ci: Node2D) -> void:
	if field == null:
		return
	if dig:
		_draw_goal(ci)
	for g in gems:
		_draw_gem(ci, g)
	for b in bombs:
		_draw_bomb(ci, b)
	for wn in warns:
		_draw_warn(ci, wn)
	if _nuke >= 0.0:
		_draw_nuke(ci)
	_draw_blob(ci)
	if not dig:
		_draw_lava(ci)
	for b in bits:
		_draw_bit(ci, b)
	if _laser >= 0.0:
		_draw_laser(ci)
	if _touch and not over:
		_draw_aim(ci)
	if _flash > 0.0:
		ci.draw_rect(Rect2(-600, _cam - 100, W + 1200, _view_h() + 200), Color(1, 1, 1, _flash * (0.45 if Save.calm else 0.9)))


func _draw_lava(ci: Node2D) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var x := W * i / 24.0
		pts.append(Vector2(x, LAVA + sin(x * 0.021 + _real * 2.0) * 5.0 + sin(x * 0.05 - _real * 1.4) * 3.0))
	var body := pts.duplicate()
	body.append(Vector2(W, LAVA + 200))
	body.append(Vector2(0, LAVA + 200))
	ci.draw_colored_polygon(body, Color("ff7a3d"))
	ci.draw_polyline(pts, Color("ffd06a"), 7.0, true)
	for i in 5:
		var k := fposmod(_real * 0.35 + i * 0.2, 1.0)
		Art.circle(ci, Vector2(fposmod(i * 173.0 + 60.0, W), LAVA + 30.0 - k * 18.0), 7.0 * sin(k * PI), Color("ffb25c"))


func _draw_goal(ci: Node2D) -> void:
	var t := _real
	for i in 3:
		Art.circle(ci, goal, 44.0 + i * 14.0 + sin(t * 3.0) * 4.0, Color(1.0, 0.85, 0.4, 0.12))
	Ui.rrect(ci, Rect2(goal.x - 24, goal.y - 20, 48, 48), Color(1, 1, 1, 0.9), 14)
	Ui.rrect(ci, Rect2(goal.x - 20, goal.y - 32, 40, 13), Pal.BRAND, 5)
	var cols := [Color("ff7466"), Color("3dbd86"), Color("ffc53d")]
	for i in 3:
		Art.circle(ci, goal + Vector2((i - 1) * 13.0, 16.0 - (i % 2) * 11.0), 8.0, cols[i])
	# pointer when it's off screen
	if goal.y > _cam + _view_h() - 40.0:
		var d := (goal - pos).normalized()
		var at := Vector2(clampf(goal.x, 60, W - 60), _cam + _view_h() - 70.0 + sin(t * 5.0) * 8.0)
		Art.circle(ci, at, 32, Color(1, 1, 1, 0.92))
		var a := d.angle()
		ci.draw_colored_polygon(PackedVector2Array([at + Vector2.from_angle(a) * 18.0, at + Vector2.from_angle(a + 2.4) * 15.0, at + Vector2.from_angle(a - 2.4) * 15.0]), accent)


func _draw_gem(ci: Node2D, g: Gem) -> void:
	var fade := clampf((9.0 - g.t) * 1.5, 0.0, 1.0)
	if g.t > 6.5 and fmod(g.t, 0.3) < 0.1:
		return
	var s := minf(1.0, g.t * 5.0)
	var p := g.p + Vector2(0, sin(_real * 3.0 + g.p.x) * 6.0)
	if g.heart:
		Art.heart(ci, p, 19.0 * s, Color("ff6b8a"))
		return
	Art.circle(ci, p, 26.0 * s, Color(1.0, 0.9, 0.5, 0.2 * fade))
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -19) * s, p + Vector2(15, 0) * s, p + Vector2(0, 19) * s, p + Vector2(-15, 0) * s]), Color("ffd84d"))
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -19) * s, p + Vector2(15, 0) * s, p + Vector2(0, 2) * s]), Color("fff0b0"))


func _draw_warn(ci: Node2D, wn: Warn) -> void:
	var k := wn.t / 0.75
	var col: Color = S.DEF[wn.type].color
	var y := _cam + 262.0 / _sc() if size.y > 0.0 else 0.0
	var s := 0.7 + 0.3 * sin(k * PI)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(wn.x - 17 * s, y), Vector2(wn.x + 17 * s, y), Vector2(wn.x, y + 24 * s)]), Color.WHITE)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(wn.x - 11 * s, y + 3), Vector2(wn.x + 11 * s, y + 3), Vector2(wn.x, y + 18 * s)]), col)


func _draw_bomb(ci: Node2D, b: Bomb) -> void:
	var col: Color = S.DEF[b.type].color
	var lit: bool = b.fuse >= 0.0 and not b.drilling
	# where it's coming down
	if not b.touched and not b.drilling and b.v.y > 0.0 and b.type != S.MINI:
		if Engine.get_process_frames() % 5 == 0 or b.land == Vector2.INF:
			var y := field.surface_below(b.p, 10.0)
			b.land = Vector2(b.p.x, y)
		if b.land.y < world_h:
			var n := int((b.land.y - b.p.y) / 26.0)
			for i in mini(n, 24):
				Art.circle(ci, Vector2(b.p.x, b.p.y + 30.0 + i * 26.0), 2.4, Color(1, 1, 1, 0.28))
			Art.ellipse(ci, Vector2(b.p.x, b.land.y), 20.0, 6.0, Color(col, 0.75))
	# how big it'll be
	if lit and b.fuse < 1.0:
		var rad := _radius(b.type)
		var k := 1.0 - b.fuse
		Art.circle(ci, b.p, rad, Color(1.0, 0.3, 0.3, 0.05 + 0.12 * k))
		ci.draw_arc(b.p, rad, 0, TAU, 40, Color(1, 1, 1, 0.25 + 0.4 * k), 2.5, true)
	var flash: bool = lit and sin(_real * (10.0 + 34.0 * clampf(1.0 - b.fuse, 0.0, 1.0))) > 0.2
	var body := Color.WHITE if flash else col
	match b.type:
		S.DART:
			var a := b.v.angle()
			var f := Vector2.from_angle(a)
			ci.draw_colored_polygon(PackedVector2Array([b.p + f * 18.0, b.p + f.orthogonal() * 9.0 - f * 8.0, b.p - f.orthogonal() * 9.0 - f * 8.0]), body)
			ci.draw_line(b.p - f * 8.0, b.p - f * 22.0, Color(1, 1, 1, 0.6), 5.0, true)
		S.DRILL:
			var f2 := Vector2.DOWN
			ci.draw_colored_polygon(PackedVector2Array([b.p + f2 * 22.0, b.p + Vector2(-13, -2), b.p + Vector2(13, -2)]), Color("e7e4f2") if not flash else Color.WHITE)
			for i in 3:
				var yy := -2.0 + fposmod(i * 7.0 + _real * 40.0 * (1.0 if b.drilling else 0.0), 20.0)
				var hw := 13.0 * (1.0 - yy / 24.0)
				ci.draw_line(b.p + Vector2(-hw, yy), b.p + Vector2(hw, yy + 4.0), Color("9c98b5"), 2.0, true)
			Ui.rrect(ci, Rect2(b.p.x - 14, b.p.y - 18, 28, 18), body, 6)
		_:
			Art.circle(ci, b.p + Vector2(0, b.r * 0.12), b.r, body.darkened(0.25))
			Art.circle(ci, b.p, b.r * 0.97, body)
			if b.type == S.BOUNCE:
				ci.draw_arc(b.p, b.r * 0.62, b.ang, b.ang + 2.6, 14, Color(1, 1, 1, 0.75), 4.0, true)
			elif b.type == S.CLUSTER:
				for i in 3:
					Art.circle(ci, b.p + Vector2.from_angle(b.ang + i * TAU / 3.0) * b.r * 0.48, b.r * 0.24, Color(1, 1, 1, 0.75))
			Art.circle(ci, b.p + Vector2(-b.r * 0.34, -b.r * 0.38), b.r * 0.2, Color(1, 1, 1, 0.8))
			if b.type == S.POP:
				var top := b.p + Vector2.from_angle(b.ang - 1.2) * b.r
				var tip := top + Vector2.from_angle(b.ang - 1.0) * 9.0
				ci.draw_line(top, tip, Color("d8b98a"), 4.0, true)
				if b.fuse >= 0.0:
					Art.circle(ci, tip, 4.0 + randf() * 4.0, Color("ffd84d"))
	if lit and not b.type == S.MINI:
		var total: float = S.DEF[b.type].fuse
		ci.draw_arc(b.p, b.r + 7.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(b.fuse / total, 0.0, 1.0), 24, Color.WHITE, 4.0, true)


func _draw_nuke(ci: Node2D) -> void:
	var p := _nuke_p
	# sight line: red if it can see you
	ci.draw_dashed_line(p, pos, Color("7dffb0", 0.6) if _covered else Color(1, 0.3, 0.35, 0.85), 4.0, 14.0)
	ci.draw_arc(p, 205.0, 0, TAU, 60, Color(1, 1, 1, 0.22 + 0.15 * sin(_real * 8.0)), 3.0, true)
	var can := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		can.append(p + Vector2(cos(a) * 56.0, -62.0 + sin(a) * 42.0))
	ci.draw_colored_polygon(can, Color("ff5d73"))
	for sx: float in [-54.0, -20.0, 20.0, 54.0]:
		ci.draw_line(p + Vector2(sx, -62), p + Vector2(sx * 0.25, -18), Color(1, 1, 1, 0.7), 2.0, true)
	Art.ellipse(ci, p, 24.0, 32.0, Color("3a3560"))
	Ui.rrect(ci, Rect2(p.x - 22, p.y - 6, 44, 12), Color("ffd84d"), 4)
	Art.circle(ci, p + Vector2(-8, -14), 5.0, Color(1, 1, 1, 0.7))


func _draw_laser(ci: Node2D) -> void:
	var top := _cam - 40.0
	if _laser < LASER_WARN:
		var k := _laser / LASER_WARN
		var x0 := 0.0 if _laser_dir > 0.0 else W
		ci.draw_rect(Rect2(x0 - 30.0, top, 60.0, _view_h() + 80.0), Color(1, 0.35, 0.65, 0.12 + 0.16 * absf(sin(_real * 9.0))))
		for i in 4:
			var ax := x0 + _laser_dir * (60.0 + i * 46.0 + 24.0 * fposmod(_real * 2.0, 1.0))
			var ay := _cam + 330.0
			ci.draw_polyline(PackedVector2Array([Vector2(ax - 10 * _laser_dir, ay - 14), Vector2(ax + 6 * _laser_dir, ay), Vector2(ax - 10 * _laser_dir, ay + 14)]), Color(1, 1, 1, 0.9 * k), 6.0, true)
		return
	var x := _laser_x()
	for i in 12:
		var lx := x + (i - 5.5) * LASER_HALF * 2.0 / 12.0
		var w := LASER_HALF * 2.0 / 12.0 + 1.0
		var y := minf(field.top_at(lx), LAVA) if absf(lx - W * 0.5) < W * 0.5 else LAVA
		var edge := 1.0 - absf(i - 5.5) / 6.0
		ci.draw_rect(Rect2(lx - w * 0.5, top, w, y - top), Color(1.0, 0.55 + 0.45 * edge, 0.85 + 0.15 * edge, 0.35 + 0.6 * edge))
		Art.circle(ci, Vector2(lx, y), 9.0 + randf() * 7.0, Color(1, 0.95, 0.8, 0.5))


func _draw_aim(ci: Node2D) -> void:
	if Save.thumb:
		var a := _to_world(_stick.from)
		Art.circle(ci, a, 60, Color(1, 1, 1, 0.14))
		Art.circle(ci, a + Vector2(_axis * 46.0, 0), 28, Color(1, 1, 1, 0.5))
		return
	var v := _pull()
	if v == Vector2.ZERO:
		return
	var ok := _can_fling()
	var col := Color(1, 1, 1, 0.9) if ok else Color(1, 0.4, 0.4, 0.6)
	var p := pos
	var u := v
	for i in 16:
		for k in 3:
			u.y += G * 0.016
			p += u * 0.016
		if field.solid(p):
			break
		Art.circle(ci, p, 7.0 - i * 0.34, Color(col, col.a * (1.0 - i / 18.0)))
	# slow-motion left
	ci.draw_arc(pos, R + 14.0, -PI * 0.5, -PI * 0.5 + TAU * _slow, 32, Color(1, 1, 1, 0.8), 4.0, true)
	var f := _to_world(_from)
	var at := _to_world(_at)
	ci.draw_line(f, at, Color(1, 1, 1, 0.25), 6.0, true)
	Art.circle(ci, f, 12, Color(1, 1, 1, 0.3))
	Art.circle(ci, at, 20, Color(1, 1, 1, 0.55))


func _draw_blob(ci: Node2D) -> void:
	if invuln > 0.0 and fmod(invuln, 0.16) < 0.06 and not _ended:
		return
	var sp := vel.length()
	var st := clampf(sp / 1500.0, 0.0, 0.34)
	var rot := vel.angle() if sp > 60.0 else 0.0
	var sc := Vector2(1.0 + st, 1.0 - st * 0.75)
	if sp <= 60.0:
		var br := sin(_real * 3.0) * 0.025
		sc = Vector2(1.0 + br, 1.0 - br)
	var base := Transform2D(rot, sc * Vector2(1.0 + _sq * 0.6, 1.0 - _sq * 0.6), 0.0, pos + Vector2(0, R * _sq * 0.5))
	var air_dim := 0.0 if _can_fling() else 0.35
	var body := Color("ffd84d").lerp(Color("d9b46a"), air_dim)
	ci.draw_set_transform_matrix(base)
	ci.draw_circle(Vector2.ZERO, R + 3.0, Color("6b3f1d"), true, -1.0, true)
	ci.draw_circle(Vector2.ZERO, R, body, true, -1.0, true)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	Art.circle(ci, pos + Vector2(-7, -10), 5.0, Color(1, 1, 1, 0.7))
	# look at whatever's scariest
	var look := vel.normalized() * 3.0 if sp > 120.0 else Vector2.ZERO
	var scared := false
	var near := 190.0
	for b in bombs:
		var d := b.p.distance_to(pos)
		if d < near:
			near = d
			look = (b.p - pos) / maxf(d, 1.0) * 4.0
			scared = true
	if _nuke >= 0.0:
		look = (_nuke_p - pos).normalized() * 4.0
		scared = true
	_blink -= get_process_delta_time()
	if _blink < 0.0:
		_blink = randf_range(1.5, 4.0)
	for sx: float in [-1.0, 1.0]:
		var e := pos + Vector2(sx * 8.0, -3.0) + look * 0.6
		if hearts <= 0:
			ci.draw_line(e - Vector2(4, 4), e + Vector2(4, 4), Color("3a2412"), 3.0, true)
			ci.draw_line(e - Vector2(4, -4), e + Vector2(4, -4), Color("3a2412"), 3.0, true)
		elif _blink < 0.12:
			ci.draw_line(e - Vector2(4, 0), e + Vector2(4, 0), Color("3a2412"), 3.0, true)
		else:
			Art.circle(ci, e, 6.5 if scared else 5.5, Color.WHITE)
			Art.circle(ci, e + look * 0.5, 3.2, Color("3a2412"))
	var mo := pos + Vector2(0, 8) + look * 0.4
	if scared:
		Art.circle(ci, mo, 4.0, Color("3a2412"))
	else:
		ci.draw_arc(mo - Vector2(0, 3), 5.0, 0.3, PI - 0.3, 10, Color("3a2412"), 2.5, true)
	if (_laser >= 0.0 or _nuke >= 0.0) and not _ended:
		var at := pos + Vector2(0, -R - 26.0)
		Ui.rrect(ci, Rect2(at.x - 44, at.y - 15, 88, 30), Color("35b97c") if _covered else Pal.BAD, 15)
		Ui.text_centered(ci, Ui.BOLD, "SAFE" if _covered else "HIDE!", at, 19, Color.WHITE)


func _draw_bit(ci: Node2D, b: Bit) -> void:
	var k := clampf(b.t / b.life, 0.0, 1.0)
	match b.kind:
		0:
			ci.draw_set_transform(b.p, b.a)
			ci.draw_rect(Rect2(-b.s * 0.5, -b.s * 0.5, b.s, b.s), Color(b.c, 1.0 - k * k))
			ci.draw_set_transform(Vector2.ZERO)
		1:
			Art.circle(ci, b.p, b.s * (0.5 + k), Color(b.c, (1.0 - k) * 0.75))
		2:
			var e := 1.0 - pow(1.0 - k, 3.0)
			ci.draw_arc(b.p, maxf(1.0, b.s * e), 0, TAU, 40, Color(b.c, (1.0 - k) * 0.9), maxf(1.0, 12.0 * (1.0 - k)), true)
		3:
			Ui.text_centered(ci, Ui.BOLD, b.text, b.p, int(24 * minf(1.0, 0.5 + b.t * 6.0)), Color(b.c, 1.0 - k * k))


func _draw_hud(ci: Control) -> void:
	var x := column.position.x + 18.0
	var y := column.position.y + 160.0
	var hs := minf(42.0, 90.0 / maxi(1, hearts_max - 1))
	for i in hearts_max:
		var pulse := 1.0 + (0.12 * sin(_real * 8.0) if hearts == 1 and i == 0 else 0.0)
		Art.heart(ci, Vector2(x + 20 + i * hs, y), minf(17.0, hs * 0.52) * pulse, Color("ff5d73") if i < hearts else Color("ead9e0"))
	var bar := Rect2(x + 146, y - 17, column.size.x - 36.0 - 146.0 - 190.0, 34)
	var k := clampf(clock / maxf(1.0, time_total), 0.0, 1.0)
	var txt := "%d s" % ceili(time_total - clock)
	if endless:
		k = 1.0
		txt = Puzzle.clock(int(clock))
	if dig:
		k = clampf((pos.y - start_y) / maxf(1.0, goal.y - start_y), 0.0, 1.0)
		txt = "%d m" % maxi(0, roundi((goal.y - pos.y) / 20.0))
		if not endless:
			txt += "  ·  %d s" % ceili(time_total - clock)
	Ui.rrect(ci, bar, Pal.LINE, 17)
	if k > 0.01:
		Ui.rrect(ci, Rect2(bar.position, Vector2(maxf(34.0, bar.size.x * k), 34)), accent, 17)
	Ui.text_centered(ci, Ui.BOLD, txt, bar.get_center(), 21, Color.WHITE if k > 0.55 else Pal.INK)
	var sx := column.end.x - 18.0
	var pts := _comma(roundi(score))
	var pw := Ui.BOLD.get_string_size(pts, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	ci.draw_string(Ui.BOLD, Vector2(sx - pw, y + 11), pts, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Pal.INK)
	if mult > 1.05:
		ci.draw_string(Ui.BOLD, Vector2(sx - pw - 66, y + 9), "×%.1f" % mult, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, accent)
	if _banner_t > 0.0:
		var a := clampf(_banner_t * 3.0, 0.0, 1.0) * clampf((2.6 - _banner_t) * 6.0, 0.0, 1.0)
		var bw := Ui.BOLD.get_string_size(_banner, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x + 60.0
		var r := Rect2(size.x * 0.5 - bw * 0.5, column.position.y + 226.0, bw, 62)
		ci.draw_style_box(Ui.box(Color(Pal.BAD, a), 31), r)
		Ui.text_centered(ci, Ui.BOLD, _banner, r.get_center(), 30, Color(1, 1, 1, a))
	elif not _running and not _ended and not over:
		var tip := "Reach the buried jar" if dig else "Survive the storm"
		var tw := Ui.BOLD.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x + 60.0
		var r2 := Rect2(size.x * 0.5 - tw * 0.5, column.position.y + 226.0 + sin(_real * 3.0) * 4.0, tw, 62)
		Ui.rrect(ci, r2, Color(Pal.INK, 0.85), 31)
		Ui.text_centered(ci, Ui.BOLD, tip, r2.get_center(), 30, Color.WHITE)
