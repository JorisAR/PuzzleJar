class_name MpMatch
extends RefCounted
## One table. The host owns the truth: it checks every move, runs the bots, and sends out the new state.
## Players only send "I'd like to play this" and draw whatever state comes back. With no room (a game against
## bots on your own) the same code runs with nobody listening.
##
## The relay can drop or repeat messages, so: state carries a version and old ones are ignored; the host
## says its version every few seconds and a player who is behind asks again; a move is resent until the
## version moves on. Messages (k): join room state tick sync act hb leave bye.

signal changed
signal acted(seat: int, action: Variant)
signal left(reason: String)

enum Phase { LOBBY, PLAY }

const TICK_EVERY := 3.0
const AWAY_AFTER := 14.0

var game: MpGame
var room: NetRoom
var host := true
var me := ""
var my_name := ""
var seats: Array = []       # {k: "human"|"bot"|"open", pid, name, lv}
var my_seat := -1
var phase := Phase.LOBBY
var state: Dictionary = {}
var v := 0
var first := 0
var host_away := false
var rng := RandomNumberGenerator.new()
var _bot_wait := 0.0
var _tick_in := 1.0
var _seen := {}             # host: pid -> seconds since heard
var _join_in := 0.0
var _join_tries := 0
var _hb_in := 3.0
var _since_host := 0.0
var _pend: Variant = null  # client: move waiting to be confirmed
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
		m.seats.append({"k": "open" if i < g.default_players else "off", "pid": "", "name": "", "lv": 1})
	m.seats[0] = {"k": "human", "pid": p_me, "name": p_name, "lv": 1}
	m.my_seat = 0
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


func in_play() -> bool:
	return phase == Phase.PLAY


func is_over() -> bool:
	return phase == Phase.PLAY and game.winner(state) != -2


func turn() -> int:
	return game.turn(state) if phase == Phase.PLAY else -1


func joined() -> bool:
	return my_seat >= 0


func humans() -> int:
	var n := 0
	for s: Dictionary in seats:
		if s.k == "human":
			n += 1
	return n


func remote_humans() -> bool:
	return room != null and humans() > (1 if host else 0)


func away(seat: int) -> bool:
	if not host or seats[seat].k != "human" or seats[seat].pid == me:
		return false
	return float(_seen.get(seats[seat].pid, 0.0)) > AWAY_AFTER


# --- host: setting up the table -------------------------------------------------------

## Host, lobby: tap a seat to walk it through open -> bots (Normal, Hard, Easy) -> off/open.
## Seats past the game's minimum can be switched off; humans are sent away.
func tap_seat(i: int) -> void:
	if not host or phase != Phase.LOBBY or i == 0:
		return
	var s: Dictionary = seats[i]
	var spare := i >= game.min_players
	var blank := {"k": "open", "pid": "", "name": "", "lv": 1}
	var off := {"k": "off", "pid": "", "name": "", "lv": 1}
	if s.k == "human":
		_say({"k": "kick", "pid": s.pid})
		seats[i] = blank
	elif s.k == "off":
		seats[i] = blank
	elif s.k == "open":
		seats[i] = {"k": "bot", "pid": "", "name": "Bot", "lv": 1}
	elif s.lv == 1:
		s.lv = 2
	elif s.lv == 2:
		s.lv = 0
	else:
		seats[i] = off if spare else blank
	_send_room()
	changed.emit()


## Host, lobby: switches the first spare seat on so another person can sit there. false if there is none.
func open_seat() -> bool:
	if not host or phase != Phase.LOBBY:
		return false
	for s: Dictionary in seats:
		if s.k == "open":
			return true
	for i in seats.size():
		if seats[i].k == "off":
			seats[i] = {"k": "open", "pid": "", "name": "", "lv": 1}
			_send_room()
			changed.emit()
			return true
	return false


func open_seat_count() -> int:
	var n := 0
	for s: Dictionary in seats:
		if s.k == "open":
			n += 1
	return n


func has_off() -> bool:
	for s: Dictionary in seats:
		if s.k == "off":
			return true
	return false


func start() -> void:
	if not host:
		return
	for i in seats.size():
		if seats[i].k == "open":
			seats[i] = {"k": "bot", "pid": "", "name": "Bot", "lv": 1}
	_begin()


func rematch() -> void:
	if host and is_over():
		first = (first + 1) % seats.size()
		_begin()


func _begin() -> void:
	seats = seats.filter(func(x: Dictionary) -> bool: return x.k != "off")
	my_seat = _seat_of(me)
	first = first % seats.size()
	phase = Phase.PLAY
	state = game.new_state(seats.size(), rng.randi(), first)
	v += 1
	_send_state(null)
	_after_move()
	changed.emit()


# --- moves ----------------------------------------------------------------------------

func can_act() -> bool:
	return phase == Phase.PLAY and my_seat >= 0 and turn() == my_seat and _pend == null


## The local player's move.
func act(a: Variant) -> void:
	if not can_act():
		return
	if host:
		_commit(my_seat, a)
	else:
		_pend = a
		_pend_v = v
		_pend_tries = 0
		_pend_in = 2.0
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
	var t := turn()
	if host and t >= 0 and seats[t].k == "bot":
		_bot_wait = rng.randf_range(game.bot_delay.x, game.bot_delay.y)
	else:
		_bot_wait = 0.0


# --- time -----------------------------------------------------------------------------

func tick(dt: float) -> void:
	if _closed:
		return
	if host:
		for pid: String in _seen:
			_seen[pid] += dt
		if _bot_wait > 0.0:
			_bot_wait -= dt
			if _bot_wait <= 0.0:
				var t := turn()
				if t >= 0 and seats[t].k == "bot":
					var a: Variant = game.bot(state, t, rng, int(seats[t].lv))
					if a == null or not _commit(t, a):
						# a bot with no move would stall the table for good
						push_warning("bot has no legal move")
		if room and remote_humans():
			_tick_in -= dt
			if _tick_in <= 0.0:
				_tick_in = TICK_EVERY
				room.send({"k": "tick", "v": v, "ph": phase})
		return
	_since_host += dt
	var gone := _since_host > AWAY_AFTER
	if gone != host_away:
		host_away = gone
		changed.emit()
	if not joined():
		_join_in -= dt
		if _join_in <= 0.0:
			_join_tries += 1
			if _join_tries > 8:
				_closed = true
				left.emit("Couldn't find that table")
				return
			_join_in = 1.5
			room.send({"k": "join", "pid": me, "name": my_name})
		return
	_hb_in -= dt
	if _hb_in <= 0.0:
		_hb_in = 5.0
		room.send({"k": "hb", "pid": me})
	if _pend != null:
		_pend_in -= dt
		if _pend_in <= 0.0:
			_pend_tries += 1
			if _pend_tries > 5:
				_pend = null # give up; the player can tap again
				changed.emit()
			else:
				_pend_in = 2.0
				_send_act()


# --- wire -----------------------------------------------------------------------------

func _say(m: Dictionary) -> void:
	if room:
		room.send(m)


func _send_room() -> void:
	_say({"k": "room", "g": game.id, "seats": seats.duplicate(true), "ph": phase, "v": v})


func _send_state(last: Variant) -> void:
	_say({"k": "state", "v": v, "s": state, "last": last, "seats": seats.duplicate(true), "f": first})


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
			var pid := str(m.get("pid", from))
			var i := _seat_of(pid)
			if i < 0 and phase == Phase.LOBBY:
				for j in seats.size():
					if seats[j].k == "open":
						i = j
						break
				if i < 0:
					return # full
				seats[i] = {"k": "human", "pid": pid, "name": str(m.get("name", "Friend")).left(14), "lv": 1}
				changed.emit()
			if i >= 0:
				_send_room()
				if phase == Phase.PLAY:
					_send_state(null)
		"act":
			if phase != Phase.PLAY:
				return
			var s := int(m.get("s", -1))
			if s < 0 or s >= seats.size() or seats[s].pid != from:
				return
			if int(m.get("v", -1)) != v:
				_send_state(null) # they moved on stale information; tell them where things stand
				return
			_commit(s, m.get("a"))
		"sync":
			_send_room()
			if phase == Phase.PLAY:
				_send_state(null)
		"leave":
			var i := _seat_of(from)
			if i > 0:
				if phase == Phase.PLAY:
					seats[i] = {"k": "bot", "pid": "", "name": seats[i].name + " (bot)", "lv": 1}
					_after_move()
				else:
					seats[i] = {"k": "open", "pid": "", "name": "", "lv": 1}
				_send_room()
				changed.emit()


func _client_msg(m: Dictionary) -> void:
	_since_host = 0.0
	match m.get("k", ""):
		"room":
			if m.get("g") != game.id:
				return
			seats = m.get("seats", seats)
			_find_me()
			if int(m.get("ph", 0)) == Phase.LOBBY and phase == Phase.PLAY:
				phase = Phase.LOBBY # host reopened the table
			changed.emit()
		"state":
			if int(m.get("v", 0)) <= v:
				return
			var last: Variant = m.get("last")
			state = m.get("s", {})
			v = int(m.v)
			first = int(m.get("f", 0))
			seats = m.get("seats", seats)
			phase = Phase.PLAY
			_find_me()
			_pend = null
			if last is Array and last.size() == 2:
				acted.emit(int(last[0]), last[1])
			changed.emit()
		"tick":
			if int(m.get("v", 0)) > v and room:
				room.send({"k": "sync"})
		"kick":
			if m.get("pid") == me:
				_closed = true
				left.emit("You were taken off the table")
		"bye":
			_closed = true
			left.emit("The host left")


func _find_me() -> void:
	my_seat = _seat_of(me)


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


## Host: a player who has gone quiet is replaced by a bot so the table can carry on.
func replace_with_bot(i: int) -> void:
	if host and i > 0 and i < seats.size() and seats[i].k == "human":
		_say({"k": "kick", "pid": seats[i].pid})
		seats[i] = {"k": "bot", "pid": "", "name": seats[i].name + " (bot)", "lv": 1}
		_send_room()
		_after_move()
		changed.emit()
