extends Node2D

# The deadly floor of every chamber: either the Styx (teal-black river with
# wandering souls and grasping hands) or a miasma bog (sick green sludge that
# breathes toxic fog). Drawn above the skeletons so the drowning ones sink
# into it.

const LevelState := preload("res://scripts/core/level_state.gd")
const Pal := preload("res://scripts/art/palette.gd")

const REDRAW_FPS := 20.0

var kind := "miasma"
var surface_y := LevelState.HAZARD_Y
var width := 720
var lights: Array[Dictionary] = []
var _pal: Dictionary
var _time := 0.0
var _redraw := 0.0
var _impacts: Array[Vector2] = []  # x, birth time
var _bubbles: Array[Vector3] = []
var _hands: Array[Vector2] = []
var _fog: Array[Vector3] = []
var _reduced_motion := false
var _camera: Camera2D

func _ready() -> void:
	var cfg := LevelState.config()
	kind = String(cfg.get("hazard", "miasma"))
	width = int(cfg.get("width", 720))
	_pal = Pal.hazard(kind)
	var rng := RandomNumberGenerator.new()
	rng.seed = width + hash(kind)
	for i in int(width / 40):
		_bubbles.append(Vector3(rng.randf_range(0, width), rng.randf_range(0, 10), rng.randf_range(1.5, 4.0)))
	if kind == "styx":
		for i in int(width / 220) + 1:
			_hands.append(Vector2(rng.randf_range(40, width - 40), rng.randf_range(0, 10)))
	for i in int(width / 26):
		_fog.append(Vector3(rng.randf_range(0, width), rng.randf_range(0, 1), rng.randf_range(10, 26)))
	for x in range(40, width, 150):
		lights.append({"pos": Vector2(x, surface_y + 6), "radius": 90.0, "color": _pal["glow"], "flicker": false, "strength": 0.35})

func set_accessibility_settings(settings: Dictionary) -> void:
	_reduced_motion = bool(settings.get("reduced_motion", false))

func add_impact(x: float) -> void:
	_impacts.append(Vector2(x, _time))
	while _impacts.size() > 6:
		_impacts.pop_front()

func _process(delta: float) -> void:
	_time += delta
	_redraw += delta
	if _redraw >= 1.0 / (6.0 if _reduced_motion else REDRAW_FPS):
		_redraw = 0.0
		queue_redraw()

func surface_at(x: float) -> int:
	var y := sin(x * 0.07 + _time * 1.8) * 1.2 + sin(x * 0.021 - _time * 1.1) * 1.0
	for imp in _impacts:
		var age := _time - imp.y
		if age < 1.4:
			var d := absf(x - imp.x)
			y += sin(d * 0.5 - age * 12.0) * 3.0 * exp(-d * 0.06) * (1.0 - age / 1.4)
	return surface_y + roundi(y)

func _draw() -> void:
	var x0 := 0
	var x1 := width
	var cam := get_viewport().get_camera_2d()
	if cam != null:
		x0 = maxi(0, int(cam.get_screen_center_position().x) - 330)
		x1 = mini(width, x0 + 660)
	var deep: Color = _pal["deep"]
	var mid: Color = _pal["mid"]
	var skin: Color = _pal["skin"]
	var froth: Color = _pal["froth"]
	# Fog above the surface: soft banks for miasma, thin wisps for the Styx.
	var fog_col: Color = _pal["fog"]
	for f in _fog:
		var fx := fposmod(f.x + _time * (6.0 if kind == "miasma" else 3.0) * (0.6 + f.y), float(width))
		if fx < x0 - 40 or fx > x1 + 40:
			continue
		var fh := f.z * (1.3 if kind == "miasma" else 0.7)
		var a := (0.07 if kind == "miasma" else 0.04) * (0.6 + 0.4 * sin(_time * 0.8 + f.x))
		for r in 3:
			var w := fh * (2.4 - r * 0.6)
			draw_rect(Rect2(roundf(fx - w * 0.5), surface_y - 2 - roundf(fh * (0.3 + r * 0.35)), roundf(w), roundf(fh * 0.5)), Color(fog_col.r, fog_col.g, fog_col.b, a))
	# The liquid, column by column.
	for x in range(x0, x1):
		var sy := surface_at(x)
		draw_rect(Rect2(x, sy, 1, 1), froth)
		draw_rect(Rect2(x, sy + 1, 1, 2), skin)
		draw_rect(Rect2(x, sy + 3, 1, 6), mid)
		draw_rect(Rect2(x, sy + 9, 1, LevelState.HEIGHT - sy), deep)
		# Dithered current bands.
		var band := int(x + _time * (14.0 if kind == "styx" else 5.0)) % 23
		if band == 0 or band == 11:
			draw_rect(Rect2(x, sy + 5 + (x % 3), 1, 1), skin)
	# Bubbles.
	for b in _bubbles:
		if b.x < x0 or b.x > x1:
			continue
		var phase := fposmod(_time / b.z + b.y, 1.0)
		var bx := roundf(b.x + sin(_time + b.y) * 2.0)
		var sy := surface_at(bx)
		if phase < 0.8:
			var by := sy + 10 - roundf(phase / 0.8 * 9.0)
			draw_rect(Rect2(bx, by, 1, 1), froth.darkened(0.2))
		else:
			var r := roundf((phase - 0.8) / 0.2 * 3.0)
			draw_rect(Rect2(bx - r, sy - 1, 1, 1), froth)
			draw_rect(Rect2(bx + r, sy - 1, 1, 1), froth)
	if kind == "styx":
		# Pale souls drifting just above the current.
		for i in 5:
			var sx := fposmod(i * 173.0 + _time * (8.0 + i * 1.5), float(width))
			if sx < x0 or sx > x1:
				continue
			var sy2 := surface_y - 7 + sin(_time * 1.6 + i) * 3.0
			draw_rect(Rect2(roundf(sx), roundf(sy2), 2, 2), Color(froth.r, froth.g, froth.b, 0.55))
			draw_rect(Rect2(roundf(sx) - 2 * signf(sin(i + 1.0)), roundf(sy2) + 1, 2, 1), Color(froth.r, froth.g, froth.b, 0.25))
		# Grasping hands rise and sink.
		for h in _hands:
			var rise := maxf(0.0, sin(_time * 0.5 + h.y))
			if rise < 0.2:
				continue
			var hy := surface_at(h.x) - roundf(rise * 7.0)
			var hand := Color("8aa89a")
			draw_rect(Rect2(h.x, hy, 2, 8), hand)
			for f in 4:
				draw_rect(Rect2(h.x - 2 + f * 2, hy - 3 + (1 if f == 0 or f == 3 else 0), 1, 3), hand)
