class_name Palette
extends RefCounted

# One limited palette for the whole game. Gold always means "the player made
# this", mint means rescue/souls, ember marks the skeletons' eyes and torches,
# and the two hazards own their own ranges (Styx teal-olive, miasma sick green).

const INK := Color("0d0a10")
const OUTLINE := Color("140f18")

const BONE := Color("ece5cc")
const BONE_SHADE := Color("a99e84")
const BONE_DARK := Color("6d6453")
const EYE := Color("ff6a3d")

const GOLD := Color("f2b544")
const GOLD_LIGHT := Color("ffe39a")
const GOLD_DARK := Color("9a6424")

const MINT := Color("7ff0c1")
const MINT_DARK := Color("2f9c7a")
const EMBER := Color("ff8a3a")
const EMBER_HOT := Color("ffd27a")
const BLOOD := Color("d8423a")
const FEATHER := Color("cfe6ff")
const FEATHER_SHADE := Color("7fa4cf")

const UI_BG := Color("100c14")
const UI_PANEL := Color("1d1824")
const UI_PANEL_LIGHT := Color("2e2738")
const UI_EDGE := Color("4a4058")
const UI_TEXT := Color("ece5cc")
const UI_DIM := Color("8a8196")

const BLOCK_COLOR := Color("e0664f")
const BUILD_COLOR := GOLD
const DIG_COLOR := Color("d98a45")
const FEATHER_COLOR := Color("8fd3ff")

# Terrain palettes per biome. Each material gets base / light / dark / line.
const BIOMES := {
	"crypt": {
		"stone": [Color("5d5d80"), Color("8384ab"), Color("383750"), Color("1f1e30")],
		"steel": [Color("3a4250"), Color("617087"), Color("222730"), Color("8e9db2")],
		"crumble": [Color("6a5a70"), Color("8c7a90"), Color("3e3244"), Color("21192a")],
		"moss": Color("58764a"),
		"inlay": Color("b8ae94"),
		"wall": [Color("121019"), Color("17141f"), Color("0b0a10")],
		"window": Color("2c3c5c"),
		"shaft": Color(0.55, 0.68, 0.95, 0.045),
		"torch": Color("ffae45"),
	},
	"ash_catacombs": {
		"stone": [Color("8a6d52"), Color("b08f6c"), Color("4e3b2c"), Color("2a1d14")],
		"steel": [Color("41403f"), Color("6c6966"), Color("252423"), Color("a59d92")],
		"crumble": [Color("7d6450"), Color("a1846a"), Color("4a382b"), Color("26190f")],
		"moss": Color("6c6a3c"),
		"inlay": Color("d8cba6"),
		"wall": [Color("170f0d"), Color("1d1310"), Color("0d0807")],
		"window": Color("5a2c1c"),
		"shaft": Color(1.0, 0.55, 0.3, 0.04),
		"torch": Color("ff8a3a"),
	},
}

const HAZARDS := {
	"styx": {
		"deep": Color("06110f"),
		"mid": Color("0f2622"),
		"skin": Color("2e5a4a"),
		"froth": Color("9af1d2"),
		"glow": Color("5fd6b0"),
		"fog": Color(0.55, 0.95, 0.82, 1.0),
	},
	"miasma": {
		"deep": Color("141a0b"),
		"mid": Color("2b3d14"),
		"skin": Color("5e7d25"),
		"froth": Color("c6e05c"),
		"glow": Color("9ccf3a"),
		"fog": Color(0.66, 0.84, 0.32, 1.0),
	},
}

static func biome(id: String) -> Dictionary:
	return BIOMES.get(id, BIOMES["crypt"])

static func hazard(id: String) -> Dictionary:
	return HAZARDS.get(id, HAZARDS["miasma"])
