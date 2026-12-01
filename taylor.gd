extends CharacterBody2D
## Taylor — the player. A standard Godot CharacterBody2D platformer controller:
## gravity pulls down, move_and_slide() resolves collisions.
##
## Godot conventions:
## - `velocity` is built into CharacterBody2D; you set it, then call
##   move_and_slide() and the engine moves the body and slides along floors.
## - `is_on_floor()` is only accurate after a move_and_slide() call.
## - Input.is_action_just_pressed("ui_accept"): Godot's default input map has
##   ui_left/ui_right/ui_accept (arrows + Space/Enter). We ALSO read A/D/W
##   directly via InputEventKey so WASD works without touching the InputMap.

const SPEED = 300.0
const JUMP_VELOCITY = -400.0
## Seconds of holding jump for a full charge.
const JUMP_CHARGE_TIME = 1.0
const _UPGRADE_DEFS = preload("res://scripts/upgrade_defs.gd")


func _charge_max_mult() -> float:
	# Moon Shoes: how high a FULLY charged jump goes (tiered). 1.0 = no
	# shoes, so holding jump does nothing special.
	return _UPGRADE_DEFS.tier_fx("moon_shoes",
		GameState.upgrade_tier("moon_shoes"), "charge_mult", 1.0)


func _charged_jump_velocity(charge: float) -> float:
	## Jump velocity for a release at the given charge (0 = untapped tap =
	## the normal jump, 1 = fully charged).
	return JUMP_VELOCITY * lerpf(1.0, _charge_max_mult(), clampf(charge, 0.0, 1.0))

@onready var sprite_2d: AnimatedSprite2D = $AnimatedSprite2D

var _jump_charge: float = 0.0
var _was_jump_held: bool = false
## Footsteps: distance walked since the last step, and which variant plays
## next (alternating left/right so it never sounds like a metronome).
var _step_accum: float = 0.0
var _step_variant: int = 0
const STEP_DISTANCE: float = 110.0
var _tile_layer: TileMapLayer = null
var _bg_layer: TileMapLayer = null


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	if not GameState.sim_running:
		# End-of-day overlay (or menu): Taylor is frozen — no movement or
		# jump input until the next day starts.
		_jump_charge = 0.0
		_was_jump_held = false
		velocity.x = move_toward(velocity.x, 0, SPEED)
		move_and_slide()
		return

	# Jump: HOLD to charge (Moon Shoes), RELEASE to leap. A quick tap is an
	# uncharged jump — exactly the old hop. W/Space/Enter all count as jump.
	var jump_held := Input.is_action_pressed("ui_accept") or Input.is_key_pressed(KEY_W)
	if is_on_floor():
		if jump_held:
			_jump_charge = minf(_jump_charge + delta / JUMP_CHARGE_TIME, 1.0)
		elif _was_jump_held:
			velocity.y = _charged_jump_velocity(_jump_charge)
			_jump_charge = 0.0
	else:
		_jump_charge = 0.0
	_was_jump_held = jump_held

	var direction := Input.get_axis("ui_left", "ui_right")
	if Input.is_key_pressed(KEY_A):
		direction = -1.0
	elif Input.is_key_pressed(KEY_D):
		direction = 1.0
	if direction:
		# Combo-mom's Comfy Shoes perk can raise move speed via the mode hook.
		velocity.x = direction * SPEED * GameState.get_move_speed_mult()

		if direction < 0:
			sprite_2d.flip_h = true
		elif direction > 0:
			sprite_2d.flip_h = false
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)

	move_and_slide()
	_tick_footsteps(delta)


## Footsteps: every STEP_DISTANCE px walked on the floor plays one step,
## with the sound for the surface under Taylor's feet — wood inside the
## house, grass outside, road east of the house (x >= 800, the road
## corridor). Tile sources in the Physics layer: 1 = grass sheet,
## 2/5 = house tiles (wood), 6 = road tiles, 7 = trees.
func _tick_footsteps(delta: float) -> void:
	if not is_on_floor() or absf(velocity.x) < 10.0:
		return
	_step_accum += absf(velocity.x) * delta
	if _step_accum < STEP_DISTANCE:
		return
	_step_accum = 0.0
	_step_variant = 1 - _step_variant
	SoundManager.play("step_%s_%d" % [_surface_at_feet(), _step_variant + 1])


func _surface_at_feet() -> String:
	# The road corridor east of the house is road, whatever the tiles say
	# (road tiles are painted there too — this is belt-and-braces so the
	# car drives a logical road and walking its path sounds like road).
	if global_position.x >= 800.0:
		return "road"
	# The floor itself: road tiles (6) or house tiles (2/5) at the feet.
	# (On this branch the ground floor is the grass terrain almost
	# everywhere, so the feet check rarely decides — the wall check below
	# does the real work.)
	var layer := _physics_layer()
	if layer != null:
		var feet: Vector2i = layer.local_to_map(
			layer.to_local(global_position + Vector2(0, 18)))
		match layer.get_cell_source_id(feet):
			6:
				return "road"
			2, 5:
				return "wood"
	# Inside a house: the Background layer carries the house walls and roof
	# (sources 2/5) in the four tiles above Taylor's head. Outside there's
	# sky (or trees) up there. (One edge case: the crib at the main house's
	# west edge has a tree painted behind it, so it reads as grass.)
	var bg := _background_layer()
	if bg != null:
		for d in [32.0, 64.0, 96.0, 128.0]:
			var cell: Vector2i = bg.local_to_map(
				bg.to_local(global_position + Vector2(0, -d)))
			var src := bg.get_cell_source_id(cell)
			if src == 2 or src == 5:
				return "wood"
	return "grass"


func _physics_layer() -> TileMapLayer:
	if _tile_layer == null:
		var parent := get_parent()
		if parent != null:
			_tile_layer = parent.get_node_or_null("Physics Layer/Physics")
	return _tile_layer


func _background_layer() -> TileMapLayer:
	if _bg_layer == null:
		var parent := get_parent()
		if parent != null:
			_bg_layer = parent.get_node_or_null("Physics Layer/Background")
	return _bg_layer
