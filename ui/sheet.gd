class_name Sheet
extends Control
## Dimmed overlay with a card that springs up. Build one with `open`, then `add_*`.

signal dismissed

var card: Panel
var dismissable := false
var _dim: ColorRect
var _y := 40.0
var _items: Array[Control] = []
var _closing := false
var _rest_y := 0.0
var _outside_press := false
var top_y := -1.0 ## >= 0: sit this far from the top instead of centred (keeps the card above a keyboard)


static func open(parent: Control, width := 560.0) -> Sheet:
	var s := Sheet.new()
	parent.add_child(s)
	s.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	s._dim = ColorRect.new()
	s._dim.color = Color(Pal.INK, 0.45)
	s._dim.mouse_filter = MOUSE_FILTER_IGNORE
	s.add_child(s._dim)
	s._dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	s._dim.modulate.a = 0.0
	s.card = Panel.new()
	s.card.add_theme_stylebox_override("panel", Ui.box(Pal.CARD, 40, 30, 0.2))
	s.card.size.x = minf(width, parent.size.x - 48.0)
	s.add_child(s.card)
	return s


func add_item(c: Control, height: float, gap := 16.0, side := 40.0) -> Control:
	card.add_child(c)
	c.position = Vector2(side, _y)
	c.size = Vector2(card.size.x - side * 2.0, height)
	_y += height + gap
	_items.append(c)
	return c


func add_title(text: String, color := Pal.INK) -> Label:
	var l := Ui.label(text, 44, color)
	add_item(l, 54, 4)
	return l


func add_text(text: String) -> Label:
	var l := Ui.label(text, 25, Pal.MUTED, false)
	var h := 36.0 if text.length() < 40 else 70.0
	add_item(l, h, 20)
	if h > 36.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.set_deferred("size", Vector2(card.size.x - 80.0, h)) # wrapped labels settle a frame late
	return l


## A left-aligned paragraph that wraps; its height is measured up front.
func add_para(text: String, bold := false, size := 25) -> Label:
	var l := Ui.label(text, size, Pal.INK if bold else Pal.MUTED, bold)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var w := card.size.x - 80.0
	var f: Font = Ui.BOLD if bold else Ui.REG
	var h := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, size).y
	add_item(l, h + 4.0, 14)
	return l


func add_button(text: String, icon: String, fill: Color, fg: Color, cb: Callable, closes := true) -> JuicyButton:
	var b := JuicyButton.make(text, icon, fill, fg)
	b.font_size = 30
	b.radius = 30
	add_item(b, 92, 14)
	if closes:
		b.pressed.connect(func() -> void:
			if not _closing:
				close()
				cb.call())
	return b


## Two half-width buttons side by side. Neither closes the sheet by itself.
func add_pair(t1: String, i1: String, cb1: Callable, t2: String, i2: String, cb2: Callable, fill2 := Pal.BG) -> Array[JuicyButton]:
	var out: Array[JuicyButton] = []
	var y := _y
	var w := (card.size.x - 80.0 - 14.0) * 0.5
	for e: Array in [[t1, i1, cb1, Pal.BG], [t2, i2, cb2, fill2]]:
		var b := JuicyButton.make(e[0], e[1], e[3], Pal.INK if e[3] == Pal.BG else Color.WHITE)
		b.font_size = 26
		b.radius = 30
		_y = y
		add_item(b, 92, 14)
		b.size.x = w
		b.position.x = 40.0 + out.size() * (w + 14.0)
		b.pressed.connect(e[2])
		out.append(b)
	return out


## A scroll area for content `full` high. It takes what it needs, or what the screen has left once `below`
## (the buttons still to come) is set aside.
func add_scroll(content: Control, full: float, below: float) -> ScrollBox:
	var b := ScrollBox.make(content)
	var ins := Ui.insets(self)
	var room := size.y - ins.x - ins.y - 60.0 - _y - 20.0 - below - 26.0
	add_item(b, maxf(120.0, minf(full, room)), 20)
	return b


func is_closing() -> bool:
	return _closing


## A tap outside the card dismisses it on release. Closing on press would let the
## release fall through to whatever is underneath (e.g. open another game).
func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if not mb or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	var outside := not card.get_rect().has_point(mb.position)
	if mb.pressed:
		_outside_press = outside
	elif _outside_press:
		_outside_press = false
		if dismissable and outside:
			close()


func add_toggle(text: String, value: bool, cb: Callable) -> void:
	var t := Toggle.new()
	t.text = text
	t.on = value
	t.changed.connect(cb)
	add_item(t, 72, 6)


func show_up() -> void:
	card.size.y = _y + 26.0
	if card.size.y > size.y - 24.0:
		_scroll_all()
	resized.connect(_relayout)
	_relayout()
	card.position.y = size.y + 40.0
	Fx.fade(_dim, 1.0, 0.25)
	var t := create_tween()
	t.tween_property(card, "position:y", _rest_y, Fx.d(0.5)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in _items.size():
		Fx.pop_in(_items[i], 0.12 + i * 0.06, 0.8)


## Last resort for a short window: the whole card scrolls rather than losing its buttons off the edge.
func _scroll_all() -> void:
	var body := Control.new()
	body.custom_minimum_size.y = card.size.y - 20.0
	for c in _items:
		card.remove_child(c)
		body.add_child(c)
		if c is BaseButton:
			c.mouse_filter = MOUSE_FILTER_PASS
	card.size.y = size.y - 24.0
	var b := ScrollBox.make(body)
	card.add_child(b)
	b.position = Vector2(0, 12)
	b.size = card.size - Vector2(0, 24)


func _relayout() -> void:
	_rest_y = (size.y - card.size.y) * 0.5 if top_y < 0.0 else top_y
	card.position = Vector2((size.x - card.size.x) * 0.5, _rest_y)


func close() -> void:
	if _closing:
		return
	_closing = true
	mouse_filter = MOUSE_FILTER_IGNORE
	Fx.fade(_dim, 0.0, 0.2)
	dismissed.emit()
	var t := create_tween()
	t.tween_property(card, "position:y", size.y + 60.0, Fx.d(0.26)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(queue_free)


class Toggle:
	extends BaseButton
	signal changed(on: bool)
	var text := ""
	var on := false
	var _k := 0.0

	func _ready() -> void:
		focus_mode = FOCUS_NONE
		_k = 1.0 if on else 0.0
		pressed.connect(func() -> void:
			on = not on
			Sfx.play("pop", 1.2 if on else 0.9)
			create_tween().tween_method(func(v: float) -> void:
				_k = v
				queue_redraw(), _k, 1.0 if on else 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			changed.emit(on))

	func _draw() -> void:
		var fs := 28
		draw_string(Ui.BOLD, Vector2(4, size.y * 0.5 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Pal.INK)
		var r := Rect2(size.x - 88, size.y * 0.5 - 24, 84, 48)
		Ui.rrect(self, r, Pal.LINE.lerp(Pal.BRAND, clampf(_k, 0, 1)), 24)
		Art.circle(self, Vector2(lerpf(r.position.x + 24, r.end.x - 24, _k), r.get_center().y), 18, Color.WHITE)
