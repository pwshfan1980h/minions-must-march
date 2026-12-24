class_name SfxPlayer
extends Node

# Plays every sound effect and the ambience bed of the current place. World
# sounds are panned by position; pools and per-sound voice limits keep a big
# crowd from turning into noise. Sounds are made by tools/audio/make_sfx.py.

const Settings := preload("res://scripts/core/settings.gd")
const Music := preload("res://scripts/audio/music.gd")
const DIR := "res://assets/audio/sfx/"

# id: [volume dB, variants, max voices, positional]
const SOUNDS := {
	"bone_step": [-15.0, 4, 2, true], "brick": [-6.0, 3, 3, true], "brick_last": [-4.0, 1, 2, true],
	"scrape": [-5.0, 3, 2, true], "pick": [-5.0, 3, 2, true], "break_through": [-4.0, 1, 2, true],
	"iron_clang": [-6.0, 1, 2, true], "blast": [-1.0, 1, 2, true], "trap_snap": [-4.0, 1, 2, true],
	"uplight": [-13.0, 1, 1, true], "feather_chime": [-7.0, 1, 2, true], "blocker_brace": [-4.0, 1, 2, true],
	"resume_march": [-6.0, 1, 2, true], "shrug": [-7.0, 1, 2, true], "bone_splash": [-5.0, 1, 2, true],
	"styx_impact": [-6.0, 1, 2, true], "magma_hiss": [-6.0, 1, 2, true], "death_yelp": [-8.0, 4, 2, true],
	"exit_rescue": [-8.0, 1, 3, true], "portal_whoosh": [-5.0, 1, 2, true], "crumble_warning": [-6.0, 1, 1, true],
	"collapse": [-3.0, 1, 2, true], "yes_boss": [-6.0, 4, 2, true], "uh_oh": [-4.0, 1, 2, true],
	"job_select": [-10.0, 1, 2, false], "ui_hover": [-16.0, 1, 1, false], "ui_click": [-8.0, 1, 2, false],
	"denied": [-7.0, 1, 1, false], "rewind": [-7.0, 1, 1, false], "star": [-7.0, 3, 3, false], "new_tool": [-9.0, 1, 1, false],
}
const JINGLES := {"level_success": "win", "level_fail": "lose"}
const PLACES := ["crypt", "forest", "grotto", "foundry", "frost", "hallow"]
# Sounds that ring notes: the pitch class of the sample, and the grid in beats.
const TUNED := {"brick": [0, 0.25], "exit_rescue": [7, 0.5]}

var _streams := {}
var _rng := RandomNumberGenerator.new()
var _active: Array[Dictionary] = []
var _flat_pool: Array[AudioStreamPlayer] = []
var _world_pool: Array[AudioStreamPlayer2D] = []
var _bed: AudioStreamPlayer
var _bed_db := -10.0
var _danger := 0.0
var _root := 2
var _notes: Array = [0, 3, 5, 7, 10]
var _queue: Array[Dictionary] = []
var _time := 0.0

func _ready() -> void:
	_rng.randomize()
	for bus in ["World SFX", "UI SFX", "Ambience", "Music"]:
		Music.ensure_bus(bus)
	for id in SOUNDS:
		var variants: Array[AudioStream] = []
		for k in int(SOUNDS[id][1]):
			variants.append(load(DIR + (id if int(SOUNDS[id][1]) == 1 else "%s_%d" % [id, k + 1]) + ".wav"))
		_streams[id] = variants
	apply_mix()

func _process(delta: float) -> void:
	_time += delta
	if not _queue.is_empty():
		var now := Music.beat() + Music.lead()
		for q in _queue:
			if now >= q["due"] or now < q["due"] - 2.0:
				_play_now(q["id"], q["at"], 0.0, 0, q["pitch"])
				q["done"] = true
		_queue = _queue.filter(func(q: Dictionary) -> bool: return not q.has("done"))

func _exit_tree() -> void:
	for entry in _active:
		if is_instance_valid(entry["player"]):
			entry["player"].stop()
	_active.clear()

static func apply_mix() -> void:
	Settings.ensure()
	var mix: Dictionary = Settings.audio
	AudioServer.set_bus_mute(0, bool(mix["muted"]))
	AudioServer.set_bus_volume_db(0, float(mix["master_db"]))
	AudioServer.set_bus_volume_db(Music.ensure_bus("World SFX"), -1.0 + float(mix["sfx_db"]))
	AudioServer.set_bus_volume_db(Music.ensure_bus("UI SFX"), -1.0 + float(mix["sfx_db"]))
	AudioServer.set_bus_volume_db(Music.ensure_bus("Ambience"), float(mix["ambience_db"]) + float(mix["sfx_db"]) * 0.5)
	AudioServer.set_bus_volume_db(Music.ensure_bus("Music"), float(mix["music_db"]))

func play(id: String, volume_db := 0.0, variant := -1) -> void:
	play_at(id, Vector2.INF, volume_db, variant)

func set_key(song: Dictionary) -> void:
	_root = int(song["root"])
	_notes = song["notes"]
	_queue.clear()

# Rings `step` of the song's pentatonic scale on the next grid line, so
# laying bricks and saving skeletons plays along with the tune.
func play_note(id: String, step: int, at: Vector2) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tuned: Array = TUNED[id]
	var n := _notes.size()
	step = posmod(step, n * 2)
	var semis := posmod(_root - int(tuned[0]) + 5, 12) - 5 + int(_notes[step % n]) + 12 * (step / n)
	var grid := float(tuned[1])
	var due := ceilf((Music.beat() + Music.lead()) / grid) * grid
	while _queue.any(func(q: Dictionary) -> bool: return q["id"] == id and is_equal_approx(q["due"], due)):
		due += grid
	_queue.append({"id": id, "at": at, "pitch": pow(2.0, semis / 12.0) * (0.5 if semis > 12 else 1.0), "due": due})

func play_at(id: String, at: Vector2, volume_db := 0.0, variant := -1) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if JINGLES.has(id):
		Music.get_player(self).play_jingle(JINGLES[id])
		return
	if not SOUNDS.has(id):
		push_warning("Unknown sound: %s" % id)
		return
	_play_now(id, at, volume_db, variant, _rng.randf_range(0.96, 1.05))

func _play_now(id: String, at: Vector2, volume_db: float, variant: int, pitch: float) -> void:
	var info: Array = SOUNDS[id]
	_limit_voices(id, int(info[2]))
	var world := bool(info[3]) and at != Vector2.INF
	var player: Variant = _borrow(world)
	var variants: Array = _streams[id]
	player.stream = variants[variant if variant >= 0 else _rng.randi() % variants.size()]
	player.volume_db = float(info[0]) + volume_db
	player.pitch_scale = pitch
	player.bus = "World SFX" if bool(info[3]) else "UI SFX"
	if world:
		player.global_position = at
	_active.append({"id": id, "player": player})
	player.play()

func _borrow(world: bool) -> Variant:
	if world:
		if not _world_pool.is_empty():
			return _world_pool.pop_back()
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 1500.0
		p.attenuation = 0.4
		p.panning_strength = 0.8
		add_child(p)
		p.finished.connect(_give_back.bind(p))
		return p
	if not _flat_pool.is_empty():
		return _flat_pool.pop_back()
	var f := AudioStreamPlayer.new()
	add_child(f)
	f.finished.connect(_give_back.bind(f))
	return f

func _limit_voices(id: String, limit: int) -> void:
	var same := _active.filter(func(e: Dictionary) -> bool: return e["id"] == id)
	while same.size() >= limit:
		_give_back(same.pop_front()["player"])

func _give_back(player: Node) -> void:
	_active = _active.filter(func(e: Dictionary) -> bool: return e["player"] != player)
	player.stop()
	if player is AudioStreamPlayer2D:
		if not _world_pool.has(player):
			_world_pool.append(player)
	elif not _flat_pool.has(player):
		_flat_pool.append(player)

# ------------------------------------------------------------ ambience ----

func set_place(place: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream: AudioStreamOggVorbis = load("res://assets/audio/ambience/%s.ogg" % (place if place in PLACES else "crypt"))
	stream.loop = true
	_bed = AudioStreamPlayer.new()
	_bed.stream = stream
	_bed.bus = "Ambience"
	_bed.volume_db = -40.0
	add_child(_bed)
	_bed.play()
	create_tween().tween_property(_bed, "volume_db", 0.0, 2.0).set_trans(Tween.TRANS_SINE)

# 0..1: how close the crowd is to what's underneath. The bed swells with it.
func set_danger(amount: float) -> void:
	_danger = lerpf(_danger, clampf(amount, 0.0, 1.0), 0.12)
	if is_instance_valid(_bed) and _time > 2.2:
		_bed.volume_db = _danger * 4.0
