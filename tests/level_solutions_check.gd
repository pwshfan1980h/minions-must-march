extends SceneTree

# Replays the scripted solution for every chamber on the pure sim (no
# rendering) and asserts it wins; also asserts that doing nothing loses.
#
#   godot --headless --path . -s tests/level_solutions_check.gd
#   MMM_ONLY=12 MMM_TRACE=1 ...   one chamber, with a log of who is where

const LevelState := preload("res://scripts/core/level_state.gd")
const LEVEL_SCENE := preload("res://scenes/LevelController.tscn")
const Progress := preload("res://scripts/core/progress.gd")
const Solutions := preload("res://tests/solutions.gd")
const MAX_TICKS := 30 * 200

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Progress.persist = false
	var only := OS.get_environment("MMM_ONLY").split(",", false)
	var failures := 0
	for n in LevelState.LEVELS.keys():
		if not only.is_empty() and str(n) not in only:
			continue
		var cfg: Dictionary = LevelState.LEVELS[n]
		var solved := _play(n, Solutions.STEPS.get(n, []))
		var idle := _play(n, [])
		var goals := LevelState.star_goals(cfg)
		var ok: bool = solved["success"] and not idle["success"] and solved["rescued"] >= goals[2] and solved["pending"].is_empty()
		print("%s L%02d %-24s solved: %s saved %d/%d (stars at %s) in %.0fs | idle: %s saved %d%s" % [
			"PASS" if ok else "FAIL", n, cfg["name"], "WON " if solved["success"] else "LOST", solved["rescued"], solved["total"], str(goals), solved["seconds"],
			"WON" if idle["success"] else "lost", idle["rescued"], "" if solved["pending"].is_empty() else "  STUCK AT %s" % str(solved["pending"])])
		if not ok:
			failures += 1
	if failures > 0:
		push_error("%d chamber(s) failed the solution replay" % failures)
		quit(1)
	else:
		print("PASS: every chamber can be won with three stars, and is lost when left alone")
		quit(0)

func _play(n: int, steps: Array) -> Dictionary:
	LevelState.goto(n)
	var level := LEVEL_SCENE.instantiate()
	root.add_child(level)
	level.set_process(false)
	var mr: Node = level.minion_root
	mr.set_process(false)
	var pending := steps.duplicate(true)
	var trace := OS.get_environment("MMM_TRACE") == "1" and not steps.is_empty()
	var ticks := 0
	var last := pending.size()
	var lost := 0
	while ticks < MAX_TICKS and not level.finished:
		mr.sim_tick()
		ticks += 1
		Solutions.advance(mr, pending)
		level._process(0.0)
		if trace and (ticks % 150 == 0 or pending.size() != last or mr.lost_count != lost):
			var parts := []
			for s in mr.skeletons:
				parts.append("%d:%s(%d,%d)%s" % [s.id, s.state_name().left(5), s.x, s.y, ">" if s.dir > 0 else "<"])
			print("t=%.1f saved=%d lost=%d pending=%d %s" % [ticks / 30.0, mr.rescued_count, mr.lost_count, pending.size(), " ".join(parts)])
		last = pending.size()
		lost = mr.lost_count
	var result := {
		"success": level.success, "rescued": mr.rescued_count, "total": mr.total_to_spawn,
		"seconds": ticks / 30.0, "pending": pending,
	}
	level.free()
	return result
