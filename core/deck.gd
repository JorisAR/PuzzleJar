class_name Deck
## A standard 52-card deck for any game. A card is an int 0..51; rank 1..13 (ace..king), suit 0..3
## (hearts, diamonds, spades, clubs: 0 and 1 are red). Drawing lives in ui/card_art.gd.
## Shuffles take the caller's RandomNumberGenerator, so deals stay reproducible from a puzzle seed.

const SIZE := 52
const RANK_NAMES: Array[String] = ["", "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SUIT_NAMES: Array[String] = ["Hearts", "Diamonds", "Spades", "Clubs"]


static func rank(card: int) -> int:
	return card % 13 + 1


static func suit(card: int) -> int:
	return card / 13


static func make(rank_: int, suit_: int) -> int:
	return suit_ * 13 + rank_ - 1


static func is_red(card: int) -> bool:
	return suit(card) < 2


static func label(card: int) -> String:
	return RANK_NAMES[rank(card)]


## All 52 cards in order.
static func ordered() -> Array[int]:
	var d: Array[int] = []
	for c in SIZE:
		d.append(c)
	return d


## Fisher-Yates over a fresh deck (or over `cards`, in place).
static func shuffled(rng: RandomNumberGenerator, cards: Array[int] = []) -> Array[int]:
	var d := cards if not cards.is_empty() else ordered()
	for i in range(d.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := d[i]
		d[i] = d[j]
		d[j] = t
	return d


## Ranks one apart, optionally with king next to ace.
static func adjacent(a: int, b: int, wrap := true) -> bool:
	var d := absi(a - b)
	return d == 1 or (wrap and d == 12)
