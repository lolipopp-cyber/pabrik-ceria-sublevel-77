extends SceneTree
## xvfb-run godot --path . --script tools/render_icon.gd   lalu jalankan prepare_3d_assets.py
## Memotret Si Otan dari model game untuk semua ikon.
const BG := Color("c4472b")
var v: SubViewport
var cam: Camera3D

func _initialize() -> void:
	run()

func shot(n: String, s: int, pos: Vector3, look: Vector3, fov: float, clear: bool) -> void:
	v.size = Vector2i(s, s) * 2
	v.transparent_bg = clear
	cam.position = pos
	cam.look_at_from_position(pos, look)
	cam.fov = fov
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var im := v.get_texture().get_image()
	im.resize(s, s, Image.INTERPOLATE_LANCZOS)
	im.save_png("res://assets/%s.png" % n)

func run() -> void:
	await process_frame
	v = SubViewport.new()
	v.own_world_3d = true
	v.msaa_3d = Viewport.MSAA_4X
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = BG
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.9, 0.55, 0.45)
	we.environment.ambient_light_energy = 0.35
	v.add_child(we)
	for l in [[Vector3(-0.75, PI + 0.75, 0), Color(1, 0.94, 0.82), 1.7], [Vector3(0.35, -0.7, 0), Color(1, 0.5, 0.3), 1.2]]:
		var d := DirectionalLight3D.new()
		d.rotation = l[0]
		d.light_color = l[1]
		d.light_energy = l[2]
		v.add_child(d)
	cam = Camera3D.new()
	v.add_child(cam)
	var g: Node = root.get_node("Game")
	var p: Dictionary = load("res://scripts/MascotFactory.gd").build(g.monsters[0])
	v.add_child(p.root)
	p.head.rotation = Vector3(0.05, 0.22, -0.16)
	p.jaw.rotation.x = -0.5
	p.arm1.rotation = Vector3(2.55, 0, 0.35)
	var h: float = p.head_y
	await shot("icon_1024", 1024, Vector3(-0.12, h - 0.1, -2.3), Vector3(0.0, h - 0.045, 0), 17.5, false)
	await shot("icon_small", 256, Vector3(-0.05, h - 0.06, -2.3), Vector3(0.0, h - 0.0, 0), 11.5, false)
	await shot("icon_fg", 432, Vector3(-0.12, h - 0.1, -2.3), Vector3(0.0, h - 0.02, 0), 22.0, true)
	var bg := Image.create(432, 432, false, Image.FORMAT_RGB8)
	bg.fill(BG)
	bg.save_png("res://assets/icon_bg.png")
	quit()
