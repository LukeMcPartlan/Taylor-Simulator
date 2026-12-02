class_name Luke
extends CharacterBody2D
## Luke — the "pet retard" NPC (Luke's own words about himself).
##
## Behavior:
## - Patrols the first floor back and forth: idle, walk to the far end, repeat.
## - Smaller hitbox + a hop: if he pushes into a wall (stairs) or stops making
##   progress, he jumps to unstick himself.
## - Every so often he drifts to his game setup and starts gaming. That
##   registers the "Remind Luke to get back to work" task. Remind him (E)
##   to complete it; once reminded he stays off the games for the rest of
##   the day.
## - Press E near him any time: he drops one of his unhinged voice lines and
##   Taylor's serotonin AND cortisol both jump +10. Equal parts joy and stress.
##
## Godot conventions:
## - CharacterBody2D + move_and_slide(): the standard kinematic body. We set
##   `velocity` and Godot handles collisions.
## - Dialogue is decoupled: Luke calls GameState.say(), the HUD listens for
##   the luke_said signal and shows the box. Luke never touches UI directly.

const SPEED: float = 110.0
const JUMP_VELOCITY: float = -300.0  # hops a 32px stair step, nothing fancy
const WANDER_MIN_X: float = 133.0
const WANDER_MAX_X: float = 570.0  # first-floor patrol bounds
const GAME_SETUP_X: float = 240.0  # gaming spot, by the TV/couch
const INTERACT_RADIUS: float = 72.0

# Luke's voice lines — verbatim, as dictated. Do not "fix" the spelling.
const LINES: Array[String] = [
	"oh my god taylor craziest thing today i ran into an old freind and he let me try his DMT it was pretty nuts",
	"yo taylor some chick wants to know if you would be down for a threesome idk seems kinda off but i figured id ask",
	"dude you would not belive what happened some dude in my discord got banned for CP",
	"yo taylor i just signed us up for a marathon in quebec this december it seems like it might be fun",
]
# Reminder response: a new line (not from the dictated list) — marked as such.
const REMINDER_RESPONSES: Array[String] = [
	"Oh uhh yea I forgot about that",
]

enum State { IDLE, WALK, GAMING, SLEEPING }

# Luke's bed: the Spawns/luke marker in Main.tscn (draggable in the editor).
# He starts every day asleep there (wake him at 6am) and the "put Luke to
# bed" task sends him back at 10pm.
const LUKE_BED_FALLBACK := Vector2(-400.0, -110.0)
var _bed_pos: Vector2 = LUKE_BED_FALLBACK

var _state: int = State.IDLE
var _idle_timer: float = 1.0
var _target_x: float = 0.0
var _going_to_game: bool = false
var _game_timer: float = 0.0
var _game_cooldown: float = 20.0  # seconds before he may start gaming again
var _reminded_today: bool = false
var _player_near: bool = false
var _stuck_timer: float = 0.0
var _stuck_check_x: float = 0.0
var _jump_cooldown: float = 0.0
var _wake_first: bool = false  # first patrol after waking heads east


var _sprite: AnimatedSprite2D
var _prompt: Label


func _ready() -> void:
	# Stations find Luke through this group.
	add_to_group("luke")
	# Sprite: Luke's own walk sheet (8 frames of 32x32, drawn by Luke).
	# Built in code from AtlasTextures so we don't need a SpriteFrames
	# resource file.
	var tex: Texture2D = load("res://Player/Lukewalk.png")
	var frames := SpriteFrames.new()
	frames.add_animation(&"idle")
	frames.add_frame(&"idle", _atlas_frame(tex, 0))
	frames.set_animation_speed(&"idle", 1.0)
	frames.set_animation_loop(&"idle", true)
	frames.add_animation(&"walk")
	for i in 8:
		frames.add_frame(&"walk", _atlas_frame(tex, i))
	frames.set_animation_speed(&"walk", 8.0)
	frames.set_animation_loop(&"walk", true)

	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = frames
	# Same size as Taylor (scale 1): Luke's sheet is 32x32 frames, same
	# as hers, so 1:1 is a true match.
	_sprite.scale = Vector2(1, 1)
	_sprite.play(&"idle")
	add_child(_sprite)

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 12.0
	shape.shape = circle
	add_child(shape)

	var area := Area2D.new()
	var area_shape := CollisionShape2D.new()
	var area_circle := CircleShape2D.new()
	area_circle.radius = INTERACT_RADIUS
	area_shape.shape = area_circle
	area.add_child(area_shape)
	add_child(area)
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)

	_prompt = Label.new()
	_prompt.text = "E — talk"
	_prompt.position = Vector2(-40, -64)
	_prompt.size = Vector2(80, 24)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.modulate = Color(1, 1, 0.6)
	_prompt.hide()
	add_child(_prompt)

	GameState.task_list_changed.connect(_on_tasks_changed)
	GameState.day_started.connect(_on_day_started)
	# Spawn/sleep spot comes from the scene marker so it stays in sync with
	# the editor on every mode.
	var marker := get_parent().get_node_or_null("Spawns/luke")
	if marker is Node2D:
		_bed_pos = (marker as Node2D).global_position
	# Every day starts with Luke asleep in bed — the 6am "wake up Luke"
	# clock task is how Taylor gets him moving.
	_go_to_sleep(true)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	match _state:
		State.IDLE:
			velocity.x = move_toward(velocity.x, 0.0, SPEED * 4.0 * delta)
			_idle_timer -= delta
			if _idle_timer <= 0.0:
				_pick_action()
		State.WALK:
			var dir: float = signf(_target_x - global_position.x)
			velocity.x = dir * SPEED
			_sprite.flip_h = dir < 0.0
			_tick_stuck_jump(delta)
			if absf(_target_x - global_position.x) < 8.0:
				_arrive()
		State.GAMING:
			velocity.x = move_toward(velocity.x, 0.0, SPEED * 4.0 * delta)
			# He games indefinitely until reminded — see _physics note in _pick_action.
		State.SLEEPING:
			# Out cold. The 6am wake-up (or 10pm bedtime walk) is the only
			# thing that changes this.
			velocity.x = move_toward(velocity.x, 0.0, SPEED * 4.0 * delta)

	move_and_slide()
	_sprite.play(&"walk" if absf(velocity.x) > 10.0 else &"idle")


func _process(delta: float) -> void:
	_game_cooldown -= delta
	if _player_near:
		_refresh_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if not _player_near:
		return
	if not GameState.sim_running:
		return  # end-of-day overlay: interacts locked
	if key_event.keycode == KEY_E:
		# One E press = one action (see GameState.queue_interact): chore
		# stations outrank NPC chore actions, which outrank looping talk.
		if _state == State.SLEEPING and _task_open("wake_luke"):
			GameState.queue_interact(GameState.INTERACT_NPC_CHORE, _talk)
		elif _task_open("bed_luke"):
			GameState.queue_interact(GameState.INTERACT_NPC_CHORE, _talk)
		elif _state == State.GAMING and _remind_task_active():
			GameState.queue_interact(GameState.INTERACT_NPC_CHORE, _talk)
		else:
			GameState.queue_interact(GameState.INTERACT_CASUAL, _talk)
	elif key_event.keycode == KEY_Q:
		# Oxytocin Mode: send Luke to do a chore (teleport, costs oxytocin).
		_send_to_chore()


func _send_to_chore() -> void:
	## Oxytocin Mode only: Luke teleports to the nearest open chore station
	## and does it. Costs 50 oxytocin; the task completes as HIS work, so
	## Taylor gets no serotonin for it. Does nothing outside Oxytocin Mode.
	## He needs MORE than 50 oxytocin to go — spending down to zero would
	## end the day on the spot, so talk to him first to top up.
	## If the chore is the Amazon boxes, opening the package delivers every
	## queued order, same as Taylor winning Box Breaker.
	if not GameState.luke_chore_duty_enabled():
		return
	if _state == State.SLEEPING:
		GameState.say("TAYLOR", "He's asleep. Let him dream.")
		return
	if _task_open("bed_luke"):
		return  # 10pm bedtime wins over everything.
	if GameState.oxytocin <= GameState.OXYTOCIN_CHORE_COST:
		GameState.say("TAYLOR", "Not enough oxytocin to send him — talk to him first!")
		return
	var best_id := ""
	var best_pos := Vector2.ZERO
	var best_d := INF
	for t in GameState.tasks:
		if bool(t["done"]):
			continue
		var tid := String(t["id"])
		for n in get_tree().get_nodes_in_group("stations"):
			var st := n as Station
			if st == null:
				continue
			if st.station_id != tid or st.kind != Station.Kind.CHORE:
				continue
			var d := global_position.distance_to((st as Node2D).global_position)
			if d < best_d:
				best_d = d
				best_id = tid
				best_pos = (st as Node2D).global_position
	if best_id == "":
		GameState.say("TAYLOR", "No open chores for Luke right now.")
		return
	global_position = best_pos + Vector2(40, 0)
	velocity = Vector2.ZERO
	_state = State.IDLE
	_idle_timer = 1.0
	_going_to_game = false
	GameState.add_oxytocin(-GameState.OXYTOCIN_CHORE_COST)
	GameState.complete_task(best_id, "luke")
	# Opening the Amazon package delivers every queued order, same as
	# Taylor winning Box Breaker at the station.
	if best_id == "amazon_boxes":
		var delivered: Array = GameState.deliver_pending_orders()
		if not delivered.is_empty():
			GameState.say("LUKE", "📦 Delivered %d order(s)!" % delivered.size())
	var world := get_parent()
	if world != null and world.has_method("spawn_done_text"):
		world.call("spawn_done_text", global_position + Vector2(0, -110))


func _talk() -> void:
	# Asleep: the 6am task wakes him; otherwise let him snore.
	if _state == State.SLEEPING:
		if _task_open("wake_luke"):
			_wake_up()
		else:
			GameState.say("LUKE", "zzz... wait let me do one more alarm....")
		return
	# 10pm: Taylor puts him to bed (wins over gaming, reminding, everything).
	if _task_open("bed_luke"):
		_send_to_bed()
		return
	# The core Luke interaction: unhinged wisdom, +10 serotonin, +3 cortisol, +5 dopamine.
	GameState.say("LUKE", LINES[randi_range(0, LINES.size() - 1)])
	GameState.interact_luke()
	if _state == State.GAMING and _remind_task_active():
		GameState.complete_task(String(GameState.REMIND_LUKE_TASK["id"]))
		GameState.say("LUKE", REMINDER_RESPONSES[randi_range(0, REMINDER_RESPONSES.size() - 1)])
		_stop_gaming()


func _pick_action() -> void:
	# He only starts gaming if he hasn't been reminded today and the cooldown
	# has elapsed — otherwise he just wanders. Fresh out of bed he always
	# heads east first.
	if _wake_first:
		_wake_first = false
		_patrol_next(WANDER_MAX_X)
		return
	if not _reminded_today and _game_cooldown <= 0.0 and randf() < 0.45:
		_going_to_game = true
		_target_x = GAME_SETUP_X
		_state = State.WALK
		_stuck_timer = 0.0
		_stuck_check_x = global_position.x
	else:
		_patrol_next()


func _patrol_next(force_target: float = NAN) -> void:
	## Back-and-forth across the first floor: head for whichever end is
	## farther away, so every trip is a real traversal. A forced target
	## overrides (wake-up heads east first).
	_going_to_game = false
	if is_nan(force_target):
		_target_x = WANDER_MIN_X \
			if absf(global_position.x - WANDER_MIN_X) > absf(global_position.x - WANDER_MAX_X) \
			else WANDER_MAX_X
	else:
		_target_x = force_target
	_state = State.WALK
	_stuck_timer = 0.0
	_stuck_check_x = global_position.x


func _tick_stuck_jump(delta: float) -> void:
	## Stairs and ledges: pushing into a wall or making no progress while
	## trying to walk means hop. Cooldown keeps him from bunny-hopping.
	_jump_cooldown -= delta
	if not is_on_floor() or _jump_cooldown > 0.0:
		return
	if is_on_wall():
		velocity.y = JUMP_VELOCITY
		_jump_cooldown = 0.6
		return
	_stuck_timer += delta
	if _stuck_timer >= 0.7:
		if absf(global_position.x - _stuck_check_x) < 8.0:
			velocity.y = JUMP_VELOCITY
			_jump_cooldown = 0.6
		_stuck_timer = 0.0
		_stuck_check_x = global_position.x


func _arrive() -> void:
	velocity.x = 0.0
	if _going_to_game:
		_going_to_game = false
		_start_gaming()
	else:
		# Reached the far end: catch his breath, then head back.
		_state = State.IDLE
		_idle_timer = randf_range(1.0, 2.5)


func _start_gaming() -> void:
	_state = State.GAMING
	_game_timer = 25.0
	GameState.register_task(
		String(GameState.REMIND_LUKE_TASK["id"]),
		String(GameState.REMIND_LUKE_TASK["label"]),
		float(GameState.REMIND_LUKE_TASK["relief"]))
	var world := get_parent()
	if world.has_method("spawn_float_text"):
		world.spawn_float_text(global_position + Vector2(0, -80),
			"Luke is gaming...", Color(1.0, 0.7, 0.3))


func _stop_gaming() -> void:
	_state = State.IDLE
	_idle_timer = 2.0
	_reminded_today = true
	_game_cooldown = 40.0


func _task_open(task_id: String) -> bool:
	for t in GameState.tasks:
		if String(t["id"]) == task_id and not bool(t["done"]):
			return true
	return false


func _wake_up() -> void:
	_state = State.IDLE
	_idle_timer = 1.5
	_wake_first = true  # first patrol heads east, not toward the farther end
	_sprite.rotation = 0.0
	GameState.complete_task("wake_luke")
	GameState.say("LUKE", "ughhh i'm UP. 6am? who even does that.")
	_refresh_prompt()


func _send_to_bed() -> void:
	## Teleport, not walk: he gets stuck on the stairs too often to trust
	## the trip, and the day is over anyway.
	_reminded_today = true  # never got reminded; the day's over anyway
	_going_to_game = false
	global_position = _bed_pos
	velocity = Vector2.ZERO
	GameState.complete_task("bed_luke")
	GameState.say("LUKE", "fine, i'm going to bed. don't let chris eat my leftovers.")
	_go_to_sleep(false)
	_refresh_prompt()


func _go_to_sleep(teleport: bool) -> void:
	_state = State.SLEEPING
	velocity = Vector2.ZERO
	_going_to_game = false
	if teleport:
		global_position = _bed_pos
	# Flat on his back, out cold.
	_sprite.rotation = PI / 2.0
	_sprite.play(&"idle")
	_refresh_prompt()


func _refresh_prompt() -> void:
	if _state == State.SLEEPING:
		_prompt.text = "E — wake up" if _task_open("wake_luke") else "💤"
	elif _task_open("bed_luke"):
		_prompt.text = "E — put to bed"
	else:
		_prompt.text = "E — talk"


func _remind_task_active() -> bool:
	for t in GameState.tasks:
		if t["id"] == String(GameState.REMIND_LUKE_TASK["id"]) and not t["done"]:
			return true
	return false


func _on_day_started(_day: int) -> void:
	# A new day: back to bed, out cold, waiting on the 6am wake-up.
	_reminded_today = false
	_go_to_sleep(true)


func _on_tasks_changed(tasks: Array) -> void:
	# A new day clears the task list — reset the remind flag so he can game again.
	var found := false
	for t in tasks:
		if t["id"] == String(GameState.REMIND_LUKE_TASK["id"]):
			found = true
	if not found:
		_reminded_today = false
		if _state == State.GAMING:
			_state = State.IDLE
			_idle_timer = 2.0


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_near = true
		_prompt.show()


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_near = false
		_prompt.hide()


func _atlas_frame(tex: Texture2D, index: int) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = Rect2(index * 32, 0, 32, 32)
	return atlas
