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

		print("PASS: Mixamo model, six animation clips and AnimationTree are active.")
	else:
		if not procedural_rig.visible:
			_fail("Procedural fallback must remain visible when the local Mixamo asset is absent.")
			return

		print("PASS: local Mixamo asset is absent; procedural fallback is active.")
		print("INFO: run tools/import_mixamo_character.ps1 locally to enable the Mixamo character.")

	print("PASS: player scene is audio-free.")
	quit(0)


func _fail(message: String) -> void:
	push_error("Character animation smoke test failed: " + message)
	quit(1)
