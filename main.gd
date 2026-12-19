extends Control
## Screen stack with one transition: a circle that grows from wherever you tapped.

var current: Control
var busy := false
var _bg: ColorRect
var _host: Control
var _wipe: Wipe
var _drawn := 0
var _drawn_at := 0
var _update_found: JavaScriptObject   # kept, or the browser side loses it


class Wipe:
	extends Control
	var at := Vector2.ZERO
	var color := Color.WHITE
	var r := 0.0:
		set(v):
			r = v
			queue_redraw()

	func _draw() -> void:
		if r > 0.5:
			draw_circle(at, r, color, true, -1.0, true)


func _ready() -> void:
	get_window().window_input.connect(func(_e: InputEvent) -> void: Fx.poke())
	Fx.poke()
	_bg = ColorRect.new()
	_bg.color = Pal.BG
	_bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_bg)
	_bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_host = Control.new()
	add_child(_host)
	_host.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_wipe = Wipe.new()
	_wipe.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_wipe)
	_wipe.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if OS.has_feature("web"):
		_update_found = JavaScriptBridge.create_callback(func(_a: Array) -> void: _take_update())
		var up := JavaScriptBridge.get_interface("pjUpdate")
		if up:
			up.found = _update_found
		_ask_update()
	_show(_make_home(), Pal.BG)
	if not Net.link.is_empty():
		open_multiplayer.call_deferred() # opened from a shared link: go straight to the multiplayer screen


func _make_home() -> Control:
	var h := HomeScreen.new()
	h.picked.connect(_play)
	h.table_games.connect(open_multiplayer)
	return h


func _show(s: Control, bg: Color) -> void:
	if current:
		current.queue_free()
	current = s
	s.set_anchors_preset(PRESET_TOP_LEFT)
	s.size = size # so _ready can lay out and start its entrance straight away
	_host.add_child(s)
	Fx.poke()
	s.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_bg.color = bg


func _play(id: String, seed_value: int, d: int, o: int, from: Vector2) -> void:
	open_game(id, from, [seed_value, d, o])


## `what` is [seed, diff, opts]; leave it out for "carry on, or something fresh".
func open_game(id: String, from: Vector2, what: Array = []) -> void:
	if busy:
		return
	var info := Games.by_id(id)
	var scene: PackedScene = load(info.scene)
	var g: GameScreen = scene.instantiate()
	g.info = info
	if what.is_empty():
		what = Save.unfinished(id)
	if what.is_empty():
		what = [Puzzle.new_seed(), Save.diff_of(id), Save.opts_of(id)]
	g.seed_value = what[0]
	g.diff = what[1]
	g.opts = what[2]
	g.closed.connect(go_home)
	_transition(g, info.color, info.bg, from)


func open_multiplayer(from: Vector2 = Vector2(70, 70)) -> void:
	if busy:
		return
	var f := MpFriends.new()
	f.closed.connect(go_home)
	f.table.connect(func(req: Dictionary) -> void: open_table(req, Vector2(size.x * 0.5, size.y * 0.6)))
	_transition(f, Pal.BRAND, Pal.BG, from)


func open_table(req: Dictionary, from: Vector2) -> void:
	if busy:
		return
	var t := MpTable.new()
	t.req = req
	t.closed.connect(open_multiplayer)
	_transition(t, Pal.BRAND, Pal.BG, from)


func go_home() -> void:
	if not busy:
		_transition(_make_home(), Pal.BRAND, Pal.BG, Vector2(70, 70))


func _transition(to: Control, color: Color, bg: Color, from: Vector2) -> void:
	busy = true
	Sfx.play("whoosh")
	_wipe.mouse_filter = MOUSE_FILTER_STOP
	_wipe.at = from
	_wipe.color = color
	_wipe.modulate.a = 1.0
	var far := 0.0
	for c: Vector2 in [Vector2.ZERO, Vector2(size.x, 0), Vector2(0, size.y), size]:
		far = maxf(far, from.distance_to(c))
	var t := create_tween()
	t.tween_property(_wipe, "r", far + 4.0, Fx.d(0.34)).from(0.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	_show(to, bg)
	await get_tree().process_frame
	_wipe.mouse_filter = MOUSE_FILTER_IGNORE
	var t2 := create_tween()
	t2.tween_property(_wipe, "modulate:a", 0.0, Fx.d(0.28))
	await t2.finished
	_wipe.r = 0.0
	busy = false
	_take_update()


## Nothing has been drawn for a while and nobody is touching: tick slowly. Input pokes Fx,
## so the next touch is back to full speed within one slow tick.
func _process(_dt: float) -> void:
	var f := Engine.get_frames_drawn()
	if f != _drawn:
		_drawn = f
		_drawn_at = Time.get_ticks_msec()
	var still := Time.get_ticks_msec() - _drawn_at > 150
	var fps := 20 if still and not Fx.lively() else 60
	if Engine.max_fps != fps:
		Engine.max_fps = fps


## Web: is there a newer version? See tools/web_update.js, which calls back once it has fetched one.
func _ask_update() -> void:
	JavaScriptBridge.eval("window.pjUpdate && pjUpdate.check()")


## Switch to it, but only on the home screen, where a reload costs nothing.
func _take_update() -> void:
	if not OS.has_feature("web") or not JavaScriptBridge.eval("!!(window.pjUpdate && pjUpdate.ready)"):
		return
	await get_tree().create_timer(0.6).timeout # saves made on the way here get written first
	if current is HomeScreen and not busy and current.open_sheet() == null:
		JavaScriptBridge.eval("location.reload()")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and OS.has_feature("web") and is_node_ready():
		_ask_update() # an installed app can sit in the background for days without ever asking for news
		_take_update()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		_back()


func _back() -> void:
	var s: Sheet = current.open_sheet()
	if s and s.dismissable:
		s.close()
	elif current is GameScreen:
		go_home()
	elif current.has_method("back"):
		current.back()
	elif OS.has_feature("mobile"):
		get_tree().quit()
