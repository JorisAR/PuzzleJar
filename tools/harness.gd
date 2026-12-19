extends Control
## Dev-only. Plays every game with real input events and saves screenshots.
##   godot --path . res://tools/harness.tscn -- gen             generator checks (works --headless)
##   godot --path . res://tools/harness.tscn -- play [ids...]   scripted playthroughs -> res://shots
##   godot --path . res://tools/harness.tscn -- edge            losing, retrying, full jar, slider, codes, history
##   godot --path . res://tools/harness.tscn -- soak            follow Sweet Line hints to the end of many puzzles
##   godot --path . res://tools/harness.tscn -- live            really play a dozen hard Sweet Line puzzles, sped up
##   godot --path . res://tools/harness.tscn -- bomb [difficulty]   both bomb games with a bot, plus timings
##   godot --path . res://tools/harness.tscn -- sugar           follow Sugar Loop hints through hard puzzles, sped up
##   godot --headless --path . res://tools/harness.tscn -- sugarexit   a candy never falls back into the jar it just left
##   godot --path . res://tools/harness.tscn -- clack           how a so-so bot does at Clack per difficulty (fast)
##   godot --headless --path . res://tools/harness.tscn -- gummy     Gummy March levels, then a bot plays them (fast)
##   godot --path . res://tools/harness.tscn -- cards           screenshot of the Arcade cards on home
##   godot --headless --path . res://tools/harness.tscn -- loopbig   big Sugar Loop boards: twins, snake + tunnel, Snug belts
##   godot --headless --path . res://tools/harness.tscn -- stand     Jam Stand levels and their bot, then the scene with the bot
##   godot --headless --path . res://tools/harness.tscn -- feud      whole Fuse Feud battles, brain against brain
##   godot --path . res://tools/harness.tscn -- feudui         options sheet and Fuse Feud by touch, with screenshots
##   godot --headless --path . res://tools/harness.tscn -- opts      every option of every game loads and makes sense
##   godot --path . res://tools/harness.tscn -- save            save files round-trip (skipped if a real save exists)
## Add a number to set the difficulty, e.g. `-- play lilypad 9`.

var app: Control
var fails := 0
var finished := false   # a script error aborts a coroutine silently; this catches it


func _ready() -> void:
	Save.persist = false
	Save.solved = {}
	Save.diffs = {}
	Save.current = {}
	Save.tables = {}
	Save.best = {}
	Save.thumb = false
	Save._hist = {}
	Save.marbles = []
	Save.jars_filled = 0
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "gen"
	if mode == "gen":
		await _gen()
	elif mode == "soak":
		await _soak()
	elif mode == "live":
		await _live()
	elif mode == "sugar":
		await _sugar_soak()
	elif mode == "sugarexit":
		await _sugar_exit()
	elif mode == "clack":
		await _clack_stats()
	elif mode == "gummy":
		await _gummy(args.slice(1))
	elif mode == "cards":
		app = load("res://main.tscn").instantiate()
		add_child(app)
		app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		await wait(1.0)
		_card("jam_stand")
		await wait(0.8)
		await shot("cards_arcade")
		finished = true
	elif mode == "loopbig":
		await _loop_big(args.slice(1))
	elif mode == "stand":
		await _stand(args.slice(1))
	elif mode == "bomb":
		await _bomb(args.slice(1))
	elif mode == "feud":
		await _feud(args.slice(1))
	elif mode == "feudui":
		await _feud_ui()
	elif mode == "opts":
		await _opts()
	elif mode == "save":
		_save_trip()
	elif mode == "edge":
		await _edge()
	else:
		await _play(args.slice(1))
	check(finished, "harness stopped early (script error?)")
	print("HARNESS %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("  FAIL: ", what)


# --- generators --------------------------------------------------------------

func _gen() -> void:
	for text: String in ["lp7-000zzz", " SL10-K3F9QX ", "gj1-0o1IlX"]:
		var p := Puzzle.parse(text)
		check(not p.is_empty() and Puzzle.parse(Puzzle.code(p.id, p.diff, p.seed)) == p, "code round trip " + text)
	for text: String in ["", "hello", "LP11-000000", "LP0-000000", "ZZ3-000000", "LP3-00U000", "LP3-00000"]:
		check(Puzzle.parse(text).is_empty(), "should reject code '%s'" % text)
	for k in 200:
		var sd := Puzzle.new_seed()
		check(Puzzle.parse(Puzzle.code("jam_roll", 4, sd)).seed == sd, "seed survives code")
	var glow: GDScript = load("res://games/glow_jars/glow_jars.gd")
	for d in range(1, 11):
		var line := "d%2d " % d
		var eff := 0
		var ms := 0
		var ms2 := 0
		var jam := 0.0
		var caps: Array[int] = []
		for s in 6:
			var sd := s * 7919 + 13
			# lilypad
			var t := Time.get_ticks_msec()
			var l := await LilyGen.make(d, Puzzle.rng("lilypad", d, sd))
			ms = maxi(ms, Time.get_ticks_msec() - t)
			eff += l.effort
			var sols := LilyGen.solve(l.n, l.reg, 3)
			check(sols.size() == 1 and sols[0] == l.sol, "lilypad d%d not unique" % d)
			if s < 2:
				var l2 := await LilyGen.make(d, Puzzle.rng("lilypad", d, sd))
				check(l2.reg == l.reg and l2.sol == l.sol, "lilypad not repeatable")
			# sweet
			t = Time.get_ticks_msec()
			var sw := await SweetGen.make(d, Puzzle.rng("sweet_line", d, sd))
			ms2 = maxi(ms2, Time.get_ticks_msec() - t)
			var st: SweetGen.State = sw.state
			jam += sw.jam
			caps.append(sw.cap)
			var bag := {}
			for tube in st.tubes:
				for c in tube:
					bag[c] = bag.get(c, 0) + 1
			for c in st.queue:
				bag[c] -= 3
			check(bag.values().all(func(v: int) -> bool: return v == 0), "sweet d%d mismatch" % d)
			check(await SweetGen.solve(st, sw.cap, 6000) != -1, "sweet d%d unsolvable" % d)
			if s < 2:
				var sw2 := await SweetGen.make(d, Puzzle.rng("sweet_line", d, sd))
				check(sw2.state.tubes == st.tubes and sw2.cap == sw.cap and sw2.wrapped == sw.wrapped, "sweet not repeatable")
			# thread
			var th := ThreadGen.make(d, Puzzle.rng("one_thread", d, sd))
			check(str(ThreadGen.make(d, Puzzle.rng("one_thread", d, sd))) == str(th), "thread not repeatable")
			var n: int = th.n
			var p: Array = th.path
			var seen := {}
			var next := 1
			for i in p.size():
				seen[p[i]] = true
				if i > 0:
					check(ThreadGen.adjacent(n, p[i - 1], p[i]) and not th.walls.has(ThreadGen.edge(p[i - 1], p[i])), "thread d%d broken path" % d)
				if th.beads.has(p[i]):
					check(th.beads[p[i]] == next, "thread d%d bead order" % d)
					next += 1
			check(seen.size() == n * n and next == th.count + 1, "thread d%d coverage" % d)
			# glow
			var dm: Vector2i = glow.dims(d)
			var m: PackedInt32Array = glow.make_tree(dm.x, dm.y, 0, Puzzle.rng("glow_jars", d, sd))
			check(m == glow.make_tree(dm.x, dm.y, 0, Puzzle.rng("glow_jars", d, sd)), "glow not repeatable")
			var ends := 0
			for x in m:
				ends += glow._bits(x)
			check(ends == 2 * (dm.x * dm.y - 1), "glow d%d is not a spanning tree" % d)
		print(line, "lily n=%d effort~%d max %dms | sweet belts %s casual-jam~%d%% (want %d%%) max %dms" % [LilyGen.size_for(d), roundi(eff / 6.0), ms, caps, roundi(jam / 6.0 * 100.0), roundi(SweetGen.params(d).jam * 100.0), ms2])
	finished = true


# --- playthroughs ------------------------------------------------------------

func _play(args: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	var ids: Array[String] = []
	var lv := 0
	for a in args:
		if a.is_valid_int():
			lv = int(a)
		else:
			ids.append(a)
	if ids.is_empty():
		ids = ["home", "lilypad", "sugar_loop", "sweet_line", "jam_roll", "one_thread", "glow_jars", "clack"]
	for i in 14:
		Save.marbles.append(i % 5)
	if lv > 0:
		for g in Games.LIST:
			Save.diffs[g.id] = lv
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(2.2)
	for id in ids:
		if id == "home":
			await shot("home")
			tap(app.current._gear.get_global_rect().get_center())
			await wait(0.9)
			await shot("settings")
			var sheet: Sheet = app.current.get_child(-1)
			sheet.close()
			await wait(0.5)
			continue
		await _run(id)
	finished = true


func _run(id: String) -> void:
	for c: GameCard in app.current._cards:
		if c.info.id == id:
			app.current._scroll.ensure_control_visible(c)
			await wait(0.1)
			tap(c.get_global_rect().get_center())
	await wait(0.9)
	await shot(id + "_start")
	_press_sheet(app.current, "Play")
	await wait(0.3)
	await shot(id + "_wipe")
	await wait(1.6)
	check(app.current is GameScreen, "could not open " + id)
	if not app.current is GameScreen:
		return
	var g: GameScreen = app.current
	while g.over:
		await wait(0.1)
	await shot(id + "_a")
	var fps0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_msec()
	match id:
		"lilypad": await _lily(g)
		"sweet_line": await _sweet(g)
		"jam_roll": await _jam(g)
		"sugar_loop": await _sugar(g)
		"clack": await _clack(g)
		"one_thread": await _thread(g)
		"glow_jars": await _glow(g)
	print("%s: %d fps avg" % [id, (Engine.get_frames_drawn() - fps0) * 1000.0 / maxi(1, Time.get_ticks_msec() - t0)])
	check(g.over, id + " not solved")
	check(Save.solved_count(id) == 1, id + " not counted")
	var first := [g.seed_value, g.diff]
	check(Save.find(id, g.seed_value, g.diff)[Save.H_SOLVED] == 1, id + " not in history")
	await wait(0.5)
	await shot(id + "_c")
	await wait(2.8)
	await shot(id + "_win")
	var sheet: Sheet = null
	for ch in g.get_children():
		if ch is Sheet:
			sheet = ch
	check(sheet != null, id + " no win sheet")
	if sheet:
		for ch in sheet.card.get_children():
			if ch is JuicyButton and ch.text == "Next puzzle":
				tap(ch.get_global_rect().get_center())
	await wait(1.6)
	while g.over:
		await wait(0.1)
	check([g.seed_value, g.diff] != first and Save.history(id).size() == 2, id + " next puzzle")
	await shot(id + "_next")
	tap(g._back.get_global_rect().get_center())
	await wait(1.8)
	check(app.current is HomeScreen, id + " back to home")


func _lily(g: Variant) -> void:
	var cell := func(i: int) -> Vector2: return g.cells[i].get_global_rect().get_center()
	# a clashing pair first, to see the conflict state
	tap(cell.call(0))
	await wait(0.1)
	tap(cell.call(0))
	await wait(0.1)
	tap(cell.call(1))
	await wait(0.1)
	tap(cell.call(1))
	await wait(0.35)
	check(g.cells[0].bad and g.cells[1].bad, "lily conflict not flagged")
	await drag([cell.call(g.n * 2), cell.call(g.n * 3 - 1)])
	await wait(0.4)
	await shot("lilypad_b")
	tap(g._tool_btns[1].get_global_rect().get_center())
	await wait(0.4)
	check(g.state.count(2) == 0, "lily restart")
	for r: int in g.n:
		var c: int = r * g.n + g.sol[r]
		tap(cell.call(c))
		await wait(0.12)
		tap(cell.call(c))
		await wait(0.15)


func _sweet(g: Variant) -> void:
	var guard := 0
	tap(g.stage.global_position + g.jars[0].rect.get_center())
	await wait(0.3)
	tap(g._tool_btns[0].get_global_rect().get_center())
	await wait(0.3)
	check(g.free_slots() == g.slots.size(), "sweet undo")
	while not g.over and guard < 900:
		guard += 1
		g._hint_jar = -1
		if _sweet_settled(g):
			await g._on_hint()
			if g._hint_jar >= 0:
				tap(g.stage.global_position + g.jars[g._hint_jar].rect.get_center())
		await wait(0.25)
		if guard == 6:
			await shot("sweet_line_b")


func _sugar(g: Variant) -> void:
	tap(g.stage.global_position + g.jars[_sugar_full(g)].rect.get_center())
	await wait(0.5)
	tap(g._tool_btns[0].get_global_rect().get_center())
	await wait(0.3)
	check(g.used() == 0, "sugar undo")
	var guard := 0
	while not g.over and guard < 120:
		guard += 1
		if guard == 5:
			await shot("sugar_loop_b")
		await g._on_hint()
		if g.over:
			break
		if g._hint_jar < 0:
			check(false, "sugar hint stuck after %d taps, settled %s, %s" % [guard, g.settled(), g._snapshot()])
			return
		var j: Variant = g.jars[g._hint_jar]
		if g._hint_want >= 0: # wait until that colour is the next to reach the mouth
			await shot("sugar_loop_want")
			for k in 1200:
				var best := 1e9
				var col := -1
				for c: Variant in g.loose:
					var d: float = -g._past(g._slot_s(c.slot), j.mouth)
					if d < 0.0:
						d += g._len
					if d < best:
						best = d
						col = c.color
				if col == g._hint_want and best > 20.0:
					break
				await get_tree().process_frame
		var before: int = g._history.size()
		tap(g.stage.global_position + j.rect.get_center())
		await wait(0.1)
		check(g._history.size() == before + 1, "sugar tap ignored")
		_sugar_sane(g)
	await wait(0.2)
	print("  sugar: %d taps, cap %d, %.0f s" % [guard, g.cap, g.elapsed])


func _sugar_soak() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(0.5)
	app.open_game("sugar_loop", Vector2(300, 300))
	await wait(1.6)
	var g: Variant = app.current
	for i in 12:
		for c in g.get_children():
			if c is Sheet:
				c.queue_free()
		g.over = false
		g.load_puzzle(700 + i * 97, [9, 10, 8, 6][i % 4])
		await wait(0.2)
		while g.over:
			await wait(0.1)
		Engine.time_scale = 3.0
		await _sugar(g)
		Engine.time_scale = 1.0
		check(g.over and g.jars.all(func(j: Variant) -> bool: return j.sealed or j.candies.is_empty()), "sugar not won " + g.code())
		await wait(2.5)
	finished = true


## Fast belts and slow frames, where one step carries a candy well past its own jar's mouth.
func _sugar_exit() -> void:
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(0.3)
	app.open_game("sugar_loop", Vector2(300, 300))
	await wait(1.6)
	var g: Variant = app.current
	var seen := 0
	for i in 120:
		if seen > 150:
			break
		g.over = false
		g.load_puzzle(40 + i * 31, 1 + i % 10)
		await wait(0.1)
		while g.over:
			await wait(0.05)
		g.set_process(false)
		g._pace = [2.3, 1.5][i % 2]
		for j: int in g.jars.size():
			for k in 6: # empty the jar, if the belt has the room
				g.tap_jar(j)
				var left := {} # candy -> how far it has come since it got on
				for step in 34:
					if step == 12 and i % 3 == 0: # undo data has to remember it as well
						g._restore(g._snapshot())
						left.clear()
						for c: Variant in g.loose:
							if c.skip:
								left[c] = [c.skip, 0.0]
					var scroll: float = g._scroll
					g._process(0.05)
					var move := fposmod(g._scroll - scroll, g._len)
					for c: Variant in g.loose:
						if c.mode in [1, 2]:
							left[c] = [c.jar if c.mode == 1 else c.skip, 0.0]
						elif left.has(c):
							left[c][1] += move
							if c.mode == 4:
								check(c.jar != left[c][0] or left[c][1] > g._len * 0.6, "candy fell back into its own jar (puzzle %d, jar %d)" % [i, j])
								left.erase(c)
								seen += 1
		g.set_process(true)
	print("  sugar: %d drops watched" % seen)
	check(seen > 60, "enough drops to mean something")
	finished = true


func _sugar_full(g: Variant) -> int:
	for i: int in g.jars.size():
		if not g.jars[i].candies.is_empty():
			return i
	return 0


## Nothing lost, nothing doubled, belt never over its limit.
func _sugar_sane(g: Variant) -> void:
	var n := {}
	var total := 0
	for j: Variant in g.jars:
		check(j.candies.size() <= 4, "sugar jar overfull")
		for c: Variant in j.candies:
			n[c.color] = n.get(c.color, 0) + 1
			total += 1
	for c: Variant in g.loose:
		if c.mode != 4:
			n[c.color] = n.get(c.color, 0) + 1
			total += 1
	check(n.values().all(func(v: int) -> bool: return v % 4 == 0) and total <= g.jars.size() * 4, "sugar candies lost: %s" % n)
	check(g.used() <= g.cap, "sugar belt over cap")


func _clack(g: Variant) -> void:
	var worst := 0.0
	while not g.over and g.shots < 260:
		if g.rolling:
			await get_tree().process_frame
			worst = maxf(worst, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			continue
		if g.shots == 0: # the first one by thumb
			var c: Vector2 = g._catch.global_position + g._catch.size * 0.6
			_btn(c, true)
			_move(c + Vector2(40, 110))
			await wait(0.1)
			await shot("clack_aim")
			_btn(c + Vector2(40, 110), false)
			await wait(0.05)
			check(g.rolling and g.shots == 1, "clack fling")
			continue
		g.shoot(_clack_bot(g))
		if g.shots == 12:
			await wait(0.4)
			await shot("clack_b")
	print("  clack d%d: %d shots, %d hearts, best %d of %d, %d marbles, score %d, worst frame %.1f ms" % [g.diff, g.shots, g.hearts, g.top_lv, g.target, g.ms.size(), g.score, worst])


func _clack_stats() -> void:
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(0.5)
	app.open_game("clack", Vector2(300, 300))
	await wait(1.6)
	var g: Variant = app.current
	for d in range(1, 11):
		var wins := 0
		var shots := 0
		var left := 0
		var worst := 0
		var lost_at: Array = []
		for i in 8:
			while g.over:
				for c in g.get_children():
					if c is Sheet:
						c.queue_free()
				g.over = false
			g.load_puzzle(i * 31 + 5, d)
			await get_tree().process_frame
			while not g.over and g.shots < 300:
				g.shoot(_clack_bot(g))
				var guard := 0
				while g.rolling and not g.over and guard < 2000:
					guard += 1
					var t := Time.get_ticks_usec()
					g._process(1.0 / 60.0)
					worst = maxi(worst, Time.get_ticks_usec() - t)
				check(guard < 2000, "clack never settles")
				for m: Variant in g.ms:
					check(is_finite(m.p.x) and m.p.x > 0.0 and m.p.x < g.W and m.p.y > 0.0 and m.p.y < g.TRAY, "clack marble escaped")
			if g.top_lv >= g.target:
				wins += 1
				shots += g.shots
				left += g.hearts
			else:
				lost_at.append("%d/%d@%d" % [g.top_lv, g.target, g.shots])
			await wait(1.5)
			g.over = true
		print("  d%d: won %d of 8, ~%d shots, ~%.1f hearts left, worst step %.1f ms, lost %s" % [d, wins, shots / maxi(1, wins), left / float(maxi(1, wins)), worst / 1000.0, lost_at])
	finished = true


func _gummy(args: PackedStringArray) -> void:
	for d in range(1, 11):
		var line := "  d%d model:" % d
		for s in 4:
			var sd := s * 7919 + 13
			var t := Time.get_ticks_msec()
			var lv: Dictionary = await MarchGen.make(d, Puzzle.rng("gummy_march", d, sd))
			var ms := Time.get_ticks_msec() - t
			check(lv.wins > 0.0, "gummy d%d no winning route" % d)
			if s == 0:
				var again: Dictionary = await MarchGen.make(d, Puzzle.rng("gummy_march", d, sd))
				check(str(again.gates) == str(lv.gates) and str(again.fruit) == str(lv.fruit) and again.m == lv.m, "gummy not repeatable")
			line += " %d/%d wins m=%.2f %dms |" % [lv.wins, lv.routes, lv.m, ms]
		print(line)
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(0.5)
	app.open_game("gummy_march", Vector2(300, 300))
	await wait(1.6)
	var g: Variant = app.current
	var levels: Array = [1, 3, 5, 7, 10] if args.is_empty() else [int(args[0])]
	for d: int in levels:
		var res: Array = []
		var worst := 0
		for i in 6:
			for c in g.get_children():
				if c is Sheet:
					c.queue_free()
			g.over = false
			g.load_puzzle(i * 31 + 5, d)
			await get_tree().process_frame
			while g._generating:
				await get_tree().process_frame
			g._go()
			var frames := 0
			var snap := i == 0 and DisplayServer.get_name() != "headless"
			var boss_shot := false
			while not g.over and frames < 60 * 300:
				frames += 1
				if snap and (frames == 60 * 9 or frames == 60 * 25):
					await shot("gummy_d%d_%d" % [d, frames / 60])
				if snap and not boss_shot and g.boss_parked and g.boss_t > 4.0:
					boss_shot = true
					await shot("gummy_d%d_boss" % d)
				g.steer(_gummy_bot(g))
				var t := Time.get_ticks_usec()
				g._process(1.0 / 60.0)
				worst = maxi(worst, Time.get_ticks_usec() - t)
			check(frames < 60 * 300, "gummy level never ends")
			if g.boss_dead:
				res.append("WIN %d bears %ds" % [g.n, frames / 60])
			elif g.n <= 0:
				res.append("squished %d%%" % roundi(100.0 * g.scroll / g.lv.boss.park))
			else:
				res.append("overrun L%d" % g.boss_layer)
			await wait(0.8)
		print("  d%d bot: %s  (worst step %.1f ms)" % [d, res, worst / 1000.0])
	finished = true


func _loop_big(args: PackedStringArray) -> void:
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(0.5)
	app.open_game("sugar_loop", Vector2(300, 300))
	await wait(1.6)
	var g: Variant = app.current
	var list: Array[Dictionary] = g._options()
	var at := {}
	for i in list.size():
		at[list[i].key] = i
	# [colours choice, twins choice, belt choice, name]
	var setups: Array = [[3, 4, 1, "5 colours all twinned (ring)"], [6, 3, 4, "8 colours half twinned, Snug"],
		[6, 4, 4, "8 colours all twinned, Snug"], [6, 4, 0, "8 colours all twinned, Tight"], [4, 2, 1, "6 colours some twins, Auto"]]
	for st: Array in setups:
		var o := 0
		o = Rules.put(list, o, at.colors, st[0])
		o = Rules.put(list, o, at.twins, st[1])
		o = Rules.put(list, o, at.belt, st[2])
		for sd in 2:
			for c in g.get_children():
				if c is Sheet:
					c.queue_free()
			g.over = false
			var t := Time.get_ticks_msec()
			g.load_puzzle(77 + sd, 6, o)
			await get_tree().process_frame
			while g._generating:
				await get_tree().process_frame
			var ms := Time.get_ticks_msec() - t
			_sugar_sane(g)
			check(g.slots.size() > g.cap, "belt shorter than its cap")
			var mouths: Array = []
			for j: Variant in g.jars:
				check(j.rect.position.x >= 0.0 and j.rect.end.x <= g.play.size.x and j.rect.end.y <= g.play.size.y + 1.0, "jar off screen")
				mouths.append(roundi(j.mouth))
			for i in range(1, mouths.size()):
				check(mouths[i] > mouths[i - 1], "jars not in belt order")
			print("  %s seed %d: %d jars, belt %d, cap %d, %d slots, tunnel %s, %d ms" % [st[3], sd, g.jars.size(), g._len, g.cap, g.slots.size(), g._tunnel, ms])
			if sd == 0:
				await wait(1.0)
				await shot("loop_big_%d" % setups.find(st))
	if args.size() > 0:
		# play the 8-colour Snug board through on hints
		var o2 := Rules.put(list, Rules.put(list, Rules.put(list, 0, at.colors, 6), at.twins, 3), at.belt, 4)
		g.over = false
		g.load_puzzle(77, 6, o2)
		await get_tree().process_frame
		while g._generating:
			await get_tree().process_frame
		await _sugar(g)
	finished = true


func _stand(args: PackedStringArray) -> void:
	if args.size() > 1:
		await _stand_dbg(int(args[0]))
		finished = true
		return
	var levels: Array = range(1, 11) if args.is_empty() else [int(args[0])]
	for d: int in levels:
		var line := "  d%d:" % d
		var mx := 0
		for s in 4:
			var sd := s * 7919 + 13
			var t := Time.get_ticks_msec()
			var lv: Dictionary = await StandSim.make(d, Puzzle.rng("jam_stand", d, sd))
			mx = maxi(mx, Time.get_ticks_msec() - t)
			check(lv.target >= 2, "stand d%d target too small" % d)
			if s == 0:
				var again: Dictionary = await StandSim.make(d, Puzzle.rng("jam_stand", d, sd))
				check(again.target == lv.target and str(again.plots) == str(lv.plots) and again.bot.served == lv.bot.served, "stand not repeatable")
			line += " bot %d (%d out, %d built, %d help) -> %d |" % [lv.bot.served, lv.bot.strikes, lv.bot.built, lv.bot.helpers, lv.target]
		print(line, " %dms" % mx)
	# the real scene, driven by the same bot
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(0.5)
	app.open_game("jam_stand", Vector2(300, 300))
	await wait(1.6)
	var g: Variant = app.current
	var snap := DisplayServer.get_name() != "headless"
	for d: int in ([2, 6, 10] if args.is_empty() else [int(args[0])]):
		for c in g.get_children():
			if c is Sheet:
				c.queue_free()
		g.over = false
		g.load_puzzle(5, d)
		await get_tree().process_frame
		while g._generating:
			await get_tree().process_frame
		g._bot = StandSim.Bot.new(g.sim, 3)
		g._go()
		var frames := 0
		var worst := 0
		while not g.over and frames < 30 * 200:
			frames += 1
			var t := Time.get_ticks_usec()
			g._process(1.0 / 30.0)
			worst = maxi(worst, Time.get_ticks_usec() - t)
			if snap and frames in [30 * 25, 30 * 70]:
				await shot("stand_d%d_%d" % [d, frames / 30])
		check(g.over, "stand level never ended")
		print("  scene d%d: state %d, served %d/%d, %d out, %d coins, %d built, %d helpers, worst frame %.1f ms" % [d, g.sim.state, g.sim.served, g.sim.target, g.sim.strikes, int(g.sim.coins), g.sim.built_count, g.sim.helpers.size(), worst / 1000.0])
		await wait(1.0)
	finished = true



func _stand_dbg(d: int) -> void:
	var lv: Dictionary = await StandSim.make(d, Puzzle.rng("jam_stand", d, 13))
	var sim := StandSim.new(lv)
	sim.target = 1 << 30
	sim.lives = 1 << 30
	var bot := StandSim.Bot.new(sim, 5)
	var kinds := []
	for p: Dictionary in lv.plots:
		kinds.append(StandSim.MACHINES[p.kind].name)
	print("menu ", lv.menu, " plots ", kinds)
	var last := Vector2i(-9, -9)
	while sim.t < sim.shift:
		sim.step(StandSim.DT, bot.dir(StandSim.DT))
		var g := StandSim.cell_of(bot.path[-1]) if not bot.path.is_empty() else Vector2i(-1, -1)
		if g != last and g.x >= 0:
			last = g
			var pad := sim.pad_at(g)
			var q := []
			for c in sim.queue:
				q.append(c.want)
			print("%5.1f goal %s pad %d stack %s coins %d q %s served %d out %d" % [sim.t, g, pad.x, sim.stack, sim.coins, q, sim.served, sim.strikes])


## Gummy March bot: pick each gate by what the next wave wants, otherwise chase matching fruit.
func _gummy_bot(g: Variant) -> float:
	var next: Variant = null
	var after := INF
	for p: Variant in g.pairs:
		if not p.done and p.y > g.scroll:
			if next == null:
				next = p
			else:
				after = p.y
				break
	if next != null and next.y - g.scroll < 330.0:
		var best := 0
		var top := -INF
		for side in 2:
			var sd: Variant = next.sides[side]
			var o := MarchGen.through(g.n, g.f, {"k": sd.k, "v": sd.v})
			var v := float(o.x)
			if next.boss:
				var want: int = g.lv.boss.layers[g.boss_layer]
				v += 60.0 if o.y == want else 0.0
			else:
				for fr: Variant in g.fruits:
					if not fr.dead and fr.y > next.y and fr.y < after:
						v -= fr.bite * (0.0 if fr.f == o.y else 1.6)
			if o.x <= 0:
				v = -9999.0
			if v > top:
				top = v
				best = side
		return MarchGen.W * (0.27 + 0.46 * best)
	if g.boss_y > 0.0 and not g.boss_dead:
		return g.boss_x
	for fr: Variant in g.fruits:
		if fr.dead:
			continue
		var fy: float = g.sy_of(fr.y)
		if fy < g.LINE - MarchGen.RANGE - 20.0:
			break
		if fr.f == g.f:
			return fr.x
	return g.tx


## Aim at a reachable match with a bit of slop, else at open space.
func _clack_bot(g: Variant) -> Vector2:
	var n: Array = g.queue[0]
	var r: float = g.RADII[n[1] - 1] if n[0] == 0 else 26.0
	var best := Vector2.UP * 700.0
	var score := -1e9
	for i in 60:
		var a := randf_range(-1.25, 1.25)
		var v := Vector2.UP.rotated(a) * randf_range(g.MIN_V, g.MAX_V)
		var p: Vector2 = g.CUP
		var u := v
		var sc := 0.0
		for k in 240:
			u = g.roll(u, 1.0 / 90.0)
			if u.length() < 8.0:
				break
			p += u / 90.0
			if p.x < g.RIM + r or p.x > g.W - g.RIM - r:
				u.x = -u.x * 0.82
				p.x = clampf(p.x, g.RIM + r, g.W - g.RIM - r)
			if p.y < g.RIM + r:
				u.y = absf(u.y) * 0.82
			var done := false
			for m: Variant in g.ms:
				if m.p.distance_to(p) < m.r + r:
					done = true
					if n[0] == 0 and m.kind == 0 and m.lv == n[1]:
						sc += 100.0
					elif n[0] == 3 and m.kind == 0:
						sc += 40.0 + m.lv * 10.0
					else:
						sc -= u.length() * 0.02
					break
			if done:
				break
		if p.y > g.LINE - 40.0:
			sc -= 200.0
		sc -= absf(p.y - 300.0) * 0.02
		if sc > score:
			score = sc
			best = v
	return best.rotated(randfn(0.0, 0.02)) * randf_range(0.96, 1.04)


func _sweet_settled(g: Variant) -> bool:
	for c: Variant in g.loose:
		if c.mode != 2:
			return false
		for b: Variant in g.boxes:
			if b and b.color == c.color and b.got < 3:
				return false
	for b: Variant in g.boxes:
		if b and not b.ready:
			return false
	return g.leaving.is_empty()


func _jam(g: Variant) -> void:
	var t := 0.0
	var n := 0
	var last := Vector2(99, 99)
	var dodge := 0
	var side := 1.0
	while not g.over and t < 150.0:
		var best: Variant = null
		var score := -1.0
		for it: Variant in g.items:
			if it.r > g.radius * 0.6:
				continue
			var s: float = it.r * it.r / (0.6 + it.pos.distance_to(g.bpos))
			if s > score:
				score = s
				best = it
		g._bot = (best.pos - g.bpos).normalized() if best else Vector2.RIGHT
		# wedged against something too big? sidestep for a moment
		if g.bpos.distance_to(last) < g.radius * 0.02 and n > 5:
			dodge = 12
			side = -side
		last = g.bpos
		if dodge > 0:
			dodge -= 1
			g._bot = g._bot.rotated(side * 1.9)
		await wait(0.05)
		t += 0.05
		n += 1
		if n == 60:
			await shot("jam_roll_b")
		if n % 100 == 0:
			print("  jam r=%.2f/%.2f left=%.0fs items=%d" % [g.radius, g.target, g.time_left, g.items.size()])
	print("  jam finished r=%.2f left=%.0fs" % [g.radius, g.time_left])


func _thread(g: Variant) -> void:
	var pts: Array = []
	for c: int in g.solution:
		pts.append(g.board.global_position + g._center(c))
	await drag(pts.slice(0, floori(pts.size() / 2.0) + 1))
	await wait(0.3)
	await shot("one_thread_b")
	tap(g._tool_btns[0].get_global_rect().get_center())
	await wait(0.2)
	check(g.path.size() == 1, "thread undo")
	await drag(pts)


func _glow(g: Variant) -> void:
	var n := 0
	for i: int in g.tiles.size():
		var guard := 0
		while g.rotated_mask(g.mask[i], g.turns[i]) != g.mask[i] and guard < 4 and not g.over:
			tap(g.tiles[i].get_global_rect().get_center())
			guard += 1
			await wait(0.09)
		n += 1
		if n == floori(g.tiles.size() * 0.66):
			await wait(0.5)
			await shot("glow_jars_b")


# --- edge cases --------------------------------------------------------------

func _press_sheet(g: Control, text: String) -> void:
	for ch in g.get_children():
		if ch is Sheet and not ch._closing:
			for b in ch.card.get_children():
				if b is JuicyButton and b.text == text:
					tap(b.get_global_rect().get_center())
					return
	check(false, "no sheet button: " + text)


func _edge() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	for i in Save.JAR_CAP + 2:
		Save.marbles.append(i % 5)
	Save.diffs["sweet_line"] = 9
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(2.4)
	await shot("edge_full")
	await wait(3.5)
	check(Save.jars_filled == 1 and Save.marbles.size() == 2, "jar shelved")
	await shot("edge_shelved")

	app.open_game("sweet_line", Vector2(300, 300))
	await wait(1.4)
	var s: Variant = app.current
	while s.over:
		await wait(0.1)
	for k in 60: # play as carelessly as possible
		if s.over:
			break
		for i: int in s.jars.size():
			if not s.over and s.free_slots() > 0:
				s.tap_jar(i)
		await wait(0.3)
	check(s.over, "belt should have jammed")
	await wait(1.6)
	await shot("edge_jam")
	_press_sheet(s, "Undo one step")
	await wait(0.6)
	check(not s.over and s.free_slots() > 0, "undo after jam")
	tap(s._tool_btns[1].get_global_rect().get_center())
	await wait(1.0)
	check(s.free_slots() == s.slots.size() and s._history.is_empty(), "sweet restart")
	tap(s._back.get_global_rect().get_center())
	await wait(1.6)

	app.open_game("jam_roll", Vector2(300, 300))
	await wait(1.6)
	var j: Variant = app.current
	# real thumb drag
	_btn(Vector2(360, 900), true)
	_move(Vector2(440, 900))
	await wait(0.6)
	check(j.bpos.x > 0.2 and j.running, "joystick drag")
	await shot("edge_joy")
	_btn(Vector2(440, 900), false)
	j.time_left = 0.2
	await wait(2.0)
	await shot("edge_time")
	_press_sheet(j, "Try again")
	await wait(1.0)
	check(not j.over and j.time_left == j.time_total and j.radius < 0.41, "jam retry")
	# leave mid-level via the back key
	app._back()
	await wait(1.6)
	check(app.current is HomeScreen, "back key")

	await _edge_start()
	await _edge_history()
	finished = true


func _card(id: String) -> GameCard:
	for c: GameCard in app.current._cards:
		if c.info.id == id:
			app.current._scroll.ensure_control_visible(c)
			return c
	return null


## Start sheet, Continue with the moves kept, hint lock and count, page scroll, stick styles.
func _edge_start() -> void:
	var home: Variant = app.current
	await wait(0.4)
	check(home._page.custom_minimum_size.y > home.size.y, "home scrolls")
	# a drag scrolls and doesn't open anything
	var y0: int = home._scroll.scroll_vertical
	Input.emulate_touch_from_mouse = true # makes Godot believe there's a touchscreen
	for e: Array in [[true, 900], [null, 840], [null, 700], [null, 560], [false, 560]]:
		var ev: InputEvent
		if e[0] == null:
			ev = InputEventScreenDrag.new()
			ev.relative = Vector2(0, -100)
		else:
			ev = InputEventScreenTouch.new()
			ev.pressed = e[0]
		ev.position = Vector2(360, e[1]) * get_viewport().get_screen_transform().get_scale()
		Input.parse_input_event(ev)
		await wait(0.05)
	await wait(0.3)
	print("  scroll %d -> %d (touchscreen %s)" % [y0, home._scroll.scroll_vertical, DisplayServer.is_touchscreen_available()])
	check(home._scroll.scroll_vertical > y0 + 100, "drag scrolls home")
	check(home.open_sheet() == null, "a scroll opened a game")
	Input.emulate_touch_from_mouse = false
	await shot("edge_home_scrolled")
	var card := _card("lilypad")
	await wait(0.2)
	tap(card.get_global_rect().get_center())
	await wait(0.9)
	check(home.open_sheet() != null and app.current == home, "tap opens the start sheet, not the game")
	app._back()
	await wait(0.6)
	check(home.open_sheet() == null and app.current == home, "back closes the start sheet")
	tap(card.get_global_rect().get_center())
	await wait(0.9)
	_press_sheet(home, "Play")
	await wait(1.5)
	var g: Variant = app.current
	check(g is GameScreen and g.info.id == "lilypad", "play starts it")
	while g.over:
		await wait(0.1)
	# hints: locked, asks once, counts
	var hint: JuicyButton = g._tool_btns[2]
	check(hint.icon == "lock", "hint starts locked")
	tap(hint.get_global_rect().get_center())
	await wait(0.8)
	check(g.paused and g.state.count(2) == 0, "asks first")
	await shot("edge_hint_ask")
	_press_sheet(g, "Keep thinking")
	await wait(0.6)
	check(g.hints == 0 and hint.icon == "lock" and not g.paused, "can decline")
	tap(hint.get_global_rect().get_center())
	await wait(0.8)
	_press_sheet(g, "Show me")
	await wait(0.6)
	check(g.hints == 1 and g.state.count(2) == 1 and hint.icon == "hint", "first hint")
	tap(hint.get_global_rect().get_center())
	await wait(0.4)
	check(g.hints == 2 and g.state.count(2) == 2 and g.open_sheet() == null, "second hint doesn't ask")
	await shot("edge_hint_badge")
	# leave and continue
	var was: PackedByteArray = g.state.duplicate()
	var key := [g.seed_value, g.diff]
	app._back()
	await wait(1.6)
	home = app.current
	card = _card("lilypad")
	await wait(0.2)
	tap(card.get_global_rect().get_center())
	await wait(0.9)
	await shot("edge_continue")
	_press_sheet(home, "Continue  ·  Easy")
	await wait(1.6)
	g = app.current
	check(g is GameScreen, "continue opens")
	while g.over:
		await wait(0.1)
	check([g.seed_value, g.diff] == key and g.state == was and g.hints == 2 and g.hints_ok, "continue keeps moves and hints")
	for r: int in g.n:
		if g.state[r * g.n + g.sol[r]] != 2:
			g._put(r * g.n + g.sol[r], 2)
	g._check()
	await wait(3.4)
	check(g.over and g._hint_line() == "2 hints used", "hint total")
	await shot("edge_hint_total")
	_press_sheet(g, "Next puzzle")
	await wait(1.4)
	while g.over:
		await wait(0.1)
	check(g.hints == 0 and not g.hints_ok and g._tool_btns[2].icon == "lock", "locked again next round")
	app._back()
	await wait(1.6)
	# every game's board survives leaving
	for id: String in ["one_thread", "glow_jars", "sweet_line", "sugar_loop", "clack"]:
		app.open_game(id, Vector2(300, 300))
		await wait(1.6)
		g = app.current
		while g.over:
			await wait(0.1)
		match id:
			"one_thread": g._step(g.solution[1])
			"glow_jars": g.turn(0, 1)
			"sweet_line": g.tap_jar(0)
			"sugar_loop": g.tap_jar(_sugar_full(g))
			"clack": g.shoot(Vector2(80, -900))
		await wait(2.6)
		var s1 := _board_key(id, g._state())
		app._back()
		await wait(1.6)
		app.open_game(id, Vector2(300, 300))
		await wait(1.6)
		g = app.current
		while g.over:
			await wait(0.1)
		check(_board_key(id, g._state()) == s1, id + " continues")
		app._back()
		await wait(1.6)
	Save.tables = {}
	Save.current = {}
	Save._hist = {}
	# stick: stays put by default, trails when asked
	var st := Stick.new()
	Save.stick_follow = false
	st.press(Vector2(100, 100))
	st.move(Vector2(400, 100))
	check(st.from == Vector2(100, 100) and st.vec() == Vector2.RIGHT, "stick anchored")
	Save.stick_follow = true
	st.move(Vector2(400, 100))
	check(st.from.x > 200.0 and st.vec() == Vector2.RIGHT, "stick follows")
	Save.stick_follow = false


## The part of a saved board that shouldn't change by itself (belts keep turning).
func _board_key(id: String, s: Variant) -> String:
	if id == "sugar_loop":
		var cols: Array = s.belt.map(func(e: Array) -> int: return e[1])
		cols.sort()
		return str(s.jars) + str(cols)
	if id == "sweet_line":
		return str(s.tubes) # candies keep hopping into boxes meanwhile
	return str(s)


func _edge_history() -> void:
	app.open_game("one_thread", Vector2(300, 300))
	await wait(1.6)
	var g: Variant = app.current
	var a := [g.seed_value, g.diff]
	var layout := str(g.solution) + str(g.beads)
	var a_code: String = g.code()
	check(g.diff == Save.DEFAULT_DIFF, "default difficulty")
	# slider -> new puzzle
	tap(g._pill.get_global_rect().get_center())
	await wait(0.8)
	check(g.paused, "sheet pauses")
	var sl: StepSlider = null
	for c in g.open_sheet().card.get_children():
		if c is StepSlider:
			sl = c
	var r := sl.get_global_rect()
	await drag([r.position + Vector2(sl._x(3), 72), r.position + Vector2(sl._x(8), 72)])
	check(sl.value == 8, "slider drag")
	await wait(0.5)
	await shot("edge_slider")
	_press_sheet(g, "New puzzle")
	await wait(1.2)
	check(g.diff == 8 and g.n == 7 and not g.paused, "new puzzle at 8")
	check(Save.history("one_thread").size() == 2, "both recorded")
	# leave without solving, come back: same puzzle
	var b := [g.seed_value, g.diff]
	app._back()
	await wait(1.6)
	app.open_game("one_thread", Vector2(300, 300))
	await wait(1.6)
	g = app.current
	check([g.seed_value, g.diff] == b, "unfinished puzzle resumes")
	# history -> first puzzle again
	tap(g._pill.get_global_rect().get_center())
	await wait(0.8)
	_press_sheet(g, "Past")
	await wait(0.9)
	await shot("edge_history")
	var list: HistoryList = null
	for c in g.open_sheet().card.get_children():
		if c is ScrollContainer:
			list = c.get_child(0) if c.get_child(0) is HistoryList else null
	check(list != null and list.rows.size() == 2, "history list")
	tap(list.global_position + Vector2(200, HistoryList.ROW * 1.5))
	await wait(1.3)
	check([g.seed_value, g.diff] == a and str(g.solution) + str(g.beads) == layout, "replay is the same board")
	check(Save.diff_of("one_thread") == 8, "replaying keeps the slider")
	# solve it twice: one marble only
	var had := Save.marbles.size()
	for k in 2:
		for c: int in g.solution.slice(1):
			g._step(c)
		check(g.over, "replay solve")
		await wait(2.6)
		if k == 0:
			_press_sheet(g, "Next puzzle")
			await wait(1.2)
			g.load_puzzle(a[0], a[1])
			await wait(0.6)
	check(Save.marbles.size() == had + 1, "one marble per puzzle")
	await shot("edge_replay_win")
	_press_sheet(g, "Next puzzle")
	await wait(1.2)
	# codes: wrong game, junk, then a real one
	g.open_history()
	await wait(0.8)
	var field: LineEdit = null
	for c in g.open_sheet().card.get_children():
		if c is HBoxContainer:
			field = c.get_child(0)
	for bad: String in ["junk", Puzzle.code("lilypad", 3, 5)]:
		field.text = bad
		field.text_submitted.emit(bad)
		await wait(0.4)
		check(g.open_sheet() != null and field.text == "", "bad code refused")
	field.text = a_code.to_lower()
	field.text_submitted.emit(field.text)
	await wait(1.3)
	check([g.seed_value, g.diff] == a, "code loads puzzle")
	# back closes a sheet before it leaves the game
	g.open_puzzle_sheet()
	await wait(0.6)
	app._back()
	await wait(0.5)
	check(app.current == g and not g.paused, "back closes sheet")


func _soak() -> void:
	var worst := 0
	for i in 60:
		for d: int in [3, 6, 8, 9, 10]:
			var sd := 5000 + i * 97
			var g: Dictionary = await SweetGen.make(d, Puzzle.rng("sweet_line", d, sd))
			var x: SweetGen.State = g.state.copy()
			x.settle()
			var moves := 0
			while not x.done():
				var t := Time.get_ticks_msec()
				var m: int = await SweetGen.solve(x, g.cap, SweetGen.HINT_NODES)
				worst = maxi(worst, Time.get_ticks_msec() - t)
				if m == -1:
					check(false, "hint stuck: d%d seed %d cap %d after %d moves" % [d, sd, g.cap, moves])
					break
				x.pop(m, g.cap)
				x.settle()
				moves += 1
	print("  slowest hint %d ms" % worst)
	finished = true


func _live() -> void:
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(0.5)
	app.open_game("sweet_line", Vector2(300, 300))
	await wait(1.6)
	var g: Variant = app.current
	for i in 12:
		while g.over:
			await wait(0.1)
		for c in g.get_children():
			if c is Sheet:
				c.close()
		g.load_puzzle(5000 + i * 97, [8, 9, 10][i % 3])
		await wait(0.3)
		while g.over:
			await wait(0.1)
		Engine.time_scale = 4.0
		var t := 0.0
		var taps := 0
		while not g.over and t < 400.0:
			g._hint_jar = -1
			if _sweet_settled(g):
				await g._on_hint()
				if g._hint_jar >= 0:
					g.tap_jar(g._hint_jar)
					taps += 1
			await wait(0.25)
			t += 0.25
		Engine.time_scale = 1.0
		print("  %s cap %d: %s after %.0fs, %d taps" % [g.code(), g.slots.size(), "ended" if g.over else "STALLED", t, taps])
		check(g.boxes.all(func(b: Variant) -> bool: return b == null), "not won: " + g.code())
		if not g.boxes.all(func(b: Variant) -> bool: return b == null):
			print("   ", g._snapshot(), " settled=", _sweet_settled(g))
		await wait(2.4)
		g.over = false
	finished = true


func _bomb(args: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	var d := int(args[0]) if args.size() > 0 else 6
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(0.5)
	for id: String in ["hold_out", "dig_out"]:
		app.open_game(id, Vector2(300, 300))
		await wait(1.6)
		var g: Variant = app.current
		for i in 4:
			while g.over:
				await wait(0.1)
			g.god = true
			g.load_puzzle(100 + i, d)
			await wait(0.2)
			while g.over:
				await wait(0.05)
			await wait(0.3)
			check(g.field.find_loose().is_empty(), "%s %d starts with loose terrain" % [id, i])
			await shot("%s_%d_a" % [id, i])
			var solid0 := _solid(g)
			Engine.time_scale = 3.0
			var t := 0.0
			var worst := 0.0
			var frames := 0
			var spent := 0.0
			var slow := 0
			var shot_big := false
			var hits := 0
			var was := 0.0
			var next := 0.5
			while not g.over and t < 130.0:
				var t0 := Time.get_ticks_usec()
				await get_tree().process_frame
				var ms: float = g.prof / 1000.0
				worst = maxf(worst, ms)
				slow += 1 if ms > 6.0 else 0
				spent += ms
				frames += 1
				var dt := (Time.get_ticks_usec() - t0) / 1e6 * Engine.time_scale
				t += dt
				if g.invuln > was:
					hits += 1
				was = g.invuln
				next -= dt
				if next <= 0.0:
					next = 0.12
					_bomb_bot(g, id == "dig_out")
				if (g._laser > 2.8 or g._nuke > 1.6) and not shot_big:
					shot_big = true
					await shot("%s_%d_big" % [id, i])
				check(is_finite(g.pos.x) and is_finite(g.pos.y), "player position blew up")
				if frames == 400:
					await shot("%s_%d_b" % [id, i])
			Engine.time_scale = 1.0
			print("  %s seed %d: %s at %.0fs, %d hits, score %d, terrain left %d%%, depth %d/%d, cpu avg %.2f worst %.1f ms, %d of %d frames over 6ms" % [id, 100 + i, "ended" if g.over else "timeout", g.clock, hits, g.score, 100.0 * _solid(g) / solid0, g.pos.y - g.start_y, g.goal.y - g.start_y, spent / frames, worst, slow, frames])
			await shot("%s_%d_c" % [id, i])
			await wait(2.2)
			for c in g.get_children():
				if c is Sheet:
					c.close()
			g.over = false
			await wait(0.4)
		# really die, retry the same storm, then check both control schemes with real touches
		g.god = false
		g.load_puzzle(100, 3)
		await wait(1.2)
		var first: String = str(g.events) + str(g.field.px.size()) + str(hash(g.field.px))
		g._running = true
		for k in 3:
			g.invuln = 0.0
			g._hurt(1, Vector2.UP * 100.0)
		check(g.hearts == 0 and g.over, id + " dies")
		await wait(1.4)
		await shot(id + "_lose")
		_press_sheet(g, "Try again")
		await wait(1.2)
		check(not g.over and g.hearts == 3 and first == str(g.events) + str(g.field.px.size()) + str(hash(g.field.px)), id + " retry is the same storm")
		var x0: float = g.pos.x
		_btn(Vector2(400, 900), true)
		_move(Vector2(300, 960))
		await wait(0.15)
		await shot(id + "_aim")
		_btn(Vector2(300, 960), false)
		await wait(0.2)
		check(g.vel.length() > 60.0 and g.pos.x > x0 + 5.0, id + " fling")
		await wait(1.0)
		Save.thumb = true
		x0 = g.pos.x
		_btn(Vector2(400, 900), true)
		_move(Vector2(330, 900))
		await wait(0.3)
		check(g.pos.x < x0 - 8.0 or g._wall_t < 0.2, id + " thumb run")
		g._ground_t = 0.0
		_move(Vector2(330, 840))
		await wait(0.05)
		check(g.vel.y < -200.0, id + " thumb jump")
		_btn(Vector2(330, 840), false)
		Save.thumb = false
		app._back()
		await wait(1.6)
	finished = true


## Plays like a decent person: back off from what's about to blow, hide from the big
## ones, otherwise drift toward the goal (or the middle).
func _bomb_bot(g: Variant, dig: bool) -> void:
	if not g._can_fling():
		return
	var away := Vector2.ZERO
	for b: Variant in g.bombs:
		var d: Vector2 = g.pos - b.p
		var rad: float = g._radius(b.type) + 60.0
		if d.length() < rad and (b.fuse < 0.7 or b.fuse < 0.0 and d.length() < 90.0):
			away += d.normalized() * (rad / maxf(20.0, d.length()))
	if away != Vector2.ZERO:
		g.bot = (away.normalized() + Vector2(0, -0.7)).normalized() * 620.0
		return
	if g._ground_t > 0.1:
		return
	if dig:
		var dx: float = g.goal.x - g.pos.x
		if randf() < 0.35:
			g.bot = Vector2(signf(dx) * randf_range(0.2, 1.0) if randf() < 0.75 else -signf(dx), -0.6).normalized() * randf_range(260, 520)
	elif g._laser < 0.0 and g._nuke < 0.0 and randf() < 0.25:
		g.bot = Vector2(clampf((360.0 - g.pos.x) / 200.0, -1, 1) + randf_range(-0.6, 0.6), -1.0).normalized() * randf_range(400, 760)


func _solid(g: Variant) -> int:
	var n := 0
	for c in g.field.count:
		n += c
	return n


func _save_trip() -> void:
	if FileAccess.file_exists(Save.PATH) or DirAccess.dir_exists_absolute(Save.HISTORY_DIR):
		print("  real save present, skipped")
		finished = true
		return
	Save.persist = true
	Save.begin("lilypad", 12345, 7)
	Save.complete("lilypad", 12345, 7, 61)
	Save.begin("lilypad", 222, 2)
	Save.set_diff("lilypad", 9)
	for v: String in ["solved", "diffs", "current", "_hist"]:
		Save.set(v, {})
	Save.marbles = []
	Save._ready()
	check(Save.solved_count("lilypad") == 1 and Save.marbles == [0] and Save.diff_of("lilypad") == 9, "cfg round trip")
	var row := Save.find("lilypad", 12345, 7)
	check(row.size() == 8 and row[Save.H_BEST] == 61 and row[Save.H_SOLVED] == 1, "history round trip")
	check(Save.unfinished("lilypad") == [222, 2, 0], "resume round trip")
	var rows: Array = Save.history("lilypad")
	for i in Save.HISTORY_MAX + 50:
		rows.append([i + 1000, 1, 1, 0, 0, 1, 1, 0])
	var t := Time.get_ticks_msec()
	Save.begin("lilypad", 99, 1)
	print("  full history write: %d ms" % (Time.get_ticks_msec() - t))
	check(rows.size() == Save.HISTORY_MAX and not Save.find("lilypad", 12345, 7).is_empty(), "trim keeps solved")
	DirAccess.remove_absolute(Save.PATH)
	DirAccess.remove_absolute(Save.HISTORY_DIR + "/lilypad.dat")
	DirAccess.remove_absolute(Save.HISTORY_DIR)
	finished = true


## Brain against brain on every map. Checks that battles end, nobody gets lost, and a save
## taken mid-battle comes back the same.
func _feud(args: PackedStringArray) -> void:
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(0.5)
	app.open_game("fuse_feud", Vector2(300, 300))
	await wait(1.6)
	var g: Variant = app.current
	var list := g._options() as Array[Dictionary]
	var runs := int(args[0]) if args.size() > 0 else 8
	for i in runs:
		var d: int = [3, 5, 8, 10, 1, 6, 9, 4][i % 8]
		var o := Rules.put(list, 0, 3, 1 + i % 4)
		if i % 3 == 2:
			o = Rules.put(list, o, 4, 1 + i % 3)
		while g.over and g._generating:
			await wait(0.05)
		for c in g.get_children():
			if c is Sheet:
				c.queue_free()
		g.paused = false
		g.auto = true
		g.quiet = true
		g.warp = 12
		var t0 := Time.get_ticks_msec()
		g.load_puzzle(900 + i * 31, d, o)
		while g._generating:
			await get_tree().process_frame
		var made := Time.get_ticks_msec() - t0
		var us: Array = g.units
		check(us.size() == g.p.blobs + g.p.bots, "spawns %d" % us.size())
		var zap := {"phase": -1, "t": 0}
		var worst := 0.0
		t0 = Time.get_ticks_msec()
		var saved := false
		while not g.over and Time.get_ticks_msec() - t0 < 90000:
			await get_tree().process_frame
			worst = maxf(worst, g.get_process_delta_time())
			if g.turns == 5 and not saved and g.phase == g.THINK and not g._snap.is_empty():
				saved = true
				var s: Dictionary = g._state()
				var bytes: int = (s.px as PackedByteArray).size()
				var back: PackedByteArray = (s.px as PackedByteArray).decompress(g.field.px.size(), FileAccess.COMPRESSION_ZSTD)
				check(back == g._snap.px, "save round trip")
				print("    save is %d KB" % (bytes / 1024))
		var a: int = g.alive(0).size()
		var b: int = g.alive(1).size()
		print("  d%d %s %s: %d v %d after %d rounds, %.1fs (made in %d ms, worst frame %d ms)" % [d, FeudMap.NAMES[i % 4], g.world, a, b, g.rounds, (Time.get_ticks_msec() - t0) / 1000.0, made, worst * 1000])
		check(g.over, "battle never ended: phase %d busy %.1f quiet %.2f lava %.0f/%.0f pieces %d shots %d" % [g.phase, g._busy_t, g._quiet, g.lava, g._lava_to, g.pieces.size(), g.shots.size()])
		await wait(0.2)
	finished = true


func _finger(i: int, p: Vector2, down: Variant) -> void:
	var e: InputEvent
	if down == null:
		e = InputEventScreenDrag.new()
	else:
		e = InputEventScreenTouch.new()
		e.pressed = down
	e.index = i
	e.position = p
	get_viewport().push_input(e, true)


func _feud_ui() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(1.5)
	var card := _card("fuse_feud")
	await wait(0.3)
	await shot("ff_home")
	tap(card.get_global_rect().get_center())
	await wait(1.1)
	await shot("ff_start")
	_press_sheet(app.current, "Options")
	await wait(1.0)
	await shot("ff_options")
	var sh: Sheet = app.current.open_sheet()
	var row: ChoiceRow = null
	for c in sh.card.get_children():
		if c is ScrollContainer:
			row = c.get_child(0).get_child(1)
	var rr := row.get_global_rect()
	tap(rr.position + Vector2(rr.size.x * 0.25, 70)) # Robots: 1
	await wait(0.6)
	check(Rules.unpack(load("res://games/feud/feud.gd").new()._options(), Save.opts_of("fuse_feud")) == {"bots": 1}, "option picked")
	await shot("ff_options2")
	_press_sheet(app.current, "Done")
	await wait(0.7)
	await shot("ff_start2")
	_press_sheet(app.current, "Play")
	await wait(1.2)
	var g: Variant = app.current
	while not g.my_go():
		await wait(0.1)
	check(g.alive(1).size() == 1, "one robot")
	await wait(1.6)
	await shot("ff_turn")
	# hop
	g.pick_tool(1)
	var at: Vector2 = g.to_screen(g.active.p)
	_move(at)
	_btn(at, true)
	for k in 8:
		_move(at + Vector2(-9, 13) * k)
		await wait(0.02)
	await shot("ff_aim")
	var tr: Rect2 = Rect2(g._tray.global_position + g._tile(0).position, g._tile(0).size)
	_btn(at + Vector2(-63, 91), false)
	await wait(0.3)
	check(not g.shots.is_empty() or g.phase == g.RESOLVE, "drag throws")
	await wait(0.5)
	await shot("ff_fly")
	while not g.my_go() and not g.over:
		if g.phase == g.THINK and g._bot_kind >= 0:
			await shot("ff_bot")
		await wait(0.2)
	await wait(1.0)
	# hop by tile + drag
	tap(tr.get_center())
	await wait(0.2)
	check(g.tool == 0, "tray picks hop")
	at = g.to_screen(g.active.p)
	_btn(at, true)
	for k in 6:
		_move(at + Vector2(-10, 20) * k)
		await wait(0.02)
	await shot("ff_hop")
	_btn(at + Vector2(-50, 100), false)
	await wait(0.15)
	check(g.phase == g.HOPPING and g.hops == g.hops_max - 1, "drag hops")
	while not g.my_go():
		await wait(0.1)
	# pan, pinch, minimap
	var c0: Vector2 = g._c
	_btn(Vector2(200, 500), true)
	for k in 8:
		_move(Vector2(200 + k * 12, 500))
	_btn(Vector2(290, 500), false)
	await wait(0.1)
	check(g._free and g._c.x < c0.x - 20.0 or g._c.x <= g._view().size.x / g._zoom * 0.5, "pan %s %s" % [c0, g._c])
	var z0: float = g._zoom
	_finger(0, Vector2(250, 500), true)
	_finger(1, Vector2(450, 500), true)
	for k in 6:
		_finger(0, Vector2(250 + k * 12, 500), null)
		_finger(1, Vector2(450 - k * 12, 500), null)
	_finger(0, Vector2(310, 500), false)
	_finger(1, Vector2(390, 500), false)
	await wait(0.3)
	check(g._zoom < z0 * 0.8 or g._zoom <= g._zoom_min() * 1.15, "pinch %.2f -> %.2f (to %.2f min %.2f) free %s fingers %s g %d" % [z0, g._zoom, g._zoom_to, g._zoom_min(), g._free, g._fingers, g._gesture])
	check(g._gesture == g.NONE, "pinch lets go")
	await shot("ff_out")
	tap(g._map.get_global_rect().position + g._map.size * Vector2(0.8, 0.5))
	await wait(0.4)
	await shot("ff_map")
	tap(g._find.get_global_rect().get_center())
	await wait(0.8)
	# nuke
	g.pick_tool(8)
	await wait(0.2)
	tap(Vector2(360, 620))
	await wait(0.4)
	check(g._fire.visible, "fire button")
	await shot("ff_mark")
	# leave and come back
	var was := [g.hops, g.rounds, g.units.map(func(u: Variant) -> float: return u.hp)]
	var px: PackedByteArray = g.field.px.duplicate()
	app._back()
	await wait(1.6)
	app.open_game("fuse_feud", Vector2(300, 300))
	await wait(1.4)
	g = app.current
	while not g.my_go():
		await wait(0.1)
	check([g.hops, g.rounds, g.units.map(func(u: Variant) -> float: return u.hp)] == was, "continue keeps the battle")
	check(g.field.px == px, "continue keeps the craters")
	await wait(0.8)
	await shot("ff_back")
	g.use(8, g.alive(1)[0].p)
	await wait(1.7)
	await shot("ff_nuke")
	while not g.my_go() and not g.over:
		await wait(0.1)
	if not g.over:
		for u: Variant in g.alive(1):
			g.ko(u)
		g._end_turn()
	await wait(3.0)
	await shot("ff_win")
	check(g.over, "battle over")
	# in-game options of another game
	app._back()
	await wait(1.6)
	app.open_game("sugar_loop", Vector2(300, 300))
	await wait(1.6)
	g = app.current
	while g.over:
		await wait(0.1)
	g.open_puzzle_sheet()
	await wait(0.9)
	await shot("opt_ingame")
	_press_sheet(g, "Options")
	await wait(0.9)
	await shot("opt_sugar")
	g.open_sheet().close()
	finished = true


## Every option of every game, one at a time, at a few difficulties: it loads, it describes
## itself, and its code survives a round trip.
func _opts() -> void:
	app = load("res://main.tscn").instantiate()
	add_child(app)
	app.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	await wait(0.5)
	for info in Games.LIST:
		while app.busy:
			await wait(0.05)
		app.open_game(info.id, Vector2(300, 300))
		await wait(1.4)
		var g: Variant = app.current
		while g._generating:
			await get_tree().process_frame
		var list := g._options() as Array[Dictionary]
		check(not list.is_empty(), info.id + " has no options")
		var tried := 0
		var slow := 0
		for i in list.size():
			for c in list[i].names.size():
				var o := Rules.put(list, 0, i, c)
				check(Rules.at(list, o, i) == c, "%s %s packs" % [info.id, list[i].key])
				var code := Puzzle.code(info.id, 5, 777, o)
				var back := Puzzle.parse(code.to_lower())
				check(not back.is_empty() and back.opts == o and back.seed == 777 and back.id == info.id, "code " + code)
				for d: int in ([2, 9] if c != list[i].def else [5]):
					var t := Time.get_ticks_msec()
					g.load_puzzle(4242 + i, d, o)
					while g._generating:
						await get_tree().process_frame
					slow = maxi(slow, Time.get_ticks_msec() - t)
					if Time.get_ticks_msec() - t > 2500:
						print("    slow: %s=%s d%d %d ms" % [list[i].key, list[i].names[c], d, Time.get_ticks_msec() - t])
					check(not (g._describe(d) as String).is_empty(), "%s describes" % info.id)
					check(g.opts == o and g.diff == d, "%s opts kept" % info.id)
					tried += 1
					if info.id == "sugar_loop":
						check(g.slots.size() > g.cap, "belt too short for %d" % g.cap)
						if list[i].key == "hidden" and c == 1:
							for j: Variant in g.jars:
								for cd: Variant in j.candies:
									check(not cd.wrapped, "still hidden")
					if info.id == "glow_jars":
						var was: PackedInt32Array = g.turns.duplicate()
						g.turns.fill(0)
						check(g._lit_set().size() == g.w * g.h, "glow unsolvable %s" % code)
						g.turns = was
					await get_tree().process_frame
		# all at once
		for k in 4:
			var o2 := 0
			for i in list.size():
				o2 = Rules.put(list, o2, i, randi() % list[i].names.size())
			g.load_puzzle(99 + k, 1 + randi() % 10, o2)
			while g._generating:
				await get_tree().process_frame
			await wait(0.1)
		print("  %s: %d rows, %d loads, slowest %d ms" % [info.id, list.size(), tried, slow])
		app.go_home()
		await wait(1.2)
	finished = true


# --- helpers -----------------------------------------------------------------

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % file)


func _btn(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	get_viewport().push_input(e, true)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(e, true)


func tap(p: Vector2) -> void:
	_move(p)
	_btn(p, true)
	_btn(p, false)


func drag(pts: Array) -> void:
	_btn(pts[0], true)
	for i in range(1, pts.size()):
		for k in 3:
			_move((pts[i - 1] as Vector2).lerp(pts[i], (k + 1) / 3.0))
		await get_tree().process_frame
	_btn(pts[-1], false)
