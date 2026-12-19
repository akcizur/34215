extends CharacterBody3D
class_name ThirdPersonPlayer
## Camera-relative third-person RPG controller for Godot 4.7+.
## The physics body stays upright; only VisualRoot turns toward movement.

@export_group("Movement")
@export_range(0.5, 10.0, 0.1) var walk_speed: float = 4.5
@export_range(1.0, 14.0, 0.1) var sprint_speed: float = 7.2
@export_range(1.0, 30.0, 0.5) var acceleration: float = 18.0
@export_range(1.0, 40.0, 0.5) var deceleration: float = 22.0
@export_range(1.0, 20.0, 0.5) var turn_speed: float = 12.0
@export_range(1.0, 10.0, 0.1) var jump_velocity: float = 5.2

@export_group("Camera")
@export_range(0.0005, 0.01, 0.0001) var mouse_sensitivity: float = 0.0025
@export_range(2.0, 8.0, 0.1) var camera_distance: float = 4.3
@export_range(-1.0, 1.0, 0.05) var camera_shoulder_offset: float = 0.35
@export_range(-80.0, 10.0, 1.0) var camera_min_pitch: float = -55.0
@export_range(-10.0, 80.0, 1.0) var camera_max_pitch: float = 20.0
@export_range(0.1, 1.0, 0.05) var zoom_step: float = 0.35

@onready var visual_root: Node3D = $VisualRoot
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera_arm: SpringArm3D = $CameraPivot/SpringArm3D

var _camera_yaw: float = 0.0
var _camera_pitch: float = deg_to_rad(-12.0)
var _gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity"))


func _ready() -> void:
	_setup_default_input_map()
	_camera_yaw = camera_pivot.rotation.y
	camera_pivot.position.x = camera_shoulder_offset
	camera_arm.spring_length = camera_distance
	camera_pivot.rotation = Vector3(_camera_pitch, _camera_yaw, 0.0)
	camera_arm.add_excluded_object(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_camera_yaw -= event.relative.x * mouse_sensitivity
		_camera_pitch -= event.relative.y * mouse_sensitivity
		_camera_pitch = clampf(
			_camera_pitch,
			deg_to_rad(camera_min_pitch),
			deg_to_rad(camera_max_pitch)
		)
		camera_pivot.rotation = Vector3(_camera_pitch, _camera_yaw, 0.0)
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return

		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_camera_distance(camera_arm.spring_length - zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_camera_distance(camera_arm.spring_length + zoom_step)


func _physics_process(delta: float) -> void:
	var input_vector := Input.get_vector(
		"move_left",
		"move_right",
		"move_forward",
		"move_back"
	)

	# Movement is relative to camera yaw, not the character's current rotation.
	var camera_forward := Vector3(-sin(_camera_yaw), 0.0, -cos(_camera_yaw))
	var camera_right := Vector3(cos(_camera_yaw), 0.0, -sin(_camera_yaw))
	var move_direction := (
		camera_right * input_vector.x
		+ camera_forward * -input_vector.y
	).normalized()

	var target_speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var target_velocity := move_direction * target_speed
	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var movement_rate := acceleration if move_direction.length_squared() > 0.001 else deceleration
	horizontal_velocity = horizontal_velocity.move_toward(target_velocity, movement_rate * delta)
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z

	if is_on_floor():
		if Input.is_action_just_pressed("jump"):
			velocity.y = jump_velocity
	else:
		velocity.y -= _gravity * delta

	if move_direction.length_squared() > 0.001:
		var target_rotation := atan2(-move_direction.x, -move_direction.z)
		var turn_weight := 1.0 - exp(-turn_speed * delta)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_rotation, turn_weight)

	move_and_slide()


func _set_camera_distance(value: float) -> void:
	camera_arm.spring_length = clampf(value, 2.2, 6.0)


func _setup_default_input_map() -> void:
	_bind_default_key("move_forward", KEY_W)
	_bind_default_key("move_back", KEY_S)
	_bind_default_key("move_left", KEY_A)
	_bind_default_key("move_right", KEY_D)
	_bind_default_key("jump", KEY_SPACE)
	_bind_default_key("sprint", KEY_SHIFT)


func _bind_default_key(action_name: StringName, physical_keycode: int) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)

	for existing_event in InputMap.action_get_events(action_name):
		if existing_event is InputEventKey:
			var key_event := existing_event as InputEventKey
			if key_event.physical_keycode == physical_keycode:
				return

	var input_event := InputEventKey.new()
	input_event.physical_keycode = physical_keycode
	InputMap.action_add_event(action_name, input_event)
