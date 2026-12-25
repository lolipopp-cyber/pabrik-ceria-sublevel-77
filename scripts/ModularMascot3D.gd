class_name ModularMascot3D
extends Node3D
## Scene universal untuk 4.096 monster: rakitan visual + 6 tipe AI.

var data := {}
var world: Node = null  # null = mode pratinjau (bestiary)
var size := 1.0
var parts := {}
var state := "roam"
var timer := 0.0
var scan := 0.0
var stun := 0.0
var uv_hit := false
var watched := false
var sees := false
var lunging := false  # sedang jumpscare

var _t := 0.0
var _anim := 0.0
var _speed := 0.0
var _path := PackedVector3Array()
var _repath := 0.0
var _sense := 0.0
var _voice := 4.0
var _rush := Vector3.ZERO
var _crate: Node3D = null
var _ceil := false
@onready var area: Area3D = $Area3D


func setup(d: Dictionary, w: Node = null) -> void:
	data = d
	world = w
	size = float(d.ukuran)
	parts = MascotFactory.build(d)
	add_child(parts.root)
	parts.root.scale = Vector3.ONE * size
	_t = float(int(d.id) % 100)
	_voice = randf_range(3, 9)
	var cap := CapsuleShape3D.new()
	cap.radius = maxf(0.4, size * 0.22)
	cap.height = maxf(size, cap.radius * 2.0)
	$Area3D/CollisionShape3D.shape = cap
	$Area3D/CollisionShape3D.position.y = size * 0.5
	if world == null:
		$Area3D.monitorable = false
		return
	match String(d.ai):
		"Mimic":
			_disguise(true)
		"Ceiling-Lurker":
			_hang(true)


func _hang(on: bool) -> void:
	_ceil = on
	state = "hide" if on else "chase"
	position.y = world.wall_h - 0.05 if on else 0.0
	rotation.z = PI if on else 0.0


func _disguise(on: bool) -> void:
	state = "hide" if on else "chase"
	parts.root.visible = not on
	if on and _crate == null:
		_crate = world.make_crate()
		add_child(_crate)
	if _crate:
		_crate.visible = on


func shock() -> void:
	stun = 4.5
	if _ceil:
		_hang(false)
	if state == "hide":
		_disguise(false)
	if state == "rush" or state == "windup":
		state = "roam"
	Game.play_at("sengatan", global_position)


func _process(dt: float) -> void:
	_t += dt
	if world == null:
		_animate(dt, 0.0, false)
		return
	if lunging:
		_animate(dt, 0.0, false)
		parts.jaw.rotation.x = -0.75 - 0.12 * sin(_t * 38.0)
		parts.head.rotation = Vector3(0.08, 0.05 * sin(_t * 31.0), 0.16 + 0.07 * sin(_t * 23.0))
		return
	_sense -= dt
	if _sense <= 0.0:
		_sense = 0.12
		_look()
	if uv_hit:
		scan += dt
		if scan > 1.1:
			Game.record(int(data.id))
	if stun > 0.0:
		stun -= dt
		_animate(dt, 0.0, true)
		return
	timer -= dt
	_speed = 0.0
	_think(dt)
	_animate(dt, _speed, false)
	_voice -= dt
	if _voice <= 0.0 and state != "hide":
		_voice = randf_range(7, 16)
		var snd := "tawa_lucu" if data.tipe == "lucu" else ("tawa_seram" if randf() < 0.5 else "geram")
		Game.play_at(snd, global_position, clampf(1.5 - size * 0.13, 0.6, 1.4))


func _look() -> void:
	var pl: Player3D = world.player
	var mid := global_position + Vector3(0, (-size if _ceil else size) * 0.6, 0)
	var to := mid - pl.eye()
	var dist := to.length()
	sees = dist < 26.0 and world.clear_line(pl.eye(), mid)
	var dot := to.normalized().dot(pl.aim())
	watched = sees and dot > 0.72
	uv_hit = sees and pl.uv_on and dist < 15.0 and dot > (0.9 if dist > 3.0 else 0.75)


func _think(dt: float) -> void:
	var pl: Player3D = world.player
	var flat := Vector3(pl.position.x - position.x, 0, pl.position.z - position.z)
	var dist := flat.length()
	var spd: float = 1.7 + minf(world.floor_no, 90) * 0.016
	if world.alarm > 0.0:
		spd *= 1.35
	match String(data.ai):
		"Stalker":
			if watched:
				_face(flat, dt)
				_speed = 0.0
			else:
				_go(pl.position, spd * 1.05, dt)
		"Freeze-on-UV":
			if uv_hit:
				return
			_hunt(dist, spd * 1.15, dt)
		"Mimic":
			if state == "hide":
				if dist < 2.6 + size * 0.15 or scan > 0.6:
					_disguise(false)
					timer = 9.0
					stun = 0.7
					Game.play_at("geram", global_position)
				return
			_go(pl.position, spd * 1.2, dt)
			if timer < 0.0 and not watched and dist > 5.0:
				scan = 0.0
				_disguise(true)
		"Prankster":
			if state == "flee":
				_wander(spd * 1.9, dt)
				if timer < 0.0:
					state = "roam"
				return
			_go(pl.position, spd * 1.45, dt)
			if dist < 1.3 + size * 0.15:
				state = "flee"
				timer = 9.0
				_path.clear()
				pl.prank()
				Game.play_at("tawa_lucu", global_position, 1.1)
			return
		"Charger":
			match state:
				"windup":
					_face(flat, dt * 2.0)
					parts.body.rotation.x = -0.35
					if timer < 0.0:
						state = "rush"
						timer = 2.6
						_rush = flat.normalized()
				"rush":
					_speed = spd * 4.2
					var nxt := position + _rush * _speed * dt
					parts.body.rotation.x = -0.5
					if timer < 0.0 or world.is_solid(nxt + _rush * 0.6):
						state = "roam"
						stun = 2.2
						parts.body.rotation.x = 0.0
						Game.play_at("tuas", global_position, 0.6)
						return
					position = nxt
				_:
					parts.body.rotation.x = 0.0
					if sees and dist < 14.0:
						state = "windup"
						timer = 1.25
						Game.play_at("geram", global_position, 1.3)
					else:
						_hunt(dist, spd * 0.9, dt)
		"Ceiling-Lurker":
			if _ceil:
				if uv_hit:
					_wander(spd * 1.6, dt)
					timer = 1.0
				elif dist > 0.7:
					_go(pl.position, spd * 0.95, dt)
					timer = 0.8
				elif timer < 0.0:
					_hang(false)
					timer = 7.0
					stun = 0.35
					Game.play_at("geram", global_position, 0.8)
				return
			_hunt(dist, spd, dt)
			if timer < 0.0 and not watched:
				_hang(true)
	if dist < 0.75 + size * 0.14 and sees:
		world.catch_player(self)


func _hunt(dist: float, spd: float, dt: float) -> void:
	# kejar bila melihat, mendengar lari, atau alarm; selain itu berkeliling
	if sees or world.alarm > 0.0 or dist < (13.0 if world.player.running else 6.0):
		timer = maxf(timer, 5.0)
		state = "chase"
	elif timer < 0.0:
		state = "roam"
	if state == "chase":
		_go(world.player.position, spd, dt)
	else:
		_wander(spd * 0.6, dt)


func _wander(spd: float, dt: float) -> void:
	if _path.is_empty():
		_path = world.path(position, world.random_open())
	_follow(spd, dt)


func _go(target: Vector3, spd: float, dt: float) -> void:
	_repath -= dt
	if _repath <= 0.0:
		_repath = 0.45
		_path = world.path(position, target)
	_follow(spd, dt)


func _follow(spd: float, dt: float) -> void:
	if _path.is_empty():
		return
	var d := _path[0] - position
	d.y = 0.0
	if d.length() < 0.25:
		_path.remove_at(0)
		return
	_speed = spd
	position += d.normalized() * minf(spd * dt, d.length())
	_face(d, dt)


func _face(d: Vector3, dt: float) -> void:
	if d.length_squared() > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), minf(1.0, dt * 7.0))


func _animate(dt: float, spd: float, shocked: bool) -> void:
	_anim += dt * (spd * 3.2 / sqrt(maxf(size, 0.5)))
	var sw := sin(_anim) * minf(spd * 0.3, 0.75)
	for s in [-1, 1]:
		parts["leg%d" % s].rotation.x = sw * s
		parts["arm%d" % s].rotation = Vector3(-sw * s * 0.8 + (0.0 if spd < 2.6 else 1.1), 0, s * (0.05 + 0.04 * sin(_t * 1.7)))
	parts.body.position.y = parts.base_y + absf(sin(_anim)) * 0.018 + sin(_t * 1.4) * 0.004
	var hd: Node3D = parts.head
	hd.rotation = Vector3(0, sin(_t * 0.5) * 0.12, sin(_t * 0.7) * 0.1)
	if fmod(_t, 5.3) < 0.18 or shocked:  # kedutan mekanis
		hd.rotation += Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), randf_range(-0.35, 0.35))
	var gape := 0.16 + 0.1 * absf(sin(_t * (1.1 + spd * 1.6)))
	if state in ["chase", "rush", "windup"]:
		gape += 0.22
	parts.jaw.rotation.x = -gape
	parts.mat.set_shader_parameter("hurt", randf() if shocked else 0.0)
