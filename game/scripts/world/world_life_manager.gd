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

		if n.global_position.distance_to(ppos) > 280.0:
			n.queue_free()
			_people.remove_at(i)

	# Move wandering dogs & cats with unified AI (traffic avoidance + dog/cat interaction)
	for i in range(_critters.size() - 1, -1, -1):
		var c := _critters[i]
		var n: Node3D = c["node"]
		var cpos := n.global_position
		var stride := PhysicsManager.get_update_stride(cpos, ppos) if PhysicsManager != null else 1
		if stride == 0:
			if cpos.distance_to(ppos) > 280.0:
				n.queue_free()
				_critters.remove_at(i)
			continue
		if stride > 1 and (Engine.get_process_frames() + i) % stride != 0:
			continue

		var is_dog := bool(c.get("is_dog", true))
		var spd := float(c["speed"])
		var goal: Vector3 = c["to"]
		var away := cpos - ppos
		if away.length() < 7.5 and player_speed > 2.5:
			# Evade approaching vehicle or sprinting player
			var side := player_vel.cross(Vector3.UP).normalized()
			var evade := (away.normalized() * 0.6 + side * signf(side.dot(away) + 0.001)).normalized()
			n.position += evade * spd * 1.85 * delta
			n.rotation.y = atan2(evade.x, evade.z)
		else:
			# Dog <-> Cat cross-species interaction
			var react_dir := Vector3.ZERO
			for other in _critters:
				if other == c:
					continue
				var o_dog := bool(other.get("is_dog", true))
				var d_vec: Vector3 = (other["node"] as Node3D).global_position - cpos
				d_vec.y = 0.0
				var dist := d_vec.length()
				if is_dog and not o_dog and dist < 14.0 and dist > 1.6:
					react_dir = d_vec / dist
					spd *= 1.45
					break
				elif not is_dog and o_dog and dist < 10.0 and dist > 0.2:
					react_dir = -(d_vec / dist)
					spd *= 1.65
					break
			if react_dir != Vector3.ZERO:
				n.position += react_dir * spd * delta
				n.rotation.y = atan2(react_dir.x, react_dir.z)
			else:
				var to := goal - cpos
				to.y = 0.0
				var d := to.length()
				if d < 1.8:
					_pick_next_node(c)
				else:
					var dir := to / d
					n.position += dir * spd * delta
					n.rotation.y = atan2(dir.x, dir.z)

		if (Engine.get_process_frames() + i) % 8 == 0:
			c["y"] = WorldDatabase.get_surface_height(n.position.x, n.position.z)
		n.position.y = lerpf(n.position.y, float(c.get("y", n.position.y)), clampf(delta * 8.0, 0.0, 1.0))

	# Circle ambient Himalayan eagles soaring on Darjeeling thermal updrafts
	for eg in _eagles:
		var node: Node3D = eg["node"]
		var ang := _anim_t * float(eg["rate"]) + float(eg["phase"])
		var r := float(eg["radius"])
		var center: Vector3 = ppos + (eg["offset"] as Vector3)
		var nx := center.x + cos(ang) * r
		var nz := center.z + sin(ang) * r
		var thermal_lift := PhysicsManager.get_thermal_updraft_at(Vector3(nx, 60.0, nz)) * 2.2 if PhysicsManager != null else 0.0
		var ny := WorldDatabase.get_ground_height(nx, nz) + float(eg["alt"]) + thermal_lift + sin(ang * 2.0) * 5.0
		var prev := node.position
		node.position = Vector3(nx, ny, nz)
		var vel := node.position - prev
		if vel.length_squared() > 0.001:
			node.look_at(node.position + vel, Vector3.UP)
		var flap := sin(_anim_t * 4.5 + float(eg["phase"])) * (0.12 if thermal_lift > 3.0 else 0.28)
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
			"is_dog": is_dog,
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


const SKINS := ["b98a66", "a87850", "c79a74", "96683f"]
const HAIRS := ["1d1614", "2a1d17", "3a2a20", "8a8580"]
const TROUSERS := ["2e3138", "3b3a36", "2a3346", "4a3f35", "5a5650"]
const SKIRTS := ["7a2f3a", "35586a", "6a5a34", "4a3a5c"]
const PLAIN_COATS := ["6d6a64", "3f4b57", "5b4636", "47543f"]
const COATS := [Color(0.62, 0.43, 0.25), Color(0.20, 0.17, 0.15), Color(0.72, 0.64, 0.52), Color(0.46, 0.34, 0.25)]

static var _walk_mat: ShaderMaterial


func _make_person_mesh() -> Node3D:
	var root := Node3D.new()
	if _walk_mat == null:
		_walk_mat = ShaderMaterial.new()
		_walk_mat.shader = load("res://shaders/walker.gdshader")
	# A limited set of people, so their meshes are made once and shared
	var i := randi() % 24
	var look := {
		"jacket": JACKET_COLORS[i % JACKET_COLORS.size()].to_html(false) if i % 2 == 0 else PLAIN_COATS[(i / 2) % 4],
		"skin": SKINS[i % 4], "hair": HAIRS[(i / 3) % 4], "trousers": TROUSERS[i % 5],
	}
	if i % 3 == 0:
		look["skirt"] = SKIRTS[(i / 3) % 4]
	elif i % 4 == 1:
		look["hat"] = "7c2430"  # A Dhaka topi
	if i % 5 == 2:
		look["scarf"] = "b08a3a"
	var body := MeshInstance3D.new()
	body.mesh = PersonMesh.get_mesh("walker", look)
	body.material_override = _walk_mat
	body.scale = Vector3.ONE * randf_range(0.90, 1.04)
	root.add_child(body)
	return root


func _make_critter_mesh(is_dog: bool) -> Node3D:
	var root := Node3D.new()
	_add_part(root, "dog_whole" if is_dog else "cat_whole", COATS[randi() % COATS.size()], Vector3.ZERO)
	return root


func _spawn_ambient_eagles() -> void:
	var coat := Color(0.22, 0.15, 0.10)
	for i in range(4):
		var root := Node3D.new()
		_add_part(root, "eagle", coat, Vector3(0, -0.32, 0))
		_add_part(root, "wing_left", coat, Vector3(0.10, 0.04, 0.10)).name = "WL"
		_add_part(root, "wing_right", coat, Vector3(-0.10, 0.04, 0.10)).name = "WR"
		add_child(root)
		_eagles.append({
			"node": root,
			"offset": Vector3(randf_range(-140.0, 140.0), 0.0, randf_range(-140.0, 140.0)),
			"radius": randf_range(70.0, 150.0),
			"alt": randf_range(58.0, 115.0),
			"rate": randf_range(0.18, 0.32),
			"phase": float(i) * 1.57,
		})


func _add_part(parent: Node3D, part: String, coat: Color, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = AnimalMesh.get_mesh(part, coat)
	mi.position = at
	parent.add_child(mi)
	return mi
