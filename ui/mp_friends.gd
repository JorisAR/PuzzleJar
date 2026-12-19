class_name MpFriends
extends Control
## The multiplayer hub: pick a game, see your friends, add a friend, join a table by code.

signal closed
signal table(req: Dictionary) ## see MpTable

var _back: JuicyButton
var _title: Label
var _me: JuicyButton
var _status: JuicyButton
var _scroll: ScrollContainer
var _list: VBoxContainer
var _add: JuicyButton
var _join: JuicyButton
var _toast_l: Label
var _toast_t: Tween
var _sig := ""


func _ready() -> void:
	_back = JuicyButton.make("", "back", Pal.CARD, Pal.INK)
	_back.radius = 26
	_back.pressed.connect(func() -> void:
		if not open_sheet():
			closed.emit())
	add_child(_back)
	_title = Ui.label("Multiplayer", 44, Pal.INK)
	add_child(_title)
	_me = JuicyButton.make("", "", Pal.CARD, Pal.INK)
	_me.font_size = 24
	_me.radius = 22
	_me.depth = 4.0
	_me.pressed.connect(_edit_name)
	add_child(_me)
	_status = JuicyButton.make("", "", Pal.CARD, Pal.MUTED)
	_status.font_size = 20
	_status.radius = 20
	_status.depth = 3.0
	_status.pressed.connect(_relay_sheet)
	add_child(_status)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.scroll_deadzone = 14
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 14)
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	_add = JuicyButton.make("Add friend", "", Pal.BRAND, Color.WHITE)
	_add.font_size = 30
	_add.radius = 30
	_add.pressed.connect(_add_sheet)
	add_child(_add)
	_join = JuicyButton.make("Join a table", "", Pal.CARD, Pal.INK)
	_join.font_size = 30
	_join.radius = 30
	_join.pressed.connect(_join_table)
	add_child(_join)
	_toast_l = Ui.label("", 26, Color.WHITE)
	_toast_l.modulate.a = 0.0
	add_child(_toast_l)
	Net.changed.connect(_refresh)
	Net.invited.connect(_on_invite)
	Net.friend_added.connect(_on_friend)
	Net.acquire()
	resized.connect(_layout)
	_layout()
	_refresh()
	Fx.slide_in(_title, Vector2(-40, 0), 0.05)
	Fx.pop_in(_add, 0.2)
	Fx.pop_in(_join, 0.25)
	var t := Timer.new() # dots and "online" ages move on their own
	t.wait_time = 5.0
	t.autostart = true
	t.timeout.connect(_refresh)
	add_child(t)
	_open_link.call_deferred()


func _exit_tree() -> void:
	Net.changed.disconnect(_refresh)
	Net.invited.disconnect(_on_invite)
	Net.friend_added.disconnect(_on_friend)
	Net.release()


func _layout() -> void:
	var ins := Ui.insets(self)
	var cw := minf(size.x - 40.0, 680.0)
	var cx := (size.x - cw) * 0.5
	var top := 28.0 + ins.x
	Ui.place(_back, Rect2(cx, top, 84, 84))
	Ui.place(_title, Rect2(cx + 100, top + 4, cw - 200, 76))
	Ui.place(_me, Rect2(cx, top + 100, cw * 0.58 - 6, 60))
	Ui.place(_status, Rect2(cx + cw * 0.58 + 6, top + 100, cw * 0.42 - 6, 60))
	var bottom := size.y - 24.0 - ins.y
	Ui.place(_add, Rect2(cx, bottom - 92, cw * 0.5 - 7, 92))
	Ui.place(_join, Rect2(cx + cw * 0.5 + 7, bottom - 92, cw * 0.5 - 7, 92))
	Ui.place(_scroll, Rect2(cx, top + 180, cw, bottom - 92 - 18 - (top + 180)))
	Ui.place(_toast_l, Rect2(cx, bottom - 92 - 64, cw, 48))
	_list.custom_minimum_size.x = cw


func _refresh() -> void:
	_me.text = "%s  ·  tap to rename" % Net.my_name
	_status.text = Net.status().replace("Online · ", "") if Net.is_up() else Net.status()
	_status.fg = Pal.GOOD.darkened(0.2) if Net.is_up() else Pal.MUTED
	# rebuilding under a finger would eat the tap, so only do it when something is different
	var sig := str([Net.friends, Net.invites.keys(), Net.joining.keys(), Net.friends.keys().map(Net.is_online), Save.mp_tables.keys()])
	if sig == _sig:
		return
	_sig = sig
	for c in _list.get_children():
		c.queue_free()
	for gid: String in Save.mp_tables:
		var kept := MpGames.make(gid)
		if kept:
			_pending_row("Carry on: " + kept.title, _kept_text(Save.mp_tables[gid]), func() -> void:
				if not open_sheet():
					table.emit({"mode": "resume", "game": gid}), kept)
	_head("Games", "History", func() -> void:
		if not open_sheet():
			MpHistorySheet.open(self, _host_game))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for g in MpGames.all():
		var tile := GameTile.new()
		tile.game = g
		tile.custom_minimum_size = Vector2(100, 230)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.pressed.connect(func() -> void:
			if not open_sheet():
				_host_game(g.id))
		grid.add_child(tile)
	_list.add_child(grid)
	_head("Friends")
	for code: String in Net.invites:
		_pending_row("Invite out · " + NetCrypt.pretty_code(code), "waiting for someone to use it", func() -> void: _invite_menu(code))
	for code: String in Net.joining:
		_pending_row("Joining · " + NetCrypt.pretty_code(code), "they'll show up when they next open the app", func() -> void: _joining_menu(code))
	var ids: Array = Net.friends.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var oa := Net.is_online(a)
		var ob := Net.is_online(b)
		return oa and not ob if oa != ob else Net.friends[a].name.naturalnocasecmp_to(Net.friends[b].name) < 0)
	if ids.is_empty() and Net.invites.is_empty() and Net.joining.is_empty():
		var l := Ui.label("No friends yet. Tap Add friend: it takes a code or a link, once.", 24, Pal.MUTED, false)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(0, 110)
		_list.add_child(l)
	for id: String in ids:
		var r := Row.new()
		r.id = id
		r.custom_minimum_size = Vector2(0, 104)
		r.play.connect(_play_with)
		r.menu.connect(_friend_menu)
		_list.add_child(r)


func _kept_text(t: Dictionary) -> String:
	var names: Array[String] = []
	for s: Dictionary in t.get("seats", []):
		if s.get("pid", "") != Net.my_id:
			names.append(str(s.name))
	return "with %s  ·  %s" % [", ".join(names), HistoryList._when(int(t.get("t", 0)))]


## A new table, unless one of these was put away half-played: then it's the player's call.
func _host_game(id: String) -> void:
	if not Save.mp_tables.has(id):
		table.emit({"mode": "host", "game": id})
		return
	var g := MpGames.make(id)
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title(g.title)
	s.add_text(_kept_text(Save.mp_tables[id]))
	s.add_button("Carry on", "play", g.accent, Ui.on(g.accent), func() -> void: table.emit({"mode": "resume", "game": id}))
	s.add_button("New table", "next", Pal.BG, Pal.INK, func() -> void: table.emit({"mode": "host", "game": id}))
	s.show_up()


## A section title, with an optional button at its right end.
func _head(t: String, button := "", cb := Callable()) -> void:
	var l := Ui.label(t, 30, Pal.INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.custom_minimum_size = Vector2(0, 52)
	_list.add_child(l)
	if button != "":
		var b := JuicyButton.make(button, "trophy", Pal.CARD, Pal.INK)
		b.font_size = 22
		b.radius = 20
		b.depth = 4.0
		b.mouse_filter = MOUSE_FILTER_PASS
		l.mouse_filter = MOUSE_FILTER_PASS
		l.add_child(b)
		b.set_anchors_preset(PRESET_TOP_RIGHT)
		b.offset_left = -160
		b.offset_right = 0
		b.offset_top = 0
		b.offset_bottom = 52
		b.pressed.connect(cb)


func _pending_row(title: String, sub: String, cb: Callable, game: MpGame = null) -> void:
	var r := PendingRow.new()
	r.game = game
	r.title = title
	r.sub = sub
	r.custom_minimum_size = Vector2(0, 88)
	r.tapped.connect(cb)
	_list.add_child(r)


func toast(t: String) -> void:
	_toast_l.text = t
	_toast_l.add_theme_stylebox_override("normal", Ui.box(Pal.INK, 24))
	if _toast_t:
		_toast_t.kill()
	_toast_t = create_tween()
	_toast_t.tween_property(_toast_l, "modulate:a", 1.0, 0.2)
	_toast_t.tween_interval(2.6)
	_toast_t.tween_property(_toast_l, "modulate:a", 0.0, 0.4)


# --- friends --------------------------------------------------------------------------

func _play_with(id: String) -> void:
	if open_sheet():
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title("Play with %s" % Net.friends[id].name)
	for g in MpGames.all():
		s.add_button(g.title, "play", g.accent, Ui.on(g.accent), func() -> void:
			table.emit({"mode": "host", "game": g.id, "with": id}))
	s.show_up()


func _friend_menu(id: String) -> void:
	if open_sheet():
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title(Net.friends[id].name)
	s.add_button("Remove friend", "close", Pal.BAD, Color.WHITE, func() -> void: Net.remove_friend(id))
	s.add_button("Cancel", "", Pal.BG, Pal.INK, func() -> void: pass)
	s.show_up()


func _invite_menu(code: String) -> void:
	if open_sheet():
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title(NetCrypt.pretty_code(code))
	s.add_button("Share again", "next", Pal.BRAND, Color.WHITE, func() -> void: ShareSheet.open(self, "Add me", "add", code, "Add me on PuzzleJar:"))
	s.add_button("Cancel this invite", "close", Pal.BAD, Color.WHITE, func() -> void:
		Net.invites.erase(code)
		Net._save()
		Net._resub()
		_refresh())
	s.show_up()


func _joining_menu(code: String) -> void:
	if open_sheet():
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title(NetCrypt.pretty_code(code))
	s.add_text("Waiting for them to open the app")
	s.add_button("Stop waiting", "close", Pal.BAD, Color.WHITE, func() -> void:
		Net.joining.erase(code)
		Net._save()
		Net._resub()
		_refresh())
	s.add_button("Keep waiting", "", Pal.BG, Pal.INK, func() -> void: pass)
	s.show_up()


func _add_sheet() -> void:
	if open_sheet():
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title("Add a friend")
	s.add_text("Either way works. They don't need to be online right now.")
	s.add_button("Invite someone", "next", Pal.BRAND, Color.WHITE, func() -> void:
		var pretty := Net.new_invite()
		ShareSheet.open(self, "Your invite", "add", NetCrypt.norm_code(pretty), "Add me on PuzzleJar:")
		_refresh())
	s.add_button("I have a code", "", Pal.BG, Pal.INK, func() -> void: _type_friend_code())
	s.show_up()


func _type_friend_code(prefill := "") -> void:
	TextEntry.ask(self, "Their code", "code", prefill, func(code: String) -> void:
		var err := Net.join_with_code(code)
		if err == "":
			toast("Sent! They show up here once they open the app")
			Sfx.play("pop")
			_refresh()
		else:
			toast(err)
			Sfx.play("bad"), 8)


func _edit_name() -> void:
	if open_sheet():
		return
	TextEntry.ask(self, "Your name", "alpha", Net.my_name, func(t: String) -> void: Net.set_name_to(t), 14)


func _join_table() -> void:
	if open_sheet():
		return
	TextEntry.ask(self, "Table code", "code", "", func(code: String) -> void: _join_code(code), 7)


func _join_code(code: String) -> void:
	var c := NetCrypt.norm_code(code)
	if MpGames.game_of_code(c) == null or c.length() != 7:
		toast("That table code doesn't look right")
		Sfx.play("bad")
		return
	table.emit({"mode": "join", "code": c})


func _relay_sheet() -> void:
	if open_sheet():
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title("Connection")
	s.add_para("Games travel through free public relays, sealed so they can't read them. Several run at once, so one going down changes nothing.")
	var list := Net.relay_list()
	if list.is_empty():
		s.add_para("Not connected right now.", true)
	for r: Dictionary in list:
		s.add_para("%s  %s" % ["●" if r.up else "○", str(r.name).replace("wss://", "")] + ("" if r.up else "  (not reachable)"), r.up, 24)
	s.add_button("Done", "check", Pal.BRAND, Color.WHITE, func() -> void: pass)
	s.show_up()


func _on_invite(from_id: String, from_name: String, game: String, code: String) -> void:
	var g := MpGames.game_of_code(code)
	if g == null or open_sheet():
		return
	Sfx.play("bell")
	var s := Sheet.open(self)
	s.add_title("%s is calling" % from_name)
	s.add_text("Play %s?" % g.title)
	s.add_button("Join", "play", Pal.BRAND, Color.WHITE, func() -> void: table.emit({"mode": "join", "code": code, "with": from_id}))
	s.add_button("Not now", "", Pal.BG, Pal.INK, func() -> void: pass)
	s.show_up()


func _on_friend(id: String) -> void:
	Sfx.play("bell")
	toast("%s is now your friend" % Net.friends[id].name)
	_refresh()


## Opened from a link (#add=CODE or #join=CODE).
func _open_link() -> void:
	var l := Net.take_link()
	if l.has("join"):
		_join_code(l.join)
	elif l.has("add"):
		var code: String = l.add
		var s := Sheet.open(self)
		s.add_title("Add a friend?")
		s.add_text("Someone sent you an invite")
		s.add_button("Add them", "check", Pal.BRAND, Color.WHITE, func() -> void:
			var err := Net.join_with_code(code)
			toast("Sent! They show up here once they open the app" if err == "" else err)
			_refresh())
		s.add_button("No thanks", "", Pal.BG, Pal.INK, func() -> void: pass)
		s.show_up()


func open_sheet() -> Sheet:
	for i in range(get_child_count() - 1, -1, -1):
		var s := get_child(i) as Sheet
		if s and not s.is_closing():
			return s
	return null


func back() -> void:
	closed.emit()


class Row:
	extends Control
	signal play(id: String)
	signal menu(id: String)
	var id := ""
	var _btn: JuicyButton

	func _ready() -> void:
		_btn = JuicyButton.make("Play", "", Pal.BRAND, Color.WHITE)
		_btn.font_size = 26
		_btn.radius = 24
		_btn.disabled = not Net.is_online(id)
		_btn.pressed.connect(func() -> void: play.emit(id))
		add_child(_btn)
		resized.connect(_fit)
		_fit()

	func _fit() -> void:
		_btn.position = Vector2(size.x - 170, 16)
		_btn.size = Vector2(150, 72)

	func _gui_input(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and mb.position.x < size.x - 180:
			menu.emit(id)

	func _draw() -> void:
		Ui.rrect(self, Rect2(Vector2.ZERO, size), Pal.CARD, 30)
		var on := Net.is_online(id)
		Art.circle(self, Vector2(44, size.y * 0.5), 14, Pal.GOOD if on else Pal.LINE)
		var f: Dictionary = Net.friends.get(id, {})
		draw_string(Ui.BOLD, Vector2(78, size.y * 0.5 - 2), str(f.get("name", "?")), HORIZONTAL_ALIGNMENT_LEFT, size.x - 270, 32, Pal.INK)
		draw_string(Ui.REG, Vector2(78, size.y * 0.5 + 30), ("online" if on else "offline") + _score(), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Pal.MUTED)


	## "  ·  3 – 2 to you": games we both sat at.
	func _score() -> String:
		var s := MpHistory.against(id)
		return "" if s[0] + s[1] == 0 else "  ·  you %d – %d them" % s


class PendingRow:
	extends Control
	signal tapped
	var game: MpGame
	var title := ""
	var sub := ""

	func _gui_input(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			tapped.emit()

	func _draw() -> void:
		Ui.rrect(self, Rect2(Vector2.ZERO, size), Color(Pal.CARD, 0.6), 26)
		if game:
			Ui.rrect(self, Rect2(14, size.y * 0.5 - 27, 54, 54), game.accent, 16)
			game.draw_icon(self, Vector2(41, size.y * 0.5), 42)
		else:
			Art.circle(self, Vector2(44, size.y * 0.5), 10, Pal.BRAND)
		draw_string(Ui.BOLD, Vector2(78, size.y * 0.5 - 2), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 100, 26, Pal.INK)
		draw_string(Ui.REG, Vector2(78, size.y * 0.5 + 26), sub, HORIZONTAL_ALIGNMENT_LEFT, size.x - 100, 20, Pal.MUTED)
