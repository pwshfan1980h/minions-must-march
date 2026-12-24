extends Node2D

# The road home: every place as a stretch of trail, every chamber as a lit
# window onto it. Pages turn by place; locked places show what opens them.

const LevelState := preload("res://scripts/core/level_state.gd")
const Progress := preload("res://scripts/core/progress.gd")
const Pal := preload("res://scripts/art/palette.gd")
const PixelFont := preload("res://scripts/art/pixel_font.gd")
const SpriteAtlas := preload("res://scripts/art/sprite_atlas.gd")
const Background := preload("res://scripts/terrain/background.gd")
const Kit := preload("res://scripts/ui/ui_kit.gd")
const Music := preload("res://scripts/audio/music.gd")
const SfxPlayer := preload("res://scripts/audio/sfx_player.gd")
const Wipe := preload("res://scripts/ui/wipe.gd")

const SCREEN := Vector2(640, 360)
const CARD := Vector2(132, 104)

var _region := 0
var _back: Node2D
var _canvas: Control
var _sfx: Node
var _thumbs := {}
var _buttons: Array[Dictionary] = []
var _mouse := Vector2(-100, -100)
var _time := 0.0
var _hot := ""
var _leaving := false
var _slide := 0.0

func _ready() -> void:
	_region = LevelState.region_of(LevelState.current_level if Progress.is_unlocked(LevelState.current_level) else Progress.last_level())
	for n in LevelState.LEVELS:
		var path := "res://assets/art/thumbs/level_%02d.png" % n
		if ResourceLoader.exists(path):
			_thumbs[n] = load(path)
	var ui := CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	_canvas = Control.new()
	_canvas.size = SCREEN
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ui.add_child(_canvas)
	_canvas.draw.connect(_draw_map)
	_canvas.gui_input.connect(_on_gui_input)
	_sfx = SfxPlayer.new()
	add_child(_sfx)
	_show_region(_region, 0)
	Music.get_player(self).play_track("title")
	Music.get_player(self).set_dim(false)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Wipe.open(self)

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _show_region(region: int, turn: int) -> void:
	_region = clampi(region, 0, LevelState.REGIONS.size() - 1)
	_slide = float(turn)
	if _back != null:
		_back.queue_free()
	_back = Background.new()
	add_child(_back)
	move_child(_back, 0)
	_back.setup(LevelState.REGIONS[_region]["biome"], 2000)
	_back.scroll = 120.0

func _process(delta: float) -> void:
	_time += delta
	_slide = move_toward(_slide, 0.0, delta * 5.0)
	_back.scroll += delta * 5.0
	_canvas.queue_redraw()

func _add(r: Rect2, id: String, action: Callable) -> bool:
	_buttons.append({"rect": r, "action": action, "text": id})
	return r.has_point(_mouse)

func _draw_map() -> void:
	var ci := _canvas
	_buttons.clear()
	ci.draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0.02, 0.015, 0.035, 0.42))
	ci.draw_rect(Rect2(0, 320, SCREEN.x, 40), Pal.UI_BG)
	var region: Dictionary = LevelState.REGIONS[_region]
	var accent: Color = Pal.biome(region["biome"])["accent"]
	var open := Progress.region_unlocked(_region)
	ci.draw_rect(Rect2(0, 320, SCREEN.x, 1), accent.darkened(0.45))
	PixelFont.draw_text_centered(ci, 320, 22, region["name"], accent, 3, Pal.INK)
	PixelFont.draw_text_centered(ci, 320, 50, region["line"] if open else "CLEAR %d CHAMBERS IN %s TO OPEN THE WAY" % [LevelState.UNLOCK_CLEARS, LevelState.REGIONS[_region - 1]["name"]], Pal.UI_TEXT, 1, Pal.INK)
	var levels := LevelState.levels_in(_region)
	var gap := 14.0
	var total := levels.size() * CARD.x + (levels.size() - 1) * gap
	var x0 := roundf(320 - total * 0.5 + _slide * 90.0)
	# The trail that strings the chambers together.
	for x in range(0, 640, 7):
		ci.draw_rect(Rect2(x, 168 + roundf(sin((x + _region * 640) * 0.02) * 5.0), 4, 2), Color(accent, 0.35 if open else 0.15))
	for i in levels.size():
		_draw_card(ci, levels[i], Vector2(x0 + i * (CARD.x + gap), 112 + (6 if i % 2 else -6)), open, accent)
	if _region > 0:
		_arrow(ci, Rect2(6, 150, 22, 36), -1)
	if _region < LevelState.REGIONS.size() - 1:
		_arrow(ci, Rect2(612, 150, 22, 36), 1)
	_draw_road(ci)
	var back := Rect2(12, 332, 70, 18)
	Kit.button(ci, back, "BACK", _add(back, "back", _go_title))
	Kit.star(ci, Vector2(566, 337), true)
	PixelFont.draw_text(ci, Vector2(577, 337), "%d/%d" % [Progress.total_stars(), LevelState.count() * 3], Pal.GOLD, 1, Pal.INK)
	var hot := ""
	for b in _buttons:
		if (b["rect"] as Rect2).has_point(_mouse):
			hot = b["text"]
	if hot != _hot and not hot.is_empty():
		_sfx.play("ui_hover")
	_hot = hot
	if _mouse.x > -50 and DisplayServer.get_name() != "headless":
		Kit.cursor(ci, _mouse)

func _draw_card(ci: CanvasItem, n: int, at: Vector2, open: bool, accent: Color) -> void:
	var cfg: Dictionary = LevelState.LEVELS[n]
	var r := Rect2(at, CARD)
	var hot := open and r.has_point(_mouse)
	if hot:
		r.position.y -= 3
	Kit.panel(ci, r, Pal.UI_PANEL_LIGHT if hot else Pal.UI_PANEL, Pal.GOLD if hot else (accent.darkened(0.35) if open else Pal.UI_EDGE.darkened(0.3)))
	var pic := Rect2(r.position + Vector2(4, 4), Vector2(124, 62))
	if _thumbs.has(n):
		ci.draw_texture_rect(_thumbs[n], pic, false, (Color.WHITE if Progress.is_cleared(n) or hot else Color(0.72, 0.72, 0.78)) if open else Color(0.16, 0.15, 0.20))
	ci.draw_rect(pic, Pal.INK, false, 1.0)
	if not open:
		# A padlock.
		var c := pic.get_center().floor()
		ci.draw_rect(Rect2(c + Vector2(-6, -2), Vector2(13, 10)), Pal.UI_DIM)
		ci.draw_rect(Rect2(c + Vector2(-4, -8), Vector2(9, 7)), Pal.UI_DIM, false, 2.0)
		ci.draw_rect(Rect2(c + Vector2(0, 2), Vector2(1, 3)), Pal.INK)
	var words := PixelFont.wrap(String(cfg["name"]).to_upper(), 124)
	PixelFont.draw_text(ci, r.position + Vector2(5, 70), words[0], Pal.GOLD if hot else (Pal.UI_TEXT if open else Pal.UI_DIM))
	if words.size() > 1:
		PixelFont.draw_text(ci, r.position + Vector2(5, 79), words[1], Pal.GOLD if hot else (Pal.UI_TEXT if open else Pal.UI_DIM))
	PixelFont.draw_text(ci, r.position + Vector2(5, 92), str(n), accent if open else Pal.UI_DIM)
	if open:
		Kit.stars(ci, Vector2(r.end.x - 31, r.position.y + 91), Progress.stars(n))
		if Progress.is_cleared(n):
			PixelFont.draw_text(ci, r.position + Vector2(24, 92), "%d/%d" % [Progress.best(n), int(cfg["minions"])], Pal.MINT)
		_add(Rect2(at, CARD), "level%d" % n, func() -> void: _play(n))
	if n == Progress.last_level() and open:
		SpriteAtlas.draw(ci, "walk", int(_time * 17.0), Vector2(r.get_center().x, r.position.y - 1), 1.0)

func _arrow(ci: CanvasItem, r: Rect2, dir: int) -> void:
	var hot := _add(r, "turn%d" % dir, func() -> void: _show_region(_region + dir, dir))
	Kit.panel(ci, r, Pal.UI_PANEL_LIGHT if hot else Pal.UI_PANEL, Pal.GOLD if hot else Pal.UI_EDGE)
	var c := r.get_center().floor()
	for k in 7:
		ci.draw_rect(Rect2(c.x + (3 - k if dir > 0 else k - 3), c.y - k, 2, k * 2 + 1), Pal.GOLD if hot else Pal.UI_TEXT)

func _draw_road(ci: CanvasItem) -> void:
	# Six lanterns, one per place, lit as they open.
	var y := 262.0
	var span := 74.0
	var x0 := 320 - span * 2.5
	ci.draw_rect(Rect2(x0, y + 8, span * 5, 1), Color(Pal.UI_DIM, 0.6))
	for i in LevelState.REGIONS.size():
		var c := Vector2(x0 + i * span, y + 8)
		var open := Progress.region_unlocked(i)
		var col: Color = Pal.biome(LevelState.REGIONS[i]["biome"])["accent"] if open else Pal.UI_EDGE
		var r := Rect2(c - Vector2(30, 14), Vector2(60, 44))
		var hot := _add(r, "place%d" % i, func() -> void: _show_region(i, signi(i - _region)))
		if open:
			ci.draw_circle(c, 13.0 + sin(_time * 2.0 + i) * 1.0, Color(col, 0.10))
			ci.draw_circle(c, 8.0, Color(col, 0.16))
		var s := 5 if i == _region else 3
		ci.draw_rect(Rect2(c - Vector2(s, s), Vector2(s, s) * 2.0 + Vector2.ONE), Pal.INK)
		ci.draw_rect(Rect2(c - Vector2(s - 1, s - 1), Vector2(s - 1, s - 1) * 2.0 + Vector2.ONE), Color.WHITE if hot else col)
		var stars := 0
		for n in LevelState.levels_in(i):
			stars += Progress.stars(n)
		var label := "%d/%d" % [stars, LevelState.levels_in(i).size() * 3] if open else "LOCKED"
		PixelFont.draw_text_centered(ci, c.x + 0.5, c.y + 13, label, Pal.GOLD if stars > 0 else Pal.UI_DIM, 1, Pal.INK)

func _play(n: int) -> void:
	if _leaving:
		return
	_leaving = true
	LevelState.goto(n)
	Wipe.close_to(self, "res://scenes/GameRoot.tscn")

func _go_title() -> void:
	if not _leaving:
		_leaving = true
		Wipe.close_to(self, "res://scenes/TitleScreen.tscn")

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
	elif event is InputEventMouseButton and event.pressed:
		_mouse = event.position
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				for b in _buttons:
					if (b["rect"] as Rect2).has_point(_mouse):
						_sfx.play("ui_click")
						(b["action"] as Callable).call()
						return
			MOUSE_BUTTON_WHEEL_DOWN: _turn(1)
			MOUSE_BUTTON_WHEEL_UP: _turn(-1)

func _turn(step: int) -> void:
	var to := clampi(_region + step, 0, LevelState.REGIONS.size() - 1)
	if to != _region:
		_sfx.play("ui_hover")
		_show_region(to, step)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	match (event as InputEventKey).keycode:
		KEY_LEFT, KEY_A: _turn(-1)
		KEY_RIGHT, KEY_D: _turn(1)
		KEY_ESCAPE: _go_title()
		KEY_1, KEY_2, KEY_3, KEY_4:
			var levels := LevelState.levels_in(_region)
			var i := int((event as InputEventKey).keycode) - KEY_1
			if i < levels.size() and Progress.region_unlocked(_region):
				_play(levels[i])
