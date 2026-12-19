class_name ColorRow
extends Control
## Pick a colour: one marble per candy colour. Locked ones belong to somebody online.

signal picked(c: int)

const H := 112.0

var choice := 0:
	set(v):
		choice = v
		queue_redraw()
var locked: Array = []


func _cell(i: int) -> Vector2:
	var w := size.x / Pal.CANDY.size()
	return Vector2((i + 0.5) * w, 74.0)


func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and mb.position.y > 34.0:
		var i := clampi(int(mb.position.x / size.x * Pal.CANDY.size()), 0, Pal.CANDY.size() - 1)
		if locked.has(i):
			Fx.shake(self, 1.0)
			Sfx.play("bad", 1.3)
			return
		choice = i
		Sfx.play("tap", 0.9 + i * 0.05)
		Save.buzz(8)
		picked.emit(i)


func _draw() -> void:
	draw_string(Ui.BOLD, Vector2(6, 26), "Colour", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Pal.INK)
	var r := minf(27.0, size.x / Pal.CANDY.size() * 0.38)
	for i in Pal.CANDY.size():
		var c := _cell(i)
		if i == choice:
			Art.circle(self, c, r + 8.0, Pal.INK)
			Art.circle(self, c, r + 4.0, Pal.CARD)
		if locked.has(i):
			Art.circle(self, c, r * 0.7, Color(Pal.CANDY[i], 0.3))
			Icons.draw(self, "lock", c, r, Pal.MUTED)
		else:
			Art.marble(self, c, r, Pal.CANDY[i])
