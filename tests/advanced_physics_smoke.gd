extends SceneTree
## Runtime integration test for UAL root motion + CharacterBody3D collision response.

const PLAYER_SCENE := "res://scenes/player/player.tscn"
const UAL1_PATH := "res://assets/characters/ual1_standard_rm.glb"
const UAL2_PATH := "res://assets/animation_library/ual2_standard_rm.glb"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(PLAYER_SCENE) as PackedScene
	if packed == null:
		_fail("Player PackedScene could not be loaded.")
		return

	var floor_body := StaticBody3D.new()
	floor_body.name = "PhysicsSmokeFloor"
	floor_body.collision_layer = 1
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(50.0, 1.0, 50.0)
	floor_shape.shape = floor_box
	floor_shape.position.y = -0.5
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)

	var player := packed.instantiate() as CharacterBody3D
	if player == null:
		_fail("Player root is not a CharacterBody3D.")
		return
	player.position = Vector3.ZERO
	root.add_child(player)

	for _frame in range(8):
		await physics_frame

	if not ResourceLoader.exists(UAL1_PATH) or not ResourceLoader.exists(UAL2_PATH):
		print("SKIP: UAL assets are not present yet; legacy Mixamo/procedural fallback remains active.")
		if player.find_children("*", "AudioStreamPlayer", true, false).size() > 0:
			_fail("The silent player contains an AudioStreamPlayer.")
			return
		print("PASS: fallback player instantiates without audio.")
		quit(0)
		return

	if player.call("is_using_root_motion") != true:
		_fail("UAL assets exist, but the advanced player did not activate root motion.")
		return

	var tree := player.get("_animation_tree") as AnimationTree
	if tree == null or not tree.active:
		_fail("Advanced AnimationTree is missing or inactive.")
		return
	if tree.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS:
		_fail("Root-motion animation is not synchronized to physics ticks.")
		return
	if tree.root_motion_track.is_empty():
		_fail("AnimationTree.root_motion_track is not configured.")
		return

	var skeletons := player.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		_fail("UAL1 character did not import a Skeleton3D.")
		return
	var skeleton := skeletons[0] as Skeleton3D
	if skeleton.get_bone_count() != 65 or skeleton.find_bone("root") < 0:
		_fail("UAL1 does not expose the expected 65-bone root-motion skeleton.")
		return

	var states: Dictionary = player.get("_ual_states")
	for required_state in [
		&"locomotion", &"jump_start", &"jump_loop", &"jump_land", &"roll",
		&"climb", &"slide_start", &"slide_loop", &"slide_exit",
		&"attack_light", &"attack_heavy", &"dash", &"hit", &"get_up"
	]:
		if not states.has(required_state):
			_fail("Required advanced animation state is missing: " + String(required_state))
			return

	if not player.is_on_floor():
		_fail("Player did not settle on the test floor.")
		return

	# The authored walk cycle supplies the displacement. The body must move
	# through its physics shape, not by directly assigning its transform.
	var start_position := player.global_position
	Input.action_press("move_forward")
	for _frame in range(90):
		await physics_frame
	Input.action_release("move_forward")
	for _frame in range(12):
		await physics_frame

	var displacement := player.global_position - start_position
	if Vector2(displacement.x, displacement.z).length() < 0.25:
		_fail("Root-motion locomotion did not move the CharacterBody3D.")
		return
	if absf(displacement.y) > 0.20:
		_fail("Ground locomotion injected unintended vertical root motion.")
		return

	# Put a solid obstacle ahead of the actual travel direction, then prove
	# move_and_slide() resolves the root-motion request against the wall.
	var travel_direction := signf(displacement.z)
	if is_zero_approx(travel_direction):
		travel_direction = -1.0 if displacement.x < 0.0 else 1.0
	var forward := Vector3(0.0, 0.0, travel_direction)
	var wall := StaticBody3D.new()
	wall.name = "PhysicsSmokeWall"
	wall.collision_layer = 1
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(6.0, 3.0, 0.5)
	wall_shape.shape = wall_box
	wall_shape.position.y = 1.5
	wall.add_child(wall_shape)
	root.add_child(wall)
	wall.global_position = player.global_position + forward * 2.0
	await physics_frame

	var wall_start := player.global_position
	Input.action_press("move_forward")
	for _frame in range(100):
		await physics_frame
	Input.action_release("move_forward")
	for _frame in range(8):
		await physics_frame

	var wall_travel := (player.global_position - wall_start).dot(forward)
	if wall_travel > 2.25:
		_fail("Root motion passed through a solid wall instead of being collision-resolved.")
		return
	if wall_travel < 0.15:
		_fail("Wall test did not produce any measurable approach movement.")
		return

	# Jump is physics-driven: the UAL jump clips animate the pose, while
	# gravity and jump velocity determine the actual world-space arc.
	for _frame in range(8):
		await physics_frame
	if not player.is_on_floor():
		_fail("Player was not grounded before the jump test.")
		return
	var jump_origin := player.global_position.y
	Input.action_press("jump")
	for _frame in range(12):
		await physics_frame
	Input.action_release("jump")
	var peak_height := jump_origin
	for _frame in range(55):
		await physics_frame
		peak_height = maxf(peak_height, player.global_position.y)

	if peak_height - jump_origin < 1.0 or peak_height - jump_origin > 1.7:
		_fail("Full-hold physics jump arc is outside the 1.35 m target envelope: " + str(peak_height - jump_origin))
		return

	for _frame in range(100):
		await physics_frame
	if not player.is_on_floor():
		_fail("Physics jump did not return to the floor.")
		return

	# A 35-degree ramp exceeds the static-friction threshold. With no input,
	# the tangential component of gravity must accelerate the body downhill.
	var ramp := StaticBody3D.new()
	ramp.name = "PhysicsSmokeSlope"
	ramp.collision_layer = 1
	ramp.position = Vector3(12.0, 2.7, 0.0)
	ramp.rotation_degrees.x = 35.0
	var ramp_shape := CollisionShape3D.new()
	var ramp_box := BoxShape3D.new()
	ramp_box.size = Vector3(8.0, 0.5, 8.0)
	ramp_shape.shape = ramp_box
	ramp.add_child(ramp_shape)
	root.add_child(ramp)
	await physics_frame
	player.global_position = ramp.to_global(Vector3(0.0, 0.25, 0.0))
	player.velocity = Vector3.ZERO
	player.set("_external_velocity", Vector3.ZERO)
	for _frame in range(10):
		await physics_frame
	if not player.is_on_floor():
		_fail("Player did not settle on the 35-degree physics ramp.")
		return
	var slope_normal := player.get_floor_normal().normalized()
	var downhill := Vector3.DOWN.slide(slope_normal).normalized()
	var slope_start := player.global_position
	for _frame in range(36):
		await physics_frame
	var slope_travel := (player.global_position - slope_start).dot(downhill)
	if slope_travel < 0.15:
		_fail("Gravity did not accelerate the player down the steep slope: " + str(slope_travel))
		return

	# The UAL humanoid must expose a real PhysicalBoneSimulator3D rig, not a pose-only knockdown.
	var ragdoll_system := player.get("_active_ragdoll") as Node
	if ragdoll_system == null or ragdoll_system.call("is_ready") != true:
		_fail("The active ragdoll system was not initialized from the UAL1 skeleton.")
		return
	if int(ragdoll_system.call("get_bone_count")) != 20:
		_fail("The optimized ragdoll should contain exactly 20 major physical bones.")
		return
	var physical_bones: Array = ragdoll_system.call("get_physical_bones")
	for body_variant in physical_bones:
		var physical_bone := body_variant as PhysicalBone3D
		if physical_bone == null or physical_bone.get_bone_id() < 0:
			_fail("A generated PhysicalBone3D is not mapped to its Skeleton3D bone.")
			return

	if player.call("_enter_active_ragdoll", Vector3(3.0, 2.0, -4.0)) != true:
		_fail("The player could not enter the full active-ragdoll state.")
		return
	for _frame in range(45):
		await physics_frame
	if ragdoll_system.call("is_simulating") != true:
		_fail("PhysicalBoneSimulator3D did not enter physics simulation.")
		return
	var ragdoll_pelvis := ragdoll_system.call("get_pelvis") as PhysicalBone3D
	if ragdoll_pelvis == null or not ragdoll_pelvis.is_simulating_physics():
		_fail("Pelvis physical body is not participating in the ragdoll simulation.")
		return

	player.call("_recover_from_active_ragdoll")
	for _frame in range(4):
		await physics_frame
	if ragdoll_system.call("is_simulating") == true:
		_fail("PhysicalBoneSimulator3D did not stop during get-up recovery.")
		return
	if player.get("_is_active_ragdoll") == true:
		_fail("The controller remained locked in ragdoll mode after recovery.")
		return
	if tree.active != true:
		_fail("AnimationTree did not reactivate after ragdoll recovery.")
		return
	var player_collision := player.get_node("CollisionShape3D") as CollisionShape3D
	if player_collision.disabled:
		_fail("CharacterBody collision was not restored after ragdoll recovery.")
		return

	if player.find_children("*", "AudioStreamPlayer", true, false).size() > 0:
		_fail("The advanced player contains an AudioStreamPlayer.")
		return

	print("PASS: root motion, wall collision, variable jump, dynamic slope, 20-bone ragdoll, get-up recovery and silent player.")
	quit(0)


func _fail(message: String) -> void:
	push_error("Advanced physics smoke test failed: " + message)
	quit(1)
