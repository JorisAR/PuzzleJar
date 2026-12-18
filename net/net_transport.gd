class_name NetTransport
extends RefCounted
## A pipe to some relay. Topics in, bytes out. Nothing above this knows which relay it is.
## Delivery is best effort (messages can be lost or repeated); the layers above cope.

signal state_changed(up: bool)
signal received(topic: String, payload: PackedByteArray)

var up := false


func open() -> void:
	pass


func close() -> void:
	pass


## Remembered, and renewed by itself after a reconnect.
func subscribe(_topics: Array) -> void:
	pass


func unsubscribe(_topics: Array) -> void:
	pass


## false when it could not even be tried (no connection right now).
func publish(_topic: String, _payload: PackedByteArray) -> bool:
	return false


func poll() -> void:
	pass


func label() -> String:
	return ""
