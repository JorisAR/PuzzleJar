class_name MpTable
extends Control
## One table: the lobby (who sits where) and then the game. Built from `req`:
##   {mode: "host", game, with?}  /  {mode: "join", code, with?}
## Every table has a code (the first character says which game); anyone who has it can sit down.

signal closed

var req := {}
var match_: MpMatch
var view: MpView
var _game: MpGame
var _room: NetRoom
var code := ""
var _card: CodeCard
var _back: JuicyButton
var _title: Label
var _note: Label
var _chips: Array[Chip] = []
var _main: JuicyButton
var _alt: JuicyButton
var _invite_in := 0.0
var _calling: Array[String] = []
var _won_shown := -3
var _gone := ""


func _ready() -> void:
	Net.acquire()
	var mode: String = req.mode
	if mode == "join":
		code = req.code
		_game = MpGames.game_of_code(code)
		_room = Net.open_room(code)
		match_ = MpMatch.join_game(_game, Net.my_id, Net.my_name, _room)
	else:
		_game = MpGames.make(req.game)
		code = Net.new_table_code(MpGames.code_char(req.game))
		_room = Net.open_room(code)
		match_ = MpMatch.host_game(_game, Net.my_id, Net.my_name, _room)
	match_.changed.connect(_sync)
	match_.acted.connect(_on_acted)
	match_.left.connect(_on_left)

	_back = JuicyButton.make("", "back", Pal.CARD, Pal.INK)
	_back.radius = 26
	_back.pressed.connect(back)
	add_child(_back)
	_title = Ui.label(_game.title, 44, Pal.INK)
	add_child(_title)
	_note = Ui.label("", 28, Pal.MUTED, false)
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
		c.pressed.connect(match_.tap_seat.bind(i))
		add_child(c)
		_chips.append(c)
	view = _game.make_view()
	view.visible = false
	view.act.connect(func(a: Variant) -> void:
		if match_.can_act():
			match_.act(a))
	add_child(view)
	_main = JuicyButton.make("", "", Pal.BRAND, Color.WHITE)
	_main.font_size = 32
	_main.radius = 30
	_main.pressed.connect(_main_pressed)
	add_child(_main)
	_alt = JuicyButton.make("", "", Pal.CARD, Pal.INK)
	_alt.font_size = 28
	_alt.radius = 30
	_alt.pressed.connect(_alt_pressed)
	add_child(_alt)
	resized.connect(_layout)
	_layout()
	_sync()
	if req.get("with", "") != "":
		_calling.append(req.with)
		_invite_in = 0.1


func _exit_tree() -> void:
	if match_:
		match_.leave()
	if _room:
		Net.close_room(_room)
	Net.release()


func _process(dt: float) -> void:
	match_.tick(dt)
	# keep calling the friend until they sit down (the relay may drop the first call)
	if not _calling.is_empty() and not match_.in_play():
		_invite_in -= dt
		if _invite_in <= 0.0:
			_invite_in = 4.0
			for id in _calling:
				if not _gone_to(id):
					Net.invite(id, _game.id, code)


func _gone_to(pid: String) -> bool:
	for s: Dictionary in match_.seats:
		if s.k == "human" and s.pid == pid:
			return true
	return false


func _layout() -> void:
	var ins := Ui.insets(self)
	var cw := minf(size.x - 40.0, 680.0)
	var cx := (size.x - cw) * 0.5
	var top := 28.0 + ins.x
	var bottom := size.y - 24.0 - ins.y
	Ui.place(_back, Rect2(cx, top, 84, 84))
	Ui.place(_title, Rect2(cx + 100, top + 4, cw - 200, 76))
	var cy := top + 110.0
	var n := _chips.size()
	var lobby := not match_.in_play()
	_card.visible = lobby
	if lobby:
		Ui.place(_card, Rect2(cx, cy, cw, 190))
		cy += 204.0
	var ch := 100.0 if lobby else 78.0
	var rows_h := 0.0
	if lobby:
		for i in n:
			Ui.place(_chips[i], Rect2(cx, cy + i * (ch + 14.0), cw, ch))
		rows_h = n * (ch + 14.0) - 14.0
	elif n <= 2:
		for i in n:
			Ui.place(_chips[i], Rect2(cx + i * ((cw - 12.0) / n + 12.0), cy, (cw - 12.0) / n, ch))
		rows_h = ch
	else:
		ch = 66.0
		for i in n:
			Ui.place(_chips[i], Rect2(cx + (i % 2) * ((cw - 12.0) * 0.5 + 12.0), cy + (i / 2) * (ch + 10.0), (cw - 12.0) * 0.5, ch))
		rows_h = ((n + 1) / 2) * (ch + 10.0) - 10.0
	_chips[0].queue_redraw()
	var by := bottom - 92.0
	if _alt.visible:
		Ui.place(_main, Rect2(cx, by, cw * 0.5 - 7, 92))
		Ui.place(_alt, Rect2(cx + cw * 0.5 + 7, by, cw * 0.5 - 7, 92))
	else:
		Ui.place(_main, Rect2(cx, by, cw, 92))
	var vy := cy + rows_h + 20.0
	Ui.place(_note, Rect2(cx, by - 66.0, cw, 50))
	Ui.place(view, Rect2(cx, vy, cw, maxf(100.0, by - 76.0 - vy)))


## Everything on screen follows from the match; this is the only place that decides what shows.
func _sync() -> void:
	if not is_inside_tree():
		return
	var m := match_
	var lobby := not m.in_play()
	view.visible = not lobby
	_alt.visible = false
	_main.visible = true
	_main.disabled = false
	if lobby:
		_title.text = _game.title
		if m.host:
			_main.text = "Start"
			_note.text = _lobby_note()
			if not Net.friends.is_empty() and (m.open_seat_count() > 0 or m.has_off()):
				_alt.visible = true
				_alt.text = "Invite"
				_alt.disabled = false
		else:
			_main.text = "Waiting for the host…" if m.joined() else "Joining…"
			_main.disabled = true
			_note.text = "The host starts the game" if m.joined() else "Looking for the table"
	else:
		_title.text = _game.title
		var s := m.state
		view.enabled = m.can_act()
		view.show_state(s, m.my_seat, null if _last_shown_v == m.v else _pending_last)
		_last_shown_v = m.v
		_pending_last = null
		var w := m.game.winner(s)
		if w == -2:
			var t := m.turn()
			_note.text = "Your turn" if t == m.my_seat else "%s…" % _seat_name(t)
			if m.host and m.away(t):
				_note.text = "%s seems to be away" % _seat_name(t)
				_alt.visible = true
				_alt.text = "Bot takes over"
				_alt.disabled = false
			elif not m.host and m.host_away:
				_note.text = "Lost the host…"
			_main.text = "Leave"
		else:
			if w == -1:
				_note.text = "A draw!"
			elif w == m.my_seat:
				_note.text = "You win!"
			else:
				_note.text = "%s wins" % _seat_name(w)
			if w != _won_shown:
				_won_shown = w
				_celebrate(w)
			if m.host:
				_main.text = "Rematch"
				_alt.visible = true
				_alt.text = "Leave"
			else:
				_main.text = "Waiting for rematch…"
				_main.disabled = true
				_alt.visible = true
				_alt.text = "Leave"
	for c in _chips:
		c.queue_redraw()
	_layout()


var _last_shown_v := -1
var _pending_last: Variant = null


func _lobby_note() -> String:
	var waiting: Array[String] = []
	for id in _calling:
		if not _gone_to(id):
			waiting.append(str(Net.friends.get(id, {}).get("name", "a friend")))
	if not waiting.is_empty():
		return "Calling %s…" % ", ".join(waiting)
	return "Tap a seat to add a bot or change it"


func _invite_sheet() -> void:
	if open_sheet():
		return
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title("Invite")
	var ids: Array = Net.friends.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return Net.is_online(a) and not Net.is_online(b))
	for id: String in ids.slice(0, 5):
		var b := s.add_button(Net.friends[id].name + ("" if Net.is_online(id) else "  (offline)"), "play", Pal.BRAND if Net.is_online(id) else Pal.BG, Color.WHITE if Net.is_online(id) else Pal.MUTED, func() -> void:
			if _gone_to(id) or _calling.has(id):
				return
			if match_.open_seat():
				_calling.append(id)
				_invite_in = 0.1
				_sync())
		b.disabled = not Net.is_online(id)
	s.add_text("Or just send the table code")
	s.show_up()


func _seat_name(i: int) -> String:
	if i < 0 or i >= match_.seats.size():
		return ""
	var s: Dictionary = match_.seats[i]
	return s.name if s.k == "human" else "Bot"


func _on_acted(_seat: int, _a: Variant) -> void:
	_pending_last = [_seat, _a]
	Sfx.play("plop", 1.0 + 0.1 * _seat)


func _celebrate(w: int) -> void:
	if w == match_.my_seat:
		Sfx.play("win")
		Confetti.burst(self, view.position + view.size * 0.5, Pal.CANDY, 70)
	else:
		Sfx.play("bad" if w >= 0 else "pop")


func _on_left(reason: String) -> void:
	if _gone != "":
		return
	_gone = reason
	var s := Sheet.open(self)
	s.add_title(reason)
	s.add_button("OK", "check", Pal.BRAND, Color.WHITE, func() -> void: closed.emit())
	s.show_up()


func _main_pressed() -> void:
	var m := match_
	if m.in_play():
		if m.is_over():
			m.rematch()
		else:
			back()
	elif m.host:
		m.start()


func _alt_pressed() -> void:
	var m := match_
	if not m.in_play():
		_invite_sheet()
		return
	if m.in_play() and not m.is_over() and m.host:
		m.replace_with_bot(m.turn())
	else:
		back()


func open_sheet() -> Sheet:
	for i in range(get_child_count() - 1, -1, -1):
		var s := get_child(i) as Sheet
		if s and not s.is_closing():
			return s
	return null


func back() -> void:
	closed.emit()


class Chip:
	extends BaseButton
	var seat := 0
	var game: MpGame
	var m: MpMatch

	func _init() -> void:
		focus_mode = FOCUS_NONE

	func _draw() -> void:
		if m == null or seat >= m.seats.size():
			return
		var s: Dictionary = m.seats[seat]
		var play := m.in_play()
		var mine := play and m.turn() == seat and not m.is_over()
		var col := game.seat_color(seat)
		Ui.rrect(self, Rect2(Vector2.ZERO, size), col.lerp(Color.WHITE, 0.82) if mine else Pal.CARD, 30)
		Art.marble(self, Vector2(size.y * 0.5, size.y * 0.5), size.y * 0.27, col if s.k != "open" and s.k != "off" else Pal.LINE)
		var label := ""
		var sub := ""
		match s.k:
			"human":
				label = s.name + ("  (you)" if s.pid == m.me else "")
				sub = "away" if m.away(seat) else ""
			"bot":
				label = "Bot"
				sub = ["Easy", "Normal", "Hard"][clampi(int(s.lv), 0, 2)] + (" · tap to change" if not play and m.host else "")
			"off":
				label = "Empty"
				sub = "tap to add a bot" if m.host else ""
			_:
				label = "Open seat"
				sub = "waiting · tap for a bot" if m.host and not play else ""
		if play and sub == "":
			sub = game.seat_info(m.state, seat)
		elif play and s.k == "bot":
			sub = sub + " · " + game.seat_info(m.state, seat) if game.seat_info(m.state, seat) != "" else sub
		var fs := 30 if size.y > 90 else (26 if size.y > 70 else 23)
		var x := size.y * 0.5 + size.y * 0.42
		var y := size.y * 0.5 + (0.0 if sub == "" else -10.0)
		draw_string(Ui.BOLD, Vector2(x, y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 12, fs, Pal.INK)
		if sub != "":
			draw_string(Ui.REG, Vector2(x, y + 34.0), sub, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 12, 20, Pal.MUTED)


class CodeCard:
	extends Control
	signal share
	var code := ""
	var _share: JuicyButton
	var _copy: JuicyButton

	func _ready() -> void:
		_share = JuicyButton.make("Share", "next", Pal.BRAND, Color.WHITE)
		_share.font_size = 24
		_share.radius = 22
		_share.depth = 4.0
		_share.pressed.connect(func() -> void: share.emit())
		add_child(_share)
		_copy = JuicyButton.make("Copy", "copy", Pal.BG, Pal.INK)
		_copy.font_size = 24
		_copy.radius = 22
		_copy.depth = 4.0
		_copy.pressed.connect(func() -> void:
			Net.copy_text(NetCrypt.pretty_code(code))
			_copy.text = "Copied")
		add_child(_copy)
		resized.connect(_fit)
		_fit()

	func _fit() -> void:
		var w := (size.x - 36.0 - 12.0) * 0.5
		_share.position = Vector2(18, size.y - 74)
		_share.size = Vector2(w, 60)
		_copy.position = Vector2(30 + w, size.y - 74)
		_copy.size = Vector2(w, 60)

	func _draw() -> void:
		Ui.rrect(self, Rect2(Vector2.ZERO, size), Pal.CARD, 30)
		draw_string(Ui.REG, Vector2(26, 34), "Table code: friends can type it to join", HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, 20, Pal.MUTED)
		Ui.text_centered(self, Ui.BOLD, NetCrypt.pretty_code(code), Vector2(size.x * 0.5, 92), 56, Pal.BRAND)
