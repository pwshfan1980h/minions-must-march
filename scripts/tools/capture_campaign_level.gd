extends SceneTree

# Boots a campaign level for screenshot capture (see MMM_SCREENSHOT_PATH in
# game_root.gd). Optional env:
#   MMM_LEVEL=n              level to load
#   MMM_CAPTURE_SPEED=n      fast-forward multiplier while waiting
#   MMM_CAPTURE_CAMERA_X=x   world x to centre the camera on
#   MMM_CAPTURE_MENU=menu|levels
#   MMM_CAPTURE_RESULT=success|failure
#   MMM_CAPTURE_ACCESSIBILITY=1   high contrast + captions

const LevelState := preload("res://scripts/core/level_state.gd")
const GAME_ROOT_SCENE := preload("res://scenes/GameRoot.tscn")

func _initialize() -> void:
	var requested := OS.get_environment("MMM_LEVEL").to_int()
	LevelState.goto(requested if requested > 0 else 1)
	var game_root := GAME_ROOT_SCENE.instantiate()
	root.add_child(game_root)
	call_deferred("_prepare", game_root)

func _prepare(game_root: Node) -> void:
	await process_frame
	var ui := game_root.get_node("GameUI")
	var speed := OS.get_environment("MMM_CAPTURE_SPEED").to_int()
	if speed > 1:
		game_root.get_node("LevelController/MinionRoot").speed = speed
	var cam_x := OS.get_environment("MMM_CAPTURE_CAMERA_X")
	if not cam_x.is_empty():
		ui.camera_jump_requested.emit(cam_x.to_float())
	if OS.get_environment("MMM_CAPTURE_ACCESSIBILITY") == "1":
		ui.call("_toggle_accessibility", "high_contrast")
		ui.call("_toggle_accessibility", "sound_captions")
		ui.call("show_sound_caption", "styx_impact", -260.0)
	match OS.get_environment("MMM_CAPTURE_MENU"):
		"menu": ui.call("_open_menu")
		"levels": ui.call("_open_levels")
	var result_mode := OS.get_environment("MMM_CAPTURE_RESULT")
	if result_mode == "success" or result_mode == "failure":
		ui.call("show_level_finished", result_mode == "success", {
			"rescued": 10, "total": 12, "required": 10, "score": 1125, "level_number": LevelState.current_level,
		})
