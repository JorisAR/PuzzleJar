extends GameScreen
## Roll over anything smaller than you, get bigger, reach the target before time runs out.
## One thumb anywhere on screen steers; arrows / WASD work too.

const GRIP := 0.62          # can take items with r <= ball radius * GRIP
const GAIN := 0.9
const START_R := 0.4
const CM := 20.0            # display scale


class Item:
	var node: MeshInstance3D
	var kind := 0
	var r := 0.1
	var pos := Vector2.ZERO   # on the ground plane
	var walks := false
	var dir := 0.0
	var cool := 0.0


class Pop:
	var text := ""
	var at := Vector3.ZERO
	var t := 0.0


var radius := START_R
var target := 1.0
var time_left := 60.0
var time_total := 60.0
var arena := 12.0
var items: Array[Item] = []
var stuck: Array[Item] = []
var running := false
var vel := Vector2.ZERO
var bpos := Vector2.ZERO
var _vis_r := START_R
var _steer := Vector2.ZERO
var _stick := Stick.new()
var _bot := Vector2.ZERO       # test harness steering
var _squash := 0.0
var _combo := 0
var _combo_t := 0.0
var _cam_shake := 0.0
var _bump_cool := 0.0
var _pops: Array[Pop] = []
var _last_tick := -1
var _done := false

var _vp: SubViewport
var _tex: TextureRect
var _world: Node3D
var _ball: Node3D
var _pivot: Node3D
var _core: MeshInstance3D
var _cam: Camera3D
var _ground: MeshInstance3D
var _hud: Hud
var _bar: Panel


class Hud:
	extends Control
	var game: Control

	func _draw() -> void:
		game._draw_hud(self)


func _setup() -> void:
	tools = []
	rule = "Drag to roll. Grab what's smaller than you."
	_tex = TextureRect.new()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.gui_input.connect(_steer_input)
	_tex.mouse_filter = MOUSE_FILTER_STOP
	add_child(_tex)
	move_child(_tex, 0)
	_bar = Panel.new()
	_bar.mouse_filter = MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("panel", Ui.box(Color(1, 1, 1, 0.9), 40, 16, 0.12))
	add_child(_bar)
	move_child(_bar, 1)
	_hud = Hud.new()
	_hud.game = self
	_hud.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_hud)
	_build_world()


func _build_world() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X if Fx.lean() else Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_tex.texture = _vp.get_texture()
	_world = Node3D.new()
	_vp.add_child(_world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("94d17d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e6e6ff")
	env.ambient_light_energy = 0.34
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -32, 0)
	sun.light_energy = 0.44
	sun.light_color = Color("fff3e0")
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.55
	sun.shadow_blur = 1.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 40.0
	_world.add_child(sun)
	_ground = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(240, 240)
	_ground.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://games/jam_roll/ground.gdshader")
	_ground.material_override = sm
	_world.add_child(_ground)
	_ball = Node3D.new()
	_world.add_child(_ball)
	_pivot = Node3D.new()
	_ball.add_child(_pivot)
	_core = MeshInstance3D.new()
	_core.mesh = JamProps.ball_mesh()
	_pivot.add_child(_core)
	_cam = Camera3D.new()
	_world.add_child(_cam)
	_cam.current = true


static func params(d: int, over := {}) -> Dictionary:
	var g: float = over.get("target", Puzzle.pick([0.8, 0.95, 1.1, 1.3, 1.5, 1.75, 2.0, 2.35, 2.7, 3.0], d))
	# a tidy run takes about 8 + 10g seconds; the slider squeezes the slack
	return {"target": g, "time": roundf((8.0 + g * 10.0) * lerpf(3.2, 1.5, Puzzle.k(d)) * float(over.get("clock", 1.0))), "arena": 8.0 + g * 5.0}


func _options() -> Array[Dictionary]:
	return [
		Rules.row("clock", "Clock", ["Off", "Relaxed", "Normal", "Rush"], [0.0, 1.5, 1.0, 0.75], 2),
		Rules.row("target", "Target size", ["Auto", "16 cm", "26 cm", "40 cm", "60 cm"], [null, 0.8, 1.3, 2.0, 3.0]),
		Rules.row("snacks", "Picnic", ["Light", "Normal", "Feast"], [0.7, 1.0, 1.5], 1),
	]


func _describe(d: int) -> String:
	var p := params(d, rules())
	if p.time <= 0.0:
		return "Reach %d cm, no clock" % roundi(p.target * CM)
	return "Reach %d cm in %d seconds" % [roundi(p.target * CM), int(p.time)]


func _start() -> void:
	for it in items:
		it.node.queue_free()
	for it in stuck:
		it.node.queue_free()
	items.clear()
	stuck.clear()
	_pops.clear()
	var p := params(diff, rules())
	target = p.target
	time_total = p.time
	time_left = time_total
	arena = p.arena
	radius = START_R
	_vis_r = radius
	bpos = Vector2.ZERO
	vel = Vector2.ZERO
	running = false
	_done = false
	_stick.release()
	_last_tick = -1
	_pivot.basis = Basis.IDENTITY
	(_ground.material_override as ShaderMaterial).set_shader_parameter("half_size", arena)
	_scatter(rng())
	_layout_play()
	_place_camera(1.0)
	_rule.text = rule
	_rule.modulate.a = 1.0
	_bar.modulate.a = 1.0


## Scatter props: each kind lives further out the bigger it is, small stuff everywhere.
## Then keep adding until a greedy roll can comfortably pass the target.
func _scatter(r: RandomNumberGenerator) -> void:
	var counts: Array[int] = [34, 30, 24, 24, 22, 6, 24, 18, 10, 14, 10, 8, 7, 6, 5, 3, 2, 2]
	for k in range(JamProps.KINDS.size() - 1, -1, -1):
		if JamProps.KINDS[k].r > target * 1.15:
			continue
		for i in roundi(counts[k] * float(rules().get("snacks", 1.0))):
			_add_item(k, r)
	for guard in 60:
		if _greedy_radius() >= target * 1.25:
			break
		var fit: Array[int] = []
		for k in JamProps.KINDS.size():
			if JamProps.KINDS[k].r < target * 0.5:
				fit.append(k)
		for i in 4:
			_add_item(fit[r.randi_range(0, fit.size() - 1)], r)


func _greedy_radius() -> float:
	var sizes: Array[float] = []
	for it in items:
		sizes.append(it.r)
	sizes.sort()
	var r := START_R
	for s in sizes:
		if s > r * GRIP:
			break
		r = pow(r * r * r + GAIN * s * s * s, 1.0 / 3.0)
	return r


func _add_item(kind: int, rand: RandomNumberGenerator) -> void:
	var def := JamProps.KINDS[kind]
	var r: float = def.r
	var inner := 0.7 + maxf(0.0, r - 0.25) * 5.0
	# crumbs and berries gather near the start; big things fill the far corners
	var outer := minf(arena - r - 0.5, 5.0 + r * 22.0)
	var p := Vector2.ZERO
	var ok := false
	for tries in 24:
		p = Vector2(rand.randf_range(-1, 1), rand.randf_range(-1, 1)) * outer
		if p.length() < inner:
			continue
		ok = true
		for o in items:
			if o.pos.distance_to(p) < o.r + r + 0.08:
				ok = false
				break
		if ok:
			break
	if not ok:
		return
	var it := Item.new()
	it.kind = kind
	it.r = r
	it.pos = p
	it.walks = def.get("walks", false)
	it.dir = rand.randf() * TAU
	it.node = MeshInstance3D.new()
	it.node.mesh = JamProps.mesh(kind)
	it.node.position = Vector3(p.x, def.h, p.y)
	it.node.rotation.y = rand.randf() * TAU
	if r < 0.14:
		it.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(it.node)
	items.append(it)


func _layout_play() -> void:
	Ui.place(_tex, Rect2(Vector2.ZERO, size))
	Ui.place(_hud, Rect2(Vector2.ZERO, size))
	var s := get_viewport().get_screen_transform().get_scale().x
	var px := Vector2i((size * clampf(s, 0.75, 1.0 if Fx.lean() else 2.0)).min(Vector2(2048, 2048)))
	_vp.size = px.max(Vector2i(16, 16))
	Ui.place(_bar, Rect2(column.position - Vector2(10, 10), Vector2(column.size.x + 20, 218)))
	_cam.keep_aspect = Camera3D.KEEP_WIDTH if size.y > size.x else Camera3D.KEEP_HEIGHT
	_cam.fov = 40.0 if size.y > size.x else 46.0


# --- input -------------------------------------------------------------------

func _steer_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_stick.press(e.position)
		else:
			_stick.release()
	elif e is InputEventMouseMotion:
		_stick.move(e.position)


func _read_steer() -> Vector2:
	if _bot != Vector2.ZERO:
		return _bot.limit_length(1.0)
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if Input.is_physical_key_pressed(KEY_A): v.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): v.x += 1.0
	if Input.is_physical_key_pressed(KEY_W): v.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S): v.y += 1.0
	v += _stick.vec()
	return v.limit_length(1.0)


# --- simulation --------------------------------------------------------------

func _process(dt: float) -> void:
	super(dt)
	# Under a sheet, or left alone before the start or after the end, the world holds still
	# and the 3D view stops rendering.
	var awake := not paused and Fx.lively((running and not over) or _bot != Vector2.ZERO)
	var mode := SubViewport.UPDATE_ALWAYS if awake else SubViewport.UPDATE_DISABLED
	if _vp.render_target_update_mode != mode: # setting it at all counts as a change and forces a frame
		_vp.render_target_update_mode = mode
	if not awake:
		return
	dt = minf(dt, 0.04)
	_steer = Vector2.ZERO if over or _done else _read_steer()
	if not running and not over and not _done and _steer.length() > 0.15:
		running = true
		Fx.fade(_rule, 0.0, 0.3)
	if running and not over:
		if time_total > 0.0:
			time_left = maxf(0.0, time_left - dt)
		var sec := ceili(time_left)
		if sec != _last_tick and sec <= 5 and sec > 0:
			_last_tick = sec
			Sfx.play("tap", 1.4)
		if time_total > 0.0 and time_left <= 0.0:
			running = false
			_done = true
			lose("Time's up", "You reached %d of %d cm." % [roundi(radius * CM), roundi(target * CM)])
	_combo_t -= dt
	if _combo_t <= 0.0:
		_combo = 0
	_bump_cool = maxf(0.0, _bump_cool - dt)

	var top := 2.6 + radius * 3.0
	var accel := top * 4.2
	vel = vel.move_toward(_steer * top, accel * dt if _steer != Vector2.ZERO else top * 1.8 * dt)
	var steps := maxi(1, ceili(vel.length() * dt / (radius * 0.4)))
	for i in steps:
		_move(vel * dt / steps)

	for it in items:
		it.cool = maxf(0.0, it.cool - dt)
		if it.walks:
			it.dir += sin(Time.get_ticks_msec() * 0.001 + it.r * 91.0 + it.pos.x) * dt * 1.4
			var d := Vector2.from_angle(it.dir)
			it.pos += d * 0.5 * dt
			if absf(it.pos.x) > arena - 0.5 or absf(it.pos.y) > arena - 0.5:
				it.dir += PI * dt * 4.0
				it.pos = it.pos.clamp(Vector2.ONE * -(arena - 0.5), Vector2.ONE * (arena - 0.5))
			it.node.position.x = it.pos.x
			it.node.position.z = it.pos.y
			it.node.rotation.y = -it.dir - PI * 0.5

	_vis_r = lerpf(_vis_r, radius, Fx.damp(7.0, dt))
	_squash = lerpf(_squash, 0.0, Fx.damp(9.0, dt))
	_core.scale = Vector3.ONE * _vis_r
	_ball.position = Vector3(bpos.x, _vis_r, bpos.y)
	_ball.scale = Vector3(1.0 + _squash * 0.5, 1.0 - _squash, 1.0 + _squash * 0.5)
	_cam_shake = lerpf(_cam_shake, 0.0, Fx.damp(8.0, dt))
	_place_camera(Fx.damp(5.0, dt))
	for q in _pops:
		q.t += dt
	_pops = _pops.filter(func(q: Pop) -> bool: return q.t < 0.9)
	_hud.queue_redraw()


func _move(step: Vector2) -> void:
	bpos += step
	if step.length_squared() > 0.0:
		# roll without slipping
		var axis := Vector3(step.y, 0, -step.x).normalized()
		_pivot.basis = (Basis(axis, step.length() / radius) * _pivot.basis).orthonormalized()
	var lim := arena - radius * 0.5
	if absf(bpos.x) > lim:
		bpos.x = clampf(bpos.x, -lim, lim)
		vel.x *= -0.3
	if absf(bpos.y) > lim:
		bpos.y = clampf(bpos.y, -lim, lim)
		vel.y *= -0.3
	var i := 0
	while i < items.size():
		var it := items[i]
		var d := it.pos - bpos
		var reach := radius + it.r * 0.8
		if absf(d.x) < reach and absf(d.y) < reach and d.length_squared() < reach * reach:
			if it.r <= radius * GRIP:
				if d.length() < radius * 0.75 + it.r * 0.6:
					items.remove_at(i)
					_take(it)
					continue
			else:
				_bump(it, d)
		i += 1


func _take(it: Item) -> void:
	stuck.append(it)
	var xf := it.node.global_transform
	_ball.position = Vector3(bpos.x, radius, bpos.y)
	_ball.scale = Vector3.ONE
	_world.remove_child(it.node)
	_pivot.add_child(it.node)
	it.node.transform = (Transform3D(_pivot.basis, _ball.position)).affine_inverse() * xf
	var dir := it.node.position.normalized()
	if dir == Vector3.ZERO:
		dir = Vector3.DOWN
	it.node.create_tween().tween_property(it.node, "position", dir * (radius + it.r * 0.25), 0.12)
	radius = pow(radius ** 3 + GAIN * it.r ** 3, 1.0 / 3.0)
	_squash = minf(0.22, _squash + it.r / radius * 0.3)
	_combo += 1
	_combo_t = 1.0
	Sfx.play("pop", clampf(1.5 - it.r / radius * 1.1, 0.6, 1.6) * randf_range(0.95, 1.05), -3.0)
	if it.r > radius * 0.3:
		Sfx.note(mini(_combo, 9), -8.0)
		var q := Pop.new()
		q.text = JamProps.KINDS[it.kind].name
		q.at = Vector3(bpos.x, radius * 2.0, bpos.y)
		_pops.append(q)
		if _pops.size() > 4:
			_pops.pop_front()
	Save.buzz(8)
	_swallow()
	if radius >= target and not _done and not over:
		_done = true
		running = false
		win(0.9, "%d cm with %d seconds to spare." % [roundi(radius * CM), int(time_left)] if time_total > 0.0 else "")


## Things the jam has completely grown over stop being drawn.
func _swallow() -> void:
	var keep: Array[Item] = []
	for s in stuck:
		if s.node.position.length() + s.r * 0.7 < radius * 0.94:
			s.node.queue_free()
		else:
			keep.append(s)
	stuck = keep


func _bump(it: Item, d: Vector2) -> void:
	# tall things push from their widest point; flat ones still block
	var gap := radius * 0.92 + it.r * 0.78
	var l := d.length()
	if l >= gap or l < 0.001:
		return
	var nrm := d / l
	bpos -= nrm * (gap - l)
	var into := vel.dot(nrm)
	if into > 0.0:
		vel -= nrm * into * 1.35
	if into > 1.2 and it.cool <= 0.0:
		it.cool = 0.4
		_squash = 0.12
		_cam_shake = 0.12 * radius
		Sfx.play("plop", 0.8, -4.0)
		Save.buzz(15)
		var ax := Vector3(nrm.y, 0, -nrm.x) * -0.2
		var t := it.node.create_tween()
		var y := it.node.rotation.y
		for k: float in [1.0, -0.6, 0.3, 0.0]:
			t.tween_property(it.node, "rotation", Vector3(ax.x * k, y, ax.z * k), 0.09).set_trans(Tween.TRANS_SINE)
		if _bump_cool <= 0.0:
			_bump_cool = 2.5
			var q := Pop.new()
			q.text = "Too big!"
			q.at = it.node.position + Vector3(0, JamProps.KINDS[it.kind].h, 0)
			_pops.append(q)


func _place_camera(k: float) -> void:
	var dist := 4.4 + _vis_r * 8.0
	var focus := Vector3(bpos.x, _vis_r * 0.6, bpos.y) + Vector3(vel.x, 0, vel.y) * 0.12
	var want := focus + Vector3(0, 0.86, 0.62).normalized() * dist
	if k >= 1.0:
		_cam.position = want
	else:
		_cam.position = _cam.position.lerp(want, k)
	var shake := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _cam_shake
	_cam.look_at(_cam.position - Vector3(0, 0.86, 0.62).normalized() * dist + shake * 0.4, Vector3.UP)


func _on_restart() -> void:
	load_puzzle(seed_value, diff)


# --- hud ---------------------------------------------------------------------

func _draw_hud(ci: Control) -> void:
	var x := column.position.x + 18.0
	var y := column.position.y + 146.0
	var w := column.size.x - 36.0 - 130.0
	var bar := Rect2(x, y + 8, w, 34)
	Ui.rrect(ci, bar, Color("f6dbe6"), 17)
	var k := clampf((_vis_r - START_R) / (target - START_R), 0.0, 1.0)
	if k > 0.01:
		Ui.rrect(ci, Rect2(bar.position, Vector2(maxf(34.0, w * k), 34)), accent, 17)
	var txt := "%d / %d cm" % [mini(roundi(_vis_r * CM), roundi(target * CM)), roundi(target * CM)]
	Ui.text_centered(ci, Ui.BOLD, txt, bar.get_center(), 22, Color.WHITE if k > 0.55 else Pal.INK)
	# timer
	var c := Vector2(column.end.x - 62.0, y + 18.0)
	var low := time_total > 0.0 and time_left < 10.0 and running
	var col := Pal.BAD if low else accent
	var pulse := 1.0 + (0.08 * absf(sin(time_left * PI)) if low else 0.0)
	var r := 36.0 * pulse
	ci.draw_arc(c, r, 0, TAU, 48, Color("f6dbe6"), 8.0, true)
	var a := TAU * time_left / maxf(1.0, time_total) if time_total > 0.0 else TAU - 0.01
	if a > 0.02:
		ci.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + a, 48, col, 8.0, true)
	Ui.text_centered(ci, Ui.BOLD, str(ceili(time_left)) if time_total > 0.0 else "∞", c, 28, Pal.BAD if low else Pal.INK)
	# floating names
	var s := size / Vector2(_vp.size)
	for q in _pops:
		var p := _cam.unproject_position(q.at) * s
		var e := q.t / 0.9
		p.y -= 30.0 + 60.0 * (1.0 - pow(1.0 - e, 2.0))
		var alpha := clampf((1.0 - e) * 3.0, 0.0, 1.0)
		var fs := int(30 * clampf(0.5 + q.t * 6.0, 0.5, 1.0))
		var tw := Ui.BOLD.get_string_size(q.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_style_box(Ui.box(Color(1, 1, 1, 0.9 * alpha), 20), Rect2(p.x - tw * 0.5 - 16, p.y - 22, tw + 32, 44))
		Ui.text_centered(ci, Ui.BOLD, q.text, p, fs, Color(accent.darkened(0.15), alpha))
	if not over:
		_stick.draw(ci)
