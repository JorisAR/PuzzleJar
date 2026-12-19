class_name Icons
## Stroke icons drawn in code: crisp at any resolution, tinted for free.


static func draw(ci: CanvasItem, id: String, c: Vector2, s: float, col: Color, w := 0.0) -> void:
	if w <= 0.0:
		w = s * 0.17
	var h := s * 0.5
	match id:
		"back":
			_poly(ci, [c + Vector2(h * .35, -h * .8), c + Vector2(-h * .45, 0), c + Vector2(h * .35, h * .8)], col, w)
		"next":
			_poly(ci, [c + Vector2(-h * .35, -h * .8), c + Vector2(h * .45, 0), c + Vector2(-h * .35, h * .8)], col, w)
		"close":
			_poly(ci, [c + Vector2(-h, -h) * .65, c + Vector2(h, h) * .65], col, w)
			_poly(ci, [c + Vector2(h, -h) * .65, c + Vector2(-h, h) * .65], col, w)
		"check":
			_poly(ci, [c + Vector2(-h * .75, 0), c + Vector2(-h * .15, h * .6), c + Vector2(h * .8, -h * .55)], col, w)
		"undo":
			# arrow pointing left, tail curling round underneath
			var y := -h * .28
			_poly(ci, [c + Vector2(-h * .3, y - h * .5), c + Vector2(-h * .8, y), c + Vector2(-h * .3, y + h * .5)], col, w)
			_poly(ci, [c + Vector2(-h * .8, y), c + Vector2(h * .3, y)], col, w)
			_arc(ci, c + Vector2(h * .3, y + h * .52), h * .52, -PI * .5, PI * .5, col, w)
			_poly(ci, [c + Vector2(h * .3, y + h * 1.04), c + Vector2(-h * .15, y + h * 1.04)], col, w)
		"restart":
			var r2 := h * .7
			var e := PI * 1.72
			_arc(ci, c, r2, PI * .12, e, col, w)
			var tip := c + Vector2.from_angle(e) * r2
			var back := -Vector2.from_angle(e + PI * .5) * h * .52
			_poly(ci, [tip + back.rotated(.75), tip, tip + back.rotated(-.75)], col, w)
		"hint":
			_arc(ci, c + Vector2(0, -h * .2), h * .6, PI * .72, PI * 2.28, col, w)
			_poly(ci, [c + Vector2(-h * .28, h * .48), c + Vector2(h * .28, h * .48)], col, w)
			_poly(ci, [c + Vector2(-h * .12, h * .86), c + Vector2(h * .12, h * .86)], col, w)
		"gear":
			_arc(ci, c, h * .48, 0, TAU, col, w)
			for i in 8:
				var a := Vector2.from_angle(i * TAU / 8.0)
				_poly(ci, [c + a * h * .66, c + a * h * .88], col, w)
		"sound", "mute":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-h * .9, -h * .3), c + Vector2(-h * .5, -h * .3), c + Vector2(0, -h * .75),
				c + Vector2(0, h * .75), c + Vector2(-h * .5, h * .3), c + Vector2(-h * .9, h * .3)]), col)
			if id == "sound":
				_arc(ci, c + Vector2(h * .1, 0), h * .38, -PI * .3, PI * .3, col, w * .85)
				_arc(ci, c + Vector2(h * .1, 0), h * .78, -PI * .3, PI * .3, col, w * .85)
			else:
				_poly(ci, [c + Vector2(h * .3, -h * .3), c + Vector2(h * .9, h * .3)], col, w * .85)
				_poly(ci, [c + Vector2(h * .9, -h * .3), c + Vector2(h * .3, h * .3)], col, w * .85)

		"play":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-h * .5, -h * .72), c + Vector2(h * .72, 0), c + Vector2(-h * .5, h * .72)]), col)
			_poly(ci, [c + Vector2(-h * .5, -h * .72), c + Vector2(h * .72, 0), c + Vector2(-h * .5, h * .72), c + Vector2(-h * .5, -h * .72)], col, w * .6)
		"target":
			_arc(ci, c, h * .55, 0, TAU, col, w * .9)
			for i in 4:
				var a := Vector2.from_angle(i * PI * .5)
				_poly(ci, [c + a * h * .5, c + a * h * .95], col, w * .9)
			ci.draw_circle(c, h * .16, col, true, -1.0, true)
		"lock":
			_arc(ci, c + Vector2(0, -h * .22), h * .42, PI, TAU, col, w)
			_poly(ci, [c + Vector2(-h * .42, -h * .22), c + Vector2(-h * .42, h * .1)], col, w)
			_poly(ci, [c + Vector2(h * .42, -h * .22), c + Vector2(h * .42, h * .1)], col, w)
			Ui.rrect(ci, Rect2(c + Vector2(-h * .68, -h * .04), Vector2(h * 1.36, h * .94)), col, h * .26)
		"sliders":
			for k in 2:
				var y2 := h * (-.38 if k == 0 else .38)
				var kx := h * (.3 if k == 0 else -.3)
				_poly(ci, [c + Vector2(-h * .85, y2), c + Vector2(h * .85, y2)], col, w * .8)
				ci.draw_circle(c + Vector2(kx, y2), h * .27, col, true, -1.0, true)
		"clock":
			_arc(ci, c, h * .78, 0, TAU, col, w)
			_poly(ci, [c + Vector2(0, -h * .42), c, c + Vector2(h * .3, h * .18)], col, w * .9)
		"copy":
			_poly(ci, [c + Vector2(-h * .3, -h * .8), c + Vector2(h * .75, -h * .8), c + Vector2(h * .75, h * .3)], col, w * .85)
			_poly(ci, [c + Vector2(-h * .75, -h * .35), c + Vector2(h * .3, -h * .35), c + Vector2(h * .3, h * .8), c + Vector2(-h * .75, h * .8), c + Vector2(-h * .75, -h * .35)], col, w * .85)
		"people":
			for k in 2:
				var px := h * (.42 if k == 0 else -.28)
				var ps := .78 if k == 0 else 1.0
				var pc := Color(col, col.a * .6) if k == 0 else col
				ci.draw_circle(c + Vector2(px, -h * .42), h * .34 * ps, pc, true, -1.0, true)
				var body := PackedVector2Array()
				for i in 17:
					body.append(c + Vector2(px, h * .74) + Vector2.from_angle(PI + PI * i / 16.0) * Vector2(h * .62, h * .74) * ps)
				ci.draw_colored_polygon(body, pc)
		"trophy":
			var cup := PackedVector2Array([c + Vector2(-h * .5, -h * .8), c + Vector2(h * .5, -h * .8), c + Vector2(h * .42, -h * .1), c + Vector2(h * .16, h * .22), c + Vector2(-h * .16, h * .22), c + Vector2(-h * .42, -h * .1)])
			ci.draw_colored_polygon(cup, col)
			_arc(ci, c + Vector2(-h * .5, -h * .42), h * .28, PI * .5, PI * 1.5, col, w * .7)
			_arc(ci, c + Vector2(h * .5, -h * .42), h * .28, -PI * .5, PI * .5, col, w * .7)
			_poly(ci, [c + Vector2(0, h * .2), c + Vector2(0, h * .7)], col, w * .9)
			_poly(ci, [c + Vector2(-h * .42, h * .78), c + Vector2(h * .42, h * .78)], col, w)
		"leave":
			_poly(ci, [c + Vector2(h * .1, -h * .75), c + Vector2(-h * .7, -h * .75), c + Vector2(-h * .7, h * .75), c + Vector2(h * .1, h * .75)], col, w)
			_poly(ci, [c + Vector2(-h * .2, 0), c + Vector2(h * .8, 0)], col, w)
			_poly(ci, [c + Vector2(h * .42, -h * .4), c + Vector2(h * .82, 0), c + Vector2(h * .42, h * .4)], col, w)
		"home":
			_poly(ci, [c + Vector2(-h * .85, h * .02), c + Vector2(0, -h * .75), c + Vector2(h * .85, h * .02)], col, w)
			_poly(ci, [c + Vector2(-h * .58, h * .05), c + Vector2(-h * .58, h * .78), c + Vector2(h * .58, h * .78), c + Vector2(h * .58, h * .05)], col, w)


static func _poly(ci: CanvasItem, pts: Array, col: Color, w: float) -> void:
	for i in pts.size() - 1:
		ci.draw_line(pts[i], pts[i + 1], col, w, true)
	for p: Vector2 in pts:
		ci.draw_circle(p, w * 0.5, col, true, -1.0, true)


static func _arc(ci: CanvasItem, c: Vector2, r: float, a0: float, a1: float, col: Color, w: float) -> void:
	ci.draw_arc(c, r, a0, a1, 32, col, w, true)
	if a1 - a0 < TAU - 0.01:
		ci.draw_circle(c + Vector2.from_angle(a0) * r, w * 0.5, col, true, -1.0, true)
		ci.draw_circle(c + Vector2.from_angle(a1) * r, w * 0.5, col, true, -1.0, true)
