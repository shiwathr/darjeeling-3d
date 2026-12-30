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

	# Move walking Darjeeling townfolk (with road-surface snap & anti-overlap separation)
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
			var side := player_vel.cross(Vector3.UP).normalized()
			n.position += side * signf(side.dot(away) + 0.001) * delta * 5.0
		elif away.length() >= 2.2:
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

		# Prevent pedestrians from overlapping or stacking
		for j in range(_people.size()):
			if i == j:
				continue
			var other_n: Node3D = _people[j]["node"]
			var sep := n.position - other_n.position
			sep.y = 0.0
			var sd := sep.length()
			if sd > 0.001 and sd < 1.15:
				n.position += (sep / sd) * (1.15 - sd) * 0.5

		# Keep pedestrian strictly on road/ground surface (never under roads)
		var surf_y := WorldDatabase.get_surface_height(n.position.x, n.position.z)
		n.position.y = lerpf(n.position.y, surf_y + 0.04, clampf(delta * 14.0, 0.0, 1.0))

		if n.global_position.distance_to(ppos) > 280.0:
			n.queue_free()
			_people.remove_at(i)

	# Move wildlife: different dog breeds, cats, deer, foxes, and forest wild boars
	for i in range(_critters.size() - 1, -1, -1):
		var c := _critters[i]
		var n: Node3D = c["node"]
		var cpos := n.global_position
		if cpos.distance_to(ppos) > 280.0:
			n.queue_free()
			_critters.remove_at(i)
			continue

		var species := String(c.get("species", "dog"))
		var spd := float(c["speed"])
		var goal: Vector3 = c["to"]
		var away := cpos - ppos
		if away.length() < 8.0 and (player_speed > 2.5 or species in ["deer", "fox"]):
			var evade := Vector3(away.x, 0.0, away.z).normalized()
			n.position += evade * spd * 1.65 * delta
			n.rotation.y = atan2(evade.x, evade.z)
		else:
			var to := goal - cpos
			to.y = 0.0
			var d := to.length()
			if d < 1.8:
				if species in ["deer", "fox", "boar"]:
					var ang := randf() * TAU
					var step_r := randf_range(12.0, 26.0)
					c["to"] = cpos + Vector3(cos(ang) * step_r, 0.0, sin(ang) * step_r)
				else:
					_pick_next_node(c)
			else:
				var dir := to / d
				n.position += dir * spd * delta
				n.rotation.y = atan2(dir.x, dir.z)

		# Prevent animal overlap
		for j in range(_critters.size()):
			if i == j:
				continue
			var oc: Node3D = _critters[j]["node"]
			var sep := n.position - oc.position
			sep.y = 0.0
			var sd := sep.length()
			if sd > 0.001 and sd < 1.2:
				n.position += (sep / sd) * (1.2 - sd) * 0.5

		# Animate legs/tail if present
		var leg_swing := sin(_anim_t * (spd * 2.8) + float(c.get("phase", 0.0))) * 0.45
		for li in range(4):
			var leg := n.get_node_or_null("Leg%d" % li) as Node3D
			if leg != null:
				leg.rotation.x = leg_swing if (li % 2 == 0) else -leg_swing

		c["y"] = WorldDatabase.get_surface_height(n.position.x, n.position.z)
		n.position.y = lerpf(n.position.y, float(c.get("y", n.position.y)), clampf(delta * 12.0, 0.0, 1.0))

	# Circle ambient Himalayan eagles soaring above the valleys
	for eg in _eagles:
		var node: Node3D = eg["node"]
		var ang := _anim_t * float(eg["rate"]) + float(eg["phase"])
		var r := float(eg["radius"])
		var center: Vector3 = ppos + (eg["offset"] as Vector3)
		var nx := center.x + cos(ang) * r
		var nz := center.z + sin(ang) * r
		var ny := WorldDatabase.get_ground_height(nx, nz) + float(eg["alt"]) + sin(ang * 2.0) * 5.0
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
	if _critters.size() < 14:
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
		var species := "person"
		var breed := ""
		if is_critter:
			var roll := randf()
			if roll < 0.40:
				species = "dog"
				breed = ["bhutia", "sheepdog", "pariah", "terrier"].pick_random()
			elif roll < 0.58:
				species = "cat"
			elif roll < 0.74:
				species = "deer"
			elif roll < 0.88:
				species = "fox"
			else:
				species = "boar"
			# Deer, foxes, and wild boars inhabit hillside/forest areas off the main road
			if species in ["deer", "fox", "boar"]:
				var off_ang := randf() * TAU
				var off_r := randf_range(18.0, 40.0)
				pos += Vector3(cos(off_ang) * off_r, 0.0, sin(off_ang) * off_r)
				pos.y = WorldDatabase.get_ground_height(pos.x, pos.z) + 0.1
				to_pos = pos + Vector3(cos(off_ang + 1.1) * 18.0, 0.0, sin(off_ang + 1.1) * 18.0)

		var mesh_n := _make_wildlife_mesh(species, breed) if is_critter else _make_person_mesh()
		mesh_n.position = pos
		add_child(mesh_n)
		var spd := randf_range(1.2, 2.1)
		match species:
			"dog": spd = randf_range(2.2, 3.8)
			"cat": spd = randf_range(1.8, 2.9)
			"deer": spd = randf_range(2.6, 4.4)
			"fox": spd = randf_range(2.5, 4.0)
			"boar": spd = randf_range(1.8, 3.0)
		var rec := {
			"node": mesh_n,
			"prev_id": nid,
			"curr_id": next_id,
			"to": to_pos,
			"species": species,
			"breed": breed,
			"is_dog": species == "dog",
			"speed": spd,
			"phase": randf() * TAU,
		}
		if is_critter:
			_critters.append(rec)
		else:
			rec["side"] = [-1.0, 1.0].pick_random()
			_set_walk(rec, edge)
			mesh_n.position = rec["path"][0]
			mesh_n.position.y = WorldDatabase.get_surface_height(mesh_n.position.x, mesh_n.position.z) + 0.04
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


static func _offset_path(pts: PackedVector3Array, offset_m: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(pts.size()):
		var prev := pts[maxi(0, i - 1)]
		var nxt := pts[mini(pts.size() - 1, i + 1)]
		var dir := nxt - prev
		dir.y = 0.0
		var side := Vector3(-dir.z, 0.0, dir.x).normalized() if dir.length_squared() > 0.001 else Vector3.RIGHT
		out.append(pts[i] + side * offset_m)
	return out


func _set_walk(rec: Dictionary, edge: Dictionary) -> void:
	if rec.has("side"):
		rec["path"] = _offset_path(edge["pts"], float(rec["side"]) * WALK_OFFSET_M)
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


func _make_wildlife_mesh(species: String, breed: String = "") -> Node3D:
	var root := Node3D.new()
	var coat := Color(0.58, 0.40, 0.24)
	var body_size := Vector3(0.26, 0.26, 0.56)
	var leg_h := 0.28
	match species:
		"dog":
			match breed:
				"bhutia":
					coat = Color(0.16, 0.14, 0.13)
					body_size = Vector3(0.30, 0.30, 0.66)
					leg_h = 0.34
				"sheepdog":
					coat = Color(0.76, 0.72, 0.64)
					body_size = Vector3(0.34, 0.34, 0.70)
					leg_h = 0.36
				"pariah":
					coat = Color(0.78, 0.54, 0.28)
					body_size = Vector3(0.25, 0.26, 0.56)
					leg_h = 0.30
				_:
					coat = Color(0.48, 0.32, 0.19)
					body_size = Vector3(0.22, 0.22, 0.48)
					leg_h = 0.24
		"cat":
			coat = [Color(0.82, 0.50, 0.22), Color(0.24, 0.24, 0.26), Color(0.90, 0.88, 0.84)].pick_random()
			body_size = Vector3(0.16, 0.17, 0.38)
			leg_h = 0.18
		"deer":
			coat = Color(0.64, 0.42, 0.22)
			body_size = Vector3(0.32, 0.38, 0.88)
			leg_h = 0.56
		"fox":
			coat = Color(0.80, 0.34, 0.14)
			body_size = Vector3(0.22, 0.24, 0.54)
			leg_h = 0.26
		"boar":
			coat = Color(0.24, 0.20, 0.18)
			body_size = Vector3(0.42, 0.38, 0.78)
			leg_h = 0.26

	var mat := StandardMaterial3D.new()
	mat.albedo_color = coat
	mat.roughness = 0.85

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = body_size
	bm.material = mat
	body.mesh = bm
	body.position = Vector3(0.0, leg_h + body_size.y * 0.45, 0.0)
	root.add_child(body)

	# Head
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(body_size.x * 0.68, body_size.y * 0.68, body_size.z * 0.34)
	hm.material = mat
	head.mesh = hm
	head.position = Vector3(0.0, body.position.y + body_size.y * 0.45, body_size.z * 0.54)
	root.add_child(head)

	# Antlers for deer / tusks for wild boar / bushy tail for fox
	if species == "deer":
		var ant_mat := StandardMaterial3D.new()
		ant_mat.albedo_color = Color(0.86, 0.82, 0.72)
		for sx in [-1.0, 1.0]:
			var ant := MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(0.04, 0.28, 0.04)
			am.material = ant_mat
			ant.mesh = am
			ant.position = head.position + Vector3(sx * 0.08, 0.22, -0.02)
			ant.rotation.z = -sx * 0.25
			root.add_child(ant)
	elif species == "boar":
		var tusk_mat := StandardMaterial3D.new()
		tusk_mat.albedo_color = Color(0.92, 0.90, 0.82)
		for sx in [-1.0, 1.0]:
			var tusk := MeshInstance3D.new()
			var tm := BoxMesh.new()
			tm.size = Vector3(0.03, 0.09, 0.03)
			tm.material = tusk_mat
			tusk.mesh = tm
			tusk.position = head.position + Vector3(sx * 0.09, -0.04, 0.14)
			tusk.rotation.x = 0.45
			root.add_child(tusk)

	# 4 animated legs
	var lx := body_size.x * 0.36
	var lz := body_size.z * 0.34
	var offsets := [Vector3(-lx, leg_h * 0.5, lz), Vector3(lx, leg_h * 0.5, lz), Vector3(-lx, leg_h * 0.5, -lz), Vector3(lx, leg_h * 0.5, -lz)]
	for li in range(4):
		var leg := MeshInstance3D.new()
		leg.name = "Leg%d" % li
		var lm := BoxMesh.new()
		lm.size = Vector3(0.07, leg_h, 0.07)
		lm.material = mat
		leg.mesh = lm
		leg.position = offsets[li]
		root.add_child(leg)

	return root


func _spawn_ambient_eagles() -> void:
	var coat := Color(0.22, 0.15, 0.10)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = coat
	for i in range(4):
		var root := Node3D.new()
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.22, 0.18, 0.65)
		bm.material = mat
		body.mesh = bm
		root.add_child(body)
		for side in [-1.0, 1.0]:
			var w := MeshInstance3D.new()
			var wm := BoxMesh.new()
			wm.size = Vector3(0.95, 0.04, 0.28)
			wm.material = mat
			w.mesh = wm
			w.position = Vector3(side * 0.52, 0.04, 0.05)
			w.name = "WL" if side > 0 else "WR"
			root.add_child(w)
		add_child(root)
		_eagles.append({
			"node": root,
			"offset": Vector3(randf_range(-140.0, 140.0), 0.0, randf_range(-140.0, 140.0)),
			"radius": randf_range(70.0, 150.0),
			"alt": randf_range(58.0, 115.0),
			"rate": randf_range(0.18, 0.32),
			"phase": float(i) * 1.57,
		})
