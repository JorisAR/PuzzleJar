extends Node
## Progress, settings and the puzzle history.
##
## Settings and counters live in one small ConfigFile. History is one binary file
## per game (an array of compact rows), so opening a puzzle never rewrites the rest.

signal settings_changed

const PATH := "user://puzzlejar.cfg"
const HISTORY_DIR := "user://history"
const HISTORY_MAX := 2000
const JAR_CAP := 36
const DEFAULT_DIFF := 3

## Columns of a history row.
enum { H_SEED, H_DIFF, H_OPENED, H_SOLVED, H_BEST, H_PLAYS, H_GEN, H_OPTS }

var solved := {}             # id -> how many different puzzles solved
var diffs := {}              # id -> slider position
var opts := {}               # id -> options for the next new puzzle (see Rules)
var current := {}            # id -> [seed, diff, opts] of the puzzle on the table
var marbles: Array = []      # game indices, in the order they were earned
var jars_filled := 0
var shelf: Array = []        # full jars, oldest first: {"m": game indices, "t": unix time filled}
var sound := true
var haptics := true
var thumb := false           # bomb games: thumb controls instead of fling
var aim_any := false         # Fuse Feud: aim from anywhere, two fingers look around
var stick_follow := false    # sticks trail the thumb instead of staying where you touched
var tables := {}             # id -> half-played board (see GameScreen.store)
var best := {}               # best_key() -> best arcade score
var calm := false            # "less motion"
var mp_tables := {}          # game id -> table put away half-played (MpMatch.store)
var mp_setup := {}           # game id -> who sat where last time
var mp_color := -1           # the colour I like to play, index into Pal.CANDY
var persist := true          # the test harness turns this off
var _hist := {}              # id -> Array of rows, oldest first


func _ready() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	solved = c.get_value("progress", "solved", {})
	diffs = c.get_value("progress", "diffs", {})
	opts = c.get_value("progress", "opts", {})
	current = c.get_value("progress", "current", {})
	marbles = c.get_value("progress", "marbles", [])
	jars_filled = c.get_value("progress", "jars_filled", 0)
	sound = c.get_value("settings", "sound", true)
	haptics = c.get_value("settings", "haptics", true)
	calm = c.get_value("settings", "calm", false)
	thumb = c.get_value("settings", "thumb", false)
	stick_follow = c.get_value("settings", "stick_follow", false)
	aim_any = c.get_value("settings", "aim_any", false)
	tables = c.get_value("progress", "tables", {})
	best = c.get_value("progress", "best", {})
	shelf = c.get_value("progress", "shelf", [])
	mp_tables = c.get_value("multiplayer", "tables", {})
	mp_setup = c.get_value("multiplayer", "setup", {})
	mp_color = c.get_value("multiplayer", "color", -1)
	# first-draft saves counted levels instead
	var levels: Dictionary = c.get_value("progress", "levels", {})
	for id: String in levels:
		if not solved.has(id):
			solved[id] = maxi(0, int(levels[id]) - 1)


func flush() -> void:
	if not persist:
		return
	var c := ConfigFile.new()
	c.set_value("progress", "solved", solved)
	c.set_value("progress", "diffs", diffs)
	c.set_value("progress", "opts", opts)
	c.set_value("progress", "current", current)
	c.set_value("progress", "marbles", marbles)
	c.set_value("progress", "jars_filled", jars_filled)
	c.set_value("settings", "sound", sound)
	c.set_value("settings", "haptics", haptics)
	c.set_value("settings", "calm", calm)
	c.set_value("settings", "thumb", thumb)
	c.set_value("settings", "stick_follow", stick_follow)
	c.set_value("settings", "aim_any", aim_any)
	c.set_value("progress", "tables", tables)
	c.set_value("progress", "best", best)
	c.set_value("progress", "shelf", shelf)
	c.set_value("multiplayer", "tables", mp_tables)
	c.set_value("multiplayer", "setup", mp_setup)
	c.set_value("multiplayer", "color", mp_color)
	c.save(PATH)


# --- puzzles -----------------------------------------------------------------

func diff_of(id: String) -> int:
	return clampi(int(diffs.get(id, DEFAULT_DIFF)), Puzzle.MIN_D, Puzzle.MAX_D)


func set_diff(id: String, d: int) -> void:
	if diff_of(id) != d:
		diffs[id] = d
		flush()


func opts_of(id: String) -> int:
	return int(opts.get(id, 0))


func set_opts(id: String, v: int) -> void:
	if opts_of(id) == v:
		return
	if v == 0:
		opts.erase(id)
	else:
		opts[id] = v
	flush()


## Scores only compete with scores made under the same options.
func best_key(id: String, o: int) -> String:
	return id if o == 0 else "%s#%d" % [id, o]


func solved_count(id: String) -> int:
	return int(solved.get(id, 0))


## [seed, diff, opts] of the puzzle left unfinished, or [].
func unfinished(id: String) -> Array:
	var cur: Array = current.get(id, []).duplicate()
	if cur.size() == 2: # saved before there were options
		cur.append(0)
	if cur.size() != 3:
		return []
	var row := find(id, cur[0], cur[1], cur[2])
	if not row.is_empty() and row[H_SOLVED] > 0 and table(id, cur[0], cur[1], cur[2]).is_empty():
		return []
	return cur


## A half-played board for exactly this puzzle, or {}.
func table(id: String, seed_value: int, d: int, o := 0) -> Dictionary:
	var t: Dictionary = tables.get(id, {})
	if t.get("seed") == seed_value and t.get("diff") == d and t.get("opts", 0) == o and t.get("gen") == Games.by_id(id).gen:
		return t
	return {}


## Called whenever a puzzle is put on the table. Records it straight away, so even
## puzzles you skip can be found again.
func begin(id: String, seed_value: int, d: int, o := 0) -> void:
	current[id] = [seed_value, d, o]
	var row := find(id, seed_value, d, o)
	var now := int(Time.get_unix_time_from_system())
	var list := history(id)
	if row.is_empty():
		row = [seed_value, d, now, 0, 0, 0, Games.by_id(id).gen, o]
	else:
		list.erase(row)
		row[H_OPENED] = now
		row[H_GEN] = Games.by_id(id).gen
	row[H_PLAYS] += 1
	list.append(row)
	_trim(list)
	_write_history(id)
	flush()


## Returns true the first time this exact puzzle is solved (that's what earns a marble).
func complete(id: String, seed_value: int, d: int, secs: int, o := 0) -> bool:
	var row := find(id, seed_value, d, o)
	var first: bool = row.is_empty() or row[H_SOLVED] == 0
	if not row.is_empty():
		row[H_SOLVED] += 1
		row[H_BEST] = secs if row[H_BEST] == 0 else mini(row[H_BEST], secs)
		_write_history(id)
	tables.erase(id)
	current.erase(id) # nothing left to continue
	if first:
		solved[id] = solved_count(id) + 1
		# A full jar stays put until the home screen has shelved it; any overflow
		# marbles simply start the next one.
		marbles.append(Games.index_of(id))
	flush()
	return first


func find(id: String, seed_value: int, d: int, o := 0) -> Array:
	var list := history(id)
	for i in range(list.size() - 1, -1, -1):
		if list[i][H_SEED] == seed_value and list[i][H_DIFF] == d and list[i][H_OPTS] == o:
			return list[i]
	return []


func history(id: String) -> Array:
	if not _hist.has(id):
		_hist[id] = _read_history(id)
	return _hist[id]


func _read_history(id: String) -> Array:
	var path := "%s/%s.dat" % [HISTORY_DIR, id]
	if not persist or not FileAccess.file_exists(path):
		return []
	var f := FileAccess.open(path, FileAccess.READ)
	var v: Variant = f.get_var() if f else null
	var out: Array = []
	if v is Array:
		for row: Variant in v:
			if row is Array and row.size() == 7: # saved before there were options
				row.append(0)
			if row is Array and row.size() == 8:
				out.append(row)
	return out


func _write_history(id: String) -> void:
	if not persist:
		return
	DirAccess.make_dir_recursive_absolute(HISTORY_DIR)
	var path := "%s/%s.dat" % [HISTORY_DIR, id]
	# write beside, then swap, so a kill mid-write can't eat the history
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_var(_hist[id])
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)


## Over the cap, drop the oldest unsolved puzzles first.
func _trim(list: Array) -> void:
	while list.size() > HISTORY_MAX:
		var at := 0
		for i in list.size() - 1:
			if list[i][H_SOLVED] == 0:
				at = i
				break
		list.remove_at(at)


# --- jar & settings ----------------------------------------------------------

## Returns true if a full jar was just moved to the shelf.
func shelve_if_full() -> bool:
	if marbles.size() < JAR_CAP:
		return false
	_restock_shelf()
	shelf.append({"m": marbles.slice(0, JAR_CAP), "t": int(Time.get_unix_time_from_system())})
	marbles = marbles.slice(JAR_CAP)
	jars_filled += 1
	flush()
	return true


## Every jar, oldest first, with the one being filled last: {"m", "t", "full"}.
func all_jars() -> Array:
	_restock_shelf()
	var out: Array = []
	for j: Dictionary in shelf:
		out.append({"m": j.m, "t": j.t, "full": true})
	out.append({"m": marbles.slice(0, JAR_CAP), "t": 0, "full": false})
	return out


## Jars filled before the shelf kept their marbles: rebuild them from the history, in the
## order puzzles were last opened. Close enough to how they were really earned.
func _restock_shelf() -> void:
	if shelf.size() >= jars_filled:
		return
	var earned: Array = []
	for i in Games.LIST.size():
		for row: Array in history(Games.LIST[i].id):
			if row[H_SOLVED] > 0:
				earned.append([row[H_OPENED], i])
	earned.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var at := shelf.size() * JAR_CAP
	while shelf.size() < jars_filled:
		var m: Array = []
		var t := 0
		for k in JAR_CAP:
			var e: Array = earned[at] if at < earned.size() else [t, 0 if earned.is_empty() else earned.back()[1]]
			m.append(e[1])
			t = maxi(t, int(e[0]))
			at += 1
		shelf.append({"m": m, "t": t})
	flush()


func buzz(ms := 12) -> void:
	if haptics and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


func set_setting(key: String, value: bool) -> void:
	set(key, value)
	flush()
	settings_changed.emit()
