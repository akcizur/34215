extends RefCounted
class_name MenuUI
## Shared minimal, pill-button UI styling for menu and pause layers.

const BG := Color("#090b0e")
const PANEL := Color("#11151a")
const PANEL_HOVER := Color("#1a2027")
const TEXT := Color("#eef1f3")
const MUTED := Color("#8d969e")
const ACCENT := Color("#d7ff76")
const LINE := Color(1.0, 1.0, 1.0, 0.12)


static func full_rect(control: Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func make_label(
	value: String,
	font_size: int = 16,
	color: Color = TEXT,
	bold: bool = false
) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if bold:
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.2))
	return label


static func make_button(value: String, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(250, 52)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", BG if primary else TEXT)
	button.add_theme_color_override("font_hover_color", BG if primary else ACCENT)
	button.add_theme_color_override("font_pressed_color", BG)
	button.add_theme_color_override("font_focus_color", ACCENT if not primary else BG)

	var normal := _pill_style(ACCENT if primary else PANEL, LINE if not primary else ACCENT)
	var hover := _pill_style(Color("#e5ff9b") if primary else PANEL_HOVER, ACCENT)
	var pressed := _pill_style(Color("#c8ef65") if primary else Color("#252d35"), ACCENT)
	var focus := _pill_style(Color("#161c22"), ACCENT)
	var disabled := _pill_style(Color("#181c20"), Color(1, 1, 1, 0.04))

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("disabled", disabled)
	return button


static func make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.border_color = LINE
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 18
	style.corner_radius_top_right = 18
	style.corner_radius_bottom_left = 18
	style.corner_radius_bottom_right = 18
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", style)
	return panel



static func style_option_button(button: OptionButton) -> void:
	button.add_theme_stylebox_override("normal", _pill_style(PANEL, LINE))
	button.add_theme_stylebox_override("hover", _pill_style(PANEL_HOVER, ACCENT))
	button.add_theme_stylebox_override("pressed", _pill_style(Color("#252d35"), ACCENT))
	button.add_theme_stylebox_override("focus", _pill_style(PANEL, ACCENT))
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", ACCENT)
	button.add_theme_font_size_override("font_size", 12)


static func style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#28313a")
	track.corner_radius_top_left = 999
	track.corner_radius_top_right = 999
	track.corner_radius_bottom_left = 999
	track.corner_radius_bottom_right = 999
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	slider.add_theme_stylebox_override("slider", track)

	var active := StyleBoxFlat.new()
	active.bg_color = ACCENT
	active.corner_radius_top_left = 999
	active.corner_radius_top_right = 999
	active.corner_radius_bottom_left = 999
	active.corner_radius_bottom_right = 999
	active.content_margin_top = 3
	active.content_margin_bottom = 3
	slider.add_theme_stylebox_override("grabber_area", active)
	slider.add_theme_stylebox_override("grabber_area_highlight", active)
	slider.custom_minimum_size.y = 24


static func style_checkbox(check_box: CheckBox) -> void:
	check_box.add_theme_color_override("font_color", MUTED)
	check_box.add_theme_color_override("font_hover_color", TEXT)
	check_box.add_theme_color_override("font_pressed_color", ACCENT)
	check_box.add_theme_font_size_override("font_size", 13)


static func _pill_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 999
	style.corner_radius_top_right = 999
	style.corner_radius_bottom_left = 999
	style.corner_radius_bottom_right = 999
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 11
	style.content_margin_bottom = 11
	return style
