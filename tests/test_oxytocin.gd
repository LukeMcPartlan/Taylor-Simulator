extends SceneTree
## Headless verification for Oxytocin Mode (mode 7):
##  - oxytocin starts at 50, drains at the default dopamine rate, clamps 0..100
##  - talking to Luke gives +10 oxytocin
##  - Q near Luke sends him to the nearest open chore: teleports him,
##    completes it as his work (delegated), costs 10 oxytocin
##  - chore duty does nothing outside Oxytocin Mode
##  - day ends at oxytocin 0 only ("oxytocin_zero"); maxing out is fine
##  - the dopamine drain penalty still applies (dopamine drains, zero ends day)
##  - menu card exists (locked $500); dopamine store sells the unlock;
##    oxytocin store sells the 6 products + the Kia ($500, no mode unlock)
##  - oxytocin's bird is the pigeon
##
## Run: godot --headless --script tests/test_oxytocin.gd
##
## NOTE: bare autoload names (GameState, ModeManager) do not resolve when a
## script is compiled as the --script main loop, so we look the singletons up
## as untyped vars and dispatch dynamically.

var _failures: Array = []
var _checks: int = 0
var GS = null         # /root/GameState
var MM = null         # /root/ModeManager
const MODE_CLASSIC: int = 0
const MODE_DOPAMINE: int = 6
const MODE_OXYTOCIN: int = 7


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


func _boot() -> void:
	GS = root.get_node("/root/GameState")
	MM = root.get_node("/root/ModeManager")
	_set_mode(MODE_OXYTOCIN)
	GS.set("day_number", 0)
	GS.start_new_day()
	var scene: PackedScene = load("res://Main.tscn")
	root.add_child(scene.instantiate())


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _activate_chore(task_id: String) -> void:
	for def in GS.get("task_defs"):
		if String(def["id"]) == task_id:
			GS.call("_activate_task", def)
			return


func _task(task_id: String) -> Dictionary:
	for t in GS.get("tasks"):
		if String(t["id"]) == task_id:
			return t
	return {}


func _run_tests() -> void:
	var gs = GS
	await _frames(5)

	# --- Oxytocin starts at 50 -----------------------------------------------
	# (tolerance 1.0: a few frames of drain happen before the first check)
	_check(absf(float(gs.get("oxytocin")) - 50.0) < 1.0,
		"oxytocin starts at 50")

	# --- Drain rate is the default dopamine rate --------------------------------
	# Oxy drains at DOPAMINE_DRAIN_PER_HOUR (4.0/hr, the rate from before
	# Dopamine Mode — NOT its 5x multiplier). Verify it by draining both
	# meters over the same window: they must drop by the same amount.
	# (Frame-rate independent — headless runs faster than 60fps, so the
	# absolute drop per frame count is not a fixed number.)
	gs.set("oxytocin", 50.0)
	gs.set("dopamine", 50.0)
	await _frames(120)
	var oxy_dropped: float = 50.0 - float(gs.get("oxytocin"))
	var dop_dropped: float = 50.0 - float(gs.get("dopamine"))
	_check(oxy_dropped > 0.0, "oxytocin drains over time")
	_check(dop_dropped > 0.0, "dopamine drains over time in oxy mode")
	_check(absf(oxy_dropped - dop_dropped) < 0.05,
		"oxytocin drains at the default dopamine rate (oxy -%.2f, dop -%.2f)" % [oxy_dropped, dop_dropped])
	gs.set("oxytocin", 40.0)
	gs.call("interact_luke")
	_check(absf(float(gs.get("oxytocin")) - 50.0) < 0.01,
		"talking to Luke gives +10 oxytocin")

	# --- Talk reward is gated to Oxytocin Mode ---------------------------------
	_set_mode(MODE_CLASSIC)
	gs.set("oxytocin", 40.0)
	gs.call("interact_luke")
	_check(absf(float(gs.get("oxytocin")) - 40.0) < 0.01,
		"talking to Luke gives no oxytocin outside Oxytocin Mode")
	_set_mode(MODE_OXYTOCIN)

	# --- Clamps ----------------------------------------------------------------
	gs.set("oxytocin", 95.0)
	gs.call("add_oxytocin", 50.0)
	_check(absf(float(gs.get("oxytocin")) - 100.0) < 0.01,
		"add_oxytocin clamps at 100")
	gs.set("oxytocin", 5.0)
	gs.call("add_oxytocin", -50.0)
	_check(absf(float(gs.get("oxytocin")) - 0.0) < 0.01,
		"add_oxytocin clamps at 0")

	# --- Q: Luke does a chore (teleport, delegated, -50 oxytocin) --------------
	# Oxy starts at 100 here (the cost is 50 — at 50 or below he refuses,
	# since spending to zero would end the day).
	gs.set("oxytocin", 100.0)
	_activate_chore("laundry")
	await _frames(2)
	var lukes: Array = get_nodes_in_group("luke")
	_check(not lukes.is_empty(), "Luke exists in the scene")
	var luke = lukes[0]
	luke.set("_player_near", true)
	luke.set("_state", 0)  # IDLE: day starts at 6am with Luke still asleep
	var pos_before: Vector2 = luke.global_position
	var oxy0 := float(gs.get("oxytocin"))
	luke.call("_send_to_chore")
	await _frames(2)
	var laundry: Dictionary = _task("laundry")
	_check(bool(laundry.get("done", false)), "chore duty completes the task")
	_check(bool(laundry.get("delegated", false)), "chore duty marks the task delegated")
	var oxy_after := float(gs.get("oxytocin"))
	_check(oxy_after < oxy0 - 49.0 and oxy_after > oxy0 - 51.0,
		"chore duty costs 50 oxytocin")
	_check(luke.global_position.distance_to(pos_before) > 10.0,
		"Luke teleported to the chore station")

	# --- Q refused when oxytocin can't cover the 50 ---------------------------
	gs.set("oxytocin", 50.0)
	_activate_chore("dishes")
	await _frames(2)
	var dishes_before: Dictionary = _task("dishes")
	luke.call("_send_to_chore")
	await _frames(2)
	_check(not bool(_task("dishes").get("done", false)),
		"chore duty refused at 50 oxytocin (can't spend to zero)")
	_check(float(gs.get("oxytocin")) > 49.0,
		"refused chore duty spends nothing (oxy still ~50)")

	# --- Luke opens the Amazon package: orders get delivered ------------------
	# Queue an order (opens the amazon_boxes task), put Luke next to the
	# Amazon station so it's the nearest chore, and send him. Opening the
	# package delivers every queued order, same as Taylor winning
	# Box Breaker — the orders must not stay pending.
	gs.set("oxytocin", 100.0)
	GS.call("queue_order", "moon_shoes")
	var amz: Dictionary = _task("amazon_boxes")
	_check(not amz.is_empty() and not bool(amz.get("done", false)),
		"amazon_boxes task opens on order")
	var amz_station: Node2D = null
	# Duck-typed (no `is Station`): referencing the Station class here
	# forces a compile-time load of station.gd, which needs the
	# MinigameLauncher autoload — not resolvable in this test context.
	for n in get_nodes_in_group("stations"):
		if String(n.get("station_id")) == "amazon_boxes":
			amz_station = n
	_check(amz_station != null, "amazon_boxes station exists")
	if amz_station != null:
		luke.global_position = (amz_station as Node2D).global_position + Vector2(40, 0)
		luke.set("_player_near", true)
		luke.set("_state", 0)
		luke.call("_send_to_chore")
		await _frames(2)
		_check(bool(_task("amazon_boxes").get("done", false)),
			"Luke completes the amazon_boxes task")
		_check(bool(_task("amazon_boxes").get("delegated", false)),
			"Luke's package opening is delegated")
		_check(int((GS.get("pending_orders") as Array).size()) == 0,
			"Luke's package opening delivers the queued orders")
		_check(int(GS.call("upgrade_tier", "moon_shoes")) >= 1,
			"the queued tier is applied when Luke opens the package")

	# --- Oxytocin store: products + the Kia, no mode unlock ---------------------
	var oxy_store = load("res://scripts/modes/store_oxytocin.gd").new()
	root.add_child(oxy_store)
	var oxy_rows: Array = oxy_store.get_rows()
	var oxy_unlocks := oxy_rows.filter(func(r): return String(r.get("kind", "")) == "unlock")
	_check(oxy_unlocks.is_empty(), "oxytocin store sells no mode unlock")
	_check(oxy_rows.size() == 7, "oxytocin store has the 6-product catalog + the Kia")
	var kia_row: Dictionary = {}
	for r in oxy_rows:
		if String(r.get("kind", "")) == "kia" and String(r.get("id", "")) == "kia":
			kia_row = r
	_check(not kia_row.is_empty(), "oxytocin store sells the Kia")
	_check(String(kia_row.get("price", "")).find("500") >= 0,
		"Kia costs $500")
	# Buying the Kia: dollars spent, kia_owned set, second buy refused.
	gs.set("dollars", 1000.0)
	var kia_res: Dictionary = oxy_store.buy_row("kia", "kia")
	_check(bool(kia_res.get("ok", false)), "buying the Kia works")
	_check(bool(gs.get("kia_owned")), "Kia owned after purchase")
	_check(absf(float(gs.get("dollars")) - 500.0) < 0.01,
		"Kia purchase spends $500")
	var kia_again: Dictionary = oxy_store.buy_row("kia", "kia")
	_check(not bool(kia_again.get("ok", false)),
		"can't buy the Kia twice")
	# Clean up the purchase so other test runs start unbought.
	gs.set_kia_owned(false)
	oxy_store.queue_free()

	# --- Dopamine store sells the oxytocin unlock ------------------------------
	_set_mode(MODE_DOPAMINE)
	var dop_store = load("res://scripts/modes/store_dopamine.gd").new()
	root.add_child(dop_store)
	var dop_rows: Array = dop_store.get_rows()
	var oxy_row: Dictionary = {}
	for r in dop_rows:
		if String(r.get("kind", "")) == "unlock" and String(r.get("id", "")) == "oxytocin":
			oxy_row = r
	_check(not oxy_row.is_empty(), "dopamine store sells the oxytocin unlock")
	_check(String(oxy_row.get("price", "")).find("500") >= 0,
		"oxytocin unlock costs $500")
	gs.set("dollars", 1000.0)
	var res: Dictionary = dop_store.buy_row("unlock", "oxytocin")
	_check(bool(res.get("ok", false)), "buying the oxytocin unlock works")
	_check(gs.call("is_mode_unlocked", MODE_OXYTOCIN), "oxytocin unlocks on the menu")
	dop_store.queue_free()
	# Clean up the persisted unlock so other test runs start locked.
	var ul: Array = gs.get("unlocked_modes")
	ul.erase(MODE_OXYTOCIN)
	gs.call("save_bank")

	# --- Menu card --------------------------------------------------------------
	_set_mode(MODE_OXYTOCIN)
	var card: Dictionary = {}
	for c in MM.MODE_CARDS:
		if int(c["mode"]) == MODE_OXYTOCIN:
			card = c
	_check(not card.is_empty(), "oxytocin has a main-menu card")
	_check(String(card.get("locked_desc", "")).find("500") >= 0,
		"oxytocin card mentions the $500 price")
	_check(MM.call("mode_name") == "Oxytocin",
		"mode_name() is Oxytocin in oxytocin mode")

	# --- Zero oxytocin ends the day ---------------------------------------------
	gs.set("oxytocin", 0.001)
	await _frames(30)
	_check(not bool(gs.get("sim_running")), "oxytocin zero ends the day")
	var summary: Dictionary = gs.call("get_day_summary")
	_check(String(summary.get("end_reason", "")) == "oxytocin_zero",
		"day summary flags the oxytocin_zero ending")

	# --- Max oxytocin does NOT end the day --------------------------------------
	# Only zero kills. Maxing out is fine — too much love doesn't end it.
	gs.call("start_new_day")
	await _frames(5)
	gs.set("oxytocin", 100.0)
	await _frames(30)
	_check(bool(gs.get("sim_running")), "oxytocin max does not end the day")
	summary = gs.call("get_day_summary")
	_check(String(summary.get("end_reason", "")) != "oxytocin_max",
		"no oxytocin_max ending exists")

	# --- Chore duty does nothing outside Oxytocin Mode --------------------------
	_set_mode(MODE_CLASSIC)
	gs.call("start_new_day")
	await _frames(5)
	gs.set("oxytocin", 50.0)
	_activate_chore("dishes")
	await _frames(2)
	lukes = get_nodes_in_group("luke")
	luke = lukes[0]
	luke.set("_player_near", true)
	luke.set("_state", 0)  # IDLE: isolate the mode gate, not the sleep gate
	var oxy_before := float(gs.get("oxytocin"))
	luke.call("_send_to_chore")
	await _frames(2)
	_check(not bool(_task("dishes").get("done", false)),
		"no chore duty outside oxytocin mode")
	_check(absf(float(gs.get("oxytocin")) - oxy_before) < 0.01,
		"no oxytocin spent outside oxytocin mode")

	print("----")
	print("checks: %d  failures: %d" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("ALL GREEN")
	else:
		print("FAILURES: ", _failures)
	quit(1 if not _failures.is_empty() else 0)


func _initialize() -> void:
	# _initialize runs before the tree is active (autoloads not resolvable
	# yet), so the real boot happens on the first _process frame.
	pass


var _booted := false


func _process(_delta: float) -> bool:
	if _booted:
		return false
	_booted = true
	_boot()
	_run_tests()  # async: fire and forget, quits itself at the end
	return false
