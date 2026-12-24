extends Node2D

# The title: no words but the menu. A crowd of skeletons marches a hilltop
# under the big moon while the road home scrolls past behind them, place by
# place, from the crypt to the village.

const LevelState := preload("res://scripts/core/level_state.gd")
const Progress := preload("res://scripts/core/progress.gd")
const Settings := preload("res://scripts/core/settings.gd")
const Pal := preload("res://scripts/art/palette.gd")
const Props := preload("res://scripts/art/prop_sheet.gd")
const PixelFont := preload("res://scripts/art/pixel_font.gd")
const SpriteAtlas := preload("res://scripts/art/sprite_atlas.gd")
const Background := preload("res://scripts/terrain/background.gd")
const HazardPool := preload("res://scripts/terrain/hazard_pool.gd")
const Kit := preload("res://scripts/ui/ui_kit.gd")
const Music := preload("res://scripts/audio/music.gd")
const SfxPlayer := preload("res://scripts/audio/sfx_player.gd")
const Wipe := preload("res://scripts/ui/wipe.gd")

const SCREEN := Vector2(640, 360)
const PLACE_SECONDS := 13.0
const FADE_SECONDS := 2.2
const WALK := 17.0
const ORDER := ["hallow", "crypt", "forest", "grotto", "foundry", "frost"]
const SCENERY := {
	"hallow": ["lamp_post", "headstone", "cross", "pumpkin", "fence", "bench"], "crypt": ["candelabra", "urn", "sarcophagus", "skullpile"],
	"forest": ["lantern_post", "stump", "root_arch", "reeds"], "grotto": ["glowcap_big", "crystal", "glowcap_pink", "glowcap_small"],
	"foundry": ["brazier", "barrel", "anvil", "gauge"], "frost": ["pine", "frozen_lantern", "snowskull", "ice_crystal"],
}

var _back: Node2D
var _front: Node2D
var _next_back: Node2D
var _ground: Node2D
var _ui: CanvasLayer
var _canvas: Control
var _sfx: Node
var _tiles := {}
var _time := 0.0
var _place := 0
var _place_time := 0.0
var _marchers: Array[Dictionary] = []
var _buttons: Array[Dictionary] = []
var _page := "main"   # main | options | confirm
var _hot := ""
var _focus := -1
var _mouse := Vector2(-100, -100)
var _leaving := false

func _ready() -> void:
	Settings.ensure()
	if Progress.has_any():
		_place = maxi(0, ORDER.find(LevelState.REGIONS[LevelState.region_of(Progress.last_level())]["biome"]))
	for id in ORDER:
		_tiles[id] = load("res://assets/art/tiles_%s.png" % id)
	_back = _make_backdrop(ORDER[_place])
	_ground = Node2D.new()
	_ground.z_index = 5
	add_child(_ground)
	_ground.draw.connect(_draw_ground)
	_seed_marchers()
	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)
	_canvas = Control.new()
	_canvas.size = SCREEN
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ui.add_child(_canvas)
	_canvas.draw.connect(_draw_ui)
	_canvas.gui_input.connect(_on_gui_input)
	_sfx = SfxPlayer.new()
	add_child(_sfx)
	_sfx.set_place(ORDER[_place])
	Music.get_player(self).play_track("title")
	Music.get_player(self).set_dim(false)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Wipe.open(self)

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _make_backdrop(place: String) -> Node2D:
	var b := Background.new()
	add_child(b)
	b.setup(place, 4000)
	b.scroll = _time * WALK
	return b

func _seed_marchers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 13:
		var anim := "walk"
		if i == 4:
			anim = "dance"
		elif i == 9:
			anim = "float"
		_marchers.append({"x": 60.0 + i * 41.0 + rng.randf_range(-9, 9), "phase": rng.randi_range(0, 9), "anim": anim,
			"carry": ["", "", "lantern", "", "", "", "pick", "", "", "", "", "lantern", ""][i]})

func _process(delta: float) -> void:
	_time += delta
	_place_time += delta
	var scroll := _time * WALK
	_back.scroll = scroll
	if _next_back != null:
		_next_back.scroll = scroll
		_next_back.modulate.a = clampf((_place_time - PLACE_SECONDS) / FADE_SECONDS, 0.0, 1.0)
		if _place_time >= PLACE_SECONDS + FADE_SECONDS:
			_back.queue_free()
			_back = _next_back
			_next_back = null
			_place = (_place + 1) % ORDER.size()
			_place_time = 0.0
	elif _place_time >= PLACE_SECONDS:
		_next_back = _make_backdrop(ORDER[(_place + 1) % ORDER.size()])
		_next_back.modulate.a = 0.0
		move_child(_next_back, _back.get_index() + 1)
	_ground.queue_redraw()
	_canvas.queue_redraw()

func _blend() -> float:
	return clampf((_place_time - PLACE_SECONDS) / FADE_SECONDS, 0.0, 1.0) if _next_back != null else 0.0

# ---------------------------------------------------------------- the road --

func _hill(wx: float) -> float:
	return 292.0 + sin(wx * 0.011) * 9.0 + sin(wx * 0.027 + 1.0) * 4.0

func _place_at(sx: float) -> String:
	# The new ground arrives from the right as the sky cross-fades.
	var edge := SCREEN.x * (1.0 - smoothstep(0.0, 1.0, _blend()) * 1.15)
	return ORDER[(_place + 1) % ORDER.size()] if _next_back != null and sx > edge else ORDER[_place]

func _draw_ground() -> void:
	var ci := _ground
	var scroll := roundf(_time * WALK)
	# Scenery on the near slope, behind the marchers.
	var step := 74
	var first := int(scroll / step) - 1
	for k in range(first, first + 12):
		var wx := float(k * step + (k * 37) % 29)
		var sx := wx - scroll
		var kit: Array = SCENERY[_place_at(sx)]
		var prop: String = kit[posmod(k * 7 + 3, kit.size())]
		var info: Dictionary = Props.PROPS[prop]
		var r: Rect2 = info["rect"]
		var foot := roundf(_hill(wx)) + 2
		ci.draw_texture_rect_region(Props.TEXTURE, Rect2(roundf(sx - r.size.x * 0.5), foot - r.size.y, r.size.x, r.size.y), r)
		if info.has("light"):
			var l: Array = info["light"]
			for ring in 4:
				var rad: float = float(l[2]) * (0.16 + ring * 0.13)
				ci.draw_circle(Vector2(sx + int(l[0]), foot + int(l[1])), rad, Color(l[3], 0.075))
	for m in _marchers:
		var sx: float = m["x"] + sin(_time * 0.3 + m["phase"]) * 5.0
		var wx := sx + scroll
		var y := roundf(_hill(wx)) + 1
		var anim: String = m["anim"]
		var frame := int(_time * WALK) + int(m["phase"])
		if anim == "float":
			y -= 40.0 + sin(_time * 0.9) * 9.0
			frame = SpriteAtlas.frame_at_time("float", _time)
		elif anim == "dance":
			frame = SpriteAtlas.frame_at_time("dance", _time)
		SpriteAtlas.draw(ci, anim, frame, Vector2(roundf(sx), y), 1.0)
		if m["carry"] == "lantern":
			var at := Vector2(roundf(sx) + 7, y - 13 + frame % 2)
			for ring in 4:
				ci.draw_circle(at + Vector2(1, 2), 7.0 + ring * 7.0, Color(1.0, 0.76, 0.36, 0.07))
			ci.draw_rect(Rect2(at + Vector2(-1, -1), Vector2(4, 6)), Pal.OUTLINE)
			ci.draw_rect(Rect2(at, Vector2(2, 4)), Pal.EMBER_HOT)
		elif m["carry"] == "pick":
			ci.draw_line(Vector2(sx - 6, y - 4), Vector2(sx + 2, y - 15), Color("a0703c"), 1.0)
			ci.draw_line(Vector2(sx - 1, y - 18), Vector2(sx + 5, y - 13), Color("c8d4e0"), 1.0)
	# The ground itself, column by column, from the real terrain tiles.
	for sx in range(0, 640, 2):
		var wx := sx + scroll
		var top := roundf(_hill(wx))
		var tex: Texture2D = _tiles[_place_at(sx)]
		var u := fposmod(wx, 64.0)
		ci.draw_texture_rect_region(tex, Rect2(sx, top, 2, 360 - top), Rect2(64 + u, 0, 2, minf(64, 360 - top)), Color(0.62, 0.62, 0.70))
		ci.draw_rect(Rect2(sx, top + 14, 2, 360 - top), Color(0.02, 0.015, 0.03, 0.55))
		ci.draw_rect(Rect2(sx, top + 30, 2, 360 - top), Color(0.02, 0.015, 0.03, 0.6))
		ci.draw_texture_rect_region(tex, Rect2(sx, top - 4, 2, 16), Rect2(256 + u, 0, 2, 16))

# ---------------------------------------------------------------- the menu --

func _rows() -> Array:
	match _page:
		"options":
			var on := func(key: String) -> String: return "ON" if bool(Settings.access[key]) else "OFF"
			return [
				["MUSIC: %s" % Settings.volume_name("music_db"), func() -> void: Settings.cycle_volume("music_db"); SfxPlayer.apply_mix()],
				["SOUND: %s" % Settings.volume_name("sfx_db"), func() -> void: Settings.cycle_volume("sfx_db"); SfxPlayer.apply_mix()],
				["FULL SCREEN: %s" % ("ON" if _is_full() else "OFF"), _toggle_full],
				["REDUCED MOTION: %s" % on.call("reduced_motion"), func() -> void: Settings.toggle_access("reduced_motion")],
				["HIGH CONTRAST: %s" % on.call("high_contrast"), func() -> void: Settings.toggle_access("high_contrast")],
				["SOUND CAPTIONS: %s" % on.call("sound_captions"), func() -> void: Settings.toggle_access("sound_captions")],
				["BACK", func() -> void: _page = "main"; _focus = -1],
			]
	var rows := []
	if Progress.has_any():
		rows.append(["CONTINUE", func() -> void: _start(Progress.last_level())])
		rows.append(["MAP", func() -> void: _leave("res://scenes/MapScreen.tscn")])
	else:
		rows.append(["START", func() -> void: _start(1)])
	rows.append(["OPTIONS", func() -> void: _page = "options"; _focus = -1])
	if not OS.has_feature("web"):
		rows.append(["QUIT", func() -> void: get_tree().quit()])
	return rows

func _is_full() -> bool:
	return DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN

func _toggle_full() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if _is_full() else DisplayServer.WINDOW_MODE_FULLSCREEN)

func _start(level: int) -> void:
	LevelState.goto(level)
	_leave("res://scenes/GameRoot.tscn")

func _leave(scene: String) -> void:
	if _leaving:
		return
	_leaving = true
	Wipe.close_to(self, scene)

func _draw_ui() -> void:
	var ci := _canvas
	_buttons.clear()
	# Vignette: keeps the eye on the road.
	for k in 5:
		ci.draw_rect(Rect2(0, 0, SCREEN.x, 26 - k * 5), Color(0, 0, 0, 0.09))
		ci.draw_rect(Rect2(0, SCREEN.y - 26 + k * 5, SCREEN.x, 26 - k * 5), Color(0, 0, 0, 0.12))
		ci.draw_rect(Rect2(0, 0, 30 - k * 6, SCREEN.y), Color(0, 0, 0, 0.07))
		ci.draw_rect(Rect2(SCREEN.x - 30 + k * 6, 0, 30 - k * 6, SCREEN.y), Color(0, 0, 0, 0.07))
	var rows := _rows()
	var w := 150.0 if _page == "options" else 104.0
	var h := 20.0
	var y := 176.0 - rows.size() * 12.0
	for i in rows.size():
		var r := Rect2(SCREEN.x * 0.5 - w * 0.5, roundf(y + i * 25.0), w, h)
		var hot := r.has_point(_mouse) or i == _focus
		ci.draw_rect(r.grow(1), Color(Pal.INK, 0.85))
		ci.draw_rect(r, Color(Pal.UI_PANEL_LIGHT if hot else Pal.UI_PANEL, 0.9))
		ci.draw_rect(r, Pal.GOLD if hot else Pal.UI_EDGE, false, 1.0)
		PixelFont.draw_text_centered(ci, SCREEN.x * 0.5 + 0.5, r.position.y + 7, rows[i][0], Pal.GOLD if hot else Pal.UI_TEXT, 1, Pal.INK)
		if hot and _page == "main":
			# Two escorts for the chosen item.
			SpriteAtlas.draw(ci, "dance", SpriteAtlas.frame_at_time("dance", _time), Vector2(r.position.x - 14, r.end.y), 1.0)
			SpriteAtlas.draw(ci, "dance", SpriteAtlas.frame_at_time("dance", _time) + 4, Vector2(r.end.x + 14, r.end.y), -1.0)
		_buttons.append({"rect": r, "action": rows[i][1], "text": rows[i][0]})
	var hot_now := ""
	for b in _buttons:
		if (b["rect"] as Rect2).has_point(_mouse):
			hot_now = b["text"]
	if hot_now != _hot and not hot_now.is_empty():
		_sfx.play("ui_hover")
	_hot = hot_now
	if _mouse.x > -50 and DisplayServer.get_name() != "headless":
		Kit.cursor(ci, _mouse)

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		_focus = -1
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse = event.position
		for b in _buttons:
			if (b["rect"] as Rect2).has_point(_mouse):
				_press(b)
				return

func _press(b: Dictionary) -> void:
	_sfx.play("ui_click")
	(b["action"] as Callable).call()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match (event as InputEventKey).keycode:
		KEY_DOWN, KEY_TAB: _move_focus(1)
		KEY_UP: _move_focus(-1)
		KEY_ENTER, KEY_SPACE, KEY_KP_ENTER:
			_press(_buttons[maxi(0, _focus)])
		KEY_ESCAPE:
			_page = "main"

func _move_focus(step: int) -> void:
	_focus = posmod(_focus + step, _buttons.size()) if _focus >= 0 else (0 if step > 0 else _buttons.size() - 1)
	_sfx.play("ui_hover")
