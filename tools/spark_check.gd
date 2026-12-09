extends Node
## Headless checks for Spark Works.
## godot --headless --path . res://tools/spark_check.tscn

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
	for d in range(1, 11):
		var t0 := Time.get_ticks_msec()
		var bulbs := 0
		var spare := 0
		var rel := 0
		var sols := 0
		var tries := 0
		var nodes := 0
		var short := 0
		var open := 0
		for sd in 8:
			var g: Dictionary = await SparkBoard.make(d, Puzzle.rng("spark_works", d, sd))
			var b: SparkBoard = g.board
			var zero := PackedInt32Array()
			zero.resize(b.w * b.h)
			var res := b.run(zero)
			check(res.solved, "d%d s%d solution doesn't work" % [d, sd])
			check(not b.run(g.turns).solved, "d%d s%d starts solved" % [d, sd])
			var g2: Dictionary = await SparkBoard.make(d, Puzzle.rng("spark_works", d, sd))
			check(g2.turns == g.turns and (g2.board as SparkBoard).mask == b.mask, "d%d not repeatable" % d)
			tries += g.tries
			var sv := b.solve(g.turns, 6, 200000)
			check(not sv.solutions.is_empty() or not sv.complete, "d%d s%d solver found nothing" % [d, sd])
			sols += sv.solutions.size()
			nodes += sv.nodes
			if not sv.complete:
				open += 1
			for f: Array in sv.solutions:
				if SparkBoard.bits(f[0]) < b.relays:
					short += 1
					break
			bulbs += res.bulbs
			rel += b.relays
			for c in b.w * b.h:
				if b.stage[c] == -1:
					spare += 1
			if sd == 0 and d in [3, 8]:
				_print(b)
		print("d%d  %dms  relays~%.1f bulbs~%.1f spare~%.1f | solutions~%.1f (cap 6) nodes~%d unfinished %d, fewer relays work %d/8, tries~%.1f" % [d, (Time.get_ticks_msec() - t0) / 8, rel / 8.0, bulbs / 8.0, spare / 8.0, sols / 8.0, nodes / 8, open, short, tries / 8.0])
	await _play_all()
	print("SPARK %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _print(b: SparkBoard) -> void:
	var glyph := {1: "╵", 2: "╶", 4: "╷", 8: "╴", 5: "│", 10: "─", 3: "└", 6: "┌", 12: "┐", 9: "┘", 7: "├", 14: "┬", 13: "┤", 11: "┴", 15: "┼"}
	for y in b.h:
		var s := "   "
		for x in b.w:
			var c := y * b.w + x
			var ch: String = glyph.get(b.mask[c], "·")
			match b.kind[c]:
				SparkBoard.BATT: ch = "B"
				SparkBoard.BULB: ch = "o"
				SparkBoard.COIL: ch = str(b.col[c]) if b.stage[c] != -2 else "t"
				SparkBoard.GATE: ch = ("n" if b.nc[c] else "g") if b.stage[c] != -1 else "?"
			s += ch + ("=" if b.stage[c] >= 0 or b.stage[c] == -2 else " ")
		print(s)


## Through the real scene: hints alone must finish it, and saving mid-way must come back the same.
func _play_all() -> void:
	Save.persist = false
	Save.solved = {}
	Save.diffs = {}
	Save.current = {}
	Save.tables = {}
	Save.best = {}
	Save._hist = {}
	Save.marbles = []
	var info := Games.by_id("spark_works")
	for d: int in [1, 5, 10]:
		var g: GameScreen = (load(info.scene) as PackedScene).instantiate()
		g.info = info
		g.seed_value = 500 + d
		g.diff = d
		add_child(g)
		g.size = Vector2(720, 1280)
		await get_tree().create_timer(0.2).timeout
		while g._generating:
			await get_tree().process_frame
		await get_tree().create_timer(0.5).timeout
		check(not g.over, "d%d starts over" % d)
		g.turn(g.b.batt, 1) # bolted down: nothing happens
		var st: Variant = g._state()
		check(st is Array and st[0] == g.turns, "d%d state" % d)
		g.hints_ok = true
		for k in 200:
			g._on_hint()
			if g.over:
				break
		await get_tree().create_timer(0.3).timeout
		check(g.over, "d%d hints didn't finish it" % d)
		var used := g.hints
		g.queue_free()
		await get_tree().process_frame
		print("  played d%d, %d hints" % [d, used])


## Windowed only: pictures mid-play, saved into `dir`.
func _shots(dir: String) -> void:
	Save.persist = false
	Save.tables = {}
	var info := Games.by_id("spark_works")
	for d: int in [3, 8]:
		var g: GameScreen = (load(info.scene) as PackedScene).instantiate()
		g.info = info
		g.seed_value = 77
		g.diff = d
		var bg := ColorRect.new()
		bg.color = info.bg
		bg.size = Vector2(720, 1280)
		add_child(bg)
		add_child(g)
		g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await get_tree().create_timer(1.0).timeout
		while g._generating:
			await get_tree().process_frame
		g.hints_ok = true
		for k in 6:
			g._on_hint()
		await get_tree().create_timer(2.5).timeout
		get_viewport().get_texture().get_image().save_png(dir.path_join("spark_d%d.png" % d))
		g.hints_ok = true
		for k in 200:
			g._on_hint()
			if g.over:
				break
		await get_tree().create_timer(1.2).timeout
		get_viewport().get_texture().get_image().save_png(dir.path_join("spark_d%d_run.png" % d))
		g.queue_free()
		bg.queue_free()
		await get_tree().process_frame
