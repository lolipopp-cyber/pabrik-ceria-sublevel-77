class_name MascotFactory
## Merakit maskot dari bagian pahatan (data/parts.bin, lihat tools/sculpt_parts.py).
## Mesh dipakai bersama oleh semua monster; warna dan kotoran berbeda lewat material.
## Tinggi rakitan = 1 unit, wajah menghadap -Z. Kelas Bin dipakai untuk properti ruangan.

const DARK := Color(0.09, 0.09, 0.1)
const STEEL := Color(0.42, 0.42, 0.44)
const TEETH := Color(0.88, 0.84, 0.7)
const MOUTH := Color(0.1, 0.02, 0.02)
const CREAM := Color(0.8, 0.73, 0.57)

static var _prims := {}
static var _shader: Shader = preload("res://shaders/grime.gdshader")
static var _index := {}
static var _blob := PackedByteArray()
static var _meshes := {}
static var _toy: Shader = preload("res://shaders/toy.gdshader")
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


## Bungkus potongan biner dengan kepala Variant supaya disalin langsung oleh mesin.
static func _packed(type: int, from: int, n: int, stride: int) -> Variant:
	var h := PackedInt32Array([type, n]).to_byte_array()
	h.append_array(_blob.slice(from, from + n * stride))
	return bytes_to_var(h)


static func part(n: String) -> ArrayMesh:
	if _index.is_empty():
		_index = JSON.parse_string(FileAccess.get_file_as_string("res://data/parts.json"))
		_blob = FileAccess.get_file_as_bytes("res://data/parts.bin")
	if _meshes.has(n):
		return _meshes[n]
	var am: ArrayMesh = null
	if _index.mesh.has(n):
		var o := int(_index.mesh[n][0])
		var nv := int(_index.mesh[n][1])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _packed(TYPE_PACKED_VECTOR3_ARRAY, o, nv, 12)
		arr[Mesh.ARRAY_NORMAL] = _packed(TYPE_PACKED_VECTOR3_ARRAY, o + nv * 12, nv, 12)
		arr[Mesh.ARRAY_COLOR] = _packed(TYPE_PACKED_COLOR_ARRAY, o + nv * 24, nv, 16)
		arr[Mesh.ARRAY_INDEX] = _blob.slice(o + nv * 40, o + nv * 40 + int(_index.mesh[n][2]) * 4).to_int32_array()
		am = ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_meshes[n] = am
	return am


static func toy_material(c1: Color, c2: Color, acc: Color, eye: Color, dirt := 0.4, seed_ := 0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _toy
	mat.set_shader_parameter("noise_tex", _noise)
	mat.set_shader_parameter("dirt", dirt)
	mat.set_shader_parameter("offset", Vector2(fmod(seed_ * 0.377, 1.0), fmod(seed_ * 0.619, 1.0)))
	# urutan slot sama dengan sculpt_parts.py
	mat.set_shader_parameter("pal", PackedColorArray([c1, c2, c1.darkened(0.38), Color("d9c9a3"), Color("1b191c"), Color("5e1420"),
		eye, Color("e6dcbc"), acc, Color("8a8a88"), Color("eee6d2"), Color("a8322c")]))
	return mat


static func piece(n: String, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = n
	m.mesh = part(n)
	m.material_override = mat
	return m


static func build(d: Dictionary) -> Dictionary:
	part("")  # muat indeks
	var id := int(d.id)
	var mat := toy_material(Color(d.warna[0]), Color(d.warna[1]), Color(d.warna[2]), Color(d.mata), d.karat, id)
	var bm: Dictionary = _index.body[d.body]
	var hm: Dictionary = _index.head[d.head]
	var kinds: Array = [d.limbs, d.limbs, d.limbs, d.limbs]  # lengan -1, 1, kaki -1, 1
	if d.limbs == "campur":
		var mix := ["pipa", "cakar", "pegas", "palu", "ruas", "buntet", "laba"]
		kinds = [mix[id % 7], mix[(id / 7 + 1 + id) % 7], mix[(id / 3) % 7], ""]
		kinds[3] = kinds[2]
	var ll := float(_index.limb[kinds[2]].leg)
	var total: float = ll + bm.neck + 0.2 + 0.2 * hm.top
	var root := Node3D.new()
	root.name = "Rakitan"
	var fit := Node3D.new()  # seragamkan tinggi menjadi 1
	fit.scale = Vector3.ONE / total
	root.add_child(fit)
	var bn := piece("body_" + d.body, mat)
	bn.position.y = ll
	fit.add_child(bn)
	var hn := piece("head_" + d.head, mat)
	var leher := Node3D.new()  # poros di leher
	leher.position.y = bm.neck
	bn.add_child(leher)
	hn.position.y = 0.17
	leher.add_child(hn)
	var jn := Node3D.new()  # engsel rahang
	jn.position = Vector3(0, -0.05, 0.02)
	hn.add_child(jn)
	if part("jaw_" + d.head):
		var j := piece("jaw_" + d.head, mat)
		j.position = -jn.position
		jn.add_child(j)
	_place_eyes(hn, hm, d, mat, id)
	for pre in ["h_", "b_"]:
		if part("acc_" + pre + d.accessory):
			var a := piece("acc_" + pre + d.accessory, mat)
			if pre == "h_":
				a.position.y = 0.2 * hm.top
				hn.add_child(a)
			else:
				a.position.y = bm.neck
				bn.add_child(a)
	var parts := {"root": root, "mat": mat, "body": bn, "head": leher, "jaw": jn, "base_y": ll,
		"head_y": (ll + bm.neck + 0.17) / total}
	for i in 2:
		var s := -1 if i == 0 else 1
		# pahatan menghadap +Z diputar ke -Z, jadi sisi pahatan berlawanan
		var an := piece("arm_%s_%d" % [kinds[i], -s], mat)
		an.position = Vector3(s * bm.sx, bm.sy, 0)
		bn.add_child(an)
		var ln := piece("leg_%s_%d" % [kinds[2 + i], -s], mat)
		ln.position = Vector3(s * bm.hx, ll, 0)
		fit.add_child(ln)
		parts["arm%d" % s] = an
		parts["leg%d" % s] = ln
	return parts


static func _place_eyes(hn: Node3D, hm: Dictionary, d: Dictionary, mat: Material, id: int) -> void:
	var set_: Array = {"seram": ["melotot", "rongga", "melotot", "kancing"], "lucu": ["mainan", "mainan", "kancing", "melotot"],
		"unik": ["kancing", "melotot", "rongga", "mainan"]}[d.tipe]
	var a: String = set_[(id / 5) % 4]
	var b := a
	if id % 4 == 3:  # mata pengganti yang tidak cocok
		b = ["kancing", "rongga", "mainan", "melotot"][(id / 4) % 4]
	if id == 1:
		a = "mainan"
		b = "kancing"
	if hm.has("hollow"):
		a = "rongga"
		b = "rongga" if id % 3 else "mainan"
	var dx := float(hm.get("eye_dx", 0.0))
	for i in 2:
		var s := -1 if i == 0 else 1
		var kind: String = a if i == 0 else b
		var e := piece("eye_" + kind, mat)
		var r: float = float(hm.eye[3]) * (1.0 + 0.1 * sin(id * 1.7 + i * 2.1))
		e.position = Vector3(s * hm.eye[0] - dx, hm.eye[1], -hm.eye[2] - (0.03 if kind == "kancing" else 0.0)) * 0.2
		e.scale = Vector3(r * (-s if kind == "mainan" else 1), r, r) * 0.2
		if not hm.has("screen"):
			e.rotation = Vector3(0.1, -s * float(hm.eye[0]) * 0.75, 0)
		hn.add_child(e)
