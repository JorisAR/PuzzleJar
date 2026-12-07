class_name WordArt
## Shared drawing and the board canvas for the word games.


## A canvas that hands its input and drawing back to the game.
class Canvas:
	extends Control
	var game: Control

	func _gui_input(e: InputEvent) -> void:
		game._board_input(e)

	func _draw() -> void:
		game._draw_board(self)


static func canvas(game: GameScreen) -> Canvas:
	var c := Canvas.new()
	c.game = game
	game.play.add_child(c)
	return c


## A letter tile with a little depth under it.
static func tile(ci: CanvasItem, r: Rect2, ch: String, face: Color, ink: Color, lift := 0.0) -> void:
	var rad := r.size.x * 0.22
	Ui.rrect(ci, Rect2(r.position + Vector2(0, r.size.y * 0.08), r.size), face.darkened(0.2), rad)
	var top := Rect2(r.position - Vector2(0, lift), r.size)
	Ui.rrect(ci, top, face, rad)
	if ch != "":
		Ui.text_centered(ci, Ui.BOLD, ch.to_upper(), top.get_center() - Vector2(0, r.size.y * 0.02), int(r.size.y * 0.56), ink)


## An empty spot for a letter.
static func blank(ci: CanvasItem, r: Rect2, col: Color, ch := "", ink := Pal.MUTED) -> void:
	Ui.rrect(ci, r, col, r.size.x * 0.22)
	if ch != "":
		Ui.text_centered(ci, Ui.BOLD, ch.to_upper(), r.get_center() - Vector2(0, r.size.y * 0.02), int(r.size.y * 0.56), ink)


## Lays out chips of the given widths in centred rows. Returns their rects and the total height.
static func flow(widths: Array, width: float, h: float, gap: float, top := 0.0) -> Dictionary:
	var rows: Array = [[]]
	var rw: Array[float] = [0.0]
	for i in widths.size():
		var w: float = widths[i]
		if not rows.back().is_empty() and rw.back() + gap + w > width:
			rows.append([])
			rw.append(0.0)
		if not rows.back().is_empty():
			rw[rw.size() - 1] += gap
		rows.back().append(i)
		rw[rw.size() - 1] += w
	var rects: Array[Rect2] = []
	rects.resize(widths.size())
	var y := top
	for r in rows.size():
		var x := (width - rw[r]) * 0.5
		for i: int in rows[r]:
			rects[i] = Rect2(x, y, widths[i], h)
			x += widths[i] + gap
		y += h + gap
	return {"rects": rects, "height": y - top - gap if not widths.is_empty() else 0.0}
