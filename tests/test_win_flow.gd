extends SceneTree
## Headless test for the win flow's roster side (no driving — see
## test_kia_drive.gd for the full drive-to-win round trip):
##  - Paradise is mode id 8, with a mode script and a main-menu card
##  - Paradise is locked by default; unlock_mode(8) unlocks it and the
##    unlock PERSISTS across a save/load round trip
##  - mode_name() is "Paradise" in Paradise Mode
##  - the Paradise mode node builds and reports the right id/tag
##  - the YOU WIN screen builds: title, dancing Taylor (pole sheet),
##    Play Again + Back buttons, Taylor Maher song loadable; the
##    background music yields to the win song and resumes on Back
##  - Simple and Clean IS the default background music now: it plays from
##    game start at -30 dB (it never plays on the win screen itself)
##
## Run: godot --headless --script tests/test_win_flow.gd
##
## NOTE: bare autoload names do not resolve when a script is compiled as
## the --script main loop, so we look the singletons up as untyped vars.

var _failures: Array = []
var _checks: int = 0
var GS = null         # /root/GameState
var MM = null         # /root/ModeManager
const MODE_OXYTOCIN: int = 7
const MODE_PARADISE: int = 8
const WIN_SONG: String = "res://Sounds/Taylor Maher - usesuno.com.mp3"
const HOME_SONG: String = "res://Sounds/Simple and Clean (Piano Version) ~ Kingdom Hearts ~ by Sam Yung.mp3"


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


func _cleanup() -> void:
	var ul: Array = GS.get("unlocked_modes")
	ul.erase(MODE_PARADISE)
	GS.call("save_bank")


func _find_label(node: Node, text_part: String) -> Label:
	for child in node.get_children():
		if child is Label and String((child as Label).text).find(text_part) >= 0:
			return child
		var found := _find_label(child, text_part)
		if found != null:
			return found
	return null


func _find_button(node: Node, text_part: String) -> Button:
	for child in node.get_children():
		if child is Button and String((child as Button).text).find(text_part) >= 0:
			return child
		var found := _find_button(child, text_part)
		if found != null:
			return found
	return null


func _run_tests() -> void:
	GS = root.get_node("/root/GameState")
	MM = root.get_node("/root/ModeManager")
	_cleanup()

	# --- Paradise is mode 8, with a script ------------------------------------
	_check(MM.Mode.PARADISE == 8, "paradise mode id is 8")
	var scripts: Dictionary = MM.MODE_SCRIPT_PATHS
	_check(String(scripts.get(8, "")).ends_with("mode_paradise.gd"),
		"mode 8 loads mode_paradise.gd")
	_check(MM.Mode.OXYTOCIN == 7, "oxytocin still id 7")
	_check(MM.Mode.DOPAMINE == 6, "dopamine still id 6")

	# --- The roster card ---------------------------------------------------------
	var card: Dictionary = {}
	for c in MM.MODE_CARDS:
		if int(c["mode"]) == MODE_PARADISE:
			card = c
	_check(not card.is_empty(), "paradise has a main-menu card")
	_check(String(card.get("locked_desc", "")).find("Kia") >= 0,
		"paradise card says how to unlock (the Kia)")
	_check(String(card.get("locked_desc", "")).find("500") >= 0,
		"paradise card mentions the $500 price")
	_check(MM.MODE_CARDS.size() == 5, "roster is 5 cards now")

	# --- Locked by default, unlocks, and PERSISTS --------------------------------
	_check(not bool(GS.call("is_mode_unlocked", MODE_PARADISE)),
		"paradise locked by default")
	GS.call("unlock_mode", MODE_PARADISE)
	_check(bool(GS.call("is_mode_unlocked", MODE_PARADISE)),
		"paradise unlocks")
	GS.call("save_bank")
	GS.set("unlocked_modes", [])
	GS.call("load_bank")
	_check(bool(GS.call("is_mode_unlocked", MODE_PARADISE)),
		"paradise unlock persists across save/load")

	# --- The mode node -------------------------------------------------------------
	_set_mode(MODE_PARADISE)
	_check(MM.call("mode_name") == "Paradise", "mode_name() is Paradise")
	var hook = GS.get("mode_hook")
	_check(hook != null, "paradise mode node builds")
	if hook != null:
		_check(int(hook.call("mode_id")) == MODE_PARADISE,
			"paradise node reports id 8")
		_check(String(hook.call("hud_tag")).find("PARADISE") >= 0,
			"paradise node has a PARADISE hud tag")

	# --- Paradise meters: serotonin + oxytocin only ------------------------------
	_check(not bool(GS.call("cortisol_enabled")),
		"paradise has no cortisol meter")
	_check(not bool(GS.call("dopamine_enabled")),
		"paradise has no dopamine meter")
	_check(bool(GS.call("oxytocin_enabled")),
		"paradise has an oxytocin meter")
	# Dopamine does not drain in Paradise; oxytocin does (at the default
	# dopamine rate). Cortisol does not climb from open tasks.
	GS.set("dopamine", 50.0)
	GS.set("oxytocin", 50.0)
	GS.set("cortisol", 0.0)
	await _frames(120)
	_check(absf(float(GS.get("dopamine")) - 50.0) < 0.01,
		"dopamine does not drain in paradise")
	_check(float(GS.get("oxytocin")) < 50.0,
		"oxytocin drains in paradise")
	_check(float(GS.get("cortisol")) <= 0.01,
		"cortisol does not climb in paradise")
	# Talking to Luke gives oxytocin here too (oxytocin is in play).
	GS.set("oxytocin", 40.0)
	GS.call("interact_luke")
	_check(absf(float(GS.get("oxytocin")) - 50.0) < 0.01,
		"talking to Luke gives +10 oxytocin in paradise")

	# --- Paradise: every upgrade unlocked at max tier ---------------------------
	# The catalog is 6 products + the Kia; all of them read max tier here
	# with no purchase. (Checked against the upgrade defs so a new product
	# is covered automatically.)
	var UPG = load("res://scripts/upgrade_defs.gd")
	var max_tier: int = int(UPG.max_tier())
	for pid in ["moon_shoes", "extra_ball", "pipes", "sponge", "good_drops", "green_zone"]:
		_check(int(GS.call("upgrade_tier", pid)) == max_tier,
			"paradise unlocks %s at max tier" % pid)

	# --- Paradise HUD: no phone button, oxy bar shown ----------------------------
	var hud = load("res://scenes/ui/hud.tscn").instantiate()
	root.add_child(hud)
	await _frames(5)
	var phone_btn = hud.get_node_or_null("PhoneButton")
	_check(phone_btn != null and not bool(phone_btn.visible),
		"paradise HUD has no phone button")
	var oxy_bar = hud.get_node_or_null("TopLeft/Panel/Margin/VBox/OxytocinBar")
	_check(oxy_bar != null and bool(oxy_bar.visible),
		"paradise HUD shows the oxytocin bar")
	var cort_bar = hud.get_node_or_null("TopLeft/Panel/Margin/VBox/CortisolBar")
	_check(cort_bar != null and not bool(cort_bar.visible),
		"paradise HUD hides the cortisol bar")
	var dop_bar = hud.get_node_or_null("TopLeft/Panel/Margin/VBox/DopamineBar")
	_check(dop_bar != null and not bool(dop_bar.visible),
		"paradise HUD hides the dopamine bar")
	hud.queue_free()
	_set_mode(MODE_OXYTOCIN)

	# --- Dopamine bar: gone in Serotonin + Classic, present in Dopamine + Oxytocin
	# Serotonin (id 5) and Classic/Cortisol (id 0) have no dopamine meter.
	# Dopamine (id 6) and Oxytocin (id 7) keep it. Paradise (id 8) never had it.
	_set_mode(5)
	_check(not bool(GS.call("dopamine_enabled")),
		"dopamine off in Serotonin Mode")
	_set_mode(0)
	_check(not bool(GS.call("dopamine_enabled")),
		"dopamine off in Classic/Cortisol Mode")
	_set_mode(6)
	_check(bool(GS.call("dopamine_enabled")),
		"dopamine on in Dopamine Mode")
	_set_mode(7)
	_check(bool(GS.call("dopamine_enabled")),
		"dopamine on in Oxytocin Mode")
	# HUD: the bar is hidden in Serotonin and Classic.
	_set_mode(5)
	var hud2 = load("res://scenes/ui/hud.tscn").instantiate()
	root.add_child(hud2)
	await _frames(5)
	var dop2 = hud2.get_node_or_null("TopLeft/Panel/Margin/VBox/DopamineBar")
	_check(dop2 != null and not bool(dop2.visible),
		"serotonin HUD hides the dopamine bar")
	hud2.queue_free()
	_set_mode(0)
	var hud3 = load("res://scenes/ui/hud.tscn").instantiate()
	root.add_child(hud3)
	await _frames(5)
	var dop3 = hud3.get_node_or_null("TopLeft/Panel/Margin/VBox/DopamineBar")
	_check(dop3 != null and not bool(dop3.visible),
		"classic HUD hides the dopamine bar")
	hud3.queue_free()

	# --- Savings multipliers: Serotonin 10%, Classic 50%, rest 100% --------------
	# Sweep $100 in each mode and check what lands in savings. The sweep
	# still happens at day end; only the rate is per-mode now.
	for m in [[5, 10.0], [0, 50.0], [6, 100.0], [7, 100.0], [8, 100.0]]:
		_set_mode(int(m[0]))
		GS.set("dollars", 100.0)
		GS.set("savings", 0.0)
		GS.call("sweep_to_savings")
		_check(absf(float(GS.get("savings")) - float(m[1])) < 0.01,
			"savings sweep in mode %d pays %s%%" % [int(m[0]), str(m[1])])
	_set_mode(MODE_OXYTOCIN)

	# --- The YOU WIN screen (unit) --------------------------------------------------
	var win = load("res://scripts/win_screen.gd").new()
	root.add_child(win)
	await _frames(3)
	_check(_find_label(win, "YOU WIN") != null, "win screen has big YOU WIN text")
	_check(_find_label(win, "Paradise") != null,
		"win screen says Paradise unlocked")
	_check(_find_button(win, "PLAY AGAIN") != null,
		"win screen has a Play Again button")
	_check(_find_button(win, "BACK") != null,
		"win screen has a Back button (Main Menu is gone)")
	var dancer: AnimatedSprite2D = null
	for child in win.get_children():
		if child is AnimatedSprite2D:
			dancer = child
	_check(dancer != null, "win screen has a dancing Taylor")
	if dancer != null:
		_check(dancer.is_playing(), "dance animation is playing")
		_check(dancer.sprite_frames != null
			and dancer.sprite_frames.get_frame_count(&"dance") == 11,
			"dance uses the 11-frame pole sheet")
	var song: AudioStream = load(WIN_SONG)
	_check(song != null, "Taylor Maher song loads for the win screen")
	var sm = root.get_node("/root/SoundManager")
	_check(bool(sm.call("music_playing")), "win screen plays the Taylor Maher song")
	_check(not bool(sm.call("bgm_playing")),
		"win screen stops the background music for Taylor Maher")
	# --- Back: the menu scene loads and the background music comes back ---------
	var back := _find_button(win, "BACK")
	back.pressed.emit()
	await _frames(5)
	_check(get_root().get_node_or_null("WinScreen") == null,
		"back: win screen gone after Back")
	_check(current_scene != null and current_scene.name == "MainMenu",
		"back: Back button loads the main menu")
	_check(bool(sm.call("bgm_playing")),
		"back: background music resumes after Back")
	_check(not bool(sm.call("music_playing")),
		"back: win song stops after Back")

	# --- Simple and Clean IS the default background music now ----------------------
	var home_song: AudioStream = load(HOME_SONG)
	_check(home_song != null, "Simple and Clean mp3 exists and loads")
	_check(absf(float(sm.BGM_DB) - -30.0) < 0.01,
		"bgm: Simple and Clean plays at -30 dB (very low)")
	_check(not String(load("res://scripts/win_screen.gd").get_source_code()
		).contains("Simple and Clean"),
		"win screen does not use Simple and Clean (BGM only, Taylor Maher here)")

	_cleanup()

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
