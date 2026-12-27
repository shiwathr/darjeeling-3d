class_name WorldStreamer
extends Node3D
## Dynamic 250m x 250m chunk streaming manager with MultiMesh Himalayan Deodar cedars,
## iconic architectural Darjeeling landmarks, and distant Kanchenjunga snow-peak silhouette.

signal chunk_loaded(key: String)
signal chunk_unloaded(key: String)

var mats: MaterialLibrary
var _loaded_chunks: Dictionary = {}
var _target_node: Node3D
var _last_chunk: Vector2i = Vector2i(-9999, -9999)
var _chunk_radius: int = 3
var _pending_queue: Array[Vector2i] = []
## The piece being built on a background thread, so the picture doesn't freeze meanwhile
var _threaded: bool = not OS.has_feature("web")
var _task: int = -1
var _task_piece: Vector2i
var _task_node: Node3D

var _trunk_mesh: CylinderMesh
var _crown_low_mesh: CylinderMesh
var _crown_mid_mesh: CylinderMesh
var _crown_top_mesh: CylinderMesh
var _kanchenjunga: Node3D


func _ready() -> void:
	if mats == null:
		mats = MaterialLibrary.new()

	_trunk_mesh = CylinderMesh.new()
	_trunk_mesh.top_radius = 0.14
	_trunk_mesh.bottom_radius = 0.28
	_trunk_mesh.height = 4.6
	_trunk_mesh.radial_segments = 6

	# 3-tiered Himalayan Cryptomeria / Deodar cedar silhouette
	_crown_low_mesh = CylinderMesh.new()
	_crown_low_mesh.top_radius = 0.65
	_crown_low_mesh.bottom_radius = 2.65
	_crown_low_mesh.height = 3.4
	_crown_low_mesh.radial_segments = 7

	_crown_mid_mesh = CylinderMesh.new()
	_crown_mid_mesh.top_radius = 0.35
	_crown_mid_mesh.bottom_radius = 2.05
	_crown_mid_mesh.height = 3.2
	_crown_mid_mesh.radial_segments = 7

	_crown_top_mesh = CylinderMesh.new()
	_crown_top_mesh.top_radius = 0.06
	_crown_top_mesh.bottom_radius = 1.25
	_crown_top_mesh.height = 2.8
	_crown_top_mesh.radial_segments = 6

	_chunk_radius = int(GraphicsManager.get_spec()["chunk_radius"])
	GraphicsManager.preset_applied.connect(_on_preset_applied)

	add_child(LandmarkBuilder.build_all(WorldDatabase.landmarks, mats))
	_build_kanchenjunga_horizon()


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
	if _kanchenjunga != null:
		# Keep majestic Kanchenjunga pinned infinitely on the northern horizon relative to player
		_kanchenjunga.global_position = Vector3(_target_node.global_position.x, -40.0, _target_node.global_position.z - 1100.0)
	var cc := WorldDatabase.get_chunk_coords(_target_node.global_position)
	if cc != _last_chunk:
		_last_chunk = cc
		_refresh_queue(cc)
		_unload_distant(cc)

	# Never leave the player without ground
	if not _loaded_chunks.has(WorldDatabase.get_chunk_key(cc.x, cc.y)):
		_load_chunk(cc)

	if not _threaded:
		while not _pending_queue.is_empty():
			if _load_chunk(_pending_queue.pop_front()):
				break
		return
	if _task >= 0:
		if WorkerThreadPool.is_task_completed(_task):
			_finish_task()
		return
	while not _pending_queue.is_empty():
		var next: Vector2i = _pending_queue.pop_front()
		if not _loaded_chunks.has(WorldDatabase.get_chunk_key(next.x, next.y)):
			_task_piece = next
			var density := float(GraphicsManager.get_spec()["vegetation_density"])
			_task = WorkerThreadPool.add_task(func() -> void: _task_node = _build_piece(next, density))
			break


func _exit_tree() -> void:
	if _task >= 0:
		_wait_for_task()
		_task = -1
		if _task_node != null:
			_task_node.free()


## The background thread hands work to the graphics and physics servers, which only the main thread serves.
## Simply waiting would stop both threads for good, so keep serving them until the piece is done.
func _wait_for_task() -> void:
	var space := get_world_3d().space
	while not WorkerThreadPool.is_task_completed(_task):
		RenderingServer.force_sync()
		PhysicsServer3D.space_is_active(space)
		OS.delay_usec(200)
	WorkerThreadPool.wait_for_task_completion(_task)


## Puts the piece from the background thread into the town, waiting for it if needed.
func _finish_task() -> void:
	_wait_for_task()
	_task = -1
	var node := _task_node
	_task_node = null
	if node == null:
		return
	var far := maxi(absi(_task_piece.x - _last_chunk.x), absi(_task_piece.y - _last_chunk.y)) > _chunk_radius + 1
	if far or _loaded_chunks.has(WorldDatabase.get_chunk_key(_task_piece.x, _task_piece.y)):
		node.free()  # The player has moved on
	else:
		_add_piece(_task_piece, node)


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
	var node: Node3D
	if _task >= 0 and _task_piece == cc:
		_wait_for_task()
		_task = -1
		node = _task_node
		_task_node = null
	else:
		node = _build_piece(cc, float(GraphicsManager.get_spec()["vegetation_density"]))
	if node == null:
		return false
	_add_piece(cc, node)
	return true


func _add_piece(cc: Vector2i, node: Node3D) -> void:
	var key := WorldDatabase.get_chunk_key(cc.x, cc.y)
	add_child(node)
	_loaded_chunks[key] = node
	emit_signal("chunk_loaded", key)


## Also runs on a background thread: it must not touch anything that is already in the scene.
func _build_piece(cc: Vector2i, density: float) -> Node3D:
	var key := WorldDatabase.get_chunk_key(cc.x, cc.y)
	var data := WorldDatabase.load_chunk_data(cc.x, cc.y)
	if data.is_empty():
		return null

	var road_segs := WorldDatabase.collect_road_segments_for_chunk(cc.x, cc.y, 28.0)
	var drivable_segs := road_segs.filter(func(seg: Dictionary) -> bool: return seg["drivable"])
	var graded := TerrainBuilder.build_chunk_graded(data, mats, road_segs, WorldDatabase.world_to_elevation_m(0.0))

	var chunk_node := Node3D.new()
	chunk_node.name = "Chunk_%s" % key
	chunk_node.add_child(graded["node"])
	chunk_node.add_child(RoadBuilder.build_chunk_roads(data, mats, graded, drivable_segs))
	chunk_node.add_child(BuildingBuilder.build_chunk_buildings(data, mats, drivable_segs))
	var trees_node := _build_trees(data, road_segs, graded, density)
	if trees_node != null:
		chunk_node.add_child(trees_node)

	return chunk_node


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


func _build_trees(data: Dictionary, road_segs: Array, graded: Dictionary, density: float) -> Node3D:
	var trees: Array = data.get("trees", [])
	if trees.is_empty():
		return null
	var max_count := mini(trees.size(), maxi(1, int(round(float(trees.size()) * density))))

	var valid_trees: Array = []
	for i in range(max_count):
		var t: Array = trees[i]
		var tx := float(t[0])
		var tz := float(t[2])
		if _is_near_road(tx, tz, road_segs):
			continue
		var ty := TerrainBuilder.sample_graded_height(graded, tx, tz, float(t[1]))
		valid_trees.append([tx, ty, tz, float(t[3])])
	if valid_trees.is_empty():
		return null

	var count := valid_trees.size()
	var holder := Node3D.new()
	holder.name = "Vegetation"

	var mm_trunk := _make_mm(_trunk_mesh, count)
	var mm_low := _make_mm(_crown_low_mesh, count)
	var mm_mid := _make_mm(_crown_mid_mesh, count)
	var mm_top := _make_mm(_crown_top_mesh, count)

	for i in range(count):
		var t: Array = valid_trees[i]
		var pos := Vector3(float(t[0]), float(t[1]), float(t[2]))
		var sc := float(t[3])
		var yaw := fmod(absf(pos.x * 0.73 + pos.z * 0.41), TAU)
		var b_tr := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
		mm_trunk.set_instance_transform(i, Transform3D(b_tr, pos + Vector3(0.0, 2.2 * sc, 0.0)))
		mm_low.set_instance_transform(i, Transform3D(b_tr, pos + Vector3(0.0, 4.6 * sc, 0.0)))
		mm_mid.set_instance_transform(i, Transform3D(b_tr, pos + Vector3(0.0, 7.0 * sc, 0.0)))
		mm_top.set_instance_transform(i, Transform3D(b_tr, pos + Vector3(0.0, 9.2 * sc, 0.0)))

	_attach_mm(holder, mm_trunk, mats.tree_trunk_mat)
	_attach_mm(holder, mm_low, mats.tree_foliage_dark_mat)
	_attach_mm(holder, mm_mid, mats.tree_foliage_mat)
	_attach_mm(holder, mm_top, mats.tree_foliage_dark_mat)
	return holder


static func _is_near_road(px: float, pz: float, road_segs: Array) -> bool:
	for seg in road_segs:
		var clear_r := float(seg["half_w"]) + float(seg["shoulder_w"]) + (2.4 if bool(seg["drivable"]) else 1.2)
		if px < float(seg["min_x"]) - clear_r or px > float(seg["max_x"]) + clear_r:
			continue
		if pz < float(seg["min_z"]) - clear_r or pz > float(seg["max_z"]) + clear_r:
			continue
		var t := clampf(((px - float(seg["ax"])) * float(seg["dx"]) + (pz - float(seg["az"])) * float(seg["dz"])) / float(seg["lsq"]), 0.0, 1.0)
		var cx := float(seg["ax"]) + float(seg["dx"]) * t
		var cz := float(seg["az"]) + float(seg["dz"]) * t
		var dx := px - cx
		var dz := pz - cz
		if dx * dx + dz * dz < clear_r * clear_r:
			return true
	return false


func _make_mm(mesh: Mesh, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	return mm


func _attach_mm(holder: Node3D, mm: MultiMesh, mat: Material) -> void:
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mmi)


func _build_kanchenjunga_horizon() -> void:
	_kanchenjunga = Node3D.new()
	_kanchenjunga.name = "KanchenjungaRange"
	var peaks := [
		[-620.0, 175.0, 280.0],
		[-380.0, 240.0, 320.0],
		[-120.0, 315.0, 360.0],  # Main Kangchenjunga massif
		[160.0, 285.0, 330.0],
		[410.0, 210.0, 280.0],
		[650.0, 165.0, 250.0],
	]
	for p in peaks:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 12.0; cm.bottom_radius = float(p[2]); cm.height = float(p[1]); cm.radial_segments = 5
		mi.mesh = cm
		mi.position = Vector3(float(p[0]), float(p[1]) * 0.5, 0.0)
		mi.material_override = mats.snow_peak_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_kanchenjunga.add_child(mi)
	add_child(_kanchenjunga)


func _on_preset_applied(_preset: int) -> void:
	_chunk_radius = int(GraphicsManager.get_spec()["chunk_radius"])
	if _target_node != null:
		var cc := WorldDatabase.get_chunk_coords(_target_node.global_position)
		_refresh_queue(cc)
		_unload_distant(cc)
