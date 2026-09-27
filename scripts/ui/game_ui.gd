extends CanvasLayer

# The whole pixel HUD, custom-drawn at the 640x360 logical resolution:
#   - a one-line status strip across the top
#   - the classic bottom bar: four skill tiles, pause / fast-forward / restart /
#     menu tiles and a live minimap
#   - the cursor, which snaps to the best skeleton under it
#   - the level intro banner, result card, menu and chamber list
# It also owns all pointer input, so selection behaves the same everywhere.

const LevelState := preload("res://scripts/core/level_state.gd")
const Pal := preload("res://scripts/art/palette.gd")
const PixelFont := preload("res://scripts/art/pixel_font.gd")
const SpriteAtlas := preload("res://scripts/art/sprite_atlas.gd")
const LevelController := preload("res://scripts/core/level_controller.gd")
const Skeleton := preload("res://scripts/minions/skeleton.gd")

signal restart_requested
signal next_requested
signal job_selected(job_id: String)
signal level_selected(level_number: int)
signal pause_toggled
signal speed_requested(multiplier: float)
signal audio_settings_changed(settings: Dictionary)
signal accessibility_settings_changed(settings: Dictionary)
signal camera_jump_requested(world_x: float)
signal camera_drag_requested(dx: float)

const SCREEN := Vector2(640, 360)
const PLAY_H := 320
const BAR_Y := 320
const TILE := Vector2(34, 34)
const UTIL_TILE := Vector2(22, 34)
const MINIMAP := Rect2(262, 323, 374, 34)
const JOBS := ["blocker", "builder", "digger", "featherfall"]
const JOB_LABELS := {"blocker": "BLOCK", "builder": "BUILD", "digger": "DIG", "featherfall": "FEATHER"}
const JOB_COLORS := {"blocker": Pal.BLOCK_COLOR, "builder": Pal.BUILD_COLOR, "digger": Pal.DIG_COLOR, "featherfall": Pal.FEATHER_COLOR}
const JOB_STAT_KEYS := {"blocker": "blockers", "builder": "builders", "digger": "diggers", "featherfall": "featherfalls"}
const JOB_ICONS := {"blocker": "block", "builder": "build", "digger": "dig", "featherfall": "float"}
const SOUND_CAPTIONS := {
	"builder_snap": "BONE BRICK SET",
	"blocker_brace": "BLOCKER BRACES",
	"digger_crack": "STONE CRACKS",
	"feather_chime": "FEATHERFALL CHIMES",
	"styx_impact": "SPLASH",
	"death_yelp_tall": "SKELETON CRIES OUT",
	"death_yelp_wiry": "SKELETON CRIES OUT",
	"death_yelp_stocky": "SKELETON CRIES OUT",
	"exit_rescue": "SOUL RESCUED",
	"level_success": "CRYPT CLEARED",
	"level_fail": "MARCH FAILED",
	"portal_whoosh": "HATCH OPENS",
	"crumble_warning": "STONE STRAINS",
}
const VOLUME_STEPS := [0.0, -4.0, -9.0, -16.0]

var level_controller: Node
var minion_root: Node
var terrain: Node
var camera: Camera2D

var _canvas: Control
var _stats := {}
var _time := 0.0
var _mouse := Vector2(-100, -100)
var _mouse_dir := 0
var _hover := {}
var _hover_tile := ""
var _speed := 1
var _paused := false
var _mode := "play"  # play | menu | levels | result
var _result_success := false
var _result_stats := {}
var _intro_time := 6.0
var _invalid_marks: Array[Vector3] = []  # x, y, born
var _tile_pulse := {}
var _captions: Array[Dictionary] = []
var _minimap_tex: ImageTexture
var _minimap_rev := -1
var _minimap_timer := 0.0
var _drag_button := 0
var _drag_last := Vector2.ZERO
var _minimap_drag := false
var _menu_rows: Array[Dictionary] = []
var _progress := {}
var _audio_settings := {"master_db": 0.0, "sfx_db": 0.0, "ambience_db": 0.0, "muted": false, "dynamic_range": "full"}
var _accessibility_settings := {"high_contrast": false, "reduced_motion": false, "sound_captions": false}

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.name = "HudCanvas"
	_canvas.size = SCREEN
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_canvas)
	_canvas.draw.connect(_draw_hud)
	_canvas.gui_input.connect(_on_gui_input)
	_canvas.mouse_exited.connect(func() -> void: _mouse = Vector2(-100, -100))
	_load_settings()
	_progress = LevelController.load_progress()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN

func setup(controller: Node, cam: Camera2D) -> void:
	level_controller = controller
	minion_root = controller.minion_root
	terrain = controller.terrain_root
	camera = cam

func _exit_tree() -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# -------------------------------------------------------------- API used by GameRoot --

func update_stats(stats: Dictionary) -> void:
	_stats = stats

func show_level_finished(success: bool, stats: Dictionary) -> void:
	_result_success = success
	_result_stats = stats
	_mode = "result"
	if success:
		_progress[int(stats.get("level_number", 1))] = int(stats.get("rescued", 0))

func set_pause_inspect(paused: bool) -> void:
	_paused = paused

func add_event_log(_text: String) -> void:
	pass

func play_feedback(kind: String) -> void:
	if JOBS.has(kind):
		_tile_pulse[kind] = 1.0
	elif kind == "rescue":
		_tile_pulse["in"] = 1.0
	elif kind == "failure":
		_tile_pulse["out"] = 1.0

func show_sound_caption(sound_id: String, horizontal_offset: float) -> void:
	if not bool(_accessibility_settings["sound_captions"]) or not SOUND_CAPTIONS.has(sound_id):
		return
	var text: String = SOUND_CAPTIONS[sound_id]
	var side := "<" if horizontal_offset < -120.0 else (">" if horizontal_offset > 120.0 else "")
	if side == "<":
		text = "< " + text
	elif side == ">":
		text = text + " >"
	for c in _captions:
		if c["text"] == text:
			c["time"] = 1.8
			return
	_captions.append({"text": text, "time": 1.8})
	while _captions.size() > 3:
		_captions.pop_front()

func get_audio_settings() -> Dictionary:
	return _audio_settings.duplicate(true)

func get_accessibility_settings() -> Dictionary:
	return _accessibility_settings.duplicate(true)

func mouse_over_playfield() -> bool:
	return _mode == "play" and _mouse.y >= 0 and _mouse.y < PLAY_H

func mouse_position() -> Vector2:
	return _mouse

# ------------------------------------------------------------------ frame ----

func _process(delta: float) -> void:
	_time += delta
	_intro_time = maxf(0.0, _intro_time - delta)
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

func _screen_to_world(p: Vector2) -> Vector2:
	if camera == null:
		return p
	return p + camera.get_screen_center_position() - SCREEN * 0.5

func _view_left() -> float:
	return camera.get_screen_center_position().x - SCREEN.x * 0.5 if camera != null else 0.0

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
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT:
			camera_drag_requested.emit(-40.0)
			return
		MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT:
			camera_drag_requested.emit(40.0)
			return
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if _mode == "play":
				_drag_button = mb.button_index
				_drag_last = _mouse
			return
		MOUSE_BUTTON_LEFT:
			_left_click(_mouse)

func _left_click(p: Vector2) -> void:
	match _mode:
		"menu", "levels":
			for row in _menu_rows:
				if (row["rect"] as Rect2).has_point(p):
					(row["action"] as Callable).call()
					return
			if _mode == "levels":
				_mode = "menu"
			else:
				_close_menu()
			return
		"result":
			for row in _menu_rows:
				if (row["rect"] as Rect2).has_point(p):
					(row["action"] as Callable).call()
			return
	if p.y >= BAR_Y:
		_click_bar(p)
		return
	if _intro_time > 0.0 and _intro_rect().has_point(p):
		_intro_time = 0.0
		return
	var s = _hover.get("skeleton")
	if s != null and minion_root.assign(s, minion_root.selected_job):
		play_feedback(minion_root.selected_job)
		_intro_time = minf(_intro_time, 0.4)
	else:
		_invalid_marks.append(Vector3(p.x, p.y, _time))
		if minion_root.charges(minion_root.selected_job) <= 0 and not (minion_root.selected_job == "blocker" and s != null and s.state == Skeleton.BLOCK):
			_tile_pulse["empty_" + minion_root.selected_job] = 1.0

func _click_bar(p: Vector2) -> void:
	var t := _tile_at(p)
	if t.is_empty():
		return
	if JOBS.has(t):
		job_selected.emit(t)
	elif t == "pause":
		pause_toggled.emit()
	elif t == "speed":
		_cycle_speed()
	elif t == "restart":
		restart_requested.emit()
	elif t == "menu":
		_open_menu()
	elif t == "minimap":
		_minimap_drag = true
		_minimap_jump(p)

func _minimap_jump(p: Vector2) -> void:
	if terrain == null:
		return
	var fx := clampf((p.x - MINIMAP.position.x) / MINIMAP.size.x, 0.0, 1.0)
	camera_jump_requested.emit(fx * float(terrain.width))

func _tile_at(p: Vector2) -> String:
	if p.y < BAR_Y:
		return ""
	for i in JOBS.size():
		if _job_rect(i).has_point(p):
			return JOBS[i]
	var utils := ["pause", "speed", "restart", "menu"]
	for i in utils.size():
		if _util_rect(i).has_point(p):
			return utils[i]
	if MINIMAP.has_point(p):
		return "minimap"
	return ""

func _job_rect(i: int) -> Rect2:
	return Rect2(Vector2(4 + i * 36, 323), TILE)

func _util_rect(i: int) -> Rect2:
	return Rect2(Vector2(154 + i * 26, 323), UTIL_TILE)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if _mode == "result":
		if key == KEY_ENTER or key == KEY_SPACE or key == KEY_KP_ENTER:
			if _result_success and LevelState.has_next_level():
				next_requested.emit()
			else:
				restart_requested.emit()
		elif key == KEY_R:
			restart_requested.emit()
		elif key == KEY_ESCAPE or key == KEY_F4:
			_open_levels()
		return
	if _mode != "play":
		if key == KEY_ESCAPE:
			_close_menu() if _mode == "menu" else _open_menu()
		return
	match key:
		KEY_1: job_selected.emit("blocker")
		KEY_2: job_selected.emit("builder")
		KEY_3: job_selected.emit("digger")
		KEY_4: job_selected.emit("featherfall")
		KEY_SPACE, KEY_P: pause_toggled.emit()
		KEY_F: _cycle_speed()
		KEY_R: restart_requested.emit()
		KEY_ESCAPE: _open_menu()
		KEY_F4: _open_levels()
		_: return
	get_viewport().set_input_as_handled()

func _cycle_speed() -> void:
	_speed = 1 if _speed >= 3 else _speed + 1
	speed_requested.emit(float(_speed))

func _open_menu() -> void:
	_mode = "menu"
	if minion_root != null:
		minion_root.paused = true

func _open_levels() -> void:
	_mode = "levels"
	if minion_root != null:
		minion_root.paused = true

func _close_menu() -> void:
	_mode = "play"
	if minion_root != null:
		minion_root.paused = _paused

# --------------------------------------------------------------- settings ----

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load("user://settings.cfg") != OK:
		return
	for key in _audio_settings.keys():
		_audio_settings[key] = config.get_value("audio", key, _audio_settings[key])
	for key in _accessibility_settings.keys():
		_accessibility_settings[key] = config.get_value("accessibility", key, _accessibility_settings[key])

func _save_settings() -> void:
	var config := ConfigFile.new()
	config.load("user://settings.cfg")
	for key in _audio_settings.keys():
		config.set_value("audio", key, _audio_settings[key])
	for key in _accessibility_settings.keys():
		config.set_value("accessibility", key, _accessibility_settings[key])
	config.save("user://settings.cfg")

func _toggle_accessibility(key: String) -> void:
	_accessibility_settings[key] = not bool(_accessibility_settings[key])
	_save_settings()
	accessibility_settings_changed.emit(get_accessibility_settings())

func _cycle_volume() -> void:
	var idx := VOLUME_STEPS.find(float(_audio_settings["master_db"]))
	_audio_settings["master_db"] = VOLUME_STEPS[(idx + 1) % VOLUME_STEPS.size()]
	_save_settings()
	audio_settings_changed.emit(get_audio_settings())

func _toggle_mute() -> void:
	_audio_settings["muted"] = not bool(_audio_settings["muted"])
	_save_settings()
	audio_settings_changed.emit(get_audio_settings())

# ---------------------------------------------------------------- drawing ----

func _draw_hud() -> void:
	var ci := _canvas
	_draw_status(ci)
	_draw_bar(ci)
	if _mode == "play":
		_draw_intro(ci)
		_draw_captions(ci)
		for m in _invalid_marks:
			var a := 1.0 - (_time - m.z) / 0.45
			var c := Color(Pal.BLOOD.r, Pal.BLOOD.g, Pal.BLOOD.b, a)
			for k in range(-3, 4):
				ci.draw_rect(Rect2(m.x + k, m.y + k, 1, 1), c)
				ci.draw_rect(Rect2(m.x + k, m.y - k, 1, 1), c)
		if _paused:
			var blink := int(_time * 2.0) % 2 == 0
			if blink:
				PixelFont.draw_text_centered(ci, SCREEN.x * 0.5, 150, "PAUSED - CLICK TO ASSIGN, SPACE TO RESUME", Pal.UI_TEXT, 1, Pal.INK)
	_menu_rows.clear()
	match _mode:
		"menu": _draw_menu(ci)
		"levels": _draw_levels(ci)
		"result": _draw_result(ci)
	_draw_cursor(ci)

func _panel(ci: CanvasItem, r: Rect2, fill := Pal.UI_PANEL, edge := Pal.UI_EDGE) -> void:
	ci.draw_rect(r.grow(1), Pal.INK)
	ci.draw_rect(r, edge)
	ci.draw_rect(r.grow(-1), fill)
	ci.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, 1)), edge.lightened(0.15))

func _draw_status(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, SCREEN.x, 11), Color(Pal.UI_BG.r, Pal.UI_BG.g, Pal.UI_BG.b, 0.78))
	var out := int(_stats.get("active", 0))
	var rescued := int(_stats.get("rescued", 0))
	var need := int(_stats.get("required", 0))
	var lost := int(_stats.get("lost", 0))
	var x := 4.0
	PixelFont.draw_text(ci, Vector2(x, 2), "OUT", Pal.UI_DIM)
	PixelFont.draw_text(ci, Vector2(x + 22, 2), str(out), Pal.UI_TEXT)
	x += 44
	PixelFont.draw_text(ci, Vector2(x, 2), "SAVED", Pal.UI_DIM)
	var in_col := Pal.MINT if rescued >= need else Pal.UI_TEXT
	in_col = in_col.lerp(Color.WHITE, float(_tile_pulse.get("in", 0.0)))
	PixelFont.draw_text(ci, Vector2(x + 34, 2), "%d/%d" % [rescued, need], in_col)
	x += 34 + PixelFont.text_width("%d/%d" % [rescued, need]) + 12
	PixelFont.draw_text(ci, Vector2(x, 2), "LOST", Pal.UI_DIM)
	PixelFont.draw_text(ci, Vector2(x + 28, 2), str(lost), Pal.BLOOD if lost > 0 else Pal.UI_TEXT)
	x += 48
	var waiting := int(_stats.get("total", 0)) - int(_stats.get("spawned", 0))
	PixelFont.draw_text(ci, Vector2(x, 2), "TO COME", Pal.UI_DIM)
	PixelFont.draw_text(ci, Vector2(x + 46, 2), str(waiting), Pal.UI_TEXT)
	# Hover readout in the middle: what the cursor is on.
	var label := ""
	if not _hover_tile.is_empty() and _mouse.y >= BAR_Y:
		label = _tile_label(_hover_tile)
	var title := "%02d %s" % [int(_stats.get("level_number", LevelState.current_level)), String(_stats.get("level_name", "")).to_upper()]
	if _speed > 1:
		title = ">>%d  " % _speed + title
	PixelFont.draw_text(ci, Vector2(SCREEN.x - 4 - PixelFont.text_width(title), 2), title, Pal.GOLD if _speed > 1 else Pal.UI_DIM)
	if not label.is_empty():
		PixelFont.draw_text_centered(ci, 372, 2, label, Pal.UI_TEXT)

func _tile_label(t: String) -> String:
	if JOBS.has(t):
		return "%s  [%d]  %d LEFT" % [JOB_LABELS[t], JOBS.find(t) + 1, int(_stats.get(JOB_STAT_KEYS[t], 0))]
	match t:
		"pause": return "PAUSE [SPACE]"
		"speed": return "SPEED %d× [F]" % _speed
		"restart": return "RESTART [R]"
		"menu": return "MENU [ESC]"
		"minimap": return "MAP - CLICK TO LOOK"
	return ""

func _draw_bar(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, BAR_Y, SCREEN.x, SCREEN.y - BAR_Y), Pal.UI_BG)
	ci.draw_rect(Rect2(0, BAR_Y, SCREEN.x, 1), Pal.UI_EDGE)
	var selected := String(_stats.get("selected_job", ""))
	for i in JOBS.size():
		var job: String = JOBS[i]
		var r := _job_rect(i)
		var count := int(_stats.get(JOB_STAT_KEYS[job], 0))
		var is_sel := job == selected
		var accent: Color = JOB_COLORS[job]
		var fill := Pal.UI_PANEL_LIGHT if is_sel else Pal.UI_PANEL
		if _hover_tile == job and not is_sel:
			fill = fill.lightened(0.06)
		_panel(ci, r, fill, accent if is_sel else Pal.UI_EDGE)
		var pulse := float(_tile_pulse.get(job, 0.0))
		if pulse > 0.0:
			ci.draw_rect(r.grow(-1), Color(accent.r, accent.g, accent.b, 0.35 * pulse))
		var empty_pulse := float(_tile_pulse.get("empty_" + job, 0.0))
		if empty_pulse > 0.0:
			ci.draw_rect(r.grow(-1), Color(Pal.BLOOD.r, Pal.BLOOD.g, Pal.BLOOD.b, 0.4 * empty_pulse))
		var mod := Color.WHITE if count > 0 else Color(0.45, 0.42, 0.5, 1.0)
		var anim: String = JOB_ICONS[job]
		var frame := int(_time * 8.0) if is_sel else 0
		if anim == "build":
			frame = 0
		SpriteAtlas.draw(ci, anim, frame, Vector2(r.position.x + 12, r.position.y + 29), 1.0, mod)
		PixelFont.draw_text(ci, r.position + Vector2(3, 3), str(i + 1), Pal.UI_DIM)
		var count_text := str(count)
		PixelFont.draw_text(ci, Vector2(r.end.x - 3 - PixelFont.text_width(count_text), r.end.y - 10), count_text, accent if count > 0 else Pal.UI_DIM, 1, Pal.INK)
		if is_sel:
			ci.draw_rect(Rect2(r.position.x + 2, r.end.y - 2, r.size.x - 4, 1), accent)
	var utils := ["pause", "speed", "restart", "menu"]
	for i in utils.size():
		var r := _util_rect(i)
		var active: bool = (utils[i] == "pause" and _paused) or (utils[i] == "speed" and _speed > 1)
		_panel(ci, r, Pal.UI_PANEL_LIGHT if active else (Pal.UI_PANEL.lightened(0.06) if _hover_tile == utils[i] else Pal.UI_PANEL), Pal.GOLD if active else Pal.UI_EDGE)
		_draw_util_icon(ci, utils[i], r.get_center().round(), Pal.GOLD if active else Pal.UI_TEXT)
	_draw_minimap(ci)

func _draw_util_icon(ci: CanvasItem, kind: String, c: Vector2, col: Color) -> void:
	match kind:
		"pause":
			ci.draw_rect(Rect2(c.x - 4, c.y - 5, 3, 10), col)
			ci.draw_rect(Rect2(c.x + 1, c.y - 5, 3, 10), col)
		"speed":
			for k in 2:
				for row in 9:
					var w := 4 - absi(row - 4)
					ci.draw_rect(Rect2(c.x - 6 + k * 6, c.y - 4 + row, w + 1, 1), col)
			PixelFont.draw_text(ci, c + Vector2(-2, 7), str(_speed), col)
		"restart":
			for a in 14:
				var ang := -0.6 + a * 0.36
				ci.draw_rect(Rect2(roundf(c.x + cos(ang) * 5), roundf(c.y + sin(ang) * 5), 1, 1), col)
			ci.draw_rect(Rect2(c.x + 3, c.y - 6, 3, 1), col)
			ci.draw_rect(Rect2(c.x + 5, c.y - 6, 1, 3), col)
		"menu":
			for k in 3:
				ci.draw_rect(Rect2(c.x - 5, c.y - 4 + k * 4, 10, 2), col)

func _rebuild_minimap() -> void:
	_minimap_rev = int(terrain.revision)
	var w := int(MINIMAP.size.x)
	var h := int(MINIMAP.size.y)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color("0b0910"))
	var tw := float(terrain.width)
	var th := float(terrain.height)
	var pal := Pal.biome(terrain.biome)
	var stone: Color = (pal["stone"] as Array)[1]
	var steel: Color = (pal["steel"] as Array)[1]
	for my in h:
		for mx in w:
			var sx := int((mx + 0.5) / w * tw)
			var y0 := int(float(my) / h * th)
			var y1 := int(float(my + 1) / h * th)
			var hit := 0
			for sy in range(y0, y1, 2):
				var m: int = terrain.material_at(sx, sy)
				if m != 0:
					hit = m
					break
			if hit != 0:
				var c := stone
				if hit == 2:
					c = steel
				elif hit == 3:
					c = Pal.GOLD
				elif hit == 4:
					c = (pal["crumble"] as Array)[1]
				img.set_pixel(mx, my, c)
	if _minimap_tex == null:
		_minimap_tex = ImageTexture.create_from_image(img)
	else:
		_minimap_tex.update(img)

func _draw_minimap(ci: CanvasItem) -> void:
	_panel(ci, MINIMAP.grow(1), Color("0b0910"), Pal.UI_EDGE)
	if _minimap_tex != null:
		ci.draw_texture(_minimap_tex, MINIMAP.position)
	if terrain == null:
		return
	var sx := MINIMAP.size.x / float(terrain.width)
	var sy := MINIMAP.size.y / float(terrain.height)
	# Hazard line.
	var hy := MINIMAP.position.y + LevelState.HAZARD_Y * sy
	var hk := String(LevelState.config().get("hazard", "miasma"))
	ci.draw_rect(Rect2(MINIMAP.position.x, hy, MINIMAP.size.x, MINIMAP.end.y - hy), Color(Pal.hazard(hk)["skin"], 0.9))
	# Exit and hatch.
	var e: Vector2 = level_controller.object_root.exit_pos
	ci.draw_rect(Rect2(MINIMAP.position.x + e.x * sx - 1, MINIMAP.position.y + e.y * sy - 3, 3, 3), Pal.MINT)
	var hpos: Vector2 = level_controller.object_root.spawn_portal_pos
	ci.draw_rect(Rect2(MINIMAP.position.x + hpos.x * sx - 1, MINIMAP.position.y + hpos.y * sy - 2, 3, 2), Pal.EMBER)
	# Skeletons.
	for s in minion_root.skeletons:
		if s.is_alive():
			var c := Pal.BONE
			if s.state == Skeleton.BLOCK:
				c = Pal.BLOCK_COLOR
			elif s.state == Skeleton.BUILD:
				c = Pal.GOLD
			elif s.state == Skeleton.DIG:
				c = Pal.DIG_COLOR
			ci.draw_rect(Rect2(roundf(MINIMAP.position.x + s.x * sx), roundf(MINIMAP.position.y + (s.y - 6) * sy), 1, 2), c)
	# View rectangle.
	var vx := MINIMAP.position.x + _view_left() * sx
	var vw := SCREEN.x * sx
	var vr := Rect2(roundf(vx), MINIMAP.position.y, roundf(vw), MINIMAP.size.y)
	ci.draw_rect(vr, Color(1, 1, 1, 0.75), false, 1.0)

func _intro_rect() -> Rect2:
	return Rect2(170, 16, 300, 50)

func _draw_intro(ci: CanvasItem) -> void:
	if _intro_time <= 0.0:
		return
	var a := clampf(_intro_time / 0.6, 0.0, 1.0)
	var r := _intro_rect()
	var hint := String(LevelState.config().get("hint", ""))
	var lines := PixelFont.wrap(hint.to_upper(), int(r.size.x) - 12)
	r.size.y = 30 + lines.size() * PixelFont.LINE_HEIGHT
	var fill := Pal.UI_PANEL
	fill.a = 0.92 * a
	ci.draw_rect(r.grow(1), Color(0, 0, 0, a))
	ci.draw_rect(r, Color(Pal.UI_EDGE.r, Pal.UI_EDGE.g, Pal.UI_EDGE.b, a))
	ci.draw_rect(r.grow(-1), fill)
	var title := "CHAMBER %d - %s" % [LevelState.current_level, String(LevelState.config().get("name", "")).to_upper()]
	PixelFont.draw_text_centered(ci, r.get_center().x, r.position.y + 5, title, Color(Pal.GOLD, a))
	for i in lines.size():
		PixelFont.draw_text_centered(ci, r.get_center().x, r.position.y + 16 + i * PixelFont.LINE_HEIGHT, lines[i], Color(Pal.UI_TEXT, a))
	var goal := "SAVE %d OF %d" % [int(LevelState.config().get("rescue_required", 0)), int(LevelState.config().get("minions", 0))]
	PixelFont.draw_text_centered(ci, r.get_center().x, r.end.y - 11, goal, Color(Pal.MINT, a))

func _draw_captions(ci: CanvasItem) -> void:
	for i in _captions.size():
		var c: Dictionary = _captions[i]
		var t := String(c["text"])
		var w := PixelFont.text_width(t) + 8
		var y := 292 - i * 12
		ci.draw_rect(Rect2(SCREEN.x * 0.5 - w * 0.5, y - 2, w, 11), Color(0, 0, 0, 0.7))
		PixelFont.draw_text_centered(ci, SCREEN.x * 0.5, y, t, Pal.UI_TEXT)

func _menu_button(ci: CanvasItem, r: Rect2, text: String, action: Callable, accent := Pal.UI_EDGE, text_col := Pal.UI_TEXT) -> void:
	var hot := r.has_point(_mouse)
	_panel(ci, r, Pal.UI_PANEL_LIGHT if hot else Pal.UI_PANEL, Pal.GOLD if hot else accent)
	PixelFont.draw_text_centered(ci, r.get_center().x, r.position.y + (r.size.y - 7) * 0.5, text, Pal.GOLD if hot else text_col)
	_menu_rows.append({"rect": r, "action": action})

func _dim_world(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, SCREEN.x, PLAY_H), Color(0, 0, 0, 0.55))

func _draw_menu(ci: CanvasItem) -> void:
	_dim_world(ci)
	var r := Rect2(220, 40, 200, 240)
	_panel(ci, r)
	PixelFont.draw_text_centered(ci, r.get_center().x, r.position.y + 8, "PAUSED", Pal.GOLD, 2, Pal.INK)
	var rows := [
		["RESUME", _close_menu],
		["RESTART CHAMBER", func() -> void: restart_requested.emit()],
		["CHAMBERS", _open_levels],
		["SOUND: %s" % ("OFF" if bool(_audio_settings["muted"]) else "ON"), _toggle_mute],
		["VOLUME: %d%%" % [100 - VOLUME_STEPS.find(float(_audio_settings["master_db"])) * 25], _cycle_volume],
		["REDUCED MOTION: %s" % ("ON" if bool(_accessibility_settings["reduced_motion"]) else "OFF"), _toggle_accessibility.bind("reduced_motion")],
		["HIGH CONTRAST: %s" % ("ON" if bool(_accessibility_settings["high_contrast"]) else "OFF"), _toggle_accessibility.bind("high_contrast")],
		["CAPTIONS: %s" % ("ON" if bool(_accessibility_settings["sound_captions"]) else "OFF"), _toggle_accessibility.bind("sound_captions")],
	]
	for i in rows.size():
		_menu_button(ci, Rect2(r.position.x + 16, r.position.y + 30 + i * 25, r.size.x - 32, 20), rows[i][0], rows[i][1])

func _draw_levels(ci: CanvasItem) -> void:
	_dim_world(ci)
	var r := Rect2(90, 20, 460, 290)
	_panel(ci, r)
	PixelFont.draw_text_centered(ci, r.get_center().x, r.position.y + 8, "CHAMBERS", Pal.GOLD, 2, Pal.INK)
	var levels := LevelState.all_levels()
	for i in levels.size():
		var cfg: Dictionary = levels[i]
		var n := int(cfg["number"])
		var col := i / 6
		var row := i % 6
		var br := Rect2(r.position.x + 14 + col * 220, r.position.y + 32 + row * 36, 212, 30)
		var done := _progress.has(n)
		var label := "%02d %s" % [n, String(cfg["name"]).to_upper()]
		_menu_button(ci, br, label, func() -> void: level_selected.emit(n), Pal.MINT_DARK if done else Pal.UI_EDGE, Pal.MINT if n == LevelState.current_level else Pal.UI_TEXT)
		if done:
			PixelFont.draw_text(ci, Vector2(br.end.x - 22, br.end.y - 9), str(_progress[n]), Pal.MINT)
	_menu_button(ci, Rect2(r.get_center().x - 40, r.end.y - 22, 80, 16), "BACK", func() -> void: _mode = "menu")

func _draw_result(ci: CanvasItem) -> void:
	_dim_world(ci)
	var r := Rect2(180, 70, 280, 150)
	_panel(ci, r)
	var s := _result_stats
	var title := "CHAMBER CLEARED" if _result_success else "THE CRYPT CLAIMS THEM"
	PixelFont.draw_text_centered(ci, r.get_center().x, r.position.y + 12, title, Pal.MINT if _result_success else Pal.BLOOD, 2, Pal.INK)
	var rescued := int(s.get("rescued", 0))
	var total := int(s.get("total", 0))
	var need := int(s.get("required", 0))
	PixelFont.draw_text_centered(ci, r.get_center().x, r.position.y + 40, "SAVED %d OF %d  (NEEDED %d)" % [rescued, total, need], Pal.UI_TEXT)
	# A row of little skulls: saved in bone, lost in dark.
	var sx := r.get_center().x - total * 4.5
	for i in total:
		var c := Pal.BONE if i < rescued else Pal.UI_EDGE
		ci.draw_rect(Rect2(sx + i * 9, r.position.y + 56, 5, 4), c)
		ci.draw_rect(Rect2(sx + i * 9 + 1, r.position.y + 60, 3, 2), c)
		if i < rescued:
			ci.draw_rect(Rect2(sx + i * 9 + 3, r.position.y + 57, 1, 1), Pal.EYE)
	PixelFont.draw_text_centered(ci, r.get_center().x, r.position.y + 72, "SCORE %d" % int(s.get("score", 0)), Pal.GOLD)
	var by := r.end.y - 34
	if _result_success and LevelState.has_next_level():
		_menu_button(ci, Rect2(r.position.x + 20, by, 76, 20), "RETRY", func() -> void: restart_requested.emit())
		_menu_button(ci, Rect2(r.position.x + 102, by, 76, 20), "CHAMBERS", _open_levels)
		_menu_button(ci, Rect2(r.position.x + 184, by, 76, 20), "NEXT", func() -> void: next_requested.emit(), Pal.MINT_DARK, Pal.MINT)
	else:
		_menu_button(ci, Rect2(r.position.x + 40, by, 90, 20), "RETRY", func() -> void: restart_requested.emit(), Pal.GOLD if not _result_success else Pal.UI_EDGE)
		_menu_button(ci, Rect2(r.position.x + 150, by, 90, 20), "CHAMBERS", _open_levels)
	PixelFont.draw_text_centered(ci, r.get_center().x, r.end.y - 10, "ENTER TO CONTINUE", Pal.UI_DIM)

func _draw_cursor(ci: CanvasItem) -> void:
	if _mouse.x < -50 or DisplayServer.get_name() == "headless":
		return
	var p := _mouse.round()
	if mouse_over_playfield():
		var s = _hover.get("skeleton")
		var col := Pal.UI_TEXT
		if s != null:
			col = Pal.GOLD if bool(_hover.get("valid", false)) else Pal.BLOOD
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
			var lx := p.x + 8
			if lx + PixelFont.text_width(label) > SCREEN.x - 2:
				lx = p.x - 8 - PixelFont.text_width(label)
			PixelFont.draw_text(ci, Vector2(lx, p.y + 6), label, col, 1, Pal.INK)
	else:
		var arrow := ["X....", "XX...", "XOX..", "XOOX.", "XOOOX", "XOXXX", "XX...", "X...."]
		for y in arrow.size():
			for x in 5:
				var ch: String = arrow[y][x]
				if ch != ".":
					ci.draw_rect(Rect2(p.x + x, p.y + y, 1, 1), Pal.INK if ch == "X" else Pal.UI_TEXT)
