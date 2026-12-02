extends Control
## Main menu: pick one of the Taylor Simulator game modes. SEROTONIN (Practice)
## is the front door (always unlocked); CLASSIC is bought in the serotonin
## laptop store; every other mode is locked for now.
##
## Built in code (like the rest of the project's UI): title, five selectable
## mode cards with best-stat lines read from each mode's save file, keyboard
## (up/down + Enter) and mouse support, and a "How to play" toggle.
##
## Selecting a mode sets ModeManager.current_mode and loads the game scene.
## Note: GameState is an autoload, so it persists across the scene change —
## its _ready() already ran at startup (in CLASSIC mode), so after the player
## picks a mode we tell it to rebuild with the new mode before switching.

const GAME_SCENE := "res://Main.tscn"
## Press Start 2P (OFL licensed, in assets/fonts/): the chunky pixel look.
## It renders ~1.6x larger than the default font, so all sizes below are
## scaled down to compensate.
const PIXEL_FONT: Font = preload("res://assets/fonts/PressStart2P-Regular.ttf")
const _UPGRADE_DEFS = preload("res://scripts/upgrade_defs.gd")

## Bird collection: all five species, findable in every mode. The art is
## Luke's (Birds/bird_<id>.png); unfound birds show greyed out with "??".
const BIRD_ART := {
	"robin": preload("res://Birds/bird_robin.png"),
	"crow": preload("res://Birds/bird_crow.png"),
	"bluejay": preload("res://Birds/bird_bluejay.png"),
	"pigeon": preload("res://Birds/bird_pigeon.png"),
	"owl": preload("res://Birds/bird_owl.png"),
}
const BIRD_NAMES := {
	"robin": "Robin", "crow": "Crow", "bluejay": "Bluejay",
	"pigeon": "Pigeon", "owl": "Owl",
}

var _cards: Array = []          # the 5 card PanelContainers, in MODE_CARDS order
var _selected: int = 0
var _how_layer: CanvasLayer
var _how_visible: bool = false
var _bank_layer: CanvasLayer
var _bank_visible: bool = false
var _bank_balance: Label
var _bank_items: VBoxContainer
var _bank_button: Button
var _wipe_button: Button
var _fullscreen_button: Button
var _wipe_armed := false


func _ready() -> void:
	_build()
	_select(0)


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	# Background: dark cozy purple.
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.07, 0.14)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)

	var title := Label.new()
	title.text = "TAYLOR SIMULATOR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", PIXEL_FONT)
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "16 hours. 4 lives to manage. Good luck."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_override("font", PIXEL_FONT)
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.75, 0.7, 0.85))
	vbox.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(1, 8)
	vbox.add_child(spacer)

	# Bird collection: every species, findable in every mode. Found birds
	# show in full art; unfound ones are greyed out with "??".
	vbox.add_child(_make_bird_collection())

	# Mode cards.
	for card_def in ModeManager.MODE_CARDS:
		var card := _make_card(card_def)
		vbox.add_child(card)
		_cards.append(card)

	# Savings account: leftover dollars sweep here at day end. Spend them on
	# permanent (indestructible) upgrade tiers in the B menu.
	_bank_button = Button.new()
	_bank_button.text = _bank_button_text()
	_bank_button.add_theme_font_override("font", PIXEL_FONT)
	_bank_button.add_theme_font_size_override("font_size", 13)
	_bank_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bank_button.pressed.connect(_toggle_bank)
	vbox.add_child(_bank_button)

	# Save wipe: two taps (arm, then confirm) — no popup, just the button.
	_wipe_button = Button.new()
	_wipe_button.text = "CLEAR SAVE DATA"
	_wipe_button.add_theme_font_override("font", PIXEL_FONT)
	_wipe_button.add_theme_font_size_override("font_size", 13)
	_wipe_button.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	_wipe_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_wipe_button.pressed.connect(_on_wipe_pressed)
	vbox.add_child(_wipe_button)

	# Fullscreen toggle: same DisplayServer call as the HUD button. Plain
	# text (no emoji) so it renders in the web build too.
	_fullscreen_button = Button.new()
	_fullscreen_button.text = "FULLSCREEN"
	_fullscreen_button.add_theme_font_override("font", PIXEL_FONT)
	_fullscreen_button.add_theme_font_size_override("font_size", 13)
	_fullscreen_button.add_theme_color_override("font_color", Color(0.8, 0.8, 0.9))
	_fullscreen_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fullscreen_button.pressed.connect(_toggle_fullscreen)
	vbox.add_child(_fullscreen_button)
	_update_fullscreen_button()

	var footer := Label.new()
	footer.text = "↑↓ / click to choose · Enter to start · H for how to play · B for savings"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_override("font", PIXEL_FONT)
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", Color(0.6, 0.6, 0.7))
	vbox.add_child(footer)

	_how_layer = _make_how_panel()
	_how_layer.hide()
	add_child(_how_layer)

	_bank_layer = _make_bank_panel()
	_bank_layer.hide()
	add_child(_bank_layer)


func _make_card(card_def: Dictionary) -> PanelContainer:
	var mode: int = int(card_def["mode"])
	var locked := not GameState.is_mode_unlocked(mode)
	var panel := PanelContainer.new()
	panel.set_meta("locked", locked)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.13, 0.24) if not locked else Color(0.10, 0.09, 0.14)
	style.border_color = Color(0.35, 0.3, 0.5)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	panel.add_child(vbox)

	var name_label := Label.new()
	name_label.text = ("" if locked else "") + String(card_def["name"])
	name_label.add_theme_font_override("font", PIXEL_FONT)
	name_label.add_theme_font_size_override("font_size", 16)
	name_label.add_theme_color_override("font_color",
		Color(1.0, 0.9, 0.55) if not locked else Color(0.55, 0.5, 0.6))
	vbox.add_child(name_label)

	var desc := Label.new()
	if locked and card_def.has("locked_desc"):
		desc.text = String(card_def["locked_desc"])
	else:
		desc.text = String(card_def["desc"])
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_override("font", PIXEL_FONT)
	desc.add_theme_font_size_override("font_size", 10)
	desc.add_theme_color_override("font_color",
		Color(0.85, 0.82, 0.92) if not locked else Color(0.55, 0.52, 0.6))
	vbox.add_child(desc)

	var best := Label.new()
	best.text = _best_stat_line(mode) if not locked else ""
	best.add_theme_font_override("font", PIXEL_FONT)
	best.add_theme_font_size_override("font_size", 10)
	best.add_theme_color_override("font_color", Color(0.55, 0.9, 0.6))
	vbox.add_child(best)

	# Mouse: hover selects, click starts. Locked cards don't respond.
	if not locked:
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.gui_input.connect(_on_card_gui_input.bind(mode))
		panel.mouse_entered.connect(_on_card_hover.bind(mode))
	else:
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel


func _make_bird_collection() -> Control:
	## Bird collection strip at the top of the menu: all five species in a
	## row. Found birds show in full art with their name; unfound birds
	## are greyed out with "??" until you touch one in any mode.
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 4)
	var found := 0
	for id in GameState.BIRD_IDS:
		if GameState.bird_found(String(id)):
			found += 1
	var header := Label.new()
	header.text = "BIRDS  %d/5 FOUND" % found
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_override("font", PIXEL_FONT)
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(0.95, 0.75, 0.4))
	wrap.add_child(header)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	wrap.add_child(row)
	for id in GameState.BIRD_IDS:
		var bid := String(id)
		var is_found := GameState.bird_found(bid)
		var slot := VBoxContainer.new()
		slot.add_theme_constant_override("separation", 2)
		var art := TextureRect.new()
		art.texture = BIRD_ART[bid]
		art.custom_minimum_size = Vector2(48, 48)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		# Unfound birds show as a grey silhouette of their art.
		art.modulate = Color.WHITE if is_found else Color(0.28, 0.28, 0.30)
		slot.add_child(art)
		var name_label := Label.new()
		name_label.text = String(BIRD_NAMES[bid]) if is_found else "??"
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_font_override("font", PIXEL_FONT)
		name_label.add_theme_font_size_override("font_size", 10)
		name_label.add_theme_color_override("font_color",
			Color(0.95, 0.75, 0.4) if is_found else Color(0.5, 0.5, 0.55))
		slot.add_child(name_label)
		row.add_child(slot)
	return wrap


func _best_stat_line(mode: int) -> String:
	## Reads each mode's own save file for a best-stat line. Modes never
	## share save files, so one mode's progress can't clobber another's.
	match mode:
		ModeManager.Mode.PRACTICE:
			return "All minigames open · zero cortisol · birds to find"
	return "The original Taylor experience"


func _fmt_points(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3, 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


func _make_how_panel() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 20
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var lines := [
		"HOW TO PLAY",
		"",
		"You are Taylor. One day runs 6:00 AM → 1:00 AM.",
		"Finish chores, protect your meters, survive the day.",
		"",
		"• SEROTONIN (green): happiness. Fun restores it — read the",
		"  book, win tasks. The laptop's WORK tab spends it for dollars.",
		"  Go to bed at 9 PM to keep it; still up at 1 AM and it's wiped.",
		"• CORTISOL (red): stress. Chores relieve it. Open tasks you",
		"  ignore push it UP. Hit 100 and the day ends on the spot.",
		"• DOPAMINE (purple): drains all day. Swipe TikToks on the",
		"  phone (Phone button) to refill it. Hit 0 and the day ends.",
		"• OXYTOCIN (pink, Oxytocin Mode): starts at 50, drains like",
		"  dopamine. Talk to Luke (E): +10. Send him to do a chore",
		"  (Q near him): -10. Hits 0 or 100 and the day ends.",
		"",
		"A/D or arrows to move, W/Space to jump, E to interact.",
		"Walk to a glowing station, press E to play its minigame.",
		"Win = task done = less cortisol + more serotonin.",
		"",
		"LUKE: talk (E) for +serotonin/dopamine (and +oxytocin in",
		"Oxytocin Mode). Q near him sends him to a chore — he",
		"teleports there and does it for you. E while he's gaming",
		"reminds him to get back to work. Wake him at 6 AM,",
		"put him to bed at 10 PM.",
		"CHRIS: wake at 7 AM. Home at 2:30 PM dropping garbage —",
		"walk over it to pick it up (-2 cortisol each).",
		"",
		"BIRDS: one per mode. Touch it once and it's yours forever:",
		"+50 max serotonin, kept across every run.",
		"",
		"LAPTOP (walk up, E): WORK tab — judge employee emails,",
		"-10 serotonin / +$10 each. AMAZON tab — dollars buy upgrade",
		"tiers, but they arrive later: your order opens the Amazon-box",
		"task, and winning Box Breaker delivers everything at once.",
		"Lose and your orders stay queued. Leftover dollars become",
		"SAVINGS at day end; press B on this menu for permanent upgrades.",
		"",
		"MODES: Serotonin is the free sandbox front door.",
		"Buy Cortisol ($500, Serotonin laptop UNLOCK tab),",
		"then Dopamine ($500, Cortisol laptop AMAZON tab),",
		"then Oxytocin ($500, Dopamine laptop AMAZON tab).",
		"",
		"WINNING: in Oxytocin Mode, buy the red Kia ($500,",
		"Oxytocin laptop AMAZON tab) and drive it to the end of",
		"the road. The screen fades to black, then YOU WIN —",
		"and Paradise Mode unlocks.",
		"",
		"Press H or Esc to close this.",
	]
	for line in lines:
		var label := Label.new()
		label.text = line
		label.add_theme_font_override("font", PIXEL_FONT)
		label.add_theme_font_size_override("font_size", 16 if line == "HOW TO PLAY" else 11)
		vbox.add_child(label)
	return layer


func _on_card_hover(mode: int) -> void:
	# Hovering a card selects it (keyboard and mouse share _selected).
	for i in _cards.size():
		if int(ModeManager.MODE_CARDS[i]["mode"]) == mode:
			_select(i)
			break


func _on_card_gui_input(event: InputEvent, mode: int) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			SoundManager.play("ui_click")
			_start_mode(mode)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		# The savings panel swallows its own keys while open.
		if _bank_visible:
			if k == KEY_B or k == KEY_ESCAPE:
				_toggle_bank()
			elif k >= KEY_1 and k <= KEY_9:
				var idx := int(k - KEY_1)
				var defs: Array = _UPGRADE_DEFS.DEFS
				if idx < defs.size():
					_buy_permanent(String((defs[idx] as Dictionary)["id"]))
			return
		match k:
			KEY_UP, KEY_W:
				_select(_next_unlocked(_selected, -1))
			KEY_DOWN, KEY_S:
				_select(_next_unlocked(_selected, 1))
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if _how_visible:
					_toggle_how()
				else:
					_start_mode(int(ModeManager.MODE_CARDS[_selected]["mode"]))
			KEY_H:
				_toggle_how()
			KEY_B:
				_toggle_bank()
			KEY_F11:
				_toggle_fullscreen()
			KEY_ESCAPE:
				if _how_visible:
					_toggle_how()


func _select(i: int) -> void:
	_selected = i
	for j in _cards.size():
		var panel: PanelContainer = _cards[j]
		var style: StyleBoxFlat = panel.get_theme_stylebox("panel").duplicate()
		var locked: bool = bool(panel.get_meta("locked", false))
		if j == i:
			style.border_color = Color(1.0, 0.8, 0.3) if not locked else Color(0.4, 0.35, 0.45)
			style.bg_color = Color(0.22, 0.17, 0.32) if not locked else Color(0.12, 0.10, 0.16)
		else:
			style.border_color = Color(0.35, 0.3, 0.5)
			style.bg_color = Color(0.16, 0.13, 0.24) if not locked else Color(0.10, 0.09, 0.14)
		panel.add_theme_stylebox_override("panel", style)


func _next_unlocked(from: int, dir: int) -> int:
	## Keyboard nav skips locked cards — you can't even land on them.
	var i := from
	for n in _cards.size():
		i = (i + dir + _cards.size()) % _cards.size()
		if not bool((_cards[i] as PanelContainer).get_meta("locked", false)):
			return i
	return from


func _toggle_how() -> void:
	_how_visible = not _how_visible
	_how_layer.visible = _how_visible
	SoundManager.play("ui_click")


# --- Savings account ----------------------------------------------------------

func _bank_button_text() -> String:
	return "SAVINGS — $%d (B)" % int(GameState.savings)


func _toggle_bank() -> void:
	_bank_visible = not _bank_visible
	if _bank_visible:
		_refresh_bank()
	_bank_layer.visible = _bank_visible
	SoundManager.play("ui_click")


## Save wipe: first tap arms the button, second tap wipes everything and
## rebuilds the menu (classic re-locks, birds/products reset).
func _toggle_fullscreen() -> void:
	## Same as the HUD button: on the web export this requests browser
	## fullscreen on the game canvas.
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_update_fullscreen_button()


func _update_fullscreen_button() -> void:
	if _fullscreen_button == null:
		return
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		_fullscreen_button.text = "WINDOWED"
	else:
		_fullscreen_button.text = "FULLSCREEN"


func _on_wipe_pressed() -> void:
	if not _wipe_armed:
		_wipe_armed = true
		_wipe_button.text = "TAP AGAIN TO WIPE EVERYTHING"
		return
	_wipe_armed = false
	GameState.clear_all_save_data()
	get_tree().reload_current_scene()


func _buy_permanent(id: String) -> void:
	var res: Dictionary = GameState.buy_permanent_upgrade(id)
	SoundManager.play("purchase" if bool(res.get("ok", false)) else "deny")
	_refresh_bank()


func _make_bank_panel() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 20
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(660, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "SAVINGS ACCOUNT"
	title.add_theme_font_override("font", PIXEL_FONT)
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	vbox.add_child(title)

	_bank_balance = Label.new()
	_bank_balance.add_theme_font_override("font", PIXEL_FONT)
	_bank_balance.add_theme_font_size_override("font_size", 12)
	_bank_balance.add_theme_color_override("font_color", Color(0.55, 0.95, 0.6))
	vbox.add_child(_bank_balance)

	var note := Label.new()
	note.text = "Leftover dollars sweep here at day end. Permanent upgrades are indestructible — they survive every run."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_override("font", PIXEL_FONT)
	note.add_theme_font_size_override("font_size", 10)
	note.add_theme_color_override("font_color", Color(0.75, 0.7, 0.85))
	vbox.add_child(note)

	_bank_items = VBoxContainer.new()
	_bank_items.add_theme_constant_override("separation", 6)
	vbox.add_child(_bank_items)

	var hint := Label.new()
	hint.text = "Click BUY (or number keys) · B or Esc closes"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_override("font", PIXEL_FONT)
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", Color(0.6, 0.6, 0.7))
	vbox.add_child(hint)
	return layer


func _refresh_bank() -> void:
	_bank_balance.text = "Balance: $%d" % int(GameState.savings)
	_bank_button.text = _bank_button_text()
	for child in _bank_items.get_children():
		child.queue_free()
	var number := 0
	for def in _UPGRADE_DEFS.DEFS:
		number += 1
		var id := String(def["id"])
		var perm := GameState.permanent_tier(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		var line := Label.new()
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_font_override("font", PIXEL_FONT)
		line.add_theme_font_size_override("font_size", 11)
		line.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
		var desc := Label.new()
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_override("font", PIXEL_FONT)
		desc.add_theme_font_size_override("font_size", 9)
		desc.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
		if perm >= _UPGRADE_DEFS.max_tier():
			line.text = "%d. %s — MAXED (permanent T3/3)" % [number, String(def["name"])]
			line.modulate = Color(0.45, 0.45, 0.45)
			desc.text = "Indestructible. The shelf salutes you."
		else:
			var next_td: Dictionary = (def["tiers"] as Array)[perm]
			line.text = "%d. %s — next: %s — $%d" % [
				number, String(def["name"]), String(next_td["label"]), int(float(next_td["perm_cost"]))]
			desc.text = String(next_td["desc"])
			if perm > 0:
				desc.text += " (permanent T%d/3 already)" % perm
		info.add_child(line)
		info.add_child(desc)
		row.add_child(info)

		if perm < _UPGRADE_DEFS.max_tier():
			var buy_td: Dictionary = (def["tiers"] as Array)[perm]
			var cost := float(buy_td["perm_cost"])
			var buy := Button.new()
			buy.text = "BUY $%d" % int(cost)
			buy.custom_minimum_size = Vector2(110, 36)
			buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			buy.add_theme_font_override("font", PIXEL_FONT)
			buy.add_theme_font_size_override("font_size", 10)
			buy.disabled = GameState.savings < cost
			buy.pressed.connect(_buy_permanent.bind(id))
			row.add_child(buy)

		_bank_items.add_child(row)


func _start_mode(mode: int) -> void:
	# Locked modes can't start, belt and suspenders (cards already ignore
	# input and keyboard nav skips them).
	if not GameState.is_mode_unlocked(mode):
		return
	ModeManager.set_mode(mode)
	# GameState (autoload) already ran _ready() at startup in CLASSIC mode.
	# Rebuild its mode node for the chosen mode, then reset the sim so day 1
	# starts clean under the new rules.
	# queue_free() is deferred — the old node would linger until frame end and
	# still receive the day_started signal below. remove_child() + free() is
	# synchronous, so the old mode is truly gone before the new one starts.
	if GameState.mode_hook != null:
		GameState.remove_child(GameState.mode_hook)
		GameState.mode_hook.free()
		GameState.mode_hook = null
	GameState.mode_hook = ModeManager.create_mode()
	if GameState.mode_hook != null:
		GameState.add_child(GameState.mode_hook)
	# Fresh mode = fresh run: reset the day counter before day 1 starts.
	GameState.day_number = 0
	GameState.start_new_day()
	get_tree().change_scene_to_file(GAME_SCENE)
