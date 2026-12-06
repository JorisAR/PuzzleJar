class_name CrumbleField
extends RefCounted
## Destructible terrain as a signed-distance-ish bitmap.
##
## px holds RGBA per 4px cell:  R = 128 + depth * K (>=128 is solid),  G = material,
## B = scorch,  A = 255. The shader turns the smooth R channel into crisp edges at any
## resolution; physics reads the same bytes, so what you see is what you hit.
##
## Coarse 4x4-cell blocks keep a solid count and neighbour links, so "has this bit come
## loose?" is a flood fill over a few thousand blocks instead of a hundred thousand cells.

const CELL := 4.0
const K := 4.5
const BLOCK := 4

enum Mat { DIRT, WOOD, STONE, ICE, GUM, METAL }

## How far a blast of radius 1 reaches into each material. Metal never breaks.
const SOFT: Array[float] = [1.0, 0.88, 0.62, 1.15, 0.8, 0.0]
const CHIP: Array[Color] = [Color("b5835a"), Color("d9a566"), Color("9a94b8"), Color("bfe9ff"), Color("ff9ccb"), Color("5d5a78")]

static var _ring: PackedVector2Array

var w := 0
var h := 0
var px := PackedByteArray()
var bw := 0
var bh := 0
var count := PackedByteArray()
var link_r := PackedByteArray()
var link_d := PackedByteArray()
var anchor := PackedByteArray()
var tex: ImageTexture
var dirty := true          # pixels changed, texture needs an upload
var loose := false         # something was removed, islands may exist


func _init(world: Vector2) -> void:
	w = int(world.x / CELL)
	h = int(world.y / CELL)
	px.resize(w * h * 4)
	px.fill(0)
	for i in w * h:
		px[i * 4 + 3] = 255
	bw = ceili(float(w) / BLOCK)
	bh = ceili(float(h) / BLOCK)
	count.resize(bw * bh)
	link_r.resize(bw * bh)
	link_d.resize(bw * bh)
	anchor.resize(bw * bh)
	if _ring.is_empty():
		for i in 14:
			_ring.append(Vector2.from_angle(i * TAU / 14.0))


func upload() -> void:
	if not dirty:
		return
	dirty = false
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, px)
	if tex == null:
		tex = ImageTexture.create_from_image(img)
	else:
		tex.update(img)


# --- queries -----------------------------------------------------------------

## Signed depth in px at a world point (positive = inside). Shared with pieces.
static func raw(p: PackedByteArray, pw: int, ph: int, x: float, y: float) -> float:
	var gx := x * 0.25 - 0.5
	var gy := y * 0.25 - 0.5
	if gx < 0.0 or gy < 0.0:
		return -28.0
	var ix := int(gx)
	var iy := int(gy)
	if ix >= pw - 1 or iy >= ph - 1:
		return -28.0
	var fx := gx - ix
	var fy := gy - iy
	var o := (iy * pw + ix) * 4
	var o2 := o + pw * 4
	var top := p[o] * (1.0 - fx) + p[o + 4] * fx
	var bot := p[o2] * (1.0 - fx) + p[o2 + 4] * fx
	return (top * (1.0 - fy) + bot * fy - 128.0) / K


func depth(q: Vector2) -> float:
	return raw(px, w, h, q.x, q.y)


func solid(q: Vector2) -> bool:
	return raw(px, w, h, q.x, q.y) > 0.0


func mat_at(q: Vector2) -> int:
	var x := clampi(int(q.x / CELL), 0, w - 1)
	var y := clampi(int(q.y / CELL), 0, h - 1)
	return px[(y * w + x) * 4 + 1]


func normal(q: Vector2) -> Vector2:
	const E := 5.0
	var g := Vector2(raw(px, w, h, q.x - E, q.y) - raw(px, w, h, q.x + E, q.y),
		raw(px, w, h, q.x, q.y - E) - raw(px, w, h, q.x, q.y + E))
	return g.normalized() if g.length_squared() > 0.01 else Vector2.UP


## Circle against a bitmap. Returns (normal.x, normal.y, penetration); z = 0 means clear.
static func circle(p: PackedByteArray, pw: int, ph: int, c: Vector2, r: float) -> Vector3:
	var acc := Vector2.ZERO
	var deep := 0.0
	for d in _ring:
		var v := raw(p, pw, ph, c.x + d.x * r, c.y + d.y * r)
		if v > 0.0:
			acc -= d * v
			if v > deep:
				deep = v
	if deep <= 0.0:
		return Vector3.ZERO
	var n := acc.normalized() if acc.length_squared() > 0.04 else Vector2.UP
	return Vector3(n.x, n.y, deep)


func hit_circle(c: Vector2, r: float) -> Vector3:
	return circle(px, w, h, c, r)


## First solid point straight down from q, or INF.
func surface_below(q: Vector2, step := 8.0) -> float:
	var y := maxf(q.y, 0.0)
	while y < h * CELL:
		if raw(px, w, h, q.x, y) > 0.0:
			return y
		y += step
	return INF


## Is there at least `thick` px of terrain between two points?
func blocked(a: Vector2, b: Vector2, thick := 18.0) -> bool:
	var d := b - a
	var n := maxi(1, int(d.length() / 6.0))
	var wall := 0.0
	for i in range(1, n):
		if depth(a + d * (float(i) / n)) > 0.0:
			wall += 6.0
			if wall >= thick:
				return true
	return false


# --- edits -------------------------------------------------------------------

func _cells(x0: float, y0: float, x1: float, y1: float) -> Rect2i:
	var a := Vector2i(clampi(floori(x0 / CELL), 0, w), clampi(floori(y0 / CELL), 0, h))
	var b := Vector2i(clampi(ceili(x1 / CELL), 0, w), clampi(ceili(y1 / CELL), 0, h))
	return Rect2i(a, b - a)


## Blast a crater. Returns how many cells of each material were blown out.
func carve(c: Vector2, radius: float, seed_ph := 0.0) -> PackedInt32Array:
	var gone := PackedInt32Array([0, 0, 0, 0, 0, 0])
	var reach := radius * 1.15 + 34.0
	var area := _cells(c.x - reach, c.y - reach, c.x + reach, c.y + reach)
	for iy in range(area.position.y, area.end.y):
		var dy := (iy + 0.5) * CELL - c.y
		var o := (iy * w + area.position.x) * 4
		for ix in range(area.position.x, area.end.x):
			var old := px[o]
			if old > 20:
				var m := px[o + 1]
				var soft := SOFT[m]
				if soft > 0.0:
					var dx := (ix + 0.5) * CELL - c.x
					var dist := sqrt(dx * dx + dy * dy)
					var r := radius * soft + sin(dx * 0.13 + seed_ph) * sin(dy * 0.11 - seed_ph) * radius * 0.11
					var v := 128.0 + (dist - r) * K
					if v < old:
						if old >= 128 and v < 128.0:
							gone[m] += 1
						px[o] = maxi(0, int(v))
					if dist < r + 30.0:
						px[o + 2] = maxi(px[o + 2], int(clampf(1.0 - (dist - r) / 30.0, 0.0, 1.0) * 210.0))
			o += 4
	_touch(area)
	loose = true
	return gone


func add(c: Vector2, radius: float, m: int) -> void:
	var area := _cells(c.x - radius - 28, c.y - radius - 28, c.x + radius + 28, c.y + radius + 28)
	for iy in range(area.position.y, area.end.y):
		for ix in range(area.position.x, area.end.x):
			var o := (iy * w + ix) * 4
			var v := 128.0 + (radius - Vector2((ix + 0.5) * CELL, (iy + 0.5) * CELL).distance_to(c)) * K
			if v > px[o]:
				if v >= 128.0 and px[o] < 128:
					px[o + 1] = m
					px[o + 2] = 0
				px[o] = mini(255, int(v))
	_touch(area)


## Rounded box used by the world builders. cut = true removes instead.
func box(r: Rect2, m: int, round_r := 10.0, cut := false) -> void:
	var c := r.get_center()
	var hx := maxf(1.0, r.size.x * 0.5 - round_r)
	var hy := maxf(1.0, r.size.y * 0.5 - round_r)
	var area := _cells(r.position.x - 28, r.position.y - 28, r.end.x + 28, r.end.y + 28)
	for iy in range(area.position.y, area.end.y):
		var qy := absf((iy + 0.5) * CELL - c.y) - hy
		for ix in range(area.position.x, area.end.x):
			var qx := absf((ix + 0.5) * CELL - c.x) - hx
			var ox := maxf(qx, 0.0)
			var oy := maxf(qy, 0.0)
			var s := round_r - (sqrt(ox * ox + oy * oy) + minf(maxf(qx, qy), 0.0))
			var o := (iy * w + ix) * 4
			if cut:
				var v := 128.0 - s * K
				if v < px[o] and px[o + 1] != Mat.METAL:
					px[o] = maxi(0, int(v))
			else:
				var v2 := 128.0 + s * K
				if v2 >= 128.0:
					px[o + 1] = m
				if v2 > px[o]:
					px[o] = mini(255, int(v2))


func disc(c: Vector2, radius: float, m: int, cut := false) -> void:
	box(Rect2(c - Vector2(radius, radius), Vector2(radius, radius) * 2.0), m, radius - 1.0, cut)


## Recount everything; call once after the world is built.
func seal() -> void:
	_touch(Rect2i(0, 0, w, h))
	loose = true


func _touch(area: Rect2i) -> void:
	dirty = true
	var x0 := maxi(0, floori(area.position.x / float(BLOCK)) - 1)
	var y0 := maxi(0, floori(area.position.y / float(BLOCK)) - 1)
	var x1 := mini(bw, ceili(area.end.x / float(BLOCK)) + 1)
	var y1 := mini(bh, ceili(area.end.y / float(BLOCK)) + 1)
	for by in range(y0, y1):
		for bx in range(x0, x1):
			var n := 0
			var metal := 0
			for iy in range(by * BLOCK, mini(h, by * BLOCK + BLOCK)):
				var o := (iy * w + bx * BLOCK) * 4
				for k in mini(BLOCK, w - bx * BLOCK):
					if px[o] >= 128:
						n += 1
						if px[o + 1] == Mat.METAL:
							metal = 1
					o += 4
			var b := by * bw + bx
			count[b] = n
			anchor[b] = metal
			var lr := 0
			if bx < bw - 1:
				var cx := bx * BLOCK + BLOCK - 1
				for iy in range(by * BLOCK, mini(h, by * BLOCK + BLOCK)):
					var o := (iy * w + cx) * 4
					if px[o] >= 128 and px[o + 4] >= 128:
						lr = 1
						break
			link_r[b] = lr
			var ld := 0
			var cy := by * BLOCK + BLOCK - 1
			if cy < h - 1:
				var o := (cy * w + bx * BLOCK) * 4
				for k in mini(BLOCK, w - bx * BLOCK):
					if px[o] >= 128 and px[o + w * 4] >= 128:
						ld = 1
						break
					o += 4
			link_d[b] = ld


# --- islands -----------------------------------------------------------------

## Groups of blocks no longer connected to anything metal.
func find_loose() -> Array[PackedInt32Array]:
	loose = false
	var total := bw * bh
	var seen := PackedByteArray()
	seen.resize(total)
	var stack := PackedInt32Array()
	for b in total:
		if anchor[b] == 1:
			seen[b] = 1
			stack.append(b)
	_flood(stack, seen)
	var out: Array[PackedInt32Array] = []
	for b in total:
		if count[b] > 0 and seen[b] == 0:
			seen[b] = 1
			out.append(_flood(PackedInt32Array([b]), seen))
	return out


func _flood(stack: PackedInt32Array, seen: PackedByteArray) -> PackedInt32Array:
	var got := PackedInt32Array()
	var top := stack.size()
	while top > 0:
		top -= 1
		var b := stack[top]
		stack.resize(top)
		got.append(b)
		if link_r[b] == 1 and seen[b + 1] == 0:
			seen[b + 1] = 1
			stack.append(b + 1)
			top += 1
		if link_d[b] == 1 and seen[b + bw] == 0:
			seen[b + bw] = 1
			stack.append(b + bw)
			top += 1
		if b % bw > 0 and link_r[b - 1] == 1 and seen[b - 1] == 0:
			seen[b - 1] = 1
			stack.append(b - 1)
			top += 1
		if b >= bw and link_d[b - bw] == 1 and seen[b - bw] == 0:
			seen[b - bw] = 1
			stack.append(b - bw)
			top += 1
	return got


## Lift a group of blocks out of the terrain as a free-falling piece.
## Returns null (and just deletes it) when it's only crumbs.
func extract(group: PackedInt32Array) -> CrumblePiece:
	var lo := Vector2i(9999, 9999)
	var hi := Vector2i(-1, -1)
	var cells := 0
	for b in group:
		var bx := b % bw
		@warning_ignore("integer_division")
		var by := b / bw
		lo = Vector2i(mini(lo.x, bx), mini(lo.y, by))
		hi = Vector2i(maxi(hi.x, bx), maxi(hi.y, by))
		cells += count[b]
	var pc: CrumblePiece = null
	if cells >= 26:
		pc = CrumblePiece.new()
		pc.w = (hi.x - lo.x + 1) * BLOCK + 2
		pc.h = (hi.y - lo.y + 1) * BLOCK + 2
		pc.px.resize(pc.w * pc.h * 4)
	for b in group:
		var bx := b % bw
		@warning_ignore("integer_division")
		var by := b / bw
		for iy in range(by * BLOCK, mini(h, by * BLOCK + BLOCK)):
			for ix in range(bx * BLOCK, mini(w, bx * BLOCK + BLOCK)):
				var o := (iy * w + ix) * 4
				if pc:
					var q := ((iy - lo.y * BLOCK + 1) * pc.w + ix - lo.x * BLOCK + 1) * 4
					pc.px[q] = px[o]
					pc.px[q + 1] = px[o + 1]
					pc.px[q + 2] = px[o + 2]
					pc.px[q + 3] = 255
				px[o] = 0
		count[b] = 0
	dirty = true
	_touch(Rect2i(lo.x * BLOCK, lo.y * BLOCK, (hi.x - lo.x + 1) * BLOCK, (hi.y - lo.y + 1) * BLOCK))
	if pc:
		pc.settle_shape(Vector2(lo.x * BLOCK - 1, lo.y * BLOCK - 1) * CELL)
	return pc


## Weld a piece that has come to rest back into the terrain, slightly fattened so it
## really joins what it landed on.
func weld(pc: CrumblePiece) -> void:
	var r := pc.reach + 8.0
	var area := _cells(pc.pos.x - r, pc.pos.y - r, pc.pos.x + r, pc.pos.y + r)
	var cs := cos(-pc.ang)
	var sn := sin(-pc.ang)
	for iy in range(area.position.y, area.end.y):
		var dy := (iy + 0.5) * CELL - pc.pos.y
		for ix in range(area.position.x, area.end.x):
			var dx := (ix + 0.5) * CELL - pc.pos.x
			var lx := dx * cs - dy * sn + pc.com.x
			var ly := dx * sn + dy * cs + pc.com.y
			var s := raw(pc.px, pc.w, pc.h, lx, ly)
			if s > -8.0:
				var o := (iy * w + ix) * 4
				var v := 128.0 + (s + 5.0) * K
				if v > px[o]:
					if v >= 128.0 and px[o] < 128:
						var q := (clampi(int(ly / CELL), 0, pc.h - 1) * pc.w + clampi(int(lx / CELL), 0, pc.w - 1)) * 4
						px[o + 1] = pc.px[q + 1]
						px[o + 2] = pc.px[q + 2]
					px[o] = mini(255, int(v))
	_touch(area)
	loose = true


func top_at(x: float) -> float:
	return surface_below(Vector2(x, 0.0), 4.0)
