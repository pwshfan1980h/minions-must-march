class_name Campaign
extends RefCounted

# The long march home: six places, four chambers each. Each place introduces
# its tools one at a time and ends on a chamber that combines them.
#
# Shapes are described in scripts/terrain/level_painter.gd and
# docs/level-format.md. Numbers worth knowing when editing:
#   step up <= 5px, safe fall <= 72px, a builder rises 24px over 50px (so it
#   spans a level gap of about 44px), a tunnel is 17px tall, a mine shaft falls
#   1px per px, a blast has a 17px radius.
# Every chamber has a scripted solution in tests/solutions.gd that must win,
# and must be lost when nobody touches anything.

const LEVELS := {
	# ------------------------------------------------------ THE OLD CRYPT ----
	1: {
		"name": "First Steps", "biome": "crypt", "hazard": "styx", "width": 720,
		"minions": 10, "rescue_required": 6, "par": 10, "spawn_beats": 1.5,
		"builders": 2, "new_tool": "builder",
		"spawn_position": Vector2(110, 166), "spawn_direction": 1, "exit_position": Vector2(620, 216),
		"markers": [["build", 318, 228]],
		"terrain": [
			["roof", 16, 0, "stone"],
			["ground", 0, 28, 0, "stone"], ["ground", 28, 330, 228, "stone"], ["rect", 28, 252, 302, 68, "rock"],
			["ground", 372, 692, 216, "stone"], ["rect", 372, 238, 320, 82, "rock"], ["ground", 692, 720, 0, "stone"],
			["rect", 28, 96, 74, 12, "stone"], ["rect", 618, 92, 74, 12, "stone"],
		],
		"hint": "They march into anything. Pick BUILD, then click a skeleton just before the gap.",
	},
	2: {
		"name": "Turn, You Fools", "biome": "crypt", "hazard": "styx", "width": 760,
		"minions": 12, "rescue_required": 8, "par": 11, "spawn_beats": 1.5,
		"blockers": 1, "new_tool": "blocker",
		"spawn_position": Vector2(420, 150), "spawn_direction": -1, "exit_position": Vector2(664, 196),
		"terrain": [
			["roof", 16, 0, "stone"], ["ground", 0, 30, 60, "stone"], ["rect", 30, 180, 40, 14, "stone"],
			["ground", 170, 560, 212, "stone"], ["rect", 170, 236, 390, 84, "rock"],
			["ground", 560, 732, 196, "stone"],
			["slope", 512, 212, 562, 196, 40, "stone"], ["ground", 732, 760, 0, "stone"], ["rect", 300, 84, 90, 12, "stone"], ["rect", 588, 96, 144, 12, "stone"],
		],
		"hint": "Wrong way! A BLOCKER stands firm and turns everyone around.",
	},
	3: {
		"name": "Under the Floor", "biome": "crypt", "hazard": "styx", "width": 720,
		"minions": 12, "rescue_required": 8, "par": 12, "spawn_beats": 1.5,
		"diggers": 2, "new_tool": "digger",
		"spawn_position": Vector2(90, 84), "spawn_direction": 1, "exit_position": Vector2(90, 218),
		"markers": [["dig", 300, 148]],
		"terrain": [
			["roof", 16, 0, "stone"], ["ground", 0, 28, 0, "stone"],
			["rect", 28, 148, 532, 14, "stone"], ["rect", 28, 160, 500, 18, "rock"],
			["ground", 28, 470, 218, "stone"], ["rect", 28, 242, 442, 78, "rock"], ["ground", 446, 470, 176, "stone"],
			["ground", 640, 720, 120, "stone"],
		],
		"hint": "The door is underneath you. DIG straight down before the floor runs out.",
	},
	4: {
		"name": "The Crumblepath", "biome": "crypt", "hazard": "styx", "width": 900,
		"minions": 14, "rescue_required": 8, "par": 14, "spawn_beats": 1.5,
		"blockers": 1, "builders": 2,
		"spawn_position": Vector2(90, 160), "spawn_direction": 1, "exit_position": Vector2(800, 206),
		"terrain": [
			["roof", 16, 0, "stone"], ["ground", 0, 28, 0, "stone"],
			["ground", 28, 270, 226, "stone"], ["rect", 28, 250, 242, 70, "rock"],
			["ground", 312, 366, 214, "stone"], ["rect", 312, 204, 7, 12, "stone"], ["rect", 366, 214, 84, 16, "crumble"],
			["ground", 450, 496, 214, "stone"], ["rect", 496, 214, 84, 16, "crumble"],
			["ground", 580, 872, 206, "stone"], ["rect", 580, 230, 292, 90, "rock"], ["rect", 572, 210, 8, 8, "stone"],
			["ground", 872, 900, 0, "stone"], ["rect", 700, 92, 172, 12, "stone"],
		],
		"hint": "Cracked stone falls 12 seconds after the first footstep. Hold the crowd, then send them together.",
	},
	# ---------------------------------------------------- BLACKWATER WOOD ----
	5: {
		"name": "Only the Light Ones", "biome": "forest", "hazard": "blackwater", "width": 760,
		"minions": 8, "rescue_required": 5, "par": 8, "spawn_beats": 3.0,
		"featherfalls": 8, "new_tool": "featherfall",
		"spawn_position": Vector2(70, 52), "spawn_direction": 1, "exit_position": Vector2(650, 250),
		"terrain": [
			["ground", 0, 270, 112], ["poly", "rock", [270, 112, 292, 124, 300, 150, 290, 200, 300, 320, 260, 320, 260, 112]],
			["ground", 300, 470, 258], ["ground", 470, 760, 250], ["slope", 452, 260, 476, 251, 30, "rock"],
		],
		"hint": "That drop will shatter them. Give each one a FEATHER before the edge.",
	},
	6: {
		"name": "Hollow Hill", "biome": "forest", "hazard": "blackwater", "width": 800,
		"minions": 12, "rescue_required": 8, "par": 11, "spawn_beats": 1.5,
		"tunnelers": 2, "blockers": 1, "new_tool": "tunneler",
		"spawn_position": Vector2(210, 170), "spawn_direction": 1, "exit_position": Vector2(700, 232),
		"markers": [["tunnel", 356, 236]],
		"terrain": [
			["ground", 90, 800, 236], ["ground", 0, 34, 200],
			["poly", "rock", [360, 240, 358, 170, 372, 132, 412, 104, 470, 96, 520, 112, 548, 150, 556, 240]],
			["ground", 600, 800, 232], ["rect", 420, 80, 60, 26, "stone"], ["cut", 436, 88, 28, 12],
		],
		"hint": "No way round. A TUNNELER smashes sideways once it is up against the hill.",
	},
	7: {
		"name": "The Long Way Down", "biome": "forest", "hazard": "blackwater", "width": 820,
		"minions": 12, "rescue_required": 9, "par": 12, "spawn_beats": 1.5,
		"miners": 2, "new_tool": "miner",
		"spawn_position": Vector2(70, 40), "spawn_direction": 1, "exit_position": Vector2(720, 250),
		"markers": [["mine", 306, 100]],
		"terrain": [
			["ground", 0, 430, 100], ["ground", 430, 820, 250], ["rect", 0, 276, 500, 44, "steel"],
			["poly", "rock", [420, 100, 440, 112, 446, 140, 436, 180, 440, 250, 410, 250, 410, 100]],
		],
		"hint": "A MINER cuts a ramp the others can walk. Start it so it comes out of the cliff, not under it.",
	},
	8: {
		"name": "Frog in a Well", "biome": "forest", "hazard": "blackwater", "width": 860,
		"minions": 12, "rescue_required": 9, "par": 12, "spawn_beats": 1.5,
		"climbers": 2, "miners": 1, "blockers": 1, "new_tool": "climber",
		"spawn_position": Vector2(210, 176), "spawn_direction": 1, "exit_position": Vector2(770, 226),
		"terrain": [
			["ground", 60, 130, 140], ["ground", 130, 340, 240], ["ground", 340, 600, 164],
			["slope", 600, 164, 664, 226, 90, "rock"], ["ground", 660, 860, 226], ["rect", 100, 264, 560, 56, "steel"],
			["rect", 60, 110, 26, 30, "stone"], ["ground", 0, 20, 220],
		],
		"hint": "Two CLIMBERS can get out. One to BLOCK, so the other turns back and MINES a way out for everyone.",
	},
	# --------------------------------------------------- GLOAMCAP GROTTO ----
	9: {
		"name": "Down to the Uplight", "biome": "grotto", "hazard": "miasma", "width": 780,
		"minions": 12, "rescue_required": 9, "par": 12, "spawn_beats": 1.5,
		"diggers": 2, "blockers": 1,
		"spawn_position": Vector2(80, 70), "spawn_direction": 1, "exit_position": Vector2(690, 100),
		"lifts": [[520, 92, 26, 116]],
		"terrain": [
			["roof", 18, 22, "rock"], ["ground", 0, 26, 0], ["rect", 26, 122, 420, 30, "rock"],
			["ground", 26, 600, 202], ["slope", 220, 203, 262, 190, 14, "rock"], ["rect", 262, 190, 110, 14, "rock"], ["slope", 372, 190, 414, 203, 14, "rock"], ["ground", 548, 780, 100], ["ground", 750, 780, 0],
		],
		"hint": "Sometimes the way up is down. DIG where the drop is shortest: the golden UPLIGHT does the rest.",
	},
	10: {
		"name": "One Brave Volunteer", "biome": "grotto", "hazard": "miasma", "width": 780,
		"minions": 14, "rescue_required": 10, "par": 13, "spawn_beats": 1.5,
		"blasters": 2, "blockers": 1, "new_tool": "blaster",
		"spawn_position": Vector2(250, 140), "spawn_direction": 1, "exit_position": Vector2(690, 206),
		"terrain": [
			["roof", 18, 22, "rock"], ["ground", 100, 300, 196], ["ground", 300, 780, 206], ["rect", 100, 232, 680, 88, "steel"],
			["rect", 440, 20, 13, 190, "stone"], ["ground", 750, 780, 0], ["rect", 540, 100, 210, 20, "rock"],
			["ground", 0, 40, 150], ["rect", 452, 20, 50, 60, "rock"],
		],
		"hint": "BLAST: three seconds, then boom. A BLOCKER right against the wall makes a fine fuse.",
	},
	11: {
		"name": "Mind the Teeth", "biome": "grotto", "hazard": "miasma", "width": 900,
		"minions": 14, "rescue_required": 12, "par": 14, "spawn_beats": 1.5,
		"builders": 3, "tunnelers": 1,
		"spawn_position": Vector2(80, 158), "spawn_direction": 1, "exit_position": Vector2(810, 206),
		"traps": [[262, 222], [650, 206]],
		"terrain": [
			["roof", 18, 24, "rock"], ["ground", 0, 28, 0], ["ground", 28, 330, 222], ["ground", 330, 470, 232], ["ground", 470, 900, 206],
			["slope", 400, 233, 474, 206, 30, "rock"],
			["poly", "rock", [500, 210, 504, 0, 570, 0, 556, 80, 562, 130, 552, 210]], ["ground", 872, 900, 0],
		],
		"hint": "Those jaws snap, then need time to wind back. BUILD a hump right over them.",
	},
	12: {
		"name": "Glow Together", "biome": "grotto", "hazard": "miasma", "width": 1080,
		"minions": 16, "rescue_required": 11, "par": 16, "spawn_beats": 1.5,
		"builders": 2, "tunnelers": 2, "diggers": 1, "blockers": 1, "featherfalls": 1,
		"spawn_position": Vector2(70, 66), "spawn_direction": 1, "exit_position": Vector2(990, 100),
		"lifts": [[742, 92, 26, 104]],
		"terrain": [
			["roof", 18, 24, "rock"], ["ground", 0, 24, 0], ["ground", 24, 216, 128],
			["ground", 258, 330, 118], ["rect", 330, 118, 170, 26, "rock"], ["ground", 330, 770, 190],
			["poly", "rock", [566, 196, 560, 0, 644, 0, 640, 196]],
			["ground", 770, 1080, 100], ["ground", 1052, 1080, 0],
		],
		"hint": "Everything you've learned, under one roof. The ledge past the bridge is a long way up.",
	},
	# ------------------------------------------------------ EMBER FOUNDRY ----
	13: {
		"name": "Mind the Rivets", "biome": "foundry", "hazard": "magma", "width": 800,
		"minions": 14, "rescue_required": 10, "par": 14, "spawn_beats": 1.5,
		"diggers": 2, "tunnelers": 2, "builders": 2, "start_job": "digger",
		"spawn_position": Vector2(90, 84), "spawn_direction": 1, "exit_position": Vector2(700, 218),
		"terrain": [
			["roof", 16, 0, "stone"], ["ground", 0, 28, 0, "stone"],
			["rect", 28, 150, 302, 18, "steel"], ["rect", 330, 150, 60, 18, "stone"], ["rect", 390, 150, 166, 18, "steel"],
			["ground", 28, 554, 218, "stone"], ["rect", 28, 242, 526, 78, "rock"], ["rect", 460, 168, 40, 52, "stone"],
			["ground", 596, 772, 218, "stone"], ["rect", 596, 242, 176, 78, "rock"], ["ground", 772, 800, 0, "stone"],
			["rect", 640, 104, 132, 12, "steel"],
		],
		"hint": "Nothing bites through iron. Find the brick in the plating.",
	},
	14: {
		"name": "Hot Foot", "biome": "foundry", "hazard": "magma", "width": 1000,
		"minions": 16, "rescue_required": 10, "par": 16, "spawn_beats": 1.5,
		"blockers": 1, "builders": 3,
		"spawn_position": Vector2(80, 172), "spawn_direction": 1, "exit_position": Vector2(910, 200),
		"terrain": [
			["roof", 16, 0, "stone"], ["ground", 0, 28, 0, "stone"], ["ground", 28, 250, 236, "stone"],
			["ground", 292, 334, 226, "steel"], ["rect", 292, 216, 7, 12, "steel"], ["rect", 334, 226, 92, 16, "crumble"], ["ground", 426, 460, 226, "steel"],
			["ground", 502, 540, 214, "steel"], ["rect", 540, 214, 92, 16, "crumble"], ["ground", 632, 670, 214, "steel"],
			["ground", 712, 972, 200, "stone"], ["rect", 712, 224, 260, 96, "rock"], ["ground", 972, 1000, 0, "stone"],
			["rect", 28, 92, 60, 12, "steel"], ["rect", 760, 96, 90, 12, "steel"],
		],
		"hint": "Three gaps, two cracked floors, twelve seconds each. Bunch them up on the first island, then go.",
	},
	15: {
		"name": "The Assembly Line", "biome": "foundry", "hazard": "magma", "width": 960,
		"minions": 16, "rescue_required": 12, "par": 16, "spawn_beats": 1.5,
		"builders": 2, "tunnelers": 1, "miners": 1,
		"spawn_position": Vector2(100, 176), "spawn_direction": 1, "exit_position": Vector2(870, 236),
		"lifts": [[300, 88, 26, 154]],
		"terrain": [
			["roof", 16, 0, "stone"], ["ground", 0, 28, 0, "stone"], ["ground", 28, 330, 238, "stone"],
			["ground", 326, 440, 96, "stone"], ["ground", 484, 684, 96, "stone"], ["rect", 484, 120, 200, 200, "rock"], ["rect", 484, 87, 7, 10, "stone"], ["rect", 677, 87, 7, 10, "stone"],
			["rect", 540, 16, 30, 82, "stone"], ["rect", 484, 252, 240, 68, "steel"],
			["ground", 684, 932, 236, "stone"], ["ground", 932, 960, 0, "stone"], ["rect", 440, 270, 44, 50, "steel"],
			["rect", 740, 112, 90, 12, "steel"],
		],
		"hint": "Up the draft, over the gap, through the wall and down the slag heap. In that order.",
	},
	16: {
		"name": "Night Shift", "biome": "foundry", "hazard": "magma", "width": 1140,
		"minions": 18, "rescue_required": 13, "par": 18, "spawn_beats": 1.5,
		"builders": 5, "tunnelers": 2, "blockers": 1, "blasters": 1,
		"spawn_position": Vector2(90, 172), "spawn_direction": 1, "exit_position": Vector2(1050, 200),
		"traps": [[712, 212]],
		"terrain": [
			["roof", 16, 0, "stone"], ["ground", 0, 28, 0, "stone"], ["ground", 28, 330, 236, "stone"], ["rect", 28, 260, 300, 60, "rock"],
			["rect", 328, 189, 26, 131, "steel"], ["rect", 328, 16, 26, 173, "stone"],
			["ground", 354, 540, 212, "stone"], ["rect", 354, 236, 186, 84, "rock"],
			["ground", 582, 745, 212, "stone"], ["ground", 745, 880, 219, "stone"], ["rect", 582, 243, 298, 77, "rock"], ["rect", 800, 16, 30, 206, "stone"],
			["ground", 922, 1112, 200, "stone"], ["ground", 1112, 1140, 0, "stone"], ["rect", 420, 96, 80, 12, "steel"],
		],
		"hint": "The gate is iron at the bottom and brick on top. Two builders in a row reach twice as high.",
	},
	# ---------------------------------------------------- FROSTBOUND PASS ----
	17: {
		"name": "Thin Ice", "biome": "frost", "hazard": "icewater", "width": 940,
		"minions": 14, "rescue_required": 10, "par": 14, "spawn_beats": 1.5,
		"miners": 1, "builders": 1, "blockers": 1, "start_job": "miner",
		"spawn_position": Vector2(70, 60), "spawn_direction": 1, "exit_position": Vector2(850, 236),
		"terrain": [
			["ground", 0, 332, 122], ["poly", "rock", [326, 122, 344, 134, 348, 180, 352, 240, 320, 244, 320, 122]],
			["ground", 332, 410, 230], ["ground", 410, 472, 240], ["rect", 0, 268, 470, 52, "steel"],
			["rect", 472, 240, 68, 14, "crumble"], ["ground", 540, 600, 240], ["ground", 642, 940, 236],
			["ground", 912, 940, 60],
		],
		"hint": "The lake is frozen. Mostly. Gather them on the shore before anyone sets foot on it.",
	},
	18: {
		"name": "Stairway to Somewhere", "biome": "frost", "hazard": "icewater", "width": 720,
		"minions": 14, "rescue_required": 10, "par": 14, "spawn_beats": 1.5,
		"builders": 5,
		"spawn_position": Vector2(110, 200), "spawn_direction": 1, "exit_position": Vector2(130, 174),
		"terrain": [
			["ground", 0, 60, 0], ["ground", 660, 720, 0], ["ground", 60, 660, 268],
			["rect", 398, 220, 264, 14, "rock"], ["rect", 58, 175, 414, 14, "rock"],
			["cut", 60, 60, 20, 60],
		],
		"hint": "Up is just sideways, repeated. BUILD, and BUILD again from the top brick.",
	},
	19: {
		"name": "Avalanche Alley", "biome": "frost", "hazard": "icewater", "width": 980,
		"minions": 16, "rescue_required": 11, "par": 15, "spawn_beats": 1.5,
		"blasters": 2, "blockers": 2, "builders": 3, "start_job": "blocker",
		"spawn_position": Vector2(90, 50), "spawn_direction": 1, "exit_position": Vector2(890, 214),
		"traps": [[600, 232]],
		"terrain": [
			["ground", 0, 28, 0], ["ground", 28, 300, 112], ["rect", 300, 112, 108, 8, "stone"], ["rect", 404, 0, 18, 142, "steel"],
			["ground", 300, 440, 178], ["ground", 420, 490, 238], ["slope", 436, 178, 490, 232, 60, "rock"], ["ground", 484, 760, 232],
			["ground", 802, 980, 214], ["ground", 952, 980, 0],
		],
		"hint": "That shelf is one good bang from falling. Choose who, and where.",
	},
	20: {
		"name": "The Cold Shoulder", "biome": "frost", "hazard": "icewater", "width": 960,
		"minions": 16, "rescue_required": 12, "par": 16, "spawn_beats": 1.5,
		"tunnelers": 2, "builders": 2,
		"spawn_position": Vector2(120, 100), "spawn_direction": 1, "extra_hatches": [[Vector2(840, 100), -1]],
		"exit_position": Vector2(480, 216),
		"terrain": [
			["ground", 0, 40, 60], ["ground", 920, 960, 60], ["ground", 40, 260, 160], ["ground", 700, 920, 160],
			["ground", 302, 420, 152], ["ground", 540, 658, 152], ["ground", 420, 540, 216], ["rect", 302, 143, 7, 12, "stone"], ["rect", 651, 143, 7, 12, "stone"],
			["rect", 392, 70, 28, 90, "rock"], ["rect", 540, 70, 28, 90, "rock"],
		],
		"hint": "Two crowds, one door, and the walls between them. Keep an eye on both.",
	},
	# --------------------------------------------------------- HALLOWMERE ----
	21: {
		"name": "Churchyard Shift", "biome": "hallow", "hazard": "moor", "width": 960,
		"minions": 16, "rescue_required": 12, "par": 16, "spawn_beats": 1.5,
		"builders": 2, "tunnelers": 2,
		"spawn_position": Vector2(90, 150), "spawn_direction": 1, "exit_position": Vector2(870, 200),
		"terrain": [
			["ground", 0, 240, 212], ["ground", 0, 24, 100], ["ground", 284, 600, 204], ["rect", 284, 195, 7, 12, "stone"],
			["rect", 380, 112, 124, 94, "stone"], ["poly", "stone", [366, 116, 442, 52, 518, 116]], ["cut", 404, 140, 76, 64],
			["poly", "stone", [432, 60, 442, 22, 452, 60]], ["ground", 642, 960, 200], ["ground", 932, 960, 90],
		],
		"hint": "Through the chapel, not around it. They never could stand queues.",
	},
	22: {
		"name": "Six Feet Under", "biome": "hallow", "hazard": "moor", "width": 980,
		"minions": 16, "rescue_required": 12, "par": 16, "spawn_beats": 1.5,
		"diggers": 1, "tunnelers": 2, "blockers": 1, "start_job": "digger",
		"spawn_position": Vector2(100, 88), "spawn_direction": 1, "exit_position": Vector2(890, 138),
		"lifts": [[736, 130, 26, 126]],
		"terrain": [
			["ground", 0, 24, 40], ["ground", 24, 500, 150], ["cut", 200, 180, 190, 38], ["rect", 200, 218, 190, 12, "stone"],
			["rect", 200, 174, 190, 8, "stone"], ["ground", 500, 762, 252], ["rect", 24, 276, 740, 44, "steel"],
			["rect", 560, 150, 28, 104, "stone"], ["poly", "stone", [552, 152, 574, 128, 596, 152]],
			["ground", 762, 980, 138], ["ground", 952, 980, 40],
		],
		"hint": "There's a vault under the graves, and an uplight somewhere past it.",
	},
	23: {
		"name": "The Belfry", "biome": "hallow", "hazard": "moor", "width": 860,
		"minions": 16, "rescue_required": 11, "par": 16, "spawn_beats": 1.5,
		"climbers": 2, "miners": 1, "tunnelers": 1, "builders": 2, "start_job": "climber",
		"spawn_position": Vector2(190, 186), "spawn_direction": 1, "exit_position": Vector2(760, 196),
		"terrain": [
			["ground", 0, 60, 120], ["ground", 60, 300, 250], ["ground", 300, 560, 180], ["rect", 0, 292, 500, 28, "steel"],
			["rect", 446, 60, 56, 122, "stone"], ["poly", "stone", [438, 64, 474, 12, 510, 64]], ["rect", 432, 118, 84, 8, "stone"], ["cut", 460, 74, 28, 30],
			["ground", 602, 860, 196], ["ground", 832, 860, 80],
		],
		"hint": "One can climb out, but the belfry's eaves will turn it round. Use that.",
	},
	24: {
		"name": "Home at Last", "biome": "hallow", "hazard": "moor", "width": 1400,
		"minions": 20, "rescue_required": 14, "par": 19, "spawn_beats": 1.5,
		"builders": 4, "tunnelers": 1, "miners": 2, "blockers": 2, "blasters": 1, "featherfalls": 1, "climbers": 1, "diggers": 1,
		"spawn_position": Vector2(90, 62), "spawn_direction": 1, "exit_position": Vector2(1300, 228),
		"lifts": [[624, 106, 26, 140]], "traps": [[1110, 220]],
		"terrain": [
			["ground", 0, 28, 0], ["ground", 28, 236, 124], ["ground", 280, 500, 116], ["rect", 280, 107, 7, 12, "stone"], ["rect", 493, 107, 7, 12, "stone"],
			["rect", 350, 36, 44, 82, "stone"], ["poly", "stone", [340, 40, 372, 10, 404, 40]],
			["ground", 500, 654, 244], ["rect", 280, 270, 380, 50, "steel"], ["ground", 650, 700, 114], ["ground", 700, 870, 121],
			["rect", 856, 111, 8, 12, "stone"], ["poly", "rock", [862, 121, 884, 132, 880, 170, 888, 240, 856, 244, 856, 121]],
			["ground", 870, 1000, 240], ["rect", 650, 268, 350, 52, "steel"], ["ground", 1042, 1150, 220], ["ground", 1150, 1400, 228],
			["rect", 1196, 60, 13, 172, "stone"], ["poly", "stone", [1184, 62, 1202, 38, 1220, 62]], ["ground", 1372, 1400, 90],
		],
		"hint": "One last walk. The lamps are lit and the gate is open.",
	},
}
