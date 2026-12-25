class_name Player3D
extends CharacterBody3D
## Pemain orang pertama: Senter UV + Grab-Tool.

const RANGE := 18.0
var world: Node
var hud: Node
var uv_on := false
var battery := 100.0
var shock_cd := 0.0
var running := false
var frozen := true
var shake := 0.0
var hp := 3

var _pitch := 0.0
var _bob := 0.0
var _step := 0.0
var _fire_t := -1.0
var _fire_len := 0.0
var _fire_done := false
var _hit := {}
var _wire: Cable3D
var _claw: Node3D
var _tool: Node3D
var _torch: Node3D
@onready var cam: Camera3D = $Cam
@onready var uv: SpotLight3D = $Cam/SenterUV
@onready var lamp: SpotLight3D = $Cam/LampuKepala


func _ready() -> void:
	# sarung tangan dan lengan baju montir; warnanya sengaja sama dengan maskot (lihat lantai 55)
	var mat := MascotFactory.toy_material(Color("3d5a70"), Color("d8bf94"), Color("b5622c"), Color("8a5cff"), 0.5, 55)
	_torch = MascotFactory.piece("vm_senter", mat)
	_torch.position = Vector3(-0.27, -0.23, -0.42)
	_torch.rotation = Vector3(0.05, -0.12, 0)
	cam.add_child(_torch)
	_torch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tool = MascotFactory.piece("vm_grabtool", mat)
	_tool.position = Vector3(0.27, -0.23, -0.42)
	_tool.rotation = Vector3(0.05, 0.08, 0)
	cam.add_child(_tool)
	_tool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_claw = MascotFactory.piece("vm_capit", mat)
	_claw.top_level = true
	add_child(_claw)
	_claw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wire = Cable3D.new(Color(0.9, 0.45, 0.1), 0.35)
	_wire.radius = 0.01
	_wire.top_level = true
	add_child(_wire)


func eye() -> Vector3:
	return cam.global_position


func aim() -> Vector3:
	return -cam.global_basis.z


func muzzle() -> Vector3:
	return _tool.global_transform * Vector3(0, 0.01, -0.26)


func look(rel: Vector2) -> void:
	if frozen:
		return
	rotation.y -= rel.x * 0.0026 * float(Game.save.sens)
	_pitch = clampf(_pitch - rel.y * 0.0026 * float(Game.save.sens), -1.45, 1.45)


func place(pos: Vector3, yaw: float) -> void:
	position = pos + Vector3(0, 0.02, 0)
	rotation.y = yaw
	_pitch = 0.0
	velocity = Vector3.ZERO


func face_point(p: Vector3) -> void:
	var d := p - eye()
	rotation.y = atan2(-d.x, -d.z)
	_pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.0, 1.0)
	cam.rotation.x = _pitch


func toggle_uv() -> void:
	if frozen or (not uv_on and battery < 4.0):
		return
	uv_on = not uv_on
	Game.play("klik_senter", -4)


func prank() -> void:
	battery = maxf(0.0, battery - 35.0)
	uv_on = false
	shake = 0.5
	hud.toast("Bateraimu dijahili! -35%")


func _unhandled_input(e: InputEvent) -> void:
	if frozen or e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(e.relative)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			fire()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			toggle_uv()
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_F:
			toggle_uv()
		elif e.physical_keycode == KEY_E:
			fire()


func fire() -> void:
	if frozen or _fire_t >= 0.0:
		return
	var q := PhysicsRayQueryParameters3D.create(eye(), eye() + aim() * RANGE, 0b111, [get_rid()])
	q.collide_with_areas = true
	_hit = get_world_3d().direct_space_state.intersect_ray(q)
	if _hit.is_empty():
		_hit = {"position": eye() + aim() * RANGE}
	_fire_len = maxf(0.08, eye().distance_to(_hit.position) / 42.0)
	_fire_t = 0.0
	_fire_done = false
	Game.play("tembak_kabel", -5)


func _physics_process(dt: float) -> void:
	var mv := Vector2.ZERO
	if not frozen:
		var k := func(a: Key, b: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0
		mv = Vector2(k.call(KEY_D, KEY_RIGHT) - k.call(KEY_A, KEY_LEFT), k.call(KEY_S, KEY_DOWN) - k.call(KEY_W, KEY_UP))
		mv = (mv + hud.pad.move).limit_length(1.0)
		running = mv.length() > 0.3 and (Input.is_physical_key_pressed(KEY_SHIFT) or hud.pad.run)
	else:
		running = false
	var tgt := global_basis * Vector3(mv.x, 0, mv.y) * (5.4 if running else 3.1)
	velocity.x = move_toward(velocity.x, tgt.x, dt * 28.0)
	velocity.z = move_toward(velocity.z, tgt.z, dt * 28.0)
	velocity.y = velocity.y - 14.0 * dt if not is_on_floor() else 0.0
	if not frozen:
		move_and_slide()
	var sp := Vector2(velocity.x, velocity.z).length()
	_step += sp * dt
	_bob += sp * dt * 2.6
	if _step > 2.1:
		_step = 0.0
		Game.play("langkah_basah", -13 if not running else -8, randf_range(0.85, 1.15))


func _process(dt: float) -> void:
	shake = maxf(0.0, shake - dt)
	cam.rotation = Vector3(_pitch, 0, 0) + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * 0.05
	cam.position.y = 1.62 + sin(_bob) * 0.028
	_torch.position.y = -0.23 + sin(_bob * 0.5) * 0.008
	_tool.position.y = -0.23 + cos(_bob * 0.5) * 0.008
	_tool.position.z = lerpf(_tool.position.z, -0.42, dt * 9.0)
	battery = clampf(battery + dt * (-1.9 if uv_on else 3.2), 0.0, 100.0)
	if battery <= 0.0 and uv_on:
		uv_on = false
		Game.play("klik_senter", -4, 0.7)
	shock_cd = maxf(0.0, shock_cd - dt)
	uv.visible = uv_on
	uv.light_energy = 9.0 * (1.0 if battery > 18.0 or randf() > 0.25 else 0.25)
	lamp.light_energy = 0.75 if world.scaring() else (1.8 if uv_on else 4.2)
	RenderingServer.global_shader_parameter_set("uv_pos", uv.global_position)
	RenderingServer.global_shader_parameter_set("uv_dir", aim())
	RenderingServer.global_shader_parameter_set("uv_power", 1.0 if uv_on else 0.0)
	_animate_wire(dt)


func _animate_wire(dt: float) -> void:
	var m := muzzle()
	if _fire_t < 0.0:
		_wire.visible = false
		_claw.global_transform = Transform3D(cam.global_basis, m)
		return
	if _fire_t == 0.0:
		_tool.position.z = -0.34
		_wire.reset(m, m)
	_fire_t += dt
	var f := _fire_t / _fire_len
	if f >= 1.0 and not _fire_done:
		_fire_done = true
		if _hit.has("collider") and is_instance_valid(_hit.collider):
			world.grabbed(_hit.collider)
	if f >= 1.35:
		f = maxf(0.0, 1.0 - (f - 1.35))
		if f <= 0.0:
			_fire_t = -1.0
	var p: Vector3 = m.lerp(_hit.position, minf(f, 1.0))
	_claw.global_transform = Transform3D(cam.global_basis, p)
	_wire.visible = true
	_wire.simulate(m, p, dt)
