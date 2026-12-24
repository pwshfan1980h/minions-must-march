extends CanvasLayer

# The whole pixel HUD, custom-drawn at the 640x360 logical resolution:
#   - a status strip with rescue progress and star marks across the top
#   - the bottom bar: eight skill sockets, time controls and a live minimap
#   - the cursor, which snaps to the best skeleton under it, and a loupe
#   - the chamber intro, new-tool card, result card and pause menu
# It also owns all pointer input, so selection behaves the same everywhere.

const LevelState := preload("res://scripts/core/level_state.gd")
const Jobs := preload("res://scripts/core/jobs.gd")
const Settings := preload("res://scripts/core/settings.gd")
const Progress := preload("res://scripts/core/progress.gd")
const Pal := preload("res://scripts/art/palette.gd")
const PixelFont := preload("res://scripts/art/pixel_font.gd")
const SpriteAtlas := preload("res://scripts/art/sprite_atlas.gd")
const Kit := preload("res://scripts/ui/ui_kit.gd")
const Skeleton := preload("res://scripts/minions/skeleton.gd")
const LOUPE_SHADER := preload("res://scripts/ui/loupe.gdshader")

signal restart_requested
signal next_requested
signal map_requested
signal title_requested
signal finish_requested
signal job_selected(job_id: String)
signal pause_toggled
signal step_requested
signal rewind_requested(seconds: float)
signal speed_requested(multiplier: float)
signal settings_changed
signal camera_jump_requested(world_x: float)
signal camera_drag_requested(dx: float)
signal ui_sound(id: String, variant: int)

const SCREEN := Vector2(640, 360)
const PLAY_H := 320
const BAR_Y := 320
const TILE := Vector2(29, 34)
const UTIL_TILE := Vector2(20, 34)
const UTILS := ["pause", "speed", "rewind", "restart", "menu"]
const MINIMAP := Rect2(364, 323, 272, 34)
const SPEEDS := [1.0, 2.0, 3.0, 0.5]
const REWIND_SECONDS := 5.0
const LOUPE_SIZE := 108
const SOUND_CAPTIONS := {
	"brick_last": "LAST BRICKS", "blocker_brace": "BLOCKER BRACES", "pick": "PICK STRIKES", "scrape": "SPADE SCRAPES",
	"break_through": "STONE GIVES WAY", "iron_clang": "CLANG! IRON", "blast": "BOOM", "uh_oh": "UH-OH", "trap_snap": "JAWS SNAP",
	"feather_chime": "FEATHER CHIMES", "styx_impact": "SPLASH", "magma_hiss": "HISS", "death_yelp": "SKELETON CRIES OUT",
	"exit_rescue": "SAFE HOME", "level_success": "CHAMBER CLEARED", "level_fail": "MARCH FAILED", "portal_whoosh": "HATCH CREAKS OPEN",
	"crumble_warning": "STONE STRAINS", "collapse": "FLOOR COLLAPSES", "uplight": "UPLIGHT HUMS",
}

var level_controller: Node
var minion_root: Node
var terrain: Node
var camera: Camera2D

var _canvas: Control
var _loupe: ColorRect
var _stats := {}
var _time := 0.0
var _mouse := Vector2(-100, -100)
var _mouse_dir := 0
var _hover := {}
var _hover_tile := ""
var _hot_button := ""
var _speed := 0
var _paused := false
var _mode := "play"  # play | menu | result
var _result_success := false
var _result_stats := {}
var _result_time := 0.0
var _stars_rung := 0
var _intro_time := 11.0
var _intro_fade := 1.0
var _invalid_marks: Array[Vector3] = []  # x, y, born
var _tile_pulse := {}
var _toast := ""
var _toast_time := 0.0
var _captions: Array[Dictionary] = []
var _minimap_tex: ImageTexture
var _minimap_rev := -1
var _minimap_timer := 0.0
var _drag_button := 0
var _drag_last := Vector2.ZERO
var _minimap_drag := false
var _loupe_on := false
var _buttons: Array[Dictionary] = []

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.ensure()
	_loupe = ColorRect.new()
	_loupe.size = Vector2(LOUPE_SIZE, LOUPE_SIZE)
	_loupe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loupe.visible = false
	var mat := ShaderMaterial.new()
	mat.shader = LOUPE_SHADER
	_loupe.material = mat
	add_child(_loupe)
	_canvas = Control.new()
	_canvas.name = "HudCanvas"
	_canvas.size = SCREEN
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_canvas)
	_canvas.draw.connect(_draw_hud)
	_canvas.gui_input.connect(_on_gui_input)
	_canvas.mouse_exited.connect(func() -> void: _mouse = Vector2(-100, -100))
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN

func setup(controller: Node, cam: Camera2D) -> void:
	level_controller = controller
	minion_root = controller.minion_root
	terrain = controller.terrain_root
	camera = cam
	if not _new_tool().is_empty():
		ui_sound.emit("new_tool", -1)

func _exit_tree() -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# ---------------------------------------------------- API used by GameRoot --

func update_stats(stats: Dictionary) -> void:
	_stats = stats

func show_level_finished(success: bool, stats: Dictionary) -> void:
	_result_success = success
	_result_stats = stats
	_result_time = 0.0
	_stars_rung = 0
	_mode = "result"

func on_rewound(seconds: float) -> void:
	_mode = "play"
	_intro_time = 0.0
	toast("REWOUND %d SECONDS - PRESS SPACE TO GO" % roundi(seconds))

func set_paused(paused: bool) -> void:
	_paused = paused

func toast(text: String) -> void:
	_toast = text
	_toast_time = 2.4

func play_feedback(kind: String) -> void:
	_tile_pulse[kind] = 1.0

func show_sound_caption(sound_id: String, horizontal_offset: float) -> void:
	if not bool(Settings.access["sound_captions"]) or not SOUND_CAPTIONS.has(sound_id):
		return
	var text: String = SOUND_CAPTIONS[sound_id]
	if horizontal_offset < -120.0:
		text = "< " + text
	elif horizontal_offset > 120.0:
		text = text + " >"
	for c in _captions:
		if c["text"] == text:
			c["time"] = 1.8
			return
	_captions.append({"text": text, "time": 1.8})
	while _captions.size() > 3:
		_captions.pop_front()

func mouse_over_playfield() -> bool:
	return _mode == "play" and _mouse.y >= 0 and _mouse.y < PLAY_H

func mouse_position() -> Vector2:
	return _mouse

# ------------------------------------------------------------------ frame ----

func _process(delta: float) -> void:
	_time += delta
	if _mode == "play" and not _paused:
		_intro_time = maxf(0.0, _intro_time - delta)
	_toast_time = maxf(0.0, _toast_time - delta)
	if _mode == "result":
		_result_time += delta
		var due := mini(int(_result_stats.get("stars", 0)), int((_result_time - 0.5) / 0.38) + 1) if _result_success and _result_time > 0.5 else 0
		if due > _stars_rung:
			_stars_rung = due
			ui_sound.emit("star", due - 1)
	for k in _tile_pulse.keys():
		_tile_pulse[k] = maxf(0.0, float(_tile_pulse[k]) - delta * 3.0)
	for i in range(_invalid_marks.size() - 1, -1, -1):
		if _time - _invalid_marks[i].z > 0.45:
			_invalid_marks.remove_at(i)
	for i in range(_captions.size() - 1, -1, -1):
		_captions[i]["time"] = float(_captions[i]["time"]) - delta
		if float(_captions[i]["time"]) <= 0.0:
			_captions.remove_at(i)
	_update_hover()
	_update_loupe()
	_minimap_timer -= delta
	if terrain != null and _minimap_timer <= 0.0 and int(terrain.revision) != _minimap_rev:
		_rebuild_minimap()
		_minimap_timer = 0.25
	_canvas.queue_redraw()

func _update_hover() -> void:
	_hover = {}
	if minion_root == null:
		return
	if mouse_over_playfield():
		_hover = minion_root.pick(_screen_to_world(_mouse), minion_root.selected_job, _mouse_dir)
		minion_root.hovered = _hover.get("skeleton")
		minion_root.hover_valid = bool(_hover.get("valid", false))
	else:
		minion_root.hovered = null

func _update_loupe() -> void:
	# Hold SHIFT for a 3x glass over the cursor.
	_loupe_on = mouse_over_playfield() and Input.is_key_pressed(KEY_SHIFT)
	_loupe.visible = _loupe_on
	if _loupe_on:
		var p := _mouse.round() - Vector2(LOUPE_SIZE, LOUPE_SIZE) * 0.5
		_loupe.position = p
		(_loupe.material as ShaderMaterial).set_shader_parameter("centre", (_mouse.round() + Vector2(0.5, 0.5)) / SCREEN)
		(_loupe.material as ShaderMaterial).set_shader_parameter("size", float(LOUPE_SIZE))

func _screen_to_world(p: Vector2) -> Vector2:
	if camera == null:
		return p
	return p + camera.get_screen_center_position() - SCREEN * 0.5

func _view_left() -> float:
	return camera.get_screen_center_position().x - SCREEN.x * 0.5 if camera != null else 0.0

func _new_tool() -> String:
	return String(LevelState.config().get("new_tool", ""))

# ------------------------------------------------------------------ input ----

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var prev := _mouse
		_mouse = event.position
		if absf(_mouse.x - prev.x) > 0.5:
			_mouse_dir = 1 if _mouse.x > prev.x else -1
		if _drag_button != 0:
			camera_drag_requested.emit(_drag_last.x - _mouse.x)
			_drag_last = _mouse
		if _minimap_drag:
			_minimap_jump(_mouse)
		_hover_tile = _tile_at(_mouse)
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	_mouse = mb.position
	if not mb.pressed:
		if mb.button_index == _drag_button:
			_drag_button = 0
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_minimap_drag = false
		return
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT: _cycle_job(-1)
		MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT: _cycle_job(1)
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if _mode == "play":
				_drag_button = mb.button_index
				_drag_last = _mouse
		MOUSE_BUTTON_LEFT: _left_click(_mouse)

func _left_click(p: Vector2) -> void:
	if _mode != "play":
		for row in _buttons:
			if (row["rect"] as Rect2).has_point(p):
				ui_sound.emit("ui_click", -1)
				(row["action"] as Callable).call()
				return
		if _mode == "menu":
			_close_menu()
		return
	if p.y >= BAR_Y:
		_click_bar(p)
		return
	var s = _hover.get("skeleton")
	if s == null and _intro_time > 0.0 and _intro_rect().has_point(p):
		_intro_time = 0.0
		return
	if s != null and minion_root.assign(s, minion_root.selected_job):
		play_feedback(minion_root.selected_job)
		_intro_time = minf(_intro_time, 0.4)
		return
	_invalid_marks.append(Vector3(p.x, p.y, _time))
	if s != null:
		ui_sound.emit("denied", -1)
		if minion_root.charges(minion_root.selected_job) <= 0:
			_tile_pulse["empty_" + minion_root.selected_job] = 1.0
			toast("NO %s LEFT" % Jobs.label(minion_root.selected_job))
		else:
			var why := _why_not(s, minion_root.selected_job)
			if not why.is_empty():
				toast(why)

# Turns a refused click into a sentence.
func _why_not(s, job: String) -> String:
	match job:
		"tunneler": return "TUNNEL NEEDS A WALL RIGHT IN FRONT, AND NOT IRON"
		"digger", "miner":
			return "CAN'T CUT IRON" if terrain.material_at(s.x, s.y) == 2 or terrain.material_at(s.x + s.dir * 2, s.y + 1) == 2 else "%s NEEDS SOLID GROUND UNDERFOOT" % Jobs.label(job)
		"climber": return "ALREADY A CLIMBER"
		"featherfall": return "ALREADY HAS A FEATHER"
		"blaster": return "THE FUSE IS LIT ALREADY"
		"builder": return "STILL HAS BRICKS TO LAY" if s.state == Skeleton.BUILD else "BUILD NEEDS SOMEONE STANDING"
		"blocker": return "BLOCK NEEDS SOMEONE STANDING"
	return ""

func _click_bar(p: Vector2) -> void:
	var t := _tile_at(p)
	if t.is_empty():
		return
	if Jobs.INFO.has(t):
		_choose(t)
		return
	if t == "minimap":
		_minimap_drag = true
		_minimap_jump(p)
		return
	ui_sound.emit("ui_click", -1)
	match t:
		"pause": pause_toggled.emit()
		"speed": _cycle_speed()
		"rewind": rewind_requested.emit(REWIND_SECONDS)
		"restart": restart_requested.emit()
		"menu": _open_menu()

func _choose(job: String) -> void:
	if _granted(job) > 0:
		job_selected.emit(job)
	else:
		ui_sound.emit("denied", -1)

func _cycle_job(step: int) -> void:
	if _mode != "play":
		return
	var i := Jobs.ORDER.find(String(_stats.get("selected_job", "")))
	for k in Jobs.ORDER.size():
		i = posmod(i + step, Jobs.ORDER.size())
		if _granted(Jobs.ORDER[i]) > 0:
			job_selected.emit(Jobs.ORDER[i])
			return

func _granted(job: String) -> int:
	return int((_stats.get("granted", {}) as Dictionary).get(job, 0))

func _charges(job: String) -> int:
	return int((_stats.get("charges", {}) as Dictionary).get(job, 0))

func _minimap_jump(p: Vector2) -> void:
	if terrain == null:
		return
	var fx := clampf((p.x - MINIMAP.position.x) / MINIMAP.size.x, 0.0, 1.0)
	camera_jump_requested.emit(fx * float(terrain.width))

func _tile_at(p: Vector2) -> String:
	if p.y < BAR_Y:
		return ""
	for i in Jobs.ORDER.size():
		if _job_rect(i).has_point(p):
			return Jobs.ORDER[i]
	for i in UTILS.size():
		if _util_rect(i).has_point(p):
			return UTILS[i]
	if MINIMAP.has_point(p):
		return "minimap"
	return ""

func _job_rect(i: int) -> Rect2:
	return Rect2(Vector2(3 + i * 30, 323), TILE)

func _util_rect(i: int) -> Rect2:
	return Rect2(Vector2(249 + i * 22, 323), UTIL_TILE)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	var key := (event as InputEventKey).keycode
	if event.echo and key != KEY_PERIOD and key != KEY_Z and key != KEY_BACKSPACE:
		return
	if _mode == "result":
		if key == KEY_ENTER or key == KEY_SPACE or key == KEY_KP_ENTER:
			if _result_success and LevelState.has_next_level():
				next_requested.emit()
			elif _result_success:
				map_requested.emit()
			else:
				restart_requested.emit()
		elif key == KEY_R:
			restart_requested.emit()
		elif key == KEY_Z or key == KEY_BACKSPACE:
			rewind_requested.emit(REWIND_SECONDS * 2.0)
		elif key == KEY_ESCAPE:
			map_requested.emit()
		return
	if _mode == "menu":
		if key == KEY_ESCAPE:
			_close_menu()
		return
	if key >= KEY_1 and key <= KEY_8:
		_choose(Jobs.ORDER[key - KEY_1])
		get_viewport().set_input_as_handled()
		return
	match key:
		KEY_SPACE, KEY_P: pause_toggled.emit()
		KEY_PERIOD: step_requested.emit()
		KEY_F: _cycle_speed()
		KEY_Z, KEY_BACKSPACE: rewind_requested.emit(REWIND_SECONDS)
		KEY_R: restart_requested.emit()
		KEY_TAB: _cycle_job(1)
		KEY_ENTER, KEY_KP_ENTER:
			if _can_finish():
				finish_requested.emit()
		KEY_ESCAPE: _open_menu()
		_: return
	get_viewport().set_input_as_handled()

func _can_finish() -> bool:
	return _mode == "play" and int(_stats.get("rescued", 0)) >= int(_stats.get("required", 1)) and int(_stats.get("active", 0)) > 0

func _cycle_speed() -> void:
	_speed = (_speed + 1) % SPEEDS.size()
	speed_requested.emit(SPEEDS[_speed])

func _open_menu() -> void:
	_mode = "menu"
	if minion_root != null:
		minion_root.paused = true

func _close_menu() -> void:
	_mode = "play"
	if minion_root != null:
		minion_root.paused = _paused

# ---------------------------------------------------------------- drawing ----

func _draw_hud() -> void:
	var ci := _canvas
	_buttons.clear()
	_draw_status(ci)
	_draw_bar(ci)
	if _mode == "play":
		_draw_intro(ci)
		_draw_captions(ci)
		_draw_messages(ci)
		for m in _invalid_marks:
			var a := 1.0 - (_time - m.z) / 0.45
			var c := Color(Pal.BLOOD, a)
			for k in range(-3, 4):
				ci.draw_rect(Rect2(m.x + k, m.y + k, 1, 1), c)
				ci.draw_rect(Rect2(m.x + k, m.y - k, 1, 1), c)
	match _mode:
		"menu": _draw_menu(ci)
		"result": _draw_result(ci)
	_track_hot_button()
	_draw_cursor(ci)

func _track_hot_button() -> void:
	var hot := ""
	for b in _buttons:
		if (b["rect"] as Rect2).has_point(_mouse):
			hot = b["text"]
	if hot != _hot_button and not hot.is_empty():
		ui_sound.emit("ui_hover", -1)
	_hot_button = hot

func _draw_messages(ci: CanvasItem) -> void:
	var y := 288
	if _toast_time > 0.0:
		_strip(ci, y, _toast, Color(Pal.UI_TEXT, clampf(_toast_time * 3.0, 0.0, 1.0)))
	elif _paused:
		_strip(ci, y, "PAUSED - YOU CAN STILL GIVE ORDERS   [SPACE] GO   [.] ONE STEP   [SHIFT] MAGNIFY", Pal.UI_TEXT)
	elif _can_finish():
		_strip(ci, y, "ENOUGH ARE SAFE - [ENTER] TO MOVE ON, OR WAIT FOR MORE STARS", Pal.MINT)

func _strip(ci: CanvasItem, y: float, text: String, c: Color) -> void:
	var w := PixelFont.text_width(text) + 12
	ci.draw_rect(Rect2(roundf(SCREEN.x * 0.5 - w * 0.5), y - 3, w, 13), Color(Pal.UI_BG, 0.82 * c.a))
	PixelFont.draw_text_centered(ci, SCREEN.x * 0.5, y, text, c)

func _draw_status(ci: CanvasItem) -> void:
	for y in 13:
		ci.draw_rect(Rect2(0, y, SCREEN.x, 1), Color(Pal.UI_BG, 0.86 if y < 11 else 0.45))
	var rescued := int(_stats.get("rescued", 0))
	var total := maxi(1, int(_stats.get("total", 1)))
	var goals := LevelState.star_goals(LevelState.config())
	var x := 5.0
	PixelFont.draw_text(ci, Vector2(x, 2), "HOME", Pal.UI_DIM)
	# Rescue bar: one cell per skeleton, stars where the goals sit.
	x += 29
	var cell := 6
	for i in total:
		var on := i < rescued
		var flash := float(_tile_pulse.get("rescue", 0.0)) if i == rescued - 1 else 0.0
		var c := Pal.MINT if on else Pal.UI_PANEL_LIGHT
		ci.draw_rect(Rect2(x + i * cell, 3, cell - 1, 5), c.lerp(Color.WHITE, flash))
		if on:
			ci.draw_rect(Rect2(x + i * cell, 3, cell - 1, 1), c.lightened(0.35))
	for k in 3:
		var gx := x + goals[k] * cell - 1
		ci.draw_rect(Rect2(gx, 1, 1, 10), Pal.GOLD if rescued >= goals[k] else Pal.UI_EDGE)
	x += total * cell + 5
	PixelFont.draw_text(ci, Vector2(x, 2), "%d/%d" % [rescued, int(_stats.get("required", 0))], Pal.MINT if rescued >= goals[0] else Pal.UI_TEXT)
	x += PixelFont.text_width("%d/%d" % [rescued, goals[0]]) + 7
	Kit.stars(ci, Vector2(x, 2), LevelState.stars_for(LevelState.config(), rescued))
	x += 36
	PixelFont.draw_text(ci, Vector2(x, 2), "OUT", Pal.UI_DIM)
	PixelFont.draw_text(ci, Vector2(x + 22, 2), "%d" % int(_stats.get("active", 0)), Pal.UI_TEXT)
	x += 42
	PixelFont.draw_text(ci, Vector2(x, 2), "LOST", Pal.UI_DIM)
	var lost := int(_stats.get("lost", 0))
	PixelFont.draw_text(ci, Vector2(x + 28, 2), str(lost), Pal.BLOOD.lightened(0.15) if lost > 0 else Pal.UI_TEXT)
	var label := _tile_label(_hover_tile) if _mouse.y >= BAR_Y else ""
	var title := "%d  %s" % [LevelState.current_level, String(_stats.get("level_name", "")).to_upper()]
	if not label.is_empty():
		title = label
	PixelFont.draw_text(ci, Vector2(SCREEN.x - 5 - PixelFont.text_width(title), 2), title, Pal.GOLD if not label.is_empty() else Pal.UI_DIM.lightened(0.15))

func _tile_label(t: String) -> String:
	if Jobs.INFO.has(t):
		if _granted(t) == 0:
			return "%s - NOT IN THIS CHAMBER" % Jobs.label(t)
		return "%s [%d]  %d LEFT" % [Jobs.label(t), Jobs.ORDER.find(t) + 1, _charges(t)]
	match t:
		"pause": return "PAUSE [SPACE]"
		"speed": return "SPEED [F]"
		"rewind": return "REWIND 5 SECONDS [Z]"
		"restart": return "START OVER [R]"
		"menu": return "MENU [ESC]"
		"minimap": return "MAP - CLICK TO LOOK"
	return ""

func _draw_bar(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, BAR_Y, SCREEN.x, SCREEN.y - BAR_Y), Pal.UI_BG)
	ci.draw_rect(Rect2(0, BAR_Y, SCREEN.x, 1), Pal.biome(terrain.biome if terrain != null else "crypt")["accent"].darkened(0.45))
	var selected := String(_stats.get("selected_job", ""))
	for i in Jobs.ORDER.size():
		var job: String = Jobs.ORDER[i]
		var r := _job_rect(i)
		if _granted(job) == 0:
			# An empty socket: the tool exists, just not here.
			ci.draw_rect(r, Color("15111b"))
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), Pal.INK)
			ci.draw_rect(Rect2(r.position, Vector2(1, r.size.y)), Pal.INK)
			PixelFont.draw_text(ci, r.position + Vector2(12, 14), str(i + 1), Color("2c2535"))
			continue
		var count := _charges(job)
		var is_sel := job == selected
		var accent: Color = Jobs.color(job)
		var fill := accent.darkened(0.72) if is_sel else Pal.UI_PANEL
		if _hover_tile == job and not is_sel:
			fill = fill.lightened(0.08)
		Kit.panel(ci, r, fill, accent if is_sel else Pal.UI_EDGE)
		var pulse := float(_tile_pulse.get(job, 0.0))
		if pulse > 0.0:
			ci.draw_rect(r.grow(-1), Color(accent, 0.4 * pulse))
		var empty_pulse := float(_tile_pulse.get("empty_" + job, 0.0))
		if empty_pulse > 0.0:
			ci.draw_rect(r.grow(-1), Color(Pal.BLOOD, 0.45 * empty_pulse))
		var mod := Color.WHITE if count > 0 else Color(0.42, 0.40, 0.48)
		var anim: String = Jobs.INFO[job]["icon"]
		var frame := SpriteAtlas.frame_at_time(anim, _time) if is_sel and count > 0 else (2 if anim == "tunnel" or anim == "mine" else 0)
		if anim == "build":
			frame = int(_time * 8.0) if is_sel and count > 0 else 1
		SpriteAtlas.draw(ci, anim, frame, Vector2(r.position.x + 13, r.position.y + 31), 1.0, mod)
		PixelFont.draw_text(ci, r.position + Vector2(2, 2), str(i + 1), accent if is_sel else Pal.UI_DIM)
		var n := str(count)
		PixelFont.draw_text(ci, Vector2(r.end.x - 2 - PixelFont.text_width(n), r.end.y - 9), n, Color.WHITE if count > 0 else Pal.UI_DIM, 1, Pal.INK)
	for i in UTILS.size():
		var r := _util_rect(i)
		var active: bool = (UTILS[i] == "pause" and _paused) or (UTILS[i] == "speed" and _speed != 0)
		Kit.panel(ci, r, Pal.UI_PANEL_LIGHT if active or _hover_tile == UTILS[i] else Pal.UI_PANEL, Pal.GOLD if active else Pal.UI_EDGE)
		_draw_util_icon(ci, UTILS[i], r.get_center().floor(), Pal.GOLD if active or _hover_tile == UTILS[i] else Pal.UI_TEXT)
	_draw_minimap(ci)

func _draw_util_icon(ci: CanvasItem, kind: String, c: Vector2, col: Color) -> void:
	match kind:
		"pause":
			if _paused:
				for row in 9:
					ci.draw_rect(Rect2(c.x - 3, c.y - 4 + row, 5 - absi(row - 4) + 1, 1), col)
			else:
				ci.draw_rect(Rect2(c.x - 4, c.y - 5, 3, 10), col)
				ci.draw_rect(Rect2(c.x + 1, c.y - 5, 3, 10), col)
		"speed", "rewind":
			var flip := kind == "rewind"
			for k in 2:
				for row in 9:
					var w := 5 - absi(row - 4)
					var x := c.x - 6 + k * 6
					ci.draw_rect(Rect2(x + (5 - w if flip else 0), c.y - 7 + row, w, 1), col)
			var t: String = "5S" if flip else ["1×", "2×", "3×", "½×"][_speed]
			if t == "½×":
				t = "SLO"
			PixelFont.draw_text_centered(ci, c.x + 0.5, c.y + 6, t, col)
		"restart":
			for a in 14:
				var ang := -0.6 + a * 0.36
				ci.draw_rect(Rect2(roundf(c.x + cos(ang) * 5), roundf(c.y + sin(ang) * 5), 1, 1), col)
			ci.draw_rect(Rect2(c.x + 3, c.y - 6, 3, 1), col)
			ci.draw_rect(Rect2(c.x + 5, c.y - 6, 1, 3), col)
		"menu":
			for k in 3:
				ci.draw_rect(Rect2(c.x - 5, c.y - 5 + k * 4, 11, 2), col)

func _rebuild_minimap() -> void:
	_minimap_rev = int(terrain.revision)
	var w := int(MINIMAP.size.x)
	var h := int(MINIMAP.size.y)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var colors: Array = Pal.biome(terrain.biome)["map"]
	var tw := float(terrain.width)
	var th := float(terrain.height)
	for mx in w:
		var sx := int((mx + 0.5) / w * tw)
		var above := false
		for my in h:
			var m := 0
			for sy in range(int(float(my) / h * th), int(float(my + 1) / h * th), 3):
				m = terrain.material_at(sx, sy)
				if m != 0:
					break
			if m != 0:
				var c: Color = colors[0]
				match m:
					1: c = colors[1]
					2: c = colors[2]
					3: c = Pal.GOLD
					4: c = (colors[1] as Color).lerp(Pal.EMBER, 0.45)
				img.set_pixel(mx, my, c.lightened(0.25) if not above else c.darkened(0.35))
			above = m != 0
	if _minimap_tex == null:
		_minimap_tex = ImageTexture.create_from_image(img)
	else:
		_minimap_tex.update(img)

func _draw_minimap(ci: CanvasItem) -> void:
	Kit.panel(ci, MINIMAP.grow(1), Color("0b0910"), Pal.UI_EDGE)
	if terrain == null:
		return
	var sx := MINIMAP.size.x / float(terrain.width)
	var sy := MINIMAP.size.y / float(terrain.height)
	var hy := roundf(MINIMAP.position.y + LevelState.HAZARD_Y * sy)
	var haz := Pal.hazard(String(LevelState.config().get("hazard", "styx")))
	ci.draw_rect(Rect2(MINIMAP.position.x, hy, MINIMAP.size.x, MINIMAP.end.y - hy), haz["skin"])
	if _minimap_tex != null:
		ci.draw_texture(_minimap_tex, MINIMAP.position)
	ci.draw_rect(Rect2(MINIMAP.position.x, hy, MINIMAP.size.x, 1), Color(haz["froth"], 0.6))
	for r in minion_root.lifts:
		ci.draw_rect(Rect2(roundf(MINIMAP.position.x + r.position.x * sx), MINIMAP.position.y + r.position.y * sy, maxf(3, r.size.x * sx), r.size.y * sy), Color(Pal.EMBER_HOT, 0.5))
	for t in minion_root.traps:
		ci.draw_rect(Rect2(roundf(MINIMAP.position.x + int(t["x"]) * sx) - 1, MINIMAP.position.y + int(t["y"]) * sy - 1, 3, 1), Pal.BLOOD)
	var e: Vector2 = minion_root.exit_pos
	ci.draw_rect(Rect2(roundf(MINIMAP.position.x + e.x * sx) - 1, roundf(MINIMAP.position.y + e.y * sy) - 5, 4, 5), Pal.MINT)
	for hatch in minion_root.hatches:
		ci.draw_rect(Rect2(roundf(MINIMAP.position.x + hatch[0].x * sx) - 1, roundf(MINIMAP.position.y + hatch[0].y * sy) - 2, 4, 2), Pal.EMBER)
	for s in minion_root.skeletons:
		if s.is_alive():
			var c := Color.WHITE
			match s.state:
				Skeleton.BLOCK: c = Pal.BLOCK_COLOR
				Skeleton.BUILD: c = Pal.GOLD
				Skeleton.DIG, Skeleton.MINE, Skeleton.TUNNEL: c = Pal.DIG_COLOR
			ci.draw_rect(Rect2(roundf(MINIMAP.position.x + s.x * sx), roundf(MINIMAP.position.y + s.y * sy) - 2, 1, 2), c)
	var vr := Rect2(roundf(MINIMAP.position.x + _view_left() * sx), MINIMAP.position.y, roundf(SCREEN.x * sx), MINIMAP.size.y)
	ci.draw_rect(vr.grow(-0.5), Color(1, 1, 1, 0.6), false, 1.0)

func _intro_lines() -> PackedStringArray:
	return PixelFont.wrap(String(LevelState.config().get("hint", "")).to_upper(), 316)

func _intro_rect() -> Rect2:
	var h := 32 + _intro_lines().size() * PixelFont.LINE_HEIGHT
	if not _new_tool().is_empty():
		h += 34
	return Rect2(152, 20, 336, h)

func _draw_intro(ci: CanvasItem) -> void:
	if _intro_time <= 0.0:
		return
	var r := _intro_rect()
	# See-through while the pointer is working behind it.
	_intro_fade = move_toward(_intro_fade, 0.16 if r.has_point(_mouse) else 1.0, 0.09)
	var a := clampf(_intro_time / 0.6, 0.0, 1.0) * _intro_fade
	var region: Dictionary = LevelState.REGIONS[LevelState.region_of(LevelState.current_level)]
	var accent: Color = Pal.biome(region["biome"])["accent"]
	ci.draw_rect(r.grow(1), Color(Pal.INK, a))
	ci.draw_rect(r, Color(accent.darkened(0.35), a))
	ci.draw_rect(r.grow(-1), Color(Pal.UI_PANEL, 0.94 * a))
	var cx := r.get_center().x
	PixelFont.draw_text_centered(ci, cx, r.position.y + 5, "%s - %d" % [region["name"], LevelState.current_level], Color(accent, a))
	PixelFont.draw_text_centered(ci, cx, r.position.y + 15, String(LevelState.config().get("name", "")).to_upper(), Color(Pal.GOLD, a))
	var y := r.position.y + 28
	for line in _intro_lines():
		PixelFont.draw_text_centered(ci, cx, y, line, Color(Pal.UI_TEXT, a))
		y += PixelFont.LINE_HEIGHT
	var tool := _new_tool()
	if tool.is_empty():
		return
	var tc: Color = Jobs.color(tool)
	var box := Rect2(r.position.x + 6, y + 2, r.size.x - 12, 29)
	ci.draw_rect(box, Color(tc.darkened(0.72), a))
	ci.draw_rect(Rect2(box.position, Vector2(2, box.size.y)), Color(tc, a))
	var anim: String = Jobs.INFO[tool]["icon"]
	SpriteAtlas.draw(ci, anim, SpriteAtlas.frame_at_time(anim, _time), Vector2(box.position.x + 18, box.end.y - 1), 1.0, Color(1, 1, 1, a))
	PixelFont.draw_text(ci, box.position + Vector2(36, 4), "NEW TOOL: %s [%d]" % [Jobs.label(tool), Jobs.ORDER.find(tool) + 1], Color(tc, a))
	var blurb := PixelFont.wrap(Jobs.INFO[tool]["blurb"], int(box.size.x) - 42)
	for i in mini(2, blurb.size()):
		PixelFont.draw_text(ci, box.position + Vector2(36, 13 + i * 8), blurb[i], Color(Pal.UI_TEXT, a))

func _draw_captions(ci: CanvasItem) -> void:
	for i in _captions.size():
		_strip(ci, 272 - i * 14, String(_captions[i]["text"]), Pal.UI_TEXT)

func _button(ci: CanvasItem, r: Rect2, text: String, action: Callable, accent := Pal.UI_EDGE, text_col := Pal.UI_TEXT) -> void:
	Kit.button(ci, r, text, r.has_point(_mouse), accent, text_col)
	_buttons.append({"rect": r, "action": action, "text": text})

func _draw_menu(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, SCREEN.x, PLAY_H), Color(0, 0, 0, 0.6))
	var r := Rect2(214, 26, 212, 268)
	Kit.panel(ci, r)
	PixelFont.draw_text_centered(ci, r.get_center().x, r.position.y + 9, "PAUSED", Pal.GOLD, 2, Pal.INK)
	var on := func(key: String) -> String: return "ON" if bool(Settings.access[key]) else "OFF"
	var rows := [
		["RESUME", _close_menu],
		["START CHAMBER OVER", func() -> void: restart_requested.emit()],
		["MAP", func() -> void: map_requested.emit()],
		["TITLE SCREEN", func() -> void: title_requested.emit()],
		["MUSIC: %s" % Settings.volume_name("music_db"), func() -> void: Settings.cycle_volume("music_db"); settings_changed.emit()],
		["SOUND: %s" % Settings.volume_name("sfx_db"), func() -> void: Settings.cycle_volume("sfx_db"); settings_changed.emit()],
		["REDUCED MOTION: %s" % on.call("reduced_motion"), func() -> void: Settings.toggle_access("reduced_motion"); settings_changed.emit()],
		["HIGH CONTRAST: %s" % on.call("high_contrast"), func() -> void: Settings.toggle_access("high_contrast"); settings_changed.emit()],
		["SOUND CAPTIONS: %s" % on.call("sound_captions"), func() -> void: Settings.toggle_access("sound_captions"); settings_changed.emit()],
	]
	for i in rows.size():
		_button(ci, Rect2(r.position.x + 16, r.position.y + 32 + i * 25 + (6 if i > 3 else 0), r.size.x - 32, 20), rows[i][0], rows[i][1])

func _draw_result(ci: CanvasItem) -> void:
	var t := clampf(_result_time / 0.35, 0.0, 1.0)
	ci.draw_rect(Rect2(0, 0, SCREEN.x, PLAY_H), Color(0, 0, 0, 0.55 * t))
	var r := Rect2(170, 58 + roundf((1.0 - t) * (1.0 - t) * -90.0), 300, 178)
	var accent := Pal.MINT if _result_success else Pal.BLOOD
	Kit.panel(ci, r, Pal.UI_PANEL, accent.darkened(0.4))
	var cx := r.get_center().x
	var s := _result_stats
	var rescued := int(s.get("rescued", 0))
	var total := int(s.get("total", 0))
	var goals := LevelState.star_goals(LevelState.config())
	PixelFont.draw_text_centered(ci, cx, r.position.y + 12, "SAFE HOME" if _result_success else "NOT ENOUGH MADE IT", accent, 2, Pal.INK)
	if _result_success:
		for i in 3:
			var lit := i < _stars_rung
			var pop := clampf(1.0 - (_result_time - 0.5 - i * 0.38) * 3.0, 0.0, 1.0) if lit else 0.0
			Kit.star(ci, Vector2(cx - 42 + i * 30, r.position.y + 36 - roundf(pop * 4.0)), lit, 3, pop)
	else:
		PixelFont.draw_text_centered(ci, cx, r.position.y + 42, "%d MORE WOULD HAVE DONE IT" % maxi(1, goals[0] - rescued), Pal.UI_TEXT)
	# The crowd itself: the saved dance, the lost are gaps.
	var gap := minf(13.0, 270.0 / maxf(1.0, total))
	for i in total:
		var at := Vector2(cx + (i - (total - 1) * 0.5) * gap, r.position.y + 92)
		if i < rescued:
			SpriteAtlas.draw(ci, "dance" if _result_success else "shrug", int(_time * 9.0) + i * 3, at, 1.0 if i % 2 == 0 else -1.0)
		else:
			ci.draw_rect(Rect2(roundf(at.x) - 2, at.y - 3, 5, 2), Pal.UI_EDGE)
			ci.draw_rect(Rect2(roundf(at.x) - 1, at.y - 5, 3, 2), Pal.UI_EDGE)
	PixelFont.draw_text_centered(ci, cx, r.position.y + 101, "%d OF %d HOME" % [rescued, total], Pal.UI_TEXT)
	var next := ""
	var stars := int(s.get("stars", 0))
	if not _result_success:
		next = "NEEDED %d" % goals[0]
	elif stars < 3:
		next = "SAVE %d FOR THE NEXT STAR" % goals[stars]
	else:
		next = "NOBODY COULD HAVE DONE BETTER"
	PixelFont.draw_text_centered(ci, cx, r.position.y + 112, next, Pal.UI_DIM if _result_success else Pal.GOLD)
	var by := r.end.y - 48
	if _result_success:
		_button(ci, Rect2(r.position.x + 14, by, 84, 20), "TRY AGAIN", func() -> void: restart_requested.emit())
		_button(ci, Rect2(r.position.x + 108, by, 84, 20), "MAP", func() -> void: map_requested.emit())
		if LevelState.has_next_level():
			_button(ci, Rect2(r.position.x + 202, by, 84, 20), "MARCH ON", func() -> void: next_requested.emit(), Pal.MINT_DARK, Pal.MINT)
	else:
		_button(ci, Rect2(r.position.x + 14, by, 84, 20), "REWIND 10S", func() -> void: rewind_requested.emit(10.0), Pal.GOLD_DARK, Pal.GOLD)
		_button(ci, Rect2(r.position.x + 108, by, 84, 20), "START OVER", func() -> void: restart_requested.emit())
		_button(ci, Rect2(r.position.x + 202, by, 84, 20), "MAP", func() -> void: map_requested.emit())
	var foot := "[ENTER] MARCH ON" if _result_success and LevelState.has_next_level() else ("THE LONG MARCH IS OVER. REST WELL." if _result_success else "[Z] REWIND   [R] START OVER")
	PixelFont.draw_text_centered(ci, cx, r.end.y - 17, foot, Pal.UI_DIM)

func _draw_cursor(ci: CanvasItem) -> void:
	if _mouse.x < -50 or DisplayServer.get_name() == "headless":
		return
	if not mouse_over_playfield():
		Kit.cursor(ci, _mouse)
		return
	var p := _mouse.round()
	var s = _hover.get("skeleton")
	var valid := bool(_hover.get("valid", false))
	var col := Pal.UI_TEXT
	if s != null:
		col = Jobs.color(minion_root.selected_job) if valid else Pal.BLOOD
	if _loupe_on:
		ci.draw_arc(p, LOUPE_SIZE * 0.5, 0, TAU, 64, Pal.INK, 3.0)
		ci.draw_arc(p, LOUPE_SIZE * 0.5 - 0.5, 0, TAU, 64, col, 1.0)
		ci.draw_rect(Rect2(p - Vector2(2, 2), Vector2(5, 5)), Color(col, 0.7), false, 1.0)
	else:
		# Crosshair with an open centre.
		for k in [2, 3, 4, 5]:
			for d in [Vector2(k, 0), Vector2(-k, 0), Vector2(0, k), Vector2(0, -k)]:
				ci.draw_rect(Rect2(p + d + Vector2(1, 1), Vector2.ONE), Pal.INK)
				ci.draw_rect(Rect2(p + d, Vector2.ONE), col)
	if s != null:
		var label: String = s.state_name()
		var count := int(_hover.get("count", 1))
		if count > 1:
			label += " ×%d" % count
		var off := Vector2(8, 7) if not _loupe_on else Vector2(-PixelFont.text_width(label) * 0.5, LOUPE_SIZE * 0.5 + 4)
		var lx := p.x + off.x
		if lx + PixelFont.text_width(label) > SCREEN.x - 2:
			lx = p.x - 8 - PixelFont.text_width(label)
		PixelFont.draw_text(ci, Vector2(lx, p.y + off.y), label, col, 1, Pal.INK)
