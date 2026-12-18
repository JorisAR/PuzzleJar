class_name TextEntry
## "Type something" with the system keyboard. The card sits near the top so the keyboard never covers it,
## the field is focused straight away, and a code field keeps itself to characters a code can contain
## (so lower case, spaces and dashes all just work). Enter or Done confirms; a tap outside cancels.


static func ask(parent: Control, title: String, mode: String, initial: String, cb: Callable, max_len := 14) -> Sheet:
	var s := Sheet.open(parent)
	s.dismissable = true
	s.top_y = 70.0 + Ui.insets(parent).x
	s.add_title(title)
	var e := LineEdit.new()
	e.text = initial
	e.max_length = max_len
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.placeholder_text = "ABCD-EFGH" if mode == "code" and max_len == 8 else ("ABC-DEFG" if mode == "code" else "")
	e.add_theme_font_size_override("font_size", 40)
	e.add_theme_font_override("font", Ui.BOLD)
	e.add_theme_color_override("font_color", Pal.INK)
	e.add_theme_color_override("font_placeholder_color", Pal.LINE)
	e.add_theme_color_override("caret_color", Pal.BRAND)
	e.add_theme_stylebox_override("normal", Ui.box(Pal.BG, 24))
	e.add_theme_stylebox_override("focus", Ui.box(Pal.BG, 24))
	e.select_all_on_focus = mode == "alpha"
	e.caret_blink = true
	if mode == "code":
		var fixing := [false]
		e.text_changed.connect(func(t: String) -> void:
			if fixing[0]:
				return
			var c := NetCrypt.norm_code(t).left(max_len)
			if c != t:
				fixing[0] = true
				e.text = c
				e.caret_column = c.length()
				fixing[0] = false)
	var submit := func() -> void:
		var t := e.text.strip_edges()
		if t == "" or (mode == "code" and NetCrypt.norm_code(t).length() != max_len):
			Fx.shake(e)
			Sfx.play("bad")
			return
		DisplayServer.virtual_keyboard_hide()
		s.close()
		cb.call(t)
	e.text_submitted.connect(func(_t: String) -> void: submit.call())
	s.add_item(e, 92, 18)
	if mode == "code":
		s.add_pair("Paste", "copy", func() -> void:
			var c := NetCrypt.norm_code(DisplayServer.clipboard_get()).left(max_len)
			if c != "":
				e.text = c
				e.caret_column = c.length(), "Done", "check", submit, Pal.BRAND)
	else:
		var b := s.add_button("Done", "check", Pal.BRAND, Color.WHITE, func() -> void: pass, false)
		b.pressed.connect(submit)
	s.dismissed.connect(func() -> void: DisplayServer.virtual_keyboard_hide())
	s.show_up()
	e.grab_focus.call_deferred()
	return s
