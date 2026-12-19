class_name MpHistorySheet
## Games played at a table: totals on top, every result below, newest first. Tap one for the final standings.


## `again` gets a game id when the player wants another round of something.
static func open(parent: Control, again: Callable) -> Sheet:
	var s := Sheet.open(parent, 640.0)
	s.dismissable = true
	s.add_title("Played together")
	var all := MpHistory.record()
	s.add_text("Finish a game and it shows up here" if all[0] == 0 else "%d played  ·  %d won" % all)
	var list := List.new()
	list.rows = MpHistory.rows().duplicate()
	list.rows.reverse()
	list.custom_minimum_size.y = maxf(1, list.rows.size()) * List.ROW
	list.chosen.connect(func(r: Dictionary) -> void: _detail(parent, r, func() -> void:
		s.close()
		again.call(r.g)))
	var b := s.add_scroll(list, list.custom_minimum_size.y, 106.0)
	list.box = b.sc
	b.sc.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: list.queue_redraw())
	s.add_button("Close", "close", Pal.BG, Pal.INK, func() -> void: pass)
	s.show_up()
	return s


static func _detail(parent: Control, r: Dictionary, again: Callable) -> void:
	var g := MpGames.make(r.g)
	if g == null:
		return
	Sfx.play("pop")
	var s := Sheet.open(parent, 620.0)
	s.dismissable = true
	s.add_title(g.title)
	s.add_text("%s  ·  %s  ·  %s" % [MpHistory.headline(r), HistoryList._when(r.t), Puzzle.clock(r.secs)])
	var st := Standings.new().setup(r)
	s.add_item(st, st.full(), 16)
	var rec := MpHistory.record(r.g)
	s.add_text("%s: won %d of %d" % [g.title, rec[1], rec[0]])
	var o := MpGames.options_text(g, int(r.o))
	if o != "":
		s.add_para(o, false, 22)
	s.add_button("Play again", "play", g.accent, Ui.on(g.accent), again)
	s.add_button("Back", "back", Pal.BG, Pal.INK, func() -> void: pass)
	s.show_up()


class List:
	extends Control
	signal chosen(row: Dictionary)
	const ROW := 100.0
	var rows: Array = []
	var box: ScrollContainer
	var _press := -1
	var _at := Vector2.ZERO

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_press = floori(e.position.y / ROW)
				_at = e.global_position
			elif _press >= 0:
				var hit := _press
				_press = -1
				if hit < rows.size():
					chosen.emit(rows[hit])
			queue_redraw()
		elif e is InputEventMouseMotion and _press >= 0 and e.global_position.distance_to(_at) > 14.0:
			_press = -1 # it's a scroll, not a tap
			queue_redraw()

	func _draw() -> void:
		if rows.is_empty():
			Ui.text_centered(self, Ui.REG, "Nothing here yet", size * 0.5, 24, Pal.MUTED)
			return
		var top := float(box.scroll_vertical) if box else 0.0
		var view := box.size.y if box else size.y
		for i in range(maxi(0, floori(top / ROW)), mini(rows.size(), ceili((top + view) / ROW) + 1)):
			var r: Dictionary = rows[i]
			var g := MpGames.make(r.g)
			if g == null:
				continue
			var b := Rect2(0, i * ROW + 4, size.x - 14, ROW - 12)
			var win := MpHistory.won(r)
			Ui.rrect(self, b, g.accent.lerp(Color.WHITE, 0.8) if win or _press == i else Pal.BG, 24)
			var pic := Rect2(b.position + Vector2(12, 12), Vector2(64, 64))
			Ui.rrect(self, pic, g.accent, 18)
			g.draw_icon(self, pic.get_center(), 50)
			var mid := b.get_center().y
			draw_string(Ui.BOLD, Vector2(92, mid - 4), MpHistory.headline(r), HORIZONTAL_ALIGNMENT_LEFT, size.x - 220, 26, Pal.INK)
			draw_string(Ui.REG, Vector2(92, mid + 25), MpHistory.others(r), HORIZONTAL_ALIGNMENT_LEFT, size.x - 260, 20, Pal.MUTED)
			var when := HistoryList._when(r.t)
			var w := Ui.REG.get_string_size(when, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			draw_string(Ui.REG, Vector2(b.end.x - 18 - w, mid + 25), when, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Pal.MUTED)
			if win:
				Icons.draw(self, "trophy", Vector2(b.end.x - 34, mid - 14), 28, Color("e8a317"))
