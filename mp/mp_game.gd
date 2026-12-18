class_name MpGame
extends RefCounted
## What a game gives the multiplayer layer. Rules only: no drawing, no networking, so the same code runs on
## the host, in tests, and (when it is a bot's turn) for the bot. State is a plain Dictionary of numbers,
## strings, arrays and dictionaries, because it is sent over the wire as it is. Actions likewise.

var id := ""
var title := ""
var blurb := ""
var min_players := 2
var max_players := 2
var default_players := 2             ## seats shown filled in a new lobby; the rest start "off"
var bot_delay := Vector2(0.6, 1.1)   ## seconds a bot "thinks" before moving


## `first` is the seat that moves first (rematches rotate it).
func new_state(_players: int, _rng_seed: int, _first: int) -> Dictionary:
	return {}


## The seat to move, or -1 when it is over.
func turn(_s: Dictionary) -> int:
	return -1


## Applies the move if `seat` may make it now. false (and no change) otherwise: hosts call this on whatever
## arrives, so it must be strict.
func apply(_s: Dictionary, _seat: int, _action: Variant) -> bool:
	return false


## -2 still going, -1 a draw, otherwise the winning seat (or team).
func winner(_s: Dictionary) -> int:
	return -2


## `level` 0..2 is the bot's strength.
func bot(_s: Dictionary, _seat: int, _rng: RandomNumberGenerator, _level: int) -> Variant:
	return null


## A few words under a player's name while the game runs ("8 lands · 21 jam").
func seat_info(_s: Dictionary, _seat: int) -> String:
	return ""


func seat_color(seat: int) -> Color:
	return Pal.CANDY[seat % Pal.CANDY.size()]


func make_view() -> MpView:
	return null
