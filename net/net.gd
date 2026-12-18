extends Node
## Autoload "Net": who I am, who my friends are, who is online, and private rooms. Runs on whatever
## NetTransport `factory` makes (several public MQTT relays at once by default). Nothing connects until a
## screen calls `acquire()`, and it disconnects when the last one calls `release()`.
##
## Pairing: "Add friend" makes an 8 character code and listens on a topic derived from it. The other person
## types it (or opens the link); they send a sealed hello, retained on the relay, carrying a fresh strong
## secret. I pick it up whenever I next look, store them, and answer on a second retained topic. So neither of
## us has to be online at the same moment. The secret then keys the friend channel (presence, invites).
## Tables: a 7 character code (first character = the game) is all anyone needs to join one.

signal changed ## status, friends or presence moved
signal friend_added(id: String)
signal invited(from_id: String, from_name: String, game: String, code: String)

const PATH := "user://friends.cfg"
const HI_EVERY := 20.0
const SEEN_FOR := 55000
const KEEP_SECS := 48 * 3600
const SITE := "https://jorisar.github.io/PuzzleJar/"

var my_id := ""
var my_name := ""
var friends := {}    # id -> {name, secret}
var invites := {}    # code -> unix time: codes I handed out and am listening on
var joining := {}    # code -> {s: secret, t: unix time}: codes I typed, waiting for the answer
var factory: Callable = func() -> NetTransport: return MultiTransport.public_relays()
var tr: NetTransport
var link := {}       # a link we were opened with: {add: code} or {join: code}
var _refs := 0
var _seen := {}      # id -> msec last heard
var _topics := {}    # topic -> {t: "f"|"req"|"ack", v: secret or code}
var _keys := {}      # code -> stretched key (the slow part, done once)
var _rooms := {}     # topic -> NetRoom
var _hi_in := 0.0


func _ready() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) == OK:
		my_id = c.get_value("me", "id", "")
		my_name = c.get_value("me", "name", "")
		friends = c.get_value("friends", "list", {})
		invites = c.get_value("friends", "invites", {})
		joining = c.get_value("friends", "joining", {})
	if my_id == "":
		my_id = NetCrypt.random_hex(6)
	if my_name == "":
		my_name = "Player%d" % (randi() % 900 + 100)
	var now := int(Time.get_unix_time_from_system())
	for code: String in invites.keys():
		if now - int(invites[code]) > KEEP_SECS:
			invites.erase(code)
	for code: String in joining.keys():
		if now - int(joining[code].t) > KEEP_SECS:
			joining.erase(code)
	_save()
	set_process(false)
	_read_link()


func _save() -> void:
	if not Save.persist:
		return
	var c := ConfigFile.new()
	c.set_value("me", "id", my_id)
	c.set_value("me", "name", my_name)
	c.set_value("friends", "list", friends)
	c.set_value("friends", "invites", invites)
	c.set_value("friends", "joining", joining)
	c.save(PATH)


func set_name_to(n: String) -> void:
	n = n.strip_edges().left(14)
	if n == "" or n == my_name:
		return
	my_name = n
	_save()
	_hi_all(false)
	changed.emit()


# --- links and sharing --------------------------------------------------------------

## The web build can be opened with #add=CODE or #join=CODE. Read it once, then tidy the address bar.
func _read_link() -> void:
	if not OS.has_feature("web"):
		return
	var h := str(JavaScriptBridge.eval("window.location.hash"))
	for kind in ["add", "join"]:
		if h.begins_with("#%s=" % kind):
			var code := NetCrypt.norm_code(h.substr(kind.length() + 2))
			if code != "":
				link = {kind: code}
	if not link.is_empty():
		JavaScriptBridge.eval("history.replaceState(null, '', location.pathname + location.search)")


func take_link() -> Dictionary:
	var l := link
	link = {}
	return l


func link_for(kind: String, code: String) -> String:
	return "%s#%s=%s" % [SITE, kind, code]


func copy_text(t: String) -> void:
	DisplayServer.clipboard_set(t)


## The phone's own share sheet where there is one (web on phones); false when the caller should offer
## other ways.
func native_share(text: String, url: String) -> bool:
	if OS.has_feature("web"):
		var ok: Variant = JavaScriptBridge.eval("!!navigator.share")
		if ok:
			JavaScriptBridge.eval("navigator.share({text: %s, url: %s}).catch(function(){})" % [JSON.stringify(text), JSON.stringify(url)])
			return true
	return false


func open_whatsapp(text: String) -> void:
	OS.shell_open("https://wa.me/?text=" + text.uri_encode())


func open_sms(text: String) -> void:
	OS.shell_open("sms:?body=" + text.uri_encode())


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
		_topics.clear()
		set_process(false)
		changed.emit()


func status() -> String:
	if tr == null:
		return "Offline"
	return "Online · " + tr.label() if tr.up else "Connecting…"


func relay_list() -> Array:
	if tr and tr.has_method("relays"):
		return tr.relays()
	return []


func is_up() -> bool:
	return tr != null and tr.up


func is_online(id: String) -> bool:
	return Time.get_ticks_msec() - int(_seen.get(id, -1000000)) < SEEN_FOR


func _on_state(up: bool) -> void:
	if up:
		_hi_all(true)
		_hi_in = HI_EVERY
		for code: String in joining:
			_send_meet(code)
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

func _key(code: String) -> String:
	if not _keys.has(code):
		_keys[code] = NetCrypt.stretch(code, "pair")
	return _keys[code]


func _resub() -> void:
	if tr == null:
		return
	var want := {}
	for id: String in friends:
		want[NetCrypt.topic("f", friends[id].secret)] = {"t": "f", "v": friends[id].secret}
	for code: String in invites:
		want[NetCrypt.topic("req", _key(code))] = {"t": "req", "v": code}
	for code: String in joining:
		want[NetCrypt.topic("ack", _key(code))] = {"t": "ack", "v": code}
	var gone: Array = []
	for t: String in _topics:
		if not want.has(t):
			gone.append(t)
	var fresh: Array = []
	for t: String in want:
		if not _topics.has(t):
			fresh.append(t)
	_topics = want
	tr.unsubscribe(gone)
	tr.subscribe(fresh)


## Hand out a code for someone to add me with. Returns it as "ABCD-EFGH".
func new_invite() -> String:
	var code := NetCrypt.new_code(8)
	invites[code] = int(Time.get_unix_time_from_system())
	while invites.size() > 3:
		invites.erase(invites.keys()[0])
	_save()
	_resub()
	changed.emit()
	return NetCrypt.pretty_code(code)


## "" when it is on its way, else what to tell the player.
func join_with_code(raw: String) -> String:
	var code := NetCrypt.norm_code(raw)
	if code.length() != 8:
		return "Codes have 8 letters and numbers"
	if invites.has(code):
		return "That's your own code"
	if not joining.has(code):
		joining[code] = {"s": NetCrypt.random_hex(10), "t": int(Time.get_unix_time_from_system())}
	_save()
	_resub()
	_send_meet(code)
	changed.emit()
	return ""


func _send_meet(code: String) -> void:
	if tr == null or not tr.up:
		return
	var k := _key(code)
	var msg := {"k": "meet", "f": my_id, "n": my_name, "s": joining[code].s}
	tr.publish(NetCrypt.topic("req", k), NetCrypt.seal(k, msg), true)


func remove_friend(id: String) -> void:
	friends.erase(id)
	_seen.erase(id)
	_save()
	_resub()
	changed.emit()


func _hi(id: String, ask: bool) -> void:
	_to_secret(friends[id].secret, {"k": "hi", "n": my_name, "r": ask})


func _hi_all(ask: bool) -> void:
	for id: String in friends:
		_hi(id, ask)


func _to_secret(secret: String, msg: Dictionary) -> void:
	if tr == null or not tr.up:
		return
	msg["f"] = my_id
	tr.publish(NetCrypt.topic("f", secret), NetCrypt.seal(secret, msg))


func invite(friend_id: String, game: String, code: String) -> void:
	if friends.has(friend_id):
		_to_secret(friends[friend_id].secret, {"k": "inv", "n": my_name, "g": game, "code": code})


# --- rooms ----------------------------------------------------------------------------

func new_table_code(game_char: String) -> String:
	return game_char + NetCrypt.new_code(6)


func open_room(code: String) -> NetRoom:
	var r := NetRoom.new()
	r.key = _key_for_room(code)
	r.topic = NetCrypt.topic("r", r.key)
	r.net = self
	_rooms[r.topic] = r
	if tr:
		tr.subscribe([r.topic])
	return r


func _key_for_room(code: String) -> String:
	var k := "room" + code
	if not _keys.has(k):
		_keys[k] = NetCrypt.stretch(code, "room")
	return _keys[k]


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
	var t: Dictionary = _topics.get(topic, {})
	if t.is_empty():
		return
	match t.t:
		"f":
			_on_friend_msg(t.v, data)
		"req":
			_on_meet(t.v, data)
		"ack":
			_on_ack(t.v, data)


func _on_friend_msg(secret: String, data: PackedByteArray) -> void:
	var m := NetCrypt.unseal(secret, data)
	var from: String = m.get("f", "")
	if m.is_empty() or from == "" or from == my_id or not friends.has(from) or friends[from].secret != secret:
		return
	_seen[from] = Time.get_ticks_msec()
	match m.get("k", ""):
		"hi":
			friends[from].name = str(m.get("n", "Friend")).left(14)
			_save()
			if m.get("r", false):
				_hi(from, false)
			changed.emit()
		"inv":
			invited.emit(from, friends[from].name, str(m.get("g", "")), str(m.get("code", "")))


## Someone typed a code of mine.
func _on_meet(code: String, data: PackedByteArray) -> void:
	var k := _key(code)
	var m := NetCrypt.unseal(k, data)
	var from: String = m.get("f", "")
	if m.get("k") != "meet" or from == "" or from == my_id or typeof(m.get("s")) != TYPE_STRING:
		return
	friends[from] = {"name": str(m.get("n", "Friend")).left(14), "secret": m.s}
	invites.erase(code)
	_save()
	var ack := {"k": "ok", "f": my_id, "n": my_name}
	tr.publish(NetCrypt.topic("ack", k), NetCrypt.seal(k, ack), true)
	tr.publish(NetCrypt.topic("req", k), PackedByteArray(), true) # take the hello off the relay
	_resub()
	_hi(from, true)
	friend_added.emit(from)
	changed.emit()


## They took my typed code and said yes.
func _on_ack(code: String, data: PackedByteArray) -> void:
	var k := _key(code)
	var m := NetCrypt.unseal(k, data)
	var from: String = m.get("f", "")
	if m.get("k") != "ok" or from == "" or from == my_id or not joining.has(code):
		return
	friends[from] = {"name": str(m.get("n", "Friend")).left(14), "secret": joining[code].s}
	joining.erase(code)
	_save()
	tr.publish(NetCrypt.topic("ack", k), PackedByteArray(), true)
	_resub()
	_hi(from, true)
	friend_added.emit(from)
	changed.emit()
