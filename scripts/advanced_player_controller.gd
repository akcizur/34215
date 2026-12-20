extends "res://scripts/player_controller.gd"
class_name PhysicsDrivenRPGPlayer
signal ragdoll_started
signal ragdoll_recovered
## Root-motion driven character motor.
## Animation supplies authored stride/traversal deltas; CharacterBody3D resolves them
## against collision, gravity, slopes and external impulses. No audio is used.

const UAL1_MODEL_PATH := "res://assets/characters/ual1_standard_rm.glb"
const UAL2_LIBRARY_PATH := "res://assets/animation_library/ual2_standard_rm.glb"
const ROOT_BONE_NAME := "root"

# Measured from the supplied root-motion clips, in metres per second.
const UAL_WALK_SPEED := 0.975
const UAL_JOG_SPEED := 5.36
const UAL_SPRINT_SPEED := 8.25

@export_group("Physical motor")
@export_range(0.1, 4.0, 0.05) var jump_height: float = 1.35
@export_range(0.05, 0.45, 0.01) var jump_hold_window: float = 0.20
@export_range(0.3, 1.0, 0.05) var jump_hold_gravity_scale: float = 0.68
@export_range(1.0, 3.0, 0.05) var early_release_gravity_scale: float = 1.85
@export_range(1.0, 3.0, 0.05) var falling_gravity_scale: float = 1.65
@export_range(10.0, 80.0, 1.0) var terminal_fall_speed: float = 42.0
@export_range(0.0, 30.0, 0.5) var ground_friction: float = 15.0
@export_range(10.0, 48.0, 1.0) var slope_slide_start_angle_deg: float = 30.0
@export_range(0.0, 2.0, 0.05) var slope_gravity_scale: float = 1.0
@export_range(0.0, 5.0, 0.1) var slope_dynamic_friction: float = 1.5
@export_range(2.0, 18.0, 0.5) var maximum_slope_speed: float = 12.0
@export_range(0.0, 10.0, 0.25) var air_acceleration: float = 3.5
@export_range(0.0, 4.0, 0.05) var air_control_speed: float = 2.0
@export_range(0.0, 30.0, 0.5) var external_impulse_drag: float = 7.5
@export_range(0.1, 1.0, 0.05) var root_motion_scale: float = 1.0
@export_range(0.1, 0.6, 0.01) var step_height: float = 0.30
@export_range(0.05, 0.35, 0.01) var step_forward_distance: float = 0.18
@export_range(0.25, 1.5, 0.05) var climb_min_height: float = 0.38
@export_range(0.5, 1.6, 0.05) var climb_max_height: float = 1.25
@export_range(0.5, 1.5, 0.05) var climb_detection_distance: float = 0.95
@export_range(0.2, 1.5, 0.05) var slide_minimum_speed: float = 3.0
@export_range(0.05, 0.5, 0.01) var action_crossfade: float = 0.16

@export_group("Active ragdoll")
@export_range(5.0, 25.0, 0.5) var ragdoll_hit_threshold: float = 11.0
@export_range(0.1, 2.0, 0.05) var ragdoll_impulse_scale: float = 0.65
@export_range(0.5, 2.0, 0.05) var ragdoll_camera_height: float = 0.85

@export_group("Animation speed calibration")
@export_range(0.25, 3.0, 0.05) var walk_root_speed: float = UAL_WALK_SPEED
@export_range(2.0, 7.0, 0.05) var jog_root_speed: float = UAL_JOG_SPEED
@export_range(5.0, 12.0, 0.05) var sprint_root_speed: float = UAL_SPRINT_SPEED

var _ual_character: Node3D
var _ual_animation_player: AnimationPlayer
var _ual_model_pivot: Node3D
var _ual_enabled: bool = false
var _ual_states: Dictionary = {}
var _ual_clips: Dictionary = {}
var _ual_playback: AnimationNodeStateMachinePlayback
var _active_ual_action: StringName = &""
var _jump_buffer: float = 0.0
var _coyote: float = 0.0
var _jump_hold_remaining: float = 0.0
var _jumping: bool = false
var _knocked_down: bool = false
var _external_velocity: Vector3 = Vector3.ZERO
var _last_root_delta: Vector3 = Vector3.ZERO
var _last_floor_normal: Vector3 = Vector3.UP
var _slide_requested_exit: bool = false
var _climb_locked: bool = false
var _action_fallback_timer: float = 0.0
var _advanced_spawn_transform: Transform3D
var _active_ragdoll: ActiveRagdollSystem
var _ragdoll_collision_shape: CollisionShape3D
var _ragdoll_camera_local_position: Vector3 = Vector3.ZERO
var _is_active_ragdoll: bool = false


func _setup_input_map() -> void:
	super._setup_input_map()
	_bind_keys(&"roll", [KEY_Q])
	_bind_keys(&"climb", [KEY_E])
	_bind_keys(&"crouch", [KEY_C])
	_bind_keys(&"sprint", [KEY_ALT])
	_bind_keys(&"attack_light", [KEY_J])
	_bind_keys(&"attack_heavy", [KEY_H])
	_bind_keys(&"attack_combo", [KEY_V])
	_bind_mouse_button(&"attack_light", MOUSE_BUTTON_LEFT)
	_bind_mouse_button(&"attack_heavy", MOUSE_BUTTON_RIGHT)


func _bind_mouse_button(action_name: StringName, button_index: MouseButton) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for event in InputMap.action_get_events(action_name):
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == button_index:
			return
	var mouse_event := InputEventMouseButton.new()
	mouse_event.button_index = button_index
	InputMap.action_add_event(action_name, mouse_event)


func _configure_character_body() -> void:
	super._configure_character_body()
	# Slopes above the static-friction threshold are allowed to accelerate the body.
	floor_stop_on_slope = false
	floor_constant_speed = true


func _load_mixamo_character() -> void:
	if not ResourceLoader.exists(UAL1_MODEL_PATH):
		_ual_enabled = false
		super._load_mixamo_character()
		return

	var packed_model := ResourceLoader.load(UAL1_MODEL_PATH) as PackedScene
	if packed_model == null:
		push_error("UAL1 root-motion character exists but could not be loaded as a PackedScene.")
		_ual_enabled = false
		return

	var imported_root := packed_model.instantiate()
	if not imported_root is Node3D:
		imported_root.queue_free()
		push_error("UAL1 imported root is not a Node3D.")
		_ual_enabled = false
		return

	_ual_model_pivot = Node3D.new()
	_ual_model_pivot.name = "UALCharacterPivot"
	_ual_model_pivot.position.y = mixamo_model_vertical_offset
	_ual_model_pivot.rotation_degrees.y = mixamo_model_yaw_offset_degrees
	_ual_model_pivot.scale = mixamo_model_scale
	visual_root.add_child(_ual_model_pivot)

	imported_root.name = "UAL1Character"
	_ual_model_pivot.add_child(imported_root)
	_ual_character = imported_root
	_mixamo_character = _ual_model_pivot
	_mixamo_model_loaded = true
	_ual_enabled = true

	# The supplied UAL1 and UAL2 libraries share the exact same 65-bone
	# hierarchy and bone rests, so their animation tracks can be merged directly.
	walking_speed = UAL_WALK_SPEED
	running_speed = UAL_JOG_SPEED


func _find_animation_player() -> void:
	if not _ual_enabled:
		super._find_animation_player()
		return

	var players := _ual_character.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		push_error("UAL1 character imported without an AnimationPlayer.")
		_ual_enabled = false
		return

	_ual_animation_player = players[0] as AnimationPlayer
	_animation_player = _ual_animation_player
	if _ual_animation_player == null:
		push_error("UAL1 AnimationPlayer could not be resolved.")
		_ual_enabled = false
		return

	_merge_ual2_animation_library()
	_build_root_motion_animation_tree()


func _merge_ual2_animation_library() -> void:
	if not ResourceLoader.exists(UAL2_LIBRARY_PATH):
		push_warning("UAL2 animation library is missing. UAL1 locomotion remains available.")
		return

	var packed_library := ResourceLoader.load(UAL2_LIBRARY_PATH) as PackedScene
	if packed_library == null:
		push_warning("UAL2 GLB could not be loaded; advanced actions will use UAL1 clips only.")
		return

	var library_scene := packed_library.instantiate()
	var players := library_scene.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		library_scene.queue_free()
		push_warning("UAL2 GLB contains no AnimationPlayer.")
		return

	var source_player := players[0] as AnimationPlayer
	var merged_library := AnimationLibrary.new()
	for animation_key in source_player.get_animation_list():
		var key_text := String(animation_key)
		var clip_parts := key_text.split("/")
		var clip_name := StringName(clip_parts[clip_parts.size() - 1])
		if merged_library.has_animation(clip_name):
			continue
		var source_animation := source_player.get_animation(animation_key)
		if source_animation == null:
			continue
		var add_error := merged_library.add_animation(clip_name, source_animation.duplicate(true))
		if add_error != OK:
			push_warning("Could not merge UAL2 animation: " + String(clip_name))

	var library_error := _ual_animation_player.add_animation_library(&"ual2", merged_library)
	library_scene.free()
	if library_error != OK:
		push_warning("Could not attach UAL2 animation library to UAL1 AnimationPlayer.")


func _find_ual_clip(preferred_name: StringName, library_name: StringName = &"") -> StringName:
	if _ual_animation_player == null:
		return &""
	var target := String(preferred_name).to_lower()
	var target_without_loop := target.trim_suffix("_loop")
	var prefix := String(library_name)
	for available_name in _ual_animation_player.get_animation_list():
		var candidate := String(available_name)
		var parts := candidate.split("/")
		var leaf := parts[parts.size() - 1].to_lower()
		var imported_without_loop := leaf.trim_suffix("_loop")
		var matches_name := (
			leaf == target
			or imported_without_loop == target
			or leaf == target_without_loop
			or imported_without_loop == target_without_loop
		)
		if not matches_name:
			continue
		if prefix.is_empty() or candidate.begins_with(prefix + "/"):
			return available_name
	return &""


func _make_ual_animation_node(clip_key: StringName, should_loop: bool) -> AnimationNodeAnimation:
	if clip_key == &"":
		return null
	var animation := _ual_animation_player.get_animation(clip_key)
	if animation == null:
		return null
	animation.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE
	var animation_node := AnimationNodeAnimation.new()
	animation_node.animation = clip_key
	return animation_node


func _add_ual_state(
	machine: AnimationNodeStateMachine,
	state_name: StringName,
	clip_name: StringName,
	library_name: StringName,
	should_loop: bool,
	position: Vector2
) -> bool:
	var clip_key := _find_ual_clip(clip_name, library_name)
	if clip_key == &"":
		return false
	var node := _make_ual_animation_node(clip_key, should_loop)
	machine.add_node(state_name, node, position)
	_ual_states[state_name] = true
	_ual_clips[state_name] = clip_key
	return true


func _build_root_motion_animation_tree() -> void:
	_ual_states.clear()
	_ual_clips.clear()

	var idle_clip := _find_ual_clip(&"Idle_Loop")
	var walk_clip := _find_ual_clip(&"Walk_Loop")
	var jog_clip := _find_ual_clip(&"Jog_Fwd_Loop")
	var sprint_clip := _find_ual_clip(&"Sprint_Loop")
	if idle_clip == &"" or walk_clip == &"" or jog_clip == &"" or sprint_clip == &"":
		push_error("UAL1 is missing one or more locomotion clips. Resolved: idle=%s walk=%s jog=%s sprint=%s. Imported names: %s" % [idle_clip, walk_clip, jog_clip, sprint_clip, str(_ual_animation_player.get_animation_list())])
		return

	var locomotion := AnimationNodeBlendSpace1D.new()
	locomotion.min_space = 0.0
	locomotion.max_space = sprint_root_speed
	locomotion.snap = 0.01
	locomotion.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_INTERPOLATED
	locomotion.add_blend_point(_make_ual_animation_node(idle_clip, true), 0.0, -1, &"idle")
	locomotion.add_blend_point(_make_ual_animation_node(walk_clip, true), walk_root_speed, -1, &"walk")
	locomotion.add_blend_point(_make_ual_animation_node(jog_clip, true), jog_root_speed, -1, &"jog")
	locomotion.add_blend_point(_make_ual_animation_node(sprint_clip, true), sprint_root_speed, -1, &"sprint")

	var machine := AnimationNodeStateMachine.new()
	machine.add_node(&"locomotion", locomotion, Vector2(0, 0))
	_ual_states[&"locomotion"] = true

	_add_ual_state(machine, &"jump_start", &"Jump_Start", &"", false, Vector2(260, -260))
	_add_ual_state(machine, &"jump_loop", &"Jump_Loop", &"", true, Vector2(470, -260))
	_add_ual_state(machine, &"jump_land", &"Jump_Land", &"", false, Vector2(680, -260))
	_add_ual_state(machine, &"crouch_idle", &"Crouch_Idle_Loop", &"", true, Vector2(260, -150))
	_add_ual_state(machine, &"crouch_walk", &"Crouch_Fwd_Loop", &"", true, Vector2(470, -150))
	_add_ual_state(machine, &"roll", &"Roll", &"", false, Vector2(260, -30))
	_add_ual_state(machine, &"knockdown", &"Death01", &"", false, Vector2(470, -30))

	_add_ual_state(machine, &"climb", &"ClimbUp_1m", &"ual2", false, Vector2(260, 100))
	_add_ual_state(machine, &"slide_start", &"Slide_Start", &"ual2", false, Vector2(470, 100))
	_add_ual_state(machine, &"slide_loop", &"Slide_Loop", &"ual2", false, Vector2(680, 100))
	_add_ual_state(machine, &"slide_exit", &"Slide_Exit", &"ual2", false, Vector2(890, 100))
	_add_ual_state(machine, &"attack_light", &"Melee_Hook", &"ual2", false, Vector2(260, 230))
	_add_ual_state(machine, &"attack_heavy", &"Sword_Heavy_Combo", &"ual2", false, Vector2(470, 230))
	_add_ual_state(machine, &"attack_b", &"Sword_Regular_B", &"ual2", false, Vector2(680, 230))
	_add_ual_state(machine, &"attack_c", &"Sword_Regular_C", &"ual2", false, Vector2(890, 230))
	_add_ual_state(machine, &"dash", &"Sword_Dash", &"ual2", false, Vector2(260, 360))
	_add_ual_state(machine, &"hit", &"Hit_Knockback", &"ual2", false, Vector2(470, 360))
	_add_ual_state(machine, &"get_up", &"LayToIdle", &"ual2", false, Vector2(680, 360))

	var state_names: Array[StringName] = []
	for state_variant in _ual_states.keys():
		state_names.append(StringName(state_variant))
	for from_state in state_names:
		for to_state in state_names:
			if from_state == to_state:
				continue
			var transition := AnimationNodeStateMachineTransition.new()
			transition.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
			transition.xfade_time = action_crossfade
			machine.add_transition(from_state, to_state, transition)

	_animation_tree = AnimationTree.new()
	_animation_tree.name = "RootMotionAnimationTree"
	_animation_tree.tree_root = machine
	add_child(_animation_tree)
	_animation_tree.anim_player = _animation_tree.get_path_to(_ual_animation_player)
	_animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	_animation_tree.process_physics_priority = -100
	_animation_tree.root_motion_local = true

	var animation_root := _ual_animation_player.get_node_or_null(_ual_animation_player.root_node)
	if animation_root == null:
		animation_root = _ual_animation_player.get_parent()
	var skeleton_nodes := _ual_character.find_children("*", "Skeleton3D", true, false)
	if skeleton_nodes.is_empty():
		push_error("UAL1 character has no Skeleton3D; root motion cannot be enabled.")
		_animation_tree.active = false
		return
	var skeleton := skeleton_nodes[0] as Skeleton3D
	var root_bone_index := skeleton.find_bone(ROOT_BONE_NAME)
	if root_bone_index < 0:
		push_error("UAL1 Skeleton3D has no root bone.")
		_animation_tree.active = false
		return
	var skeleton_path := animation_root.get_path_to(skeleton)
	_animation_tree.root_node = _animation_tree.get_path_to(animation_root)
	_animation_tree.root_motion_track = NodePath(
		String(skeleton_path) + ":" + String(skeleton.get_bone_name(root_bone_index))
	)
	_animation_tree.active = true

	_animation_playback = _animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	if _animation_playback == null:
		push_error("UAL1 root-motion state machine playback could not be created.")
		_animation_tree.active = false
		return
	_animation_playback.state_finished.connect(_on_ual_state_finished)
	_animation_playback.start(&"locomotion")
	_animation_tree.set("parameters/locomotion/blend_position", 0.0)
	_animation_states = _ual_states.duplicate(true)


func _on_ual_state_finished(state_name: StringName) -> void:
	match state_name:
		&"jump_start":
			if not is_on_floor():
				_travel_ual(&"jump_loop")
		&"jump_land":
			_jumping = false
			_travel_ual(&"locomotion")
		&"slide_start":
			if _slide_requested_exit:
				_active_ual_action = &"slide_exit"
				_action_fallback_timer = _get_ual_clip_length(&"slide_exit") + 0.25
				_travel_ual(&"slide_exit")
			else:
				_active_ual_action = &"slide_loop"
				_action_fallback_timer = _get_ual_clip_length(&"slide_loop") + 0.25
			_travel_ual(&"slide_loop")
		&"slide_loop":
			_active_ual_action = &"slide_exit"
			_action_fallback_timer = _get_ual_clip_length(&"slide_exit") + 0.25
			_travel_ual(&"slide_exit")
		&"slide_exit", &"roll", &"climb", &"attack_light", &"attack_heavy", &"attack_b", &"attack_c", &"dash", &"hit":
			_active_ual_action = &""
			_climb_locked = false
			_travel_ual(&"locomotion")
		&"get_up":
			_knocked_down = false
			_active_ual_action = &""
			_travel_ual(&"locomotion")
		&"knockdown":
			_active_ual_action = &"knockdown"
			_knocked_down = true
		_:
			pass


func _travel_ual(state_name: StringName) -> void:
	if _animation_playback == null or not _ual_states.has(state_name):
		return
	if _animation_playback.get_current_node() != state_name:
		_animation_playback.travel(state_name)


func _set_locomotion_state(next_state: LocomotionState) -> void:
	if current_state == next_state:
		return
	current_state = next_state
	locomotion_state_changed.emit(_state_name(next_state))


func _physics_process(delta: float) -> void:
	if _is_active_ragdoll:
		_handle_active_ragdoll_input(delta)
		return
	if not _ual_enabled or _animation_tree == null or not _animation_tree.active:
		super._physics_process(delta)
		return

	var was_on_floor := is_on_floor()
	var pre_impact_velocity := velocity
	var pre_fall_speed := maxf(0.0, -velocity.y)
	_wall_impact_cooldown = maxf(0.0, _wall_impact_cooldown - delta)
	_landing_timer = maxf(0.0, _landing_timer - delta)
	_action_fallback_timer = maxf(0.0, _action_fallback_timer - delta)

	if Input.is_action_just_pressed("jump"):
		_jump_buffer = jump_buffer_time
	else:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)

	if was_on_floor:
		_coyote = coyote_time
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		_coyote = maxf(0.0, _coyote - delta)

	_update_advanced_actions()
	if _is_active_ragdoll:
		_update_ragdoll_camera(delta)
		return

	var input_vector := Input.get_vector(
		"move_left", "move_right", "move_forward", "move_back", gamepad_deadzone
	)
	var move_direction := _camera_relative_direction(input_vector)
	var input_strength := minf(input_vector.length(), 1.0)
	var crouching := Input.is_action_pressed("crouch")
	var gamepad_stick_sprint := _is_gamepad_stick_run_pressed()
	is_running = Input.is_action_pressed("run") or _is_gamepad_trigger_run_pressed() or gamepad_stick_sprint
	var sprinting := Input.is_action_pressed("sprint") or gamepad_stick_sprint

	if _knocked_down:
		move_direction = Vector3.ZERO
		input_strength = 0.0
		is_running = false
		sprinting = false

	if move_direction.length_squared() > 0.0025 and not _knocked_down:
		var target_yaw := atan2(-move_direction.x, -move_direction.z)
		var turn_weight := 1.0 - exp(-visuals_rotation_smoothness * delta)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, turn_weight)

	var target_blend_speed := 0.0
	if input_strength > 0.02 and _active_ual_action == &"" and not _knocked_down:
		if crouching:
			target_blend_speed = walk_root_speed * 0.55 * input_strength
			_travel_ual(&"crouch_walk")
		else:
			var gait_speed := walk_root_speed
			if sprinting:
				gait_speed = sprint_root_speed
			elif is_running:
				gait_speed = jog_root_speed
			target_blend_speed = gait_speed * input_strength
			_travel_ual(&"locomotion")
	elif crouching and _active_ual_action == &"" and not _knocked_down and is_on_floor():
		_travel_ual(&"crouch_idle")
	else:
		if _active_ual_action == &"" and not _knocked_down:
			_travel_ual(&"locomotion")

	if _animation_playback != null and _animation_playback.get_current_node() == &"locomotion":
		var old_blend := float(_animation_tree.get("parameters/locomotion/blend_position"))
		var blend_weight := 1.0 - exp(-8.0 * delta)
		_animation_tree.set(
			"parameters/locomotion/blend_position",
			lerpf(old_blend, target_blend_speed, blend_weight)
		)

	if _jump_buffer > 0.0 and _coyote > 0.0 and not _knocked_down and _active_ual_action == &"":
		_start_physical_jump()

	if not was_on_floor and _jumping and _animation_playback != null:
		if velocity.y < 0.0 and _animation_playback.get_current_node() in [&"jump_start", &"jump_loop"]:
			_travel_ual(&"jump_loop")

	if _climb_locked:
		pass
	elif not is_on_floor():
		var gravity_scale := falling_gravity_scale if velocity.y < 0.0 else 1.0
		if velocity.y > 0.0 and Input.is_action_pressed("jump") and _jump_hold_remaining > 0.0:
			gravity_scale = jump_hold_gravity_scale
			_jump_hold_remaining = maxf(0.0, _jump_hold_remaining - delta)
			if _jump_hold_remaining <= 0.0005:
				_jump_hold_remaining = 0.0
		elif velocity.y > 0.0 and not Input.is_action_pressed("jump") and _jump_hold_remaining > 0.0:
			velocity.y = minf(velocity.y, sqrt(2.0 * gravity * 0.42))
			_jump_hold_remaining = 0.0
			gravity_scale = early_release_gravity_scale
		velocity.y = maxf(-terminal_fall_speed, velocity.y - gravity * gravity_scale * delta)
	else:
		if velocity.y < 0.0:
			velocity.y = 0.0

	var root_local_delta := _animation_tree.get_root_motion_position()
	var root_rotation_delta := _animation_tree.get_root_motion_rotation()
	var root_basis := _ual_model_pivot.global_basis.orthonormalized()
	if _active_ual_action != &"" and absf(root_rotation_delta.get_euler().y) > 0.0001:
		visual_root.quaternion = (visual_root.quaternion * root_rotation_delta).normalized()
		root_basis = _ual_model_pivot.global_basis.orthonormalized()

	var root_world_delta := root_basis * root_local_delta * root_motion_scale
	var is_climb_motion := _active_ual_action == &"climb"
	if not is_climb_motion:
		root_world_delta.y = 0.0
		if was_on_floor and get_floor_normal() != Vector3.ZERO:
			root_world_delta = root_world_delta.slide(get_floor_normal())

	_last_root_delta = root_world_delta
	var root_velocity := root_world_delta / maxf(delta, 0.000001)
	_external_velocity = _external_velocity.move_toward(Vector3.ZERO, external_impulse_drag * delta)

	if is_climb_motion:
		velocity.x = root_velocity.x + _external_velocity.x
		velocity.z = root_velocity.z + _external_velocity.z
		velocity.y = root_velocity.y
	elif was_on_floor:
		var authored_motion := Vector2(root_velocity.x, root_velocity.z)
		if authored_motion.length() > 0.025:
			velocity.x = root_velocity.x + _external_velocity.x
			velocity.z = root_velocity.z + _external_velocity.z
		elif _active_ual_action == &"":
			var normal := get_floor_normal().normalized()
			var floor_angle := rad_to_deg(acos(clampf(normal.dot(Vector3.UP), -1.0, 1.0)))
			var friction := ground_friction if floor_angle < slope_slide_start_angle_deg else slope_dynamic_friction
			var friction_velocity := Vector2(velocity.x, velocity.z).move_toward(
				Vector2.ZERO, friction * delta
			)
			velocity.x = friction_velocity.x + _external_velocity.x
			velocity.z = friction_velocity.y + _external_velocity.z
		else:
			velocity.x = root_velocity.x + _external_velocity.x
			velocity.z = root_velocity.z + _external_velocity.z
	else:
		# Jump clips are in-place; preserve take-off momentum and add bounded air steering.
		var air_velocity := Vector2(velocity.x, velocity.z)
		var desired_air := Vector2(move_direction.x, move_direction.z) * air_control_speed * input_strength
		air_velocity = air_velocity.move_toward(desired_air, air_acceleration * air_control * delta)
		velocity.x = air_velocity.x + _external_velocity.x
		velocity.z = air_velocity.y + _external_velocity.z

	if was_on_floor and not _climb_locked:
		_apply_slope_gravity(delta)

	move_and_slide()

	if was_on_floor and is_on_wall() and move_direction.length_squared() > 0.01:
		_attempt_step_up(move_direction, delta)
	if not was_on_floor and is_on_floor() and pre_fall_speed > 1.0:
		_landing_timer = 0.18
		_add_camera_trauma(minf(1.0, (pre_fall_speed - 1.0) / 8.0) * camera_shake_intensity)
		landed.emit(pre_fall_speed)
		if _jumping and _active_ual_action == &"":
			_travel_ual(&"jump_land")

	_detect_wall_impact(pre_impact_velocity)
	horizontal_speed = Vector2(velocity.x, velocity.z).length()
	_update_physical_state()


func _apply_slope_gravity(delta: float) -> void:
	if not is_on_floor():
		return
	var normal := get_floor_normal().normalized()
	var floor_angle := rad_to_deg(acos(clampf(normal.dot(Vector3.UP), -1.0, 1.0)))
	_last_floor_normal = normal
	if floor_angle < slope_slide_start_angle_deg:
		return

	var gravity_tangent := Vector3.DOWN.slide(normal)
	if gravity_tangent.length_squared() < 0.0001:
		return
	velocity += gravity_tangent * gravity * slope_gravity_scale * delta
	var tangent_speed := velocity.length()
	if tangent_speed > maximum_slope_speed:
		velocity = velocity.normalized() * maximum_slope_speed


func _compute_jump_launch_speed() -> float:
	var lower_bound := 0.0
	var upper_bound := sqrt(2.0 * gravity * jump_height) * 2.0
	var hold_acceleration := maxf(0.001, gravity * jump_hold_gravity_scale)
	for _iteration in range(28):
		var candidate_speed := (lower_bound + upper_bound) * 0.5
		var effective_hold_time := minf(jump_hold_window, candidate_speed / hold_acceleration)
		var speed_after_hold := maxf(0.0, candidate_speed - hold_acceleration * effective_hold_time)
		var height_during_hold := candidate_speed * effective_hold_time - 0.5 * hold_acceleration * effective_hold_time * effective_hold_time
		var remaining_height := speed_after_hold * speed_after_hold / (2.0 * maxf(gravity, 0.001))
		if height_during_hold + remaining_height < jump_height:
			lower_bound = candidate_speed
		else:
			upper_bound = candidate_speed
	return upper_bound


func _start_physical_jump() -> void:
	_jump_buffer = 0.0
	_coyote = 0.0
	_jump_hold_remaining = jump_hold_window
	_jumping = true
	velocity.y = _compute_jump_launch_speed()
	_travel_ual(&"jump_start")
	jumped.emit()
	_set_locomotion_state(LocomotionState.JUMP)


func _update_physical_state() -> void:
	if _knocked_down:
		_set_locomotion_state(LocomotionState.KNOCKED_DOWN)
	elif _active_ual_action != &"":
		match _active_ual_action:
			&"roll", &"slide_start", &"slide_loop", &"slide_exit", &"dash":
				_set_locomotion_state(LocomotionState.RUN)
			&"climb":
				_set_locomotion_state(LocomotionState.JUMP)
			&"attack_light", &"attack_heavy", &"attack_b", &"attack_c":
				_set_locomotion_state(LocomotionState.KICK)
			&"hit":
				_set_locomotion_state(LocomotionState.FALL)
			_:
				_set_locomotion_state(LocomotionState.IDLE)
	elif not is_on_floor():
		_set_locomotion_state(LocomotionState.FALL if velocity.y <= 0.0 else LocomotionState.JUMP)
	elif _landing_timer > 0.0:
		_set_locomotion_state(LocomotionState.LANDING)
	elif horizontal_speed > jog_root_speed * 0.8:
		_set_locomotion_state(LocomotionState.RUN)
	elif horizontal_speed > 0.05:
		_set_locomotion_state(LocomotionState.WALK)
	else:
		_set_locomotion_state(LocomotionState.IDLE)


func _update_advanced_actions() -> void:
	if Input.is_action_just_pressed("reset_player"):
		global_transform = _advanced_spawn_transform
		velocity = Vector3.ZERO
		_external_velocity = Vector3.ZERO
		_jump_buffer = 0.0
		_jumping = false
		_knocked_down = false
		_climb_locked = false
		_active_ual_action = &""
		visual_root.rotation = Vector3.ZERO
		_camera_yaw = 0.0
		_apply_camera_rotation()
		_travel_ual(&"locomotion")
		return

	if _knocked_down:
		if Input.is_action_just_pressed("get_up"):
			_knocked_down = false
			_begin_ual_action(&"get_up")
		return

	if _active_ual_action != &"":
		if _active_ual_action == &"slide_loop" and Input.is_action_just_released("crouch"):
			_slide_requested_exit = true
			_travel_ual(&"slide_exit")
			_active_ual_action = &"slide_exit"
		return

	if Input.is_action_just_pressed("knock_down"):
		var forward := -visual_root.global_basis.z.normalized()
		if not _enter_active_ragdoll(-forward * 7.5 + Vector3.UP * 2.2):
			_knocked_down = true
			_active_ual_action = &"knockdown"
			_travel_ual(&"knockdown")
		return

	if Input.is_action_just_pressed("get_up") and _knocked_down:
		_active_ual_action = &"get_up"
		_travel_ual(&"get_up")
		return

	if Input.is_action_just_pressed("climb") and is_on_floor():
		if _try_begin_climb():
			return

	if Input.is_action_just_pressed("roll") and is_on_floor():
		_begin_ual_action(&"roll")
		return

	if Input.is_action_just_pressed("crouch") and is_on_floor():
		if (Input.is_action_pressed("run") or Input.is_action_pressed("sprint")) and horizontal_speed >= slide_minimum_speed:
			_slide_requested_exit = false
			_begin_ual_action(&"slide_start")
			return

	if Input.is_action_just_pressed("attack_heavy") and is_on_floor():
		_begin_ual_action(&"attack_heavy")
		return

	if Input.is_action_just_pressed("attack_combo") and is_on_floor():
		_begin_ual_action(&"attack_b")
		return

	if Input.is_action_just_pressed("attack_light") and is_on_floor():
		_begin_ual_action(&"attack_light")
		return

	if Input.is_action_just_pressed("kick") and is_on_floor():
		_begin_ual_action(&"attack_light")


func _begin_ual_action(state_name: StringName) -> void:
	if not _ual_states.has(state_name):
		return
	_active_ual_action = state_name
	_action_fallback_timer = _get_ual_clip_length(state_name) + 0.25
	_travel_ual(state_name)


func _get_ual_clip_length(state_name: StringName) -> float:
	var clip_name: StringName = _ual_clips.get(state_name, &"")
	if clip_name == &"" or _ual_animation_player == null:
		return 0.8
	var clip := _ual_animation_player.get_animation(clip_name)
	return clip.length if clip != null else 0.8


func _try_begin_climb() -> bool:
	if not _ual_states.has(&"climb"):
		return false
	var direction := Vector3(-sin(_camera_yaw), 0.0, -cos(_camera_yaw))
	var low_origin := global_position + Vector3.UP * 0.55
	var high_origin := global_position + Vector3.UP * 1.35
	var low_hit: Dictionary = _raycast_world(low_origin, low_origin + direction * climb_detection_distance)
	if low_hit.is_empty():
		return false
	var high_hit: Dictionary = _raycast_world(high_origin, high_origin + direction * climb_detection_distance)
	if not high_hit.is_empty():
		return false

	var low_hit_position: Vector3 = low_hit["position"]
	var top_origin: Vector3 = low_hit_position + direction * 0.38 + Vector3.UP * climb_max_height
	var top_hit: Dictionary = _raycast_world(
		top_origin,
		top_origin + Vector3.DOWN * (climb_max_height + 0.35)
	)
	if top_hit.is_empty() or Vector3(top_hit["normal"]).dot(Vector3.UP) < 0.72:
		return false
	var top_hit_position: Vector3 = top_hit["position"]
	var obstacle_height: float = top_hit_position.y - global_position.y
	if obstacle_height < climb_min_height or obstacle_height > climb_max_height:
		return false

	_climb_locked = true
	_begin_ual_action(&"climb")
	return true


func _raycast_world(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, collision_mask, [get_rid()])
	query.collide_with_bodies = true
	query.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_ray(query)


func _attempt_step_up(direction: Vector3, delta: float) -> bool:
	if direction.length_squared() < 0.01 or step_height <= 0.0:
		return false

	var up_motion := Vector3.UP * step_height
	if test_move(global_transform, up_motion):
		return false

	var raised_transform := global_transform
	raised_transform.origin += up_motion
	var forward_motion := direction.normalized() * maxf(step_forward_distance, horizontal_speed * delta)
	if test_move(raised_transform, forward_motion):
		return false

	var advanced_transform := raised_transform
	advanced_transform.origin += forward_motion
	var down_collision := KinematicCollision3D.new()
	var down_motion := Vector3.DOWN * (step_height + floor_snap_distance + 0.08)
	if not test_move(advanced_transform, down_motion, down_collision):
		return false
	if down_collision.get_normal().dot(Vector3.UP) < cos(floor_max_angle):
		return false

	global_transform = advanced_transform
	global_position += down_collision.get_travel()
	apply_floor_snap()
	return true


func apply_external_impulse(impulse: Vector3) -> void:
	_external_velocity += impulse


func receive_hit(world_impulse: Vector3) -> void:
	if _is_active_ragdoll:
		return
	if _ual_enabled and world_impulse.length() >= ragdoll_hit_threshold:
		if _enter_active_ragdoll(world_impulse * ragdoll_impulse_scale + Vector3.UP * 1.4):
			_add_camera_trauma(minf(1.0, world_impulse.length() / 16.0))
			return
	apply_external_impulse(world_impulse)
	if _ual_enabled and _ual_states.has(&"hit") and not _knocked_down:
		_begin_ual_action(&"hit")
	_add_camera_trauma(minf(0.8, world_impulse.length() / 20.0))


func _detect_wall_impact(pre_move_velocity: Vector3) -> void:
	if _wall_impact_cooldown > 0.0:
		return
	for collision_index in get_slide_collision_count():
		var collision := get_slide_collision(collision_index)
		var normal := collision.get_normal()
		if absf(normal.dot(Vector3.UP)) > 0.6:
			continue
		var impact_speed := absf(pre_move_velocity.dot(normal))
		if impact_speed < 2.0:
			continue
		_wall_impact_cooldown = 0.3
		_external_velocity += normal * minf(2.0, impact_speed * 0.12)
		_add_camera_trauma(minf(0.75, (impact_speed - 1.0) / 7.0) * camera_shake_intensity)
		wall_hit.emit(impact_speed)
		if impact_speed >= ragdoll_hit_threshold:
			_enter_active_ragdoll(normal * impact_speed * ragdoll_impulse_scale + Vector3.UP * 1.8)
		return


func _process(delta: float) -> void:
	super._process(delta)


func _ready() -> void:
	super._ready()
	_advanced_spawn_transform = global_transform
	_ual_model_pivot = _ual_model_pivot if _ual_model_pivot != null else _mixamo_character
	_ragdoll_collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_ragdoll_camera_local_position = camera_pivot.position
	_build_active_ragdoll()


func _build_active_ragdoll() -> void:
	if not _ual_enabled:
		return
	var skeleton_nodes := _ual_character.find_children("*", "Skeleton3D", true, false)
	if skeleton_nodes.is_empty():
		push_warning("Active ragdoll disabled: UAL1 Skeleton3D was not found.")
		return
	_active_ragdoll = ActiveRagdollSystem.new() as ActiveRagdollSystem
	_active_ragdoll.name = "ActiveRagdollSystem"
	add_child(_active_ragdoll)
	var skeleton := skeleton_nodes[0] as Skeleton3D
	if not _active_ragdoll.build(skeleton, collision_mask, collision_layer):
		push_warning("Active ragdoll rig could not be built. Animation-only knockdown remains available.")
		_active_ragdoll.queue_free()
		_active_ragdoll = null


func _enter_active_ragdoll(impulse: Vector3) -> bool:
	if _is_active_ragdoll or _active_ragdoll == null or not _active_ragdoll.is_ready():
		return false
	var inherited_velocity := velocity + _external_velocity
	if _animation_tree != null:
		_animation_tree.active = false
	if _ragdoll_collision_shape != null:
		_ragdoll_collision_shape.set_deferred("disabled", true)
	velocity = Vector3.ZERO
	_external_velocity = Vector3.ZERO
	_jump_buffer = 0.0
	_jumping = false
	_climb_locked = false
	_active_ual_action = &"knockdown"
	_knocked_down = true
	_is_active_ragdoll = true
	if not _active_ragdoll.start(inherited_velocity, impulse):
		_is_active_ragdoll = false
		_knocked_down = false
		_active_ual_action = &""
		if _ragdoll_collision_shape != null:
			_ragdoll_collision_shape.set_deferred("disabled", false)
		if _animation_tree != null:
			_animation_tree.active = true
		return false
	_set_locomotion_state(LocomotionState.KNOCKED_DOWN)
	_update_ragdoll_camera(0.0)
	_add_camera_trauma(0.9 * camera_shake_intensity)
	ragdoll_started.emit()
	return true


func _handle_active_ragdoll_input(delta: float) -> void:
	if Input.is_action_just_pressed("reset_player"):
		_reset_from_active_ragdoll()
		return
	if Input.is_action_just_pressed("get_up"):
		_recover_from_active_ragdoll()
		return
	_update_ragdoll_camera(delta)


func _update_ragdoll_camera(delta: float) -> void:
	if _active_ragdoll == null:
		return
	var pelvis := _active_ragdoll.get_pelvis()
	if pelvis == null:
		return
	var target_position: Vector3 = pelvis.global_position + Vector3.UP * ragdoll_camera_height
	if delta <= 0.0:
		camera_pivot.global_position = target_position
	else:
		var weight := 1.0 - exp(-5.0 * delta)
		camera_pivot.global_position = camera_pivot.global_position.lerp(target_position, weight)


func _recover_from_active_ragdoll() -> void:
	if not _is_active_ragdoll or _active_ragdoll == null:
		return
	var recovery_data := _active_ragdoll.stop()
	var pelvis_position: Vector3 = recovery_data.get("position", global_position + Vector3.UP)
	var ray_hit := _raycast_world(pelvis_position + Vector3.UP * 2.0, pelvis_position - Vector3.UP * 3.0)
	var floor_y := pelvis_position.y - 0.9
	if not ray_hit.is_empty():
		var floor_position: Vector3 = ray_hit["position"]
		floor_y = floor_position.y
	global_position = Vector3(pelvis_position.x, floor_y, pelvis_position.z)
	velocity = Vector3.ZERO
	_external_velocity = Vector3.ZERO
	_is_active_ragdoll = false
	_knocked_down = false
	_active_ual_action = &"get_up"
	_action_fallback_timer = _get_ual_clip_length(&"get_up") + 0.25
	if _ragdoll_collision_shape != null:
		_ragdoll_collision_shape.set_deferred("disabled", false)
	visual_root.rotation.x = 0.0
	visual_root.rotation.z = 0.0
	camera_pivot.position = _ragdoll_camera_local_position
	if _animation_tree != null:
		_animation_tree.active = true
	_travel_ual(&"get_up")
	_set_locomotion_state(LocomotionState.GET_UP)
	ragdoll_recovered.emit()


func _reset_from_active_ragdoll() -> void:
	if _active_ragdoll != null and _active_ragdoll.is_simulating():
		_active_ragdoll.stop()
	_is_active_ragdoll = false
	_knocked_down = false
	_active_ual_action = &""
	velocity = Vector3.ZERO
	_external_velocity = Vector3.ZERO
	if _ragdoll_collision_shape != null:
		_ragdoll_collision_shape.set_deferred("disabled", false)
	global_transform = _advanced_spawn_transform
	visual_root.rotation = Vector3.ZERO
	_camera_yaw = 0.0
	camera_pivot.position = _ragdoll_camera_local_position
	if _animation_tree != null:
		_animation_tree.active = true
	_apply_camera_rotation()
	_travel_ual(&"locomotion")

func is_using_root_motion() -> bool:
	return _ual_enabled and _animation_tree != null and _animation_tree.active
