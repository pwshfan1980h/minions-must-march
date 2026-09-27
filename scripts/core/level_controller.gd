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

signal stats_changed(stats: Dictionary)
signal level_finished(success: bool, stats: Dictionary)
signal sfx_requested(sound_id: String, world_position: Vector2)
signal event_logged(text: String)

const PROGRESS_PATH := "user://progress.cfg"

# Headless test runs turn this off so they never touch the player's save.
static var persist_progress := true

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
	terrain_root.sfx_requested.connect(_on_sfx_requested)
	terrain_root.crumbled.connect(func(rect: Rect2i, color: Color) -> void:
		particles.emit_rect(Rect2(rect), 40, [color, color.darkened(0.3), color.lightened(0.2)]))
	print("LevelController ready: L%03d %s" % [LevelState.current_level, level_name])
	_emit_stats()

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
		"blockers": minion_root.blockers_remaining,
		"builders": minion_root.builders_remaining,
		"diggers": minion_root.diggers_remaining,
		"featherfalls": minion_root.featherfalls_remaining,
		"selected_job": minion_root.selected_job,
		"required": rescue_required,
		"score": _calculate_score(),
		"level_name": level_name,
		"level_number": LevelState.current_level,
		"finished": finished,
		"success": success,
		"possible": _maximum_possible_rescues(),
	}

func _maximum_possible_rescues() -> int:
	var waiting: int = maxi(0, minion_root.total_to_spawn - minion_root.spawned_count)
	return minion_root.rescued_count + minion_root.active_count + waiting

func _calculate_score() -> int:
	var score: int = minion_root.rescued_count * 100 - minion_root.lost_count * 25
	if finished:
		score += minion_root.builders_remaining * 50 + minion_root.blockers_remaining * 25 + minion_root.diggers_remaining * 50 + minion_root.featherfalls_remaining * 25
	return maxi(0, score)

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
		save_progress(LevelState.current_level, minion_root.rescued_count)
	level_finished.emit(won, stats)
	_emit_stats()

static func load_progress() -> Dictionary:
	var cfg := ConfigFile.new()
	var out := {}
	if cfg.load(PROGRESS_PATH) == OK:
		for key in cfg.get_section_keys("levels") if cfg.has_section("levels") else []:
			out[int(key)] = int(cfg.get_value("levels", key, 0))
	return out

static func save_progress(level: int, rescued: int) -> void:
	if not persist_progress:
		return
	var cfg := ConfigFile.new()
	cfg.load(PROGRESS_PATH)
	var best := int(cfg.get_value("levels", str(level), 0))
	cfg.set_value("levels", str(level), maxi(best, rescued))
	cfg.save(PROGRESS_PATH)
