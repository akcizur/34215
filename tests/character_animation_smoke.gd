extends SceneTree

const PLAYER_SCENE_PATH := "res://scenes/player/player.tscn"
const MIXAMO_MODEL_PATH := "res://assets/characters/mixamo_base.glb"
const REQUIRED_CLIPS := ["idle", "walking", "running", "kick", "knock_down", "get_up"]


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

	if player.find_children("*", "AudioStreamPlayer", true, false).size() > 0:
		_fail("AudioStreamPlayer nodes are not allowed in this audio-free project.")
		return

	if ResourceLoader.exists(MIXAMO_MODEL_PATH):
		if not bool(player.get("_mixamo_model_loaded")):
			_fail("Mixamo GLB exists, but the controller did not instantiate it.")
			return

		var animation_tree := player.get("_animation_tree") as AnimationTree
		if animation_tree == null or not animation_tree.active:
			_fail("Mixamo AnimationTree is missing or inactive.")
			return

		var clip_map: Dictionary = player.get("_animation_clip_by_state")
		for clip_name in REQUIRED_CLIPS:
			if String(clip_map.get(clip_name, "")).is_empty():
				_fail("Required Mixamo clip was not resolved: " + clip_name)
				return

		var playback := animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
		if playback == null or not playback.is_playing():
			_fail("Mixamo animation state machine did not start.")
			return

		if procedural_rig.visible:
			_fail("Procedural fallback must be hidden when the Mixamo character is loaded.")
			return

		var skeletons := player.find_children("*", "Skeleton3D", true, false)
		if skeletons.is_empty():
			_fail("The Mixamo character did not import a Skeleton3D.")
			return

		var skeleton := skeletons[0] as Skeleton3D
		if skeleton.get_bone_count() < 60:
			_fail("Mixamo skeleton has fewer bones than expected: " + str(skeleton.get_bone_count()))
			return

		if _find_bone_suffix(skeleton, "Hips") < 0:
			_fail("Mixamo Hips bone was not found. Imported bones: " + _bone_name_list(skeleton))
			return

		if _find_bone_suffix(skeleton, "Head") < 0:
			_fail("Mixamo Head bone was not found. Imported bones: " + _bone_name_list(skeleton))
			return

		print("PASS: Mixamo model, 65-bone skeleton and six animation clips are active.")
		if not await _test_animation_tree_playback(player):
			return
	else:
		if not procedural_rig.visible:
			_fail("Procedural fallback must remain visible when the local Mixamo asset is absent.")
			return

		print("PASS: local Mixamo asset is absent; procedural fallback is active.")
		print("INFO: run tools/import_mixamo_character.ps1 locally to enable the Mixamo character.")
		if not await _test_animation_tree_runtime(player):
			return

	print("PASS: player scene is audio-free.")
	quit(0)


func _test_animation_tree_runtime(player: Node) -> bool:
	var animation_player := AnimationPlayer.new()
	animation_player.name = "AnimationPlayerSmokeTest"

	var library := AnimationLibrary.new()
	for clip_name in REQUIRED_CLIPS:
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
		_fail("Runtime Mixamo AnimationTree could not be built from the six expected clips.")
		return false

	return await _test_animation_tree_playback(player)


func _test_animation_tree_playback(player: Node) -> bool:
	# Keep the locomotion controller from overwriting states while this test
	# drives AnimationNodeStateMachinePlayback directly.
	player.set_physics_process(false)

	var animation_tree := player.get("_animation_tree") as AnimationTree
	if animation_tree == null or not animation_tree.active:
		_fail("AnimationTree is missing or inactive.")
		return false

	# The test drives playback directly, so use idle callbacks after detaching
	# the character physics controller from the test sequence.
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
		_fail("Kick animation state transition failed. Current state: " + String(playback.get_current_node()))
		return false

	playback.travel(&"get_up")
	await create_timer(0.35).timeout
	if playback.get_current_node() != &"get_up":
		_fail("Get-up animation state transition failed. Current state: " + String(playback.get_current_node()))
		return false

	playback.travel(&"knock_down")
	await create_timer(0.35).timeout
	if playback.get_current_node() != &"knock_down":
		_fail("Knockdown animation state transition failed. Current state: " + String(playback.get_current_node()))
		return false

	print("PASS: AnimationTree blendspace and one-shot state transitions.")
	return true


func _find_bone_suffix(skeleton: Skeleton3D, suffix: String) -> int:
	for bone_index in range(skeleton.get_bone_count()):
		var bone_name := String(skeleton.get_bone_name(bone_index))
		if bone_name.to_lower().ends_with(suffix.to_lower()):
			return bone_index
	return -1


func _bone_name_list(skeleton: Skeleton3D) -> String:
	var names := PackedStringArray()
	for bone_index in range(skeleton.get_bone_count()):
		names.append(String(skeleton.get_bone_name(bone_index)))
	return ", ".join(names)


func _fail(message: String) -> void:
	push_error("Character animation smoke test failed: " + message)
	quit(1)
