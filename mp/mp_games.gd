class_name MpGames
## Every game that can be played against people (and bots). Only ever append: table codes and marbles
## store a game's place in this list.

## Marbles won at a table are saved as MARBLE + the game's index, puzzles as their index in Games.LIST.
const MARBLE := 1000

static var _all: Array[MpGame] = []


static func all() -> Array[MpGame]:
	if _all.is_empty():
		_all = [JarDrop.new(), JamWars.new(), Reversi.new(), HoneyIsle.new()]
	return _all


static func make(id: String) -> MpGame:
	for g in all():
		if g.id == id:
			return g
	return null


static func index_of(id: String) -> int:
	for i in all().size():
		if all()[i].id == id:
			return i
	return -1


## Options are kept per game next to the puzzles' ones.
static func opts_key(id: String) -> String:
	return "mp_" + id


## The game's own options with "Who starts" in front of them.
static func options(g: MpGame) -> Array[Dictionary]:
	var out: Array[Dictionary] = [Rules.row("starts", "Who starts", ["Take turns", "Random", "Loser"], ["turns", "random", "loser"])]
	out.append_array(g.options())
	return out


## "8 points · Bank only", or "" when everything is on its default.
static func options_text(g: MpGame, packed: int) -> String:
	var parts: Array[String] = []
	var list := options(g)
	for i in list.size():
		var c := Rules.at(list, packed, i)
		if c != list[i].def:
			parts.append("%s: %s" % [list[i].label, list[i].names[c]])
	return "  ·  ".join(parts)


## A table code starts with a character that says which game it is for, so joining needs no extra step.
static func code_char(game_id: String) -> String:
	return NetCrypt.ALPHABET[maxi(0, index_of(game_id))]


static func game_of_code(code: String) -> MpGame:
	var i := NetCrypt.ALPHABET.find(code.left(1))
	return all()[i] if i >= 0 and i < all().size() else null
