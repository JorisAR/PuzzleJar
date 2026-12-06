class_name Fx
## The motion vocabulary. Everything animated goes through a handful of verbs
## so the whole app moves the same way.


static func d(t: float) -> float:
	return t * 0.35 if Save.calm else t


static func _center(n: CanvasItem) -> void:
	if n is Control:
		n.pivot_offset = n.size * 0.5


## One tween per node per channel; starting a new one replaces the old.
static func _tw(n: Node, key: String) -> Tween:
	var k := "fx_" + key
	if n.has_meta(k):
		var old: Tween = n.get_meta(k)
		if old:
			old.kill()
	var t := n.create_tween()
	n.set_meta(k, t)
	return t


static func pop_in(n: CanvasItem, delay := 0.0, from := 0.0, dur := 0.38) -> Tween:
	_center(n)
	n.scale = Vector2.ONE * from
	n.modulate.a = 0.0
	var t := _tw(n, "scale")
	if delay > 0.0:
		t.tween_interval(d(delay))
	t.tween_property(n, "scale", Vector2.ONE, d(dur)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(n, "modulate:a", 1.0, d(dur * 0.4))
	return t


static func pop_out(n: CanvasItem, delay := 0.0, dur := 0.2) -> Tween:
	_center(n)
	var t := _tw(n, "scale")
	if delay > 0.0:
		t.tween_interval(d(delay))
	t.tween_property(n, "scale", Vector2.ONE * 0.6, d(dur)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(n, "modulate:a", 0.0, d(dur))
	return t


## Quick squash that settles with a wobble.
static func punch(n: CanvasItem, amount := 0.15, dur := 0.4) -> Tween:
	_center(n)
	n.scale = Vector2(1.0 + amount, 1.0 - amount)
	n.modulate.a = 1.0
	var t := _tw(n, "scale")
	t.tween_property(n, "scale", Vector2.ONE, d(dur)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	return t


## "Nope."
static func shake(n: CanvasItem, deg := 5.0) -> Tween:
	_center(n)
	var t := _tw(n, "rot")
	n.rotation = 0.0
	for k: float in [1.0, -0.8, 0.5, -0.25]:
		t.tween_property(n, "rotation", deg_to_rad(deg * k), d(0.05)).set_trans(Tween.TRANS_SINE)
	t.tween_property(n, "rotation", 0.0, d(0.06))
	return t


## Little jump, used for win waves. Assumes the node is at rest.
static func hop(n: CanvasItem, height := 18.0, delay := 0.0) -> Tween:
	var base: float = n.position.y
	var t := _tw(n, "hop")
	if delay > 0.0:
		t.tween_interval(d(delay))
	t.tween_property(n, "position:y", base - height, d(0.15)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(n, "position:y", base, d(0.35)).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	return t


static func slide_in(n: Control, offset: Vector2, delay := 0.0, dur := 0.45) -> Tween:
	var to := n.position
	n.position = to + offset
	n.modulate.a = 0.0
	var t := _tw(n, "slide")
	if delay > 0.0:
		t.tween_interval(d(delay))
	t.tween_property(n, "position", to, d(dur)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(n, "modulate:a", 1.0, d(dur * 0.5))
	return t


static func fade(n: CanvasItem, to: float, dur := 0.2) -> Tween:
	var t := _tw(n, "fade")
	t.tween_property(n, "modulate:a", to, d(dur))
	return t


## Framerate-independent smoothing factor for _process chasing.
static func damp(rate: float, dt: float) -> float:
	return 1.0 - exp(-rate * dt)
