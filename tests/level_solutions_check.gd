extends SceneTree

# Replays a scripted solution for every campaign level on the pure sim (no
# rendering) and asserts it is won; also asserts that doing nothing loses.
# Each step waits for a skeleton that can take the skill at (x, ground row y)
# facing `dir`, then assigns it: the same thing a player's click does.
#
#   godot --headless --path . -s tests/level_solutions_check.gd

const LevelState := preload("res://scripts/core/level_state.gd")
const LEVEL_SCENE := preload("res://scenes/LevelController.tscn")
const LevelController := preload("res://scripts/core/level_controller.gd")
const MAX_TICKS := 30 * 150

const SOLUTIONS := {
	1: [["builder", 392, 224, 1]],
	2: [["builder", 392, 224, 1]],
	3: [["blocker", 200, 224, -1]],
	4: [["builder", 194, 240, 1], ["builder", 324, 216, 1]],
	5: [["builder", 408, 224, 1]],
	6: [["digger", 316, 160, 1]],
	7: [["digger", 432, 160, -1], ["builder", 270, 216, -1]],
	8: [["builder", 262, 224, 1], ["builder", 498, 200, 1]],
	9: [["digger", 246, 144, 1], ["builder", 398, 208, 1]],
	10: [["digger", 282, 144, 1], ["builder", 438, 208, 1]],
	11: [["blocker", 180, 208, -1], ["builder", 444, 208, 1]],
	12: [["digger", 266, 128, 1], ["builder", 394, 192, 1], ["builder", 594, 168, 1]],
}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	LevelController.persist_progress = false
	var failures := 0
	for n in SOLUTIONS.keys():
		var solved := _play(n, SOLUTIONS[n])
		var idle := _play(n, [])
		var ok: bool = solved["success"] and not idle["success"]
		print("%s L%02d %-24s solved: %s saved %d/%d (need %d) in %.1fs | idle: %s saved %d%s" % [
			"PASS" if ok else "FAIL", n, LevelState.LEVELS[n]["name"],
			"WON " if solved["success"] else "LOST", solved["rescued"], solved["total"], solved["required"], solved["seconds"],
			"WON" if idle["success"] else "lost", idle["rescued"], "" if solved["pending"].is_empty() else "  unused steps: %s" % str(solved["pending"])])
		if not ok:
			failures += 1
	if failures > 0:
		push_error("%d level(s) failed the solution replay" % failures)
		quit(1)
	else:
		print("PASS: all %d levels are winnable and lose when left alone" % SOLUTIONS.size())
		quit(0)

func _play(n: int, steps: Array) -> Dictionary:
	LevelState.goto(n)
	var level := LEVEL_SCENE.instantiate()
	root.add_child(level)
	level.set_process(false)
	var mr: Node = level.minion_root
	mr.set_process(false)
	var pending := steps.duplicate(true)
	var ticks := 0
	while ticks < MAX_TICKS and not level.finished:
		mr.sim_tick()
		ticks += 1
		if not pending.is_empty():
			var step: Array = pending[0]
			for s in mr.skeletons:
				if absi(s.x - int(step[1])) <= 1 and absi(s.y - int(step[2])) <= 2 and s.dir == int(step[3]) and mr.is_valid_target(s, String(step[0])):
					mr.set_selected_job(String(step[0]))
					if mr.assign(s, String(step[0])):
						pending.pop_front()
					break
		level._process(0.0)
		if OS.get_environment("MMM_TRACE") == str(n) and not steps.is_empty() and ticks % 15 == 0:
			var parts := []
			for s in mr.skeletons:
				parts.append("%d:%s(%d,%d)%s" % [s.id, s.state_name(), s.x, s.y, ">" if s.dir > 0 else "<"])
			print("t=%.1f %s pending=%d" % [ticks / 30.0, " ".join(parts), pending.size()])
	var result := {
		"success": level.success,
		"rescued": mr.rescued_count,
		"total": mr.total_to_spawn,
		"required": level.rescue_required,
		"seconds": ticks / 30.0,
		"pending": pending,
	}
	level.free()
	return result
