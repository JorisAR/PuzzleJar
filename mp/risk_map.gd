class_name RiskMap
## The board for Jam Wars: 24 lands on a 5x5 grid with a pond in the middle, in four regions. Built from a
## few rules (no hand-typed coordinates), the same every time on every device.

const N := 24
const BONUS := [3, 3, 4, 4]
const LAYOUT := ["AAABB", "AABBB", "CC.DD", "CCCDD", "CCDDD"]

static var pos: Array[Vector2] = []
static var region: Array[int] = []
static var adj: Array = [] # land -> Array[int]
static var _built := false


static func ensure() -> void:
	if _built:
		return
	_built = true
	var id := {}
	for r in 5:
		for c in 5:
			var ch: String = LAYOUT[r][c]
			if ch == ".":
				continue
			id[Vector2i(r, c)] = pos.size()
			var jx := float((r * 31 + c * 17) % 7 - 3) * 0.012
			var jy := float((r * 13 + c * 29) % 7 - 3) * 0.012
			pos.append(Vector2((c + 0.5) / 5.0 + jx, (r + 0.5) / 5.0 + jy))
			region.append("ABCD".find(ch))
	for i in N:
		adj.append([])
	for k: Vector2i in id:
		var a: int = id[k]
		for d: Vector2i in [Vector2i(0, 1), Vector2i(1, 0)]:
			if id.has(k + d):
				_link(a, id[k + d])
		var h := (k.x * 7 + k.y * 13) % 5 # at most one diagonal per square, so lines never cross
		if h == 0 and id.has(k + Vector2i(1, 1)):
			_link(a, id[k + Vector2i(1, 1)])
		elif h == 1 and id.has(k + Vector2i(1, -1)):
			_link(a, id[k + Vector2i(1, -1)])
	_link(id[Vector2i(1, 2)], id[Vector2i(3, 2)]) # a bridge over the pond


static func _link(a: int, b: int) -> void:
	if not adj[a].has(b):
		adj[a].append(b)
		adj[b].append(a)


static func region_lands(r: int) -> Array[int]:
	var out: Array[int] = []
	for i in N:
		if region[i] == r:
			out.append(i)
	return out
