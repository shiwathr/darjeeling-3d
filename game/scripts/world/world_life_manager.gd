class_name WorldLifeManager
extends Node3D
## Populates Darjeeling with living people, wandering hill dogs/cats, soaring eagles,
## and dynamic mountain wind conditions scaled by time of day and weather.

var _target: Node3D
var _people: Array[Dictionary] = []
var _critters: Array[Dictionary] = []
var _eagles: Array[Dictionary] = []
var _wind_timer: float = 0.0
var _spawn_timer: float = 0.0
var _anim_t: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO

## People keep to the edge of the road
const WALK_OFFSET_M := 2.5
const DOWN_SEC := 4.0

const JACKET_COLORS := [
	Color(0.78, 0.22, 0.20),
	Color(0.18, 0.36, 0.62),
	Color(0.88, 0.64, 0.16),
	Color(0.24, 0.48, 0.30),
	Color(0.56, 0.26, 0.54),
	Color(0.88, 0.84, 0.78),
]


func setup(player_node: Node3D) -> void:
	_target = player_node
	_spawn_ambient_eagles()


func set_target(player_node: Node3D) -> void:
	_target = player_node


func count_people_within(pos: Vector3, radius: float) -> int:
	var n := 0
	for p in _people:
		if p["node"].global_position.distance_to(pos) < radius:
			n += 1
	return n


## Knocks down the nearest person within an arm's reach in front. They get up again and walk on.
func knock_down(from: Vector3, fwd: Vector3) -> bool:
	var best: Dictionary = {}
	var best_m := 2.6
	for p in _people:
		var to: Vector3 = p["node"].global_position - from
		if absf(to.y) < 1.6 and to.length() < best_m and to.normalized().dot(fwd) > 0.35 and float(p.get("down", 0.0)) <= 0.0:
			best = p
			best_m = to.length()
	if best.is_empty():
		return false
	best["down"] = DOWN_SEC
	var n: Node3D = best["node"]
	n.rotation.y = atan2(-fwd.x, -fwd.z)
	return true


func get_entity_counts() -> Dictionary:
	return {"people": _people.size(), "animals": _critters.size() + _eagles.size()}


func _process(delta: float) -> void:
	if _target == null or not WorldDatabase.is_loaded:
		return

	_anim_t += delta
	_wind_timer += delta
	if _wind_timer >= 3.0:
		_wind_timer = 0.0
		var base_w := 24.0 if GameConfig.weather_preset == GameConfig.WeatherPreset.RAIN else (18.0 if GameConfig.weather_preset == GameConfig.WeatherPreset.HEAVY_FOG else 10.0)
		GameConfig.wind_kmh = snappedf(maxf(3.0, base_w + sin(_anim_t * 0.12) * 7.0), 0.1)

	_spawn_timer += delta
	if _spawn_timer >= 1.2 and GameConfig.crowd_enabled:
		_spawn_timer = 0.0
		_maintain_population()

	var ppos := _target.global_position
	var player_vel: Vector3 = (ppos - _last_pos) / maxf(delta, 0.001)
	_last_pos = ppos
	var player_speed := player_vel.length() if player_vel.length() < 60.0 else 0.0
	var night_slow := 0.5 if GameConfig.time_preset == GameConfig.TimePreset.NIGHT else 1.0

	# Move walking Darjeeling townfolk
	for i in range(_people.size() - 1, -1, -1):
		var p := _people[i]
		var n: Node3D = p["node"]
		var spd: float = float(p["speed"]) * night_slow
		if float(p.get("down", 0.0)) > 0.0:
			p["down"] = float(p["down"]) - delta
			var gone: float = DOWN_SEC - float(p["down"])
			n.get_child(0).rotation.x = -PI * 0.5 * clampf(minf(gone / 0.25, float(p["down"]) / 0.6), 0.0, 1.0)
			continue
		var away := n.global_position - ppos
		if away.length() < 5.0 and player_speed > 2.5:
			# Jump clear of a car or a running player
			var side := player_vel.cross(Vector3.UP).normalized()
			n.position += side * signf(side.dot(away) + 0.001) * delta * 5.0
			continue
		if away.length() < 2.2:
			continue  # Wait courteously for the player
		var path: PackedVector3Array = p["path"]
		var to := path[p["path_i"]] - n.global_position
		if to.length() < 0.6:
			p["path_i"] += 1
			if p["path_i"] >= path.size():
				_pick_next_node(p)
		else:
			var dir := to.normalized()
			n.position += dir * spd * delta
			n.rotation.y = atan2(dir.x, dir.z)
			n.get_child(0).position.y = absf(sin(_anim_t * 5.0 + float(p["phase"]))) * 0.06

		if n.global_position.distance_to(ppos) > 280.0:
			n.queue_free()
			_people.remove_at(i)

	# Move wandering dogs & cats
	for i in range(_critters.size() - 1, -1, -1):
		var c := _critters[i]
		var n: Node3D = c["node"]
		var goal: Vector3 = c["to"]
		var to := goal - n.global_position
		to.y = 0.0
		var d := to.length()
		if d < 1.8:
			_pick_next_node(c)
		else:
			var dir := to / d
			n.position += dir * float(c["speed"]) * delta
			n.position.y = WorldDatabase.get_ground_height(n.position.x, n.position.z) + 0.35
			n.rotation.y = atan2(dir.x, dir.z)
		if n.global_position.distance_to(ppos) > 280.0:
			n.queue_free()
			_critters.remove_at(i)

	# Circle ambient Himalayan eagles soaring above the valleys
	for eg in _eagles:
		var node: Node3D = eg["node"]
		var ang := _anim_t * float(eg["rate"]) + float(eg["phase"])
		var r := float(eg["radius"])
		var center: Vector3 = ppos + (eg["offset"] as Vector3)
		var nx := center.x + cos(ang) * r
		var nz := center.z + sin(ang) * r
		var ny := WorldDatabase.get_ground_height(nx, nz) + float(eg["alt"]) + sin(ang * 2.0) * 6.0
		var prev := node.position
		node.position = Vector3(nx, ny, nz)
		var vel := node.position - prev
		if vel.length_squared() > 0.001:
			node.look_at(node.position + vel, Vector3.UP)
		var flap := sin(_anim_t * 4.5 + float(eg["phase"])) * 0.25
		var wl := node.get_node_or_null("WL") as Node3D
		var wr := node.get_node_or_null("WR") as Node3D
		if wl: wl.rotation.z = flap
		if wr: wr.rotation.z = -flap


func _maintain_population() -> void:
	var nodes: Dictionary = WorldDatabase.road_graph.get("nodes", {})
	var main_ids: Array = WorldDatabase.road_graph.get("main_component_node_ids", [])
	if main_ids.is_empty():
		return
	var target_people := GameConfig.crowd_count if GameConfig.time_preset != GameConfig.TimePreset.NIGHT else int(GameConfig.crowd_count * 0.45)
	if _people.size() < target_people:
		_try_spawn_walker(nodes, main_ids, false)
	if _critters.size() < 8:
		_try_spawn_walker(nodes, main_ids, true)


func _try_spawn_walker(nodes: Dictionary, main_ids: Array, is_critter: bool) -> void:
	var ppos := _target.global_position
	for _try in range(8):
		var nid := String(main_ids[randi() % main_ids.size()])
		if not nodes.has(nid):
			continue
		var pa: Array = nodes[nid]
		var pos := Vector3(float(pa[0]) + randf_range(-2.8, 2.8), float(pa[1]) + 0.35, float(pa[2]) + randf_range(-2.8, 2.8))
		var dist := pos.distance_to(ppos)
		if dist < 12.0 or dist > 210.0:
			continue
		var nbs := RoutePlanner.get_neighbors(nid)
		if nbs.is_empty():
			continue
		var edge: Dictionary = nbs.pick_random()
		var next_id := String(edge["to"])
		var to_pos := RoutePlanner.get_node_pos(next_id)
		var is_dog := randf() < 0.65
		var mesh_n := _make_critter_mesh(is_dog) if is_critter else _make_person_mesh()
		mesh_n.position = pos
		add_child(mesh_n)
		var rec := {
			"node": mesh_n,
			"prev_id": nid,
			"curr_id": next_id,
			"to": to_pos,
			"speed": (randf_range(2.2, 3.6) if is_dog else randf_range(1.6, 2.8)) if is_critter else randf_range(1.2, 2.1),
			"phase": randf() * TAU,
		}
		if is_critter:
			_critters.append(rec)
		else:
			rec["side"] = [-1.0, 1.0].pick_random()
			_set_walk(rec, edge)
			mesh_n.position = rec["path"][0]
			_people.append(rec)
		break


func _pick_next_node(rec: Dictionary) -> void:
	var curr := String(rec["curr_id"])
	var prev := String(rec["prev_id"])
	var nbs := RoutePlanner.get_neighbors(curr)
	if nbs.is_empty():
		return
	var opts: Array = []
	for e in nbs:
		if String(e["to"]) != prev:
			opts.append(e)
	var edge: Dictionary = opts.pick_random() if not opts.is_empty() else nbs[0]
	var next_id := String(edge["to"])
	rec["prev_id"] = curr
	rec["curr_id"] = next_id
	rec["to"] = RoutePlanner.get_node_pos(next_id) + Vector3(randf_range(-2.2, 2.2), 0.0, randf_range(-2.2, 2.2))
	_set_walk(rec, edge)


func _set_walk(rec: Dictionary, edge: Dictionary) -> void:
	if rec.has("side"):
		rec["path"] = TrafficManager.offset_path(edge["pts"], float(rec["side"]) * WALK_OFFSET_M)
		rec["path_i"] = 0


func _make_person_mesh() -> Node3D:
	var root := Node3D.new()
	var jmat := StandardMaterial3D.new()
	jmat.albedo_color = JACKET_COLORS[randi() % JACKET_COLORS.size()]
	var smat := StandardMaterial3D.new(); smat.albedo_color = Color(0.76, 0.56, 0.42)
	var pmat := StandardMaterial3D.new(); pmat.albedo_color = Color(0.16, 0.18, 0.22)

	var body := Node3D.new()
	root.add_child(body)
	_add_box(body, Vector3(0.32, 0.68, 0.20), Vector3(0, 0.34, 0), pmat)
	_add_box(body, Vector3(0.40, 0.56, 0.24), Vector3(0, 0.96, 0), jmat)
	_add_box(body, Vector3(0.24, 0.26, 0.24), Vector3(0, 1.40, 0), smat)
	return root


func _make_critter_mesh(is_dog: bool) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.66, 0.44, 0.22) if is_dog else Color(0.82, 0.50, 0.20)
	var sz := Vector3(0.32, 0.30, 0.68) if is_dog else Vector3(0.22, 0.20, 0.44)
	_add_box(root, sz, Vector3(0, 0.32 if is_dog else 0.22, 0), mat)
	_add_box(root, Vector3(sz.x * 0.8, sz.y * 0.8, sz.z * 0.36), Vector3(0, sz.y * 1.45, sz.z * 0.45), mat)
	return root


func _spawn_ambient_eagles() -> void:
	var plum := StandardMaterial3D.new()
	plum.albedo_color = Color(0.22, 0.15, 0.10)
	for i in range(4):
		var root := Node3D.new()
		_add_box(root, Vector3(0.26, 0.18, 0.68), Vector3.ZERO, plum)
		var wl := Node3D.new(); wl.name = "WL"
		_add_box(wl, Vector3(1.15, 0.05, 0.40), Vector3(0.58, 0, 0), plum)
		root.add_child(wl)
		var wr := Node3D.new(); wr.name = "WR"
		_add_box(wr, Vector3(1.15, 0.05, 0.40), Vector3(-0.58, 0, 0), plum)
		root.add_child(wr)
		add_child(root)
		_eagles.append({
			"node": root,
			"offset": Vector3(randf_range(-140.0, 140.0), 0.0, randf_range(-140.0, 140.0)),
			"radius": randf_range(70.0, 150.0),
			"alt": randf_range(58.0, 115.0),
			"rate": randf_range(0.18, 0.32),
			"phase": float(i) * 1.57,
		})


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.position = pos; mi.material_override = mat
	parent.add_child(mi)
