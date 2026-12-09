class_name StepSlider
extends Control
## Difficulty slider: ten notches, a chunky thumb with the number on it, and a
## line saying what the setting means for this game.

signal changed(value: int)

const PAD := 34.0

var value := 3
var accent := Pal.BRAND
var describe := Callable()     # func(d: int) -> String
var _vis := 3.0
var _pop := 0.0
var _held := false
var _tw: Tween


func _init() -> void:
	mouse_default_cursor_shape = CURSOR_POINTING_HAND


func setup(v: int, color: Color, desc: Callable) -> StepSlider:
	value = v
	_vis = v
	accent = color
	describe = desc
	return self


func _x(v: float) -> float:
	return lerpf(PAD, size.x - PAD, (v - Puzzle.MIN_D) / float(Puzzle.MAX_D - Puzzle.MIN_D))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_held = e.pressed
		if e.pressed:
			_grab(e.position.x)
		_pop_to(1.0 if e.pressed else 0.0)
		accept_event()
	elif e is InputEventMouseMotion and _held:
		_grab(e.position.x)
		accept_event()


func _grab(x: float) -> void:
	var v := clampi(roundi(remap(x, PAD, size.x - PAD, Puzzle.MIN_D, Puzzle.MAX_D)), Puzzle.MIN_D, Puzzle.MAX_D)
	if v == value:
		return
	value = v
	Sfx.play("tap", 0.8 + v * 0.07)
	Save.buzz(8)
	changed.emit(v)


func _pop_to(to: float) -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "_pop", to, Fx.d(0.25)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(dt: float) -> void:
	var v := lerpf(_vis, value, Fx.damp(22.0, dt))
	if Fx.near(v, value):
		v = value
	if v == _vis and not (_tw and _tw.is_running()):
		return
	_vis = v
	queue_redraw()


func _draw() -> void:
	draw_string(Ui.BOLD, Vector2(6, 24), "Difficulty", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Pal.INK)
	var nm := Puzzle.name_of(value)
	var nw := Ui.BOLD.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	draw_string(Ui.BOLD, Vector2(size.x - 6 - nw, 24), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, accent.darkened(0.15))
	var y := 72.0
	var bar := Rect2(PAD - 12, y - 10, size.x - (PAD - 12) * 2.0, 20)
	Ui.rrect(self, bar, Pal.LINE, 10)
	Ui.rrect(self, Rect2(bar.position, Vector2(_x(_vis) - bar.position.x + 10, 20)), accent, 10)
	for i in range(Puzzle.MIN_D, Puzzle.MAX_D + 1):
		Art.circle(self, Vector2(_x(i), y), 3.5, Color(1, 1, 1, 0.8) if i <= _vis else Color(Pal.MUTED, 0.5))
	var c := Vector2(_x(_vis), y)
	var r := 29.0 + 5.0 * _pop
	Art.circle(self, c + Vector2(0, 4), r, accent.darkened(0.25))
	Art.circle(self, c, r, accent)
	Art.circle(self, c, r - 5.0, Color.WHITE)
	Ui.text_centered(self, Ui.BOLD, str(value), c, 27, accent.darkened(0.2))
	if describe.is_valid():
		Ui.text_centered(self, Ui.REG, describe.call(value), Vector2(size.x * 0.5, y + 56), 22, Pal.MUTED)
