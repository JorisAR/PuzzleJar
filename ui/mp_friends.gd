class_name MpFriends
extends Control
## The friends screen: who is online, add someone, start a table with them or against a bot.

signal closed
signal table(req: Dictionary) ## {mode: "host"|"join"|"bot", game, with, room}

var _back: JuicyButton
var _title: Label
var _status: Label
var _me: JuicyButton
var _scroll: ScrollContainer
var _list: VBoxContainer
var _add: JuicyButton
var _bot: JuicyButton


func _ready() -> void:
	_back = JuicyButton.make("", "back", Pal.CARD, Pal.INK)
	_back.radius = 26
	_back.pressed.connect(func() -> void:
		if not open_sheet():
			closed.emit())
	add_child(_back)
	_title = Ui.label("Friends", 44, Pal.INK)
	add_child(_title)
	_status = Ui.label("", 22, Pal.MUTED, false)
	add_child(_status)
	_me = JuicyButton.make("", "", Pal.CARD, Pal.INK)
	_me.font_size = 24
	_me.radius = 22
	_me.depth = 4.0
	_me.pressed.connect(_edit_name)
	add_child(_me)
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
	_bot = JuicyButton.make("Play a bot", "", Pal.CARD, Pal.INK)
	_bot.font_size = 30
	_bot.radius = 30
	_bot.pressed.connect(func() -> void:
		if not open_sheet():
			_pick_game(func(g: String) -> void: table.emit({"mode": "bot", "game": g})))
	add_child(_bot)
	Net.changed.connect(_refresh)
	Net.invited.connect(_on_invite)
	Net.acquire()
	resized.connect(_layout)
	_refresh()
	_layout()
	Fx.slide_in(_title, Vector2(-40, 0), 0.05)
	Fx.pop_in(_add, 0.2)
	Fx.pop_in(_bot, 0.25)
	var t := Timer.new() # the dot colours and "online" ages move on their own
	t.wait_time = 5.0
	t.autostart = true
	t.timeout.connect(_refresh)
	add_child(t)


func _exit_tree() -> void:
	Net.changed.disconnect(_refresh)
	Net.invited.disconnect(_on_invite)
	Net.release()


func _layout() -> void:
	var ins := Ui.insets(self)
	var cw := minf(size.x - 40.0, 680.0)
	var cx := (size.x - cw) * 0.5
	var top := 28.0 + ins.x
	Ui.place(_back, Rect2(cx, top, 84, 84))
	Ui.place(_title, Rect2(cx + 100, top + 4, cw - 200, 76))
	Ui.place(_status, Rect2(cx, top + 96, cw, 34))
	Ui.place(_me, Rect2(cx, top + 142, cw, 62))
	var bottom := size.y - 24.0 - ins.y
	Ui.place(_add, Rect2(cx, bottom - 92, cw * 0.5 - 7, 92))
	Ui.place(_bot, Rect2(cx + cw * 0.5 + 7, bottom - 92, cw * 0.5 - 7, 92))
	Ui.place(_scroll, Rect2(cx, top + 222, cw, bottom - 92 - 18 - (top + 222)))
	_list.custom_minimum_size.x = cw


func _refresh() -> void:
	_status.text = Net.status()
	_me.text = "You are %s  ·  tap to rename" % Net.my_name
	for c in _list.get_children():
		c.queue_free()
	if Net.friends.is_empty():
		var l := Ui.label("No friends yet.\nAdd one: you swap a short code, once.", 26, Pal.MUTED, false)
		l.custom_minimum_size = Vector2(0, 160)
		_list.add_child(l)
		return
	var ids: Array = Net.friends.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var oa := Net.is_online(a)
		var ob := Net.is_online(b)
		return oa and not ob if oa != ob else Net.friends[a].name.naturalnocasecmp_to(Net.friends[b].name) < 0)
	for id: String in ids:
		var r := Row.new()
		r.id = id
		r.custom_minimum_size = Vector2(0, 104)
		r.play.connect(_play_with)
		r.menu.connect(_friend_menu)
		_list.add_child(r)


func _play_with(id: String) -> void:
	if open_sheet():
		return
	_pick_game(func(g: String) -> void: table.emit({"mode": "host", "game": g, "with": id}))


## One game: straight through. Several: a sheet to choose.
func _pick_game(cb: Callable) -> void:
	var games := MpGames.all()
	if games.size() == 1:
		cb.call(games[0].id)
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title("Pick a game")
	for g in games:
		s.add_button(g.title, "play", Pal.BRAND, Color.WHITE, cb.bind(g.id))
		s.add_text(g.blurb)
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


func _edit_name() -> void:
	if open_sheet():
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title("Your name")
	var e := LineEdit.new()
	e.text = Net.my_name
	e.max_length = 14
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.add_theme_font_size_override("font_size", 32)
	e.add_theme_stylebox_override("normal", Ui.box(Pal.BG, 24))
	e.add_theme_stylebox_override("focus", Ui.box(Pal.BG, 24))
	s.add_item(e, 76, 18)
	s.add_button("Save", "check", Pal.BRAND, Color.WHITE, func() -> void: Net.set_name_to(e.text))
	s.show_up()


func _add_sheet() -> void:
	if open_sheet():
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title("Add a friend")
	s.add_text("Send them your code, or paste theirs")
	var code := Net.new_code()
	var mine := Ui.label(code.substr(0, 19) + "\n" + code.substr(20), 27, Pal.BRAND)
	s.add_item(mine, 80, 10)
	var cp := s.add_button("Copy my code", "copy", Pal.BG, Pal.INK, func() -> void: pass, false)
	cp.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(code)
		cp.text = "Copied")
	var e := LineEdit.new()
	e.placeholder_text = "their code"
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.add_theme_font_size_override("font_size", 26)
	e.add_theme_stylebox_override("normal", Ui.box(Pal.BG, 24))
	e.add_theme_stylebox_override("focus", Ui.box(Pal.BG, 24))
	s.add_item(e, 76, 8)
	var msg := Ui.label("", 22, Pal.BAD, false)
	s.add_item(msg, 30, 8)
	var go := s.add_button("Add them", "check", Pal.BRAND, Color.WHITE, func() -> void: pass, false)
	go.pressed.connect(func() -> void:
		var err := Net.add_from_code(e.text)
		if err == "":
			s.close()
		else:
			msg.text = err
			Fx.shake(go))
	s.show_up()


func _on_invite(from_id: String, from_name: String, game: String, room: String) -> void:
	var g := MpGames.make(game)
	if g == null or room == "" or open_sheet():
		return
	Sfx.play("bell")
	var s := Sheet.open(self)
	s.add_title("%s is calling" % from_name)
	s.add_text("Play %s?" % g.title)
	s.add_button("Join", "play", Pal.BRAND, Color.WHITE, func() -> void:
		table.emit({"mode": "join", "game": game, "room": room, "with": from_id}))
	s.add_button("Not now", "", Pal.BG, Pal.INK, func() -> void: pass)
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
		draw_string(Ui.REG, Vector2(78, size.y * 0.5 + 30), "online" if on else "offline", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Pal.MUTED)
