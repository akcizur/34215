extends Node
class_name ActiveRagdollSystem
## Runtime-generated, low-cost PhysicalBone3D rig for the UAL1 humanoid.
## The simulation uses only major body segments; fingers and leaf bones are excluded.

const BONE_SPECS := [
	{"name": "pelvis", "shape": "box", "size": Vector3(0.34, 0.20, 0.25), "mass": 11.0, "joint": PhysicalBone3D.JOINT_TYPE_NONE},
	{"name": "spine_01", "child": "spine_02", "radius": 0.13, "mass": 4.5, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "spine_02", "child": "spine_03", "radius": 0.12, "mass": 4.0, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "spine_03", "child": "neck_01", "radius": 0.13, "mass": 4.0, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "neck_01", "child": "Head", "radius": 0.075, "mass": 1.1, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "Head", "shape": "sphere", "radius": 0.14, "mass": 4.2, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "clavicle_l", "child": "upperarm_l", "radius": 0.065, "mass": 0.8, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "upperarm_l", "child": "lowerarm_l", "radius": 0.075, "mass": 2.1, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "lowerarm_l", "child": "hand_l", "radius": 0.06, "mass": 1.4, "joint": PhysicalBone3D.JOINT_TYPE_HINGE},
	{"name": "hand_l", "shape": "sphere", "radius": 0.075, "mass": 0.6, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "clavicle_r", "child": "upperarm_r", "radius": 0.065, "mass": 0.8, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "upperarm_r", "child": "lowerarm_r", "radius": 0.075, "mass": 2.1, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "lowerarm_r", "child": "hand_r", "radius": 0.06, "mass": 1.4, "joint": PhysicalBone3D.JOINT_TYPE_HINGE},
	{"name": "hand_r", "shape": "sphere", "radius": 0.075, "mass": 0.6, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "thigh_l", "child": "calf_l", "radius": 0.105, "mass": 7.0, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "calf_l", "child": "foot_l", "radius": 0.075, "mass": 3.5, "joint": PhysicalBone3D.JOINT_TYPE_HINGE},
	{"name": "foot_l", "child": "ball_l", "shape": "foot", "mass": 1.2, "joint": PhysicalBone3D.JOINT_TYPE_HINGE},
	{"name": "thigh_r", "child": "calf_r", "radius": 0.105, "mass": 7.0, "joint": PhysicalBone3D.JOINT_TYPE_CONE},
	{"name": "calf_r", "child": "foot_r", "radius": 0.075, "mass": 3.5, "joint": PhysicalBone3D.JOINT_TYPE_HINGE},
	{"name": "foot_r", "child": "ball_r", "shape": "foot", "mass": 1.2, "joint": PhysicalBone3D.JOINT_TYPE_HINGE}
]

var _skeleton: Skeleton3D
var _simulator: PhysicalBoneSimulator3D
var _physical_bones: Dictionary = {}
var _ready_for_simulation: bool = false


func build(target_skeleton: Skeleton3D, world_collision_mask: int, ragdoll_collision_layer: int) -> bool:
	if target_skeleton == null or target_skeleton.get_bone_count() < 60:
		return false
	if _ready_for_simulation:
		return true

	_skeleton = target_skeleton
	_simulator = PhysicalBoneSimulator3D.new()
	_simulator.name = "ActivePhysicalBoneSimulator"
	_simulator.active = true
	_skeleton.add_child(_simulator)

	for spec: Dictionary in BONE_SPECS:
		var bone_name := StringName(spec["name"])
		var bone_index := _skeleton.find_bone(bone_name)
		if bone_index < 0:
			continue

		var physical_bone := PhysicalBone3D.new()
		physical_bone.name = "PhysicalBone_" + String(bone_name)
		physical_bone.bone_name = bone_name
		physical_bone.joint_type = int(spec["joint"]) as PhysicalBone3D.JointType
		physical_bone.mass = float(spec["mass"])
		physical_bone.friction = 0.82
		physical_bone.bounce = 0.0
		physical_bone.gravity_scale = 1.0
		physical_bone.linear_damp = 1.2
		physical_bone.angular_damp = 3.6
		physical_bone.can_sleep = false
		physical_bone.collision_layer = ragdoll_collision_layer
		physical_bone.collision_mask = world_collision_mask
		physical_bone.transform = _skeleton.get_bone_global_rest(bone_index)
		_simulator.add_child(physical_bone)
		physical_bone.add_child(_make_collision_shape(spec, bone_index))
		_physical_bones[bone_name] = physical_bone

	_ready_for_simulation = _physical_bones.size() >= 18
	if not _ready_for_simulation:
		push_warning("Active ragdoll rig could not resolve enough UAL1 bones.")
		_simulator.queue_free()
		_simulator = null
		_physical_bones.clear()
	return _ready_for_simulation


func _make_collision_shape(spec: Dictionary, bone_index: int) -> CollisionShape3D:
	var collision := CollisionShape3D.new()
	collision.name = "RagdollCollision"
	var shape_kind := String(spec.get("shape", "segment"))
	match shape_kind:
		"box":
			var box := BoxShape3D.new()
			box.size = spec["size"]
			collision.shape = box
		"foot":
			var foot := BoxShape3D.new()
			foot.size = Vector3(0.14, 0.09, 0.28)
			collision.shape = foot
			_align_shape_to_child(collision, bone_index, StringName(spec["child"]))
		"sphere":
			var sphere := SphereShape3D.new()
			sphere.radius = float(spec["radius"])
			collision.shape = sphere
		_:
			var child_index := _skeleton.find_bone(StringName(spec["child"]))
			var bone_rest := _skeleton.get_bone_global_rest(bone_index)
			var child_rest := _skeleton.get_bone_global_rest(child_index)
			var segment: Vector3 = bone_rest.affine_inverse() * child_rest.origin
			var radius := float(spec["radius"])
			var capsule := CapsuleShape3D.new()
			capsule.radius = radius
			capsule.height = maxf(segment.length() + radius * 2.0, radius * 2.2)
			collision.shape = capsule
			_align_shape_to_vector(collision, segment)
	return collision


func _align_shape_to_child(collision: CollisionShape3D, bone_index: int, child_name: StringName) -> void:
	var child_index := _skeleton.find_bone(child_name)
	if child_index < 0:
		return
	var bone_rest := _skeleton.get_bone_global_rest(bone_index)
	var child_rest := _skeleton.get_bone_global_rest(child_index)
	var segment: Vector3 = bone_rest.affine_inverse() * child_rest.origin
	_align_shape_to_vector(collision, segment)


func _align_shape_to_vector(collision: CollisionShape3D, segment: Vector3) -> void:
	if segment.length_squared() < 0.0001:
		return
	var direction := segment.normalized()
	var orientation := Quaternion(Vector3.UP, direction)
	collision.transform = Transform3D(Basis(orientation), segment * 0.5)


func start(inherited_velocity: Vector3 = Vector3.ZERO, impulse: Vector3 = Vector3.ZERO) -> bool:
	if not _ready_for_simulation or _simulator == null or _simulator.is_simulating_physics():
		return false
	_skeleton.force_update_all_bone_transforms()
	for bone_name_variant in _physical_bones.keys():
		var bone_name := StringName(bone_name_variant)
		var physical_bone := _physical_bones[bone_name] as PhysicalBone3D
		var bone_index := _skeleton.find_bone(bone_name)
		physical_bone.transform = _skeleton.get_bone_global_pose(bone_index)
		physical_bone.linear_velocity = inherited_velocity
	_simulator.physical_bones_start_simulation()
	if impulse.length_squared() > 0.0001:
		var pelvis := get_pelvis()
		if pelvis != null:
			pelvis.apply_central_impulse(impulse)
		var torso := _physical_bones.get(&"spine_02") as PhysicalBone3D
		if torso != null:
			torso.apply_central_impulse(impulse * 0.22)
	return _simulator.is_simulating_physics()


func stop() -> Dictionary:
	if not _ready_for_simulation or _simulator == null:
		return {}
	var pelvis := get_pelvis()
	var result := {}
	if pelvis != null:
		result = {"position": pelvis.global_position, "velocity": pelvis.linear_velocity}
	_simulator.physical_bones_stop_simulation()
	return result


func get_pelvis() -> PhysicalBone3D:
	return _physical_bones.get(&"pelvis") as PhysicalBone3D


func get_bone_count() -> int:
	return _physical_bones.size()


func get_simulator() -> PhysicalBoneSimulator3D:
	return _simulator


func is_ready() -> bool:
	return _ready_for_simulation


func is_simulating() -> bool:
	return _simulator != null and _simulator.is_simulating_physics()


func get_physical_bones() -> Array[PhysicalBone3D]:
	var result: Array[PhysicalBone3D] = []
	for key in _physical_bones:
		result.append(_physical_bones[key] as PhysicalBone3D)
	return result