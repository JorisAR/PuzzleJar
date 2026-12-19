class_name MpMatch
extends RefCounted
## One table. The host owns the truth: it checks every move, runs the bots, and sends out the new state.
## Players only send "I'd like to play this" and draw whatever state comes back. With no room (a table with
## only bots and people on this device) the same code runs with nobody listening.
##
## Seats: {k, pid, name, lv, c}. k is "human" (pid says whose device), "local" (another person on the host's
## device), "bot" (lv 0..2), "open" (waiting for someone online) or "off". c is a colour, index into Pal.CANDY.
##
## Several people on one device: `here` is the seat the device is being held for. When only another local
## seat can move, `pass_to()` says who to hand it to; the table calls `take()` once they have it.
##
## The relay can drop or repeat messages, so: state carries a version and old ones are ignored; the host
## says its version every few seconds and a player who is behind asks again; a move is resent until the
## version moves on. Messages (k): join room state tick sync act hb leave bye kick color.

signal changed
signal acted(seat: int, action: Variant)
signal left(reason: String)

enum Phase { LOBBY, PLAY }

const PROTO := 2              ## both ends must speak the same version
const TICK_EVERY := 3.0
const AWAY_AFTER := 14.0
const RESEND := 1.2
const BOT_NAMES: Array[String] = ["Pip", "Mochi", "Biscuit", "Tofu", "Nougat", "Waffles"]

var game: MpGame
var room: NetRoom
var host := true
var me := ""
var my_name := ""
var my_color := -1          # the colour this player likes, -1 for whatever is free
var seats: Array = []
var my_seat := -1
var here := -1              # the local seat this device is showing
var phase := Phase.LOBBY
var state: Dictionary = {}
var v := 0
var first := 0
var opts := 0               # packed, see MpGames.options
var gid := 0                # names one game, so a result is only written down once
var secs := 0.0             # played so far
var host_away := false
var rng := RandomNumberGenerator.new()
var _bot_wait := 0.0
var _still := 0.0           # since anything happened
var _tick_in := 1.0
var _seen := {}             # host: pid -> seconds since heard
var _join_in := 0.0
var _join_tries := 0
var _hb_in := 3.0
var _since_host := 0.0
var _pend: Variant = null   # client: move waiting to be confirmed
var _pend_v := 0
var _pend_in := 0.0
var _pend_tries := 0
var _closed := false


static func host_game(g: MpGame, p_me: String, p_name: String, p_room: NetRoom) -> MpMatch:
	var m := MpMatch.new()
	m.game = g
	m.me = p_me
	m.my_name = p_name
	m.room = p_room
	m.rng.randomize()
	for i in g.max_players:
		m.seats.append({"k": "open" if i < g.default_players else "off", "pid": "", "name": "", "lv": 1, "c": i})
	m.seats[0] = {"k": "human", "pid": p_me, "name": p_name, "lv": 1, "c": 0}
	m.my_seat = 0
	m.here = 0
	if p_room:
		p_room.got.connect(m._on_msg)
	return m


static func join_game(g: MpGame, p_me: String, p_name: String, p_room: NetRoom) -> MpMatch:
	var m := MpMatch.new()
	m.game = g
	m.host = false
	m.me = p_me
	m.my_name = p_name
	m.room = p_room
	m.rng.randomize()
	p_room.got.connect(m._on_msg)
	m._join_in = 0.0
	return m


# --- putting a table away and taking it out again -----------------------------------------

## Only a table where everyone is on this device (or a bot) can be picked up again later.
func can_store() -> bool:
	return host and in_play() and not is_over() and not remote_humans()


func store() -> Dictionary:
	return {"gen": game.gen, "seats": seats.duplicate(true), "state": state.duplicate(true), "v": v, "first": first,
		"opts": opts, "gid": gid, "secs": secs, "t": int(Time.get_unix_time_from_system())}


## null if it doesn't fit this version of the game any more.
static func resume(g: MpGame, p_me: String, p_name: String, d: Dictionary) -> MpMatch:
	if d.get("gen") != g.gen or typeof(d.get("state")) != TYPE_DICTIONARY or typeof(d.get("seats")) != TYPE_ARRAY:
		return null
	var m := host_game(g, p_me, p_name, null)
	m.seats = d.seats.duplicate(true)
	m.state = d.state.duplicate(true)
	m.v = int(d.v)
	m.first = int(d.first)
	m.opts = int(d.opts)
	m.gid = int(d.gid)
	m.secs = float(d.secs)
	m.phase = Phase.PLAY
	m.my_seat = m._seat_of(p_me)
	m.here = m.my_seat if m.locals().size() < 2 else -1
	m._after_move()
	return m


# --- asking -------------------------------------------------------------------------------

func in_play() -> bool:
	return phase == Phase.PLAY


func is_over() -> bool:
	return phase == Phase.PLAY and game.winner(state) != -2


func turn() -> int:
	return game.turn(state) if phase == Phase.PLAY else -1


func actors() -> Array:
	return game.actors(state) if phase == Phase.PLAY else []


func joined() -> bool:
	return my_seat >= 0


func count_kind(k: String) -> int:
	var n := 0
	for s: Dictionary in seats:
		n += 1 if s.k == k else 0
	return n


func remote_humans() -> bool:
	return room != null and count_kind("human") > (1 if host else 0)


## Seats played on this device.
func locals() -> Array:
	var out: Array = []
	for i in seats.size():
		if (seats[i].k == "human" and seats[i].pid == me) or (host and seats[i].k == "local"):
			out.append(i)
	return out


## The local seat this device should be handed to before anything can happen, or -1.
func pass_to() -> int:
	var a := actors()
	if here >= 0 and a.has(here):
		return -1
	for i: int in locals():
		if i != here and a.has(i):
			return i
	return -1


func take(seat: int) -> void:
	if locals().has(seat):
		here = seat
		changed.emit()


## The state this device may show right now.
func shown() -> Dictionary:
	return game.view_state(state, here) if game.hidden else state


func name_of(i: int) -> String:
	return str(seats[i].name) if i >= 0 and i < seats.size() else ""


func color_of(i: int) -> Color:
	return Pal.CANDY[posmod(int(seats[i].get("c", i)), Pal.CANDY.size())] if i >= 0 and i < seats.size() else Pal.LINE


func rules() -> Dictionary:
	return Rules.unpack(MpGames.options(game), opts)


func away(seat: int) -> bool:
	if not host or seat < 0 or seat >= seats.size() or seats[seat].k != "human" or seats[seat].pid == me:
		return false
	return float(_seen.get(seats[seat].pid, 0.0)) > AWAY_AFTER


## Someone we are waiting for who has gone quiet, or -1.
func away_actor() -> int:
	for i: int in actors():
		if away(i):
			return i
	return -1


# --- host: setting up the table -------------------------------------------------------

func _blank(k: String, c: int) -> Dictionary:
	return {"k": k, "pid": "", "name": "", "lv": 1, "c": c}


func _bot_name() -> String:
	for n in BOT_NAMES:
		if not seats.any(func(x: Dictionary) -> bool: return x.name == n):
			return n
	return "Bot"


## Host, lobby: who sits in seat `i`: "open", "bot", "local" or "off" (only seats the game can do without).
## A person who was sitting there is sent away.
func set_seat(i: int, kind: String, lv := 1) -> void:
	if not host or phase != Phase.LOBBY or i <= 0 or i >= seats.size() or (kind == "off" and i < game.min_players):
		return
	var old: Dictionary = seats[i]
	if old.k == kind:
		old.lv = lv
	else:
		if old.k == "human":
			_say({"k": "kick", "pid": old.pid})
		var s := _blank(kind, int(old.c))
		s.lv = lv
		if kind == "bot":
			s.name = _bot_name()
		elif kind == "local":
			s.name = "Player %d" % (i + 1)
		seats[i] = s
	_send_room()
	changed.emit()


func rename_seat(i: int, n: String) -> void:
	if host and i > 0 and i < seats.size() and seats[i].k == "local" and n.strip_edges() != "":
		seats[i].name = n.strip_edges().left(14)
		_send_room()
		changed.emit()


## Picks a colour. Whoever had it gets the old one, unless that is a person online: theirs stays.
func set_color(i: int, c: int) -> void:
	if i < 0 or i >= seats.size() or c < 0 or c >= Pal.CANDY.size() or phase != Phase.LOBBY:
		return
	if not host:
		if i == my_seat:
			_say({"k": "color", "c": c})
		return
	for j in seats.size():
		if j != i and int(seats[j].c) == c:
			if color_locked(j):
				return
			seats[j].c = seats[i].c
	seats[i].c = c
	_send_room()
	changed.emit()


## Online people keep the colour they chose.
func color_locked(i: int) -> bool:
	return seats[i].k == "human" and seats[i].pid != me


func set_opts(packed: int) -> void:
	if host and phase == Phase.LOBBY:
		opts = packed
		_send_room()
		changed.emit()


## Host, lobby: makes sure another person can sit down. false if every seat is taken.
func open_seat() -> bool:
	if not host or phase != Phase.LOBBY:
		return false
	if count_kind("open") > 0:
		return true
	for i in seats.size():
		if seats[i].k == "off":
			set_seat(i, "open")
			return true
	return false


## Open seats nobody took become bots.
func start() -> void:
	if not host or phase != Phase.LOBBY:
		return
	for i in seats.size():
		if seats[i].k == "open":
			set_seat(i, "bot")
	seats = seats.filter(func(x: Dictionary) -> bool: return x.k != "off")
	first = rng.randi() % seats.size() if rules().get("starts") == "random" else 0
	_begin()


func rematch() -> void:
	if not host or not is_over():
		return
	match rules().get("starts", "turns"):
		"random":
			first = rng.randi() % seats.size()
		"loser":
			first = int(game.standing(state).back()) if game.winner(state) >= 0 else (first + 1) % seats.size()
		_:
			first = (first + 1) % seats.size()
	_begin()


## A table that was kept without a room gets one when people may join again.
func attach(p_room: NetRoom) -> void:
	room = p_room
	room.got.connect(_on_msg)


## Back to the lobby with the same people, to change seats or settings.
func reopen() -> void:
	if not host or not is_over():
		return
	phase = Phase.LOBBY
	while seats.size() < game.max_players:
		var free := 0
		while seats.any(func(x: Dictionary) -> bool: return int(x.c) == free):
			free += 1
		seats.append(_blank("off", free))
	_send_room()
	changed.emit()


func _begin() -> void:
	my_seat = _seat_of(me)
	here = my_seat if locals().size() < 2 or not game.hidden else -1
	first = first % seats.size()
	phase = Phase.PLAY
	gid = rng.randi() & 0x7fffffff
	secs = 0.0
	state = game.new_state(seats.size(), rng.randi(), first, rules())
	v += 1
	_send_state(null)
	_after_move()
	changed.emit()


# --- moves ----------------------------------------------------------------------------

func can_act() -> bool:
	return phase == Phase.PLAY and here >= 0 and _pend == null and game.can_act(state, here)


## The move of whoever holds this device.
func act(a: Variant) -> void:
	if not can_act():
		return
	if host:
		_commit(here, a)
	else:
		_pend = a
		_pend_v = v
		_pend_tries = 0
		_pend_in = RESEND
		_send_act()


func _send_act() -> void:
	if room:
		room.send({"k": "act", "s": my_seat, "a": _pend, "v": _pend_v})


func _commit(seat: int, a: Variant) -> bool:
	if not game.apply(state, seat, a):
		return false
	v += 1
	_send_state([seat, a])
	acted.emit(seat, a)
	_after_move()
	changed.emit()
	return true


func _after_move() -> void:
	_still = 0.0
	_bot_wait = 0.0
	if not host:
		return
	for i: int in actors():
		if seats[i].k == "bot":
			_bot_wait = rng.randf_range(game.bot_delay.x, game.bot_delay.y)
			return


## A tap while bots are thinking: get on with it.
func hurry() -> void:
	_bot_wait = minf(_bot_wait, 0.05)


func _run_bots() -> void:
	for i: int in actors():
		if seats[i].k != "bot":
			continue
		var a: Variant = game.bot(state, i, rng, int(seats[i].lv))
		if a != null and _commit(i, a):
			return
		push_warning("%s bot has no legal move: %s" % [game.id, a]) # would stall the table for good


# --- time -----------------------------------------------------------------------------

func tick(dt: float) -> void:
	if _closed:
		return
	if in_play() and not is_over():
		secs += dt
	if host:
		_host_tick(dt)
	else:
		_client_tick(dt)


func _host_tick(dt: float) -> void:
	for pid: String in _seen:
		_seen[pid] += dt
	if _bot_wait > 0.0:
		_bot_wait -= dt
		if _bot_wait <= 0.0:
			_run_bots()
	if room == null or not remote_humans():
		return
	_still += dt
	if in_play():
		var t := game.timeout(state)
		if not t.is_empty() and _still > float(t.secs) and color_locked(int(t.seat)):
			_commit(int(t.seat), t.a)
	_tick_in -= dt
	if _tick_in <= 0.0:
		_tick_in = TICK_EVERY
		room.send({"k": "tick", "v": v, "ph": phase})


func _client_tick(dt: float) -> void:
	_since_host += dt
	var gone := _since_host > AWAY_AFTER
	if gone != host_away:
		host_away = gone
		changed.emit()
	if not joined():
		_join_in -= dt
		if _join_in <= 0.0:
			_join_tries += 1
			if _join_tries > 10:
				_closed = true
				left.emit("Couldn't find that table")
				return
			_join_in = 1.2
			room.send({"k": "join", "pid": me, "name": my_name, "c": my_color, "pv": PROTO})
		return
	_hb_in -= dt
	if _hb_in <= 0.0:
		_hb_in = 5.0
		room.send({"k": "hb", "pid": me})
	if _pend != null:
		_pend_in -= dt
		if _pend_in <= 0.0:
			_pend_tries += 1
			if _pend_tries > 7:
				_pend = null # give up; the player can tap again
				changed.emit()
			else:
				_pend_in = RESEND
				_send_act()


# --- wire -----------------------------------------------------------------------------

func _say(m: Dictionary) -> void:
	if room:
		room.send(m)


func _send_room() -> void:
	_say({"k": "room", "g": game.id, "pv": PROTO, "seats": seats.duplicate(true), "ph": phase, "v": v, "o": opts})


## Games with hidden hands send every player online their own picture of the table.
func _send_state(last: Variant) -> void:
	if room == null:
		return
	var m := {"k": "state", "v": v, "last": last, "seats": seats.duplicate(true), "f": first, "o": opts, "id": gid, "sec": secs}
	if not game.hidden:
		m["s"] = state
		_say(m)
		return
	for i in seats.size():
		if color_locked(i):
			var one := m.duplicate()
			one["to"] = seats[i].pid
			one["s"] = game.view_state(state, i)
			_say(one)


func _on_msg(m: Dictionary) -> void:
	if _closed:
		return
	if host:
		_host_msg(m)
	else:
		_client_msg(m)


func _host_msg(m: Dictionary) -> void:
	var from := str(m.get("f", ""))
	_seen[from] = 0.0
	match m.get("k", ""):
		"join":
			_on_join(m, from)
		"act":
			if phase != Phase.PLAY:
				return
			var s := _seat_of(from)
			if s < 0:
				return
			var a: Variant = m.get("a")
			if m.get("v") != v and not game.any_time(a):
				_send_state(null) # they moved on stale information; tell them where things stand
				return
			if not _commit(s, a) and m.get("v") != v:
				_send_state(null)
		"color":
			var c: Variant = m.get("c")
			if typeof(c) == TYPE_INT and _seat_of(from) >= 0:
				set_color(_seat_of(from), c)
		"sync":
			_send_room()
			if phase == Phase.PLAY:
				_send_state(null)
		"leave":
			var i := _seat_of(from)
			if i > 0:
				if phase == Phase.PLAY:
					_to_bot(i)
				else:
					seats[i] = _blank("open", int(seats[i].c))
					_send_room()
					changed.emit()


func _on_join(m: Dictionary, from: String) -> void:
	var pid := str(m.get("pid", from))
	if m.get("pv") != PROTO:
		_say({"k": "kick", "pid": pid, "why": "One of you has an older PuzzleJar. Update both and try again."})
		return
	var i := _seat_of(pid)
	if i < 0 and phase == Phase.LOBBY:
		for j in seats.size():
			if seats[j].k == "open":
				i = j
				break
		if i < 0:
			_say({"k": "kick", "pid": pid, "why": "That table is full"})
			return
		seats[i] = {"k": "human", "pid": pid, "name": str(m.get("name", "Friend")).left(14), "lv": 1, "c": seats[i].c}
		var want: Variant = m.get("c")
		if typeof(want) == TYPE_INT and want >= 0 and int(seats[0].c) != want:
			set_color(i, want)
		changed.emit()
	if i < 0:
		_say({"k": "kick", "pid": pid, "why": "That game has already started"})
		return
	_send_room()
	if phase == Phase.PLAY:
		_send_state(null)


func _client_msg(m: Dictionary) -> void:
	_since_host = 0.0
	match m.get("k", ""):
		"room":
			if m.get("g") != game.id:
				return
			if m.get("pv") != PROTO:
				_leave_with("One of you has an older PuzzleJar. Update both and try again.")
				return
			if int(m.get("v", 0)) < v:
				return # overtaken on the way
			seats = m.get("seats", seats)
			opts = int(m.get("o", 0))
			_find_me()
			if int(m.get("ph", 0)) == Phase.LOBBY and phase == Phase.PLAY:
				phase = Phase.LOBBY # host reopened the table
				_pend = null
			changed.emit()
		"state":
			if int(m.get("v", 0)) <= v or m.get("to", me) != me:
				return
			var last: Variant = m.get("last")
			state = m.get("s", {})
			v = int(m.v)
			first = int(m.get("f", 0))
			opts = int(m.get("o", 0))
			seats = m.get("seats", seats)
			if gid != int(m.get("id", 0)):
				gid = int(m.get("id", 0))
				secs = float(m.get("sec", 0.0))
			phase = Phase.PLAY
			_find_me()
			if _pend != null and game.any_time(_pend) and game.can_act(state, my_seat):
				_pend_v = v # still worth saying; it goes out again by itself
			else:
				_pend = null
			if last is Array and last.size() == 2:
				acted.emit(int(last[0]), last[1])
			changed.emit()
		"tick":
			if int(m.get("v", 0)) > v and room:
				room.send({"k": "sync"})
		"kick":
			if m.get("pid") == me:
				_leave_with(str(m.get("why", "You were taken off the table")))
		"bye":
			_leave_with("The host left")


func _leave_with(why: String) -> void:
	_closed = true
	left.emit(why)


func _find_me() -> void:
	my_seat = _seat_of(me)
	here = my_seat


func _seat_of(pid: String) -> int:
	for i in seats.size():
		if seats[i].k == "human" and seats[i].pid == pid:
			return i
	return -1


## Walk away. The table carries on with a bot in your seat (or closes, if you were hosting).
func leave() -> void:
	if _closed:
		return
	_closed = true
	if room:
		room.send({"k": "bye"} if host else {"k": "leave"})


func _to_bot(i: int) -> void:
	seats[i] = {"k": "bot", "pid": "", "name": seats[i].name, "lv": 1, "c": seats[i].c}
	_send_room()
	if phase == Phase.PLAY:
		_after_move()
	changed.emit()


## Host: a player who has gone quiet is replaced by a bot so the table can carry on.
func replace_with_bot(i: int) -> void:
	if host and i >= 0 and i < seats.size() and color_locked(i):
		_say({"k": "kick", "pid": seats[i].pid, "why": "A bot took your seat while you were away"})
		_to_bot(i)
