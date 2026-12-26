class_name WorldStreamer
extends Node3D
## Dynamic 250m x 250m chunk streaming manager with MultiMesh vegetation and landmark beacons.

signal chunk_loaded(key: String)
signal chunk_unloaded(key: String)

var mats: MaterialLibrary
var _loaded_chunks: Dictionary = {}
var _target_node: Node3D
var _last_chunk: Vector2i = Vector2i(-9999, -9999)
var _chunk_radius: int = 3
var _pending_queue: Array[Vector2i] = []

var _trunk_mesh: CylinderMesh
var _crown_mesh: CylinderMesh
var _landmarks_node: Node3D


func _ready() -> void:
	if mats == null:
		mats = MaterialLibrary.new()
	_trunk_mesh = CylinderMesh.new()
	_trunk_mesh.top_radius = 0.14
	_trunk_mesh.bottom_radius = 0.24
	_trunk_mesh.height = 4.2
	_trunk_mesh.radial_segments = 6

	_crown_mesh = CylinderMesh.new()
	_crown_mesh.top_radius = 0.08
	_crown_mesh.bottom_radius = 2.1
	_crown_mesh.height = 7.5
	_crown_mesh.radial_segments = 7

	_chunk_radius = int(GraphicsManager.get_spec()["chunk_radius"])
	GraphicsManager.preset_applied.connect(_on_preset_applied)

	_build_landmarks()


func set_target(node: Node3D) -> void:
	_target_node = node


func get_loaded_chunk_count() -> int:
	return _loaded_chunks.size()


func force_load_around(world_pos: Vector3, radius: int = 1) -> void:
	var cc := WorldDatabase.get_chunk_coords(world_pos)
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			_load_chunk(Vector2i(cc.x + dx, cc.y + dz))
	_last_chunk = cc
	_unload_distant(cc)
	_refresh_queue(cc)


func _process(_delta: float) -> void:
	if _target_node == null or not WorldDatabase.is_loaded:
		return
	var cc := WorldDatabase.get_chunk_coords(_target_node.global_position)
	if cc != _last_chunk:
		_last_chunk = cc
		_refresh_queue(cc)
		_unload_distant(cc)

	# Stream up to 2 chunks per frame to keep frame pacing smooth on Android
	var loaded_this_frame := 0
	while not _pending_queue.is_empty() and loaded_this_frame < 2:
		var next_cc: Vector2i = _pending_queue.pop_front()
		if _load_chunk(next_cc):
			loaded_this_frame += 1


func _refresh_queue(center: Vector2i) -> void:
	_pending_queue.clear()
	var list: Array[Vector2i] = []
	for dz in range(-_chunk_radius, _chunk_radius + 1):
		for dx in range(-_chunk_radius, _chunk_radius + 1):
			var c := Vector2i(center.x + dx, center.y + dz)
			var key := WorldDatabase.get_chunk_key(c.x, c.y)
			if not _loaded_chunks.has(key) and WorldDatabase.has_chunk(c.x, c.y):
				list.append(c)
	list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(center) < b.distance_squared_to(center)
	)
	_pending_queue = list


func _load_chunk(cc: Vector2i) -> bool:
	var key := WorldDatabase.get_chunk_key(cc.x, cc.y)
	if _loaded_chunks.has(key) or not WorldDatabase.has_chunk(cc.x, cc.y):
		return false
	var data := WorldDatabase.load_chunk_data(cc.x, cc.y)
	if data.is_empty():
		return false

	var chunk_node := Node3D.new()
	chunk_node.name = "Chunk_%s" % key
	chunk_node.add_child(TerrainBuilder.build_chunk(data, mats))
	chunk_node.add_child(RoadBuilder.build_chunk_roads(data, mats))
	chunk_node.add_child(BuildingBuilder.build_chunk_buildings(data, mats))
	var trees_node := _build_trees(data)
	if trees_node != null:
		chunk_node.add_child(trees_node)

	add_child(chunk_node)
	_loaded_chunks[key] = chunk_node
	emit_signal("chunk_loaded", key)
	return true


func _unload_distant(center: Vector2i) -> void:
	var max_dist := _chunk_radius + 1
	var to_remove: Array[String] = []
	for key in _loaded_chunks.keys():
		var parts := String(key).split("_")
		if parts.size() != 2:
			continue
		var cx := int(parts[0])
		var cz := int(parts[1])
		if absi(cx - center.x) > max_dist or absi(cz - center.y) > max_dist:
			to_remove.append(String(key))
	for key in to_remove:
		var node: Node = _loaded_chunks[key]
		_loaded_chunks.erase(key)
		node.queue_free()
		emit_signal("chunk_unloaded", key)


func _build_trees(data: Dictionary) -> Node3D:
	var trees: Array = data.get("trees", [])
	if trees.is_empty():
		return null
	var density := float(GraphicsManager.get_spec()["vegetation_density"])
	var count := maxi(1, int(round(float(trees.size()) * density)))
	count = mini(count, trees.size())

	var holder := Node3D.new()
	holder.name = "Vegetation"

	var mm_trunk := MultiMesh.new()
	mm_trunk.transform_format = MultiMesh.TRANSFORM_3D
	mm_trunk.mesh = _trunk_mesh
	mm_trunk.instance_count = count

	var mm_crown := MultiMesh.new()
	mm_crown.transform_format = MultiMesh.TRANSFORM_3D
	mm_crown.mesh = _crown_mesh
	mm_crown.instance_count = count

	for i in range(count):
		var t: Array = trees[i]
		var pos := Vector3(float(t[0]), float(t[1]), float(t[2]))
		var sc := float(t[3])
		var b_tr := Basis.from_scale(Vector3(sc, sc, sc))
		mm_trunk.set_instance_transform(i, Transform3D(b_tr, pos + Vector3(0.0, 2.0 * sc, 0.0)))
		mm_crown.set_instance_transform(i, Transform3D(b_tr, pos + Vector3(0.0, 6.2 * sc, 0.0)))

	var mmi_t := MultiMeshInstance3D.new()
	mmi_t.multimesh = mm_trunk
	mmi_t.material_override = mats.tree_trunk_mat
	mmi_t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mmi_t)

	var mmi_c := MultiMeshInstance3D.new()
	mmi_c.multimesh = mm_crown
	mmi_c.material_override = mats.tree_foliage_mat
	mmi_c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mmi_c)
	return holder


func _build_landmarks() -> void:
	_landmarks_node = Node3D.new()
	_landmarks_node.name = "DarjeelingLandmarks"
	add_child(_landmarks_node)

	for lm in WorldDatabase.landmarks:
		var p: Array = lm.get("local_pos", [0.0, 0.0, 0.0])
		var pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
		var marker := Node3D.new()
		marker.name = "LM_%s" % String(lm.get("id", "poi"))
		marker.position = pos

		# Subtle Himalayan wooden pillar signpost + floating name label
		var post := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.25; pm.bottom_radius = 0.32; pm.height = 10.0; pm.radial_segments = 8
		post.mesh = pm
		post.position = Vector3(0.0, 5.0, 0.0)
		post.material_override = mats.landmark_post_mat
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(post)

		var orb := MeshInstance3D.new()
		var om := SphereMesh.new()
		om.radius = 0.9; om.height = 1.8
		orb.mesh = om
		orb.position = Vector3(0.0, 10.6, 0.0)
		orb.material_override = mats.landmark_accent_mat
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(orb)

		var lbl := Label3D.new()
		lbl.text = "%s\n(%.0f m)" % [String(lm.get("name", "Landmark")), float(lm.get("elevation_m", 0.0))]
		lbl.position = Vector3(0.0, 14.0, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 56
		lbl.outline_size = 10
		lbl.pixel_size = 0.045
		lbl.modulate = Color(1.0, 0.95, 0.80)
		lbl.no_depth_test = false
		marker.add_child(lbl)

		_landmarks_node.add_child(marker)


func _on_preset_applied(_preset: int) -> void:
	_chunk_radius = int(GraphicsManager.get_spec()["chunk_radius"])
	if _target_node != null:
		var cc := WorldDatabase.get_chunk_coords(_target_node.global_position)
		_refresh_queue(cc)
		_unload_distant(cc)
