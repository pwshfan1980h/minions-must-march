extends Node2D

# Top-level glue: camera (edge-scroll, drag, keys, minimap jumps, shake), the
# sound/feedback mapping for world events, and routing HUD requests to the
# level controller.

const LevelState := preload("res://scripts/core/level_state.gd")
const SCREEN := Vector2(640, 360)
const CAMERA_PAN_SPEED := 260.0
const EDGE_SCROLL_MARGIN := 6.0

@onready var level_controller: Node = $LevelController
@onready var game_ui: CanvasLayer = $GameUI
@onready var sfx: Node = $SfxPlayer
@onready var camera: Camera2D = $Camera2D

var _cam_x := 320.0
var _shake_time := 0.0
var _shake_strength := 0.0
var _shake_rng := RandomNumberGenerator.new()
var _reduced_motion := false
var _proximity_update_elapsed := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shake_rng.randomize()
	print("Minions Must March: GameRoot ready")
	camera.anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	camera.position_smoothing_enabled = false
	# Open on the hatch so the first skeleton is in view.
	_cam_x = _clamp_cam(float(LevelState.config().get("spawn_position", Vector2(320, 0)).x) + 120.0)
	_apply_camera()
	game_ui.setup(level_controller, camera)
	level_controller.stats_changed.connect(game_ui.update_stats)
	level_controller.level_finished.connect(game_ui.show_level_finished)
	level_controller.sfx_requested.connect(_on_world_sfx_requested)
	game_ui.restart_requested.connect(level_controller.restart_level)
	game_ui.next_requested.connect(level_controller.next_level)
	game_ui.level_selected.connect(level_controller.select_level)
	game_ui.pause_toggled.connect(_toggle_pause_inspect)
	game_ui.speed_requested.connect(_set_march_speed)
	game_ui.job_selected.connect(_on_job_selected)
	game_ui.camera_jump_requested.connect(func(x: float) -> void: _cam_x = _clamp_cam(x); _apply_camera())
	game_ui.camera_drag_requested.connect(func(dx: float) -> void: _cam_x = _clamp_cam(_cam_x + dx); _apply_camera())
	game_ui.audio_settings_changed.connect(sfx.apply_mix_settings)
	game_ui.accessibility_settings_changed.connect(_apply_accessibility_settings)
	sfx.set_biome_profile(String(LevelState.config().get("biome", "crypt")))
	sfx.apply_mix_settings(game_ui.get_audio_settings())
	_apply_accessibility_settings(game_ui.get_accessibility_settings())
	game_ui.update_stats(level_controller.get_stats())
	_maybe_capture_screenshot()

func _process(delta: float) -> void:
	_update_camera_pan(delta)
	_update_camera_feedback(delta)
	_update_styx_soundscape(delta)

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

func _on_world_sfx_requested(sound_id: String, world_position: Vector2) -> void:
	sfx.play_at(sound_id, world_position)
	game_ui.show_sound_caption(sound_id, 0.0 if world_position == Vector2.INF else world_position.x - _cam_x)
	match sound_id:
		"styx_impact":
			_kick_camera(2.5, 0.25)
		"digger_crack":
			_kick_camera(0.8, 0.10)
		"level_fail":
			_kick_camera(2.0, 0.25)
			game_ui.play_feedback("failure")
		"exit_rescue":
			game_ui.play_feedback("rescue")

func _kick_camera(strength: float, duration: float) -> void:
	if _reduced_motion:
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
	_shake_strength = maxf(0.0, _shake_strength - delta * 6.0)

func _apply_accessibility_settings(settings: Dictionary) -> void:
	_reduced_motion = bool(settings.get("reduced_motion", false))
	if _reduced_motion:
		_shake_time = 0.0
		camera.offset = Vector2.ZERO
	for n in [level_controller.terrain_root, level_controller.object_root, level_controller.background, level_controller.hazard, level_controller.glow]:
		if n.has_method("set_accessibility_settings"):
			n.set_accessibility_settings(settings)
	level_controller.particles.reduced_motion = _reduced_motion

func _update_styx_soundscape(delta: float) -> void:
	_proximity_update_elapsed += delta
	if _proximity_update_elapsed < 0.16:
		return
	_proximity_update_elapsed = 0.0
	var proximity := 0.0
	for s in level_controller.minion_root.skeletons:
		if s.is_alive():
			proximity = maxf(proximity, clampf((float(s.y) - 200.0) / 98.0, 0.0, 1.0))
	sfx.set_styx_proximity(proximity)

func _on_job_selected(job_id: String) -> void:
	sfx.play("job_select")
	level_controller.set_selected_job(job_id)

func _toggle_pause_inspect() -> void:
	var mr: Node = level_controller.minion_root
	mr.paused = not mr.paused
	game_ui.set_pause_inspect(mr.paused)

func _set_march_speed(multiplier: float) -> void:
	level_controller.minion_root.speed = int(clampf(multiplier, 1.0, 3.0))

func _maybe_capture_screenshot() -> void:
	var screenshot_path := OS.get_environment("MMM_SCREENSHOT_PATH")
	if screenshot_path.is_empty():
		return
	await get_tree().process_frame
	var delay := OS.get_environment("MMM_SCREENSHOT_DELAY").to_float()
	if delay <= 0.0:
		delay = 1.5
	await get_tree().create_timer(delay).timeout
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
