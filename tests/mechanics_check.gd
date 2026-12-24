extends SceneTree

# Unit-style checks of the skeleton state machine on hand-built terrain: every
# skill, the crumble, uplights, jaws, the hazard, the march clock and rewind.
#
#   godot --headless --path . -s tests/mechanics_check.gd

const TerrainMap := preload("res://scripts/terrain/terrain_map.gd")
const Skeleton := preload("res://scripts/minions/skeleton.gd")
const LevelState := preload("res://scripts/core/level_state.gd")
const Progress := preload("res://scripts/core/progress.gd")
const LEVEL_SCENE := preload("res://scenes/LevelController.tscn")

class World:
	var terrain
	var blockers: Array = []
	var skeletons: Array = []
	var hazard_y := 298
	var exit_pos := Vector2(-999, -999)
	var lifts: Array = []
	var traps: Array = []
	var march := 0
	var walk_px := 0
	var build_cycle := 6
	var events: Array[String] = []
	func skeleton_event(_s, kind: String, _data = null) -> void:
		events.append(kind)
	func run(ticks: int) -> void:
		for i in ticks:
			walk_px = 0 if march % 3 == 2 else 1
			march += 1
			terrain.sim_tick()
			for t in traps:
				t["cool"] = maxi(0, int(t["cool"]) - 1)
			blockers = skeletons.filter(func(s) -> bool: return s.state == Skeleton.BLOCK)
			for s in skeletons:
				s.tick(self)

const FLOOR := ["rect", 0, 200, 400, 20, "stone"]

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

# Laid straight into the mask: the painter weathers its rock, and these checks
# need edges that are exactly where they say.
func _world(rects: Array) -> World:
	var w := World.new()
	var t := TerrainMap.new()
	root.add_child(t)  # _ready loads the campaign level; setup() replaces it
	t.setup({"name": "test", "width": 400, "biome": "crypt", "terrain": rects.filter(func(r) -> bool: return r[5] == "crumble")})
	var materials := {"stone": TerrainMap.STONE, "steel": TerrainMap.STEEL, "crumble": TerrainMap.CRUMBLE, "rock": TerrainMap.ROCK}
	t.mask.fill(TerrainMap.AIR)
	for r in rects:
		for y in range(r[2], r[2] + r[4]):
			for x in range(r[1], r[1] + r[3]):
				t.mask[y * t.width + x] = materials[r[5]]
	w.terrain = t
	return w

func _spawn(w: World, x: int, y: int, dir := 1):
	var s = Skeleton.new(Vector2(x, y), dir, w.skeletons.size())
	s.state = Skeleton.WALK
	w.skeletons.append(s)
	return s

func _check(cond: bool, label: String) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		_failures += 1

func _run() -> void:
	Progress.persist = false
	_check_walking()
	_check_classic_skills()
	_check_new_skills()
	_check_scenery()
	_check_pixels()
	_check_crowd()
	if _failures > 0:
		push_error("%d mechanics check(s) failed" % _failures)
		quit(1)
	else:
		print("PASS: all skeleton mechanics behave")
		quit(0)

func _check_walking() -> void:
	var w := _world([FLOOR, ["rect", 120, 196, 40, 4, "stone"], ["rect", 220, 160, 10, 40, "stone"]])
	var s = _spawn(w, 100, 200)
	w.run(60)
	_check(s.y == 196 and s.x > 120, "walker climbs a 4px step (at %d,%d)" % [s.x, s.y])
	w.run(200)
	_check(s.dir == -1, "walker turns at a tall wall")

func _check_classic_skills() -> void:
	# Builder: 12 bricks, ends 24px higher, then shrugs and walks on.
	var w := _world([FLOOR])
	var s = _spawn(w, 60, 200)
	s.make_builder()
	w.run(12 * w.build_cycle + 4)
	_check(s.y == 176 and w.events.count("brick") == 12, "builder rises 24px over 12 bricks (y=%d, %d bricks)" % [s.y, w.events.count("brick")])
	_check(w.terrain.material_at(s.x - 2, s.y) == TerrainMap.BONE, "builder stands on its own bone bricks")
	_check(w.events.has("build_done"), "builder shrugs when out of bricks")

	w = _world([["rect", 0, 200, 150, 20, "stone"], ["rect", 186, 180, 214, 20, "stone"]])
	s = _spawn(w, 140, 200)
	s.make_builder()
	w.run(200)
	_check(s.x > 190 and s.y == 180 and s.dir == 1, "builder walks up onto a ledge it reaches (at %d,%d dir %d)" % [s.x, s.y, s.dir])

	w = _world([["rect", 0, 150, 400, 16, "stone"], ["rect", 0, 220, 400, 20, "stone"]])
	s = _spawn(w, 100, 150)
	s.make_digger()
	w.run(180)
	_check(s.y == 220 and s.state == Skeleton.WALK, "digger breaks through and lands safely (at %d,%d)" % [s.x, s.y])
	_check(not w.terrain.solid_at(100, 158), "digger leaves a shaft")

	w = _world([["rect", 0, 150, 400, 6, "stone"], ["rect", 0, 156, 400, 10, "steel"]])
	s = _spawn(w, 100, 150)
	s.make_digger()
	w.run(22)
	_check(w.events.has("dig_steel") and s.y == 156, "digger stops on iron (y=%d)" % s.y)
	_check(not s.can_dig(w.terrain), "digging is refused while standing on iron")

	w = _world([["rect", 0, 100, 120, 10, "stone"], ["rect", 0, 240, 400, 20, "stone"]])
	var plain = _spawn(w, 100, 100)
	var feather = _spawn(w, 90, 100)
	feather.make_floater()
	w.run(300)
	_check(not plain.is_alive(), "an unprotected 140px fall splats")
	_check(feather.is_alive() and feather.y == 240, "featherfall survives the same fall")

	w = _world([FLOOR])
	var b = _spawn(w, 200, 200)
	b.make_blocker()
	s = _spawn(w, 150, 200)
	w.run(110)
	_check(s.dir == -1 and s.x < 200, "blocker turns an approaching walker")
	b.release_blocker()
	w.run(10)
	_check(b.x > 200, "a released blocker marches on")

func _check_new_skills() -> void:
	# Tunnel: level bore, only against something it can bite.
	var w := _world([FLOOR, ["rect", 150, 120, 60, 80, "stone"]])
	var s = _spawn(w, 100, 200)
	_check(not s.can_tunnel(w.terrain), "tunnel is refused in open air")
	s.x = 142
	_check(s.can_tunnel(w.terrain), "tunnel is offered against a wall")
	s.make_tunneler()
	var follower = _spawn(w, 60, 200)
	w.run(330)
	_check(s.x > 210 and s.y == 200, "tunneler comes out level on the far side (at %d,%d)" % [s.x, s.y])
	_check(w.terrain.solid_at(180, 170) and not w.terrain.solid_at(180, 190), "the tunnel has a roof and a clear passage")
	_check(follower.x > 210 and follower.dir == 1, "the crowd follows through the tunnel (at %d)" % follower.x)

	w = _world([FLOOR, ["rect", 150, 120, 8, 80, "steel"]])
	s = _spawn(w, 142, 200)
	_check(not s.can_tunnel(w.terrain), "tunnel is refused against iron")

	# Mine: a 45-degree ramp anyone can walk back up or down.
	w = _world([["rect", 0, 120, 400, 100, "stone"]])
	s = _spawn(w, 100, 120)
	s.make_miner()
	w.run(40 * Skeleton.MINE_INTERVAL)
	_check(s.x == 140 and s.y == 160, "miner cuts at 45 degrees (at %d,%d)" % [s.x, s.y])
	follower = _spawn(w, 80, 120)
	w.run(60)
	_check(follower.y > 130 and follower.dir == 1 and follower.is_alive(), "the crowd can walk down the ramp (at %d,%d)" % [follower.x, follower.y])

	# Climb: up the face, onto the top.
	w = _world([FLOOR, ["rect", 150, 120, 60, 80, "stone"]])
	s = _spawn(w, 130, 200)
	s.make_climber()
	w.run(230)
	_check(w.events.has("climb_top") and s.y <= 200 and s.x >= 150, "climber tops an 80px wall (at %d,%d)" % [s.x, s.y])
	_check(s.climber, "climbing is permanent")

	# Blast: a fuse, then a hole; the blaster is spent.
	w = _world([["rect", 0, 180, 400, 12, "stone"]])
	s = _spawn(w, 100, 180)
	s.make_blaster()
	w.run(Skeleton.FUSE_TICKS)
	_check(s.is_alive(), "the fuse runs its full time")
	w.run(2)
	_check(not s.is_alive() and w.events.has("burst"), "the blaster goes off")
	_check(not w.terrain.solid_at(s.x, 180), "the blast leaves a crater")

	w = _world([["rect", 0, 180, 400, 12, "steel"]])
	s = _spawn(w, 100, 180)
	s.make_blaster()
	w.run(Skeleton.FUSE_TICKS + 2)
	_check(w.terrain.solid_at(s.x, 180), "iron shrugs off a blast")

func _check_scenery() -> void:
	var w := _world([["rect", 0, 200, 100, 20, "stone"], ["rect", 100, 200, 40, 20, "crumble"], ["rect", 140, 200, 260, 20, "stone"]])
	_spawn(w, 90, 200)
	w.run(90)
	_check(w.terrain.solid_at(120, 205), "crumble holds while the fuse burns")
	w.run(TerrainMap.CRUMBLE_FUSE_TICKS)
	_check(not w.terrain.solid_at(120, 205), "crumble collapses after its fuse")

	w = _world([["rect", 0, 200, 100, 20, "stone"]])
	_spawn(w, 90, 200)
	w.run(120)
	_check(w.events.has("drown"), "a skeleton that drops into the pool drowns")

	# Uplight: carries walkers to the ledge above.
	w = _world([FLOOR, ["rect", 170, 110, 230, 90, "stone"]])
	w.lifts = [Rect2i(145, 98, 24, 103)]
	var s = _spawn(w, 110, 200)
	w.run(260)
	_check(s.y == 110 and s.x >= 170, "an uplight sets walkers down on the ledge (at %d,%d)" % [s.x, s.y])

	# Jaws: one victim, then a pause in which others pass.
	w = _world([FLOOR])
	w.traps = [{"x": 200, "y": 200, "cool": 0, "reset": 66}]
	var first = _spawn(w, 180, 200)
	var second = _spawn(w, 170, 200)
	w.run(70)
	_check(not first.is_alive() and second.is_alive() and second.x > 200, "jaws take one and let the next slip past")

func _check_pixels() -> void:
	# Destruction is per pixel: what is reported gone is exactly what is gone.
	var w := _world([["rect", 0, 100, 400, 100, "stone"]])
	var before := w.terrain.mask.count(TerrainMap.STONE) as int
	var taken: int = w.terrain.carve_disc(200, 150, 17)
	_check(before - w.terrain.mask.count(TerrainMap.STONE) == taken, "a blast reports exactly the pixels it removes (%d)" % taken)
	_check(w.terrain.carve_disc(200, 150, 17) == 0, "carving air removes nothing")
	var got := [0]
	w.terrain.pixels_removed.connect(func(points: PackedVector2Array, _c, _o, _f) -> void: got[0] += points.size())
	w.terrain.flush_debris(Vector2(200, 150), 1.0)
	_check(got[0] > 0 and got[0] <= taken, "debris is made of the removed pixels (%d of %d)" % [got[0], taken])

func _check_crowd() -> void:
	# The real crowd: marching in time, and rewinding to exactly where it was.
	LevelState.goto(6)
	var level := LEVEL_SCENE.instantiate()
	root.add_child(level)
	level.set_process(false)
	var mr: Node = level.minion_root
	mr.set_process(false)
	for i in 300:
		mr.sim_tick()
	var expected := int(mr.sim_beat() * mr.PX_PER_BEAT)
	_check(mr.march == expected, "the crowd marches %d px to the beat (%d of %d)" % [mr.PX_PER_BEAT, mr.march, expected])
	var trail := {}
	var masks := {}
	for i in 300:
		trail[mr.tick_count] = mr.skeletons.map(func(s): return [s.id, s.x, s.y, s.state, s.dir])
		masks[mr.tick_count] = hash(level.terrain_root.mask)
		if i == 100:
			for s in mr.skeletons:
				if mr.is_valid_target(s, "blocker") and mr.assign(s, "blocker"):
					break
		mr.sim_tick()
	var charge: int = mr.charges("blocker")
	mr.rewind(8.0)
	var now: Array = mr.skeletons.map(func(s): return [s.id, s.x, s.y, s.state, s.dir])
	_check(trail.has(mr.tick_count) and now == trail[mr.tick_count] and hash(level.terrain_root.mask) == masks[mr.tick_count], "rewind restores the crowd and the ground exactly")
	_check(mr.charges("blocker") == charge + 1, "rewind hands back the skill that was spent")
	level.free()
