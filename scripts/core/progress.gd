class_name Progress
extends RefCounted

# The player's save: best rescue count and stars per chamber, plus which
# chamber to resume. The remade campaign keeps its own section, so results
# from the older 12-chamber campaign are left untouched in the file.

const PATH := "user://progress.cfg"
const SECTION := "long_march"
const LevelState := preload("res://scripts/core/level_state.gd")

# Headless test runs turn this off so they never touch the player's save.
static var persist := true
static var _cache := {}
static var _loaded := false

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_cache = {"levels": {}, "last": 1}
	if not persist:
		return
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		_cache["levels"] = cfg.get_value(SECTION, "levels", {})
		_cache["last"] = int(cfg.get_value(SECTION, "last", 1))

static func _save() -> void:
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.set_value(SECTION, "levels", _cache["levels"])
	cfg.set_value(SECTION, "last", _cache["last"])
	cfg.save(PATH)

static func record(level: int, rescued: int, stars: int) -> void:
	_load()
	var old: Dictionary = _cache["levels"].get(level, {})
	_cache["levels"][level] = {"best": maxi(int(old.get("best", 0)), rescued), "stars": maxi(int(old.get("stars", 0)), stars)}
	_cache["last"] = mini(level + 1, LevelState.count())
	_save()

static func remember(level: int) -> void:
	_load()
	_cache["last"] = level
	_save()

static func last_level() -> int:
	_load()
	return clampi(int(_cache["last"]), 1, LevelState.count())

static func is_cleared(level: int) -> bool:
	_load()
	return _cache["levels"].has(level)

static func stars(level: int) -> int:
	_load()
	return int((_cache["levels"].get(level, {}) as Dictionary).get("stars", 0))

static func best(level: int) -> int:
	_load()
	return int((_cache["levels"].get(level, {}) as Dictionary).get("best", 0))

static func total_stars() -> int:
	_load()
	var n := 0
	for k in _cache["levels"]:
		n += int((_cache["levels"][k] as Dictionary).get("stars", 0))
	return n

static func has_any() -> bool:
	_load()
	return not (_cache["levels"] as Dictionary).is_empty()

# Inside an open region any chamber can be tried, so nobody gets stuck on one
# puzzle. The next region opens once most of the current one is cleared.
static func region_unlocked(region: int) -> bool:
	if region <= 0:
		return true
	return region_unlocked(region - 1) and cleared_in(region - 1) >= LevelState.UNLOCK_CLEARS

static func cleared_in(region: int) -> int:
	var n := 0
	for level in LevelState.levels_in(region):
		if is_cleared(level):
			n += 1
	return n

static func is_unlocked(level: int) -> bool:
	return region_unlocked(LevelState.region_of(level))
