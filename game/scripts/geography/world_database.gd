extends Node
## Central Geographic World Database for DARJEELING 3D.
## Loads processed real OSM & DEM metadata independent of which chunks are streamed.

var _road_segments: Dictionary = {}  # Per map piece, for get_surface_height
var is_loaded: bool = false
var manifest: Dictionary = {}
var landmarks: Array = []
var doors: Array = []  # Hotels, cafes and shops the player can go into
var places: Array = []
var road_graph: Dictionary = {}
var minimap_roads: Array = []
var chunk_index_map: Dictionary = {}
var _chunk_cache: Dictionary = {}
var _cache_lock := Mutex.new()  # The town is built on a background thread

var chunk_size_m: float = 250.0
var terrain_res: int = 25


func _ready() -> void:
	load_database()


func load_database() -> bool:
	manifest = _read_json_dict("res://data/world_manifest.json")
	if manifest.is_empty():
		push_warning("WorldDatabase: world_manifest.json not found — run tools/python/run_pipeline.py")
		return false

	chunk_size_m = float(manifest.get("chunk_size_m", 250.0))
	terrain_res = int(manifest.get("terrain_grid_resolution", 25))
	chunk_index_map.clear()
	for entry in manifest.get("chunks", []):
		chunk_index_map[String(entry["key"])] = entry

	var lm_dict := _read_json_dict("res://data/landmarks.json")
	landmarks = lm_dict.get("landmarks", [])
	if FileAccess.file_exists("res://data/doors.json"):
		doors = JSON.parse_string(FileAccess.get_file_as_string("res://data/doors.json"))

	var pl_dict := _read_json_dict("res://data/darjeeling_places.json")
	places = pl_dict.get("places", [])

	road_graph = _read_json_dict("res://data/road_graph.json")

	var mm_dict := _read_json_dict("res://data/minimap_roads.json")
	minimap_roads = mm_dict.get("roads", [])

	is_loaded = true
	return true


func get_chunk_coords(world_pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(world_pos.x / chunk_size_m)), int(floor(world_pos.z / chunk_size_m)))


func get_chunk_key(cx: int, cz: int) -> String:
	return "%d_%d" % [cx, cz]


func has_chunk(cx: int, cz: int) -> bool:
	return chunk_index_map.has(get_chunk_key(cx, cz))


func load_chunk_data(cx: int, cz: int) -> Dictionary:
	var key := get_chunk_key(cx, cz)
	_cache_lock.lock()
	var cached: Dictionary = _chunk_cache.get(key, {})
	_cache_lock.unlock()
	if not cached.is_empty():
		return cached
	if not chunk_index_map.has(key):
		return {}
	var path := String(chunk_index_map[key]["file"])
	var data := _read_json_dict(path)
	if not data.is_empty():
		# Keep cache bounded for mid-range Android memory budgets
		_cache_lock.lock()
		if _chunk_cache.has(key):
			data = _chunk_cache[key]  # The other thread was quicker
		else:
			if _chunk_cache.size() > 64:
				var oldest: Variant = _chunk_cache.keys()[0]
				_chunk_cache.erase(oldest)
			_chunk_cache[key] = data
		_cache_lock.unlock()
	return data


func get_spawn_info() -> Dictionary:
	if manifest.has("spawn"):
		return manifest["spawn"]
	return {"pos": [0.0, 2.0, 0.0], "yaw_deg": 0.0, "road_name": "Default Origin"}


func get_ground_height(x: float, z: float) -> float:
	var cc := get_chunk_coords(Vector3(x, 0.0, z))
	var chunk := load_chunk_data(cc.x, cc.y)
	if chunk.is_empty():
		return 0.0
	var heights: Array = chunk.get("heights", [])
	var res := int(chunk.get("res", terrain_res))
	if heights.size() < res * res:
		return 0.0
	var origin: Array = chunk.get("origin_xz", [cc.x * chunk_size_m, cc.y * chunk_size_m])
	var u := clampf((x - float(origin[0])) / chunk_size_m, 0.0, 0.9999) * float(res - 1)
	var v := clampf((z - float(origin[1])) / chunk_size_m, 0.0, 0.9999) * float(res - 1)
	var i0 := int(floor(u))
	var j0 := int(floor(v))
	var i1 := mini(i0 + 1, res - 1)
	var j1 := mini(j0 + 1, res - 1)
	var fu := u - float(i0)
	var fv := v - float(j0)
	var h00 := float(heights[j0 * res + i0])
	var h10 := float(heights[j0 * res + i1])
	var h01 := float(heights[j1 * res + i0])
	var h11 := float(heights[j1 * res + i1])
	return lerpf(lerpf(h00, h10, fu), lerpf(h01, h11, fu), fv)


## The height you stand at: on the road or footpath if there is one, otherwise on the hill as it is
## shaped around the roads. get_ground_height gives the hill before any road was cut into it.
func get_surface_height(x: float, z: float) -> float:
	var cc := get_chunk_coords(Vector3(x, 0.0, z))
	if not _road_segments.has(cc):
		if _road_segments.size() >= 16:
			_road_segments.clear()
		_road_segments[cc] = collect_road_segments_for_chunk(cc.x, cc.y)
	var deck := -INF
	for seg in _road_segments[cc]:
		var half_w: float = seg["half_w"]
		if x < seg["min_x"] - half_w or x > seg["max_x"] + half_w or z < seg["min_z"] - half_w or z > seg["max_z"] + half_w:
			continue
		var t := clampf(((x - seg["ax"]) * seg["dx"] + (z - seg["az"]) * seg["dz"]) / seg["lsq"], 0.0, 1.0)
		if Vector2(x - seg["ax"] - seg["dx"] * t, z - seg["az"] - seg["dz"] * t).length() <= half_w:
			deck = maxf(deck, lerpf(seg["ay"], seg["by"], t) + (0.34 if seg["drivable"] else 0.14))
	if deck > -INF:
		return deck
	return TerrainBuilder.grade_height_for_roads(x, z, get_ground_height(x, z), _road_segments[cc]).x


func get_nearest_road_point(world_pos: Vector3, drivable_only: bool = true) -> Dictionary:
	var cc := get_chunk_coords(world_pos)
	var best := {"found": false, "pos": world_pos, "yaw_deg": 0.0, "road_name": "Darjeeling Road", "dist": 1e9}
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var chunk := load_chunk_data(cc.x + dx, cc.y + dz)
			if chunk.is_empty():
				continue
			for r in chunk.get("roads", []):
				if drivable_only and not bool(r.get("drivable", false)):
					continue
				var pts: Array = r.get("points", [])
				for i in range(pts.size()):
					var p: Array = pts[i]
					var pv := Vector3(float(p[0]), float(p[1]), float(p[2]))
					var d := Vector2(pv.x - world_pos.x, pv.z - world_pos.z).length()
					if d < float(best["dist"]):
						var yaw := 0.0
						if i < pts.size() - 1:
							var pn: Array = pts[i + 1]
							yaw = rad_to_deg(atan2(-(float(pn[0]) - pv.x), -(float(pn[2]) - pv.z)))
						elif i > 0:
							var pp: Array = pts[i - 1]
							yaw = rad_to_deg(atan2(-(pv.x - float(pp[0])), -(pv.z - float(pp[2]))))
						best = {
							"found": true,
							"pos": pv,
							"yaw_deg": yaw,
							"road_name": String(r.get("name", "")) if String(r.get("name", "")) != "" else String(r.get("highway", "Road")).capitalize(),
							"category": String(r.get("category", "secondary")),
							"dist": d,
						}
	return best


func get_nearest_graph_node(world_pos: Vector3) -> String:
	var nodes: Dictionary = road_graph.get("nodes", {})
	var best_id := ""
	var best_d := 1e12
	var main_ids: Array = road_graph.get("main_component_node_ids", [])
	var search_keys: Array = main_ids if main_ids.size() > 0 else nodes.keys()
	for nid in search_keys:
		if not nodes.has(nid):
			continue
		var p: Array = nodes[nid]
		var d := Vector2(float(p[0]) - world_pos.x, float(p[2]) - world_pos.z).length_squared()
		if d < best_d:
			best_d = d
			best_id = String(nid)
	return best_id


func world_to_elevation_m(local_y: float) -> float:
	var orig: Dictionary = manifest.get("origin", {})
	return float(orig.get("elevation_m", 2042.0)) + local_y


func world_to_wgs84_approx(local_pos: Vector3) -> Vector2:
	var orig: Dictionary = manifest.get("origin", {})
	var lat0 := float(orig.get("lat", 27.037755))
	var lon0 := float(orig.get("lon", 88.263176))
	var m_per_lat := 110800.0
	var m_per_lon := 111320.0 * cos(deg_to_rad(lat0))
	return Vector2(lat0 - local_pos.z / m_per_lat, lon0 + local_pos.x / m_per_lon)


func collect_road_segments_for_chunk(cx: int, cz: int, margin_m: float = 28.0) -> Array:
	## Collects road polyline segments from chunk (cx, cz) and its 8 neighbors so
	## cut-and-fill terrain grading agrees identically along every chunk border.
	var x0 := cx * chunk_size_m - margin_m
	var z0 := cz * chunk_size_m - margin_m
	var x1 := (cx + 1) * chunk_size_m + margin_m
	var z1 := (cz + 1) * chunk_size_m + margin_m
	var segs: Array = []
	var seen_roads: Dictionary = {}

	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var chunk := load_chunk_data(cx + dx, cz + dz)
			if chunk.is_empty():
				continue
			for r in chunk.get("roads", []):
				var rid := String(r.get("id", ""))
				if rid != "" and seen_roads.has(rid):
					continue
				if rid != "":
					seen_roads[rid] = true
				var pts: Array = r.get("points", [])
				if pts.size() < 2:
					continue
				var drivable := bool(r.get("drivable", false))
				var category := String(r.get("category", "secondary"))
				var half_w := maxf(0.9, float(r.get("width_m", 4.5)) * 0.5)
				var is_main := category == "main" or category == "secondary"
				var shoulder_w := (0.85 if is_main else 0.50) if drivable else 0.25
				for i in range(pts.size() - 1):
					var pa: Array = pts[i]
					var pb: Array = pts[i + 1]
					var ax := float(pa[0]); var ay := float(pa[1]); var az := float(pa[2])
					var bx := float(pb[0]); var by := float(pb[1]); var bz := float(pb[2])
					var min_x := minf(ax, bx); var max_x := maxf(ax, bx)
					var min_z := minf(az, bz); var max_z := maxf(az, bz)
					if max_x < x0 or min_x > x1 or max_z < z0 or min_z > z1:
						continue
					var sdx := bx - ax
					var sdz := bz - az
					var lsq := sdx * sdx + sdz * sdz
					if lsq < 0.04:
						continue
					segs.append({
						"road_id": rid,
						"ax": ax, "ay": ay, "az": az,
						"bx": bx, "by": by, "bz": bz,
						"dx": sdx, "dz": sdz, "lsq": lsq,
						"min_x": min_x, "max_x": max_x, "min_z": min_z, "max_z": max_z,
						"half_w": half_w,
						"shoulder_w": shoulder_w,
						"drivable": drivable,
						"is_main": is_main,
						"rank": RoadBuilder.rank(r),
					})
	return segs


func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		return parsed
	return {}
