extends CanvasLayer
## Audio-free in-game pause menu and optional performance HUD.

const Settings = preload("res://scripts/game_settings.gd")
const UI = preload("res://scripts/ui/menu_ui.gd")

var _settings: Dictionary = {}
var _overlay: Control
var _page_root: Control
var _debug_panel: PanelContainer
var _debug_label: Label
var _debug_timer: float = 0.0
var _debug_enabled: bool = false
var _in_settings: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	_settings = Settings.load_settings()
	_debug_enabled = bool(_settings.get("show_debug_hud", false))
	_build_overlay()
	_build_debug_hud()
	_debug_panel.visible = _debug_enabled


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return

	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	if key_event.keycode == KEY_ESCAPE:
		_toggle_pause()
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_F3:
		_debug_enabled = not _debug_enabled
		_debug_panel.visible = _debug_enabled
		_settings["show_debug_hud"] = _debug_enabled
		Settings.save_settings(_settings)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _debug_enabled:
		return
	_debug_timer -= delta
	if _debug_timer > 0.0:
		return
	_debug_timer = 0.12
	_update_debug_text()


func _build_overlay() -> void:
	_overlay = Control.new()
	UI.full_rect(_overlay)
	_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay.visible = false
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)

	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.035, 0.045, 0.86)
	UI.full_rect(shade)
	_overlay.add_child(shade)

	_page_root = Control.new()
	UI.full_rect(_page_root)
	_overlay.add_child(_page_root)
	_show_pause_page()


func _clear_pause_page() -> void:
	for child in _page_root.get_children():
		child.queue_free()


func _show_pause_page() -> void:
	_in_settings = false
	_clear_pause_page()

	var center := CenterContainer.new()
	UI.full_rect(center)
	_page_root.add_child(center)

	var panel := UI.make_panel()
	panel.custom_minimum_size = Vector2(380, 0)
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)

	content.add_child(UI.make_label("34215    /    PAUSED", 11, UI.ACCENT, true))
	content.add_child(UI.make_label("TAKE A BREATH.", 36, UI.TEXT, true))
	content.add_child(UI.make_label("The simulation is suspended.", 13, UI.MUTED))

	var resume := UI.make_button("RESUME", true)
	resume.pressed.connect(_resume)
	content.add_child(resume)
	resume.grab_focus()

	var settings := UI.make_button("SETTINGS")
	settings.pressed.connect(_show_settings_page)
	content.add_child(settings)

	var menu := UI.make_button("MAIN MENU")
	menu.pressed.connect(_return_to_main_menu)
	content.add_child(menu)


func _show_settings_page() -> void:
	_in_settings = true
	_clear_pause_page()

	var center := CenterContainer.new()
	UI.full_rect(center)
	_page_root.add_child(center)

	var panel := UI.make_panel()
	panel.custom_minimum_size = Vector2(480, 0)
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)

	content.add_child(UI.make_label("CONFIGURATION", 11, UI.ACCENT, true))
	content.add_child(UI.make_label("SETTINGS", 34, UI.TEXT, true))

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
	var sensitivity := HSlider.new()
	sensitivity.min_value = 0.0007
	sensitivity.max_value = 0.006
	sensitivity.step = 0.0001
	sensitivity.value = float(_settings.get("mouse_sensitivity", 0.0022))
	sensitivity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.style_slider(sensitivity)
	sensitivity_row.add_child(sensitivity)
	content.add_child(sensitivity_row)

	var invert := CheckBox.new()
	invert.text = "Invert vertical camera"
	invert.button_pressed = bool(_settings.get("invert_camera_y", false))
	UI.style_checkbox(invert)
	content.add_child(invert)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	content.add_child(actions)

	var save := UI.make_button("APPLY")
	save.pressed.connect(func() -> void:
		_settings["camera_preset"] = _preset_name(preset.selected)
		_settings["mouse_sensitivity"] = sensitivity.value
		_settings["invert_camera_y"] = invert.button_pressed
		Settings.save_settings(_settings)
		var player := get_parent().get_node_or_null("Player") as ThirdPersonPlayer
		if player != null:
			player.apply_user_settings(_settings)
		_show_pause_page()
	)
	actions.add_child(save)
	save.grab_focus()

	var back := UI.make_button("BACK")
	back.pressed.connect(_show_pause_page)
	actions.add_child(back)


func _build_debug_hud() -> void:
	_debug_panel = UI.make_panel()
	_debug_panel.position = Vector2(20, 20)
	_debug_panel.custom_minimum_size = Vector2(250, 100)
	add_child(_debug_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 2)
	margin.add_theme_constant_override("margin_right", 2)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	_debug_panel.add_child(margin)

	_debug_label = UI.make_label("FPS --\nSTATE --\nSPEED --", 11, UI.TEXT)
	_debug_label.add_theme_font_size_override("font_size", 11)
	margin.add_child(_debug_label)


func _update_debug_text() -> void:
	var player := get_parent().get_node_or_null("Player") as ThirdPersonPlayer
	if player == null:
		_debug_label.text = "FPS %d\nPLAYER NOT FOUND" % Engine.get_frames_per_second()
		return

	var state_name := str(player._state_name(player.current_state)).to_upper()
	var camera_distance_value := player.camera_arm.spring_length
	var position_value: Vector3 = player.global_position
	_debug_label.text = (
		"FPS %d   /   %s\nSPEED %.2f M/S   /   %s\nPOS %.1f  %.1f  %.1f\nCAMERA %.2f M"
		% [
			Engine.get_frames_per_second(),
			state_name,
			player.horizontal_speed,
			"RUN" if player.is_running else "WALK",
			position_value.x,
			position_value.y,
			position_value.z,
			camera_distance_value
		]
	)


func _toggle_pause() -> void:
	if get_tree().paused:
		if _in_settings:
			_show_pause_page()
		else:
			_resume()
	else:
		_pause()


func _pause() -> void:
	_show_pause_page()
	_overlay.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true


func _resume() -> void:
	_overlay.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _return_to_main_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func _row_label(value: String) -> Label:
	var label := UI.make_label(value, 10, UI.MUTED, true)
	label.custom_minimum_size.x = 145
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
