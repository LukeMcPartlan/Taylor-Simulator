extends CanvasLayer
## "YOU WIN" screen — the end of the road in Oxytocin Mode.
##
## Black background, big YOU WIN text, Taylor dancing (the pole sheet Luke
## added — 11 frames of 64x64), and the Taylor Maher song. Created by the
## Kia when it reaches the end of the road; winning also unlocks Paradise
## Mode (done by the car before this screen opens).
##
## Two ways out: Play Again starts a fresh run in the current mode
## (Taylor teleports home, the car resets); Back goes to the mode-select
## screen. Either way the win song stops and the background music comes back.

const PIXEL_FONT: Font = preload("res://assets/fonts/PressStart2P-Regular.ttf")
const WIN_SONG: String = "res://Sounds/Taylor Maher - usesuno.com.mp3"
const DANCE_SHEET: String = "res://Player/pole-Sheet.png"
const DANCE_FRAMES: int = 11
const DANCE_FRAME_SIZE: int = 64

var _car: Node2D = null
var _dancer: AnimatedSprite2D = null


func _ready() -> void:
	layer = 50
	name = "WinScreen"

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vbox)

	var title := Label.new()
	title.text = "YOU WIN"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", PIXEL_FONT)
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "You drove the Kia to the end of the road!"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", PIXEL_FONT)
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95))
	vbox.add_child(sub)

	var unlocked := Label.new()
	unlocked.text = "🌴 Paradise Mode unlocked!"
	unlocked.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	unlocked.add_theme_font_override("font", PIXEL_FONT)
	unlocked.add_theme_font_size_override("font_size", 16)
	unlocked.add_theme_color_override("font_color", Color(0.55, 0.95, 0.6))
	vbox.add_child(unlocked)

	# Room for the dancer between the text and the buttons.
	var dance_spot := Control.new()
	dance_spot.custom_minimum_size = Vector2(280, 280)
	vbox.add_child(dance_spot)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 24)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(buttons)

	var again := Button.new()
	again.text = "🔁 PLAY AGAIN"
	again.custom_minimum_size = Vector2(220, 56)
	again.add_theme_font_override("font", PIXEL_FONT)
	again.add_theme_font_size_override("font_size", 16)
	again.pressed.connect(_on_play_again)
	buttons.add_child(again)

	var back := Button.new()
	back.text = "⬅ BACK"
	back.custom_minimum_size = Vector2(220, 56)
	back.add_theme_font_override("font", PIXEL_FONT)
	back.add_theme_font_size_override("font_size", 16)
	back.pressed.connect(_on_back)
	buttons.add_child(back)

	# Taylor dancing: the pole sheet, 11 frames, built in code like Luke's
	# walk cycle (no SpriteFrames resource file needed).
	_dancer = AnimatedSprite2D.new()
	var tex: Texture2D = load(DANCE_SHEET)
	var frames := SpriteFrames.new()
	frames.add_animation(&"dance")
	for i in DANCE_FRAMES:
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(i * DANCE_FRAME_SIZE, 0, DANCE_FRAME_SIZE, DANCE_FRAME_SIZE)
		frames.add_frame(&"dance", atlas)
	frames.set_animation_speed(&"dance", 8.0)
	frames.set_animation_loop(&"dance", true)
	_dancer.sprite_frames = frames
	_dancer.scale = Vector2(4, 4)
	_dancer.play(&"dance")
	add_child(_dancer)
	_place_dancer()
	get_viewport().size_changed.connect(_place_dancer)

	# The win song — Taylor Maher, and only here. Quiet like everything else.
	SoundManager.play_music(WIN_SONG)


## The car that won, so Play Again can reset it. Called by the Kia right
## after this screen is added to the tree.
func setup(car: Node2D) -> void:
	_car = car


func _place_dancer() -> void:
	if _dancer == null:
		return
	var vp := get_viewport().get_visible_rect().size
	_dancer.position = Vector2(vp.x * 0.5, vp.y * 0.52)


func _on_play_again() -> void:
	SoundManager.stop_music()
	SoundManager.start_bgm()
	if _car != null and _car.has_method("_teleport_home"):
		_car.call("_teleport_home")
	GameState.new_run()
	queue_free()


func _on_back() -> void:
	SoundManager.stop_music()
	SoundManager.start_bgm()
	queue_free()
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
