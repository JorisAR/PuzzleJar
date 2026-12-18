extends Node
## Pairs Pyramid checks. godot --headless --resolution 720x1280 --path . res://tools/pyr_check.tscn
## With `-- shots <dir>`: screenshots (needs a window).

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("shots"):
		await _shots(args[-1])
		get_tree().quit()
		return
	Save.marbles = []
	for d in range(1, 11):
		var t0 := Time.get_ticks_msec()
		for sd in 4:
			for wrap in [true, false]:
				var b: Dictionary = await PyramidGen.make(d, Puzzle.rng("pairs_pyramid", d, sd), {"wrap": wrap})
				_verify(b, "d%d s%d" % [d, sd])
		print("d%-2d %dms" % [d, (Time.get_ticks_msec() - t0) / 8])
	for d: int in [1, 6, 10]:
		await _play(d, 900 + d)
	print("PYRAMID %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _verify(b: Dictionary, what: String) -> void:
	check(b.cards.size() == 28 and b.stock.size() >= 11, what + " sizes")
	var gone := 0
	var pos := 1
	var top := Deck.rank(b.stock[0])
	for m: int in b.solution:
		if m < 0:
			check(pos < b.stock.size(), what + " drew past the stock")
			top = Deck.rank(b.stock[pos])
			pos += 1
		else:
			check(PyramidGen.exposed(m, gone) and Deck.adjacent(Deck.rank(b.cards[m]), top, b.wrap), what + " illegal move")
			gone |= 1 << m
			top = Deck.rank(b.cards[m])
	check(gone == (1 << 28) - 1, what + " solution doesn't clear")


func _open(d: int, sd: int) -> GameScreen:
	var info := Games.by_id("pairs_pyramid")
	var g: GameScreen = (load(info.scene) as PackedScene).instantiate()
	g.info = info
	g.seed_value = sd
	g.diff = d
	add_child(g)
	g.size = Vector2(720, 1280)
	await get_tree().create_timer(0.1).timeout
	while g._generating:
		await get_tree().process_frame
	return g


func _play(d: int, sd: int) -> void:
	var g := await _open(d, sd)
	check(not g.over, "d%d starts over" % d)
	# take the hint every time until it's done; mix in undo
	var n := 0
	g.hints_ok = true
	while not g.over and n < 200:
		g._on_hint()
		var m: int = g._hint
		if m == -2:
			check(false, "hint gave nothing")
			break
		if m == -1:
			g._draw_card()
		else:
			g._tap_card(m)
		n += 1
		if n == 5:
			g._on_undo()
			g._on_undo()
		await get_tree().process_frame
	check(g.over and g.gone == (1 << 28) - 1, "d%d hinted playthrough didn't clear (%d moves)" % [d, n])
	var s: Array = g._state()
	var g2 := await _open(d, sd)
	g2._resume(s)
	check(g2.gone == (1 << 28) - 1, "resume restores the board")
	g.queue_free()
	g2.queue_free()
	await get_tree().process_frame
	print("  played d%d in %d moves" % [d, n])


func _shots(dir: String) -> void:
	Save.persist = false
	Save.tables = {}
	DirAccess.make_dir_recursive_absolute(dir)
	for d: int in [1, 8]:
		var info := Games.by_id("pairs_pyramid")
		var g: GameScreen = (load(info.scene) as PackedScene).instantiate()
		g.info = info
		g.seed_value = 7
		g.diff = d
		var bg := ColorRect.new()
		bg.color = info.bg
		bg.size = Vector2(720, 1280)
		add_child(bg)
		add_child(g)
		g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await get_tree().create_timer(0.8).timeout
		while g._generating:
			await get_tree().process_frame
		for k in 8:
			var m: int = g.b.solution[k]
			if m == -1:
				g._draw_card()
			else:
				g._tap_card(m)
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png("%s/pyramid_d%d.png" % [dir, d])
		g.queue_free()
		bg.queue_free()
		await get_tree().process_frame
