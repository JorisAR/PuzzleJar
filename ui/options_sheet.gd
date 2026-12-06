class_name OptionsSheet
## Per-game options. Changes are kept straight away and used by the next new puzzle.


## `game` may be the off-tree instance the start sheet uses. `again`, if given, offers to
## replay the current puzzle with the new options.
static func open(parent: Control, game: GameScreen, again := Callable()) -> Sheet:
	var accent: Color = game.info.color
	var id: String = game.info.id
	var list := game._options()
	var s := Sheet.open(parent, 640.0)
	s.dismissable = true
	s.add_title("Options")
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.scroll_deadzone = 14
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(box)
	var rows: Array[ChoiceRow] = []
	var packed := [Save.opts_of(id)] # boxed, so the closures share it
	for i in list.size():
		var r := ChoiceRow.new().setup(list[i], Rules.at(list, packed[0], i), accent)
		r.changed.connect(func(c: int) -> void:
			packed[0] = Rules.put(list, packed[0], i, c)
			Save.set_opts(id, packed[0]))
		box.add_child(r)
		rows.append(r)
	var full := list.size() * (ChoiceRow.H + 8.0)
	var room := parent.size.y - (420.0 if again.is_valid() else 310.0)
	s.add_item(sc, minf(full, room), 14)
	if again.is_valid():
		s.add_button("Restart with these", "restart", accent, Color.WHITE, func() -> void: again.call(packed[0]))
	s.add_pair("Reset", "undo", func() -> void:
		packed[0] = 0
		Save.set_opts(id, 0)
		Sfx.play("pop", 0.9)
		for i in rows.size():
			rows[i].set_choice(list[i].def),
		"Done", "check", func() -> void: s.close(), accent if not again.is_valid() else Pal.BG)
	s.show_up()
	return s
