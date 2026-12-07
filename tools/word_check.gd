extends Node
@warning_ignore_start("integer_division")
## Headless checks for the word games' generators.
## godot --headless --path . res://tools/word_check.tscn [-- seeds]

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
	var seeds := 6 if args.is_empty() else args[0].to_int()
	var t0 := Time.get_ticks_msec()
	Words.ensure()
	print("words loaded in %dms" % (Time.get_ticks_msec() - t0))
	for d in range(1, 11):
		var line := "d%-2d" % d
		line += _fade(d, seeds)
		line += _tumble(d, seeds)
		line += _rungs(d, seeds)
		line += _thread(d, seeds)
		line += _pack(d, seeds)
		print(line)
	await _play_all()
	print("WORDS %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _fade(d: int, seeds: int) -> String:
	var t0 := Time.get_ticks_msec()
	var hidden := 0
	var nw := 0
	for sd in seeds:
		var b := FadeGen.make(d, Puzzle.rng("fade_words", d, sd))
		check(not b.is_empty(), "fade d%d s%d empty" % [d, sd])
		if b.is_empty():
			continue
		nw += b.words.size()
		for i in b.letters.size():
			check(b.letters[i] != "", "fade d%d s%d blank letter" % [d, sd])
		var seen := {}
		for wd: Dictionary in b.words:
			var s := ""
			for t: int in wd.tiles:
				s += b.letters[t]
			check(s == wd.w, "fade word letters")
			check(not seen.has(wd.w), "fade repeat word")
			seen[wd.w] = true
		var gone := {}
		hidden += b.words.size() - FadeGen.findable(b, gone).size()
		for i: int in b.order:
			check(FadeGen.findable(b, gone).has(i), "fade d%d s%d word %d not findable in order" % [d, sd, i])
			gone[i] = true
		check(FadeGen.positions(b, gone).is_empty(), "fade leftovers")
		var b2 := FadeGen.make(d, Puzzle.rng("fade_words", d, sd))
		check(b2.letters == b.letters, "fade not repeatable")
	return " | fade %4dms w%4.1f hid%4.1f" % [Time.get_ticks_msec() - t0, nw / float(seeds), hidden / float(seeds)]


func _tumble(d: int, seeds: int) -> String:
	var t0 := Time.get_ticks_msec()
	var uniq := 0
	for sd in seeds:
		var b := TumblerGen.make(d, Puzzle.rng("tumblers", d, sd))
		for r in b.rows:
			check(TumblerGen.row(b, b.turns, r) == b.words[r], "tumble solution row")
		if TumblerGen.count(b, 2) == 1:
			uniq += 1
	check(uniq == seeds, "tumble d%d only %d/%d unique" % [d, uniq, seeds])
	return " | tumb %4dms" % (Time.get_ticks_msec() - t0)


func _rungs(d: int, seeds: int) -> String:
	var t0 := Time.get_ticks_msec()
	var giv := 0
	for sd in seeds:
		var b := RungsGen.make(d, Puzzle.rng("rungs", d, sd))
		check(not b.is_empty(), "rungs d%d empty" % d)
		if b.is_empty():
			continue
		check(b.path.size() == b.steps + 1, "rungs length")
		for i in b.steps:
			check(RungsGen.one_apart(b.path[i], b.path[i + 1]), "rungs step %s %s" % [b.path[i], b.path[i + 1]])
		giv += b.given.size()
		if sd == 0:
			print("   rungs d%d: %s  given %s" % [d, " > ".join(b.path), str(b.given)])
	return " | rung %4dms g%3.1f" % [Time.get_ticks_msec() - t0, giv / float(seeds)]


func _thread(d: int, seeds: int) -> String:
	var t0 := Time.get_ticks_msec()
	for sd in seeds:
		var b := WThreadGen.make(d, Puzzle.rng("word_thread", d, sd))
		var n: int = b.n
		check(b.path.size() == n * n, "thread path size")
		var seen := {}
		for i in b.path.size():
			seen[b.path[i]] = true
			if i > 0:
				check(ThreadGen.adjacent(n, b.path[i - 1], b.path[i]), "thread path step")
		check(seen.size() == n * n, "thread path covers")
		var s := ""
		for c: int in b.path:
			s += b.letters[c]
		check(s == "".join(b.words), "thread letters")
		var tot := 0
		for L: int in b.lens:
			check(L >= 3, "thread short word")
			tot += L
		check(tot == n * n, "thread lens")
	return " | thr %3dms" % (Time.get_ticks_msec() - t0)


func _pack(d: int, seeds: int) -> String:
	var t0 := Time.get_ticks_msec()
	var giv := 0
	var nw := 0
	var big := 0
	for sd in seeds:
		var b := PackGen.make(d, Puzzle.rng("packing_list", d, sd))
		nw += b.slots.size()
		giv += b.givens.size()
		big = maxi(big, maxi(b.w, b.h))
		var sols := PackGen.solve(b, 2)
		check(sols.size() == 1, "pack d%d s%d has %d answers" % [d, sd, sols.size()])
		for s: Dictionary in b.slots:
			for k in s.cells.size():
				check(PackGen.letter_at(b, s.cells[k]) == s.word[k], "pack crossing letters")
	return " | pack %4dms w%4.1f g%3.1f max%d" % [Time.get_ticks_msec() - t0, nw / float(seeds), giv / float(seeds), big]


## Each game through its real scene: once by playing the answer, once by hints alone.
func _play_all() -> void:
	Save.persist = false
	Save.solved = {}
	Save.diffs = {}
	Save.current = {}
	Save.tables = {}
	Save.best = {}
	Save._hist = {}
	Save.marbles = []
	for id: String in ["fade_words", "tumblers", "rungs", "word_thread", "packing_list"]:
		for d: int in [1, 3, 5, 7, 10]:
			for by_hint: bool in [false, true]:
				var g := await _open(id, d, 500 + d)
				if g == null:
					continue
				check(not g.over, "%s d%d starts over" % [id, d])
				if by_hint:
					await _hints(g, id)
				else:
					await _solve(g, id)
				for k in 30:
					await get_tree().process_frame
				check(g.over, "%s d%d %s didn't win" % [id, d, "hints" if by_hint else "answer"])
				var st: Variant = g._state()
				check(st != null, "%s has no state" % id)
				g.queue_free()
				await get_tree().process_frame
		print("  played %s ok" % id)


func _open(id: String, d: int, sd: int) -> GameScreen:
	var info := Games.by_id(id)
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


func _solve(g: Variant, id: String) -> void:
	match id:
		"fade_words":
			for i: int in g.b.order:
				var pos := FadeGen.positions(g.b, g._gone())
				var cells: Array[int] = []
				for t: int in g.b.words[i].tiles:
					cells.append(pos[t])
				g._from = cells[0]
				g._sel = cells
				g._release()
		"tumblers":
			for c in g.C:
				g.spin[c] = g.b.turns[c]
			g._refresh(true)
		"rungs":
			for i in g.N + 1:
				if g.locked[i]:
					continue
				for k in g.L:
					g.cur = Vector2i(k, i)
					g._key(g.b.path[i][k])
		"word_thread":
			g._holding = true
			for k in range(1, g.b.path.size()):
				check(g._step(g.b.path[k]), "thread step refused")
		"packing_list":
			for i in g.b.slots.size():
				if g.placed.has(i):
					continue
				var s: Dictionary = g.b.slots[i]
				g.sel = g.b.words.find(s.word)
				var tap: int = s.cells[0]
				for c: int in s.cells:
					var shared := false
					for j in g.b.slots.size():
						shared = shared or (j != i and g.b.slots[j].cells.has(c))
					if not shared:
						tap = c
						break
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_LEFT
				e.pressed = true
				e.position = g._cell_rect(tap).get_center()
				g._board_input(e)


func _hints(g: Variant, id: String) -> void:
	g.hints_ok = true
	for k in 80:
		if g.over:
			return
		if id == "fade_words":
			var i: int = g._next_word()
			check(i >= 0, "fade hint found nothing")
			if i < 0:
				return
			g._take(i)
		else:
			g._on_hint()


## Windowed only: a picture of each word game part-way through, saved into `dir`.
func _shots(dir: String) -> void:
	Save.persist = false
	Save.tables = {}
	for id: String in ["fade_words", "tumblers", "rungs", "word_thread", "packing_list", "home"]:
		if id == "home":
			var home: Control = load("res://main.tscn").instantiate()
			add_child(home)
			await get_tree().create_timer(1.0).timeout
			# scroll the word games into view if the home screen scrolls
			for sc in home.find_children("*", "ScrollContainer", true, false):
				(sc as ScrollContainer).scroll_vertical = 900
			await get_tree().create_timer(0.6).timeout
			get_viewport().get_texture().get_image().save_png(dir.path_join("home.png"))
			home.queue_free()
			continue
		var info := Games.by_id(id)
		var g: GameScreen = (load(info.scene) as PackedScene).instantiate()
		g.info = info
		g.seed_value = 77
		g.diff = 6
		var bg := ColorRect.new()
		bg.color = info.bg
		bg.size = Vector2(720, 1280)
		add_child(bg)
		add_child(g)
		g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await get_tree().create_timer(0.8).timeout
		while g._generating:
			await get_tree().process_frame
		match id:
			"fade_words":
				var i: int = g._next_word()
				g._take(i)
			"tumblers":
				g.spin[1] = g.b.turns[1]
				g._refresh(true)
			"rungs":
				for i in g.N + 1:
					if not g.locked[i]:
						g.cur = Vector2i(1, i)
						g._key(g.b.path[i][1])
						break
			"word_thread":
				g._holding = true
				for k in range(1, 9):
					g._step(g.b.path[k])
				g._holding = false
			"packing_list":
				g.sel = 0
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(dir.path_join(id + ".png"))
		g.queue_free()
		bg.queue_free()
		await get_tree().process_frame
