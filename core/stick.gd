class_name Stick
extends RefCounted
## One-thumb stick that appears wherever you first touch. By default it stays put there;
## with "Sticks follow thumb" on (Settings) the base trails along behind your thumb.

const REACH := 84.0
const DEAD := 0.1

var on := false
var from := Vector2.ZERO
var at := Vector2.ZERO


func press(p: Vector2) -> void:
	on = true
	from = p
	at = p


func release() -> void:
	on = false


func move(p: Vector2) -> void:
	if not on:
		return
	at = p
	if Save.stick_follow:
		var o := at - from
		if o.length() > REACH * 1.3:
			from = at - o.normalized() * REACH * 1.3


func vec() -> Vector2:
	if not on:
		return Vector2.ZERO
	var v := (at - from) / REACH
	return v.limit_length(1.0) if v.length() > DEAD else Vector2.ZERO


func draw(ci: CanvasItem) -> void:
	if not on:
		return
	Art.circle(ci, from, REACH, Color(Pal.INK, 0.16))
	ci.draw_arc(from, REACH, 0, TAU, 48, Color(1, 1, 1, 0.85), 5.0, true)
	Art.circle(ci, from + (at - from).limit_length(REACH), 36, Color(1, 1, 1, 0.85))
