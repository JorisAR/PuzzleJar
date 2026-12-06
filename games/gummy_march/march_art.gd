class_name MarchArt
## Gummy bears and sour fruit, drawn in code. Shared by the game and its home card.


## A gummy bear standing at p, `s` about its half-height.
static func bear(ci: CanvasItem, p: Vector2, s: float, col: Color, step := 0.0) -> void:
	var dk := col.darkened(0.22)
	var lt := col.lightened(0.45)
	var leg := sin(step) * s * 0.12
	Art.ellipse(ci, p + Vector2(-s * 0.36, s * 0.78 + leg), s * 0.26, s * 0.2, dk)
	Art.ellipse(ci, p + Vector2(s * 0.36, s * 0.78 - leg), s * 0.26, s * 0.2, dk)
	Art.ellipse(ci, p + Vector2(0, s * 0.34), s * 0.6, s * 0.56, col)
	Art.circle(ci, p + Vector2(-s * 0.56, s * 0.2 - leg), s * 0.2, col)
	Art.circle(ci, p + Vector2(s * 0.56, s * 0.2 + leg), s * 0.2, col)
	Art.ellipse(ci, p + Vector2(0, s * 0.42), s * 0.34, s * 0.3, Color(lt, 0.55))
	var h := p + Vector2(0, -s * 0.42)
	Art.circle(ci, h + Vector2(-s * 0.38, -s * 0.34), s * 0.2, col)
	Art.circle(ci, h + Vector2(s * 0.38, -s * 0.34), s * 0.2, col)
	Art.circle(ci, h, s * 0.5, col)
	Art.ellipse(ci, h + Vector2(0, s * 0.16), s * 0.22, s * 0.15, Color(lt, 0.8))
	Art.circle(ci, h + Vector2(-s * 0.18, -s * 0.05), s * 0.075, Pal.INK)
	Art.circle(ci, h + Vector2(s * 0.18, -s * 0.05), s * 0.075, Pal.INK)
	Art.circle(ci, h + Vector2(0, s * 0.1), s * 0.06, Pal.INK)
	Art.circle(ci, h + Vector2(-s * 0.2, -s * 0.26), s * 0.1, Color(1, 1, 1, 0.75))


## One sour fruit. f is the flavour (0 strawberry, 1 blueberry, 2 lemon, 3 lime, 4 grape).
## `hurt` 0..1 flashes it white; `sour` scrunches the face.
static func fruit(ci: CanvasItem, p: Vector2, r: float, f: int, hurt := 0.0, t := 0.0) -> void:
	var col := Pal.CANDY[f % Pal.CANDY.size()]
	var c := col.lerp(Color.WHITE, snappedf(hurt, 0.1) * 0.7)
	var dk := col.darkened(0.25)
	var leaf := Color("3fae5a")
	match f:
		0: # strawberry: a round-topped point, seeds, leafy cap
			Art.circle(ci, p + Vector2(0, -r * 0.12), r * 0.86, dk)
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.84, -r * 0.05), p + Vector2(r * 0.84, -r * 0.05), p + Vector2(0, r * 1.02)]), dk)
			Art.circle(ci, p + Vector2(0, -r * 0.16), r * 0.8, c)
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.78, -r * 0.08), p + Vector2(r * 0.78, -r * 0.08), p + Vector2(0, r * 0.92)]), c)
			for s: Vector2 in [Vector2(-0.45, 0.15), Vector2(0.45, 0.15), Vector2(-0.2, 0.5), Vector2(0.2, 0.5), Vector2(0, 0.75), Vector2(-0.6, -0.25), Vector2(0.6, -0.25)]:
				Art.ellipse(ci, p + s * r, r * 0.06, r * 0.09, Color("ffe08a"))
			for i in 5:
				var a := -PI * 0.5 + (i - 2) * 0.55
				ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 0.82), p + Vector2(0, -r * 0.82) + Vector2.from_angle(a - 0.25) * r * 0.42, p + Vector2(0, -r * 0.82) + Vector2.from_angle(a) * r * 0.55]), leaf)
		1: # blueberry: round with a star crown
			Art.circle(ci, p + Vector2(0, r * 0.06), r, dk)
			Art.circle(ci, p, r * 0.95, c)
			var cr := p + Vector2(0, -r * 0.62)
			Art._ngon(ci, cr, r * 0.24, 5, -PI * 0.5, dk)
			Art.circle(ci, cr, r * 0.1, col.darkened(0.45))
		2: # lemon: wide oval with nubs
			Art.circle(ci, p + Vector2(-r * 1.0, 0), r * 0.2, dk)
			Art.circle(ci, p + Vector2(r * 1.0, 0), r * 0.2, dk)
			Art.ellipse(ci, p + Vector2(0, r * 0.06), r * 1.0, r * 0.84, dk)
			Art.ellipse(ci, p, r * 0.96, r * 0.8, c)
			Art.ellipse(ci, p + Vector2(0, -r * 0.84), r * 0.12, r * 0.08, leaf)
		3: # lime: round with a sliced face showing segments
			Art.circle(ci, p + Vector2(0, r * 0.06), r, dk)
			Art.circle(ci, p, r * 0.95, c)
			Art.circle(ci, p, r * 0.78, c.lightened(0.35))
			for i in 8:
				ci.draw_line(p, p + Vector2.from_angle(i * TAU / 8.0 + 0.2) * r * 0.76, Color(c, 0.5), maxf(1.0, r * 0.06), true)
			Art.circle(ci, p, r * 0.12, c.lightened(0.6))
		_: # grape: a little bunch
			var bits: Array[Vector2] = [Vector2(-0.48, -0.4), Vector2(0.48, -0.4), Vector2(0, -0.48), Vector2(-0.28, 0.1), Vector2(0.28, 0.1), Vector2(0, 0.58)]
			for b in bits:
				Art.circle(ci, p + b * r + Vector2(0, r * 0.05), r * 0.44, dk)
			for b in bits:
				Art.circle(ci, p + b * r, r * 0.4, c)
				Art.circle(ci, p + b * r + Vector2(-r * 0.12, -r * 0.14), r * 0.1, Color(1, 1, 1, 0.45))
			ci.draw_line(p + Vector2(0, -r * 0.8), p + Vector2(r * 0.18, -r * 1.12), Color("7a5a3a"), maxf(2.0, r * 0.12), true)
	# a sour little face
	var e := p + Vector2(0, r * (0.12 if f == 0 else 0.0))
	var es := r * 0.13
	var blink := fposmod(t * 0.7 + f * 0.37, 3.0) < 0.12
	for sx: float in [-1.0, 1.0]:
		var ep := e + Vector2(sx * r * 0.3, -r * 0.08)
		if blink:
			ci.draw_line(ep - Vector2(es, 0), ep + Vector2(es, 0), Pal.INK, maxf(1.5, r * 0.07), true)
		else:
			Art.circle(ci, ep, es, Color.WHITE)
			Art.circle(ci, ep + Vector2(0, es * 0.2), es * 0.6, Pal.INK)
		ci.draw_line(ep + Vector2(-sx * es * 1.3, -es * 2.0), ep + Vector2(sx * es * 0.9, -es * 1.3), Pal.INK, maxf(1.5, r * 0.07), true)
	ci.draw_arc(e + Vector2(0, r * 0.42), r * 0.18, PI + 0.5, TAU - 0.5, 10, Pal.INK, maxf(1.5, r * 0.07), true)


## A jelly bean shot.
static func bean(ci: CanvasItem, p: Vector2, col: Color) -> void:
	Art.ellipse(ci, p, 5.0, 9.0, col.darkened(0.15))
	Art.ellipse(ci, p + Vector2(-1.2, -2.0), 2.2, 4.0, Color(1, 1, 1, 0.55))
