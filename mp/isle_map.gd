class_name IsleMap
## The shape of the Honey Isle board: 19 hexagons, their 54 corners and 72 sides, and where the nine
## harbours sit. Built from the hex grid, so it is the same on every device and nothing is typed in by hand.
## Distances are in hexagon radii, centred on the middle hexagon.

const HEXES := 19
const CORNERS := 54
const SIDES := 72
## Which coast sides (counted round the island) have a harbour. Gaps of 3 or 4, so no two share a corner.
const HARBOUR_AT: Array[int] = [0, 3, 6, 10, 13, 16, 20, 23, 26]

static var hex_pos: Array[Vector2] = []
static var corner_pos: Array[Vector2] = []
static var side_ends: Array = []       # side -> [corner, corner]
static var hex_corners: Array = []     # hex -> six corners
static var hex_near: Array = []        # hex -> neighbouring hexes
static var corner_hexes: Array = []    # corner -> hexes it touches
static var corner_sides: Array = []    # corner -> sides that meet there
static var corner_near: Array = []     # corner -> corners one side away
static var harbour_side: Array[int] = []   # harbour -> side
static var corner_harbour: Array[int] = [] # corner -> harbour or -1
static var _built := false


static func ensure() -> void:
	if _built:
		return
	_built = true
	var corner_id := {}
	var side_id := {}
	var side_hexes := {}
	for r in range(-2, 3):
		for q in range(maxi(-2, -2 - r), mini(2, 2 - r) + 1):
			hex_pos.append(Vector2(sqrt(3.0) * (q + r * 0.5), 1.5 * r))
	for h in HEXES:
		var mine: Array[int] = []
		for i in 6:
			var p := hex_pos[h] + Vector2.from_angle(deg_to_rad(60.0 * i - 90.0))
			var key := Vector2i(roundi(p.x * 100.0), roundi(p.y * 100.0))
			if not corner_id.has(key):
				corner_id[key] = corner_pos.size()
				corner_pos.append(p)
				corner_hexes.append([])
				corner_sides.append([])
				corner_near.append([])
			mine.append(corner_id[key])
			corner_hexes[corner_id[key]].append(h)
		hex_corners.append(mine)
		for i in 6:
			var a: int = mine[i]
			var b: int = mine[(i + 1) % 6]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if not side_id.has(key):
				side_id[key] = side_ends.size()
				side_ends.append([a, b])
				corner_sides[a].append(side_id[key])
				corner_sides[b].append(side_id[key])
				corner_near[a].append(b)
				corner_near[b].append(a)
				side_hexes[side_id[key]] = []
			side_hexes[side_id[key]].append(h)
	for a in HEXES:
		var near: Array[int] = []
		for b in HEXES:
			if a != b and hex_pos[a].distance_to(hex_pos[b]) < 1.8:
				near.append(b)
		hex_near.append(near)
	var coast: Array[int] = []
	for e in SIDES:
		if side_hexes[e].size() == 1:
			coast.append(e)
	coast.sort_custom(func(x: int, y: int) -> bool: return side_mid(x).angle() < side_mid(y).angle())
	corner_harbour.resize(CORNERS)
	corner_harbour.fill(-1)
	for i in HARBOUR_AT:
		for c: int in side_ends[coast[i]]:
			corner_harbour[c] = harbour_side.size()
		harbour_side.append(coast[i])


static func side_mid(e: int) -> Vector2:
	return (corner_pos[side_ends[e][0]] + corner_pos[side_ends[e][1]]) * 0.5


static func other_end(e: int, c: int) -> int:
	return side_ends[e][1] if side_ends[e][0] == c else side_ends[e][0]
