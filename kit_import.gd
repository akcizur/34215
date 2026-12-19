@tool
extends EditorScenePostImport
## Prototype Kit import script: turns prototype_kit.glb into piece scenes and a
## MeshLibrary every time Godot imports the glb.
## Godot 4.7 and 4.8 · CC0 1.0 · godotlearning.com/assets/prototype-kit
##
## prototype_kit.glb.import names this file as the glb's Import Script (Import
## dock > Import Script > Path), with a path relative to the glb, so it keeps
## working wherever you put the folder. It leaves the imported scene as it is
## and writes two things next to the glb:
##
## - pieces/<piece>.tscn: one scene per top-level piece of the glb. The root
##   is the piece's MeshInstance3D, moved to the origin, with the StaticBody3D
##   and CollisionShape3D that the name suffixes generated. Drag these into a
##   level.
## - prototype_kit_library.tres: a MeshLibrary for GridMap with the same mesh
##   and collision shapes per piece. Item IDs come from PIECE_IDS.
##
## Both files are rebuilt from the glb on every import, so a change to the glb
## reaches every scene that uses them. Edits made directly in these files are
## lost on the next import: inherit from a piece scene instead (Scene > New
## Inherited Scene) and edit the inherited one.

## MeshLibrary item ID per piece. GridMap cells store these numbers, so keep a
## piece's number when you change the glb, and give new pieces new numbers.
## Pieces not listed here get the next free ID.
const PIECE_IDS := {
	"floor_4x4": 0,
	"floor_2x2": 1,
	"platform_2x2": 2,
	"ramp_2x1": 3,
	"stairs_2x1": 4,
	"wall_2x2": 5,
	"doorway_2x2": 6,
	"coin": 7,
	"checkpoint": 8,
}

const PIECES_FOLDER := "pieces"
const LIBRARY_FILE := "prototype_kit_library.tres"


func _post_import(scene: Node) -> Object:
	var folder := get_source_file().get_base_dir()
	DirAccess.make_dir_recursive_absolute(folder.path_join(PIECES_FOLDER))

	var pieces: Array[MeshInstance3D] = []
	for child in scene.get_children():
		if child is MeshInstance3D:
			pieces.append(child)
	# Listed pieces first, in ID order, so the files come out the same on
	# every import.
	pieces.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool:
		return _sort_key(a) < _sort_key(b))

	var library := MeshLibrary.new()
	for source in pieces:
		_name_resources(source)
		_save_piece_scene(source, folder.path_join(PIECES_FOLDER).path_join("%s.tscn" % source.name))
		_add_library_item(library, source)

	var error := ResourceSaver.save(library, folder.path_join(LIBRARY_FILE))
	if error != OK:
		push_error("Prototype Kit: could not save %s (error %d)." % [LIBRARY_FILE, error])
	return scene


func _sort_key(piece: MeshInstance3D) -> String:
	var id: int = PIECE_IDS.get(String(piece.name), 1000)
	return "%04d %s" % [id, piece.name]


## Gives the mesh and shapes fixed IDs inside the saved files, so importing
## the same glb twice writes the same bytes.
func _name_resources(source: MeshInstance3D) -> void:
	var piece_name := String(source.name)
	if source.mesh:
		source.mesh.resource_scene_unique_id = "%s_mesh" % piece_name
		if source.mesh is ArrayMesh and source.mesh.shadow_mesh:
			source.mesh.shadow_mesh.resource_scene_unique_id = "%s_shadow_mesh" % piece_name
	var index := 0
	for shape_node in source.find_children("*", "CollisionShape3D", true, false):
		if shape_node.shape:
			shape_node.shape.resource_scene_unique_id = "%s_shape_%d" % [piece_name, index]
			index += 1


func _save_piece_scene(source: MeshInstance3D, path: String) -> void:
	var piece := source.duplicate() as MeshInstance3D
	piece.position = Vector3.ZERO
	for node in piece.find_children("*", "", true, false):
		node.owner = piece
	var old_ids := _node_ids_in(path)
	var packed := PackedScene.new()
	var error := packed.pack(piece)
	if error == OK:
		error = ResourceSaver.save(packed, path)
	if error != OK:
		push_error("Prototype Kit: could not save %s (error %d)." % [path, error])
	else:
		_restore_node_ids(path, old_ids)
	piece.free()


## Godot 4.7 gives every saved node a random unique_id. Reading the IDs of the
## previous file and writing them back keeps a re-import of an unchanged glb
## from changing the piece scenes. Node lines are matched by name and parent.
func _node_ids_in(path: String) -> Dictionary:
	var ids := {}
	if not FileAccess.file_exists(path):
		return ids
	var regex := RegEx.create_from_string("^(\\[node .*) unique_id=(\\d+)\\]$")
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var found := regex.search(line)
		if found:
			ids[found.get_string(1)] = found.get_string(2)
	return ids


func _restore_node_ids(path: String, old_ids: Dictionary) -> void:
	if old_ids.is_empty():
		return
	var regex := RegEx.create_from_string("^(\\[node .*) unique_id=(\\d+)\\]$")
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for i in lines.size():
		var found := regex.search(lines[i])
		if found and old_ids.has(found.get_string(1)):
			lines[i] = "%s unique_id=%s]" % [found.get_string(1), old_ids[found.get_string(1)]]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string("\n".join(lines))


func _add_library_item(library: MeshLibrary, source: MeshInstance3D) -> void:
	var piece_name := String(source.name)
	var id: int = PIECE_IDS.get(piece_name, -1)
	if id < 0 or library.get_item_list().has(id):
		id = library.get_last_unused_item_id()
	# The piece's own rotation and scale (identity in this kit) go with the
	# mesh; its gallery position in the glb does not.
	var piece_basis := Transform3D(source.basis, Vector3.ZERO)
	library.create_item(id)
	library.set_item_name(id, piece_name)
	library.set_item_mesh(id, source.mesh)
	library.set_item_mesh_transform(id, piece_basis)
	# GridMap cells are static, so only shapes under a StaticBody3D go in.
	# set_item_shapes takes a flat array: shape, its transform, shape, ...
	var shapes := []
	for body in source.find_children("*", "StaticBody3D", true, false):
		for shape_node: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
			if shape_node.shape == null or shape_node.disabled:
				continue
			shapes.append(shape_node.shape)
			shapes.append(piece_basis * _transform_below(source, shape_node))
	library.set_item_shapes(id, shapes)


## Transform of node relative to ancestor. The imported scene is not in the
## scene tree yet, so global_transform is not available.
func _transform_below(ancestor: Node3D, node: Node3D) -> Transform3D:
	var result := node.transform
	var parent := node.get_parent()
	while parent != ancestor:
		result = (parent as Node3D).transform * result
		parent = parent.get_parent()
	return result
