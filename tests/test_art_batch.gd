extends SceneTree
## Headless test for the 2026-11-29 art batch (Luke's "lukesprite" commit):
##  - Luke (and Chris) walk on Luke's own Lukewalk.png sheet, not GojoWalk
##  - Kia + 2 wheels parked on the right side of the house
##  - Road tileset (source 6) painted in front of the house, under the Kia
##  - Trees/leaves tileset (source 7) with trees by the house
##  - Luke is the same size as Taylor (sprite scale 1)
##  - Kia is drivable: E near it swaps the player to the car
##
## Run: godot --headless --script tests/test_art_batch.gd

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
	# --- Lukewalk sprites ---
	var luke_src: String = FileAccess.get_file_as_string("res://scripts/luke.gd")
	_check(luke_src.contains("Lukewalk.png"),
		"luke: uses Lukewalk.png")
	_check(not luke_src.contains("GojoWalk"),
		"luke: no longer references GojoWalk")
	var chris_src: String = FileAccess.get_file_as_string("res://scripts/chris.gd")
	_check(chris_src.contains("Lukewalk.png"),
		"chris: uses Lukewalk.png (same sheet as Luke, tinted black)")
	_check(not chris_src.contains("GojoWalk"),
		"chris: no longer references GojoWalk")

	# --- Main scene: KiaCar (drivable), road, trees ---
	var main = load("res://Main.tscn").instantiate()
	get_root().add_child(main)
	await process_frame
	await process_frame
	var car = main.get_node_or_null("World/KiaCar")
	_check(car != null, "kia: KiaCar node exists")
	_check(car != null and car.position == Vector2(880, -148),
		"kia: parked right of the house at (880, -148)")
	var body = car.get_node_or_null("Body") as Sprite2D
	_check(body != null and body.texture != null,
		"kia: body sprite exists with texture")
	var wf = car.get_node_or_null("WheelFront") as Sprite2D
	var wr = car.get_node_or_null("WheelRear") as Sprite2D
	_check(wf != null and wr != null,
		"kia: both wheel sprites exist")
	_check(wf != null and wf.position == Vector2(-41, 40),
		"kia: front wheel at (-41, 40) relative to the car")
	_check(wr != null and wr.position == Vector2(43, 40),
		"kia: rear wheel at (43, 40) relative to the car")
	_check(car.get_node_or_null("InteractArea") != null,
		"kia: interact area exists for the E prompt")
	var decor = main.get_node("World/Decor")
	_check(decor.get_node_or_null("kia") == null,
		"kia: no longer a static decor sprite")
	# Harriman Park is gone.
	_check(main.get_node_or_null("World/HarrimanPark") == null,
		"harriman: park object removed from the scene")
	_check(not FileAccess.file_exists("res://scenes/harriman_park.tscn"),
		"harriman: park scene file deleted")
	_check(not FileAccess.file_exists("res://Tiles/harriman_tiles.png"),
		"harriman: park tileset deleted")

	# --- Luke is the same size as Taylor ---
	var luke = load("res://scripts/luke.gd").new()
	get_root().add_child(luke)
	await process_frame
	var luke_spr: AnimatedSprite2D = null
	for c in luke.get_children():
		if c is AnimatedSprite2D:
			luke_spr = c
	_check(luke_spr != null, "luke: has a walk sprite")
	_check(luke_spr != null and luke_spr.scale == Vector2(1, 1),
		"luke: sprite scale 1, same size as Taylor")
	var chris = load("res://scripts/chris.gd").new()
	get_root().add_child(chris)
	await process_frame
	var chris_spr: AnimatedSprite2D = null
	for c in chris.get_children():
		if c is AnimatedSprite2D:
			chris_spr = c
	_check(chris_spr != null, "chris: has a walk sprite")
	_check(chris_spr != null and chris_spr.scale == Vector2(1, 1),
		"chris: sprite scale 1, same size as everyone else")
	# Cot is still the kids bed; desk still in Taylor's room.
	var cot = decor.get_node_or_null("cot") as Sprite2D
	_check(cot != null and cot.position == Vector2(200, 32),
		"cot: still the kids bed in the basement blue room")
	var desk = decor.get_node_or_null("desk") as Sprite2D
	_check(desk != null and desk.position == Vector2(655, -353),
		"desk: still in Taylor's room with the laptop")

	# TileSet sources + painted cells.
	var phys: TileMapLayer = main.get_node("Physics Layer/Physics")
	var bg: TileMapLayer = null
	for child in main.get_node("Physics Layer").get_children():
		if child is TileMapLayer and child.name == "Background":
			bg = child
	_check(bg != null, "main: Background layer exists")
	if bg != null:
		var ts: TileSet = bg.tile_set
		_check(ts.has_source(6), "tileset: road source 6 exists")
		_check(ts.has_source(7), "tileset: tree source 7 exists")
		_check(ts.has_source(8), "tileset: city source 8 exists")
		# Road: 50 tiles on the PHYSICS layer at row -3, starting just
		# right of the house (x=26) — never into the house, never on the
		# Background layer anymore.
		var road_ok := true
		for x in range(26, 76):
			if phys.get_cell_source_id(Vector2i(x, -3)) != 6:
				road_ok = false
		_check(road_ok, "road: 50 tiles on Physics at row -3, x=26..75")
		var road_on_bg := false
		for cell in bg.get_used_cells():
			if bg.get_cell_source_id(cell) == 6:
				road_on_bg = true
		_check(not road_on_bg, "road: no road tiles left on Background")
		_check(phys.get_cell_source_id(Vector2i(25, -3)) != 6,
			"road: does not extend into the house (x=25 is not road)")
		_check(phys.get_cell_source_id(Vector2i(8, -3)) != 6,
			"road: old house-side stretch is gone")
		# The road tiles carry full-square collision (they ARE the ground).
		var road_src = ts.get_source(6) as TileSetAtlasSource
		_check(road_src.get_tile_data(Vector2i(0, 0), 0).get_collision_polygons_count(0) > 0,
			"road: tiles have collision (solid ground)")
		_check(bg.get_cell_source_id(Vector2i(45, -4)) == 7,
			"tree: trunk right of the Kia at (45, -4)")
		_check(bg.get_cell_source_id(Vector2i(-3, -4)) == 7,
			"tree: trunk left of the house at (-3, -4)")
		# Small city at the end of the road (x=76..82, on the ground).
		_check(bg.get_cell_source_id(Vector2i(76, -4)) == 8,
			"city: building base at the road end (76, -4)")
		_check(bg.get_cell_source_id(Vector2i(76, -6)) == 8,
			"city: 3-story building rises at the road end")
		_check(bg.get_cell_source_id(Vector2i(78, -4)) == 8,
			"city: shop at the road end (78, -4)")
		_check(bg.get_cell_source_id(Vector2i(82, -4)) == 8,
			"city: last building at (82, -4)")

	# --- Verdict ---
	print("checks: %d  failures: %d" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("ALL GREEN")
		quit(0)
	else:
		print("FAILURES: ", _failures)
		quit(1)
