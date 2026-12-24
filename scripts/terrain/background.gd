extends Node2D

# The place behind the puzzle: a fixed sky and two parallax tiles baked by
# tools/art/make_backdrops.py, plus whatever drifts through the air there
# (dust, fireflies, spores, embers, snow, leaves and bats).

const LevelState := preload("res://scripts/core/level_state.gd")
const Pal := preload("res://scripts/art/palette.gd")
const BeatLights := preload("res://scripts/art/beat_lights.gd")
const Music := preload("res://scripts/audio/music.gd")

const VIEW := Vector2(640, 320)   # default; wider hosts (tools) tile further
const FAR_PARALLAX := 0.22
const MID_PARALLAX := 0.5

var biome := "crypt"
var width := 720
var lights: Array[Dictionary] = []   # kept for the glow layer's interface
# Set by hosts without a camera (the title screen) to scroll the scenery.
var scroll := INF

var _sky: Texture2D
var _far: Texture2D
var _mid: Texture2D
var _gears := {}          # radius -> texture
var _motes: Array[Vector4] = []   # x, y, phase, depth
var _bats: Array[Vector3] = []
var _view_w := VIEW.x
var _time := 0.0
var _reduced_motion := false

func _ready() -> void:
	var cfg := LevelState.config()
	setup(String(cfg.get("biome", "crypt")), int(cfg.get("width", 720)))

func setup(place: String, world_width: int) -> void:
	biome = place
	width = world_width
	_sky = load("res://assets/art/%s_sky.png" % biome)
	_far = load("res://assets/art/%s_far.png" % biome)
	_mid = load("res://assets/art/%s_mid.png" % biome)
	_gears.clear()
	for mark in BeatLights.PLACES[biome]["mid"]:
		if mark[0] == "gear":
			_gears[mark[3]] = load("res://assets/art/gear_%d.png" % int(mark[3]))
	_motes.clear()
	_bats.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(biome)
	var n: int = {"dust": 26, "fireflies": 22, "spores": 34, "embers": 38, "snow": 80, "leaves": 16}[Pal.biome(biome)["life"]]
	for i in n:
		_motes.append(Vector4(rng.randf_range(0, VIEW.x), rng.randf_range(0, 300), rng.randf_range(0, TAU), rng.randf_range(0.4, 1.0)))
	if biome in ["hallow", "forest", "crypt"]:
		for i in 5:
			_bats.append(Vector3(rng.randf_range(0, 900), rng.randf_range(34, 120), rng.randf_range(0, TAU)))

func set_accessibility_settings(settings: Dictionary) -> void:
	_reduced_motion = bool(settings.get("reduced_motion", false))

func _process(delta: float) -> void:
	_time += delta * (0.25 if _reduced_motion else 1.0)
	queue_redraw()

func _draw() -> void:
	_view_w = maxf(VIEW.x, get_viewport_rect().size.x)
	var left := 0.0
	if scroll == INF:
		var cam := get_viewport().get_camera_2d()
		if cam != null:
			left = cam.get_screen_center_position().x - _view_w * 0.5
	var travel := scroll if scroll != INF else left
	var tint: Color = Pal.biome(biome)["mid_tint"]
	_tile(_sky, left, 0.0, Color.WHITE)
	_beat_marks("sky", _sky.get_width(), left, 0.0, 1.0)
	_tile(_far, left, travel * FAR_PARALLAX, Color.WHITE)
	_beat_marks("far", _far.get_width(), left, travel * FAR_PARALLAX, 1.0)
	if not _gears.is_empty():
		_draw_gears(left, travel * MID_PARALLAX, tint)
	if not _bats.is_empty():
		_draw_bats(left, travel)
	_tile(_mid, left, travel * MID_PARALLAX, tint)
	_beat_marks("mid", _mid.get_width(), left, travel * MID_PARALLAX, 0.8)
	_draw_motes(left, travel)

func _tile(tex: Texture2D, left: float, offset: float, tint: Color) -> void:
	var w := float(tex.get_width())
	var x := left - fposmod(roundf(offset), w)
	while x < left + _view_w:
		draw_texture(tex, Vector2(x, 0), tint)
		x += w

# Lamps, windows, caps and stars painted into the scenery light up in turn: a
# mark's group picks which beat of the bar is its own.
func _beat_marks(layer: String, tile_w: int, left: float, offset: float, gain: float) -> void:
	var bar := float(Music.meter())
	var x0 := left - fposmod(roundf(offset), float(tile_w))
	for mark in BeatLights.PLACES[biome][layer]:
		var kind: String = mark[0]
		if kind == "gear":
			continue
		var c: Color = mark[4] if kind == "glow" else mark[5]
		var group: int = mark[5] if kind == "glow" else mark[6]
		var p := Music.pulse(bar, float(posmod(group, int(bar))), 2.2 if kind == "glow" else 1.7) * gain
		if p < 0.03:
			continue
		var x := x0 + float(mark[1])
		while x < left + _view_w + 100.0:
			if x > left - 130.0:
				match kind:
					"glow":
						for k in 3:
							draw_circle(Vector2(x, mark[2]), float(mark[3]) * (0.38 + k * 0.31), Color(c, 0.085 * p))
					"rect":
						draw_rect(Rect2(x, mark[2], mark[3], mark[4]), Color(c, 0.85 * p))
						draw_rect(Rect2(x - 2, float(mark[2]) - 2, float(mark[3]) + 4, float(mark[4]) + 4), Color(c, 0.16 * p))
					"star":
						draw_rect(Rect2(x - 1, mark[2], 3, 1), Color(c, 0.8 * p))
						draw_rect(Rect2(x, float(mark[2]) - 1, 1, 3), Color(c, 0.8 * p))
			x += tile_w

# Gears advance one tooth per beat: a quick shove, then a held breath.
func _draw_gears(left: float, offset: float, tint: Color) -> void:
	var tile_w := _mid.get_width()
	var beat := Music.beat()
	var shove := floorf(beat) + smoothstep(0.0, 0.28, fposmod(beat, 1.0))
	var x0 := left - fposmod(roundf(offset), float(tile_w))
	for mark in BeatLights.PLACES[biome]["mid"]:
		if mark[0] != "gear":
			continue
		var tex: Texture2D = _gears[mark[3]]
		var half := tex.get_size() * 0.5
		var x := x0 + float(mark[1])
		while x < left + _view_w + half.x:
			if x > left - half.x:
				draw_set_transform(Vector2(x, mark[2]), shove * TAU / float(mark[4]) * float(mark[5]))
				draw_texture(tex, -half, tint)
			x += tile_w
	draw_set_transform(Vector2.ZERO)

func _draw_bats(left: float, travel: float) -> void:
	for b in _bats:
		var x := left + fposmod(b.x + _time * 26.0 - travel * 0.3, 900.0) - 130.0
		var y := b.y + sin(_time * 1.3 + b.z) * 14.0
		var flap := int(Music.beat() * 6.0 + b.z * 3.0) % 3
		var c := Color("0a0812")
		draw_rect(Rect2(roundf(x), roundf(y), 2, 2), c)
		for s in [-1, 1]:
			var dy: int = [-2, 0, 1][flap]
			draw_rect(Rect2(roundf(x) + (2 if s > 0 else -2), roundf(y) + dy / 2, 2, 1), c)
			draw_rect(Rect2(roundf(x) + (4 if s > 0 else -4), roundf(y) + dy, 2, 1), c)

func _draw_motes(left: float, travel: float) -> void:
	var pal := Pal.biome(biome)
	var c: Color = pal["mote"]
	var life: String = pal["life"]
	for m in _motes:
		var x := m.x
		var y := m.y
		var a := 1.0
		var size := 1.0
		match life:
			"dust":
				x += _time * 4.0
				y += sin(_time * 0.7 + m.z) * 6.0
			"fireflies":
				x += sin(_time * 0.5 + m.z) * 26.0 + sin(_time * 1.3 + m.z * 2.0) * 7.0
				y = 120.0 + m.y * 0.55 + sin(_time * 0.8 + m.z * 3.0) * 12.0
				a = clampf(Music.pulse(4.0, float(int(m.z * 7.0) % 4), 0.9) * 1.3, 0.0, 1.0)
			"spores":
				x += sin(_time * 0.4 + m.z) * 14.0
				y -= _time * 7.0 * m.w
				a = 0.4 + 0.6 * absf(sin(_time + m.z))
			"embers":
				x += sin(_time * 1.4 + m.z) * 10.0 + _time * 5.0
				y -= _time * 26.0 * m.w
				a = 0.5 + 0.5 * sin(_time * 7.0 + m.z)
			"snow":
				x += _time * 13.0 * m.w + sin(_time * 0.8 + m.z) * 9.0
				y += _time * 24.0 * m.w
				size = 2.0 if m.w > 0.9 else 1.0
				a = m.w
			"leaves":
				x += _time * 18.0 * m.w + sin(_time * 1.1 + m.z) * 14.0
				y += _time * 13.0 * m.w
				size = 2.0 if int(_time * 4.0 + m.z * 2.0) % 2 == 0 else 1.0
		var sx := left + fposmod(x - travel * (0.4 + m.w * 0.6), _view_w)
		var sy := fposmod(y, 300.0)
		var col := Color(c.r, c.g, c.b, c.a * a)
		draw_rect(Rect2(roundf(sx), roundf(sy), size, 1.0 if life == "leaves" else size), col)
		if life == "fireflies" and a > 0.5:
			var halo := Color(c.r, c.g, c.b, 0.22 * a)
			draw_rect(Rect2(roundf(sx) - 1, roundf(sy), 3, 1), halo)
			draw_rect(Rect2(roundf(sx), roundf(sy) - 1, 1, 3), halo)
