extends Node2D

# Destructible bitmap terrain. Every pixel holds a material; skeletons query it
# directly (no physics bodies). Tools carve exact pixel shapes out of it and
# report every pixel they removed, so the debris is the terrain that was there.
# A shader paints the mask on the GPU, which makes edits and restarts instant.

const LevelState := preload("res://scripts/core/level_state.gd")
const Painter := preload("res://scripts/terrain/level_painter.gd")
const Pal := preload("res://scripts/art/palette.gd")
const Music := preload("res://scripts/audio/music.gd")
const TERRAIN_SHADER := preload("res://scripts/terrain/terrain.gdshader")

signal sfx_requested(sound_id: String, world_position: Vector2)
signal crumbled(rect: Rect2i, color: Color)
# Packed (x, y) pixels and their colours, for the debris system.
signal pixels_removed(points: PackedVector2Array, colors: PackedColorArray, origin: Vector2, force: float)

const AIR := Painter.AIR
const STONE := Painter.STONE
const STEEL := Painter.STEEL
const BONE := Painter.BONE
const CRUMBLE := Painter.CRUMBLE
const ROCK := Painter.ROCK

const CRUMBLE_FUSE_TICKS := 360   # 12 seconds at the 30Hz sim rate
const CRUMBLE_WARN_TICKS := 60
const MAX_LIGHTS := 16

var width := 720
var height := LevelState.HEIGHT
var biome := "crypt"
var mask := PackedByteArray()
var texture: ImageTexture
var original: ImageTexture
var crumble_regions: Array[Dictionary] = []
var light_sources: Array = []   # nodes exposing `lights`; the shader reads them
var revision := 0  # bumps on any terrain change (the minimap listens)

var _dirty := false
var _high_contrast := false
var _reduced_motion := false
var _time := 0.0
var _light_timer := 0.0
var _tiles: Image
var _removed := PackedInt32Array()

func _ready() -> void:
	setup(LevelState.config())

func setup(cfg: Dictionary) -> void:
	width = int(cfg.get("width", 720))
	biome = String(cfg.get("biome", "crypt"))
	mask = Painter.rasterize(cfg, width, height)
	crumble_regions.clear()
	for shape in cfg.get("terrain", []):
		if String(shape[0]) == "rect" and shape.size() > 5 and String(shape[5]) == "crumble":
			crumble_regions.append({
				"rect": Rect2i(int(shape[1]), int(shape[2]), int(shape[3]), int(shape[4]) + 10),
				"fuse": -1,
				"done": false,
			})
	_removed.clear()
	texture = ImageTexture.create_from_image(_mask_image())
	original = ImageTexture.create_from_image(_mask_image())
	revision += 1
	_dirty = false
	_setup_material(cfg)
	queue_redraw()

func _mask_image() -> Image:
	return Image.create_from_data(width, height, false, Image.FORMAT_R8, mask)

func _setup_material(cfg: Dictionary) -> void:
	var tiles: Texture2D = load("res://assets/art/tiles_%s.png" % biome)
	_tiles = tiles.get_image()
	if _tiles.is_compressed():
		_tiles.decompress()
	var pal := Pal.biome(biome)
	var mat := ShaderMaterial.new()
	mat.shader = TERRAIN_SHADER
	mat.set_shader_parameter("mask", texture)
	mat.set_shader_parameter("tiles", tiles)
	mat.set_shader_parameter("original", original)
	mat.set_shader_parameter("ambient", pal["ambient"])
	mat.set_shader_parameter("rim", pal["rim"])
	mat.set_shader_parameter("accent", pal["accent"])
	mat.set_shader_parameter("core", _average(Rect2i(64, 0, 64, 64)).darkened(0.62))
	mat.set_shader_parameter("hazard_glow", Pal.hazard(String(cfg.get("hazard", "styx")))["glow"])
	mat.set_shader_parameter("hazard_y", float(LevelState.HAZARD_Y))
	mat.set_shader_parameter("high_contrast", _high_contrast)
	material = mat

func _average(r: Rect2i) -> Color:
	var sum := Vector3.ZERO
	for y in range(r.position.y, r.end.y, 4):
		for x in range(r.position.x, r.end.x, 4):
			var c := _tiles.get_pixel(x, y)
			sum += Vector3(c.r, c.g, c.b)
	sum /= float(r.size.x * r.size.y) / 16.0
	return Color(sum.x, sum.y, sum.z)

func set_accessibility_settings(settings: Dictionary) -> void:
	_reduced_motion = bool(settings.get("reduced_motion", false))
	_high_contrast = bool(settings.get("high_contrast", false))
	if material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter("high_contrast", _high_contrast)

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
	return m != AIR and m != STEEL

func color_at(x: int, y: int, m: int) -> Color:
	if m == BONE:
		return Pal.GOLD if (x + y) % 3 else Pal.GOLD_LIGHT
	var tile := 0
	match m:
		ROCK: tile = 1
		STEEL: tile = 2
		CRUMBLE: tile = 3
	return _tiles.get_pixel(tile * 64 + posmod(x, 64), posmod(y, 64)) if _tiles != null else Color.GRAY

# ---------------------------------------------------------------- editing --

func _take(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= width or y >= height:
		return 0
	var i := y * width + x
	var m := mask[i]
	if m == AIR or m == STEEL:
		return 0
	mask[i] = AIR
	_removed.append(i)
	_removed.append(m)
	_dirty = true
	return 1

func carve_row(x0: int, x1: int, y: int) -> int:
	# Removes diggable pixels on one row. Returns how many were removed.
	var n := 0
	for x in range(x0, x1 + 1):
		n += _take(x, y)
	return n

func carve_column(x: int, y0: int, y1: int) -> int:
	var n := 0
	for y in range(y0, y1 + 1):
		n += _take(x, y)
	return n

# A blast crater: a disc with a fixed, chipped rim. Same shape every time, so
# the preview can promise exactly what will go.
static func blast_half_width(dy: int, radius: int) -> int:
	if absi(dy) > radius:
		return -1
	var base := sqrt(float(radius * radius - dy * dy))
	var chip: int = [0, 2, 0, 1, 3, 0, 1, 0, 2, 1][posmod(dy * 7 + 3, 10)]
	return maxi(0, int(base) - chip)

func carve_disc(cx: int, cy: int, radius: int) -> int:
	var n := 0
	for dy in range(-radius, radius + 1):
		var half := blast_half_width(dy, radius)
		for x in range(cx - half, cx + half + 1):
			n += _take(x, cy + dy)
	return n

# Hands the pixels removed since the last call to whoever draws debris.
func flush_debris(origin: Vector2, force: float) -> void:
	if _removed.is_empty():
		return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for k in range(0, _removed.size(), 2):
		var i := _removed[k]
		var x := i % width
		var y := i / width
		points.append(Vector2(x, y))
		colors.append(color_at(x, y, _removed[k + 1]))
	_removed.clear()
	pixels_removed.emit(points, colors, origin, force)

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
		_dirty = true
	return n

func _process(delta: float) -> void:
	_time += delta
	_removed.clear()
	if _dirty:
		texture.update(_mask_image())
		_dirty = false
		revision += 1
	_light_timer -= delta
	if _light_timer <= 0.0:
		_light_timer = 0.033
		_update_lights()

func _update_lights() -> void:
	if not (material is ShaderMaterial):
		return
	var positions := PackedVector4Array()
	var colors := PackedColorArray()
	for s in light_sources:
		if not is_instance_valid(s):
			continue
		for l in s.get("lights"):
			if positions.size() >= MAX_LIGHTS or l.get("glow_only", false):
				continue
			var p: Vector2 = l["pos"]
			var strength: float = l.get("strength", 0.6)
			if l.get("flicker", false) and not _reduced_motion:
				strength *= 0.88 + 0.12 * sin(_time * 9.0 + p.x) * sin(_time * 6.1 + p.y)
			positions.append(Vector4(p.x, p.y, float(l["radius"]) * 1.15, strength))
			colors.append(l["color"])
	var n := positions.size()
	while positions.size() < MAX_LIGHTS:
		positions.append(Vector4.ZERO)
		colors.append(Color.BLACK)
	var mat := material as ShaderMaterial
	mat.set_shader_parameter("light_count", n)
	mat.set_shader_parameter("lights", positions)
	mat.set_shader_parameter("light_colors", colors)
	mat.set_shader_parameter("beat", Music.pulse(1.0, 0.0, 4.0))
	mat.set_shader_parameter("beat_side", int(Music.beat()) & 1)
	mat.set_shader_parameter("ember", _crumble_heat())

func _crumble_heat() -> float:
	var worst := 0.0
	for r in crumble_regions:
		if int(r["fuse"]) >= 0 and not r["done"]:
			worst = maxf(worst, 1.0 - clampf(float(r["fuse"]) / float(CRUMBLE_FUSE_TICKS), 0.0, 1.0) + 0.15)
	return worst * (0.55 + 0.45 * sin(_time * lerpf(4.0, 20.0, minf(worst, 1.0))))

# --------------------------------------------------------------- rewind --

func snapshot() -> Dictionary:
	# Packed arrays are copy-on-write, so an untouched mask costs nothing.
	return {"mask": mask.duplicate(), "crumble": crumble_regions.duplicate(true)}

func restore(snap: Dictionary) -> void:
	mask = (snap["mask"] as PackedByteArray).duplicate()
	crumble_regions.assign((snap["crumble"] as Array).duplicate(true))
	_removed.clear()
	_dirty = true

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
				_take(x, y)
	flush_debris(Vector2(rc.get_center()), 20.0)
	crumbled.emit(rc, Color.WHITE)
	sfx_requested.emit("collapse", Vector2(rc.get_center()))

func _draw() -> void:
	draw_texture(texture, Vector2.ZERO)
