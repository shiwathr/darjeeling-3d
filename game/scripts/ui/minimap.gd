class_name MinimapControl
extends Control
## Real geographic minimap rendering Darjeeling's actual OSM road network,
## all 325 real OSM place names (decluttered cleanly by priority tier),
## road labels, player position & heading arrow, A* route polyline, and zoom controls.

var player_pos: Vector3 = Vector3.ZERO
var player_yaw_rad: float = 0.0
var zoom_m: float = 420.0  # visible half-extent in meters
var route_points: PackedVector2Array = PackedVector2Array()
var destination_xz: Vector2 = Vector2.ZERO
var has_destination: bool = false
var police_positions: Array = []
var own_car_pos: Vector3 = Vector3.INF
var zombie_points: Array = []
var zombie_zone_xz: Vector2 = Vector2.ZERO
var zombie_zone_active: bool = false

## The large map that opens over the whole screen. It is dragged and zoomed instead of following the player.
var full: bool = false
var look_at_xz: Vector2 = Vector2.ZERO
var _fingers: Dictionary = {}
static var _bounds: Rect2  # Around every road


func _ready() -> void:
	if not full:
		custom_minimum_size = Vector2(212, 212)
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


func set_zombie_radar(pts: Array, zone_pt: Vector2, act: bool) -> void:
	zombie_points = pts
	zombie_zone_xz = zone_pt
	zombie_zone_active = act
	queue_redraw()


func zoom_in() -> void:
	zoom_m = maxf(140.0, zoom_m * 0.72)
	queue_redraw()


func zoom_out() -> void:
	zoom_m = minf(3600.0 if full else 1900.0, zoom_m * 1.38)
	queue_redraw()


## Copies what the corner map knows and centres on the player.
func open_from(small: MinimapControl) -> void:
	for key in ["player_pos", "player_yaw_rad", "route_points", "destination_xz", "has_destination", "police_positions", "own_car_pos"]:
		set(key, small.get(key))
	_fingers.clear()
	zoom_m = 700.0
	show_player()


func show_player() -> void:
	look_at_xz = Vector2(player_pos.x, player_pos.z)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not full:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_fingers[event.index] = event.position
		else:
			_fingers.erase(event.index)
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		if _fingers.size() == 1:
			_drag(event.relative)
		elif _fingers.size() == 2:
			var ids := _fingers.keys()
			var before: float = _fingers[ids[0]].distance_to(_fingers[ids[1]])
			_fingers[event.index] = event.position
			var after: float = _fingers[ids[0]].distance_to(_fingers[ids[1]])
			zoom_m = clampf(zoom_m * before / maxf(after, 1.0), 140.0, 3600.0)
			queue_redraw()
		_fingers[event.index] = event.position
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag(event.relative)
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_in()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_out()


func _drag(by: Vector2) -> void:
	if _bounds.size == Vector2.ZERO:
		for rd in WorldDatabase.minimap_roads:
			for p in rd.get("pts", []):
				var at := Vector2(float(p[0]), float(p[1]))
				_bounds = Rect2(at, Vector2.ONE) if _bounds.size == Vector2.ZERO else _bounds.expand(at)
	look_at_xz = (look_at_xz - by * zoom_m / (minf(size.x, size.y) * 0.5)).clamp(_bounds.position, _bounds.end)
	queue_redraw()


func _world_to_map(wx: float, wz: float, center: Vector2, scale: float) -> Vector2:
	var mid := look_at_xz if full else Vector2(player_pos.x, player_pos.z)
	return center + Vector2((wx - mid.x) * scale, (wz - mid.y) * scale)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.05, 0.09, 0.12, 1.0 if full else 0.90), true)
	draw_rect(r, Color(0.86, 0.72, 0.36, 0.90), false, 2.0)

	var center := size * 0.5
	var scale := (minf(size.x, size.y) * 0.5) / zoom_m
	var px := look_at_xz.x if full else player_pos.x
	var pz := look_at_xz.y if full else player_pos.z
	var reach_x := zoom_m * 1.4 * maxf(1.0, size.x / size.y)
	var me := _world_to_map(player_pos.x, player_pos.z, center, scale)
	var font := ThemeDB.fallback_font
	var text_px := (16 if full else 13) if GameConfig.is_phone else (15 if full else 11)

	# 1. Draw real Darjeeling OSM road segments
	var labeled_roads: Array = []
	var seen_road_lbl: Dictionary = {}
	for rd in WorldDatabase.minimap_roads:
		var pts: Array = rd.get("pts", [])
		if pts.size() < 2:
			continue
		var cat := String(rd.get("cat", "residential"))
		var col := Color(0.32, 0.39, 0.44, 0.70)
		var width := 1.2
		if cat == "main":
			col = Color(0.98, 0.80, 0.34, 0.98)
			width = 2.8
		elif cat == "secondary":
			col = Color(0.86, 0.90, 0.94, 0.92)
			width = 2.1
		elif cat == "pedestrian_only":
			col = Color(0.45, 0.62, 0.48, 0.56)
			width = 1.0

		var line := PackedVector2Array()
		var any_near := false
		for p in pts:
			var wx := float(p[0])
			var wz := float(p[1])
			if absf(wx - px) < reach_x and absf(wz - pz) < zoom_m * 1.4:
				any_near = true
			line.append(_world_to_map(wx, wz, center, scale))
		if any_near and line.size() >= 2:
			draw_polyline(line, col, width, false)
			var rname := String(rd.get("name", "")).strip_edges()
			if rname.length() >= 4 and (cat == "main" or cat == "secondary") and not seen_road_lbl.has(rname):
				var mp := line[line.size() / 2]
				if r.grow(-18.0).has_point(mp):
					seen_road_lbl[rname] = true
					labeled_roads.append({"name": rname, "pos": mp})

	# 2. Draw A* route guidance polyline
	if has_destination and route_points.size() >= 2:
		var rline := PackedVector2Array()
		for wp in route_points:
			rline.append(_world_to_map(wp.x, wp.y, center, scale))
		draw_polyline(rline, Color(0.20, 0.98, 0.52, 0.98), 3.2, false)

	# 3. Draw real OSM place markers & decluttered place names (priority: Tier 1 > Tier 2 > Roads > Tier 3)
	var used_boxes: Array[Rect2] = [Rect2(me - Vector2(12, 12), Vector2(24, 24))]  # Keep the player arrow clear
	var place_src: Array = WorldDatabase.places if not WorldDatabase.places.is_empty() else WorldDatabase.landmarks
	for pl in place_src:
		var tier := int(pl.get("tier", 1))
		if tier == 3 and zoom_m > 520.0:
			continue
		var wx := float(pl.get("x", pl["local_pos"][0] if pl.has("local_pos") else 0.0))
		var wz := float(pl.get("z", pl["local_pos"][2] if pl.has("local_pos") else 0.0))
		var mp := _world_to_map(wx, wz, center, scale)
		if not r.grow(-4.0).has_point(mp):
			continue
		var dot_col := Color(1.0, 0.80, 0.24, 0.98) if tier == 1 else (Color(0.45, 0.96, 0.72, 0.92) if tier == 2 else Color(0.95, 0.62, 0.42, 0.76))
		var dot_r := 3.4 if tier == 1 else (2.4 if tier == 2 else 1.7)
		draw_circle(mp, dot_r, dot_col)

		if tier == 3 and zoom_m > 280.0 or tier == 2 and zoom_m > (1300.0 if full else 600.0):
			continue
		var lbl_txt := String(pl.get("name", "")).strip_edges()
		if lbl_txt == "":
			continue
		var text_w := font.get_string_size(lbl_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, text_px).x
		var side := 6.0 if mp.x + text_w + 10.0 < size.x else -6.0 - text_w  # On the left when the right has no room
		var box := Rect2(mp + Vector2(side, -text_px * 0.6), Vector2(text_w, text_px * 1.25))
		if box.position.x < 4.0:
			continue
		if box.position.x + box.size.x > size.x - 4.0 or box.position.y < 14.0 or box.position.y + box.size.y > size.y - 4.0:
			continue
		var overlaps := false
		for ub in used_boxes:
			if ub.intersects(box):
				overlaps = true
				break
		if not overlaps and used_boxes.size() < (45 if full else 5):
			used_boxes.append(box)
			_draw_name(font, Vector2(box.position.x, mp.y + text_px * 0.35), lbl_txt, text_px, Color(1.0, 0.94, 0.68) if tier == 1 else (Color(0.76, 1.0, 0.88) if tier == 2 else Color(0.94, 0.88, 0.82)))

	# Draw decluttered major road names on minimap
	for rl in labeled_roads:
		if used_boxes.size() >= (60 if full else 7):
			break
		var rtxt := String(rl["name"])
		var rpos: Vector2 = rl["pos"]
		var road_w := font.get_string_size(rtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, text_px).x
		var rbox := Rect2(rpos + Vector2(-road_w * 0.5, -text_px * 0.6), Vector2(road_w, text_px * 1.25))
		if rbox.position.x < 4.0 or rbox.position.x + rbox.size.x > size.x - 4.0 or rbox.position.y < 14.0 or rbox.position.y > size.y - 12.0:
			continue
		var ov := false
		for ub in used_boxes:
			if ub.intersects(rbox):
				ov = true
				break
		if not ov:
			used_boxes.append(rbox)
			_draw_name(font, Vector2(rbox.position.x, rpos.y + text_px * 0.35), rtxt, text_px, Color(0.70, 0.88, 1.0, 0.92))

	# Places to go into: H for a hotel, C for a cafe, S for a shop
	for place in WorldDatabase.doors:
		var at := _world_to_map(float(place["door"][0]), float(place["door"][2]), center, scale)
		if zoom_m > 900.0 or not r.grow(-10.0).has_point(at):
			continue
		var kind := String(place["kind"])
		draw_rect(Rect2(at - Vector2(7, 7), Vector2(14, 14)), {"hotel": Color(0.62, 0.20, 0.20), "cafe": Color(0.16, 0.48, 0.28), "shop": Color(0.20, 0.36, 0.66)}[kind])
		draw_string(font, at + Vector2(-7, 4.5), kind[0].to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 14, 12, Color.WHITE)

	# 4. Destination marker
	if has_destination:
		var dp := _world_to_map(destination_xz.x, destination_xz.y, center, scale)
		dp.x = clampf(dp.x, 8.0, size.x - 8.0)
		dp.y = clampf(dp.y, 8.0, size.y - 8.0)
		draw_circle(dp, 5.5, Color(0.18, 0.96, 0.48, 1.0))

	if own_car_pos != Vector3.INF:
		draw_rect(Rect2(_world_to_map(own_car_pos.x, own_car_pos.z, center, scale) - Vector2(4, 4), Vector2(8, 8)), Color(0.35, 0.65, 1.0))
	for at in police_positions:
		draw_circle(_world_to_map(at.x, at.z, center, scale), 4.5, Color(1.0, 0.2, 0.2))
	if zombie_zone_active:
		var zp := _world_to_map(zombie_zone_xz.x, zombie_zone_xz.y, center, scale)
		draw_arc(zp, clampf(11.5 * scale, 7.0, 26.0), 0.0, TAU, 28, Color(0.24, 0.90, 1.0, 0.85), 2.0)
		var zc := Vector2(clampf(zp.x, 8.0, size.x - 8.0), clampf(zp.y, 8.0, size.y - 8.0))
		draw_circle(zc, 4.0, Color(0.24, 0.90, 1.0, 0.95))
	for zt in zombie_points:
		var zmp := _world_to_map(float(zt.x), float(zt.y), center, scale)
		zmp.x = clampf(zmp.x, 6.0, size.x - 6.0)
		zmp.y = clampf(zmp.y, 6.0, size.y - 6.0)
		draw_circle(zmp, 4.0, Color(0.98, 0.20, 0.22, 0.95))

	# 5. Player direction arrow
	var dir := Vector2(sin(player_yaw_rad), cos(player_yaw_rad)).normalized()
	var perp := Vector2(-dir.y, dir.x)
	var big := 1.8 if full else 1.0
	var tri := PackedVector2Array([
		me + dir * 9.0 * big,
		me - dir * 6.0 * big + perp * 5.5 * big,
		me - dir * 6.0 * big - perp * 5.5 * big,
	])
	draw_colored_polygon(tri, Color(0.20, 0.78, 1.0, 1.0))

	# 6. Compass N badge & scale readout
	draw_string(font, Vector2(center.x - 4, 13), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.92, 0.56))
	if GameConfig.is_phone and not full:
		draw_rect(Rect2(0, size.y - 26, size.x, 26), Color(0.03, 0.06, 0.09, 0.92))
		draw_string(font, Vector2(0, size.y - 8), "Open map", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Color(1, 0.92, 0.56))
		return
	draw_string(font, Vector2(6, size.y - 5), "%d m" % int(round(zoom_m * 2.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11 if not full else 14, Color(0.84, 0.90, 0.92, 0.82))


func _draw_name(font: Font, at: Vector2, text: String, px: int, color: Color) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(0.02, 0.03, 0.05, 0.95))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
