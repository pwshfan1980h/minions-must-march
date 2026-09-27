extends SceneTree

# Boots every campaign level and checks its configuration is coherent: the
# hatch drops onto a floor, the exit stands on one, skills that are offered
# have something to act on, and the objective is reachable on paper.
#
#   godot --headless --path . -s tests/campaign_smoke_check.gd

const LevelState := preload("res://scripts/core/level_state.gd")
const LEVEL_SCENE := preload("res://scenes/LevelController.tscn")
const Skeleton := preload("res://scripts/minions/skeleton.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var levels := LevelState.all_levels()
	if levels.size() != 12:
		_fail("Expected 12 campaign levels, found %d" % levels.size())
		return
	for cfg in levels:
		var number := int(cfg["number"])
		LevelState.goto(number)
		var level := LEVEL_SCENE.instantiate()
		root.add_child(level)
		var terrain: Node = level.terrain_root
		var minions: Node = level.minion_root
		var width := int(cfg["width"])
		if width < 640:
			return _fail("L%03d is narrower than the screen" % number)
		if minions.total_to_spawn != int(cfg["minions"]):
			return _fail("L%03d minion count did not load from campaign config" % number)
		if int(cfg["rescue_required"]) > minions.total_to_spawn:
			return _fail("L%03d asks for more rescues than it spawns" % number)
		var spawn: Vector2 = cfg["spawn_position"]
		var floor_y := _floor_below(terrain, int(spawn.x), int(spawn.y))
		if floor_y < 0 or floor_y - int(spawn.y) > Skeleton.SAFE_FALL:
			return _fail("L%03d hatch has no safe landing (floor %d)" % [number, floor_y])
		var exit: Vector2 = cfg["exit_position"]
		if not terrain.solid_at(int(exit.x), int(exit.y)) or terrain.solid_at(int(exit.x), int(exit.y) - 1):
			return _fail("L%03d exit does not stand on a floor surface" % number)
		if int(cfg.get("diggers", 0)) > 0 and not _has_marker(cfg, "dig"):
			return _fail("L%03d provides DIG but marks no diggable floor" % number)
		for m in cfg.get("markers", []):
			if String(m[0]) == "dig" and not terrain.is_diggable(int(m[1]), int(m[2])):
				return _fail("L%03d dig marker is not over diggable ground" % number)
		level.free()
		print("PASS L%03d %s" % [number, cfg["name"]])
	print("PASS: all 12 campaign chambers boot with valid objectives, tools, landings and exits")
	quit(0)

func _floor_below(terrain: Node, x: int, y: int) -> int:
	for yy in range(y, LevelState.HAZARD_Y):
		if terrain.solid_at(x, yy):
			return yy
	return -1

func _has_marker(cfg: Dictionary, kind: String) -> bool:
	for m in cfg.get("markers", []):
		if String(m[0]) == kind:
			return true
	return false

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
