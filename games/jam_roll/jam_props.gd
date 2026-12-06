class_name JamProps
## Picnic things, assembled from primitive meshes and baked into one vertex-coloured
## surface each, so every prop is a single draw call with a single shared material.

## name, r = size class (ball must be bigger than r / GRIP to take it), h = half height
const KINDS: Array[Dictionary] = [
	{"name": "Crumb", "r": 0.09, "h": 0.07},
	{"name": "Sprinkle", "r": 0.11, "h": 0.05},
	{"name": "Sugar cube", "r": 0.15, "h": 0.12},
	{"name": "Blueberry", "r": 0.16, "h": 0.16},
	{"name": "Toffee", "r": 0.21, "h": 0.13},
	{"name": "Ladybird", "r": 0.2, "h": 0.12, "walks": true},
	{"name": "Strawberry", "r": 0.29, "h": 0.3},
	{"name": "Cookie", "r": 0.36, "h": 0.07},
	{"name": "Boiled egg", "r": 0.38, "h": 0.42},
	{"name": "Donut", "r": 0.46, "h": 0.17},
	{"name": "Cupcake", "r": 0.54, "h": 0.52},
	{"name": "Apple", "r": 0.6, "h": 0.55},
	{"name": "Tea cup", "r": 0.68, "h": 0.42},
	{"name": "Sandwich", "r": 0.82, "h": 0.34},
	{"name": "Honey jar", "r": 0.95, "h": 0.8},
	{"name": "Cake", "r": 1.3, "h": 0.7},
	{"name": "Melon", "r": 1.55, "h": 1.2},
	{"name": "Hamper", "r": 2.1, "h": 1.2},
]

static var _cache := {}
static var _mat: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.6
		_mat.metallic_specular = 0.35
	return _mat


static func mesh(kind: int) -> ArrayMesh:
	if not _cache.has(kind):
		_cache[kind] = _build(kind)
	return _cache[kind]


static func ball_mesh() -> ArrayMesh:
	if not _cache.has(-1):
		var b := Bake.new()
		b.add(_sphere(1.0, 1.0, 40), Color("b32a66"))
		var n := 46
		for i in n:
			var y := 1.0 - 2.0 * (i + 0.5) / n
			var a := i * 2.399963
			var d := Vector3(cos(a) * sqrt(1 - y * y), y, sin(a) * sqrt(1 - y * y))
			b.add(_sphere(0.055, 0.055, 8), Color("f7a9c8"), d * 0.975)
		_cache[-1] = b.done()
	return _cache[-1]


class Bake:
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()

	func add(m: PrimitiveMesh, color: Color, at := Vector3.ZERO, rot := Vector3.ZERO, sc := Vector3.ONE) -> void:
		var arr := m.get_mesh_arrays()
		var b := Basis.from_euler(rot) * Basis.from_scale(sc)
		var nb := b.inverse().transposed()
		var base := v.size()
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in verts.size():
			v.append(b * verts[i] + at)
			nrm.append((nb * norms[i]).normalized())
			col.append(color)
		var ids: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in ids:
			idx.append(base + i)

	func done() -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = nrm
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(0, JamProps.material())
		return m


static func _sphere(r: float, hh := -1.0, seg := 18) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = (r if hh < 0.0 else hh) * 2.0
	m.radial_segments = seg
	m.rings = maxi(4, floori(seg / 2.0))
	return m


static func _cyl(top: float, bottom: float, h: float, seg := 20) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	return m


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m


static func _torus(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 24
	m.ring_segments = 12
	return m


static func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 8
	m.rings = 3
	return m


static func _build(kind: int) -> ArrayMesh:
	var b := Bake.new()
	var leaf := Color("4fae5a")
	match KINDS[kind].name:
		"Crumb":
			b.add(_box(0.12, 0.1, 0.11), Color("d9a066"), Vector3.ZERO, Vector3(0.4, 0.3, 0.2))
			b.add(_box(0.08, 0.08, 0.08), Color("c78b4f"), Vector3(0.05, 0.0, 0.03), Vector3(0.9, 0.2, 0.6))
		"Sprinkle":
			b.add(_capsule(0.05, 0.22), Color("58b6ff"), Vector3.ZERO, Vector3(0, 0, PI * 0.5))
		"Sugar cube":
			b.add(_box(0.24, 0.24, 0.24), Color("ffffff"))
		"Blueberry":
			b.add(_sphere(0.16), Color("5468c9"))
			b.add(_cyl(0.06, 0.05, 0.04, 8), Color("3a489b"), Vector3(0, 0.15, 0))
		"Toffee":
			b.add(_capsule(0.12, 0.3), Color("ffb238"), Vector3.ZERO, Vector3(0, 0, PI * 0.5))
			b.add(_cyl(0.0, 0.1, 0.1, 8), Color("ffd98a"), Vector3(0.17, 0, 0), Vector3(0, 0, PI * 0.5))
			b.add(_cyl(0.1, 0.0, 0.1, 8), Color("ffd98a"), Vector3(-0.17, 0, 0), Vector3(0, 0, PI * 0.5))
		"Ladybird":
			b.add(_sphere(0.18, 0.13, 14), Color("e8483f"))
			b.add(_sphere(0.09, 0.08, 10), Color("2d2a4a"), Vector3(0, 0.0, -0.16))
			for p: Vector3 in [Vector3(0.08, 0.1, 0.02), Vector3(-0.08, 0.1, 0.02), Vector3(0.07, 0.09, -0.08), Vector3(-0.07, 0.09, -0.08), Vector3(0, 0.1, 0.1)]:
				b.add(_sphere(0.035, 0.03, 8), Color("2d2a4a"), p)
		"Strawberry":
			b.add(_cyl(0.24, 0.05, 0.42, 16), Color("f0465a"), Vector3(0, -0.05, 0))
			b.add(_sphere(0.24, 0.12, 16), Color("f0465a"), Vector3(0, 0.16, 0))
			for i in 6:
				var a := i * TAU / 6.0
				b.add(_sphere(0.1, 0.03, 8), leaf, Vector3(cos(a) * 0.12, 0.28, sin(a) * 0.12), Vector3(0, -a, 0), Vector3(1, 1, 0.6))
		"Cookie":
			b.add(_cyl(0.34, 0.36, 0.14, 24), Color("e0a962"))
			for i in 7:
				var a := i * 2.4
				b.add(_sphere(0.05, 0.04, 8), Color("6b4226"), Vector3(cos(a), 0, sin(a)) * (0.08 + i * 0.033) + Vector3(0, 0.07, 0))
		"Boiled egg":
			b.add(_sphere(0.32, 0.42, 20), Color("fff6e8"))
			b.add(_sphere(0.2, 0.06, 14), Color("ffc53d"), Vector3(0.2, 0.06, 0.2), Vector3(PI * 0.5, PI * 0.25, 0))
		"Donut":
			b.add(_torus(0.15, 0.46), Color("e3b071"))
			b.add(_torus(0.17, 0.44), Color("ff8fb8"), Vector3(0, 0.035, 0))
			for i in 12:
				var a := i * TAU / 12.0
				b.add(_capsule(0.018, 0.08), Pal.CANDY[i % 5], Vector3(cos(a) * 0.31, 0.175, sin(a) * 0.31), Vector3(PI * 0.5, i * 1.3, 0))
		"Cupcake":
			b.add(_cyl(0.46, 0.32, 0.5, 20), Color("7ac7e8"), Vector3(0, -0.27, 0))
			b.add(_sphere(0.52, 0.28, 20), Color("fff3f7"), Vector3(0, 0.04, 0))
			b.add(_sphere(0.36, 0.22, 18), Color("ffe1ec"), Vector3(0, 0.24, 0))
			b.add(_sphere(0.12, 0.12, 12), Color("e8384f"), Vector3(0, 0.46, 0))
		"Apple":
			b.add(_sphere(0.56, 0.5, 24), Color("e84a4a"))
			b.add(_cyl(0.03, 0.04, 0.24, 8), Color("6b4226"), Vector3(0, 0.55, 0), Vector3(0, 0, 0.2))
			b.add(_sphere(0.17, 0.04, 10), leaf, Vector3(0.18, 0.58, 0), Vector3(0, 0, 0.4), Vector3(1, 1, 0.6))
		"Tea cup":
			b.add(_cyl(0.62, 0.62, 0.06, 24), Color("ffffff"), Vector3(0, -0.39, 0))
			b.add(_cyl(0.46, 0.3, 0.62, 24), Color("6fb5f2"), Vector3(0, -0.05, 0))
			b.add(_cyl(0.41, 0.41, 0.02, 24), Color("a5673f"), Vector3(0, 0.265, 0))
			b.add(_torus(0.12, 0.2), Color("6fb5f2"), Vector3(0.48, 0.0, 0), Vector3(PI * 0.5, 0, 0))
		"Sandwich":
			for k in 5:
				var layer := [Color("f3d9a4"), Color("ff6b5e"), Color("ffd84d"), Color("6cc24a"), Color("f3d9a4")]
				var th := [0.16, 0.1, 0.08, 0.1, 0.16]
				var ys := [-0.26, -0.12, -0.02, 0.07, 0.2]
				var pm := PrismMesh.new()
				var grow := 1.0 if k in [0, 4] else 1.05
				pm.size = Vector3(1.5 * grow, 0.95 * grow, th[k])
				b.add(pm, layer[k], Vector3(0, ys[k], 0), Vector3(-PI * 0.5, 0, 0))
		"Honey jar":
			b.add(_cyl(0.72, 0.72, 1.1, 24), Color("ffb52e"), Vector3(0, -0.2, 0))
			b.add(_cyl(0.56, 0.72, 0.16, 24), Color("ffc85e"), Vector3(0, 0.43, 0))
			b.add(_cyl(0.64, 0.64, 0.24, 24), Color("5b54d6"), Vector3(0, 0.62, 0))
			b.add(_cyl(0.735, 0.735, 0.5, 24), Color("fff4dc"), Vector3(0, -0.22, 0))
		"Cake":
			b.add(_cyl(1.22, 1.22, 0.9, 32), Color("f7d9b0"), Vector3(0, -0.22, 0))
			b.add(_cyl(1.25, 1.25, 0.16, 32), Color("ff9dbd"), Vector3(0, -0.2, 0))
			b.add(_cyl(1.27, 1.27, 0.24, 32), Color("fff8fb"), Vector3(0, 0.32, 0))
			for i in 8:
				var a := i * TAU / 8.0
				b.add(_sphere(0.16, 0.16, 12), Color("e8384f"), Vector3(cos(a) * 0.92, 0.5, sin(a) * 0.92))
		"Melon":
			b.add(_sphere(1.2, 1.2, 28), Color("3f9c54"), Vector3.ZERO, Vector3.ZERO, Vector3(1.2, 1, 1))
			for i in 5:
				b.add(_torus(1.16, 1.215), Color("2d7440"), Vector3.ZERO, Vector3(i * PI / 5.0, 0, PI * 0.5), Vector3(1, 1, 1))
		"Hamper":
			b.add(_box(3.0, 1.6, 2.1), Color("c98f4e"), Vector3(0, -0.4, 0))
			b.add(_box(3.1, 0.16, 2.2), Color("a8733a"), Vector3(0, 0.36, 0))
			b.add(_box(3.06, 0.14, 2.16), Color("a8733a"), Vector3(0, -0.5, 0))
			b.add(_box(1.4, 0.2, 2.0), Color("e5546c"), Vector3(0.7, 0.5, 0), Vector3(0, 0, 0.12))
			b.add(_torus(1.0, 1.16), Color("a8733a"), Vector3(0, 0.36, 0), Vector3(PI * 0.5, 0, 0))
	return b.done()
