extends SceneTree
## Headless test for the drivable Kia:
##  - E near the car swaps the player to the Kia (Taylor hides, car drives)
##  - A/D moves the car along the road and the wheels spin
##  - Reaching the end of the road opens the "pole class" cutscene,
##    and when it finishes Taylor teleports back home and the car resets
##
## Run: godot --headless --script tests/test_kia_drive.gd

var _failures: Array = []
var _checks: int = 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("PASS: ", name)
	else:
		_failures.append(name)
		print("FAIL: ", name)


func _initialize() -> void:
	pass


var _booted := false


func _process(_delta: float) -> bool:
	if _booted:
		return false
	_booted = true
	_run_tests()
	return false


func _run_tests() -> void:
	var main = load("res://Main.tscn").instantiate()
	get_root().add_child(main)
	await process_frame
	await process_frame
	var car = main.get_node("World/KiaCar")
	var player = get_first_node_in_group("player")
	_check(player != null, "drive: player (Taylor) exists")
	_check(car.state == 0, "drive: car starts PARKED")
	_check(car.position == Vector2(880, -148),
		"drive: car starts at its parking spot")

	# E swaps the player into the car.
	car.enter_driving()
	_check(car.state == 1, "drive: E puts the car in DRIVING state")
	_check(not player.visible, "drive: Taylor hides while driving")
	_check(not player.is_physics_processing(),
		"drive: Taylor's physics off while driving")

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

	# Reach the end of the road: the pole class cutscene opens.
	car.position.x = car.ROAD_END_X - 1.0
	car._drive(0.5, 1.0)
	_check(car.state == 2, "drive: reaching the road end starts the CUTSCENE")
	var cut = get_root().get_node_or_null("PoleClass")
	_check(cut != null, "cutscene: pole class opens at the end of the road")
	if cut != null:
		# End the placeholder cutscene; the car should teleport Taylor home.
		cut._finish()
		await process_frame
		await process_frame
		_check(car.state == 0, "cutscene: car back to PARKED after the cutscene")
		_check(car.position == Vector2(880, -148),
			"cutscene: car reset to its parking spot")
		_check(player.visible, "cutscene: Taylor visible again")
		_check(player.is_physics_processing(),
			"cutscene: Taylor's physics back on")
		var home = main.get_node("World/Spawns/default")
		_check(player.global_position.distance_to(home.global_position) < 4.0,
			"cutscene: Taylor teleported back home")

	# --- Verdict ---
	print("checks: %d  failures: %d" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("ALL GREEN")
		quit(0)
	else:
		print("FAILURES: ", _failures)
		quit(1)
