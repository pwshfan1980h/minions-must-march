class_name Music
extends Node

# One music player and one clock for the whole game. Every chamber has its own
# track (tools/audio/songbook.py). The clock follows the audio itself, so
# anything that asks beat() or pulse() is in time with what you hear: the
# crowd's steps, the lamps, the scenery. With sound off it keeps time alone.

const SongTable := preload("res://scripts/audio/song_table.gd")
const BASE_DB := -5.0
const PAUSED_DB := -11.0
const FADE := 0.9
const WEB_MIX_BUFFER := 2048.0

static var _instance: Music
static var _beats := 0.0
static var _bpm := 108.0
static var _meter := 4
static var calm := 1.0   # reduced motion turns the visual pulse down

var _player: AudioStreamPlayer
var _jingle: AudioStreamPlayer
var _track := ""
var _fade: Tween
var _dim := 0.0
var _jingle_id := 0
var _origin := 0.0      # song time minus wall clock, in a browser
var _best_shift := -INF
var _check_at := 0.0

static func get_player(from: Node) -> Music:
	if not is_instance_valid(_instance):
		_instance = Music.new()
		_instance.name = "Music"
		_instance.process_mode = Node.PROCESS_MODE_ALWAYS
		from.get_tree().root.add_child.call_deferred(_instance)
	return _instance

static func ensure_bus(bus_name: String) -> int:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
	return index

static func song(level: int) -> Dictionary:
	return SongTable.SONGS.get("song_%02d" % level, SongTable.SONGS["title"])

# ----------------------------------------------------------------- clock ----

static func beat() -> float:
	return _beats

static func bpm() -> float:
	return _bpm

static func meter() -> int:
	return _meter

# How far ahead of the beat a sound has to be started to be heard on it.
static func lead() -> float:
	var wait := AudioServer.get_output_latency()
	if OS.has_feature("web"):
		wait -= WEB_MIX_BUFFER / AudioServer.get_mix_rate()
	return maxf(0.0, wait) * _bpm / 60.0

# 1 on the beat, falling away after it. `every` 2 with `offset` 1 is the
# backbeat, `every` 0.5 is eighths. `sharp` sets how quickly it falls.
static func pulse(every := 1.0, offset := 0.0, sharp := 4.5) -> float:
	var phase := fposmod((_beats - offset) / every, 1.0)
	return exp(-phase * sharp * every) * calm

func _init() -> void:
	ensure_bus("Music")
	_jingle = AudioStreamPlayer.new()
	_jingle.bus = "Music"
	add_child(_jingle)

func _process(delta: float) -> void:
	_beats += delta * _bpm / 60.0
	if _player == null or not _player.playing:
		return
	var target := _heard() * _bpm / 60.0
	var loop := _player.stream.get_length() * _bpm / 60.0
	var err := wrapf(target - _beats, -loop * 0.5, loop * 0.5)
	_beats += err if absf(err) > 0.4 else err * minf(1.0, delta * 5.0)

# Where in the song the listener is right now, in seconds.
func _heard() -> float:
	var at := _player.get_playback_position()
	if not OS.has_feature("web"):
		return at + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	# A browser plays the song by itself and reports its position by messages
	# that wait for the current frame to finish, so every report is late, and
	# later on slow machines. The song's start is known exactly; the reports
	# only catch what moves it, such as a tab that was not yet allowed to play.
	var now := Time.get_ticks_usec() / 1000000.0
	var loop := _player.stream.get_length()
	var shift := wrapf(at - now - _origin, -loop * 0.5, loop * 0.5)
	_best_shift = maxf(_best_shift, shift)
	if now >= _check_at:
		if _best_shift > 0.0 or _best_shift < -0.2:
			_origin += _best_shift
		_best_shift = -INF
		_check_at = now + 1.0
	# The reported latency counts Godot's own mix buffer, which songs skip.
	return now + _origin - lead() * 60.0 / _bpm

func play_track(id: String) -> void:
	if not SongTable.SONGS.has(id):
		return
	if id == _track and (_player != null or DisplayServer.get_name() == "headless"):
		return
	_track = id
	var info: Dictionary = SongTable.SONGS[id]
	_bpm = float(info["bpm"])
	_meter = int(info["meter"])
	_beats = 0.0
	if DisplayServer.get_name() == "headless":
		return
	if not is_inside_tree():
		await tree_entered
	if _track != id:
		return
	if _player != null:
		var old := _player
		var out := create_tween()
		out.tween_property(old, "volume_db", -50.0, FADE)
		out.tween_callback(old.queue_free)
	var stream: AudioStreamOggVorbis = load("res://assets/audio/music/%s.ogg" % id)
	stream.loop = true
	_player = AudioStreamPlayer.new()
	_player.bus = "Music"
	_player.stream = stream
	_player.volume_db = -20.0
	add_child(_player)
	_player.play()
	var now := Time.get_ticks_usec() / 1000000.0
	_origin = -now
	_best_shift = -INF
	_check_at = now + 1.0
	_glide(BASE_DB, 0.4)

# Sits back while the player is thinking, and under the end-of-chamber jingle.
func set_dim(paused: bool) -> void:
	_dim = PAUSED_DB if paused else 0.0
	_glide(BASE_DB + _dim, 0.3)

func play_jingle(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_jingle.stream = load("res://assets/audio/music/%s.ogg" % id)
	(_jingle.stream as AudioStreamOggVorbis).loop = false
	_jingle.volume_db = -3.0
	_jingle.play()
	_glide(BASE_DB - 30.0, 0.2)
	_jingle_id += 1
	var mine := _jingle_id
	await get_tree().create_timer(5.0 if id == "win" else 6.0).timeout
	if mine == _jingle_id:
		_glide(BASE_DB + _dim, 2.0)

func stop_jingle() -> void:
	_jingle_id += 1
	_jingle.stop()
	_glide(BASE_DB + _dim, 0.4)

func _glide(db: float, seconds: float) -> void:
	if not is_instance_valid(_player) or not is_inside_tree():
		return
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_player, "volume_db", db, seconds).set_trans(Tween.TRANS_SINE)
