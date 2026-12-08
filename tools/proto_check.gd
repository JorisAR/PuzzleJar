extends Node
@warning_ignore_start("integer_division")
## Headless generator checks for Sticker Sheet, Lunchbox, Nibble, Glow Hive, Ant Picnic and Jam Spread.
## godot --headless --path . res://tools/proto_check.tscn

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	if OS.get_cmdline_user_args().has("shots"):
		await _shots(OS.get_cmdline_user_args()[-1])
		get_tree().quit()
		return
	for i in Pixels.ART.size():
		var a := Pixels.art(i)
		check(a.idx.size() == a.w * a.h and not a.idx.has(-1 - 100), "art %d" % i)
	for d in range(1, 11):
		var t0 := Time.get_ticks_msec()
		var giv := 0
		for sd in 6:
			var b: Dictionary = await Nono.make(d, Puzzle.rng("sticker_sheet", d, sd), "auto")
			var known := PackedInt32Array()
			known.resize(b.w * b.h)
			known.fill(-1)
			for c: int in b.givens:
				known[c] = b.sol[c]
			var got := Nono.solve(b.w, b.h, b.rows, b.cols, known)
			check(got == b.sol, "nono d%d s%d not line-solvable" % [d, sd])
			giv += b.givens.size()
			var b2: Dictionary = await Nono.make(d, Puzzle.rng("sticker_sheet", d, sd), "auto")
			check(b2.sol == b.sol, "nono not repeatable")
		var ms1 := Time.get_ticks_msec() - t0
		t0 = Time.get_ticks_msec()
		var pcs := 0
		for sd in 6:
			var L := LunchGen.make(d, Puzzle.rng("lunchbox", d, sd))
			var cover := {}
			var area := 0
			for p: Dictionary in L.pieces:
				pcs += 1
				if p.spare:
					continue
				for c: Vector2i in LunchGen.normal(p.base):
					var q: Vector2i = c + p.sol_at
					check(not cover.has(q), "lunch overlap")
					check(q.x >= 0 and q.y >= 0 and q.x < L.w and q.y < L.h and not L.holes.has(q.y * L.w + q.x), "lunch outside")
					cover[q] = true
					area += 1
			check(area == L.w * L.h - L.holes.size(), "lunch d%d s%d doesn't fill" % [d, sd])
		var ms2 := Time.get_ticks_msec() - t0
		t0 = Time.get_ticks_msec()
		var nb := 0
		for sd in 6:
			var g := NibbleGen.make(d, Puzzle.rng("nibble", d, sd))
			var sim := NibbleSim.make(g.w, g.h, g.idx, g.seats)
			# play the lanes in the generator's order
			var ptr := PackedInt32Array()
			ptr.resize(g.lanes.size())
			var order: Array = g.order
			var ok := true
			for i in order.size():
				var it: Array = order[i]
				var k: int = g.deal[i]
				if g.lanes[k][ptr[k]] != it:
					ok = false
					break
				ptr[k] += 1
				if sim.send(it[0], it[1]) < 0:
					ok = false
					break
				sim.settle()
			check(ok and sim.left == 0, "nibble d%d s%d order doesn't clear" % [d, sd])
			nb += order.size()
			var s0 := NibbleSim.make(g.w, g.h, g.idx, g.seats)
			var p0 := PackedInt32Array()
			p0.resize(g.lanes.size())
			check(not NibbleGen.solve(s0, g.lanes, p0, 4000).is_empty(), "nibble d%d s%d hint search found nothing" % [d, sd])
		var ms3 := Time.get_ticks_msec() - t0
		var glow: GDScript = load("res://games/glow_jars/glow_jars.gd")
		for sd in 4:
			var dm: Vector2i = glow.dims(d)
			var m: PackedInt32Array = glow.make_tree(dm.x, dm.y, 0, Puzzle.rng("glow_hive", d, sd), false, true)
			var ends := 0
			for x in m:
				ends += glow._bits(x)
			check(ends == 2 * (dm.x * dm.y - 1), "hive d%d not a tree" % d)
		print("d%d  nono %dms givens~%.1f | lunch %dms pieces~%.1f | nibble %dms nibblers~%.1f" % [d, ms1, giv / 6.0, ms2, pcs / 6.0, ms3, nb / 6.0])
	await _tactics()
	await _play_all()
	print("PROTO %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
	get_tree().quit(0 if fails == 0 else 1)


## Ant Picnic: the stored plan wins, sitting still doesn't, and seeds repeat.
## Jam Spread: boards are mirror-symmetric and bot-against-bot games finish.
func _tactics() -> void:
	for d in [1, 3, 5, 7, 9, 10]:
		var t0 := Time.get_ticks_msec()
		var rate := 0.0
		for sd in 3:
			var g: Dictionary = await AntGen.make(d, Puzzle.rng("ant_picnic", d, sd), {}, null)
			var s: AntSim = (g.sim as AntSim).clone()
			for turn: Array in g.plan:
				for st: Array in turn:
					s.do_step(st[0], st[1], st[2])
				s.end_turn()
			check(s.won(), "ant d%d s%d plan doesn't win" % [d, sd])
			if d >= 3:
				check(not AntGen.idle_wins(g.sim), "ant d%d s%d wins by resting" % [d, sd])
			var g2: Dictionary = await AntGen.make(d, Puzzle.rng("ant_picnic", d, sd), {}, null)
			check((g2.sim as AntSim).to_data().hash() == (g.sim as AntSim).to_data().hash(), "ant not repeatable")
			rate += float(g.rate)
		var ms1 := (Time.get_ticks_msec() - t0) / 6
		t0 = Time.get_ticks_msec()
		for sd in 3:
			var p := JamBoard.params(d)
			var r := Puzzle.rng("jam_spread", d, sd)
			var b := JamBoard.layout(p, r)
			for i in b.cells.size():
				var m := b.index_of(-b.cells[i])
				check(m >= 0 and b.val[m] == b.val[i] and b.own[m] == [0, 2, 1][b.own[i]], "jam d%d not symmetric" % d)
			var side := b.turn
			var n := 0
			while side != 0 and n < 200:
				b.play(await b.best(side, 1, 1.0, r, null), side)
				side = b.next_turn(side)
				n += 1
			check(b.done() and b.moves(1).is_empty(), "jam d%d game didn't end" % d)
		print("d%d  ants %dms casual~%.2f | jam %dms/game" % [d, ms1, rate / 3.0, (Time.get_ticks_msec() - t0) / 3])


## Solve one board of each new game through the real scene, the way a player would end up.
func _play_all() -> void:
	Save.persist = false
	Save.solved = {}
	Save.diffs = {}
	Save.current = {}
	Save.tables = {}
	Save.best = {}
	Save._hist = {}
	Save.marbles = []
	for id: String in ["sticker_sheet", "lunchbox", "nibble", "glow_hive"]:
		for d: int in [2, 6, 10]:
			var info := Games.by_id(id)
			var g: GameScreen = (load(info.scene) as PackedScene).instantiate()
			g.info = info
			g.seed_value = 1000 + d
			g.diff = d
			add_child(g)
			g.size = Vector2(720, 1280)
			await get_tree().create_timer(0.2).timeout
			while g._generating:
				await get_tree().process_frame
			check(not g.over, "%s d%d starts over" % [id, d])
			match id:
				"sticker_sheet":
					for i in g.w * g.h:
						if not g.locked.has(i):
							g.state[i] = 1 if g.sol[i] == 1 else 0
					g._check(true)
				"lunchbox":
					for k in 40:
						g.hints_ok = true
						g._on_hint()
						if g.over:
							break
				"nibble":
					g.bite = 0.002
					for k: int in g.gen.deal:
						# the deal is safe for a patient player: wait for the eating to stop
						for f in 600:
							if not g.sim.can_bite():
								break
							await get_tree().process_frame
						g._send(k)
						check(not g.sim.stuck() or g.sim.left == 0, "nibble stuck following the deal")
					for k in 300:
						await get_tree().process_frame
						if g.over:
							break
				"glow_hive":
					for i in g.tiles.size():
						if g.turns[i] != 0:
							g.turn(i, g.sides - g.turns[i])
			await get_tree().create_timer(0.5).timeout
			check(g.over, "%s d%d didn't end in a win" % [id, d])
			var st: Variant = g._state()
			g.queue_free()
			await get_tree().process_frame
			print("  played %s d%d ok (state %s)" % [id, d, type_string(typeof(st))])


## Windowed only: a picture of each new game mid-play, saved into `dir`.
func _shots(dir: String) -> void:
	Save.persist = false
	Save.tables = {}
	for id: String in ["sticker_sheet", "lunchbox", "nibble", "glow_hive"]:
		var info := Games.by_id(id)
		var g: GameScreen = (load(info.scene) as PackedScene).instantiate()
		g.info = info
		g.seed_value = 77
		g.diff = 7
		var bg := ColorRect.new()
		bg.color = info.bg
		bg.size = Vector2(720, 1280)
		add_child(bg)
		add_child(g)
		g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await get_tree().create_timer(1.2).timeout
		while g._generating:
			await get_tree().process_frame
		match id:
			"sticker_sheet":
				for i in g.w * g.h / 2:
					g.state[i] = 1 if g.sol[i] == 1 else 2
				g._check(false)
			"nibble":
				for k in 3:
					g._send(g.gen.deal[k])
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png(dir.path_join(id + ".png"))
		g.queue_free()
		bg.queue_free()
		await get_tree().process_frame
