class_name IsleArt
## The little pictures of Honey Isle: tiles, goods, houses, ants and dice.

## Tile colour per good, beach last.
const LAND: Array[Color] = [Color("c08a5e"), Color("f09a5b"), Color("f9b9d9"), Color("f7d36b"), Color("a9b6f0"), Color("f0e4c8")]


static func hexagon(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 6:
		pts.append(c + Vector2.from_angle(deg_to_rad(60.0 * i - 90.0)) * r)
	ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	ci.draw_polyline(pts, col, 1.5, true) # smooths the edge


static func good(ci: CanvasItem, kind: int, c: Vector2, r: float) -> void:
	match kind:
		HoneyIsle.CINNAMON:
			for k in 2:
				var o := Vector2((k - 0.5) * r * 0.8, 0)
				var d := Vector2(r * 0.22, -r * 0.82)
				ci.draw_line(c + o - d, c + o + d, Color("7d4a2a"), r * 0.6, true)
				ci.draw_line(c + o - d, c + o + d, Color("a9683d"), r * 0.4, true)
				Art.circle(ci, c + o + d, r * 0.3, Color("7d4a2a"))
				ci.draw_arc(c + o + d, r * 0.15, 0.0, 4.4, 10, Color("e0aa7c"), r * 0.09, true)
		HoneyIsle.CARAMEL:
			var b := Rect2(c - Vector2(r, r * 0.7), Vector2(r * 2.0, r * 1.5))
			Ui.rrect(ci, b, Color("b95d1c"), r * 0.3)
			Ui.rrect(ci, Rect2(b.position, b.size - Vector2(0, r * 0.3)), Color("e07f2f"), r * 0.3)
			ci.draw_line(c + Vector2(-r * 0.6, -r * 0.36), c + Vector2(r * 0.25, -r * 0.36), Color(1, 1, 1, 0.6), r * 0.17, true)
		HoneyIsle.FLOSS:
			ci.draw_line(c + Vector2(0, r * 0.2), c + Vector2(0, r * 1.05), Color("fff5e6"), r * 0.22, true)
			for p: Vector2 in [Vector2(-0.45, 0.0), Vector2(0.45, 0.0), Vector2(-0.25, -0.5), Vector2(0.3, -0.48), Vector2(0, -0.12)]:
				Art.circle(ci, c + p * r, r * 0.5, Color("f26fb0"))
			ci.draw_arc(c + Vector2(-r * 0.1, -r * 0.25), r * 0.42, PI * 0.9, PI * 1.7, 12, Color(1, 1, 1, 0.65), r * 0.15, true)
		HoneyIsle.WAFFLE:
			var b := Rect2(c - Vector2(r, r) * 0.88, Vector2(r, r) * 1.76)
			Ui.rrect(ci, b, Color("c98a14"), r * 0.3)
			for y in 3:
				for x in 3:
					Ui.rrect(ci, Rect2(b.position + Vector2(0.17 + x * 0.51, 0.17 + y * 0.51) * r, Vector2(r, r) * 0.4), Color("ffd45c"), r * 0.1)
		HoneyIsle.CRYSTAL:
			var top := c + Vector2(0, -r)
			var l := c + Vector2(-r * 0.72, -r * 0.15)
			var rt := c + Vector2(r * 0.72, -r * 0.15)
			var low := c + Vector2(0, r)
			ci.draw_colored_polygon(PackedVector2Array([top, rt, low, l]), Color("5a6be0"))
			ci.draw_colored_polygon(PackedVector2Array([top, c, l]), Color("a5b2ff"))
			ci.draw_colored_polygon(PackedVector2Array([top, rt, c]), Color("8291f2"))
		_: # any good
			Ui.text_centered(ci, Ui.BOLD, "?", c, int(r * 1.7), Pal.MUTED)


## A cottage (level 1) or a bakery (2), with a white edge so it reads on any tile.
static func house(ci: CanvasItem, c: Vector2, r: float, col: Color, level: int, alpha := 1.0) -> void:
	var pts: Array = [Vector2(-0.8, 0.8), Vector2(-0.8, -0.15), Vector2(0, -0.95), Vector2(0.8, -0.15), Vector2(0.8, 0.8)]
	if level == 2:
		pts = [Vector2(-1.15, 0.9), Vector2(-1.15, -0.55), Vector2(-0.55, -1.2), Vector2(0.05, -0.55), Vector2(0.05, -0.1), Vector2(1.15, -0.1), Vector2(1.15, 0.9)]
	var shape := PackedVector2Array()
	for p: Vector2 in pts:
		shape.append(c + p * r)
	var ring := shape.duplicate()
	ring.append(shape[0])
	ci.draw_polyline(ring, Color(Color.WHITE, alpha), r * 0.62, true)
	for p in shape:
		Art.circle(ci, p, r * 0.31, Color(Color.WHITE, alpha))
	ci.draw_colored_polygon(shape, Color(col, alpha))
	ci.draw_polyline(ring, Color(col.darkened(0.25), alpha), r * 0.14, true)
	if level == 2: # a lit window
		Ui.rrect(ci, Rect2(c + Vector2(0.28, 0.2) * r, Vector2(0.5, 0.42) * r), Color(1, 1, 1, 0.85 * alpha), r * 0.1)


static func path(ci: CanvasItem, a: Vector2, b: Vector2, s: float, col: Color, alpha := 1.0) -> void:
	var d := (b - a) * 0.2
	ci.draw_line(a + d, b - d, Color(Color.WHITE, alpha), s * 0.25, true)
	ci.draw_line(a + d * 1.1, b - d * 1.1, Color(col, alpha), s * 0.16, true)


static func ant(ci: CanvasItem, c: Vector2, r: float) -> void:
	var ink := Color("4a2b25")
	for k in 3:
		var x := (k - 1) * r * 0.32
		ci.draw_line(c + Vector2(x, 0), c + Vector2(x - r * 0.2, r * 0.62), ink, r * 0.12, true)
		ci.draw_line(c + Vector2(x, 0), c + Vector2(x + r * 0.12, -r * 0.6), ink, r * 0.12, true)
	Art.circle(ci, c + Vector2(-r * 0.62, 0), r * 0.42, ink)
	Art.circle(ci, c, r * 0.27, ink)
	Art.circle(ci, c + Vector2(r * 0.55, -r * 0.04), r * 0.34, ink)
	Art.circle(ci, c + Vector2(r * 0.66, -r * 0.12), r * 0.09, Color.WHITE)
	for y in [-0.75, -0.5]:
		ci.draw_line(c + Vector2(r * 0.7, -r * 0.3), c + Vector2(r * 1.05, r * y), ink, r * 0.08, true)


static func die(ci: CanvasItem, c: Vector2, s: float, n: int, col: Color, rot := 0.0) -> void:
	ci.draw_set_transform(c, rot)
	Ui.rrect(ci, Rect2(-s * 0.5, -s * 0.5 + s * 0.08, s, s), col.darkened(0.2), s * 0.24)
	Ui.rrect(ci, Rect2(-s * 0.5, -s * 0.5, s, s), col, s * 0.24)
	var dot := Ui.on(col)
	var d := s * 0.26
	if n % 2 == 1:
		Art.circle(ci, Vector2.ZERO, s * 0.09, dot)
	if n >= 2:
		Art.circle(ci, Vector2(-d, -d), s * 0.09, dot)
		Art.circle(ci, Vector2(d, d), s * 0.09, dot)
	if n >= 4:
		Art.circle(ci, Vector2(d, -d), s * 0.09, dot)
		Art.circle(ci, Vector2(-d, d), s * 0.09, dot)
	if n == 6:
		Art.circle(ci, Vector2(-d, 0), s * 0.09, dot)
		Art.circle(ci, Vector2(d, 0), s * 0.09, dot)
	ci.draw_set_transform(Vector2.ZERO)


## "2 x waffle, 1 x floss" as pictures, from `at` to the right. Returns the width used.
static func pile(ci: CanvasItem, at: Vector2, goods: Array, r: float) -> float:
	var x := 0.0
	for g in 5:
		var n := int(goods[g])
		if n <= 0:
			continue
		if n > 2:
			ci.draw_string(Ui.BOLD, at + Vector2(x, r * 0.75), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 2.0), Pal.INK)
			x += Ui.BOLD.get_string_size(str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 2.0)).x + r * 0.5
			n = 1
		for k in n:
			good(ci, g, at + Vector2(x + r, 0), r)
			x += r * 2.35
	return x
