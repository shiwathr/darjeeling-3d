class_name StoryProps
extends RefCounted
## Simple objects that missions place beside the road.


static func create(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Prop_%s" % id
	match id:
		"tap":
			_box(root, Vector3(0.5, 1.0, 0.4), Vector3(0, 0.5, 0), Color(0.62, 0.61, 0.58))
			_box(root, Vector3(0.07, 0.07, 0.35), Vector3(0, 0.88, 0.3), Color(0.72, 0.56, 0.25))
			_box(root, Vector3(1.3, 0.12, 1.1), Vector3(0, 0.06, 0.6), Color(0.48, 0.47, 0.45))
			_buckets(root, 2, 0.5)
		"buckets":
			_buckets(root, 6, 0.0)
		"stakes":
			for x in [-1.8, -0.6, 0.6, 1.8]:
				_box(root, Vector3(0.08, 0.9, 0.08), Vector3(x, 0.45, 0), Color(0.62, 0.45, 0.28))
				_box(root, Vector3(0.10, 0.14, 0.10), Vector3(x, 0.86, 0), Color(0.78, 0.18, 0.14))
			_box(root, Vector3(3.6, 0.03, 0.03), Vector3(0, 0.62, 0), Color(0.88, 0.85, 0.76))
		"signboard":
			for x in [-1.1, 1.1]:
				_box(root, Vector3(0.10, 2.3, 0.10), Vector3(x, 1.15, 0), Color(0.35, 0.26, 0.18))
			_box(root, Vector3(2.7, 0.85, 0.08), Vector3(0, 1.85, 0), Color(0.16, 0.27, 0.24))
			var text := Label3D.new()
			text.text = "TRADING CO.\nGODOWN"
			text.font_size = 56
			text.pixel_size = 0.0052
			text.outline_size = 0
			text.modulate = Color(0.92, 0.84, 0.62)
			text.position = Vector3(0, 1.85, 0.06)
			root.add_child(text)
		"crates":
			for at in [Vector3(-0.8, 0.4, 0), Vector3(0.1, 0.4, 0.1), Vector3(1.0, 0.4, 0), Vector3(-0.3, 1.2, 0)]:
				_box(root, Vector3(0.78, 0.78, 0.78), at, Color(0.55, 0.41, 0.26))
				_box(root, Vector3(0.82, 0.10, 0.82), at, Color(0.40, 0.29, 0.18))
	return root


static func _buckets(root: Node3D, count: int, z: float) -> void:
	for i in range(count):
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.19
		mesh.bottom_radius = 0.14
		mesh.height = 0.34
		mesh.radial_segments = 10
		_add(root, mesh, Vector3((i - (count - 1) * 0.5) * 0.52, 0.2 if z == 0.0 else 0.29, z + 0.06 * (i % 2)), [Color(0.68, 0.70, 0.72), Color(0.45, 0.50, 0.55)][i % 2])


static func _box(root: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(root, mesh, pos, color)


static func _add(root: Node3D, mesh: PrimitiveMesh, pos: Vector3, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	root.add_child(mi)
