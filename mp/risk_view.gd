class_name RiskView
extends MpView
## The Jam Wars board: lands as round tokens on a picnic table, tap to pick, buttons to roll.
## Placing: tap a land, then +1 / +5 / All. Attacking: tap one of yours (2+ armies), then a neighbour
## of theirs, then Roll (one round of dice) or Blitz (until it is decided). Moving: tap two connected
## lands of yours, then Half / All, or Skip.

const REGION_TINT: Array[Color] = [Color("d3dba4"), Color("dcc6fa"), Color("f2c9a1"), Color("a9e6e6")]

var _s: Dictionary = {}
var _my := -1
var _sel := -1
var _tgt := -1
var _flash := 0.0
var _flash_land := -1
var _board := Rect2()
var _b: Array[JuicyButton] = []
var _status: Label
var _game := JamWars.new()


func _ready() -> void:
	RiskMap.ensure()
	_status = Ui.label("", 26, Pal.INK)
	add_child(_status)
	for i in 3:
		var b := JuicyButton.make("", "", Pal.BRAND, Color.WHITE)
		b.font_size = 26
		b.radius = 26
		b.depth = 5.0
		b.pressed.connect(_press.bind(i))
		add_child(b)
		_b.append(b)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var bottom := 90.0 + 44.0 + 36.0
	var side := minf(size.x, size.y - bottom)
	_board = Rect2((size.x - side) * 0.5, 0, side, side)
	var y := side + 6.0
	_status.position = Vector2(0, y + 28.0)
	_status.size = Vector2(size.x, 40)
	var w := (size.x - 24.0) / 3.0
	for i in 3:
		_b[i].position = Vector2(i * (w + 12.0), size.y - 88.0)
		_b[i].size = Vector2(w, 88.0)
	queue_redraw()


func _p(i: int) -> Vector2:
	return _board.position + RiskMap.pos[i] * _board.size


func _r() -> float:
	return _board.size.x * 0.066


func show_state(s: Dictionary, my_seat: int, last: Variant) -> void:
	var old_ph := int(_s.get("ph", -1))
	var old_t := int(_s.get("t", -1))
	_s = s
	_my = my_seat
	if int(s.t) != old_t or int(s.ph) != old_ph:
		_tgt = -1
		if int(s.ph) != 1 and int(s.ph) != 2:
			_sel = _sel if int(s.ph) == 0 and _sel >= 0 and int(s.o[_sel]) == _my else -1
	if _sel >= 0 and (int(s.o[_sel]) != _my or (int(s.ph) >= 1 and int(s.a[_sel]) < 2)):
		_sel = -1
	if _tgt >= 0 and int(s.ph) == 1 and int(s.o[_tgt]) == _my:
		_tgt = -1
	if last is Array and int(s.get("w", -2)) == -2 or last is Array:
		var lg: Dictionary = s.get("log", {})
		if not lg.is_empty() and typeof(lg.get("to")) == TYPE_INT:
			_flash_land = int(lg.to)
			_flash = 1.0
			var t := create_tween()
			t.tween_method(func(v: float) -> void:
				_flash = v
				queue_redraw(), 1.0, 0.0, Fx.d(0.7))
	_update()


func _mine() -> bool:
	return enabled and not _s.is_empty() and int(_s.t) == _my and int(_s.w) == -2


func _update() -> void:
	if _s.is_empty():
		return
	var ph := int(_s.ph)
	var mine := _mine()
	for b in _b:
		b.visible = mine
		b.disabled = false
		b.fill = Pal.BRAND
		b.fg = Color.WHITE
	var st := ""
	if not mine:
		st = _last_line()
	elif ph == 0:
		st = "Place %d %s" % [int(_s.pool), "army" if int(_s.pool) == 1 else "armies"] + ("" if _sel >= 0 else " · tap one of yours")
		_btn(0, "+1", _sel >= 0)
		_btn(1, "+5", _sel >= 0 and int(_s.pool) > 1)
		_btn(2, "All (%d)" % int(_s.pool), _sel >= 0)
	elif ph == 1:
		if _sel < 0:
			st = "Tap one of yours with 2+ armies"
		elif _tgt < 0:
			st = _last_line() if _my_last() else "Tap a neighbour to attack"
		else:
			st = "%d armies against %d" % [int(_s.a[_sel]), int(_s.a[_tgt])]
		_btn(0, "Roll", _sel >= 0 and _tgt >= 0)
		_btn(1, "Blitz", _sel >= 0 and _tgt >= 0)
		_btn(2, "Done attacking", true)
		_b[2].fill = Pal.CARD
		_b[2].fg = Pal.INK
		_b[2].font_size = 22
	else:
		st = "Move armies once, or skip" if _sel < 0 else ("Tap where they go" if _tgt < 0 else "Move how many?")
		_btn(0, "Half", _sel >= 0 and _tgt >= 0)
		_btn(1, "All", _sel >= 0 and _tgt >= 0)
		_btn(2, "Skip", true)
		_b[2].fill = Pal.CARD
		_b[2].fg = Pal.INK
	if ph != 1:
		_b[2].font_size = 26
	_status.text = st
	queue_redraw()


func _btn(i: int, text: String, on: bool) -> void:
	_b[i].text = text
	_b[i].disabled = not on


func _my_last() -> bool:
	var lg: Dictionary = _s.get("log", {})
	return not lg.is_empty() and int(lg.by) == _my and int(_s.ac) > 0


func _last_line() -> String:
	var lg: Dictionary = _s.get("log", {})
	if lg.is_empty() or int(_s.w) != -2:
		return ""
	var dice := "%s vs %s" % [" ".join(lg.ad.map(str)), " ".join(lg.dd.map(str))]
	return "%s · %s" % [dice, "taken!" if lg.won else "lost %d, they lost %d" % [lg.al, lg.dl]]


func _press(i: int) -> void:
	if not _mine():
		return
	var ph := int(_s.ph)
	if ph == 0:
		var n := 1 if i == 0 else (mini(5, int(_s.pool)) if i == 1 else int(_s.pool))
		if _sel >= 0:
			act.emit({"k": "p", "to": _sel, "n": n})
	elif ph == 1:
		if i == 2:
			_sel = -1
			_tgt = -1
			act.emit({"k": "e"})
		elif _sel >= 0 and _tgt >= 0:
			act.emit({"k": "a", "f": _sel, "to": _tgt, "all": i == 1})
	else:
		if i == 2:
			act.emit({"k": "e"})
		elif _sel >= 0 and _tgt >= 0:
			var have := int(_s.a[_sel]) - 1
			act.emit({"k": "f", "f": _sel, "to": _tgt, "n": maxi(1, have / 2) if i == 0 else have})


func _land_at(p: Vector2) -> int:
	var best := -1
	var bd := _r() * 1.35
	for i in RiskMap.N:
		var d := _p(i).distance_to(p)
		if d < bd:
			bd = d
			best = i
	return best


func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if not (mb and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed) or not _mine():
		return
	var i := _land_at(mb.position)
	if i < 0:
		_sel = -1
		_tgt = -1
		_update()
		return
	var ph := int(_s.ph)
	var mine := int(_s.o[i]) == _my
	if ph == 0:
		if mine:
			_sel = i
	elif ph == 1:
		if mine and int(_s.a[i]) >= 2:
			_sel = i
			_tgt = -1
		elif not mine and _sel >= 0 and RiskMap.adj[_sel].has(i):
			_tgt = i
	else:
		if mine and int(_s.a[i]) >= 2 and (_sel < 0 or _tgt >= 0 or i == _sel):
			_sel = i
			_tgt = -1
		elif mine and _sel >= 0 and i != _sel and _game.connected(_s, _sel, i):
			_tgt = i
	Sfx.play("tap")
	_update()


func _draw() -> void:
	if _s.is_empty():
		return
	var rad := _r()
	Ui.rrect(self, _board.grow(rad * 0.4), Color("ecebf7"), rad)
	# regions: soft blobs
	for i in RiskMap.N:
		Art.circle(self, _p(i), rad * 1.75, Color(REGION_TINT[RiskMap.region[i]], 0.55))
	for i in RiskMap.N:
		for j: int in RiskMap.adj[i]:
			if j > i:
				draw_line(_p(i), _p(j), Color("b9b6d6"), 5.0, true)
	var ph := int(_s.ph)
	var mine := _mine()
	for i in RiskMap.N:
		var c := _p(i)
		var owner := int(_s.o[i])
		var col: Color = Pal.CANDY[owner % Pal.CANDY.size()]
		# what you can tap right now
		if mine:
			var hint := false
			if ph == 0 and owner == _my:
				hint = true
			elif ph == 1 and _sel >= 0 and owner != _my and RiskMap.adj[_sel].has(i):
				hint = true
			elif ph == 1 and owner == _my and int(_s.a[i]) >= 2 and _sel < 0:
				hint = true
			elif ph == 2 and _sel >= 0 and owner == _my and i != _sel and _game.connected(_s, _sel, i):
				hint = true
			elif ph == 2 and _sel < 0 and owner == _my and int(_s.a[i]) >= 2:
				hint = true
			if hint:
				draw_arc(c, rad * 1.28, 0.0, TAU, 40, Color(Pal.INK, 0.35), 4.0, true)
		if i == _sel or i == _tgt:
			Art.circle(self, c, rad * 1.22, Pal.INK if i == _sel else Pal.BAD)
		Art.circle(self, c, rad * 1.04, col.darkened(0.18))
		Art.circle(self, c, rad * 0.94, col)
		if i == _flash_land and _flash > 0.0:
			draw_arc(c, rad * (1.2 + (1.0 - _flash) * 0.9), 0.0, TAU, 40, Color(1, 1, 1, _flash), 6.0, true)
		var dark := owner == 2 # yellow wants dark text
		Ui.text_centered(self, Ui.BOLD, str(int(_s.a[i])), c + Vector2(0, 1), int(rad * 1.0), Pal.INK if dark else Color.WHITE)
	# legend: region bonuses
	var y := _board.end.y + _board.size.y * 0.0 - 4.0
	var x := _board.position.x + 8.0
	for r in 4:
		Art.circle(self, Vector2(x + 10, y + 12), 10, REGION_TINT[r])
		draw_string(Ui.BOLD, Vector2(x + 26, y + 20), "+%d" % RiskMap.BONUS[r], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Pal.MUTED)
		x += 86.0
	draw_string(Ui.REG, Vector2(x + 6, y + 20), "whole region bonus", HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 8.0, 20, Pal.MUTED)
