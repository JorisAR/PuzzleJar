class_name MpGames
## Every game that can be played against people (and bots).


static func all() -> Array[MpGame]:
	return [JarDrop.new(), JamWars.new(), Reversi.new()]


static func make(id: String) -> MpGame:
	for g in all():
		if g.id == id:
			return g
	return null


## A table code starts with a character that says which game it is for, so joining needs no extra step.
static func code_char(game_id: String) -> String:
	var all := all()
	for i in all.size():
		if all[i].id == game_id:
			return NetCrypt.ALPHABET[i]
	return NetCrypt.ALPHABET[0]


static func game_of_code(code: String) -> MpGame:
	var all := all()
	var i := NetCrypt.ALPHABET.find(code.left(1))
	return all[i] if i >= 0 and i < all.size() else null
