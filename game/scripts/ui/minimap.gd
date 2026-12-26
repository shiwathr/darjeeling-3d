class_name MinimapControl
extends Control
## Real geographic minimap rendering Darjeeling's actual OSM road network, landmarks,
## player position & heading arrow, A* route polyline, and zoom controls.

var player_pos: Vector3 = Vector3.ZERO
var player_yaw_rad: float = 0.0
var zoom_m: float = 420.0  # visible half-extent in meters
var route_points: PackedVector2Array = PackedVector2Array()
var destination_xz: Vector2 = Vector2.ZERO
var has_destination: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(176, 176)
	clip_contents = true


func update_state(pos: Vector3, yaw_rad: float) -> void:
	player_pos = pos
	player_yaw_rad = yaw_rad
	queue_redraw()


func set_route(points: PackedVector2Array, dest: Vector2, active: bool) -> void:
	route_points = points
	destination_xz = dest
	has_destination = active
	queue_redraw()


func zoom_in() -> void:
	zoom_m = maxf(160.0, zoom_m * 0.72)
	queue_redraw()


func zoom_out() -> void:
	zoom_m = minf(1600.0, zoom_m * 1.38)
	queue_redraw()


func _world_to_map(wx: float, wz: float, center: Vector2, scale: float) -> Vector2:
	return center + Vector2((wx - player_pos.x) * scale, (wz - player_pos.z) * scale)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.06, 0.10, 0.13, 0.88), true)
	draw_rect(r, Color(0.76, 0.64, 0.34, 0.85), false, 2.0)

	var center := size * 0.5
	var scale := (minf(size.x, size.y) * 0.5) / zoom_m
	var px := player_pos.x
	var pz := player_pos.z

	# Draw real Darjeeling OSM road segments
	for rd in WorldDatabase.minimap_roads:
		var pts: Array = rd.get("pts", [])
		if pts.size() < 2:
			continue
		var cat := String(rd.get("cat", "residential"))
		var col := Color(0.32, 0.38, 0.42, 0.65)
		var width := 1.2
		if cat == "main":
			col = Color(0.95, 0.78, 0.36, 0.95)
			width = 2.6
		elif cat == "secondary":
			col = Color(0.84, 0.88, 0.90, 0.88)
			width = 2.0
		elif cat == "pedestrian_only":
			col = Color(0.45, 0.56, 0.46, 0.52)
			width = 1.0

		var line := PackedVector2Array()
		var any_near := false
		for p in pts:
			var wx := float(p[0])
			var wz := float(p[1])
			if absf(wx - px) < zoom_m * 1.4 and absf(wz - pz) < zoom_m * 1.4:
				any_near = true
			line.append(_world_to_map(wx, wz, center, scale))
		if any_near and line.size() >= 2:
			draw_polyline(line, col, width, false)

	# Draw A* route guidance polyline
	if has_destination and route_points.size() >= 2:
		var rline := PackedVector2Array()
		for wp in route_points:
			rline.append(_world_to_map(wp.x, wp.y, center, scale))
		draw_polyline(rline, Color(0.22, 0.95, 0.52, 0.95), 3.0, false)

	# Draw Darjeeling landmark dots
	for lm in WorldDatabase.landmarks:
		var lp: Array = lm.get("local_pos", [0.0, 0.0, 0.0])
		var mp := _world_to_map(float(lp[0]), float(lp[2]), center, scale)
		if r.has_point(mp):
			draw_circle(mp, 3.2, Color(0.98, 0.45, 0.25, 0.92))

	# Destination marker
	if has_destination:
		var dp := _world_to_map(destination_xz.x, destination_xz.y, center, scale)
		dp.x = clampf(dp.x, 8.0, size.x - 8.0)
		dp.y = clampf(dp.y, 8.0, size.y - 8.0)
		draw_circle(dp, 5.5, Color(0.18, 0.96, 0.48, 1.0))

	# Player direction arrow
	var dir := Vector2(sin(player_yaw_rad), cos(player_yaw_rad)).normalized()
	var perp := Vector2(-dir.y, dir.x)
	var tri := PackedVector2Array([
		center + dir * 9.0,
		center - dir * 6.0 + perp * 5.5,
		center - dir * 6.0 - perp * 5.5,
	])
	draw_colored_polygon(tri, Color(0.20, 0.78, 1.0, 1.0))

	# Compass N badge
	draw_string(ThemeDB.fallback_font, Vector2(center.x - 4, 14), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.9, 0.6))
