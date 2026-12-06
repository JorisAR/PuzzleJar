class_name Rules
## Per-game options. A game lists its rows in `GameScreen._options()`; what the player
## picked is packed into one int (3 bits per row, 0 = default), so it can live in saves,
## history and puzzle codes.
##
## Rows and choices are append-only, like the game list: their positions are saved.

const BITS := 3


## `vals` line up with `names`; the default's value is never used, so null is fine there.
static func row(key: String, label: String, names: Array, vals: Array, def := 0) -> Dictionary:
	assert(names.size() == vals.size() and names.size() <= 7)
	return {"key": key, "label": label, "names": names, "vals": vals, "def": def}


## Which choice of row `i` is on.
static func at(list: Array[Dictionary], packed: int, i: int) -> int:
	var s := (packed >> (i * BITS)) & 7
	return list[i].def if s == 0 or s > list[i].names.size() else s - 1


static func put(list: Array[Dictionary], packed: int, i: int, choice: int) -> int:
	var s: int = 0 if choice == list[i].def else choice + 1
	return (packed & ~(7 << (i * BITS))) | (s << (i * BITS))


## {key: value} for every row that isn't on its default.
static func unpack(list: Array[Dictionary], packed: int) -> Dictionary:
	var out := {}
	for i in list.size():
		var c := at(list, packed, i)
		if c != list[i].def:
			out[list[i].key] = list[i].vals[c]
	return out


static func changed(list: Array[Dictionary], packed: int) -> int:
	return unpack(list, packed).size()
