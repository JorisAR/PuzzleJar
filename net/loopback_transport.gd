class_name LoopbackTransport
extends NetTransport
## An in-process "relay" for tests: every instance hears every other. Delivery happens in poll().

static var _all: Array[LoopbackTransport] = []
static var _retained := {} # topic -> payload
var drop_every := 0 # test knob: lose every n-th message this instance sends
var _subs := {}
var _inbox: Array = []
var _sent := 0


func open() -> void:
	if not _all.has(self):
		_all.append(self)
	up = true
	state_changed.emit(true)


func close() -> void:
	_all.erase(self)
	up = false
	state_changed.emit(false)


static func reset() -> void:
	_all.clear()
	_retained.clear()


func subscribe(topics: Array) -> void:
	for t: String in topics:
		_subs[t] = true
		if _retained.has(t):
			_inbox.append([t, _retained[t]])


func unsubscribe(topics: Array) -> void:
	for t: String in topics:
		_subs.erase(t)


func publish(topic: String, payload: PackedByteArray, retain := false) -> bool:
	if not up:
		return false
	_sent += 1
	if drop_every > 0 and _sent % drop_every == 0:
		return true
	if retain:
		if payload.is_empty():
			_retained.erase(topic)
		else:
			_retained[topic] = payload
	if payload.is_empty():
		return true
	for t in _all:
		if t._subs.has(topic):
			t._inbox.append([topic, payload])
	return true


func poll() -> void:
	var box := _inbox
	_inbox = []
	for m: Array in box:
		received.emit(m[0], m[1])


func label() -> String:
	return "loopback"
