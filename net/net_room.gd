class_name NetRoom
extends RefCounted
## A private channel for one match. Whoever holds `key` can talk in it; nobody else can read it.

signal got(msg: Dictionary)

var key := ""
var topic := ""
var net: Node


func send(msg: Dictionary) -> void:
	net.publish_room(self, msg)
