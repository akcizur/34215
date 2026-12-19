extends CharacterBody3D
class_name ThirdPersonPlayer
## Native Godot CharacterBody3D controller based on the uploaded playtest spec.
## Audio-free by design. Uses move_and_slide(), camera-relative movement and SpringArm collision.

const Settings = preload("res://scripts/game_settings.gd")
const MIXAMO_MODEL_PATH := "res://assets/characters/mixamo_base.glb"

signal locomotion_state_changed(state: StringName)
signal jumped
signal landed(impact_speed: float)
signal wall_hit(impact_speed: float)

enum CameraPreset {
	SHOULDER,
	CLOSE_COMBAT,
	WIDE_CHASE,
	ISOMETRIC
}

enum LocomotionState {
	IDLE,
	WALK,
	RUN,
	JUMP,
	FALL,
	LANDING,
	KICK,
	KNOCKED_DOWN,
	GET_UP
}

@export_group("Movement")
@export_range(1.0, 8.0, 0.1) var walking_speed: float = 3.0
@export_range(2.0, 14.0, 0.1) var running_speed: float = 5.0
@export_range(2.0, 12.0, 0.1) var jump_velocity: float = 4.5
@export_range(2.0, 25.0, 0.1) var gravity: float = 9.8
@export_range(1.0, 30.0, 0.5) var ground_acceleration: float = 18.0
@export_range(1.0, 40.0, 0.5) var ground_deceleration: float = 22.0
@export_range(0.05, 1.0, 0.05) var air_control: float = 0.45
@export_range(1.0, 25.0, 0.5) var visuals_rotation_smoothness: float = 10.0
@export_range(0.0, 0.3, 0.01) var coyote_time: float = 0.12
@export_range(0.0, 0.3, 0.01) var jump_buffer_time: float = 0.16
@export_range(30.0, 60.0, 1.0) var maximum_floor_angle_deg: float = 48.0
@export_range(0.1, 0.6, 0.01) var floor_snap_distance: float = 0.35

@export_group("Camera")
@export var camera_preset: CameraPreset = CameraPreset.SHOULDER
@export var use_custom_camera_settings: bool = false
@export_range(0.0005, 0.01, 0.0001) var horizontal_mouse_sensitivity: float = 0.0022
@export_range(0.0005, 0.01, 0.0001) var vertical_mouse_sensitivity: float = 0.0022
@export_range(-90.0, 0.0, 1.0) var camera_min_pitch_deg: float = -90.0
@export_range(0.0, 75.0, 1.0) var camera_max_pitch_deg: float = 45.0
@export_range(0.6, 4.5, 0.05) var camera_distance: float = 1.23577
@export_range(0.6, 4.0, 0.05) var minimum_camera_distance: float = 0.75
@export_range(1.0, 6.0, 0.05) var maximum_camera_distance: float = 3.8
@export_range(0.05, 0.75, 0.01) var camera_zoom_step: float = 0.18
@export_range(0.0, 2.5, 0.05) var camera_shake_intensity: float = 1.0
@export_range(60.0, 90.0, 1.0) var default_camera_fov: float = 70.0
@export_range(65.0, 100.0, 1.0) var sprint_camera_fov: float = 78.0
@export_range(0.1, 1.0, 0.05) var camera_fov_smoothing: float = 0.5
@export_range(0.5, 5.0, 0.1) var gamepad_look_speed: float = 2.4
@export_range(0.05, 0.35, 0.01) var gamepad_deadzone: float = 0.15

@export_group("Animation")
@export_range(0.0, 1.0, 0.05) var animation_blend_time: float = 0.2
@export_range(0.5, 5.0, 0.1) var walk_animation_rate: float = 1.6
@export_range(0.5, 5.0, 0.1) var run_animation_rate: float = 2.6
@export_range(0.1, 1.0, 0.05) var kick_duration: float = 0.55
@export_range(0.1, 2.0, 0.05) var get_up_duration: float = 0.9
@export_range(0.0, 360.0, 1.0) var mixamo_model_yaw_offset_degrees: float = 180.0
@export var mixamo_model_vertical_offset: float = 0.0
@export var mixamo_model_scale: Vector3 = Vector3.ONE

@export_group("Camera Mount")
@export var camera_mount_height: float = 1.377
@export var camera_offset: Vector2 = Vector2(0.358389, 0.481816)

@onready var visual_root: Node3D = $VisualRoot
@onready var procedural_rig: Node3D = $VisualRoot/ProceduralRig
@onready var torso_pivot: Node3D = $VisualRoot/ProceduralRig/TorsoPivot
@onready var left_arm: Node3D = $VisualRoot/ProceduralRig/TorsoPivot/ArmL
@onready var right_arm: Node3D = $VisualRoot/ProceduralRig/TorsoPivot/ArmR
@onready var left_leg: Node3D = $VisualRoot/ProceduralRig/LegL
@onready var right_leg: Node3D = $VisualRoot/ProceduralRig/LegR
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D

var current_state: LocomotionState = LocomotionState.IDLE
var is_running: bool = false
var horizontal_speed: float = 0.0
var invert_camera_y: bool = false

var _camera_yaw: float = 0.0
var _camera_pitch: float = deg_to_rad(-12.0)
var _camera_shake_trauma: float = 0.0
var _camera_shake_clock: float = 0.0
var _jump_buffer_timer: float = 0.0
var _coyote_timer: float = 0.0
var _landing_timer: float = 0.0
var _action_timer: float = 0.0
var _action_state: LocomotionState = LocomotionState.IDLE
var _is_knocked_down: bool = false
var _walk_phase: float = 0.0
var _wall_impact_cooldown: float = 0.0
var _animation_player: AnimationPlayer
var _animation_tree: AnimationTree
var _animation_playback: AnimationNodeStateMachinePlayback
var _animation_clip_by_state: Dictionary = {}
var _animation_states: Dictionary = {}
var _mixamo_character: Node3D
var _mixamo_model_loaded: bool = false
var _spawn_transform: Transform3D


func _ready() -> void:
	_setup_input_map()
	_configure_character_body()
	_spawn_transform = global_transform
	apply_user_settings(Settings.load_settings())

	_load_mixamo_character()
	_find_animation_player()

	var mixamo_runtime_ready := (
		_mixamo_model_loaded
		and _animation_tree != null
		and _animation_tree.active
	)
	procedural_rig.visible = not mixamo_runtime_ready
	if _mixamo_model_loaded and not mixamo_runtime_ready:
		if _mixamo_character != null:
			_mixamo_character.visible = false
		push_warning("Mixamo animation runtime could not be initialized. Using the procedural fallback.")

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_set_locomotion_state(LocomotionState.IDLE)


func apply_user_settings(values: Dictionary) -> void:
	var preset_name := str(values.get("camera_preset", "SHOULDER"))
	match preset_name:
		"CLOSE_COMBAT":
			camera_preset = CameraPreset.CLOSE_COMBAT
		"WIDE_CHASE":
			camera_preset = CameraPreset.WIDE_CHASE
		"ISOMETRIC":
			camera_preset = CameraPreset.ISOMETRIC
		_:
			camera_preset = CameraPreset.SHOULDER

	horizontal_mouse_sensitivity = clampf(float(values.get("mouse_sensitivity", 0.0022)), 0.0007, 0.006)
	vertical_mouse_sensitivity = horizontal_mouse_sensitivity
	invert_camera_y = bool(values.get("invert_camera_y", false))
	_apply_camera_preset()

	camera_pivot.position = Vector3(0.0, camera_mount_height, 0.0)
	camera_arm.spring_length = camera_distance
	camera.position = Vector3(camera_offset.x, camera_offset.y, 0.0)
	camera.fov = default_camera_fov


func _apply_camera_preset() -> void:
	if use_custom_camera_settings:
		return

	match camera_preset:
		CameraPreset.SHOULDER:
			camera_mount_height = 1.377
			camera_offset = Vector2(0.358389, 0.481816)
			camera_distance = 1.23577
			_camera_pitch = deg_to_rad(-12.0)
		CameraPreset.CLOSE_COMBAT:
			camera_mount_height = 1.44
			camera_offset = Vector2(0.46, 0.24)
			camera_distance = 0.95
			_camera_pitch = deg_to_rad(-10.0)
		CameraPreset.WIDE_CHASE:
			camera_mount_height = 1.5
			camera_offset = Vector2(0.0, 0.65)
			camera_distance = 2.35
			_camera_pitch = deg_to_rad(-14.0)
		CameraPreset.ISOMETRIC:
			camera_mount_height = 1.75
			camera_offset = Vector2(0.0, 2.1)
			camera_distance = 3.3
			_camera_pitch = deg_to_rad(-25.0)


func _configure_character_body() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	up_direction = Vector3.UP
	floor_max_angle = deg_to_rad(maximum_floor_angle_deg)
	floor_snap_length = floor_snap_distance
	floor_constant_speed = true
	floor_stop_on_slope = true
	floor_block_on_wall = true
	max_slides = 6
	safe_margin = 0.001


func _load_mixamo_character() -> void:
	if not ResourceLoader.exists(MIXAMO_MODEL_PATH):
		push_warning(
			"Mixamo model not found at %s. Run tools/import_mixamo_character.ps1 " % MIXAMO_MODEL_PATH
			+ "against your original metadata.zip. Procedural character remains enabled."
		)
		return

	var packed_model := ResourceLoader.load(MIXAMO_MODEL_PATH) as PackedScene
	if packed_model == null:
		push_error("Mixamo GLB exists but Godot could not import it as a PackedScene.")
		return

	var imported_root := packed_model.instantiate()
	if not imported_root is Node3D:
		imported_root.queue_free()
		push_error("The imported Mixamo scene root is not a Node3D.")
		return

	var model_pivot := Node3D.new()
	model_pivot.name = "MixamoCharacterPivot"
	model_pivot.position.y = mixamo_model_vertical_offset
	model_pivot.rotation_degrees.y = mixamo_model_yaw_offset_degrees
	model_pivot.scale = mixamo_model_scale
	visual_root.add_child(model_pivot)

	imported_root.name = "MixamoBase"
	model_pivot.add_child(imported_root)
	_mixamo_character = model_pivot
	_mixamo_model_loaded = true


func _find_animation_player() -> void:
	if not _mixamo_model_loaded:
		return

	var players := find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		push_error("Mixamo model loaded, but no AnimationPlayer was imported. Check the GLB import settings.")
		return

	_animation_player = players[0] as AnimationPlayer
	if _animation_player == null:
		push_error("Could not cast the imported Mixamo AnimationPlayer.")
		return

	_build_mixamo_animation_tree()


func _resolve_animation_clip(preferred_name: StringName) -> StringName:
	if _animation_player == null:
		return &""

	var target := String(preferred_name).to_lower()
	for available_name in _animation_player.get_animation_list():
		var candidate := String(available_name)
		var normalized := candidate.to_lower()
		if normalized == target or normalized.ends_with("/" + target) or normalized.ends_with("::" + target):
			return available_name

	return &""


func _make_animation_node(clip_name: StringName, should_loop: bool) -> AnimationNodeAnimation:
	var clip := _animation_player.get_animation(clip_name)
	clip.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE

	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node


func _build_mixamo_animation_tree() -> void:
	_animation_clip_by_state.clear()
	_animation_states.clear()

	var idle_clip := _resolve_animation_clip(&"idle")
	if idle_clip == &"":
		push_error("Mixamo GLB does not contain the required idle animation.")
		return

	var walk_clip := _resolve_animation_clip(&"walking")
	var run_clip := _resolve_animation_clip(&"running")
	var kick_clip := _resolve_animation_clip(&"kick")
	var knock_down_clip := _resolve_animation_clip(&"knock_down")
	var get_up_clip := _resolve_animation_clip(&"get_up")
	var jump_clip := _resolve_animation_clip(&"jump")
	var fall_clip := _resolve_animation_clip(&"fall")
	var landing_clip := _resolve_animation_clip(&"landing")

	_animation_clip_by_state = {
		"idle": idle_clip,
		"walking": walk_clip if walk_clip != &"" else idle_clip,
		"running": run_clip if run_clip != &"" else (walk_clip if walk_clip != &"" else idle_clip),
		"kick": kick_clip,
		"knock_down": knock_down_clip,
		"get_up": get_up_clip,
		"jump": jump_clip,
		"fall": fall_clip,
		"landing": landing_clip
	}

	var locomotion := AnimationNodeBlendSpace1D.new()
	locomotion.min_space = 0.0
	locomotion.max_space = running_speed
	locomotion.snap = 0.01
	locomotion.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_INTERPOLATED
	locomotion.add_blend_point(_make_animation_node(idle_clip, true), 0.0, -1, &"idle")
	locomotion.add_blend_point(
		_make_animation_node(_animation_clip_by_state["walking"], true),
		minf(walking_speed, running_speed * 0.75),
		-1,
		&"walking"
	)
	locomotion.add_blend_point(
		_make_animation_node(_animation_clip_by_state["running"], true),
		running_speed,
		-1,
		&"running"
	)

	var state_machine := AnimationNodeStateMachine.new()
	state_machine.add_node(&"locomotion", locomotion, Vector2(0, 0))

	var state_names: Array[StringName] = [&"locomotion"]
	var one_shot_clips := {
		"kick": kick_clip,
		"knock_down": knock_down_clip,
		"get_up": get_up_clip
	}
	var graph_positions := {
		"kick": Vector2(260, -110),
		"knock_down": Vector2(260, 0),
		"get_up": Vector2(260, 110),
		"jump": Vector2(480, -150),
		"fall": Vector2(480, -45),
		"landing": Vector2(480, 70)
	}

	for state_name in one_shot_clips.keys():
		var clip_name: StringName = one_shot_clips[state_name]
		if clip_name == &"":
			continue
		var loops: bool = String(state_name) == "fall"
		state_machine.add_node(
			StringName(state_name),
			_make_animation_node(clip_name, loops),
			graph_positions[state_name]
		)
		state_names.append(StringName(state_name))

	for from_state in state_names:
		for to_state in state_names:
			if from_state == to_state:
				continue
			var transition := AnimationNodeStateMachineTransition.new()
			transition.xfade_time = animation_blend_time
			transition.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
			transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
			state_machine.add_transition(from_state, to_state, transition)

	_animation_tree = AnimationTree.new()
	_animation_tree.name = "MixamoAnimationTree"
	_animation_tree.tree_root = state_machine
	add_child(_animation_tree)
	_animation_tree.anim_player = _animation_tree.get_path_to(_animation_player)
	_animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	_animation_tree.active = true

	_animation_states[&"locomotion"] = true
	for state_name in state_names:
		_animation_states[state_name] = true

	_animation_playback = _animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	if _animation_playback == null:
		push_error("Could not create AnimationTree state-machine playback.")
		_animation_tree.active = false
		return

	_animation_playback.state_finished.connect(_on_animation_state_finished)
	_animation_playback.start(&"locomotion")
	_animation_tree.set("parameters/locomotion/blend_position", 0.0)


func _on_animation_state_finished(state_name: StringName) -> void:
	if state_name == &"get_up" or state_name == &"kick":
		_action_timer = 0.0


func _update_animation_blend() -> void:
	if _animation_tree == null or not _animation_tree.active:
		return

	var blend_speed := horizontal_speed
	if current_state in [
		LocomotionState.JUMP,
		LocomotionState.FALL,
		LocomotionState.LANDING,
		LocomotionState.KICK,
		LocomotionState.KNOCKED_DOWN,
		LocomotionState.GET_UP
	]:
		blend_speed = 0.0

	_animation_tree.set(
		"parameters/locomotion/blend_position",
		clampf(blend_speed, 0.0, running_speed)
	)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_camera_look(event.relative.x, event.relative.y)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
			return

		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_camera_distance(camera_arm.spring_length - camera_zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_camera_distance(camera_arm.spring_length + camera_zoom_step)


func _physics_process(delta: float) -> void:
	_wall_impact_cooldown = maxf(0.0, _wall_impact_cooldown - delta)
	_landing_timer = maxf(0.0, _landing_timer - delta)
	_action_timer = maxf(0.0, _action_timer - delta)

	var was_on_floor := is_on_floor()
	var pre_move_velocity := velocity
	var pre_landing_speed := maxf(0.0, -velocity.y)

	if Input.is_action_just_pressed("jump"):
		_jump_buffer_timer = jump_buffer_time
	else:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)

	if was_on_floor:
		_coyote_timer = coyote_time
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	_handle_character_actions()

	var input_vector := Input.get_vector(
		"move_left",
		"move_right",
		"move_forward",
		"move_back",
		gamepad_deadzone
	)

	var move_direction := _camera_relative_direction(input_vector)
	is_running = Input.is_action_pressed("run") or _is_gamepad_trigger_run_pressed() or _is_gamepad_stick_run_pressed()
	if _is_knocked_down:
		move_direction = Vector3.ZERO
		is_running = false

	var target_speed := running_speed if is_running else walking_speed
	var target_velocity := move_direction * target_speed * minf(input_vector.length(), 1.0)
	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var has_move_input := move_direction.length_squared() > 0.0025
	var movement_rate := ground_acceleration if has_move_input else ground_deceleration
	if not was_on_floor:
		movement_rate *= air_control
	horizontal_velocity = horizontal_velocity.move_toward(target_velocity, movement_rate * delta)
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z

	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0 and not _is_knocked_down:
		velocity.y = jump_velocity
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		_landing_timer = 0.0
		jumped.emit()
	elif not was_on_floor:
		velocity.y -= gravity * delta

	if has_move_input and not _is_knocked_down:
		var target_yaw := atan2(-move_direction.x, -move_direction.z)
		var turn_weight := 1.0 - exp(-visuals_rotation_smoothness * delta)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, turn_weight)

	move_and_slide()

	if not was_on_floor and is_on_floor() and pre_landing_speed > 1.2:
		_landing_timer = 0.18
		var landing_trauma := minf(1.0, (pre_landing_speed - 1.0) / 8.5) * camera_shake_intensity
		_add_camera_trauma(landing_trauma)
		landed.emit(pre_landing_speed)

	_detect_wall_impact(pre_move_velocity)

	horizontal_speed = Vector2(velocity.x, velocity.z).length()
	_update_locomotion_state()
	_update_animation_blend()
	_update_procedural_animation(delta, input_vector)


func _process(delta: float) -> void:
	_update_gamepad_camera(delta)
	_update_camera(delta)


func _camera_relative_direction(input_vector: Vector2) -> Vector3:
	var camera_forward := Vector3(-sin(_camera_yaw), 0.0, -cos(_camera_yaw))
	var camera_right := Vector3(cos(_camera_yaw), 0.0, -sin(_camera_yaw))
	return (camera_right * input_vector.x + camera_forward * -input_vector.y).normalized()


func _handle_character_actions() -> void:
	if Input.is_action_just_pressed("reset_player"):
		global_transform = _spawn_transform
		velocity = Vector3.ZERO
		visual_root.rotation = Vector3.ZERO
		_camera_yaw = 0.0
		camera_pivot.rotation = Vector3(_camera_pitch, _camera_yaw, 0.0)
		_is_knocked_down = false
		_action_timer = 0.0
		_camera_shake_trauma = 0.0
		_set_locomotion_state(LocomotionState.IDLE)
		return

	if Input.is_action_just_pressed("get_up") and _is_knocked_down:
		_is_knocked_down = false
		_start_action(LocomotionState.GET_UP, &"get_up", get_up_duration)
		return

	if _is_knocked_down:
		return

	if Input.is_action_just_pressed("knock_down"):
		_is_knocked_down = true
		_action_timer = 0.0
		_action_state = LocomotionState.KNOCKED_DOWN
		_play_animation(&"knock_down", false)
		return

	if Input.is_action_just_pressed("kick") and is_on_floor() and _action_timer <= 0.0:
		_start_action(LocomotionState.KICK, &"kick", kick_duration)


func _start_action(action_state: LocomotionState, animation_name: StringName, fallback_duration: float) -> void:
	_action_state = action_state
	_action_timer = fallback_duration
	_play_animation(animation_name, false)
	var clip_name: StringName = _animation_clip_by_state.get(String(animation_name), &"")
	if _animation_player != null and clip_name != &"" and _animation_player.has_animation(clip_name):
		var clip := _animation_player.get_animation(clip_name)
		_action_timer = maxf(clip.length, 0.1)


func _update_locomotion_state() -> void:
	if _is_knocked_down:
		_set_locomotion_state(LocomotionState.KNOCKED_DOWN)
	elif _action_timer > 0.0:
		_set_locomotion_state(_action_state)
	elif not is_on_floor():
		if velocity.y > 0.1:
			_set_locomotion_state(LocomotionState.JUMP)
		else:
			_set_locomotion_state(LocomotionState.FALL)
	elif _landing_timer > 0.0:
		_set_locomotion_state(LocomotionState.LANDING)
	elif horizontal_speed > 3.5 and is_running:
		_set_locomotion_state(LocomotionState.RUN)
	elif horizontal_speed > 0.15:
		_set_locomotion_state(LocomotionState.WALK)
	else:
		_set_locomotion_state(LocomotionState.IDLE)


func _set_locomotion_state(next_state: LocomotionState) -> void:
	if current_state == next_state:
		return
	current_state = next_state
	locomotion_state_changed.emit(_state_name(next_state))
	_play_animation(_animation_for_state(next_state), next_state in [
		LocomotionState.IDLE,
		LocomotionState.WALK,
		LocomotionState.RUN
	])


func _state_name(state: LocomotionState) -> StringName:
	match state:
		LocomotionState.IDLE:
			return &"idle"
		LocomotionState.WALK:
			return &"walk"
		LocomotionState.RUN:
			return &"run"
		LocomotionState.JUMP:
			return &"jump"
		LocomotionState.FALL:
			return &"fall"
		LocomotionState.LANDING:
			return &"landing"
		LocomotionState.KICK:
			return &"kick"
		LocomotionState.KNOCKED_DOWN:
			return &"knock_down"
		LocomotionState.GET_UP:
			return &"get_up"
	return &"idle"


func _animation_for_state(state: LocomotionState) -> StringName:
	match state:
		LocomotionState.KICK:
			return &"kick"
		LocomotionState.KNOCKED_DOWN:
			return &"knock_down"
		LocomotionState.GET_UP:
			return &"get_up"
		LocomotionState.JUMP:
			return &"jump"
		LocomotionState.FALL:
			return &"fall"
		LocomotionState.LANDING:
			return &"landing"
		_:
			return &"locomotion"


func _clip_for_animation_state(animation_state: StringName) -> StringName:
	if animation_state == &"locomotion":
		if current_state == LocomotionState.RUN:
			return _animation_clip_by_state.get("running", &"")
		if current_state == LocomotionState.WALK:
			return _animation_clip_by_state.get("walking", &"")
		return _animation_clip_by_state.get("idle", "")

	return _animation_clip_by_state.get(String(animation_state), &"")


func _play_animation(animation_state: StringName, should_loop: bool) -> void:
	if animation_state == &"":
		return

	if _animation_tree != null and _animation_tree.active and _animation_playback != null:
		if _animation_states.has(animation_state):
			if _animation_playback.get_current_node() != animation_state:
				_animation_playback.travel(animation_state)
		elif _animation_states.has(&"locomotion"):
			_animation_playback.travel(&"locomotion")
		return

	if _animation_player == null:
		return

	var clip_name := _clip_for_animation_state(animation_state)
	if clip_name == &"" or not _animation_player.has_animation(clip_name):
		return
	if _animation_player.current_animation == clip_name and _animation_player.is_playing():
		return

	var animation := _animation_player.get_animation(clip_name)
	animation.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE
	_animation_player.play(clip_name, animation_blend_time)


func _update_procedural_animation(delta: float, input_vector: Vector2) -> void:
	if _mixamo_model_loaded:
		return

	var moving := is_on_floor() and horizontal_speed > 0.15 and not _is_knocked_down
	var running_now := moving and is_running
	var frequency := run_animation_rate * TAU if running_now else walk_animation_rate * TAU
	if moving:
		_walk_phase = fposmod(_walk_phase + delta * frequency, TAU)
		var swing := sin(_walk_phase) * (0.62 if running_now else 0.42)
		left_leg.rotation.x = lerpf(left_leg.rotation.x, swing, 1.0 - exp(-12.0 * delta))
		right_leg.rotation.x = lerpf(right_leg.rotation.x, -swing, 1.0 - exp(-12.0 * delta))
		left_arm.rotation.x = lerpf(left_arm.rotation.x, -swing * 0.68, 1.0 - exp(-10.0 * delta))
		right_arm.rotation.x = lerpf(right_arm.rotation.x, swing * 0.68, 1.0 - exp(-10.0 * delta))
		torso_pivot.position.y = 1.12 + abs(sin(_walk_phase * 2.0)) * (0.055 if running_now else 0.03)
		torso_pivot.rotation.x = -0.09 if running_now else -0.025
	else:
		var relax := 1.0 - exp(-10.0 * delta)
		left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.0, relax)
		right_leg.rotation.x = lerpf(right_leg.rotation.x, 0.0, relax)
		left_arm.rotation.x = lerpf(left_arm.rotation.x, 0.0, relax)
		right_arm.rotation.x = lerpf(right_arm.rotation.x, 0.0, relax)
		left_arm.rotation.z = lerpf(left_arm.rotation.z, 0.0, relax)
		right_arm.rotation.z = lerpf(right_arm.rotation.z, 0.0, relax)
		torso_pivot.position.y = lerpf(torso_pivot.position.y, 1.12 + sin(Time.get_ticks_msec() * 0.001 * 2.2) * 0.012, relax)
		torso_pivot.rotation.x = lerpf(torso_pivot.rotation.x, 0.0, relax)

	if current_state == LocomotionState.JUMP:
		left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.22, 1.0 - exp(-8.0 * delta))
		right_leg.rotation.x = lerpf(right_leg.rotation.x, -0.18, 1.0 - exp(-8.0 * delta))
	elif current_state == LocomotionState.FALL:
		left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.16, 1.0 - exp(-6.0 * delta))
		right_leg.rotation.x = lerpf(right_leg.rotation.x, 0.16, 1.0 - exp(-6.0 * delta))
	elif current_state == LocomotionState.KICK:
		right_leg.rotation.x = lerpf(right_leg.rotation.x, -0.95, 1.0 - exp(-16.0 * delta))
	elif current_state == LocomotionState.KNOCKED_DOWN:
		torso_pivot.rotation.x = lerpf(torso_pivot.rotation.x, 0.95, 1.0 - exp(-5.0 * delta))
		left_arm.rotation.z = lerpf(left_arm.rotation.z, 0.75, 1.0 - exp(-5.0 * delta))
		right_arm.rotation.z = lerpf(right_arm.rotation.z, -0.75, 1.0 - exp(-5.0 * delta))
	elif current_state == LocomotionState.GET_UP:
		var recovery := 1.0 - exp(-4.0 * delta)
		torso_pivot.rotation.x = lerpf(torso_pivot.rotation.x, 0.0, recovery)
		left_arm.rotation.z = lerpf(left_arm.rotation.z, 0.0, recovery)
		right_arm.rotation.z = lerpf(right_arm.rotation.z, 0.0, recovery)


func _is_gamepad_trigger_run_pressed() -> bool:
	for device_id in Input.get_connected_joypads():
		if Input.get_joy_axis(device_id, JOY_AXIS_TRIGGER_RIGHT) > 0.4:
			return true
	return false


func _is_gamepad_stick_run_pressed() -> bool:
	for device_id in Input.get_connected_joypads():
		var stick := Vector2(
			Input.get_joy_axis(device_id, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(device_id, JOY_AXIS_LEFT_Y)
		)
		if stick.length() >= 0.78:
			return true
	return false


func _update_gamepad_camera(delta: float) -> void:
	for device_id in Input.get_connected_joypads():
		var look := Vector2(
			Input.get_joy_axis(device_id, JOY_AXIS_RIGHT_X),
			Input.get_joy_axis(device_id, JOY_AXIS_RIGHT_Y)
		)
		if look.length() <= gamepad_deadzone:
			continue

		var strength := (look.length() - gamepad_deadzone) / (1.0 - gamepad_deadzone)
		look = look.normalized() * clampf(strength, 0.0, 1.0)
		_camera_yaw -= look.x * gamepad_look_speed * delta
		var pitch_sign := 1.0 if invert_camera_y else -1.0
		_camera_pitch += look.y * gamepad_look_speed * delta * pitch_sign
		_apply_camera_rotation()
		break


func _apply_camera_look(delta_x: float, delta_y: float) -> void:
	_camera_yaw -= delta_x * horizontal_mouse_sensitivity
	var pitch_sign := 1.0 if invert_camera_y else -1.0
	_camera_pitch += delta_y * vertical_mouse_sensitivity * pitch_sign
	_apply_camera_rotation()


func _apply_camera_rotation() -> void:
	_camera_pitch = clampf(
		_camera_pitch,
		deg_to_rad(camera_min_pitch_deg),
		deg_to_rad(camera_max_pitch_deg)
	)
	camera_pivot.rotation = Vector3(_camera_pitch, _camera_yaw, 0.0)


func _update_camera(delta: float) -> void:
	_camera_shake_clock += delta * 25.0
	_camera_shake_trauma = maxf(0.0, _camera_shake_trauma - 1.4 * delta)
	var shake := _camera_shake_trauma * _camera_shake_trauma * camera_shake_intensity

	var shake_x := _deterministic_noise(_camera_shake_clock + 100.0) * 0.05 * shake
	var shake_y := _deterministic_noise(_camera_shake_clock + 150.0) * 0.06 * shake
	var shake_roll := _deterministic_noise(_camera_shake_clock + 250.0) * 0.03 * shake

	camera_pivot.position = Vector3(shake_x, camera_mount_height + shake_y, 0.0)
	camera_pivot.rotation = Vector3(_camera_pitch, _camera_yaw, shake_roll)

	var moving_fast := current_state == LocomotionState.RUN and horizontal_speed > 3.5
	var target_fov := sprint_camera_fov if moving_fast else default_camera_fov
	var fov_weight := 1.0 - exp(-5.0 * camera_fov_smoothing * delta)
	camera.fov = lerpf(camera.fov, target_fov, fov_weight)


func _deterministic_noise(value: float) -> float:
	var sample := sin(value * 12.9898) * 43758.5453
	return fposmod(sample, 1.0) * 2.0 - 1.0


func _add_camera_trauma(amount: float) -> void:
	_camera_shake_trauma = minf(1.0, _camera_shake_trauma + maxf(0.0, amount))


func _detect_wall_impact(pre_move_velocity: Vector3) -> void:
	if _wall_impact_cooldown > 0.0:
		return

	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		var normal := collision.get_normal()
		if normal.dot(Vector3.UP) > 0.6:
			continue

		var impact_speed := absf(pre_move_velocity.dot(normal))
		if impact_speed <= 1.35:
			continue

		_wall_impact_cooldown = 0.24
		var trauma := minf(0.85, (impact_speed - 1.0) / 6.0) * camera_shake_intensity
		_add_camera_trauma(trauma)
		wall_hit.emit(impact_speed)
		return


func _set_camera_distance(value: float) -> void:
	camera_arm.spring_length = clampf(value, minimum_camera_distance, maximum_camera_distance)


func _setup_input_map() -> void:
	_bind_keys(&"move_forward", [KEY_W, KEY_UP])
	_bind_keys(&"move_back", [KEY_S, KEY_DOWN])
	_bind_keys(&"move_left", [KEY_A, KEY_LEFT])
	_bind_keys(&"move_right", [KEY_D, KEY_RIGHT])
	_bind_keys(&"run", [KEY_SHIFT])
	_bind_keys(&"jump", [KEY_SPACE])
	_bind_keys(&"kick", [KEY_F])
	_bind_keys(&"knock_down", [KEY_K])
	_bind_keys(&"get_up", [KEY_G])
	_bind_keys(&"reset_player", [KEY_R])

	_bind_joy_axis(&"move_left", JOY_AXIS_LEFT_X, -1.0)
	_bind_joy_axis(&"move_right", JOY_AXIS_LEFT_X, 1.0)
	_bind_joy_axis(&"move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_bind_joy_axis(&"move_back", JOY_AXIS_LEFT_Y, 1.0)

	_bind_joy_button(&"move_forward", JOY_BUTTON_DPAD_UP)
	_bind_joy_button(&"move_back", JOY_BUTTON_DPAD_DOWN)
	_bind_joy_button(&"move_left", JOY_BUTTON_DPAD_LEFT)
	_bind_joy_button(&"move_right", JOY_BUTTON_DPAD_RIGHT)
	_bind_joy_button(&"run", JOY_BUTTON_LEFT_SHOULDER)
	_bind_joy_button(&"run", JOY_BUTTON_RIGHT_SHOULDER)
	_bind_joy_button(&"jump", JOY_BUTTON_A)
	_bind_joy_button(&"kick", JOY_BUTTON_X)
	_bind_joy_button(&"knock_down", JOY_BUTTON_B)
	_bind_joy_button(&"get_up", JOY_BUTTON_Y)


func _bind_keys(action_name: StringName, key_codes: Array[int]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)

	for key_code in key_codes:
		var already_bound := false
		for existing_event in InputMap.action_get_events(action_name):
			if existing_event is InputEventKey:
				if (existing_event as InputEventKey).physical_keycode == key_code:
					already_bound = true
					break
		if already_bound:
			continue

		var key_event := InputEventKey.new()
		key_event.physical_keycode = key_code
		InputMap.action_add_event(action_name, key_event)


func _bind_joy_axis(action_name: StringName, axis: int, axis_value: float) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)

	for existing_event in InputMap.action_get_events(action_name):
		if existing_event is InputEventJoypadMotion:
			var motion_event := existing_event as InputEventJoypadMotion
			if motion_event.axis == axis and is_equal_approx(motion_event.axis_value, axis_value):
				return

	var joy_event := InputEventJoypadMotion.new()
	joy_event.axis = axis
	joy_event.axis_value = axis_value
	InputMap.action_add_event(action_name, joy_event)


func _bind_joy_button(action_name: StringName, button: int) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)

	for existing_event in InputMap.action_get_events(action_name):
		if existing_event is InputEventJoypadButton:
			if (existing_event as InputEventJoypadButton).button_index == button:
				return

	var joy_event := InputEventJoypadButton.new()
	joy_event.button_index = button
	InputMap.action_add_event(action_name, joy_event)
