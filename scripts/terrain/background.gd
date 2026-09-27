extends Node2D

# The dungeon's back wall, painted once per level into a world-sized image:
# coursed masonry, arched recesses (some with barred windows, some with skull
# niches or shackles), pillars and hanging chains. Torches, window light
# shafts and drifting dust are animated on top at a low redraw rate.

const LevelState := preload("res://scripts/core/level_state.gd")
const Pal := preload("res://scripts/art/palette.gd")

const REDRAW_FPS := 15.0
const ARCH_SPACING := 128
const ARCH_WIDTH := 60

var width := 720
var height := LevelState.HEIGHT
var biome := "crypt"
var lights: Array[Dictionary] = []   # read by the glow layer
var _texture: ImageTexture
var _windows: Array[Vector2i] = []
var _torches: Array[Vector2i] = []
var _motes: Array[Vector3] = []
var _time := 0.0
var _redraw := 0.0
var _reduced_motion := false

func _ready() -> void:
	var cfg := LevelState.config()
	width = int(cfg.get("width", 720))
	biome = String(cfg.get("biome", "crypt"))
	_paint()
	var rng := RandomNumberGenerator.new()
	rng.seed = width * 31 + hash(biome)
	for i in 26:
		_motes.append(Vector3(rng.randf_range(0, width), rng.randf_range(20, 290), rng.randf_range(0, TAU)))

func set_accessibility_settings(settings: Dictionary) -> void:
	_reduced_motion = bool(settings.get("reduced_motion", false))

func _process(delta: float) -> void:
	_time += delta
	_redraw += delta
	if _redraw >= 1.0 / (4.0 if _reduced_motion else REDRAW_FPS):
		_redraw = 0.0
		queue_redraw()

func _h(x: int, y: int) -> int:
	var n := x * 73856093 ^ y * 19349663
	n = (n ^ (n >> 13)) * 1274126177
	return absi(n ^ (n >> 16))

func _paint() -> void:
	var pal := Pal.biome(biome)
	var wall: Array = pal["wall"]
	var img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	# Masonry.
	for y in height:
		var row := y / 8
		var off := 8 if row % 2 == 1 else 0
		for x in width:
			var col := (x + off) / 16
			var c: Color = wall[2] if posmod(y, 8) == 7 or posmod(x + off, 16) == 15 else (wall[1] if _h(col, row) % 4 == 0 else wall[0])
			if _h(x, y) % 17 == 0:
				c = c.darkened(0.2)
			# Darker toward the ceiling, a faint hazard glow near the floor.
			if y < 70 and (x + y) % 2 == 0 and y < _h(x, 0) % 20 + 50:
				c = c.darkened(0.35)
			img.set_pixel(x, y, c)
	# Arches and pillars.
	var i := 0
	var ax := 56
	while ax < width - 30:
		_paint_arch(img, ax, i, pal)
		_paint_pillar(img, ax + ARCH_SPACING / 2, pal)
		if i % 2 == 0:
			_torches.append(Vector2i(ax + ARCH_SPACING / 2 + 1, 150))
		ax += ARCH_SPACING
		i += 1
	# Chains from the ceiling.
	var rng := RandomNumberGenerator.new()
	rng.seed = width * 17 + 5
	for n in int(width / 90):
		var cx := rng.randi_range(20, width - 20)
		var length := rng.randi_range(30, 110)
		for y in range(6, length):
			var link := posmod(y, 4)
			var cc := Color("3b3a44") if link < 3 else Color("22212a")
			img.set_pixel(cx, y, cc)
			if link == 1:
				img.set_pixel(cx - 1, y, Color("2a2932"))
				img.set_pixel(cx + 1, y, Color("2a2932"))
		# A hook or a shackle at the end.
		for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-2, 1), Vector2i(2, 1), Vector2i(-1, 2), Vector2i(1, 2)]:
			_px(img, cx + d.x, length + d.y, Color("45434f"))
	_texture = ImageTexture.create_from_image(img)
	for t in _torches:
		lights.append({"pos": Vector2(t) + Vector2(0, -6), "radius": 70.0, "color": pal["torch"], "flicker": true})

func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < width and y < height:
		img.set_pixel(x, y, c)

func _paint_arch(img: Image, cx: int, index: int, pal: Dictionary) -> void:
	var wall: Array = pal["wall"]
	var half := ARCH_WIDTH / 2
	var top := 64
	var recess: Color = (wall[2] as Color).lightened(0.02)
	for y in range(top, height):
		for x in range(cx - half, cx + half):
			var dx := float(x - cx)
			var arch_y := top + half - sqrt(maxf(0.0, float(half * half) - dx * dx))
			if y < arch_y:
				continue
			var edge := y < arch_y + 2 or x < cx - half + 2 or x >= cx + half - 2
			var c := recess
			if edge:
				c = (wall[1] as Color).lightened(0.05)
			elif (x + y) % 2 == 0 and y > height - 90:
				c = recess.lerp(wall[0], 0.4)
			_px(img, x, y, c)
	if index % 2 == 0:
		# Barred window high in the recess.
		var wy := top + 18
		for y in range(wy, wy + 30):
			for x in range(cx - 7, cx + 8):
				var dx := float(x - cx)
				if y < wy + 7 - sqrt(maxf(0.0, 49.0 - dx * dx)) + 0.5:
					continue
				var bar := posmod(x - cx + 7, 5) == 0 or y == wy + 16
				_px(img, x, y, Color("0b0a10") if bar else pal["window"])
		_windows.append(Vector2i(cx, wy + 30))
	elif biome == "ash_catacombs":
		# Ossuary niches stacked with skulls.
		for row in 4:
			var ny := top + 40 + row * 22
			for x in range(cx - 20, cx + 21):
				for y in range(ny, ny + 12):
					_px(img, x, y, Color("0c0806"))
			var sx := cx - 18
			while sx < cx + 16:
				var skull := [".###.", "#####", "#.#.#", ".###."]
				var shade := Color(pal["inlay"]).darkened(0.25 + 0.15 * float(_h(sx, row) % 3))
				for yy in 4:
					for xx in 5:
						if skull[yy][xx] == "#":
							_px(img, sx + xx, ny + 7 + yy, shade)
				sx += 7
	else:
		# Shackles and a scratched tally on the recess wall.
		for s in [-10, 10]:
			for y in range(top + 60, top + 76):
				_px(img, cx + s, y, Color("34333d") if y % 3 else Color("22212a"))
			for d in [Vector2i(-2, 0), Vector2i(2, 0), Vector2i(-2, 1), Vector2i(2, 1), Vector2i(-1, 2), Vector2i(0, 2), Vector2i(1, 2)]:
				_px(img, cx + s + d.x, top + 76 + d.y, Color("45434f"))

func _paint_pillar(img: Image, cx: int, pal: Dictionary) -> void:
	var wall: Array = pal["wall"]
	var light := (wall[1] as Color).lightened(0.07)
	for y in range(40, height):
		for x in range(cx - 9, cx + 9):
			var c := light
			if x == cx - 9 or posmod(y, 10) == 9:
				c = wall[2]
			elif x >= cx + 6:
				c = (light as Color).darkened(0.3)
			elif x <= cx - 7:
				c = (light as Color).lightened(0.1)
			_px(img, x, y, c)
	# Capital.
	for y in range(40, 48):
		for x in range(cx - 12, cx + 12):
			_px(img, x, y, (light as Color).lightened(0.08) if y < 42 else (wall[2] if y == 47 else light))

func _draw() -> void:
	draw_texture(_texture, Vector2.ZERO)
	var pal := Pal.biome(biome)
	# Window light shafts.
	for w in _windows:
		var sway := 0.0 if _reduced_motion else sin(_time * 0.4 + w.x) * 3.0
		var shaft: Color = pal["shaft"]
		var pts := PackedVector2Array([
			Vector2(w.x - 7, w.y - 12), Vector2(w.x + 7, w.y - 12),
			Vector2(w.x + 52 + sway, height), Vector2(w.x + 18 + sway, height),
		])
		draw_colored_polygon(pts, shaft)
	# Torches: iron sconce and a three-frame flame.
	for t in _torches:
		var f := int(_time * 9.0 + t.x) % 3
		draw_rect(Rect2(t.x - 2, t.y, 5, 2), Color("2a2830"))
		draw_rect(Rect2(t.x - 1, t.y + 2, 3, 4), Color("1c1b22"))
		var flame := [
			[Vector2i(0, -1), Vector2i(-1, -2), Vector2i(0, -2), Vector2i(1, -2), Vector2i(0, -3), Vector2i(0, -4), Vector2i(-1, -3)],
			[Vector2i(0, -1), Vector2i(-1, -2), Vector2i(0, -2), Vector2i(1, -2), Vector2i(0, -3), Vector2i(1, -4), Vector2i(1, -3)],
			[Vector2i(0, -1), Vector2i(-1, -2), Vector2i(0, -2), Vector2i(1, -2), Vector2i(0, -3), Vector2i(0, -4), Vector2i(0, -5)],
		]
		for i in (flame[f] as Array).size():
			var p: Vector2i = flame[f][i]
			draw_rect(Rect2(t.x + p.x, t.y + p.y, 1, 1), Pal.EMBER_HOT if i < 3 else pal["torch"])
	# Dust.
	for m in _motes:
		var p := Vector2(fposmod(m.x + _time * 4.0, float(width)), m.y + sin(_time * 0.7 + m.z) * 6.0)
		draw_rect(Rect2(roundf(p.x), roundf(p.y), 1, 1), Color(1, 0.9, 0.75, 0.18))
