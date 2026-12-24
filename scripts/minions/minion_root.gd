extends Node2D

# Owns the crowd: spawns skeletons from the hatch, runs the fixed 30Hz sim
# (fast-forward runs more ticks per frame, slow motion fewer, pause none),
# hands out skill charges, keeps the rewind history and draws every skeleton
# in one pass.

const LevelState := preload("res://scripts/core/level_state.gd")
const Jobs := preload("res://scripts/core/jobs.gd")
const Skeleton := preload("res://scripts/minions/skeleton.gd")
const SkillPreview := preload("res://scripts/minions/skill_preview.gd")
const TerrainMap := preload("res://scripts/terrain/terrain_map.gd")
const Pal := preload("res://scripts/art/palette.gd")
const Music := preload("res://scripts/audio/music.gd")

signal minion_spawned(minion)
signal minion_rescued(minion)
signal minion_lost(minion)
signal spawn_complete
signal sfx_requested(sound_id: String, world_position: Vector2)
signal skill_assigned(job_id: String, minion)
signal blast(at: Vector2)
signal rewound
# A sound that should land on the song's grid, at a step of its scale.
signal note_requested(sound_id: String, step: int, world_position: Vector2)

const TICK := 1.0 / 30.0
const HATCH_OPEN_TICKS := 36
const PX_PER_BEAT := 10           # two five-pixel steps
const PICK_RADIUS_X := 7.0
const PICK_TOP := 20.0
const PICK_BOTTOM := 3.0
const SNAPSHOT_TICKS := 15        # one history entry every half second
const TRAP_RESET_TICKS := 66

@export var total_to_spawn := 12
@export var spawn_beats := 1.5
@export var spawn_position := Vector2(100, 100)
@export var spawn_direction := 1.0

var terrain: Node
var hazard: Node
var objects: Node
var particles: Node
var hazard_y := LevelState.HAZARD_Y
var exit_pos := Vector2.ZERO
var lifts: Array = []     # Rect2i uplight columns
var traps: Array = []     # {x, y, cool, reset}
var hatches: Array = []   # [[Vector2, dir], ...]

var skeletons: Array = []
var blockers: Array = []
var selected_job := "builder"
var speed := 1.0
var paused := false
var tick_count := 0
var spawned_count := 0
var active_count := 0
var rescued_count := 0
var lost_count := 0
var available := {}       # job -> charges the level granted
var remaining := {}       # job -> charges left
var used_count := 0
var hovered = null
var hover_valid := false

var _accum := 0.0
var bpm := 120.0
var march := 0            # pixels the crowd has marched since the hatch opened
var walk_px := 0          # pixels to move this tick
var build_cycle := 6
var _next_spawn := 4.0    # beat of the next arrival
var _work := {}           # kind of digging going on -> where, for the pick beat
var _spawning_done := false
var _footstep_cooldown := 0
var _next_id := 0
var _history: Array[Dictionary] = []
var _anim := 0.0

func _ready() -> void:
	var cfg: Dictionary = LevelState.config()
	total_to_spawn = int(cfg.get("minions", total_to_spawn))
	spawn_beats = float(cfg.get("spawn_beats", spawn_beats))
	var song := Music.song(LevelState.current_level)
	bpm = float(song["bpm"])
	_next_spawn = float(song["meter"])
	# Bricks go down no slower than the crowd walks, or it would overrun them.
	build_cycle = clampi(int(4.0 / (bpm / 60.0 * PX_PER_BEAT * TICK)), 4, Skeleton.BUILD_CYCLE)
	spawn_position = cfg.get("spawn_position", spawn_position)
	spawn_direction = float(cfg.get("spawn_direction", spawn_direction))
	hatches = [[spawn_position, int(spawn_direction)]]
	for extra in cfg.get("extra_hatches", []):
		hatches.append(extra)
	exit_pos = cfg.get("exit_position", exit_pos)
	for r in cfg.get("lifts", []):
		lifts.append(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
	for t in cfg.get("traps", []):
		traps.append({"x": int(t[0]), "y": int(t[1]), "cool": 0, "reset": TRAP_RESET_TICKS})
	for job in Jobs.ORDER:
		available[job] = Jobs.granted(cfg, job)
		remaining[job] = available[job]
	_select_first_available_job()

func _select_first_available_job() -> void:
	# Start each chamber on a skill the player can actually use.
	var first := String(LevelState.config().get("start_job", ""))
	if not first.is_empty() and charges(first) > 0:
		selected_job = first
		return
	for job in ["builder", "digger", "tunneler", "miner", "blocker", "climber", "featherfall", "blaster"]:
		if charges(job) > 0:
			selected_job = job
			return

func charges(job: String) -> int:
	return int(remaining.get(job, 0))

func _process(delta: float) -> void:
	_anim += delta
	if not paused:
		_accum += delta * speed + _follow_music(delta)
		var steps := 0
		while _accum >= TICK and steps < 12:
			_accum -= TICK
			sim_tick()
			steps += 1
		if steps >= 12:
			_accum = 0.0
	queue_redraw()

# The crowd's place in the song, in beats, at a given tick.
func sim_beat(ticks := float(tick_count)) -> float:
	return ticks * TICK * bpm / 60.0

# Leans the sim clock a little toward the music so steps stay on the beat, at
# any march speed. The sim itself only ever sees whole ticks.
func _follow_music(delta: float) -> float:
	if DisplayServer.get_name() == "headless":
		return 0.0
	var here := sim_beat(float(tick_count) + _accum / TICK)
	var err := wrapf(Music.beat() * speed - here, -0.5, 0.5)
	return clampf(err * 60.0 / bpm * 2.0 * delta, -0.2 * delta, 0.2 * delta)

# Advances exactly one tick while paused, for pixel-perfect timing.
func step_once() -> void:
	if paused:
		sim_tick()

# ------------------------------------------------------------------- sim ----

func sim_tick() -> void:
	if tick_count % SNAPSHOT_TICKS == 0:
		_record()
	tick_count += 1
	var now := sim_beat()
	var marched := int(now * PX_PER_BEAT)
	walk_px = marched - march
	if walk_px > 0 and marched / 5 != march / 5:
		_footfall()
	if int(now) != int(sim_beat(tick_count - 1.0)):
		_strike()
	march = marched
	_footstep_cooldown = maxi(0, _footstep_cooldown - 1)
	if objects != null:
		objects.hatch_open = clampf(float(tick_count) / float(HATCH_OPEN_TICKS), 0.0, 1.0)
	if tick_count == 12:
		sfx_requested.emit("portal_whoosh", spawn_position)
	if not _spawning_done and now >= _next_spawn:
		_spawn_minion()
		_next_spawn += spawn_beats
	if terrain != null:
		terrain.sim_tick()
	for t in traps:
		t["cool"] = maxi(0, int(t["cool"]) - 1)
	blockers = skeletons.filter(func(s) -> bool: return s.state == Skeleton.BLOCK)
	for s in skeletons:
		s.tick(self)
	for i in range(skeletons.size() - 1, -1, -1):
		if skeletons[i].state == Skeleton.GONE:
			skeletons.remove_at(i)
	if hovered != null and not hovered.is_alive():
		hovered = null

# The crowd's own percussion: a soft patter on every step, heard from its middle.
func _footfall() -> void:
	var sum := 0.0
	var n := 0
	for s in skeletons:
		if s.state == Skeleton.WALK:
			sum += s.x
			n += 1
	if n > 0:
		sfx_requested.emit("bone_step", Vector2(sum / n, 200))

# Picks and spades land on the beat.
func _strike() -> void:
	for kind in _work:
		sfx_requested.emit("scrape" if kind == "dig" else "pick", _work[kind])
	_work.clear()

func _spawn_minion() -> void:
	if spawned_count >= total_to_spawn:
		return
	var hatch: Array = hatches[spawned_count % hatches.size()]
	var s = Skeleton.new(hatch[0], int(hatch[1]), _next_id)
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
			_emit_particles(pos + Vector2(0, -1), 2, [Color(0.75, 0.7, 0.65, 0.5)], 16.0, 30.0, 0.35)
		"splat":
			_on_death(s)
			sfx_requested.emit("bone_splash", pos)
			_emit_particles(pos + Vector2(0, -3), 14, [Pal.BONE, Pal.BONE_SHADE, Pal.BONE_DARK], 70.0, 260.0, 0.9)
		"snapped":
			_on_death(s)
			sfx_requested.emit("trap_snap", pos)
			_emit_particles(pos + Vector2(0, -6), 12, [Pal.BONE, Pal.BONE_SHADE, Pal.BONE_DARK], 80.0, 260.0, 0.8)
		"drown":
			_on_death(s)
			var kind_name: String = hazard.kind if hazard != null else "miasma"
			sfx_requested.emit("magma_hiss" if kind_name == "magma" else "styx_impact", Vector2(s.x, hazard_y))
			if hazard != null and hazard.has_method("add_impact"):
				hazard.add_impact(float(s.x))
			var hp: Dictionary = Pal.hazard(kind_name)
			_emit_particles(Vector2(s.x, hazard_y), 12, [hp["froth"], hp["skin"], hp["glow"]], 80.0, 300.0, 0.7)
		"lost_offscreen":
			_on_death(s)
		"exit":
			rescued_count += 1
			active_count = maxi(0, active_count - 1)
			note_requested.emit("exit_rescue", rescued_count - 1, pos)
			_emit_particles(pos + Vector2(0, -8), 10, [Pal.MINT, Color.WHITE, Pal.MINT_DARK], 40.0, -40.0, 0.9)
			if objects != null and objects.has_method("flash_rescue"):
				objects.flash_rescue()
			minion_rescued.emit(s)
		"brick":
			# The last three bricks sound different, so the ear knows to act.
			if s.bricks_left <= 2:
				sfx_requested.emit("brick_last", pos)
			else:
				note_requested.emit("brick", Skeleton.BRICKS - 1 - s.bricks_left, pos)
			_emit_particles(Vector2(s.x + s.dir * 4, s.y - 2), 2, [Pal.GOLD_LIGHT, Pal.GOLD], 20.0, 120.0, 0.35)
		"build_done":
			sfx_requested.emit("shrug", pos)
			minion_spawned.emit(s)
		"dig_steel":
			sfx_requested.emit("iron_clang", pos)
			_emit_particles(pos + Vector2(s.dir * 5, -4), 7, [Pal.EMBER_HOT, Color.WHITE, Pal.EMBER], 80.0, 220.0, 0.35)
			minion_spawned.emit(s)
		"build_blocked", "build_ledge", "tunnel_done", "climb_top":
			minion_spawned.emit(s)
		"dig", "tunnel", "mine":
			if int(data) > 0:
				_work[kind] = pos
				_flush_debris(Vector2(s.x - s.dir * 4, s.y - 4) if kind != "dig" else pos + Vector2(0, 6), 26.0)
		"dig_through":
			_flush_debris(pos, 10.0)
			sfx_requested.emit("break_through", pos)
		"rise":
			sfx_requested.emit("uplight", pos)
			_emit_particles(pos + Vector2(0, -6), 5, [Pal.EMBER_HOT, Color.WHITE], 20.0, -60.0, 0.8)
		"burst":
			_on_death(s, false)
			_flush_debris(pos + Vector2(0, -2), 150.0)
			sfx_requested.emit("blast", pos)
			_emit_particles(pos + Vector2(0, -6), 20, [Pal.EMBER_HOT, Color.WHITE, Pal.EMBER, Pal.BLOOD], 150.0, 60.0, 0.4)
			_emit_particles(pos + Vector2(0, -6), 9, [Pal.BONE, Pal.BONE_SHADE], 130.0, 260.0, 1.1)
			if particles != null:
				particles.ring(pos + Vector2(0, -4), 26.0, Pal.EMBER_HOT)
			blast.emit(pos)
		"feather_save":
			sfx_requested.emit("feather_chime", pos)
			_emit_particles(pos + Vector2(0, -12), 6, [Pal.FEATHER, Pal.FEATHER_SHADE], 30.0, 30.0, 0.6)
		"blocker_freed":
			minion_spawned.emit(s)

func _flush_debris(origin: Vector2, force: float) -> void:
	if terrain != null:
		terrain.flush_debris(origin, force)

func _on_death(s, cry := true) -> void:
	lost_count += 1
	active_count = maxi(0, active_count - 1)
	if cry:
		sfx_requested.emit("death_yelp", Vector2(s.x, s.y))
	minion_lost.emit(s)

func _emit_particles(at: Vector2, count: int, colors: Array, spd: float, grav: float, life: float, spread := TAU) -> void:
	if particles != null:
		particles.emit(at, count, colors, spd, grav, life, spread)

# ---------------------------------------------------------------- rewind ----

func _record() -> void:
	_history.append(_capture())
	# Keep every half second of the last 40s, then thin to one per 4 seconds.
	if _history.size() > 90:
		var thinned: Array[Dictionary] = []
		for i in _history.size():
			if i >= _history.size() - 80 or int(_history[i]["tick"]) % 120 == 0:
				thinned.append(_history[i])
		_history = thinned

func _capture() -> Dictionary:
	return {
		"tick": tick_count,
		"skeletons": skeletons.map(func(s): return s.snapshot()),
		"terrain": terrain.snapshot() if terrain != null else {},
		"traps": traps.duplicate(true),
		"remaining": remaining.duplicate(),
		"numbers": [spawned_count, active_count, rescued_count, lost_count, used_count, _next_spawn, _next_id, march],
		"spawning_done": _spawning_done,
	}

func can_rewind() -> bool:
	return tick_count > SNAPSHOT_TICKS

# Goes back at least `seconds`. Returns how many seconds were undone.
func rewind(seconds: float) -> float:
	if _history.is_empty():
		return 0.0
	var target := maxi(0, tick_count - roundi(seconds / TICK))
	while _history.size() > 1 and int(_history[-1]["tick"]) > target:
		_history.pop_back()
	var h: Dictionary = _history[-1]
	var undone := float(tick_count - int(h["tick"])) * TICK
	tick_count = int(h["tick"])
	skeletons = (h["skeletons"] as Array).map(func(s): return s.snapshot())
	if terrain != null:
		terrain.restore(h["terrain"])
	traps = (h["traps"] as Array).duplicate(true)
	remaining = (h["remaining"] as Dictionary).duplicate()
	var n: Array = h["numbers"]
	spawned_count = n[0]
	active_count = n[1]
	rescued_count = n[2]
	lost_count = n[3]
	used_count = n[4]
	_next_spawn = n[5]
	_next_id = n[6]
	march = n[7]
	_spawning_done = h["spawning_done"]
	blockers = skeletons.filter(func(s) -> bool: return s.state == Skeleton.BLOCK)
	_accum = 0.0
	hovered = null
	# The entry is re-recorded by the next tick.
	_history.pop_back()
	if objects != null:
		objects.hatch_open = clampf(float(tick_count) / float(HATCH_OPEN_TICKS), 0.0, 1.0)
	if particles != null and particles.has_method("clear"):
		particles.clear()
	rewound.emit()
	return undone

# ------------------------------------------------------------- selection ----

func set_selected_job(job_id: String) -> void:
	selected_job = job_id

func is_valid_target(s, job: String) -> bool:
	if s == null or not s.is_alive():
		return false
	if job == "blocker" and s.state == Skeleton.BLOCK:
		return true  # clicking a blocker releases it
	if charges(job) <= 0:
		return false
	match job:
		"blocker": return s.can_block()
		"builder": return s.can_build()
		"digger": return terrain != null and s.can_dig(terrain)
		"featherfall": return s.can_float()
		"tunneler": return terrain != null and s.can_tunnel(terrain)
		"miner": return terrain != null and s.can_mine(terrain)
		"climber": return s.can_climb()
		"blaster": return s.can_blast()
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
	if job == "blocker" and s.state == Skeleton.BLOCK:
		s.release_blocker()
		remaining["blocker"] = mini(charges("blocker") + 1, int(available["blocker"]))
		used_count = maxi(0, used_count - 1)
		sfx_requested.emit("resume_march", pos)
	else:
		remaining[job] = charges(job) - 1
		used_count += 1
		match job:
			"blocker":
				s.make_blocker()
				sfx_requested.emit("blocker_brace", pos)
			"builder": s.make_builder()
			"digger": s.make_digger()
			"tunneler": s.make_tunneler()
			"miner": s.make_miner()
			"climber": s.make_climber()
			"featherfall":
				s.make_floater()
				sfx_requested.emit("feather_chime", pos)
				_emit_particles(pos + Vector2(0, -14), 6, [Pal.FEATHER, Pal.FEATHER_SHADE], 25.0, 20.0, 0.6)
			"blaster":
				s.make_blaster()
				sfx_requested.emit("uh_oh", pos)
		if job != "blaster":
			sfx_requested.emit("yes_boss", pos)
	_emit_particles(pos + Vector2(0, -20), 4, [Jobs.color(job)], 24.0, 40.0, 0.4)
	skill_assigned.emit(job, s)
	minion_spawned.emit(s)
	return true

func all_done() -> bool:
	# A braced blocker can remain after the crowd is safe; don't let that strand
	# the level in a never-ending state.
	return _spawning_done and active_count <= blockers.size()

# ------------------------------------------------------------------ draw ----

func _draw() -> void:
	if hovered != null and hovered.is_alive() and hover_valid:
		SkillPreview.draw(self, hovered, selected_job, terrain, _anim)
	for s in skeletons:
		s.draw(self, sim_beat())
	if hovered != null and hovered.is_alive():
		var c: Color = Jobs.color(selected_job) if hover_valid else Pal.BLOOD
		var r := Rect2(hovered.x - 7, hovered.y - 21, 15, 22)
		for corner in [r.position, Vector2(r.end.x - 3, r.position.y), Vector2(r.position.x, r.end.y - 1), Vector2(r.end.x - 3, r.end.y - 1)]:
			draw_rect(Rect2(corner, Vector2(3, 1)), c)
		for corner in [r.position, Vector2(r.end.x - 1, r.position.y), Vector2(r.position.x, r.end.y - 3), Vector2(r.end.x - 1, r.end.y - 3)]:
			draw_rect(Rect2(corner, Vector2(1, 3)), c)
