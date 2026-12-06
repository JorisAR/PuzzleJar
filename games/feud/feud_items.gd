class_name FeudItems
## What you can do with a turn, and how each thing looks in the tray.

enum { HOP, POP, DART, DRILL, CLUSTER, BOUNCE, GUM, LASER, NUKE, ZIP, SNACK, END, MINI }

const COUNT := 12                # what the tray shows

## how: "fling" drag and let go, "spot" tap a place, "now" happens at once.
## stock -1 = never runs out. g = share of normal gravity. fuse starts at first touch; 0 = on contact.
const DEF := [
	{"name": "Hop", "line": "Move. Drag back from your blob and let go.", "how": "fling", "stock": -1},
	{"name": "Pop", "line": "Rolls a little, then bang.", "how": "fling", "stock": -1, "r": 13.0, "g": 1.0, "fuse": 1.3, "bounce": 0.32, "blast": 78.0, "dmg": 45.0, "color": Color("3a3560")},
	{"name": "Dart", "line": "Flies flat, goes off on contact.", "how": "fling", "stock": -1, "r": 9.0, "g": 0.45, "fuse": 0.0, "bounce": 0.0, "blast": 52.0, "dmg": 32.0, "color": Color("ff5d73")},
	{"name": "Drill", "line": "Digs straight on, then bang.", "how": "fling", "stock": 2, "r": 12.0, "g": 0.8, "fuse": 0.7, "bounce": 0.0, "blast": 72.0, "dmg": 48.0, "color": Color("ffb52e")},
	{"name": "Cluster", "line": "Bursts into five little ones.", "how": "fling", "stock": 2, "r": 15.0, "g": 1.0, "fuse": 0.9, "bounce": 0.3, "blast": 56.0, "dmg": 26.0, "color": Color("9b5cf6")},
	{"name": "Bouncer", "line": "Bounces a lot. Big bang.", "how": "fling", "stock": 2, "r": 15.0, "g": 0.9, "fuse": 2.4, "bounce": 0.86, "blast": 98.0, "dmg": 58.0, "color": Color("2bb8d6")},
	{"name": "Gum", "line": "Splats into a lump you can hide behind or climb.", "how": "fling", "stock": 3, "r": 13.0, "g": 1.0, "fuse": 0.0, "bounce": 0.0, "blast": 62.0, "dmg": 0.0, "color": Color("ff8fc7")},
	{"name": "Sky laser", "line": "Tap where. Burns straight down.", "how": "spot", "stock": 1, "blast": 40.0, "dmg": 52.0, "color": Color("ff6bd0")},
	{"name": "Nuke", "line": "Tap where. Hits whatever it can see.", "how": "spot", "stock": 1, "blast": 178.0, "dmg": 85.0, "color": Color("ff5d73")},
	{"name": "Zip", "line": "Tap an open spot to pop up there.", "how": "spot", "stock": 1, "color": Color("37c98b")},
	{"name": "Snack", "line": "Eat it: 40 health back.", "how": "now", "stock": 1, "color": Color("ff9f45")},
	{"name": "Pass", "line": "End your turn here.", "how": "now", "stock": -1},
	{"name": "Mini", "line": "", "how": "", "stock": -1, "r": 7.0, "g": 1.0, "fuse": 0.0, "bounce": 0.0, "blast": 36.0, "dmg": 16.0, "color": Color("9b5cf6")},
]


## Stock both teams start with. kit: 0 normal, 1 basics only, 2 plenty, 3 unlimited
static func stock(kit: int) -> Array[int]:
	var out: Array[int] = []
	for i in COUNT:
		var n: int = DEF[i].stock
		if n > 0:
			match kit:
				1: n = 0
				2: n *= 3
				3: n = -1
		out.append(n)
	return out


static func draw(ci: CanvasItem, kind: int, c: Vector2, s: float, dim := 1.0) -> void:
	var col: Color = DEF[kind].get("color", Pal.INK)
	col = Color("b9b6cc").lerp(col, dim)
	var white := Color(1, 1, 1, 0.85)
	match kind:
		HOP:
			for i in 5:
				var k := i / 4.0
				Art.circle(ci, c + Vector2(lerpf(-s * 0.46, s * 0.42, k), s * 0.28 - sin(k * PI) * s * 0.6), s * (0.07 + 0.02 * i), Color(Color("5b54d6"), 0.35 + 0.13 * i))
			Art.circle(ci, c + Vector2(s * 0.42, s * 0.24), s * 0.2, Color("ffd84d"))
		POP, MINI:
			Art.circle(ci, c + Vector2(0, s * 0.06), s * 0.4, col)
			ci.draw_line(c + Vector2(s * 0.2, -s * 0.28), c + Vector2(s * 0.36, -s * 0.46), Color("d8b98a"), s * 0.1, true)
			Art.circle(ci, c + Vector2(s * 0.38, -s * 0.48), s * 0.09, Color("ffc53d"))
			Art.circle(ci, c + Vector2(-s * 0.14, -s * 0.1), s * 0.09, white)
		DART:
			var f := Vector2(1, -0.55).normalized()
			ci.draw_colored_polygon(PackedVector2Array([c + f * s * 0.5, c + f.orthogonal() * s * 0.24 - f * s * 0.14, c - f.orthogonal() * s * 0.24 - f * s * 0.14]), col)
			ci.draw_line(c - f * s * 0.14, c - f * s * 0.48, Color(col.darkened(0.25), 1.0), s * 0.14, true)
		DRILL:
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, s * 0.5), c + Vector2(-s * 0.3, -s * 0.04), c + Vector2(s * 0.3, -s * 0.04)]), Color("a7a3bd"))
			for i in 2:
				var hw := s * (0.22 - i * 0.1)
				ci.draw_line(c + Vector2(-hw, s * (0.08 + i * 0.16)), c + Vector2(hw, s * (0.14 + i * 0.16)), Color.WHITE, s * 0.06, true)
			Ui.rrect(ci, Rect2(c + Vector2(-s * 0.32, -s * 0.42), Vector2(s * 0.64, s * 0.4)), col, s * 0.12)
		CLUSTER:
			Art.circle(ci, c, s * 0.42, col)
			for i in 3:
				Art.circle(ci, c + Vector2.from_angle(-PI * 0.5 + i * TAU / 3.0) * s * 0.2, s * 0.11, white)
		BOUNCE:
			Art.circle(ci, c, s * 0.42, col)
			ci.draw_arc(c, s * 0.26, 0.4, 3.4, 18, white, s * 0.1, true)
		GUM:
			Art.circle(ci, c + Vector2(-s * 0.14, s * 0.06), s * 0.3, col)
			Art.circle(ci, c + Vector2(s * 0.18, s * 0.1), s * 0.26, col)
			Art.circle(ci, c + Vector2(s * 0.02, -s * 0.18), s * 0.27, col)
			Art.circle(ci, c + Vector2(-s * 0.1, -s * 0.2), s * 0.08, white)
		LASER:
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.14, -s * 0.5), c + Vector2(s * 0.14, -s * 0.5), c + Vector2(s * 0.2, s * 0.34), c + Vector2(-s * 0.2, s * 0.34)]), col)
			ci.draw_line(c + Vector2(0, -s * 0.48), c + Vector2(0, s * 0.34), Color(1, 1, 1, 0.9), s * 0.12, true)
			Art.ellipse(ci, c + Vector2(0, s * 0.38), s * 0.42, s * 0.12, col)
		NUKE:
			var can := PackedVector2Array()
			for i in 13:
				var a := PI + PI * i / 12.0
				can.append(c + Vector2(cos(a) * s * 0.44, -s * 0.08 + sin(a) * s * 0.4))
			ci.draw_colored_polygon(can, col)
			for sx: float in [-0.4, 0.4]:
				ci.draw_line(c + Vector2(sx * s, -s * 0.08), c + Vector2(sx * s * 0.3, s * 0.22), Color("8d8aa6"), s * 0.05, true)
			Art.ellipse(ci, c + Vector2(0, s * 0.3), s * 0.18, s * 0.22, Color("3a3560").lerp(Color("b9b6cc"), 1.0 - dim))
		ZIP:
			ci.draw_arc(c, s * 0.38, 0.2, TAU - 1.0, 26, col, s * 0.12, true)
			ci.draw_arc(c, s * 0.18, 2.2, TAU + 1.0, 20, col.lightened(0.25), s * 0.1, true)
		SNACK:
			Ui.rrect(ci, Rect2(c + Vector2(-s * 0.36, -s * 0.26), Vector2(s * 0.72, s * 0.64)), col, s * 0.16)
			Ui.rrect(ci, Rect2(c + Vector2(-s * 0.3, -s * 0.46), Vector2(s * 0.6, s * 0.2)), col.darkened(0.25), s * 0.07)
			Art.heart(ci, c + Vector2(0, s * 0.06), s * 0.2, Color.WHITE)
		END:
			var ic := Pal.INK.lerp(Color("b9b6cc"), 1.0 - dim)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.4, -s * 0.36), c + Vector2(s * 0.12, 0), c + Vector2(-s * 0.4, s * 0.36)]), ic)
			Ui.rrect(ci, Rect2(c + Vector2(s * 0.18, -s * 0.36), Vector2(s * 0.16, s * 0.72)), ic, s * 0.05)
