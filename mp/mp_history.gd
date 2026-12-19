class_name MpHistory
## Every finished table game, oldest first, in one small file. A row is a Dictionary:
##   id   the game's own number, so hearing a result twice doesn't count it twice
##   g    which game, o its options, t when (unix), secs how long
##   w    winning seat or -1, me my seat, rank seats from first to last
##   seats  [{n name, k kind, lv bot level, c colour, p player id, i result line}]

const PATH := "user://mp_history.dat"
const MAX := 500

static var _rows: Array = []
static var _loaded := false


static func rows() -> Array:
	if not _loaded:
		_loaded = true
		if Save.persist and FileAccess.file_exists(PATH):
			var f := FileAccess.open(PATH, FileAccess.READ)
			var v: Variant = f.get_var() if f else null
			if v is Array:
				_rows = v.filter(func(r: Variant) -> bool: return r is Dictionary and r.has("g") and r.has("seats"))
	return _rows


## Writes down the game that just ended. {} if it already was.
static func add(m: MpMatch) -> Dictionary:
	if rows().any(func(r: Dictionary) -> bool: return r.id == m.gid):
		return {}
	var seats: Array = []
	for i in m.seats.size():
		var s: Dictionary = m.seats[i]
		seats.append({"n": s.name, "k": s.k, "lv": int(s.lv), "c": int(s.c), "p": s.pid, "i": m.game.seat_info(m.state, i)})
	var row := {"id": m.gid, "g": m.game.id, "o": m.opts, "t": int(Time.get_unix_time_from_system()), "secs": int(m.secs),
		"w": m.game.winner(m.state), "me": m.my_seat, "rank": m.game.standing(m.state), "seats": seats}
	_rows.append(row)
	while _rows.size() > MAX:
		_rows.pop_front()
	_write()
	return row


static func _write() -> void:
	if not Save.persist:
		return
	# write beside, then swap, so a kill mid-write can't eat the history
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_var(_rows)
	f.close()
	DirAccess.rename_absolute(PATH + ".tmp", PATH)


static func won(r: Dictionary) -> bool:
	return int(r.w) >= 0 and int(r.w) == int(r.me)


## A win that counts for a marble: somebody else (a bot, or a person elsewhere) had to lose.
static func earns(r: Dictionary) -> bool:
	if not won(r):
		return false
	for i in r.seats.size():
		if i != int(r.me) and r.seats[i].k in ["bot", "human"]:
			return true
	return false


## [played, won], for one game or for all of them.
static func record(game := "") -> Array:
	var n := 0
	var w := 0
	for r: Dictionary in rows():
		if game == "" or r.g == game:
			n += 1
			w += 1 if won(r) else 0
	return [n, w]


## [I won, they won] in games we both sat at.
static func against(pid: String) -> Array:
	var mine := 0
	var theirs := 0
	for r: Dictionary in rows():
		for i in r.seats.size():
			if r.seats[i].k == "human" and r.seats[i].p == pid:
				mine += 1 if won(r) else 0
				theirs += 1 if int(r.w) == i else 0
	return [mine, theirs]


## "You won", "Pip won", "Draw".
static func headline(r: Dictionary) -> String:
	if int(r.w) < 0:
		return "Draw"
	return "You won" if won(r) else "%s won" % r.seats[int(r.w)].n


static func others(r: Dictionary) -> String:
	var out: Array[String] = []
	for i in r.seats.size():
		if i != int(r.me):
			out.append(str(r.seats[i].n))
	return "with " + ", ".join(out)
