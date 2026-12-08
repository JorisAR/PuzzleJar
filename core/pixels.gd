class_name Pixels
@warning_ignore_start("integer_division")
## Little pictures shared by Sticker Sheet and Nibble: a few hand-drawn treats, plus
## generated critters (lopsided blobs) and swirls (posterized noise).
##
## A picture is {w, h, idx: PackedInt32Array, colors: Array[Color], name}.
## idx is -1 for background, otherwise an index into colors.

const ART: Array[Dictionary] = [
	{"name": "Strawberry", "pal": {"r": "e8434f", "y": "ffe27a", "g": "3fbf6a"}, "rows": [
		"....g..g....",
		"...gggggg...",
		"..rrggggrr..",
		".rrrrggrrrr.",
		".ryrrrrrryr.",
		".rrrryrrrrr.",
		".rrrrrrryrr.",
		"..ryrrrrrr..",
		"..rrrryrrr..",
		"...rrrrrr...",
		"....rryr....",
		".....rr.....",
	]},
	{"name": "Cupcake", "pal": {"k": "6b3b22", "c": "d81e3a", "p": "ff9cc8", "w": "ffffff", "b": "e0a458", "o": "b07432"}, "rows": [
		"......k.....",
		".....cc.....",
		"....cccc....",
		"..pppppppp..",
		".pppwpppppp.",
		"ppppppppwppp",
		"pppppppppppp",
		".bbobbobbob.",
		".bbobbobbob.",
		"..bobbobbo..",
		"..bobbobbo..",
		"...bbbbbb...",
	]},
	{"name": "Mushroom", "pal": {"r": "e8434f", "w": "fff6ea", "s": "f3dcb4", "k": "3a2a3a"}, "rows": [
		"....rrrr....",
		"..rrwwrrrr..",
		".rrrwwrrwwr.",
		".rrrrrrrwwr.",
		"rrwwrrrrrrrr",
		"rrwwrrrwwrrr",
		"rrrrrrrwwrrr",
		"....ssss....",
		"...ssssss...",
		"...skssks...",
		"...ssssss...",
		"....ssss....",
	]},
	{"name": "Heart", "pal": {"r": "ef476f", "w": "ffd1dc", "d": "c22d55"}, "rows": [
		"..rrr..rrr..",
		".rrwrrrrrrr.",
		"rrwrrrrrrrrr",
		"rrrrrrrrrrrr",
		"rrrrrrrrrrdr",
		".rrrrrrrrdr.",
		"..rrrrrrdr..",
		"...rrrrrr...",
		"....rrrr....",
		".....rr.....",
	]},
	{"name": "Ice cream", "pal": {"p": "ff9cc8", "w": "ffffff", "y": "f5c26b", "o": "c98a3a"}, "rows": [
		"....pppp....",
		"...pppwpp...",
		"..pppppwpp..",
		"..pppppppp..",
		".pppppppppp.",
		".yyoyyoyyoy.",
		"..yoyyoyyo..",
		"..oyyoyyoy..",
		"...yyoyyo...",
		"....oyyo....",
		"....yoyy....",
		".....yy.....",
	]},
	{"name": "Cat", "pal": {"o": "ff9a3c", "k": "3a2a3a", "p": "ff8fa8"}, "rows": [
		"o..........o",
		"oo........oo",
		"ooo......ooo",
		"oooooooooooo",
		"oooooooooooo",
		"ookkooookkoo",
		"ookkooookkoo",
		"oooooppooooo",
		"oooookkooooo",
		".oooooooooo.",
		"..oooooooo..",
	]},
	{"name": "Fish", "pal": {"b": "4d9bff", "l": "a8dcff", "k": "2d2a4a"}, "rows": [
		"......bb....",
		".....bbbb...",
		"...bbbbbbb.b",
		"..bbbbbbbbbb",
		".bkbbbbbbbbb",
		"bbbblllbbbb.",
		".bblllllbbbb",
		"..bbbbbbbbbb",
		"...bbbbbbb.b",
		".....bbbb...",
		"......bb....",
	]},
	{"name": "Apple", "pal": {"r": "e8434f", "w": "ffc2c2", "k": "6b3b22", "g": "3fbf6a"}, "rows": [
		"......k.....",
		".....kgg....",
		"..rrrkrrr...",
		".rrrrrrrrrr.",
		"rrwrrrrrrrrr",
		"rwrrrrrrrrrr",
		"rrrrrrrrrrrr",
		"rrrrrrrrrrrr",
		".rrrrrrrrrr.",
		".rrrrrrrrrr.",
		"..rrrr.rrr..",
	]},
	{"name": "Chick", "pal": {"y": "ffd23f", "o": "ff8c2e", "k": "2d2a4a", "w": "fff1a8"}, "rows": [
		"....yyyy....",
		"...yyyyyy...",
		"...yykyyy...",
		"..ooyyyyy...",
		"...yyyyyy...",
		"....yyyyy...",
		"yy.yyyyyyyy.",
		"yyyyyywwyyyy",
		"yyyyyywwwyyy",
		".yyyyyyyyyy.",
		"..yyyyyyyy..",
		"....o..o....",
	]},
	{"name": "Watermelon", "pal": {"r": "ff5d6c", "k": "2d2a4a", "l": "c8f0a0", "g": "3a9c4a"}, "rows": [
		"rrrrrrrrrrrr",
		"rrkrrrrrkrrr",
		"lrrrrkrrrrrl",
		"glrrrrrrrrlg",
		".glrkrrkrlg.",
		"..glrrrrlg..",
		"...gllllg...",
		"....gggg....",
	]},
]


static func art(i: int) -> Dictionary:
	var a: Dictionary = ART[posmod(i, ART.size())]
	var rows: Array = a.rows
	var keys: Array = a.pal.keys()
	var colors: Array[Color] = []
	for k: String in keys:
		colors.append(Color(a.pal[k]))
	var w: int = (rows[0] as String).length()
	var idx := PackedInt32Array()
	for row: String in rows:
		assert(row.length() == w, "%s: ragged row" % a.name)
		for ch in row:
			idx.append(-1 if ch == "." else keys.find(ch))
	return {"w": w, "h": rows.size(), "idx": idx, "colors": colors, "name": a.name}


## A mirrored blob with eye holes, n wide and n tall. One body colour, darker rim, ink eyes.
static func critter(n: int, rng: RandomNumberGenerator) -> Dictionary:
	var on := PackedByteArray()
	on.resize(n * n)
	for attempt in 40:
		on.fill(0)
		# Start from a mirror image, then let the right half drift: perfectly mirrored
		# pictures give half the puzzle away.
		var half := ceili(n / 2.0)
		var drift := rng.randf_range(0.35, 0.6)
		for y in n:
			for x in half:
				var v := 1 if rng.randf() < 0.56 else 0
				on[y * n + x] = v
				var m := n - 1 - x
				if m != x:
					on[y * n + m] = (1 if rng.randf() < 0.56 else 0) if rng.randf() < drift else v
		# one smoothing pass
		var sm := on.duplicate()
		for y in n:
			for x in n:
				var c := 0
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var xx := x + dx
						var yy := y + dy
						if xx >= 0 and yy >= 0 and xx < n and yy < n:
							c += on[yy * n + xx]
				sm[y * n + x] = 1 if c >= 5 else 0
		on = _largest(sm, n, n)
		var cnt := on.count(1)
		var x0 := n
		var x1 := -1
		var y0 := n
		var y1 := -1
		for i in n * n:
			if on[i]:
				x0 = mini(x0, i % n)
				x1 = maxi(x1, i % n)
				y0 = mini(y0, i / n)
				y1 = maxi(y1, i / n)
		if cnt >= n * n * 0.36 and cnt <= n * n * 0.72 and x1 - x0 >= n - 2 and y1 - y0 >= n - 2:
			break
	var idx := PackedInt32Array()
	idx.resize(n * n)
	idx.fill(-1)
	var body := rng.randi_range(0, 5)
	var colors: Array[Color] = [Pal.CANDY[body], Pal.CANDY[body].darkened(0.28), Pal.INK]
	for i in n * n:
		if on[i]:
			var x := i % n
			var y := i / n
			var rim := x == 0 or y == 0 or x == n - 1 or y == n - 1 \
				or not on[i - 1] or not on[i + 1] or not on[i - n] or not on[i + n]
			idx[i] = 1 if rim else 0
	# eyes: two holes in the upper half with body all round them, not quite level
	var spots: Array[int] = []
	for y in range(1, maxi(2, n / 2 + 1)):
		for x in range(1, n - 1):
			var i := y * n + x
			if on[i] and on[i - 1] and on[i + 1] and on[i - n] and on[i + n]:
				spots.append(i)
	if not spots.is_empty():
		var a: int = spots[rng.randi_range(0, mini(spots.size(), n) - 1)]
		var eyes: Array[int] = [a]
		var far := spots.filter(func(j: int) -> bool: return absi(j % n - a % n) >= 2 and absi(j / n - a / n) <= 1)
		if not far.is_empty():
			eyes.append(far[rng.randi_range(0, far.size() - 1)])
		for i: int in eyes:
			on[i] = 0
			idx[i] = -2 # empty in the puzzle, painted ink on the sticker
	return {"w": n, "h": n, "idx": idx, "colors": colors, "name": "Critter"}


## Colour sets for swirls, outermost band first. Neighbouring bands differ in hue as
## well as lightness, so a nibbler's colour is easy to find in the picture.
const SWIRL_PALS: Array = [
	["ffd166", "ff9f43", "f2545b", "c44b8a", "7b4fc9", "3a3f9e"],
	["9be7d8", "3cc2b0", "2f9fd9", "4b6fe0", "6b4fd6", "2a2f6b"],
	["d4ec7a", "7fd16b", "3faa6a", "ffb84d", "e8574d", "8a3b2e"],
	["ffb3d1", "f27cb0", "c59bff", "8f7bff", "4fa3ff", "2a4f8f"],
	["ffe08a", "ffb067", "ff7f7f", "e05a8a", "9b4fb0", "4a3a8f"],
]


## Posterized noise laid over rings, so the bands nest: the outer colours wrap the inner
## ones and have to be eaten first. `levels` bands with roughly equal areas.
static func swirl(w: int, h: int, levels: int, rng: RandomNumberGenerator) -> Dictionary:
	var nz := FastNoiseLite.new()
	nz.seed = rng.randi()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = 1.7 / maxf(w, h)
	nz.fractal_octaves = 1
	var ctr := Vector2(w, h) * 0.5 + Vector2(rng.randf_range(-0.12, 0.12) * w, rng.randf_range(-0.12, 0.12) * h)
	var wob := rng.randf_range(0.28, 0.42)
	var vals := PackedFloat32Array()
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var edge := minf(minf(p.x, w - p.x), minf(p.y, h - p.y)) / (minf(w, h) * 0.5)
			var rad := 1.0 - clampf(p.distance_to(ctr) / (maxf(w, h) * 0.62), 0.0, 1.0)
			vals.append(edge * 0.55 + rad * 0.45 + nz.get_noise_2d(x, y) * wob)
	var sorted := vals.duplicate()
	sorted.sort()
	var cuts: Array[float] = []
	for k in range(1, levels):
		cuts.append(sorted[floori(sorted.size() * k / float(levels))])
	var idx := PackedInt32Array()
	for v in vals:
		var b := 0
		while b < cuts.size() and v >= cuts[b]:
			b += 1
		idx.append(b)
	var pal: Array = SWIRL_PALS[rng.randi_range(0, SWIRL_PALS.size() - 1)]
	var colors: Array[Color] = []
	for k in levels:
		var at := roundi(k * (pal.size() - 1) / float(maxi(1, levels - 1))) if levels < pal.size() else k
		colors.append(Color(pal[mini(at, pal.size() - 1)]))
	return {"w": w, "h": h, "idx": idx, "colors": colors, "name": "Swirl"}


static func _largest(on: PackedByteArray, w: int, h: int) -> PackedByteArray:
	var comp := PackedInt32Array()
	comp.resize(w * h)
	comp.fill(-1)
	var best := -1
	var best_n := 0
	var id := 0
	for s in w * h:
		if not on[s] or comp[s] >= 0:
			continue
		var todo: Array[int] = [s]
		comp[s] = id
		var cnt := 0
		while not todo.is_empty():
			var c: int = todo.pop_back()
			cnt += 1
			for nb in _nbrs(c, w, h):
				if on[nb] and comp[nb] < 0:
					comp[nb] = id
					todo.append(nb)
		if cnt > best_n:
			best_n = cnt
			best = id
		id += 1
	var out := PackedByteArray()
	out.resize(w * h)
	for i in w * h:
		out[i] = 1 if comp[i] == best and best >= 0 else 0
	return out


static func _nbrs(c: int, w: int, h: int) -> Array[int]:
	var out: Array[int] = []
	var x := c % w
	var y := c / w
	if x > 0: out.append(c - 1)
	if x < w - 1: out.append(c + 1)
	if y > 0: out.append(c - w)
	if y < h - 1: out.append(c + w)
	return out
