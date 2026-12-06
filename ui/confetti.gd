class_name Confetti
extends Control

const LIFE := 2.6

var _p: Array[Dictionary] = []
var _t := 0.0


static func burst(parent: Control, at: Vector2, colors: Array, count := 60, power := 900.0) -> void:
	if Save.calm:
		count = int(count * 0.25)
	var c := Confetti.new()
	c.set_anchors_preset(PRESET_FULL_RECT)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(c)
	for i in count:
		var a := -PI * 0.5 + randf_range(-1.1, 1.1)
		c._p.append({"p": at, "v": Vector2.from_angle(a) * power * randf_range(0.35, 1.0), "c": colors.pick_random(),
			"r": randf() * TAU, "w": randf_range(-9, 9), "s": randf_range(8, 15), "f": randf() * TAU})


func _process(dt: float) -> void:
	_t += dt
	if _t > LIFE:
		queue_free()
		return
	for q in _p:
		q.v = q.v * (1.0 - 1.6 * dt) + Vector2(0, 1300) * dt
		q.p += q.v * dt
		q.r += q.w * dt
	queue_redraw()


func _draw() -> void:
	var a := clampf((LIFE - _t) / 0.6, 0.0, 1.0)
	for q in _p:
		draw_set_transform(q.p, q.r, Vector2(1.0, cos(_t * 9.0 + q.f)))
		var s: float = q.s
		draw_rect(Rect2(-s * 0.5, -s * 0.3, s, s * 0.6), Color(q.c, a))
