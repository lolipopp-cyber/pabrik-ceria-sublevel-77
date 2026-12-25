extends SceneTree
## godot --headless --fixed-fps 30 --path . --script res://tests/smoke.gd -- rakit|main|A-B
## Merakit 4.096 monster lalu menamatkan setiap lantai lewat Grab-Tool sungguhan.
var w: Node
var bad := 0
var G: Node

func _initialize() -> void:
	run()

func check(ok: bool, msg: String) -> void:
	if not ok:
		bad += 1
		print("GAGAL: ", msg)

func wait(n: int) -> void:
	for i in n:
		await physics_frame

func shoot(dev: Node3D, tag: String) -> void:
	var c: Vector2i = w.cell(dev.global_position + dev.global_basis.z * 0.5)
	var p = w.player
	p.place(w.at(c), 0)
	p._fire_t = -1.0
	await wait(2)
	p.face_point(dev.global_transform * Vector3(0, 0, 0.2))
	await wait(1)
	p.fire()
	check(p._hit.get("collider") == dev, "%s: tembakan tidak kena %s" % [tag, dev.get_meta("jenis")])
	await wait(12)

func run() -> void:
	await process_frame
	G = root.get_node("Game")
	var fac = load("res://scripts/MascotFactory.gd")
	var arg: String = OS.get_cmdline_user_args()[0]
	if arg == "rakit":
		build_all(fac)
		await finish()
		return
	w = load("res://scenes/World3D.tscn").instantiate()
	root.add_child(w)
	await wait(3)
	if arg == "main":
		await misc()
	else:
		await floors(int(arg.get_slice("-", 0)), int(arg.get_slice("-", 1)))
	w.queue_free()
	await wait(3)
	finish()

func finish() -> void:
	print("SELESAI, kegagalan: ", bad)
	for c in G.get_children():
		c.queue_free()
	await create_timer(0.3).timeout
	quit(1 if bad else 0)

func build_all(fac) -> void:
	var t0 := Time.get_ticks_usec()
	var maxv := 0
	for m in G.monsters:
		var r: Dictionary = fac.build(m)
		if int(m.id) % 40 == 0:
			var vs := 0
			for q in r.root.find_children("*", "MeshInstance3D", true, false):
				vs += q.mesh.surface_get_array_len(0)
			maxv = maxi(maxv, vs)
		check(r.root.find_children("*", "MeshInstance3D", true, false).all(func(q): return q.mesh != null), "mesh kosong %s" % m.nama)
		r.root.free()
	print("4096 dirakit: %.2f ms/monster, vertex maks %d" % [(Time.get_ticks_usec() - t0) / 4096000.0, maxv])

func floors(a: int, b: int) -> void:
	var ais := {}
	for n in range(a, b + 1):
		w.start(n)
		await wait(2)
		check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "L%d node yatim" % n)
		w.hud._on_close.call()
		w._safe = 99999.0
		check(w.playing and not w.player.frozen, "lantai %d tidak mulai" % n)
		for m in w.mascots:
			ais[m.data.ai] = true
			check(not w.is_solid(m.position), "monster di tembok")
			check(w.is_solid(m.position) or not w.path(m.position, w.start_pos).is_empty(), "jalur putus")
		var dev := {"tuas": {}}
		for s in w._level.get_children():
			if s.has_meta("jenis"):
				if s.get_meta("jenis") == "tuas": dev.tuas[w.levers[s.get_meta("idx")].sym] = s
				else: dev[s.get_meta("jenis")] = s
		if n == 3:
			await shoot(dev.tuas[w.order[2]], "salah")
			check(w.alarm > 0 and w.pulled.is_empty(), "alarm urutan salah")
		for sym in w.order.duplicate():
			await shoot(dev.tuas[sym], "L%d" % n)
		check(w.pulled.size() == w.levers.size(), "L%d tuas" % n)
		await shoot(dev.sumber, "L%d" % n)
		check(w.carrying, "L%d kabel" % n)
		await shoot(dev.soket, "L%d" % n)
		check(w.powered, "L%d daya" % n)
		await shoot(dev.panel, "L%d" % n)
		if n == 77:
			check(w.hud._panel.get_child_count() > 0, "pilihan akhir")
			w.hud._ending("nyala", "akhir_b")
			continue
		check(w.opened, "L%d lift" % n)
		w.player.place(w.exit_pos, 0)
		for i in 200:
			if w.floor_no != n: break
			await wait(1)
		check(w.floor_no == n + 1, "L%d tidak lanjut" % n)
	print("AI terlihat: ", ais.keys())

func misc() -> void:
	# tangkapan, setrum, pindai, layar UI
	w.start(5)
	w.hud._on_close.call()
	w._safe = 0.0
	var m = w.mascots[0]
	m.position = w.start_pos + Vector3(1, 0, 0)
	m.shock()
	check(m.stun > 0, "setrum")
	w.catch_player(m)
	await wait(200)
	check(w.player.hp == 2 and not w.player.frozen, "bangkit setelah tertangkap hp=%d" % w.player.hp)
	G.record(4096)
	for f in ["show_tablet", "show_options", "show_pause", "show_floors", "show_menu", "show_choice"]:
		w.hud.call(f)
		await process_frame
	w.hud._close()
	w.start(6)
	w.hud._on_close.call()
	w._safe = 99999.0
	await wait(4)
	var pd = w.hud.pad
	var tap := func(i: int, pos: Vector2, on: bool) -> void:
		var e := InputEventScreenTouch.new()
		e.index = i
		e.position = pos
		e.pressed = on
		root.push_input(e, true)
	tap.call(0, Vector2(200, pd.size.y - 200), true)
	var dr := InputEventScreenDrag.new()
	dr.index = 0
	dr.position = Vector2(200, pd.size.y - 300)
	root.push_input(dr, true)
	check(pd.move.y < -0.9, "stik sentuh %s" % pd.move)
	var yaw: float = w.player.rotation.y
	tap.call(1, Vector2(pd.size.x * 0.6, 300), true)
	dr = InputEventScreenDrag.new()
	dr.index = 1
	dr.position = Vector2(pd.size.x * 0.65, 300)
	dr.relative = Vector2(60, 0)
	root.push_input(dr, true)
	check(absf(w.player.rotation.y - yaw) > 0.1, "geser lihat")
	tap.call(2, pd.buttons()["UV"][0], true)
	check(w.player.uv_on, "tombol UV")
	tap.call(3, pd.buttons()["TARIK"][0], true)
	check(w.player._fire_t >= 0.0, "tombol TARIK")
	for i in 4: tap.call(i, Vector2.ZERO, false)
	check(pd.move == Vector2.ZERO, "stik lepas")
	for i in 3:  # maskot bergerak bebas 20 detik per lantai, pemain diam dengan UV
		w.start([12, 40, 78][i])
		w.hud._on_close.call()
		w.player.uv_on = true
		await wait(600)
	check(FileAccess.file_exists("user://pabrik77_save.json"), "simpanan")
