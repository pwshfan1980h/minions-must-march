extends SceneTree

# Unit-style checks of the skeleton state machine on hand-built terrain:
# builder, digger, featherfall, blocker, crumble and the hazard.
#
#   godot --headless --path . -s tests/mechanics_check.gd

const TerrainMap := preload("res://scripts/terrain/terrain_map.gd")
const Skeleton := preload("res://scripts/minions/skeleton.gd")

class World:
	var terrain
	var blockers: Array = []
	var skeletons: Array = []
	var hazard_y := 298
	var exit_pos := Vector2(-999, -999)
	var events: Array[String] = []
	func skeleton_event(_s, kind: String, _data = null) -> void:
		events.append(kind)
	func run(ticks: int) -> void:
		for i in ticks:
			terrain.sim_tick()
			blockers = skeletons.filter(func(s) -> bool: return s.state == Skeleton.BLOCK)
			for s in skeletons:
				s.tick(self)

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _world(shapes: Array) -> World:
	var w := World.new()
	var t := TerrainMap.new()
	t.width = 400
	root.add_child(t)  # _ready loads the campaign level; setup() replaces it
	t.setup({"name": "test", "width": 400, "terrain": shapes})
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
	# Walking and step-up: a 4px step is climbed, an 8px wall turns them.
	var w := _world([["rect", 0, 200, 400, 20, "stone"], ["rect", 120, 196, 40, 4, "stone"], ["rect", 220, 160, 10, 40, "stone"]])
	var s = _spawn(w, 100, 200)
	w.run(30 * 3)
	_check(s.y == 196 and s.x > 120, "walker climbs a 4px step (at %d,%d)" % [s.x, s.y])
	w.run(30 * 5)
	_check(s.dir == -1, "walker turns at a tall wall")

	# Builder: 12 bricks, ends 24px higher, then shrugs and walks on.
	w = _world([["rect", 0, 200, 400, 20, "stone"]])
	s = _spawn(w, 60, 200)
	s.make_builder()
	w.run(12 * Skeleton.BUILD_CYCLE + 4)
	_check(s.y == 200 - 24, "builder rises 24px over 12 bricks (y=%d)" % s.y)
	_check(w.events.count("brick") == 12, "builder lays exactly 12 bricks (%d)" % w.events.count("brick"))
	_check(w.terrain.material_at(s.x - 2, s.y) == TerrainMap.BONE, "builder stands on its own bone bricks")
	_check(w.events.has("build_done"), "builder shrugs when out of bricks")

	# Builder reaching a higher ledge climbs onto it instead of turning back.
	w = _world([["rect", 0, 200, 150, 20, "stone"], ["rect", 186, 180, 214, 20, "stone"]])
	s = _spawn(w, 140, 200)
	s.make_builder()
	w.run(30 * 6)
	_check(s.x > 190 and s.y == 180 and s.dir == 1, "builder hands over to walking at a ledge (at %d,%d dir %d)" % [s.x, s.y, s.dir])

	# Digger: carves through stone, falls through, lands below.
	w = _world([["rect", 0, 150, 400, 16, "stone"], ["rect", 0, 220, 400, 20, "stone"]])
	s = _spawn(w, 100, 150)
	s.make_digger()
	w.run(30 * 6)
	_check(s.y == 220 and s.state == Skeleton.WALK, "digger breaks through and lands safely (at %d,%d)" % [s.x, s.y])
	_check(not w.terrain.solid_at(100, 158), "digger leaves a shaft")

	# Digger stops at steel.
	w = _world([["rect", 0, 150, 400, 6, "stone"], ["rect", 0, 156, 400, 10, "steel"]])
	s = _spawn(w, 100, 150)
	s.make_digger()
	w.run(30 * 3)
	_check(w.events.has("dig_steel") and s.y == 156, "digger stops on steel (y=%d)" % s.y)
	_check(not s.can_dig(w.terrain), "digging is refused while standing on steel")

	# Featherfall: survives a 120px drop that kills an unprotected skeleton.
	w = _world([["rect", 0, 100, 120, 10, "stone"], ["rect", 0, 240, 400, 20, "stone"]])
	var plain = _spawn(w, 100, 100)
	var feather = _spawn(w, 90, 100)
	feather.make_floater()
	w.run(30 * 10)
	_check(plain.state == Skeleton.SPLAT or plain.state == Skeleton.GONE, "unprotected 140px fall splats")
	_check(feather.is_alive() and feather.y == 240, "featherfall survives the same fall")

	# Blocker turns walkers; releasing it lets them through.
	w = _world([["rect", 0, 200, 400, 20, "stone"]])
	var b = _spawn(w, 200, 200)
	b.make_blocker()
	s = _spawn(w, 150, 200)
	w.run(30 * 5)
	_check(s.dir == -1 and s.x < 200, "blocker turns an approaching walker")

	# Crumble: first weight lights the fuse, it collapses later.
	w = _world([["rect", 0, 200, 100, 20, "stone"], ["rect", 100, 200, 40, 20, "crumble"], ["rect", 140, 200, 260, 20, "stone"]])
	s = _spawn(w, 90, 200)
	w.run(30 * 3)
	_check(w.terrain.solid_at(120, 205), "crumble holds while the fuse burns")
	w.run(TerrainMap.CRUMBLE_FUSE_TICKS)
	_check(not w.terrain.solid_at(120, 205), "crumble collapses after its fuse")

	# Hazard: walking off into it drowns.
	w = _world([["rect", 0, 200, 100, 20, "stone"]])
	s = _spawn(w, 90, 200)
	w.run(30 * 4)
	_check(w.events.has("drown"), "a skeleton that drops into the pool drowns")

	if _failures > 0:
		push_error("%d mechanics check(s) failed" % _failures)
		quit(1)
	else:
		print("PASS: all skeleton mechanics behave")
		quit(0)
