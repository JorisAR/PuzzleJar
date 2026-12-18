class_name MpGames
## Every game that can be played against people (and bots).


static func all() -> Array[MpGame]:
	return [JarDrop.new(), JamWars.new()]


static func make(id: String) -> MpGame:
	for g in all():
		if g.id == id:
			return g
	return null
