extends SceneTree
## Regression guard for Main.tscn's ParallaxBG (2026-10-04):
##  - ParallaxBG must exist and be a ParallaxBackground with layer == -100.
##    Luke's art commits dropped `layer = -100` twice (the background then
##    drew OVER the game world); restoring it was manual both times, so this
##    test pins the value instead of a third hand-fix.
##  - Every ParallaxLayer under it must keep motion_scale.y == 1, which is
##    what makes vertical placement WYSIWYG in the editor.
##  - The layer roster (Sky, Sun, Clouds, Mountains, Hills, Forest) is
##    snapshotted so an accidental deletion shows up here, not in-game.
##
## Run: godot --headless --script tests/test_parallax_layer.gd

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
	_run.call_deferred()
	return false


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var packed: PackedScene = load("res://Main.tscn")
	_check(packed != null, "parallax: Main.tscn loads")
	if packed == null:
		_finish()
		return
	var main: Node = packed.instantiate()
	root.add_child(main)
	await _frames(3)

	var bg = main.get_node_or_null("ParallaxBG")
	_check(bg != null, "parallax: ParallaxBG exists in Main.tscn")
	if bg == null:
		_finish()
		return
	_check(bg is ParallaxBackground, "parallax: ParallaxBG is a ParallaxBackground")
	_check((bg as ParallaxBackground).layer == -100,
		"parallax: ParallaxBG.layer == -100 (got %d)" % (bg as ParallaxBackground).layer)

	var layers: Array = []
	for child in bg.get_children():
		if child is ParallaxLayer:
			layers.append(child)
	var names: Array = []
	for layer in layers:
		names.append(String((layer as Node).name))
	names.sort()
	var expected := ["Clouds", "Forest", "Hills", "Mountains", "Sky", "Sun"]
	_check(names == expected,
		"parallax: layer roster intact (got %s)" % str(names))
	for layer in layers:
		var lname := String((layer as Node).name)
		_check(abs((layer as ParallaxLayer).motion_scale.y - 1.0) < 0.001,
			"parallax: %s motion_scale.y == 1 (WYSIWYG vertical placement)" % lname)
		var has_sprite := false
		for sub in (layer as Node).get_children():
			if sub is Sprite2D:
				has_sprite = true
		_check(has_sprite, "parallax: %s has a Sprite2D child" % lname)

	_finish()


func _finish() -> void:
	print("----")
	print("checks: %d  failures: %d" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("ALL GREEN")
	else:
		print("FAILURES: ", _failures)
	quit(1 if not _failures.is_empty() else 0)
