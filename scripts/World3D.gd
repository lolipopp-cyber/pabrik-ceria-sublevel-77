extends Node3D
## Pembangun lantai prosedural + aturan main.

const C := 3.0
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const TINT := ["8fae9a", "c79a5a", "9a86b8", "6fb0b8", "5f9a86", "d0693a", "b8484a", "7a5fd0"]
const MASCOT := preload("res://scenes/ModularMascot3D.tscn")

var floor_no := 1
var wall_h := 3.4
var alarm := 0.0
var playing := false
var carrying := false
var powered := false
var opened := false
var levers: Array[Dictionary] = []
var order: Array[int] = []
var pulled: Array[int] = []
var mascots: Array[ModularMascot3D] = []
var source_pos := Vector3.ZERO
var socket_pos := Vector3.ZERO
var exit_pos := Vector3.ZERO
var start_pos := Vector3.ZERO
var panel_pos := Vector3.ZERO

var _n := 13
var _solid := PackedByteArray()
var _open: Array[Vector2i] = []
var _used := {}
var _astar := AStarGrid2D.new()
var _level: Node3D
var _rng := RandomNumberGenerator.new()
var _crumbs: Array[Vector2i] = []
var _floor_cable: Cable3D
var _hand_cable: Cable3D
var _lamps: Array[Dictionary] = []
var _door: MeshInstance3D
var _exit_light: OmniLight3D
var _panel_led: StandardMaterial3D
var _busy := false
var _gen := 0  # naik tiap lantai dimuat; membatalkan urutan await yang basi
var _safe := 0.0
var _heart := 0.0
var _alarm_snd: AudioStreamPlayer
var _wall_mat := StandardMaterial3D.new()
var _prop_mat := ShaderMaterial.new()
@onready var player: Player3D = $Player3D
@onready var hud: Node = $HUD
@onready var env: Environment = $WorldEnvironment.environment


func _ready() -> void:
	player.world = self
	player.hud = hud
	hud.world = self
	_wall_mat.albedo_texture = preload("res://assets/textures/rust_albedo.png")
	_wall_mat.normal_enabled = true
	_wall_mat.normal_texture = preload("res://assets/textures/rust_normal.png")
	_wall_mat.roughness_texture = preload("res://assets/textures/rust_roughness.png")
	_wall_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_prop_mat.shader = preload("res://shaders/grime.gdshader")
	_prop_mat.set_shader_parameter("noise_tex", preload("res://assets/textures/grime_noise.png"))
	_prop_mat.set_shader_parameter("rust", 0.75)
	_prop_mat.set_shader_parameter("crack", 0.0)
	player.uv.shadow_enabled = not Game.mobile
	get_tree().create_timer(0.3).timeout.connect(func() -> void: Game.play("dengung_pabrik", -12))
	load_floor(int(Game.save.lantai))
	hud.show_menu()


func start(n: int) -> void:
	load_floor(n)
	player.hp = 3
	player.battery = 100.0
	hud.show_log(func() -> void: playing = true; player.frozen = false)


# ---------- pembangunan lantai ----------
func act() -> int:
	return mini((floor_no - 1) / 11, 7)


func load_floor(n: int) -> void:
	_gen += 1
	floor_no = n
	playing = false
	player.frozen = true
	player.uv_on = false
	_busy = false
	_safe = 3.0
	_stop_alarm()
	carrying = false
	powered = false
	opened = false
	levers.clear()
	pulled.clear()
	order.clear()
	mascots.clear()
	_crumbs.clear()
	_lamps.clear()
	_used.clear()
	if _level:
		_level.queue_free()
	_level = Node3D.new()
	_level.name = "Lantai%d" % n
	add_child(_level)
	_rng.seed = hash("pabrik77-%d" % n)
	_n = 13 + 2 * mini(n / 16, 4)
	_carve()
	var picks := _pick_monsters()
	wall_h = 3.4
	for m in picks:
		wall_h = maxf(wall_h, float(m.ukuran) + 0.45)
	_environment()
	var s := Vector2i(1, 1)
	start_pos = at(s)
	_used[s] = true
	var dist := _flood(s)
	var far := s
	for c in _open:
		if dist[c] > dist[far]:
			far = c
	_build_exit(far)
	_build_objects(dist, far)
	_build_shell()
	for m in picks:
		_spawn(m, s)
	var dir := DIRS[0] if not solid_c(s + DIRS[0]) else DIRS[2]
	player.place(start_pos, atan2(-dir.x, -dir.y))
	_floor_cable = Cable3D.new()
	_hand_cable = Cable3D.new()
	_level.add_child(_floor_cable)
	_level.add_child(_hand_cable)
	hud.refresh()


func at(c: Vector2i) -> Vector3:
	return Vector3(c.x * C, 0, c.y * C)


func cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / C), roundi(p.z / C))


func solid_c(c: Vector2i) -> bool:
	return c.x < 0 or c.y < 0 or c.x >= _n or c.y >= _n or _solid[c.y * _n + c.x] == 1


func is_solid(p: Vector3) -> bool:
	return solid_c(cell(p))


func random_open() -> Vector3:
	return at(_open.pick_random())


func path(a: Vector3, b: Vector3) -> PackedVector3Array:
	var ca := cell(a)
	var cb := cell(b)
	var out := PackedVector3Array()
	if solid_c(ca) or solid_c(cb):
		return out
	if ca != cb:
		var ids := _astar.get_id_path(ca, cb)
		for i in range(1, ids.size() - 1):
			out.append(at(ids[i]))
	out.append(Vector3(b.x, 0, b.z))
	return out


func clear_line(a: Vector3, b: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()


func _carve() -> void:
	_solid.resize(_n * _n)
	_solid.fill(1)
	var stack: Array[Vector2i] = [Vector2i(1, 1)]
	_dig(Vector2i(1, 1))
	while not stack.is_empty():
		var c: Vector2i = stack.back()
		var opts: Array[Vector2i] = []
		for d in DIRS:
			var t := c + d * 2
			if t.x > 0 and t.y > 0 and t.x < _n - 1 and t.y < _n - 1 and solid_c(t):
				opts.append(d)
		if opts.is_empty():
			stack.pop_back()
			continue
		var d := opts[_rng.randi() % opts.size()]
		_dig(c + d)
		_dig(c + d * 2)
		stack.append(c + d * 2)
	for i in _n * _n / 14:  # jalan pintas supaya selalu bisa kabur
		var c := Vector2i(_rng.randi_range(1, _n - 2), _rng.randi_range(1, _n - 2))
		if (c.x + c.y) % 2 == 1:
			_dig(c)
	for i in 2 + _n / 8:  # aula
		var c := Vector2i(_rng.randi_range(2, _n - 3), _rng.randi_range(2, _n - 3))
		for y in range(-1, 2):
			for x in range(-1, 2):
				_dig(c + Vector2i(x, y))
	_open.clear()
	_astar.region = Rect2i(0, 0, _n, _n)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_astar.update()
	for y in _n:
		for x in _n:
			var c := Vector2i(x, y)
			_astar.set_point_solid(c, solid_c(c))
			if not solid_c(c):
				_open.append(c)


func _dig(c: Vector2i) -> void:
	_solid[c.y * _n + c.x] = 0


func _flood(s: Vector2i) -> Dictionary:
	var dist := {s: 0}
	var q: Array[Vector2i] = [s]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for d in DIRS:
			if not solid_c(c + d) and not dist.has(c + d):
				dist[c + d] = dist[c] + 1
				q.append(c + d)
	return dist


func _environment() -> void:
	var t := Color(TINT[act()])
	env.background_mode = Environment.BG_COLOR
	env.background_color = t.darkened(0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = t
	env.ambient_light_energy = 0.25 if floor_no % 5 == 0 else 0.5
	env.fog_enabled = true
	env.fog_light_color = t.darkened(0.88)
	env.fog_density = 0.13 if floor_no % 7 == 0 else 0.06
	_wall_mat.albedo_color = t.lerp(Color.WHITE, 0.45)


func _quad(st: SurfaceTool, o: Vector3, u: Vector3, v: Vector3, nrm: Vector3) -> void:
	var p := [o, o + u, o + u + v, o + v]
	var uvs := [Vector2(0, 0), Vector2(u.length(), 0), Vector2(u.length(), v.length()), Vector2(0, v.length())]
	var ord := [0, 1, 2, 0, 2, 3] if u.cross(v).dot(nrm) < 0.0 else [0, 2, 1, 0, 3, 2]
	for i in ord:
		st.set_normal(nrm)
		var q: Vector2 = uvs[i] / C
		st.set_uv(Vector2(q.x, 1.0 - q.y))
		st.add_vertex(p[i])


func _build_shell() -> void:
	var step := 5
	var lamp_every := 6 + _n / 6
	var k := 0
	for cy in range(0, _n, step):
		for cx in range(0, _n, step):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var pr := MascotFactory.Bin.new()
			var body := StaticBody3D.new()
			var any := false
			for y in range(cy, mini(cy + step, _n)):
				for x in range(cx, mini(cx + step, _n)):
					var c := Vector2i(x, y)
					if solid_c(c):
						continue
					any = true
					k += 1
					var o := at(c) - Vector3(C / 2, 0, C / 2)
					_quad(st, o, Vector3(C, 0, 0), Vector3(0, 0, C), Vector3.UP)
					_quad(st, o + Vector3(0, wall_h, 0), Vector3(C, 0, 0), Vector3(0, 0, C), Vector3.DOWN)
					for d in DIRS:
						if solid_c(c + d):
							var dv := Vector3(d.x, 0, d.y)
							var side := Vector3(-d.y, 0, d.x)
							_quad(st, at(c) + dv * C / 2 - side * C / 2, side * C, Vector3(0, wall_h, 0), -dv)
							# pelipit bawah dan pipa sepanjang dinding
							pr.add("box", at(c) + dv * (C / 2 - 0.03) + Vector3(0, 0.12, 0), Vector3(0.06 + absf(side.x) * C, 0.24, 0.06 + absf(side.z) * C), Color(0.16, 0.17, 0.15))
							if d.x + d.y > 0:
								var h := wall_h - 0.35
								pr.bar(at(c) + dv * 1.3 - side * C / 2 + Vector3(0, h, 0), at(c) + dv * 1.3 + side * C / 2 + Vector3(0, h, 0), 0.2, Color(0.35, 0.2, 0.12))
								pr.add("tor", at(c) + dv * 1.3 + Vector3(0, h, 0), Vector3(0.3, 0.3, 0.3), MascotFactory.DARK, Vector3(0, 0, PI / 2) if d.y != 0 else Vector3(PI / 2, 0, 0))
					if k % lamp_every == 0:
						_lamp(c, pr)
					elif not _used.has(c) and _rng.randf() < 0.2:
						_prop(c, pr, body)
			if not any:
				body.free()
				continue
			st.generate_tangents()
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = _wall_mat
			_level.add_child(mi)
			var cs := CollisionShape3D.new()
			cs.shape = mi.mesh.create_trimesh_shape()
			body.add_child(cs)
			body.collision_layer = 1
			_level.add_child(body)
			_level.add_child(pr.node(_prop_mat, "Properti"))


func _lamp(c: Vector2i, pr: MascotFactory.Bin) -> void:
	var on := floor_no % 5 != 0 and _rng.randf() < 0.8
	var col := Color(TINT[act()]).lerp(Color(1, 0.85, 0.6), 0.5)
	var y := minf(wall_h - 0.12, 4.2)
	pr.add("box", at(c) + Vector3(0, y, 0), Vector3(0.22, 0.09, 1.3), MascotFactory.DARK)
	pr.add("box", at(c) + Vector3(0, y - 0.06, 0), Vector3(0.12, 0.05, 1.2), col if on else Color(0.12, 0.13, 0.12), Vector3.ZERO, on)
	if not on:
		return
	var l := OmniLight3D.new()
	l.light_color = col
	l.omni_range = 7.5
	l.light_energy = 3.2
	l.position = at(c) + Vector3(0, y - 0.35, 0)
	_level.add_child(l)
	_lamps.append({"l": l, "f": _rng.randf() < 0.4, "p": _rng.randf() * 9.0})


func _prop(c: Vector2i, pr: MascotFactory.Bin, body: StaticBody3D) -> void:
	var walls: Array[Vector2i] = []
	for d in DIRS:
		if solid_c(c + d):
			walls.append(d)
	if walls.is_empty():
		return
	var d := walls[_rng.randi() % walls.size()]
	var p := at(c) + Vector3(d.x, 0, d.y) * 1.05
	var size := Vector3(0.6, 0.9, 0.6)
	match _rng.randi() % 4:
		0:
			var col := Color(["5a3a1a", "3a4a40", "6a2a18"][_rng.randi() % 3])
			pr.add("cyl", p + Vector3(0, 0.45, 0), size, col)
			for h in [0.05, 0.45, 0.88]:
				pr.add("tor", p + Vector3(0, h, 0), Vector3(0.64, 0.2, 0.64), MascotFactory.DARK)
		1:
			size = Vector3(0.75, 0.75, 0.75)
			_crate(pr, p)
		2:  # kepala maskot cadangan, dilempar ke pojok
			size.y = 0.5
			for i in 1 + _rng.randi() % 2:
				var m: Dictionary = Game.monsters[_rng.randi() % Game.monsters.size()]
				var mat := MascotFactory.toy_material(Color(m.warna[0]), Color(m.warna[1]), Color(m.warna[2]), Color.BLACK, 0.9, int(m.id))
				var holder := Node3D.new()
				holder.position = p + Vector3(-d.x, 0, -d.y) * 0.28 * i + Vector3(-d.y, 0, d.x) * (0.55 * i - 0.2) + Vector3(0, 0.23, 0)
				holder.rotation = Vector3(_rng.randf_range(-1.2, 0.5), _rng.randf() * TAU, _rng.randf_range(-0.9, 0.9))
				holder.scale = Vector3.ONE * 1.25
				for k in ["head_", "jaw_"]:
					if MascotFactory.part(k + m.head):
						holder.add_child(MascotFactory.piece(k + m.head, mat))
				_level.add_child(holder)
		3:
			size = Vector3(0.5, 1.7, 0.5)
			pr.add("box", p + Vector3(0, 0.85, 0), size, Color(0.25, 0.33, 0.31))
			pr.add("box", p + Vector3(-d.x, 0, -d.y) * 0.26 + Vector3(0, 1.0, 0), Vector3(0.04 if d.x else 0.3, 0.04, 0.04 if d.y else 0.3), MascotFactory.DARK)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = p + Vector3(0, size.y / 2, 0)
	body.add_child(cs)


func _crate(pr: MascotFactory.Bin, p: Vector3) -> void:
	pr.add("box", p + Vector3(0, 0.375, 0), Vector3(0.7, 0.7, 0.7), Color(0.36, 0.25, 0.14))
	for a in [-1, 1]:
		for b in [-1, 1]:
			pr.add("box", p + Vector3(a * 0.33, 0.375, b * 0.33), Vector3(0.1, 0.76, 0.1), Color(0.22, 0.15, 0.08))
			pr.add("box", p + Vector3(0, 0.375 + a * 0.33, b * 0.34), Vector3(0.74, 0.08, 0.08), Color(0.22, 0.15, 0.08))


func make_crate() -> Node3D:
	var b := MascotFactory.Bin.new()
	_crate(b, Vector3.ZERO)
	return b.node(_prop_mat, "Peti")


## Titik pasang di dinding: +Z lokal mengarah ke dalam ruangan.
func _mount(c: Vector2i) -> Transform3D:
	var pick := Vector2i.ZERO
	for d in DIRS:
		if solid_c(c + d):
			pick = d
			break
	var z := Vector3(-pick.x, 0, -pick.y)
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), at(c) - z * (C / 2))


func _has_wall(c: Vector2i) -> bool:
	return DIRS.any(func(d: Vector2i) -> bool: return solid_c(c + d))


func _device(xf: Transform3D, b: MascotFactory.Bin, kind: String, box: Vector3, idx := 0) -> StaticBody3D:
	var s := StaticBody3D.new()
	s.collision_layer = 2
	s.set_meta("jenis", kind)
	s.set_meta("idx", idx)
	s.transform = xf
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = box
	cs.position.z = box.z / 2
	s.add_child(cs)
	s.add_child(b.node(_prop_mat, "Rupa"))
	_level.add_child(s)
	return s


func _build_exit(c: Vector2i) -> void:
	_used[c] = true
	var xf := _mount(c)
	exit_pos = at(c)
	var fr := MascotFactory.Bin.new()
	for s in [-1, 1]:
		fr.add("box", Vector3(s * 0.82, 1.2, 0.08), Vector3(0.14, 2.4, 0.18), Color(0.7, 0.5, 0.08))
	fr.add("box", Vector3(0, 2.45, 0.08), Vector3(1.8, 0.2, 0.18), Color(0.7, 0.5, 0.08))
	fr.add("box", Vector3(0, 1.2, 0.01), Vector3(1.6, 2.4, 0.02), Color(0.02, 0.02, 0.02))
	var f := fr.node(_prop_mat, "Kusen")
	f.transform = xf
	_level.add_child(f)
	var db := MascotFactory.Bin.new()
	db.add("box", Vector3(0, 1.18, 0.06), Vector3(1.5, 2.34, 0.06), Color(0.3, 0.33, 0.3))
	for i in 9:
		db.add("box", Vector3(0, 0.2 + i * 0.25, 0.1), Vector3(1.5, 0.03, 0.03), MascotFactory.DARK)
	_door = db.node(_prop_mat, "Pintu")
	_door.transform = xf
	_level.add_child(_door)
	# soket daya
	var sx := xf.translated_local(Vector3(-1.18, 1.2, 0))
	var so := MascotFactory.Bin.new()
	so.add("box", Vector3(0, 0, 0.07), Vector3(0.36, 0.42, 0.14), Color(0.55, 0.38, 0.08))
	so.add("tor", Vector3(0, 0, 0.15), Vector3(0.24, 0.2, 0.24), MascotFactory.STEEL, Vector3(PI / 2, 0, 0))
	_device(sx, so, "soket", Vector3(0.55, 0.65, 0.3))
	socket_pos = sx * Vector3(0, 0, 0.16)
	# panel setrum
	var px := xf.translated_local(Vector3(1.18, 1.3, 0))
	var pb := MascotFactory.Bin.new()
	pb.add("box", Vector3(0, 0, 0.06), Vector3(0.38, 0.55, 0.12), Color(0.28, 0.3, 0.28))
	for i in 4:
		pb.add("cyl", Vector3((i % 2 - 0.5) * 0.16, -0.05 - (i / 2) * 0.12, 0.13), Vector3(0.05, 0.04, 0.05), Color(0.6, 0.35, 0.1), Vector3(PI / 2, 0, 0))
	var pn := _device(px, pb, "panel", Vector3(0.55, 0.75, 0.3))
	panel_pos = px.origin
	var led := MeshInstance3D.new()
	led.mesh = BoxMesh.new()
	led.mesh.size = Vector3(0.24, 0.1, 0.03)
	led.position = Vector3(0, 0.15, 0.13)
	_panel_led = StandardMaterial3D.new()
	_panel_led.emission_enabled = true
	led.material_override = _panel_led
	pn.add_child(led)
	_exit_light = OmniLight3D.new()
	_exit_light.omni_range = 5.0
	_exit_light.position = xf * Vector3(0.6, 2.2, 0.7)
	_level.add_child(_exit_light)
	_led(Color(0.9, 0.08, 0.04))


func _led(c: Color) -> void:
	_panel_led.albedo_color = c
	_panel_led.emission = c
	_panel_led.emission_energy_multiplier = 1.5
	_exit_light.light_color = c
	_exit_light.light_energy = 0.9


func _take(dist: Dictionary, lo: float, hi: float, maxd: int) -> Vector2i:
	var opts: Array[Vector2i] = []
	for c in _open:
		if not _used.has(c) and _has_wall(c) and dist[c] >= lo * maxd and dist[c] <= hi * maxd:
			opts.append(c)
	if opts.is_empty():
		for c in _open:
			if not _used.has(c) and _has_wall(c):
				opts.append(c)
	var r := opts[_rng.randi() % opts.size()]
	_used[r] = true
	return r


func _build_objects(dist: Dictionary, far: Vector2i) -> void:
	var maxd: int = dist[far]
	var sx := _mount(_take(dist, 0.3, 0.65, maxd)).translated_local(Vector3(0, 1.1, 0))
	var g := MascotFactory.Bin.new()
	g.add("box", Vector3(0, -0.35, 0.22), Vector3(0.95, 1.4, 0.44), Color(0.5, 0.32, 0.08))
	g.add("tor", Vector3(0, 0, 0.46), Vector3(0.3, 0.25, 0.3), MascotFactory.STEEL, Vector3(PI / 2, 0, 0))
	for i in 4:
		g.add("box", Vector3(0, -0.4 - i * 0.12, 0.45), Vector3(0.7, 0.05, 0.03), MascotFactory.DARK)
	g.add("sph", Vector3(0.33, 0.24, 0.45), Vector3.ONE * 0.1, Color(1, 0.6, 0.1), Vector3.ZERO, true)
	_device(sx, g, "sumber", Vector3(1.0, 1.5, 0.6))
	source_pos = sx * Vector3(0, 0, 0.5)
	var n := 1 if floor_no == 1 else (2 if floor_no == 2 else (3 if floor_no < 30 else 4))
	var syms := [0, 1, 2, 3]
	for i in range(3, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: int = syms[i]
		syms[i] = syms[j]
		syms[j] = tmp
	for i in n:
		order.append(syms[i])
		_lever(_take(dist, 0.12, 0.95, maxd), syms[i])
	if floor_no >= 3:
		for band in [Vector2(0.05, 0.3), Vector2(0.45, 0.8)]:
			var xf := _mount(_take(dist, band.x, band.y, maxd))
			for i in n:
				_paint(xf.translated_local(Vector3((i - (n - 1) / 2.0) * 0.68, 1.55, 0.015)), order[i], 0.62)
	for i in 5:  # coretan pengecoh, satu mata tunggal di tempat acak
		_paint(_mount(_take(dist, 0.0, 1.0, maxd)).translated_local(Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0.8, 2.2), 0.012)), 1 if act() < 3 else 0, _rng.randf_range(0.5, 1.4))


func _paint(xf: Transform3D, sym: int, s: float) -> void:
	var q := MeshInstance3D.new()
	q.mesh = QuadMesh.new()
	q.mesh.size = Vector2(s, s)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/uv_paint.gdshader")
	m.set_shader_parameter("tex", load("res://assets/textures/uv_clue_%d.png" % sym))
	q.material_override = m
	q.transform = xf
	_level.add_child(q)


func _lever(c: Vector2i, sym: int) -> void:
	var xf := _mount(c).translated_local(Vector3(0, 1.15, 0))
	var b := MascotFactory.Bin.new()
	b.add("box", Vector3(0, 0, 0.05), Vector3(0.34, 0.6, 0.1), Color(0.32, 0.34, 0.3))
	b.add("box", Vector3(0, 0, 0.105), Vector3(0.08, 0.44, 0.02), MascotFactory.DARK)
	b.add("box", Vector3(0, 0.6, 0.02), Vector3(0.46, 0.46, 0.04), Color(0.12, 0.12, 0.1))
	var dev := _device(xf, b, "tuas", Vector3(0.6, 1.3, 0.4), levers.size())
	dev.get_child(0).position.y = 0.2
	var h := MascotFactory.Bin.new()
	h.bar(Vector3.ZERO, Vector3(0, 0.02, 0.32), 0.05, MascotFactory.STEEL)
	h.add("sph", Vector3(0, 0.02, 0.34), Vector3.ONE * 0.12, Color(0.75, 0.1, 0.05))
	var hn := h.node(_prop_mat, "Gagang")
	hn.position.z = 0.08
	hn.rotation.x = -0.75
	dev.add_child(hn)
	var pl := Sprite3D.new()
	pl.texture = load("res://assets/textures/uv_clue_%d.png" % sym)
	pl.pixel_size = 0.0016
	pl.modulate = Color(0.95, 0.62, 0.2)
	pl.position = Vector3(0, 0.6, 0.05)
	dev.add_child(pl)
	levers.append({"sym": sym, "h": hn, "pos": xf.origin, "on": false})


func _pick_monsters() -> Array:
	var pool: Array = Game.by_floor[mini(floor_no, 78)].duplicate()
	if floor_no > 78:
		for i in 30:
			pool.append(Game.monsters.pick_random())
	pool.shuffle()
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return not Game.scanned.has(int(a.id)) and Game.scanned.has(int(b.id)))
	var n := clampi(2 + floor_no / 11, 2, 7)
	var out: Array = pool.slice(0, n)
	if floor_no == 1:
		out[0] = Game.monsters[0]
		if out[1] == out[0]:
			out[1] = pool[n]
	elif floor_no % 11 == 0:  # lantai plot twist dijaga raksasa
		var big: Dictionary = out[0]
		for m in pool:
			if float(m.ukuran) > float(big.ukuran):
				big = m
		if not out.has(big):
			out[0] = big
	return out


func _spawn(m: Dictionary, s: Vector2i) -> void:
	var c: Vector2i = _open.pick_random()
	for _i in 60:
		if absi(c.x - s.x) + absi(c.y - s.y) > 6 and not _used.has(c):
			break
		c = _open.pick_random()
	var x: ModularMascot3D = MASCOT.instantiate()
	_level.add_child(x)
	x.position = at(c)
	x.setup(m, self)
	mascots.append(x)


# ---------- aturan main ----------
func objective() -> Dictionary:
	if opened:
		return {"t": "Masuk ke lift", "p": exit_pos}
	if pulled.size() < levers.size():
		var best := {}
		var bd := INF
		for l in levers:
			var d: float = l.pos.distance_to(player.position)
			if not l.on and d < bd:
				bd = d
				best = l
		var t := "Tarik tuas %d/%d" % [pulled.size(), levers.size()]
		if floor_no >= 3:
			t += "  (urutan: simbol cat UV)"
		return {"t": t, "p": best.pos}
	if not powered:
		return {"t": "Colokkan kabel ke soket lift", "p": socket_pos} if carrying else {"t": "Ambil kabel dari generator", "p": source_pos}
	return {"t": "Setrum panel lift", "p": panel_pos}


func grabbed(o: Object) -> void:
	if not playing or _busy:
		return
	if o is Area3D and o.get_parent() is ModularMascot3D:
		if player.shock_cd > 0.0:
			hud.toast("Kapasitor belum penuh")
			return
		player.shock_cd = 7.0
		o.get_parent().shock()
		return
	if not o.has_meta("jenis"):
		return
	match String(o.get_meta("jenis")):
		"tuas":
			_pull(int(o.get_meta("idx")))
		"sumber":
			if pulled.size() < levers.size():
				hud.toast("Generator mati. Tarik semua tuas dulu.")
			elif not powered and not carrying:
				carrying = true
				_crumbs = [cell(source_pos)]
				Game.play("sengatan", -8)
				hud.toast("Kabel terpasang di alatmu. Bawa ke soket lift.")
		"soket":
			if carrying:
				_connect_cable()
			elif not powered:
				hud.toast("Soket kosong. Butuh kabel dari generator.")
		"panel":
			if powered and not opened:
				_open_lift()
			elif not opened:
				hud.toast("Panel tidak dialiri listrik.")


func _pull(i: int) -> void:
	var l: Dictionary = levers[i]
	if l.on:
		return
	Game.play_at("tuas", l.pos)
	if floor_no >= 3 and l.sym != order[pulled.size()]:
		hud.toast("URUTAN SALAH. Alarm evakuasi menyala!")
		for q in levers:
			q.on = false
			create_tween().tween_property(q.h, "rotation:x", -0.75, 0.4)
		pulled.clear()
		start_alarm(12.0)
		return
	l.on = true
	pulled.append(l.sym)
	create_tween().tween_property(l.h, "rotation:x", 0.75, 0.35).set_trans(Tween.TRANS_BACK)
	if pulled.size() == levers.size():
		hud.toast("Generator hidup.")
	hud.refresh()


func _crumb_points() -> PackedVector3Array:
	var pts := PackedVector3Array([source_pos, Vector3(source_pos.x, 0.04, source_pos.z)])
	for i in _crumbs.size():
		var c := _crumbs[i]
		pts.append(at(c) + Vector3(sin(c.x * 5.1 + c.y) * 0.35, 0.04, cos(c.y * 3.7 + c.x) * 0.35))
	return pts


func _connect_cable() -> void:
	carrying = false
	powered = true
	var pts := _crumb_points()
	pts.append(Vector3(socket_pos.x, 0.04, socket_pos.z))
	pts.append(socket_pos)
	_floor_cable.tube(pts)
	_floor_cable.energize()
	_hand_cable.visible = false
	_led(Color(1.0, 0.6, 0.1))
	Game.play_at("sengatan", socket_pos)
	hud.toast("Listrik tersambung. Setrum panelnya.")


func _open_lift() -> void:
	Game.play_at("sengatan", panel_pos)
	if floor_no == Game.LAST:
		playing = false
		player.frozen = true
		hud.show_choice()
		return
	opened = true
	_led(Color(0.2, 1.0, 0.45))
	Game.play_at("lift_tua", exit_pos)
	create_tween().tween_property(_door, "position:y", 2.3, 2.2)
	start_alarm(8.0)


func scaring() -> bool:
	return _busy


func start_alarm(t: float) -> void:
	alarm = t
	if _alarm_snd == null:
		_alarm_snd = Game.play("alarm", -13)


func _stop_alarm() -> void:
	alarm = 0.0
	if _alarm_snd:
		_alarm_snd.queue_free()
		_alarm_snd = null


func finish_floor() -> void:
	playing = false
	player.frozen = true
	if floor_no < Game.LAST:
		Game.save.lantai = maxi(int(Game.save.lantai), floor_no + 1)
	elif floor_no > Game.LAST:
		Game.save.abyss = maxi(int(Game.save.abyss), floor_no - Game.LAST)
	Game.write_save()
	var keep := mini(3, player.hp + 1)
	var gen := _gen
	await hud.fade(true)
	if gen != _gen:
		hud.fade(false)
		return
	start(floor_no + 1)
	player.hp = keep
	hud.fade(false)


func catch_player(m: ModularMascot3D) -> void:
	if _busy or _safe > 0.0 or not playing:
		return
	_busy = true
	var gen := _gen
	player.frozen = true
	if carrying:  # kabel yang belum tersambung terlepas
		carrying = false
		_hand_cable.visible = false
		_floor_cable.tube(PackedVector3Array())
	Game.play("jumpscare", 2)
	# kepala maskot dibawa tepat ke depan mata
	var d := m.position - player.position
	d.y = 0
	d = d.normalized() if d.length() > 0.05 else player.aim()
	m._ceil = false
	m.lunging = true
	m.rotation = Vector3(0, atan2(d.x, d.z), 0)
	var s := clampf(m.size, 1.7, 2.6)
	m.parts.root.scale = Vector3.ONE * s
	m.position = player.position + d * (0.3 * s + 0.2)
	m.position.y = 1.6 - s * m.parts.head_y
	player.face_point(m.position + Vector3(0, s * m.parts.head_y, 0))
	player.shake = 1.3
	Game.record(int(m.data.id))
	hud.flash()
	await get_tree().create_timer(1.35, false).timeout
	if gen != _gen:
		return
	m.lunging = false
	m.parts.root.scale = Vector3.ONE * m.size
	player.hp -= 1
	player.shake = 0.0
	if player.hp <= 0:
		playing = false
		hud.show_dead(m.data.nama)
		return
	await hud.fade(true)
	if gen != _gen:
		hud.fade(false)
		return
	m.position = random_open()
	player.place(start_pos, player.rotation.y)
	for x in mascots:
		if x.position.distance_to(start_pos) < 12.0 or x == m:
			x.position = at(_open[_open.size() - 1 - randi() % (_open.size() / 3)])
		x._path.clear()
		x.state = "roam"
		x.stun = 0.0
		if x.data.ai == "Ceiling-Lurker":
			x._hang(true)
		elif x.data.ai == "Mimic":
			x._disguise(true)
	_stop_alarm()
	_safe = 4.0
	_busy = false
	player.frozen = false
	hud.fade(false)
	hud.toast("Kamu terbangun di lift. Sisa nyawa: %d" % player.hp)


func _process(dt: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	for l in _lamps:
		var e := 3.2
		if l.f and fmod(t + l.p, 4.0) < 0.7:
			e = 3.2 if sin(t * 40.0 + l.p) > 0.2 else 0.1
		if alarm > 0.0:
			e = 0.8 + 3.0 * absf(sin(t * 4.0))
		l.l.light_energy = e
	if not playing:
		return
	_safe = maxf(0.0, _safe - dt)
	if alarm > 0.0:
		alarm -= dt
		if alarm <= 0.0:
			_stop_alarm()
	if carrying:
		var c := cell(player.position)
		var i := _crumbs.find(c)
		if i >= 0:
			_crumbs.resize(i + 1)
		elif not solid_c(c):
			_crumbs.append(c)
		var pts := _crumb_points()
		_floor_cable.tube(pts)
		_hand_cable.visible = true
		_hand_cable.simulate(pts[pts.size() - 1], player.muzzle(), minf(dt, 0.04))
	var near := INF
	for m in mascots:
		if m.state != "hide":
			near = minf(near, m.position.distance_to(player.position))
	_heart -= dt
	if near < 10.0 and _heart <= 0.0:
		_heart = lerpf(0.75, 1.5, near / 10.0)
		Game.play("detak_jantung", lerpf(0, -14, near / 10.0), 1.15)
	if opened and not _busy and player.position.distance_to(exit_pos) < 1.3:
		finish_floor()
