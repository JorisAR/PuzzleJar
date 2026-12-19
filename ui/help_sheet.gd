class_name HelpSheet
## "How to play", the same for every game: the goal on a tinted card, numbered steps, then extras. The text
## comes from Help; it scrolls when it doesn't fit, and the button always stays in view.

const FS := 25


static func open(parent: Control, id: String, title: String, accent: Color) -> Sheet:
	var d := Help.of(id)
	var s := Sheet.open(parent, 620.0)
	s.dismissable = true
	s.add_title(title)
	var body := Control.new()
	var w := s.card.size.x - 80.0
	var y := _goal(body, w, str(d.get("goal", "")), accent) + 22.0
	var n := 0
	for line: String in d.get("how", []):
		n += 1
		y += _line(body, w, y, line, Pal.INK, accent, str(n)) + 14.0
	var more: Array = d.get("more", [])
	if not more.is_empty():
		y += 8.0
		var head := Ui.label("Good to know", 24, accent.darkened(0.25))
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		head.position = Vector2(2, y)
		head.size = Vector2(w, 32)
		body.add_child(head)
		y += 42.0
		for line: String in more:
			y += _line(body, w, y, line, Pal.MUTED, accent, "") + 10.0
	body.custom_minimum_size.y = y
	s.add_scroll(body, y, 92.0 + 14.0)
	s.add_button("Got it", "check", accent, Ui.on(accent), func() -> void: pass)
	s.show_up()
	return s


static func _text(body: Control, x: float, y: float, w: float, text: String, col: Color, bold: bool) -> float:
	var l := Ui.label(text, FS, col, bold)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var h := (Ui.BOLD if bold else Ui.REG).get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, FS).y + 2.0
	l.position = Vector2(x, y)
	l.size = Vector2(w, h)
	body.add_child(l)
	return h


static func _goal(body: Control, w: float, text: String, accent: Color) -> float:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", Ui.box(accent.lerp(Color.WHITE, 0.84), 24))
	body.add_child(p)
	var cap := Ui.label("Goal", 21, accent.darkened(0.3))
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	cap.position = Vector2(22, 14)
	cap.size = Vector2(200, 28)
	body.add_child(cap)
	var h := 46.0 + _text(body, 22, 44, w - 44.0, text, Pal.INK, true) + 16.0
	p.size = Vector2(w, h)
	return h


## A numbered step, or a dotted line when `mark` is empty.
static func _line(body: Control, w: float, y: float, text: String, col: Color, accent: Color, mark: String) -> float:
	var m := Mark.new()
	m.color = accent
	m.text = mark
	m.position = Vector2(0, y)
	m.size = Vector2(36, 36)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(m)
	return maxf(36.0, _text(body, 50, y + 2.0, w - 62.0, text, col, false))


class Mark:
	extends Control
	var color := Pal.BRAND
	var text := ""

	func _draw() -> void:
		if text == "":
			Art.circle(self, size * 0.5, 5.0, color)
			return
		Art.circle(self, size * 0.5, 17.0, color)
		Ui.text_centered(self, Ui.BOLD, text, size * 0.5, 20, Ui.on(color))
