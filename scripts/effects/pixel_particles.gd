extends Node2D

# One pooled, batched particle system for every effect: dig debris, crumble
# chunks, splat bones, hazard splashes and rescue sparkles. Particles are 1-2px
# squares with gravity, drawn in a single pass.

const MAX_PARTICLES := 700

var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _life := PackedFloat32Array()
var _max_life := PackedFloat32Array()
var _gravity := PackedFloat32Array()
var _size := PackedByteArray()
var _color: Array[Color] = []
var _rng := RandomNumberGenerator.new()
var reduced_motion := false

func _ready() -> void:
	_rng.randomize()

func emit(at: Vector2, count: int, colors: Array, speed: float, gravity := 240.0, life := 0.7, spread := TAU, direction := -PI / 2, size := 1) -> void:
	if reduced_motion:
		count = maxi(1, count / 3)
	for i in count:
		if _pos.size() >= MAX_PARTICLES:
			_remove(0)
		var angle := direction + _rng.randf_range(-spread * 0.5, spread * 0.5)
		var s := speed * _rng.randf_range(0.35, 1.0)
		_pos.append(at + Vector2(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-1.0, 1.0)))
		_vel.append(Vector2(cos(angle), sin(angle)) * s)
		var l := life * _rng.randf_range(0.6, 1.2)
		_life.append(l)
		_max_life.append(l)
		_gravity.append(gravity)
		_size.append(size if _rng.randf() < 0.7 else maxi(1, size - 1) + (1 if size == 1 and _rng.randf() < 0.2 else 0))
		_color.append(colors[_rng.randi() % colors.size()])

func emit_rect(rect: Rect2, count: int, colors: Array, gravity := 300.0, life := 1.2) -> void:
	for i in count:
		var p := rect.position + Vector2(_rng.randf() * rect.size.x, _rng.randf() * rect.size.y)
		emit(p, 1, colors, 30.0, gravity, life, PI, -PI / 2, 2 if _rng.randf() < 0.4 else 1)

func _remove(i: int) -> void:
	_pos.remove_at(i)
	_vel.remove_at(i)
	_life.remove_at(i)
	_max_life.remove_at(i)
	_gravity.remove_at(i)
	_size.remove_at(i)
	_color.remove_at(i)

func _process(delta: float) -> void:
	if _pos.is_empty():
		return
	var i := _pos.size() - 1
	while i >= 0:
		_life[i] -= delta
		if _life[i] <= 0.0:
			_remove(i)
		else:
			_vel[i] = _vel[i] + Vector2(0, _gravity[i] * delta)
			_pos[i] = _pos[i] + _vel[i] * delta
		i -= 1
	queue_redraw()

func _draw() -> void:
	for i in _pos.size():
		var c: Color = _color[i]
		var t := _life[i] / _max_life[i]
		if t < 0.3:
			c.a *= t / 0.3
		var s := float(_size[i])
		draw_rect(Rect2(roundf(_pos[i].x), roundf(_pos[i].y), s, s), c)
