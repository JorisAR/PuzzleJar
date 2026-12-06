class_name FeudMap
## Seeded battlefields for Fuse Feud, built on Hold Out's destructible terrain.
## Every map floats in lava; metal never breaks and holds the rest up.

const M := CrumbleField.Mat
const NAMES := ["Hills", "Islands", "Cavern", "Forts"]
const SIZES := [Vector2(1440, 1040), Vector2(1920, 1200), Vector2(2480, 1360)]


## {field, spots (unit spawns, left to right), barrels}
static func build(kind: int, size: Vector2, barrels: int, rng: RandomNumberGenerator, host: GameScreen) -> Dictionary:
	var f := CrumbleField.new(size)
	match kind:
		0: await _hills(f, size, rng, host)
		1: await _islands(f, size, rng, host)
		2: await _cavern(f, size, rng, host)
		3: await _forts(f, size, rng, host)
	# recount in strips so a phone never hitches
	var clock := Time.get_ticks_msec()
	for y in range(0, f.h, 24):
		f._touch(Rect2i(0, y, f.w, mini(24, f.h - y)))
		clock = await host.breathe(clock)
	for group in f.find_loose(): # anything a cave cut free goes before we start
		f.extract(group)
	f.loose = false
	return {"field": f, "spots": _spots(f, size), "barrels": _barrels(f, size, barrels, rng)}


static func lava_of(size: Vector2) -> float:
	return size.y - 84.0


# --- building blocks ---------------------------------------------------------

## Fill everything below `top` (one height per column), dirt over stone. `cut` fills above instead.
static func _land(f: CrumbleField, top: PackedFloat32Array, rock: PackedFloat32Array, host: GameScreen, hang := false) -> void:
	var clock := Time.get_ticks_msec()
	for ix in f.w:
		var t := top[ix]
		var a := top[maxi(0, ix - 2)]
		var b := top[mini(f.w - 1, ix + 2)]
		var lean := 1.0 / sqrt(1.0 + pow((b - a) / (CrumbleField.CELL * 4.0), 2.0))
		var y0 := 0 if hang else maxi(0, floori((t - 34.0 / lean) / CrumbleField.CELL))
		var y1 := mini(f.h, ceili((t + 34.0 / lean) / CrumbleField.CELL)) if hang else f.h
		var o := (y0 * f.w + ix) * 4
		for iy in range(y0, y1):
			var y := (iy + 0.5) * CrumbleField.CELL
			var s := (t - y if hang else y - t) * lean
			var v := 128.0 + s * CrumbleField.K
			if v > f.px[o]:
				f.px[o] = clampi(int(v), 0, 255)
				f.px[o + 1] = M.STONE if (y < rock[ix] if hang else y > rock[ix]) else M.DIRT
			o += f.w * 4
		if ix % 12 == 0:
			clock = await host.breathe(clock)


static func _wave(rng: RandomNumberGenerator, n: int, amps: Array, lens: Array) -> PackedFloat32Array:
	var ph: Array[float] = []
	for i in amps.size():
		ph.append(rng.randf() * TAU)
	var out := PackedFloat32Array()
	out.resize(n)
	for ix in n:
		var x := ix * CrumbleField.CELL
		var y := 0.0
		for i in amps.size():
			y += sin(x / float(lens[i]) * TAU + ph[i]) * float(amps[i])
		out[ix] = y
	return out


static func _island(f: CrumbleField, c: Vector2, sz: Vector2, m: int) -> void:
	f.box(Rect2(c - sz * 0.5, sz), m, minf(sz.x, sz.y) * 0.42)
	if sz.x > 150.0: # a lumpy belly
		f.box(Rect2(c.x - sz.x * 0.3, c.y, sz.x * 0.6, sz.y * 0.95), M.STONE if m == M.DIRT else m, sz.y * 0.4)
	f.disc(c, 15.0, M.METAL)


static func _bedrock(f: CrumbleField, size: Vector2, x0: float, x1: float) -> void:
	f.box(Rect2(x0, lava_of(size) + 6.0, x1 - x0, 140), M.METAL, 8)


static func _caves(f: CrumbleField, n: int, area: Rect2, rng: RandomNumberGenerator) -> void:
	for i in n:
		var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		for k in rng.randi_range(2, 4): # a short worm of overlapping holes
			f.disc(p, rng.randf_range(42, 66), M.DIRT, true)
			p += Vector2(rng.randf_range(-64, 64), rng.randf_range(-26, 34))


# --- the maps ----------------------------------------------------------------

static func _hills(f: CrumbleField, size: Vector2, rng: RandomNumberGenerator, host: GameScreen) -> void:
	var lava := lava_of(size)
	var top := _wave(rng, f.w, [92, 54, 20], [size.x * 0.62, 430, 150])
	var base := size.y * 0.6
	# one or two chasms down to the lava
	var gaps: Array[float] = [size.x * rng.randf_range(0.42, 0.58)]
	if size.x > 1800.0:
		gaps = [size.x * rng.randf_range(0.28, 0.36), size.x * rng.randf_range(0.64, 0.72)]
	var rock := PackedFloat32Array()
	rock.resize(f.w)
	var seam := _wave(rng, f.w, [40, 18], [520, 190])
	for ix in f.w:
		var x := ix * CrumbleField.CELL
		var edge := minf(x, size.x - x)
		var y := base + top[ix]
		y = lerpf(size.y + 60.0, y, smoothstep(0.0, 150.0, edge))
		for g in gaps:
			y = lerpf(size.y + 40.0, y, smoothstep(26.0, 105.0, absf(x - g)))
		top[ix] = maxf(y, 300.0)
		rock[ix] = base + 150.0 + seam[ix]
	await _land(f, top, rock, host)
	_caves(f, int(size.x / 260.0), Rect2(180, base + 40, size.x - 360, lava - base - 110), rng)
	for i in int(size.x / 420.0): # slick and tough patches
		var m: int = [M.ICE, M.STONE, M.WOOD][rng.randi_range(0, 2)]
		var x := rng.randf_range(180, size.x - 340)
		f.box(Rect2(x, top[int(x / 4.0)] + rng.randf_range(40, 130), rng.randf_range(120, 190), 46), m, 16)
	_bedrock(f, size, 90, size.x - 90)
	for g in gaps: # rope-bridge planks, resting on both banks
		var yl := top[clampi(int((g - 118.0) / 4.0), 0, f.w - 1)]
		var yr := top[clampi(int((g + 118.0) / 4.0), 0, f.w - 1)]
		f.box(Rect2(g - 150, maxf(yl, yr) - 6, 300, 26), M.WOOD, 6)
	for i in int(size.x / 480.0):
		var c := Vector2(size.x * (i + 0.5) / int(size.x / 480.0) + rng.randf_range(-90, 90), base - rng.randf_range(230, 330))
		_island(f, c, Vector2(rng.randf_range(150, 230), rng.randf_range(54, 72)), [M.DIRT, M.STONE, M.WOOD, M.ICE][rng.randi_range(0, 3)])
	await host.breathe(0)


static func _islands(f: CrumbleField, size: Vector2, rng: RandomNumberGenerator, host: GameScreen) -> void:
	var rows := 4 if size.y < 1300.0 else 5
	for r in rows:
		var y := lerpf(330.0, lava_of(size) - 120.0, r / float(rows - 1))
		var n := int(size.x / 400.0) + (1 if r % 2 == 1 else 0)
		var prev := Vector2.INF
		for k in n:
			var c := Vector2(size.x * (k + 0.5) / n + rng.randf_range(-60, 60), y + rng.randf_range(-42, 42))
			c.x = clampf(c.x, 130, size.x - 130)
			var sz := Vector2(rng.randf_range(170, 300), rng.randf_range(64, 112))
			_island(f, c, sz, [M.DIRT, M.DIRT, M.STONE, M.ICE, M.WOOD][rng.randi_range(0, 4)])
			if prev != Vector2.INF and rng.randf() < 0.42: # a plank across
				var a := prev + Vector2(0, -30)
				var b := c + Vector2(0, -30)
				if absf(a.y - b.y) < 50.0:
					f.box(Rect2(a.x, minf(a.y, b.y) + 8, b.x - a.x, 22), M.WOOD, 6)
			prev = c
		await host.breathe(0)
	for i in 3:
		var x := size.x * (i + 0.5) / 3.0 + rng.randf_range(-80, 80)
		f.box(Rect2(x - 80, lava_of(size) - 40, 160, 200), M.METAL, 18)


static func _cavern(f: CrumbleField, size: Vector2, rng: RandomNumberGenerator, host: GameScreen) -> void:
	var lava := lava_of(size)
	var low := _wave(rng, f.w, [84, 46, 16], [700, 360, 120])
	var high := _wave(rng, f.w, [66, 40, 14], [620, 300, 110])
	var rock := PackedFloat32Array()
	var roof := PackedFloat32Array()
	rock.resize(f.w)
	roof.resize(f.w)
	var lake := size.x * rng.randf_range(0.44, 0.56)
	for ix in f.w:
		var x := ix * CrumbleField.CELL
		low[ix] += size.y * 0.72
		low[ix] = lerpf(size.y + 40.0, low[ix], smoothstep(50.0, 150.0, absf(x - lake)))
		high[ix] = size.y * 0.16 + high[ix]
		high[ix] -= 150.0 * (1.0 - smoothstep(0.0, 210.0, absf(x - lake))) # a skylight over the lake
		rock[ix] = low[ix] + 120.0
		roof[ix] = high[ix] - 90.0
	await _land(f, low, rock, host)
	await _land(f, high, roof, host, true)
	# walls, floor and ceiling hold
	f.box(Rect2(-60, -60, 76, size.y + 120), M.METAL, 8)
	f.box(Rect2(size.x - 16, -60, 76, size.y + 120), M.METAL, 8)
	f.box(Rect2(-60, -60, size.x + 120, 76), M.METAL, 8)
	_bedrock(f, size, 0, size.x)
	for i in int(size.x / 520.0): # pillars
		var x := rng.randf_range(220, size.x - 220)
		if absf(x - lake) < 200.0:
			continue
		f.box(Rect2(x - 26, high[int(x / 4.0)] - 20, 52, low[int(x / 4.0)] - high[int(x / 4.0)] + 50), M.STONE if i % 2 == 0 else M.ICE, 16)
	for i in int(size.x / 300.0): # ledges
		_island(f, Vector2(rng.randf_range(160, size.x - 160), rng.randf_range(size.y * 0.34, size.y * 0.58)),
			Vector2(rng.randf_range(130, 220), rng.randf_range(46, 64)), [M.DIRT, M.STONE, M.WOOD][rng.randi_range(0, 2)])
	_caves(f, int(size.x / 420.0), Rect2(150, size.y * 0.78, size.x - 300, lava - size.y * 0.78 - 60), rng)
	await host.breathe(0)


static func _forts(f: CrumbleField, size: Vector2, rng: RandomNumberGenerator, host: GameScreen) -> void:
	var top := _wave(rng, f.w, [44, 26], [560, 240])
	var base := size.y * 0.74
	var rock := PackedFloat32Array()
	rock.resize(f.w)
	for ix in f.w:
		var x := ix * CrumbleField.CELL
		var edge := minf(x, size.x - x)
		var mid := absf(x - size.x * 0.5)
		top[ix] = base + top[ix] * smoothstep(200.0, 500.0, edge)
		top[ix] = lerpf(size.y + 50.0, top[ix], smoothstep(10.0, 110.0, edge))
		top[ix] = lerpf(size.y + 50.0, top[ix], smoothstep(60.0, 190.0, mid))
		rock[ix] = base + 120.0
	await _land(f, top, rock, host)
	_bedrock(f, size, 70, size.x * 0.5 - 110)
	_bedrock(f, size, size.x * 0.5 + 110, size.x - 70)
	for side: float in [-1.0, 1.0]:
		var cx := size.x * 0.5 + side * size.x * 0.31
		var floors := 3 if size.y < 1300.0 else 4
		var width := 330.0
		var y := base + 14.0
		for i in floors:
			var fh := rng.randf_range(116, 134)
			var wall: int = M.STONE if i % 2 == 0 else M.WOOD
			f.box(Rect2(cx - width * 0.5, y - fh, 40, fh + 10), wall, 6)
			f.box(Rect2(cx + width * 0.5 - 40, y - fh, 40, fh + 10), wall, 6)
			# a door on one side, a window on the other
			f.box(Rect2(cx + side * -width * 0.5 - 36, y - 74, 72, 62), M.DIRT, 18, true)
			f.box(Rect2(cx + side * width * 0.5 - 36, y - fh + 26, 72, 44), M.DIRT, 14, true)
			f.box(Rect2(cx - width * 0.5 - 12, y - fh - 10, width + 24, 34), M.WOOD if wall == M.STONE else M.STONE, 8)
			y -= fh
			width -= rng.randf_range(34, 62)
		f.box(Rect2(cx - 20, y - 58, 40, 60), M.STONE, 6)
		await host.breathe(0)
	# a fought-over middle
	for i in 3:
		var c := Vector2(size.x * 0.5 + (i - 1) * rng.randf_range(130, 190), base - 40.0 - (i % 2) * 190.0 - rng.randf_range(0, 60))
		_island(f, c, Vector2(rng.randf_range(130, 190), 62), [M.ICE, M.DIRT, M.STONE][i])
	_caves(f, int(size.x / 420.0), Rect2(170, base + 50, size.x * 0.28, 70), rng)
	_caves(f, int(size.x / 420.0), Rect2(size.x * 0.72 - 170, base + 50, size.x * 0.28, 70), rng)


# --- places to stand ---------------------------------------------------------

## Every comfortable ledge, left to right: solid below, room above, not at the lava's edge.
static func _spots(f: CrumbleField, size: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var lava := lava_of(size)
	var x := 110.0
	while x < size.x - 110.0:
		var y := 120.0
		while y < lava - 70.0:
			y = f.surface_below(Vector2(x, y), 6.0)
			if y > lava - 70.0:
				break
			var p := Vector2(x, y - 25.0)
			var flat := absf(f.surface_below(Vector2(x - 26, y - 60.0), 4.0) - f.surface_below(Vector2(x + 26, y - 60.0), 4.0)) < 44.0
			if flat and f.depth(p) < -14.0 and f.depth(p - Vector2(0, 44)) < -20.0 and f.depth(p - Vector2(0, 90)) < -6.0 and y > 150.0:
				out.append(p)
			while y < lava and f.depth(Vector2(x, y)) > -6.0: # on through to the next gap
				y += 8.0
			y += 40.0
		x += 38.0
	return out


static func _barrels(f: CrumbleField, size: Vector2, n: int, rng: RandomNumberGenerator) -> Array[Vector2]:
	var spots := _spots(f, size)
	var out: Array[Vector2] = []
	for tries in n * 8:
		if out.size() >= n or spots.is_empty():
			break
		var p := spots[rng.randi_range(0, spots.size() - 1)]
		var ok := true
		for q in out:
			ok = ok and q.distance_to(p) > 220.0
		if ok:
			out.append(p)
	return out


## Deal spawn points: each team spread out, teams mixed but nobody right next to a foe.
static func deal(spots: Array[Vector2], counts: Array[int], rng: RandomNumberGenerator, barrels: Array[Vector2]) -> Array:
	var out: Array = [[], []]
	var total := counts[0] + counts[1]
	if spots.is_empty():
		return out
	var order: Array[int] = []
	for i in counts[0]:
		order.append(0)
	for i in counts[1]:
		order.append(1)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := order[i]
		order[i] = order[j]
		order[j] = t
	var used: Array[Vector2] = []
	for i in total:
		var best := spots[0]
		var best_s := -INF
		for tries in 26:
			var p := spots[rng.randi_range(0, spots.size() - 1)]
			var near := 1500.0
			for q in used:
				near = minf(near, q.distance_to(p))
			for q in barrels:
				near = minf(near, q.distance_to(p) * 2.0)
			# stay near this one's share of the map
			var want := (i + 0.5) / total * spots[-1].x
			var sc := minf(near, 320.0) - absf(p.x - want) * 0.35
			if sc > best_s:
				best_s = sc
				best = p
		used.append(best)
		out[order[i]].append(best)
	return out
