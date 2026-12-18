class_name MpView
extends Control
## The picture of a multiplayer game. It shows what it is told and says what the player did; it never
## decides anything.

signal act(action: Variant)

var enabled := false # it is my turn and nothing is over


## `last` is [seat, action] of the move that just happened (or null), for a little animation.
func show_state(_s: Dictionary, _my_seat: int, _last: Variant) -> void:
	pass
