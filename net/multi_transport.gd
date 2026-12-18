class_name MultiTransport
extends NetTransport
## Several relays at once. Everything is published to every relay that is up and listened for on all of
## them, with repeats dropped. Falling over from one relay to the next would split friends across relays
## the moment one of them dropped; this way nobody has to agree on which relay is alive.

var _kids: Array[NetTransport] = []
var _recent := {}
var _order: Array[String] = []


static func public_relays() -> MultiTransport:
	var m := MultiTransport.new()
	for url in Relays.OWN:
		var w := WsRelayTransport.new()
		w.url = url
		m.add(w)
	for url in MqttTransport.BROKERS:
		var t := MqttTransport.new()
		t.urls = [url]
		m.add(t)
	return m


func add(t: NetTransport) -> void:
	_kids.append(t)
	t.state_changed.connect(func(_u: bool) -> void: _refresh())
	t.received.connect(_on_kid)


func open() -> void:
	for t in _kids:
		t.open()


func close() -> void:
	for t in _kids:
		t.close()
	_refresh()


func subscribe(topics: Array) -> void:
	for t in _kids:
		t.subscribe(topics)


func unsubscribe(topics: Array) -> void:
	for t in _kids:
		t.unsubscribe(topics)


func publish(topic: String, payload: PackedByteArray, retain := false) -> bool:
	var sent := false
	for t in _kids:
		if t.up and t.publish(topic, payload, retain):
			sent = true
	return sent


## For the connection sheet: [{name, up}] per relay.
func relays() -> Array:
	var out: Array = []
	for t in _kids:
		out.append({"name": t.label(), "up": t.up})
	return out


func poll() -> void:
	for t in _kids:
		t.poll()


func label() -> String:
	var n := 0
	var names: PackedStringArray = []
	for t in _kids:
		if t.up:
			n += 1
			names.append(t.label().replace("broker.", "").get_slice(".", 0))
	return "%d/%d relays (%s)" % [n, _kids.size(), ", ".join(names)] if n > 0 else "no relay"


func _refresh() -> void:
	var any := false
	for t in _kids:
		any = any or t.up
	if any != up:
		up = any
		state_changed.emit(up)


## Sealed messages start with a random 16 byte iv, which doubles as a message id.
func _on_kid(topic: String, payload: PackedByteArray) -> void:
	if payload.is_empty():
		return
	var id := payload.slice(0, 16).hex_encode() + topic.right(6)
	if _recent.has(id):
		return
	_recent[id] = true
	_order.append(id)
	if _order.size() > 400:
		_recent.erase(_order.pop_front())
	received.emit(topic, payload)
