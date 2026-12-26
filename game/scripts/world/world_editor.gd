class_name WorldEditor
extends Node3D
## Comprehensive Editable & Addable Building System for the DARJEELING 3D Digital Twin.
## Every authored building is strictly tagged source="user_authored_edit" so verified OSM
## datasets are never altered or misrepresented. Persists to user://darjeeling_edits.json.

signal selection_changed(record: Dictionary)
signal edits_updated(count: int)

const EDITS_PATH := "user://darjeeling_edits.json"
const CATEGORIES := ["residential", "commercial", "hotel", "restaurant", "government", "educational", "religious", "public"]

var mats: MaterialLibrary
var edit_mode: bool = false
var selected_id: String = ""

## Defaults for newly placed buildings
var next_category: String = "residential"
var next_floors: int = 3
var next_roof_style: String = "pitched"
var next_color_idx: int = 0
var next_width_m: float = 9.0
var next_depth_m: float = 7.0
var next_name: String = ""

var _records: Array[Dictionary] = []
var _nodes_by_id: Dictionary = {}
var _selection_ring: MeshInstance3D
var _camera: Camera3D


func _ready() -> void:
	if mats == null:
		mats = MaterialLibrary.new()

	_selection_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 6.2; tm.outer_radius = 6.8; tm.rings = 24
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.22, 0.88, 1.0)
	sm.emission_enabled = true
	sm.emission = Color(0.18, 0.84, 1.0)
	sm.emission_energy_multiplier = 2.0
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.material = sm
	_selection_ring.mesh = tm
	_selection_ring.visible = false
	add_child(_selection_ring)

	load_edits()


func setup(cam: Camera3D, material_lib: MaterialLibrary) -> void:
	_camera = cam
	if material_lib != null:
		mats = material_lib


func set_edit_mode(enabled: bool) -> void:
	edit_mode = enabled
	if not enabled:
		_selection_ring.visible = false


func get_building_count() -> int:
	return _records.size()


func get_selected_record() -> Dictionary:
	for r in _records:
		if String(r["id"]) == selected_id:
			return r.duplicate(true)
	return {}


func add_building_at(world_pos: Vector3, custom_name: String = "") -> Dictionary:
	var id := "USER_%d_%d" % [Time.get_unix_time_from_system(), randi() % 9999]
	var gy := WorldDatabase.get_ground_height(world_pos.x, world_pos.z)
	var b_name := custom_name if custom_name != "" else (next_name if next_name != "" else "%s Building" % next_category.capitalize())
	var rec := {
		"id": id,
		"source": "user_authored_edit",
		"name": b_name,
		"category": next_category,
		"floors": clampi(next_floors, 1, 10),
		"width_m": clampf(next_width_m, 4.0, 28.0),
		"depth_m": clampf(next_depth_m, 4.0, 28.0),
		"roof_style": next_roof_style,
		"color_idx": clampi(next_color_idx, 0, mats.facade_mats.size() - 1),
		"pos": [snappedf(world_pos.x, 0.1), snappedf(gy, 0.1), snappedf(world_pos.z, 0.1)],
		"yaw_deg": 0.0,
	}
	_records.append(rec)
	_spawn_building_node(rec)
	select_building(id)
	emit_signal("edits_updated", _records.size())
	return rec.duplicate(true)


func select_building(id: String) -> void:
	selected_id = id
	var rec := get_selected_record()
	if rec.is_empty():
		_selection_ring.visible = false
	else:
		var p: Array = rec["pos"]
		_selection_ring.position = Vector3(float(p[0]), float(p[1]) + 0.8, float(p[2]))
		var r_scale := maxf(float(rec["width_m"]), float(rec["depth_m"])) / 9.0
		_selection_ring.scale = Vector3(r_scale, 1.0, r_scale)
		_selection_ring.visible = edit_mode
	emit_signal("selection_changed", rec)


func modify_selected(delta_floors: int = 0, delta_yaw_deg: float = 0.0, toggle_roof: bool = false, cycle_color: bool = false, new_name: String = "") -> bool:
	for i in range(_records.size()):
		if String(_records[i]["id"]) == selected_id:
			var r := _records[i]
			if delta_floors != 0:
				r["floors"] = clampi(int(r["floors"]) + delta_floors, 1, 10)
			if absf(delta_yaw_deg) > 0.01:
				r["yaw_deg"] = fmod(float(r["yaw_deg"]) + delta_yaw_deg, 360.0)
			if toggle_roof:
				r["roof_style"] = "flat_terrace" if String(r["roof_style"]) == "pitched" else "pitched"
			if cycle_color:
				r["color_idx"] = (int(r["color_idx"]) + 1) % mats.facade_mats.size()
			if new_name != "":
				r["name"] = new_name
			_records[i] = r
			_rebuild_building_node(r)
			select_building(selected_id)
			return true
	return false


func delete_selected() -> bool:
	if selected_id == "":
		return false
	for i in range(_records.size()):
		if String(_records[i]["id"]) == selected_id:
			_records.remove_at(i)
			if _nodes_by_id.has(selected_id):
				(_nodes_by_id[selected_id] as Node).queue_free()
				_nodes_by_id.erase(selected_id)
			selected_id = ""
			_selection_ring.visible = false
			emit_signal("selection_changed", {})
			emit_signal("edits_updated", _records.size())
			return true
	return false


func handle_screen_tap(screen_pos: Vector2) -> Dictionary:
	if not edit_mode or _camera == null:
		return {}
	var origin := _camera.project_ray_origin(screen_pos)
	var dir := _camera.project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 1800.0, 1 | 2 | 4)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return {}
	var collider: Object = hit.get("collider")
	if collider is Node:
		var node := collider as Node
		var bid := String(node.get_meta("user_building_id", ""))
		if bid != "":
			select_building(bid)
			return {"action": "selected", "record": get_selected_record()}
	var hp: Vector3 = hit["position"]
	var rec := add_building_at(hp)
	return {"action": "added", "record": rec}


func save_edits() -> bool:
	var payload := {
		"project": "DARJEELING 3D",
		"source": "user_authored_edit",
		"note": "User-placed/edited buildings kept strictly separate from verified OSM building footprints.",
		"saved_at_utc": Time.get_datetime_string_from_system(true),
		"buildings": _records,
	}
	var f := FileAccess.open(EDITS_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true


func load_edits() -> void:
	if not FileAccess.file_exists(EDITS_PATH):
		return
	var f := FileAccess.open(EDITS_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for rec in parsed.get("buildings", []):
		if typeof(rec) == TYPE_DICTIONARY and rec.has("id"):
			_records.append(rec)
			_spawn_building_node(rec)
	emit_signal("edits_updated", _records.size())


func export_edits_json() -> String:
	return JSON.stringify({"source": "user_authored_edit", "buildings": _records}, "  ")


func _rebuild_building_node(rec: Dictionary) -> void:
	var id := String(rec["id"])
	if _nodes_by_id.has(id):
		(_nodes_by_id[id] as Node).queue_free()
		_nodes_by_id.erase(id)
	_spawn_building_node(rec)


func _spawn_building_node(rec: Dictionary) -> void:
	var id := String(rec["id"])
	var p: Array = rec["pos"]
	var w := float(rec["width_m"])
	var d := float(rec["depth_m"])
	var h := float(rec["floors"]) * 3.2
	var c_idx := clampi(int(rec["color_idx"]), 0, mats.facade_mats.size() - 1)
	var r_idx := clampi(int(rec["color_idx"]), 0, mats.roof_mats.size() - 1)

	var holder := Node3D.new()
	holder.name = id
	holder.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	holder.rotation_degrees.y = float(rec["yaw_deg"])

	# Deep stone masonry plinth so building sits solidly on steep Darjeeling slopes
	var plinth := MeshInstance3D.new()
	var pm := BoxMesh.new(); pm.size = Vector3(w + 0.3, 10.0, d + 0.3)
	plinth.mesh = pm
	plinth.position = Vector3(0.0, -5.0, 0.0)
	plinth.material_override = mats.retaining_wall_mat
	holder.add_child(plinth)

	# Facade body with PBR windowed stucco texture
	var wall := MeshInstance3D.new()
	var wm := BoxMesh.new(); wm.size = Vector3(w, h, d)
	wall.mesh = wm
	wall.position = Vector3(0.0, h * 0.5, 0.0)
	wall.material_override = mats.facade_mats[c_idx]
	holder.add_child(wall)

	# Roof
	if String(rec["roof_style"]) == "pitched":
		var roof := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.2; rm.bottom_radius = maxf(w, d) * 0.78; rm.height = clampf(h * 0.28, 1.8, 3.6); rm.radial_segments = 4
		roof.mesh = rm
		roof.rotation_degrees.y = 45.0
		roof.position = Vector3(0.0, h + rm.height * 0.45, 0.0)
		roof.material_override = mats.roof_mats[r_idx]
		holder.add_child(roof)
	else:
		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new(); cm.size = Vector3(w + 0.4, 0.35, d + 0.4)
		cap.mesh = cm
		cap.position = Vector3(0.0, h + 0.16, 0.0)
		cap.material_override = mats.roof_mats[r_idx]
		holder.add_child(cap)

	# Label if named
	var nm := String(rec.get("name", ""))
	if nm != "":
		var lbl := Label3D.new()
		lbl.text = nm
		lbl.position = Vector3(0.0, h + 4.4, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 38
		lbl.outline_size = 8
		lbl.pixel_size = 0.036
		lbl.modulate = Color(0.58, 0.96, 1.0)
		holder.add_child(lbl)

	# Solid building collision + metadata tag for raycast selection
	var sb := StaticBody3D.new()
	sb.collision_layer = 4
	sb.collision_mask = 0
	sb.physics_material_override = mats.phys_building
	sb.set_meta("user_building_id", id)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(w, h + 6.0, d)
	cs.shape = bs
	cs.position = Vector3(0.0, h * 0.5 - 3.0, 0.0)
	sb.add_child(cs)
	holder.add_child(sb)

	add_child(holder)
	_nodes_by_id[id] = holder
