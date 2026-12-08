class_name Shelf
extends Control
@warning_ignore_start("integer_division")
## Every jar you've filled, on wooden shelves, plus the one you're filling now.
## Jars here are drawn still (no physics), so a long shelf costs nothing; tap one to
## take it down and shake it.

const PER_ROW := 3
const ROW_H := 250.0

var jars: Array = []
var _press := Vector2(-1, -1)


static func open(parent: Control) -> Sheet:
	var s := Sheet.open(parent, 640.0)
	s.dismissable = true
	s.add_title("Your shelf")
	var all := Save.all_jars()
	var full := all.size() - 1
	var n: int = (all.back().m as Array).size()
	s.add_text("%d full %s  ·  %d / %d in this one" % [full, "jar" if full == 1 else "jars", n, Save.JAR_CAP] if full > 0 \
		else "Fill your first jar to start the shelf: %d / %d" % [n, Save.JAR_CAP])
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.scroll_deadzone = 12
	var rows := ceili(all.size() / float(PER_ROW))
	var view_h := minf(ROW_H * rows + 10.0, maxf(ROW_H * 1.2, parent.size.y - 470.0))
	s.add_item(scroll, view_h, 16, 24)
	var sh := Shelf.new()
	sh.jars = all
	sh.mouse_filter = MOUSE_FILTER_PASS
	sh.custom_minimum_size = Vector2(scroll.size.x, ROW_H * rows + 10.0)
	sh.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(sh)
	# newest at the bottom, so start there
	scroll.set_deferred("scroll_vertical", int(sh.custom_minimum_size.y))
	s.add_button("Done", "check", Pal.BRAND, Color.WHITE, func() -> void: pass)
	s.show_up()
	return s


func _cell(i: int) -> Rect2:
	var w := size.x / PER_ROW
	return Rect2((i % PER_ROW) * w, (i / PER_ROW) * ROW_H, w, ROW_H)


func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if not mb or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_press = mb.position
	elif _press.x >= 0.0 and mb.position.distance_to(_press) < 14.0:
		_press = Vector2(-1, -1)
		for i in jars.size():
			if _cell(i).has_point(mb.position):
				_open_jar(i)
				return


func _draw() -> void:
	var rows := ceili(jars.size() / float(PER_ROW))
	for r in rows:
		var y := r * ROW_H + ROW_H - 64.0
		# plank
		Ui.rrect(self, Rect2(4, y + 6, size.x - 8, 20), Color("b98a5e"), 8)
		Ui.rrect(self, Rect2(4, y, size.x - 8, 18), Color("dcae7e"), 8)
	for i in jars.size():
		var c := _cell(i)
		var j: Dictionary = jars[i]
		var jar := Rect2(c.position + Vector2(c.size.x * 0.17, 8), Vector2(c.size.x * 0.66, ROW_H - 70.0))
		draw_jar(self, jar, j.m, j.full)
		var label := "Jar %d" % (i + 1) if j.full else "Filling"
		Ui.text_centered(self, Ui.BOLD, label, Vector2(c.get_center().x, c.end.y - 18.0), 21, Pal.INK)


static func when(t: int) -> String:
	if t <= 0:
		return ""
	var d := Time.get_date_dict_from_unix_time(t)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%s %d, %d" % [months[int(d.month) - 1], d.day, d.year]


## A still jar: marbles packed from the bottom, a little jitter so it doesn't look stacked.
static func draw_jar(ci: CanvasItem, r: Rect2, m: Array, lid: bool) -> void:
	var pad := r.size.x * 0.06
	var inner := Rect2(r.position + Vector2(pad, r.size.y * 0.14), r.size - Vector2(pad * 2.0, r.size.y * 0.14 + pad))
	var cr := r.size.x * 0.22
	Art.ellipse(ci, Vector2(r.get_center().x, r.end.y + 2), r.size.x * 0.45, r.size.x * 0.05, Color(Pal.INK, 0.08))
	var glass := Rect2(inner.position - Vector2(pad, pad * 0.4), inner.size + Vector2(pad * 2.0, pad * 1.4))
	Ui.rrect(ci, glass, Color(1, 1, 1, 0.8), cr)
	var rad := sqrt(inner.size.x * inner.size.y * 0.56 / (Save.JAR_CAP * PI)) * 1.08
	var per := maxi(1, int(inner.size.x / (rad * 2.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = m.size() * 7919 + (int(m[0]) if not m.is_empty() else 0)
	for i in m.size():
		var row := i / per
		var col := i % per
		var off := rad * (1.0 if row % 2 == 1 else 0.0) * 0.5
		var gap := (inner.size.x - rad * 2.0 - off) / maxf(1.0, per - 1.0)
		var x := inner.position.x + rad + off + col * gap
		var in_row := mini(per, m.size() - row * per)
		if in_row < per: # a part-filled top row sits in the middle
			x = inner.get_center().x + (col - (in_row - 1) * 0.5) * gap
		var y := inner.end.y - rad - row * rad * 1.75
		var p := Vector2(x, y) + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.0, 1.0))
		var g := Games.LIST[clampi(int(m[i]), 0, Games.LIST.size() - 1)]
		Art.marble(ci, p, rad, g.color, rng.randf() * TAU)
	var s := Ui.box(Color.WHITE, cr)
	s.draw_center = false
	s.set_border_width_all(int(maxf(2.0, pad * 0.45)))
	s.border_color = Color("cfcbea")
	ci.draw_style_box(s, glass)
	var hx := glass.position.x + pad * 1.6
	ci.draw_line(Vector2(hx, glass.position.y + cr * 0.8), Vector2(hx, glass.position.y + glass.size.y * 0.5), Color(1, 1, 1, 0.7), pad * 0.7, true)
	if lid:
		var lh := r.size.y * 0.09
		var lr := Rect2(glass.position.x + glass.size.x * 0.1, glass.position.y - lh * 0.8, glass.size.x * 0.8, lh)
		ci.draw_style_box(Ui.box(Pal.BRAND.darkened(0.15), lh * 0.4), Rect2(lr.position + Vector2(0, lh * 0.2), lr.size))
		ci.draw_style_box(Ui.box(Pal.BRAND, lh * 0.4), lr)


func _open_jar(i: int) -> void:
	var host := get_parent()
	while host and not (host is Sheet):
		host = host.get_parent()
	if host == null:
		return
	Sfx.play("pop")
	var j: Dictionary = jars[i]
	var s := Sheet.open(host.get_parent() as Control, 560.0)
	s.dismissable = true
	s.add_title("Jar %d" % (i + 1) if j.full else "This jar")
	var m: Array = j.m
	s.add_text(("Filled %s" % when(j.t)) if j.full and j.t > 0 else "%d / %d marbles" % [m.size(), Save.JAR_CAP])
	var jar := JarView.new()
	s.add_item(jar, 330, 12)
	jar.lid_open = 0.0 if j.full else 1.0
	jar.set_marbles(m, false)
	# who filled it
	var count := {}
	for v: Variant in m:
		count[int(v)] = int(count.get(int(v), 0)) + 1
	var top := count.keys()
	top.sort_custom(func(a: int, b: int) -> bool: return count[a] > count[b])
	var parts: Array[String] = []
	for k: int in top.slice(0, 3):
		parts.append("%s %d" % [Games.LIST[clampi(k, 0, Games.LIST.size() - 1)].title, count[k]])
	if not parts.is_empty():
		s.add_text("  ·  ".join(parts))
	s.add_button("Back", "back", Pal.BG, Pal.INK, func() -> void: pass)
	s.show_up()
