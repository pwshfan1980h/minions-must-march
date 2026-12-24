class_name Wipe
extends CanvasLayer

# The scene change: a coffin-shaped iris closes on the old screen and opens on
# the new one. With reduced motion it is a plain, quick fade.

const Settings := preload("res://scripts/core/settings.gd")
const SHADER := preload("res://scripts/ui/wipe.gdshader")
const SECONDS := 0.42

var _rect: ColorRect

func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.size = Vector2(640, 360)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	_rect.material = mat
	add_child(_rect)

func _set_open(v: float) -> void:
	(_rect.material as ShaderMaterial).set_shader_parameter("open", v)

func _run(from: float, to: float) -> Tween:
	(_rect.material as ShaderMaterial).set_shader_parameter("plain", bool(Settings.access["reduced_motion"]))
	_set_open(from)
	var t := create_tween()
	t.tween_method(_set_open, from, to, SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN if to < from else Tween.EASE_OUT)
	return t

static func open(host: Node) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var w := Wipe.new()
	host.add_child(w)
	w._run(0.0, 1.0).tween_callback(w.queue_free)

static func close_to(host: Node, scene: String) -> void:
	var tree := host.get_tree()
	tree.paused = false
	if DisplayServer.get_name() == "headless":
		tree.change_scene_to_file(scene)
		return
	var w := Wipe.new()
	host.add_child(w)
	w._rect.mouse_filter = Control.MOUSE_FILTER_STOP
	w._run(1.0, 0.0).tween_callback(func() -> void: tree.change_scene_to_file(scene))
