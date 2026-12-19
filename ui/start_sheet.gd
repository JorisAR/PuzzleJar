class_name StartSheet
## What you see when you tap a game: difficulty, options, Continue / Play, past puzzles.


## `play` gets (seed, diff, opts, from).
static func open(parent: Control, info: Dictionary, play: Callable) -> Sheet:
	var accent: Color = info.color
	# an off-tree instance answers "what does difficulty 7 mean here?"
	var probe: GameScreen = (load(info.scene) as PackedScene).instantiate()
	probe.info = info
	var s := Sheet.open(parent, 620.0)
	s.dismissable = true
	s.tree_exited.connect(probe.free)
	var banner := GameCard.new()
	banner.info = info
	banner.wide = true
	banner.banner = true
	s.add_item(banner, 170, 24, 28.0)
	if Help.has(info.id):
		var q := JuicyButton.make("?", "", Color(1, 1, 1, 0.92), Pal.INK)
		q.radius = 22
		q.font_size = 26
		q.depth = 4.0
		q.position = Vector2(banner.size.x - 64, 14)
		q.size = Vector2(50, 50)
		q.pressed.connect(func() -> void: HelpSheet.open(parent, info.id, info.title, accent))
		banner.add_child(q)
	var sl := StepSlider.new().setup(Save.diff_of(info.id), accent, probe.describe_next)
	s.add_item(sl, 146, 18)
	probe._sheet_extra(s)
	var mid := parent.size * 0.5
	var fresh := func() -> void:
		Save.set_diff(info.id, sl.value)
		play.call(Puzzle.new_seed(), sl.value, Save.opts_of(info.id), mid)
	var cur := Save.unfinished(info.id)
	if cur.is_empty():
		s.add_button("Play", "play", accent, Color.WHITE, fresh)
	else:
		s.add_button("Continue  ·  %s" % Puzzle.name_of(cur[1]), "play", accent, Color.WHITE, func() -> void:
			play.call(cur[0], cur[1], cur[2], mid))
		s.add_button("New puzzle", "next", Pal.BG, Pal.INK, fresh)
	options_pair(s, parent, probe, Callable(), func() -> void:
		s.close()
		HistorySheet.open(parent, info, [], func(sd: int, d: int, o: int) -> void: play.call(sd, d, o, mid)))
	s.show_up()
	return s


## The "Options | Past" row shared with the in-game sheet.
static func options_pair(s: Sheet, parent: Control, game: GameScreen, again: Callable, past: Callable) -> void:
	var list := game._options()
	var text := func() -> String:
		var n := Rules.changed(list, Save.opts_of(game.info.id))
		return "Options" if n == 0 else "Options (%d)" % n
	var pair: Array[JuicyButton] = []
	pair.assign(s.add_pair(text.call(), "sliders", func() -> void:
		OptionsSheet.open(parent, game, again).dismissed.connect(func() -> void:
			if is_instance_valid(pair[0]) and is_instance_valid(game):
				pair[0].text = text.call()),
		"Past", "clock", past))
