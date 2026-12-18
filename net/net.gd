extends Node
## Autoload "Net": who I am, who my friends are, who is online, and private rooms. Runs on whatever
## NetTransport `factory` makes (several public MQTT relays at once by default). Nothing connects until a screen calls
## `acquire()`, and it disconnects when the last one calls `release()`.
##
## Friends share one secret each; the channel topic and the encryption key both come from it. An invite code is
## my id plus a fresh secret. The friend pastes it, says hi on that channel, and I (listening while the code is
## out) add them back. Both of us have to be online once, then never again.

signal changed ## status, friends or presence moved
signal invited(from_id: String, from_name: String, game: String, room: String)

const PATH := "user://friends.cfg"
const HI_EVERY := 20.0
const SEEN_FOR := 55000

var my_id := ""
var my_name := ""
var friends := {}    # id -> {name, secret}
var pending := {}    # secret -> true: invite codes I handed out and am listening on
var factory: Callable = func() -> NetTransport: return MultiTransport.public_relays()
var tr: NetTransport
var _refs := 0
var _seen := {}      # id -> msec last heard
var _chan := {}      # topic -> secret
var _rooms := {}     # topic -> NetRoom
var _hi_in := 0.0


func _ready() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) == OK:
		my_id = c.get_value("me", "id", "")
		my_name = c.get_value("me", "name", "")
		friends = c.get_value("friends", "list", {})
		pending = c.get_value("friends", "pending", {})
	if my_id == "":
		my_id = NetCrypt.random_hex(6)
	if my_name == "":
		my_name = "Player%d" % (randi() % 900 + 100)
	_save()
	set_process(false)


func _save() -> void:
	if not Save.persist:
		return
	var c := ConfigFile.new()
	c.set_value("me", "id", my_id)
	c.set_value("me", "name", my_name)
	c.set_value("friends", "list", friends)
	c.set_value("friends", "pending", pending)
	c.save(PATH)


func set_name_to(n: String) -> void:
	n = n.strip_edges().left(14)
	if n == "" or n == my_name:
		return
	my_name = n
	_save()
	_hi_all(false)
	changed.emit()


# --- connection -----------------------------------------------------------------------

func acquire() -> void:
	_refs += 1
	if tr == null:
		tr = factory.call()
		tr.state_changed.connect(_on_state)
		tr.received.connect(_on_msg)
		_resub()
		tr.open()
		set_process(true)


func release() -> void:
	_refs = maxi(0, _refs - 1)
	if _refs == 0 and tr:
		tr.close()
		tr = null
		_seen.clear()
		set_process(false)
		changed.emit()


func status() -> String:
	if tr == null:
		return "Offline"
	return "Online · " + tr.label() if tr.up else "Connecting…"


func is_up() -> bool:
	return tr != null and tr.up


func is_online(id: String) -> bool:
	return Time.get_ticks_msec() - int(_seen.get(id, -1000000)) < SEEN_FOR


func _on_state(up: bool) -> void:
	if up:
		_hi_all(true)
		_hi_in = HI_EVERY
	changed.emit()


func _process(dt: float) -> void:
	if tr == null:
		return
	tr.poll()
	_hi_in -= dt
	if _hi_in <= 0.0:
		_hi_in = HI_EVERY
		_hi_all(false)
		changed.emit() # lets "seen" expire in the UI


# --- friends --------------------------------------------------------------------------

func _resub() -> void:
	if tr == null:
		return
	var want := {}
	for id: String in friends:
		want[NetCrypt.topic("f", friends[id].secret)] = friends[id].secret
	for s: String in pending:
		want[NetCrypt.topic("f", s)] = s
	var gone: Array = []
	for t: String in _chan:
		if not want.has(t):
			gone.append(t)
	var fresh: Array = []
	for t: String in want:
		if not _chan.has(t):
			fresh.append(t)
	_chan = want
	tr.unsubscribe(gone)
	tr.subscribe(fresh)


func new_code() -> String:
	var secret := NetCrypt.random_hex(10)
	pending[secret] = true
	while pending.size() > 4:
		pending.erase(pending.keys()[0])
	_save()
	_resub()
	return _group(my_id + secret)


## "" when it worked, else what to tell the player.
func add_from_code(code: String) -> String:
	var s := code.to_lower()
	var hex := ""
	for ch in s:
		if "0123456789abcdef".contains(ch):
			hex += ch
	if hex.length() != 32:
		return "That code doesn't look right"
	var id := hex.substr(0, 12)
	if id == my_id:
		return "That's your own code"
	if friends.has(id):
		return "Already friends"
	friends[id] = {"name": "Friend", "secret": hex.substr(12)}
	_save()
	_resub()
	_hi(id, true)
	changed.emit()
	return ""


func remove_friend(id: String) -> void:
	friends.erase(id)
	_seen.erase(id)
	_save()
	_resub()
	changed.emit()


static func _group(hex: String) -> String:
	var out: PackedStringArray = []
	for i in range(0, hex.length(), 4):
		out.append(hex.substr(i, 4).to_upper())
	return "-".join(out)


func _hi(id: String, ask: bool) -> void:
	_to_secret(friends[id].secret, {"k": "hi", "n": my_name, "r": ask})


func _hi_all(ask: bool) -> void:
	for id: String in friends:
		_hi(id, ask)
	for s: String in pending:
		_to_secret(s, {"k": "hi", "n": my_name, "r": ask})


func _to_secret(secret: String, msg: Dictionary) -> void:
	if tr == null or not tr.up:
		return
	msg["f"] = my_id
	tr.publish(NetCrypt.topic("f", secret), NetCrypt.seal(secret, msg))


func invite(friend_id: String, game: String, room_key: String) -> void:
	if friends.has(friend_id):
		_to_secret(friends[friend_id].secret, {"k": "inv", "n": my_name, "g": game, "room": room_key})


# --- rooms ----------------------------------------------------------------------------

func new_room_key() -> String:
	return NetCrypt.random_hex(10)


func open_room(key: String) -> NetRoom:
	var r := NetRoom.new()
	r.key = key
	r.topic = NetCrypt.topic("r", key)
	r.net = self
	_rooms[r.topic] = r
	if tr:
		tr.subscribe([r.topic])
	return r


func close_room(r: NetRoom) -> void:
	if _rooms.erase(r.topic) and tr:
		tr.unsubscribe([r.topic])


func publish_room(r: NetRoom, msg: Dictionary) -> void:
	if tr == null or not tr.up:
		return
	msg["f"] = my_id
	tr.publish(r.topic, NetCrypt.seal(r.key, msg))


# --- incoming -------------------------------------------------------------------------

func _on_msg(topic: String, data: PackedByteArray) -> void:
	Fx.poke()
	var room: NetRoom = _rooms.get(topic)
	if room:
		var m := NetCrypt.unseal(room.key, data)
		if not m.is_empty() and m.get("f", "") != my_id:
			room.got.emit(m)
		return
	var secret: String = _chan.get(topic, "")
	if secret == "":
		return
	var m := NetCrypt.unseal(secret, data)
	var from: String = m.get("f", "")
	if m.is_empty() or from == "" or from == my_id:
		return
	match m.get("k", ""):
		"hi":
			_on_hi(secret, from, m)
		"inv":
			if friends.has(from) and friends[from].secret == secret:
				_seen[from] = Time.get_ticks_msec()
				invited.emit(from, friends[from].name, str(m.get("g", "")), str(m.get("room", "")))


func _on_hi(secret: String, from: String, m: Dictionary) -> void:
	var nm := str(m.get("n", "Friend")).left(14)
	if not friends.has(from):
		if not pending.has(secret):
			return
		pending.erase(secret) # one code, one friend
		friends[from] = {"name": nm, "secret": secret}
		_resub()
		_hi(from, false)
	elif friends[from].secret != secret:
		return
	friends[from].name = nm
	_seen[from] = Time.get_ticks_msec()
	_save()
	if m.get("r", false):
		_hi(from, false)
	changed.emit()
