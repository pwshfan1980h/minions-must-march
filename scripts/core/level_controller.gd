extends Node2D

# Builds one chamber (backdrop, terrain, hatch/exit, crowd, particles, hazard,
# light) from LevelState and decides when it is won or lost.

const LevelState := preload("res://scripts/core/level_state.gd")
const Background := preload("res://scripts/terrain/background.gd")
const TerrainMap := preload("res://scripts/terrain/terrain_map.gd")
const ObjectRoot := preload("res://scripts/objects/object_root.gd")
const MinionRoot := preload("res://scripts/minions/minion_root.gd")
const PixelParticles := preload("res://scripts/effects/pixel_particles.gd")
const HazardPool := preload("res://scripts/terrain/hazard_pool.gd")
const GlowLayer := preload("res://scripts/effects/glow_layer.gd")
const Painter := preload("res://scripts/terrain/level_painter.gd")
const Jobs := preload("res://scripts/core/jobs.gd")
const Progress := preload("res://scripts/core/progress.gd")

signal stats_changed(stats: Dictionary)
signal level_finished(success: bool, stats: Dictionary)
signal sfx_requested(sound_id: String, world_position: Vector2)
signal event_logged(text: String)
signal rewound(seconds: float)
signal note_requested(sound_id: String, step: int, world_position: Vector2)

var rescue_required := 1
var level_name := ""
var level_width := 720
var finished := false
var success := false

var background: Node2D
var terrain_root: Node2D
var object_root: Node2D
var minion_root: Node2D
var particles: Node2D
var hazard: Node2D
var glow: Node2D

func _ready() -> void:
	var cfg: Dictionary = LevelState.config()
	rescue_required = int(cfg.get("rescue_required", 1))
	level_name = String(cfg.get("name", ""))
	level_width = int(cfg.get("width", 720))
	background = _add(Background.new(), "Background")
	terrain_root = _add(TerrainMap.new(), "TerrainRoot")
	object_root = _add(ObjectRoot.new(), "ObjectRoot")
	minion_root = _add(MinionRoot.new(), "MinionRoot")
	particles = _add(PixelParticles.new(), "Particles")
	hazard = _add(HazardPool.new(), "HazardPool")
	glow = _add(GlowLayer.new(), "Glow")
	glow.sources = [background, object_root, hazard]
	terrain_root.light_sources = [object_root, background]
	particles.terrain = terrain_root
	_snap_to_ground()
	minion_root.terrain = terrain_root
	minion_root.hazard = hazard
	minion_root.objects = object_root
	minion_root.particles = particles
	minion_root.minion_spawned.connect(func(_m) -> void: _emit_stats())
	minion_root.minion_rescued.connect(func(_m) -> void:
		event_logged.emit("Skeleton rescued: %d/%d" % [minion_root.rescued_count, rescue_required])
		_emit_stats())
	minion_root.minion_lost.connect(func(_m) -> void: _emit_stats())
	minion_root.spawn_complete.connect(_emit_stats)
	minion_root.sfx_requested.connect(_on_sfx_requested)
	minion_root.note_requested.connect(func(id: String, step: int, at: Vector2) -> void: note_requested.emit(id, step, at))
	terrain_root.sfx_requested.connect(_on_sfx_requested)
	terrain_root.pixels_removed.connect(particles.emit_debris)
	terrain_root.crumbled.connect(func(_rect: Rect2i, _color: Color) -> void: object_root.drop_unsupported())
	minion_root.rewound.connect(func() -> void: object_root.drop_unsupported())
	print("LevelController ready: L%03d %s" % [LevelState.current_level, level_name])
	_emit_stats()

# Doors, traps and props sit on whatever the ground turned out to be, so rolling
# natural ground needs no hand-tuned offsets in the level data.
func _snap_to_ground() -> void:
	var snap := func(p: Vector2) -> Vector2:
		return Vector2(p.x, Painter.snap_to_floor(terrain_root.mask, terrain_root.width, terrain_root.height, int(p.x), int(p.y)))
	var exit: Vector2 = snap.call(minion_root.exit_pos)
	minion_root.exit_pos = exit
	object_root.place(exit, minion_root, terrain_root)
	for t in minion_root.traps:
		t["y"] = int(snap.call(Vector2(t["x"], t["y"])).y)

func _add(node: Node2D, node_name: String) -> Node2D:
	node.name = node_name
	add_child(node)
	return node

func _process(_delta: float) -> void:
	if finished:
		return
	if _maximum_possible_rescues() < rescue_required:
		event_logged.emit("Rescue target is no longer reachable")
		_finish_level(false)
	elif minion_root.all_done():
		_finish_level(minion_root.rescued_count >= rescue_required)

# Undoes the last few seconds, even from a finished chamber.
func rewind(seconds: float) -> float:
	var undone: float = minion_root.rewind(seconds)
	finished = false
	success = false
	rewound.emit(undone)
	_emit_stats()
	return undone

# The player has saved enough and doesn't want to wait for stragglers.
func finish_early() -> void:
	if not finished and minion_root.rescued_count >= rescue_required:
		_finish_level(true)

func restart_level() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func select_level(level_number: int) -> void:
	LevelState.goto(level_number)
	restart_level()

func next_level() -> void:
	if LevelState.advance():
		restart_level()

func set_selected_job(job_id: String) -> void:
	minion_root.set_selected_job(job_id)
	_emit_stats()

func get_stats() -> Dictionary:
	return {
		"spawned": minion_root.spawned_count,
		"total": minion_root.total_to_spawn,
		"active": minion_root.active_count,
		"rescued": minion_root.rescued_count,
		"lost": minion_root.lost_count,
		"charges": minion_root.remaining,
		"granted": minion_root.available,
		"used": minion_root.used_count,
		"selected_job": minion_root.selected_job,
		"required": rescue_required,
		"stars": stars_for(minion_root.rescued_count),
		"level_name": level_name,
		"level_number": LevelState.current_level,
		"finished": finished,
		"success": success,
		"possible": _maximum_possible_rescues(),
	}

# One star for the quota, two for beating it halfway to the best known result,
# three for matching the best known result.
func stars_for(rescued: int) -> int:
	return LevelState.stars_for(LevelState.config(), rescued)

func _maximum_possible_rescues() -> int:
	var waiting: int = maxi(0, minion_root.total_to_spawn - minion_root.spawned_count)
	return minion_root.rescued_count + minion_root.active_count + waiting

func _on_sfx_requested(sound_id: String, world_position: Vector2) -> void:
	sfx_requested.emit(sound_id, world_position)

func _emit_stats() -> void:
	stats_changed.emit(get_stats())

func _finish_level(won: bool) -> void:
	finished = true
	success = won
	var stats := get_stats()
	sfx_requested.emit("level_success" if won else "level_fail", Vector2.INF)
	if won:
		Progress.record(LevelState.current_level, minion_root.rescued_count, int(stats["stars"]))
	level_finished.emit(won, stats)
	_emit_stats()
