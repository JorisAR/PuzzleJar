class_name MpTable
extends Control
## One table: the lobby (who sits where) and then the game. Built from `req`:
##   {mode: "host", game, with?}  /  {mode: "join", code, with?}  /  {mode: "resume", game}
## Every table has a code (the first character says which game); anyone who has it can sit down.
##
## Laid out like a puzzle screen: back, title, "?" and a settings button on top, a line that says what to do,
## and the result in a sheet. Nothing here makes a player wait: every animation can be tapped through.

signal closed

var req := {}
var match_: MpMatch
var view: MpView
var code := ""
var _game: MpGame
var _room: NetRoom
var _back: JuicyButton
var _menu: JuicyButton
var _help: JuicyButton
var _title: Label
var _timer: Label
var _pill: TurnPill
var _note: Label
var _card: CodeCard
var _chips: Array[Chip] = []
var _main: JuicyButton
var _opt: JuicyButton
var _alt: JuicyButton
var _cover: PassCover
var _end: Sheet
var _invite_in := 0.0
var _calling: Array[String] = []
var _done_gid := -1          # the game whose result has been shown
var _shown_v := -1
var _last: Variant = null
var _was_mine := false
var _gone := ""
var _secs := -1


func _ready() -> void:
	Net.acquire()
	_make_match()
	match_.my_color = Save.mp_color
	match_.changed.connect(_sync)
	match_.acted.connect(_on_acted)
	match_.left.connect(_on_left)

	_back = _round("", "back")
	_back.pressed.connect(back)
	_menu = _round("", "gear")
	_menu.pressed.connect(_menu_sheet)
	_help = _round("?", "")
	_help.font_size = 30
	_help.depth = 4.0
	_help.visible = Help.has(_game.id)
	_help.pressed.connect(func() -> void:
		if not open_sheet():
			HelpSheet.open(self, _game.id, _game.title, _game.accent))
	_title = Ui.label(_game.title, 34, Pal.INK)
	add_child(_title)
	_timer = Ui.label("", 24, Pal.MUTED)
	add_child(_timer)
	_pill = TurnPill.new()
	add_child(_pill)
	_note = Ui.label("", 24, Pal.MUTED, false)
	_note.clip_text = true
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_note)
	_card = CodeCard.new()
	_card.code = code
	_card.share.connect(func() -> void: ShareSheet.open(self, "Join my table", "join", code, "Play %s with me on PuzzleJar:" % _game.title))
	add_child(_card)
	for i in _game.max_players:
		var c := Chip.new()
		c.seat = i
		c.game = _game
		c.m = match_
		c.pressed.connect(_tap_seat.bind(i))
		add_child(c)
		_chips.append(c)
	view = _game.make_view()
	view.visible = false
	view.act.connect(func(a: Variant) -> void:
		if match_.can_act():
			match_.act(a))
	view.hint.connect(func() -> void:
		if view.enabled:
			_note.text = view.prompt())
	add_child(view)
	_opt = _wide(Pal.CARD, Pal.INK)
	_opt.icon = "sliders"
	_opt.pressed.connect(_options_sheet)
	_alt = _wide(Pal.CARD, Pal.INK)
	_alt.pressed.connect(_alt_pressed)
	_main = _wide(_game.accent, Ui.on(_game.accent))
	_main.font_size = 32
	_main.pressed.connect(_main_pressed)
	_cover = PassCover.new()
	_cover.visible = false
	_cover.pressed.connect(func() -> void:
		Sfx.play("pop")
		match_.take(_cover.seat))
	add_child(_cover)
	resized.connect(_layout)
	_sync()
	_intro()
	if req.get("with", "") != "" and req.mode == "host":
		match_.open_seat()
		_calling.append(req.with)
		_invite_in = 0.1


func _make_match() -> void:
	match str(req.mode):
		"join":
			code = req.code
			_game = MpGames.game_of_code(code)
			_room = Net.open_room(code)
			match_ = MpMatch.join_game(_game, Net.my_id, Net.my_name, _room)
			return
		"resume":
			_game = MpGames.make(req.game)
			match_ = MpMatch.resume(_game, Net.my_id, Net.my_name, Save.mp_tables.get(_game.id, {}))
			if match_:
				return
			Save.mp_tables.erase(_game.id) # from another version: start over
	_game = MpGames.make(req.game)
	code = Net.new_table_code(MpGames.code_char(req.game))
	_room = Net.open_room(code)
	match_ = MpMatch.host_game(_game, Net.my_id, Net.my_name, _room)
	_recall_setup()


func _round(text: String, icon: String) -> JuicyButton:
	var b := JuicyButton.make(text, icon, Pal.CARD, Pal.INK)
	b.radius = 26
	add_child(b)
	return b


func _wide(fill: Color, fg: Color) -> JuicyButton:
	var b := JuicyButton.make("", "", fill, fg)
	b.font_size = 28
	b.radius = 30
	add_child(b)
	return b


func _intro() -> void:
	Fx.pop_in(_back, 0.05)
	Fx.pop_in(_menu, 0.08)
	Fx.pop_in(_help, 0.1)
	Fx.slide_in(_title, Vector2(0, -24), 0.05)
	if not match_.in_play():
		Fx.pop_in(_card, 0.08, 0.85)
		for i in _chips.size():
			Fx.pop_in(_chips[i], 0.1 + i * 0.04, 0.85)
		Fx.slide_in(_main, Vector2(0, 60), 0.12)


func _exit_tree() -> void:
	_store()
	if match_:
		match_.leave()
	if _room:
		Net.close_room(_room)
	Net.release()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_store()


## A table without anyone online waits here until you come back to it.
func _store() -> void:
	if match_ and match_.can_store():
		Save.mp_tables[_game.id] = match_.store()
		Save.flush()


func _process(dt: float) -> void:
	match_.tick(dt)
	if match_.in_play() and int(match_.secs) != _secs:
		_secs = int(match_.secs)
		_timer.text = Puzzle.clock(_secs)
	# keep calling the friend until they sit down (the relay may drop the first call)
	if not _calling.is_empty() and not match_.in_play():
		_invite_in -= dt
		if _invite_in <= 0.0:
			_invite_in = 4.0
			for id in _calling:
				if not _seated(id):
					Net.invite(id, _game.id, code)


## Tapping the board while the bots are busy gets them to hurry up.
func _input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb and mb.pressed and match_.in_play() and not view.enabled and view.get_global_rect().has_point(mb.position):
		match_.hurry()


func _seated(pid: String) -> bool:
	return match_.seats.any(func(s: Dictionary) -> bool: return s.k == "human" and s.pid == pid)


# --- layout ----------------------------------------------------------------------------

func _layout() -> void:
	var ins := Ui.insets(self)
	var cw := minf(size.x - 40.0, 680.0)
	var cx := (size.x - cw) * 0.5
	var top := 20.0 + ins.x
	var bottom := size.y - 24.0 - ins.y
	var lobby := not match_.in_play()
	Ui.place(_back, Rect2(cx, top, 84, 84))
	Ui.place(_menu, Rect2(cx + cw - 84, top, 84, 84))
	var side := (cw - 300.0) * 0.5 - 84.0
	Ui.place(_title, Rect2(cx + 90, top + (14.0 if lobby else -6.0), cw - 180, 44))
	Ui.place(_pill, Rect2(cx + cw * 0.5 - 150, top + 40, 300, 46))
	Ui.place(_timer, Rect2(cx + 84, top + 38, side, 50))
	Ui.place(_help, Rect2(cx + cw - 84 - side * 0.5 - 28, top + (14.0 if lobby else 36.0), 56, 56))
	if lobby:
		_layout_lobby(cx, cw, top + 106.0, bottom)
		return
	var y := top + 98.0
	Ui.place(_note, Rect2(cx, y, cw, 36))
	y += 42.0
	var n := match_.seats.size()
	var cols := n if n <= 3 else 2
	var ch := 62.0
	var w := (cw - 10.0 * (cols - 1)) / cols
	for i in mini(n, _chips.size()):
		Ui.place(_chips[i], Rect2(cx + (i % cols) * (w + 10.0), y + (i / cols) * (ch + 8.0), w, ch))
	y += ceili(n / float(cols)) * (ch + 8.0) + 8.0
	if _main.visible or _alt.visible:
		bottom -= 84.0
		_buttons(cx, cw, bottom, [_main, _alt], 84.0)
		bottom -= 14.0
	var area := Rect2(cx, y, cw, maxf(100.0, bottom - y))
	if view.position != area.position or view.size != area.size:
		Ui.place(view, area)
	Ui.place(_cover, Rect2(cx, _note.position.y, cw, size.y - 24.0 - ins.y - _note.position.y))


func _layout_lobby(cx: float, cw: float, y: float, bottom: float) -> void:
	if _card.visible:
		Ui.place(_card, Rect2(cx, y, cw, 190))
		y += 206.0
	for c in _chips:
		Ui.place(c, Rect2(cx, y, cw, 96))
		y += 108.0
	bottom -= 92.0
	Ui.place(_main, Rect2(cx, bottom, cw, 92))
	bottom -= 92.0
	_buttons(cx, cw, bottom, [_opt, _alt], 78.0)
	Ui.place(_note, Rect2(cx, bottom - 48.0, cw, 40))


## Shares a row between whichever of these are showing.
func _buttons(cx: float, cw: float, y: float, list: Array, h: float) -> void:
	var on := list.filter(func(b: JuicyButton) -> bool: return b.visible)
	var w := (cw - 14.0 * (on.size() - 1)) / maxi(1, on.size())
	for i in on.size():
		Ui.place(on[i], Rect2(cx + i * (w + 14.0), y, w, h))


# --- what shows ------------------------------------------------------------------------

## Everything on screen follows from the match; this is the only place that decides what shows.
func _sync() -> void:
	if not is_inside_tree():
		return
	var m := match_
	var lobby := not m.in_play()
	var p := m.pass_to()
	if p >= 0 and not _game.hidden:
		m.here = p # nothing to hide: the next player just plays
		p = -1
	view.visible = not lobby
	_pill.visible = not lobby
	_timer.visible = not lobby
	_opt.visible = lobby and m.host
	_alt.visible = false
	_main.visible = lobby
	_main.disabled = false
	_card.visible = lobby and code != "" and (not m.host or m.count_kind("open") > 0 or m.remote_humans())
	for i in _chips.size():
		_chips[i].visible = i < m.seats.size() or (lobby and m.seats.is_empty())
	if not (m.is_over() and m.gid == _done_gid) and _end and is_instance_valid(_end):
		_end.close() # a new round began
		_end = null
	if lobby:
		_sync_lobby()
	else:
		_sync_game()
	_cover.visible = p >= 0
	if p >= 0:
		_cover.seat = p
		_cover.who = m.name_of(p)
		_cover.color = m.color_of(p)
		_cover.queue_redraw()
	for c in _chips:
		c.queue_redraw()
	_layout()


func _sync_lobby() -> void:
	var m := match_
	_shown_v = -1
	if not m.host:
		_main.text = "Waiting for the host…" if m.joined() else "Joining…"
		_main.disabled = true
		var o := MpGames.options_text(_game, m.opts)
		_note.text = (o if o != "" else "Tap your seat to pick a colour") if m.joined() else "Looking for the table"
		return
	_main.text = "Start"
	var n := Rules.changed(MpGames.options(_game), m.opts)
	_opt.text = "Options" if n == 0 else "Options (%d)" % n
	_alt.visible = not Net.friends.is_empty() and (m.count_kind("open") > 0 or m.count_kind("off") > 0)
	_alt.text = "Invite"
	_alt.icon = "people"
	_alt.disabled = false
	var waiting: Array[String] = []
	for id in _calling:
		if not _seated(id):
			waiting.append(str(Net.friends.get(id, {}).get("name", "a friend")))
	if not waiting.is_empty():
		_note.text = "Calling %s…" % ", ".join(waiting)
	elif m.count_kind("open") > 0:
		_note.text = "Tap a seat to change it. Bots fill what's left open."
	else:
		_note.text = "Tap a seat to change who plays"


func _sync_game() -> void:
	var m := match_
	view.enabled = m.can_act()
	view.colors.clear()
	view.names.clear()
	for i in m.seats.size():
		view.colors.append(m.color_of(i))
		view.names.append(m.name_of(i))
	view.show_state(m.shown(), m.here, null if _shown_v == m.v else _last)
	_shown_v = m.v
	_last = null
	if m.is_over():
		_sync_over()
		return
	var mine := view.enabled
	var acting := m.actors()
	var who := m.here if mine else (m.turn() if acting.has(m.turn()) or acting.is_empty() else int(acting[0]))
	var solo := m.locals().size() < 2
	_pill.color = m.color_of(who)
	_pill.text = ("Your turn" if solo else "%s's turn" % m.name_of(who)) if mine else m.name_of(who) + "…"
	_pill.queue_redraw()
	_note.text = view.prompt()
	if mine and not _was_mine and solo:
		Sfx.play("tap", 1.5, -4.0)
		Save.buzz(10)
	_was_mine = mine
	var quiet := m.away_actor()
	if quiet >= 0:
		_note.text = "%s seems to be away" % m.name_of(quiet)
		_alt.visible = true
		_alt.icon = ""
		_alt.text = "Let a bot take over"
		_alt.disabled = false
	elif not m.host and m.host_away:
		_note.text = "Lost the host, trying to reach them…"


func _sync_over() -> void:
	var m := match_
	var w := _game.winner(m.state)
	_was_mine = false
	_pill.color = m.color_of(w) if w >= 0 else Pal.LINE
	_pill.text = _headline(w)
	_pill.queue_redraw()
	_note.text = "" if m.host else "The host can start a rematch"
	_main.visible = m.host
	_main.text = "Rematch"
	_alt.visible = true
	_alt.disabled = false
	_alt.icon = "trophy"
	_alt.text = "Result"
	if _done_gid != m.gid:
		_done_gid = m.gid
		_finish(w)


func _headline(w: int) -> String:
	if w < 0:
		return "It's a draw"
	if w == match_.my_seat and match_.locals().size() < 2:
		return "You win!"
	return "%s wins!" % match_.name_of(w)


# --- the end ---------------------------------------------------------------------------

func _finish(w: int) -> void:
	var m := match_
	var gid := m.gid
	if m.host and not m.remote_humans():
		Save.mp_tables.erase(_game.id)
	var row := MpHistory.add(m)
	var before: Array = Save.marbles.duplicate()
	var marble := not row.is_empty() and MpHistory.earns(row)
	if marble:
		Save.marbles.append(MpGames.MARBLE + MpGames.index_of(_game.id))
	Save.flush()
	if m.locals().has(w):
		Sfx.play("win")
		Save.buzz(30)
		Confetti.burst(self, view.position + view.size * 0.5, [m.color_of(w), m.color_of(w).lightened(0.35)] + Pal.CANDY.slice(0, 4), 70, 1150.0)
	else:
		Sfx.play("bad" if w >= 0 else "pop")
	await get_tree().create_timer(Fx.d(0.65)).timeout # a look at the winning move
	if is_inside_tree() and m.is_over() and m.gid == gid and _gone == "":
		_end_sheet(marble, before)


func _reopen() -> void:
	if _room == null: # a kept table had no need for one
		code = Net.new_table_code(MpGames.code_char(_game.id))
		_card.code = code
		_room = Net.open_room(code)
		match_.attach(_room)
	match_.reopen()


## `marble`: this win just earned one; `jar_before` is what it joins in the jar.
func _end_sheet(marble := false, jar_before: Array = []) -> void:
	if _end and is_instance_valid(_end):
		return
	var m := match_
	var row := {}
	for r: Dictionary in MpHistory.rows():
		if r.id == m.gid:
			row = r
	if row.is_empty():
		return
	var s := Sheet.open(self, 620.0)
	_end = s
	s.dismissable = true
	var w := int(row.w)
	s.add_title(_headline(w), m.color_of(w).darkened(0.2) if w >= 0 else Pal.INK)
	var rec := MpHistory.record(_game.id)
	s.add_text("%s  ·  won %d of %d" % [Puzzle.clock(row.secs), rec[1], rec[0]])
	var st := Standings.new().setup(row)
	s.add_item(st, st.full(), 14)
	var jar: JarView
	if marble:
		jar = JarView.new()
		jar.interactive = false
		s.add_item(jar, 210, 18)
		jar.lid_open = 1.0
		jar.set_marbles(jar_before.slice(maxi(0, jar_before.size() - Save.JAR_CAP + 1)), false)
	if m.host:
		s.add_button("Rematch", "restart", _game.accent, Ui.on(_game.accent), m.rematch)
		s.add_pair("Change table", "sliders", func() -> void:
			s.close()
			_reopen(),
			"See board", "", s.close)
	else:
		s.add_text("The host can start a rematch")
		s.add_button("See the board", "", Pal.BG, Pal.INK, func() -> void: pass)
	s.add_button("Leave", "leave", Pal.BG, Pal.INK, func() -> void: closed.emit())
	s.show_up()
	if jar:
		await get_tree().create_timer(Fx.d(0.45)).timeout
		if is_instance_valid(jar):
			jar.drop_one(MpGames.MARBLE + MpGames.index_of(_game.id))


# --- buttons and sheets ------------------------------------------------------------------

func _tap_seat(i: int) -> void:
	if open_sheet() or match_.in_play() or i >= match_.seats.size():
		return
	if match_.host or i == match_.my_seat:
		SeatSheet.open(self, match_, i)


func _options_sheet() -> void:
	if open_sheet():
		return
	var key := MpGames.opts_key(_game.id)
	OptionsSheet.open_list(self, key, _game.accent, MpGames.options(_game)).dismissed.connect(func() -> void:
		match_.set_opts(Save.opts_of(key)))


func _main_pressed() -> void:
	if match_.in_play():
		match_.rematch()
	else:
		_keep_setup()
		match_.start()


func _alt_pressed() -> void:
	var m := match_
	if not m.in_play():
		_invite_sheet()
	elif m.is_over():
		_end_sheet()
	else:
		m.replace_with_bot(m.away_actor())


## Remember who sat where, so the next table starts the same way.
func _keep_setup() -> void:
	var out: Array = []
	for s: Dictionary in match_.seats:
		out.append({"k": "open" if s.k == "human" else s.k, "lv": s.lv, "name": s.name if s.k == "local" else "", "c": s.c})
	Save.mp_setup[_game.id] = out
	Save.flush()


func _recall_setup() -> void:
	var m := match_
	m.opts = Save.opts_of(MpGames.opts_key(_game.id))
	var old: Array = Save.mp_setup.get(_game.id, [])
	if old.size() == m.seats.size():
		for i in range(1, old.size()):
			m.set_seat(i, old[i].k, int(old[i].lv))
			m.rename_seat(i, old[i].name)
		for i in old.size():
			m.set_color(i, int(old[i].c))
	if Save.mp_color >= 0:
		m.set_color(0, Save.mp_color)


func _menu_sheet() -> void:
	if open_sheet():
		return
	var m := match_
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title(_game.title)
	s.add_toggle("Sound", Save.sound, func(v: bool) -> void: Save.set_setting("sound", v))
	s.add_toggle("Vibration", Save.haptics, func(v: bool) -> void: Save.set_setting("haptics", v))
	s.add_toggle("Less motion", Save.calm, func(v: bool) -> void: Save.set_setting("calm", v))
	s.add_button("Back to the game" if m.in_play() else "Done", "play" if m.in_play() else "check", _game.accent, Ui.on(_game.accent), func() -> void: pass)
	var why := _leave_text()
	if why != "":
		s.add_text(why)
	s.add_button("Leave", "leave", Pal.BAD, Color.WHITE, func() -> void: closed.emit())
	s.show_up()


## What leaving now would do, or "" when it costs nothing.
func _leave_text() -> String:
	var m := match_
	if not m.in_play() or m.is_over():
		return ""
	if not m.host:
		return "If you leave, a bot plays on for you."
	return "You're hosting: leaving ends the game for everyone." if m.remote_humans() else "This game is kept, so you can carry on later."


func _invite_sheet() -> void:
	if open_sheet():
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title("Invite")
	var ids: Array = Net.friends.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return Net.is_online(a) and not Net.is_online(b))
	for id: String in ids.slice(0, 5):
		var on := Net.is_online(id)
		var b := s.add_button(Net.friends[id].name + ("" if on else "  (offline)"), "play", Pal.BRAND if on else Pal.BG, Color.WHITE if on else Pal.MUTED, func() -> void:
			if _seated(id) or _calling.has(id):
				return
			if match_.open_seat():
				_calling.append(id)
				_invite_in = 0.1
				_sync())
		b.disabled = not on
	s.add_text("Or just send the table code")
	s.show_up()


func _on_acted(seat: int, a: Variant) -> void:
	_last = [seat, a]
	if not view.own_sounds:
		Sfx.play("plop", 1.0 + 0.1 * seat)


func _on_left(reason: String) -> void:
	if _gone != "":
		return
	_gone = reason
	var s := Sheet.open(self)
	s.add_title("Table closed")
	s.add_text(reason)
	s.add_button("OK", "check", Pal.BRAND, Color.WHITE, func() -> void: closed.emit())
	s.show_up()


func open_sheet() -> Sheet:
	for i in range(get_child_count() - 1, -1, -1):
		var s := get_child(i) as Sheet
		if s and not s.is_closing():
			return s
	return null


## Leaves at once when that costs nothing, and asks first when others are still playing.
func back() -> void:
	if open_sheet():
		return
	var m := match_
	if not m.in_play() or m.is_over() or (m.host and not m.remote_humans()):
		closed.emit()
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title("Leave the game?")
	s.add_text(_leave_text())
	s.add_button("Keep playing", "play", _game.accent, Ui.on(_game.accent), func() -> void: pass)
	s.add_button("Leave", "leave", Pal.BAD, Color.WHITE, func() -> void: closed.emit())
	s.show_up()


# --- pieces ------------------------------------------------------------------------------

## Whose turn it is, in their colour.
class TurnPill:
	extends Control
	var text := ""
	var color := Pal.LINE

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var fs := 24
		var tw := minf(Ui.BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, size.x - 40.0)
		var w := maxf(150.0, tw + 44.0)
		Ui.rrect(self, Rect2((size.x - w) * 0.5, 0, w, size.y), color, size.y * 0.5)
		Ui.text_centered(self, Ui.BOLD, text, size * 0.5, fs, Ui.on(color))


## Keeps a hand hidden while the device goes round. One tap and it's gone.
class PassCover:
	extends BaseButton
	var seat := -1
	var who := ""
	var color := Pal.BRAND

	func _init() -> void:
		focus_mode = FOCUS_NONE
		action_mode = ACTION_MODE_BUTTON_PRESS

	func _draw() -> void:
		Ui.rrect(self, Rect2(Vector2.ZERO, size), color.lerp(Color.WHITE, 0.85), 40)
		var c := size * 0.5
		Art.marble(self, c - Vector2(0, 130), 64, color)
		Ui.text_centered(self, Ui.BOLD, "Pass to %s" % who, c, 46, Pal.INK)
		Ui.text_centered(self, Ui.REG, "Tap when you have it", c + Vector2(0, 54), 27, Pal.MUTED)


class Chip:
	extends BaseButton
	var seat := 0
	var game: MpGame
	var m: MpMatch

	func _init() -> void:
		focus_mode = FOCUS_NONE
		pressed.connect(func() -> void:
			if not m.in_play():
				Sfx.play("tap"))

	func _draw() -> void:
		if m == null or seat >= m.seats.size():
			return
		var s: Dictionary = m.seats[seat]
		if m.in_play():
			_draw_play(s)
		else:
			_draw_lobby(s)

	func _draw_play(s: Dictionary) -> void:
		var col := m.color_of(seat)
		var up := m.actors().has(seat)
		Ui.rrect(self, Rect2(Vector2.ZERO, size), col if up else Pal.CARD, 22)
		Ui.rrect(self, Rect2(Vector2.ZERO, size).grow(-4.0), col.lerp(Color.WHITE, 0.86) if up else Pal.CARD, 19)
		Art.marble(self, Vector2(30, size.y * 0.5), 15, col)
		var info := "away" if m.away(seat) else game.seat_info(m.shown(), seat)
		var x := 54.0
		var y := size.y * 0.5
		draw_string(Ui.BOLD, Vector2(x, y + (8 if info == "" else -2)), m.name_of(seat), HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 8, 23, Pal.INK)
		draw_string(Ui.REG, Vector2(x, y + 21), info, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 8, 18, Pal.MUTED)

	func _draw_lobby(s: Dictionary) -> void:
		var free: bool = s.k in ["open", "off"]
		var label: String = s.name
		var sub := ""
		match s.k:
			"human":
				sub = "You" if s.pid == m.me else ("away" if m.away(seat) else "Online")
			"bot":
				sub = "Bot  ·  %s" % ["Easy", "Normal", "Hard"][clampi(int(s.lv), 0, 2)]
			"local":
				sub = "On this device" if m.host else "On the host's device"
			"off":
				label = "Nobody"
				sub = "Tap to add a player" if m.host else ""
			_:
				label = "Open seat"
				sub = "Waiting for someone online" if m.host else "Waiting"
		Ui.rrect(self, Rect2(0, 4, size.x, size.y - 4), Pal.LINE if not free else Color(Pal.LINE, 0.6), 30)
		Ui.rrect(self, Rect2(0, 0, size.x, size.y - 4), Pal.CARD if not free else Color("faf9fe"), 30)
		var mid := size.y * 0.5 - 2.0
		if free:
			draw_arc(Vector2(50, mid), 22, 0, TAU, 32, Color(m.color_of(seat), 0.45), 5.0, true)
		else:
			Art.marble(self, Vector2(50, mid), 25, m.color_of(seat))
		draw_string(Ui.BOLD, Vector2(96, mid - 2), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 170, 29, Pal.INK if not free else Pal.MUTED)
		draw_string(Ui.REG, Vector2(96, mid + 27), sub, HORIZONTAL_ALIGNMENT_LEFT, size.x - 170, 21, Pal.MUTED)
		if m.host or seat == m.my_seat:
			Icons.draw(self, "next", Vector2(size.x - 38, mid), 24, Color(Pal.MUTED, 0.6))


class CodeCard:
	extends Control
	signal share
	var code := ""
	var _share: JuicyButton
	var _copy: JuicyButton

	func _ready() -> void:
		_share = _button("Share", "next", Pal.BRAND, Color.WHITE)
		_share.pressed.connect(func() -> void: share.emit())
		_copy = _button("Copy", "copy", Pal.BG, Pal.INK)
		_copy.pressed.connect(func() -> void:
			Net.copy_text(NetCrypt.pretty_code(code))
			_copy.text = "Copied")
		resized.connect(_fit)
		_fit()

	func _button(text: String, icon: String, fill: Color, fg: Color) -> JuicyButton:
		var b := JuicyButton.make(text, icon, fill, fg)
		b.font_size = 24
		b.radius = 22
		b.depth = 4.0
		add_child(b)
		return b

	func _fit() -> void:
		var w := (size.x - 36.0 - 12.0) * 0.5
		_share.position = Vector2(18, size.y - 74)
		_share.size = Vector2(w, 60)
		_copy.position = Vector2(30 + w, size.y - 74)
		_copy.size = Vector2(w, 60)

	func _draw() -> void:
		Ui.rrect(self, Rect2(Vector2.ZERO, size), Pal.CARD, 30)
		draw_string(Ui.REG, Vector2(26, 34), "Table code: friends can type it to join", HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, 20, Pal.MUTED)
		Ui.text_centered(self, Ui.BOLD, NetCrypt.pretty_code(code), Vector2(size.x * 0.5, 80), 52, Pal.BRAND)
