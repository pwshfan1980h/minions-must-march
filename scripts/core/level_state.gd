class_name LevelState
extends Node

# Per-level configuration: the source of truth for terrain shapes, hazard,
# spawn hatch, exit, skill charges and rescue threshold.
#
# World units are logical pixels (the game renders at 640x360; the playfield is
# the top 320 rows). Terrain is a list of shapes rasterised into a destructible
# bitmap:
#   ["rect", x, y, w, h, material]      material: stone | steel | crumble
#   ["pillar", x, top]                   a decorative 14px support down into the hazard
# Steel cannot be dug. Crumble collapses a few seconds after first weight.
#
# Movement numbers the levels are built around (see skeleton.gd):
#   step up <= 5px, safe fall <= 72px, a builder's 12 bricks rise 24px over ~50px.
#
# Implemented as a class with static state so it works both as an autoload (in
# the normal game flow) and when scripts run via `godot -s` (smoke tests).

const HEIGHT := 320
const HAZARD_Y := 298

const LEVELS := {
	1: {
		"name": "Bone Bridge",
		"hazard": "styx",
		"width": 720,
		"rescue_required": 10,
		"minions": 12,
		"spawn_interval": 0.9,
		"blockers": 2,
		"builders": 2,
		"spawn_position": Vector2(140, 190),
		"spawn_direction": 1,
		"exit_position": Vector2(650, 200),
		"markers": [["build", 392, 224]],
		"terrain": [
			["rect", 0, 60, 24, 260, "stone"],
			["rect", 24, 224, 56, 20, "stone"],
			["rect", 80, 224, 28, 20, "crumble"],
			["rect", 108, 224, 292, 20, "stone"],
			["pillar", 130, 244], ["pillar", 370, 244],
			["rect", 428, 200, 112, 20, "stone"],
			["rect", 540, 200, 44, 20, "crumble"],
			["rect", 584, 200, 112, 20, "stone"],
			["pillar", 440, 220], ["pillar", 640, 220],
			["rect", 696, 40, 24, 280, "stone"],
		],
		"hint": "Build over the gap. The crowd takes time to flow — don't loiter.",
	},
	2: {
		"name": "The Crumblepath",
		"hazard": "styx",
		"width": 720,
		"rescue_required": 8,
		"minions": 12,
		"spawn_interval": 0.9,
		"blockers": 1,
		"builders": 1,
		"spawn_position": Vector2(140, 190),
		"spawn_direction": 1,
		"exit_position": Vector2(668, 200),
		"terrain": [
			["rect", 0, 60, 24, 260, "stone"],
			["rect", 24, 224, 376, 20, "stone"],
			["pillar", 130, 244], ["pillar", 370, 244],
			["rect", 428, 200, 32, 20, "stone"],
			["rect", 460, 200, 36, 20, "crumble"],
			["rect", 496, 200, 28, 20, "stone"],
			["rect", 524, 200, 36, 20, "crumble"],
			["rect", 560, 200, 28, 20, "stone"],
			["rect", 588, 200, 36, 20, "crumble"],
			["rect", 624, 200, 72, 20, "stone"],
			["pillar", 436, 220], ["pillar", 503, 220], ["pillar", 567, 220], ["pillar", 650, 220],
			["rect", 696, 40, 24, 280, "stone"],
		],
		"hint": "Three crumbling chunks. Move fast or lose the lip.",
	},
	3: {
		"name": "Turn, You Fools",
		"hazard": "miasma",
		"width": 720,
		"rescue_required": 10,
		"minions": 12,
		"spawn_interval": 0.9,
		"blockers": 1,
		"builders": 0,
		"spawn_position": Vector2(330, 190),
		"spawn_direction": -1,
		"exit_position": Vector2(650, 224),
		"terrain": [
			["rect", 64, 224, 632, 20, "stone"],
			["pillar", 90, 244], ["pillar", 380, 244], ["pillar", 620, 244],
			["rect", 696, 40, 24, 280, "stone"],
		],
		"hint": "They're walking the wrong way. Block the cliff before they reach it.",
	},
	4: {
		"name": "Two-Bridge Bypass",
		"hazard": "miasma",
		"width": 720,
		"rescue_required": 10,
		"minions": 12,
		"spawn_interval": 0.9,
		"blockers": 1,
		"builders": 2,
		"spawn_position": Vector2(90, 206),
		"spawn_direction": 1,
		"exit_position": Vector2(650, 192),
		"markers": [["build", 192, 240], ["build", 322, 216]],
		"terrain": [
			["rect", 0, 60, 24, 260, "stone"],
			["rect", 24, 240, 176, 20, "stone"],
			["rect", 232, 216, 98, 20, "stone"],
			["rect", 362, 192, 334, 20, "stone"],
			["pillar", 150, 260], ["pillar", 274, 236], ["pillar", 400, 212], ["pillar", 640, 212],
			["rect", 696, 40, 24, 280, "stone"],
		],
		"hint": "Two gaps. Pace your builder charges.",
	},
	5: {
		"name": "Drop Crypt Detour",
		"hazard": "styx",
		"width": 720,
		"rescue_required": 9,
		"minions": 12,
		"spawn_interval": 0.85,
		"blockers": 2,
		"builders": 1,
		"featherfalls": 1,
		"spawn_position": Vector2(90, 142),
		"spawn_direction": 1,
		"exit_position": Vector2(650, 224),
		"terrain": [
			["rect", 0, 40, 24, 280, "stone"],
			["rect", 24, 176, 258, 16, "stone"],
			["pillar", 60, 192],
			["rect", 196, 192, 16, 128, "stone"],
			["rect", 212, 224, 204, 20, "stone"],
			["pillar", 380, 244],
			["rect", 448, 224, 248, 20, "stone"],
			["pillar", 470, 244], ["pillar", 640, 244],
			["rect", 520, 150, 90, 10, "steel"],
			["rect", 696, 40, 24, 280, "stone"],
		],
		"hint": "The first fall is survivable. Catch the lower march, turn them, then bridge the last Styx cut.",
	},
	6: {
		"name": "Bone Basement Shortcut",
		"biome": "ash_catacombs",
		"hazard": "miasma",
		"width": 680,
		"rescue_required": 9,
		"minions": 12,
		"spawn_interval": 0.85,
		"blockers": 1,
		"builders": 0,
		"diggers": 1,
		"spawn_position": Vector2(120, 126),
		"spawn_direction": 1,
		"exit_position": Vector2(590, 224),
		"markers": [["dig", 316, 160]],
		"terrain": [
			["rect", 40, 100, 24, 220, "stone"],
			["rect", 64, 160, 228, 16, "steel"],
			["rect", 292, 160, 48, 16, "stone"],
			["rect", 340, 160, 110, 16, "steel"],
			["rect", 450, 100, 16, 76, "steel"],
			["rect", 180, 176, 16, 144, "stone"],
			["rect", 196, 224, 430, 20, "stone"],
			["pillar", 300, 244], ["pillar", 520, 244],
			["rect", 626, 60, 54, 260, "stone"],
		],
		"hint": "Ash Catacombs: DIG the cracked floor, drop into the bone basement, then march to the exit.",
	},
	7: {
		"name": "Ash Gutter Switchback",
		"biome": "ash_catacombs",
		"hazard": "miasma",
		"width": 680,
		"rescue_required": 9,
		"minions": 12,
		"spawn_interval": 0.82,
		"blockers": 1,
		"builders": 1,
		"diggers": 1,
		"spawn_position": Vector2(560, 126),
		"spawn_direction": -1,
		"exit_position": Vector2(90, 216),
		"markers": [["dig", 432, 160]],
		"terrain": [
			["rect", 16, 60, 24, 260, "stone"],
			["rect", 40, 216, 192, 20, "stone"],
			["pillar", 120, 236],
			["rect", 244, 100, 16, 76, "steel"],
			["rect", 260, 160, 150, 16, "steel"],
			["rect", 410, 160, 46, 16, "stone"],
			["rect", 456, 160, 184, 16, "steel"],
			["rect", 264, 216, 248, 20, "stone"],
			["rect", 512, 176, 16, 144, "stone"],
			["pillar", 380, 236],
			["rect", 640, 60, 40, 260, "stone"],
		],
		"hint": "Ash Catacombs: march left, DIG the gutter floor, survive the drop, then spend one BLOCK/BUILD to finish the lower switchback.",
	},
	8: {
		"name": "Crumbling Rib Toll",
		"hazard": "styx",
		"width": 760,
		"rescue_required": 8,
		"minions": 12,
		"spawn_interval": 0.78,
		"blockers": 1,
		"builders": 2,
		"spawn_position": Vector2(90, 190),
		"spawn_direction": 1,
		"exit_position": Vector2(690, 176),
		"terrain": [
			["rect", 0, 60, 24, 260, "stone"],
			["rect", 24, 224, 244, 20, "stone"],
			["pillar", 150, 244],
			["rect", 300, 200, 50, 20, "stone"],
			["rect", 350, 200, 80, 20, "crumble"],
			["rect", 430, 200, 74, 20, "stone"],
			["pillar", 310, 220], ["pillar", 480, 220],
			["rect", 536, 176, 200, 20, "stone"],
			["pillar", 560, 196], ["pillar", 700, 196],
			["rect", 736, 40, 24, 280, "stone"],
		],
		"hint": "Race the crumble toll: hold the crowd, build twice up the ribs, and do not linger on the weak middle span.",
	},
	9: {
		"name": "Featherfall Reliquary",
		"biome": "ash_catacombs",
		"hazard": "miasma",
		"width": 720,
		"rescue_required": 9,
		"minions": 12,
		"spawn_interval": 0.82,
		"blockers": 2,
		"builders": 1,
		"diggers": 1,
		"featherfalls": 1,
		"spawn_position": Vector2(110, 110),
		"spawn_direction": 1,
		"exit_position": Vector2(650, 232),
		"markers": [["dig", 246, 144]],
		"terrain": [
			["rect", 40, 80, 24, 240, "stone"],
			["rect", 64, 144, 160, 16, "steel"],
			["rect", 224, 144, 44, 16, "stone"],
			["rect", 268, 144, 96, 16, "steel"],
			["rect", 364, 80, 16, 80, "steel"],
			["rect", 198, 160, 16, 160, "stone"],
			["rect", 214, 208, 192, 16, "stone"],
			["pillar", 300, 224],
			["rect", 444, 208, 16, 112, "stone"],
			["rect", 460, 232, 236, 20, "stone"],
			["pillar", 560, 252],
			["rect", 696, 40, 24, 280, "stone"],
		],
		"hint": "A taller reliquary: DIG the safe shaft, use FEATHER only if a scout strays, then bridge the final cut.",
	},
	10: {
		"name": "Gravebell Descent",
		"biome": "ash_catacombs",
		"hazard": "miasma",
		"width": 740,
		"rescue_required": 9,
		"minions": 12,
		"spawn_interval": 0.78,
		"blockers": 1,
		"builders": 1,
		"diggers": 1,
		"spawn_position": Vector2(100, 110),
		"spawn_direction": 1,
		"exit_position": Vector2(660, 184),
		"markers": [["dig", 282, 144]],
		"terrain": [
			["rect", 24, 60, 24, 260, "stone"],
			["rect", 48, 144, 212, 16, "steel"],
			["rect", 260, 144, 44, 16, "stone"],
			["rect", 304, 144, 90, 16, "steel"],
			["rect", 394, 80, 16, 80, "steel"],
			["rect", 188, 160, 16, 160, "stone"],
			["rect", 204, 208, 240, 20, "stone"],
			["pillar", 320, 228],
			["rect", 476, 184, 236, 20, "stone"],
			["pillar", 500, 204], ["pillar", 680, 204],
			["rect", 712, 40, 28, 280, "stone"],
		],
		"hint": "Ring the lower route open with DIG, regroup on the landing, then BUILD up to the gravebell shelf.",
	},
	11: {
		"name": "Ashen Switchback",
		"biome": "ash_catacombs",
		"hazard": "miasma",
		"width": 740,
		"rescue_required": 9,
		"minions": 12,
		"spawn_interval": 0.74,
		"blockers": 2,
		"builders": 1,
		"featherfalls": 1,
		"spawn_position": Vector2(380, 110),
		"spawn_direction": -1,
		"exit_position": Vector2(670, 184),
		"terrain": [
			["rect", 200, 144, 260, 16, "stone"],
			["rect", 460, 80, 16, 80, "steel"],
			["rect", 120, 208, 44, 20, "crumble"],
			["rect", 164, 208, 286, 20, "stone"],
			["pillar", 240, 228], ["pillar", 420, 228],
			["rect", 482, 184, 230, 20, "stone"],
			["pillar", 520, 204], ["pillar", 680, 204],
			["rect", 712, 40, 28, 280, "stone"],
		],
		"hint": "Let the march drop left, BLOCK the lower cliff to reverse it, then BUILD toward the lantern. FEATHER can save a stray.",
	},
	12: {
		"name": "The Last Lantern",
		"biome": "ash_catacombs",
		"hazard": "styx",
		"width": 900,
		"rescue_required": 10,
		"minions": 14,
		"spawn_interval": 0.70,
		"blockers": 1,
		"builders": 2,
		"diggers": 1,
		"featherfalls": 1,
		"spawn_position": Vector2(100, 94),
		"spawn_direction": 1,
		"exit_position": Vector2(800, 144),
		"markers": [["dig", 266, 128]],
		"terrain": [
			["rect", 24, 40, 24, 280, "stone"],
			["rect", 48, 128, 196, 16, "steel"],
			["rect", 244, 128, 44, 16, "stone"],
			["rect", 288, 128, 92, 16, "steel"],
			["rect", 380, 64, 16, 80, "steel"],
			["rect", 184, 144, 16, 176, "stone"],
			["rect", 200, 192, 200, 20, "stone"],
			["pillar", 300, 212],
			["rect", 432, 168, 120, 20, "stone"],
			["rect", 552, 168, 48, 20, "crumble"],
			["pillar", 470, 188],
			["rect", 632, 144, 228, 20, "stone"],
			["pillar", 660, 164], ["pillar", 830, 164],
			["rect", 860, 20, 40, 300, "stone"],
		],
		"hint": "Finale: DIG into the procession hall, then BUILD both rising Styx cuts. Keep one BLOCK and FEATHER for recovery.",
	},
}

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
