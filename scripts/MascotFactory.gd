class_name MascotFactory
## Merakit maskot dari primitif menjadi 6-7 mesh gabungan (satu draw call per sendi).
## Tinggi rakitan = 1 unit, wajah menghadap -Z. Skala akhir memakai data.ukuran.

const DARK := Color(0.09, 0.09, 0.1)
const STEEL := Color(0.42, 0.42, 0.44)
const TEETH := Color(0.88, 0.84, 0.7)
const MOUTH := Color(0.1, 0.02, 0.02)
const CREAM := Color(0.8, 0.73, 0.57)

static var _prims := {}
static var _shader: Shader = preload("res://shaders/grime.gdshader")
static var _noise: Texture2D = preload("res://assets/textures/grime_noise.png")


class Bin:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()
	var base := Transform3D.IDENTITY

	func add(kind: String, pos: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO, glow := false) -> void:
		var a: Array = MascotFactory.prim(kind)
		var xf := base * Transform3D(Basis.from_euler(rot) * Basis.from_scale(size), pos)
		var o := v.size()
		v.append_array(xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		n.append_array(Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		var cc := PackedColorArray()
		cc.resize(v.size() - o)
		cc.fill(Color(col.r, col.g, col.b, 0.0 if glow else 1.0))
		c.append_array(cc)
		for k in (a[Mesh.ARRAY_INDEX] as PackedInt32Array):
			i.append(k + o)

	func bar(p: Vector3, q: Vector3, w: float, col: Color, kind := "cyl") -> void:
		var d := q - p
		var y := d.normalized()
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var keep := base
		base = base * Transform3D(Basis(x, y, x.cross(y)), (p + q) * 0.5)
		add(kind, Vector3.ZERO, Vector3(w, d.length(), w), col)
		base = keep

	func node(mat: Material, name_: String) -> MeshInstance3D:
		var m := MeshInstance3D.new()
		m.name = name_
		if v.is_empty():
			return m
		for k in n.size():
			n[k] = n[k].normalized()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = i
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.mesh = am
		m.material_override = mat
		return m


static func prim(kind: String) -> Array:
	if not _prims.has(kind):
		var m: PrimitiveMesh
		match kind:
			"sph":
				m = SphereMesh.new()
				m.radial_segments = 16
				m.rings = 8
			"box":
				m = BoxMesh.new()
				m.size = Vector3.ONE
			"tor":
				m = TorusMesh.new()
				m.outer_radius = 0.5
				m.inner_radius = 0.34
				m.rings = 14
				m.ring_segments = 6
			_:
				m = CylinderMesh.new()
				m.top_radius = 0.0 if kind == "cone" else 0.5
				m.bottom_radius = 0.5
				m.height = 1.0
				m.radial_segments = 12
				m.rings = 0
		_prims[kind] = m.get_mesh_arrays()
	return _prims[kind]


static func build(d: Dictionary) -> Dictionary:
	var c1 := Color(d.warna[0])
	var c2 := Color(d.warna[1])
	var eye := Color(d.mata)
	var id := int(d.id)
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("noise_tex", _noise)
	mat.set_shader_parameter("rust", d.karat)
	mat.set_shader_parameter("crack", d.retak)
	mat.set_shader_parameter("offset", Vector2(fmod(id * 0.377, 1.0), fmod(id * 0.619, 1.0)))
	var root := Node3D.new()
	root.name = "Rakitan"
	var body := Bin.new()
	var hw := _body(body, d.body, c1, c2)
	var head := Bin.new()
	var jaw := Bin.new()
	head.base = Transform3D(Basis.from_scale(Vector3.ONE * 0.165), Vector3(0, 0.15, 0))
	jaw.base = head.base
	_head(head, jaw, d.head, c1, c2, eye, id)
	_accessory(d.accessory, body, head, c2, id)
	var parts := {"root": root, "mat": mat}
	var bn := body.node(mat, "Badan")
	bn.position.y = 0.3
	root.add_child(bn)
	var hn := head.node(mat, "Kepala")
	hn.position.y = 0.39
	bn.add_child(hn)
	var jn := jaw.node(mat, "Rahang")
	hn.add_child(jn)
	for s in [-1, 1]:
		var arm := Bin.new()
		_limb(arm, d.limbs, 0.36, c1, c2, s, true)
		var an := arm.node(mat, "Lengan%d" % s)
		an.position = Vector3(s * (hw + 0.035), 0.31, 0)
		bn.add_child(an)
		var leg := Bin.new()
		_limb(leg, d.limbs, 0.31, c1, c2, s, false)
		var ln := leg.node(mat, "Kaki%d" % s)
		ln.position = Vector3(s * hw * 0.55, 0.32, 0)
		root.add_child(ln)
		parts["arm%d" % s] = an
		parts["leg%d" % s] = ln
	parts.merge({"body": bn, "head": hn, "jaw": jn})
	return parts


static func _body(b: Bin, k: String, c1: Color, c2: Color) -> float:
	var hw := 0.14
	match k:
		"tong":
			b.add("cyl", Vector3(0, 0.18, 0), Vector3(0.3, 0.32, 0.28), c1)
			for y in [0.05, 0.18, 0.31]:
				b.add("tor", Vector3(0, y, 0), Vector3(0.34, 0.12, 0.32), DARK)
			hw = 0.155
		"pir":
			b.add("sph", Vector3(0, 0.11, 0), Vector3(0.34, 0.28, 0.3), c1)
			b.add("sph", Vector3(0, 0.24, 0), Vector3(0.25, 0.26, 0.22), c1)
			b.add("sph", Vector3(0, 0.12, -0.05), Vector3(0.25, 0.24, 0.24), c2)
		"kotak":
			b.add("box", Vector3(0, 0.18, 0), Vector3(0.29, 0.34, 0.2), c1)
			b.add("box", Vector3(0, 0.2, -0.1), Vector3(0.2, 0.16, 0.03), DARK)
			for i in 3:
				b.add("cyl", Vector3(-0.06 + i * 0.06, 0.23, -0.12), Vector3(0.03, 0.02, 0.03), c2, Vector3(PI / 2, 0, 0))
			for i in 4:
				b.add("box", Vector3(0, 0.14 + i * 0.018, -0.118), Vector3(0.15, 0.006, 0.01), STEEL)
			hw = 0.15
		"ramping":
			b.add("cyl", Vector3(0, 0.18, 0), Vector3(0.07, 0.36, 0.07), DARK)
			b.add("sph", Vector3(0, 0.28, 0), Vector3(0.22, 0.18, 0.15), c1)
			b.add("sph", Vector3(0, 0.04, 0), Vector3(0.18, 0.13, 0.14), c1)
			for y in [0.1, 0.14, 0.18]:
				b.add("tor", Vector3(0, y, 0), Vector3(0.14, 0.1, 0.12), STEEL)
			hw = 0.105
		"pegas":
			b.add("sph", Vector3(0, 0.31, 0), Vector3(0.28, 0.15, 0.22), c1)
			b.add("sph", Vector3(0, 0.03, 0), Vector3(0.25, 0.13, 0.21), c1)
			for i in 7:
				b.add("tor", Vector3(0, 0.07 + i * 0.03, 0), Vector3(0.2, 0.1, 0.2), STEEL, Vector3(0.16, 0, 0.1))
		"bola":
			b.add("sph", Vector3(0, 0.17, 0), Vector3(0.37, 0.37, 0.35), c1)
			b.add("tor", Vector3(0, 0.17, 0), Vector3(0.4, 0.18, 0.38), c2)
			for i in 3:
				b.add("sph", Vector3(0, 0.1 + i * 0.075, -0.17 + absf(i - 1) * 0.012), Vector3(0.04, 0.04, 0.03), DARK)
			hw = 0.175
		"kodok_monyet":  # kodok = baju monyet montir
			var jeans := Color(0.2, 0.29, 0.38)
			b.add("sph", Vector3(0, 0.22, 0), Vector3(0.29, 0.32, 0.24), c1)
			b.add("sph", Vector3(0, 0.23, -0.04), Vector3(0.21, 0.24, 0.18), c2)
			b.add("sph", Vector3(0, 0.08, 0), Vector3(0.32, 0.25, 0.27), jeans)
			b.add("box", Vector3(0.02, 0.18, -0.125), Vector3(0.16, 0.13, 0.02), jeans, Vector3(-0.1, 0, 0.12))
			b.add("tor", Vector3(0, 0.1, 0), Vector3(0.335, 0.1, 0.285), jeans.darkened(0.4))
			b.bar(Vector3(0.09, 0.22, -0.12), Vector3(0.085, 0.36, 0.0), 0.03, jeans, "box")
			b.add("cyl", Vector3(0.09, 0.235, -0.135), Vector3(0.03, 0.012, 0.03), STEEL, Vector3(PI / 2, 0, 0))
			hw = 0.15
		_:  # gaun
			b.add("sph", Vector3(0, 0.28, 0), Vector3(0.22, 0.2, 0.17), c1)
			b.add("cone", Vector3(0, 0.08, 0), Vector3(0.42, 0.5, 0.38), c1)
			for i in 9:
				var a := i * TAU / 9
				b.add("cone", Vector3(cos(a) * 0.17, -0.2, sin(a) * 0.15), Vector3(0.09, 0.12, 0.05), c1.darkened(0.25), Vector3(PI, 0, 0))
			hw = 0.115
	b.add("cyl", Vector3(0, 0.38, 0), Vector3(0.07, 0.08, 0.07), DARK)
	return hw


static func _limb(b: Bin, k: String, l: float, c1: Color, c2: Color, s: int, arm: bool) -> void:
	if k == "campur":
		k = ["pipa", "cakar", "pegas", "palu"][(0 if s < 0 else 1) + (0 if arm else 2)]
	b.add("sph", Vector3.ZERO, Vector3.ONE * 0.075, DARK)
	var end := -l
	var w := 0.075 if arm else 0.09
	match k:
		"pipa":
			b.bar(Vector3.ZERO, Vector3(0, end, 0), 0.045, STEEL)
			for f in [0.25, 0.75]:
				b.add("cyl", Vector3(0, end * f, 0), Vector3(w, l * 0.32, w), c1)
		"pegas":
			for i in 9:
				b.add("tor", Vector3(0, end * (i + 0.7) / 9.5, 0), Vector3(0.075, 0.09, 0.075), STEEL, Vector3(0.2, 0, 0.12))
			b.bar(Vector3.ZERO, Vector3(0, end, 0), 0.02, DARK)
		"ruas":
			b.bar(Vector3.ZERO, Vector3(0, end, 0), 0.035, DARK)
			b.add("sph", Vector3(0, end * 0.24, 0), Vector3(w * 1.3, l * 0.46, w * 1.3), c1)
			b.add("sph", Vector3(0, end * 0.7, 0), Vector3(w * 1.2, l * 0.46, w * 1.2), c1)
			b.add("cyl", Vector3(0, end * 0.47, 0), Vector3(w * 0.8, 0.03, w * 0.8), STEEL, Vector3(0, 0, PI / 2))
		"laba":
			var kn := Vector3(s * 0.13, 0.08 if arm else -0.05, 0)
			b.bar(Vector3.ZERO, kn, 0.03, c1)
			b.bar(kn, Vector3(s * 0.08, end, 0), 0.026, c1)
			b.add("sph", kn, Vector3.ONE * 0.05, STEEL)
			b.add("cone", Vector3(s * 0.075, end, 0), Vector3(0.03, 0.1, 0.03), DARK, Vector3(PI, 0, 0))
			if not arm:
				return
		"buntet":
			b.add("sph", Vector3(0, end * 0.45, 0), Vector3(w * 1.6, l * 0.95, w * 1.6), c1)
			b.add("tor", Vector3(0, end * 0.8, 0), Vector3(w * 1.5, 0.1, w * 1.5), c2)
		_:
			b.bar(Vector3.ZERO, Vector3(0, end * 0.5, 0), 0.055, c1)
			b.bar(Vector3(0, end * 0.5, 0), Vector3(0, end, 0), 0.045, c1)
			b.add("sph", Vector3(0, end * 0.5, 0), Vector3.ONE * 0.065, STEEL)
	if not arm:
		b.add("sph", Vector3(0, end + 0.02, -0.03), Vector3(0.11, 0.07, 0.17), c1)
		for i in 3:
			b.add("sph", Vector3((i - 1) * 0.034, end + 0.012, -0.108), Vector3(0.036, 0.04, 0.05), c2)
		return
	var x := s * 0.08 if k == "laba" else 0.0
	if k == "palu":
		b.add("cyl", Vector3(x, end, 0), Vector3(0.12, 0.17, 0.12), STEEL, Vector3(PI / 2, 0, 0))
		return
	b.add("sph", Vector3(x, end, 0), Vector3(0.075, 0.085, 0.06), c1)
	for i in 4:
		var q := Vector3(x + (i - 1.5) * 0.024, end - 0.035, -0.012)
		if k == "cakar" or k == "laba":
			b.add("cone", q + Vector3(0, -0.045, -0.01), Vector3(0.018, 0.12, 0.018), DARK, Vector3(PI + 0.25, 0, 0))
		else:
			b.add("sph", q, Vector3(0.024, 0.055, 0.026), c1)
			b.add("sph", q + Vector3(0, -0.035, -0.012), Vector3(0.021, 0.045, 0.023), c1, Vector3(0.4, 0, 0))
	b.add("sph", Vector3(x - s * 0.045, end - 0.01, -0.015), Vector3(0.026, 0.06, 0.026), c1, Vector3(0, 0, -s * 0.6))


static func _eyes(b: Bin, eye: Color, x: float, y: float, z: float, r: float, one := false) -> void:
	for s in [-1, 1]:
		b.add("sph", Vector3(s * x, y, z), Vector3(r * 2.4, r * 2.4, r * 1.2), DARK)
		if one and s < 0:  # satu mata rusak, tinggal kabel
			b.bar(Vector3(-x, y, z - r * 0.4), Vector3(-x, y - 0.55, z - r * 0.8), 0.05, STEEL)
			continue
		b.add("sph", Vector3(s * x, y, z - r * 0.35), Vector3(r * 1.6, r * 1.6, r), eye, Vector3.ZERO, true)
		b.add("sph", Vector3(s * x, y, z - r * 0.8), Vector3(r * 0.5, r * 0.5, r * 0.25), DARK)


static func _grin(b: Bin, j: Bin, w: float, y: float, z: float, lip: Color, fang := false) -> void:
	b.add("sph", Vector3(0, y, z + 0.12), Vector3(w * 1.9, 0.5, 0.35), MOUTH)
	j.add("sph", Vector3(0, y - 0.2, z + 0.08), Vector3(w * 2.1, 0.34, 0.55), lip)
	for i in 7:
		var t := (i - 3) / 3.0
		var p := Vector3(t * w * 0.78, y + 0.1 + t * t * 0.09, z - 0.08 + t * t * 0.17)
		if fang:
			b.add("cone", p, Vector3(w * 0.22, 0.24, 0.1), TEETH, Vector3(PI, 0, 0))
			j.add("cone", p + Vector3(0, -0.23, 0), Vector3(w * 0.2, 0.2, 0.1), TEETH)
		else:
			b.add("box", p, Vector3(w * 0.21, 0.15, 0.08), TEETH, Vector3(0, -t * 0.5, 0))
			j.add("box", p + Vector3(0, -0.2, 0), Vector3(w * 0.2, 0.13, 0.08), TEETH, Vector3(0, -t * 0.5, 0))


## Ruang kepala: radius ~1, pusat di nol, wajah ke -Z.
static func _head(b: Bin, j: Bin, k: String, c1: Color, c2: Color, eye: Color, id: int) -> void:
	var one := id % 7 == 0
	var fang := id % 3 == 0
	match k:
		"monyet":
			var fur := Color(0.27, 0.18, 0.11)
			b.add("sph", Vector3(0, 0.1, 0.12), Vector3(2.0, 2.05, 1.9), fur)
			for s in [-1, 1]:
				b.add("sph", Vector3(s * 1.12, 0.1, 0.1), Vector3(0.62, 0.72, 0.25), c1)
				b.add("sph", Vector3(s * 1.12, 0.1, 0.02), Vector3(0.4, 0.48, 0.2), c2.darkened(0.35))
				b.add("sph", Vector3(s * 0.36, 0.3, -0.5), Vector3(0.95, 1.05, 0.8), CREAM)
				b.add("box", Vector3(s * 0.38, 0.78, -0.82), Vector3(0.42, 0.09, 0.1), fur, Vector3(0, 0, s * -0.2))
				b.add("sph", Vector3(s * 0.12, 0.0, -1.2), Vector3(0.1, 0.08, 0.08), DARK)
			b.add("sph", Vector3(0, -0.22, -0.6), Vector3(1.5, 0.85, 1.15), CREAM)
			for i in 6:
				b.add("cone", Vector3((i - 2.5) * 0.12, 1.12 - absf(i - 2.5) * 0.05, 0), Vector3(0.18, 0.5, 0.18), fur, Vector3(0.2, 0, (2.5 - i) * 0.25))
			_eyes(b, eye, 0.36, 0.38, -0.86, 0.2, one)
			_grin(b, j, 0.62, -0.42, -1.05, CREAM)
		"kunti":
			var hair := Color(0.05, 0.05, 0.06)
			b.add("sph", Vector3.ZERO, Vector3(1.5, 1.95, 1.5), Color(0.78, 0.78, 0.72))
			b.add("sph", Vector3(0, 0.3, 0.2), Vector3(1.8, 1.75, 1.65), hair)
			for i in 15:
				var a := lerpf(-0.35, PI + 0.35, i / 14.0)
				var top := Vector3(cos(a) * 0.78, 0.45, sin(a) * 0.72)
				b.bar(top, top * Vector3(1.15, 0, 1.2) + Vector3(0, -2.1 - (i * 7 % 5) * 0.16, 0), 0.22, hair)
			_eyes(b, eye, 0.3, 0.1, -0.68, 0.17, one)
			_grin(b, j, 0.42, -0.5, -0.68, Color(0.7, 0.68, 0.62), fang)
		"tv":
			b.add("box", Vector3.ZERO, Vector3(2.2, 1.75, 1.4), c1)
			b.add("box", Vector3(-0.2, 0, -0.7), Vector3(1.6, 1.45, 0.1), DARK)
			b.add("box", Vector3(-0.2, 0, -0.75), Vector3(1.4, 1.25, 0.06), Color(0.05, 0.11, 0.1))
			for i in 2:
				b.add("cyl", Vector3(0.85, 0.45 - i * 0.4, -0.75), Vector3(0.25, 0.14, 0.25), STEEL, Vector3(PI / 2, 0, 0))
			for s in [-1, 1]:
				b.bar(Vector3(0, 0.85, 0), Vector3(s * 0.8, 1.8, 0.1), 0.05, STEEL)
				b.add("sph", Vector3(s * 0.8, 1.8, 0.1), Vector3.ONE * 0.16, c2)
				b.add("sph", Vector3(-0.2 + s * 0.34, 0.22, -0.79), Vector3(0.36, 0.42 if s > 0 or not one else 0.08, 0.05), eye, Vector3.ZERO, true)
			for i in 7:  # senyum piksel
				var t := (i - 3) / 3.0
				b.add("box", Vector3(-0.2 + t * 0.5, -0.42 + t * t * 0.2, -0.79), Vector3(0.13, 0.13, 0.04), eye, Vector3.ZERO, true)
		"beruang", "kelinci", "kucing":
			b.add("sph", Vector3.ZERO, Vector3(2, 1.85, 1.8), c1)
			b.add("sph", Vector3(0, -0.28, -0.72), Vector3(1.0, 0.7, 0.8), c2)
			b.add("sph", Vector3(0, -0.08, -1.1), Vector3(0.32, 0.22, 0.2), DARK)
			for s in [-1, 1]:
				if k == "beruang":
					b.add("sph", Vector3(s * 0.75, 0.8, 0), Vector3(0.65, 0.65, 0.35), c1)
					b.add("sph", Vector3(s * 0.75, 0.8, -0.1), Vector3(0.4, 0.4, 0.25), c2)
				elif k == "kelinci":
					var tilt: float = -s * 0.15 if s > 0 or id % 2 == 0 else 1.0
					b.add("sph", Vector3(s * 0.5 - sin(tilt) * 0.7, 0.7 + cos(tilt) * 0.75, 0), Vector3(0.42, 1.9, 0.28), c1, Vector3(0, 0, tilt))
					b.add("sph", Vector3(s * 0.5 - sin(tilt) * 0.7, 0.7 + cos(tilt) * 0.75, -0.08), Vector3(0.24, 1.5, 0.22), c2, Vector3(0, 0, tilt))
				else:
					b.add("cone", Vector3(s * 0.65, 0.95, 0), Vector3(0.65, 0.8, 0.35), c1, Vector3(0, 0, -s * 0.3))
					for y in 3:
						b.bar(Vector3(s * 0.35, -0.2 - y * 0.1, -0.95), Vector3(s * 1.25, -0.05 - y * 0.2, -0.8), 0.03, STEEL)
			_eyes(b, eye, 0.42, 0.25, -0.78, 0.2, one)
			_grin(b, j, 0.5, -0.55, -0.92, c2, fang or k == "kucing")
		"badut":
			b.add("sph", Vector3.ZERO, Vector3(1.8, 2.0, 1.75), Color(0.85, 0.83, 0.78))
			for s in [-1, 1]:
				for i in 4:
					b.add("sph", Vector3(s * (0.95 + (i % 2) * 0.2), 0.65 - i * 0.28, 0.15), Vector3.ONE * 0.62, c1)
				b.add("cone", Vector3(s * 0.38, 0.68, -0.72), Vector3(0.22, 0.45, 0.1), c2)
			b.add("sph", Vector3(0, -0.05, -0.98), Vector3.ONE * 0.45, Color(0.7, 0.08, 0.06))
			_eyes(b, eye, 0.38, 0.28, -0.76, 0.19, one)
			_grin(b, j, 0.62, -0.5, -0.78, Color(0.6, 0.07, 0.06), fang)
		"robot":
			b.add("box", Vector3.ZERO, Vector3(1.75, 1.6, 1.5), c1)
			b.add("box", Vector3(0, 0.25, -0.76), Vector3(1.5, 0.6, 0.12), DARK)
			for s in [-1, 1]:
				b.add("cyl", Vector3(s * 0.98, 0, 0), Vector3(0.5, 0.25, 0.5), STEEL, Vector3(0, 0, PI / 2))
				for y in [-0.65, 0.65]:
					b.add("sph", Vector3(s * 0.72, y, -0.76), Vector3.ONE * 0.14, STEEL)
			_eyes(b, eye, 0.38, 0.25, -0.82, 0.22, one)
			j.add("box", Vector3(0, -0.72, -0.1), Vector3(1.6, 0.35, 1.45), c2)
			for i in 6:
				b.add("box", Vector3((i - 2.5) * 0.22, -0.45, -0.77), Vector3(0.14, 0.24, 0.08), STEEL)
		"pocong":
			var kain := Color(0.76, 0.73, 0.64)
			b.add("sph", Vector3(0, 0, 0.1), Vector3(1.75, 2.1, 1.7), kain)
			b.add("cyl", Vector3(0, 1.1, 0.1), Vector3(0.35, 0.3, 0.35), kain.darkened(0.4))
			b.add("cone", Vector3(0, 1.45, 0.1), Vector3(0.9, 0.7, 0.9), kain, Vector3(PI, 0, 0))
			b.add("sph", Vector3(0, -0.05, -0.55), Vector3(1.15, 1.4, 0.6), Color(0.13, 0.12, 0.1))
			b.add("tor", Vector3(0, -0.05, -0.6), Vector3(1.4, 0.8, 1.65), kain, Vector3(PI / 2, 0, 0))
			_eyes(b, eye, 0.27, 0.15, -0.8, 0.16, one)
			_grin(b, j, 0.33, -0.45, -0.78, DARK, fang)
		"ayam":
			b.add("sph", Vector3.ZERO, Vector3(1.6, 1.85, 1.6), c1)
			for i in 4:
				b.add("sph", Vector3(0, 0.98 - absf(i - 1.2) * 0.1, -0.45 + i * 0.3), Vector3(0.22, 0.6, 0.4), Color(0.62, 0.1, 0.07))
			b.add("cone", Vector3(0, -0.05, -1.1), Vector3(0.6, 0.9, 0.32), Color(0.8, 0.5, 0.12), Vector3(-PI / 2, 0, 0))
			j.add("cone", Vector3(0, -0.27, -1.0), Vector3(0.5, 0.7, 0.24), Color(0.62, 0.36, 0.08), Vector3(-PI / 2 - 0.2, 0, 0))
			j.add("sph", Vector3(0, -0.65, -0.75), Vector3(0.3, 0.55, 0.2), Color(0.6, 0.1, 0.07))
			_eyes(b, eye, 0.48, 0.3, -0.62, 0.21, one)
		"kodok":
			b.add("sph", Vector3(0, -0.1, 0), Vector3(2.3, 1.45, 1.9), c1)
			for s in [-1, 1]:
				b.add("sph", Vector3(s * 0.62, 0.62, -0.25), Vector3.ONE * 0.75, c1)
			_eyes(b, eye, 0.62, 0.68, -0.52, 0.23, one)
			_grin(b, j, 0.88, -0.35, -0.86, c2, fang)
		"jam":
			b.add("cyl", Vector3.ZERO, Vector3(2.1, 0.6, 2.1), c1, Vector3(PI / 2, 0, 0))
			b.add("cyl", Vector3(0, 0, -0.29), Vector3(1.8, 0.08, 1.8), Color(0.75, 0.7, 0.56), Vector3(PI / 2, 0, 0))
			for i in 12:
				var a := i * TAU / 12
				b.add("box", Vector3(sin(a) * 0.76, cos(a) * 0.76, -0.35), Vector3(0.06, 0.18, 0.04), DARK, Vector3(0, 0, -a))
			for s in [-1, 1]:
				b.add("sph", Vector3(s * 0.65, 1.1, 0), Vector3(0.7, 0.5, 0.6), STEEL, Vector3(0, 0, -s * 0.5))
			b.bar(Vector3(0, 0, -0.4), Vector3(0.12, 0.6, -0.4), 0.07, DARK, "box")
			b.bar(Vector3(0, 0, -0.4), Vector3(-0.4, 0.12, -0.4), 0.09, DARK, "box")
			_eyes(b, eye, 0.36, 0.24, -0.36, 0.16, one)
			_grin(b, j, 0.42, -0.42, -0.38, DARK, fang)
		"lampu":
			b.add("sph", Vector3(0, 0.15, 0), Vector3(1.75, 1.8, 1.75), eye.lerp(CREAM, 0.35).darkened(0.55), Vector3.ZERO, true)
			for i in 4:
				b.add("cyl", Vector3(0, -0.72 - i * 0.12, 0), Vector3(0.95 - i * 0.07, 0.09, 0.95 - i * 0.07), STEEL)
			for i in 8:
				var a := i * TAU / 8
				b.bar(Vector3(cos(a) * 0.5, -0.7, sin(a) * 0.5), Vector3(cos(a) * 0.98, 0.15, sin(a) * 0.98), 0.05, DARK)
				b.bar(Vector3(cos(a) * 0.98, 0.15, sin(a) * 0.98), Vector3(0, 1.15, 0), 0.05, DARK)
			_eyes(b, eye.lightened(0.4), 0.32, 0.25, -0.84, 0.18, one)
			_grin(b, j, 0.42, -0.28, -0.9, DARK, fang)
		"boneka":
			b.add("sph", Vector3.ZERO, Vector3(1.75, 1.9, 1.7), Color(0.84, 0.74, 0.66))
			b.add("sph", Vector3(0, 0.25, 0.18), Vector3(1.95, 1.8, 1.72), c1)
			for s in [-1, 1]:
				b.add("sph", Vector3(s * 1.1, 0.15, 0.2), Vector3(0.6, 0.6, 0.6), c1)
				b.add("sph", Vector3(s * 1.2, -0.5, 0.2), Vector3(0.45, 1.0, 0.45), c1)
				b.add("cone", Vector3(s * 0.95, 0.5, 0), Vector3(0.35, 0.45, 0.15), c2, Vector3(0, 0, s * 1.57))
				b.add("sph", Vector3(s * 0.5, -0.25, -0.66), Vector3(0.36, 0.28, 0.14), Color(0.75, 0.3, 0.28))
			_eyes(b, eye, 0.34, 0.12, -0.75, 0.21, one)
			_grin(b, j, 0.3, -0.5, -0.72, Color(0.6, 0.1, 0.12), fang)
		"gajah":
			b.add("sph", Vector3.ZERO, Vector3(1.75, 1.8, 1.7), c1)
			for s in [-1, 1]:
				b.add("sph", Vector3(s * 1.2, 0.1, 0.15), Vector3(1.25, 1.5, 0.2), c1.darkened(0.15), Vector3(0, s * -0.3, 0))
				b.add("cone", Vector3(s * 0.45, -0.55, -0.95), Vector3(0.18, 0.75, 0.18), TEETH, Vector3(-2.0, 0, 0))
			var p := Vector3(0, -0.05, -0.8)
			for i in 9:
				b.add("sph", p, Vector3.ONE * (0.5 - i * 0.025), c1)
				p += Vector3(sin(i * 0.9 + id) * 0.06, -0.2, -0.13 + i * 0.03)
			_eyes(b, eye, 0.46, 0.32, -0.7, 0.18, one)
			j.add("sph", Vector3(0, -0.72, -0.4), Vector3(0.9, 0.4, 0.7), c2)
		_:  # tengkorak
			var bone := Color(0.74, 0.7, 0.57)
			b.add("sph", Vector3(0, 0.2, 0.05), Vector3(1.75, 1.7, 1.85), bone)
			b.add("box", Vector3(0, -0.4, -0.4), Vector3(0.95, 0.5, 0.8), bone)
			b.add("cone", Vector3(0, -0.12, -0.84), Vector3(0.25, 0.35, 0.12), DARK)
			_eyes(b, eye, 0.36, 0.2, -0.76, 0.24, one)
			j.add("box", Vector3(0, -0.92, -0.35), Vector3(0.95, 0.22, 0.85), bone)
			for i in 6:
				var x := (i - 2.5) * 0.15
				b.add("box", Vector3(x, -0.68, -0.8), Vector3(0.11, 0.2, 0.07), TEETH)
				j.add("box", Vector3(x, -0.82, -0.78), Vector3(0.11, 0.16, 0.07), TEETH)


static func _accessory(k: String, b: Bin, h: Bin, c: Color, id: int) -> void:
	match k:
		"helm":
			h.add("sph", Vector3(0, 0.7, 0.05), Vector3(2.0, 1.3, 2.0), Color(0.8, 0.6, 0.08))
			h.add("cyl", Vector3(0, 0.62, -0.1), Vector3(2.3, 0.08, 2.4), Color(0.8, 0.6, 0.08))
			h.add("box", Vector3(0, 1.3, 0.05), Vector3(0.25, 0.14, 1.5), Color(0.7, 0.5, 0.06))
		"topi_pesta":
			h.add("cone", Vector3(0.15, 1.6, 0), Vector3(0.95, 1.5, 0.95), c, Vector3(0, 0, -0.18))
			h.add("sph", Vector3(0.29, 2.35, 0), Vector3.ONE * 0.35, CREAM)
			h.add("tor", Vector3(0.06, 1.1, 0), Vector3(1.05, 0.7, 1.05), CREAM, Vector3(0, 0, -0.18))
		"peci":
			h.add("cyl", Vector3(0, 1.1, 0.05), Vector3(1.5, 0.75, 1.6), DARK, Vector3(-0.08, 0, 0.05))
		"dasi":
			for s in [-1, 1]:
				b.add("cone", Vector3(s * 0.045, 0.345, -0.115), Vector3(0.08, 0.09, 0.035), c, Vector3(0, 0, s * PI / 2))
			b.add("sph", Vector3(0, 0.345, -0.125), Vector3.ONE * 0.035, DARK)
		"syal":
			b.add("tor", Vector3(0, 0.375, 0), Vector3(0.23, 0.3, 0.22), c)
			b.add("box", Vector3(0.06, 0.26, -0.14), Vector3(0.06, 0.2, 0.02), c, Vector3(0.1, 0, 0.08))
		"kunci_putar":
			b.add("cyl", Vector3(0, 0.2, 0.2), Vector3(0.035, 0.16, 0.035), STEEL, Vector3(PI / 2, 0, 0))
			for s in [-1, 1]:
				b.add("tor", Vector3(s * 0.065, 0.2, 0.28), Vector3(0.13, 0.16, 0.13), Color(0.6, 0.45, 0.15), Vector3(PI / 2, 0, 0))
		"balon":
			var p := Vector3(0.24, 0.85, 0.05)
			b.bar(Vector3(0.18, 0.3, 0.02), p, 0.006, CREAM)
			b.add("sph", p + Vector3(0, 0.1, 0), Vector3(0.2, 0.24, 0.2), Color.from_hsv(fmod(id * 0.17, 1), 0.7, 0.6))
		"sayap":
			for s in [-1, 1]:
				for i in 4:
					b.add("sph", Vector3(s * (0.12 + i * 0.05), 0.32 - i * 0.055, 0.14), Vector3(0.26 - i * 0.03, 0.055, 0.025), c, Vector3(0, s * -0.3, s * (0.5 - i * 0.2)))
		"cerobong":
			for s in [-1, 1]:
				b.add("cyl", Vector3(s * 0.07, 0.4, 0.13), Vector3(0.06, 0.34, 0.06), STEEL)
				b.add("tor", Vector3(s * 0.07, 0.57, 0.13), Vector3(0.09, 0.1, 0.09), DARK)
		"tanduk":
			for s in [-1, 1]:
				h.add("cone", Vector3(s * 0.62, 1.1, -0.1), Vector3(0.3, 0.85, 0.3), DARK, Vector3(-0.3, 0, -s * 0.5))
		"antena":
			h.bar(Vector3(0, 0.8, 0), Vector3(0.1, 1.9, 0), 0.06, STEEL)
			h.add("sph", Vector3(0.1, 1.95, 0), Vector3.ONE * 0.28, Color(0.9, 0.15, 0.08), Vector3.ZERO, true)
		"ransel":
			b.add("box", Vector3(0, 0.21, 0.17), Vector3(0.22, 0.24, 0.12), c)
			b.add("box", Vector3(0, 0.15, 0.24), Vector3(0.15, 0.1, 0.04), c.darkened(0.3))
		"celemek":
			b.add("box", Vector3(0, 0.13, -0.165), Vector3(0.22, 0.25, 0.012), Color(0.72, 0.68, 0.58), Vector3(0.05, 0, 0))
			b.add("sph", Vector3(0.03, 0.12, -0.172), Vector3(0.09, 0.12, 0.01), Color(0.3, 0.1, 0.05))
		"rantai":
			for i in 14:
				var a := i * TAU / 14
				b.add("tor", Vector3(cos(a) * 0.17, 0.2 + cos(a) * 0.12, sin(a) * 0.165), Vector3(0.055, 0.09, 0.04), STEEL, Vector3(PI / 2 * (i % 2), a, 0))
		"payung":
			b.bar(Vector3(-0.2, 0.2, 0.05), Vector3(-0.2, 0.95, 0.05), 0.015, DARK)
			b.add("cone", Vector3(-0.2, 0.95, 0.05), Vector3(0.6, 0.18, 0.6), c)
