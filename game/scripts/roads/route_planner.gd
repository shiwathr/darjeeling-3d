extends Node
## A* route planner operating on the real Darjeeling drivable road graph.

var _adj: Dictionary = {}
var _nodes: Dictionary = {}
var _built: bool = false


func _ensure_built() -> void:
	if _built:
		return
	if not WorldDatabase.is_loaded:
		WorldDatabase.load_database()
	_nodes = WorldDatabase.road_graph.get("nodes", {})
	_adj.clear()
	for e in WorldDatabase.road_graph.get("edges", []):
		var u := String(e["u"])
		var v := String(e["v"])
		var w := float(e["w"])
		if not _adj.has(u):
			_adj[u] = []
		if not _adj.has(v):
			_adj[v] = []
		_adj[u].append({"to": v, "w": w, "name": String(e.get("name", ""))})
		_adj[v].append({"to": u, "w": w, "name": String(e.get("name", ""))})
	_built = true


func get_node_pos(nid: String) -> Vector3:
	_ensure_built()
	if not _nodes.has(nid):
		return Vector3.ZERO
	var p: Array = _nodes[nid]
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func get_neighbors(nid: String) -> Array:
	_ensure_built()
	return _adj.get(nid, [])


func find_route(from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	_ensure_built()
	var start := WorldDatabase.get_nearest_graph_node(from_pos)
	var goal := WorldDatabase.get_nearest_graph_node(to_pos)
	if start == "" or goal == "" or start == goal:
		return {"ok": false, "points": [], "distance_m": 0.0}

	var goal_p := get_node_pos(goal)
	var open_set: Dictionary = {start: true}
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start: 0.0}
	var f_score: Dictionary = {start: get_node_pos(start).distance_to(goal_p)}

	var iterations := 0
	while not open_set.is_empty() and iterations < 4000:
		iterations += 1
		var current := ""
		var best_f := 1e18
		for cand in open_set.keys():
			var cf := float(f_score.get(cand, 1e18))
			if cf < best_f:
				best_f = cf
				current = String(cand)
		if current == goal:
			var pts: Array[Vector3] = []
			var curr := current
			while came_from.has(curr):
				pts.append(get_node_pos(curr))
				curr = String(came_from[curr])
			pts.append(get_node_pos(start))
			pts.reverse()
			return {
				"ok": true,
				"points": pts,
				"distance_m": float(g_score.get(goal, 0.0)),
				"start_node": start,
				"goal_node": goal,
			}
		open_set.erase(current)
		var cg := float(g_score.get(current, 1e18))
		for edge in _adj.get(current, []):
			var nb := String(edge["to"])
			var tent_g := cg + float(edge["w"])
			if tent_g < float(g_score.get(nb, 1e18)):
				came_from[nb] = current
				g_score[nb] = tent_g
				f_score[nb] = tent_g + get_node_pos(nb).distance_to(goal_p)
				open_set[nb] = true

	return {"ok": false, "points": [], "distance_m": 0.0}
