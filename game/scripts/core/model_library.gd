class_name ModelLibrary
extends RefCounted
## Real 3D models. Put a .glb in assets/models/ under the right name and the game uses it instead of its built-in shape.
## The names and rules are in assets/models/README.md. Call this from the main thread only.

const ROOT := "res://assets/models/"

static var _scenes: Dictionary = {}
static var _meshes: Dictionary = {}
static var _painted: Dictionary = {}


static func has(id: String) -> bool:
	return _scenes.has(id) or ResourceLoader.exists("%s%s.glb" % [ROOT, id])


## A fresh copy of the model, or null when there is none.
static func scene(id: String) -> Node3D:
	if not has(id):
		return null
	if not _scenes.has(id):
		_scenes[id] = load("%s%s.glb" % [ROOT, id])
	return (_scenes[id] as PackedScene).instantiate() as Node3D


## Uses this scene for the id. Pass null to go back to the file. For tests.
static func put(id: String, packed: PackedScene) -> void:
	if packed == null:
		_scenes.erase(id)
	else:
		_scenes[id] = packed
	for key in _meshes.keys():
		if String(key).begins_with(id + "|"):
			_meshes.erase(key)


## The whole model as one mesh with one surface for each material, so a phone draws it in very few calls.
static func mesh(id: String, with_wheels: bool = true) -> ArrayMesh:
	var key := "%s|%s" % [id, with_wheels]
	if not _meshes.has(key):
		var root := scene(id)
		if root == null:
			return null
		var wheels := wheel_nodes(root)
		_meshes[key] = _join(root, func(part: Node) -> bool: return with_wheels or not _is_under(part, wheels), Vector3.ZERO)
		root.free()
	return _meshes[key]


## One wheel ("fl", "fr", "rl" or "rr") with its middle at the origin, or null when the model has no separate wheels.
static func wheel(id: String, which: String) -> ArrayMesh:
	var key := "%s|wheel_%s" % [id, which]
	if not _meshes.has(key):
		var root := scene(id)
		if root == null:
			return null
		var found: ArrayMesh = null
		for node in wheel_nodes(root):
			if String(node.name).to_lower().contains(which):
				var only: Array[Node] = [node]
				var pick := func(part: Node) -> bool: return _is_under(part, only)
				found = _join(root, pick, _join(root, pick, Vector3.ZERO).get_aabb().get_center())
		_meshes[key] = found
		root.free()
	return _meshes[key]


static func wheel_nodes(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	for node in root.find_children("*", "Node3D", true, false):
		if String(node.name).to_lower().begins_with("wheel"):
			out.append(node)
	return out


## Gives every material whose name has "paint" in it this colour.
static func paint(on: MeshInstance3D, color: Color) -> void:
	for i in range(on.mesh.get_surface_count()):
		on.set_surface_override_material(i, null)
		var mat := on.mesh.surface_get_material(i) as BaseMaterial3D
		if mat != null and mat.resource_name.to_lower().contains("paint"):
			var key := "%d|%s" % [mat.get_instance_id(), color.to_html()]
			if not _painted.has(key):
				var coat := mat.duplicate() as BaseMaterial3D
				coat.albedo_color = color
				_painted[key] = coat
			on.set_surface_override_material(i, _painted[key])


static func _is_under(part: Node, tops: Array[Node]) -> bool:
	return tops.any(func(top: Node) -> bool: return top == part or top.is_ancestor_of(part))


static func _join(root: Node3D, wanted: Callable, middle: Vector3) -> ArrayMesh:
	var tools: Dictionary = {}  # Material -> SurfaceTool
	var parts: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		parts.append(root)
	for part: MeshInstance3D in parts:
		if part.mesh == null or not wanted.call(part):
			continue
		var at := part.transform if part != root else Transform3D.IDENTITY
		var up := part.get_parent()
		while part != root and up != root and up is Node3D:
			at = (up as Node3D).transform * at
			up = up.get_parent()
		at.origin -= middle
		for i in range(part.mesh.get_surface_count()):
			var mat := part.get_active_material(i)
			if not tools.has(mat):
				tools[mat] = SurfaceTool.new()
			(tools[mat] as SurfaceTool).append_from(part.mesh, i, at)
	var out := ArrayMesh.new()
	for mat in tools:
		(tools[mat] as SurfaceTool).set_material(mat)
		(tools[mat] as SurfaceTool).commit(out)
	return out
