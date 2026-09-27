extends Node2D

# Destructible bitmap terrain. Every pixel holds a material; skeletons query it
# directly (no physics bodies), diggers carve it and builders add gold bone
# bricks to it. Only dirty regions are repainted before the texture uploads.

const LevelState := preload("res://scripts/core/level_state.gd")
const Painter := preload("res://scripts/terrain/level_painter.gd")

signal sfx_requested(sound_id: String, world_position: Vector2)
signal crumbled(rect: Rect2i, color: Color)

const AIR := Painter.AIR
const STONE := Painter.STONE
const STEEL := Painter.STEEL
const BONE := Painter.BONE
const CRUMBLE := Painter.CRUMBLE

const CRUMBLE_FUSE_TICKS := 360   # 12 seconds at the 30Hz sim rate
const CRUMBLE_WARN_TICKS := 60

var width := 720
var height := LevelState.HEIGHT
var biome := "crypt"
var mask := PackedByteArray()
var image: Image
var texture: ImageTexture
var crumble_regions: Array[Dictionary] = []
var revision := 0  # bumps on any terrain change (the minimap listens)

var _dirty := Rect2i()
var _high_contrast := false
var _time := 0.0

func _ready() -> void:
	setup(LevelState.config())

func setup(cfg: Dictionary) -> void:
	width = int(cfg.get("width", 720))
	biome = String(cfg.get("biome", "crypt"))
	mask = Painter.rasterize(cfg, width, height)
	crumble_regions.clear()
	for shape in cfg.get("terrain", []):
		if String(shape[0]) == "rect" and String(shape[5]) == "crumble":
			crumble_regions.append({
				"rect": Rect2i(int(shape[1]), int(shape[2]), int(shape[3]), int(shape[4]) + 10),
				"fuse": -1,
				"done": false,
			})
	_repaint_all()

func _repaint_all() -> void:
	image = Painter.paint(mask, width, height, biome, _high_contrast)
	if texture == null:
		texture = ImageTexture.create_from_image(image)
	else:
		texture.set_image(image)
	_dirty = Rect2i()
	revision += 1
	queue_redraw()

func set_accessibility_settings(settings: Dictionary) -> void:
	var hc := bool(settings.get("high_contrast", false))
	if hc != _high_contrast:
		_high_contrast = hc
		_repaint_all()

# ---------------------------------------------------------------- queries --

func material_at(x: int, y: int) -> int:
	if x < 0 or x >= width:
		return STEEL  # the world's edges behave as walls
	if y < 0 or y >= height:
		return AIR
	return mask[y * width + x]

func solid_at(x: int, y: int) -> bool:
	return material_at(x, y) != AIR

func is_diggable(x: int, y: int) -> bool:
	var m := material_at(x, y)
	return m == STONE or m == BONE or m == CRUMBLE

# ---------------------------------------------------------------- editing --

func carve_row(x0: int, x1: int, y: int) -> int:
	# Removes diggable pixels on one row. Returns how many were removed.
	if y < 0 or y >= height:
		return 0
	var n := 0
	for x in range(maxi(0, x0), mini(width, x1 + 1)):
		var i := y * width + x
		var m := mask[i]
		if m == STONE or m == BONE or m == CRUMBLE:
			mask[i] = AIR
			n += 1
	if n > 0:
		_mark_dirty(Rect2i(x0 - 1, y - 1, x1 - x0 + 3, Painter.DEPTH_CAP + 3))
	return n

func add_brick(x0: int, x1: int, y0: int, y1: int) -> int:
	# Fills air only, so bricks never overwrite existing terrain.
	var n := 0
	for y in range(maxi(0, y0), mini(height, y1 + 1)):
		for x in range(maxi(0, mini(x0, x1)), mini(width, maxi(x0, x1) + 1)):
			var i := y * width + x
			if mask[i] == AIR:
				mask[i] = BONE
				n += 1
	if n > 0:
		_mark_dirty(Rect2i(mini(x0, x1) - 1, y0 - 1, absi(x1 - x0) + 3, Painter.DEPTH_CAP + 4))
	return n

func _mark_dirty(r: Rect2i) -> void:
	_dirty = r if _dirty.size == Vector2i.ZERO else _dirty.merge(r)

func _process(delta: float) -> void:
	_time += delta
	if _dirty.size != Vector2i.ZERO:
		Painter.repaint_region(image, mask, width, height, _dirty, biome, _high_contrast)
		texture.update(image)
		_dirty = Rect2i()
		revision += 1
	var warning := false
	for r in crumble_regions:
		if int(r["fuse"]) >= 0 and not r["done"]:
			warning = true
	if warning:
		queue_redraw()

# --------------------------------------------------------------- crumble --

func touch(x: int, y: int) -> void:
	# Called for every grounded skeleton each tick. First weight lights the fuse.
	if material_at(x, y) != CRUMBLE:
		return
	for r in crumble_regions:
		if r["done"] or int(r["fuse"]) >= 0:
			continue
		if (r["rect"] as Rect2i).has_point(Vector2i(x, y)):
			r["fuse"] = CRUMBLE_FUSE_TICKS
			sfx_requested.emit("crumble_warning", Vector2(x, y))

func sim_tick() -> void:
	for r in crumble_regions:
		if r["done"] or int(r["fuse"]) < 0:
			continue
		r["fuse"] = int(r["fuse"]) - 1
		if int(r["fuse"]) == CRUMBLE_WARN_TICKS:
			var rc: Rect2i = r["rect"]
			sfx_requested.emit("crumble_warning", Vector2(rc.get_center()))
		if int(r["fuse"]) <= 0:
			_collapse(r)

func _collapse(r: Dictionary) -> void:
	r["done"] = true
	var rc: Rect2i = r["rect"]
	for y in range(rc.position.y, rc.end.y):
		for x in range(rc.position.x, rc.end.x):
			if material_at(x, y) == CRUMBLE:
				mask[y * width + x] = AIR
	_mark_dirty(rc.grow(2))
	var pal: Dictionary = preload("res://scripts/art/palette.gd").biome(biome)
	crumbled.emit(rc, (pal["crumble"] as Array)[0])
	sfx_requested.emit("digger_crack", Vector2(rc.get_center()))
	queue_redraw()

func _draw() -> void:
	draw_texture(texture, Vector2.ZERO)
	for r in crumble_regions:
		var fuse := int(r["fuse"])
		if r["done"] or fuse < 0:
			continue
		var rc: Rect2i = r["rect"]
		# A slow ember glow along the cracks, speeding up as the fuse burns down.
		var urgency := 1.0 - clampf(float(fuse) / float(CRUMBLE_FUSE_TICKS), 0.0, 1.0)
		var pulse := 0.5 + 0.5 * sin(_time * lerpf(4.0, 22.0, urgency))
		var col := Color(1.0, 0.45, 0.2, (0.08 + 0.22 * urgency) * pulse)
		draw_rect(Rect2(rc.position.x, rc.position.y, rc.size.x, 2), col)
		if fuse < CRUMBLE_WARN_TICKS:
			for i in 3:
				var px := rc.position.x + int(fposmod(_time * 53.0 + i * 17.0, float(rc.size.x)))
				draw_rect(Rect2(px, rc.position.y + 2 + int(fposmod(_time * 30.0 + i * 5.0, 12.0)), 1, 1), Color(0.8, 0.7, 0.6, 0.8))
