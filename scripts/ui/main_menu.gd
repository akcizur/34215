extends Control
## Full-screen, silent main menu and persisted settings.

const Settings = preload("res://scripts/game_settings.gd")
const UI = preload("res://scripts/ui/menu_ui.gd")

var _settings: Dictionary = {}
var _page_root: Control
var _current_page: StringName = &"home"


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and _current_page != &"home":
			_show_home()
			get_viewport().set_input_as_handled()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_settings = Settings.load_settings()
	_apply_display_settings()
	_build_background()
	_show_home()


func _build_background() -> void:
	var background := ColorRect.new()
	background.color = UI.BG
	UI.full_rect(background)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var top_line := ColorRect.new()
	top_line.color = Color(1, 1, 1, 0.07)
	top_line.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_line.offset_top = 34
	top_line.offset_bottom = 35
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(top_line)

	var accent_line := ColorRect.new()
	accent_line.color = UI.ACCENT
	accent_line.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	accent_line.offset_left = 42
	accent_line.offset_right = 45
	accent_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(accent_line)


func _clear_page() -> void:
	if is_instance_valid(_page_root):
		_page_root.queue_free()
	_page_root = Control.new()
	UI.full_rect(_page_root)
	add_child(_page_root)


func _show_home() -> void:
	_current_page = &"home"
	_clear_page()

	var margins := MarginContainer.new()
	UI.full_rect(margins)
	margins.add_theme_constant_override("margin_left", 76)
	margins.add_theme_constant_override("margin_right", 76)
	margins.add_theme_constant_override("margin_top", 58)
	margins.add_theme_constant_override("margin_bottom", 42)
	_page_root.add_child(margins)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 64)
	margins.add_child(columns)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 15)
	columns.add_child(left)

	left.add_child(UI.make_label("34215     /     FIELD SYSTEM 01", 12, UI.ACCENT, true))
	left.add_child(UI.make_label("THIRD PERSON\nRPG", 72, UI.TEXT, true))
	left.add_child(UI.make_label("A physics-driven movement sandbox.\nRoot motion, terrain response and traversal.", 18, UI.MUTED))
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 14
	left.add_child(spacer)

	var start_button := UI.make_button("START GAME", true)
	start_button.pressed.connect(_start_game)
	left.add_child(start_button)

	var settings_button := UI.make_button("SETTINGS")
	settings_button.pressed.connect(_show_settings)
	left.add_child(settings_button)

	var controls_button := UI.make_button("CONTROLS")
	controls_button.pressed.connect(_show_controls)
	left.add_child(controls_button)

	var quit_button := UI.make_button("QUIT")
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	left.add_child(quit_button)
	start_button.grab_focus()

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 320
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 18)
	columns.add_child(right)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(220, 1)
	rule.color = UI.LINE
	right.add_child(rule)

	right.add_child(UI.make_label("CURRENT BUILD", 11, UI.MUTED, true))
	right.add_child(UI.make_label("MOVEMENT / CAMERA / COLLISION", 13, UI.TEXT, true))
	right.add_child(UI.make_label("Root-motion CharacterBody3D\nCollision-resolved animation\nDynamic slopes and jump arcs\nRoll / slide / climb / combat", 14, UI.MUTED))
	right.add_child(UI.make_label("AUDIO", 11, UI.MUTED, true))
	right.add_child(UI.make_label("DISABLED BY DESIGN", 14, UI.ACCENT, true))

	var footer := UI.make_label("GODOT 4.7+     ·     NO AUDIO     ·     LOCAL SETTINGS", 10, UI.MUTED)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	footer.position = Vector2(76, -24)
	_page_root.add_child(footer)

	_animate_page()


func _show_settings() -> void:
	_current_page = &"settings"
	_clear_page()

	var margin := _make_page_margin()
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 560
	content.add_theme_constant_override("separation", 17)
	margin.add_child(content)

	content.add_child(UI.make_label("CONFIGURATION     /     01", 11, UI.ACCENT, true))
	content.add_child(UI.make_label("SETTINGS", 48, UI.TEXT, true))
	content.add_child(UI.make_label("Changes are stored locally on this device.", 14, UI.MUTED))

	var preset_row := HBoxContainer.new()
	preset_row.add_child(_row_label("CAMERA PRESET"))
	var preset := OptionButton.new()
	preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.style_option_button(preset)
	preset.add_item("Shoulder")
	preset.add_item("Close combat")
	preset.add_item("Wide chase")
	preset.add_item("Isometric")
	preset.select(_preset_index(str(_settings.get("camera_preset", "SHOULDER"))))
	preset_row.add_child(preset)
	content.add_child(preset_row)

	var sensitivity_row := HBoxContainer.new()
	sensitivity_row.add_child(_row_label("MOUSE SENSITIVITY"))
	var sensitivity_value := UI.make_label("%.4f" % float(_settings.get("mouse_sensitivity", 0.0022)), 12, UI.TEXT)
	sensitivity_value.custom_minimum_size.x = 62
	sensitivity_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var sensitivity := HSlider.new()
	sensitivity.min_value = 0.0007
	sensitivity.max_value = 0.006
	sensitivity.step = 0.0001
	sensitivity.value = float(_settings.get("mouse_sensitivity", 0.0022))
	sensitivity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.style_slider(sensitivity)
	sensitivity.value_changed.connect(func(value: float) -> void:
		sensitivity_value.text = "%.4f" % value
	)
	sensitivity_row.add_child(sensitivity)
	sensitivity_row.add_child(sensitivity_value)
	content.add_child(sensitivity_row)

	var invert := CheckBox.new()
	invert.text = "Invert vertical camera"
	invert.button_pressed = bool(_settings.get("invert_camera_y", false))
	UI.style_checkbox(invert)
	content.add_child(invert)

	var debug := CheckBox.new()
	debug.text = "Show performance HUD by default"
	debug.button_pressed = bool(_settings.get("show_debug_hud", false))
	UI.style_checkbox(debug)
	content.add_child(debug)

	var fullscreen := CheckBox.new()
	fullscreen.text = "Fullscreen"
	fullscreen.button_pressed = bool(_settings.get("fullscreen", false))
	UI.style_checkbox(fullscreen)
	content.add_child(fullscreen)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	content.add_child(actions)

	var apply := UI.make_button("APPLY")
	apply.pressed.connect(func() -> void:
		_settings["camera_preset"] = _preset_name(preset.selected)
		_settings["mouse_sensitivity"] = sensitivity.value
		_settings["invert_camera_y"] = invert.button_pressed
		_settings["show_debug_hud"] = debug.button_pressed
		_settings["fullscreen"] = fullscreen.button_pressed
		Settings.save_settings(_settings)
		_apply_display_settings()
		_show_home()
	)
	actions.add_child(apply)

	var back := UI.make_button("BACK")
	back.pressed.connect(_show_home)
	actions.add_child(back)

	_animate_page()


func _show_controls() -> void:
	_current_page = &"controls"
	_clear_page()

	var margin := _make_page_margin()
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 560
	content.add_theme_constant_override("separation", 16)
	margin.add_child(content)

	content.add_child(UI.make_label("FIELD GUIDE     /     02", 11, UI.ACCENT, true))
	content.add_child(UI.make_label("CONTROLS", 48, UI.TEXT, true))
	content.add_child(UI.make_label("KEYBOARD / MOUSE", 11, UI.MUTED, true))
	content.add_child(UI.make_label(
		"W A S D             Move / steer\nSHIFT                 Jog\nALT                    Sprint\nSPACE                Variable-height jump\nC                         Crouch\nSHIFT + C             Slide\nQ                         Roll\nE                         Ledge climb\nJ / LEFT MOUSE   Light attack\nH / RIGHT MOUSE Heavy attack\nV                         Combo follow-up\nK                         Physics ragdoll\nG                         Stand up / recover\nR                         Reset position\nMOUSE               Orbit camera\nSCROLL              Camera distance\nESC                     Pause / resume",
		13,
		UI.TEXT
	))
	content.add_child(UI.make_label("GAMEPAD", 11, UI.MUTED, true))
	content.add_child(UI.make_label(
		"LEFT STICK          Move / analog gait\nRIGHT STICK        Camera\nA / CROSS            Variable-height jump\nL1 / R1 / RT        Run / sprint\nX / SQUARE          Light attack\nB / CIRCLE           Physical ragdoll\nY / TRIANGLE      Recover / get up",
		13,
		UI.TEXT
	))

	var back := UI.make_button("BACK")
	back.pressed.connect(_show_home)
	content.add_child(back)
	_animate_page()


func _make_page_margin() -> MarginContainer:
	var margin := MarginContainer.new()
	UI.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 76)
	margin.add_theme_constant_override("margin_right", 76)
	margin.add_theme_constant_override("margin_top", 54)
	margin.add_theme_constant_override("margin_bottom", 46)
	_page_root.add_child(margin)
	return margin


func _row_label(value: String) -> Label:
	var label := UI.make_label(value, 11, UI.MUTED, true)
	label.custom_minimum_size.x = 170
	return label


func _preset_index(value: String) -> int:
	match value:
		"CLOSE_COMBAT":
			return 1
		"WIDE_CHASE":
			return 2
		"ISOMETRIC":
			return 3
	return 0


func _preset_name(index: int) -> String:
	match index:
		1:
			return "CLOSE_COMBAT"
		2:
			return "WIDE_CHASE"
		3:
			return "ISOMETRIC"
	return "SHOULDER"


func _apply_display_settings() -> void:
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if bool(_settings.get("fullscreen", false)) else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(mode)


func _animate_page() -> void:
	_page_root.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_page_root, "modulate:a", 1.0, 0.22)


func _start_game() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/game.tscn")
