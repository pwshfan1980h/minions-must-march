extends Node2D

# The spawn hatch (a bone trapdoor that creaks open) and the exit (a crypt
# door spilling mint light), plus chalk hint markers some levels scrawl on the
# floor. Pure visuals: the sim reads the positions from LevelState.

const LevelState := preload("res://scripts/core/level_state.gd")
const Pal := preload("res://scripts/art/palette.gd")

const REDRAW_FPS := 20.0

var spawn_portal_pos := Vector2.ZERO
var exit_pos := Vector2.ZERO
var hatch_open := 0.0  # 0..1, driven by MinionRoot
var lights: Array[Dictionary] = []
var _markers: Array = []
var _time := 0.0
var _redraw := 0.0
var _rescue_flash := 0.0
var _reduced_motion := false

func _ready() -> void:
	var cfg := LevelState.config()
	spawn_portal_pos = cfg.get("spawn_position", Vector2(100, 100))
	exit_pos = cfg.get("exit_position", Vector2(600, 200))
	_markers = cfg.get("markers", [])
	lights.append({"pos": exit_pos + Vector2(0, -14), "radius": 80.0, "color": Pal.MINT, "flicker": false, "strength": 0.8})
	lights.append({"pos": spawn_portal_pos + Vector2(0, -8), "radius": 46.0, "color": Pal.EMBER, "flicker": true, "strength": 0.45})

func set_accessibility_settings(settings: Dictionary) -> void:
	_reduced_motion = bool(settings.get("reduced_motion", false))

func flash_rescue() -> void:
	_rescue_flash = 1.0

func _process(delta: float) -> void:
	_time += delta
	_rescue_flash = maxf(0.0, _rescue_flash - delta * 2.5)
	_redraw += delta
	if _redraw >= 1.0 / REDRAW_FPS:
		_redraw = 0.0
		queue_redraw()

func _draw() -> void:
	_draw_markers()
	_draw_exit()
	_draw_hatch()

func _draw_hatch() -> void:
	var p := spawn_portal_pos.round()
	var ink := Pal.OUTLINE
	var frame := Color("5a4f45")
	var frame_hi := Color("8a7a66")
	# Stone housing hanging from the dark.
	draw_rect(Rect2(p.x - 14, p.y - 20, 28, 16), ink)
	draw_rect(Rect2(p.x - 13, p.y - 19, 26, 14), frame)
	draw_rect(Rect2(p.x - 13, p.y - 19, 26, 2), frame_hi)
	draw_rect(Rect2(p.x - 9, p.y - 15, 18, 10), Color("0a0708"))
	# A carved skull on the lintel.
	for d in [Vector2(-2, -18), Vector2(-1, -18), Vector2(0, -18), Vector2(1, -18), Vector2(-2, -17), Vector2(0, -17)]:
		draw_rect(Rect2(p.x + d.x, p.y + d.y, 1, 1), Pal.BONE_SHADE)
	# Ember glow inside.
	var glow := 0.5 + 0.5 * sin(_time * 5.0)
	draw_rect(Rect2(p.x - 7, p.y - 9, 14, 3), Color(Pal.EMBER.r, Pal.EMBER.g, Pal.EMBER.b, 0.25 + 0.2 * glow))
	# Two doors swing down as it opens.
	var open := clampf(hatch_open, 0.0, 1.0)
	var door_len := 9.0
	for side in [-1.0, 1.0]:
		var hinge := Vector2(p.x + side * 9.0, p.y - 5)
		var ang := lerpf(0.0, PI * 0.45, open)
		var tip := hinge + Vector2(-side * cos(ang), sin(ang)) * door_len
		draw_line(hinge, tip, Color("3b2e26"), 2.0)
		draw_line(hinge + Vector2(0, -1), tip + Vector2(0, -1), Pal.BONE_SHADE, 1.0)

func _draw_exit() -> void:
	var p := exit_pos.round()
	var pulse := 0.5 + 0.5 * sin(_time * 2.2)
	# Light spilling out of the doorway.
	var shaft := Color(Pal.MINT.r, Pal.MINT.g, Pal.MINT.b, 0.08 + 0.05 * pulse + 0.2 * _rescue_flash)
	draw_colored_polygon(PackedVector2Array([Vector2(p.x - 7, p.y - 22), Vector2(p.x + 7, p.y - 22), Vector2(p.x + 14, p.y), Vector2(p.x - 14, p.y)]), shaft)
	# Door frame: two stone jambs and an arched lintel with a lantern.
	var stone := Color("6a6478")
	var stone_hi := Color("938ca3")
	var ink := Pal.OUTLINE
	for side in [-1, 1]:
		var jx: float = p.x + side * 11 - (3 if side < 0 else 0)
		draw_rect(Rect2(jx - 1, p.y - 30, 5, 30), ink)
		draw_rect(Rect2(jx, p.y - 29, 3, 29), stone)
		draw_rect(Rect2(jx, p.y - 29, 1, 29), stone_hi)
	draw_rect(Rect2(p.x - 15, p.y - 34, 30, 6), ink)
	draw_rect(Rect2(p.x - 14, p.y - 33, 28, 4), stone)
	draw_rect(Rect2(p.x - 14, p.y - 33, 28, 1), stone_hi)
	# Doorway interior glowing mint.
	draw_rect(Rect2(p.x - 8, p.y - 28, 16, 28), Color("0d2a24"))
	var core := Pal.MINT.lerp(Color.WHITE, 0.3 * _rescue_flash)
	draw_rect(Rect2(p.x - 6, p.y - 26, 12, 26), Color(core.r, core.g, core.b, 0.35 + 0.2 * pulse))
	draw_rect(Rect2(p.x - 3, p.y - 24, 6, 24), Color(core.r, core.g, core.b, 0.55 + 0.25 * pulse))
	# Lantern.
	draw_rect(Rect2(p.x - 2, p.y - 40, 5, 6), ink)
	draw_rect(Rect2(p.x - 1, p.y - 39, 3, 4), Pal.MINT.lerp(Color.WHITE, 0.5 * pulse))
	# Rising motes.
	if not _reduced_motion:
		for i in 6:
			var t := fposmod(_time * 0.5 + i * 0.17, 1.0)
			var mx := p.x - 6 + fposmod(i * 5.3, 12.0) + sin(_time * 2.0 + i) * 1.5
			var my := p.y - t * 36.0
			draw_rect(Rect2(roundf(mx), roundf(my), 1, 1), Color(Pal.MINT.r, Pal.MINT.g, Pal.MINT.b, 1.0 - t))

func _draw_markers() -> void:
	# Faint chalk scrawls on the floor: an arrow down for DIG, a stair for BUILD.
	var a := 0.35 + 0.25 * (0.5 + 0.5 * sin(_time * 2.4))
	for m in _markers:
		var kind := String(m[0])
		var p := Vector2(m[1], m[2])
		var c := Color(Pal.BONE.r, Pal.BONE.g, Pal.BONE.b, a)
		if kind == "dig":
			draw_rect(Rect2(p.x, p.y - 22, 1, 12), c)
			for k in 4:
				draw_rect(Rect2(p.x - k, p.y - 10 - k, 1, 1), c)
				draw_rect(Rect2(p.x + k, p.y - 10 - k, 1, 1), c)
		elif kind == "build":
			for k in 4:
				draw_rect(Rect2(p.x + k * 4, p.y - 6 - k * 3, 5, 1), Color(Pal.GOLD.r, Pal.GOLD.g, Pal.GOLD.b, a))
