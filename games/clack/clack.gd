extends GameScreen
## Flick marbles up the tray. Two of the same number fuse into the next; make the goal
## marble to win. No clock: each shot plays out fully, then it's your turn again.
##
## Pressure comes from your own misses. Shots that fuse nothing fill a meter, and a full
## meter drops a stone in. A marble left below the line smashes and costs a heart.

const W := 640.0
const TRAY := 900.0              # tray height
const TOP := 96.0                # HUD above it
const LINE := 752.0              # tray-local y of the danger line
const CUP := Vector2(W * 0.5, 828.0)
const RIM := 18.0
const MAX_V := 1320.0
const MIN_V := 430.0
const MU := 520.0                # rolling friction, px/s^2
const DRAG := 0.35
const STEP := 1.0 / 240.0
const RADII: Array[float] = [22, 28, 35, 43, 52, 62, 73, 86]
const COLORS: Array[Color] = [Color("ff6b6b"), Color("f7a928"), Color("37c98b"), Color("4d9bff"),
	Color("a66bff"), Color("ff7fbd"), Color("17a9b5"), Color("e0a100")]

enum { MARBLE, STONE, POPPER, RAINBOW }


class M:
	var kind := MARBLE
	var lv := 1
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var r := 22.0
	var mass := 1.0
	var hp := 2
	var rot := 0.0
	var s := 1.0                 # drawn scale
	var drop := 0.0              # falling in from above, 1..0
	var dead := false


class Bit:
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var c := Color.WHITE
	var s := 5.0
	var t := 0.0
	var life := 0.6
	var kind := 0                # 0 chip, 1 ring, 2 text
	var text := ""


var ms: Array[M] = []
var pegs: Array[Vector2] = []
var bits: Array[Bit] = []
var queue: Array = []            # upcoming [kind, lv]; [0] is in the cup
var target := 5
var limit := 4                   # misses before a stone drops
var misses := 0
var hearts := 3
var hearts_max := 3
var special := 0.3              # how often a special marble turns up
var score := 0
var shots := 0
var top_lv := 1
var rolling := false             # a shot is playing out
var _since := 0                  # shots since the last special
var _fused := 0                  # fusions this shot
var _rng := RandomNumberGenerator.new()
var _acc := 0.0
var _time := 0.0
var _shake := 0.0
var _cup_s := 1.0
var _miss_vis := 0.0
var _quiet := 0.0
var _click := 0.0
var _hurt := 0.0
var _danger := 0.0
var _k := 1.0                    # world -> screen
var _touch := false
var _from := Vector2.ZERO
var _at := Vector2.ZERO
var _catch: Control
var _stage: Control

const PEG_R := 20.0


class Painter:
	extends Control
	var paint := Callable()

	func _draw() -> void:
		paint.call(self)


func _setup() -> void:
	tools = []
	rule = "Drag back and let go. Matching marbles fuse."
	_catch = Control.new()
	_catch.gui_input.connect(_input_at)
	play.add_child(_catch)
	var st := Painter.new()
	st.paint = _draw_stage
	st.mouse_filter = MOUSE_FILTER_IGNORE
	_stage = st
	play.add_child(_stage)


static func params(d: int) -> Dictionary:
	return {
		"target": Puzzle.pick([5, 5, 6, 6, 6, 7, 7, 7, 8, 8], d),
		"limit": Puzzle.pick([5, 4, 4, 4, 4, 4, 3, 3, 3, 3], d),
		"stones": Puzzle.pick([0, 0, 1, 1, 1, 2, 2, 3, 3, 4], d),
		"pegs": Puzzle.pick([0, 0, 1, 2, 2, 3, 3, 4, 4, 5], d),
		"start": Puzzle.pick([8, 7, 7, 7, 8, 8, 8, 9, 9, 10], d),
	}


func _options() -> Array[Dictionary]:
	return [
		Rules.row("target", "Goal marble", ["Auto", "5", "6", "7", "8"], [null, 5, 6, 7, 8]),
		Rules.row("limit", "Misses before a stone", ["Auto", "3", "4", "5", "6", "Never"], [null, 3, 4, 5, 6, 99]),
		Rules.row("hearts", "Hearts", ["1", "3", "5"], [1, 3, 5], 1),
		Rules.row("pegs", "Bumpers", ["Auto", "None", "Some", "Lots"], [null, 0, 2, 5]),
		Rules.row("stones", "Starting stones", ["Auto", "None", "Some", "Lots"], [null, 0, 2, 4]),
		Rules.row("special", "Special marbles", ["None", "Normal", "Often"], [0.0, 0.3, 1.0], 1),
	]


func _describe(d: int) -> String:
	var p := tuned(params(d))
	if p.limit >= 99:
		return "Make a %d, no stones drop" % p.target
	return "Make a %d, stone after %d misses" % [p.target, p.limit]


func _start() -> void:
	ms.clear()
	bits.clear()
	pegs.clear()
	queue.clear()
	var p := tuned(params(diff))
	hearts_max = p.get("hearts", 3)
	special = p.get("special", 0.3)
	target = p.target
	limit = p.limit
	misses = 0
	hearts = hearts_max
	score = 0
	shots = 0
	top_lv = 1
	rolling = false
	_since = 0
	_touch = false
	_rng = rng()
	for i in int(p.pegs):
		var at := _free_spot(PEG_R, 70.0, 90.0, 470.0)
		if at != Vector2.INF:
			pegs.append(at)
	for i in int(p.stones):
		_drop_in(STONE, 1, i * 0.05)
	for i in int(p.start):
		_drop_in(MARBLE, _rng.randi_range(1, 3), 0.1 + i * 0.05)
	for i in 3:
		queue.append(_draw_next())
	_layout_play()
	_pop_cup()


func _draw_next() -> Array:
	_since += 1
	if _since > (6 if special < 0.5 else 3) and _rng.randf() < special:
		_since = 0
		return [POPPER if _rng.randf() < 0.55 else RAINBOW, 1]
	# bigger goals hand out bigger marbles, so a round stays bite-sized
	var odds: Array = [0.46, 0.34, 0.2] if target < 7 else ([0.3, 0.3, 0.25, 0.15] if target < 8 else [0.15, 0.3, 0.3, 0.25])
	var pick := _rng.randf()
	for i in odds.size():
		pick -= odds[i]
		if pick <= 0.0:
			return [MARBLE, i + 1]
	return [MARBLE, odds.size()]


func _make(kind: int, lv: int, p: Vector2) -> M:
	var m := M.new()
	m.kind = kind
	m.lv = lv
	m.p = p
	m.r = RADII[lv - 1] if kind == MARBLE else (27.0 if kind == STONE else 26.0)
	m.mass = m.r * m.r * (2.2 if kind == STONE else 1.0)
	m.rot = p.x * 0.01
	ms.append(m)
	return m


## Somewhere nothing is touching, or INF.
func _free_spot(r: float, side: float, y0: float, y1: float) -> Vector2:
	for tries in 60:
		var q := Vector2(_rng.randf_range(RIM + side, W - RIM - side), _rng.randf_range(y0, y1))
		var ok := true
		for m in ms:
			if m.p.distance_to(q) < m.r + r + 16.0:
				ok = false
		for g in pegs:
			if g.distance_to(q) < PEG_R + r + 44.0:
				ok = false
		if ok:
			return q
	return Vector2.INF


func _drop_in(kind: int, lv: int, delay: float) -> void:
	var r := RADII[lv - 1] if kind == MARBLE else 27.0
	var q := _free_spot(r, r + 4.0, 70.0, 520.0)
	if q == Vector2.INF:
		return
	var m := _make(kind, lv, q)
	m.drop = 1.0
	var t := create_tween()
	t.tween_interval(Fx.d(delay))
	t.tween_property(m, "drop", 0.0, Fx.d(0.35)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		Sfx.play("thud" if kind == STONE else "tap", randf_range(0.9, 1.2), -8.0)
		_squash(m, 0.75))


func _squash(m: M, from: float) -> void:
	m.s = from
	create_tween().tween_property(m, "s", 1.0, Fx.d(0.5)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _pop_cup() -> void:
	_cup_s = 0.0
	create_tween().tween_property(self, "_cup_s", 1.0, Fx.d(0.3)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- carry on later ----------------------------------------------------------

func _state() -> Variant:
	var list: Array = []
	for m in ms:
		list.append([m.kind, m.lv, m.p, m.hp])
	return {"ms": list, "queue": queue.duplicate(true), "rng": _rng.state, "misses": misses,
		"hearts": hearts, "score": score, "shots": shots, "top": top_lv, "since": _since}


func _resume(s: Variant) -> void:
	ms.clear()
	for e: Array in s.ms:
		var m := _make(e[0], e[1], e[2])
		m.hp = e[3]
		_squash(m, 0.5)
	queue = s.queue.duplicate(true)
	_rng.state = s.rng
	misses = s.misses
	hearts = s.hearts
	score = s.score
	shots = s.shots
	top_lv = s.top
	_since = s.since


func _on_restart() -> void:
	load_puzzle(seed_value, diff)


# --- layout & input ----------------------------------------------------------

func _layout_play() -> void:
	_catch.position = Vector2.ZERO
	_catch.size = play.size
	_k = minf(play.size.x / W, play.size.y / (TRAY + TOP))
	_stage.scale = Vector2.ONE * _k
	_stage.size = Vector2(W, TRAY + TOP)
	_stage.position = Vector2((play.size.x - W * _k) * 0.5, maxf(0.0, (play.size.y - (TRAY + TOP) * _k) * 0.45))


func _input_at(e: InputEvent) -> void:
	if over or paused:
		_touch = false
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_touch = true
			_from = e.position
			_at = e.position
		elif _touch:
			_touch = false
			shoot(_pull())
	elif e is InputEventMouseMotion and _touch:
		_at = e.position


## The shot your thumb is asking for, or zero.
func _pull() -> Vector2:
	var d := (_from - _at) / _k
	if d.length() < 24.0:
		return Vector2.ZERO
	var a := d.angle_to(Vector2.UP)
	if absf(a) > 2.0:
		return Vector2.ZERO # dragged up instead of back: call it off
	a = clampf(a, -1.32, 1.32)
	return Vector2.UP.rotated(-a) * clampf(d.length() * 6.2, MIN_V, MAX_V)


func shoot(v: Vector2) -> void:
	if v == Vector2.ZERO or rolling or over or queue.is_empty():
		return
	var n: Array = queue.pop_front()
	var m := _make(n[0], n[1], CUP)
	m.v = v
	_squash(m, 0.8)
	queue.append(_draw_next())
	shots += 1
	_fused = 0
	_quiet = 0.0
	rolling = true
	_cup_s = 0.0
	Sfx.play("pop", remap(v.length(), MIN_V, MAX_V, 0.8, 1.25), -2.0)
	Save.buzz(10)


# --- physics -----------------------------------------------------------------

func _process(dt: float) -> void:
	super(dt)
	if paused or queue.is_empty():
		return
	dt = minf(dt, 0.04)
	_time += dt
	_click = maxf(0.0, _click - dt)
	_hurt = maxf(0.0, _hurt - dt * 1.6)
	_shake = lerpf(_shake, 0.0, Fx.damp(8.0, dt))
	_miss_vis = lerpf(_miss_vis, misses, Fx.damp(10.0, dt))
	if rolling:
		_acc += dt
		while _acc >= STEP:
			_acc -= STEP
			_sim(STEP)
		_check_rest(dt)
	var low := 0.0
	for m in ms:
		if m.p.y > LINE and m.v.length() < 160.0 and rolling:
			low = 1.0
	_danger = lerpf(_danger, low, Fx.damp(8.0, dt))
	for b in bits:
		b.t += dt
		if b.kind == 0:
			b.v *= 1.0 - 3.0 * dt
			b.p += b.v * dt
		elif b.kind == 2:
			b.p.y -= 60.0 * dt
	bits = bits.filter(func(b: Bit) -> bool: return b.t < b.life)
	if Fx.lively(rolling or not bits.is_empty() or _shake > 0.3):
		_stage.queue_redraw()


static func roll(v: Vector2, dt: float) -> Vector2:
	var sp := v.length()
	if sp < 0.001:
		return Vector2.ZERO
	return v * (maxf(0.0, sp - (MU + sp * DRAG) * dt) / sp)


func _sim(dt: float) -> void:
	for m in ms:
		if m.v == Vector2.ZERO:
			continue
		m.v = roll(m.v, dt)
		m.p += m.v * dt
		m.rot += m.v.x * dt / m.r
		var hit := 0.0
		if m.p.x < RIM + m.r:
			m.p.x = RIM + m.r
			hit = absf(m.v.x)
			m.v.x = hit * 0.82
		elif m.p.x > W - RIM - m.r:
			m.p.x = W - RIM - m.r
			hit = absf(m.v.x)
			m.v.x = -hit * 0.82
		if m.p.y < RIM + m.r:
			m.p.y = RIM + m.r
			hit = absf(m.v.y)
			m.v.y = hit * 0.82
		elif m.p.y > TRAY - RIM - m.r:
			m.p.y = TRAY - RIM - m.r
			hit = absf(m.v.y)
			m.v.y = -hit * 0.82
		if hit > 60.0:
			_clack(hit * 0.6, 0.7)
		for g in pegs:
			var d := m.p - g
			var gap := m.r + PEG_R
			if d.length_squared() < gap * gap:
				var n := d.normalized() if d != Vector2.ZERO else Vector2.DOWN
				m.p = g + n * gap
				var into := -m.v.dot(n)
				if into > 0.0:
					m.v += n * into * 1.8 # lively
					_clack(into, 1.5)
	var i := 0
	while i < ms.size():
		var a := ms[i]
		var j := i + 1
		while j < ms.size():
			var b := ms[j]
			j += 1
			if a.dead or b.dead or a.v == Vector2.ZERO and b.v == Vector2.ZERO:
				continue
			var gap := a.r + b.r
			if absf(b.p.x - a.p.x) > gap or absf(b.p.y - a.p.y) > gap:
				continue
			var d := b.p - a.p
			var l := d.length()
			if l < gap:
				_meet(a, b, d / l if l > 0.001 else Vector2.RIGHT, gap - l)
		i += 1
	ms = ms.filter(func(m: M) -> bool: return not m.dead)


func _meet(a: M, b: M, n: Vector2, deep: float) -> void:
	if a.kind == POPPER or b.kind == POPPER:
		_burst(a if a.kind == POPPER else b)
		if a.kind == POPPER and b.kind == POPPER:
			b.dead = true
		return
	if a.kind == RAINBOW and b.kind == MARBLE or b.kind == RAINBOW and a.kind == MARBLE:
		_fuse(a, b, (b if a.kind == RAINBOW else a).lv + 1)
		return
	if a.kind == RAINBOW and b.kind == STONE or b.kind == RAINBOW and a.kind == STONE:
		_crack(a if a.kind == STONE else b, 9)
		(a if a.kind == RAINBOW else b).dead = true
		_fused += 1
		return
	if a.kind == MARBLE and b.kind == MARBLE and a.lv == b.lv:
		_fuse(a, b, a.lv + 1)
		return
	var ia := 1.0 / a.mass
	var ib := 1.0 / b.mass
	a.p -= n * deep * ia / (ia + ib)
	b.p += n * deep * ib / (ia + ib)
	var rel := (b.v - a.v).dot(n)
	if rel < 0.0:
		var imp := -(1.0 + 0.9) * rel / (ia + ib)
		a.v -= n * imp * ia
		b.v += n * imp * ib
		_clack(-rel, 1.0)


func _clack(speed: float, pitch: float) -> void:
	if _click > 0.0 or speed < 40.0:
		return
	_click = 0.035
	Sfx.play("clink", pitch * randf_range(0.92, 1.08), remap(clampf(speed, 40.0, 900.0), 40.0, 900.0, -22.0, -5.0))
	if speed > 500.0:
		Save.buzz(6)


func _fuse(a: M, b: M, lv: int) -> void:
	a.dead = true
	b.dead = true
	var w := a.mass + b.mass
	var at := (a.p * a.mass + b.p * b.mass) / w
	var m := _make(MARBLE, mini(lv, RADII.size()), at)
	m.v = (a.v * a.mass + b.v * b.mass) / w * 0.6
	m.p = m.p.clamp(Vector2.ONE * (RIM + m.r), Vector2(W - RIM - m.r, TRAY - RIM - m.r))
	_squash(m, 0.55)
	_fused += 1
	top_lv = maxi(top_lv, lv)
	var pts := 10 * int(pow(2, lv - 1)) * _fused
	score += pts
	_text(at - Vector2(0, m.r), "+%d" % pts if _fused == 1 else "+%d  ×%d" % [pts, _fused], COLORS[m.lv - 1].darkened(0.1))
	_ring(at, m.r + 90.0, COLORS[m.lv - 1])
	_chips(at, COLORS[m.lv - 1], 8)
	_shake = minf(10.0, _shake + 2.0 + lv)
	Sfx.note(mini(10, lv - 2 + _fused), -1.0)
	Save.buzz(12 + lv * 2)
	_shove(m, at, m.r + 110.0, 300.0)
	for o in ms:
		if o.kind == STONE and not o.dead and o.p.distance_to(at) < m.r + o.r + 30.0:
			_crack(o, 1)
	if lv >= target:
		_won(m)


## Push everything near a point outward. Lighter marbles go further.
func _shove(except: M, at: Vector2, reach: float, power: float) -> void:
	for o in ms:
		if o == except or o.dead or o.kind == POPPER:
			continue
		var d := o.p - at
		var gap := d.length() - o.r
		if gap < reach and d != Vector2.ZERO:
			o.v += d.normalized() * power * (1.0 - clampf(gap / reach, 0.0, 1.0)) * minf(1.3, 34.0 / o.r) * (0.6 if o.kind == STONE else 1.0)


func _burst(m: M) -> void:
	m.dead = true
	_ring(m.p, 190.0, Color("ff7a45"))
	_chips(m.p, Color("ffb52e"), 18)
	_shake = 12.0
	Sfx.play("boom", 1.5, -4.0)
	Save.buzz(35)
	_shove(m, m.p, 190.0, 820.0)
	for o in ms:
		if o.kind == STONE and not o.dead and o.p.distance_to(m.p) < 150.0:
			_crack(o, 9)


func _crack(o: M, by: int) -> void:
	o.hp -= by
	_chips(o.p, Color("a39fb8"), 6)
	_squash(o, 0.8)
	Sfx.play("thud", 1.4, -8.0)
	if o.hp > 0:
		return
	o.dead = true
	score += 50
	_text(o.p, "+50", Color("76739a"))
	_chips(o.p, Color("c9c5da"), 12)
	_ring(o.p, 50.0, Color("a39fb8"))


## Everything has stopped: settle up and hand the turn back.
func _check_rest(dt: float) -> void:
	for m in ms:
		if m.v.length() > 6.0:
			_quiet = 0.0
			return
		m.v = Vector2.ZERO
	_quiet += dt
	if _quiet < 0.08 or over:
		return
	rolling = false
	if _fused > 0:
		misses = 0
	else:
		misses += 1
		if misses >= limit:
			misses = 0
			_shake = 6.0
			_drop_in(STONE, 1, 0.15)
	for m in ms:
		if m.p.y > LINE:
			m.dead = true
			hearts -= 1
			_hurt = 1.0
			_shake = 12.0
			_chips(m.p, COLORS[m.lv - 1] if m.kind == MARBLE else Color("a39fb8"), 16)
			_ring(m.p, 70.0, Pal.BAD)
			Sfx.play("bad", 1.0)
			Save.buzz(40)
	ms = ms.filter(func(m: M) -> bool: return not m.dead)
	if hearts <= 0:
		hearts = 0
		_record()
		lose("Out of hearts", "Best marble: %d of %d  ·  %d points" % [top_lv, target, score])
		return
	_pop_cup()


func _record() -> String:
	var key := Save.best_key(info.id, opts)
	var best: int = Save.best.get(key, 0)
	if score <= best:
		return ""
	Save.best[key] = score
	Save.flush()
	return "  ·  new best!" if best > 0 else ""


func _won(m: M) -> void:
	score += hearts * 100
	for i in 3:
		_ring(m.p, 160.0 + i * 120.0, COLORS[m.lv - 1].lightened(0.2 * i))
	win(1.2, "%d shots  ·  %d points%s" % [shots, score, _record()])


func _ring(p: Vector2, r: float, c: Color) -> void:
	var b := Bit.new()
	b.kind = 1
	b.p = p
	b.s = r
	b.c = c
	b.life = 0.5
	bits.append(b)


func _text(p: Vector2, text: String, c: Color) -> void:
	var b := Bit.new()
	b.kind = 2
	b.p = p
	b.text = text
	b.c = c
	b.life = 1.0
	bits.append(b)


func _chips(p: Vector2, c: Color, n: int) -> void:
	for i in (n if not Save.calm else floori(n * 0.4)):
		var b := Bit.new()
		b.p = p
		b.v = Vector2.from_angle(randf() * TAU) * randf_range(120, 420)
		b.c = c.lightened(randf() * 0.4)
		b.s = randf_range(4, 9)
		b.life = randf_range(0.3, 0.6)
		bits.append(b)


# --- drawing -----------------------------------------------------------------

func _draw_stage(ci: Control) -> void:
	if queue.is_empty():
		return
	_draw_hud(ci)
	var o := Vector2(0, TOP) + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * (0.3 if Save.calm else 1.0)
	Ui.rrect(ci, Rect2(o + Vector2(0, 9), Vector2(W, TRAY)), Color("8f5a38"), 60)
	Ui.rrect(ci, Rect2(o, Vector2(W, TRAY)), Color("c98a5b").lerp(Pal.BAD, snappedf(_hurt, 0.05) * 0.8), 60)
	Ui.rrect(ci, Rect2(o + Vector2.ONE * (RIM - 5.0), Vector2(W, TRAY) - Vector2.ONE * (RIM - 5.0) * 2.0), Color("a86f45"), 48)
	var felt := Rect2(o + Vector2.ONE * RIM, Vector2(W, TRAY) - Vector2.ONE * RIM * 2.0)
	Ui.rrect(ci, felt, Color("fff6ea"), 42)
	# the launch strip
	var strip := Rect2(felt.position.x, o.y + LINE, felt.size.x, felt.end.y - o.y - LINE)
	Ui.rrect(ci, strip, Color("f8e3cf"), 42)
	ci.draw_rect(Rect2(strip.position, Vector2(strip.size.x, 42)), Color("f8e3cf"))
	var dash := 18.0
	var hot := Color("e3b795").lerp(Pal.BAD, _danger * (0.6 + 0.4 * sin(_time * 14.0)))
	for i in range(0, int(felt.size.x / dash), 2):
		ci.draw_line(Vector2(felt.position.x + 8 + i * dash, o.y + LINE), Vector2(felt.position.x + 8 + (i + 1) * dash, o.y + LINE), hot, 4.0 + 2.0 * _danger, true)
	_draw_cup(ci, o)
	for g in pegs:
		Art.circle(ci, o + g + Vector2(0, 5), PEG_R, Color("b0714a", 0.5))
		Art.circle(ci, o + g, PEG_R, Color("e0574a"))
		Art.circle(ci, o + g, PEG_R * 0.62, Color("ff8a7a"))
	if _touch and not over:
		_draw_aim(ci, o)
	for m in ms:
		if m.kind == MARBLE and m.drop <= 0.0:
			Art.ellipse(ci, o + m.p + Vector2(0, m.r * 0.32), m.r, m.r * 0.86, Color("8f5a38", 0.22))
	for m in ms:
		_draw_m(ci, m, o)
	for b in bits:
		var k := clampf(b.t / b.life, 0.0, 1.0)
		match b.kind:
			0:
				Art.circle(ci, o + b.p, b.s * (1.0 - k), b.c)
			1:
				var e := 1.0 - pow(1.0 - k, 3.0)
				ci.draw_arc(o + b.p, maxf(1.0, b.s * e), 0, TAU, 48, Color(b.c, (1.0 - k) * 0.9), maxf(1.0, 14.0 * (1.0 - k)), true)
			2:
				Ui.text_centered(ci, Ui.BOLD, b.text, o + b.p, int(32 * minf(1.0, 0.5 + b.t * 6.0)), Color(b.c, 1.0 - k * k))


func _draw_m(ci: Control, m: M, o: Vector2) -> void:
	if m.drop >= 1.0:
		return
	var p := o + m.p - Vector2(0, m.drop * 260.0)
	_ball(ci, p, m.r * m.s * (1.0 + m.drop * 0.4), m.kind, m.lv, m.rot, m.hp)


func _ball(ci: Control, p: Vector2, r: float, kind: int, lv: int, rot: float, hp := 2) -> void:
	if r < 1.0:
		return
	match kind:
		MARBLE:
			if lv >= target:
				Art.circle(ci, p, r * (1.16 + 0.04 * sin(_time * 5.0)), Color("ffd84d", 0.55))
			Art.marble(ci, p, r, COLORS[lv - 1], rot)
			Ui.text_centered(ci, Ui.BOLD, str(lv), p, maxi(8, int(r * 0.95)), Color.WHITE)
		STONE:
			Art.circle(ci, p + Vector2(0, r * 0.14), r, Color("6f6b88"))
			Art.circle(ci, p, r * 0.97, Color("a39fb8"))
			Art.circle(ci, p + Vector2(-r * 0.3, -r * 0.32), r * 0.24, Color("bcb8ce"))
			Art.circle(ci, p + Vector2(r * 0.34, r * 0.2), r * 0.16, Color("8b87a3"))
			if hp < 2:
				ci.draw_polyline(PackedVector2Array([p + Vector2(-r * 0.6, -r * 0.5), p + Vector2(-r * 0.1, -r * 0.1), p + Vector2(0, r * 0.3), p + Vector2(r * 0.5, r * 0.6)]), Color("5b5775"), r * 0.12, true)
		POPPER:
			Art.circle(ci, p, r * (1.14 + 0.06 * sin(_time * 9.0)), Color("ff7a45", 0.3))
			Art.marble(ci, p, r, Color("3a3560"), rot)
			for i in 8:
				var a := Vector2.from_angle(i * TAU / 8.0 + _time)
				ci.draw_line(p + a * r * 0.28, p + a * r * 0.55, Color("ffb52e"), r * 0.13, true)
		RAINBOW:
			for i in 6:
				ci.draw_arc(p, r * (0.95 - i * 0.14), 0, TAU, 32, Color.from_hsv(fposmod(i / 6.0 + _time * 0.15, 1.0), 0.6, 1.0), r * 0.16, true)
			Art.circle(ci, p, r * 0.24, Color.WHITE)
			Art.circle(ci, p + Vector2(-r * 0.34, -r * 0.38), r * 0.18, Color(1, 1, 1, 0.8))


func _draw_cup(ci: Control, o: Vector2) -> void:
	var c := o + CUP
	var n: Array = queue[0]
	Art.circle(ci, c, 46.0, Color("ecc9a8"))
	Art.circle(ci, c, 39.0, Color("fbeee6"))
	if not rolling:
		var r := RADII[n[1] - 1] if n[0] == MARBLE else 26.0
		_ball(ci, c, r * _cup_s, n[0], n[1], 0.0)
	# what's next
	var x := o.x + W - 150.0
	ci.draw_string(Ui.BOLD, Vector2(x - 54, c.y + 8), "Next", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("b08a6a"))
	for i in 2:
		var q: Array = queue[(i + 1) if not rolling else i]
		_ball(ci, Vector2(x + 34 + i * 54, c.y), (23.0 - i * 4.0), q[0], q[1], 0.0)
	# misses so far
	if limit >= 99:
		return
	ci.draw_string(Ui.BOLD, Vector2(o.x + 44, c.y - 14), "Stone in", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("b08a6a"))
	for i in limit:
		var at := Vector2(o.x + 56 + i * 30.0, c.y + 14)
		Art.circle(ci, at, 11.0, Color("ecc9a8"))
		var k := clampf(_miss_vis - i, 0.0, 1.0)
		if k > 0.02:
			Art.circle(ci, at, 11.0 * k, Color("6f6b88"))


func _draw_aim(ci: Control, o: Vector2) -> void:
	var f := (_from - _stage.position) / _k
	var a := (_at - _stage.position) / _k
	var v := _pull()
	ci.draw_line(f, a, Color(Pal.INK, 0.12), 8.0, true)
	Art.circle(ci, f, 13, Color(Pal.INK, 0.14))
	Art.circle(ci, a, 24, Color(Pal.INK, 0.22))
	if v == Vector2.ZERO or rolling:
		return
	var n: Array = queue[0]
	var r := RADII[n[1] - 1] if n[0] == MARBLE else 26.0
	var p := CUP
	var dt := 1.0 / 120.0
	var col := COLORS[n[1] - 1] if n[0] == MARBLE else Color("ff7a45")
	var bounces := 0
	var hit := false
	for i in 400:
		v = roll(v, dt)
		if v.length() < 8.0:
			break
		p += v * dt
		if p.x < RIM + r or p.x > W - RIM - r:
			p.x = clampf(p.x, RIM + r, W - RIM - r)
			v.x *= -0.82
			bounces += 1
		if p.y < RIM + r:
			p.y = RIM + r
			v.y *= -0.82
			bounces += 1
		for m in ms:
			if m.p.distance_to(p) < m.r + r:
				hit = true
		for g in pegs:
			if g.distance_to(p) < PEG_R + r:
				hit = true
		if hit or bounces > 2:
			break
		if i % 5 == 4:
			Art.circle(ci, o + p, 5.5 - minf(3.0, i * 0.012), Color(col, 0.75))
	ci.draw_arc(o + p, r, 0, TAU, 36, Color(col, 0.8), 3.5, true)


func _draw_hud(ci: Control) -> void:
	Ui.rrect(ci, Rect2(0, 0, W, TOP - 16.0), Color.WHITE, 36)
	var y := (TOP - 16.0) * 0.5
	var hs := minf(38.0, 100.0 / maxi(1, hearts_max - 1))
	for i in hearts_max:
		var pulse := 1.0 + (0.1 * sin(_time * 8.0) if hearts == 1 and i == 0 else 0.0)
		Art.heart(ci, Vector2(40 + i * hs, y), minf(15.0, hs * 0.5) * pulse, Color("ff5d73") if i < hearts else Color("ead9e0"))
	# the ladder up to the goal
	var x0 := 178.0
	var x1 := W - 138.0
	for i in target:
		var x := lerpf(x0, x1, i / float(maxi(1, target - 1)))
		var r := lerpf(11.0, 24.0, i / float(maxi(1, target - 1)))
		if i + 1 <= top_lv or i + 1 == target:
			_ball(ci, Vector2(x, y), r, MARBLE, i + 1, 0.0)
		else:
			Art.circle(ci, Vector2(x, y), r, Color("f0e3da"))
			Ui.text_centered(ci, Ui.BOLD, str(i + 1), Vector2(x, y), int(r * 0.95), Color("c9b3a2"))
	var pts := str(score)
	var pw := Ui.BOLD.get_string_size(pts, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	ci.draw_string(Ui.BOLD, Vector2(W - 28 - pw, y + 11), pts, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Pal.INK)
