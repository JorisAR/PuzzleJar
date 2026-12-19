class_name MpGame
extends RefCounted
## What a game gives the multiplayer layer. Rules only: no drawing, no networking, so the same code runs on
## the host, in tests, and (when it is a bot's turn) for the bot. State is a plain Dictionary of numbers,
## strings, arrays and dictionaries, because it is sent over the wire as it is. Actions likewise.

var id := ""
var title := ""
var blurb := ""                      ## one line: what you do
var gen := 1                         ## bump when the shape of the state changes: half-played tables start over
var min_players := 2
var max_players := 2
var hidden := false                  ## players hold things the others mustn't see (see `view_state`)
var accent := Pal.BRAND              ## tile colour in the lobby
var default_players := 2             ## seats shown filled in a new lobby; the rest start "off"
var bot_delay := Vector2(0.3, 0.5)   ## seconds a bot "thinks" before moving: long enough to follow, no longer


## Rules.row entries. Append-only, like the puzzles' options. The table adds "Who starts" in front.
func options() -> Array[Dictionary]:
	return []


## `first` is the seat that moves first. `o` holds {key: value} for options that aren't on their default.
func new_state(_players: int, _rng_seed: int, _first: int, _o := {}) -> Dictionary:
	return {}


## The seat whose turn it is, or -1 when it is over.
func turn(_s: Dictionary) -> int:
	return -1


## Everyone the game is waiting for. Usually just `turn`; more when several people have to answer something.
func actors(s: Dictionary) -> Array:
	var t := turn(s)
	return [] if t < 0 else [t]


func can_act(s: Dictionary, seat: int) -> bool:
	return actors(s).has(seat)


## True for actions that stay right even if something else happened since they were sent (an answer to a
## question, say). Everything else is refused when it was based on an old state.
func any_time(_a: Variant) -> bool:
	return false


## {secs, seat, a}: what the host does for someone online who leaves the table hanging. {} for "wait".
func timeout(_s: Dictionary) -> Dictionary:
	return {}


## Applies the move if `seat` may make it now. false (and no change) otherwise: hosts call this on whatever
## arrives, so it must be strict.
func apply(_s: Dictionary, _seat: int, _action: Variant) -> bool:
	return false


## -2 still going, -1 a draw, otherwise the winning seat.
func winner(_s: Dictionary) -> int:
	return -2


## Seats from first to last place, for the end screen.
func standing(s: Dictionary) -> Array:
	var w := winner(s)
	var out: Array = [w] if w >= 0 else []
	for i in max_players: # games that seat a varying number say it themselves
		if i != w:
			out.append(i)
	return out


## The state as `seat` may see it (-1: someone with no seat). Only games with `hidden` need this.
func view_state(s: Dictionary, _seat: int) -> Dictionary:
	return s


## `level` 0..2 is the bot's strength. null means it has nothing to do right now.
func bot(_s: Dictionary, _seat: int, _rng: RandomNumberGenerator, _level: int) -> Variant:
	return null


## A few words under a player's name while the game runs ("8 lands · 21 armies").
func seat_info(_s: Dictionary, _seat: int) -> String:
	return ""


func make_view() -> MpView:
	return null


## "2 players" / "2-4 players"
func players_text() -> String:
	return "%d players" % min_players if min_players == max_players else "%d-%d players" % [min_players, max_players]


## The game's picture, drawn in a square of side `s` centred on `c`. Same flat style for every game.
func draw_icon(_ci: CanvasItem, _c: Vector2, _s: float) -> void:
	pass
