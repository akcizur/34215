extends SceneTree

const PLAYER_SCENE_PATH := "res://scenes/player/player.tscn"
const UAL1_MODEL_PATH := "res://assets/characters/ual1_standard_rm.glb"
const UAL2_LIBRARY_PATH := "res://assets/animation_library/ual2_standard_rm.glb"
const MIXAMO_MODEL_PATH := "res://assets/characters/mixamo_base.glb"
const MIXAMO_CLIPS := ["idle", "walking", "running", "kick", "knock_down", "get_up"]
const UAL_STATES := [
	&"locomotion", &"jump_start", &"jump_loop", &"jump_land", &"crouch_idle",
	&"crouch_walk", &"roll", &"climb", &"slide_start", &"slide_loop",
	&"slide_exit", &"attack_light", &"attack_heavy", &"dash", &"hit", &"get_up"
]


func _initialize() -> void:
	call_deferred("_run_smoke_test")


func _run_smoke_test() -> void:
	var packed_scene := load(PLAYER_SCENE_PATH) as PackedScene
	if packed_scene == null:
		_fail("Player PackedScene could not be loaded.")
		return

	var player := packed_scene.instantiate()
	root.add_child(player)
	await process_frame
	await process_frame

	if player.get_node_or_null("VisualRoot") == null:
		_fail("Player scene is missing VisualRoot.")
		return

	var procedural_rig := player.get_node_or_null("VisualRoot/ProceduralRig")
	if procedural_rig == null:
		_fail("Player scene is missing its procedural fallback rig.")
		return

	if _has_audio_nodes(player):
		_fail("Audio nodes are not allowed in this audio-free project.")
		return

	if not player.has_method("is_using_root_motion"):
		_fail("Player controller script failed to load; is_using_root_motion() is missing.")
		return

	if ResourceLoader.exists(UAL1_MODEL_PATH) and ResourceLoader.exists(UAL2_LIBRARY_PATH):
		if player.call("is_using_root_motion") != true:
			_fail("UAL assets exist, but the advanced controller did not activate root motion.")
			return

		var animation_tree := player.get("_animation_tree") as AnimationTree
		if animation_tree == null or not animation_tree.active:
			_fail("UAL AnimationTree is missing or inactive.")
			return
		if animation_tree.root_motion_track.is_empty():
			_fail("UAL AnimationTree root_motion_track is empty.")
			return
		if animation_tree.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS:
			_fail("Root-motion AnimationTree is not synchronized to physics ticks.")
			return

		var states: Dictionary = player.get("_ual_states")
		for required_state in UAL_STATES:
			if not states.has(required_state):
				_fail("Required UAL state was not built: " + String(required_state))
				return

		var skeletons := player.find_children("*", "Skeleton3D", true, false)
		if skeletons.is_empty():
			_fail("UAL model did not import a Skeleton3D.")
			return
		var skeleton := skeletons[0] as Skeleton3D
		if skeleton.get_bone_count() != 65 or skeleton.find_bone("root") < 0:
			_fail("UAL skeleton does not contain its expected 65-bone root hierarchy.")
			return

		if procedural_rig.visible:
			_fail("Procedural fallback must be hidden when UAL root-motion character is loaded.")
			return

		print("PASS: UAL1/UAL2 rig, 65 bones, root-motion track and advanced state graph.")
	elif ResourceLoader.exists(MIXAMO_MODEL_PATH):
		if player.get("_mixamo_model_loaded") != true:
			_fail("Mixamo GLB exists, but the controller did not instantiate it.")
			return

		var animation_tree := player.get("_animation_tree") as AnimationTree
		if animation_tree == null or not animation_tree.active:
			_fail("Mixamo AnimationTree is missing or inactive.")
			return

		var clip_map: Dictionary = player.get("_animation_clip_by_state")
		for clip_name in MIXAMO_CLIPS:
			if String(clip_map.get(clip_name, "")).is_empty():
				_fail("Required Mixamo clip was not resolved: " + clip_name)
				return

		var playback := animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
		if playback == null or not playback.is_playing():
			_fail("Mixamo animation state machine did not start.")
			return

		if procedural_rig.visible:
			_fail("Procedural fallback must be hidden when Mixamo is loaded.")
			return

		var skeletons := player.find_children("*", "Skeleton3D", true, false)
		if skeletons.is_empty():
			_fail("Mixamo character did not import a Skeleton3D.")
			return
		var skeleton := skeletons[0] as Skeleton3D
		if skeleton.get_bone_count() < 60 or _find_bone_suffix(skeleton, "Hips") < 0 or _find_bone_suffix(skeleton, "Head") < 0:
			_fail("Mixamo skeleton is missing expected humanoid bones.")
			return

		print("PASS: Mixamo model, skeleton and six native animation clips.")
		if not await _test_animation_tree_playback(player):
			return
	else:
		if not procedural_rig.visible:
			_fail("Procedural fallback must remain visible when all local character assets are absent.")
			return
		print("PASS: procedural fallback is active.")
		if not await _test_animation_tree_runtime(player):
			return

	if _has_audio_nodes(player):
		_fail("Audio nodes are not allowed in this audio-free project.")
		return

	print("PASS: player scene is audio-free.")
	quit(0)


func _test_animation_tree_runtime(player: Node) -> bool:
	var animation_player := AnimationPlayer.new()
	animation_player.name = "AnimationPlayerSmokeTest"

	var library := AnimationLibrary.new()
	for clip_name in MIXAMO_CLIPS:
		var clip := Animation.new()
		clip.length = 1.0
		clip.loop_mode = Animation.LOOP_LINEAR if clip_name in ["idle", "walking", "running"] else Animation.LOOP_NONE
		var add_error := library.add_animation(StringName(clip_name), clip)
		if add_error != OK:
			_fail("Could not register synthetic animation clip: " + clip_name)
			return false

	animation_player.add_animation_library(&"", library)
	player.add_child(animation_player)
	player.set("_animation_player", animation_player)
	player.call("_build_mixamo_animation_tree")
	await process_frame

	var animation_tree := player.get("_animation_tree") as AnimationTree
	if animation_tree == null or not animation_tree.active:
		_fail("Runtime Mixamo AnimationTree could not be built.")
		return false
	return await _test_animation_tree_playback(player)


func _test_animation_tree_playback(player: Node) -> bool:
	player.set_physics_process(false)
	var animation_tree := player.get("_animation_tree") as AnimationTree
	if animation_tree == null or not animation_tree.active:
		_fail("AnimationTree is missing or inactive.")
		return false

	animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	var playback := animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	if playback == null:
		_fail("AnimationTree did not expose a state-machine playback object.")
		return false

	playback.start(&"locomotion")
	await process_frame
	if playback.get_current_node() != &"locomotion":
		_fail("Locomotion state did not start.")
		return false

	animation_tree.set("parameters/locomotion/blend_position", 3.0)
	if not is_equal_approx(float(animation_tree.get("parameters/locomotion/blend_position")), 3.0):
		_fail("Locomotion blend position could not be updated.")
		return false

	playback.travel(&"kick")
	await create_timer(0.35).timeout
	if playback.get_current_node() != &"kick":
		_fail("Kick animation state transition failed.")
		return false

	playback.travel(&"get_up")
	await create_timer(0.35).timeout
	if playback.get_current_node() != &"get_up":
		_fail("Get-up animation state transition failed.")
		return false

	playback.travel(&"knock_down")
	await create_timer(0.35).timeout
	if playback.get_current_node() != &"knock_down":
		_fail("Knockdown animation state transition failed.")
		return false

	print("PASS: Mixamo AnimationTree blendspace and one-shot transitions.")
	return true


func _has_audio_nodes(node: Node) -> bool:
	return (
		not node.find_children("*", "AudioStreamPlayer", true, false).is_empty()
		or not node.find_children("*", "AudioStreamPlayer2D", true, false).is_empty()
		or not node.find_children("*", "AudioStreamPlayer3D", true, false).is_empty()
	)


func _find_bone_suffix(skeleton: Skeleton3D, suffix: String) -> int:
	for bone_index in range(skeleton.get_bone_count()):
		var bone_name := String(skeleton.get_bone_name(bone_index))
		if bone_name.to_lower().ends_with(suffix.to_lower()):
			return bone_index
	return -1


func _fail(message: String) -> void:
	push_error("Character animation smoke test failed: " + message)
	quit(1)
