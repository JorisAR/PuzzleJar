class_name IsleView
extends MpView
## Honey Isle on screen: the island on top; your goods, the build buttons and the turn buttons below.
## Building is two taps: the spot, then the same spot (or "Place here") again, so a slip costs nothing.

const GAP := 10.0
const HAND_H := 92.0
const ROW_H := 80.0

var _g := HoneyIsle.new()
var _s: Dictionary = {}
var _my := -1
var _mode := ""              # what a tap on the island places: h cottage, r path, c bakery, b ants, "" nothing
var _spots: Array = []       # where it may go
var _sel := -1
var _mid := Vector2.ZERO     # middle of the island
var _u := 60.0               # radius of a tile
var _sea := Rect2()
var _hand := Rect2()
var _b := {}                 # name -> JuicyButton
var _sheet: Sheet
var _sheet_ph := -1
var _pop := {}               # {kind, at}: the piece just placed
var _pop_t := 1.0
var _dice_t := 1.0
var _gain_t := 1.0
var _gain: Array = []
var _dice_key := ""


func _ready() -> void:
	own_sounds = true
	for e: Array in [["path", "Path", HoneyIsle.COST_PATH], ["cottage", "Cottage", HoneyIsle.COST_COTTAGE], ["bakery", "Bakery", HoneyIsle.COST_BAKERY], ["card", "Surprise", HoneyIsle.COST_CARD]]:
		var b := BuildButton.new()
		b.text = e[1]
		b.cost = e[2]
		_add(e[0], b)
	for k in ["trade", "cards", "go", "yes", "no", "v0", "v1", "v2"]:
		_add(k, JuicyButton.new())
	resized.connect(_fit)
	_fit()


func _add(key: String, b: JuicyButton) -> void:
	b.radius = 24
	b.depth = 5.0
	b.font_size = 24
	b.visible = false
	b.pressed.connect(_press.bind(key))
	add_child(b)
	_b[key] = b


func _fit() -> void:
	var y := size.y - ROW_H
	_row(["trade", "cards", "go"], [1.0, 1.0, 1.5], y)
	_row(["no", "yes"], [1.0, 1.5], y)
	y -= ROW_H + GAP
	_row(["path", "cottage", "bakery", "card"], [1.0, 1.0, 1.0, 1.0], y)
	_row(["v0", "v1", "v2"], [1.0, 1.0, 1.0], y)
	y -= HAND_H + GAP
	_hand = Rect2(0, y, size.x, HAND_H)
	_sea = Rect2(0, 0, size.x, maxf(120.0, y - 14.0))
	_u = minf(size.x / 10.3, _sea.size.y / 9.7)
	_mid = _sea.get_center()
	queue_redraw()


func _row(keys: Array, share: Array, y: float) -> void:
	var all := 0.0
	for v: float in share:
		all += v
	var x := 0.0
	var w := size.x - GAP * (keys.size() - 1)
	for i in keys.size():
		var bw: float = w * share[i] / all
		Ui.place(_b[keys[i]], Rect2(x, y, bw, ROW_H))
		x += bw + GAP


# --- state -------------------------------------------------------------------------------

func show_state(s: Dictionary, my_seat: int, last: Variant) -> void:
	var fresh := _s.is_empty()
	var was_ph := int(_s.get("ph", -1))
	var was_t := int(_s.get("t", -1))
	if my_seat != _my:
		_close_sheet() # never leave one player's hand on screen for the next
	_s = s
	_my = my_seat
	var key := "%d/%s" % [int(s.rd), str(s.di)]
	if key != _dice_key and int(s.di[0]) > 0 and not fresh and last is Array and last[1].get("k") == "roll":
		_dice_t = 0.0
		_run("_dice_t", 0.28)
		_gain = s.gn[_my] if _my >= 0 and _my < s.gn.size() else []
		_gain_t = 0.0
		_run("_gain_t", 1.5)
		Sfx.play("clink", 0.8)
	_dice_key = key
	if last is Array:
		_show_move(int(last[0]), last[1])
	if int(s.ph) != was_ph or int(s.t) != was_t or not enabled:
		_mode = ""
		_sel = -1
	if _sheet and (not enabled or int(s.ph) != _sheet_ph):
		_close_sheet()
	_update()
	if enabled and int(s.ph) == HoneyIsle.DROP and was_ph != HoneyIsle.DROP and int(s.owe[_my]) > 0:
		_drop_sheet.call_deferred()


func _show_move(seat: int, a: Dictionary) -> void:
	match a.get("k"):
		"h", "c":
			_pop = {"kind": "corner", "at": int(a.v)}
		"r":
			_pop = {"kind": "side", "at": int(a.e)}
		"b":
			_pop = {"kind": "ant", "at": int(a.x)}
		"re":
			if a.y:
				Sfx.play("pop", 1.2)
			return
		"play", "buy", "bt", "of":
			Sfx.play("pop", 1.0 + 0.08 * seat)
			return
		_:
			return
	Sfx.play("plop", 1.0 + 0.08 * seat)
	_pop_t = 0.0
	_run("_pop_t", 0.3)


func _run(prop: String, secs: float) -> void:
	create_tween().tween_method(func(v: float) -> void:
		set(prop, v)
		queue_redraw(), 0.0, 1.0, Fx.d(secs))


func _update() -> void:
	if _s.is_empty():
		return
	var ph := int(_s.ph)
	var mine := enabled and _my == int(_s.t)
	if mine and _s.of.is_empty():
		match ph:
			HoneyIsle.COTTAGE: _mode = "h"
			HoneyIsle.PATH, HoneyIsle.FREE: _mode = "r"
			HoneyIsle.ANTS: _mode = "b"
	_spots = _find_spots() if mine else []
	if not _spots.has(_sel):
		_sel = -1
	var hand: Array = _s.h[_my] if _my >= 0 else []
	var main: bool = mine and ph == HoneyIsle.MAIN and _s.of.is_empty()
	var picking := mine and ph == HoneyIsle.STEAL
	for k: String in _b:
		_b[k].visible = false
	if int(_s.w) != -2 or _my < 0:
		queue_redraw()
		return
	if picking:
		var v := _g.victims(_s)
		for i in mini(3, v.size()):
			_button("v%d" % i, name_of(v[i]), "", color_of(v[i]), true)
	elif not _deal_open(): # the offer takes this row
		_build("path", "r", main and _g.paths(_s, _my) < HoneyIsle.MAX_PATHS and _g.has_goods(hand, HoneyIsle.COST_PATH) and not _g.path_spots(_s, _my).is_empty())
		_build("cottage", "h", main and _g.built(_s, _my, 1) < HoneyIsle.MAX_COTTAGES and _g.has_goods(hand, HoneyIsle.COST_COTTAGE) and not _g.cottage_spots(_s, _my).is_empty())
		_build("bakery", "c", main and _g.built(_s, _my, 2) < HoneyIsle.MAX_BAKERIES and _g.has_goods(hand, HoneyIsle.COST_BAKERY) and not _g.bakery_spots(_s, _my).is_empty())
		_build("card", "?", main and not _s.deck.is_empty() and _g.has_goods(hand, HoneyIsle.COST_CARD))
	if _deal_open() and int(_s.of.by) == _my:
		_button("no", "Take it back", "close", Pal.CARD, enabled)
	elif _deal_open():
		_button("no", "No thanks", "close", Pal.CARD, enabled)
		_button("yes", "Deal!", "check", Pal.GOOD, enabled)
	else:
		_button("trade", "Trade", "", Pal.CARD, main)
		_button("cards", "Cards (%d)" % _g.card_count(_s, _my), "", Pal.CARD, _g.card_count(_s, _my) > 0)
		_go_button(ph, mine, main)
	queue_redraw()


## Is there an offer this player made, or still has to answer?
func _deal_open() -> bool:
	return not _s.of.is_empty() and _my >= 0 and (int(_s.of.by) == _my or int(_s.of.a[_my]) == 0)


func _go_button(ph: int, mine: bool, main: bool) -> void:
	if _sel >= 0:
		_button("go", "Place here", "check", Pal.GOOD, true)
	elif enabled and ph == HoneyIsle.DROP:
		_button("go", "Drop %d goods" % int(_s.owe[_my]), "", Pal.BAD, true)
	elif mine and ph == HoneyIsle.ROLL:
		_button("go", "Roll", "", Pal.BRAND, true)
	elif main and _mode != "":
		_button("go", "Cancel", "close", Pal.CARD, true)
	elif main:
		_button("go", "End turn", "next", Pal.BRAND, true)
	else:
		_button("go", "End turn", "next", Pal.CARD, false)


func _button(key: String, text: String, icon: String, fill: Color, on: bool) -> void:
	var b: JuicyButton = _b[key]
	b.fill = fill
	b.fg = Ui.on(fill)
	b.text = text
	b.icon = icon
	b.disabled = not on
	b.visible = true


func _build(key: String, mode: String, on: bool) -> void:
	var b: BuildButton = _b[key]
	b.visible = true
	b.disabled = not on
	b.fill = color_of(_my).lerp(Color.WHITE, 0.55) if _mode == mode and on else Pal.CARD
	b.queue_redraw()


func _find_spots() -> Array:
	match _mode:
		"h": return _g.cottage_spots(_s, _my)
		"r": return _g.path_spots(_s, _my)
		"c": return _g.bakery_spots(_s, _my)
		"b": return _g.ant_spots(_s)
	return []


# --- words ---------------------------------------------------------------------------------

func prompt() -> String:
	if _s.is_empty() or int(_s.w) != -2:
		return ""
	if not _s.of.is_empty():
		if int(_s.of.by) == _my:
			return "Waiting for an answer…"
		return "%s has an offer" % name_of(int(_s.of.by))
	var ph := int(_s.ph)
	if enabled:
		match ph:
			HoneyIsle.COTTAGE: return "Place a cottage on a corner"
			HoneyIsle.PATH: return "Now a path next to it"
			HoneyIsle.DROP: return "A 7! Drop %d of your goods" % int(_s.owe[_my])
			HoneyIsle.ANTS: return "Move the ants to another tile"
			HoneyIsle.STEAL: return "Take a good from whom?"
			HoneyIsle.FREE: return "Place %s" % ("a free path" if int(_s.fr) == 1 else "two free paths")
		if _mode != "":
			return {"h": "Tap a corner for your cottage", "r": "Tap a side for your path", "c": "Tap a cottage to turn it into a bakery"}.get(_mode, "")
	return _last_line()


func _last_line() -> String:
	if _s.log.is_empty():
		return ""
	var e: Array = _s.log.back()
	var you := int(e[1]) == _my
	var who := "You" if you else name_of(int(e[1]))
	match e[0]:
		"roll": return "%s rolled %d" % [who, int(e[2])]
		"cottage": return "%s built a cottage" % who
		"bakery": return "%s built a bakery" % who
		"path": return "%s laid a path" % who
		"buy": return "%s bought a surprise" % who
		"drop": return "%s dropped %d goods" % [who, int(e[2])]
		"ants": return "%s moved the ants" % who
		"bank": return "%s swapped %s at the bank" % [who, _list(e[2]) + " for " + _list(e[3])]
		"nodeal": return "Nobody took %s offer" % ("your" if you else name_of(int(e[1])) + "'s")
		"deal": return "%s gave %s for %s" % [who, _list(e[3]), _list(e[4])]
		"play":
			if int(e[2]) == HoneyIsle.GRAB:
				return "%s grabbed all the %s" % [who, HoneyIsle.GOODS[int(e[3])].to_lower()]
			return "%s played %s" % [who, HoneyIsle.CARDS[int(e[2])]]
		"steal":
			var what := "a good" if int(e[3]) == HoneyIsle.NONE else HoneyIsle.GOODS[int(e[3])].to_lower()
			return "%s took %s from %s" % [who, what, "you" if int(e[2]) == _my else name_of(int(e[2]))]
	return ""


func _list(goods: Array) -> String:
	var out: Array[String] = []
	for g in 5:
		if int(goods[g]) > 0:
			out.append("%d %s" % [int(goods[g]), HoneyIsle.GOODS[g].to_lower()])
	return " + ".join(out)


# --- touching --------------------------------------------------------------------------------

func _press(key: String) -> void:
	if not enabled and key != "cards":
		return
	match key:
		"path": _toggle("r")
		"cottage": _toggle("h")
		"bakery": _toggle("c")
		"card": act.emit({"k": "buy"})
		"trade": _trade_sheet()
		"cards": _cards_sheet()
		"no": act.emit({"k": "no"} if int(_s.of.by) == _my else {"k": "re", "id": int(_s.of.id), "y": false})
		"yes": act.emit({"k": "re", "id": int(_s.of.id), "y": true})
		"v0", "v1", "v2": act.emit({"k": "s", "p": _g.victims(_s)[int(key.right(1))]})
		"go":
			if _sel >= 0:
				_place()
			elif int(_s.ph) == HoneyIsle.DROP:
				_drop_sheet()
			elif int(_s.ph) == HoneyIsle.ROLL:
				act.emit({"k": "roll"})
			elif _mode != "":
				_toggle(_mode)
			else:
				act.emit({"k": "e"})


func _toggle(m: String) -> void:
	_mode = "" if _mode == m else m
	_sel = -1
	_update()
	hint.emit()


func _place() -> void:
	var at := _sel
	var m := _mode
	_sel = -1
	_mode = ""
	match m:
		"h": act.emit({"k": "h", "v": at})
		"c": act.emit({"k": "c", "v": at})
		"r": act.emit({"k": "r", "e": at})
		"b": act.emit({"k": "b", "x": at})


func _at(p: Vector2) -> Vector2:
	return _mid + p * _u


func _spot_pos(i: int) -> Vector2:
	match _mode:
		"r": return _at(IsleMap.side_mid(i))
		"b": return _at(IsleMap.hex_pos[i])
	return _at(IsleMap.corner_pos[i])


func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if not mb or mb.button_index != MOUSE_BUTTON_LEFT or mb.pressed or not enabled or _s.is_empty():
		return
	if int(_s.ph) == HoneyIsle.ROLL and _dice_rect().grow(16).has_point(mb.position):
		act.emit({"k": "roll"})
		return
	if not _sea.has_point(mb.position) or _spots.is_empty():
		return
	var best := -1
	var near := _u * (1.0 if _mode == "b" else 0.62)
	for i: int in _spots:
		var d := _spot_pos(i).distance_to(mb.position)
		if d < near:
			near = d
			best = i
	if best >= 0 and best == _sel:
		_place()
		return
	_sel = best
	if best >= 0:
		Sfx.play("tap", 1.1)
		Save.buzz(8)
	_update()


# --- sheets ----------------------------------------------------------------------------------

func _open(title: String, can_close := true) -> Sheet:
	_close_sheet()
	_sheet = Sheet.open(get_parent() as Control, 660.0)
	_sheet.dismissable = can_close
	_sheet_ph = int(_s.ph)
	_sheet.add_title(title)
	var s := _sheet
	s.dismissed.connect(func() -> void:
		if _sheet == s:
			_sheet = null)
	return _sheet


func _close_sheet() -> void:
	if _sheet and is_instance_valid(_sheet):
		_sheet.close()
	_sheet = null


func _trade_sheet() -> void:
	if _sheet:
		return
	var s := _open("Trade")
	var hand: Array = _s.h[_my]
	var give := GoodsRow.new().setup("You give", hand, 99, true)
	var get_ := GoodsRow.new().setup("You get", [19, 19, 19, 19, 19])
	s.add_item(give, GoodsRow.H, 8)
	s.add_item(get_, GoodsRow.H, 6)
	var any := 2
	var twos: Array[String] = []
	for i in 5:
		var r := _g.rate(_s, _my, i)
		any = maxi(any, r)
		if r == 2:
			twos.append(HoneyIsle.GOODS[i].to_lower())
	s.add_para("Bank: %d of a kind%s for any 1" % [any, "" if twos.is_empty() else ", or 2 " + " / ".join(twos)], false, 22)
	var pair := s.add_pair("Swap at bank", "", func() -> void:
		s.close()
		act.emit({"k": "bt", "g": give.count.duplicate(), "w": get_.count.duplicate()}),
		"Offer it", "people", func() -> void:
			s.close()
			act.emit({"k": "of", "g": give.count.duplicate(), "w": get_.count.duplicate()}), Pal.BRAND)
	var check := func() -> void:
		pair[0].disabled = not _g.bank_ok(_s, _my, give.count, get_.count)
		pair[1].disabled = _s.tr == "bank" or give.sum() == 0 or get_.sum() == 0
		_tint(pair[0])
		_tint(pair[1])
	# the same good can't go both ways, so counting it on one side takes it off the other
	give.changed.connect(func() -> void:
		_untangle(give, get_)
		check.call())
	get_.changed.connect(func() -> void:
		_untangle(get_, give)
		check.call())
	check.call()
	s.show_up()


## Coloured only when it would do something.
func _tint(b: JuicyButton) -> void:
	b.fill = Pal.BG if b.disabled else Pal.BRAND
	b.fg = Ui.on(b.fill)


func _untangle(now: GoodsRow, other: GoodsRow) -> void:
	for i in 5:
		if now.count[i] > 0 and other.count[i] > 0:
			other.count[i] = 0
			other.queue_redraw()


func _drop_sheet() -> void:
	if _sheet or not enabled or int(_s.ph) != HoneyIsle.DROP or int(_s.owe[_my]) == 0:
		return
	var n := int(_s.owe[_my])
	var s := _open("Drop %d goods" % n)
	s.add_text("A 7 was rolled, and you hold more than 7")
	var row := GoodsRow.new().setup("", _s.h[_my], n, true)
	s.add_item(row, GoodsRow.H, 14)
	var b := s.add_button("Pick %d" % n, "", Pal.BAD, Color.WHITE, func() -> void: act.emit({"k": "d", "c": row.count.duplicate()}))
	b.disabled = true
	row.changed.connect(func() -> void:
		b.disabled = row.sum() != n
		b.text = "Drop them" if row.sum() == n else "Pick %d more" % (n - row.sum()))
	s.show_up()


func _cards_sheet() -> void:
	if _sheet or _my < 0 or _s.dc[_my].size() != 5:
		return
	var s := _open("Your surprise cards")
	s.add_text("Play one a turn, from the turn after you get it")
	for c in 5:
		var new_ := int(_s.dn[c]) if int(_s.t) == _my and _s.dn.size() == 5 else 0
		var n := int(_s.dc[_my][c])
		if n + new_ == 0:
			continue
		var row := CardRow.new()
		row.title = HoneyIsle.CARDS[c] + ("" if n + new_ == 1 else "  ×%d" % (n + new_))
		row.text = HoneyIsle.CARD_TEXT[c] if n > 0 or c == HoneyIsle.STAR else "From your next turn on."
		row.playable = c != HoneyIsle.STAR
		row.on = enabled and _g.can_play(_s, _my, c)
		row.play.connect(func() -> void:
			s.close()
			_play_card(c))
		s.add_item(row, CardRow.H, 10)
	s.add_button("Close", "close", Pal.BG, Pal.INK, func() -> void: pass)
	s.show_up()


func _play_card(c: int) -> void:
	if c != HoneyIsle.PICK and c != HoneyIsle.GRAB:
		act.emit({"k": "play", "c": c})
		return
	var n := 2 if c == HoneyIsle.PICK else 1
	var s := _open(HoneyIsle.CARDS[c])
	s.add_text("Any two goods from the bank" if n == 2 else "Everyone hands you all they have of it")
	var row := GoodsRow.new().setup("", _s.bank if n == 2 else [1, 1, 1, 1, 1], n)
	s.add_item(row, GoodsRow.H, 14)
	var b := s.add_button("Take them" if n == 2 else "Grab it", "check", Pal.BRAND, Color.WHITE, func() -> void:
		var got: Array = []
		for g in 5:
			for k in row.count[g]:
				got.append(g)
		act.emit({"k": "play", "c": c, "x": got[0], "y": got[-1]}))
	b.disabled = true
	row.changed.connect(func() -> void: b.disabled = row.sum() != n)
	s.show_up()


# --- drawing -----------------------------------------------------------------------------------

func _process(_dt: float) -> void:
	if not _spots.is_empty() and is_visible_in_tree() and Fx.lively():
		queue_redraw() # the spots you can tap breathe


func _draw() -> void:
	if _s.is_empty():
		return
	Ui.rrect(self, _sea, Color("c4e8f3"), 36)
	for h in IsleMap.HEXES:
		IsleArt.hexagon(self, _at(IsleMap.hex_pos[h]), _u * 1.14, Color("f6edd6"))
	_draw_harbours()
	for h in IsleMap.HEXES:
		_draw_tile(h)
	for e in IsleMap.SIDES:
		if int(_s.so[e]) >= 0:
			IsleArt.path(self, _at(IsleMap.corner_pos[IsleMap.side_ends[e][0]]), _at(IsleMap.corner_pos[IsleMap.side_ends[e][1]]), _u * _grow("side", e), color_of(int(_s.so[e])))
	for c in IsleMap.CORNERS:
		if int(_s.co[c]) >= 0:
			IsleArt.house(self, _at(IsleMap.corner_pos[c]), _u * 0.24 * _grow("corner", c), color_of(int(_s.co[c])), int(_s.cl[c]))
	_draw_spots()
	_draw_dice()
	_draw_prizes()
	if _my >= 0 and int(_s.w) == -2:
		_draw_hand()
		if _deal_open():
			_draw_offer()


func _grow(kind: String, at: int) -> float:
	if _pop_t >= 1.0 or _pop.get("kind") != kind or int(_pop.at) != at:
		return 1.0
	return 1.0 + 0.7 * sin(PI * _pop_t)


func _draw_tile(h: int) -> void:
	var c := _at(IsleMap.hex_pos[h])
	var good := int(_s.hx[h])
	IsleArt.hexagon(self, c, _u * 0.95, IsleArt.LAND[good])
	var n := int(_s.nu[h])
	var here := int(_s.ant) == h
	if good != HoneyIsle.NONE:
		IsleArt.good(self, good, c - Vector2(0, _u * 0.5), _u * 0.2)
	if n > 0:
		var t := c + Vector2(0, _u * 0.18)
		var paid: bool = n == int(_s.di[0]) + int(_s.di[1]) and not here and int(_s.ph) >= HoneyIsle.MAIN
		if paid:
			Art.circle(self, t, _u * (0.42 + 0.2 * (1.0 - minf(1.0, _gain_t * 3.0))), Pal.INK)
		Art.circle(self, t, _u * 0.35, Color("fffaf0", 0.55 if here else 1.0))
		var col := Color("d8383f") if n in [6, 8] else Pal.INK
		Ui.text_centered(self, Ui.BOLD, str(n), t - Vector2(0, _u * 0.05), int(_u * 0.36), Color(col, 0.4 if here else 1.0))
		var dots := IsleBot.pips(n)
		for i in dots:
			Art.circle(self, t + Vector2((i - (dots - 1) * 0.5) * _u * 0.085, _u * 0.2), _u * 0.028, col)
	if here:
		IsleArt.ant(self, c + Vector2(0, _u * 0.16), _u * 0.36 * _grow("ant", h))


func _draw_harbours() -> void:
	for i in IsleMap.harbour_side.size():
		var e: int = IsleMap.harbour_side[i]
		var m := IsleMap.side_mid(e)
		var p := _at(m + m.normalized() * 0.7)
		for c: int in IsleMap.side_ends[e]:
			draw_line(p, _at(IsleMap.corner_pos[c]), Color("b98a5e"), _u * 0.09, true)
		var good := int(_s.hb[i])
		Art.circle(self, p, _u * 0.36, Color.WHITE)
		if good == HoneyIsle.NONE:
			Ui.text_centered(self, Ui.BOLD, "3:1", p, int(_u * 0.29), Pal.INK)
		else:
			IsleArt.good(self, good, p - Vector2(0, _u * 0.09), _u * 0.16)
			Ui.text_centered(self, Ui.BOLD, "2:1", p + Vector2(0, _u * 0.21), int(_u * 0.2), Pal.INK)


func _draw_spots() -> void:
	var col := color_of(_my)
	var beat := 1.0 + 0.1 * sin(Time.get_ticks_msec() * 0.006)
	for i: int in _spots:
		var p := _spot_pos(i)
		if _mode == "b":
			draw_arc(p + Vector2(0, _u * 0.18), _u * 0.44 * beat, 0, TAU, 32, Color(Pal.INK, 0.45), 4.0, true)
		elif i != _sel:
			Art.circle(self, p, _u * 0.17 * beat, Color.WHITE)
			Art.circle(self, p, _u * 0.11 * beat, col)
	if _sel < 0:
		return
	var at := _spot_pos(_sel)
	match _mode:
		"r":
			IsleArt.path(self, _at(IsleMap.corner_pos[IsleMap.side_ends[_sel][0]]), _at(IsleMap.corner_pos[IsleMap.side_ends[_sel][1]]), _u * 1.25, col, 0.9)
		"b":
			IsleArt.ant(self, at + Vector2(0, _u * 0.16), _u * 0.46)
		_:
			Art.circle(self, at, _u * 0.5, Color(col, 0.3))
			IsleArt.house(self, at, _u * 0.3, col, 2 if _mode == "c" else 1, 0.95)


func _dice_rect() -> Rect2:
	return Rect2(16, 16, _u * 1.65, _u * 0.8)


func _draw_dice() -> void:
	var r := _dice_rect()
	var ready := enabled and int(_s.ph) == HoneyIsle.ROLL
	if int(_s.di[0]) == 0 and not ready:
		return
	var s := r.size.y * 0.86
	for k in 2:
		var n := maxi(1, int(_s.di[k]))
		var rot := 0.0
		if _dice_t < 1.0:
			n = 1 + (int(_dice_t * 14.0) * (3 + k * 2)) % 6
			rot = (1.0 - _dice_t) * 3.0 * (1 if k == 0 else -1)
		IsleArt.die(self, r.position + Vector2(s * 0.5 + k * s * 1.12, s * 0.5), s, n, color_of(int(_s.t)) if ready else Color.WHITE, rot)


## Who holds the two prizes, in the corners of the sea.
func _draw_prizes() -> void:
	for k in 2:
		var who := int(_s.lp) if k == 0 else int(_s.la)
		if who < 0:
			continue
		var text := "Longest path %d" % int(_s.rl[who]) if k == 0 else "Ant catchers %d" % int(_s.kn[who])
		var w := Ui.BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 50.0
		var r := Rect2(12.0 if k == 0 else _sea.size.x - w - 12.0, _sea.end.y - 46.0, w, 34)
		Ui.rrect(self, r, Color(1, 1, 1, 0.9), 17)
		Art.marble(self, r.position + Vector2(20, 17), 10, color_of(who))
		draw_string(Ui.BOLD, r.position + Vector2(38, 23), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Pal.INK)


func _draw_hand() -> void:
	var hand: Array = _s.h[_my]
	if hand.size() != 5:
		return
	var w := (_hand.size.x - GAP * 4.0) / 5.0
	for g in 5:
		var r := Rect2(g * (w + GAP), _hand.position.y, w, HAND_H)
		var n := int(hand[g])
		Ui.rrect(self, r, IsleArt.LAND[g].lerp(Color.WHITE, 0.45) if n > 0 else Color(1, 1, 1, 0.55), 22)
		IsleArt.good(self, g, r.position + Vector2(w * 0.32, HAND_H * 0.4), 19)
		Ui.text_centered(self, Ui.BOLD, str(n), r.position + Vector2(w * 0.7, HAND_H * 0.4), 34, Pal.INK if n > 0 else Pal.MUTED)
		Ui.text_centered(self, Ui.REG, HoneyIsle.GOODS[g], r.position + Vector2(w * 0.5, HAND_H - 15), 17, Pal.INK if n > 0 else Pal.MUTED)
		if _gain_t < 1.0 and _gain.size() == 5 and int(_gain[g]) > 0:
			var up := Vector2(r.end.x - 26, r.position.y - 4 - 16.0 * minf(1.0, _gain_t * 4.0))
			var a := clampf((1.0 - _gain_t) * 4.0, 0.0, 1.0)
			Art.circle(self, up, 22, Color(Pal.GOOD, a))
			Ui.text_centered(self, Ui.BOLD, "+%d" % int(_gain[g]), up, 22, Color(1, 1, 1, a))


## The offer on the table, from where you sit.
func _draw_offer() -> void:
	var by := int(_s.of.by)
	var ours := by == _my
	var col := color_of(by)
	var box := Rect2(0, _hand.end.y + GAP, size.x, ROW_H)
	Ui.rrect(self, box, col, 24)
	Ui.rrect(self, box.grow(-4.0), col.lerp(Color.WHITE, 0.82), 21)
	var y := box.get_center().y
	for k in 2:
		var x := box.size.x * 0.5 * k + 22.0
		var what: Array = _s.of.w if (k == 0) == ours else _s.of.g
		draw_string(Ui.BOLD, Vector2(x, y + 8), "You get" if k == 0 else "You give", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Pal.INK)
		IsleArt.pile(self, Vector2(x + 102, y), what, 17)


class BuildButton:
	extends JuicyButton
	var cost: Array = []

	func _draw() -> void:
		var a := 0.42 if disabled else 1.0
		Ui.rrect(self, Rect2(0, depth, size.x, size.y - depth), fill.darkened(0.09), radius)
		var r := Rect2(0, depth * _p, size.x, size.y - depth)
		Ui.rrect(self, r, fill, radius)
		Ui.text_centered(self, Ui.BOLD, text, r.position + Vector2(r.size.x * 0.5, 24), 22, Color(Pal.INK, a))
		var n := 0
		for v: int in cost:
			n += v
		var step := minf(27.0, (r.size.x - 20.0) / n)
		var x := r.size.x * 0.5 - step * (n - 1) * 0.5
		for g in 5:
			for k in cost[g]:
				IsleArt.good(self, g, r.position + Vector2(x, 54), step * 0.37)
				x += step
		if disabled:
			Ui.rrect(self, r, Color(fill, 0.5), radius)


class CardRow:
	extends Control
	signal play
	const H := 98.0
	var title := ""
	var text := ""
	var playable := true
	var on := false

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		if not playable:
			return
		var b := JuicyButton.make("Play", "", Pal.BRAND, Color.WHITE)
		b.radius = 22
		b.disabled = not on
		b.pressed.connect(func() -> void: play.emit())
		add_child(b)
		b.size = Vector2(112, 64)
		b.position = Vector2(size.x - 128, 16)
		resized.connect(func() -> void: b.position = Vector2(size.x - 128, 16))

	func _draw() -> void:
		Ui.rrect(self, Rect2(Vector2.ZERO, size), Pal.BG, 24)
		draw_string(Ui.BOLD, Vector2(22, 34), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 160, 25, Pal.INK)
		draw_multiline_string(Ui.REG, Vector2(22, 60), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - (165 if playable else 44), 20, 2, Pal.MUTED)
