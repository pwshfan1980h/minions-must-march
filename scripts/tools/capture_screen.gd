extends SceneTree

# Screenshots of the screens around the game, for docs and review.
#   MMM_SCREEN=title|options|map|menu|win|lose|play  MMM_LEVEL=n  MMM_OUT=file.png  MMM_WAIT=seconds
#   MMM_FRESH=1 pretends there is no save. MMM_REGION=n picks the map page.

const LevelState := preload("res://scripts/core/level_state.gd")
const Progress := preload("res://scripts/core/progress.gd")
const Settings := preload("res://scripts/core/settings.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Progress.persist = false
	Settings.persist = false
	var which := OS.get_environment("MMM_SCREEN")
	LevelState.goto(maxi(1, OS.get_environment("MMM_LEVEL").to_int()))
	if OS.get_environment("MMM_FRESH") != "1":
		for n in range(1, 11):
			if n != 6:
				Progress.record(n, int(LevelState.LEVELS[n]["minions"]) - n % 3 * 2, 1 + n % 3)
	var path: String = {"title": "TitleScreen", "options": "TitleScreen", "map": "MapScreen"}.get(which, "GameRoot")
	var scene: Node = load("res://scenes/%s.tscn" % path).instantiate()
	root.add_child(scene)
	await process_frame
	match which:
		"options": scene._page = "options"
		"map":
			if not OS.get_environment("MMM_REGION").is_empty():
				scene._show_region(OS.get_environment("MMM_REGION").to_int(), 0)
		"menu": scene.get_node("GameUI")._open_menu()
		"win", "lose":
			var n: int = LevelState.config()["minions"]
			scene.get_node("GameUI").show_level_finished(which == "win", {"rescued": n - 2 if which == "win" else 3, "total": n, "required": 6, "stars": 2, "level_number": 1})
	await create_timer(maxf(0.8, OS.get_environment("MMM_WAIT").to_float())).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(OS.get_environment("MMM_OUT"))
	quit()
