class_name JuicyButton
extends BaseButton
## Chunky button with a little physical depth.

var text := "":
	set(v):
		text = v
		queue_redraw()
var icon := "":
	set(v):
		icon = v
		queue_redraw()
var badge := "":               # little count on the corner
	set(v):
		badge = v
		queue_redraw()
var fill := Pal.CARD
var fg := Pal.INK
var depth := 6.0
var radius := 24.0
var font_size := 26
var _p := 0.0
var _tw: Tween


static func make(p_text: String, p_icon: String, p_fill: Color, p_fg: Color) -> JuicyButton:
	var b := JuicyButton.new()
	b.text = p_text
	b.icon = p_icon
	b.fill = p_fill
	b.fg = p_fg
	return b


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button_down.connect(func() -> void: _go(1.0, 0.06))
	button_up.connect(func() -> void: _go(0.0, 0.3))
	pressed.connect(func() -> void:
		Sfx.play("tap")
		Save.buzz())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _go(to: float, dur: float) -> void:
	if not is_inside_tree():
		return
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_method(_set_press, _p, to, Fx.d(dur)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _set_press(v: float) -> void:
	_p = v
	pivot_offset = size * 0.5
	scale = Vector2.ONE * (1.0 - 0.04 * v)
	queue_redraw()


func _draw() -> void:
	var a := 0.4 if disabled else 1.0
	var face := fill.lightened(0.06) if is_hovered() and not disabled else fill
	var under := fill.darkened(0.16 if fill.get_luminance() < 0.9 else 0.09)
	Ui.rrect(self, Rect2(0, depth, size.x, size.y - depth), under, radius)
	var r := Rect2(0, depth * _p, size.x, size.y - depth)
	Ui.rrect(self, r, face, radius)
	var c := r.get_center()
	var col := Color(fg, a)
	if badge != "":
		var bc := Vector2(r.end.x - 14, r.position.y + 10)
		Art.circle(self, bc, 21, Pal.BAD)
		Ui.text_centered(self, Ui.BOLD, badge, bc, 22, Color.WHITE)
	if text == "":
		Icons.draw(self, icon, c, minf(r.size.x, r.size.y) * 0.42, col)
		return
	if icon == "":
		Ui.text_centered(self, Ui.BOLD, text, c, font_size, col)
		return
	var tw := Ui.BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var isz := float(font_size)
	var total := tw + isz + 12.0
	Icons.draw(self, icon, Vector2(c.x - total * 0.5 + isz * 0.5, c.y), isz, col)
	Ui.text_centered(self, Ui.BOLD, text, Vector2(c.x + (isz + 12.0) * 0.5, c.y), font_size, col)
