class_name WsRelayTransport
extends NetTransport
## A relay of our own (see relay/): one WebSocket, JSON frames, payloads base64. Same job as an MQTT broker,
## but it never goes away unless we stop it. Costs nothing on Cloudflare's free tier. Add its wss:// URL to
## Relays.OWN and every device uses it alongside the public brokers.

var url := ""
var _ws: WebSocketPeer
var _subs := {}
var _want := false
var _dial_at := 0
var _retry_at := 0
var _fails := 0
var _last_rx := 0
var _last_tx := 0
var _open := false


func open() -> void:
	_want = true


func close() -> void:
	_want = false
	if _ws:
		_ws.close()
		_ws = null
	_set_up(false)


func label() -> String:
	return url.get_slice("//", 1).get_slice("/", 0)


func subscribe(topics: Array) -> void:
	var fresh: Array = []
	for t: String in topics:
		if not _subs.has(t):
			_subs[t] = true
			fresh.append(t)
	if up and not fresh.is_empty():
		_send({"op": "sub", "t": fresh})


func unsubscribe(topics: Array) -> void:
	var had: Array = []
	for t: String in topics:
		if _subs.erase(t):
			had.append(t)
	if up and not had.is_empty():
		_send({"op": "unsub", "t": had})


func publish(topic: String, payload: PackedByteArray, retain := false) -> bool:
	if not up:
		return false
	_send({"op": "pub", "t": topic, "d": Marshalls.raw_to_base64(payload), "r": 1 if retain else 0})
	return true


func poll() -> void:
	if not _want:
		return
	var now := Time.get_ticks_msec()
	if _ws == null:
		if now >= _retry_at:
			_ws = WebSocketPeer.new()
			_dial_at = now
			_last_rx = now
			_open = false
			if _ws.connect_to_url(url) != OK:
				_fail()
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			if now - _dial_at > 8000:
				_fail()
		WebSocketPeer.STATE_OPEN:
			if not _open:
				_open = true
				_fails = 0
				_set_up(true)
				if not _subs.is_empty():
					_send({"op": "sub", "t": _subs.keys()})
			while _ws.get_available_packet_count() > 0:
				_last_rx = now
				_got(_ws.get_packet().get_string_from_utf8())
			if now - _last_tx > 20000:
				_send({"op": "ping"})
			if now - _last_rx > 55000:
				_fail()
		WebSocketPeer.STATE_CLOSED:
			_fail()


func _got(text: String) -> void:
	var m: Variant = JSON.parse_string(text)
	if m is Dictionary and m.has("t") and m.has("d"):
		received.emit(str(m.t), Marshalls.base64_to_raw(str(m.d)))


func _send(m: Dictionary) -> void:
	_last_tx = Time.get_ticks_msec()
	_ws.send_text(JSON.stringify(m))


func _fail() -> void:
	if _ws:
		_ws.close()
	_ws = null
	_set_up(false)
	_fails += 1
	_retry_at = Time.get_ticks_msec() + mini(_fails * 2, 30) * 1000


func _set_up(v: bool) -> void:
	if up != v:
		up = v
		state_changed.emit(v)
