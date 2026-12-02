extends SceneTree
## Headless test for the SoundManager + footsteps:
##  - every named SFX loads a real AudioStream, and play() routes without
##    error (headless audio is a dummy driver — this proves the calls are
##    wired and the files exist, NOT that a speaker makes noise)
##  - unknown sound names warn and no-op instead of crashing
##  - the engine loop starts/stops and takes a pitch
##  - the default background music (Simple and Clean) plays from game start
##    at -30 dB, yields to the Taylor Maher win song, and resumes after it
##  - footstep surfaces: wood inside the house, grass in the yard,
##    road east of the house (x >= 800)
##  - walking actually triggers steps (hold right, steps play)
##
## Run: godot --headless --script tests/test_sound.gd
##
## NOTE: bare autoload names do not resolve when a script is compiled as
## the --script main loop, so we look the singletons up as untyped vars.

var _failures: Array = []
var _checks: int = 0
var GS = null         # /root/GameState
var SM = null         # /root/SoundManager


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("PASS: ", name)
	else:
		_failures.append(name)
		printerr("FAIL: ", name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run_tests() -> void:
	GS = root.get_node("/root/GameState")
	SM = root.get_node("/root/SoundManager")
	_check(SM != null, "sound: SoundManager autoload exists")

	# --- Every SFX loads and plays ----------------------------------------------
	var names: Array = SM.SFX.keys()
	_check(names.size() >= 20, "sound: at least 20 SFX defined")
	var all_loaded := true
	for n in names:
		if SM.call("stream_for", String(n)) == null:
			all_loaded = false
			printerr("  missing stream: ", n)
	_check(all_loaded, "sound: every SFX stream loads")
	for n in names:
		SM.call("play", String(n))
	_check(String(SM.get("last_played")) == String(names[names.size() - 1]),
		"sound: play() routes and records the last sound")
	var counts: Dictionary = SM.get("play_count")
	var all_played := true
	for n in names:
		if int(counts.get(String(n), 0)) < 1:
			all_played = false
	_check(all_played, "sound: every SFX played at least once without error")

	# --- Unknown names are safe ---------------------------------------------------
	var before: String = String(SM.get("last_played"))
	SM.call("play", "no_such_sound")
	_check(String(SM.get("last_played")) == before,
		"sound: unknown name warns and no-ops")

	# --- Engine loop ---------------------------------------------------------------
	SM.call("start_engine")
	_check(bool(SM.call("engine_running")), "sound: engine loop starts")
	SM.call("set_engine_pitch", 1.4)
	SM.call("start_engine")  # second start is a no-op, not a second player
	SM.call("stop_engine")
	_check(not bool(SM.call("engine_running")), "sound: engine loop stops")

	# --- Default background music: Simple and Clean, very low -------------------
	_check(bool(SM.call("bgm_playing")), "bgm: Simple and Clean plays by default")
	_check(absf(float(SM.BGM_DB) - -30.0) < 0.01,
		"bgm: background music is -30 dB (well below the -18 dB SFX)")
	SM.call("stop_bgm")
	_check(not bool(SM.call("bgm_playing")), "bgm: stops")
	SM.call("start_bgm")
	_check(bool(SM.call("bgm_playing")), "bgm: starts again")
	SM.call("start_bgm")  # second start is a no-op, not a second player
	_check(bool(SM.call("bgm_playing")), "bgm: double start is a no-op")
	# The win song yields the BGM, then the BGM comes back.
	SM.call("play_music", "res://Sounds/Taylor Maher - usesuno.com.mp3")
	_check(not bool(SM.call("bgm_playing")), "bgm: win song stops the BGM")
	_check(bool(SM.call("music_playing")), "bgm: win song plays instead")
	# The win song LOOPS: the win screen stays up and the song keeps playing.
	var win_stream = load("res://Sounds/Taylor Maher - usesuno.com.mp3") as AudioStreamMP3
	_check(win_stream != null and win_stream.loop, "bgm: win song loops")
	SM.call("stop_music")
	SM.call("start_bgm")
	_check(bool(SM.call("bgm_playing")), "bgm: resumes after the win song")
	_check(not bool(SM.call("music_playing")), "bgm: win song is gone")

	# --- Volumes are low by design ----------------------------------------------------
	_check(absf(float(SM.BASE_DB) - -18.0) < 0.01,
		"sound: base level is -18 dB")

	# --- Footstep surfaces --------------------------------------------------------------
	var main = load("res://Main.tscn").instantiate()
	get_root().add_child(main)
	await _frames(5)
	var player = get_first_node_in_group("player")
	_check(player != null, "steps: player exists")
	player.global_position = Vector2(-560, -96)  # laundry, inside house 2
	_check(String(player.call("_surface_at_feet")) == "wood",
		"steps: house floor is wood")
	player.global_position = Vector2(198, -346)  # upstairs bed
	_check(String(player.call("_surface_at_feet")) == "wood",
		"steps: upstairs floor is wood")
	player.global_position = Vector2(-2500, -96)  # open yard, west
	_check(String(player.call("_surface_at_feet")) == "grass",
		"steps: yard is grass")
	player.global_position = Vector2(-1760, 64)  # pond bowl / basement toilet
	_check(String(player.call("_surface_at_feet")) == "grass",
		"steps: pond bowl is grass")
	player.global_position = Vector2(1000, -96)  # road corridor
	_check(String(player.call("_surface_at_feet")) == "road",
		"steps: road corridor is road")

	# --- Walking actually plays steps ------------------------------------------------------
	player.global_position = Vector2(-560, -96)
	player.velocity = Vector2.ZERO
	var steps_before := 0
	for n in SM.get("play_count").keys():
		if String(n).begins_with("step_"):
			steps_before += int(SM.get("play_count")[n])
	Input.action_press("ui_right")
	# Headless frames run ~7ms apart: 90 frames ≈ 0.6s ≈ 180 px = 1+ steps.
	await _frames(90)
	Input.action_release("ui_right")
	var steps_after := 0
	for n in SM.get("play_count").keys():
		if String(n).begins_with("step_"):
			steps_after += int(SM.get("play_count")[n])
	_check(steps_after > steps_before, "steps: walking plays footstep sounds")

	print("checks: %d  failures: %d" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("ALL GREEN")
		quit(0)
	else:
		print("FAILURES: ", _failures)
		quit(1)


func _initialize() -> void:
	pass


var _booted := false


func _process(_delta: float) -> bool:
	if _booted:
		return false
	_booted = true
	_run_tests()
	return false
