class_name Ui

const BOLD: Font = preload("res://assets/fonts/Rubik-Bold.ttf")
const REG: Font = preload("res://assets/fonts/Rubik-Regular.ttf")

static var _cache := {}


static func label(text: String, size: int, color: Color, bold := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", BOLD if bold else REG)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Text colour that can be read on top of `bg`.
static func on(bg: Color) -> Color:
	return Pal.INK if bg.get_luminance() > 0.62 else Color.WHITE


static func box(color: Color, radius: float, shadow := 0.0, shadow_a := 0.08) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(int(radius))
	s.corner_detail = 12
	if shadow > 0.0:
		s.shadow_color = Color(Pal.INK, shadow_a)
		s.shadow_size = int(shadow)
		s.shadow_offset = Vector2(0, shadow * 0.4)
	return s


## Rounded rectangle for _draw code. One reused StyleBox per colour/radius.
static func rrect(ci: CanvasItem, r: Rect2, color: Color, radius: float) -> void:
	var key := Vector2i(color.to_rgba32(), int(radius))
	var s: StyleBoxFlat = _cache.get(key)
	if s == null:
		if _cache.size() > 400:
			_cache.clear()
		s = box(color, radius)
		_cache[key] = s
	ci.draw_style_box(s, r)


## Lays a control out. If it is mid-entrance, the layout wins (its target just moved).
static func place(c: Control, r: Rect2) -> void:
	if c.has_meta("fx_slide"):
		var t: Tween = c.get_meta("fx_slide")
		if t and t.is_valid():
			t.kill()
			c.modulate.a = 1.0
	c.position = r.position
	c.size = r.size


static func text_centered(ci: CanvasItem, font: Font, text: String, center: Vector2, fs: int, color: Color) -> void:
	if fs < 1: # things popping in from nothing
		return
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var y := center.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	ci.draw_string(font, Vector2(center.x - w * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)


## x = top inset, y = bottom inset, in viewport units (notches, home bars).
static func insets(c: Control) -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var win := DisplayServer.window_get_size()
	if win.y <= 0:
		return Vector2.ZERO
	var safe := DisplayServer.get_display_safe_area()
	var k := c.get_viewport_rect().size.y / win.y
	return Vector2(maxf(0.0, safe.position.y) * k, maxf(0.0, win.y - safe.end.y) * k)
