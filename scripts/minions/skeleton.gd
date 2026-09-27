extends RefCounted

# One skeleton minion. Pure data + a fixed-rate state machine that reads the
# bitmap terrain directly, Lemmings-style. `x, y` are integer pixels: `y` is the
# terrain row the skeleton stands on (its feet are on row y - 1).

const SpriteAtlas := preload("res://scripts/art/sprite_atlas.gd")
const Pal := preload("res://scripts/art/palette.gd")

enum { WALK, FALL, BLOCK, BUILD, SHRUG, DIG, SPLAT, DROWN, EXIT, GONE }

const TICK := 1.0 / 30.0
const WALK_SPEED := 17.0 / 30.0      # px per tick
const STEP_UP := 5
const STEP_DOWN := 3
const FALL_SPEED := 2.0              # px per tick
const FLOAT_SPEED := 0.7
const FLOAT_OPEN_TICKS := 8
const SAFE_FALL := 72
const BLOCKER_RANGE := 5
const BODY_HEIGHT := 16
const BUILD_CYCLE := 6
const BRICKS := 12
const BRICK_WIDTH := 6
const BRICK_RUN := 4
const BRICK_RISE := 2
const DIG_INTERVAL := 3
const DIG_HALF_WIDTH := 4
const SHRUG_TICKS := 14
const SPLAT_TICKS := 18
const DROWN_TICKS := 32
const EXIT_TICKS := 20
const EXIT_RADIUS := 3

const STATE_NAMES := {
	WALK: "WALKER", FALL: "FALLER", BLOCK: "BLOCKER", BUILD: "BUILDER",
	SHRUG: "SHRUGGER", DIG: "DIGGER", SPLAT: "SPLAT", DROWN: "DROWNING", EXIT: "SAVED",
}

var id := 0
var x := 0
var y := 0
var dir := 1
var state := FALL
var floater := false
var bricks_left := 0
var body_type := "wiry"
var tint := Color.WHITE

var _x_frac := 0.0
var _fall_frac := 0.0
var fall_dist := 0
var _cycle := 0
var state_ticks := 0
var anim_time := 0.0
var _sink := 0.0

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
	return state != SPLAT and state != DROWN and state != EXIT and state != GONE

func is_grounded_state() -> bool:
	return state == WALK or state == SHRUG

func state_name() -> String:
	var n: String = STATE_NAMES.get(state, "")
	if floater and state == WALK:
		return "FLOATER"
	return n

func center() -> Vector2:
	return Vector2(x, y - 8)

# ------------------------------------------------------------------ tick ----

func tick(w) -> void:
	anim_time += TICK
	state_ticks += 1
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
	_x_frac += WALK_SPEED
	while _x_frac >= 1.0:
		_x_frac -= 1.0
		_walk_step(w)
		if state != WALK:
			return
	t.touch(x, y)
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
	if _cycle < BUILD_CYCLE:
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

func can_block() -> bool:
	return state == WALK or state == SHRUG

func can_build() -> bool:
	return state == WALK or state == SHRUG or (state == BUILD and bricks_left <= 3)

func can_dig(t) -> bool:
	if not (state == WALK or state == SHRUG or state == BUILD):
		return false
	for dx in range(-2, 3):
		if t.material_at(x + dx, y) == t.STEEL:
			return false
	return t.is_diggable(x, y)

func can_float() -> bool:
	return is_alive() and not floater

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

# ---------------------------------------------------------------- draw ----

func draw(ci: CanvasItem) -> void:
	var feet := Vector2(x, y)
	var face := float(dir)
	var col := tint
	match state:
		WALK:
			SpriteAtlas.draw(ci, "walk", int(anim_time * 15.0), feet, face, col)
			if floater:
				ci.draw_rect(Rect2(x - 2, y - 20, 4, 1), Pal.FEATHER)
				ci.draw_rect(Rect2(x - 1, y - 21, 2, 1), Pal.FEATHER_SHADE)
		FALL:
			if floater and state_ticks > FLOAT_OPEN_TICKS:
				SpriteAtlas.draw(ci, "float", int(anim_time * 8.0), feet, face, col)
			else:
				SpriteAtlas.draw(ci, "fall", int(anim_time * 12.0), feet, face, col)
		BLOCK:
			SpriteAtlas.draw(ci, "block", int(anim_time * 6.0), feet, face, col)
		BUILD:
			SpriteAtlas.draw(ci, "build", _cycle, feet, face, col)
		SHRUG:
			SpriteAtlas.draw(ci, "shrug", int(anim_time * 8.0), feet, face, col)
		DIG:
			SpriteAtlas.draw(ci, "dig", int(anim_time * 12.0), feet, face, col)
		SPLAT:
			SpriteAtlas.draw(ci, "splat", mini(state_ticks / 2, 7), feet, face, col)
		DROWN:
			SpriteAtlas.draw(ci, "fall", int(anim_time * 12.0), feet + Vector2(0, roundf(_sink)), face, col.darkened(clampf(_sink / 16.0, 0.0, 0.6)))
		EXIT:
			var t := float(state_ticks) / float(EXIT_TICKS)
			var glow := Color(1.0, 1.0, 1.0, 1.0 - t).lerp(Color(Pal.MINT.r, Pal.MINT.g, Pal.MINT.b, 1.0 - t), t)
			SpriteAtlas.draw(ci, "exit", int(anim_time * 10.0), feet + Vector2(0, -roundf(t * 10.0)), face, glow)
