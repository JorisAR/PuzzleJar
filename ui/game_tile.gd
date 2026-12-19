class_name GameTile
extends BaseButton
## One multiplayer game as a coloured tile: its picture, name and how many can play.

var game: MpGame
var _p := 0.0


func _init() -> void:
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button_down.connect(func() -> void: _go(1.0, 0.06))
	button_up.connect(func() -> void: _go(0.0, 0.3))
	pressed.connect(func() -> void:
		Sfx.play("pop")
		Save.buzz())


func _go(to: float, dur: float) -> void:
	if not is_inside_tree():
		return
	create_tween().tween_method(func(v: float) -> void:
		_p = v
		pivot_offset = size * 0.5
		scale = Vector2.ONE * (1.0 - 0.04 * v)
		queue_redraw(), _p, to, Fx.d(dur)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	if game == null:
		return
	var depth := 6.0
	var col := game.accent
	Ui.rrect(self, Rect2(0, depth, size.x, size.y - depth), col.darkened(0.2), 34)
	var face := Rect2(0, depth * _p, size.x, size.y - depth)
	Ui.rrect(self, face, col, 34)
	var ic := minf(face.size.x * 0.46, face.size.y * 0.5)
	Art.circle(self, Vector2(face.get_center().x, face.position.y + face.size.y * 0.4), ic * 0.62, Color(1, 1, 1, 0.18))
	game.draw_icon(self, Vector2(face.get_center().x, face.position.y + face.size.y * 0.4), ic)
	Ui.text_centered(self, Ui.BOLD, game.title, Vector2(face.get_center().x, face.end.y - 58), 30, Color.WHITE)
	Ui.text_centered(self, Ui.REG, _sub(), Vector2(face.get_center().x, face.end.y - 28), 20, Color(1, 1, 1, 0.8))


func _sub() -> String:
	var w: int = MpHistory.record(game.id)[1]
	return game.players_text() + ("" if w == 0 else "  ·  %d won" % w)
