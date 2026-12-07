class_name Words
## English word lists for the word games, loaded on first use.
##   answers: common words, most common first. Generators build puzzles from these.
##   accept:  every word we know (ENABLE, 3-8 letters). Anything here counts when a player makes it.
## Both are lowercase. Built by tools/build_words.py; changing them changes puzzles (bump "gen").

const MIN_LEN := 3
const MAX_LEN := 8

static var _answers := {}   # len -> PackedStringArray, frequency order
static var _accept := {}    # len -> PackedStringArray, sorted
static var _is_answer := {} # word -> true
static var _ready := false


static func ensure() -> void:
	if _ready:
		return
	_ready = true
	for n in range(MIN_LEN, MAX_LEN + 1):
		_answers[n] = PackedStringArray()
		_accept[n] = PackedStringArray()
	for w in FileAccess.get_file_as_string("res://assets/words/answers.txt").split("\n", false):
		if _answers.has(w.length()):
			_answers[w.length()].append(w)
			_is_answer[w] = true
	for w in FileAccess.get_file_as_string("res://assets/words/accept.txt").split("\n", false):
		if _accept.has(w.length()):
			_accept[w.length()].append(w)


## Common words of this length. `share` (0..1] keeps only the most common part of the list.
static func answers(n: int, share := 1.0) -> PackedStringArray:
	ensure()
	var all: PackedStringArray = _answers.get(n, PackedStringArray())
	if share >= 1.0:
		return all
	return all.slice(0, maxi(40, roundi(all.size() * share)))


static func is_word(w: String) -> bool:
	ensure()
	w = w.to_lower()
	var list: PackedStringArray = _accept.get(w.length(), PackedStringArray())
	var i := list.bsearch(w)
	return i < list.size() and list[i] == w


static func is_answer(w: String) -> bool:
	ensure()
	return _is_answer.has(w.to_lower())


## Is there any word of length n that starts with p?
static func has_prefix(p: String, n: int) -> bool:
	ensure()
	p = p.to_lower()
	if p.length() > n:
		return false
	var list: PackedStringArray = _accept.get(n, PackedStringArray())
	var i := list.bsearch(p)
	return i < list.size() and list[i].begins_with(p)


## Words from `pool` that fit `pat`, where "." is any letter.
static func matching(pool: PackedStringArray, pat: String) -> PackedStringArray:
	var out := PackedStringArray()
	for w in pool:
		if w.length() != pat.length():
			continue
		var ok := true
		for i in pat.length():
			if pat[i] != "." and pat[i] != w[i]:
				ok = false
				break
		if ok:
			out.append(w)
	return out


static func pick(rng: RandomNumberGenerator, list: PackedStringArray) -> String:
	return "" if list.is_empty() else list[rng.randi_range(0, list.size() - 1)]
