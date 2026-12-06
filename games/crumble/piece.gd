class_name CrumblePiece
extends RefCounted
## A chunk that broke loose: a rigid body with its own bitmap. Touches terrain through
## sample points on its outline. Welds back into the terrain once it rests.

var w := 0
var h := 0
var px := PackedByteArray()
var pos := Vector2.ZERO      # centre of mass in the world
var com := Vector2.ZERO      # centre of mass in bitmap space (px)
var ang := 0.0
var vel := Vector2.ZERO
var spin := 0.0
var mass := 1.0
var inertia := 1.0
var reach := 10.0            # bounding radius
var rest := 0.0
var age := 0.0
var pts := PackedVector2Array()
var cells := 0
var sprite: Sprite2D
var knocked := false         # true on the step of a hard landing


## Work out mass, centre and outline from the bitmap.
func settle_shape(origin: Vector2) -> void:
	var sum := Vector2.ZERO
	cells = 0
	var edge := PackedVector2Array()
	for iy in h:
		for ix in w:
			var o := (iy * w + ix) * 4
			if px[o] < 128:
				continue
			var c := Vector2(ix + 0.5, iy + 0.5) * CrumbleField.CELL
			sum += c
			cells += 1
			if ix == 0 or iy == 0 or ix == w - 1 or iy == h - 1 or px[o - 4] < 128 or px[o + 4] < 128 or px[o - w * 4] < 128 or px[o + w * 4] < 128:
				edge.append(c)
	if cells == 0:
		return
	var old := com
	com = sum / cells
	if origin != Vector2.INF:
		pos = origin + com
	else:
		pos += (com - old).rotated(ang)
	mass = cells
	reach = 0.0
	var ii := 0.0
	var stride := maxi(1, floori(edge.size() / 26.0))
	pts.clear()
	for i in edge.size():
		var d := edge[i] - com
		reach = maxf(reach, d.length())
		ii += d.length_squared()
		if i % stride == 0:
			pts.append(d)
	# the far corners matter most for resting contact
	for dir: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var best := -INF
		var at := Vector2.ZERO
		for e in edge:
			var v := (e - com).dot(dir)
			if v > best:
				best = v
				at = e - com
		pts.append(at)
	inertia = maxf(mass * 60.0, mass * ii / maxf(1.0, edge.size()) * 0.6)


func make_sprite(parent: Node, mat: Material) -> void:
	sprite = Sprite2D.new()
	sprite.centered = false
	sprite.scale = Vector2.ONE * CrumbleField.CELL
	sprite.material = mat
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	parent.add_child(sprite)
	retexture()


func retexture() -> void:
	sprite.texture = ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, px))


func sync() -> void:
	sprite.rotation = ang
	sprite.position = pos - com.rotated(ang)


func local(p: Vector2) -> Vector2:
	return (p - pos).rotated(-ang) + com


func depth(p: Vector2) -> float:
	var q := local(p)
	return CrumbleField.raw(px, w, h, q.x, q.y)


## Circle contact in world space; z = 0 means clear.
func hit_circle(c: Vector2, r: float) -> Vector3:
	if c.distance_squared_to(pos) > (reach + r) * (reach + r):
		return Vector3.ZERO
	var v := CrumbleField.circle(px, w, h, local(c), r)
	if v.z <= 0.0:
		return v
	var n := Vector2(v.x, v.y).rotated(ang)
	return Vector3(n.x, n.y, v.z)


func point_vel(p: Vector2) -> Vector2:
	var r := p - pos
	return vel + Vector2(-r.y, r.x) * spin


func push(p: Vector2, imp: Vector2) -> void:
	vel += imp / mass
	var r := p - pos
	spin += (r.x * imp.y - r.y * imp.x) / inertia


func step(dt: float, f: CrumbleField, gravity: float) -> void:
	knocked = false
	age += dt
	vel.y += gravity * dt
	vel = vel.limit_length(1100.0)
	spin = clampf(spin, -5.0, 5.0)
	pos += vel * dt
	ang += spin * dt
	var fix := Vector2.ZERO
	var deep := 0.0
	var touched := 0
	for p in pts:
		var q := pos + p.rotated(ang)
		var d := f.depth(q)
		if d <= 0.0:
			continue
		touched += 1
		var n := f.normal(q)
		if d > deep:
			deep = d
			fix = n * d
		var v := point_vel(q)
		var vn := v.dot(n)
		if vn < 0.0:
			if vn < -240.0:
				knocked = true
			var r := q - pos
			var rn := r.x * n.y - r.y * n.x
			var k := 1.0 / mass + rn * rn / inertia
			var j := -vn * 1.12 / k * 0.6
			push(q, n * j)
			var tg := Vector2(-n.y, n.x)
			var vt := point_vel(q).dot(tg)
			var rt := r.x * tg.y - r.y * tg.x
			var kt := 1.0 / mass + rt * rt / inertia
			push(q, tg * clampf(-vt / kt, -j * 0.7, j * 0.7))
	if touched > 0:
		pos += fix * 0.5
		spin *= 1.0 - 2.5 * dt
		vel *= 1.0 - 1.5 * dt
	var slow := vel.length() < 34.0 and absf(spin) < 0.4
	rest = rest + dt if touched > 0 and slow else 0.0


## Take a bite out of the piece. Returns cells removed.
func carve(c: Vector2, radius: float) -> int:
	if c.distance_to(pos) > reach + radius:
		return 0
	var lc := local(c)
	var gone := 0
	for iy in h:
		for ix in w:
			var o := (iy * w + ix) * 4
			if px[o] <= 20:
				continue
			var dist := (Vector2(ix + 0.5, iy + 0.5) * CrumbleField.CELL).distance_to(lc)
			var r := radius * CrumbleField.SOFT[px[o + 1]]
			var v := 128.0 + (dist - r) * CrumbleField.K
			if v < px[o]:
				if px[o] >= 128 and v < 128.0:
					gone += 1
				px[o] = maxi(0, int(v))
			if dist < r + 30.0:
				px[o + 2] = maxi(px[o + 2], int(clampf(1.0 - (dist - r) / 30.0, 0.0, 1.0) * 210.0))
	if gone > 0:
		settle_shape(Vector2.INF)
		retexture()
	return gone
