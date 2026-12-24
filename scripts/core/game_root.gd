extends Node2D

# Top-level glue for a chamber: camera (edge-scroll, drag, keys, minimap jumps,
# shake), the sound and feedback mapping for world events, and routing HUD
# requests to the level controller and the other screens.

const LevelState := preload("res://scripts/core/level_state.gd")
const Settings := preload("res://scripts/core/settings.gd")
const Progress := preload("res://scripts/core/progress.gd")
const Music := preload("res://scripts/audio/music.gd")
const Wipe := preload("res://scripts/ui/wipe.gd")
const MAP_SCENE := "res://scenes/MapScreen.tscn"
const TITLE_SCENE := "res://scenes/TitleScreen.tscn"
const SCREEN := Vector2(640, 360)
const CAMERA_PAN_SPEED := 300.0
const EDGE_SCROLL_MARGIN := 5.0

@onready var level_controller: Node = $LevelController
@onready var game_ui: CanvasLayer = $GameUI
@onready var sfx: Node = $SfxPlayer
@onready var camera: Camera2D = $Camera2D

var _cam_x := 320.0
var _cam_target := INF
var _shake_time := 0.0
var _shake_strength := 0.0
var _shake_rng := RandomNumberGenerator.new()
var _danger_timer := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shake_rng.randomize()
	print("GameRoot ready")
	camera.anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	camera.position_smoothing_enabled = false
	# Open on the hatch so the first skeleton is in view.
	_cam_x = _clamp_cam(float(LevelState.config().get("spawn_position", Vector2(320, 0)).x) + 200.0)
	_apply_camera()
	var mr: Node = level_controller.minion_root
	level_controller.stats_changed.connect(game_ui.update_stats)
	level_controller.level_finished.connect(_on_level_finished)
	level_controller.sfx_requested.connect(_on_world_sfx)
	level_controller.note_requested.connect(_on_note)
	level_controller.rewound.connect(game_ui.on_rewound)
	mr.blast.connect(func(_at: Vector2) -> void: _kick_camera(5.0, 0.35))
	game_ui.ui_sound.connect(func(id: String, variant: int) -> void: sfx.play(id, 0.0, variant))
	game_ui.restart_requested.connect(func() -> void: Music.get_player(self).stop_jingle(); level_controller.restart_level())
	game_ui.next_requested.connect(func() -> void: Music.get_player(self).stop_jingle(); level_controller.next_level())
	game_ui.map_requested.connect(_go.bind(MAP_SCENE))
	game_ui.title_requested.connect(_go.bind(TITLE_SCENE))
	game_ui.finish_requested.connect(level_controller.finish_early)
	game_ui.pause_toggled.connect(func() -> void: _set_paused(not mr.paused))
	game_ui.step_requested.connect(_step)
	game_ui.rewind_requested.connect(_rewind)
	game_ui.speed_requested.connect(func(m: float) -> void: mr.speed = m)
	game_ui.job_selected.connect(func(job: String) -> void: sfx.play("job_select"); level_controller.set_selected_job(job))
	game_ui.camera_jump_requested.connect(func(x: float) -> void: _cam_x = _clamp_cam(x); _apply_camera())
	game_ui.camera_drag_requested.connect(func(dx: float) -> void: _cam_x = _clamp_cam(_cam_x + dx); _apply_camera())
	game_ui.settings_changed.connect(_apply_settings)
	game_ui.update_stats(level_controller.get_stats())
	game_ui.setup(level_controller, camera)
	_apply_settings()
	var place := String(LevelState.config().get("biome", "crypt"))
	sfx.set_place(place)
	var music := Music.get_player(self)
	music.play_track("song_%02d" % LevelState.current_level)
	sfx.set_key(Music.song(LevelState.current_level))
	music.set_dim(false)
	Progress.remember(LevelState.current_level)
	Wipe.open(self)
	_maybe_capture_screenshot()

func _process(delta: float) -> void:
	_update_camera_pan(delta)
	_update_camera_feedback(delta)
	_danger_timer += delta
	if _danger_timer > 0.16:
		_danger_timer = 0.0
		var danger := 0.0
		for s in level_controller.minion_root.skeletons:
			if s.is_alive():
				danger = maxf(danger, clampf((float(s.y) - 215.0) / 80.0, 0.0, 1.0))
		sfx.set_danger(danger)

func _go(scene: String) -> void:
	Music.get_player(self).stop_jingle()
	Wipe.close_to(self, scene)

func _set_paused(on: bool) -> void:
	level_controller.minion_root.paused = on
	game_ui.set_paused(on)
	Music.get_player(self).set_dim(on)

func _step() -> void:
	if not level_controller.minion_root.paused:
		_set_paused(true)
	level_controller.minion_root.step_once()

func _rewind(seconds: float) -> void:
	if not level_controller.minion_root.can_rewind():
		sfx.play("denied")
		return
	sfx.play("rewind")
	Music.get_player(self).stop_jingle()
	level_controller.rewind(seconds)
	_set_paused(true)

func _on_level_finished(success: bool, stats: Dictionary) -> void:
	game_ui.show_level_finished(success, stats)

# ---------------------------------------------------------------- camera ----

func _clamp_cam(x: float) -> float:
	var w := float(level_controller.level_width)
	if w <= SCREEN.x:
		return w * 0.5
	return clampf(x, SCREEN.x * 0.5, w - SCREEN.x * 0.5)

func _apply_camera() -> void:
	camera.position = Vector2(roundf(_cam_x), SCREEN.y * 0.5)

func _update_camera_pan(delta: float) -> void:
	var pan := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		pan -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		pan += 1.0
	if game_ui.mouse_over_playfield() and DisplayServer.window_is_focused():
		var m: Vector2 = game_ui.mouse_position()
		if m.x <= EDGE_SCROLL_MARGIN:
			pan -= 1.0
		elif m.x >= SCREEN.x - 1 - EDGE_SCROLL_MARGIN:
			pan += 1.0
	if pan == 0.0:
		return
	_cam_x = _clamp_cam(_cam_x + pan * CAMERA_PAN_SPEED * delta)
	_apply_camera()

func _kick_camera(strength: float, duration: float) -> void:
	if bool(Settings.access["reduced_motion"]):
		return
	_shake_strength = maxf(_shake_strength, strength)
	_shake_time = maxf(_shake_time, duration)

func _update_camera_feedback(delta: float) -> void:
	if _shake_time <= 0.0:
		camera.offset = Vector2.ZERO
		return
	_shake_time = maxf(0.0, _shake_time - delta)
	var fade := clampf(_shake_time / 0.25, 0.0, 1.0)
	camera.offset = (Vector2(_shake_rng.randf_range(-1.0, 1.0), _shake_rng.randf_range(-1.0, 1.0)) * _shake_strength * fade).round()
	_shake_strength = maxf(0.0, _shake_strength - delta * 8.0)

# -------------------------------------------------------------- feedback ----

func _on_world_sfx(sound_id: String, world_position: Vector2) -> void:
	sfx.play_at(sound_id, world_position)
	game_ui.show_sound_caption(sound_id, 0.0 if world_position == Vector2.INF else world_position.x - _cam_x)
	match sound_id:
		"styx_impact", "magma_hiss": _kick_camera(1.5, 0.18)
		"collapse": _kick_camera(3.0, 0.4)

func _on_note(sound_id: String, step: int, world_position: Vector2) -> void:
	sfx.play_note(sound_id, step, world_position)
	game_ui.show_sound_caption(sound_id, world_position.x - _cam_x)
	if sound_id == "exit_rescue":
		game_ui.play_feedback("rescue")

func _apply_settings() -> void:
	Music.calm = 0.25 if bool(Settings.access["reduced_motion"]) else 1.0
	sfx.apply_mix()
	var settings: Dictionary = Settings.access
	for n in [level_controller.terrain_root, level_controller.object_root, level_controller.background, level_controller.hazard, level_controller.glow]:
		n.set_accessibility_settings(settings)
	level_controller.particles.reduced_motion = bool(settings["reduced_motion"])

func _maybe_capture_screenshot() -> void:
	var screenshot_path := OS.get_environment("MMM_SCREENSHOT_PATH")
	if screenshot_path.is_empty():
		return
	await get_tree().process_frame
	var delay := OS.get_environment("MMM_SCREENSHOT_DELAY").to_float()
	await get_tree().create_timer(delay if delay > 0.0 else 1.5).timeout
	# Capture only after the renderer finishes a frame.
	await RenderingServer.frame_post_draw
	var texture := get_viewport().get_texture()
	var image := texture.get_image() if texture != null else null
	if image == null:
		push_warning("Screenshot skipped: viewport image unavailable")
	else:
		var err := image.save_png(screenshot_path)
		print("Screenshot saved: %s err=%s" % [screenshot_path, err])
	if OS.get_environment("MMM_EXIT_AFTER_SCREENSHOT") == "1":
		get_tree().quit()
