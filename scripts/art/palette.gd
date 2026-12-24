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
const TUNNEL_COLOR := Color("c79bff")
const MINE_COLOR := Color("7fd6a0")
const CLIMB_COLOR := Color("ff6f91")
const BLAST_COLOR := Color("ff5a36")

# The six places. `ambient` is the base light the terrain shader multiplies by,
# `rim` tints lit top edges, `map` colours the minimap (natural, cut, iron),
# `mote` and `life` drive what drifts through the air.
const BIOMES := {
	"crypt": {
		"ambient": Color(0.62, 0.62, 0.76), "rim": Color("c4d0ff"), "accent": Color("8fa8ff"),
		"map": [Color("5b5668"), Color("686d96"), Color("9fb0c4")],
		"mid_tint": Color(0.80, 0.80, 0.92), "mote": Color(0.75, 0.82, 1.0, 0.30), "life": "dust",
	},
	"forest": {
		"ambient": Color(0.62, 0.74, 0.74), "rim": Color("d2f0c4"), "accent": Color("8ad0a0"),
		"map": [Color("68503a"), Color("5f8a5c"), Color("7d9384")],
		"mid_tint": Color(0.85, 0.92, 1.0), "mote": Color(0.95, 1.0, 0.45, 0.95), "life": "fireflies",
	},
	"grotto": {
		"ambient": Color(0.66, 0.60, 0.84), "rim": Color("b8fff0"), "accent": Color("7af0dc"),
		"map": [Color("5e4d80"), Color("7d70a8"), Color("a8aac4")],
		"mid_tint": Color(0.50, 0.52, 0.72), "mote": Color(0.55, 1.0, 0.9, 0.7), "life": "spores",
	},
	"foundry": {
		"ambient": Color(0.74, 0.60, 0.56), "rim": Color("ffc890"), "accent": Color("ff9a4a"),
		"map": [Color("6e5450"), Color("9c573a"), Color("ab9484")],
		"mid_tint": Color(0.82, 0.76, 0.76), "mote": Color(1.0, 0.62, 0.2, 0.95), "life": "embers",
	},
	"frost": {
		"ambient": Color(0.70, 0.78, 0.92), "rim": Color("ffffff"), "accent": Color("9adcff"),
		"map": [Color("6aa4cc"), Color("7d9fc4"), Color("93a8be")],
		"mid_tint": Color(0.72, 0.78, 0.92), "mote": Color(0.95, 0.98, 1.0, 0.85), "life": "snow",
	},
	"hallow": {
		"ambient": Color(0.74, 0.62, 0.74), "rim": Color("ffd8a0"), "accent": Color("ffb45a"),
		"map": [Color("7a4c4c"), Color("85769a"), Color("a698ae")],
		"mid_tint": Color(1.0, 0.96, 1.0), "mote": Color(0.95, 0.6, 0.25, 0.9), "life": "leaves",
	},
}

# What waits underneath. `mirror` is how much of the scene the surface reflects.
const HAZARDS := {
	"styx": {
		"deep": Color("06110f"), "mid": Color("0f2622"), "skin": Color("2e5a4a"), "froth": Color("9af1d2"),
		"glow": Color("5fd6b0"), "fog": Color(0.55, 0.95, 0.82), "mirror": 0.35, "flow": 14.0, "wave": 1.0,
	},
	"blackwater": {
		"deep": Color("010304"), "mid": Color("040b10"), "skin": Color("0e2028"), "froth": Color("8fc4bc"),
		"glow": Color("4f9a94"), "fog": Color(0.70, 0.90, 0.88), "mirror": 0.85, "flow": 3.0, "wave": 0.45,
	},
	"miasma": {
		"deep": Color("141a0b"), "mid": Color("2b3d14"), "skin": Color("5e7d25"), "froth": Color("c6e05c"),
		"glow": Color("9ccf3a"), "fog": Color(0.66, 0.84, 0.32), "mirror": 0.10, "flow": 5.0, "wave": 0.8,
	},
	"magma": {
		"deep": Color("8a1c04"), "mid": Color("d8480a"), "skin": Color("ff9a20"), "froth": Color("fff2a8"),
		"glow": Color("ff7a28"), "fog": Color(1.0, 0.5, 0.2), "mirror": 0.0, "flow": 4.0, "wave": 0.9,
	},
	"icewater": {
		"deep": Color("04122c"), "mid": Color("0c2c54"), "skin": Color("2f6a9c"), "froth": Color("e6fbff"),
		"glow": Color("58b0e8"), "fog": Color(0.80, 0.93, 1.0), "mirror": 0.55, "flow": 6.0, "wave": 0.7,
	},
	"moor": {
		"deep": Color("08040f"), "mid": Color("170c24"), "skin": Color("3c2448"), "froth": Color("d8a0c8"),
		"glow": Color("a868b8"), "fog": Color(0.86, 0.70, 0.95), "mirror": 0.60, "flow": 3.0, "wave": 0.5,
	},
}

static func biome(id: String) -> Dictionary:
	return BIOMES.get(id, BIOMES["crypt"])

static func hazard(id: String) -> Dictionary:
	return HAZARDS.get(id, HAZARDS["styx"])
