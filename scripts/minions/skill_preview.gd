class_name SkillPreview
extends RefCounted

# Ghosts what the selected tool would do if you clicked right now: the stair a
# builder would lay, the shaft a digger would sink, the exact crater a blast
# would leave. It only reads the terrain, using the same numbers as the sim.

const Skeleton := preload("res://scripts/minions/skeleton.gd")
const TerrainMap := preload("res://scripts/terrain/terrain_map.gd")
const Jobs := preload("res://scripts/core/jobs.gd")

static func draw(ci: CanvasItem, s, job: String, t, time: float) -> void:
	if t == null:
		return
	var c: Color = Jobs.color(job)
	var march := int(time * 10.0)
	match job:
		"builder": _build(ci, s, t, c, march)
		"digger": _dig(ci, s, t, c, march)
		"tunneler": _tunnel(ci, s, t, c, march)
		"miner": _mine(ci, s, t, c, march)
		"climber": _climb(ci, s, t, c, march)
		"blaster": _blast(ci, s, t, c)
		"blocker":
			if s.state != Skeleton.BLOCK:
				c.a = 0.5
				for side in [-1, 1]:
					ci.draw_rect(Rect2(s.x + side * (Skeleton.BLOCKER_RANGE + 3), s.y - 14, 1, 14), c)

static func _dot(ci: CanvasItem, x: int, y: int, c: Color, i: int, march: int) -> void:
	c.a = 0.95 if posmod(i - march, 6) < 3 else 0.38
	ci.draw_rect(Rect2(x, y, 1, 1), c)

static func _build(ci: CanvasItem, s, t, c: Color, march: int) -> void:
	var x: int = s.x
	var y: int = s.y
	var i := 0
	for b in Skeleton.BRICKS:
		var by := y - Skeleton.BRICK_RISE
		for k in range(1, Skeleton.BRICK_WIDTH + 1):
			if not t.solid_at(x + s.dir * k, by):
				_dot(ci, x + s.dir * k, by, c, i, march)
			i += 1
		y = by
		var free := 0
		for k in range(1, Skeleton.BRICK_RUN + 1):
			if s._solid_band(t, x + s.dir * k, y - Skeleton.BODY_HEIGHT + 2, y - 1):
				break
			free = k
		x += s.dir * free
		if free < Skeleton.BRICK_RUN:
			break

static func _dig(ci: CanvasItem, s, t, c: Color, march: int) -> void:
	var half := Skeleton.DIG_HALF_WIDTH
	for d in 200:
		var y: int = s.y + d
		var steel := false
		var any := false
		for dx in range(-2, 3):
			var m: int = t.material_at(s.x + dx, y)
			steel = steel or m == TerrainMap.STEEL
			any = any or m != TerrainMap.AIR
		if steel or not any or y >= t.height:
			for dx in range(-half, half + 1):
				_dot(ci, s.x + dx, y - 1, c, dx, march)
			return
		_dot(ci, s.x - half - 1, y, c, d, march)
		_dot(ci, s.x + half + 1, y, c, d, march)

static func _tunnel(ci: CanvasItem, s, t, c: Color, march: int) -> void:
	var gap := 0
	for d in range(1, 400):
		var x: int = s.x + s.dir * d
		var hit := false
		for hy in range(s.y - 12, s.y - Skeleton.STEP_UP):
			var m: int = t.material_at(x, hy)
			if m == TerrainMap.STEEL:
				return
			hit = hit or m != TerrainMap.AIR
		gap = 0 if hit else gap + 1
		if gap > Skeleton.TUNNEL_NOTICE:
			return
		if hit:
			_dot(ci, x, s.y - Skeleton.TUNNEL_HEIGHT, c, d, march)
			_dot(ci, x, s.y - 1, c, d, march)

static func _mine(ci: CanvasItem, s, t, c: Color, march: int) -> void:
	for d in range(1, 300):
		var x: int = s.x + s.dir * d
		var y: int = s.y + d
		if y >= t.height or t.material_at(x, y) == TerrainMap.STEEL:
			return
		if not t.solid_at(x, y) and not t.solid_at(x - 1, y) and not t.solid_at(x + 1, y):
			return
		_dot(ci, x, y - 1, c, d, march)
		_dot(ci, x, y - 17, c, d, march)

static func _climb(ci: CanvasItem, s, t, c: Color, march: int) -> void:
	# Shows the first wall ahead that would be climbed.
	var y: int = s.y
	for d in range(1, 90):
		var x: int = s.x + s.dir * d
		if s._solid_band(t, x, y - Skeleton.STEP_UP - 1, y - Skeleton.STEP_UP - 1):
			for up in 220:
				if y - up < 14 or t.solid_at(x - s.dir, y - up - 17) or not s._solid_band(t, x, y - up - Skeleton.CLIMB_CLEARANCE, y - up - 1):
					return
				_dot(ci, x - s.dir * 2, y - up - 1, c, -up, march)
			return

static func _blast(ci: CanvasItem, s, t, c: Color) -> void:
	var cy: int = s.y - Skeleton.BLAST_LIFT
	var r := Skeleton.BLAST_RADIUS
	for dy in range(-r, r + 1):
		var half := TerrainMap.blast_half_width(dy, r)
		for x in range(s.x - half, s.x + half + 1):
			var m: int = t.material_at(x, cy + dy)
			if m != TerrainMap.AIR and m != TerrainMap.STEEL:
				ci.draw_rect(Rect2(x, cy + dy, 1, 1), Color(c.r, c.g, c.b, 0.5 if (x + dy) % 2 == 0 else 0.22))
		c.a = 0.8
		ci.draw_rect(Rect2(s.x - half, cy + dy, 1, 1), c)
		ci.draw_rect(Rect2(s.x + half, cy + dy, 1, 1), c)
