extends CanvasLayer
## Antarmuka monitor CRT pabrik: HUD, menu, tablet bestiary, layar cerita.

const AMBER := Color(0.98, 0.68, 0.26)
const DIM := Color(0.62, 0.47, 0.24)
const BG := Color(0.035, 0.045, 0.038, 0.97)
const PER := 40
const AI_TEXT := {"Stalker": "PENGUNTIT", "Freeze-on-UV": "BEKU KENA UV", "Mimic": "PENYAMAR", "Prankster": "TUKANG JAHIL",
	"Charger": "PENYERUDUK", "Ceiling-Lurker": "PENUNGGU PLAFON"}

var world: Node
var pad: Control
var _gauge: Control
var _panel: Control
var _black: ColorRect
var _flash: ColorRect
var _toast: Label
var _toast_t := 0.0
var _page := 0
var _filter := "semua"
var _view: SubViewport
var _model: ModularMascot3D
var _on_close := Callable()


func _ready() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Lucida Console", "Droid Sans Mono", "DejaVu Sans Mono", "monospace"])
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 20
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var b := StyleBoxFlat.new()
		b.bg_color = {"hover": Color(0.3, 0.2, 0.07), "pressed": Color(0.5, 0.33, 0.1)}.get(st, Color(0.09, 0.085, 0.06))
		b.draw_center = st != "focus"
		b.border_color = AMBER if st in ["hover", "focus"] else DIM.darkened(0.3)
		b.border_width_left = 5
		b.border_width_bottom = 1
		b.set_content_margin_all(10)
		b.content_margin_left = 18
		th.set_stylebox(st, "Button", b)
	th.set_color("font_color", "Button", AMBER)
	th.set_color("font_disabled_color", "Button", DIM.darkened(0.45))
	th.set_color("font_color", "Label", AMBER)
	_gauge = _full(Control.new())
	_gauge.theme = th
	_gauge.draw.connect(_draw_gauge)
	pad = preload("res://scripts/TouchPad.gd").new()
	pad.theme = th
	add_child(pad)
	pad.act.connect(_on_pad)
	_toast = Label.new()
	_toast.theme = th
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.position.y -= 150
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 8)
	add_child(_toast)
	_flash = _full(ColorRect.new())
	_flash.color = Color(1, 0.9, 0.8, 0)
	_black = _full(ColorRect.new())
	_black.color = Color(0, 0, 0, 0)
	_panel = _full(Control.new())
	_panel.theme = th
	var crt := _full(ColorRect.new())
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/crt.gdshader")
	crt.material = m
	Game.recorded.connect(func(id: int) -> void: toast("TERCATAT: %s  (%d/4096)" % [Game.monsters[id - 1].nama, Game.scanned.size()]))


func _full(c: Control) -> Control:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


# ---------- HUD dalam permainan ----------
func refresh() -> void:
	_gauge.queue_redraw()


func toast(s: String) -> void:
	_toast.text = s
	_toast_t = 3.2


func flash() -> void:
	_flash.color.a = 0.75
	create_tween().tween_property(_flash, "color:a", 0.0, 0.35)


func fade(out: bool) -> void:
	var t := create_tween()
	t.tween_property(_black, "color:a", 1.0 if out else 0.0, 0.5)
	await t.finished


func _process(dt: float) -> void:
	_toast_t -= dt
	_toast.modulate.a = clampf(_toast_t * 2.0, 0, 1)
	var open := _panel.get_child_count() > 0
	pad.visible = world.playing and not open
	_gauge.visible = pad.visible and not world.scaring()
	_gauge.queue_redraw()
	if _model and is_instance_valid(_model):
		_model.rotation.y += dt * 0.6


func _draw_gauge() -> void:
	if world == null or world.player == null:
		return
	var g := _gauge
	var f := g.get_theme_default_font()
	var p: Player3D = world.player
	var s := g.size
	var txt := func(x: float, y: float, t: String, sz := 18, c := AMBER) -> void:
		g.draw_string_outline(f, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 5, Color(0, 0, 0, 0.8))
		g.draw_string(f, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)
	txt.call(40, 52, floor_name(world.floor_no), 24)
	var o: Dictionary = world.objective()
	txt.call(40, 82, "%s  %d m" % [o.t, int(o.p.distance_to(p.position))], 17, DIM.lightened(0.25))
	# penunjuk arah tujuan
	var d: Vector3 = p.global_basis.inverse() * (o.p - p.position)
	var dir := Vector2(d.x, d.z).normalized()
	var c := Vector2(s.x / 2, 58)
	g.draw_arc(c, 24, 0, TAU, 28, DIM, 2)
	g.draw_colored_polygon(PackedVector2Array([c + dir * 21, c + dir.orthogonal() * 8 - dir * 6, c - dir.orthogonal() * 8 - dir * 6]), AMBER)
	# baterai UV, kapasitor, nyawa
	var y := s.y - 48.0 if not pad.shown else 112.0
	var low := p.battery < 20.0
	txt.call(40, y, "UV", 17)
	for i in 10:
		var on := p.battery > i * 10.0
		g.draw_rect(Rect2(72 + i * 13, y - 13, 10, 14), (Color(0.95, 0.25, 0.12) if low else Color(0.65, 0.45, 1.0)) if on else Color(0.15, 0.14, 0.12))
	txt.call(220, y, "SETRUM", 17)
	g.draw_rect(Rect2(294, y - 13, 80, 14), Color(0.15, 0.14, 0.12))
	g.draw_rect(Rect2(294, y - 13, 80 * (1.0 - p.shock_cd / 7.0), 14), AMBER)
	txt.call(394, y, "NYAWA", 17)
	for i in 3:
		g.draw_rect(Rect2(458 + i * 20, y - 14, 14, 16), Color(0.85, 0.16, 0.08) if i < p.hp else Color(0.15, 0.14, 0.12))
	var cnt := "BESTIARY %d/4096" % Game.scanned.size()
	txt.call(s.x - 40 - f.get_string_size(cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x, 50, cnt, 17)
	var x := s / 2.0
	g.draw_arc(x, 5, 0, TAU, 14, Color(AMBER, 0.8), 1.5)
	for m in world.mascots:  # bilah pindai
		if m.uv_hit and not Game.scanned.has(int(m.data.id)):
			g.draw_arc(x, 20, -PI / 2, -PI / 2 + TAU * minf(m.scan / 1.1, 1.0), 30, Color(0.4, 1.0, 0.7), 3)


func floor_name(n: int) -> String:
	return "LANTAI -%02d" % n if n <= Game.LAST else "ABYSS -%d" % (n - Game.LAST)


func _on_pad(n: String) -> void:
	match n:
		"TARIK": world.player.fire()
		"UV": world.player.toggle_uv()
		"TABLET": show_tablet()
		"JEDA": show_pause()


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			_back()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode in [KEY_TAB, KEY_B] and world.playing:
			if _panel.get_child_count() == 0:
				show_tablet()
			else:
				_back()
			get_viewport().set_input_as_handled()


func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()
	elif w == NOTIFICATION_APPLICATION_PAUSED and world and world.playing and _panel.get_child_count() == 0:
		show_pause()


func _back() -> void:
	if _panel.get_child_count() == 0:
		if world.playing:
			show_pause()
	elif _on_close.is_valid():
		_on_close.call()


# ---------- kerangka panel ----------
func _clear() -> void:
	for c in _panel.get_children():
		_panel.remove_child(c)
		c.queue_free()
	_view = null
	_model = null
	_on_close = Callable()


func _open(shade := 1.0) -> Control:
	_clear()
	pad.release()
	get_tree().paused = world.playing
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := ColorRect.new()
	bg.color = Color(BG, BG.a * shade)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(bg)
	return bg


func _close() -> void:
	_clear()
	get_tree().paused = false
	if not Game.mobile and not pad.shown:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _box(parent: Control, r: Rect2, gap := 10) -> VBoxContainer:
	# r dalam pecahan layar
	var v := VBoxContainer.new()
	parent.add_child(v)
	v.anchor_left = r.position.x
	v.anchor_top = r.position.y
	v.anchor_right = r.end.x
	v.anchor_bottom = r.end.y
	v.add_theme_constant_override("separation", gap)
	return v


func _label(p: Node, t: String, sz := 20, c := AMBER) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(l)
	return l


func _btn(p: Node, t: String, f: Callable, off := false) -> Button:
	var b := Button.new()
	b.text = t
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.disabled = off
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void:
		Game.play("klik_senter", -8)
		f.call())
	p.add_child(b)
	return b


# ---------- layar ----------
func show_menu() -> void:
	world.playing = false
	world.player.frozen = true
	var bg := _open(0.55)
	var v := _box(bg, Rect2(0.07, 0.1, 0.42, 0.85))
	_label(v, "PABRIK CERIA ABADI", 44)
	_label(v, "SUB-LEVEL 77", 28, Color(0.85, 0.2, 0.1))
	_label(v, "Sif malam. 4.096 rekan kerja. Semuanya tersenyum.", 17, DIM.lightened(0.2))
	var n := int(Game.save.lantai)
	_btn(v, "MULAI KERJA" if n == 1 else "LANJUT KE LANTAI -%02d" % n, func() -> void: _go(n))
	_btn(v, "PILIH LANTAI", show_floors)
	_btn(v, "ABYSS  (rekor -%d)" % Game.save.abyss if _done() else "ABYSS  (selesaikan lantai 77)", func() -> void: _go(Game.LAST + 1), not _done())
	_btn(v, "BESTIARY  %d/4096" % Game.scanned.size(), show_tablet)
	_btn(v, "PENGATURAN & CARA MAIN", show_options)
	if not Game.mobile:
		_btn(v, "KELUAR", func() -> void: Game.quit())
	var o := _box(bg, Rect2(0.52, 0.08, 0.44, 0.88))
	_preview(o, Game.monsters[0])


func _done() -> bool:
	return Game.save.akhir_a or Game.save.akhir_b


func _go(n: int) -> void:
	_close()
	world.start(n)


func show_floors() -> void:
	var bg := _open()
	_on_close = show_menu
	var v := _box(bg, Rect2(0.06, 0.08, 0.88, 0.86))
	_label(v, "PILIH LANTAI", 28)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var g := GridContainer.new()
	g.columns = 11
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(g)
	for i in range(1, Game.LAST + 1):
		_btn(g, "%02d" % i, func() -> void: _go(i), i > int(Game.save.lantai)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn(v, "KEMBALI", show_menu)


func show_options() -> void:
	var from_game: bool = world.playing
	var bg := _open()
	var back: Callable = show_pause if from_game else show_menu
	_on_close = func() -> void:
		Game.write_save()
		back.call()
	var v := _box(bg, Rect2(0.08, 0.07, 0.84, 0.88))
	_label(v, "PENGATURAN", 28)
	for it in [["Kepekaan pandangan", "sens", 0.3, 2.5], ["Volume suara", "suara", 0.0, 1.0]]:
		_label(v, it[0], 18)
		var s := HSlider.new()
		s.min_value = it[2]
		s.max_value = it[3]
		s.step = 0.05
		s.value = Game.save[it[1]]
		s.custom_minimum_size = Vector2(420, 34)
		s.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var key: String = it[1]
		s.value_changed.connect(func(x: float) -> void:
			Game.save[key] = x
			if key == "suara":
				Game.set_volume(x))
		v.add_child(s)
	_label(v, "CARA MAIN", 24)
	_label(v, "PC: WASD gerak, mouse melihat, klik kiri atau E menembak Grab-Tool, klik kanan atau F Senter UV, Shift lari, Tab tablet, Esc jeda.\nHP: jempol kiri bergerak, geser kanan melihat, tombol di kanan untuk aksi.", 17)
	_label(v, "1. Tarik semua tuas. Mulai lantai 3 ikuti urutan simbol cat yang hanya tampak oleh Senter UV.\n2. Tembak generator untuk mengambil kabel, bawa ke soket di samping lift, lalu setrum panelnya.\n3. Tahan Senter UV pada maskot untuk mencatatnya. Tembak maskot untuk menyetrumnya beberapa detik.", 17)
	_btn(v, "SIMPAN & KEMBALI", _on_close)


func show_pause() -> void:
	var bg := _open(0.85)
	_on_close = _close
	var v := _box(bg, Rect2(0.32, 0.22, 0.36, 0.6))
	_label(v, "ISTIRAHAT SEBENTAR", 28)
	_btn(v, "LANJUT", _close)
	_btn(v, "TABLET BESTIARY", show_tablet)
	_btn(v, "PENGATURAN & CARA MAIN", show_options)
	_btn(v, "ULANGI LANTAI", func() -> void: _go(world.floor_no))
	_btn(v, "MENU UTAMA", func() -> void:
		_close()
		show_menu())


func _typed(bg: Control, title: String, sub: String, text: String) -> VBoxContainer:
	var v := _box(bg, Rect2(0.14, 0.18, 0.72, 0.7), 16)
	_label(v, sub, 18, Color(0.85, 0.2, 0.1))
	_label(v, title, 36)
	var l := _label(v, text, 23, AMBER.lightened(0.15))
	l.visible_ratio = 0.0
	l.create_tween().tween_property(l, "visible_ratio", 1.0, minf(4.0, text.length() * 0.018))
	return v


func show_log(done: Callable) -> void:
	var n: int = world.floor_no
	var title := "TANPA DASAR"
	var text: String = Game.story.abyss[n % Game.story.abyss.size()]
	var sub := floor_name(n)
	if n <= Game.LAST:
		title = Game.story.lantai[n - 1][0]
		text = Game.story.lantai[n - 1][1]
		sub += "  /  " + String(Game.story.babak[world.act()])
	var v := _typed(_open(), title, sub, text)
	if n % 5 == 0:
		_label(v, "Peringatan: listrik penerangan padam di lantai ini.", 17, DIM.lightened(0.2))
	_on_close = func() -> void:
		_close()
		done.call()
	_btn(v, "BUKA PINTU LIFT", _on_close)


func show_dead(who: String) -> void:
	var v := _typed(_open(), "KARTU ABSEN DILUBANGI", floor_name(world.floor_no), "%s mengantarmu kembali ke lift. Ia tidak tampak senang. Ia tampak lega." % who)
	_btn(v, "COBA LAGI", func() -> void: _go(world.floor_no))
	_btn(v, "MENU UTAMA", show_menu)


func show_choice() -> void:
	var v := _typed(_open(), "SAKELAR UTAMA", floor_name(Game.LAST), "Satu sakelar. Dua posisi. Radio menahan napas. Si Otan juga.")
	_btn(v, "MATIKAN PABRIK", func() -> void: _ending("padam", "akhir_a"))
	_btn(v, "BIARKAN MENYALA", func() -> void: _ending("nyala", "akhir_b"))


func _ending(k: String, flag: String) -> void:
	Game.save[flag] = true
	Game.write_save()
	Game.play("lift_tua" if k == "padam" else "tawa_lucu")
	var v := _typed(_open(), "GELAP TOTAL" if k == "padam" else "SIF MALAM ABADI", "TAMAT", "\n\n".join(PackedStringArray(Game.story.akhir[k])))
	_btn(v, "TURUN KE ABYSS", func() -> void: _go(Game.LAST + 1))
	_btn(v, "MENU UTAMA", show_menu)


# ---------- tablet bestiary ----------
func _list() -> Array:
	match _filter:
		"semua":
			return Game.monsters
		"tercatat":
			return Game.monsters.filter(func(m: Dictionary) -> bool: return Game.scanned.has(int(m.id)))
	return Game.monsters.filter(func(m: Dictionary) -> bool: return m.tipe == _filter)


func show_tablet() -> void:
	var from_game: bool = world.playing
	var bg := _open()
	_on_close = _close if from_game else show_menu
	var items := _list()
	var pages := maxi(1, ceili(items.size() / float(PER)))
	_page = clampi(_page, 0, pages - 1)
	var v := _box(bg, Rect2(0.04, 0.05, 0.56, 0.9), 8)
	_label(v, "BESTIARY  %d/4096" % Game.scanned.size(), 26)
	var tabs := HBoxContainer.new()
	v.add_child(tabs)
	for f in ["semua", "tercatat", "seram", "lucu", "unik"]:
		var b := _btn(tabs, f.to_upper(), func() -> void:
			_filter = f
			_page = 0
			show_tablet())
		if f == _filter:
			b.add_theme_color_override("font_color", Color(1, 0.95, 0.8))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var g := GridContainer.new()
	g.columns = 2
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(g)
	var side := _box(bg, Rect2(0.63, 0.05, 0.33, 0.9), 8)
	var pick := func(m: Dictionary) -> void: _detail(side, m)
	for m in items.slice(_page * PER, (_page + 1) * PER):
		var known: bool = Game.scanned.has(int(m.id))
		var b := _btn(g, "%04d %s" % [int(m.id), m.nama if known else "- - -"], pick.bind(m), not known)
		b.add_theme_font_size_override("font_size", 16)
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if items.is_empty():
		_label(g, "Belum ada. Sorot maskot dengan Senter UV.", 17)
	var nav := HBoxContainer.new()
	v.add_child(nav)
	for st in [["<<", -10], ["<", -1], [">", 1], [">>", 10]]:
		_btn(nav, st[0], func() -> void:
			_page = clampi(_page + int(st[1]), 0, pages - 1)
			show_tablet())
	_label(nav, "%d/%d" % [_page + 1, pages], 18).autowrap_mode = TextServer.AUTOWRAP_OFF
	_btn(nav, "TUTUP", _on_close)
	for m in items.slice(_page * PER, (_page + 1) * PER):
		if Game.scanned.has(int(m.id)):
			_detail(side, m)
			return
	_label(side, "Data maskot terkunci.\n\nTahan Senter UV pada maskot sampai lingkaran hijau penuh untuk membuka catatannya.", 18, DIM.lightened(0.2))


func _detail(side: VBoxContainer, m: Dictionary) -> void:
	for c in side.get_children():
		side.remove_child(c)
		c.queue_free()
	_preview(side, m)
	_label(side, m.nama, 26)
	_label(side, "%s / %s / %.1f m / %s" % [String(m.tipe).to_upper(), AI_TEXT[m.ai], float(m.ukuran), "ABYSS" if m.lantai is String else "LANTAI -%02d" % int(m.lantai)], 15, Color(0.85, 0.3, 0.15))
	_label(side, m.lore, 17, AMBER.lightened(0.15))


func _preview(parent: Control, m: Dictionary) -> void:
	var c := SubViewportContainer.new()
	c.stretch = true
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(c)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_2X
	c.add_child(_view)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.62, -1.95)
	cam.rotation = Vector3(-0.05, PI, 0)
	cam.fov = 38
	_view.add_child(cam)
	for l in [[Vector3(1.2, 1.7, -1.6), Color(1, 0.9, 0.75), 6.0], [Vector3(-1.5, 0.8, 0.9), Color(0.45, 0.3, 1.0), 4.0]]:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.light_color = l[1]
		o.light_energy = l[2]
		o.omni_range = 5
		_view.add_child(o)
	_model = world.MASCOT.instantiate()
	_view.add_child(_model)
	_model.setup(m)
	_model.scale = Vector3.ONE / _model.size
	_model.rotation.y = -0.35
