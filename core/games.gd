class_name Games
## Registry. To add a game: make a scene whose root extends GameScreen, list it here.
## Only ever append: saved marbles are indices into LIST. Home order is HOME below.

const LIST: Array[Dictionary] = [
	{"id": "lilypad", "code": "LP", "gen": 1, "title": "Lilypad", "tag": "Give every frog some space",
		"color": Color("3dbd86"), "bg": Color("eaf7f0"), "scene": "res://games/lilypad/lilypad.tscn"},
	{"id": "sweet_line", "code": "SL", "gen": 1, "title": "Sweet Line", "tag": "Unmix the jars, feed the belt",
		"color": Color("ff7466"), "bg": Color("fff0ec"), "scene": "res://games/sweet_line/sweet_line.tscn"},
	{"id": "jam_roll", "code": "JR", "gen": 1, "title": "Jam Roll", "tag": "Roll up the whole picnic",
		"color": Color("d8487f"), "bg": Color("fdeef4"), "scene": "res://games/jam_roll/jam_roll.tscn"},
	{"id": "one_thread", "code": "OT", "gen": 1, "title": "One Thread", "tag": "One line through everything",
		"color": Color("4a8ff5"), "bg": Color("ecf3ff"), "scene": "res://games/one_thread/one_thread.tscn"},
	{"id": "glow_jars", "code": "GJ", "gen": 1, "title": "Glow Jars", "tag": "Wake up the fireflies",
		"color": Color("f5a623"), "bg": Color("1d1b3a"), "dark": true, "scene": "res://games/glow_jars/glow_jars.tscn"},
	{"id": "hold_out", "code": "HO", "gen": 1, "title": "Hold Out", "tag": "Survive the bomb storm",
		"color": Color("6a4bd8"), "bg": Color("2b2350"), "scene": "res://games/crumble/crumble.tscn"},
	{"id": "dig_out", "code": "DO", "gen": 1, "title": "Dig Out", "tag": "Let the bombs do the digging",
		"color": Color("b0653a"), "bg": Color("2b2350"), "scene": "res://games/crumble/crumble.tscn"},
	{"id": "sugar_loop", "code": "SU", "gen": 2, "title": "Sugar Loop", "tag": "Sort the jars, round and round",
		"color": Color("17a9b5"), "bg": Color("e6f7f8"), "scene": "res://games/sugar_loop/sugar_loop.tscn"},
	{"id": "clack", "code": "CK", "gen": 1, "title": "Clack", "tag": "Flick marbles, fuse pairs",
		"color": Color("e0574a"), "bg": Color("fbeee6"), "scene": "res://games/clack/clack.tscn"},
	{"id": "fuse_feud", "code": "FF", "gen": 1, "title": "Fuse Feud", "tag": "Blobs versus bots, turn by turn",
		"color": Color("e8702a"), "bg": Color("2b2350"), "scene": "res://games/feud/feud.tscn"},
	{"id": "gummy_march", "code": "GM", "gen": 1, "title": "Gummy March", "tag": "Right flavour, right gate",
		"color": Color("c447d6"), "bg": Color("fbeefc"), "scene": "res://games/gummy_march/gummy_march.tscn"},
	{"id": "jam_stand", "code": "JS", "gen": 1, "title": "Jam Stand", "tag": "Pick, cook, serve, by walking",
		"color": Color("e8833a"), "bg": Color("fdf2e8"), "scene": "res://games/jam_stand/jam_stand.tscn"},
	{"id": "sticker_sheet", "code": "SS", "gen": 2, "title": "Sticker Sheet", "tag": "Count the runs, peel the picture",
		"color": Color("9a5ad8"), "bg": Color("f5effc"), "scene": "res://games/sticker_sheet/sticker_sheet.tscn"},
	{"id": "lunchbox", "code": "LB", "gen": 1, "title": "Lunchbox", "tag": "Pack every snack, no gaps",
		"color": Color("6aa33a"), "bg": Color("eff7e8"), "scene": "res://games/lunchbox/lunchbox.tscn"},
	{"id": "nibble", "code": "NB", "gen": 2, "title": "Nibble", "tag": "Eat the picture from the outside in",
		"color": Color("2c8fbf"), "bg": Color("e8f4fa"), "scene": "res://games/nibble/nibble.tscn"},
	{"id": "glow_hive", "code": "GH", "gen": 1, "title": "Glow Hive", "tag": "Wake the fireflies, six ways round",
		"color": Color("f2c230"), "bg": Color("1d1b3a"), "dark": true, "scene": "res://games/glow_jars/glow_jars.tscn"},
	{"id": "fade_words", "code": "FW", "gen": 1, "title": "Fade Words", "tag": "Find the words, watch the rest fade",
		"color": Color("e8913a"), "bg": Color("fdf3e7"), "scene": "res://games/words/fade_words.tscn"},
	{"id": "tumblers", "code": "TB", "gen": 1, "title": "Tumblers", "tag": "Spin the wheels into words",
		"color": Color("2a9d8f"), "bg": Color("e7f6f4"), "scene": "res://games/words/tumblers.tscn"},
	{"id": "rungs", "code": "RG", "gen": 1, "title": "Rungs", "tag": "One letter at a time, top to bottom",
		"color": Color("6c5ce7"), "bg": Color("efedfd"), "scene": "res://games/words/rungs.tscn"},
	{"id": "word_thread", "code": "WT", "gen": 1, "title": "Word Thread", "tag": "One line that spells it all",
		"color": Color("e05a8a"), "bg": Color("fdeef3"), "scene": "res://games/words/word_thread.tscn"},
	{"id": "packing_list", "code": "PL", "gen": 1, "title": "Packing List", "tag": "Every word has its spot",
		"color": Color("b07d3a"), "bg": Color("f8f1e6"), "scene": "res://games/words/packing_list.tscn"},
	{"id": "ant_picnic", "code": "AP", "gen": 1, "title": "Ant Picnic", "tag": "Shove the ants off the blanket",
		"color": Color("c8553d"), "bg": Color("fbf0e6"), "scene": "res://games/ant_picnic/ant_picnic.tscn"},
	{"id": "jam_spread", "code": "SP", "gen": 1, "title": "Jam Spread", "tag": "Strawberry versus blueberry, on toast",
		"color": Color("c2345a"), "bg": Color("fdeef0"), "scene": "res://games/jam_spread/jam_spread.tscn"},
	{"id": "spark_works", "code": "SW", "gen": 1, "title": "Spark Works", "tag": "Wire the relays, run the machine",
		"color": Color("2ec4d6"), "bg": Color("0f2228"), "dark": true, "scene": "res://games/spark_works/spark_works.tscn"},
	{"id": "pairs_pyramid", "code": "PY", "gen": 1, "title": "Pairs Pyramid", "tag": "One up, one down, clear the peaks",
		"color": Color("d4a017"), "bg": Color("fbf5e1"), "scene": "res://games/pyramid/pyramid.tscn"},
]

const HOME: Array = [
	["Puzzles", ["lilypad", "sugar_loop", "one_thread", "glow_jars", "glow_hive", "spark_works", "sweet_line", "sticker_sheet", "lunchbox", "nibble"]],
	["Words", ["fade_words", "tumblers", "rungs", "word_thread", "packing_list"]],
	["Cards", ["pairs_pyramid"]],
	["Tactics", ["fuse_feud", "ant_picnic", "jam_spread"]],
	["Arcade", ["gummy_march", "jam_stand", "clack", "hold_out", "dig_out", "jam_roll"]],
]


static func by_id(id: String) -> Dictionary:
	for g in LIST:
		if g.id == id:
			return g
	return {}


## {title, color} of a marble in the jar: a puzzle, or a game won at a table.
static func marble(i: int) -> Dictionary:
	if i >= MpGames.MARBLE:
		var g: MpGame = MpGames.all()[clampi(i - MpGames.MARBLE, 0, MpGames.all().size() - 1)]
		return {"title": g.title, "color": g.accent}
	return LIST[clampi(i, 0, LIST.size() - 1)]


static func index_of(id: String) -> int:
	for i in LIST.size():
		if LIST[i].id == id:
			return i
	return -1


## Rotates once a day so the home screen feels fresh.
static func todays_pick() -> int:
	return int(Time.get_unix_time_from_system() / 86400.0) % LIST.size()
