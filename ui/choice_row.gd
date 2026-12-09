class_name ChoiceRow
extends Control
## A label and a strip of choices with a highlight that slides to the one you tap.

signal changed(choice: int)

const H := 104.0
const STRIP := 58.0

var label := ""
var names: Array = []
var choice := 0
var def := 0
var accent := Pal.BRAND
var _vis := 0.0
var _press := Vector2.INF
var _pop := 0.0


func setup(row: Dictionary, c: int, color: Color) -> ChoiceRow:
	label = row.label
	names = row.names
	def = row.def
	choice = c
	_vis = c
	accent = color
	custom_minimum_size.y = H
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_PASS # a drag scrolls the list
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	return self


func set_choice(c: int) -> void:
	choice = c


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press = e.global_position
		elif _press != Vector2.INF:
			_press = Vector2.INF
			if e.position.y > H - STRIP - 12.0:
				_tap(clampi(int(e.position.x / size.x * names.size()), 0, names.size() - 1))
	elif e is InputEventMouseMotion and _press != Vector2.INF and e.global_position.distance_to(_press) > 14.0:
		_press = Vector2.INF # it's a scroll


func _tap(c: int) -> void:
	if c == choice:
		return
	choice = c
	_pop = 1.0
	Sfx.play("tap", 0.9 + c * 0.06)
	Save.buzz(8)
	changed.emit(c)


func _process(dt: float) -> void:
	var v := lerpf(_vis, choice, Fx.damp(20.0, dt))
	var p := lerpf(_pop, 0.0, Fx.damp(9.0, dt))
	if Fx.near(v, choice):
		v = choice
	if p < 0.002:
		p = 0.0
	if v == _vis and p == _pop:
		return
	_vis = v
	_pop = p
	queue_redraw()


func _draw() -> void:
	draw_string(Ui.BOLD, Vector2(6, 26), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Pal.INK)
	if choice != def:
		var lw := Ui.BOLD.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		Art.circle(self, Vector2(22 + lw, 18), 6.0, accent)
	var strip := Rect2(0, H - STRIP - 8.0, size.x, STRIP)
	Ui.rrect(self, strip, Pal.BG, 22)
	var w := strip.size.x / names.size()
	var hi := Rect2(strip.position.x + _vis * w, strip.position.y, w, STRIP).grow(-5.0 + 3.0 * _pop)
	Ui.rrect(self, hi, accent, 18)
	for i in names.size():
		var fs := 23
		var t: String = names[i]
		while fs > 15 and Ui.BOLD.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w - 14.0:
			fs -= 1
		var k := clampf(1.0 - absf(_vis - i), 0.0, 1.0)
		Ui.text_centered(self, Ui.BOLD, t, Vector2(strip.position.x + (i + 0.5) * w, strip.get_center().y), fs, Pal.MUTED.lerp(Color.WHITE, k))
