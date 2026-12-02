class_name Garbage
extends Area2D
## Crumpled litter Chris drops while wandering after 2:30pm. It spawns above
## his head and falls to the floor, then sits there wobbling. Walk over it to
## pick it up: -2 cortisol each. Chris caps how many can be on the floor.

const CORTISOL_RELIEF: float = 2.0
const FALL_GRAVITY: float = 900.0
## The ball sprite is 26x26, so its center rests 13px above the floor.
const BALL_HALF_HEIGHT: float = 13.0

var _t: float = 0.0
var _spr: Sprite2D
var _falling: bool = false
var _floor_y: float = 0.0
var _vy: float = 0.0


func _ready() -> void:
	add_to_group("garbage")
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 16.0
	shape.shape = circle
	add_child(shape)
	var spr := Sprite2D.new()
	spr.texture = load("res://placeholder art/Sprites/garbage_ball.png")
	add_child(spr)
	_spr = spr
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_t += delta
	if _falling:
		_vy += FALL_GRAVITY * delta
		position.y += _vy * delta
		if position.y >= _floor_y:
			position.y = _floor_y
			_falling = false
			_vy = 0.0
	# Crumpled paper ball, slightly wobbling.
	_spr.position.y = sin(_t * 3.0) * 1.5


func drop_from_above(floor_surface_y: float) -> void:
	## Called right after spawning above Chris's head: fall with gravity
	## until landing on the floor, then sit there. floor_surface_y is the
	## floor Chris's feet are on — the ball rests ON it, so its center
	## stops one ball-radius above the surface (never buried in it).
	_floor_y = floor_surface_y - BALL_HALF_HEIGHT
	_falling = true
	_vy = 0.0


func vacuum() -> void:
	## Sucked up by the Roomba: no cortisol relief, the robot keeps the joy.
	queue_free()


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	GameState.add_cortisol(-CORTISOL_RELIEF)
	var world := get_parent()
	if world != null and world.has_method("spawn_float_text"):
		world.spawn_float_text(global_position + Vector2(0, -40),
			"-2 cortisol", Color(0.6, 1.0, 0.6))
	queue_free()
