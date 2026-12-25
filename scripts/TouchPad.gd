extends Control
## Kontrol dua jempol: kiri = stik gerak, kanan = lihat + tombol aksi.

signal act(name: String)
const R := 92.0
var move := Vector2.ZERO
var run := false
var shown := false
var _stick := -1
var _look := -1
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO
var _held := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shown = Game.mobile


func buttons() -> Dictionary:
	var s := size
	return {
		"TARIK": [Vector2(s.x - 120, s.y - 130), 66.0],
		"UV": [Vector2(s.x - 270, s.y - 95), 50.0],
		"LARI": [Vector2(s.x - 110, s.y - 280), 44.0],
		"TABLET": [Vector2(s.x - 70, 150), 40.0],
		"JEDA": [Vector2(s.x - 165, 150), 40.0],
	}


func release() -> void:
	_stick = -1
	_look = -1
	move = Vector2.ZERO
	run = false
	_held.clear()
	queue_redraw()


func _input(e: InputEvent) -> void:
	if not (e is InputEventScreenTouch or e is InputEventScreenDrag):
		return
	if not shown:
		shown = true
	if not is_visible_in_tree():
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			var b := buttons()
			for n in b:
				if e.position.distance_to(b[n][0]) < b[n][1] * 1.15:
					_held[e.index] = n
					if n == "LARI":
						run = not run
					else:
						act.emit(n)
					queue_redraw()
					return
			if e.position.x < size.x * 0.45 and _stick < 0:
				_stick = e.index
				_origin = e.position
				_knob = e.position
			elif _look < 0:
				_look = e.index
		else:
			_held.erase(e.index)
			if e.index == _stick:
				_stick = -1
				move = Vector2.ZERO
				run = false
			if e.index == _look:
				_look = -1
	else:
		if e.index == _stick:
			var d: Vector2 = (e.position - _origin).limit_length(R)
			_knob = _origin + d
			move = d / R if d.length() > R * 0.12 else Vector2.ZERO
		elif e.index == _look:
			get_parent().world.player.look(e.relative * 2.1)
	queue_redraw()


func _draw() -> void:
	if not shown:
		return
	var f := get_theme_default_font()
	var c := Color(0.95, 0.66, 0.24, 0.5)
	var o := _origin if _stick >= 0 else Vector2(170, size.y - 170)
	draw_arc(o, R, 0, TAU, 40, Color(c, 0.3), 3.0)
	draw_circle(_knob if _stick >= 0 else o, 36, Color(c, 0.28))
	var b := buttons()
	for n in b:
		var on: bool = n in _held.values() or (n == "LARI" and run)
		draw_circle(b[n][0], b[n][1], Color(c, 0.42 if on else 0.13))
		draw_arc(b[n][0], b[n][1], 0, TAU, 32, c, 2.5)
		var w := f.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(f, b[n][0] + Vector2(-w / 2, 6), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(c, 0.95))
