class_name LevelPainter
extends RefCounted

# Turns a level's shape list into a material mask, one byte per world pixel.
# The mask is the level: skeletons walk on it, tools carve it, and the terrain
# shader colours it. See docs/level-format.md for the shape vocabulary.

const AIR := 0
const STONE := 1     # cut masonry
const STEEL := 2     # iron: nothing gets through it
const BONE := 3      # the player's bricks
const CRUMBLE := 4   # collapses a while after first weight
const ROCK := 5      # natural ground: earth, cave rock, ice

const MATERIALS := {"stone": STONE, "steel": STEEL, "crumble": CRUMBLE, "bone": BONE, "rock": ROCK}

static func rasterize(cfg: Dictionary, width: int, height: int) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(width * height)
	mask.fill(AIR)
	var noise := FastNoiseLite.new()
	noise.seed = hash(String(cfg.get("name", ""))) % 100000
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.045
	for shape in cfg.get("terrain", []):
		_shape(mask, width, height, shape, noise)
	_weather(mask, width, height, noise)
	return mask

# Chews up to two pixels off exposed rock faces. Runs last, on real outer edges
# only, so shapes that touch never leave a seam between them.
static func _weather(mask: PackedByteArray, w: int, h: int, noise: FastNoiseLite) -> void:
	var src := mask.duplicate()
	for y in range(6, h):
		var row := y * w
		for x in range(1, w - 1):
			if src[row + x] != ROCK or src[row + x - w * 5] == AIR:
				continue  # the first few rows under a surface stay put: they carry feet
			if src[row + x - 1] == AIR or src[row + x + 1] == AIR:
				var side := 1 if src[row + x - 1] == AIR else -1
				var bite := roundi((noise.get_noise_2d(x * 0.6 + side * 40.0, y * 1.7) * 0.5 + 0.5) * 2.4)
				for k in bite:
					var i := row + x + side * k
					if i >= row and i < row + w and src[i] == ROCK:
						mask[i] = AIR

static func _shape(mask: PackedByteArray, w: int, h: int, s: Array, noise: FastNoiseLite) -> void:
	match String(s[0]):
		"rect":     # x, y, w, h, material
			var mat: int = MATERIALS.get(String(s[5]) if s.size() > 5 else "stone", STONE)
			if mat == ROCK:
				_rock_rect(mask, w, h, int(s[1]), int(s[2]), int(s[3]), int(s[4]), noise)
			else:
				_fill_rect(mask, w, h, int(s[1]), int(s[2]), int(s[3]), int(s[4]), mat)
				if mat != STEEL and int(s[3]) >= 24 and int(s[2]) + int(s[4]) < h:
					_ragged_underside(mask, w, h, int(s[1]), int(s[2]) + int(s[4]), int(s[3]), mat)
		"ground":   # x0, x1, top, material: a mass running down past the hazard
			var mat: int = MATERIALS.get(String(s[4]) if s.size() > 4 else "rock", ROCK)
			if mat == ROCK:
				_rock_rect(mask, w, h, int(s[1]), int(s[3]), int(s[2]) - int(s[1]), h - int(s[3]), noise)
			else:
				_fill_rect(mask, w, h, int(s[1]), int(s[3]), int(s[2]) - int(s[1]), h - int(s[3]), mat)
		"slope":    # x0, y0, x1, y1, thickness, material
			_slope(mask, w, h, int(s[1]), int(s[2]), int(s[3]), int(s[4]), int(s[5]), MATERIALS.get(String(s[6]), ROCK), noise)
		"poly":     # material, [x, y, x, y, ...]
			_poly(mask, w, h, s[2], MATERIALS.get(String(s[1]), ROCK))
		"cut":      # x, y, w, h: remove a box
			_fill_rect(mask, w, h, int(s[1]), int(s[2]), int(s[3]), int(s[4]), AIR)
		"cave":     # cx, cy, rx, ry: remove a rough ellipse, but keep its floor flat
			_cave(mask, w, h, int(s[1]), int(s[2]), int(s[3]), int(s[4]), noise)
		"roof":     # base depth, roughness, material: a hanging ceiling
			_roof(mask, w, h, int(s[1]), int(s[2]), MATERIALS.get(String(s[3]), ROCK), noise)
		"pillar":   # x, top: a 14px support down into the hazard
			_fill_rect(mask, w, h, int(s[1]), int(s[2]), 14, h - int(s[2]), STONE)
			_fill_rect(mask, w, h, int(s[1]) - 2, int(s[2]), 18, 3, STONE)

static func _fill_rect(mask: PackedByteArray, w: int, h: int, x0: int, y0: int, rw: int, rh: int, mat: int) -> void:
	for y in range(maxi(0, y0), mini(h, y0 + rh)):
		var row := y * w
		for x in range(maxi(0, x0), mini(w, x0 + rw)):
			mask[row + x] = mat

static func _rock_rect(mask: PackedByteArray, w: int, h: int, x0: int, y0: int, rw: int, rh: int, noise: FastNoiseLite) -> void:
	# Natural ground: a gently rolling top, slightly chewed sides, and a
	# hanging, stalactite-prone belly when it floats.
	var floats := y0 + rh < h and rw >= 60
	for x in range(maxi(0, x0), mini(w, x0 + rw)):
		var edge := mini(x - x0, x0 + rw - 1 - x)
		var roll := roundi((noise.get_noise_2d(x * 1.3, y0 * 3.0) * 0.5 + 0.5) * 2.4)
		var top := y0 + clampi(roll, 0, 2)
		var bottom := mini(h, y0 + rh)
		if floats:
			var belly := noise.get_noise_2d(x * 2.2, y0 * 5.0 + 400.0) * 0.5 + 0.5
			var spike := maxf(0.0, noise.get_noise_2d(x * 7.0, y0 + 900.0) - 0.25) * 26.0
			var taper := clampf(float(edge) / 26.0, 0.0, 1.0)
			bottom = y0 + int(float(rh) * (0.45 + 0.55 * sqrt(taper))) + roundi((belly * 7.0 + spike) * taper)
		for y in range(maxi(0, top), mini(h, bottom)):
			mask[y * w + x] = ROCK

static func _slope(mask: PackedByteArray, w: int, h: int, x0: int, y0: int, x1: int, y1: int, thick: int, mat: int, noise: FastNoiseLite) -> void:
	for x in range(maxi(0, x0), mini(w, x1)):
		var t := float(x - x0) / float(maxi(1, x1 - x0))
		var top := roundi(lerpf(y0, y1, t))
		var belly := roundi((noise.get_noise_2d(x * 2.0, 77.0) * 0.5 + 0.5) * 6.0) if mat == ROCK else 0
		for y in range(maxi(0, top), mini(h, top + thick + belly)):
			mask[y * w + x] = mat

static func _poly(mask: PackedByteArray, w: int, h: int, pts: Array, mat: int) -> void:
	var n := pts.size() / 2
	var y_min := h
	var y_max := 0
	for i in n:
		y_min = mini(y_min, int(pts[i * 2 + 1]))
		y_max = maxi(y_max, int(pts[i * 2 + 1]))
	for y in range(maxi(0, y_min), mini(h, y_max)):
		var xs: Array[float] = []
		var fy := float(y) + 0.5
		for i in n:
			var ax := float(pts[i * 2])
			var ay := float(pts[i * 2 + 1])
			var j := (i + 1) % n
			var bx := float(pts[j * 2])
			var by := float(pts[j * 2 + 1])
			if (ay <= fy) != (by <= fy):
				xs.append(ax + (fy - ay) / (by - ay) * (bx - ax))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			for x in range(maxi(0, ceili(xs[k] - 0.5)), mini(w, ceili(xs[k + 1] - 0.5))):
				mask[y * w + x] = mat

static func _cave(mask: PackedByteArray, w: int, h: int, cx: int, cy: int, rx: int, ry: int, noise: FastNoiseLite) -> void:
	for x in range(maxi(0, cx - rx), mini(w, cx + rx)):
		var t := float(x - cx) / float(rx)
		var half := sqrt(maxf(0.0, 1.0 - t * t)) * ry
		var top := cy - int(half) + roundi(noise.get_noise_2d(x * 2.0, cy * 2.0) * 3.0)
		for y in range(maxi(0, top), mini(h, cy + int(minf(half, ry * 0.55)))):
			mask[y * w + x] = AIR

static func _roof(mask: PackedByteArray, w: int, h: int, depth: int, rough: int, mat: int, noise: FastNoiseLite) -> void:
	for x in w:
		var n := noise.get_noise_2d(x * 0.6, -300.0) * 0.5 + 0.5
		var spike := maxf(0.0, noise.get_noise_2d(x * 3.2, -600.0) - 0.2) * rough * 1.6
		var d := depth + roundi(n * rough * 0.7 + spike) if mat == ROCK else depth + (4 if (x / 18) % 5 == 0 else 0)
		for y in range(0, mini(h, d)):
			if mask[y * w + x] == AIR:
				mask[y * w + x] = STEEL if y < 3 else mat

static func _ragged_underside(mask: PackedByteArray, w: int, h: int, x0: int, bottom: int, rw: int, mat: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = x0 * 7919 + bottom * 131
	var x := x0 + 2
	while x < x0 + rw - 2:
		var run := rng.randi_range(2, 6)
		var drop := rng.randi_range(0, 3)
		if rng.randf() < 0.12:
			drop = rng.randi_range(5, 9)
			run = 2
		for dx in run:
			var cx := x + dx
			if cx >= x0 + rw - 1:
				break
			var d := drop if run > 2 else drop - dx
			for dy in maxi(0, d):
				var y := bottom + dy
				if y < h and cx >= 0 and cx < w and mask[y * w + cx] == AIR:
					mask[y * w + cx] = mat
		x += run

# The floor row nearest to (x, y), looking a little up and down. Lets doors,
# traps and props sit on ground that isn't perfectly flat.
static func snap_to_floor(mask: PackedByteArray, w: int, h: int, x: int, y: int, reach := 12) -> int:
	if x < 0 or x >= w:
		return y
	for d in reach + 1:
		for yy in [y + d, y - d]:
			if yy > 0 and yy < h and mask[yy * w + x] != AIR and mask[(yy - 1) * w + x] == AIR:
				return yy
	return y
