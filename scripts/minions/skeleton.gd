extends RefCounted

# One skeleton minion. Pure data + a fixed-rate state machine that reads the
# bitmap terrain directly, Lemmings-style. `x, y` are integer pixels: `y` is the
# terrain row the skeleton stands on (its feet are on row y - 1).

const SpriteAtlas := preload("res://scripts/art/sprite_atlas.gd")
const Pal := preload("res://scripts/art/palette.gd")
const PixelFont := preload("res://scripts/art/pixel_font.gd")

enum { WALK, FALL, BLOCK, BUILD, SHRUG, DIG, SPLAT, DROWN, EXIT, GONE, TUNNEL, MINE, CLIMB, RISE, BURST, SNAPPED }

const TICK := 1.0 / 30.0
const STEP_UP := 5
const STEP_DOWN := 3
const FALL_SPEED := 2.0              # px per tick
const FLOAT_SPEED := 0.7
const FLOAT_OPEN_TICKS := 8
const SAFE_FALL := 72
const BLOCKER_RANGE := 5
const BODY_HEIGHT := 16
const BUILD_CYCLE := 6                # ticks per brick; the crowd shortens it for fast songs
const BRICKS := 12
const BRICK_WIDTH := 6
const BRICK_RUN := 4
const BRICK_RISE := 2
const DIG_INTERVAL := 3
const DIG_HALF_WIDTH := 4
const TUNNEL_INTERVAL := 3           # ticks per pixel of tunnel
const TUNNEL_REACH := 5              # how far ahead the pick bites
const TUNNEL_HEIGHT := 17
const TUNNEL_NOTICE := 12            # how close a wall must be to assign TUNNEL
const MINE_INTERVAL := 4             # ticks per pixel of 45-degree ramp
const CLIMB_SPEED := 0.5             # px per tick
const CLIMB_CLEARANCE := 10          # headroom needed to step off a wall top
const RISE_SPEED := 1.3              # px per tick inside an uplight
const FUSE_TICKS := 90
const BLAST_RADIUS := 17
const BLAST_LIFT := 8                # the blast centres this far above the feet
const SHRUG_TICKS := 14
const SPLAT_TICKS := 26
const DROWN_TICKS := 32
const EXIT_TICKS := 20
const EXIT_RADIUS := 3

const STATE_NAMES := {
	WALK: "WALKER", FALL: "FALLER", BLOCK: "BLOCKER", BUILD: "BUILDER",
	SHRUG: "SHRUGGER", DIG: "DIGGER", SPLAT: "SPLAT", DROWN: "DROWNING", EXIT: "SAVED",
	TUNNEL: "TUNNELER", MINE: "MINER", CLIMB: "CLIMBER", RISE: "RISING", BURST: "BOOM", SNAPPED: "SNAPPED",
}

var id := 0
var x := 0
var y := 0
var dir := 1
var state := FALL
var floater := false
var climber := false
var fuse := -1               # ticks until BLAST goes off, -1 = not lit
var bricks_left := 0
var body_type := "wiry"
var tint := Color.WHITE

# Horizontal remainder while gliding off an uplight.
var _x_frac := 0.0
var _fall_frac := 0.0
var fall_dist := 0
var stride := 0             # frame of the walk cycle, driven by the crowd's march clock
var _cycle := 0
var state_ticks := 0
var anim_time := 0.0
var _sink := 0.0
var _climb_frac := 0.0

func _init(start: Vector2, facing: int, n: int) -> void:
	id = n
	x = int(start.x)
	y = int(start.y)
	dir = 1 if facing >= 0 else -1
	var rng := RandomNumberGenerator.new()
	rng.seed = n * 7919 + 13
	body_type = ["tall", "stocky", "wiry"][rng.randi() % 3]
	var v := rng.randf_range(0.9, 1.0)
	tint = Color(v, v, v * rng.randf_range(0.96, 1.02), 1.0)
	# Stagger the gait so the crowd shuffles instead of marching in lockstep.
	anim_time = rng.randf_range(0.0, 0.5)

func is_alive() -> bool:
	return state != SPLAT and state != DROWN and state != EXIT and state != GONE and state != BURST and state != SNAPPED

func is_grounded_state() -> bool:
	return state == WALK or state == SHRUG

func state_name() -> String:
	var n: String = STATE_NAMES.get(state, "")
	if fuse >= 0:
		return "FUSE LIT"
	if state == WALK:
		if floater and climber:
			return "ATHLETE"
		if climber:
			return "CLIMBER"
		if floater:
			return "FLOATER"
	return n

func center() -> Vector2:
	return Vector2(x, y - 8)

# A full copy for the rewind history.
func snapshot():
	var c = get_script().new(Vector2(x, y), dir, id)
	for key in ["x", "y", "dir", "state", "floater", "climber", "fuse", "bricks_left", "_x_frac", "_fall_frac",
			"fall_dist", "stride", "_cycle", "state_ticks", "anim_time", "_sink", "_climb_frac"]:
		c.set(key, get(key))
	return c

# ------------------------------------------------------------------ tick ----

func tick(w) -> void:
	anim_time += TICK
	stride = posmod(w.march + (5 if id % 2 else 0), 10)
	state_ticks += 1
	if fuse >= 0 and is_alive():
		fuse -= 1
		if fuse < 0:
			_burst(w)
			return
	if (state == WALK or state == FALL or state == SHRUG or state == CLIMB) and _in_lift(w) != null:
		_set_state(RISE)
		_climb_frac = 0.0
		w.skeleton_event(self, "rise")
	match state:
		WALK: _tick_walk(w)
		FALL: _tick_fall(w)
		BLOCK: _tick_block(w)
		BUILD: _tick_build(w)
		SHRUG:
			if not _supported(w.terrain):
				_start_fall()
			elif state_ticks >= SHRUG_TICKS:
				_set_state(WALK)
		DIG: _tick_dig(w)
		TUNNEL: _tick_tunnel(w)
		MINE: _tick_mine(w)
		CLIMB: _tick_climb(w)
		RISE: _tick_rise(w)
		BURST, SNAPPED:
			if state_ticks >= SPLAT_TICKS:
				_set_state(GONE)
		SPLAT:
			if state_ticks >= SPLAT_TICKS:
				_set_state(GONE)
		DROWN:
			_sink += 0.45
			if state_ticks >= DROWN_TICKS:
				_set_state(GONE)
		EXIT:
			if state_ticks >= EXIT_TICKS:
				_set_state(GONE)
	if is_alive() and y >= w.hazard_y + 3:
		_drown(w)

func _set_state(s: int) -> void:
	state = s
	state_ticks = 0
	_cycle = 0

func _supported(t) -> bool:
	return t.solid_at(x, y) or t.solid_at(x - 1, y) or t.solid_at(x + 1, y)

func _start_fall() -> void:
	_set_state(FALL)
	fall_dist = 0
	_fall_frac = 0.0

func _tick_walk(w) -> void:
	var t = w.terrain
	if not t.solid_at(x, y):
		var found := false
		for d in range(1, STEP_DOWN + 1):
			if t.solid_at(x, y + d):
				y += d
				found = true
				break
		if not found:
			_start_fall()
			return
	# The crowd owns the tempo: everyone moves on the same ticks, five pixels to
	# a step, two steps to a beat, so every footfall is on an eighth note.
	for i in w.walk_px:
		_walk_step(w)
		if state != WALK:
			return
	t.touch(x, y)
	if _check_trap(w):
		return
	_check_exit(w)

func _walk_step(w) -> void:
	var t = w.terrain
	for b in w.blockers:
		if b != self and absi(b.y - y) <= 10 and (b.x - x) * dir > 0 and absi(b.x - x) <= BLOCKER_RANGE:
			dir = -dir
			return
	var nx := x + dir
	var h := 0
	while h <= STEP_UP and t.solid_at(nx, y - 1 - h):
		h += 1
	if h > STEP_UP:
		if climber and not t.solid_at(x, y - BODY_HEIGHT - 1):
			_set_state(CLIMB)
			_climb_frac = 0.0
			return
		dir = -dir
		return
	x = nx
	if h > 0:
		y -= h
		return
	if t.solid_at(x, y):
		return
	for d in range(1, STEP_DOWN + 1):
		if t.solid_at(x, y + d):
			y += d
			return
	_start_fall()
	w.skeleton_event(self, "fall_start")

func _tick_fall(w) -> void:
	var t = w.terrain
	var speed := FALL_SPEED
	if floater and state_ticks > FLOAT_OPEN_TICKS:
		speed = FLOAT_SPEED
	_fall_frac += speed
	while _fall_frac >= 1.0:
		_fall_frac -= 1.0
		if t.solid_at(x, y):
			_land(w)
			return
		y += 1
		fall_dist += 1
		if y >= w.hazard_y + 3:
			return
		if y > t.height + 24:
			_set_state(GONE)
			w.skeleton_event(self, "lost_offscreen")
			return

func _land(w) -> void:
	if fall_dist > SAFE_FALL and not floater:
		_set_state(SPLAT)
		w.skeleton_event(self, "splat")
		return
	if fall_dist > SAFE_FALL and floater:
		w.skeleton_event(self, "feather_save")
	_set_state(WALK)
	w.skeleton_event(self, "land")
	_check_exit(w)

func _tick_block(w) -> void:
	if not _supported(w.terrain):
		_start_fall()
		w.skeleton_event(self, "blocker_freed")

func _tick_build(w) -> void:
	var t = w.terrain
	_cycle += 1
	if _cycle == 3:
		# Each brick also covers the builder's own column, so it can climb in
		# place when pressed up against a ledge.
		t.add_brick(x, x + dir * BRICK_WIDTH, y - BRICK_RISE, y - 1)
		bricks_left -= 1
		w.skeleton_event(self, "brick")
	if _cycle < w.build_cycle:
		return
	_cycle = 0
	y -= BRICK_RISE
	# Look ahead: a solid band at body height is a wall (turn around); solid
	# only within step height is a ledge the skeleton can walk up onto.
	var free := 0
	var wall := false
	var ledge := false
	for k in range(1, BRICK_RUN + 1):
		var cx := x + dir * k
		if _solid_band(t, cx, y - BODY_HEIGHT + 2, y - STEP_UP - 1):
			wall = true
			break
		if _solid_band(t, cx, y - STEP_UP, y - 1):
			ledge = true
			break
		free = k
	x += dir * free
	if ledge:
		_set_state(WALK)
		w.skeleton_event(self, "build_ledge")
	elif wall and free == 0:
		dir = -dir
		_set_state(WALK)
		w.skeleton_event(self, "build_blocked")
	elif bricks_left <= 0:
		_set_state(SHRUG)
		w.skeleton_event(self, "build_done")

func _solid_band(t, cx: int, y_top: int, y_bottom: int) -> bool:
	for hy in range(y_top, y_bottom + 1):
		if t.solid_at(cx, hy):
			return true
	return false

func _tick_dig(w) -> void:
	var t = w.terrain
	_cycle += 1
	if _cycle < DIG_INTERVAL:
		return
	_cycle = 0
	for dx in range(-2, 3):
		if t.material_at(x + dx, y) == t.STEEL:
			_set_state(SHRUG)
			w.skeleton_event(self, "dig_steel")
			return
	var removed: int = t.carve_row(x - DIG_HALF_WIDTH, x + DIG_HALF_WIDTH, y)
	w.skeleton_event(self, "dig", removed)
	y += 1
	var any := false
	for dx in range(-2, 3):
		if t.solid_at(x + dx, y):
			any = true
			break
	if not any:
		_start_fall()
		w.skeleton_event(self, "dig_through")

# ---- tunnel: a level bore through whatever is in front ----

func _tick_tunnel(w) -> void:
	var t = w.terrain
	if not _supported(t):
		_start_fall()
		return
	_cycle += 1
	if _cycle < TUNNEL_INTERVAL:
		return
	_cycle = 0
	var top := y - TUNNEL_HEIGHT
	# Iron stops the pick cold.
	for k in range(1, TUNNEL_REACH + 1):
		for hy in range(y - 12, y):
			if t.material_at(x + dir * k, hy) == t.STEEL:
				_set_state(SHRUG)
				w.skeleton_event(self, "dig_steel")
				return
	var removed := 0
	for k in range(1, TUNNEL_REACH + 1):
		# A rounded face: the tips of the bore lag behind its middle.
		var inset := maxi(0, k - 2)
		removed += t.carve_column(x + dir * k, top + inset, y - 1 - maxi(0, k - 4))
	w.skeleton_event(self, "tunnel", removed)
	x += dir
	# Follow a gently falling floor, the way a walker would.
	if not t.solid_at(x, y):
		for d in range(1, STEP_DOWN + 1):
			if t.solid_at(x, y + d):
				y += d
				break
	if not _wall_ahead(t, TUNNEL_NOTICE):
		_set_state(WALK)
		w.skeleton_event(self, "tunnel_done")

func _wall_ahead(t, reach: int) -> bool:
	for k in range(1, reach + 1):
		for hy in range(y - 12, y - STEP_UP):
			if t.solid_at(x + dir * k, hy):
				return true
	return false

# ---- mine: a 45-degree ramp down ----

func _tick_mine(w) -> void:
	var t = w.terrain
	_cycle += 1
	if _cycle < MINE_INTERVAL:
		return
	_cycle = 0
	var nx := x + dir
	var ny := y + 1
	for k in range(0, 5):
		for hy in range(ny - 12, ny + 1):
			if t.material_at(nx + dir * k, hy) == t.STEEL:
				_set_state(SHRUG)
				w.skeleton_event(self, "dig_steel")
				return
	var removed := 0
	for k in range(0, 5):
		removed += t.carve_column(nx + dir * k, ny - 16 + k, ny - 1 - maxi(0, k - 1))
	w.skeleton_event(self, "mine", removed)
	x = nx
	y = ny
	if not _supported(t):
		_start_fall()
		w.skeleton_event(self, "dig_through")

# ---- climb: hand over hand up a wall ----

func _tick_climb(w) -> void:
	var t = w.terrain
	_climb_frac += CLIMB_SPEED
	while _climb_frac >= 1.0:
		_climb_frac -= 1.0
		# The face may be chewed back a pixel or three; it is still a handhold.
		var grip := 0
		for k in range(1, 4):
			if _solid_band(t, x + dir * k, y - CLIMB_CLEARANCE, y - 1):
				grip = k
				break
		if grip == 0:
			for k in range(1, 4):
				if t.solid_at(x + dir * k, y):
					x += dir * k
					break
			_set_state(WALK)
			w.skeleton_event(self, "climb_top")
			return
		if t.solid_at(x, y - BODY_HEIGHT - 1):
			# A lip: lean out round it. A real ceiling: let go and head back.
			var clear := 0
			for k in range(1, 3):
				if not t.solid_at(x - dir * k, y - BODY_HEIGHT - 1) and not t.solid_at(x - dir * k, y - 1):
					clear = k
					break
			if clear == 0:
				dir = -dir
				_start_fall()
				return
			x -= dir * clear
		y -= 1

# ---- uplight: a warm draft that carries anyone upward ----

func _in_lift(w) -> Variant:
	for r in w.lifts:
		if x >= r.position.x and x < r.end.x and y > r.position.y + 1 and y <= r.end.y:
			return r
	return null

func _tick_rise(w) -> void:
	var t = w.terrain
	var lift = null
	for r in w.lifts:
		if x >= r.position.x and x < r.end.x and y >= r.position.y and y <= r.end.y:
			lift = r
			break
	if lift == null:
		# Drift on a little so a gap between draft and ledge can't swallow anyone.
		_cycle += 1
		if _cycle > 10 or _solid_band(t, x, y, y + 10):
			_start_fall()
		elif not _solid_band(t, x + dir, y - BODY_HEIGHT + 2, y - 1):
			x += dir
		return
	if y > lift.position.y:
		_climb_frac += RISE_SPEED
		while _climb_frac >= 1.0 and y > lift.position.y:
			_climb_frac -= 1.0
			if t.solid_at(x, y - BODY_HEIGHT):
				break
			y -= 1
		return
	# At the crest, glide off in the direction it was marching.
	_x_frac += 1.0
	while _x_frac >= 1.0:
		_x_frac -= 1.0
		if _solid_band(t, x + dir, y - BODY_HEIGHT + 2, y - 1):
			dir = -dir
			return
		x += dir

func _burst(w) -> void:
	_set_state(BURST)
	w.terrain.carve_disc(x, y - BLAST_LIFT, BLAST_RADIUS)
	w.skeleton_event(self, "burst")

func _check_trap(w) -> bool:
	for trap in w.traps:
		if int(trap["cool"]) <= 0 and absi(x - int(trap["x"])) <= 1 and absi(y - int(trap["y"])) <= 3:
			trap["cool"] = int(trap["reset"])
			_set_state(SNAPPED)
			w.skeleton_event(self, "snapped")
			return true
	return false

func _check_exit(w) -> void:
	var e: Vector2 = w.exit_pos
	if absi(x - int(e.x)) <= EXIT_RADIUS and absi(y - int(e.y)) <= 4:
		_set_state(EXIT)
		w.skeleton_event(self, "exit")

func _drown(w) -> void:
	y = w.hazard_y + 2
	_set_state(DROWN)
	w.skeleton_event(self, "drown")

# -------------------------------------------------------------- skills ----

func is_working() -> bool:
	return state == BUILD or state == DIG or state == TUNNEL or state == MINE

func can_block() -> bool:
	return state == WALK or state == SHRUG or is_working()

func can_build() -> bool:
	return state == WALK or state == SHRUG or state == DIG or state == TUNNEL or state == MINE or (state == BUILD and bricks_left <= 3)

func can_dig(t) -> bool:
	if not (state == WALK or state == SHRUG or state == BUILD or state == TUNNEL or state == MINE):
		return false
	for dx in range(-2, 3):
		if t.material_at(x + dx, y) == t.STEEL:
			return false
	return t.is_diggable(x, y)

func can_float() -> bool:
	return is_alive() and not floater

func can_climb() -> bool:
	return is_alive() and not climber

func can_blast() -> bool:
	return is_alive() and fuse < 0

func can_tunnel(t) -> bool:
	# Needs a wall within reach whose first solid pixel gives way to a pick, so
	# a click can never waste the charge on open air or iron.
	if not (state == WALK or state == SHRUG or state == BUILD or state == DIG or state == MINE):
		return false
	for k in range(1, TUNNEL_NOTICE + 1):
		for hy in range(y - 12, y - STEP_UP):
			var m: int = t.material_at(x + dir * k, hy)
			if m == t.STEEL:
				return false
			if m != t.AIR:
				return true
	return false

func can_mine(t) -> bool:
	if not (state == WALK or state == SHRUG or state == BUILD or state == DIG or state == TUNNEL):
		return false
	for k in range(0, 4):
		if t.material_at(x + dir * k, y) == t.STEEL or t.material_at(x + dir * k, y + 1) == t.STEEL:
			return false
	return t.is_diggable(x + dir, y) and t.is_diggable(x + dir, y + 1)

func make_blocker() -> void:
	_set_state(BLOCK)

func release_blocker() -> void:
	_set_state(WALK)

func make_builder() -> void:
	_set_state(BUILD)
	bricks_left = BRICKS

func make_digger() -> void:
	_set_state(DIG)

func make_floater() -> void:
	floater = true

func make_climber() -> void:
	climber = true

func make_blaster() -> void:
	fuse = FUSE_TICKS

func make_tunneler() -> void:
	_set_state(TUNNEL)

func make_miner() -> void:
	_set_state(MINE)

# ---------------------------------------------------------------- draw ----

# `beat` is the crowd's position in the song; work is swung in time with it.
func draw(ci: CanvasItem, beat := 0.0) -> void:
	var feet := Vector2(x, y)
	var face := float(dir)
	var col := tint
	var lit := fuse >= 0
	if lit:
		# The fuse flashes faster as it runs out.
		var rate := 4 if fuse < 30 else 8
		if (fuse / rate) % 2 == 0:
			col = Color(1.0, 0.62, 0.5)
	match state:
		WALK:
			SpriteAtlas.draw(ci, "panic" if lit else "walk", stride, feet, face, col)
		FALL:
			if floater and state_ticks > FLOAT_OPEN_TICKS:
				SpriteAtlas.draw(ci, "float", SpriteAtlas.frame_at_time("float", anim_time), feet, face, col)
			else:
				SpriteAtlas.draw(ci, "fall", SpriteAtlas.frame_at_time("fall", anim_time), feet, face, col)
		BLOCK:
			SpriteAtlas.draw(ci, "block", int(beat * 4.0), feet, face, col)
		BUILD:
			SpriteAtlas.draw(ci, "build", _cycle, feet, face, col)
		SHRUG:
			SpriteAtlas.draw(ci, "shrug", SpriteAtlas.frame_at_time("shrug", anim_time), feet, face, col)
		DIG:
			SpriteAtlas.draw(ci, "dig", int(beat * 8.0) + 2, feet, face, col)
		TUNNEL:
			SpriteAtlas.draw(ci, "tunnel", int(beat * 8.0) + 4, feet, face, col)
		MINE:
			SpriteAtlas.draw(ci, "mine", int(beat * 8.0) + 5, feet, face, col)
		CLIMB:
			SpriteAtlas.draw(ci, "climb", SpriteAtlas.frame_at_time("climb", anim_time), feet, face, col)
		RISE:
			SpriteAtlas.draw(ci, "rise", SpriteAtlas.frame_at_time("rise", anim_time), feet, face, col.lightened(0.1))
		BURST:
			pass
		SNAPPED:
			if state_ticks < 6:
				SpriteAtlas.draw(ci, "fall", SpriteAtlas.frame_at_time("fall", anim_time), feet, face, col)
			else:
				SpriteAtlas.draw(ci, "splat", mini(state_ticks / 2, 9), feet, face, col)
		SPLAT:
			SpriteAtlas.draw(ci, "splat", mini(state_ticks / 2, 9), feet, face, col)
		DROWN:
			SpriteAtlas.draw(ci, "fall", SpriteAtlas.frame_at_time("fall", anim_time), feet + Vector2(0, roundf(_sink)), face, col.darkened(clampf(_sink / 16.0, 0.0, 0.6)))
		EXIT:
			var t := float(state_ticks) / float(EXIT_TICKS)
			var glow := Color(1.0, 1.0, 1.0, 1.0 - t).lerp(Color(Pal.MINT.r, Pal.MINT.g, Pal.MINT.b, 1.0 - t), t)
			SpriteAtlas.draw(ci, "exit", SpriteAtlas.frame_at_time("exit", anim_time), feet + Vector2(0, -roundf(t * 10.0)), face, glow)
	if is_alive():
		_draw_badges(ci)

# Permanent skills stay visible: a red headband for climbers, a plume for
# feather-fallers, and a countdown over anyone with a lit fuse.
func _draw_badges(ci: CanvasItem) -> void:
	var hy := y - 18
	var parachuting := state == FALL and floater and state_ticks > FLOAT_OPEN_TICKS
	if climber and not parachuting:
		ci.draw_rect(Rect2(x - 2 if dir > 0 else x - 3, hy + 1, 6, 1), Pal.CLIMB_COLOR)
		ci.draw_rect(Rect2(x - 4 if dir > 0 else x + 4, hy + 1 + int(anim_time * 6.0) % 2, 1, 2), Pal.CLIMB_COLOR)
	if floater and not parachuting:
		ci.draw_rect(Rect2(x, hy - 5, 1, 5), Pal.FEATHER)
		ci.draw_rect(Rect2(x - dir, hy - 6, 1, 4), Pal.FEATHER_SHADE)
	if fuse >= 0:
		var n := str(fuse / 30 + 1)
		PixelFont.draw_text(ci, Vector2(x - 2, y - 32), n, Pal.EMBER_HOT if fuse % 10 < 6 else Pal.BLOOD, 1, Pal.INK)
