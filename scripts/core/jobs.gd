class_name Jobs
extends RefCounted

# The skill table: one place that says what each tool is called, which key and
# colour it owns, which sprite illustrates it and the one-line promise the HUD
# makes about it. Order is the order of the tiles and the number keys.

const Pal := preload("res://scripts/art/palette.gd")

const ORDER := ["blocker", "builder", "digger", "featherfall", "tunneler", "miner", "climber", "blaster"]

const INFO := {
	"blocker": {"label": "BLOCK", "charges": "blockers", "icon": "block", "color": Pal.BLOCK_COLOR,
		"blurb": "STANDS FIRM AND TURNS THE CROWD. CLICK AGAIN TO RELEASE."},
	"builder": {"label": "BUILD", "charges": "builders", "icon": "build", "color": Pal.BUILD_COLOR,
		"blurb": "LAYS 12 BONE BRICKS, CLIMBING AS IT GOES."},
	"digger": {"label": "DIG", "charges": "diggers", "icon": "dig", "color": Pal.DIG_COLOR,
		"blurb": "DIGS STRAIGHT DOWN UNTIL IT HITS IRON OR AIR."},
	"featherfall": {"label": "FEATHER", "charges": "featherfalls", "icon": "float", "color": Pal.FEATHER_COLOR,
		"blurb": "FLOATS DOWN SAFELY FROM ANY HEIGHT, FOREVER."},
	"tunneler": {"label": "TUNNEL", "charges": "tunnelers", "icon": "tunnel", "color": Pal.TUNNEL_COLOR,
		"blurb": "SMASHES SIDEWAYS THROUGH THE WALL IN FRONT."},
	"miner": {"label": "MINE", "charges": "miners", "icon": "mine", "color": Pal.MINE_COLOR,
		"blurb": "CUTS A RAMP DIAGONALLY DOWN. OTHERS CAN WALK IT."},
	"climber": {"label": "CLIMB", "charges": "climbers", "icon": "climb", "color": Pal.CLIMB_COLOR,
		"blurb": "SCALES ANY WALL IT MEETS, FOREVER."},
	"blaster": {"label": "BLAST", "charges": "blasters", "icon": "panic", "color": Pal.BLAST_COLOR,
		"blurb": "THREE SECONDS, THEN BOOM. ONE BRAVE SKELETON IS LOST."},
}

static func label(job: String) -> String:
	return String(INFO[job]["label"]) if INFO.has(job) else job.to_upper()

static func color(job: String) -> Color:
	return INFO[job]["color"] if INFO.has(job) else Color.WHITE

# Reads how many charges a level hands out for a skill.
static func granted(cfg: Dictionary, job: String) -> int:
	return int(cfg.get(INFO[job]["charges"], 0))
