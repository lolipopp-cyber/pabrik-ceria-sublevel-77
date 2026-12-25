extends Node
## Autoload: data, simpanan otomatis, dan audio.

signal recorded(id: int)
const SAVE := "user://pabrik77_save.json"
const LAST := 77
const TYPES: Array[String] = ["seram", "lucu", "unik"]

var monsters: Array = []
var by_floor := {}
var story := {}
var save := {"lantai": 1, "abyss": 0, "pindai": [], "sens": 1.0, "suara": 0.9, "akhir_a": false, "akhir_b": false}
var scanned := {}
var mobile := false
var _snd := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	mobile = OS.has_feature("mobile")
	monsters = _json("res://data/monsters_4000.json", [])
	story = _json("res://data/story_77_floors.json", {})
	for m in monsters:
		var k: int = 78 if m.lantai is String else int(m.lantai)
		if not by_floor.has(k):
			by_floor[k] = []
		by_floor[k].append(m)
	for n in ["langkah_basah", "dengung_pabrik", "klik_senter", "tembak_kabel", "sengatan", "lift_tua", "tawa_lucu",
			"tawa_seram", "detak_jantung", "jumpscare", "alarm", "tuas", "geram", "pindai"]:
		_snd[n] = load("res://assets/audio/%s.wav" % n)
	for n in ["dengung_pabrik", "alarm"]:
		var w: AudioStreamWAV = _snd[n]
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = int(w.get_length() * w.mix_rate)
	_load_save()
	set_volume(save.suara)


func _json(path: String, fallback: Variant) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return fallback
	var r: Variant = JSON.parse_string(f.get_as_text())
	return r if typeof(r) == typeof(fallback) else fallback


func _load_save() -> void:
	if not FileAccess.file_exists(SAVE):
		return
	var d: Dictionary = _json(SAVE, {})
	for k in d:
		if save.has(k) and (typeof(save[k]) == typeof(d[k]) or (save[k] is int and d[k] is float)):
			save[k] = d[k]
	save.lantai = clampi(int(save.lantai), 1, LAST)
	save.abyss = maxi(0, int(save.abyss))
	for id in save.pindai:
		scanned[int(id)] = true


func write_save() -> void:
	save.pindai = scanned.keys()
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save))


func record(id: int) -> void:
	if scanned.has(id):
		return
	scanned[id] = true
	write_save()
	play("pindai")
	recorded.emit(id)


func set_volume(v: float) -> void:
	save.suara = clampf(v, 0, 1)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(save.suara, 0.0001)))


func play(n: String, vol := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _snd[n]
	p.volume_db = vol
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p


func play_at(n: String, pos: Vector3, pitch := 1.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = _snd[n]
	p.pitch_scale = pitch
	p.unit_size = 5.0
	p.max_distance = 32.0
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_CLOSE_REQUEST:
		quit()


## Hentikan audio lebih dulu agar server suara sempat melepas streamnya.
func quit() -> void:
	write_save()
	for c in get_children():
		c.queue_free()
	await get_tree().create_timer(0.15).timeout
	get_tree().quit()
