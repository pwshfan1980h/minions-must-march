extends SceneTree

# A playtest bot that plays a level through real input events (mouse motion,
# clicks, keys) in a visible window, exactly as a player would: it scrolls
# the camera toward the action, hovers the crowd and clicks when the cursor's
# chosen target is the one it wants. It saves screenshots along the way.
#
#   MMM_LEVEL=1 MMM_BOT_OUT=tmp/bot godot --path . -s scripts/tools/playtest_bot.gd
#
# Plans reuse the solution format from tests/level_solutions_check.gd:
# [skill, world x, ground row y, direction].

const LevelState := preload("res://scripts/core/level_state.gd")
const GAME_ROOT_SCENE := preload("res://scenes/GameRoot.tscn")
const Solutions := preload("res://tests/level_solutions_check.gd")
const KEYS := {"blocker": KEY_1, "builder": KEY_2, "digger": KEY_3, "featherfall": KEY_4}

var _game: Node
var _out := ""
var _log: Array[String] = []

func _initialize() -> void:
	var n := maxi(1, OS.get_environment("MMM_LEVEL").to_int())
	LevelState.goto(n)
	_out = OS.get_environment("MMM_BOT_OUT")
	if _out.is_empty():
		_out = "tmp/bot"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + _out))
	_game = GAME_ROOT_SCENE.instantiate()
	root.add_child(_game)
	call_deferred("_play", n, Solutions.SOLUTIONS.get(n, []))

func _screen_pos(world: Vector2) -> Vector2:
	var cam: Camera2D = _game.get_node("Camera2D")
	return world - cam.get_screen_center_position() + Vector2(320, 180)

func _to_window(p: Vector2) -> Vector2:
	# Injected events arrive in window pixels and are scaled into the viewport.
	return p * Vector2(DisplayServer.window_get_size()) / Vector2(640, 360)

func _move_mouse(p: Vector2) -> void:
	p = _to_window(p)
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	Input.parse_input_event(ev)

func _click(p: Vector2) -> void:
	p = _to_window(p)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = p
		ev.global_position = p
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		Input.parse_input_event(ev)

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://%s/%s.png" % [_out, name]))

func _play(n: int, plan: Array) -> void:
	var ui: Node = _game.get_node("GameUI")
	var mr: Node = _game.get_node("LevelController/MinionRoot")
	var level: Node = _game.get_node("LevelController")
	await process_frame
	await _shot("00_start")
	var step := 0
	var frames := 0
	var clicks := 0
	var misses := 0
	while not level.finished and frames < 60 * 150:
		await process_frame
		frames += 1
		if step >= plan.size():
			if frames % 300 == 0:
				await _shot("%02d_wait_%d" % [step + 1, frames / 60])
			continue
		var job: String = plan[step][0]
		var target := Vector2(plan[step][1], plan[step][2])
		var dir: int = plan[step][3]
		# Keep the camera on the spot like a player would (via the minimap).
		var cam_x: float = _game.get_node("Camera2D").get_screen_center_position().x
		if absf(cam_x - target.x) > 200.0:
			ui.camera_jump_requested.emit(target.x)
		if mr.selected_job != job:
			_key(KEYS[job])
		# Hover a fixed point a little above the target floor, facing the crowd.
		var hover := _screen_pos(target + Vector2(0, -9))
		_move_mouse(hover - Vector2(dir, 0))
		_move_mouse(hover)
		await process_frame
		var h = mr.hovered
		if h != null and mr.hover_valid and absi(h.x - int(target.x)) <= 1 and h.dir == dir and absi(h.y - int(target.y)) <= 2:
			await _shot("%02d_hover_%s" % [step + 1, job])
			var before: int = mr.charges(job)
			_click(hover)
			await process_frame
			await process_frame
			clicks += 1
			if mr.charges(job) < before:
				_log.append("step %d: %s assigned at (%d,%d) after %.1fs" % [step + 1, job, h.x, h.y, frames / 60.0])
				step += 1
				await _shot("%02d_after_%s" % [step, job])
			else:
				misses += 1
	await _shot("99_end")
	print("\n".join(_log))
	print("BOT L%02d %s: %s saved %d/%d, clicks %d, missed clicks %d" % [n, level.level_name,
		"WON" if level.success else "LOST", mr.rescued_count, mr.total_to_spawn, clicks, misses])
	quit(0 if level.success else 1)
