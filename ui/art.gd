class_name Art
## Shared little drawings.


static func circle(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(c, r, col, true, -1.0, true)


static func ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, base := Transform2D.IDENTITY) -> void:
	ci.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(1.0, ry / rx), 0.0, c))
	ci.draw_circle(Vector2.ZERO, rx, col, true, -1.0, true)
	ci.draw_set_transform_matrix(base)


static func heart(ci: CanvasItem, p: Vector2, s: float, c: Color) -> void:
	circle(ci, p + Vector2(-s * 0.42, -s * 0.25), s * 0.52, c)
	circle(ci, p + Vector2(s * 0.42, -s * 0.25), s * 0.52, c)
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 0.88, -s * 0.02), p + Vector2(0, -s * 0.3), p + Vector2(s * 0.88, -s * 0.02), p + Vector2(0, s * 0.95)]), c)


static func lily(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([c])
	for i in 29:
		pts.append(c + Vector2.from_angle(-0.1 + i * (TAU - 0.56) / 28.0) * Vector2(r, r * 0.92))
	ci.draw_colored_polygon(pts, col)


## `base` lets callers squash / hop the frog without extra nodes.
static func frog(ci: CanvasItem, c: Vector2, r: float, blink := false, sad := false, base := Transform2D.IDENTITY) -> void:
	var g := Color("43c07f")
	var dk := Color("2c9c62")
	ci.draw_set_transform_matrix(base)
	ellipse(ci, c + Vector2(-r * 0.68, r * 0.52), r * 0.34, r * 0.26, dk, base)
	ellipse(ci, c + Vector2(r * 0.68, r * 0.52), r * 0.34, r * 0.26, dk, base)
	ellipse(ci, c + Vector2(0, r * 0.2), r * 0.92, r * 0.7, g, base)
	ellipse(ci, c + Vector2(0, r * 0.46), r * 0.58, r * 0.36, Color("c9f2cf"), base)
	for sx: float in [-1.0, 1.0]:
		var e := c + Vector2(sx * r * 0.46, -r * 0.45)
		circle(ci, e, r * 0.36, g)
		if blink:
			ci.draw_arc(e, r * 0.17, 0.2, PI - 0.2, 10, Pal.INK, r * 0.08, true)
		else:
			circle(ci, e, r * 0.25, Color.WHITE)
			circle(ci, e + Vector2(0, r * 0.03), r * 0.15, Pal.INK)
			circle(ci, e + Vector2(r * 0.06, -r * 0.05), r * 0.055, Color.WHITE)
		circle(ci, c + Vector2(sx * r * 0.62, r * 0.14), r * 0.13, Color("ff9aa8", 0.7))
	if sad:
		ci.draw_arc(c + Vector2(0, r * 0.34), r * 0.22, PI + 0.4, TAU - 0.4, 12, Pal.INK, r * 0.08, true)
	else:
		ci.draw_arc(c + Vector2(0, r * 0.0), r * 0.26, 0.35, PI - 0.35, 12, Pal.INK, r * 0.08, true)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


static func candy(ci: CanvasItem, c: Vector2, r: float, idx: int, squash := Vector2.ONE) -> void:
	ci.draw_set_transform(c, 0.0, squash)
	if idx < 0: # still wrapped
		ci.draw_circle(Vector2(0, r * 0.1), r, Color("a9a5c2"), true, -1.0, true)
		ci.draw_circle(Vector2.ZERO, r * 0.97, Color("c6c2db"), true, -1.0, true)
		Ui.text_centered(ci, Ui.BOLD, "?", Vector2.ZERO, int(r * 1.1), Color.WHITE)
	else:
		var col := Pal.CANDY[idx]
		ci.draw_circle(Vector2(0, r * 0.1), r, col.darkened(0.16), true, -1.0, true)
		ci.draw_circle(Vector2.ZERO, r * 0.97, col, true, -1.0, true)
		glyph(ci, Vector2.ZERO, r, idx, Color(1, 1, 1, 0.6))
		ci.draw_arc(Vector2.ZERO, r * 0.72, PI * 1.08, PI * 1.5, 12, Color(1, 1, 1, 0.75), r * 0.16, true)
	ci.draw_set_transform(Vector2.ZERO)


## One simple shape per colour so colour is never the only cue.
static func glyph(ci: CanvasItem, c: Vector2, r: float, idx: int, col: Color) -> void:
	var w := r * 0.17
	match idx % 8:
		0:
			ci.draw_circle(c, r * 0.24, col, true, -1.0, true)
		1:
			ci.draw_arc(c, r * 0.3, 0, TAU, 20, col, w, true)
		2:
			_ngon(ci, c, r * 0.38, 3, -PI * 0.5, col)
		3:
			_ngon(ci, c, r * 0.38, 4, 0.0, col)
		4:
			ci.draw_line(c - Vector2(r * 0.32, 0), c + Vector2(r * 0.32, 0), col, w, true)
			ci.draw_line(c - Vector2(0, r * 0.32), c + Vector2(0, r * 0.32), col, w, true)
		5:
			_ngon(ci, c, r * 0.36, 4, PI * 0.25, col)
		6:
			ci.draw_line(c + Vector2(-r * 0.28, -r * 0.15), c + Vector2(r * 0.28, -r * 0.15), col, w, true)
			ci.draw_line(c + Vector2(-r * 0.28, r * 0.18), c + Vector2(r * 0.28, r * 0.18), col, w, true)
		7:
			_ngon(ci, c, r * 0.38, 6, 0.0, col)


static func _ngon(ci: CanvasItem, c: Vector2, r: float, n: int, rot: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(c + Vector2.from_angle(rot + i * TAU / n) * r)
	ci.draw_colored_polygon(pts, col)


static func marble(ci: CanvasItem, c: Vector2, r: float, col: Color, rot := 0.0) -> void:
	circle(ci, c, r, col.darkened(0.12))
	circle(ci, c - Vector2(0, r * 0.05), r * 0.94, col)
	ci.draw_set_transform(c, rot)
	ci.draw_arc(Vector2(0, r * 0.1), r * 0.55, 0.3, PI - 0.3, 14, col.lightened(0.35), r * 0.2, true)
	ci.draw_set_transform(Vector2.ZERO)
	circle(ci, c + Vector2(-r * 0.34, -r * 0.38), r * 0.2, Color(1, 1, 1, 0.8))


## Small jar with an optional firefly, used by Glow Jars and its card.
static func firefly_jar(ci: CanvasItem, c: Vector2, r: float, lit: float, t := 0.0) -> void:
	var amber := Color("ffc94d")
	if lit > 0.01:
		for i in 3:
			circle(ci, c, r * (1.5 + i * 0.45), Color(amber, 0.09 * lit))
	var body := Rect2(c.x - r * 0.72, c.y - r * 0.62, r * 1.44, r * 1.5)
	Ui.rrect(ci, body, Color("3b3870").lerp(Color("fff0bf"), snappedf(lit, 0.05) * 0.92), r * 0.42)
	Ui.rrect(ci, Rect2(c.x - r * 0.6, c.y - r * 0.95, r * 1.2, r * 0.34), Color("8d86c9").lerp(Color("f5a623"), snappedf(lit, 0.05)), r * 0.14)
	var b := c + Vector2(sin(t * 2.1) * r * 0.2, r * 0.16 + cos(t * 2.9) * r * 0.16) * (0.2 + 0.8 * lit)
	circle(ci, b, r * 0.3, Color("5b5796").lerp(amber, lit))
	if lit > 0.3:
		circle(ci, b, r * 0.15, Color(1, 1, 1, lit))
