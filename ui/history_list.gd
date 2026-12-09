class_name HistoryList
extends Control
## Past puzzles, newest first. One control that draws only the visible rows, so a
## couple of thousand entries cost nothing. Lives inside a ScrollContainer.

signal chosen(row: Array)

const ROW := 92.0

var id := ""
var accent := Pal.BRAND
var rows: Array = []
var now_playing: Array = []     # [seed, diff, opts]
var _press := -1
var _press_at := Vector2.ZERO
var _moved := false


func setup(game_id: String, color: Color, playing: Array) -> HistoryList:
	id = game_id
	accent = color
	now_playing = playing
	rows = Save.history(game_id).duplicate()
	rows.reverse()
	custom_minimum_size.y = maxf(ROW, rows.size() * ROW)
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_PASS
	return self


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press = floori(e.position.y / ROW)
			_press_at = e.global_position
			_moved = false
		elif _press >= 0:
			var hit := _press
			_press = -1
			if not _moved and hit < rows.size():
				chosen.emit(rows[hit])
		queue_redraw()
	elif e is InputEventMouseMotion and _press >= 0 and e.global_position.distance_to(_press_at) > 14.0:
		_moved = true # it's a scroll, not a tap
		_press = -1
		queue_redraw()


func _ready() -> void:
	# Only the visible rows are drawn, so redraw when the list scrolls.
	var sc := get_parent() as ScrollContainer
	if sc:
		sc.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: queue_redraw())
		sc.resized.connect(queue_redraw)


func _draw() -> void:
	if rows.is_empty():
		Ui.text_centered(self, Ui.REG, "Nothing here yet", Vector2(size.x * 0.5, ROW * 0.5), 24, Pal.MUTED)
		return
	var sc := get_parent() as ScrollContainer
	var top := float(sc.scroll_vertical) if sc else 0.0
	var view := sc.size.y if sc else size.y
	var gen: int = Games.by_id(id).gen
	for i in range(maxi(0, floori(top / ROW)), mini(rows.size(), ceili((top + view) / ROW) + 1)):
		var r: Array = rows[i]
		var box := Rect2(0, i * ROW + 4, size.x - 14, ROW - 12)
		var here: bool = now_playing == [r[Save.H_SEED], r[Save.H_DIFF], r[Save.H_OPTS]]
		Ui.rrect(self, box, accent.lightened(0.82) if here or _press == i else Pal.BG, 22)
		var c := Vector2(box.position.x + 42, box.get_center().y)
		if r[Save.H_SOLVED] > 0:
			Art.circle(self, c, 21, accent)
			Icons.draw(self, "check", c, 24, Color.WHITE)
		else:
			draw_arc(c, 19, 0, TAU, 32, Color(Pal.MUTED, 0.5), 4.0, true)
		draw_string(Ui.BOLD, Vector2(box.position.x + 78, c.y - 4), Puzzle.code(id, r[Save.H_DIFF], r[Save.H_SEED], r[Save.H_OPTS]), HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Pal.INK)
		var sub := "%s  ·  %s" % [Puzzle.name_of(r[Save.H_DIFF]), _when(r[Save.H_OPENED])]
		if here:
			sub += "  ·  playing now"
		elif r[Save.H_GEN] != gen:
			sub += "  ·  may differ" # generator changed since
		draw_string(Ui.REG, Vector2(box.position.x + 78, c.y + 25), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Pal.MUTED)
		if r[Save.H_BEST] > 0:
			var t := Puzzle.clock(r[Save.H_BEST])
			var w := Ui.BOLD.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
			draw_string(Ui.BOLD, Vector2(box.end.x - 22 - w, c.y + 9), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, accent.darkened(0.15))


static func _when(unix: int) -> String:
	var bias: int = Time.get_time_zone_from_system().bias * 60
	var today := floori((Time.get_unix_time_from_system() + bias) / 86400.0)
	var days := today - floori((unix + bias) / 86400.0)
	if days <= 0:
		return "today"
	if days == 1:
		return "yesterday"
	if days < 7:
		return "%d days ago" % days
	var d := Time.get_date_dict_from_unix_time(unix + bias)
	const M: Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%d %s %d" % [d.day, M[int(d.month) - 1], d.year]
