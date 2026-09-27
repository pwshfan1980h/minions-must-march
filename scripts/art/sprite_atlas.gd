class_name SpriteAtlas
extends RefCounted

# Skeleton sprites are baked at startup from a tiny pixel rig: each frame is a
# pose (joint positions on a 16x22 grid) drawn with Bresenham bone lines, a
# hand-drawn 5x5 skull, then a 1px dark outline pass. Frames face right; the
# renderer mirrors them for left-walkers. Feet sit on the bottom row, so a
# frame is drawn at (x - ANCHOR.x, y - ANCHOR.y) for a skeleton standing on y.

const Pal := preload("res://scripts/art/palette.gd")

const FW := 16
const FH := 22
const ANCHOR := Vector2i(8, 22)

const ANIM_FPS := {
	"walk": 15.0, "fall": 12.0, "float": 8.0, "block": 6.0, "build": 15.0,
	"shrug": 8.0, "dig": 12.0, "splat": 14.0, "exit": 10.0, "drown": 8.0,
}

static var texture: ImageTexture
static var _frames := {}  # anim -> Array[Rect2]

const SKULL := [
	".###.",
	"#####",
	"##sE#",
	"###s#",
	".#.#.",
]
const SKULL_JAW_OPEN := [
	".###.",
	"#####",
	"##sE#",
	"###s.",
	".#..#",
]

static func ensure() -> void:
	if texture != null:
		return
	var anims := {
		"walk": _walk_poses(),
		"fall": _fall_poses(),
		"float": _float_poses(),
		"block": _block_poses(),
		"build": _build_poses(),
		"shrug": _shrug_poses(),
		"dig": _dig_poses(),
		"splat": _splat_poses(),
		"exit": _exit_poses(),
	}
	anims["drown"] = anims["fall"]
	var names := anims.keys()
	var max_frames := 0
	for n in names:
		max_frames = maxi(max_frames, (anims[n] as Array).size())
	var img := Image.create(max_frames * FW, names.size() * FH, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for row in names.size():
		var poses: Array = anims[names[row]]
		var rects: Array[Rect2] = []
		for col in poses.size():
			var frame := Image.create(FW, FH, false, Image.FORMAT_RGBA8)
			frame.fill(Color(0, 0, 0, 0))
			_render_pose(frame, poses[col])
			_outline(frame)
			img.blit_rect(frame, Rect2i(0, 0, FW, FH), Vector2i(col * FW, row * FH))
			rects.append(Rect2(col * FW, row * FH, FW, FH))
		_frames[names[row]] = rects
	texture = ImageTexture.create_from_image(img)

static func frame_count(anim: String) -> int:
	ensure()
	return (_frames.get(anim, _frames["walk"]) as Array).size()

static func frame_rect(anim: String, index: int) -> Rect2:
	ensure()
	var rects: Array = _frames.get(anim, _frames["walk"])
	return rects[posmod(index, rects.size())]

static func frame_at_time(anim: String, t: float) -> Rect2:
	return frame_rect(anim, int(t * float(ANIM_FPS.get(anim, 10.0))))

# Draws a frame with its feet at `feet`. `face` < 0 mirrors it.
static func draw(ci: CanvasItem, anim: String, index: int, feet: Vector2, face: float, modulate := Color.WHITE) -> void:
	ensure()
	var src := frame_rect(anim, index)
	var x := roundf(feet.x) - ANCHOR.x
	var y := roundf(feet.y) - ANCHOR.y
	if face < 0.0:
		# Mirror around the anchor column so the feet stay put.
		ci.draw_texture_rect_region(texture, Rect2(x + FW - 1, y, -FW, FH), src, modulate)
	else:
		ci.draw_texture_rect_region(texture, Rect2(x, y, FW, FH), src, modulate)

# ---------------------------------------------------------------- poses ----

static func _pose(bob := 0) -> Dictionary:
	return {
		"skull": Vector2i(7, 6 + bob),
		"jaw": false,
		"shoulder": Vector2i(8, 12 + bob),
		"hip": Vector2i(8, 16 + bob),
		"legs": [],   # [[knee, foot, lifted_toe], ...] back first
		"arms": [],   # [[elbow, hand], ...] back first
		"extras": [], # [[kind, Vector2i], ...]
	}

static func _leg(hip: Vector2i, foot: Vector2i) -> Array:
	var knee := Vector2i(roundi((hip.x + foot.x) * 0.5) + 1, roundi((hip.y + foot.y) * 0.5) + 1)
	return [knee, foot]

static func _walk_poses() -> Array:
	# (front foot dx, front lift, back foot dx, back lift, bob)
	var table := [
		[3, 0, -3, 0, 0], [2, 0, -1, 1, 0], [1, 0, 0, 2, -1], [0, 0, 2, 1, 0],
		[-3, 0, 3, 0, 0], [-1, 1, 2, 0, 0], [0, 2, 1, 0, -1], [2, 1, 0, 0, 0],
	]
	var poses := []
	for r in table:
		var p := _pose(r[4])
		var hip: Vector2i = p["hip"]
		var sh: Vector2i = p["shoulder"]
		var front := Vector2i(8 + r[0], 21 - r[1])
		var back := Vector2i(8 + r[2], 21 - r[3])
		p["legs"] = [_leg(hip, back), _leg(hip, front)]
		var hb := Vector2i(8 + roundi(r[0] * 0.7), sh.y + 5)
		var hf := Vector2i(8 + roundi(r[2] * 0.7), sh.y + 5)
		p["arms"] = [[Vector2i((sh.x + hb.x) / 2, sh.y + 2), hb], [Vector2i((sh.x + hf.x) / 2 + 1, sh.y + 2), hf]]
		poses.append(p)
	return poses

static func _fall_poses() -> Array:
	var poses := []
	for k in 4:
		var p := _pose()
		var w := k % 2
		p["skull"] = Vector2i(6, 6)
		p["jaw"] = w == 1
		p["arms"] = [[Vector2i(5, 10), Vector2i(3, 7 + w)], [Vector2i(11, 10), Vector2i(13, 8 - w)]]
		p["legs"] = [[Vector2i(6, 18), Vector2i(4, 20 - w)], [Vector2i(10, 18), Vector2i(12, 19 + w)]]
		poses.append(p)
	return poses

static func _float_poses() -> Array:
	var poses := []
	var sway := [0, 1, 0, -1]
	for k in 4:
		var p := _pose()
		p["skull"] = Vector2i(6, 6)
		p["arms"] = [[Vector2i(6, 9), Vector2i(7, 5)], [Vector2i(10, 9), Vector2i(9, 5)]]
		p["legs"] = [[Vector2i(7, 18), Vector2i(7, 21 - k % 2)], [Vector2i(9, 18), Vector2i(9, 20 + k % 2)]]
		p["extras"] = [["canopy", Vector2i(sway[k], 0)]]
		poses.append(p)
	return poses

static func _block_poses() -> Array:
	var poses := []
	for k in 4:
		var p := _pose(-1 if k == 2 else 0)
		p["skull"] = Vector2i(6, p["skull"].y)
		p["jaw"] = k % 2 == 1
		var sh: Vector2i = p["shoulder"]
		p["arms"] = [[Vector2i(5, sh.y), Vector2i(2, sh.y - 1)], [Vector2i(11, sh.y), Vector2i(14, sh.y - 1)]]
		p["legs"] = [[Vector2i(6, 18), Vector2i(4, 21)], [Vector2i(10, 18), Vector2i(12, 21)]]
		poses.append(p)
	return poses

static func _build_poses() -> Array:
	# One brick every 6 frames: carry, bend, lay, rise, step, step.
	var poses := []
	var bends := [0, 1, 2, 1, 0, 0]
	for k in 6:
		var b: int = bends[k]
		var p := _pose(b)
		p["skull"] = Vector2i(7 + b, 6 + b * 2)
		p["shoulder"] = Vector2i(8 + b, 12 + b)
		var sh: Vector2i = p["shoulder"]
		var hand := Vector2i(11 + b, sh.y + 3 + b * 2)
		p["arms"] = [[Vector2i(7, sh.y + 2), Vector2i(8, sh.y + 5)], [Vector2i(10 + b, sh.y + 2), hand]]
		var fdx := 2 if k < 4 else (3 if k == 4 else 1)
		p["legs"] = [_leg(p["hip"], Vector2i(6, 21)), _leg(p["hip"], Vector2i(8 + fdx, 21 - (1 if k == 4 else 0)))]
		if k < 3:
			p["extras"] = [["brick", hand + Vector2i(1, 0)]]
		poses.append(p)
	return poses

static func _shrug_poses() -> Array:
	var poses := []
	for k in 4:
		var up := 1 if k % 2 == 1 else 0
		var p := _pose()
		p["skull"] = Vector2i(6, 6 + up)
		var sh: Vector2i = p["shoulder"]
		p["arms"] = [[Vector2i(5, sh.y), Vector2i(4, sh.y - 3 - up)], [Vector2i(11, sh.y), Vector2i(12, sh.y - 3 - up)]]
		p["legs"] = [_leg(p["hip"], Vector2i(6, 21)), _leg(p["hip"], Vector2i(10, 21))]
		poses.append(p)
	return poses

static func _dig_poses() -> Array:
	var poses := []
	for k in 8:
		var ph := k % 4
		var p := _pose(1)
		p["skull"] = Vector2i(9, 9)
		p["shoulder"] = Vector2i(9, 14)
		p["hip"] = Vector2i(8, 16)
		var down_front := ph < 2
		var hf := Vector2i(11, 21) if down_front else Vector2i(12, 14)
		var hb := Vector2i(9, 15) if down_front else Vector2i(10, 21)
		p["arms"] = [[Vector2i(9, 17), hb], [Vector2i(11, 17), hf]]
		p["legs"] = [[Vector2i(6, 18), Vector2i(5, 21)], [Vector2i(10, 18), Vector2i(11, 21)]]
		if not down_front:
			p["extras"] = [["dirt", hf + Vector2i(1, -1)]]
		poses.append(p)
	return poses

static func _splat_poses() -> Array:
	var poses := []
	for k in 8:
		poses.append({"splat": k})
	return poses

static func _exit_poses() -> Array:
	var poses := []
	for k in 4:
		var p := _pose(-1 if k % 2 == 0 else 0)
		p["skull"] = Vector2i(6, p["skull"].y)
		p["jaw"] = k % 2 == 0
		var sh: Vector2i = p["shoulder"]
		var w := k % 2
		p["arms"] = [[Vector2i(5, sh.y - 1), Vector2i(4, sh.y - 5 + w)], [Vector2i(11, sh.y - 1), Vector2i(12, sh.y - 5 - w + 1)]]
		p["legs"] = [_leg(p["hip"], Vector2i(6, 21)), _leg(p["hip"], Vector2i(10, 21 - w))]
		poses.append(p)
	return poses

# -------------------------------------------------------------- render ----

static func _render_pose(img: Image, p: Dictionary) -> void:
	if p.has("splat"):
		_render_splat(img, int(p["splat"]))
		return
	var legs: Array = p["legs"]
	var arms: Array = p["arms"]
	var hip: Vector2i = p["hip"]
	var sh: Vector2i = p["shoulder"]
	# Far limbs first, in the shade tone.
	if legs.size() > 0:
		_limb(img, hip, legs[0][0], legs[0][1], Pal.BONE_SHADE, true)
	if arms.size() > 0:
		_limb(img, sh, arms[0][0], arms[0][1], Pal.BONE_SHADE, false)
	# Spine, ribcage and pelvis.
	_line(img, sh, hip, Pal.BONE)
	for dx in [-1, 0, 1]:
		_px(img, sh.x + dx, sh.y, Pal.BONE)
		_px(img, sh.x + dx, sh.y + 2, Pal.BONE)
		_px(img, hip.x + dx, hip.y, Pal.BONE_SHADE if dx == -1 else Pal.BONE)
	# Skull with an ember eye socket.
	var skull: Vector2i = p["skull"]
	_line(img, Vector2i(skull.x + 2, skull.y + 4), sh, Pal.BONE_SHADE)
	var rows: Array = SKULL_JAW_OPEN if p.get("jaw", false) else SKULL
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			match row[x]:
				"#": _px(img, skull.x + x, skull.y + y, Pal.BONE)
				"s": _px(img, skull.x + x, skull.y + y, Pal.BONE_DARK)
				"E": _px(img, skull.x + x, skull.y + y, Pal.EYE)
	# Near limbs on top.
	if legs.size() > 1:
		_limb(img, hip, legs[1][0], legs[1][1], Pal.BONE, true)
	if arms.size() > 1:
		_limb(img, sh, arms[1][0], arms[1][1], Pal.BONE, false)
	for e in p.get("extras", []):
		match e[0]:
			"brick":
				var b: Vector2i = e[1]
				for dx in 3:
					_px(img, b.x + dx, b.y, Pal.GOLD_LIGHT)
					_px(img, b.x + dx, b.y + 1, Pal.GOLD)
			"dirt":
				var d: Vector2i = e[1]
				_px(img, d.x, d.y, Color("7a5a3a"))
				_px(img, d.x + 1, d.y - 1, Color("5a412a"))
			"canopy":
				var o: Vector2i = e[1]
				for x in range(5, 12):
					_px(img, x + o.x, 1, Pal.FEATHER)
				for x in range(3, 14):
					_px(img, x + o.x, 2, Pal.FEATHER if x > 3 and x < 13 else Pal.FEATHER_SHADE)
				for x in [2, 5, 8, 11, 14]:
					_px(img, x + o.x, 3, Pal.FEATHER_SHADE)
				_line(img, Vector2i(8 + o.x, 3), Vector2i(8, 5), Pal.BONE_SHADE)

static func _limb(img: Image, root: Vector2i, joint: Vector2i, tip: Vector2i, color: Color, is_leg: bool) -> void:
	_line(img, root, joint, color)
	_line(img, joint, tip, color)
	if is_leg:
		_px(img, tip.x + 1, tip.y, color)

static func _render_splat(img: Image, k: int) -> void:
	if k == 0:
		# Crumpled on impact.
		var skull := Vector2i(7, 14)
		for y in SKULL.size():
			for x in 5:
				if SKULL[y][x] != ".":
					_px(img, skull.x + x, skull.y + y, Pal.EYE if SKULL[y][x] == "E" else Pal.BONE)
		for x in range(3, 14):
			_px(img, x, 20 + (x % 2), Pal.BONE if x % 3 else Pal.BONE_SHADE)
		return
	var spread := mini(k, 5)
	var skull_x := 7 + mini(k, 4)
	var skull_y := 16 + mini(k, 2)
	for y in SKULL.size():
		for x in 5:
			if SKULL[y][x] != ".":
				var c := Pal.BONE if SKULL[y][x] == "#" else Pal.BONE_DARK
				if y + skull_y < FH:
					_px(img, skull_x + x - 2, skull_y + y - 1, c)
	var bones := [[-2, 0, 2], [-5, -1, 2], [1, 0, 3], [3, -1, 1], [-4, 0, 1]]
	for b in bones:
		var cx: int = 8 + b[0] - spread + (spread * 2 if b[0] > 0 else 0)
		var cy: int = 21 + b[1]
		for dx in b[2]:
			_px(img, clampi(cx + dx, 0, FW - 1), cy, Pal.BONE_SHADE if dx == 0 else Pal.BONE)

static func _outline(img: Image) -> void:
	var src := img.duplicate() as Image
	for y in FH:
		for x in FW:
			if src.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < FW and ny < FH and src.get_pixel(nx, ny).a > 0.0:
					img.set_pixel(x, y, Pal.OUTLINE)
					break

static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)

static func _line(img: Image, a: Vector2i, b: Vector2i, c: Color) -> void:
	var dx := absi(b.x - a.x)
	var dy := -absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var err := dx + dy
	var x := a.x
	var y := a.y
	while true:
		_px(img, x, y, c)
		if x == b.x and y == b.y:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy
