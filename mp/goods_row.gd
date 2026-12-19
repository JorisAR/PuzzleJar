class_name GoodsRow
extends Control
## Five goods to count out: tap one to add it, tap the minus under it to take one back.

signal changed

const H := 158.0

var label := ""
var count: Array = [0, 0, 0, 0, 0]
var most: Array = [19, 19, 19, 19, 19]  ## how many of each there are
var total := 99                         ## how many may be picked altogether; with 1, a tap swaps the pick
var show_most := false


func setup(text: String, limit: Array, all := 99, show := false) -> GoodsRow:
	label = text
	most = limit
	total = all
	show_most = show
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	return self


func sum() -> int:
	return count[0] + count[1] + count[2] + count[3] + count[4]


func clear() -> void:
	count = [0, 0, 0, 0, 0]
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if not mb or mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed or mb.position.y < 30.0:
		return
	accept_event()
	var g := clampi(int(mb.position.x / size.x * 5.0), 0, 4)
	if mb.position.y > 116.0:
		if count[g] == 0:
			return
		count[g] -= 1
		Sfx.play("tap", 0.85)
	else:
		if total == 1 and count[g] == 0:
			count = [0, 0, 0, 0, 0]
		if count[g] >= int(most[g]) or sum() >= total:
			Sfx.play("bad", 1.4, -6.0)
			return
		count[g] += 1
		Sfx.play("tap", 1.0 + count[g] * 0.06)
	Save.buzz(8)
	queue_redraw()
	changed.emit()


func _draw() -> void:
	draw_string(Ui.BOLD, Vector2(4, 22), label, HORIZONTAL_ALIGNMENT_LEFT, size.x, 23, Pal.INK)
	var w := size.x / 5.0
	for g in 5:
		var r := Rect2(g * w + 4, 34, w - 8, 80)
		var on: bool = count[g] > 0
		var none := int(most[g]) == 0
		Ui.rrect(self, r, IsleArt.LAND[g].lerp(Color.WHITE, 0.25 if on else 0.65), 20)
		var c := r.get_center()
		draw_set_transform(Vector2.ZERO)
		IsleArt.good(self, g, c - Vector2(0, 8 if show_most else 0), 20)
		if none:
			Ui.rrect(self, r, Color(Pal.CARD, 0.65), 20)
		elif show_most:
			Ui.text_centered(self, Ui.REG, "have %d" % int(most[g]), Vector2(c.x, r.end.y - 13), 17, Pal.INK)
		if on:
			Art.circle(self, Vector2(r.end.x - 12, r.position.y + 10), 18, Pal.INK)
			Ui.text_centered(self, Ui.BOLD, str(count[g]), Vector2(r.end.x - 12, r.position.y + 10), 22, Color.WHITE)
			Ui.rrect(self, Rect2(c.x - 28, 120, 56, 32), Pal.BG, 14)
			draw_line(Vector2(c.x - 9, 136), Vector2(c.x + 9, 136), Pal.INK, 5.0, true)
