extends SceneTree

# Boots every chamber and checks its configuration is coherent: each hatch
# drops onto a floor, the exit stands on one, tools and biomes exist, the star
# goals are in order, and a chamber never needs a tool nobody has been taught.
#
#   godot --headless --path . -s tests/campaign_smoke_check.gd

const LevelState := preload("res://scripts/core/level_state.gd")
const Progress := preload("res://scripts/core/progress.gd")
const Jobs := preload("res://scripts/core/jobs.gd")
const Pal := preload("res://scripts/art/palette.gd")
const SongTable := preload("res://scripts/audio/song_table.gd")
const LEVEL_SCENE := preload("res://scenes/LevelController.tscn")
const Skeleton := preload("res://scripts/minions/skeleton.gd")

var _errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _need(ok: bool, message: String) -> void:
	if not ok:
		_errors.append(message)

func _run() -> void:
	Progress.persist = false
	var levels := LevelState.all_levels()
	_need(levels.size() == LevelState.REGIONS.size() * LevelState.PER_REGION, "every region should be full, found %d chambers" % levels.size())
	var taught := {}
	var names := {}
	for cfg in levels:
		var n := int(cfg["number"])
		var tag := "L%02d %s" % [n, cfg["name"]]
		LevelState.goto(n)
		var level := LEVEL_SCENE.instantiate()
		root.add_child(level)
		var terrain: Node = level.terrain_root
		var minions: Node = level.minion_root
		_need(not names.has(cfg["name"]), "%s: the name is used twice" % tag)
		names[cfg["name"]] = true
		_need(int(cfg["width"]) >= 640, "%s is narrower than the screen" % tag)
		_need(Pal.BIOMES.has(cfg["biome"]), "%s has no biome" % tag)
		_need(Pal.HAZARDS.has(cfg["hazard"]), "%s has no hazard" % tag)
		_need(minions.total_to_spawn == int(cfg["minions"]), "%s: crowd size did not load" % tag)
		var goals := LevelState.star_goals(cfg)
		_need(goals[0] > 0 and goals[0] <= goals[1] and goals[1] <= goals[2] and goals[2] <= minions.total_to_spawn, "%s: star goals %s are out of order" % [tag, goals])
		_need(minions.hatches.size() == 1 + (cfg.get("extra_hatches", []) as Array).size(), "%s: a hatch is missing" % tag)
		for h in minions.hatches:
			var at: Vector2 = h[0]
			var floor_y := _floor_below(terrain, int(at.x), int(at.y))
			_need(floor_y > 0 and floor_y - int(at.y) <= Skeleton.SAFE_FALL, "%s: no safe landing under the hatch (floor %d)" % [tag, floor_y])
		var e: Vector2 = minions.exit_pos
		_need(terrain.solid_at(int(e.x), int(e.y)) and not terrain.solid_at(int(e.x), int(e.y) - 1), "%s: the exit does not stand on a floor" % tag)
		if cfg.has("new_tool"):
			taught[cfg["new_tool"]] = true
		var tools := 0
		for job in Jobs.ORDER:
			if minions.charges(job) > 0:
				tools += 1
				_need(taught.has(job), "%s hands out %s before it is introduced" % [tag, job])
		_need(tools > 0, "%s hands out no tools" % tag)
		for file in ["music/song_%02d.ogg" % n]:
			_need(ResourceLoader.exists("res://assets/audio/" + file), "%s: missing %s" % [tag, file])
		_need(ResourceLoader.exists("res://assets/art/thumbs/level_%02d.png" % n), "%s has no map picture" % tag)
		level.free()
	for job in Jobs.ORDER:
		_need(taught.has(job), "%s is never introduced" % job)
	for m in _errors:
		push_error(m)
		print("FAIL " + m)
	if _errors.is_empty():
		print("PASS: all %d chambers boot with sound floors, exits, goals, tools, music and pictures" % levels.size())
	quit(0 if _errors.is_empty() else 1)

func _floor_below(terrain: Node, x: int, y: int) -> int:
	for yy in range(y, LevelState.HAZARD_Y):
		if terrain.solid_at(x, yy):
			return yy
	return -1
