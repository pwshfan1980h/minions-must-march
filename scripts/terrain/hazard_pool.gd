extends Node2D

# The deadly floor of every chamber. The liquid itself is a shader (see
# hazard.gdshader); this node adds what floats on it: fog, bubbles, souls and
# grasping hands, lily pads, crusts of slag, ice floes and will-o'-wisps.
# Drawn above the skeletons so the drowning ones sink into it.

const LevelState := preload("res://scripts/core/level_state.gd")
const Pal := preload("res://scripts/art/palette.gd")
const Music := preload("res://scripts/audio/music.gd")
const SHADER := preload("res://scripts/terrain/hazard.gdshader")

const HEAD := 8
const REDRAW_FPS := 30.0

var kind := "styx"
var surface_y := LevelState.HAZARD_Y
var width := 720
var lights: Array[Dictionary] = []
var _pal: Dictionary
var _time := 0.0
var _redraw := 0.0
var _impacts: Array[Vector2] = []  # x, birth time
var _bubbles: Array[Vector3] = []
var _hands: Array[Vector2] = []
var _floaters: Array[Vector3] = []  # x, phase, size
var _fog: Array[Vector3] = []
var _reduced_motion := false
var _liquid: ColorRect
var _mat: ShaderMaterial

func _ready() -> void:
	var cfg := LevelState.config()
	setup(String(cfg.get("hazard", "styx")), int(cfg.get("width", 720)))

func setup(which: String, world_width: int) -> void:
	kind = which
	width = world_width
	_pal = Pal.hazard(kind)
	_bubbles.clear()
	_hands.clear()
	_floaters.clear()
	_fog.clear()
	lights.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = width + hash(kind)
	if kind in ["styx", "miasma", "magma", "moor"]:
		for i in int(width / 40):
			_bubbles.append(Vector3(rng.randf_range(0, width), rng.randf_range(0, 10), rng.randf_range(1.5, 4.0)))
	if kind == "styx":
		for i in int(width / 220) + 1:
			_hands.append(Vector2(rng.randf_range(40, width - 40), rng.randf_range(0, 10)))
	if kind in ["blackwater", "magma", "icewater"]:
		for i in int(width / 58):
			_floaters.append(Vector3(rng.randf_range(0, width), rng.randf_range(0, TAU), rng.randf_range(5, 15)))
	for i in int(width / 26):
		_fog.append(Vector3(rng.randf_range(0, width), rng.randf_range(0, 1), rng.randf_range(10, 26)))
	for x in range(40, width, 150):
		lights.append({"pos": Vector2(x, surface_y + 6), "radius": 90.0, "color": _pal["glow"], "flicker": kind == "magma",
			"strength": {"magma": 0.75, "blackwater": 0.10, "moor": 0.18}.get(kind, 0.35), "glow_only": true})
	if _liquid == null:
		_liquid = ColorRect.new()
		_liquid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_liquid.show_behind_parent = true
		add_child(_liquid)
	_liquid.position = Vector2(0, surface_y - HEAD)
	_liquid.size = Vector2(width, LevelState.HEIGHT - surface_y + HEAD + 2)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	for key in ["deep", "mid", "skin", "froth", "mirror", "flow", "wave"]:
		_mat.set_shader_parameter(key, _pal[key])
	_mat.set_shader_parameter("head", float(HEAD))
	_mat.set_shader_parameter("quad", _liquid.size)
	_liquid.material = _mat

func set_accessibility_settings(settings: Dictionary) -> void:
	_reduced_motion = bool(settings.get("reduced_motion", false))

func add_impact(x: float) -> void:
	_impacts.append(Vector2(x, _time))
	while _impacts.size() > 6:
		_impacts.pop_front()

func _process(delta: float) -> void:
	_time += delta * (0.4 if _reduced_motion else 1.0)
	_redraw += delta
	if _redraw >= 1.0 / (6.0 if _reduced_motion else REDRAW_FPS):
		_redraw = 0.0
		var packed := PackedVector2Array()
		for i in 6:
			packed.append(Vector2(_impacts[i].x, _time - _impacts[i].y) if i < _impacts.size() else Vector2(0, -1))
		_mat.set_shader_parameter("impacts", packed)
		_mat.set_shader_parameter("time", _time)
		_mat.set_shader_parameter("beat", Music.pulse(2.0, 0.0, 2.0))
		queue_redraw()

func surface_at(x: float) -> int:
	var amp: float = _pal["wave"]
	var y := (sin(x * 0.07 + _time * 1.8) * 1.2 + sin(x * 0.021 - _time * 1.1)) * amp
	return surface_y + roundi(y)

func _draw() -> void:
	var x0 := 0
	var x1 := width
	var cam := get_viewport().get_camera_2d()
	if cam != null:
		x0 = maxi(0, int(cam.get_screen_center_position().x) - 330)
		x1 = mini(width, x0 + 660)
	var skin: Color = _pal["skin"]
	var froth: Color = _pal["froth"]
	# Fog: soft banks for the bog and moor, thin wisps elsewhere.
	var fog_col: Color = _pal["fog"]
	var thick: float = {"miasma": 1.0, "moor": 0.95, "blackwater": 0.7, "magma": 0.4}.get(kind, 0.55)
	for f in _fog:
		var fx := fposmod(f.x + _time * (3.0 + 3.0 * thick) * (0.6 + f.y), float(width))
		if fx < x0 - 60 or fx > x1 + 60:
			continue
		var fh := f.z * (0.7 + 0.6 * thick)
		var a := (0.035 + 0.035 * thick) * (0.6 + 0.4 * sin(_time * 0.8 + f.x))
		for r in 3:
			var w := fh * (3.2 - r * 0.8)
			draw_rect(Rect2(roundf(fx - w * 0.5), surface_y - 2 - roundf(fh * (0.3 + r * 0.35)), roundf(w), roundf(fh * 0.5)), Color(fog_col.r, fog_col.g, fog_col.b, a))
	for b in _bubbles:
		if b.x < x0 or b.x > x1:
			continue
		var phase := fposmod(_time / b.z + b.y, 1.0)
		var bx := roundf(b.x + sin(_time + b.y) * 2.0)
		var sy := surface_at(bx)
		if phase < 0.8:
			draw_rect(Rect2(bx, sy + 10 - roundf(phase / 0.8 * 9.0), 1, 1), froth.darkened(0.2))
		else:
			var r := roundf((phase - 0.8) / 0.2 * 3.0)
			draw_rect(Rect2(bx - r, sy - 1, 1, 1), froth)
			draw_rect(Rect2(bx + r, sy - 1, 1, 1), froth)
	for f in _floaters:
		var drift := {"blackwater": 1.0, "magma": 3.0, "icewater": 4.0}
		var fx := roundf(fposmod(f.x + _time * float(drift[kind]), float(width)))
		if fx < x0 - 20 or fx > x1 + 20:
			continue
		var sy := surface_at(fx)
		var w := roundf(f.z)
		match kind:
			"blackwater":   # lily pads, a few in flower
				w = minf(w, 9.0)
				draw_rect(Rect2(fx, sy, w, 1), Color("3f7a4a"))
				draw_rect(Rect2(fx + 1, sy + 1, w - 2, 1), Color("1c3f2c"))
				if int(f.x) % 3 == 0:
					draw_rect(Rect2(fx + 2, sy - 2, 3, 1), Color("f0c8dc"))
					draw_rect(Rect2(fx + 3, sy - 3, 1, 1), Color.WHITE)
			"magma":        # cooling crust
				draw_rect(Rect2(fx, sy, w, 2), Color("3a120a"))
				draw_rect(Rect2(fx + 1, sy - 1, w - 3, 1), Color("7a2c14"))
			"icewater":     # floes
				draw_rect(Rect2(fx, sy - 1, w, 2), Color("eefaff"))
				draw_rect(Rect2(fx + 1, sy + 1, w - 2, 2), Color("8cc4e0"))
	if kind == "styx" or kind == "moor":
		# Pale souls drifting just above the current; on the moor they burn.
		for i in 5:
			var sx := fposmod(i * 173.0 + _time * (8.0 + i * 1.5), float(width))
			if sx < x0 or sx > x1:
				continue
			var lift := 7.0 if kind == "styx" else 14.0
			var sy2 := surface_y - lift + sin(_time * 1.6 + i) * 3.0
			var c := froth if kind == "styx" else Color("b8f0ff")
			draw_rect(Rect2(roundf(sx), roundf(sy2), 2, 2), Color(c.r, c.g, c.b, 0.65))
			draw_rect(Rect2(roundf(sx) - 2, roundf(sy2) + 1, 2, 1), Color(c.r, c.g, c.b, 0.25))
			if kind == "moor":
				draw_rect(Rect2(roundf(sx), roundf(sy2) - 2 - int(_time * 6.0 + i) % 2, 1, 2), Color(c.r, c.g, c.b, 0.5))
	for h in _hands:
		var rise := maxf(0.0, sin(_time * 0.5 + h.y))
		if rise < 0.2:
			continue
		var hy := surface_at(h.x) - roundf(rise * 7.0)
		var hand := Color("8aa89a")
		draw_rect(Rect2(h.x, hy, 2, 8), hand)
		for f in 4:
			draw_rect(Rect2(h.x - 2 + f * 2, hy - 3 + (1 if f == 0 or f == 3 else 0), 1, 3), hand)
