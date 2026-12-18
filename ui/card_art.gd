class_name CardArt
## Draws playing cards (see core/deck.gd). Every function takes the CanvasItem to draw on and the
## card's rectangle, so any game can use it at any size.

const FACE := Color("fffdf6")
const RED := Color("e8455b")
const BLACK := Color("2d2a4a")


## A face-up card. `dim` greys it (covered), `glow` is an outline colour (alpha 0 = none),
## `small` keeps only the left strip so a row of overlapping cards stays readable.
static func face(ci: CanvasItem, r: Rect2, card: int, dim := false, glow := Color(0, 0, 0, 0), small := false) -> void:
	var rad := r.size.x * 0.13
	Ui.rrect(ci, Rect2(r.position + Vector2(0, r.size.x * 0.06), r.size), Color(0, 0, 0, 0.2), rad)
	if glow.a > 0.01:
		Ui.rrect(ci, r.grow(3.0), glow, rad + 2.0)
	Ui.rrect(ci, r, FACE, rad)
	var col := RED if Deck.is_red(card) else BLACK
	var text := Deck.label(card)
	var fs := int(r.size.x * (0.46 if text.length() == 1 else 0.36))
	var suit := Deck.suit(card)
	if small:
		Ui.text_centered(ci, Ui.BOLD, text, Vector2(r.position.x + r.size.x * 0.34, r.position.y + r.size.y * 0.25), fs, col)
		pip(ci, suit, Vector2(r.position.x + r.size.x * 0.34, r.position.y + r.size.y * 0.66), r.size.x * 0.19, col)
	else:
		Ui.text_centered(ci, Ui.BOLD, text, Vector2(r.position.x + r.size.x * 0.3, r.position.y + r.size.y * 0.2), fs, col)
		pip(ci, suit, Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.66), r.size.x * 0.25, col)
	if dim:
		Ui.rrect(ci, r, Color(0.16, 0.14, 0.34, 0.34), rad)


## The back of a card in the game's colour. `lit` swaps it for a highlight colour.
static func back(ci: CanvasItem, r: Rect2, color: Color, lit := false) -> void:
	Ui.rrect(ci, Rect2(r.position + Vector2(0, 4), r.size), Color(0, 0, 0, 0.18), r.size.x * 0.12)
	Ui.rrect(ci, r, FACE, r.size.x * 0.12)
	Ui.rrect(ci, r.grow(-r.size.x * 0.07), color.darkened(0.1) if not lit else Color("ffb02e"), r.size.x * 0.09)
	var c := r.get_center()
	for k in 3:
		Art.circle(ci, c + Vector2(0, (k - 1) * r.size.y * 0.27), r.size.x * 0.1, Color(1, 1, 1, 0.22))


## A suit symbol centred on p, about 2.3 * s tall.
static func pip(ci: CanvasItem, suit: int, p: Vector2, s: float, col: Color) -> void:
	match suit:
		0:
			Art.heart(ci, p - Vector2(0, s * 0.1), s, col)
		1:
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s * 1.15), p + Vector2(s * 0.8, 0), p + Vector2(0, s * 1.15), p + Vector2(-s * 0.8, 0)]), col)
		2: # spade: a heart the other way up, with a stem
			Art.circle(ci, p + Vector2(-s * 0.42, s * 0.2), s * 0.52, col)
			Art.circle(ci, p + Vector2(s * 0.42, s * 0.2), s * 0.52, col)
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 0.9, s * 0.1), p + Vector2(0, -s * 1.0), p + Vector2(s * 0.9, s * 0.1), p + Vector2(0, s * 0.7)]), col)
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, s * 0.1), p + Vector2(s * 0.35, s * 1.0), p + Vector2(-s * 0.35, s * 1.0)]), col)
		_: # club
			Art.circle(ci, p + Vector2(0, -s * 0.5), s * 0.45, col)
			Art.circle(ci, p + Vector2(-s * 0.5, s * 0.3), s * 0.45, col)
			Art.circle(ci, p + Vector2(s * 0.5, s * 0.3), s * 0.45, col)
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s * 0.1), p + Vector2(s * 0.3, s * 1.0), p + Vector2(-s * 0.3, s * 1.0)]), col)
