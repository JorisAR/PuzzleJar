class_name HistorySheet
## The "Past puzzles" sheet: code entry on top, every puzzle you've opened below.


## `now` is [seed, diff, opts] of the puzzle on the table, or []. `pick` gets (seed, diff, opts).
static func open(parent: Control, info: Dictionary, now: Array, pick: Callable) -> Sheet:
	var accent: Color = info.color
	var s := Sheet.open(parent)
	s.dismissable = true
	s.add_title("Past puzzles")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var field := LineEdit.new()
	field.placeholder_text = "Type or paste a code"
	field.max_length = 26
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.size_flags_vertical = Control.SIZE_FILL
	field.add_theme_font_override("font", Ui.BOLD)
	field.add_theme_font_size_override("font_size", 25)
	field.add_theme_color_override("font_color", Pal.INK)
	field.add_theme_color_override("font_placeholder_color", Pal.MUTED)
	field.add_theme_color_override("caret_color", accent)
	var sb := Ui.box(Pal.BG, 24)
	sb.content_margin_left = 24
	field.add_theme_stylebox_override("normal", sb)
	var fb := Ui.box(Pal.BG, 24)
	fb.content_margin_left = 24
	fb.set_border_width_all(3)
	fb.border_color = accent
	field.add_theme_stylebox_override("focus", fb)
	row.add_child(field)
	var go := JuicyButton.make("Play", "", accent, Color.WHITE)
	go.custom_minimum_size = Vector2(120, 0)
	row.add_child(go)
	s.add_item(row, 78, 18)
	var refuse := func(why: String) -> void:
		Fx.shake(row, 2.0)
		Sfx.play("bad", 1.3)
		field.text = ""
		field.placeholder_text = why
	var submit := func() -> void:
		var p := Puzzle.parse(field.text)
		if p.is_empty():
			refuse.call("That isn't a puzzle code")
		elif p.id != info.id:
			refuse.call("That's a %s code" % Games.by_id(p.id).title)
		else:
			s.close()
			pick.call(p.seed, p.diff, p.opts)
	go.pressed.connect(submit)
	field.text_submitted.connect(func(_t: String) -> void: submit.call())
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := HistoryList.new().setup(info.id, accent, now)
	list.chosen.connect(func(r: Array) -> void:
		Sfx.play("pop")
		s.close()
		pick.call(r[Save.H_SEED], r[Save.H_DIFF], r[Save.H_OPTS]))
	sc.add_child(list)
	s.add_item(sc, clampf(parent.size.y - 640.0, 280.0, 620.0), 18)
	s.add_button("Close", "close", Pal.BG, Pal.INK, func() -> void: pass)
	s.show_up()
	return s
