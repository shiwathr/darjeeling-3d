extends Node
## A* route planner on the real Darjeeling drivable road graph.
## Routes follow the actual road shape and can start or end anywhere along a road.

## Doubling back at a junction is hard for a car on these narrow roads: prefer another way round
const SHARP_TURN_DOT := -0.6
const SHARP_TURN_COST_M := 400.0

var _adj: Dictionary = {}
var _nodes: Dictionary = {}
var _edges: Array[Dictionary] = []
var _main_edges: Array[int] = []
var _built: bool = false


func _ensure_built() -> void:
	if _built:
		return
	if not WorldDatabase.is_loaded:
		WorldDatabase.load_database()
	_nodes = WorldDatabase.road_graph.get("nodes", {})
	var main_ids: Dictionary = {}
	for nid in WorldDatabase.road_graph.get("main_component_node_ids", []):
		main_ids[String(nid)] = true
	_adj.clear()
	_edges.clear()
	_main_edges.clear()
	for e in WorldDatabase.road_graph.get("edges", []):
		var u := String(e["u"])
		var v := String(e["v"])
		var pts := PackedVector3Array()
		for p in e.get("pts", [_nodes[u], _nodes[v]]):
			pts.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
		var back := pts.duplicate()
		back.reverse()
		var w := float(e["w"])
		var rname := String(e.get("name", ""))
		if main_ids.is_empty() or main_ids.has(u):
			_main_edges.append(_edges.size())
		_edges.append({"u": u, "v": v, "pts": pts})
		if not _adj.has(u):
			_adj[u] = []
		if not _adj.has(v):
			_adj[v] = []
		_adj[u].append({"to": v, "w": w, "name": rname, "pts": pts})
		_adj[v].append({"to": u, "w": w, "name": rname, "pts": back})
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


static func path_length(pts: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	return total


## Some side roads join a few metres before the junction they are linked to. Leave the first road there
## instead of driving on to the junction and doubling back.
const JOIN_TRIM_M := 15.0


static func _trim_overshoot(route: PackedVector3Array, next_leg: PackedVector3Array) -> PackedVector3Array:
	if route.size() < 2 or next_leg.is_empty():
		return route
	var reversed_route := route.duplicate()
	reversed_route.reverse()
	var kept := _trim_start(reversed_route, PackedVector3Array([next_leg[0]]))
	kept.reverse()
	return kept


## Drops the start of leg up to where it passes closest to the end of route, if that is clearly closer.
static func _trim_start(leg: PackedVector3Array, route: PackedVector3Array) -> PackedVector3Array:
	if route.is_empty() or leg.size() < 2:
		return leg
	var from := route[route.size() - 1]
	var best := from.distance_to(leg[0]) - 0.5
	var out := leg
	var walked := 0.0
	for i in range(leg.size() - 1):
		if walked > JOIN_TRIM_M or best <= 0.0:
			break
		walked += leg[i].distance_to(leg[i + 1])
		var near := Geometry3D.get_closest_point_to_segment(from, leg[i], leg[i + 1])
		if near.distance_to(from) < best:
			best = near.distance_to(from)
			out = PackedVector3Array([near])
			out.append_array(leg.slice(i + 1))
	return out


static func _turn_cost(into: PackedVector3Array, out: PackedVector3Array) -> float:
	if into.size() < 2 or out.size() < 2:
		return 0.0
	var a := into[into.size() - 1] - into[into.size() - 2]
	var b := out[1] - out[0]
	return SHARP_TURN_COST_M if Vector2(a.x, a.z).normalized().dot(Vector2(b.x, b.z).normalized()) < SHARP_TURN_DOT else 0.0


## Nearest road vertex on the connected network: {edge, index, pos, dist}.
func _nearest_on_road(pos: Vector3) -> Dictionary:
	var best_edge := -1
	var best_i := 0
	var best_d := 1e18
	for ei in _main_edges:
		var pts: PackedVector3Array = _edges[ei]["pts"]
		for i in range(pts.size()):
			var dx := pts[i].x - pos.x
			var dz := pts[i].z - pos.z
			var d := dx * dx + dz * dz
			if d < best_d:
				best_d = d
				best_edge = ei
				best_i = i
	return {"edge": best_edge, "index": best_i, "dist": sqrt(best_d)}


func find_route(from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	_ensure_built()
	var fail := {"ok": false, "points": PackedVector3Array(), "distance_m": 0.0}
	if _main_edges.is_empty():
		return fail
	var a := _nearest_on_road(from_pos)
	var b := _nearest_on_road(to_pos)
	var ea: Dictionary = _edges[a["edge"]]
	var eb: Dictionary = _edges[b["edge"]]
	var pa: PackedVector3Array = ea["pts"]
	var pb: PackedVector3Array = eb["pts"]
	var ia := int(a["index"])
	var ib := int(b["index"])

	if a["edge"] == b["edge"]:
		var direct := pa.slice(mini(ia, ib), maxi(ia, ib) + 1)
		if ia > ib:
			direct.reverse()
		return {"ok": true, "points": direct, "distance_m": path_length(direct)}

	# From the start, drive to either end of its road; the goal road is entered from either end
	var start_legs := {}
	var to_u := pa.slice(0, ia + 1)
	to_u.reverse()
	start_legs[ea["u"]] = to_u
	start_legs[ea["v"]] = pa.slice(ia)
	var goal_legs := {}
	goal_legs[eb["u"]] = pb.slice(0, ib + 1)
	var from_v := pb.slice(ib)
	from_v.reverse()
	goal_legs[eb["v"]] = from_v

	# Search over roads rather than junctions, so the cost of turning from one into the next is known
	var goal_p := pb[ib]
	var legs_in: Array[Dictionary] = []  # {pts, to, from (index into legs_in), g}
	var open_set: Dictionary = {}  # Index into legs_in -> estimated total
	var done: Dictionary = {}
	for nid in start_legs:
		var leg_pts: PackedVector3Array = start_legs[nid]
		open_set[legs_in.size()] = path_length(leg_pts) + get_node_pos(nid).distance_to(goal_p)
		legs_in.append({"pts": leg_pts, "to": nid, "from": -1, "g": path_length(leg_pts)})
	var best_total := 1e18
	var best_end := -1

	while not open_set.is_empty():
		var current := -1
		var best_f := 1e18
		for cand in open_set:
			if float(open_set[cand]) < best_f:
				best_f = float(open_set[cand])
				current = cand
		if best_f >= best_total:
			break
		open_set.erase(current)
		var leg: Dictionary = legs_in[current]
		var here := String(leg["to"])
		if goal_legs.has(here):
			var total := float(leg["g"]) + path_length(goal_legs[here]) + _turn_cost(leg["pts"], goal_legs[here])
			if total < best_total:
				best_total = total
				best_end = current
		for edge in _adj.get(here, []):
			var epts: PackedVector3Array = edge["pts"]
			var g := float(leg["g"]) + float(edge["w"]) + _turn_cost(leg["pts"], epts)
			var seen_as := "%s>%s>%.0f" % [here, edge["to"], float(edge["w"])]
			if g < float(done.get(seen_as, 1e18)):
				done[seen_as] = g
				open_set[legs_in.size()] = g + get_node_pos(String(edge["to"])).distance_to(goal_p)
				legs_in.append({"pts": epts, "to": String(edge["to"]), "from": current, "g": g})

	if best_end < 0:
		return fail
	var legs: Array[PackedVector3Array] = [goal_legs[legs_in[best_end]["to"]]]
	var cur := best_end
	while cur >= 0:
		legs.push_front(legs_in[cur]["pts"])
		cur = int(legs_in[cur]["from"])
	var points := PackedVector3Array()
	for leg in legs:
		points = _trim_overshoot(points, leg)
		for p in _trim_start(leg, points):
			if points.is_empty() or points[points.size() - 1].distance_to(p) > 0.5:
				points.append(p)
	return {"ok": true, "points": points, "distance_m": path_length(points)}


## Where to put the taxi so the stop is a short drive ahead, coming from the side away from the destination.
func get_approach_pose(stop_pos: Vector3, dest_pos: Vector3, back_m: float = 45.0) -> Dictionary:
	_ensure_built()
	var hit := _nearest_on_road(stop_pos)
	var edge: Dictionary = _edges[hit["edge"]]
	var pts: PackedVector3Array = edge["pts"]
	var i := int(hit["index"])
	var route: PackedVector3Array = find_route(stop_pos, dest_pos)["points"]
	var route_goes_down := route.size() > 1 and i > 0 and route[1].distance_to(pts[i - 1]) < 1.0

	# Points leading away from the stop, continuing onto the straightest connecting road when this one ends
	var trail := pts.slice(i) if route_goes_down else pts.slice(0, i + 1)
	if not route_goes_down:
		trail.reverse()
	var node := String(edge["v"] if route_goes_down else edge["u"])
	var visited := {String(edge["u"]): true, String(edge["v"]): true}
	while path_length(trail) < back_m:
		var heading := trail[trail.size() - 1] - (trail[trail.size() - 2] if trail.size() > 1 else route[1])
		var best: Dictionary = {}
		var best_dot := -2.0
		for e in _adj.get(node, []):
			var ep: PackedVector3Array = e["pts"]
			var straight := heading.normalized().dot((ep[1] - ep[0]).normalized())
			if not visited.has(String(e["to"])) and straight > best_dot:
				best_dot = straight
				best = e
		if best.is_empty():
			break
		node = String(best["to"])
		visited[node] = true
		trail.append_array(best["pts"])

	var k := 1
	var walked := 0.0
	while k < trail.size() and walked < back_m:
		walked += trail[k].distance_to(trail[k - 1])
		k += 1
	var pos := trail[k - 1]
	var ahead := route[mini(1, route.size() - 1)]
	for j in range(k - 1, -1, -1):
		if trail[j].distance_to(pos) > 1.0:
			ahead = trail[j]
			break
	var dir := ahead - pos
	return {"pos": pos, "yaw_deg": rad_to_deg(atan2(-dir.x, -dir.z))}
