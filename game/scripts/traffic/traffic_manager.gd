class_name TrafficManager
extends Node3D
## Extensible road-graph AI traffic manager for Darjeeling Town.
## Spawns lightweight cars/taxis/jeeps that follow actual road graph connectivity.

var _target: Node3D
var _agents: Array[Dictionary] = []
var _spawn_timer: float = 0.0
var _car_colors := [
	Color(0.86, 0.22, 0.18),
	Color(0.92, 0.72, 0.14),
	Color(0.16, 0.36, 0.66),
	Color(0.88, 0.89, 0.91),
	Color(0.22, 0.42, 0.28),
]


func setup(player: Node3D) -> void:
	_target = player


func _process(delta: float) -> void:
	if _target == null or not GameConfig.traffic_enabled or not WorldDatabase.is_loaded:
		return

	_spawn_timer += delta
	if _spawn_timer >= 1.5:
		_spawn_timer = 0.0
		_maintain_traffic()

	var ppos := _target.global_position
	var to_remove: Array[int] = []
	for i in range(_agents.size()):
		var ag := _agents[i]
		var node: Node3D = ag["node"]
		var target_pos: Vector3 = ag["to_pos"]
		var spd: float = float(ag["speed"])

		# Simple collision avoidance near player vehicle
		if node.global_position.distance_to(ppos) < 8.5:
			continue

		var to_vec := target_pos - node.global_position
		var dist := to_vec.length()
		if dist < 2.2:
			var path: PackedVector3Array = ag["path"]
			ag["path_i"] = int(ag["path_i"]) + 1
			if int(ag["path_i"]) < path.size():
				ag["to_pos"] = path[ag["path_i"]]
			else:
				_advance_agent(ag)
		else:
			var dir := to_vec / dist
			node.global_position += dir * spd * delta
			node.look_at(node.global_position + dir, Vector3.UP)

		if node.global_position.distance_to(ppos) > 360.0:
			to_remove.append(i)

	to_remove.reverse()
	for idx in to_remove:
		var rem: Node = _agents[idx]["node"]
		rem.queue_free()
		_agents.remove_at(idx)


func _maintain_traffic() -> void:
	var desired := GameConfig.traffic_density
	if _agents.size() >= desired:
		return
	var nodes: Dictionary = WorldDatabase.road_graph.get("nodes", {})
	var main_ids: Array = WorldDatabase.road_graph.get("main_component_node_ids", [])
	if main_ids.is_empty():
		return
	var ppos := _target.global_position
	for _try in range(10):
		var nid := String(main_ids[randi() % main_ids.size()])
		if not nodes.has(nid):
			continue
		var p: Array = nodes[nid]
		var pos := Vector3(float(p[0]), float(p[1]) + 0.72, float(p[2]))
		var d := pos.distance_to(ppos)
		if d < 55.0 or d > 240.0:
			continue
		var nbs := RoutePlanner.get_neighbors(nid)
		if nbs.is_empty():
			continue
		var edge: Dictionary = nbs[randi() % nbs.size()]
		var next_id := String(edge["to"])
		var path := _lane_path(edge["pts"])
		var mesh_node := _create_traffic_mesh(randi() % _car_colors.size())
		mesh_node.position = pos
		add_child(mesh_node)
		_agents.append({
			"node": mesh_node,
			"prev_id": nid,
			"curr_id": next_id,
			"path": path,
			"path_i": 0,
			"to_pos": path[0],
			"speed": randf_range(5.5, 9.5),
		})
		break


func _advance_agent(ag: Dictionary) -> void:
	var curr := String(ag["curr_id"])
	var prev := String(ag["prev_id"])
	var nbs := RoutePlanner.get_neighbors(curr)
	if nbs.is_empty():
		return
	var choices: Array = []
	for e in nbs:
		if String(e["to"]) != prev:
			choices.append(e)
	var edge: Dictionary = choices[randi() % choices.size()] if not choices.is_empty() else nbs[0]
	ag["prev_id"] = curr
	ag["curr_id"] = String(edge["to"])
	ag["path"] = _lane_path(edge["pts"])
	ag["path_i"] = 0
	ag["to_pos"] = ag["path"][0]


## Follow the real road shape, keeping to the left lane as in India.
func _lane_path(pts: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(pts.size()):
		var dir := pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
		var left := Vector3(dir.z, 0.0, -dir.x).normalized()
		out.append(pts[i] + left * 1.3 + Vector3(0.0, 0.72, 0.0))
	return out


func _create_traffic_mesh(color_idx: int) -> Node3D:
	var holder := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _car_colors[color_idx % _car_colors.size()]
	mat.roughness = 0.42
	mat.metallic = 0.25

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.55, 0.65, 3.6)
	body.mesh = bm
	body.material_override = mat
	holder.add_child(body)

	var cab := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.38, 0.56, 2.0)
	cab.mesh = cm
	cab.position = Vector3(0.0, 0.55, -0.15)
	cab.material_override = mat
	holder.add_child(cab)
	return holder
