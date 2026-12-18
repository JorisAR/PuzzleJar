class_name HomeScreen
extends Control

signal picked(id: String, seed_value: int, diff: int, opts: int, from: Vector2)
signal friends(from: Vector2)

var jar: JarView
var _logo: Label
var _count: Label
var _gear: JuicyButton
var _shelf: JuicyButton
var _friends: JuicyButton
var _cards: Array[GameCard] = []
var _groups: Array = []        # [Label, Array[GameCard]]
var _scroll: ScrollContainer
var _page: Control


func _ready() -> void:
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.scroll_deadzone = 14
	add_child(_scroll)
	_scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_page = Control.new()
	_page.mouse_filter = MOUSE_FILTER_PASS
	_page.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(_page)
	_logo = Ui.label("PuzzleJar", 60, Pal.INK)
	_logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_page.add_child(_logo)
	_count = Ui.label("", 24, Pal.MUTED, false)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_page.add_child(_count)
	_gear = JuicyButton.make("", "gear", Pal.CARD, Pal.INK)
	_gear.radius = 26
	_gear.pressed.connect(_settings)
	_page.add_child(_gear)
	jar = JarView.new()
	jar.mouse_filter = MOUSE_FILTER_PASS
	_page.add_child(jar)
	_shelf = JuicyButton.make("Shelf", "", Pal.CARD, Pal.INK)
	_shelf.font_size = 22
	_shelf.radius = 22
	_shelf.depth = 4.0
	_shelf.pressed.connect(func() -> void:
		if open_sheet():
			return
		Sfx.play("pop")
		Shelf.open(self))
	_page.add_child(_shelf)
	_friends = JuicyButton.make("Friends", "", Pal.BRAND, Color.WHITE)
	_friends.font_size = 24
	_friends.radius = 26
	_friends.depth = 5.0
	_friends.pressed.connect(func() -> void:
		if open_sheet():
			return
		Sfx.play("pop")
		friends.emit(_friends.global_position + _friends.size * 0.5))
	_page.add_child(_friends)
	var today: Dictionary = Games.LIST[Games.todays_pick()]
	var top := _add_card(today)
	top.wide = true
	top.pick = true
	for g: Array in Games.HOME:
		var head := Ui.label(g[0], 30, Pal.INK)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_page.add_child(head)
		var mine: Array[GameCard] = []
		for id: String in g[1]:
			if id != today.id:
				mine.append(_add_card(Games.by_id(id)))
		if mine.size() % 2 == 1:
			mine[-1].wide = true
		_groups.append([head, mine])
	resized.connect(_layout)
	_layout()
	Fx.slide_in(_logo, Vector2(-40, 0), 0.05)
	Fx.pop_in(_gear, 0.15)
	Fx.pop_in(_shelf, 0.2)
	Fx.pop_in(_friends, 0.18)
	Fx.slide_in(jar, Vector2(0, 30), 0.05)
	for i in _cards.size():
		Fx.pop_in(_cards[i], 0.12 + i * 0.05, 0.8)
	jar.set_marbles(Save.marbles)
	_refresh_count()
	_maybe_shelve()


func _add_card(info: Dictionary) -> GameCard:
	var card := GameCard.new()
	card.info = info
	card.pressed.connect(_pick.bind(card))
	_page.add_child(card)
	_cards.append(card)
	return card


func _refresh_count() -> void:
	var n := Save.marbles.size()
	var s := "Solve a puzzle to earn your first marble" if n == 0 and Save.jars_filled == 0 else "%d / %d marbles" % [mini(n, Save.JAR_CAP), Save.JAR_CAP]
	if Save.jars_filled > 0:
		s += "   ·   %d %s filled" % [Save.jars_filled, "jar" if Save.jars_filled == 1 else "jars"]
	_count.text = s


## A full jar gets its moment, then slides off to the shelf.
func _maybe_shelve() -> void:
	if Save.marbles.size() < Save.JAR_CAP:
		return
	await get_tree().create_timer(Fx.d(2.6)).timeout
	if not is_inside_tree():
		return
	Save.shelve_if_full()
	Sfx.play("win")
	Confetti.burst(self, jar.position + jar.size * 0.5, Pal.CANDY, 60)
	var home := jar.position
	var t := create_tween()
	t.tween_property(jar, "position:x", home.x + size.x, Fx.d(0.5)).set_delay(0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		jar.set_marbles(Save.marbles)
		_refresh_count()
		jar.position = home - Vector2(size.x, 0))
	t.tween_property(jar, "position:x", home.x, Fx.d(0.55)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _layout() -> void:
	var ins := Ui.insets(self)
	var gap := 20.0
	var top := 28.0 + ins.x
	if size.x > size.y * 1.05:
		# two panes: jar left, games right
		var w := minf(size.x - 80.0, 1500.0)
		var x0 := (size.x - w) * 0.5
		var lw := w * 0.42
		Ui.place(_logo, Rect2(x0, top, 400, 76))
		Ui.place(_gear, Rect2(x0 + w - 84, top, 84, 84))
		Ui.place(jar, Rect2(x0, top + 130, lw - 40, minf(size.y - 34.0 - ins.y - top - 210, 820)))
		Ui.place(_count, Rect2(x0, jar.position.y + jar.size.y + 20, lw - 40 - 140, 34))
		Ui.place(_shelf, Rect2(x0 + lw - 40 - 130, jar.position.y + jar.size.y + 12, 130, 50))
		Ui.place(_friends, Rect2(x0 + w - 84 - 156, top + 14, 140, 56))
		_layout_cards(Rect2(x0 + lw, top + 120, w - lw, 0), gap, 190.0, ins.y)
		return
	var cw := minf(size.x - 40.0, 680.0)
	var cx := (size.x - cw) * 0.5
	Ui.place(_logo, Rect2(cx + 4, top, 400, 76))
	Ui.place(_gear, Rect2(cx + cw - 84, top, 84, 84))
	Ui.place(_friends, Rect2(cx + cw - 84 - 156, top + 14, 140, 56))
	var y := top + 96.0
	var jar_h := clampf(size.y * 0.26, 250.0, 420.0)
	Ui.place(jar, Rect2(cx, y, cw, jar_h))
	Ui.place(_count, Rect2(cx + 10, y + jar_h + 10, cw - 160, 34))
	Ui.place(_shelf, Rect2(cx + cw - 130, y + jar_h + 2, 130, 50))
	_layout_cards(Rect2(cx, y + jar_h + 60.0, cw, 0), gap, 200.0, ins.y)


func _layout_cards(r: Rect2, gap: float, h: float, inset: float) -> void:
	var w := (r.size.x - gap) * 0.5
	var y := r.position.y
	Ui.place(_cards[0], Rect2(r.position.x, y, r.size.x, 200.0))
	y += 200.0 + gap + 10.0
	for g: Array in _groups:
		Ui.place(g[0], Rect2(r.position.x + 6, y, r.size.x, 44))
		y += 54.0
		var col := 0
		for c: GameCard in g[1]:
			if c.wide:
				Ui.place(c, Rect2(r.position.x, y, r.size.x, h * 0.78))
				y += h * 0.78 + gap
				continue
			Ui.place(c, Rect2(r.position.x + col * (w + gap), y, w, h))
			col = 1 - col
			if col == 0:
				y += h + gap
		y += 10.0
	_page.custom_minimum_size.y = y + 14.0 + inset


func _pick(card: GameCard) -> void:
	if open_sheet():
		return
	Sfx.play("pop")
	Save.buzz()
	var id: String = card.info.id
	StartSheet.open(self, card.info, func(sd: int, d: int, o: int, from: Vector2) -> void: picked.emit(id, sd, d, o, from))


func open_sheet() -> Sheet:
	for i in range(get_child_count() - 1, -1, -1):
		var s := get_child(i) as Sheet
		if s and not s.is_closing():
			return s
	return null


func _settings() -> void:
	var s := Sheet.open(self)
	s.dismissable = true
	s.add_title("Settings")
	s.add_toggle("Sound", Save.sound, func(v: bool) -> void: Save.set_setting("sound", v))
	s.add_toggle("Vibration", Save.haptics, func(v: bool) -> void: Save.set_setting("haptics", v))
	s.add_toggle("Sticks follow thumb", Save.stick_follow, func(v: bool) -> void: Save.set_setting("stick_follow", v))
	s.add_toggle("Less motion", Save.calm, func(v: bool) -> void: Save.set_setting("calm", v))
	s.add_button("Done", "check", Pal.BRAND, Color.WHITE, func() -> void: pass)
	s.show_up()
