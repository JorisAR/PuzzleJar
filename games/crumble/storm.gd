class_name CrumbleStorm
## Seeded worlds and bomb schedules for Hold Out and Dig Out.

enum { POP, DART, DRILL, CLUSTER, BOUNCE, GUM, MINI, LASER, NUKE }

## radius of blast, body radius, fuse (seconds after first touch; 0 = on contact)
const DEF := {
	POP: {"blast": 72.0, "r": 16.0, "fuse": 1.5, "color": Color("3a3560"), "name": "Pop"},
	DART: {"blast": 46.0, "r": 11.0, "fuse": 0.0, "color": Color("ff5d73"), "name": "Dart"},
	DRILL: {"blast": 62.0, "r": 14.0, "fuse": 0.75, "color": Color("ffb52e"), "name": "Drill"},
	CLUSTER: {"blast": 54.0, "r": 18.0, "fuse": 1.0, "color": Color("9b5cf6"), "name": "Cluster"},
	BOUNCE: {"blast": 84.0, "r": 18.0, "fuse": 3.2, "color": Color("2bb8d6"), "name": "Bouncer"},
	GUM: {"blast": 58.0, "r": 15.0, "fuse": 0.0, "color": Color("ff8fc7"), "name": "Gum"},
	MINI: {"blast": 30.0, "r": 8.0, "fuse": 0.0, "color": Color("9b5cf6"), "name": "Mini"},
}

const W := 720.0
const SKIES := [
	[Color("2b2350"), Color("a8527f"), Color("ffb37c")],
	[Color("17324d"), Color("2f7f8f"), Color("bfe8c8")],
	[Color("1b1838"), Color("4a3b86"), Color("c58be0")],
	[Color("3a2a4d"), Color("d0655f"), Color("ffd79a")],
]
const WORLD_NAMES := ["Tower", "Islands", "Hill", "Bridge"]


static func params(dig: bool, d: int) -> Dictionary:
	var k := Puzzle.k(d)
	return {
		"time": float(Puzzle.pick([120, 120, 120, 125, 125, 130, 130, 135, 135, 140] if dig else [25, 30, 35, 40, 45, 50, 55, 60, 66, 75], d)),
		"depth": float(Puzzle.pick([460, 540, 620, 700, 780, 870, 960, 1060, 1160, 1280], d)),
		"rate": lerpf(1.0, 1.9, k) if dig else lerpf(0.6, 2.1, k),
		"aim": 0.72 if dig else lerpf(0.2, 0.58, k),
		"lasers": 0 if d < 2 else (1 if d < 6 else 2),
		"nukes": 0 if d < 4 else (1 if d < 8 else 2),
	}


# --- schedule ----------------------------------------------------------------

## Events sorted by time: {t, type, x (0..1), aim}. Waves with a breather between them.
static func schedule(dig: bool, d: int, rng: RandomNumberGenerator, p: Dictionary) -> Array[Dictionary]:
	var pace: float = p.get("pace", 1.0)
	var weights := {POP: 5.0, DART: 2.0 + d * 0.25, GUM: 1.1}
	if dig:
		weights[DRILL] = 4.0
		weights[GUM] = 0.6
	elif d >= 3:
		weights[DRILL] = 1.0
	if d >= 2:
		weights[BOUNCE] = 1.4
	if d >= 3:
		weights[CLUSTER] = 0.8 + d * 0.12
	var total := 0.0
	for k: int in weights:
		total += weights[k]
	var out: Array[Dictionary] = []
	var t := 1.6
	var end: float = p.time
	var big: Array[int] = []
	if not dig:
		var rounds := 6 if end > 300.0 else 1 # endless storms go round and round
		for n in rounds:
			for i in int(p.lasers):
				big.append(LASER)
			for i in int(p.nukes):
				big.append(NUKE)
		# nukes last: the finale
		if big.size() > 2:
			var s: int = big[1]
			big[1] = big[2]
			big[2] = s
	var slots: Array[float] = []
	for i in big.size():
		slots.append(end * (0.34 + 0.52 * (i + 0.5) / big.size()) - 3.0)
	var next_big := 0
	while t < end:
		if next_big < slots.size() and t >= slots[next_big]:
			out.append({"t": t, "type": big[next_big], "x": rng.randf(), "aim": false})
			next_big += 1
			t += 5.6
			continue
		# a wave: 6-9 s, swelling, then a breather
		var len_s := rng.randf_range(6.0, 9.0)
		var start := t
		while t < start + len_s and t < end and not (next_big < slots.size() and t >= slots[next_big]):
			var swell := lerpf(0.75, 1.35, (t - start) / len_s) * lerpf(0.85, 1.25, t / end)
			var roll := rng.randf() * total
			var type := POP
			for k: int in weights:
				roll -= weights[k]
				if roll <= 0.0:
					type = k
					break
			out.append({"t": t, "type": type, "x": rng.randf(), "aim": rng.randf() < p.aim})
			t += (1.0 / (p.rate * pace * swell)) * rng.randf_range(0.6, 1.4)
		if not (next_big < slots.size() and t >= slots[next_big]):
			t += rng.randf_range(1.6, 2.4)
	return out


# --- worlds ------------------------------------------------------------------

static func build_hold(f: CrumbleField, kind: int, rng: RandomNumberGenerator) -> void:
	var M := CrumbleField.Mat
	match kind:
		0: # tower
			f.box(Rect2(112, 960, 496, 160), M.METAL, 14)
			var floors := 5
			var y := 960.0
			var cx := 360.0
			var width := 470.0
			for i in floors:
				var fh := rng.randf_range(112, 132)
				var slab: int = M.STONE if i % 2 == 0 else M.WOOD
				var top := y - fh
				for sx: float in [-0.5, 0.5, rng.randf_range(-0.15, 0.15)]:
					if sx != -0.5 and sx != 0.5 and rng.randf() < 0.45:
						continue
					var x := cx + sx * (width - 46.0)
					f.box(Rect2(x - 21, top, 42, fh + 14), M.WOOD if slab == M.STONE else M.STONE, 6)
				f.box(Rect2(cx - width * 0.5, top - 8, width, 38), slab, 8)
				y = top
				cx = clampf(cx + rng.randf_range(-26, 26), 290, 430)
				width = maxf(230.0, width - rng.randf_range(20, 70))
			for side: float in [70.0, 650.0]:
				_island(f, Vector2(side, rng.randf_range(520, 820)), Vector2(112, 62), M.DIRT)
		1: # islands
			var ys: Array[float] = [300, 440, 575, 715, 850]
			for i in ys.size():
				var n := 2 if i % 2 == 0 else 3
				for k in n:
					var x := W * (k + 0.5) / n + rng.randf_range(-34, 34)
					var mats: Array[int] = [M.DIRT, M.DIRT, M.STONE, M.ICE, M.WOOD]
					var sz := Vector2(rng.randf_range(130, 210) if n == 2 else rng.randf_range(110, 160), rng.randf_range(56, 92))
					_island(f, Vector2(clampf(x, 80, 640), ys[i] + rng.randf_range(-22, 22)), sz, mats[rng.randi_range(0, mats.size() - 1)])
			f.box(Rect2(250, 985, 220, 140), M.METAL, 16)
		2: # hill with caves
			f.box(Rect2(40, 985, 640, 140), M.METAL, 10)
			var tops: Array[float] = []
			for i in 5:
				var wd := 660.0 - i * 100.0 - rng.randf_range(0, 40)
				var yy := 880.0 - i * 104.0
				f.box(Rect2(360 - wd * 0.5 + rng.randf_range(-26, 26), yy, wd, 150), M.DIRT, 46)
				tops.append(yy)
			f.box(Rect2(250 + rng.randf_range(-30, 30), 720, 220, 46), M.STONE, 12)
			for i in 6:
				f.disc(Vector2(rng.randf_range(180, 540), rng.randf_range(600, 930)), rng.randf_range(38, 60), M.DIRT, true)
			for i in 3:
				var bx := rng.randf_range(140, 500)
				f.box(Rect2(bx, rng.randf_range(640, 900), rng.randf_range(80, 150), 34), M.STONE, 10)
		3: # bridge
			f.box(Rect2(-20, 640, 120, 480), M.METAL, 14)
			f.box(Rect2(620, 640, 120, 480), M.METAL, 14)
			f.box(Rect2(60, 664, 600, 56), M.WOOD, 8)
			f.box(Rect2(90, 716, 540, 40), M.ICE, 12)
			for i in 4:
				var x := 150.0 + i * 140.0
				f.box(Rect2(x - 17, 744, 34, rng.randf_range(90, 200)), M.ICE, 14)
			for i in 3:
				_island(f, Vector2(150 + i * 210 + rng.randf_range(-30, 30), rng.randf_range(380, 500)), Vector2(rng.randf_range(120, 170), 58), M.STONE if i == 1 else M.DIRT)
			f.box(Rect2(290, 560, 46, 112), M.STONE, 8)
			f.box(Rect2(386, 580, 46, 92), M.STONE, 8)
			f.box(Rect2(262, 540, 196, 34), M.WOOD, 8)
			for sx: float in [200.0, 520.0]:
				_island(f, Vector2(sx, 930), Vector2(140, 56), M.DIRT)


## A floating chunk pinned in place by an indestructible bolt.
static func _island(f: CrumbleField, c: Vector2, size: Vector2, m: int) -> void:
	f.box(Rect2(c - size * 0.5, size), m, minf(size.x, size.y) * 0.42)
	f.disc(c, 15.0, CrumbleField.Mat.METAL)


## Dig Out: solid ground in layers, caves, and metal shelves you have to go around.
## Returns the exit position.
static func build_dig(f: CrumbleField, depth: float, rng: RandomNumberGenerator) -> Vector2:
	var M := CrumbleField.Mat
	var ground := 420.0
	var bottom := ground + depth
	f.box(Rect2(-40, ground, 800, depth + 260), M.DIRT, 24)
	var y := ground + 90.0
	var left := rng.randf() < 0.5
	var i := 0
	while y < bottom - 150.0:
		match i % 3:
			0: # caves
				for k in 3:
					f.disc(Vector2(rng.randf_range(80, 640), y + rng.randf_range(0, 70)), rng.randf_range(34, 58), M.DIRT, true)
			1: # a seam of something tougher (or slicker)
				var m: int = [M.STONE, M.WOOD, M.ICE][rng.randi_range(0, 2)]
				f.box(Rect2(-40, y, 800, rng.randf_range(44, 74)), m, 14)
			2: # metal shelf with a gap
				var gap := rng.randf_range(170, 230)
				if left:
					f.box(Rect2(-40, y, 760 - gap, 30), M.METAL, 10)
				else:
					f.box(Rect2(gap, y, 800, 30), M.METAL, 10)
				left = not left
		y += rng.randf_range(120, 155)
		i += 1
	# the vault
	var goal := Vector2(rng.randf_range(170, 550), bottom)
	f.box(Rect2(goal.x - 104, goal.y - 84, 208, 168), M.STONE, 30)
	f.disc(goal, 56, M.DIRT, true)
	f.box(Rect2(-40, bottom + 96, 800, 240), M.METAL, 8)
	# shallow starting bowl
	f.disc(Vector2(360, ground - 8), 70, M.DIRT, true)
	return goal
