class_name WorldStreamer
extends Node3D
## Dynamic 250m x 250m chunk streaming manager with woods and iconic architectural Darjeeling landmarks.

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

const TREES_NEAR_M := 330.0  # To the middle of a 250 m piece. Further away the simple shapes take over
const TREE_STEP_M := 8.5

var _plant_looks: Dictionary = {}


func _ready() -> void:
	if mats == null:
		mats = MaterialLibrary.new()

	for kind in ["cedar", "leafy", "bush"]:  # Made before the background thread needs them
		_plant_looks[kind] = TreeMesh.looks(kind)
	_chunk_radius = int(GraphicsManager.get_spec()["chunk_radius"])
	GraphicsManager.preset_applied.connect(_on_preset_applied)

	add_child(LandmarkBuilder.build_all(WorldDatabase.landmarks, mats))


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


## Mapped trees, plus woods, single trees and bushes on open hillside, clear of roads, houses and landmarks.
func _build_trees(data: Dictionary, road_segs: Array, graded: Dictionary, density: float) -> Node3D:
	if int(graded["res"]) == 0:
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(int(data.get("cx", 0)), int(data.get("cz", 0))))
	var plants := {"cedar": [], "leafy": [], "bush": []}
	for t in data.get("trees", []):
		if not _is_near_road(float(t[0]), float(t[2]), road_segs):
			plants["cedar"].append([float(t[0]), float(t[2]), float(t[3])])

	var size_m: float = graded["size_m"]
	var origin: Vector2 = graded["origin_xz"]
	var res: int = graded["res"]
	var road_mask: PackedFloat32Array = graded["road_mask"]
	var taken := _taken_squares(data, origin, size_m)
	var steps := int(size_m / TREE_STEP_M)
	for j in range(steps):
		for i in range(steps):
			var x := origin.x + (i + rng.randf()) * TREE_STEP_M
			var z := origin.y + (j + rng.randf()) * TREE_STEP_M
			var roll := rng.randf()
			var kind_roll := rng.randf()
			var size := rng.randf_range(0.7, 1.25)
			var u := int((x - origin.x) / size_m * (res - 1) + 0.5)
			var v := int((z - origin.y) / size_m * (res - 1) + 0.5)
			var by_road := road_mask[mini(v, res - 1) * res + mini(u, res - 1)]
			if by_road > 0.55 or taken.has(Vector2i(int((x - origin.x) / 4.0), int((z - origin.y) / 4.0))):
				continue
			var woods := TerrainBuilder.woods_at(x, z)
			if roll < (0.05 + woods * 0.52) * density and by_road < 0.30:
				plants["leafy" if kind_roll < 0.30 - woods * 0.18 else "cedar"].append([x, z, size])
			elif roll > 1.0 - 0.16 * density:
				plants["bush"].append([x, z, size * 1.1])

	var holder := Node3D.new()
	holder.name = "Vegetation"
	for kind in plants:
		var looks: Array = _plant_looks[kind]
		for n in range(looks.size()):
			_add_plants(holder, kind, looks[n], plants[kind].filter(func(t): return posmod(int(t[0] * 3.0 + t[1]), looks.size()) == n), graded)
	return holder


func _add_plants(holder: Node3D, kind: String, look: Dictionary, list: Array, graded: Dictionary) -> void:
	if list.is_empty():
		return
	var near := _make_mm(look["near"], list.size())
	var far := _make_mm(look["far"], list.size())
	for i in range(list.size()):
		var t: Array = list[i]
		var y := TerrainBuilder.sample_graded_height(graded, t[0], t[1])
		if kind == "bush":  # Low and wide, so on a bank it has to sit deeper
			y = minf(y, minf(TerrainBuilder.sample_graded_height(graded, t[0] - 0.7, t[1]), TerrainBuilder.sample_graded_height(graded, t[0] + 0.7, t[1])))
			y = minf(y, minf(TerrainBuilder.sample_graded_height(graded, t[0], t[1] - 0.7), TerrainBuilder.sample_graded_height(graded, t[0], t[1] + 0.7)))
		var tall := Vector3(1.0, 1.0 + 0.22 * sin(t[0] * 1.7), 1.0) * float(t[2])
		var at := Transform3D(Basis(Vector3.UP, fmod(absf(t[0] * 7.3 + t[1] * 4.1), TAU)).scaled_local(tall), Vector3(t[0], y - 0.1, t[1]))
		var shade := 0.84 + 0.32 * fposmod(t[0] * 0.37 + t[1] * 0.73, 1.0)
		for mm in [near, far]:
			mm.set_instance_transform(i, at)
			mm.set_instance_color(i, Color(shade * (0.95 + 0.12 * sin(t[1])), shade, shade * 0.95))
	_attach_mm(holder, near, 0.0, TREES_NEAR_M, not look["own"])
	if kind != "bush":  # Too small to see from further away
		_attach_mm(holder, far, TREES_NEAR_M, 0.0, not look["own_far"])


## The 4 m squares that hold a house or a landmark.
func _taken_squares(data: Dictionary, origin: Vector2, size_m: float) -> Dictionary:
	var taken := {}
	var boxes: Array[Rect2] = []
	for b in data.get("buildings", []):
		var ring: Array = b.get("footprint_xz", [])
		if ring.is_empty():
			continue
		var box := Rect2(float(ring[0][0]), float(ring[0][1]), 0.0, 0.0)
		for p in ring:
			box = box.expand(Vector2(float(p[0]), float(p[1])))
		boxes.append(box.grow(2.6))
	for lm in WorldDatabase.landmarks:
		var at: Array = lm.get("local_pos", [0.0, 0.0, 0.0])
		boxes.append(Rect2(float(at[0]) - 20.0, float(at[2]) - 20.0, 40.0, 40.0))
	for id in LandmarkBuilder.PLACED:
		var site: Dictionary = LandmarkBuilder.PLACED[id]
		boxes.append(Rect2(site["at"].x, site["at"].z, 0.0, 0.0).grow(site["half"]))
	var steps: Array[Vector3] = LandmarkBuilder.CHURCH_STEPS
	boxes.append(Rect2(steps[0].x, steps[0].z, 0.0, 0.0).expand(Vector2(steps[1].x, steps[1].z)).expand(LandmarkBuilder.CHURCH_GATE).grow(3.0))
	for place in WorldDatabase.doors:
		var way := Rect2(place["door"][0], place["door"][2], 0.0, 0.0).expand(Vector2(place["road"][0], place["road"][2]))
		boxes.append(way.grow(3.0))
	var piece := Rect2(origin, Vector2(size_m, size_m))
	for box in boxes:
		if not piece.intersects(box):
			continue
		var part := piece.intersection(box)
		for j in range(int((part.position.y - origin.y) / 4.0), int((part.end.y - origin.y) / 4.0) + 1):
			for i in range(int((part.position.x - origin.x) / 4.0), int((part.end.x - origin.x) / 4.0) + 1):
				taken[Vector2i(i, j)] = true
	return taken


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
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	return mm


func _attach_mm(holder: Node3D, mm: MultiMesh, from_m: float, to_m: float, built_in: bool) -> void:
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if built_in:
		mmi.material_override = mats.leaves_mat
	mmi.visibility_range_begin = from_m
	mmi.visibility_range_end = to_m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mmi)


func _on_preset_applied(_preset: int) -> void:
	_chunk_radius = int(GraphicsManager.get_spec()["chunk_radius"])
	if _target_node != null:
		var cc := WorldDatabase.get_chunk_coords(_target_node.global_position)
		_refresh_queue(cc)
		_unload_distant(cc)
