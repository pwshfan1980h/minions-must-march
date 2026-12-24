extends Node2D

# One pooled, batched particle system for every effect: sparks, splashes,
# rescue motes, and terrain debris. Debris pixels are the real pixels a tool
# knocked out: they keep their colour, bounce off what is left of the terrain,
# come to rest and fade.

const MAX_PARTICLES := 1100
const MAX_DEBRIS_PER_HIT := 260

var terrain: Node
var reduced_motion := false

var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _life := PackedFloat32Array()
var _max_life := PackedFloat32Array()
var _gravity := PackedFloat32Array()
var _size := PackedByteArray()
var _solid := PackedByteArray()   # 1 = collides with terrain
var _color := PackedColorArray()
var _rings: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()

func _add(p: Vector2, v: Vector2, life: float, gravity: float, size: int, solid: int, color: Color) -> void:
	if _pos.size() >= MAX_PARTICLES:
		_remove(_rng.randi() % _pos.size())
	_pos.append(p)
	_vel.append(v)
	_life.append(life)
	_max_life.append(life)
	_gravity.append(gravity)
	_size.append(size)
	_solid.append(solid)
	_color.append(color)

func emit(at: Vector2, count: int, colors: Array, speed: float, gravity := 240.0, life := 0.7, spread := TAU, direction := -PI / 2, size := 1) -> void:
	if reduced_motion:
		count = maxi(1, count / 3)
	for i in count:
		var angle := direction + _rng.randf_range(-spread * 0.5, spread * 0.5)
		var s := speed * _rng.randf_range(0.35, 1.0)
		_add(at + Vector2(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-1.0, 1.0)),
			Vector2(cos(angle), sin(angle)) * s, life * _rng.randf_range(0.6, 1.2), gravity,
			size if _rng.randf() < 0.7 else maxi(1, size - 1) + (1 if size == 1 and _rng.randf() < 0.2 else 0),
			0, colors[_rng.randi() % colors.size()])

# Throws removed terrain pixels away from `origin`. `force` 0 just drops them.
func emit_debris(points: PackedVector2Array, colors: PackedColorArray, origin: Vector2, force: float) -> void:
	var limit := MAX_DEBRIS_PER_HIT / (4 if reduced_motion else 1)
	var step := maxf(1.0, float(points.size()) / float(limit))
	var k := 0.0
	while int(k) < points.size():
		var p := points[int(k)]
		var away := p - origin
		var d := maxf(1.0, away.length())
		var v := away / d * force * _rng.randf_range(0.35, 1.0) + Vector2(_rng.randf_range(-22, 22), _rng.randf_range(-46, -4))
		var c := colors[int(k)]
		_add(p, v, _rng.randf_range(0.7, 1.7), 330.0, 1, 1, c.lightened(_rng.randf_range(0.0, 0.18)))
		k += step

func ring(at: Vector2, radius: float, color: Color, life := 0.3) -> void:
	_rings.append({"pos": at, "radius": radius, "color": color, "life": life, "max": life})

func clear() -> void:
	_pos = PackedVector2Array()
	_vel = PackedVector2Array()
	_life = PackedFloat32Array()
	_max_life = PackedFloat32Array()
	_gravity = PackedFloat32Array()
	_size = PackedByteArray()
	_solid = PackedByteArray()
	_color = PackedColorArray()
	_rings.clear()
	queue_redraw()

func _remove(i: int) -> void:
	# Order doesn't matter, so swap with the last instead of shifting.
	var last := _pos.size() - 1
	if i != last:
		_pos[i] = _pos[last]
		_vel[i] = _vel[last]
		_life[i] = _life[last]
		_max_life[i] = _max_life[last]
		_gravity[i] = _gravity[last]
		_size[i] = _size[last]
		_solid[i] = _solid[last]
		_color[i] = _color[last]
	_pos.resize(last)
	_vel.resize(last)
	_life.resize(last)
	_max_life.resize(last)
	_gravity.resize(last)
	_size.resize(last)
	_solid.resize(last)
	_color.resize(last)

func _process(delta: float) -> void:
	if _pos.is_empty() and _rings.is_empty():
		return
	for i in range(_rings.size() - 1, -1, -1):
		_rings[i]["life"] = float(_rings[i]["life"]) - delta
		if float(_rings[i]["life"]) <= 0.0:
			_rings.remove_at(i)
	var i := _pos.size() - 1
	while i >= 0:
		_life[i] -= delta
		if _life[i] <= 0.0:
			_remove(i)
		else:
			var v := _vel[i] + Vector2(0, _gravity[i] * delta)
			var p := _pos[i] + v * delta
			if _solid[i] == 1 and terrain != null and terrain.solid_at(int(p.x), int(p.y)):
				# Bounce off whichever axis hit, losing most of the energy.
				if terrain.solid_at(int(_pos[i].x), int(p.y)):
					v = Vector2(v.x * 0.55, -v.y * 0.28)
				else:
					v = Vector2(-v.x * 0.4, v.y)
				p = _pos[i]
				if v.length_squared() < 60.0:
					v = Vector2.ZERO
			_vel[i] = v
			_pos[i] = p
		i -= 1
	queue_redraw()

func _draw() -> void:
	for i in _pos.size():
		var c := _color[i]
		var t := _life[i] / _max_life[i]
		if t < 0.3:
			c.a *= t / 0.3
		var s := float(_size[i])
		draw_rect(Rect2(floorf(_pos[i].x), floorf(_pos[i].y), s, s), c)
	for r in _rings:
		var t := 1.0 - float(r["life"]) / float(r["max"])
		var c: Color = r["color"]
		c.a *= 1.0 - t
		draw_arc(r["pos"], float(r["radius"]) * sqrt(t), 0.0, TAU, 28, c, 2.0 if t < 0.5 else 1.0)
