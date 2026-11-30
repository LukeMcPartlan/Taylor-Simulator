extends SceneTree
## Headless test for the 2026-11-29 art batch (Luke's "lukesprite" commit):
##  - Luke (and Chris) walk on Luke's own Lukewalk.png sheet, not GojoWalk
##  - Kia + 2 wheels parked on the right side of the house
##  - Road tileset (source 6) painted in front of the house, under the Kia
##  - Trees/leaves tileset (source 7) with trees by the house
##  - Harriman State Park platforming area (scenes/harriman_park.tscn),
##    west of the neighbor houses: grass-top platforms up a rock mountain
##
## Run: godot --headless --script tests/test_harriman.gd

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

	# --- Main scene: Kia, road, trees ---
	var main = load("res://Main.tscn").instantiate()
	get_root().add_child(main)
	await process_frame
	await process_frame
	var decor = main.get_node("World/Decor")
	var kia = decor.get_node_or_null("kia") as Sprite2D
	_check(kia != null and kia.texture != null,
		"kia: decor node exists with texture")
	_check(kia != null and kia.position == Vector2(880, -148),
		"kia: parked right of the house at (880, -148)")
	var wf = decor.get_node_or_null("kia_wheel_front") as Sprite2D
	var wr = decor.get_node_or_null("kia_wheel_rear") as Sprite2D
	_check(wf != null and wr != null,
		"kia: both wheel sprites exist")
	_check(wf != null and wf.position == Vector2(839, -108),
		"kia: front wheel at (839, -108)")
	_check(wr != null and wr.position == Vector2(923, -108),
		"kia: rear wheel at (923, -108)")
	# Cot is still the kids bed; desk still in Taylor's room.
	var cot = decor.get_node_or_null("cot") as Sprite2D
	_check(cot != null and cot.position == Vector2(200, 32),
		"cot: still the kids bed in the basement blue room")
	var desk = decor.get_node_or_null("desk") as Sprite2D
	_check(desk != null and desk.position == Vector2(655, -353),
		"desk: still in Taylor's room with the laptop")

	# TileSet sources + painted cells.
	var bg: TileMapLayer = null
	for child in main.get_node("Physics Layer").get_children():
		if child is TileMapLayer and child.name == "Background":
			bg = child
	_check(bg != null, "main: Background layer exists")
	if bg != null:
		var ts: TileSet = bg.tile_set
		_check(ts.has_source(6), "tileset: road source 6 exists")
		_check(ts.has_source(7), "tileset: tree source 7 exists")
		var road_ok := true
		for x in range(8, 43):
			if bg.get_cell_source_id(Vector2i(x, -4)) != 6:
				road_ok = false
		_check(road_ok, "road: painted x=8..42 at y=-4 under the Kia")
		_check(bg.get_cell_source_id(Vector2i(45, -4)) == 7,
			"tree: trunk right of the Kia at (45, -4)")
		_check(bg.get_cell_source_id(Vector2i(-3, -4)) == 7,
			"tree: trunk left of the house at (-3, -4)")

	# --- Harriman State Park (own scene, instanced under World) ---
	var park = main.get_node_or_null("World/HarrimanPark")
	_check(park != null, "harriman: instanced under World")
	if park != null:
		var hl: TileMapLayer = park.get_node("Harriman")
		_check(hl != null, "harriman: TileMapLayer exists")
		if hl != null:
			# Peak platform grass tops.
			var peak_ok := true
			for x in range(-66, -60):
				if hl.get_cell_atlas_coords(Vector2i(x, -9)) != Vector2i(1, 0):
					peak_ok = false
			_check(peak_ok, "harriman: peak platform grass tops at y=-9")
			# First platform.
			var p1_ok := true
			for x in range(-43, -39):
				if hl.get_cell_atlas_coords(Vector2i(x, -4)) != Vector2i(1, 0):
					p1_ok = false
			_check(p1_ok, "harriman: first platform grass tops at y=-4")
			# Mountain rock under the peak.
			_check(hl.get_cell_atlas_coords(Vector2i(-63, -5)) == Vector2i(2, 0),
				"harriman: mountain rock under the peak")
			# Pine foliage decor on a platform.
			_check(hl.get_cell_atlas_coords(Vector2i(-46, -6)) == Vector2i(0, 1),
				"harriman: pine foliage on a platform")
			# Collision: solid tiles collide, decor does not.
			var solid_td: TileData = hl.tile_set.get_source(0).get_tile_data(Vector2i(1, 0), 0)
			_check(solid_td.get_collision_polygons_count(0) >= 1,
				"harriman: grass-top platforms have collision")
			var decor_td: TileData = hl.tile_set.get_source(0).get_tile_data(Vector2i(0, 1), 0)
			_check(decor_td.get_collision_polygons_count(0) == 0,
				"harriman: pine foliage has no collision")
			# No Harriman cell coincides with an ABOVE-GROUND main-map
			# Physics cell (the platforms must not overlap the neighbor
			# houses; sitting on the ground row y=-3 is intended).
			var phys: TileMapLayer = null
			for child in main.get_node("Physics Layer").get_children():
				if child is TileMapLayer and child.name == "Physics":
					phys = child
			var overlap_ok := true
			if phys != null:
				for cell in hl.get_used_cells():
					if cell.y < -3 and phys.get_cell_source_id(cell) != -1:
						overlap_ok = false
			_check(overlap_ok, "harriman: no cell overlaps above-ground physics")

	# --- Verdict ---
	print("checks: %d  failures: %d" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("ALL GREEN")
		quit(0)
	else:
		print("FAILURES: ", _failures)
		quit(1)
