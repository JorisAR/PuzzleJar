extends GameScreen
## Blobs versus bots, taking turns. A turn is a few hops plus one item; the last team with
## anyone standing wins. The map is bigger than the screen: drag to look around, pinch to
## zoom, or use the minimap.
##
## Nothing here depends on the clock unless the turn-timer option is on.

const I := preload("res://games/feud/feud_items.gd")
const AI := preload("res://games/feud/feud_ai.gd")
const S := preload("res://games/crumble/storm.gd")

const G := 1300.0
const SHOT_G := 820.0
const R := 20.0
const STEP := 1.0 / 90.0
const MAX_HOP := 640.0
const MAX_THROW := 1150.0
const PULL := 230.0              # screen px of drag for full power
const GRAB := 92.0               # how near your blob a drag must start to aim
const MAX_PIECES := 10
const BAR_H := 250.0
const TRAY_H := 252.0

enum { BUSY, READY, HOPPING, THINK, RESOLVE, SETTLE, DONE }
enum { NONE, AIM, PAN, PINCH }

const BLOB_NAMES := ["Mochi", "Pip", "Bean", "Dot", "Gus"]
const BOT_NAMES := ["Bolt", "Rivet", "Fizz", "Cog", "Tin"]
const BLOB_COLS: Array[Color] = [Color("ffd84d"), Color("7be0b0"), Color("ff9d91"), Color("8fc4ff"), Color("d3a5ff")]
const TEAM_COL: Array[Color] = [Color("f5a623"), Color("5a7bd8")]


class Unit:
	var team := 0
	var id := 0
	var name := ""
	var hp := 100.0
	var full := 100.0
	var shown := 100.0           # health as drawn
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var rest := false
	var still := 0.0
	var dead := false
	var look := Vector2.RIGHT
	var sq := 0.0
	var hurt := 0.0
	var slam := 0.0              # cooldown after being hit by falling ground
	var stuck := 0.0
	var fade := 1.0


class Shot:
	var kind := 0
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var r := 12.0
	var fuse := -1.0
	var t := 0.0
	var ang := 0.0
	var by: Unit
	var drilling := false
	var trail := 0.0
	var dead := false


class Thing:                     # a barrel (kind -1) or a crate holding an item
	var kind := -1
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var rest := false
	var fuse := -1.0
	var dead := false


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


var field: CrumbleField
var world := Vector2(1440, 1040)
var units: Array[Unit] = []
var shots: Array[Shot] = []
var things: Array[Thing] = []
var pieces: Array[CrumblePiece] = []
var bits: Array[Bit] = []
var stock: Array = [[], []]
var phase := BUSY
var side := 0
var rounds := 1
var turns := 0
var active: Unit
var tool := I.POP
var hops := 3
var hops_max := 3
var wind := 0.0
var lava := 900.0
var p := {}                      # this round's parameters
var auto := false                # test harness: the bots' brain plays the blobs too
var warp := 1                    # test harness: simulate faster
var quiet := false               # test harness: no waiting around

var _last := [-1, -1]            # unit each team used last
var _token := 0                  # goes up every turn, so stale coroutines give up
var _begun := false
var _snap := {}
var _from_save := false
var _quiet := 0.0
var _busy_t := 0.0
var _mark := Vector2.INF         # chosen spot for "tap a place" items
var _turn_t := 0.0
var _laser := -1.0
var _laser_x := 0.0
var _laser_y := 0.0
var _laser_cut := 0.0
var _laser_hit := {}
var _nuke := -1.0
var _nuke_p := Vector2.ZERO
var _lava_to := 900.0
var _crate_n := 0
var _rng := RandomNumberGenerator.new()
var _bot_aim := Vector2.ZERO     # drawn while a bot lines up
var _bot_kind := -1
var _boom_ph := 0.0
var _acc := 0.0
var _real := 0.0
var _shake := 0.0
var _flash := 0.0
var _hitstop := 0.0
var _island_t := 0.0
var _blink := 2.0
var _banner := ""
var _banner_c := Color.WHITE
var _banner_t := 0.0
var _tray_k := 0.0
var _path := PackedVector2Array()
var _pend: Array[Shot] = []
var _sky: Array = S.SKIES[0]

# camera
var _zoom := 0.8
var _zoom_to := 0.8
var _c := Vector2.ZERO
var _free := false               # the player took the camera

# touch
var _gesture := NONE
var _from := Vector2.ZERO
var _at := Vector2.ZERO
var _moved := false
var _fingers := {}

var _arena: Control
var _world: Node2D
var _terrain: Sprite2D
var _piece_root: Node2D
var _over_draw: Node2D
var _mat: ShaderMaterial
var _bar: Panel
var _map: TextureRect
var _map_over: Control
var _hud: Control
var _tray: Control
var _fire: JuicyButton
var _find: JuicyButton


# --- setup -------------------------------------------------------------------

func _setup() -> void:
	tools = []
	rule = ""
	var arena := Painter.new()
	arena.paint = _draw_sky
	arena.clip_contents = true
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
	var hud := Painter.new()
	hud.paint = _draw_hud
	hud.mouse_filter = MOUSE_FILTER_IGNORE
	_hud = hud
	add_child(_hud)
	move_child(_hud, 1)
	_bar = Panel.new()
	_bar.add_theme_stylebox_override("panel", Ui.box(Color(1, 1, 1, 0.95), 40, 16, 0.16))
	add_child(_bar)
	move_child(_bar, 2)
	_map = TextureRect.new()
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map.stretch_mode = TextureRect.STRETCH_SCALE
	_map.texture_filter = TEXTURE_FILTER_LINEAR
	var mm := ShaderMaterial.new()
	mm.shader = preload("res://games/feud/minimap.gdshader")
	_map.material = mm
	_map.mouse_filter = MOUSE_FILTER_STOP
	_map.gui_input.connect(_map_input)
	add_child(_map)
	var over_map := Painter.new()
	over_map.paint = _draw_map
	over_map.mouse_filter = MOUSE_FILTER_IGNORE
	_map_over = over_map
	add_child(_map_over)
	var tray := Painter.new()
	tray.paint = _draw_tray
	tray.gui_input.connect(_tray_input)
	_tray = tray
	add_child(_tray)
	_fire = JuicyButton.make("Fire", "check", accent, Color.WHITE)
	_fire.pressed.connect(_confirm_spot)
	_fire.visible = false
	add_child(_fire)
	_find = JuicyButton.make("", "target", Color(1, 1, 1, 0.95), Pal.INK)
	_find.radius = 26
	_find.pressed.connect(_find_me)
	add_child(_find)


static func params(d: int) -> Dictionary:
	return {
		"blobs": 3,
		"bots": Puzzle.pick([2, 2, 3, 3, 3, 3, 3, 4, 4, 4], d),
		"hp": 100.0,
		"bot_hp": Puzzle.pick([0.6, 0.7, 0.75, 0.85, 1.0, 1.0, 1.1, 1.0, 1.1, 1.2], d),
		"map": -1,
		"size": Puzzle.pick([0, 0, 0, 1, 1, 1, 1, 2, 2, 2], d),
		"kit": 0,
		"hops": 3,
		"timer": 0.0,
		"wind": Puzzle.pick([0.0, 0.0, 0.0, 0.0, 0.0, 70.0, 100.0, 130.0, 150.0, 170.0], d),
		"lava": 10,
		"guide": Puzzle.pick([1.0, 1.0, 1.0, 1.0, 0.7, 0.6, 0.5, 0.42, 0.36, 0.3], d),
		"barrels": 5,
	}


func _options() -> Array[Dictionary]:
	return [
		Rules.row("blobs", "Your blobs", ["1", "2", "3", "4", "5"], [1, 2, 3, 4, 5], 2),
		Rules.row("bots", "Robots", ["Auto", "1", "2", "3", "4", "5"], [null, 1, 2, 3, 4, 5]),
		Rules.row("hp", "Health", ["50", "100", "150", "200"], [50.0, 100.0, 150.0, 200.0], 1),
		Rules.row("map", "Map", ["Any", "Hills", "Islands", "Cavern", "Forts"], [null, 0, 1, 2, 3]),
		Rules.row("size", "Map size", ["Auto", "Small", "Medium", "Large"], [null, 0, 1, 2]),
		Rules.row("kit", "Items", ["Basics", "Normal", "Plenty", "Unlimited"], [1, 0, 2, 3], 1),
		Rules.row("hops", "Hops per turn", ["1", "2", "3", "5"], [1, 2, 3, 5], 2),
		Rules.row("timer", "Turn timer", ["Off", "20 s", "40 s", "60 s"], [0.0, 20.0, 40.0, 60.0]),
		Rules.row("wind", "Wind", ["Auto", "Off", "Light", "Strong"], [null, 0.0, 80.0, 190.0]),
		Rules.row("lava", "Rising lava", ["Never", "Late", "Early"], [9999, 10, 4], 1),
		Rules.row("guide", "Aim guide", ["Auto", "Full", "Short", "Off"], [null, 1.0, 0.35, 0.0]),
		Rules.row("barrels", "Barrels", ["None", "Some", "Lots"], [0, 5, 12], 1),
	]


func _describe(d: int) -> String:
	var q := tuned(params(d))
	var aim: String = ["wobbly", "wobbly", "so-so", "so-so", "steady", "steady", "sharp", "sharp", "deadly", "deadly"][d - 1]
	return "%d %s against %d, %s aim" % [q.blobs, "blob" if q.blobs == 1 else "blobs", q.bots, aim]


func _sheet_extra(s: Sheet) -> void:
	s.add_toggle("Aim from anywhere", Save.aim_any, func(v: bool) -> void: Save.set_setting("aim_any", v))


func _start() -> void:
	_token += 1
	phase = BUSY
	_begun = false
	_from_save = false
	for pc in pieces:
		pc.sprite.queue_free()
	pieces.clear()
	units.clear()
	shots.clear()
	_pend.clear()
	things.clear()
	bits.clear()
	_snap = {}
	active = null
	_fire.visible = false
	_tray_k = 0.0
	p = tuned(params(diff))
	_rng = rng()
	world = FeudMap.SIZES[p.size]
	var kind := _rng.randi_range(0, FeudMap.NAMES.size() - 1)
	if p.map >= 0:
		kind = p.map
	_sky = S.SKIES[_rng.randi_range(0, S.SKIES.size() - 1)]
	_mat.set_shader_parameter("shade", (_sky[0] as Color).lerp(Color.BLACK, 0.15))
	var b := await FeudMap.build(kind, world, p.barrels, _rng, self)
	if not is_inside_tree():
		return
	field = b.field
	field.upload()
	_terrain.texture = field.tex
	_map.texture = field.tex
	lava = FeudMap.lava_of(world)
	_lava_to = lava
	var mm: ShaderMaterial = _map.material
	mm.set_shader_parameter("sky", (_sky[1] as Color).lerp(_sky[0], 0.4))
	for at: Vector2 in b.barrels:
		var t := Thing.new()
		t.p = at
		things.append(t)
	var dealt := FeudMap.deal(b.spots, [p.blobs, p.bots], _rng, b.barrels)
	for team in 2:
		for i in (dealt[team] as Array).size():
			var u := Unit.new()
			u.team = team
			u.id = i
			u.name = (BLOB_NAMES if team == 0 else BOT_NAMES)[i]
			u.full = roundf(p.hp * (1.0 if team == 0 else p.bot_hp))
			u.hp = u.full
			u.shown = 0.0
			u.p = dealt[team][i]
			u.look = Vector2.RIGHT if u.p.x < world.x * 0.5 else Vector2.LEFT
			units.append(u)
	stock = [I.stock(p.kit), I.stock(p.kit)]
	hops_max = p.hops
	hops = hops_max
	side = 0
	rounds = 1
	turns = 0
	wind = 0.0
	tool = I.POP
	_last = [-1, -1]
	_laser = -1.0
	_nuke = -1.0
	_crate_n = 0
	_banner_t = 0.0
	_bot_kind = -1
	_mark = Vector2.INF
	_gesture = NONE
	_fingers.clear()
	_acc = 0.0
	_flash = 0.0
	_shake = 0.0
	_free = false
	_layout_play()
	_arena.queue_redraw()
	_c = world * 0.5
	_zoom = _zoom_min()
	_zoom_to = _zoom


func _layout_play() -> void:
	Ui.place(_arena, Rect2(Vector2.ZERO, size))
	Ui.place(_hud, Rect2(Vector2.ZERO, size))
	Ui.place(_bar, Rect2(column.position - Vector2(10, 10), Vector2(column.size.x + 20, BAR_H)))
	var mh := 128.0
	var mw := mh * world.x / world.y
	Ui.place(_map, Rect2(column.get_center().x - mw * 0.5, column.position.y + 100, mw, mh))
	Ui.place(_map_over, _map.get_rect())
	_place_tray()
	_zoom_to = clampf(_zoom_to, _zoom_min(), 1.6)


func _place_tray() -> void:
	var y := lerpf(size.y + 30.0, column.end.y + 10.0 - TRAY_H, _tray_k)
	_tray.position = Vector2(column.position.x - 10, y)
	_tray.size = Vector2(column.size.x + 20, TRAY_H)
	var fy := minf(y, column.end.y + 20.0) - 92.0
	_fire.position = Vector2(column.end.x - 190, fy)
	_fire.size = Vector2(190, 78)
	_find.position = Vector2(column.position.x, fy)
	_find.size = Vector2(78, 78)


func _process(dt: float) -> void:
	super(dt)
	if field == null or paused:
		return
	dt = minf(dt, 0.05)
	_real += dt
	if not over and not _begun:
		_begun = true
		if _from_save:
			_open_turn()
		else:
			_say("Blobs versus bots!", accent)
			phase = SETTLE
			_busy_t = 0.0
			_quiet = -0.6
	# The player's turn, left alone: everything has settled, so stop drawing until a touch.
	if not Fx.lively(phase != READY or side != 0 or auto or warp > 1):
		return
	_hitstop = maxf(0.0, _hitstop - dt)
	_acc += dt * (0.06 if _hitstop > 0.0 and warp == 1 else 1.0) * warp
	var n := 0
	while _acc >= STEP and n < 6 * warp:
		_acc -= STEP
		n += 1
		_sim(STEP)
	if n == 6 * warp:
		_acc = 0.0
	if field.loose:
		_island_t -= dt * warp
		if _island_t <= 0.0:
			_island_t = 0.09
			_break_loose()
	if field.dirty: # the ground changed: everyone checks their footing
		for u in units:
			u.rest = false
		for t in things:
			t.rest = false
	field.upload()
	for pc in pieces:
		pc.sync()
	_flow(dt * warp)
	_camera(dt)
	_shake = lerpf(_shake, 0.0, Fx.damp(7.0, dt))
	_flash = maxf(0.0, _flash - dt * 2.0)
	_banner_t = maxf(0.0, _banner_t - dt)
	for u in units:
		u.shown = lerpf(u.shown, u.hp, Fx.damp(6.0, dt))
		u.sq = lerpf(u.sq, 0.0, Fx.damp(9.0, dt))
		u.hurt = maxf(0.0, u.hurt - dt)
		if u.dead:
			u.fade = maxf(0.0, u.fade - dt * 3.0)
	_blink -= dt
	if _blink < -0.12:
		_blink = randf_range(1.4, 3.6)
	var mine := phase == READY and side == 0 and not over
	_tray_k = lerpf(_tray_k, 1.0 if mine else 0.0, Fx.damp(9.0, dt))
	_place_tray()
	_fire.visible = mine and _mark != Vector2.INF
	(_map.material as ShaderMaterial).set_shader_parameter("lava", lava / world.y)
	_arena.queue_redraw()
	_over_draw.queue_redraw()
	_hud.queue_redraw()
	_map_over.queue_redraw()
	_tray.queue_redraw()


# --- turns -------------------------------------------------------------------

func alive(team: int) -> Array[Unit]:
	return units.filter(func(u: Unit) -> bool: return u.team == team and not u.dead)


## Watches for things to stop moving and hands the game along.
func _flow(dt: float) -> void:
	_busy_t += dt
	match phase:
		READY:
			if active == null or active.dead:
				_end_turn()
				return
			if p.timer > 0.0 and side == 0 and not auto and not over:
				var was := ceili(_turn_t)
				_turn_t -= dt
				if ceili(_turn_t) != was and _turn_t < 5.0 and _turn_t > 0.0:
					Sfx.play("tap", 1.4)
				if _turn_t <= 0.0:
					_say("Out of time", Pal.BAD)
					_end_turn()
		HOPPING:
			if not settled(dt):
				return
			if active.dead:
				_end_turn()
			else:
				phase = THINK if side == 1 or auto else READY
		RESOLVE:
			if settled(dt):
				_end_turn()
		SETTLE:
			if settled(dt) and not over:
				if not _winner():
					_open_turn()


## Nothing has moved for a moment. Gives up waiting after a while, so a wobbling rock can't hang a turn.
func settled(dt: float) -> bool:
	var calm := shots.is_empty() and _pend.is_empty() and _laser < 0.0 and _nuke < 0.0 and not field.loose and absf(lava - _lava_to) < 1.0
	if calm:
		for u in units:
			calm = calm and (u.dead or u.rest)
		for t in things:
			calm = calm and t.rest
		calm = calm and pieces.is_empty()
	if not calm and _busy_t > 14.0 and shots.is_empty():
		while not pieces.is_empty():
			_weld(0)
		for u in units:
			u.v = Vector2.ZERO
			u.rest = true
		for t in things:
			t.rest = true
		calm = true
		field.loose = false
		field.dirty = false
		field.tex.update(Image.create_from_data(field.w, field.h, false, Image.FORMAT_RGBA8, field.px))
	_quiet = _quiet + dt if calm else minf(_quiet, 0.0)
	return _quiet > 0.35


func _go(to: int) -> void:
	phase = to
	_quiet = 0.0
	_busy_t = 0.0
	_mark = Vector2.INF
	_gesture = NONE


func _winner() -> bool:
	var a := alive(0).size()
	var b := alive(1).size()
	if a > 0 and b > 0:
		return false
	_token += 1
	phase = DONE
	if a > 0:
		for u in alive(0):
			u.v = Vector2(0, -420)
			u.rest = false
		win(1.1, "%d of %d blobs left  ·  %d %s" % [a, p.blobs, rounds, "round" if rounds == 1 else "rounds"])
	elif b > 0:
		lose("The bots win", "%d of %d bots left after %d %s." % [b, p.bots, rounds, "round" if rounds == 1 else "rounds"])
	else:
		lose("Nobody's left", "Everyone popped. That one goes to the bots.")
	return true


## Pick who's next and let them go.
func _open_turn() -> void:
	_token += 1
	_go(READY)
	_free = false
	if _from_save:
		_from_save = false
	else:
		turns += 1
		var mates := alive(side)
		active = mates[0]
		for u in mates: # next in line after whoever went last
			if u.id > _last[side]:
				active = u
				break
		_last[side] = active.id
		hops = hops_max
		wind = roundf(_rng.randf_range(-1.0, 1.0) * p.wind)
	_turn_t = p.timer
	if stock[side][tool] == 0 or tool == I.HOP or tool == I.END or I.DEF[tool].how != "fling":
		tool = I.POP
	_snap = _snapshot()
	_zoom_to = clampf(0.85, _zoom_min(), 1.6)
	active.sq = 0.3
	if side == 0 and not auto:
		_say("%s, your turn" % active.name, TEAM_COL[0].darkened(0.1))
		Sfx.note(3, -6.0)
		Save.buzz(15)
	else:
		_say("%s's turn" % active.name, TEAM_COL[side])
		phase = THINK
		AI.take_turn(self, active)


## The active unit is done. Between turns the lava may rise and a crate may drop.
func _end_turn() -> void:
	_token += 1
	_bot_kind = -1
	_go(SETTLE)
	if _winner():
		return
	side = 1 - side
	if side == 0:
		rounds += 1
		if rounds > int(p.lava):
			_lava_to = maxf(260.0, lava - 46.0)
			_say("The lava's rising!", Pal.BAD)
			Sfx.play("siren", 0.8, -6.0)
		if rounds % 2 == 0 and things.filter(func(t: Thing) -> bool: return t.kind >= 0).size() < 3:
			_drop_crate()


func _drop_crate() -> void:
	var t := Thing.new()
	var pool: Array[int] = [I.DRILL, I.CLUSTER, I.BOUNCE, I.GUM, I.SNACK, I.ZIP, I.LASER, I.NUKE]
	t.kind = pool[_rng.randi_range(0, pool.size() - 1)]
	for tries in 12:
		t.p = Vector2(_rng.randf_range(120, world.x - 120), 20.0)
		if field.depth(t.p) > -20.0: # under a ceiling: start inside the cave
			t.p.y = world.y * 0.4
		if field.depth(t.p) < -20.0 and field.surface_below(t.p) < lava - 30.0:
			break
	_crate_n += 1
	things.append(t)
	Sfx.play("whoosh", 0.8, -4.0)


## Can the player act right now?
func my_go() -> bool:
	return phase == READY and side == 0 and not over and not paused and not auto


func pick_tool(k: int) -> void:
	if not my_go():
		return
	if stock[0][k] == 0 or (k == I.HOP and hops <= 0):
		Sfx.play("bad", 1.3, -6.0)
		return
	Sfx.play("tap", 1.0 + k * 0.03)
	Save.buzz(8)
	_mark = Vector2.INF
	if k == I.END:
		_say("Pass", Pal.MUTED)
		_end_turn()
		return
	tool = k
	if I.DEF[k].how == "now":
		use(k, Vector2.ZERO)


## Do something with the active unit: hop, throw (v = velocity), or a spot item (v = place).
func use(k: int, v: Vector2) -> void:
	var u := active
	if k == I.HOP:
		if hops <= 0 or not u.rest:
			return
		hops -= 1
		u.v = v
		u.rest = false
		u.still = 0.0
		u.sq = 0.3
		u.look = Vector2(signf(v.x) if v.x != 0.0 else u.look.x, 0)
		Sfx.play("pop", remap(v.length(), 150, MAX_HOP, 0.8, 1.3), -3.0)
		Save.buzz(10)
		_go(HOPPING)
		_free = false
		return
	if stock[u.team][k] > 0:
		stock[u.team][k] -= 1
	_free = false
	_go(RESOLVE)
	match k:
		I.LASER:
			_laser = 0.0
			_laser_x = v.x
			_laser_y = -20.0
			_laser_cut = 0.0
			_laser_hit = {}
			Sfx.play("siren", 1.3, -4.0)
		I.NUKE:
			_nuke = 0.0
			_nuke_p = Vector2(v.x, minf(-60.0, v.y - 500.0))
			if field.depth(Vector2(v.x, 60.0)) > -10.0: # cavern: it comes through the roof hatch
				_nuke_p.y = maxf(90.0, _first_gap(v.x))
			Sfx.play("siren", 1.0, -4.0)
		I.ZIP:
			_puff(u.p, I.DEF[I.ZIP].color)
			u.p = v
			u.v = Vector2.ZERO
			u.rest = false
			_puff(u.p, I.DEF[I.ZIP].color)
			u.sq = 0.5
			Sfx.play("whoosh", 1.4)
		I.SNACK:
			var got := minf(40.0, maxf(0.0, u.full * 1.5 - u.hp))
			u.hp += got
			u.sq = 0.5
			_float("+%d" % roundi(got), u.p, Color("6fe0a5"))
			Sfx.note(6, -3.0)
			_puff(u.p, I.DEF[I.SNACK].color)
		_:
			var s := Shot.new()
			s.kind = k
			s.r = I.DEF[k].r
			s.by = u
			s.p = u.p
			s.v = v
			shots.append(s)
			u.sq = 0.25
			u.look = Vector2(signf(v.x) if v.x != 0.0 else u.look.x, 0)
			Sfx.play("pop", remap(v.length(), 200, MAX_THROW, 0.7, 1.2), -2.0)
			Save.buzz(12)


func _first_gap(x: float) -> float:
	var y := 0.0
	while y < lava:
		if field.depth(Vector2(x, y)) < -24.0:
			return y + 10.0
		y += 12.0
	return 90.0


## Room for a blob here?
func open_spot(q: Vector2) -> bool:
	if q.x < R or q.x > world.x - R or q.y < R or q.y > lava - R * 2.0 or field.hit_circle(q, R + 2.0).z > 0.0:
		return false
	for u in units:
		if not u.dead and u != active and u.p.distance_to(q) < R * 2.2:
			return false
	return field.surface_below(q) < lava - 20.0


func _confirm_spot() -> void:
	if not my_go() or _mark == Vector2.INF:
		return
	if tool == I.ZIP and not open_spot(_mark):
		Fx.shake(_fire, 2.0)
		Sfx.play("bad", 1.3)
		return
	use(tool, _mark)


func _say(text: String, c: Color) -> void:
	_banner = text
	_banner_c = c
	_banner_t = 2.0


# --- simulation --------------------------------------------------------------

func _sim(dt: float) -> void:
	for u in units:
		if not u.dead:
			_step_unit(u, dt)
	_bump_units()
	for s in shots:
		_step_shot(s, dt)
	shots = shots.filter(func(s: Shot) -> bool: return not s.dead)
	if not _pend.is_empty():
		shots.append_array(_pend)
		_pend.clear()
	for t in things:
		_step_thing(t, dt)
	things = things.filter(func(t: Thing) -> bool: return not t.dead)
	_step_pieces(dt)
	if _laser >= 0.0:
		_step_laser(dt)
	if _nuke >= 0.0:
		_step_nuke(dt)
	if lava != _lava_to:
		lava = move_toward(lava, _lava_to, 34.0 * dt)
		for u in units:
			u.rest = u.rest and u.p.y < lava - R - 4.0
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


func _step_unit(u: Unit, dt: float) -> void:
	u.slam = maxf(0.0, u.slam - dt)
	if u.rest:
		return
	u.v.y += G * dt
	u.v = u.v.limit_length(1400.0)
	var ground := false
	var steps := maxi(1, ceili(u.v.length() * dt / 7.0))
	for i in steps:
		u.p += u.v * dt / steps
		if field.depth(u.p) > -R - 8.0:
			var c := field.hit_circle(u.p, R)
			if c.z > 0.0:
				var n := Vector2(c.x, c.y)
				u.p += n * minf(c.z, 9.0)
				ground = _land_unit(u, n, 0.0, dt / steps) or ground
		for pc in pieces:
			var h := pc.hit_circle(u.p, R)
			if h.z > 0.0:
				var n2 := Vector2(h.x, h.y)
				u.p += n2 * minf(h.z, 10.0)
				var surf := pc.point_vel(u.p - n2 * R).dot(n2)
				if surf - u.v.dot(n2) > 420.0 and n2.y > 0.25 and pc.cells > 90 and u.slam <= 0.0:
					u.slam = 1.0
					hurt(u, 22.0)
				_land_unit(u, n2, surf, dt / steps)
	if field.depth(u.p) > 12.0: # buried by gum or rubble: squeeze back out
		u.stuck += dt
		if u.stuck > 0.4:
			u.stuck = 0.0
			_chips(field.carve(u.p, 40.0), u.p, 240.0)
			u.p.y -= 8.0
			u.v = Vector2(0, -260)
	else:
		u.stuck = 0.0
	if u.p.y > lava - R * 0.3 or u.p.x < -80.0 or u.p.x > world.x + 80.0 and u.p.y > lava - 200.0:
		_puff(Vector2(u.p.x, minf(u.p.y, lava)), Color("ff9a4d"))
		Sfx.play("plop", 0.6)
		_float("Sizzle!", u.p - Vector2(0, 30), Color("ffd08a"))
		ko(u)
		return
	u.still = u.still + dt if ground and u.v.length() < 40.0 else 0.0
	if u.still > 0.12 and pieces.is_empty():
		u.rest = true
		u.v = Vector2.ZERO


func _land_unit(u: Unit, n: Vector2, surf: float, dt: float) -> bool:
	var vn := u.v.dot(n) - surf
	if vn < 0.0:
		if vn < -420.0:
			u.sq = clampf(-vn / 1600.0, 0.0, 0.4)
			Sfx.play("plop", 1.5, -14.0)
		u.v -= n * vn * (1.28 if vn < -380.0 else 1.0)
	if n.y > -0.45:
		return false
	u.v.x *= 1.0 - minf(1.0, 8.0 * dt)
	if n.y < -0.6 and u.v.length() < 80.0:
		u.v = Vector2.ZERO
	return true


func _bump_units() -> void:
	for i in units.size():
		var a := units[i]
		if a.dead:
			continue
		for j in range(i + 1, units.size()):
			var b := units[j]
			if b.dead or (a.rest and b.rest):
				continue
			var d := b.p - a.p
			var l := d.length()
			if l >= R * 2.0 or l < 0.01:
				continue
			var n := d / l
			var push := R * 2.0 - l
			var rel := (b.v - a.v).dot(n)
			a.p -= n * push * 0.5
			b.p += n * push * 0.5
			if rel < 0.0:
				a.v += n * rel * 0.7
				b.v -= n * rel * 0.7
			if rel < -30.0 or push > 2.0:
				a.rest = false
				b.rest = false


## dt is STEP. Contact rules match sim_shot, which the aim guide and the bots use.
func _step_shot(s: Shot, dt: float) -> void:
	if s.dead:
		return
	s.t += dt
	var def: Dictionary = I.DEF[s.kind]
	if s.drilling:
		s.fuse -= dt
		var dir := s.v.normalized()
		s.p += s.v * dt
		s.ang += 22.0 * dt
		s.trail += s.v.length() * dt
		var nose := s.p + dir * (s.r + 4.0)
		if s.trail > 12.0:
			s.trail = 0.0
			_chips(field.carve(s.p, 18.0), s.p, 180.0, 3)
		if s.fuse <= 0.0 or (field.solid(nose) and field.mat_at(nose) == CrumbleField.Mat.METAL) or _touching(s, R):
			_explode(s)
		elif s.p.y > lava:
			_sizzle(s)
		return
	s.v.y += SHOT_G * float(def.g) * dt
	s.v.x += wind * dt
	var steps := maxi(1, ceili(s.v.length() * dt / 8.0))
	for i in steps:
		s.p += s.v * dt / steps
		if field.depth(s.p) > -s.r - 8.0:
			var c := field.hit_circle(s.p, s.r)
			if c.z > 0.0:
				var n := Vector2(c.x, c.y)
				s.p += n * minf(c.z, 8.0)
				_shot_touch(s, n)
				if s.dead or s.drilling:
					return
		for pc in pieces:
			var h := pc.hit_circle(s.p, s.r)
			if h.z > 0.0:
				s.p += Vector2(h.x, h.y) * minf(h.z, 8.0)
				_shot_touch(s, Vector2(h.x, h.y))
				if s.dead or s.drilling:
					return
		if _touching(s, R):
			if def.fuse == 0.0 or s.kind == I.DRILL:
				_explode(s)
				return
			if s.fuse < 0.0:
				s.fuse = def.fuse
				Sfx.play("tap", 0.6, -6.0)
			s.v *= 0.25 # thuds into them and drops
	s.ang += s.v.x * dt / s.r
	if s.fuse >= 0.0:
		s.fuse -= dt
		if s.fuse < 0.0:
			_explode(s)
			return
	if s.p.y > lava:
		_sizzle(s)
	elif s.p.x < -500.0 or s.p.x > world.x + 500.0 or s.t > 14.0:
		s.dead = true


func _sizzle(s: Shot) -> void:
	s.dead = true
	_puff(Vector2(s.p.x, lava), Color("ffd08a"))
	Sfx.play("plop", 0.7, -8.0)


func _touching(s: Shot, reach: float) -> bool:
	for u in units:
		if not u.dead and (u != s.by or s.t > 0.28) and u.p.distance_squared_to(s.p) < (reach + s.r) * (reach + s.r):
			return true
	for t in things:
		if t.kind < 0 and t.p.distance_squared_to(s.p) < (15.0 + s.r) * (15.0 + s.r):
			return true
	return false


func _shot_touch(s: Shot, n: Vector2) -> void:
	var def: Dictionary = I.DEF[s.kind]
	if s.kind == I.DRILL:
		s.drilling = true
		s.fuse = def.fuse
		s.v = s.v.normalized() * 270.0
		Sfx.play("drill", 1.0, -4.0)
		return
	if def.fuse == 0.0:
		_explode(s)
		return
	if s.fuse < 0.0:
		s.fuse = def.fuse
		Sfx.play("tap", 0.5, -8.0)
	var vn := s.v.dot(n)
	if vn < 0.0:
		if s.kind == I.BOUNCE and vn < -120.0:
			Sfx.play("plop", 1.8, -12.0)
		s.v -= n * vn * (1.0 + (float(def.bounce) if vn < -70.0 else 0.0))
		s.v *= 1.0 if s.kind == I.BOUNCE else 0.98


func _explode(s: Shot) -> void:
	s.dead = true
	var def: Dictionary = I.DEF[s.kind]
	if s.kind == I.GUM:
		field.add(s.p, def.blast, CrumbleField.Mat.GUM)
		Sfx.play("plop", 0.8)
		_puff(s.p, def.color)
		for u in units: # never entomb anyone
			var d := u.p.distance_to(s.p)
			if not u.dead and d < float(def.blast) + R:
				var out := (u.p - s.p) / d if d > 1.0 else Vector2.UP
				u.p = s.p + out * (float(def.blast) + R + 1.0)
				u.v = out * 240.0 + Vector2(0, -160)
				u.rest = false
		return
	blast(s.p, def.blast, def.dmg)
	if s.kind == I.CLUSTER:
		for i in 5:
			var m := Shot.new()
			m.kind = I.MINI
			m.r = I.DEF[I.MINI].r
			m.p = s.p + Vector2(0, -6)
			m.v = Vector2((i - 2) * 120.0, -400.0 + absf(i - 2) * 46.0)
			_pend.append(m)


## What a blast here would do to someone standing there (also the bots' crystal ball).
func harm(c: Vector2, radius: float, dmg: float, at: Vector2) -> float:
	var d := maxf(0.0, c.distance_to(at) - R * 0.8)
	var reach := radius * 1.3
	if d >= reach or dmg <= 0.0:
		return 0.0
	var k := 1.0 - pow(d / reach, 1.4)
	if field.blocked(c, at, 30.0):
		k *= 0.35
	return dmg * k


func blast(c: Vector2, radius: float, dmg: float, big := false) -> void:
	_boom_ph += 1.7
	# read the damage before the crater removes the cover
	var hits: Array = []
	for u in units:
		hits.append(0.0 if u.dead else harm(c, radius, dmg, u.p))
	_chips(field.carve(c, radius, _boom_ph), c, 520.0)
	for i in units.size():
		var u := units[i]
		var d := c.distance_to(u.p)
		if u.dead or d > radius * 1.8:
			continue
		var dir := (u.p - c).normalized() if d > 1.0 else Vector2.UP
		u.v += dir * (520.0 + dmg * 2.0) * (1.0 - d / (radius * 1.8)) + Vector2(0, -170.0 * (1.0 - d / (radius * 1.8)))
		u.rest = false
		u.still = 0.0
		if hits[i] >= 1.0:
			hurt(u, hits[i])
	for pc in pieces:
		var off := pc.pos - c
		if off.length() < radius * 1.6 + pc.reach:
			if pc.carve(c, radius) > 0 and pc.cells < 26:
				pc.age = -99.0
			var away := off.normalized()
			pc.push(c + away * minf(off.length(), radius), away * pc.mass * 260.0)
	for t in things:
		var d2 := t.p.distance_to(c)
		if d2 < radius + 24.0:
			if t.kind >= 0:
				t.dead = true
				_puff(t.p, Color("d9a566"))
			elif t.fuse < 0.0:
				t.fuse = 0.16 + randf() * 0.1
		elif d2 < radius * 1.8:
			t.v += (t.p - c) / d2 * 260.0
			t.rest = false
	_ring(c, radius * 1.25, Color("fff1c9"))
	for i in 7:
		_smoke(c + Vector2.from_angle(randf() * TAU) * radius * randf() * 0.6, radius * randf_range(0.25, 0.45))
	_shake = maxf(_shake, radius * 0.14)
	_hitstop = maxf(_hitstop, 0.12 if big else 0.03)
	Sfx.play("boom", clampf(80.0 / radius, 0.45, 1.5) * randf_range(0.93, 1.07), -1.0)
	Save.buzz(int(10 + radius * 0.12))


func hurt(u: Unit, dmg: float) -> void:
	if u.dead or over:
		return
	u.hp -= roundf(dmg)
	u.hurt = 0.5
	_float("-%d" % roundi(dmg), u.p - Vector2(0, 34), Color("ff8a98"))
	if u.hp <= 0.0:
		ko(u)


func ko(u: Unit) -> void:
	if u.dead:
		return
	u.dead = true
	u.hp = 0.0
	u.rest = true
	_puff(u.p, BLOB_COLS[u.id] if u.team == 0 else TEAM_COL[1])
	_ring(u.p, 70.0, Color.WHITE)
	for i in 14:
		_chip(u.p, Vector2.from_angle(randf() * TAU) * randf_range(140, 460), BLOB_COLS[u.id] if u.team == 0 else Color("aab4d0"), randf_range(5, 10))
	Sfx.play("bad" if u.team == 0 else "clink", 0.9)
	Save.buzz(40)
	if _banner_t < 1.2:
		_say("%s is out!" % u.name, Pal.BAD if u.team == 0 else Pal.GOOD)


func _step_thing(t: Thing, dt: float) -> void:
	if t.fuse >= 0.0:
		t.fuse -= dt
		if t.fuse < 0.0:
			t.dead = true
			blast(t.p, 84.0, 40.0)
			return
	if t.kind >= 0:
		for u in units:
			if not u.dead and u.p.distance_squared_to(t.p) < 44.0 * 44.0:
				_open_crate(t, u)
				return
	if t.rest:
		return
	t.v.y += (G if t.kind < 0 else 500.0) * dt
	if t.kind >= 0:
		t.v.y = minf(t.v.y, 190.0)
	t.p += t.v * dt
	if field.depth(t.p) > -24.0:
		var c := field.hit_circle(t.p, 15.0)
		if c.z > 0.0:
			var n := Vector2(c.x, c.y)
			t.p += n * minf(c.z, 8.0)
			var vn := t.v.dot(n)
			if vn < 0.0:
				t.v -= n * vn * 1.15
			t.v.x *= 1.0 - minf(1.0, 9.0 * dt)
			if n.y < -0.4 and t.v.length() < 60.0:
				t.v = Vector2.ZERO
				t.rest = pieces.is_empty()
	if t.p.y > lava or t.p.x < -100.0 or t.p.x > world.x + 100.0:
		t.dead = true
		_puff(Vector2(t.p.x, lava), Color("ffd08a"))


func _open_crate(t: Thing, u: Unit) -> void:
	t.dead = true
	if stock[u.team][t.kind] >= 0:
		stock[u.team][t.kind] += 1
	_float("+1 %s" % I.DEF[t.kind].name, t.p - Vector2(0, 20), Color("ffe27a"))
	_puff(t.p, Color("ffe27a"))
	Sfx.note(5, -2.0)


# --- laser and nuke ----------------------------------------------------------

const LASER_WARN := 0.9

func _step_laser(dt: float) -> void:
	_laser += dt
	if _laser < LASER_WARN:
		return
	_shake = maxf(_shake, 3.5)
	# cuts fast through air, slowly through ground, and gives out after 190 px of it
	var inside := field.depth(Vector2(_laser_x, _laser_y)) > 0.0
	var go := (420.0 if inside else 2400.0) * dt
	_laser_y += go
	if inside:
		_laser_cut += go
		if field.mat_at(Vector2(_laser_x, _laser_y)) == CrumbleField.Mat.METAL:
			_laser_cut = 999.0
	var y := _laser_y
	if inside and int(y / 16.0) != int((y - go) / 16.0):
		_chips(field.carve(Vector2(_laser_x, y), 27.0, y), Vector2(_laser_x, y), 240.0, 4)
		Sfx.play("zap", randf_range(0.95, 1.05), -8.0)
	for u in units:
		if not u.dead and not _laser_hit.has(u) and absf(u.p.x - _laser_x) < 40.0 + R * 0.4 and u.p.y < y + R and u.p.y > y - go - R - 40.0:
			_laser_hit[u] = true
			u.v += Vector2(signf(u.p.x - _laser_x + 0.01) * 260.0, -260.0)
			u.rest = false
			hurt(u, I.DEF[I.LASER].dmg)
	for t in things:
		if t.kind < 0 and t.fuse < 0.0 and absf(t.p.x - _laser_x) < 40.0 and absf(t.p.y - y) < 40.0:
			t.fuse = 0.1
	if _laser_cut > 190.0 or y > lava:
		_smoke(Vector2(_laser_x, y), 26.0)
		_laser = -1.0


func _step_nuke(dt: float) -> void:
	_nuke += dt
	_nuke_p.y += lerpf(420.0, 210.0, clampf(_nuke / 1.5, 0.0, 1.0)) * dt
	_nuke_p.x += wind * 0.1 * dt
	if field.hit_circle(_nuke_p, 22.0).z <= 0.0 and _nuke_p.y < lava - 30.0 and _nuke < 9.0:
		return
	_nuke = -1.0
	_flash = 1.0
	blast(_nuke_p, I.DEF[I.NUKE].blast, I.DEF[I.NUKE].dmg, true)
	_ring(_nuke_p, 460.0, Color.WHITE)
	_shake = 30.0
	Sfx.play("boom", 0.4, 3.0)


# --- loose ground ------------------------------------------------------------

func _break_loose() -> void:
	for group in field.find_loose():
		if pieces.size() >= MAX_PIECES:
			_weld(0)
		var pc := field.extract(group)
		if pc == null:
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
			_shake = maxf(_shake, minf(10.0, pc.cells * 0.006))
			Sfx.play("thud", clampf(700.0 / pc.cells, 0.5, 1.3), -8.0)
		var sunk := pc.pos.y - pc.reach * 0.4 > lava
		if pc.age < -50.0 or sunk or pc.pos.y > world.y + 300.0 or pc.pos.x < -300.0 or pc.pos.x > world.x + 300.0:
			if sunk:
				for k in 5:
					_smoke(Vector2(pc.pos.x + randf_range(-1, 1) * pc.reach, lava), 16.0)
				Sfx.play("plop", 0.5, -6.0)
			pc.sprite.queue_free()
			pieces.remove_at(i)
			continue
		if pc.rest > 0.35 or pc.age > 7.0:
			_weld(i)
			continue
		i += 1


func _weld(i: int) -> void:
	var pc := pieces[i]
	field.weld(pc)
	pc.sprite.queue_free()
	pieces.remove_at(i)


# --- prediction --------------------------------------------------------------

## Where a throw would go off, or INF. `first` stops at the first thing it touches.
## Fills _path when `trace` is on.
func sim_shot(kind: int, from: Vector2, v: Vector2, who: Unit, first := false, trace := false, secs := 6.0) -> Vector2:
	var def: Dictionary = I.DEF[kind]
	var r: float = def.r
	var g := SHOT_G * float(def.g)
	var dt := 1.0 / 60.0
	var q := from
	var fuse := -1.0
	if trace:
		_path.clear()
	for i in int(secs * 60.0):
		v.y += g * dt
		v.x += wind * dt
		var n := 2 if v.length() > 700.0 else 1
		for k in n:
			q += v * dt / n
			if field.depth(q) > -r - 4.0:
				var c := field.hit_circle(q, r)
				if c.z > 0.0:
					var nn := Vector2(c.x, c.y)
					q += nn * minf(c.z, 8.0)
					if kind == I.DRILL and not first:
						var d := v.normalized()
						for m in 12:
							if field.solid(q + d * (r + 4.0)) and field.mat_at(q + d * (r + 4.0)) == CrumbleField.Mat.METAL:
								break
							q += d * 270.0 * float(def.fuse) / 12.0
						return q
					if def.fuse == 0.0 or first:
						return q
					if fuse < 0.0:
						fuse = def.fuse
					var vn := v.dot(nn)
					if vn < 0.0:
						v -= nn * vn * (1.0 + (float(def.bounce) if vn < -70.0 else 0.0))
						v *= 1.0 if kind == I.BOUNCE else 0.98
			for u in units:
				if not u.dead and (u != who or i > 17) and u.p.distance_squared_to(q) < (R + r) * (R + r):
					if def.fuse == 0.0 or first or kind == I.DRILL:
						return q
					if fuse < 0.0:
						fuse = def.fuse
					v *= 0.25
		if fuse >= 0.0:
			fuse -= dt
			if fuse < 0.0:
				return q
		if trace:
			_path.append(q)
		if q.y > lava or q.x < -300.0 or q.x > world.x + 300.0:
			return Vector2.INF
	return q if trace else Vector2.INF


## Where a hop would come down, or INF if that's in the lava.
func sim_hop(from: Vector2, v: Vector2, trace := false) -> Vector2:
	var dt := 1.0 / 60.0
	var q := from
	if trace:
		_path.clear()
	for i in 200:
		v.y += G * dt
		q += v * dt
		if trace:
			_path.append(q)
		if field.depth(q) > -R - 4.0:
			var c := field.hit_circle(q, R)
			if c.z > 0.0:
				var n := Vector2(c.x, c.y)
				q += n * minf(c.z, 9.0)
				if n.y < -0.5 and i > 4:
					return q
				var vn := v.dot(n)
				if vn < 0.0:
					v -= n * vn
		if q.y > lava - R or q.x < 0.0 or q.x > world.x:
			return Vector2.INF
	return q


# --- carry on later ----------------------------------------------------------

func _snapshot() -> Dictionary:
	var us: Array = []
	for u in units:
		us.append([u.team, u.id, u.hp, u.p, u.dead, u.full, u.look])
	var ts: Array = []
	for t in things:
		ts.append([t.kind, t.p])
	return {"px": field.px.duplicate(), "units": us, "things": ts, "stock": stock.duplicate(true), "side": side,
		"rounds": rounds, "turns": turns, "last": _last.duplicate(), "active": units.find(active), "hops": hops,
		"wind": wind, "lava": lava, "rng": _rng.state, "crates": _crate_n}


func _state() -> Variant:
	if my_go() or (phase == READY and side == 0):
		_snap = _snapshot()
	if _snap.is_empty():
		return null
	var s := _snap.duplicate()
	s.px = (s.px as PackedByteArray).compress(FileAccess.COMPRESSION_ZSTD)
	return s


func _resume(s: Variant) -> void:
	var px: PackedByteArray = (s.px as PackedByteArray).decompress(field.px.size(), FileAccess.COMPRESSION_ZSTD)
	if px.size() != field.px.size():
		return
	field.px = px
	field.seal()
	field.loose = false
	field.upload()
	units.clear()
	for e: Array in s.units:
		var u := Unit.new()
		u.team = e[0]
		u.id = e[1]
		u.name = (BLOB_NAMES if u.team == 0 else BOT_NAMES)[u.id]
		u.hp = e[2]
		u.p = e[3]
		u.dead = e[4]
		u.full = e[5]
		u.look = e[6]
		u.fade = 0.0 if u.dead else 1.0
		u.rest = u.dead
		units.append(u)
	things.clear()
	for e: Array in s.things:
		var t := Thing.new()
		t.kind = e[0]
		t.p = e[1]
		things.append(t)
	stock = s.stock.duplicate(true)
	side = s.side
	rounds = s.rounds
	turns = s.turns
	_last = s.last.duplicate()
	active = units[s.active]
	hops = s.hops
	wind = s.wind
	lava = s.lava
	_lava_to = lava
	_rng.state = s.rng
	_crate_n = s.crates
	_from_save = true


func _on_restart() -> void:
	load_puzzle(seed_value, diff)


# --- camera ------------------------------------------------------------------

func _view() -> Rect2:
	var top := column.position.y + BAR_H
	var bottom := column.end.y - TRAY_H * _tray_k * 0.85
	return Rect2(0, top, size.x, maxf(200.0, bottom - top))


func _zoom_min() -> float:
	return minf(size.x / (world.x + 60.0), _view().size.y / (world.y + 60.0))


func to_world(q: Vector2) -> Vector2:
	return (q - _world.position) / _world.scale.x


func to_screen(q: Vector2) -> Vector2:
	return q * _world.scale.x + _world.position


## Whatever is worth watching right now.
func _focus() -> Vector2:
	if not shots.is_empty():
		var sum := Vector2.ZERO
		for s in shots:
			sum += s.p
		return sum / shots.size()
	if _nuke >= 0.0:
		return _nuke_p + Vector2(0, 120)
	if _laser >= 0.0:
		return Vector2(_laser_x, clampf(_laser_y, field.top_at(_laser_x) - 60.0, lava))
	if phase == RESOLVE or phase == SETTLE or phase == HOPPING:
		for u in units:
			if not u.dead and not u.rest and u.v.length() > 60.0:
				return u.p
		for t in things:
			if t.kind >= 0 and not t.rest:
				return t.p
	if active and phase != BUSY and phase != DONE and phase != SETTLE:
		return active.p
	return Vector2.INF


func _camera(dt: float) -> void:
	if not _free and _gesture != PAN and _gesture != PINCH:
		var f := _focus()
		if f != Vector2.INF:
			_c = _c.lerp(f, Fx.damp(5.0, dt))
	_zoom = lerpf(_zoom, _zoom_to, Fx.damp(8.0, dt))
	var v := _view()
	# don't wander off into nothing
	var half := v.size / _zoom * 0.5
	var lo := Vector2(-80, -300) + half
	var hi := Vector2(world.x + 80, world.y + 20) - half
	var c := _c
	c.x = world.x * 0.5 if lo.x > hi.x else clampf(_c.x, lo.x, hi.x)
	c.y = world.y * 0.5 if half.y * 2.0 > world.y + 200.0 else clampf(_c.y, lo.y, hi.y)
	_c = c
	var jitter := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * (0.3 if Save.calm else 1.0)
	_world.scale = Vector2.ONE * _zoom
	_world.position = v.get_center() - _c * _zoom + jitter


## Toggle between a close look at whoever's up and the whole map.
func _find_me() -> void:
	if _zoom_to > _zoom_min() * 1.2 and not _free:
		_free = true
		_zoom_to = _zoom_min()
		_c = world * 0.5
	else:
		_free = false
		_zoom_to = clampf(0.85, _zoom_min(), 1.6)


func _map_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed or e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_free = true
		_c = (e.position / _map.size * world).clamp(Vector2.ZERO, world)


func _zoom_about(q: Vector2, z: float) -> void:
	z = clampf(z, _zoom_min(), 1.6)
	var w := to_world(q)
	_zoom = z
	_zoom_to = z
	_c = w - (q - _view().get_center()) / z
	_world.scale = Vector2.ONE * z
	_world.position = _view().get_center() - _c * z


# --- input -------------------------------------------------------------------

func _arena_input(e: InputEvent) -> void:
	if field == null:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_fingers[e.index] = e.position
		else:
			_fingers.erase(e.index)
		if _fingers.size() >= 2:
			_gesture = PINCH # a second finger always means the camera
			_free = true
		elif _fingers.is_empty() and _gesture == PINCH:
			_gesture = NONE
		return
	if e is InputEventScreenDrag:
		if _gesture == PINCH and _fingers.size() == 2 and _fingers.has(e.index):
			var ids := _fingers.keys()
			var other: Vector2 = _fingers[ids[0] if ids[1] == e.index else ids[1]]
			var was: Vector2 = _fingers[e.index]
			var mid: Vector2 = (was + other) * 0.5
			_zoom_about(mid, _zoom * e.position.distance_to(other) / maxf(20.0, was.distance_to(other)))
			_c -= ((e.position + other) * 0.5 - mid) / _zoom
			_world.position = _view().get_center() - _c * _zoom
		if _fingers.has(e.index):
			_fingers[e.index] = e.position
		return
	if _gesture == PINCH:
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_press(e.position)
			else:
				_release()
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_free = true
			_zoom_about(e.position, _zoom * 1.1)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_free = true
			_zoom_about(e.position, _zoom / 1.1)
	elif e is InputEventMouseMotion and _gesture != NONE:
		if e.position.distance_to(_from) > 14.0:
			_moved = true
		if _gesture == PAN and _moved:
			_free = true
			_c -= (e.position - _at) / _zoom
		_at = e.position


func _press(q: Vector2) -> void:
	_from = q
	_at = q
	_moved = false
	_gesture = PAN
	if my_go() and I.DEF[tool].how == "fling" and (tool != I.HOP or active.rest):
		if Save.aim_any or q.distance_to(to_screen(active.p)) < GRAB:
			_gesture = AIM


func _release() -> void:
	var was := _gesture
	_gesture = NONE
	if was == AIM and my_go():
		var v := _pull()
		if v != Vector2.ZERO:
			if not active.rest:
				return
			use(tool, v)
			return
	if not _moved and was != NONE and my_go():
		_tap(to_world(_at))


func _tap(w: Vector2) -> void:
	if hops == hops_max and I.DEF[tool].how != "spot": # haven't moved yet: you may use someone else
		for u in alive(0):
			if u != active and u.p.distance_to(w) < maxf(34.0, 46.0 / _zoom):
				active = u
				_last[0] = u.id
				u.sq = 0.4
				_free = false
				Sfx.play("pop", 1.2)
				_say(u.name, TEAM_COL[0].darkened(0.1))
				return
	if I.DEF[tool].how == "spot":
		_mark = w.clamp(Vector2(10, 10), world - Vector2(10, 10))
		_fire.text = "Zip" if tool == I.ZIP else "Fire"
		Sfx.play("tap", 1.2)
		Fx.punch(_fire, 0.12)


func _pull() -> Vector2:
	var d := _from - _at
	if d.length() < 26.0:
		return Vector2.ZERO
	var most := MAX_HOP if tool == I.HOP else MAX_THROW
	return d.normalized() * most * clampf(d.length() / PULL, 0.12, 1.0)


func _tile(i: int) -> Rect2:
	var w := (_tray.size.x - 40.0 - 50.0) / 6.0
	@warning_ignore("integer_division")
	return Rect2(20.0 + (i % 6) * (w + 10.0), 52.0 + (i / 6) * 96.0, w, 86.0)


func _tray_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		for i in I.COUNT:
			if _tile(i).has_point(e.position):
				pick_tool(i)


# --- particles ---------------------------------------------------------------

func _room() -> bool:
	return bits.size() < (60 if Save.calm else 150)


func _chip(q: Vector2, v: Vector2, c: Color, s: float) -> void:
	if not _room():
		return
	var b := Bit.new()
	b.p = q
	b.v = v
	b.c = c
	b.s = s
	b.life = randf_range(0.5, 1.0)
	b.a = randf() * TAU
	bits.append(b)


func _chips(gone: PackedInt32Array, c: Vector2, power: float, most := 14) -> void:
	for m in gone.size():
		if gone[m] <= 0:
			continue
		for i in mini(most, ceili(gone[m] / 18.0)):
			var d := Vector2.from_angle(randf() * TAU)
			_chip(c + d * randf_range(4, 30), d * power * randf_range(0.2, 1.0) + Vector2(0, -power * 0.35), CrumbleField.CHIP[m], randf_range(4, 10))


func _smoke(q: Vector2, s: float) -> void:
	if not _room():
		return
	var b := Bit.new()
	b.kind = 1
	b.p = q
	b.v = Vector2(randf_range(-70, 70), randf_range(-110, 20))
	b.s = s
	b.life = randf_range(0.4, 0.8)
	b.c = [Color("fff3d6"), Color("ffcf8a"), Color("6a5a78")].pick_random()
	bits.append(b)


func _puff(q: Vector2, c: Color) -> void:
	_ring(q, 54.0, c)
	for i in 8:
		_chip(q, Vector2.from_angle(randf() * TAU) * randf_range(80, 280), c, randf_range(4, 8))


func _ring(q: Vector2, s: float, c: Color) -> void:
	var b := Bit.new()
	b.kind = 2
	b.p = q
	b.s = s
	b.life = 0.34
	b.c = c
	bits.append(b)


func _float(text: String, q: Vector2, c: Color) -> void:
	var b := Bit.new()
	b.kind = 3
	b.p = q
	b.v = Vector2(0, -62)
	b.text = text
	b.life = 1.2
	b.c = c
	bits.append(b)


# --- drawing: world ----------------------------------------------------------

func _draw_sky(ci: Control) -> void:
	var s := ci.size
	var top: Color = _sky[0]
	var mid: Color = _sky[1]
	var low: Color = _sky[2]
	var my := s.y * 0.58
	ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x, my), Vector2(0, my)]), PackedColorArray([top, top, mid, mid]))
	ci.draw_polygon(PackedVector2Array([Vector2(0, my), Vector2(s.x, my), s, Vector2(0, s.y)]), PackedColorArray([mid, mid, low, low]))
	for layer in 3:
		var par := (_c - world * 0.5) * _zoom * (0.08 + layer * 0.07)
		var c := top.lerp(mid, 0.35 + layer * 0.2)
		var base := s.y * (0.48 + layer * 0.12) - par.y
		var pts := PackedVector2Array([Vector2(0, s.y)])
		for i in 25:
			var x := s.x * i / 24.0
			var wx := x + par.x
			pts.append(Vector2(x, minf(s.y - 1.0, base + sin(wx * 0.006 * (layer + 1) + layer * 2.1) * 46.0 + sin(wx * 0.017 + layer) * 18.0)))
		pts.append(s)
		ci.draw_colored_polygon(pts, Color(c, 0.55))


func _draw_over(ci: Node2D) -> void:
	if field == null:
		return
	for t in things:
		_draw_thing(ci, t)
	for u in units:
		if u.fade > 0.0:
			_draw_unit(ci, u)
	for s in shots:
		_draw_shot(ci, s)
	if _nuke >= 0.0:
		_draw_nuke(ci)
	if _laser >= 0.0:
		_draw_laser(ci)
	_draw_lava(ci)
	for b in bits:
		_draw_bit(ci, b)
	if my_go():
		_draw_choice(ci)
	elif _bot_kind >= 0 and active and _bot_aim != Vector2.ZERO:
		ci.draw_line(active.p, active.p + _bot_aim.normalized() * 70.0, Color(1, 1, 1, 0.6), 6.0, true)
		Art.circle(ci, active.p + _bot_aim.normalized() * 70.0, 8.0, Color(1, 1, 1, 0.9))
	if _flash > 0.0:
		ci.draw_rect(Rect2(to_world(Vector2(-50, -50)), (size + Vector2(100, 100)) / _zoom), Color(1, 1, 1, _flash * (0.45 if Save.calm else 0.9)))


func _draw_lava(ci: Node2D) -> void:
	var x0 := to_world(Vector2(-30, 0)).x
	var x1 := to_world(Vector2(size.x + 30, 0)).x
	var bottom := to_world(Vector2(0, size.y + 40)).y
	if bottom < lava:
		return
	var pts := PackedVector2Array()
	for i in 29:
		var x := lerpf(x0, x1, i / 28.0)
		pts.append(Vector2(x, lava + sin(x * 0.021 + _real * 2.0) * 5.0 + sin(x * 0.05 - _real * 1.4) * 3.0))
	var body := pts.duplicate()
	body.append(Vector2(x1, maxf(bottom, lava + 30.0)))
	body.append(Vector2(x0, maxf(bottom, lava + 30.0)))
	ci.draw_colored_polygon(body, Color("ff7a3d", 0.94))
	ci.draw_polyline(pts, Color("ffd06a"), 7.0, true)


func _draw_thing(ci: Node2D, t: Thing) -> void:
	if t.kind < 0:
		var c := Color.WHITE if t.fuse >= 0.0 else Color("e0574a")
		Ui.rrect(ci, Rect2(t.p.x - 13, t.p.y - 17, 26, 33), c.darkened(0.2), 7)
		Ui.rrect(ci, Rect2(t.p.x - 13, t.p.y - 17, 26, 29), c, 7)
		Ui.rrect(ci, Rect2(t.p.x - 14, t.p.y - 9, 28, 5), c.darkened(0.3), 2)
		Ui.rrect(ci, Rect2(t.p.x - 14, t.p.y + 5, 28, 5), c.darkened(0.3), 2)
		ci.draw_colored_polygon(PackedVector2Array([t.p + Vector2(0, -5), t.p + Vector2(5, 4), t.p + Vector2(-5, 4)]), Color("ffe27a"))
		return
	var bob := sin(_real * 3.0) * 2.0 if t.rest else 0.0
	var q := t.p + Vector2(0, bob)
	if not t.rest:
		var can := PackedVector2Array()
		for i in 13:
			var a := PI + PI * i / 12.0
			can.append(q + Vector2(cos(a) * 34.0, -40.0 + sin(a) * 26.0))
		ci.draw_colored_polygon(can, Color("8fc4ff"))
		for sx: float in [-32.0, 32.0]:
			ci.draw_line(q + Vector2(sx, -40), q + Vector2(sx * 0.3, -12), Color(1, 1, 1, 0.7), 2.0, true)
	Art.circle(ci, q, 30.0, Color(1.0, 0.9, 0.5, 0.16))
	Ui.rrect(ci, Rect2(q.x - 17, q.y - 15, 34, 32), Color("b97e45"), 7)
	Ui.rrect(ci, Rect2(q.x - 17, q.y - 17, 34, 30), Color("d9a566"), 7)
	I.draw(ci, t.kind, q - Vector2(0, 2), 22.0)


func _draw_unit(ci: Node2D, u: Unit) -> void:
	var sp := u.v.length()
	var st := clampf(sp / 1500.0, 0.0, 0.3)
	var rot := u.v.angle() if sp > 60.0 else 0.0
	var br := sin(_real * 3.0 + u.id * 1.7 + u.team) * 0.025 if sp <= 60.0 else 0.0
	var sc := Vector2(1.0 + st + br, 1.0 - st * 0.75 - br) * Vector2(1.0 + u.sq * 0.6, 1.0 - u.sq * 0.6)
	if u.dead:
		sc *= u.fade
	var base := Transform2D(rot, sc, 0.0, u.p + Vector2(0, R * u.sq * 0.5))
	var flash := u.hurt > 0.0 and fmod(u.hurt, 0.16) > 0.08
	if u == active and not u.dead and phase in [READY, THINK, HOPPING]:
		ci.draw_arc(u.p, R + 9.0 + sin(_real * 5.0) * 2.0, 0, TAU, 32, Color(1, 1, 1, 0.75), 3.0, true)
	var look := u.look * 3.0
	if active and active != u and active.p.distance_to(u.p) < 900.0:
		look = (active.p - u.p).normalized() * 3.0
	var scared := false
	for s in shots:
		if s.p.distance_to(u.p) < 170.0:
			look = (s.p - u.p).normalized() * 4.0
			scared = s.by != u or s.t > 0.4
	if u.team == 0:
		_draw_blob(ci, u, base, look, scared, flash)
	else:
		_draw_bot(ci, u, base, look, scared, flash)
	if u == active and _bot_kind >= 0:
		Art.circle(ci, u.p + Vector2(0, -78), 24, Color(1, 1, 1, 0.95))
		I.draw(ci, _bot_kind, u.p + Vector2(0, -78), 30.0)


func _draw_blob(ci: Node2D, u: Unit, base: Transform2D, look: Vector2, scared: bool, flash: bool) -> void:
	var body := Color.WHITE if flash else BLOB_COLS[u.id]
	ci.draw_set_transform_matrix(base)
	ci.draw_circle(Vector2.ZERO, R + 3.0, Color("6b3f1d"), true, -1.0, true)
	ci.draw_circle(Vector2.ZERO, R, body, true, -1.0, true)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	if u.dead:
		return
	Art.circle(ci, u.p + Vector2(-6, -9), 4.5, Color(1, 1, 1, 0.7))
	for sx: float in [-1.0, 1.0]:
		var e := u.p + Vector2(sx * 7.5, -3.0) + look * 0.6
		if _blink < 0.0:
			ci.draw_line(e - Vector2(4, 0), e + Vector2(4, 0), Color("3a2412"), 3.0, true)
		else:
			Art.circle(ci, e, 6.0 if scared else 5.2, Color.WHITE)
			Art.circle(ci, e + look * 0.5, 2.9, Color("3a2412"))
	var mo := u.p + Vector2(0, 7.5) + look * 0.4
	if scared:
		Art.circle(ci, mo, 3.6, Color("3a2412"))
	else:
		ci.draw_arc(mo - Vector2(0, 3), 4.6, 0.3, PI - 0.3, 10, Color("3a2412"), 2.4, true)


func _draw_bot(ci: Node2D, u: Unit, base: Transform2D, look: Vector2, scared: bool, flash: bool) -> void:
	var shell: Color = Color.WHITE if flash else [Color("8fa3d8"), Color("9fb7c9"), Color("b3a3d6"), Color("8fc0c0"), Color("c9a9b5")][u.id]
	ci.draw_set_transform_matrix(base)
	Ui.rrect(ci, Rect2(-12, R - 9, 8, 11), Color("3c4468"), 3)
	Ui.rrect(ci, Rect2(4, R - 9, 8, 11), Color("3c4468"), 3)
	ci.draw_line(Vector2(0, -R + 3), Vector2(0, -R - 9), Color("3c4468"), 3.0, true)
	ci.draw_circle(Vector2(0, -R - 11), 4.5, Color("ff5d73") if fmod(_real + u.id * 0.4, 1.2) < 0.8 else Color("ffc4cc"), true, -1.0, true)
	Ui.rrect(ci, Rect2(-R - 2, -R + 1, R * 2 + 4, R * 2 - 5), Color("2f3658"), 12)
	Ui.rrect(ci, Rect2(-R + 1, -R + 3, R * 2 - 2, R * 2 - 11), shell, 10)
	Ui.rrect(ci, Rect2(-R + 5, -9, R * 2 - 10, 16), Color("232842"), 8)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	if u.dead:
		return
	for sx: float in [-1.0, 1.0]:
		var e := u.p + Vector2(sx * 6.5, -1.0) + look * 0.7
		if _blink < 0.0:
			ci.draw_line(e - Vector2(3, 0), e + Vector2(3, 0), Color("7ff0ff"), 2.4, true)
		else:
			Art.circle(ci, e, 4.4 if scared else 3.6, Color("7ff0ff"))


func _draw_shot(ci: Node2D, s: Shot) -> void:
	var def: Dictionary = I.DEF[s.kind]
	var col: Color = def.color
	var lit := s.fuse >= 0.0 and not s.drilling
	if lit and s.fuse < 1.0:
		Art.circle(ci, s.p, def.blast, Color(1.0, 0.3, 0.3, 0.05 + 0.12 * (1.0 - s.fuse)))
		ci.draw_arc(s.p, def.blast, 0, TAU, 40, Color(1, 1, 1, 0.25 + 0.4 * (1.0 - s.fuse)), 2.5, true)
	if lit and sin(_real * (10.0 + 34.0 * clampf(1.0 - s.fuse, 0.0, 1.0))) > 0.2:
		col = Color.WHITE
	match s.kind:
		I.DART, I.DRILL:
			var f := s.v.normalized()
			var l := 20.0 if s.kind == I.DART else 24.0
			if s.kind == I.DRILL:
				ci.draw_colored_polygon(PackedVector2Array([s.p + f * l, s.p + f.orthogonal() * 13.0, s.p - f.orthogonal() * 13.0]), Color("e7e4f2"))
				Art.circle(ci, s.p - f * 6.0, 12.0, col)
			else:
				ci.draw_colored_polygon(PackedVector2Array([s.p + f * l, s.p + f.orthogonal() * 9.0 - f * 8.0, s.p - f.orthogonal() * 9.0 - f * 8.0]), col)
				ci.draw_line(s.p - f * 8.0, s.p - f * 24.0, Color(1, 1, 1, 0.6), 5.0, true)
		_:
			Art.circle(ci, s.p + Vector2(0, s.r * 0.12), s.r, col.darkened(0.25))
			Art.circle(ci, s.p, s.r * 0.97, col)
			if s.kind == I.BOUNCE:
				ci.draw_arc(s.p, s.r * 0.62, s.ang, s.ang + 2.6, 14, Color(1, 1, 1, 0.75), 4.0, true)
			elif s.kind == I.CLUSTER:
				for i in 3:
					Art.circle(ci, s.p + Vector2.from_angle(s.ang + i * TAU / 3.0) * s.r * 0.48, s.r * 0.24, Color(1, 1, 1, 0.75))
			Art.circle(ci, s.p + Vector2(-s.r * 0.34, -s.r * 0.38), s.r * 0.2, Color(1, 1, 1, 0.8))
	if lit and s.kind != I.MINI:
		ci.draw_arc(s.p, s.r + 7.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(s.fuse / float(def.fuse), 0.0, 1.0), 24, Color.WHITE, 4.0, true)


func _draw_nuke(ci: Node2D) -> void:
	var q := _nuke_p
	ci.draw_arc(q, I.DEF[I.NUKE].blast, 0, TAU, 60, Color(1, 1, 1, 0.22 + 0.15 * sin(_real * 8.0)), 3.0, true)
	for u in units:
		if not u.dead and u.p.distance_to(q) < 420.0:
			ci.draw_dashed_line(q, u.p, Color("7dffb0", 0.6) if field.blocked(q, u.p, 30.0) else Color(1, 0.3, 0.35, 0.8), 3.0, 12.0)
	var can := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		can.append(q + Vector2(cos(a) * 50.0, -56.0 + sin(a) * 38.0))
	ci.draw_colored_polygon(can, Color("ff5d73"))
	for sx: float in [-48.0, -18.0, 18.0, 48.0]:
		ci.draw_line(q + Vector2(sx, -56), q + Vector2(sx * 0.25, -16), Color(1, 1, 1, 0.7), 2.0, true)
	Art.ellipse(ci, q, 20.0, 27.0, Color("3a3560"))
	Ui.rrect(ci, Rect2(q.x - 18, q.y - 5, 36, 10), Color("ffd84d"), 4)


func _draw_laser(ci: Node2D) -> void:
	var top := minf(-60.0, to_world(Vector2.ZERO).y)
	if _laser < LASER_WARN:
		var k := _laser / LASER_WARN
		ci.draw_rect(Rect2(_laser_x - 34.0 * (1.0 - k) - 4.0, top, 68.0 * (1.0 - k) + 8.0, lava - top), Color(1, 0.4, 0.75, 0.1 + 0.3 * k))
		return
	for i in 5:
		var w := 64.0 - i * 12.0
		ci.draw_rect(Rect2(_laser_x - w * 0.5, top, w, _laser_y - top), Color(1.0, 0.5 + 0.12 * i, 0.85, 0.25 + 0.15 * i))
	for i in 4:
		Art.circle(ci, Vector2(_laser_x + randf_range(-20, 20), _laser_y), 9.0 + randf() * 9.0, Color(1, 0.95, 0.85, 0.6))


## Aim guide, or the marked spot.
func _draw_choice(ci: Node2D) -> void:
	var px := 1.0 / _zoom
	if _mark != Vector2.INF:
		var col: Color = I.DEF[tool].color
		match tool:
			I.LASER:
				ci.draw_rect(Rect2(_mark.x - 34, minf(-60.0, to_world(Vector2.ZERO).y), 68, lava + 80.0), Color(col, 0.22 + 0.06 * sin(_real * 6.0)))
			I.NUKE:
				ci.draw_dashed_line(Vector2(_mark.x, -60), _mark, Color(1, 1, 1, 0.5), 3.0 * px, 12.0)
				var y := field.surface_below(Vector2(_mark.x, 0.0 if field.depth(Vector2(_mark.x, 60.0)) < -10.0 else _first_gap(_mark.x)), 6.0)
				ci.draw_arc(Vector2(_mark.x, minf(y, lava)), I.DEF[I.NUKE].blast, 0, TAU, 60, Color(1, 0.4, 0.4, 0.8), 4.0 * px, true)
			I.ZIP:
				var ok := open_spot(_mark)
				Art.circle(ci, _mark, R, Color(col if ok else Pal.BAD, 0.4))
				ci.draw_arc(_mark, R + 6.0, _real * 3.0, _real * 3.0 + 4.6, 24, col if ok else Pal.BAD, 4.0, true)
		return
	if _gesture != AIM:
		return
	var v := _pull()
	var f := to_world(_from)
	var a := to_world(_at)
	ci.draw_line(f, a, Color(1, 1, 1, 0.3), 6.0 * px, true)
	Art.circle(ci, f, 11.0 * px, Color(1, 1, 1, 0.35))
	Art.circle(ci, a, 20.0 * px, Color(1, 1, 1, 0.6))
	if v == Vector2.ZERO:
		return
	var power := v.length() / (MAX_HOP if tool == I.HOP else MAX_THROW)
	ci.draw_arc(active.p, R + 16.0, -PI * 0.5, -PI * 0.5 + TAU * power, 36, Color("ffe27a").lerp(Color("ff5d73"), power), 5.0, true)
	var tip := active.p + v.normalized() * (R + 34.0)
	ci.draw_line(active.p + v.normalized() * (R + 12.0), tip, Color.WHITE, 5.0, true)
	var guide: float = p.guide
	if guide <= 0.0:
		return
	var end := Vector2.INF
	if tool == I.HOP:
		end = sim_hop(active.p, v, true)
	else:
		end = sim_shot(tool, active.p, v, active, true, true)
	var show := _path.size() if guide >= 1.0 else mini(_path.size(), int(guide * 80.0))
	for i in range(3, show, 3):
		Art.circle(ci, _path[i], maxf(2.6, 5.5 - i * 0.02) * maxf(1.0, px * 0.8), Color(1, 1, 1, 0.9 * (1.0 - 0.6 * i / float(maxi(1, show)))))
	if show == _path.size() and end != Vector2.INF:
		if tool == I.HOP:
			ci.draw_arc(end, R, 0, TAU, 28, Color(1, 1, 1, 0.8), 3.0 * px, true)
		elif I.DEF[tool].fuse == 0.0:
			ci.draw_arc(end, I.DEF[tool].blast, 0, TAU, 44, Color(1, 1, 1, 0.5), 3.0 * px, true)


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


# --- drawing: hud ------------------------------------------------------------

func _draw_hud(ci: Control) -> void:
	if field == null:
		return
	# names and health float over heads at a steady size
	for u in units:
		if u.dead:
			continue
		var at := to_screen(u.p + Vector2(0, -R - (16.0 if u.team == 1 else 8.0))) - Vector2(0, 18)
		if u == active and _bot_kind >= 0:
			at.y -= 62.0 * _zoom
		if at.x < -60.0 or at.x > size.x + 60.0:
			continue
		var t := str(roundi(u.hp))
		var w := Ui.BOLD.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 22.0
		Ui.rrect(ci, Rect2(at.x - w * 0.5, at.y - 14, w, 28), TEAM_COL[u.team], 14)
		Ui.text_centered(ci, Ui.BOLD, t, at, 20, Color.WHITE)
		if u == active and phase in [READY, THINK]:
			var y := at.y - 26.0 + sin(_real * 5.0) * 4.0
			Ui.text_centered(ci, Ui.BOLD, u.name, Vector2(at.x, y - 16), 22, Color.WHITE)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(at.x - 9, y - 2), Vector2(at.x + 9, y - 2), Vector2(at.x, y + 8)]), Color.WHITE)
			if phase == THINK and _bot_kind < 0:
				for i in 3:
					Art.circle(ci, Vector2(at.x + (i - 1) * 18.0, y - 48 - maxf(0.0, sin(_real * 5.0 - i * 0.7)) * 10.0), 6.0, Color.WHITE)
	for b in bits:
		if b.kind == 3:
			var k := clampf(b.t / b.life, 0.0, 1.0)
			Ui.text_centered(ci, Ui.BOLD, b.text, to_screen(b.p) - Vector2(0, 26), int(30 * minf(1.0, 0.5 + b.t * 6.0)), Color(b.c, 1.0 - k * k))
	var top := column.position.y + BAR_H + 8.0
	# wind, rounds to go before the lava, clock
	var pills: Array = []
	if p.get("wind", 0.0) > 0.0:
		pills.append(["wind", ""])
	var left := int(p.get("lava", 9999)) - rounds
	if left < 0:
		pills.append(["", "Lava rising"])
	elif left < 4:
		pills.append(["", "Lava in %d" % (left + 1)])
	if p.get("timer", 0.0) > 0.0 and my_go():
		pills.append(["", "%d s" % ceili(maxf(0.0, _turn_t))])
	var x := column.position.x
	for e: Array in pills:
		var w := 118.0 if e[0] == "wind" else Ui.BOLD.get_string_size(e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 36.0
		var r := Rect2(x, top, w, 42)
		Ui.rrect(ci, r, Color(1, 1, 1, 0.9), 21)
		if e[0] == "wind":
			var c := r.get_center()
			var most: float = maxf(1.0, p.wind)
			var n := ceili(absf(wind) / most * 3.0)
			if n == 0:
				Ui.text_centered(ci, Ui.BOLD, "calm", c, 20, Pal.MUTED)
			for i in n:
				var dir := signf(wind)
				var cx := c.x + (i - (n - 1) * 0.5) * 26.0 + sin(_real * 4.0) * 2.0 * dir
				ci.draw_polyline(PackedVector2Array([Vector2(cx - 6 * dir, c.y - 9), Vector2(cx + 6 * dir, c.y), Vector2(cx - 6 * dir, c.y + 9)]), accent, 5.0, true)
		else:
			Ui.text_centered(ci, Ui.BOLD, e[1], r.get_center(), 22, Pal.INK)
		x += w + 10.0
	if _banner_t > 0.0:
		var a := clampf(_banner_t * 3.0, 0.0, 1.0) * clampf((2.0 - _banner_t) * 7.0, 0.0, 1.0)
		var bw := Ui.BOLD.get_string_size(_banner, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x + 64.0
		var r := Rect2(size.x * 0.5 - bw * 0.5, top + 56.0 - 14.0 * (1.0 - a), bw, 64)
		ci.draw_style_box(Ui.box(Color(_banner_c, a), 32), r)
		Ui.text_centered(ci, Ui.BOLD, _banner, r.get_center(), 32, Color(1, 1, 1, a))


## Minimap dots, the bit you're looking at, and both teams' health either side.
func _draw_map(ci: Control) -> void:
	if field == null:
		return
	var k := ci.size / world
	var v := _view()
	var a := (to_world(v.position) * k).clamp(Vector2.ZERO, ci.size)
	var b := (to_world(v.end) * k).clamp(Vector2.ZERO, ci.size)
	for t in things:
		Art.circle(ci, t.p * k, 2.6, Color("ffe27a") if t.kind >= 0 else Color("e0574a"))
	for u in units:
		if u.dead:
			continue
		var r := 5.0 + (1.6 * absf(sin(_real * 4.0)) if u == active else 0.0)
		Art.circle(ci, u.p * k, r + 1.6, Color.WHITE)
		Art.circle(ci, u.p * k, r, TEAM_COL[u.team])
	for s in shots:
		Art.circle(ci, s.p * k, 3.0, Color.WHITE)
	ci.draw_rect(Rect2(a, b - a), Color(1, 1, 1, 0.95), false, 2.5)
	ci.draw_rect(Rect2(Vector2.ZERO, ci.size), Pal.LINE, false, 3.0)
	for team in 2:
		var mine := units.filter(func(u: Unit) -> bool: return u.team == team)
		var w := (column.size.x - ci.size.x) * 0.5 - 30.0
		var x := -w - 16.0 if team == 0 else ci.size.x + 16.0
		Ui.text_centered(ci, Ui.BOLD, "Blobs" if team == 0 else "Bots", Vector2(x + w * 0.5, 8), 21, TEAM_COL[team].darkened(0.15) if side == team else Pal.MUTED)
		var h := minf(24.0, 106.0 / maxi(1, mine.size()))
		for i in mine.size():
			var u: Unit = mine[i]
			var y := 26.0 + i * h + h * 0.5
			var dot := Vector2(x + 10, y)
			Art.circle(ci, dot, 8.0, Pal.LINE if u.dead else (BLOB_COLS[u.id] if team == 0 else Color("8fa3d8")))
			var bar := Rect2(x + 24, y - 6, w - 26, 12)
			Ui.rrect(ci, bar, Pal.LINE, 6)
			var f := clampf(u.shown / maxf(1.0, u.full), 0.0, 1.0)
			if f > 0.01:
				Ui.rrect(ci, Rect2(bar.position, Vector2(maxf(12.0, bar.size.x * f), 12)), TEAM_COL[team], 6)


func _draw_tray(ci: Control) -> void:
	if _tray_k < 0.02 or stock[0].is_empty():
		return
	ci.draw_style_box(Ui.box(Color(1, 1, 1, 0.96), 36, 16, 0.16), Rect2(Vector2.ZERO, ci.size))
	var def: Dictionary = I.DEF[tool]
	Ui.text_centered(ci, Ui.BOLD, def.name, Vector2(20 + 64, 27), 24, accent.darkened(0.1))
	var line: String = def.line
	if def.how == "fling" and tool != I.HOP and Save.aim_any == false and turns < 3:
		line = "Drag back from your blob and let go."
	ci.draw_string(Ui.REG, Vector2(160, 34), line, HORIZONTAL_ALIGNMENT_LEFT, ci.size.x - 180.0, 21, Pal.MUTED)
	for i in I.COUNT:
		var r := _tile(i)
		var n: int = stock[0][i]
		var can := n != 0 and (i != I.HOP or hops > 0)
		var on := i == tool
		Ui.rrect(ci, r, accent.lightened(0.78) if on else Pal.BG, 22)
		if on:
			ci.draw_style_box(_ring_box(), r)
		I.draw(ci, i, r.get_center() - Vector2(0, 4.0 if i == I.HOP else 0.0), 50.0, 1.0 if can else 0.15)
		if i == I.HOP:
			for k in hops_max:
				Art.circle(ci, Vector2(r.get_center().x + (k - (hops_max - 1) * 0.5) * 15.0, r.end.y - 12), 5.0, Color("5b54d6") if k < hops else Pal.LINE)
		elif n >= 0:
			var bc := Vector2(r.end.x - 16, r.position.y + 16)
			Art.circle(ci, bc, 14, Pal.INK if n > 0 else Pal.LINE)
			Ui.text_centered(ci, Ui.BOLD, str(n), bc, 18, Color.WHITE)


var _ringbox: StyleBoxFlat

func _ring_box() -> StyleBoxFlat:
	if _ringbox == null:
		_ringbox = Ui.box(Color.TRANSPARENT, 22)
		_ringbox.draw_center = false
		_ringbox.set_border_width_all(4)
		_ringbox.border_color = accent
	return _ringbox
