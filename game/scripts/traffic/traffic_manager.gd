class_name TrafficManager
extends Node3D
## Extensible road-graph AI traffic manager for Darjeeling Town.
## Spawns lightweight cars/taxis/jeeps that follow actual road graph connectivity.

const LANE_M := 1.3
const SQUEEZE_PAST_SEC := 4.0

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


func set_target(node: Node3D) -> void:
	_target = node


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
		var node: PathCar = ag["node"]
		var to_player := ppos - node.global_position
		# Wait for a player in front, but not for one behind
		if to_player.length() < 8.5 and to_player.dot(node.global_transform.basis.z) > 0.0:
			ag["waited"] = float(ag["waited"]) + delta
			if float(ag["waited"]) < SQUEEZE_PAST_SEC:
				continue
			node.collision_layer = 0  # Blocked on a narrow road: let both of them through
		elif float(ag["waited"]) > 0.0 and to_player.length() > 12.0:
			ag["waited"] = 0.0
			node.collision_layer = PathCar.LAYER if GameConfig.current_mode == GameConfig.GameMode.STORY else 0
		if node.at_end():
			_advance_agent(ag)
		node.drive(float(ag["speed"]) * delta, delta)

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
		var car := _create_traffic_car()
		add_child(car)
		car.set_path(offset_path(edge["pts"], LANE_M))
		_agents.append({
			"node": car,
			"prev_id": nid,
			"curr_id": next_id,
			"waited": 0.0,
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
	ag["node"].path = offset_path(edge["pts"], LANE_M)
	ag["node"].path_i = 0


## The road shape moved sideways (positive is left), at the height of the road surface. India drives on the left.
static func offset_path(pts: PackedVector3Array, left_m: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(pts.size()):
		var dir := pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
		var left := Vector3(dir.z, 0.0, -dir.x).normalized()
		out.append(pts[i] + left * left_m + Vector3(0.0, RoadBuilder.ROAD_DECK_OFFSET_M, 0.0))
	return out


## In story mode other cars are solid, so the player has to drive around them.
func _create_traffic_car() -> PathCar:
	var car := PathCar.create(["hatch", "sedan", "jeep"].pick_random(), _car_colors.pick_random())
	if not GameConfig.current_mode == GameConfig.GameMode.STORY:
		car.collision_layer = 0
	return car
