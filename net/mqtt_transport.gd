class_name MqttTransport
extends NetTransport
## MQTT 3.1.1 over secure WebSocket, hand-rolled (it is five packet types). Works the same in the web build
## and on Android, since it is plain WebSocketPeer. Public brokers come and go: MultiTransport keeps one of
## these per relay. (With several `urls` this one cycles through them on failure instead.)

const BROKERS: Array[String] = [
	"wss://broker.emqx.io:8084/mqtt",
	"wss://broker.hivemq.com:8884/mqtt",
	"wss://test.mosquitto.org:8081/",
]
const KEEPALIVE := 30

var urls: Array[String] = BROKERS.duplicate()
var _i := 0
var _ws: WebSocketPeer
var _buf := PackedByteArray()
var _subs := {}
var _want := false
var _client := ""
var _dial_at := 0
var _retry_at := 0
var _fails := 0
var _sent_connect := false
var _acked := false
var _last_rx := 0
var _last_tx := 0
var _sub_id := 0


func open() -> void:
	_want = true
	if _client == "":
		_client = "pj" + NetCrypt.random_hex(8)


func close() -> void:
	_want = false
	if _ws:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.send(PackedByteArray([0xE0, 0]), WebSocketPeer.WRITE_MODE_BINARY)
		_ws.close()
		_ws = null
	_set_up(false)


func label() -> String:
	return urls[_i].get_slice("//", 1).get_slice(":", 0)


func subscribe(topics: Array) -> void:
	var fresh: Array = []
	for t: String in topics:
		if not _subs.has(t):
			_subs[t] = true
			fresh.append(t)
	if _acked and not fresh.is_empty():
		_send_sub(0x82, fresh)


func unsubscribe(topics: Array) -> void:
	var had: Array = []
	for t: String in topics:
		if _subs.erase(t):
			had.append(t)
	if _acked and not had.is_empty():
		_send_sub(0xA2, had)


func publish(topic: String, payload: PackedByteArray, retain := false) -> bool:
	if not _acked:
		return false
	var body := _str(topic)
	body.append_array(payload)
	_raw(_packet(0x31 if retain else 0x30, body))
	return true


func poll() -> void:
	if not _want:
		return
	var now := Time.get_ticks_msec()
	if _ws == null:
		if now >= _retry_at:
			_dial(now)
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			if now - _dial_at > 8000:
				_fail("timeout")
		WebSocketPeer.STATE_OPEN:
			if not _sent_connect:
				_send_connect()
			while _ws.get_available_packet_count() > 0:
				_buf.append_array(_ws.get_packet())
				_last_rx = now
			_parse()
			if _ws == null:
				return
			if _acked and now - _last_tx > KEEPALIVE * 500:
				_raw(PackedByteArray([0xC0, 0]))
			if now - _last_rx > KEEPALIVE * 1500 or (not _acked and now - _dial_at > 10000):
				_fail("silent")
		WebSocketPeer.STATE_CLOSED:
			_fail("closed")


func _dial(now: int) -> void:
	_ws = WebSocketPeer.new()
	_ws.supported_protocols = PackedStringArray(["mqtt"])
	_buf.clear()
	_sent_connect = false
	_acked = false
	_dial_at = now
	_last_rx = now
	if _ws.connect_to_url(urls[_i]) != OK:
		_fail("dial")


func _fail(why: String) -> void:
	push_warning("mqtt %s: %s" % [urls[_i], why])
	if _ws:
		_ws.close()
	_ws = null
	_acked = false
	_set_up(false)
	_i = (_i + 1) % urls.size()
	_fails += 1
	_retry_at = Time.get_ticks_msec() + mini(_fails * 2, 30) * 1000 # a relay that is gone for good costs little


func _set_up(v: bool) -> void:
	if up != v:
		up = v
		state_changed.emit(v)


func _send_connect() -> void:
	_sent_connect = true
	var b := _str("MQTT")
	b.append_array(PackedByteArray([4, 0x02, 0, KEEPALIVE]))
	b.append_array(_str(_client))
	_raw(_packet(0x10, b))


func _send_sub(head: int, topics: Array) -> void:
	for i in range(0, topics.size(), 16):
		_sub_id = _sub_id % 65534 + 1
		var b := PackedByteArray([_sub_id >> 8, _sub_id & 255])
		for t: String in topics.slice(i, i + 16):
			b.append_array(_str(t))
			if head == 0x82:
				b.append(0)
		_raw(_packet(head, b))


func _raw(b: PackedByteArray) -> void:
	_last_tx = Time.get_ticks_msec()
	_ws.send(b, WebSocketPeer.WRITE_MODE_BINARY)


func _parse() -> void:
	while _ws != null and _buf.size() >= 2:
		var mult := 1
		var length := 0
		var i := 1
		var done := false
		while i < _buf.size() and i < 5:
			var d := _buf[i]
			length += (d & 127) * mult
			mult *= 128
			i += 1
			if (d & 128) == 0:
				done = true
				break
		if not done:
			if i >= 5:
				_fail("bad length")
			return
		if _buf.size() < i + length:
			return
		var head := _buf[0]
		var body := _buf.slice(i, i + length)
		_buf = _buf.slice(i + length)
		_handle(head, body)


func _handle(head: int, body: PackedByteArray) -> void:
	match head >> 4:
		2: # CONNACK
			if body.size() >= 2 and body[1] == 0:
				_acked = true
				_fails = 0
				_set_up(true)
				if not _subs.is_empty():
					_send_sub(0x82, _subs.keys())
			else:
				_fail("refused")
		3: # PUBLISH (we only ask for QoS 0)
			if body.size() < 2:
				return
			var tl := (body[0] << 8) | body[1]
			if body.size() < 2 + tl:
				return
			var off := 2 + tl + (2 if ((head >> 1) & 3) > 0 else 0)
			received.emit(body.slice(2, 2 + tl).get_string_from_utf8(), body.slice(off))


static func _str(s: String) -> PackedByteArray:
	var b := s.to_utf8_buffer()
	var o := PackedByteArray([b.size() >> 8, b.size() & 255])
	o.append_array(b)
	return o


static func _packet(head: int, body: PackedByteArray) -> PackedByteArray:
	var o := PackedByteArray([head])
	var n := body.size()
	while true:
		var d := n & 127
		n = n >> 7
		if n > 0:
			d |= 128
		o.append(d)
		if n == 0:
			break
	o.append_array(body)
	return o
