class_name Puzzle
## A puzzle is fully described by (game, difficulty, seed, options). Everything else is
## regenerated from those, so a short code is enough to store or share one.
##
## Rules for generators, so that stays true:
##  - take randomness only from Puzzle.rng()
##  - never let time budgets change the result (count nodes, not milliseconds)
##  - bump the game's "gen" number in core/games.gd whenever output changes

const MIN_D := 1
const MAX_D := 10
const SEED_BITS := 30
const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ" # no I L O U
const NAMES: Array[String] = ["Gentle", "Easy", "Medium", "Hard", "Fiendish"]


static func name_of(d: int) -> String:
	return NAMES[clampi(floori((d - 1) / 2.0), 0, NAMES.size() - 1)]


## 0..1 position on the slider, handy for lerping.
static func k(d: int) -> float:
	return (clampi(d, MIN_D, MAX_D) - 1) / float(MAX_D - 1)


## Per-difficulty lookup table access.
static func pick(table: Array, d: int) -> Variant:
	return table[clampi(d - 1, 0, table.size() - 1)]


static func new_seed() -> int:
	var r := RandomNumberGenerator.new()
	r.randomize()
	return r.randi() & ((1 << SEED_BITS) - 1)


static func rng(id: String, d: int, seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%s/%d/%d" % [id, d, seed_value])
	return r


static func tail(seed_value: int) -> String:
	var s := ""
	for i in 6:
		s = ALPHABET[(seed_value >> (i * 5)) & 31] + s
	return s


## Options as text, "" when they're all on their defaults.
static func opts_tail(o: int) -> String:
	var s := ""
	while o > 0:
		s = ALPHABET[o & 31] + s
		o >>= 5
	return s


static func code(id: String, d: int, seed_value: int, o := 0) -> String:
	var s := "%s%d-%s" % [Games.by_id(id).code, d, tail(seed_value)]
	return s if o == 0 else s + "-" + opts_tail(o)


## {id, diff, seed, opts} or {} if the text isn't a code. Forgiving about case, spaces and O/0, I/1.
static func parse(text: String) -> Dictionary:
	var t := text.strip_edges().to_upper().replace(" ", "")
	var parts := t.split("-")
	if parts.size() < 2 or parts.size() > 3 or parts[0].length() < 3 or parts[1].length() != 6:
		return {}
	var id := ""
	for g in Games.LIST:
		if parts[0].begins_with(g.code):
			id = g.id
	var ds := parts[0].substr(2)
	if id == "" or not ds.is_valid_int():
		return {}
	var d := ds.to_int()
	if d < MIN_D or d > MAX_D:
		return {}
	var nums: Array[int] = []
	for i in range(1, parts.size()):
		if parts[i].is_empty() or parts[i].length() > 11:
			return {}
		var v := 0
		for ch in parts[i].replace("O", "0").replace("I", "1").replace("L", "1"):
			var at := ALPHABET.find(ch)
			if at < 0:
				return {}
			v = (v << 5) | at
		nums.append(v)
	return {"id": id, "diff": d, "seed": nums[0], "opts": nums[1] if nums.size() > 1 else 0}


static func clock(secs: int) -> String:
	if secs < 3600:
		return "%d:%02d" % [floori(secs / 60.0), secs % 60]
	return "%d:%02d:%02d" % [floori(secs / 3600.0), floori(secs / 60.0) % 60, secs % 60]
