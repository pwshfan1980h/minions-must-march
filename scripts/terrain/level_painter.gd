class_name LevelPainter
extends RefCounted

# Turns a level's shape list into a material mask, then paints that mask with
# per-material pixel textures: coursed dungeon brick, riveted iron plate,
# cracked crumble stone and the player's gold bone bricks. Edges are derived
# from the mask (top highlight, dark underside, side shade), so the same
# painter repaints any region after digging or building.

const Pal := preload("res://scripts/art/palette.gd")

const AIR := 0
const STONE := 1
const STEEL := 2
const BONE := 3
const CRUMBLE := 4

const MATERIALS := {"stone": STONE, "steel": STEEL, "crumble": CRUMBLE, "bone": BONE}
const DEPTH_CAP := 24

static func rasterize(cfg: Dictionary, width: int, height: int) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(width * height)
	mask.fill(AIR)
	# A ragged dungeon ceiling across every level.
	var ceil_rng := RandomNumberGenerator.new()
	ceil_rng.seed = hash(String(cfg.get("name", "")))
	for x in width:
		var depth := 6 + int(2.0 * sin(float(x) * 0.09)) + ceil_rng.randi_range(0, 1)
		if ceil_rng.randf() < 0.035:
			depth += ceil_rng.randi_range(4, 10)
		for y in depth:
			mask[y * width + x] = STEEL
	for shape in cfg.get("terrain", []):
		match String(shape[0]):
			"rect":
				var mat: int = MATERIALS.get(String(shape[5]), STONE)
				_fill_rect(mask, width, height, int(shape[1]), int(shape[2]), int(shape[3]), int(shape[4]), mat)
				if mat != STEEL and int(shape[3]) >= 24:
					_ragged_underside(mask, width, height, int(shape[1]), int(shape[2]) + int(shape[4]), int(shape[3]), mat)
			"pillar":
				_fill_rect(mask, width, height, int(shape[1]), int(shape[2]), 14, height - int(shape[2]), STONE)
				_fill_rect(mask, width, height, int(shape[1]) - 2, int(shape[2]), 18, 3, STONE)
	return mask

static func _fill_rect(mask: PackedByteArray, w: int, h: int, x0: int, y0: int, rw: int, rh: int, mat: int) -> void:
	for y in range(maxi(0, y0), mini(h, y0 + rh)):
		for x in range(maxi(0, x0), mini(w, x0 + rw)):
			mask[y * w + x] = mat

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

# ------------------------------------------------------------- painting ----

static func paint(mask: PackedByteArray, w: int, h: int, biome: String, high_contrast: bool) -> Image:
	var pal := Pal.biome(biome)
	var data := PackedByteArray()
	data.resize(w * h * 4)
	data.fill(0)
	# Column scans give each pixel its distance to air above and below.
	var d_top := PackedInt32Array()
	d_top.resize(w * h)
	var d_bot := PackedInt32Array()
	d_bot.resize(w * h)
	for x in w:
		var run := 0
		for y in h:
			var i := y * w + x
			run = run + 1 if mask[i] != AIR else 0
			d_top[i] = run - 1
		run = 0
		for y in range(h - 1, -1, -1):
			var i := y * w + x
			run = run + 1 if mask[i] != AIR else 0
			d_bot[i] = run - 1
	for y in h:
		for x in w:
			var i := y * w + x
			var m := mask[i]
			if m == AIR:
				if _touches_solid(mask, w, h, x, y):
					var o := i * 4
					data[o] = int(Pal.OUTLINE.r8)
					data[o + 1] = int(Pal.OUTLINE.g8)
					data[o + 2] = int(Pal.OUTLINE.b8)
					data[o + 3] = 200
				continue
			var side_air := (x > 0 and mask[i - 1] == AIR) or (x < w - 1 and mask[i + 1] == AIR)
			var c := color_for(x, y, m, mini(d_top[i], DEPTH_CAP), d_bot[i], side_air, pal, high_contrast)
			var o := i * 4
			data[o] = int(c.r8)
			data[o + 1] = int(c.g8)
			data[o + 2] = int(c.b8)
			data[o + 3] = 255
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)

static func repaint_region(img: Image, mask: PackedByteArray, w: int, h: int, region: Rect2i, biome: String, high_contrast: bool) -> void:
	var pal := Pal.biome(biome)
	var r := region.intersection(Rect2i(0, 0, w, h))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := y * w + x
			var m := mask[i]
			if m == AIR:
				img.set_pixel(x, y, Color(Pal.OUTLINE, 200.0 / 255.0) if _touches_solid(mask, w, h, x, y) else Color(0, 0, 0, 0))
				continue
			var dt := 0
			while dt < DEPTH_CAP and y - dt - 1 >= 0 and mask[(y - dt - 1) * w + x] != AIR:
				dt += 1
			var db := 0
			while db < 3 and y + db + 1 < h and mask[(y + db + 1) * w + x] != AIR:
				db += 1
			var side_air := (x > 0 and mask[i - 1] == AIR) or (x < w - 1 and mask[i + 1] == AIR)
			img.set_pixel(x, y, color_for(x, y, m, dt, db, side_air, pal, high_contrast))

static func _touches_solid(mask: PackedByteArray, w: int, h: int, x: int, y: int) -> bool:
	return (x > 0 and mask[y * w + x - 1] != AIR) or (x < w - 1 and mask[y * w + x + 1] != AIR) \
		or (y > 0 and mask[(y - 1) * w + x] != AIR) or (y < h - 1 and mask[(y + 1) * w + x] != AIR)

static func _h(x: int, y: int) -> int:
	var n := x * 374761393 + y * 668265263
	n = (n ^ (n >> 13)) * 1274126177
	return absi(n ^ (n >> 16))

static func color_for(x: int, y: int, m: int, dt: int, db: int, side_air: bool, pal: Dictionary, hc: bool) -> Color:
	var c: Color
	match m:
		BONE:
			c = Pal.GOLD
			if dt == 0:
				c = Pal.GOLD_LIGHT
			elif db == 0:
				c = Pal.GOLD_DARK
			if hc and dt == 0:
				c = Color.WHITE
			return c
		STEEL:
			var s: Array = pal["steel"]
			var px := posmod(x, 12)
			var py := posmod(y, 8)
			c = s[0]
			if py == 0 or px == 0:
				c = s[1]
			elif py == 7 or px == 11:
				c = s[2]
			elif (px == 2 or px == 9) and (py == 2 or py == 5):
				c = s[3]
			elif _h(x / 12, y / 8) % 3 == 0 and (x + y) % 2 == 0:
				c = (s[0] as Color).darkened(0.08)
		CRUMBLE:
			var cr: Array = pal["crumble"]
			c = cr[0]
			var hsh := _h(x / 3, y / 3)
			if hsh % 5 == 0:
				c = cr[1]
			var crack := posmod(x + y * 2 + (_h(x / 6, 0) % 4), 9) == 0 or posmod(x - y * 2 + (_h(0, y / 5) % 4), 11) == 0
			if crack:
				c = cr[3]
			elif (x + y) % 4 == 0:
				c = (cr[0] as Color).darkened(0.12)
		_:
			var st: Array = pal["stone"]
			var row := y / 5
			var off := 5 if row % 2 == 1 else 0
			var col := (x + off) / 10
			var mortar := posmod(y, 5) == 4 or posmod(x + off, 10) == 9
			if mortar:
				c = st[3]
			else:
				var v := _h(col, row) % 6
				c = st[0]
				if v == 0:
					c = st[1]
				elif v == 1:
					c = (st[0] as Color).lerp(st[2], 0.45)
				if _h(x, y) % 11 == 0:
					c = c.darkened(0.14)
				# The occasional skull set into the masonry.
				if _h(col, row) % 29 == 0 and dt > 2:
					var bx := posmod(x + off, 10)
					var by := posmod(y, 5)
					if bx >= 3 and bx <= 5 and by <= 2:
						var pattern := ["###", "#.#", ".#."]
						if pattern[by][bx - 3] == "#":
							c = pal["inlay"]
	# Edge lighting from the mask.
	if dt == 0:
		c = (c as Color).lightened(0.32) if not hc else Color("f4ecd8")
	elif dt == 1:
		c = (c as Color).lightened(0.12)
		if m == STONE and _h(x, 7) % 5 < 2:
			c = pal["moss"]
	elif db == 0:
		c = Pal.OUTLINE if hc else (c as Color).darkened(0.45)
	elif db == 1:
		c = (c as Color).darkened(0.22)
	elif side_air:
		c = (c as Color).darkened(0.3)
	elif dt > 14 and (x + y) % 2 == 0:
		c = (c as Color).darkened(0.18)
	return c
