extends SceneTree

# Plays chambers through the real game window: it presses the skill keys, moves
# the pointer and clicks, and only wins if the HUD's own picking lets it. The
# clock is stepped by hand so a whole chamber takes a few seconds, and it saves
# screenshots along the way.
#
#   MMM_LEVELS=1,2 MMM_BOT_OUT=tmp/bot godot --path . -s scripts/tools/playtest_bot.gd
#
# Plans come from tests/solutions.gd.

const LevelState := preload("res://scripts/core/level_state.gd")
const Progress := preload("res://scripts/core/progress.gd")
const Settings := preload("res://scripts/core/settings.gd")
const Jobs := preload("res://scripts/core/jobs.gd")
const GAME := preload("res://scenes/GameRoot.tscn")
const Solutions := preload("res://tests/solutions.gd")
const TICKS_PER_FRAME := 5
const SHOT_EVERY := 30 * 15

var _out := ""
var _game: Node
var _shot_frames := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Progress.persist = false
	Settings.persist = false
	_out = OS.get_environment("MMM_BOT_OUT")
	if _out.is_empty():
		_out = "res://tmp/bot"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var wanted := OS.get_environment("MMM_LEVELS").split(",", false)
	var failed := 0
	for n in LevelState.LEVELS.keys():
		if wanted.is_empty() or str(n) in wanted:
			if not await _play(n):
				failed += 1
	print("BOT DONE: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _to_window(p: Vector2) -> Vector2:
	# Injected events arrive in window pixels and are scaled into the viewport.
	return p * Vector2(DisplayServer.window_get_size()) / Vector2(640, 360)

func _move(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _to_window(p)
	ev.global_position = ev.position
	Input.parse_input_event(ev)

func _click(p: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = _to_window(p)
		ev.global_position = ev.position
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
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [ProjectSettings.globalize_path(_out), name])

func _find(mr: Node, step: Array):
	var releasing := String(step[0]) == "release"
	for s in mr.skeletons:
		if absi(s.x - int(step[1])) > (6 if releasing else 1) or absi(s.y - int(step[2])) > 5 or not s.is_alive():
			continue
		if releasing:
			if s.state == s.BLOCK:
				return s
		elif s.dir == int(step[3]) and s.state != s.BLOCK or (s.state == s.BLOCK and step[0] == "blaster"):
			if mr.is_valid_target(s, String(step[0])):
				return s
	return null

func _play(n: int) -> bool:
	LevelState.goto(n)
	_game = GAME.instantiate()
	root.add_child(_game)
	await process_frame
	var mr: Node = _game.get_node("LevelController/MinionRoot")
	var level: Node = _game.get_node("LevelController")
	var ui: Node = _game.get_node("GameUI")
	var cam: Camera2D = _game.get_node("Camera2D")
	for i in 40:
		await process_frame
	await _shot("%02d_a_intro" % n)
	mr.paused = true
	var plan: Array = (Solutions.STEPS.get(n, []) as Array).duplicate(true)
	var ticks := 0
	var clicks := 0
	var misses := 0
	while not level.finished and ticks < 30 * 200:
		for i in TICKS_PER_FRAME:
			mr.step_once()
			ticks += 1
			level._process(0.0)
			if level.finished:
				break
			if plan.is_empty():
				continue
			var step: Array = plan[0]
			if String(step[0]) == "wait":
				step[1] = int(step[1]) - 1
				if int(step[1]) <= 0:
					plan.pop_front()
				continue
			var target = _find(mr, step)
			if target == null:
				continue
			# The spot is reached: do what a hand would do.
			var job := "blocker" if String(step[0]) == "release" else String(step[0])
			if mr.selected_job != job:
				_key(KEY_1 + Jobs.ORDER.find(job))
				await process_frame
			if absf(cam.get_screen_center_position().x - target.x) > 230.0:
				ui.camera_jump_requested.emit(float(target.x))
				await process_frame
			var at: Vector2 = Vector2(target.x, target.y - 9) - cam.get_screen_center_position() + Vector2(320, 180)
			_move(at - Vector2(3 * target.dir, 0))
			await process_frame
			_move(at)
			await process_frame
			await process_frame
			if clicks == 0 or job in ["blaster", "miner", "tunneler"]:
				await _shot("%02d_b_%s_%d" % [n, job, plan.size()])
			_click(at)
			clicks += 1
			await process_frame
			await process_frame
			if (target.state == target.BLOCK) == (String(step[0]) == "release") and job == "blocker" or (job != "blocker" and mr.hovered == target and mr.is_valid_target(target, job) and mr.charges(job) > 0 and not (job in ["builder"])):
				misses += 1
			plan.pop_front()
		await process_frame
		if ticks % SHOT_EVERY < TICKS_PER_FRAME:
			if not mr.skeletons.is_empty():
				ui.camera_jump_requested.emit(float(mr.skeletons[mr.skeletons.size() / 2].x))
				await process_frame
			await _shot("%02d_c_%03d" % [n, ticks / 30])
	for i in 150:
		await process_frame
	await _shot("%02d_z_end" % n)
	print("BOT L%02d %-24s %s saved %d/%d stars %d, clicks %d, missed %d%s" % [n, level.level_name, "WON " if level.success else "LOST",
		mr.rescued_count, mr.total_to_spawn, level.stars_for(mr.rescued_count), clicks, misses, "" if plan.is_empty() else " LEFT %s" % str(plan)])
	var ok: bool = level.success and plan.is_empty()
	_game.queue_free()
	await process_frame
	return ok
