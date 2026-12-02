extends Node
## SoundManager — the one central SFX system (Autoload singleton).
##
## Everything in the game that makes a noise goes through here:
##   SoundManager.play("task_complete")   # one-shot, low volume, auto-freed
##   SoundManager.start_engine()          # looping car hum while driving
##   SoundManager.play_music(path)        # win-screen song (Taylor Maher)
##
## Volumes are LOW by design: every one-shot plays at BASE_DB (-18 dB)
## plus a per-sound trim, on top of the Master bus volume that the options
## menu slider already controls (GameState.volume). One knob, no shouting.
## The default background music (Simple and Clean) sits even lower, at
## BGM_DB (-30 dB), and yields to the Taylor Maher win song.
##
## The manager also listens to GameState's signals so the big sim events
## (task procs/completions, day start/end, Luke talking, meter danger)
## get sounds without every caller having to remember to play one.

## Base level for every one-shot. Quiet on purpose.
const BASE_DB: float = -18.0
## Default background music: Simple and Clean, looped from game start
## (menu onward). Very low — well below the SFX.
const BGM_PATH: String = "res://Sounds/Simple and Clean (Piano Version) ~ Kingdom Hearts ~ by Sam Yung.mp3"
const BGM_DB: float = -30.0
## Per-sound trims (dB, added to BASE_DB). Negative = even quieter.
const TRIMS: Dictionary = {
	"baby_cry": -3.0,
	"baby_giggle": -2.0,
	"car_drive": -6.0,
	"car_start": -4.0,
	"day_end": -2.0,
	"day_start": -2.0,
	"meter_warning": -4.0,
	"minigame_lose": -3.0,
	"minigame_win": -2.0,
	"task_complete": -2.0,
}
## Sound name -> file. The test battery checks every entry loads.
const SFX: Dictionary = {
	"step_wood_1": "res://Sounds/sfx/step_wood_1.wav",
	"step_wood_2": "res://Sounds/sfx/step_wood_2.wav",
	"step_road_1": "res://Sounds/sfx/step_road_1.wav",
	"step_road_2": "res://Sounds/sfx/step_road_2.wav",
	"step_grass_1": "res://Sounds/sfx/step_grass_1.wav",
	"step_grass_2": "res://Sounds/sfx/step_grass_2.wav",
	"baby_cry": "res://Sounds/sfx/baby_cry.wav",
	"baby_giggle": "res://Sounds/sfx/baby_giggle.wav",
	"task_proc": "res://Sounds/sfx/task_proc.wav",
	"task_complete": "res://Sounds/sfx/task_complete.wav",
	"minigame_win": "res://Sounds/sfx/minigame_win.wav",
	"minigame_lose": "res://Sounds/sfx/minigame_lose.wav",
	"purchase": "res://Sounds/sfx/purchase.wav",
	"deny": "res://Sounds/sfx/deny.wav",
	"ui_click": "res://Sounds/sfx/ui_click.wav",
	"bird_touch": "res://Sounds/sfx/bird_touch.wav",
	"luke_talk": "res://Sounds/sfx/luke_talk.wav",
	"car_start": "res://Sounds/sfx/car_start.wav",
	"car_drive": "res://Sounds/sfx/car_drive.wav",
	"meter_warning": "res://Sounds/sfx/meter_warning.wav",
	"day_start": "res://Sounds/sfx/day_start.wav",
	"day_end": "res://Sounds/sfx/day_end.wav",
}
## Tasks whose proc/complete sounds are the baby's, not the generic chimes.
const BABY_TASKS: Array[String] = ["feed_baby", "change_baby"]
## Meter-warning thresholds (per meter) + per-meter cooldown (ms).
const CORTISOL_WARN: float = 80.0
const DOPAMINE_WARN: float = 20.0
const OXYTOCIN_WARN_LOW: float = 15.0
const OXYTOCIN_WARN_HIGH: float = 85.0
const WARN_COOLDOWN_MSEC: int = 12000

## Extra dB added to BASE_DB for every sound (the single SFX knob).
## 0.0 = the designed level; the options menu's Master slider is the
## user-facing volume control on top of this.
var sfx_db_offset: float = 0.0
## Last one-shot played (name), and total play counts per name — the headless
## tests read these to prove play() routes without needing audible output.
var last_played: String = ""
var play_count: Dictionary = {}

var _streams: Dictionary = {}
var _engine: AudioStreamPlayer = null
var _music: AudioStreamPlayer = null
var _bgm: AudioStreamPlayer = null
var _warned_at: Dictionary = {}


func _ready() -> void:
	# The default background music starts with the game (menu onward).
	start_bgm()
	# GameState is autoloaded before us, so its signals exist by now.
	# (Connections are best-effort: if a signal is missing we just skip it.)
	_connect("task_procced", _on_task_procced)
	_connect("task_completed", _on_task_completed)
	_connect("day_started", _on_day_started)
	_connect("day_ended", _on_day_ended)
	# minigame_failed is NOT wired here on purpose: the MinigameLauncher
	# already plays minigame_win/minigame_lose for every game result, and
	# this signal only ever fires on that same path — wiring it would
	# double-play the lose sound.
	_connect("luke_said", _on_said)
	_connect("meters_changed", _on_meters_changed)
	_connect("dopamine_changed", _on_dopamine_changed)
	_connect("oxytocin_changed", _on_oxytocin_changed)


func _connect(sig: String, handler: Callable) -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs != null and gs.has_signal(sig):
		if not gs.is_connected(sig, handler):
			gs.connect(sig, handler)


# --- One-shots ---------------------------------------------------------------

func play(sound_name: String, pitch: float = 1.0) -> void:
	## Play a named one-shot at the standard low level. Unknown names warn
	## and no-op — a typo in a caller must never crash the game.
	var stream: AudioStream = _stream(sound_name)
	if stream == null:
		push_warning("SoundManager: unknown sound '%s'." % sound_name)
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = BASE_DB + float(TRIMS.get(sound_name, 0.0)) + sfx_db_offset
	player.pitch_scale = pitch
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
	last_played = sound_name
	play_count[sound_name] = int(play_count.get(sound_name, 0)) + 1


func has_sound(sound_name: String) -> bool:
	return SFX.has(sound_name)


func stream_for(sound_name: String) -> AudioStream:
	return _stream(sound_name)


func _stream(sound_name: String) -> AudioStream:
	if not SFX.has(sound_name):
		return null
	if not _streams.has(sound_name):
		var loaded: AudioStream = load(String(SFX[sound_name]))
		if loaded == null:
			push_warning("SoundManager: could not load %s" % String(SFX[sound_name]))
			return null
		_streams[sound_name] = loaded
	return _streams[sound_name]


## The single SFX volume knob: shifts every one-shot (and the engine loop)
## by this many dB. The Master bus slider in the options menu scales
## everything on top.
func set_sfx_db_offset(db: float) -> void:
	sfx_db_offset = db


# --- Engine loop ---------------------------------------------------------------

func start_engine() -> void:
	## The driving hum: one looping player, started once, pitch follows speed.
	if _engine != null:
		return
	var stream: AudioStream = _stream("car_drive")
	if stream == null:
		return
	var wav := stream as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_engine = AudioStreamPlayer.new()
	_engine.stream = stream
	_engine.volume_db = BASE_DB + float(TRIMS.get("car_drive", 0.0)) + sfx_db_offset
	add_child(_engine)
	_engine.play()


func set_engine_pitch(pitch: float) -> void:
	if _engine != null:
		_engine.pitch_scale = clampf(pitch, 0.5, 2.0)


func stop_engine() -> void:
	if _engine != null:
		_engine.stop()
		_engine.queue_free()
		_engine = null


func engine_running() -> bool:
	return _engine != null


# --- Music ------------------------------------------------------------------
# Two music players: _bgm is the default background music (Simple and
# Clean, looping, very low), _music is the win song (Taylor Maher, also
# looping). Only one plays at a time — starting the win song stops the
# BGM, and the win screen's exits start the BGM again.

func play_music(path: String) -> void:
	## One music track at a time, low like everything else. The win screen
	## is the only caller (Taylor Maher); nothing else plays music. The
	## background music stops so the win song is the music. Loops, like
	## the BGM — the win screen stays up and the song keeps playing.
	stop_bgm()
	stop_music()
	var stream: AudioStream = load(path)
	if stream == null:
		push_warning("SoundManager: could not load music %s" % path)
		return
	var mp3 := stream as AudioStreamMP3
	if mp3 != null:
		mp3.loop = true
	_music = AudioStreamPlayer.new()
	_music.stream = stream
	_music.volume_db = BASE_DB + sfx_db_offset
	add_child(_music)
	_music.play()


func stop_music() -> void:
	if _music != null:
		_music.stop()
		_music.queue_free()
		_music = null


func music_playing() -> bool:
	return _music != null and _music.playing


## The default background music: Simple and Clean, looped, very low
## (-30 dB). Starts with the game and plays everywhere except the win
## screen, which stops it for the Taylor Maher song.
func start_bgm() -> void:
	if _bgm != null:
		return
	var stream: AudioStream = load(BGM_PATH)
	if stream == null:
		push_warning("SoundManager: could not load BGM %s" % BGM_PATH)
		return
	var mp3 := stream as AudioStreamMP3
	if mp3 != null:
		mp3.loop = true
	_bgm = AudioStreamPlayer.new()
	_bgm.stream = stream
	_bgm.volume_db = BGM_DB
	add_child(_bgm)
	_bgm.play()


func stop_bgm() -> void:
	if _bgm != null:
		_bgm.stop()
		_bgm.queue_free()
		_bgm = null


func bgm_playing() -> bool:
	return _bgm != null and _bgm.playing


# --- GameState event hooks -------------------------------------------------------

func _on_task_procced(task_id: String) -> void:
	# Baby chores cry for attention; everything else gets the proc chime.
	if String(task_id) in BABY_TASKS:
		play("baby_cry")
	else:
		play("task_proc")


func _on_task_completed(task_id: String, _relief: float, _by: String) -> void:
	# A finished baby chore gets a giggle; everything else the chime.
	if String(task_id) in BABY_TASKS:
		play("baby_giggle")
	else:
		play("task_complete")


func _on_day_started(_day: int) -> void:
	play("day_start")


func _on_day_ended() -> void:
	play("day_end")


func _on_said(speaker: String, _line: String) -> void:
	# Only Luke's lines get the mumble — Taylor's own narration stays silent.
	if speaker == "LUKE":
		play("luke_talk")


func _warn(key: String) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_warned_at.get(key, -WARN_COOLDOWN_MSEC * 2)) < WARN_COOLDOWN_MSEC:
		return
	_warned_at[key] = now
	play("meter_warning")


func _on_meters_changed(_serotonin: float, cortisol: float) -> void:
	if cortisol >= CORTISOL_WARN:
		_warn("cortisol")


func _on_dopamine_changed(value: float) -> void:
	if value <= DOPAMINE_WARN:
		_warn("dopamine")


func _on_oxytocin_changed(value: float) -> void:
	if value <= OXYTOCIN_WARN_LOW or value >= OXYTOCIN_WARN_HIGH:
		_warn("oxytocin")
