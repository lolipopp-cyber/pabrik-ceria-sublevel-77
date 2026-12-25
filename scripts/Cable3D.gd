class_name Cable3D
extends MeshInstance3D
## Kabel listrik 3D: tabung mengikuti titik; ujung aktif disimulasikan Verlet.

const SIDES := 6
const SEG := 14
var radius := 0.028
var _p := PackedVector3Array()
var _old := PackedVector3Array()
var _mat := StandardMaterial3D.new()


func _init(col := Color(0.05, 0.05, 0.06), glow := 0.0) -> void:
	mesh = ArrayMesh.new()
	_mat.albedo_color = col
	_mat.roughness = 0.45
	if glow > 0.0:
		_mat.emission_enabled = true
		_mat.emission = col
		_mat.emission_energy_multiplier = glow
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func energize() -> void:
	_mat.emission_enabled = true
	_mat.emission = Color(1.0, 0.55, 0.12)
	_mat.emission_energy_multiplier = 0.5


func reset(a: Vector3, b: Vector3) -> void:
	_p.resize(SEG)
	for i in SEG:
		_p[i] = a.lerp(b, i / float(SEG - 1))
	_old = _p.duplicate()


func simulate(a: Vector3, b: Vector3, dt: float) -> void:
	if _p.size() != SEG or _p[0].distance_to(a) > 6.0:
		reset(a, b)
	var rest := a.distance_to(b) * 1.12 / (SEG - 1)
	var g := Vector3(0, -9.8, 0) * dt * dt
	for i in SEG:
		var cur := _p[i]
		_p[i] = cur + (cur - _old[i]) * 0.95 + g
		_old[i] = cur
	for _k in 8:
		_p[0] = a
		_p[SEG - 1] = b
		for i in SEG - 1:
			var d := _p[i + 1] - _p[i]
			var l := maxf(d.length(), 0.0001)
			var c := d * (0.5 * (l - rest) / l)
			_p[i] += c
			_p[i + 1] -= c
		for i in range(1, SEG - 1):
			_p[i].y = maxf(_p[i].y, 0.03)
	_p[0] = a
	_p[SEG - 1] = b
	tube(_p)


func tube(pts: PackedVector3Array) -> void:
	var am: ArrayMesh = mesh
	am.clear_surfaces()
	if pts.size() < 2:
		return
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in pts.size():
		var d := pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
		d = d.normalized() if d.length() > 0.0001 else Vector3.FORWARD
		var x := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
		var y := x.cross(d)
		for s in SIDES:
			var a := s * TAU / SIDES
			var o := x * cos(a) + y * sin(a)
			v.append(pts[i] + o * radius)
			n.append(o)
			if i > 0:
				var e := (s + 1) % SIDES
				var p := (i - 1) * SIDES
				var q := i * SIDES
				idx.append_array([p + s, p + e, q + s, p + e, q + e, q + s])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = idx
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
