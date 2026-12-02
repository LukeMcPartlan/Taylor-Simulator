extends CanvasLayer
## HUD (UNIFIED): serotonin/cortisol/dopamine bars, day clock, task list,
## day-over overlay — plus a mode dock where the active game mode adds its
## own widgets (sanity pips, combo readout, Luke status, buff icons...).
##
## Godot conventions used here:
## - `GameState` is the autoload singleton from scripts/autoload/game_state.gd,
##   so it is available by name in every script without an import.
## - `signal.connect(callable)`: subscribing to a signal. Godot then calls our
##   method whenever the signal is emitted.
## - `@onready var x = $Path/To/Node`: grabs a child node once the scene is
##   loaded; `$` is shorthand for get_node().
## - `_unhandled_input(event)`: called for input no Control consumed — the
##   standard place for global hotkeys.

@onready var serotonin_bar: ProgressBar = $TopLeft/Panel/Margin/VBox/SerotoninBar
@onready var cortisol_bar: ProgressBar = $TopLeft/Panel/Margin/VBox/CortisolBar
@onready var dopamine_bar: ProgressBar = $TopLeft/Panel/Margin/VBox/DopamineBar
@onready var serotonin_label: Label = $TopLeft/Panel/Margin/VBox/SerotoninLabel
@onready var cortisol_label: Label = $TopLeft/Panel/Margin/VBox/CortisolLabel
@onready var dopamine_label: Label = $TopLeft/Panel/Margin/VBox/DopamineLabel
@onready var oxytocin_bar: ProgressBar = $TopLeft/Panel/Margin/VBox/OxytocinBar
@onready var oxytocin_label: Label = $TopLeft/Panel/Margin/VBox/OxytocinLabel
@onready var phone_button: Button = $PhoneButton
@onready var fullscreen_button: Button = $FullscreenButton
@onready var dollars_label: Label = $TopLeft/Panel/Margin/VBox/DollarsLabel
@onready var clock_label: Label = $ClockLabel
@onready var mode_tag: Label = $ModeTag
@onready var mode_dock: VBoxContainer = $ModeDock
@onready var task_list: VBoxContainer = $TaskPanel/Margin/VBox/TaskList
@onready var task_panel_vbox: VBoxContainer = $TaskPanel/Margin/VBox
@onready var day_over_overlay: Control = $DayOverOverlay
@onready var day_over_label: Label = $DayOverOverlay/Center/Panel/Margin/VBox/DayOverLabel
@onready var stats_label: Label = $DayOverOverlay/Center/Panel/Margin/VBox/StatsLabel
@onready var restart_hint: Label = $DayOverOverlay/Center/Panel/Margin/VBox/RestartHint
@onready var dialogue_box: PanelContainer = $DialogueBox
@onready var speaker_label: Label = $DialogueBox/Margin/VBox/SpeakerLabel
@onready var line_label: Label = $DialogueBox/Margin/VBox/LineLabel

var _dialogue_timer: float = 0.0
## "day" or "run": which overlay is showing. R continues the right thing.
var _overlay_kind: String = "day"
## Phone tuning: dopamine below this auto-opens the FakeTok game (the
## phone demands attention). Clicking the phone button always opens it;
## the button takes no keyboard focus so spacebar can never trigger it.
const PHONE_AUTO_OPEN_DOPAMINE: float = 10.0
## Latched while dopamine stays low so the game opens once per dip, not
## every drain tick. Cleared when dopamine climbs back above the line.
var _phone_low_latched: bool = false


func _ready() -> void:
	GameState.meters_changed.connect(_on_meters_changed)
	GameState.dopamine_changed.connect(_on_dopamine_changed)
	GameState.oxytocin_changed.connect(_on_oxytocin_changed)
	GameState.dollars_changed.connect(_on_dollars_changed)
	GameState.clock_changed.connect(_on_clock_changed)
	GameState.task_list_changed.connect(_on_task_list_changed)
	GameState.cortisol_tick.connect(_on_cortisol_tick)
	GameState.day_ended.connect(_on_day_ended)
	GameState.run_ended.connect(_on_run_ended)
	# Fullscreen toggle: the button takes no keyboard focus so spacebar
	# can never trigger it (same as the phone button).
	fullscreen_button.focus_mode = Control.FOCUS_NONE
	fullscreen_button.pressed.connect(_toggle_fullscreen)
	_update_fullscreen_button()
	GameState.luke_said.connect(_on_luke_said)
	phone_button.pressed.connect(_on_phone_pressed)
	# Spacebar must never open the phone: the button takes no keyboard
	# focus, so only a real click can press it.
	phone_button.focus_mode = Control.FOCUS_NONE
	# Autoloads finish _ready() before scenes do, so day 1 has already started.
	# Pull the current state instead of waiting for the next signal tick.
	_on_meters_changed(GameState.serotonin, GameState.cortisol)
	_on_dopamine_changed(GameState.dopamine)
	_on_oxytocin_changed(GameState.oxytocin)
	_on_dollars_changed(GameState.dollars)
	_on_clock_changed(GameState.get_time_string())
	_on_task_list_changed(GameState.tasks)
	day_over_overlay.hide()
	dialogue_box.hide()
	# Mode tag under the clock (empty in CLASSIC) and mode-specific widgets.
	mode_tag.text = GameState.get_hud_tag()
	_build_mode_widgets()
	# Practice mode has zero cortisol all day: hide the bar and its label.
	# Paradise has no cortisol meter either.
	if ModeManager.current_mode == ModeManager.Mode.PRACTICE \
			or ModeManager.current_mode == ModeManager.Mode.PARADISE:
		cortisol_bar.hide()
		cortisol_label.hide()
	# The dopamine bar only shows where dopamine is in play (Dopamine,
	# Oxytocin). Serotonin, Classic, and Paradise have no dopamine meter.
	if not GameState.dopamine_enabled():
		dopamine_bar.hide()
		dopamine_label.hide()
	# The oxytocin bar only exists where oxytocin is in play (Oxytocin, Paradise).
	if not GameState.oxytocin_enabled():
		oxytocin_bar.hide()
		oxytocin_label.hide()
	# Paradise has no phone: its whole job was topping up dopamine.
	if ModeManager.current_mode == ModeManager.Mode.PARADISE:
		phone_button.hide()
	# Permanent hint under the task list: what talking to Luke does.
	var luke_hint := Label.new()
	if ModeManager.current_mode == ModeManager.Mode.OXYTOCIN:
		luke_hint.text = "Speaking to Luke gives oxytocin too. Press Q near him to send him to do a chore (-50 oxytocin)."
	elif ModeManager.current_mode == ModeManager.Mode.PARADISE:
		luke_hint.text = "Speaking to Luke gives serotonin and oxytocin."
	else:
		luke_hint.text = "Speaking to Luke will increase dopamine, serotonin, and cortisol levels."
	luke_hint.add_theme_font_size_override("font_size", 12)
	luke_hint.add_theme_color_override("font_color", Color(0.65, 0.65, 0.65))
	luke_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	luke_hint.custom_minimum_size = Vector2(220, 0)
	task_panel_vbox.add_child(luke_hint)


func _on_cortisol_tick(amount: float) -> void:
	## Flash a "+x cortisol" indicator next to the task list each time open
	## tasks generate cortisol. Rises and fades, then frees itself.
	if amount <= 0.0:
		return
	var lab := Label.new()
	lab.text = "+%s cortisol" % str(snappedf(amount, 0.1))
	lab.add_theme_font_size_override("font_size", 18)
	lab.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	lab.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	lab.add_theme_constant_override("outline_size", 4)
	add_child(lab)
	var r: Rect2 = task_panel_vbox.get_global_rect()
	lab.position = Vector2(maxf(r.position.x - 150.0, 8.0), r.position.y + 20.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(lab, "position:y", lab.position.y - 44.0, 1.4)
	tw.tween_property(lab, "modulate:a", 0.0, 1.4)
	tw.chain().tween_callback(lab.queue_free)


func _build_mode_widgets() -> void:
	## Asks the active mode node to populate the right-side dock. Modes add
	## their own Labels/bars here and update them by connecting to GameState
	## signals themselves — the HUD stays dumb about mode internals.
	var m := GameState.mode_node()
	if m != null and m.has_method("build_hud_widgets"):
		m.build_hud_widgets(mode_dock)


func _process(delta: float) -> void:
	if _dialogue_timer > 0.0:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0:
			dialogue_box.hide()


## Fullscreen toggle. On the web export this requests browser fullscreen
## on the game canvas (needs the click/keypress gesture, which the button
## and F11 both are). On itch.io the embed's own fullscreen button does
## the same thing — this one is for players who miss it.
func _toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_update_fullscreen_button()


func _update_fullscreen_button() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		fullscreen_button.text = "WINDOWED"
	else:
		fullscreen_button.text = "FULLSCREEN"


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11:
			_toggle_fullscreen()
		elif event.keycode == KEY_R and day_over_overlay.visible:
			day_over_overlay.hide()
			match _overlay_kind:
				"run":
					GameState.new_run()
				"meltdown_day":
					GameState.retry_day()
				_:
					GameState.start_new_day()
		elif event.keycode == KEY_M and day_over_overlay.visible:
			# Back to the main menu. GameState is an autoload, so it survives
			# the scene change — but a fresh mode means fresh state, so stop
			# the sim before leaving (the menu rebuilds everything on return).
			GameState.sim_running = false
			get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func _on_meters_changed(serotonin: float, cortisol: float) -> void:
	# The bar fills against the current serotonin cap (base 200, raised by
	# collectible upgrades).
	var cap := GameState.get_serotonin_cap()
	serotonin_bar.max_value = cap
	serotonin_bar.value = serotonin
	cortisol_bar.value = cortisol
	serotonin_label.text = "SEROTONIN %d / %d" % [int(serotonin), int(cap)]
	cortisol_label.text = "CORTISOL %d" % int(cortisol)


func _on_dopamine_changed(value: float) -> void:
	dopamine_bar.value = value
	dopamine_label.text = "DOPAMINE %d" % int(value)


func _on_oxytocin_changed(value: float) -> void:
	oxytocin_bar.value = value
	oxytocin_label.text = "OXYTOCIN %d" % int(value)	# The phone demands attention: when dopamine dips below the line the
	# FakeTok game opens on its own. Latched so it fires once per dip;
	# the latch clears when dopamine climbs back above the line.
	if value >= PHONE_AUTO_OPEN_DOPAMINE:
		_phone_low_latched = false
	elif not _phone_low_latched and not day_over_overlay.visible \
			and not MinigameLauncher.is_open():
		_phone_low_latched = true
		_on_phone_pressed()


func _on_phone_pressed() -> void:
	## The phone opens the FakeTok swipe minigame; winning it tops up dopamine.
	if MinigameLauncher.is_open():
		return
	SoundManager.play("ui_click")
	MinigameLauncher.open("phone", _on_phone_game_done)


func _on_phone_game_done(success: bool, _elapsed: float) -> void:
	if not success:
		return
	# Dopamine now drips per swipe inside the game; the win just pops
	# the "✓ DONE" over the player, same treatment as chore-game wins.
	var player := get_tree().get_first_node_in_group("player")
	var world: Node = null
	if player != null:
		world = player.get_parent()
	if player is Node2D and world != null and world.has_method("spawn_done_text"):
		world.call("spawn_done_text",
			(player as Node2D).global_position + Vector2(0, -110))


func _on_dollars_changed(dollars: float) -> void:
	dollars_label.text = "Dollars: $%d" % int(dollars)


func _on_clock_changed(time_string: String) -> void:
	# Phase icon makes the day/night cycle readable at a glance.
	var icon := DayNight.phase_icon_for_hour(float(GameState.time_hours))
	clock_label.text = "Day %d — %s %s" % [GameState.day_number, icon, time_string]


const TaskCheckbox := preload("res://scripts/ui/task_checkbox.gd")


func _on_task_list_changed(tasks: Array) -> void:
	# Rebuild the list from scratch — simple and always correct for a handful
	# of tasks. Every task gets a drawn checkbox (TaskCheckbox): empty while
	# open, green with a check when done, orange "L" when delegated to Luke.
	# Drawn, not a font glyph — the old ☐/✓/🔧 text rendered blank in the
	# web build (no system-font fallback in the browser).
	for child in task_list.get_children():
		child.queue_free()
	for t in tasks:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var box: Control = TaskCheckbox.new()
		var name := Label.new()
		name.text = String(t["label"])
		name.add_theme_font_size_override("font_size", 16)
		if bool(t["done"]):
			# Green check next to a green DONE tag, then the label dimmed.
			box.set("state", TaskCheckbox.State.DONE)
			var done_tag := Label.new()
			done_tag.text = "DONE"
			done_tag.add_theme_font_size_override("font_size", 16)
			done_tag.add_theme_color_override("font_color", Color(0.45, 1.0, 0.55))
			row.add_child(box)
			row.add_child(done_tag)
			name.text = " — " + String(t["label"])
			name.modulate = Color(0.45, 0.45, 0.45)
			row.add_child(name)
		elif bool(t.get("delegated", false)):
			box.set("state", TaskCheckbox.State.DELEGATED)
			name.modulate = Color(1.0, 0.8, 0.4)
			row.add_child(box)
			row.add_child(name)
		else:
			box.set("state", TaskCheckbox.State.OPEN)
			name.modulate = Color(1, 1, 1)
			row.add_child(box)
			row.add_child(name)
		task_list.add_child(row)


func _on_day_ended() -> void:
	var summary: Dictionary = GameState.get_day_summary()
	if String(summary.get("end_reason", "")) == "cortisol":
		day_over_label.text = "Day %d cut short — cortisol maxed out!" % int(summary["day"])
	elif String(summary.get("end_reason", "")) == "dopamine":
		day_over_label.text = "Day %d cut short — dopamine hit zero!" % int(summary["day"])
	elif String(summary.get("end_reason", "")) == "oxytocin_zero":
		day_over_label.text = "Day %d cut short — oxytocin hit zero!" % int(summary["day"])
	elif String(summary.get("end_reason", "")) == "past_bedtime":
		day_over_label.text = "Day %d cut short — up past 1 AM, serotonin wiped!" % int(summary["day"])
	elif String(summary.get("end_reason", "")) == "bedtime":
		day_over_label.text = "Day %d complete — good night!" % int(summary["day"])
	else:
		day_over_label.text = "Day %d complete" % int(summary["day"])
	var stats := "Tasks: %d/%d\nAvg serotonin: %d\nRating: %s" % [
		int(summary["tasks_done"]),
		int(summary["tasks_total"]),
		int(round(float(summary["avg_serotonin"]))),
		String(summary["rating"]),
	]
	# Modes can append extra lines (e.g. combo-mom's score).
	if summary.has("extra_lines"):
		stats += "\n" + String(summary["extra_lines"])
	stats_label.text = stats
	restart_hint.text = "Press R for Day %d · M for menu" % (int(summary["day"]) + 1)
	_overlay_kind = "day"
	day_over_overlay.show()


func _on_run_ended(title: String, stats: String, restart_kind: String) -> void:
	## A mode ended the run (or a meltdown ended the day). Same overlay,
	## different text: R restarts per restart_kind, M always goes to menu.
	day_over_label.text = title
	stats_label.text = stats
	if restart_kind == "day":
		restart_hint.text = "Press R to redo the day · M for menu"
		_overlay_kind = "meltdown_day"
	else:
		restart_hint.text = "Press R for a new run · M for menu"
		_overlay_kind = "run"
	day_over_overlay.show()


func _on_luke_said(speaker: String, line: String) -> void:
	speaker_label.text = speaker
	line_label.text = "\"" + line + "\""
	dialogue_box.show()
	_dialogue_timer = 4.0
