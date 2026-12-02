extends Node2D
## The red Kia Soul — Taylor's car, parked on the right side of the house.
## Walk up, press E, and you ARE the Kia: A/D (or arrow keys) drives it
## along the road. The wheels spin while it moves. Reach the end of the
## road and the "YOU WIN" screen plays, then Paradise Mode unlocks.
##
## The car only EXISTS in Oxytocin Mode, and only after Taylor buys it for
## $500 at the oxytocin laptop. Until then the node hides itself and ignores
## input. In every other mode there is no car at all. (The old "pole class"
## cutscene is kept intact — _start_cutscene() still works — but the road
## end now means winning, not pole class.)
##
## The car is a plain Node2D (no physics body): it drives on the road at a
## fixed height, so it just moves in x. While driving, Taylor is hidden and
## her physics is off — but her position tracks the car, because the
## Camera2D is her child and has to follow the drive.

enum State { PARKED, DRIVING, CUTSCENE, WIN }

const PARK_POS := Vector2(880, -148)
const ROAD_START_X := 840.0   # road left end (world x 832, just right of the house)
const ROAD_END_X := 2400.0    # road right end (world x 2400), at the small city
const MAX_SPEED := 320.0
const ACCEL := 700.0
const WHEEL_RADIUS := 10.0
const INTERACT_RADIUS := 72.0

var state: int = State.PARKED
var _speed := 0.0
var _player: Node2D = null
var _player_near := false
var _prompt: Label
## True only in Oxytocin Mode once the Kia has been bought — or always in
## Paradise Mode, where the car is the reward and never needs buying.
## Until then the car is hidden and inert — it does not exist yet.
var _available := false
var _area: Area2D
## Fade-to-black length (seconds) before the YOU WIN screen opens.
## Tests shorten this so the win round trip doesn't wait a real second.
var fade_seconds: float = 1.0

@onready var _body: Sprite2D = $Body
@onready var _wheel_f: Sprite2D = $WheelFront
@onready var _wheel_r: Sprite2D = $WheelRear


func _refresh_availability() -> void:
	## Recompute whether the car exists right now. The car only exists in
	## Oxytocin Mode after the $500 purchase — except in Paradise, where it
	## is ALWAYS available (the reward for winning). In any other mode —
	## or before the purchase — hide it and stay inert. A mid-run purchase
	## reveals it through the kia_purchased signal.
	_available = ModeManager.current_mode == ModeManager.Mode.PARADISE \
		or (ModeManager.current_mode == ModeManager.Mode.OXYTOCIN \
		and GameState.kia_owned)
	if _available:
		show()
	else:
		hide()


func _ready() -> void:
	add_to_group("kia_car")
	_refresh_availability()
	GameState.kia_purchased.connect(_on_kia_purchased)
	# Interact zone: an Area2D that notices Taylor walking up.
	var area := Area2D.new()
	area.name = "InteractArea"
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = INTERACT_RADIUS
	shape.shape = circle
	area.add_child(shape)
	add_child(area)
	_area = area
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)
	# Prompt label, above the car.
	_prompt = Label.new()
	_prompt.name = "Prompt"
	_prompt.position = Vector2(-90, -150)
	_prompt.size = Vector2(220, 24)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.modulate = Color(1, 1, 0.6)
	_prompt.hide()
	add_child(_prompt)


## The Kia was just bought at the laptop: reveal the car (Oxytocin only).
## If Taylor is already standing in the interact zone, the prompt appears
## right away — no need to walk out and back in.
func _on_kia_purchased() -> void:
	if ModeManager.current_mode != ModeManager.Mode.OXYTOCIN:
		return
	_available = true
	show()
	if _area != null:
		for body in _area.get_overlapping_bodies():
			if body.is_in_group("player"):
				_player_near = true
				_prompt.text = "E — Drive the Kia"
				_prompt.show()
				return


## True when the car exists and can be driven (Oxytocin Mode + purchased).
func is_available() -> bool:
	return _available


func _physics_process(delta: float) -> void:
	if state != State.DRIVING:
		return
	var direction := Input.get_axis("ui_left", "ui_right")
	if Input.is_key_pressed(KEY_A):
		direction = -1.0
	elif Input.is_key_pressed(KEY_D):
		direction = 1.0
	_drive(delta, direction)


## One step of driving, given a -1/0/1 direction. Split out from
## _physics_process so tests can drive the car without real key input.
func _drive(delta: float, direction: float) -> void:
	if direction != 0.0:
		_speed = move_toward(_speed, direction * MAX_SPEED, ACCEL * delta)
		# Face the way we're driving (the art faces left by default).
		_body.flip_h = direction > 0.0
	else:
		_speed = move_toward(_speed, 0.0, ACCEL * delta)
	position.x = clampf(position.x + _speed * delta, ROAD_START_X, ROAD_END_X)
	# Spin the wheels while moving.
	var spin: float = _speed * delta / WHEEL_RADIUS
	_wheel_f.rotation += spin
	_wheel_r.rotation += spin
	# The engine hum follows the speed.
	SoundManager.set_engine_pitch(0.8 + absf(_speed) / MAX_SPEED * 0.7)
	# Taylor rides along invisibly so the camera follows the drive.
	if _player != null:
		_player.global_position = global_position
	if position.x >= ROAD_END_X:
		_start_win()


func _input(event: InputEvent) -> void:
	if not _available:
		return
	if state != State.PARKED or not _player_near:
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode != KEY_E:
		return
	if not GameState.sim_running:
		return
	enter_driving()
	get_viewport().set_input_as_handled()


## Swap the player into the car. Public so tests can drive it directly.
func enter_driving() -> void:
	if not _available:
		return
	_player = get_tree().get_first_node_in_group("player") as Node2D
	if _player == null:
		return
	_player.hide()
	_player.set_physics_process(false)
	if _player is CharacterBody2D:
		(_player as CharacterBody2D).velocity = Vector2.ZERO
	state = State.DRIVING
	_speed = 0.0
	_body.flip_h = true  # face right: the road end is that way
	_prompt.text = "A / D — drive! Reach the end of the road"
	_prompt.show()
	SoundManager.play("car_start")
	SoundManager.start_engine()


func _start_cutscene() -> void:
	state = State.CUTSCENE
	_speed = 0.0
	_prompt.hide()
	SoundManager.stop_engine()
	var cut = load("res://scenes/pole_class.tscn").instantiate()
	get_tree().root.add_child(cut)
	await cut.finished
	_teleport_home()


## The road end, driving the purchased car: YOU WIN. Freeze the sim, unlock
## Paradise Mode (persisted), fade to black, and THEN open the win screen.
## The car waits in WIN state until the player picks Play Again or Back.
func _start_win() -> void:
	if state == State.WIN:
		return  # already winning — the fade is running
	state = State.WIN
	_speed = 0.0
	_prompt.hide()
	SoundManager.stop_engine()
	GameState.sim_running = false
	GameState.set_process(false)
	GameState.unlock_mode(ModeManager.Mode.PARADISE)
	var fade := CanvasLayer.new()
	fade.name = "WinFade"
	fade.layer = 100
	var rect := ColorRect.new()
	rect.color = Color(0, 0, 0, 0)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.add_child(rect)
	get_tree().root.add_child(fade)
	var tw := fade.create_tween()
	tw.tween_property(rect, "color:a", 1.0, fade_seconds)
	tw.tween_callback(_open_win_screen)


## The fade finished: open the YOU WIN screen and drop the fade layer
## (the screen's own black background takes over seamlessly).
func _open_win_screen() -> void:
	var fade := get_tree().root.get_node_or_null("WinFade")
	if fade != null:
		fade.queue_free()
	var win = load("res://scripts/win_screen.gd").new()
	get_tree().root.add_child(win)
	win.setup(self)


## Cutscene over: Taylor teleports home, the car resets to its parking spot.
## Public so tests can run the round trip without waiting on the cutscene.
func _teleport_home() -> void:
	SoundManager.stop_engine()
	if _player != null:
		var marker = get_node_or_null("../Spawns/default") as Node2D
		if marker != null:
			_player.global_position = marker.global_position
		if _player is CharacterBody2D:
			(_player as CharacterBody2D).velocity = Vector2.ZERO
		_player.show()
		_player.set_physics_process(true)
		_player = null
	position = PARK_POS
	_body.flip_h = false  # parked facing left, as the art was drawn
	_wheel_f.rotation = 0.0
	_wheel_r.rotation = 0.0
	_speed = 0.0
	state = State.PARKED
	_prompt.hide()


func _on_body_entered(body: Node2D) -> void:
	if not _available:
		return
	if body.is_in_group("player"):
		_player_near = true
		if state == State.PARKED:
			_prompt.text = "E — Drive the Kia"
			_prompt.show()


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_near = false
		if state == State.PARKED:
			_prompt.hide()
