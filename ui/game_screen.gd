class_name GameScreen
extends Control
## Base for every puzzle: header, rule line, play area, tool buttons, result sheets,
## and the puzzle sheet (difficulty slider, codes, history).
##
## Subclasses override the underscored hooks below and call win() / lose().

signal closed
signal won

const COL_W := 680.0
const UNDO_KEEP := 300           # undo steps kept for Continue

var info := {}
var diff := 3                # 1..10
var seed_value := 0
var opts := 0                # packed options, see Rules
var accent := Pal.BRAND
var dark := false
var ink := Pal.INK
var over := false            # true while generating, or in a win/lose sequence
var paused := false          # a sheet is open over the board
var elapsed := 0.0
var hints := 0               # given this round
var hints_ok := false        # the player has agreed to hints this round
var tools: Array[String] = ["undo", "restart", "hint"]
var rule := ""
var help := ""               # the "?" sheet; defaults to Help.TEXT for this game
var show_clock := true       # small play timer in the header; games with their own HUD turn it off
var play: Control            # subclasses put their board in here
var column := Rect2()        # the content column, in screen coords

var _title: Label
var _pill: JuicyButton
var _rule: Label
var _back: JuicyButton
var _mute: JuicyButton
var _help: JuicyButton
var _timer: Label
var _timer_secs := -1
var _tool_btns: Array[JuicyButton] = []
var _toast: Label
var _busy: Busy
var _queued: Array = []      # [seed, diff, opts] asked for while one was still generating
var _generating := false
var _fresh := true           # the next load may pick up a half-played board


# --- hooks -------------------------------------------------------------------

## Create nodes once. `play` exists but has no size yet.
func _setup() -> void:
	pass

## Build the puzzle from `diff` and `rng()`. May await (generators are time-sliced).
func _start() -> void:
	pass

## Called when the play area changes size.
func _layout_play() -> void:
	pass

func _on_undo() -> void:
	pass

func _on_hint() -> void:
	pass

func _on_restart() -> void:
	pass

## Everything needed to carry on from here later, or null if this game just starts over.
func _state() -> Variant:
	return null

## Undo of the above, called right after _start().
func _resume(_s: Variant) -> void:
	pass

## The game's undo stack (the live array), so Continue can bring it back too.
func _undo_stack() -> Variant:
	return null

## Add game-specific rows (toggles and so on) to the puzzle sheet.
func _sheet_extra(_s: Sheet) -> void:
	pass

## One short line under the slider. Also called off-tree.
func _describe(_d: int) -> String:
	return ""

## This game's options (Rules.row). Append-only. Also called off-tree.
func _options() -> Array[Dictionary]:
	return []


# --- lifecycle ---------------------------------------------------------------

class Busy:
	extends Control
	var color := Pal.INK
	var t := 0.0

	func _process(dt: float) -> void:
		if not visible:
			return
		t += dt
		modulate.a = clampf((t - 0.25) * 5.0, 0.0, 1.0) # only if it actually takes a moment
		queue_redraw()

	func _draw() -> void:
		for i in 3:
			var y := -maxf(0.0, sin(t * 5.0 - i * 0.7)) * 22.0
			Art.circle(self, size * 0.5 + Vector2((i - 1) * 40.0, y), 12.0, color)


func _ready() -> void:
	accent = info.get("color", Pal.BRAND)
	dark = info.get("dark", false)
	ink = Color.WHITE if dark else Pal.INK
	play = Control.new()
	play.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(play)

	_back = _round_button("back")
	_back.pressed.connect(func() -> void: closed.emit())
	_mute = _round_button("sound" if Save.sound else "mute")
	_mute.pressed.connect(func() -> void:
		Save.set_setting("sound", not Save.sound)
		_mute.icon = "sound" if Save.sound else "mute"
		Fx.punch(_mute))
	_title = Ui.label(info.get("title", ""), 34, ink)
	add_child(_title)
	_pill = JuicyButton.make("", "sliders", _btn_fill(), accent.darkened(0.15) if not dark else Color("ffc94d"))
	_pill.font_size = 21
	_pill.radius = 22
	_pill.depth = 4.0
	_pill.pressed.connect(open_puzzle_sheet)
	add_child(_pill)
	_setup()
	if help == "":
		help = Help.text_of(info.get("id", ""))
	if tools.is_empty():
		show_clock = false
	_help = JuicyButton.make("?", "", _btn_fill(), ink)
	_help.radius = 26
	_help.font_size = 30
	_help.depth = 4.0
	_help.visible = help != ""
	_help.pressed.connect(open_help)
	add_child(_help)
	_timer = Ui.label("", 24, Color("b9b4e6") if dark else Pal.MUTED)
	_timer.visible = show_clock
	add_child(_timer)
	_rule = Ui.label(rule, 24, Color("b9b4e6") if dark else Pal.MUTED, false)
	add_child(_rule)
	for id in tools:
		var b := JuicyButton.make(id.capitalize(), id, _btn_fill(), ink)
		b.pressed.connect(_tool.bind(id))
		add_child(b)
		_tool_btns.append(b)
	_toast = Ui.label("", 26, Color.WHITE)
	_toast.add_theme_stylebox_override("normal", Ui.box(Pal.INK if not dark else Color("3d3978"), 26))
	_toast.modulate.a = 0.0
	_toast.z_index = 20
	add_child(_toast)
	_busy = Busy.new()
	_busy.color = accent
	_busy.mouse_filter = MOUSE_FILTER_IGNORE
	_busy.visible = false
	add_child(_busy)

	resized.connect(_layout)
	_layout()
	_intro()
	load_puzzle.call_deferred(seed_value, diff)


func _btn_fill() -> Color:
	return Color("34316a") if dark else Pal.CARD


func _round_button(icon: String) -> JuicyButton:
	var b := JuicyButton.make("", icon, _btn_fill(), ink)
	b.radius = 26
	add_child(b)
	return b


func _layout() -> void:
	var ins := Ui.insets(self)
	var w := minf(size.x - 40.0, COL_W)
	column = Rect2((size.x - w) * 0.5, 20.0 + ins.x, w, size.y - 40.0 - ins.x - ins.y)
	var top := column.position.y
	Ui.place(_back, Rect2(column.position.x, top, 84, 84))
	Ui.place(_mute, Rect2(column.end.x - 84, top, 84, 84))
	Ui.place(_title, Rect2(column.position.x + 90, top - 6, w - 180, 44))
	Ui.place(_pill, Rect2(column.get_center().x - 150, top + 38, 300, 50))
	var side := (w - 300.0) * 0.5 - 84.0     # room between a corner button and the pill
	Ui.place(_timer, Rect2(column.position.x + 84, top + 38, side, 50))
	var hs := minf(56.0, side - 8.0)
	Ui.place(_help, Rect2(column.end.x - 84 - side * 0.5 - hs * 0.5, top + 36, hs, hs))
	var y := top + 102
	Ui.place(_rule, Rect2(column.position.x, y, w, 34))
	y += 46.0
	var bottom := column.end.y
	if not _tool_btns.is_empty():
		var gap := 16.0
		var bw := (w - gap * (_tool_btns.size() - 1)) / _tool_btns.size()
		for i in _tool_btns.size():
			Ui.place(_tool_btns[i], Rect2(column.position.x + i * (bw + gap), bottom - 84, bw, 84))
		bottom -= 84.0 + 22.0
	Ui.place(play, Rect2(column.position.x, y, w, bottom - y))
	Ui.place(_busy, play.get_rect())
	_layout_play()


func _intro() -> void:
	Fx.pop_in(_back, 0.1)
	Fx.pop_in(_mute, 0.15)
	Fx.slide_in(_title, Vector2(0, -24), 0.12)
	Fx.pop_in(_pill, 0.2)
	Fx.pop_in(_help, 0.22)
	for i in _tool_btns.size():
		Fx.slide_in(_tool_btns[i], Vector2(0, 60), 0.2 + i * 0.06)


func rng() -> RandomNumberGenerator:
	return Puzzle.rng(info.id, diff, seed_value)


func code() -> String:
	return Puzzle.code(info.id, diff, seed_value, opts)


## {key: value} for the options that aren't on their defaults.
func rules() -> Dictionary:
	return Rules.unpack(_options(), opts)


## Difficulty parameters with the player's options laid over them.
func tuned(p: Dictionary) -> Dictionary:
	p.merge(rules(), true)
	return p


## What the next new puzzle would be like at difficulty d.
func describe_next(d: int) -> String:
	var was := opts
	opts = Save.opts_of(info.id)
	var s := _describe(d)
	opts = was
	return s


## Put a specific puzzle on the table. Safe to call while another is still generating.
## Leave `p_opts` out to keep the options in play.
func load_puzzle(p_seed: int, p_diff: int, p_opts := -1) -> void:
	if p_opts < 0:
		p_opts = opts
	if _generating:
		_queued = [p_seed, p_diff, p_opts]
		return
	_generating = true
	over = true
	seed_value = p_seed
	diff = p_diff
	opts = p_opts
	_pill.text = "%s%s  ·  %s" % [Puzzle.name_of(diff), "" if opts == 0 else "+", Puzzle.tail(seed_value)]
	var table := Save.table(info.id, seed_value, diff, opts) if _fresh else {}
	_fresh = false
	Save.begin(info.id, seed_value, diff, opts)
	_busy.t = 0.0
	_busy.visible = true
	await _start()
	if not is_inside_tree():
		return
	_busy.visible = false
	elapsed = table.get("secs", 0.0)
	hints = table.get("hints", 0)
	hints_ok = hints > 0
	if table.get("state") != null:
		_resume(table.state)
		var u: Variant = _undo_stack()
		if u is Array and table.get("undo") is Array:
			(u as Array).assign(table.undo)
	_show_hints()
	over = false
	_generating = false
	Fx.poke() # a fresh board animates in even if generating took a while
	if not _queued.is_empty():
		var q := _queued
		_queued = []
		load_puzzle(q[0], q[1], q[2])


func new_puzzle(d := 0) -> void:
	if d > 0:
		Save.set_diff(info.id, d)
	_swap_to(Puzzle.new_seed(), Save.diff_of(info.id), Save.opts_of(info.id))


## load_puzzle with a quick fade so boards don't blink.
func _swap_to(p_seed: int, p_diff: int, p_opts := -1) -> void:
	over = true
	var t := create_tween()
	t.tween_property(play, "modulate:a", 0.0, Fx.d(0.18))
	await t.finished
	play.modulate.a = 1.0
	Fx.punch(_pill, 0.12)
	load_puzzle(p_seed, p_diff, p_opts)


func _tool(id: String) -> void:
	if over or paused:
		return
	match id:
		"undo": _on_undo()
		"hint": _ask_hint()
		"restart": _on_restart()


## Hints are locked at the start of every round; asking once unlocks them.
func _ask_hint() -> void:
	if hints_ok:
		_on_hint()
		return
	var s := _sheet()
	s.add_title("Use a hint?")
	s.add_text("Hints are counted and shown when you finish this round.")
	s.add_button("Show me", "hint", accent, Color.WHITE, func() -> void:
		hints_ok = true
		_show_hints()
		_on_hint())
	s.add_button("Keep thinking", "close", Pal.BG, Pal.INK, func() -> void: pass)
	s.show_up()


## Games call this whenever a hint was really given.
func count_hint() -> void:
	hints += 1
	_show_hints()


func _show_hints() -> void:
	var at := tools.find("hint")
	if at < 0:
		return
	var b := _tool_btns[at]
	b.icon = "hint" if hints_ok else "lock"
	b.badge = str(hints) if hints > 0 else ""


func _hint_line() -> String:
	return "No hints used" if hints == 0 else "%d %s used" % [hints, "hint" if hints == 1 else "hints"]


## Remember this round so Continue can pick it up. Called when leaving or going to the background.
func store() -> void:
	if over or _generating or info.is_empty() or not is_node_ready():
		return
	var t := {"seed": seed_value, "diff": diff, "opts": opts, "gen": info.gen, "state": _state(),
		"hints": hints, "secs": elapsed}
	var u: Variant = _undo_stack()
	if u is Array and not u.is_empty():
		t["undo"] = (u as Array).slice(-UNDO_KEEP).duplicate(true)
	Save.tables[info.id] = t
	Save.flush()


func _exit_tree() -> void:
	store()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		store()


func toast(text: String, secs := 1.6) -> void:
	_toast.text = text
	var tw := Ui.BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 56.0
	Ui.place(_toast, Rect2(size.x * 0.5 - tw * 0.5, play.position.y - 8.0, tw, 56))
	move_child(_toast, -1)
	var t := Fx.pop_in(_toast, 0.0, 0.7, 0.3)
	t.tween_interval(secs)
	t.tween_property(_toast, "modulate:a", 0.0, 0.25)


## Subclasses that override _process must call super.
func _process(dt: float) -> void:
	if not over and not paused:
		elapsed += minf(dt, 0.1)
	if show_clock and _timer:
		var secs := int(elapsed)
		if secs != _timer_secs:
			_timer_secs = secs
			_timer.text = Puzzle.clock(secs)


# --- puzzle sheet ------------------------------------------------------------

func _sheet() -> Sheet:
	var s := Sheet.open(self)
	s.dismissable = true
	paused = true
	s.dismissed.connect(func() -> void: paused = false)
	return s


func open_puzzle_sheet() -> void:
	if over or paused:
		return
	var s := _sheet()
	s.add_title(info.title)
	var sl := StepSlider.new().setup(Save.diff_of(info.id), accent, describe_next)
	s.add_item(sl, 146, 18)
	_sheet_extra(s)
	s.add_button("New puzzle", "next", accent, Color.WHITE, func() -> void: new_puzzle(sl.value))
	if not tools.has("restart"):
		s.add_button("Start over", "restart", Pal.BG, Pal.INK, _on_restart)
	var here := s.add_button(code(), "copy", Pal.BG, Pal.INK, Callable(), false)
	here.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(code())
		here.text = "Copied!"
		Fx.punch(here, 0.06)
		await get_tree().create_timer(1.2).timeout
		if is_instance_valid(here):
			here.text = code())
	StartSheet.options_pair(s, self, self, func(o: int) -> void:
		s.close()
		_swap_to(seed_value, diff, o),
		func() -> void:
			s.close()
			open_history())
	s.show_up()


func open_help() -> void:
	if paused or help == "":
		return
	var s := _sheet()
	s.add_title(info.title)
	for para in help.split("

"):
		s.add_para(para, para.begins_with("Goal:"))
	s.add_button("Got it", "check", accent, Color.WHITE, func() -> void: pass)
	s.show_up()


func open_history() -> void:
	paused = true
	HistorySheet.open(self, info, [seed_value, diff, opts], _swap_to).dismissed.connect(func() -> void: paused = false)


## Top-most open sheet, if any. The Android back key asks for this.
func open_sheet() -> Sheet:
	for i in range(get_child_count() - 1, -1, -1):
		var s := get_child(i) as Sheet
		if s and not s.is_closing():
			return s
	return null


# --- results -----------------------------------------------------------------

## `delay` gives the board time to celebrate first.
func win(delay := 0.9, line := "") -> void:
	if over:
		return
	over = true
	Fx.poke()
	won.emit()
	var secs := maxi(1, roundi(elapsed))
	var row := Save.find(info.id, seed_value, diff, opts)
	var old_best: int = row[Save.H_BEST] if not row.is_empty() else 0
	var before: Array = Save.marbles.duplicate()
	var first := Save.complete(info.id, seed_value, diff, secs, opts)
	Sfx.play("win")
	Save.buzz(30)
	var fest: Array = [accent, accent.lightened(0.35), Color("ffc53d"), Color("4d9bff"), Color("ff8fc7")]
	Confetti.burst(self, Vector2(size.x * 0.5, play.position.y + play.size.y * 0.55), fest, 70, 1150.0)
	await get_tree().create_timer(Fx.d(delay)).timeout
	if not is_inside_tree():
		return
	var s := Sheet.open(self)
	s.add_title(["Solved!", "Lovely!", "Nice one!", "Sweet!"].pick_random(), accent.darkened(0.12))
	if line == "":
		line = "%s in %s" % [Puzzle.name_of(diff), Puzzle.clock(secs)]
		if not first and old_best > 0:
			line += "  ·  new best!" if secs < old_best else "  ·  best %s" % Puzzle.clock(old_best)
	s.add_text(line)
	if tools.has("hint"):
		s.add_text(_hint_line())
	var jar := JarView.new()
	jar.interactive = false
	s.add_item(jar, 230, 22)
	jar.lid_open = 1.0
	# always leave room to see the new marble land
	jar.set_marbles(before.slice(maxi(0, before.size() - Save.JAR_CAP + 1)), false)
	var sl := StepSlider.new().setup(Save.diff_of(info.id), accent, describe_next)
	s.add_item(sl, 146, 14)
	s.add_button("Next puzzle", "next", accent, Color.WHITE, func() -> void: new_puzzle(sl.value))
	s.add_button("Home", "home", Pal.BG, Pal.INK, func() -> void:
		Save.set_diff(info.id, sl.value)
		closed.emit())
	s.show_up()
	if not first:
		return # replays are for fun; one marble per puzzle
	await get_tree().create_timer(Fx.d(0.55)).timeout
	if is_instance_valid(jar):
		jar.drop_one(Games.index_of(info.id))


func lose(title: String, line: String, can_undo := false) -> void:
	if over:
		return
	over = true
	Fx.poke()
	Save.tables.erase(info.id) # Continue starts this one over
	Sfx.play("bad")
	Save.buzz(40)
	await get_tree().create_timer(Fx.d(0.5)).timeout
	if not is_inside_tree():
		return
	var s := Sheet.open(self)
	s.add_title(title)
	s.add_text(line)
	s.add_button("Try again", "restart", accent, Color.WHITE, func() -> void:
		over = false
		_on_restart())
	if can_undo:
		s.add_button("Undo one step", "undo", Pal.BG, Pal.INK, func() -> void:
			over = false
			_on_undo())
	s.add_button("New puzzle", "next", Pal.BG, Pal.INK, func() -> void: new_puzzle())
	s.add_button("Home", "home", Pal.BG, Pal.INK, func() -> void: closed.emit())
	s.show_up()


## Generators call this between chunks so a frame never hitches.
## Usage: `clock = await host.breathe(clock)`.
func breathe(since: int, budget_ms := 10) -> int:
	if Time.get_ticks_msec() - since < budget_ms or not is_inside_tree():
		return since
	await get_tree().process_frame
	return Time.get_ticks_msec()
