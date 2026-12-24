class_name Settings
extends RefCounted

# Player options, shared by every screen and kept in user://settings.cfg.

const PATH := "user://settings.cfg"
const VOLUME_STEPS := [0.0, -5.0, -11.0, -80.0]
const VOLUME_NAMES := ["FULL", "MEDIUM", "LOW", "OFF"]

static var audio := {"master_db": 0.0, "sfx_db": 0.0, "music_db": 0.0, "ambience_db": 0.0, "muted": false}
static var access := {"high_contrast": false, "reduced_motion": false, "sound_captions": false}
static var persist := true
static var _loaded := false

static func ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if not persist or cfg.load(PATH) != OK:
		return
	for key in audio:
		audio[key] = cfg.get_value("audio", key, audio[key])
	for key in access:
		access[key] = cfg.get_value("accessibility", key, access[key])

static func save() -> void:
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	for key in audio:
		cfg.set_value("audio", key, audio[key])
	for key in access:
		cfg.set_value("accessibility", key, access[key])
	cfg.save(PATH)

static func volume_name(key: String) -> String:
	return VOLUME_NAMES[_step(key)]

static func cycle_volume(key: String) -> void:
	audio[key] = VOLUME_STEPS[(_step(key) + 1) % VOLUME_STEPS.size()]
	save()

static func toggle_mute() -> void:
	audio["muted"] = not bool(audio["muted"])
	save()

static func toggle_access(key: String) -> void:
	access[key] = not bool(access[key])
	save()

static func _step(key: String) -> int:
	var best := 0
	for i in VOLUME_STEPS.size():
		if absf(float(audio[key]) - VOLUME_STEPS[i]) < absf(float(audio[key]) - VOLUME_STEPS[best]):
			best = i
	return best
