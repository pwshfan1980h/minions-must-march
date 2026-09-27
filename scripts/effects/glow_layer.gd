extends Node2D

# Additive light pools for torches, the exit, the hatch and the hazard. Every
# sibling that exposes a `lights` array contributes; each light is a soft
# radial sprite blended with ADD so the pixel art underneath warms up.

var sources: Array = []
var _texture: GradientTexture2D
var _time := 0.0
var _reduced_motion := false

func _ready() -> void:
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.35))
	_texture = GradientTexture2D.new()
	_texture.gradient = g
	_texture.fill = GradientTexture2D.FILL_RADIAL
	_texture.fill_from = Vector2(0.5, 0.5)
	_texture.fill_to = Vector2(1.0, 0.5)
	_texture.width = 64
	_texture.height = 64

func set_accessibility_settings(settings: Dictionary) -> void:
	_reduced_motion = bool(settings.get("reduced_motion", false))

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _draw() -> void:
	for s in sources:
		if not is_instance_valid(s):
			continue
		for l in s.get("lights"):
			var r: float = l["radius"]
			var strength: float = l.get("strength", 0.55)
			if l.get("flicker", false) and not _reduced_motion:
				var p: Vector2 = l["pos"]
				strength *= 0.85 + 0.15 * sin(_time * 11.0 + p.x) * sin(_time * 7.3 + p.y)
				r *= 0.96 + 0.04 * sin(_time * 5.0 + p.x)
			var c: Color = l["color"]
			c.a = strength * 0.5
			var pos: Vector2 = l["pos"]
			draw_texture_rect(_texture, Rect2(pos - Vector2(r, r), Vector2(r, r) * 2.0), false, c)
