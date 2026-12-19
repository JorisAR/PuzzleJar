class_name MpView
extends Control
## The picture of a multiplayer game. It shows what it is told and says what the player did; it never
## decides anything. Animations are short and never block input: a new state simply replaces them.

signal act(action: Variant)
signal hint()                       # `prompt()` says something else now, though nothing was played

var enabled := false                # this seat may do something right now
var own_sounds := false             # the view plays its own move sounds
var colors: Array[Color] = []       # seat -> colour (players pick them at the table)
var names: Array[String] = []       # seat -> name


## `last` is [seat, action] of the move that just happened (or null), for a little animation.
func show_state(_s: Dictionary, _my_seat: int, _last: Variant) -> void:
	pass


## A line under whose turn it is: what to do now, or what just happened. "" for nothing to add.
func prompt() -> String:
	return ""


func color_of(seat: int) -> Color:
	return colors[seat] if seat >= 0 and seat < colors.size() else Pal.CANDY[posmod(seat, Pal.CANDY.size())]


func name_of(seat: int) -> String:
	return names[seat] if seat >= 0 and seat < names.size() else "Someone"
