class_name SeatSheet
## Who sits in a seat, and in what colour. The host can change every seat; a guest only their own colour.
## Changes happen straight away, so there is nothing to confirm.

const KINDS: Array[String] = ["open", "bot", "local", "off"]


static func open(parent: Control, m: MpMatch, seat: int) -> Sheet:
	var s := Sheet.open(parent, 640.0)
	s.dismissable = true
	var d: Dictionary = m.seats[seat]
	var accent := Pal.BRAND
	var mine := seat == m.my_seat
	s.add_title("You" if mine else "Seat %d" % (seat + 1))
	if m.host and not mine:
		if d.k == "human":
			s.add_text("%s is sitting here" % d.name)
			s.add_button("Send them away", "leave", Pal.BAD, Color.WHITE, func() -> void: m.set_seat(seat, "open"))
		else:
			_kind_rows(s, parent, m, seat, accent)
	if mine or (m.host and d.k != "human"):
		var colors := ColorRow.new()
		colors.choice = int(d.c)
		for i in m.seats.size():
			if i != seat and (m.color_locked(i) if m.host else m.seats[i].k == "human"):
				colors.locked.append(int(m.seats[i].c))
		colors.picked.connect(func(c: int) -> void:
			m.set_color(seat, c)
			if mine:
				m.my_color = c
				Save.mp_color = c
				Save.flush())
		s.add_item(colors, ColorRow.H, 22)
	s.add_button("Done", "check", accent, Color.WHITE, func() -> void: pass)
	s.show_up()
	return s


static func _kind_rows(s: Sheet, parent: Control, m: MpMatch, seat: int, accent: Color) -> void:
	var d: Dictionary = m.seats[seat]
	var names := ["Online", "Bot", "This device"]
	if seat >= m.game.min_players:
		names.append("Nobody")
	var who := ChoiceRow.new().setup(Rules.row("who", "Who plays here", names, names), maxi(0, KINDS.find(d.k)), accent)
	who.def = who.choice # no "changed" dot: there is no default here
	s.add_item(who, ChoiceRow.H, 8)
	var skill := ChoiceRow.new().setup(Rules.row("lv", "Bot strength", ["Easy", "Normal", "Hard"], [0, 1, 2]), int(d.lv), accent)
	skill.def = skill.choice
	s.add_item(skill, ChoiceRow.H, 8)
	var rename := JuicyButton.make("", "", Pal.BG, Pal.INK)
	rename.radius = 24
	rename.depth = 4.0
	s.add_item(rename, 70, 18)
	var show := func() -> void:
		var now: Dictionary = m.seats[seat]
		skill.visible = now.k == "bot"
		rename.visible = now.k == "local"
		rename.text = "Name: %s" % now.name
		# the two take turns in one place, so the sheet never changes height
		rename.position.y = skill.position.y + 20.0
	who.changed.connect(func(c: int) -> void:
		m.set_seat(seat, KINDS[c], skill.choice)
		who.def = c
		show.call())
	skill.changed.connect(func(c: int) -> void:
		skill.def = c
		m.set_seat(seat, "bot", c))
	rename.pressed.connect(func() -> void:
		TextEntry.ask(parent, "Who is it?", "alpha", m.seats[seat].name, func(t: String) -> void:
			m.rename_seat(seat, t)
			if is_instance_valid(rename):
				rename.text = "Name: %s" % m.seats[seat].name))
	show.call()
	s._y -= 88.0 # rename shares the row above
