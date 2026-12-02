extends SceneTree
## Headless test for the drivable Kia + win flow:
##  - The car does NOT exist outside Oxytocin Mode, or before the $500
##    purchase: hidden, and E does nothing.
##  - Buying the Kia (mid-run) reveals the car on the spot.
##  - E near the car swaps the player to the Kia (Taylor hides, car drives)
##  - A/D moves the car along the road and the wheels spin
##  - Reaching the end of the road fades to black first, then opens the
##    YOU WIN screen (not pole class): black background, big YOU WIN,
##    Taylor dancing, Taylor Maher song — and Paradise Mode unlocks
##    (persisted). The background music yields to the win song and comes
##    back on either exit.
##  - Play Again: car resets, Taylor returns, a fresh run starts.
##  - Back: the menu scene loads.
##  - The pole class cutscene scene is still intact (loads, has `finished`).
##
## Run: godot --headless --script tests/test_kia_drive.gd
##
## NOTE: bare autoload names (GameState, ModeManager) do not resolve when a
## script is compiled as the --script main loop, so we look the singletons up
## as untyped vars and dispatch dynamically.

var _failures: Array = []
var _checks: int = 0
var GS = null         # /root/GameState
var MM = null         # /root/ModeManager
var SM = null         # /root/SoundManager
const MODE_CLASSIC: int = 0
const MODE_OXYTOCIN: int = 7
const MODE_PARADISE: int = 8


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("PASS: ", name)
	else:
		_failures.append(name)
		printerr("FAIL: ", name)


func _set_mode(mode: int) -> void:
	MM.set_mode(mode)
	var old_hook = GS.get("mode_hook")
	if old_hook != null:
		GS.remove_child(old_hook)
		old_hook.free()
		GS.set("mode_hook", null)
	var hook = MM.create_mode()
	if hook != null:
		GS.add_child(hook)
		GS.set("mode_hook", hook)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _find_button(node: Node, text_part: String) -> Button:
	for child in node.get_children():
		if child is Button and String((child as Button).text).find(text_part) >= 0:
			return child
		var found := _find_button(child, text_part)
		if found != null:
			return found
	return null


func _cleanup_persistence() -> void:
	GS.set_kia_owned(false)
	var ul: Array = GS.get("unlocked_modes")
	ul.erase(MODE_PARADISE)
	# The Play Again path sweeps leftover dollars into savings — put the
	# bank back the way the test found it.
	GS.set("dollars", _dollars0)
	GS.set("savings", _savings0)
	GS.call("save_bank")


var _dollars0: float = 0.0
var _savings0: float = 0.0


func _run_tests() -> void:
	GS = root.get_node("/root/GameState")
	MM = root.get_node("/root/ModeManager")
	SM = root.get_node("/root/SoundManager")
	_dollars0 = float(GS.get("dollars"))
	_savings0 = float(GS.get("savings"))
	_cleanup_persistence()

	# --- Boot in CLASSIC (the default): no car anywhere ----------------------
	_set_mode(MODE_CLASSIC)
	GS.set("day_number", 0)
	GS.call("start_new_day")
	var main = load("res://Main.tscn").instantiate()
	get_root().add_child(main)
	await _frames(5)
	var car = main.get_node("World/KiaCar")
	var player = get_first_node_in_group("player")
	_check(player != null, "drive: player (Taylor) exists")
	_check(not car.visible, "gating: car hidden outside Oxytocin Mode")
	_check(not bool(car.call("is_available")),
		"gating: car not available outside Oxytocin Mode")
	car.enter_driving()
	_check(car.state == 0, "gating: E does nothing when the car doesn't exist")
	_check(player.visible, "gating: Taylor stays visible, no swap")

	# --- Oxytocin Mode, still unbought: still no car --------------------------
	_set_mode(MODE_OXYTOCIN)
	GS.call("start_new_day")
	await _frames(3)
	_check(not car.visible, "gating: car hidden in Oxytocin before purchase")
	_check(not bool(car.call("is_available")),
		"gating: car not available before purchase")
	car.enter_driving()
	_check(car.state == 0, "gating: E does nothing before purchase")

	# --- Paradise Mode: the car is ALWAYS there, no purchase needed ------------
	_set_mode(MODE_PARADISE)
	GS.set_kia_owned(false)
	GS.call("start_new_day")
	await _frames(3)
	# The car node was built under Classic/Oxy rules, so rebuild its
	# availability for the new mode the same way _ready does.
	car.call("_refresh_availability")
	_check(car.visible, "gating: car visible in Paradise without buying it")
	_check(bool(car.call("is_available")),
		"gating: car available in Paradise without buying it")

	# --- Buy the Kia mid-run: the car appears on the spot ----------------------
	GS.set("dollars", 1000.0)
	var store = load("res://scripts/modes/store_oxytocin.gd").new()
	root.add_child(store)
	var res: Dictionary = store.buy_row("kia", "kia")
	_check(bool(res.get("ok", false)), "purchase: buying the Kia works")
	_check(bool(GS.get("kia_owned")), "purchase: kia_owned set")
	store.queue_free()
	await _frames(3)
	_check(car.visible, "purchase: car appears after buying it")
	_check(bool(car.call("is_available")), "purchase: car available after buying it")

	# --- E swaps the player into the car ---------------------------------------
	car.enter_driving()
	_check(car.state == 1, "drive: E puts the car in DRIVING state")
	_check(not player.visible, "drive: Taylor hides while driving")
	_check(not player.is_physics_processing(),
		"drive: Taylor's physics off while driving")
	_check(bool(SM.call("engine_running")), "drive: engine loop starts")

	# Drive right: the car moves and the wheels spin.
	var x0: float = car.position.x
	var w0: float = car.get_node("WheelFront").rotation
	car._drive(0.5, 1.0)
	car._drive(0.5, 1.0)
	_check(car.position.x > x0, "drive: car moves right along the road")
	_check(car.get_node("WheelFront").rotation > w0,
		"drive: front wheel spins while driving")
	_check(car.get_node("WheelRear").rotation > w0,
		"drive: rear wheel spins while driving")
	_check(car.get_node("Body").flip_h,
		"drive: body faces right while driving right")
	_check(player.global_position == car.global_position,
		"drive: Taylor rides along (camera follows the car)")

	# --- Reach the end of the road: fade to black, then YOU WIN ---------------
	# (Short fade in tests so the round trip doesn't wait a real second.)
	car.fade_seconds = 0.05
	_check(not bool(GS.call("is_mode_unlocked", MODE_PARADISE)),
		"win: Paradise locked before the win")
	car.position.x = car.ROAD_END_X - 1.0
	car._drive(0.5, 1.0)
	_check(car.state == 3, "win: reaching the road end enters the WIN state")
	_check(get_root().get_node_or_null("WinScreen") == null,
		"win: screen waits for the fade (not instant)")
	_check(get_root().get_node_or_null("WinFade") != null,
		"win: fade-to-black starts at the end of the road")
	await _frames(15)
	var win = get_root().get_node_or_null("WinScreen")
	_check(win != null, "win: YOU WIN screen opens after the fade")
	_check(get_root().get_node_or_null("WinFade") == null,
		"win: fade layer is gone once the screen opens")
	_check(bool(GS.call("is_mode_unlocked", MODE_PARADISE)),
		"win: Paradise unlocks on winning")
	_check(not bool(SM.call("engine_running")), "win: engine loop stops")
	_check(bool(SM.call("music_playing")), "win: Taylor Maher song plays")
	_check(not bool(SM.call("bgm_playing")),
		"win: background music yields to the win song")
	if win != null:
		var again := _find_button(win, "PLAY AGAIN")
		var back := _find_button(win, "BACK")
		_check(again != null, "win: Play Again button exists")
		_check(back != null, "win: Back button exists")
		# --- Play Again: fresh run, car reset ----------------------------------
		again.pressed.emit()
		await _frames(3)
		_check(car.state == 0, "again: car back to PARKED after Play Again")
		_check(car.position == Vector2(880, -148),
			"again: car reset to its parking spot")
		_check(player.visible, "again: Taylor visible again")
		_check(player.is_physics_processing(),
			"again: Taylor's physics back on")
		_check(bool(GS.get("sim_running")), "again: sim running again")
		_check(int(GS.get("day_number")) == 1, "again: fresh run starts on day 1")
		_check(not bool(SM.call("music_playing")), "again: win song stops")
		_check(bool(SM.call("bgm_playing")), "again: background music comes back")
		var home = main.get_node("World/Spawns/default")
		# She falls from the marker (203,-359) to the upstairs floor
		# (~12 px below it) once physics resumes, so allow the landing.
		_check(player.global_position.distance_to(home.global_position) < 20.0,
			"again: Taylor teleported back home")

		# --- Drive to the end again, then Back ----------------------------------
		car.enter_driving()
		car.position.x = car.ROAD_END_X - 1.0
		car._drive(0.5, 1.0)
		await _frames(15)
		win = get_root().get_node_or_null("WinScreen")
		_check(win != null, "win: second win screen opens")
		if win != null:
			back = _find_button(win, "BACK")
			back.pressed.emit()
			await _frames(5)
			_check(current_scene != null
				and current_scene.name == "MainMenu",
				"menu: Back button loads the main menu")
			_check(get_root().get_node_or_null("WinScreen") == null,
				"menu: win screen gone after going to the menu")
			_check(bool(SM.call("bgm_playing")),
				"menu: background music back on the menu")

	# --- The pole class cutscene is still intact --------------------------------
	var cut = load("res://scenes/pole_class.tscn").instantiate()
	get_root().add_child(cut)
	_check(cut.has_signal("finished"), "cutscene: pole class still has finished")
	cut._finish()
	await _frames(3)
	_check(not is_instance_valid(cut), "cutscene: pole class still frees itself")

	_cleanup_persistence()

	# --- Verdict ---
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
