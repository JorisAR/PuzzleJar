class_name Standings
extends Control
## Who came where: place, colour, name and what they ended on. Made from a MpHistory row, so the end screen
## and an old result look the same.

const ROW := 62.0

var row := {}


func setup(r: Dictionary) -> Standings:
	row = r
	mouse_filter = MOUSE_FILTER_IGNORE
	return self


func full() -> float:
	return row.seats.size() * ROW


func _draw() -> void:
	var y := 0.0
	var place := 0
	for i: int in row.rank:
		place += 1
		var s: Dictionary = row.seats[i]
		var first: bool = int(row.w) == i
		var col: Color = Pal.CANDY[posmod(int(s.c), Pal.CANDY.size())]
		var r := Rect2(0, y, size.x, ROW - 8.0)
		Ui.rrect(self, r, col.lerp(Color.WHITE, 0.8) if first else Pal.BG, 22)
		var mid := r.get_center().y
		if first:
			Icons.draw(self, "trophy", Vector2(32, mid), 28, Color("e8a317"))
		else:
			Ui.text_centered(self, Ui.BOLD, "–" if int(row.w) < 0 else str(place), Vector2(32, mid), 24, Pal.MUTED)
		Art.marble(self, Vector2(74, mid), 15, col)
		var info := str(s.i)
		var iw := Ui.REG.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		var who := str(s.n) + ("  (you)" if i == int(row.me) else "")
		draw_string(Ui.BOLD, Vector2(102, mid + 9), who, HORIZONTAL_ALIGNMENT_LEFT, size.x - 102 - iw - 34, 26, Pal.INK)
		draw_string(Ui.REG, Vector2(size.x - 20 - iw, mid + 8), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Pal.MUTED)
		y += ROW
