class_name SpriteAtlas
extends RefCounted

# Skeleton sprites are baked at startup from a tiny pixel rig: each frame is a
# pose (joint positions) drawn with Bresenham bone lines, a hand-drawn skull,
# then a 1px dark outline pass. Frames face right; the renderer mirrors them.
#
# The walk is distance-locked: one frame per pixel travelled, and the planted
# foot slides back exactly one pixel per frame, so feet never skate.

const Pal := preload("res://scripts/art/palette.gd")

const FW := 24
const FH := 26
const PAD := Vector2i(4, 4)        # pose space (16x22) sits inside the frame
const ANCHOR := Vector2i(12, 26)   # the feet
const WALK_CYCLE := 10             # pixels (and frames) per full stride

const ANIM_FPS := {
	"walk": 17.0, "panic": 26.0, "fall": 12.0, "float": 8.0, "block": 7.0, "build": 15.0,
	"shrug": 8.0, "dig": 14.0, "tunnel": 14.0, "mine": 14.0, "climb": 10.0, "rise": 7.0,
	"splat": 15.0, "exit": 10.0, "drown": 8.0, "dance": 9.0,
}

static var texture: ImageTexture
static var _frames := {}  # anim -> Array[Rect2]

const SKULL := [
	".####.",
	"######",
	"##sEE#",
	"##ssE#",
	".####s",
	".#s#s.",
]
const SKULL_OPEN := [
	".####.",
	"######",
	"##sEE#",
	"##ssE#",
	".###s.",
	"..sss.",
	".#s#s.",
]

static func ensure() -> void:
	if texture != null:
		return
	var anims := {
		"walk": _walk_poses(false), "panic": _walk_poses(true), "fall": _fall_poses(), "float": _float_poses(),
		"block": _block_poses(), "build": _build_poses(), "shrug": _shrug_poses(), "dig": _dig_poses(),
		"tunnel": _tunnel_poses(), "mine": _mine_poses(), "climb": _climb_poses(), "rise": _rise_poses(),
		"splat": _splat_poses(), "exit": _exit_poses(), "dance": _dance_poses(),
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

static func frame_at_time(anim: String, t: float) -> int:
	return int(t * float(ANIM_FPS.get(anim, 10.0)))

# Draws a frame with its feet at `feet`. `face` < 0 mirrors it.
static func draw(ci: CanvasItem, anim: String, index: int, feet: Vector2, face: float, modulate := Color.WHITE, scale := 1) -> void:
	ensure()
	var src := frame_rect(anim, index)
	var x := roundf(feet.x) - ANCHOR.x * scale
	var y := roundf(feet.y) - ANCHOR.y * scale
	if face < 0.0:
		# Mirror around the anchor column so the feet stay put.
		ci.draw_texture_rect_region(texture, Rect2(roundf(feet.x) - (FW - 1 - ANCHOR.x) * scale, y, -FW * scale, FH * scale), src, modulate)
	else:
		ci.draw_texture_rect_region(texture, Rect2(x, y, FW * scale, FH * scale), src, modulate)

# ---------------------------------------------------------------- poses ----

static func _pose(bob := 0) -> Dictionary:
	return {
		"skull": Vector2i(6, 4 + bob),
		"jaw": false,
		"shoulder": Vector2i(8, 12 + bob),
		"hip": Vector2i(8, 16 + bob),
		"legs": [],   # [[knee, foot], ...] back first
		"arms": [],   # [[elbow, hand], ...] back first
		"extras": [], # [[kind, Vector2i, ...], ...]
	}

static func _leg(hip: Vector2i, foot: Vector2i, bend := 1) -> Array:
	var knee := Vector2i(roundi((hip.x + foot.x) * 0.5) + bend, roundi((hip.y + foot.y) * 0.5))
	return [knee, foot]

# Foot position relative to the hips at step `p` of the ten-frame cycle.
static func _stride(p: int) -> Vector2i:
	const SWING := [Vector2i(-2, 1), Vector2i(-1, 3), Vector2i(1, 3), Vector2i(3, 2), Vector2i(4, 1)]
	p = posmod(p, WALK_CYCLE)
	return Vector2i(3 - p, 0) if p < 5 else SWING[p - 5]

static func _walk_poses(panic: bool) -> Array:
	const BOB := [0, 0, -1, -1, 0, 0, 0, -1, -1, 0]
	var poses := []
	for k in WALK_CYCLE:
		var p := _pose(BOB[k])
		# The skull settles a frame after the body: a loose, jaunty nod.
		p["skull"] = Vector2i(6 + (1 if k % 5 == 1 else 0), 4 + BOB[(k + 9) % 10])
		var hip: Vector2i = p["hip"]
		var sh: Vector2i = p["shoulder"]
		var a := _stride(k)
		var b := _stride(k + 5)
		p["legs"] = [_leg(hip, Vector2i(8 + b.x, 21 - b.y), 1 if b.y == 0 else 2), _leg(hip, Vector2i(8 + a.x, 21 - a.y), 1 if a.y == 0 else 2)]
		if panic:
			p["jaw"] = k % 5 < 3
			var shake := k % 2
			p["arms"] = [[Vector2i(4, sh.y - 3), Vector2i(5 - shake, sh.y - 7)], [Vector2i(13, sh.y - 3), Vector2i(12 + shake, sh.y - 7)]]
		else:
			var swing_f := roundi(sin(float(k) / 10.0 * TAU + 0.6) * 3.0)
			p["arms"] = [
				[Vector2i(8 + signi(swing_f), sh.y + 2), Vector2i(8 + swing_f, sh.y + 5 - absi(swing_f) / 3)],
				[Vector2i(8 - signi(swing_f), sh.y + 2), Vector2i(8 - swing_f, sh.y + 5 - absi(swing_f) / 3)]]
		poses.append(p)
	return poses

static func _fall_poses() -> Array:
	var poses := []
	for k in 6:
		var a := float(k) / 6.0 * TAU
		var p := _pose()
		p["skull"] = Vector2i(5 + roundi(sin(a) * 0.6), 4)
		p["jaw"] = k % 3 != 0
		p["arms"] = [[Vector2i(5, 10), Vector2i(3 + roundi(cos(a) * 1.4), 7 + roundi(sin(a) * 2.0))],
			[Vector2i(11, 10), Vector2i(13 + roundi(cos(a + PI) * 1.4), 7 + roundi(sin(a + PI) * 2.0))]]
		p["legs"] = [[Vector2i(6, 18), Vector2i(4 + roundi(sin(a) * 1.4), 20)], [Vector2i(10, 18), Vector2i(11 + roundi(sin(a + PI) * 1.6), 20 + k % 2)]]
		poses.append(p)
	return poses

static func _float_poses() -> Array:
	var poses := []
	var sway := [0, 1, 1, 0, -1, -1]
	for k in 6:
		var p := _pose()
		p["skull"] = Vector2i(5, 5)
		p["shoulder"] = Vector2i(8, 12)
		p["arms"] = [[Vector2i(5, 9), Vector2i(6, 4)], [Vector2i(12, 9), Vector2i(11, 4)]]
		var s: int = sway[k]
		p["legs"] = [[Vector2i(7 - s, 18), Vector2i(6 - s * 2, 21)], [Vector2i(9 - s, 18), Vector2i(9 - s * 2, 20)]]
		p["extras"] = [["canopy", Vector2i(s, 0)]]
		poses.append(p)
	return poses

static func _block_poses() -> Array:
	var poses := []
	var lift := [0, 0, -1, -1, 0, 0, 0, 0]
	for k in 8:
		var p := _pose(lift[k])
		p["skull"] = Vector2i(5 + (1 if k in [5, 6] else 0), 4 + lift[k])
		p["jaw"] = k in [2, 3]
		var sh: Vector2i = p["shoulder"]
		var w := 1 if k in [2, 3] else 0
		p["arms"] = [[Vector2i(5, sh.y), Vector2i(2, sh.y - 2 - w)], [Vector2i(11, sh.y), Vector2i(14, sh.y - 2 - w)]]
		p["legs"] = [[Vector2i(6, 18), Vector2i(4, 21)], [Vector2i(10, 18), Vector2i(12, 21)]]
		poses.append(p)
	return poses

static func _build_poses() -> Array:
	# One brick every 6 frames: carry, bend, lay, tap, rise, step.
	var poses := []
	var bends := [0, 1, 3, 3, 1, 0]
	for k in 6:
		var b: int = bends[k]
		var p := _pose(b / 2)
		p["skull"] = Vector2i(6 + b, 4 + b)
		p["shoulder"] = Vector2i(8 + (b + 1) / 2, 12 + b / 2)
		var sh: Vector2i = p["shoulder"]
		var hand := Vector2i(12 + (1 if b > 0 else 0), mini(19, sh.y + 3 + b))
		if k == 3:
			hand.y -= 2
		p["arms"] = [[Vector2i(7, sh.y + 2), Vector2i(9, sh.y + 5)], [Vector2i(10 + b / 2, sh.y + 3), hand]]
		var fdx: int = [2, 2, 2, 2, 3, 2][k]
		p["legs"] = [_leg(p["hip"], Vector2i(6, 21)), _leg(p["hip"], Vector2i(8 + fdx, 21 - (2 if k == 4 else 0)))]
		if k < 3:
			p["extras"] = [["brick", hand + Vector2i(0, 1)]]
		poses.append(p)
	return poses

static func _shrug_poses() -> Array:
	var poses := []
	var ups := [0, 1, 2, 2, 1, 0]
	for k in 6:
		var up: int = ups[k]
		var p := _pose()
		p["skull"] = Vector2i(5 + (1 if up == 2 else 0), 4 + up / 2)
		var sh: Vector2i = p["shoulder"]
		p["arms"] = [[Vector2i(4, sh.y + 1), Vector2i(2, sh.y - up)], [Vector2i(12, sh.y + 1), Vector2i(14, sh.y - up)]]
		p["legs"] = [_leg(p["hip"], Vector2i(6, 21), 0), _leg(p["hip"], Vector2i(10, 21), 0)]
		poses.append(p)
	return poses

static func _dig_poses() -> Array:
	# Drive the spade, lean on it, heave, toss.
	var poses := []
	var table := [
		[Vector2i(10, 12), Vector2i(11, 22), 0], [Vector2i(10, 14), Vector2i(11, 24), 1], [Vector2i(10, 15), Vector2i(11, 25), 2],
		[Vector2i(10, 14), Vector2i(12, 23), 1], [Vector2i(9, 13), Vector2i(14, 20), 1], [Vector2i(8, 13), Vector2i(15, 15), 0],
		[Vector2i(8, 13), Vector2i(14, 11), 0], [Vector2i(9, 12), Vector2i(13, 17), 0]]
	for k in 8:
		var grip: Vector2i = table[k][0]
		var tip: Vector2i = table[k][1]
		var low: int = table[k][2]
		var p := _pose(low)
		p["skull"] = Vector2i(7 + low / 2, 5 + low)
		p["shoulder"] = Vector2i(8, 13 + low / 2)
		var mid := (grip * 2 + tip) / 3
		p["arms"] = [[Vector2i(7, 15), grip], [Vector2i(10, 15 + low / 2), mid]]
		p["legs"] = [[Vector2i(5, 18), Vector2i(5, 21)], [Vector2i(11, 18), Vector2i(11, 21)]]
		p["extras"] = [["spade", grip + Vector2i(0, -2), tip, k in [4, 5]]]
		if k == 6:
			p["extras"].append(["dirt", Vector2i(15, 7)])
		poses.append(p)
	return poses

static func _pick_swing(angles: Array, crouch: Array, shoulder: Vector2i, reach: float) -> Array:
	var poses := []
	for k in angles.size():
		var a: float = deg_to_rad(angles[k])
		var p := _pose(crouch[k])
		p["shoulder"] = shoulder + Vector2i(0, crouch[k])
		var sh: Vector2i = p["shoulder"]
		p["skull"] = Vector2i(sh.x - 2, sh.y - 8)
		var dir := Vector2(cos(a), sin(a))
		var hand := Vector2(sh) + dir * 4.0
		var head := Vector2(sh) + dir * reach
		p["arms"] = [[Vector2i((Vector2(sh) + hand) * 0.5) + Vector2i(0, 1), Vector2i(hand.round())], [Vector2i((Vector2(sh) + hand) * 0.5) + Vector2i(1, 1), Vector2i(hand.round()) + Vector2i(1, 0)]]
		p["legs"] = [_leg(p["hip"], Vector2i(5, 21)), _leg(p["hip"], Vector2i(11, 21))]
		p["extras"] = [["pick", Vector2i(hand.round()), Vector2i(head.round()), a]]
		poses.append(p)
	return poses

static func _tunnel_poses() -> Array:
	return _pick_swing([-150, -125, -95, -45, 0, 14, 0, -70], [0, 0, 0, 0, 1, 1, 1, 0], Vector2i(8, 12), 9.0)

static func _mine_poses() -> Array:
	return _pick_swing([-140, -120, -80, -20, 35, 52, 30, -50], [0, 0, 0, 1, 2, 2, 1, 0], Vector2i(8, 12), 9.0)

static func _climb_poses() -> Array:
	# Hand over hand, body tucked against a wall on the right.
	var poses := []
	for k in 8:
		var a := float(k) / 8.0 * TAU
		var up := roundi(sin(a) * 3.0)
		var p := _pose(roundi(absf(sin(a)) * -1.0))
		p["skull"] = Vector2i(5, p["skull"].y)
		p["shoulder"] = Vector2i(7, p["shoulder"].y)
		p["hip"] = Vector2i(6, p["hip"].y)
		p["arms"] = [[Vector2i(10, 10 - up / 2), Vector2i(12, 7 - up)], [Vector2i(10, 10 + up / 2), Vector2i(12, 7 + up)]]
		p["legs"] = [[Vector2i(9, 17 + up / 2), Vector2i(12, 19 + up / 2)], [Vector2i(9, 18 - up / 2), Vector2i(12, 20 - up / 2)]]
		p["wall"] = true
		poses.append(p)
	return poses

static func _rise_poses() -> Array:
	var poses := []
	for k in 6:
		var a := float(k) / 6.0 * TAU
		var p := _pose(roundi(sin(a) * 0.7))
		p["skull"] = Vector2i(5, 3 + roundi(sin(a) * 0.7))
		p["jaw"] = k in [1, 2]
		p["arms"] = [[Vector2i(4, 11), Vector2i(2, 9 + roundi(sin(a)))], [Vector2i(12, 11), Vector2i(14, 9 + roundi(sin(a + 1.0)))]]
		p["legs"] = [[Vector2i(7, 18), Vector2i(6 + roundi(sin(a)), 21)], [Vector2i(9, 18), Vector2i(9 + roundi(sin(a + 1.5)), 20)]]
		poses.append(p)
	return poses

static func _splat_poses() -> Array:
	var poses := []
	for k in 10:
		poses.append({"splat": k})
	return poses

static func _exit_poses() -> Array:
	var poses := []
	for k in 4:
		var p := _pose(-1 if k % 2 == 0 else 0)
		p["skull"] = Vector2i(5, p["skull"].y)
		p["jaw"] = k % 2 == 0
		var sh: Vector2i = p["shoulder"]
		var w := k % 2
		p["arms"] = [[Vector2i(4, sh.y - 2), Vector2i(3, sh.y - 7 + w)], [Vector2i(12, sh.y - 2), Vector2i(13, sh.y - 7 - w + 1)]]
		p["legs"] = [_leg(p["hip"], Vector2i(6, 21)), _leg(p["hip"], Vector2i(10, 21 - w))]
		poses.append(p)
	return poses

static func _dance_poses() -> Array:
	# A side-to-side grave jig for the title and the victory card.
	var poses := []
	for k in 8:
		var side := 1 if k < 4 else -1
		var beat := k % 4
		var hop := [0, -2, -2, 0]
		var p := _pose(hop[beat])
		p["skull"] = Vector2i(5 + (side if beat in [1, 2] else 0), 4 + hop[beat])
		p["jaw"] = beat in [1, 2]
		var sh: Vector2i = p["shoulder"]
		var hi := Vector2i(8 + side * 5, sh.y - 6)
		var lo := Vector2i(8 - side * 4, sh.y + 2)
		p["arms"] = [[Vector2i(8 - side * 3, sh.y + 2), lo], [Vector2i(8 + side * 4, sh.y - 1), hi]]
		var kick: int = [0, 3, 4, 1][beat]
		p["legs"] = [_leg(p["hip"], Vector2i(8 - side * 2, 21 + (hop[beat] + 1 if beat in [1, 2] else 0)), 0), _leg(p["hip"], Vector2i(8 + side * (2 + kick / 2), 21 - kick), side)]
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
	# Spine, ribs with gaps between them, pelvis.
	_line(img, sh, hip, Pal.BONE_SHADE)
	for dx in [-2, -1, 0, 1, 2]:
		_px(img, sh.x + dx, sh.y, Pal.BONE if absi(dx) < 2 else Pal.BONE_SHADE)
	for dx in [-1, 0, 1]:
		_px(img, sh.x + dx, sh.y + 2, Pal.BONE)
		_px(img, hip.x + dx, hip.y, Pal.BONE_SHADE if dx == -1 else Pal.BONE)
	# Skull with a glowing socket.
	var skull: Vector2i = p["skull"]
	_line(img, Vector2i(skull.x + 2, skull.y + 6), sh, Pal.BONE_SHADE)
	_skull(img, skull, p.get("jaw", false))
	for e in p.get("extras", []):
		if e[0] == "spade" or e[0] == "pick":
			_tool(img, e)
	# Near limbs on top.
	if legs.size() > 1:
		_limb(img, hip, legs[1][0], legs[1][1], Pal.BONE, true)
	if arms.size() > 1:
		_limb(img, sh, arms[1][0], arms[1][1], Pal.BONE, false)
	for e in p.get("extras", []):
		match e[0]:
			"brick":
				var b: Vector2i = e[1]
				for dx in 4:
					_px(img, b.x + dx - 1, b.y, Pal.GOLD_LIGHT)
					_px(img, b.x + dx - 1, b.y + 1, Pal.GOLD)
			"dirt":
				var d: Vector2i = e[1]
				for o in [Vector2i(0, 0), Vector2i(2, -2), Vector2i(-1, -3), Vector2i(3, 1)]:
					_px(img, d.x + o.x, d.y + o.y, Color("8a6a4a") if o.x < 2 else Color("5a412a"))
			"canopy":
				_canopy(img, (e[1] as Vector2i).x)

static func _skull(img: Image, at: Vector2i, open: bool) -> void:
	var rows: Array = SKULL_OPEN if open else SKULL
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			match row[x]:
				"#": _px(img, at.x + x, at.y + y, Pal.BONE if x > 0 else Pal.BONE_SHADE)
				"s": _px(img, at.x + x, at.y + y, Pal.BONE_DARK)
				"E": _px(img, at.x + x, at.y + y, Pal.EYE)

static func _canopy(img: Image, sway: int) -> void:
	# An umbrella of three overlapped feathers, above the head.
	var rows := [[5, 11], [3, 13], [1, 15], [0, 16]]
	for y in 4:
		for x in range(rows[y][0], rows[y][1] + 1):
			var quill := (x == 4 or x == 8 or x == 12) and y > 0
			var c := Pal.FEATHER_SHADE if quill or y == 3 and x % 3 == 0 else Pal.FEATHER
			if y == 0:
				c = Color.WHITE
			_px(img, x + sway, y - 4, c)
	for x in [0, 1, 4, 5, 8, 11, 12, 15, 16]:
		_px(img, x + sway, 0, Pal.FEATHER_SHADE)
	_line(img, Vector2i(3 + sway, 0), Vector2i(6, 3), Pal.BONE_SHADE)
	_line(img, Vector2i(13 + sway, 0), Vector2i(11, 3), Pal.BONE_SHADE)

static func _tool(img: Image, e: Array) -> void:
	const WOOD := Color("a0703c")
	const IRON := Color("9fb0c4")
	const IRON_HI := Color("e4eef6")
	var a: Vector2i = e[1]
	var b: Vector2i = e[2]
	_line(img, a, b, WOOD)
	if e[0] == "spade":
		var d := (Vector2(b - a)).normalized()
		for k in 3:
			var c := Vector2(b) + d * float(k - 1)
			for s in [-1, 0, 1]:
				_px(img, roundi(c.x - d.y * s), roundi(c.y + d.x * s), IRON_HI if s == 0 else IRON)
		if e[3]:
			for s in [-1, 0, 1]:
				_px(img, b.x + s, b.y - 2, Color("8a6a4a"))
	else:
		var ang: float = e[3]
		for t in range(-3, 4):
			var bow := 1.0 - float(t * t) / 9.0
			var q := Vector2(b) + Vector2(-sin(ang), cos(ang)) * float(t) + Vector2(cos(ang), sin(ang)) * bow
			_px(img, roundi(q.x), roundi(q.y), IRON_HI if absi(t) == 3 else IRON)

static func _limb(img: Image, root: Vector2i, joint: Vector2i, tip: Vector2i, color: Color, is_leg: bool) -> void:
	_line(img, root, joint, color)
	_line(img, joint, tip, color)
	if is_leg:
		_px(img, tip.x + 1, tip.y, color)

static func _render_splat(img: Image, k: int) -> void:
	# Ribs fold, bones skitter out, the skull hops once and rolls to a stop.
	const HOP := [0, 5, 8, 9, 7, 3, 1, 2, 0, 0]
	const ROLL := [0, 1, 2, 3, 4, 5, 5, 6, 6, 6]
	var at := Vector2i(4 + ROLL[k], 16 - HOP[k])
	_skull(img, at, k in [1, 2, 3])
	if k == 0:
		for x in range(2, 14):
			_px(img, x, 20 + (x % 2), Pal.BONE if x % 3 else Pal.BONE_SHADE)
		return
	var spread := mini(k, 6)
	const BONES := [[-3, 3, 5], [-1, 2, 3], [2, 3, 4], [4, 2, 6], [1, 2, 2]]
	for i in BONES.size():
		var b: Array = BONES[i]
		var dirx := 1 if b[0] > 0 else -1
		var air := maxi(0, int(b[2]) - absi(k - 2) * 2)
		var bx: int = 8 + int(b[0]) + dirx * spread
		for dx in int(b[1]):
			_px(img, clampi(bx + dx, -4, 19), 21 - air - (dx % 2 if k < 4 else 0), Pal.BONE if dx else Pal.BONE_SHADE)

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
	x += PAD.x
	y += PAD.y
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
