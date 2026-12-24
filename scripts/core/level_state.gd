class_name LevelState
extends Node

# Which chamber is being played, and the shape of the campaign around it. The
# chambers themselves live in scripts/levels/campaign.gd.
#
# World units are logical pixels (the game renders at 640x360; the playfield is
# the top 320 rows).
#
# Implemented as a class with static state so it works both in the normal game
# flow and when scripts run via `godot -s` (tests and tools).

const Campaign := preload("res://scripts/levels/campaign.gd")

const HEIGHT := 320
const HAZARD_Y := 298
const PER_REGION := 4
const UNLOCK_CLEARS := 3   # chambers to clear before the next region opens

const LEVELS := Campaign.LEVELS

# The road home, in walking order.
const REGIONS := [
	{"biome": "crypt", "name": "THE OLD CRYPT", "line": "SOMEBODY LEFT THE LIDS OPEN."},
	{"biome": "forest", "name": "BLACKWATER WOOD", "line": "THE WATER IS DEEPER THAN IT LOOKS."},
	{"biome": "grotto", "name": "GLOAMCAP GROTTO", "line": "DON'T EAT ANYTHING THAT GLOWS."},
	{"biome": "foundry", "name": "EMBER FOUNDRY", "line": "THE NIGHT SHIFT NEVER ENDED."},
	{"biome": "frost", "name": "FROSTBOUND PASS", "line": "COLD ENOUGH TO CHILL A BONE."},
	{"biome": "hallow", "name": "HALLOWMERE", "line": "ALMOST HOME."},
]

static var current_level := 1

static func config() -> Dictionary:
	return LEVELS.get(current_level, LEVELS[1])

static func all_levels() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var keys := LEVELS.keys()
	keys.sort()
	for n in keys:
		var cfg: Dictionary = LEVELS[n].duplicate()
		cfg["number"] = n
		rows.append(cfg)
	return rows

static func count() -> int:
	return LEVELS.size()

static func region_of(level: int) -> int:
	return clampi((level - 1) / PER_REGION, 0, REGIONS.size() - 1)

static func levels_in(region: int) -> Array[int]:
	var out: Array[int] = []
	for n in range(region * PER_REGION + 1, (region + 1) * PER_REGION + 1):
		if LEVELS.has(n):
			out.append(n)
	return out

# One star for the quota, three for the best known result, two for halfway.
static func star_goals(cfg: Dictionary) -> Array[int]:
	var quota := int(cfg.get("rescue_required", 1))
	var best := maxi(quota, int(cfg.get("par", cfg.get("minions", quota))))
	return [quota, ceili((quota + best) * 0.5), best]

static func stars_for(cfg: Dictionary, rescued: int) -> int:
	var n := 0
	for goal in star_goals(cfg):
		if rescued >= goal:
			n += 1
	return n

static func has_next_level() -> bool:
	return LEVELS.has(current_level + 1)

static func advance() -> bool:
	if has_next_level():
		current_level += 1
		return true
	return false

static func reset() -> void:
	current_level = 1

static func goto(n: int) -> void:
	if LEVELS.has(n):
		current_level = n
