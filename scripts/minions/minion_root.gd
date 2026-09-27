extends Node2D

# Owns the crowd: spawns skeletons from the hatch, runs the fixed 30Hz sim
# (fast-forward runs more ticks per frame, pause runs none), hands out skill
# charges and draws every skeleton in one pass.

const LevelState := preload("res://scripts/core/level_state.gd")
const Skeleton := preload("res://scripts/minions/skeleton.gd")
const Pal := preload("res://scripts/art/palette.gd")

signal minion_spawned(minion)
signal minion_rescued(minion)
signal minion_lost(minion)
signal spawn_complete
signal sfx_requested(sound_id: String, world_position: Vector2)
signal skill_assigned(job_id: String, minion)

const TICK := 1.0 / 30.0
const HATCH_OPEN_TICKS := 36
const FIRST_SPAWN_TICK := 45
const PICK_RADIUS_X := 7.0
const PICK_TOP := 20.0
const PICK_BOTTOM := 3.0

const JOBS := ["blocker", "builder", "digger", "featherfall"]

@export var total_to_spawn := 12
@export var spawn_interval := 0.9
@export var spawn_position := Vector2(100, 100)
@export var spawn_direction := 1.0
@export var blockers_available := 0
@export var builders_available := 0
@export var diggers_available := 0
@export var featherfalls_available := 0

var terrain: Node
var hazard: Node
var objects: Node
var particles: Node
var hazard_y := LevelState.HAZARD_Y
var exit_pos := Vector2.ZERO

var skeletons: Array = []
var blockers: Array = []
var selected_job := "builder"
var speed := 1
var paused := false
var tick_count := 0
var spawned_count := 0
var active_count := 0
var rescued_count := 0
var lost_count := 0
var blockers_remaining := 0
var builders_remaining := 0
var diggers_remaining := 0
var featherfalls_remaining := 0
var hovered = null
var hover_valid := false

var _accum := 0.0
var _spawn_timer := 0
var _spawning_done := false
var _footstep_cooldown := 0
var _next_id := 0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	var cfg: Dictionary = LevelState.config()
	total_to_spawn = int(cfg.get("minions", total_to_spawn))
	spawn_interval = float(cfg.get("spawn_interval", spawn_interval))
	blockers_available = int(cfg.get("blockers", 0))
	builders_available = int(cfg.get("builders", 0))
	diggers_available = int(cfg.get("diggers", 0))
	featherfalls_available = int(cfg.get("featherfalls", 0))
	spawn_position = cfg.get("spawn_position", spawn_position)
	spawn_direction = float(cfg.get("spawn_direction", spawn_direction))
	exit_pos = cfg.get("exit_position", exit_pos)
	blockers_remaining = blockers_available
	builders_remaining = builders_available
	diggers_remaining = diggers_available
	featherfalls_remaining = featherfalls_available
	_select_first_available_job()

func _select_first_available_job() -> void:
	# Start each chamber on a skill the player can actually use.
	for job in ["builder", "blocker", "digger", "featherfall"]:
		if charges(job) > 0:
			selected_job = job
			return

func charges(job: String) -> int:
	match job:
		"blocker": return blockers_remaining
		"builder": return builders_remaining
		"digger": return diggers_remaining
		"featherfall": return featherfalls_remaining
	return 0

func _process(delta: float) -> void:
	if not paused:
		_accum += delta * float(speed)
		var steps := 0
		while _accum >= TICK and steps < 12:
			_accum -= TICK
			sim_tick()
			steps += 1
	queue_redraw()

# ------------------------------------------------------------------- sim ----

func sim_tick() -> void:
	tick_count += 1
	_footstep_cooldown = maxi(0, _footstep_cooldown - 1)
	if objects != null:
		objects.hatch_open = clampf(float(tick_count) / float(HATCH_OPEN_TICKS), 0.0, 1.0)
	if tick_count == 12:
		sfx_requested.emit("portal_whoosh", spawn_position)
	if not _spawning_done and tick_count >= FIRST_SPAWN_TICK:
		_spawn_timer -= 1
		if _spawn_timer <= 0:
			_spawn_minion()
			_spawn_timer = maxi(1, roundi(spawn_interval / TICK))
	if terrain != null:
		terrain.sim_tick()
	blockers = skeletons.filter(func(s) -> bool: return s.state == Skeleton.BLOCK)
	for s in skeletons:
		s.tick(self)
	for i in range(skeletons.size() - 1, -1, -1):
		if skeletons[i].state == Skeleton.GONE:
			skeletons.remove_at(i)
	if hovered != null and not hovered.is_alive():
		hovered = null

func _spawn_minion() -> void:
	if spawned_count >= total_to_spawn:
		return
	var s = Skeleton.new(spawn_position, int(spawn_direction), _next_id)
	_next_id += 1
	skeletons.append(s)
	spawned_count += 1
	active_count += 1
	minion_spawned.emit(s)
	if spawned_count >= total_to_spawn:
		_spawning_done = true
		spawn_complete.emit()

func skeleton_event(s, kind: String, data = null) -> void:
	var pos := Vector2(s.x, s.y)
	match kind:
		"land":
			if _footstep_cooldown == 0:
				_footstep_cooldown = 6
				sfx_requested.emit("bone_step", pos)
		"splat":
			_on_death(s)
			sfx_requested.emit("bone_splash", pos)
			_emit_particles(pos + Vector2(0, -3), 14, [Pal.BONE, Pal.BONE_SHADE, Pal.BONE_DARK], 70.0, 260.0, 0.9)
		"drown":
			_on_death(s)
			sfx_requested.emit("styx_impact", Vector2(s.x, hazard_y))
			if hazard != null and hazard.has_method("add_impact"):
				hazard.add_impact(float(s.x))
			var hp: Dictionary = Pal.hazard(hazard.kind if hazard != null else "miasma")
			_emit_particles(Vector2(s.x, hazard_y), 12, [hp["froth"], hp["skin"], hp["glow"]], 80.0, 300.0, 0.7)
		"lost_offscreen":
			_on_death(s)
		"exit":
			rescued_count += 1
			active_count = maxi(0, active_count - 1)
			sfx_requested.emit("exit_rescue", pos)
			_emit_particles(pos + Vector2(0, -8), 10, [Pal.MINT, Color.WHITE, Pal.MINT_DARK], 40.0, -40.0, 0.9)
			if objects != null and objects.has_method("flash_rescue"):
				objects.flash_rescue()
			minion_rescued.emit(s)
		"brick":
			var last: bool = s.bricks_left <= 2
			sfx_requested.emit("builder_snap" if last else "bone_clack", pos)
			_emit_particles(Vector2(s.x + s.dir * 4, s.y - 2), 2, [Pal.GOLD_LIGHT, Pal.GOLD], 20.0, 120.0, 0.35)
		"build_done", "dig_steel":
			sfx_requested.emit("resume_march", pos)
			minion_spawned.emit(s)
		"build_blocked", "build_ledge":
			minion_spawned.emit(s)
		"dig":
			if int(data) > 0:
				if s.state_ticks % 4 == 0:
					sfx_requested.emit("digger_crack", pos)
				var pal: Dictionary = Pal.biome(terrain.biome if terrain != null else "crypt")
				var stone: Array = pal["stone"]
				_emit_particles(Vector2(s.x, s.y - 1), 3, [stone[0], stone[1], stone[2]], 55.0, 280.0, 0.55, PI * 0.9)
		"feather_save":
			sfx_requested.emit("feather_chime", pos)
			_emit_particles(pos + Vector2(0, -12), 6, [Pal.FEATHER, Pal.FEATHER_SHADE], 30.0, 30.0, 0.6)
		"blocker_freed":
			minion_spawned.emit(s)

func _on_death(s) -> void:
	lost_count += 1
	active_count = maxi(0, active_count - 1)
	var voice: String = {"tall": "death_yelp_tall", "stocky": "death_yelp_stocky"}.get(s.body_type, "death_yelp_wiry")
	sfx_requested.emit(voice, Vector2(s.x, s.y))
	sfx_requested.emit("death_knell", Vector2(s.x, s.y))
	minion_lost.emit(s)

func _emit_particles(at: Vector2, count: int, colors: Array, spd: float, grav: float, life: float, spread := TAU) -> void:
	if particles != null:
		particles.emit(at, count, colors, spd, grav, life, spread)

# ------------------------------------------------------------- selection ----

func set_selected_job(job_id: String) -> void:
	selected_job = job_id

func is_valid_target(s, job: String) -> bool:
	if s == null or not s.is_alive():
		return false
	match job:
		"blocker":
			if s.state == Skeleton.BLOCK:
				return true  # clicking a blocker releases it
			return blockers_remaining > 0 and s.can_block()
		"builder":
			return builders_remaining > 0 and s.can_build()
		"digger":
			return diggers_remaining > 0 and terrain != null and s.can_dig(terrain)
		"featherfall":
			return featherfalls_remaining > 0 and s.can_float()
	return false

func pick(world_pos: Vector2, job: String, prefer_dir := 0) -> Dictionary:
	# Finds the best skeleton under the cursor: valid targets beat invalid ones,
	# then the nearest body, then one walking the way the cursor last moved.
	var best = null
	var best_score := INF
	var count := 0
	for s in skeletons:
		if not s.is_alive():
			continue
		var dx := absf(world_pos.x - float(s.x))
		var dy := world_pos.y - float(s.y)
		if dx > PICK_RADIUS_X or dy < -PICK_TOP or dy > PICK_BOTTOM:
			continue
		count += 1
		var score := world_pos.distance_to(s.center())
		if not is_valid_target(s, job):
			score += 1000.0
		if prefer_dir != 0 and s.dir != prefer_dir:
			score += 2.5
		if score < best_score:
			best_score = score
			best = s
	return {"skeleton": best, "count": count, "valid": best != null and is_valid_target(best, job)}

func assign(s, job: String) -> bool:
	if not is_valid_target(s, job):
		return false
	var pos := Vector2(s.x, s.y)
	match job:
		"blocker":
			if s.state == Skeleton.BLOCK:
				s.release_blocker()
				blockers_remaining = mini(blockers_remaining + 1, blockers_available)
				sfx_requested.emit("resume_march", pos)
			else:
				s.make_blocker()
				blockers_remaining -= 1
				sfx_requested.emit("blocker_brace", pos)
		"builder":
			s.make_builder()
			builders_remaining -= 1
			sfx_requested.emit("builder_snap", pos)
		"digger":
			s.make_digger()
			diggers_remaining -= 1
			sfx_requested.emit("digger_crack", pos)
		"featherfall":
			s.make_floater()
			featherfalls_remaining -= 1
			sfx_requested.emit("feather_chime", pos)
			_emit_particles(pos + Vector2(0, -14), 6, [Pal.FEATHER, Pal.FEATHER_SHADE], 25.0, 20.0, 0.6)
	sfx_requested.emit("command_clatter", pos)
	skill_assigned.emit(job, s)
	minion_spawned.emit(s)
	return true

func all_done() -> bool:
	# A braced blocker can remain after the crowd is safe; don't let that strand
	# the level in a never-ending state.
	return _spawning_done and active_count <= blockers.size()

# ------------------------------------------------------------------ draw ----

func _draw() -> void:
	for s in skeletons:
		s.draw(self)
	if hovered != null and hovered.is_alive():
		var c := Pal.GOLD if hover_valid else Pal.BLOOD
		var r := Rect2(hovered.x - 7, hovered.y - 21, 15, 22)
		for corner in [r.position, Vector2(r.end.x - 3, r.position.y), Vector2(r.position.x, r.end.y - 1), Vector2(r.end.x - 3, r.end.y - 1)]:
			draw_rect(Rect2(corner, Vector2(3, 1)), c)
		for corner in [r.position, Vector2(r.end.x - 1, r.position.y), Vector2(r.position.x, r.end.y - 3), Vector2(r.end.x - 1, r.end.y - 3)]:
			draw_rect(Rect2(corner, Vector2(1, 3)), c)
