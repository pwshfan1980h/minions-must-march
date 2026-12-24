extends Node2D

# Everything that stands in a chamber without being terrain: the hatch the
# skeletons drop from, the gate they march to, uplights, traps, chalk hints and
# scenery. Pure visuals: the sim reads the same positions from the level data.

const LevelState := preload("res://scripts/core/level_state.gd")
const Pal := preload("res://scripts/art/palette.gd")
const Props := preload("res://scripts/art/prop_sheet.gd")
const Music := preload("res://scripts/audio/music.gd")

const REDRAW_FPS := 30.0
# Scenery that can't help dancing: pixels of hop on its beat.
const HOPPERS := {"glowcap_big": 3, "glowcap_pink": 3, "glowcap_small": 2, "pumpkin": 2, "snowskull": 2, "skullpile": 1, "crow": 2, "reeds": 1, "barrel": 1, "urn": 1}
const HANG_REACH := 200

# Scenery scattered on flat ground. `lit` ones are spaced out as light sources.
const SCATTER := {
	"crypt": {"lit": ["candelabra"], "plain": ["urn", "sarcophagus", "urn"], "hang": ["banner"]},
	"forest": {"lit": ["lantern_post"], "plain": ["stump", "reeds", "headstone_moss", "root_arch", "reeds"], "hang": []},
	"grotto": {"lit": ["glowcap_big", "glowcap_pink", "crystal"], "plain": ["glowcap_small", "stalagmite", "glowcap_small"], "hang": []},
	"foundry": {"lit": ["brazier"], "plain": ["barrel", "anvil", "gauge", "barrel"], "hang": ["hook"]},
	"frost": {"lit": ["frozen_lantern", "ice_crystal"], "plain": ["pine", "snowskull", "pine"], "hang": []},
	"hallow": {"lit": ["lamp_post", "pumpkin"], "plain": ["headstone", "cross", "fence", "bench", "headstone", "crow"], "hang": []},
}

var spawn_portal_pos := Vector2.ZERO
var exit_pos := Vector2.ZERO
var hatch_open := 0.0  # 0..1, driven by MinionRoot
var lights: Array[Dictionary] = []

var _biome := "crypt"
var _hatches: Array = []
var _lifts: Array = []
var _traps_owner: Node
var _terrain: Node
var _markers: Array = []
var _decor: Array[Dictionary] = []
var _time := 0.0
var _redraw := 0.0
var _rescue_flash := 0.0
var _reduced_motion := false

func _ready() -> void:
	var cfg := LevelState.config()
	_biome = String(cfg.get("biome", "crypt"))
	spawn_portal_pos = cfg.get("spawn_position", Vector2(100, 100))
	exit_pos = cfg.get("exit_position", Vector2(600, 200))
	_markers = cfg.get("markers", [])

# Called once the terrain exists, with the exit already snapped to the ground.
func place(exit: Vector2, minions: Node, terrain: Node) -> void:
	exit_pos = exit
	_terrain = terrain
	_traps_owner = minions
	_hatches = minions.hatches
	_lifts = minions.lifts
	lights.clear()
	lights.append({"pos": exit_pos + Vector2(0, -16), "radius": 84.0, "color": Pal.MINT, "flicker": false, "strength": 0.85})
	for h in _hatches:
		lights.append({"pos": h[0] + Vector2(0, -4), "radius": 50.0, "color": Pal.EMBER, "flicker": true, "strength": 0.5})
	for r in _lifts:
		lights.append({"pos": Vector2(r.get_center()), "radius": maxf(60.0, r.size.y * 0.62), "color": Color("ffd98a"), "flicker": false, "strength": 0.7})
	_decor.clear()
	for d in LevelState.config().get("decor", []):
		_add_decor(String(d[0]), int(d[1]), int(d[2]) if d.size() > 2 else 160, bool(d[3]) if d.size() > 3 else false)
	if bool(LevelState.config().get("scatter", true)):
		_scatter()

func set_accessibility_settings(settings: Dictionary) -> void:
	_reduced_motion = bool(settings.get("reduced_motion", false))

func flash_rescue() -> void:
	_rescue_flash = 1.0

func drop_unsupported() -> void:
	queue_redraw()  # props are only drawn while their ground is still there

func _process(delta: float) -> void:
	_time += delta
	_rescue_flash = maxf(0.0, _rescue_flash - delta * 2.5)
	_redraw += delta
	if _redraw >= 1.0 / REDRAW_FPS:
		_redraw = 0.0
		queue_redraw()

# --------------------------------------------------------------- scenery ----

func _floor(x: int, y: int) -> int:
	return preload("res://scripts/terrain/level_painter.gd").snap_to_floor(_terrain.mask, _terrain.width, _terrain.height, x, y, 40)

func _add_decor(prop: String, x: int, y: int, flip := false) -> void:
	if not Props.PROPS.has(prop):
		push_warning("Unknown prop: %s" % prop)
		return
	var info: Dictionary = Props.PROPS[prop]
	var at := Vector2i(x, y)
	if info.get("hang", false):
		while at.y > 0 and not _terrain.solid_at(at.x, at.y - 1):
			at.y -= 1
	else:
		at.y = _floor(x, y)
	_decor.append({"prop": prop, "at": at, "flip": flip, "hang": info.get("hang", false)})
	if info.has("light") and lights.size() < 15:
		var l: Array = info["light"]
		lights.append({"pos": Vector2(at.x + int(l[0]) * (-1 if flip else 1), at.y + int(l[1])), "radius": float(l[2]), "color": l[3], "flicker": true, "strength": 0.62, "decor": _decor.size() - 1})

func _scatter() -> void:
	var kit: Dictionary = SCATTER.get(_biome, SCATTER["crypt"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(LevelState.config().get("name", "")) + 5
	var last_lit := -400
	for d in _decor:
		if Props.PROPS[d["prop"]].has("light"):
			last_lit = maxi(last_lit, d["at"].x)
	var last_lit_x := {}   # floor row bucket -> x of the last light there
	var x := 26
	while x < _terrain.width - 26:
		var y := 40
		while y < LevelState.HAZARD_Y - 6:
			if _terrain.material_at(x, y) in [1, 5] and not _terrain.solid_at(x, y - 1):
				var bucket := y / 40
				if _clear_ground(x, y, 9, 34) and _far_from_things(x, y, 34):
					if x - int(last_lit_x.get(bucket, -400)) > 170 and _clear_ground(x, y, 6, 58):
						_add_decor(kit["lit"][rng.randi() % kit["lit"].size()], x, y, rng.randf() < 0.5)
						last_lit_x[bucket] = x
					elif rng.randf() < 0.30:
						_add_decor(kit["plain"][rng.randi() % kit["plain"].size()], x, y, rng.randf() < 0.5)
			y += 1
		x += rng.randi_range(26, 44)
	if not (kit["hang"] as Array).is_empty():
		x = rng.randi_range(40, 90)
		while x < _terrain.width - 30:
			var y := 6
			while y < 230:
				if _terrain.solid_at(x, y - 1) and not _terrain.solid_at(x, y) and _terrain.material_at(x, y - 1) != 4:
					var open := true
					for k in range(0, 84, 4):
						open = open and not _terrain.solid_at(x, y + k)
					if open and _far_from_things(x, y + 30, 44) and rng.randf() < 0.4:
						_add_decor(kit["hang"][rng.randi() % kit["hang"].size()], x, y + 2, false)
				y += 1
			x += rng.randi_range(60, 120)

func _clear_ground(x: int, y: int, half: int, head: int) -> bool:
	for dx in range(-half, half + 1, 3):
		if _terrain.material_at(x + dx, y + 3) not in [1, 5] or _terrain.solid_at(x + dx, y - 4):
			return false
	for k in range(4, head, 3):
		if _terrain.solid_at(x, y - k):
			return false
	return true

func _far_from_things(x: int, y: int, gap: int) -> bool:
	var spots := [exit_pos]
	for h in _hatches:
		spots.append(h[0])
	for t in _traps_owner.traps:
		spots.append(Vector2(t["x"], t["y"]))
	for r in _lifts:
		spots.append(Vector2(r.get_center().x, r.end.y))
		spots.append(Vector2(r.get_center().x, r.position.y))
	for m in _markers:
		spots.append(Vector2(m[1], m[2]))
	for s in spots:
		if absf(s.x - x) < gap and absf(s.y - y) < 60:
			return false
	for d in _decor:
		if absi(d["at"].x - x) < 24 and absi(d["at"].y - y) < 40:
			return false
	return true

# --------------------------------------------------------------- drawing ----

func _draw() -> void:
	_draw_decor()
	_draw_markers()
	for r in _lifts:
		_draw_lift(r)
	_draw_exit()
	for h in _hatches:
		_draw_hatch(h[0])
	_draw_traps()

func _sprite(prop: String, at: Vector2, flip := false, tint := Color.WHITE, hang := false, stretch := 0) -> void:
	var r: Rect2 = Props.PROPS[prop]["rect"]
	# Squash and stretch about the foot, in whole pixels.
	var size := r.size + Vector2(-signi(stretch) * 2 if absi(stretch) > 1 else 0, stretch)
	var pos := Vector2(at.x - floorf(size.x * 0.5), at.y if hang else at.y - size.y)
	if flip:
		draw_texture_rect_region(Props.TEXTURE, Rect2(pos.x + size.x, pos.y, -size.x, size.y), r, tint)
	else:
		draw_texture_rect_region(Props.TEXTURE, Rect2(pos, size), r, tint)

func _draw_decor() -> void:
	var amb: Color = Pal.biome(_biome)["ambient"]
	var dim := Color(amb.r, amb.g, amb.b).lightened(0.18)
	for i in _decor.size():
		var d: Dictionary = _decor[i]
		var at: Vector2i = d["at"]
		var held: bool = _terrain.solid_at(at.x, at.y - 1) if d["hang"] else _terrain.solid_at(at.x, at.y + 1)
		d["held"] = held
		if held:
			var lit: bool = Props.PROPS[d["prop"]].has("light")
			var hop := int(HOPPERS.get(d["prop"], 0))
			var bounce := 0
			if hop > 0:
				# Neighbours take alternate beats: up on theirs, squashed just before.
				var phase := fposmod(Music.beat() - float(i % 2), 2.0)
				bounce = roundi(Music.pulse(2.0, float(i % 2), 3.2) * hop) if phase < 1.6 else (-1 if Music.calm > 0.5 else 0)
			_sprite(d["prop"], Vector2(at.x, at.y + (0 if d["hang"] else 1)), d["flip"], Color.WHITE if lit else dim, d["hang"], bounce)
	for l in lights:
		if l.has("decor"):
			var k: int = l["decor"]
			l["strength"] = (0.50 + 0.38 * Music.pulse(2.0, float(k % 2), 2.6)) if _decor[k].get("held", true) else 0.0

func _draw_hatch(at: Vector2) -> void:
	var p := at.round()
	_sprite("hatch_" + _biome, Vector2(p.x, p.y))
	# Ember glow inside.
	var glow := 0.5 + 0.5 * sin(_time * 5.0)
	draw_rect(Rect2(p.x - 12, p.y - 5, 24, 4), Color(Pal.EMBER.r, Pal.EMBER.g, Pal.EMBER.b, (0.18 + 0.16 * glow) * hatch_open))
	# Two doors swing down as it opens.
	var ang := lerpf(0.0, PI * 0.47, clampf(hatch_open, 0.0, 1.0))
	for side in [-1.0, 1.0]:
		var hinge := Vector2(p.x + side * 13.0, p.y - 1)
		for k in 13:
			var q := hinge + Vector2(-side * cos(ang), sin(ang)) * float(k)
			draw_rect(Rect2(roundf(q.x), roundf(q.y), 1, 2), Color("6a4a30") if k % 5 else Color("a8b2c0"))
			draw_rect(Rect2(roundf(q.x), roundf(q.y) + 2, 1, 1), Pal.OUTLINE)

func _draw_exit() -> void:
	var p := exit_pos.round()
	var pulse := Music.pulse(float(Music.meter()), 0.0, 1.6)
	var core := Pal.MINT.lerp(Color.WHITE, 0.4 * _rescue_flash)
	# Light spilling out of the doorway.
	draw_colored_polygon(PackedVector2Array([Vector2(p.x - 8, p.y - 28), Vector2(p.x + 8, p.y - 28), Vector2(p.x + 22, p.y), Vector2(p.x - 22, p.y)]),
		Color(core.r, core.g, core.b, 0.07 + 0.05 * pulse + 0.2 * _rescue_flash))
	_sprite("exit_" + _biome, Vector2(p.x, p.y + 1))
	for k in 4:
		var w := 14.0 - k * 3.0
		var h := 26.0 - k * 3.0
		draw_rect(Rect2(p.x - floorf(w * 0.5), p.y - h, w, h), Color(core.r, core.g, core.b, 0.20 + 0.07 * pulse + 0.15 * _rescue_flash))
	if not _reduced_motion:
		for i in 7:
			var t := fposmod(_time * 0.5 + i * 0.143, 1.0)
			var mx := p.x - 6 + fposmod(i * 5.3, 12.0) + sin(_time * 2.0 + i) * 1.5
			draw_rect(Rect2(roundf(mx), roundf(p.y - t * 34.0), 1, 1), Color(core.r, core.g, core.b, 1.0 - t))

func _draw_lift(r: Rect2i) -> void:
	# A warm, wide, friendly column of light with motes streaming up it.
	var gold := Color("ffd98a")
	var x := float(r.position.x)
	var top := float(r.position.y) - 14.0
	var h := float(r.end.y) - top
	for k in 3:
		var inset := k * r.size.x * 0.14
		draw_rect(Rect2(x + inset, top, r.size.x - inset * 2.0, h), Color(gold.r, gold.g, gold.b, 0.07 + 0.055 * Music.pulse(1.0, 0.0, 3.0)))
	for k in 10:  # dissolve the top edge
		draw_rect(Rect2(x, top - k, r.size.x, 1), Color(gold.r, gold.g, gold.b, 0.07 * (1.0 - k / 10.0)))
	var n := int(h / 9.0)
	for i in n:
		var t := fposmod(_time * (0.22 if _reduced_motion else 0.55) * (0.7 + 0.5 * fposmod(i * 0.37, 1.0)) + i * 0.618, 1.0)
		var mx := x + fposmod(i * 7.3 + 2.0, float(r.size.x) - 2.0) + sin(_time * 1.5 + i) * 1.2
		var c := Color(1.0, 0.95, 0.75, sin(t * PI) * 0.9)
		draw_rect(Rect2(roundf(mx), roundf(r.end.y - t * h), 1, 2 if i % 3 else 3), c)
	# A brass sunburst set into the floor.
	draw_rect(Rect2(x - 1, r.end.y - 1, r.size.x + 2, 2), Color("8a5a24"))
	draw_rect(Rect2(x, r.end.y - 1, r.size.x, 1), Color("ffd98a"))

func _draw_traps() -> void:
	if _traps_owner == null:
		return
	for t in _traps_owner.traps:
		var cool := int(t["cool"])
		var shut: bool = cool > int(t["reset"]) - 26
		_sprite("trap_shut" if shut else "trap_open", Vector2(t["x"], int(t["y"]) + 2))
		if not shut:
			# Eyes: red when armed, dark while the spring winds back.
			var armed := cool <= 0
			var c := Pal.BLOOD.lightened(0.2 * (0.5 + 0.5 * sin(_time * 6.0))) if armed else Color("3a2a2a")
			draw_rect(Rect2(int(t["x"]) - 3, int(t["y"]) - 1, 2, 1), c)
			draw_rect(Rect2(int(t["x"]) + 2, int(t["y"]) - 1, 2, 1), c)

func _draw_markers() -> void:
	# Faint chalk scrawls: which way a tool would go, for the teaching chambers.
	var a := 0.45 + 0.3 * (0.5 + 0.5 * sin(_time * 2.4))
	for m in _markers:
		var kind := String(m[0])
		var p := Vector2(m[1], m[2])
		var dir := int(m[3]) if m.size() > 3 else 1
		var c := Color(Pal.BONE.r, Pal.BONE.g, Pal.BONE.b, a)
		match kind:
			"dig": _arrow(p + Vector2(0, -34), Vector2(0, 1), 14, c)
			"build":
				for k in 5:
					draw_rect(Rect2(p.x + dir * k * 4, p.y - 6 - k * 3, 5, 1), Color(Pal.GOLD, a))
			"tunnel": _arrow(p + Vector2(-dir * 18, -9), Vector2(dir, 0), 14, c)
			"mine": _arrow(p + Vector2(-dir * 4, -20), Vector2(dir, 1), 11, c)
			"climb": _arrow(p + Vector2(0, -8), Vector2(0, -1), 16, c)

func _arrow(from: Vector2, d: Vector2, length: int, c: Color) -> void:
	for k in length:
		draw_rect(Rect2((from + d * k).round(), Vector2.ONE), c)
	var tip := from + d * (length - 1)
	for k in range(1, 5):
		var back := -d * k
		var side := Vector2(-d.y, d.x) * k
		if d.x != 0 and d.y != 0:
			draw_rect(Rect2(tip + Vector2(-d.x * k * 1.4, 0).round(), Vector2.ONE), c)
			draw_rect(Rect2(tip + Vector2(0, -d.y * k * 1.4).round(), Vector2.ONE), c)
		else:
			draw_rect(Rect2((tip + back + side).round(), Vector2.ONE), c)
			draw_rect(Rect2((tip + back - side).round(), Vector2.ONE), c)
