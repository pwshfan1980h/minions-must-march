extends SceneTree

# Renders whole chambers, edge to edge, to PNG: the quickest way to judge a
# level's shape and look. Needs a window (xvfb-run works).
#
#   MMM_LEVELS=1,2,3 MMM_AT=20 MMM_OUT=tmp/levels godot --path . -s scripts/tools/render_levels.gd
#
# MMM_AT plays that many seconds of the scripted solution first.
# MMM_THUMBS=1 writes the small previews used by the campaign map instead.

const LevelState := preload("res://scripts/core/level_state.gd")
const Progress := preload("res://scripts/core/progress.gd")
const LEVEL_SCENE := preload("res://scenes/LevelController.tscn")
const Solutions := preload("res://tests/solutions.gd")
const THUMB := Vector2i(96, 48)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Progress.persist = false
	var thumbs := OS.get_environment("MMM_THUMBS") == "1"
	var out := OS.get_environment("MMM_OUT")
	if out.is_empty():
		out = "res://assets/art/thumbs" if thumbs else "res://tmp/levels"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var wanted := OS.get_environment("MMM_LEVELS").split(",", false)
	var seconds := OS.get_environment("MMM_AT").to_float()
	for n in LevelState.LEVELS.keys():
		if not wanted.is_empty() and str(n) not in wanted:
			continue
		LevelState.goto(n)
		var vp := SubViewport.new()
		vp.size = Vector2i(int(LevelState.config()["width"]), LevelState.HEIGHT)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		root.add_child(vp)
		var cam := Camera2D.new()
		cam.position = Vector2(vp.size) * 0.5
		vp.add_child(cam)
		var level := LEVEL_SCENE.instantiate()
		vp.add_child(level)
		cam.make_current()
		var mr: Node = level.minion_root
		mr.set_process(false)
		var plan: Array = (Solutions.STEPS.get(n, []) as Array).duplicate(true)
		for i in int(seconds * 30.0):
			if level.finished:
				break
			mr.sim_tick()
			Solutions.advance(mr, plan)
		mr.queue_redraw()
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		if thumbs:
			# Crop around the action, then shrink by averaging.
			var h := mini(img.get_height(), int(img.get_width() * THUMB.y / float(THUMB.x)))
			img = img.get_region(Rect2i(0, img.get_height() - h, int(h * THUMB.x / float(THUMB.y)), h))
			img.resize(THUMB.x, THUMB.y, Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGB8)
		img.save_png("%s/level_%02d.png" % [out, n])
		vp.queue_free()
		await process_frame
	quit()
