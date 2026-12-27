extends SceneTree
## Finds where each hotel, cafe and shop gets its door and steps, and writes game/data/doors.json.
## Run it again when the map changes: godot --headless --path game -s ../tools/godot/make_doors.gd

const PLACES := {  # Building: name, kind, price of a room
	"B_357091967": ["Snowview Hotel", "hotel", 500], "B_570022117": ["Trippers Hostel", "hotel", 200],
	"B_570022120": ["Begonia Homestay", "hotel", 300], "B_352754282": ["Pradhan Hotel", "hotel", 350],
	"B_566729358": ["Wild Thrills Homestay", "hotel", 300], "B_1570697902": ["SA Hotel & Restaurant", "hotel", 400],
	"B_1573794038": ["Hotel Sonar Bangla", "hotel", 450], "B_352760950": ["Himachal Hotel", "hotel", 400],
	"B_538769268": ["Bunk and Trails", "hotel", 200], "B_538799073": ["Mount Lungta Boutique Hotel", "hotel", 600],
	"B_352746947": ["Bimal Gurung Hotel", "hotel", 450], "B_352754285": ["Yuma Hotel", "hotel", 350],
	"B_352750851": ["Park Restaurant", "cafe", 0], "B_352754270": ["New Dish Restaurant", "cafe", 0], "B_352750852": ["Nathmulls", "cafe", 0],
	"B_348886920": ["Old Supermarket", "shop", 0], "B_349479799": ["New Supermarket", "shop", 0], "B_348663157": ["Rink Mall", "shop", 0],
	"B_352750929": ["Beach Wood Shops", "shop", 0], "B_352754269": ["Mini Market", "shop", 0],
}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var db := root.get_node("WorldDatabase")
	db.load_database()
	var streamer = load("res://scripts/world/world_streamer.gd").new()
	streamer.mats = load("res://scripts/world/material_library.gd").new()
	root.add_child(streamer)
	var out := []
	for file in DirAccess.get_files_at("res://data/chunks"):
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/chunks/" + file))
		for b in data.get("buildings", []):
			if not PLACES.has(b["id"]):
				continue
			streamer.force_load_around(Vector3(b["center"][0], 0, b["center"][2]), 1)
			for i in 3:
				await physics_frame
			var best := _best_door(db, root.get_world_3d().direct_space_state, b, load("res://scripts/world/building_builder.gd").footprint(b, db.collect_road_segments_for_chunk(int(data["cx"]), int(data["cz"]))))
			var place: Array = PLACES[b["id"]]
			if best.is_empty():
				print("NO DOOR ", place[0])
				continue
			print("%-28s steps %.1f m, climb %.1f m" % [place[0], best["length"], best["climb"]])
			out.append({"id": b["id"], "name": place[0], "kind": place[1], "price": place[2], "door": best["door"], "road": best["road"], "yaw": best["yaw"]})
	out.sort_custom(func(a, b): return a["id"] < b["id"])
	var f := FileAccess.open("res://data/doors.json", FileAccess.WRITE)
	f.store_string("[\n" + ",\n".join(out.map(func(d): return "  " + JSON.stringify(d))) + "\n]\n")
	print("%d doors" % out.size())
	quit()


func _ground(space: PhysicsDirectSpaceState3D, at: Vector3, from_y: float) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, from_y, at.z), Vector3(at.x, from_y - 60.0, at.z), 1 | 2))
	return hit["position"].y if not hit.is_empty() else NAN


## The wall that is easiest to reach: a short, gentle way from a road, with nothing in between.
func _best_door(db: Node, space: PhysicsDirectSpaceState3D, b: Dictionary, ring: PackedVector2Array) -> Dictionary:
	var best := {}
	var best_cost := 1e9
	for i in range(ring.size()):
		var a := ring[i]
		var c := ring[(i + 1) % ring.size()]
		if a.distance_to(c) < 3.4:
			continue
		var along := (c - a).normalized()
		var normal := Vector2(-along.y, along.x)
		if Geometry2D.is_point_in_polygon((a + c) * 0.5 + normal * 0.3, ring):
			normal = -normal
		var n := maxi(1, int(a.distance_to(c) / 3.5))
		for k in range(n):
			var wall := a.lerp(c, (k + 0.5) / n)
			if minf(wall.distance_to(a), wall.distance_to(c)) < 1.7:
				continue
			var stand := wall + normal * 1.4
			var y := _ground(space, Vector3(stand.x, 0, stand.y), float(b["base_y"]) + 25.0)
			if is_nan(y) or y > float(b["base_y"]) + float(b["height_m"]) - 3.5:
				continue
			for road in _road_edges(db, stand):
				var from := Vector3(road.x, road.y, road.z)
				var to := Vector3(stand.x, y, stand.y)
				var flat := Vector2(from.x - to.x, from.z - to.z).length()
				var climb := absf(from.y - to.y)
				if flat > 32.0 or climb > maxf(0.3, flat * 0.62) or Vector2(from.x - wall.x, from.z - wall.y).dot(normal) < 0.8:
					continue
				var bad := 0.0
				for s in range(1, int(flat)):
					var at := from.lerp(to, s / flat)
					var g := _ground(space, at, at.y + 14.0)
					bad = maxf(bad, g - at.y if not is_nan(g) else 0.0)
				if bad > 0.45:
					continue
				var up := Vector3.UP
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from.lerp(to, 0.15) + up * 1.4, to + up * 1.4, 4)).is_empty():
					continue
				var cost := flat + climb * 2.0 + bad * 6.0
				if cost < best_cost:
					best_cost = cost
					best = {"door": _round([wall.x, y, wall.y]), "road": _round([from.x, from.y, from.z]), "yaw": snappedf(rad_to_deg(atan2(normal.x, normal.y)), 0.1), "length": flat, "climb": climb}
	return best


func _round(v: Array) -> Array:
	return v.map(func(x): return snappedf(x, 0.01))


## The nearest edge of every road close by.
func _road_edges(db: Node, stand: Vector2) -> Array:
	var out := []
	var cc: Vector2i = db.get_chunk_coords(Vector3(stand.x, 0, stand.y))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for r in db.load_chunk_data(cc.x + dx, cc.y + dz).get("roads", []):
				var pts: Array = r["points"]
				var near := Vector3.INF
				var near_d := 34.0
				for i in range(pts.size() - 1):
					var a := Vector3(pts[i][0], pts[i][1], pts[i][2])
					var b := Vector3(pts[i + 1][0], pts[i + 1][1], pts[i + 1][2])
					var ab := Vector2(b.x - a.x, b.z - a.z)
					if ab.length() < 0.2:
						continue
					var t := clampf((stand - Vector2(a.x, a.z)).dot(ab) / ab.length_squared(), 0.0, 1.0)
					var at := a.lerp(b, t)
					var d := Vector2(at.x, at.z).distance_to(stand)
					if d < near_d:
						near_d = d
						near = at
				if near == Vector3.INF:
					continue
				var edge := float(r.get("width_m", 4.5)) * 0.5
				var away := (Vector3(stand.x, near.y, stand.y) - near)
				if away.length() > edge + 0.4:
					out.append(near + away.normalized() * edge + Vector3.UP * 0.10)
	return out
