class_name ScrollBox
extends Control
## A scroll area that shows it can be scrolled: content fades out at an edge with more behind it, and a thin
## bar marks the place. Everything that may be taller than the screen goes through this.

const FADE := 44.0

var sc: ScrollContainer
var bg := Pal.CARD          ## what is behind it, so the fade blends in
var _over: Control


static func make(content: Control, behind := Pal.CARD) -> ScrollBox:
	var b := ScrollBox.new()
	b.bg = behind
	b.sc = ScrollContainer.new()
	b.sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	b.sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	b.sc.scroll_deadzone = 14
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	if content.mouse_filter == MOUSE_FILTER_STOP:
		content.mouse_filter = MOUSE_FILTER_PASS # a drag anywhere scrolls
	b.sc.add_child(content)
	b.add_child(b.sc)
	b.sc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	b._over = Control.new()
	b._over.mouse_filter = MOUSE_FILTER_IGNORE
	b._over.draw.connect(b._draw_over)
	b.add_child(b._over)
	b._over.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bar := b.sc.get_v_scroll_bar()
	bar.value_changed.connect(func(_v: float) -> void: b._over.queue_redraw())
	bar.changed.connect(b._over.queue_redraw)
	return b


func _draw_over() -> void:
	var bar := sc.get_v_scroll_bar()
	var room := bar.max_value - bar.page
	if room < 2.0:
		return
	var w := size.x
	var clear := Color(bg, 0.0)
	var up := clampf(bar.value / FADE, 0.0, 1.0)
	var down := clampf((room - bar.value) / FADE, 0.0, 1.0)
	if up > 0.0:
		var h := FADE * up
		_over.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]), PackedColorArray([bg, bg, clear, clear]))
	if down > 0.0:
		var y := size.y - FADE * down
		_over.draw_polygon(PackedVector2Array([Vector2(0, y), Vector2(w, y), size, Vector2(0, size.y)]), PackedColorArray([clear, clear, bg, bg]))
	var len := maxf(36.0, size.y * bar.page / bar.max_value)
	Ui.rrect(_over, Rect2(w - 5.0, (size.y - len) * bar.value / room, 5.0, len), Color(Pal.MUTED, 0.35), 2.5)
