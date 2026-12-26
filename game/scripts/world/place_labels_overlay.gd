class_name PlaceLabelsOverlay
extends Node3D
## Toggleable 3D Place Names overlay showing ALL 325 verified real-world OpenStreetMap
## Darjeeling places (landmarks, stations, schools, temples, viewpoints, parks, hotels, cafes)
## plus named OSM roads. Every floating name in the town keeps the same readable size, and only
## the nearest ones that fit on the screen without touching each other are shown.

const GROUP := "floating_names"
const RANGE_M := {1: 700.0, 2: 260.0, 3: 110.0}  # Tier 1 is a landmark, 3 a shop
const BIRD_RANGE_M := {1: 4200.0, 2: 1300.0, 3: 480.0}
const MAX_SHOWN := 7
const MAX_SHOWN_BIRD := 20
const FONT_PX := 40
const TOP_CLEAR := 0.24  # Share of the screen kept free for the card at the top
const UPDATE_SEC := 0.25

var _labels: Array[Label3D] = []
var _is_bird_eye: bool = false
var _wait: float = 0.0


func _ready() -> void:
	_build_labels()
	set_labels_visible(GameConfig.place_labels_visible)


func set_labels_visible(vis: bool) -> void:
	visible = vis
	GameConfig.place_labels_visible = vis


func set_bird_eye_scale(bird: bool) -> void:
	_is_bird_eye = bird
	_wait = 0.0


func get_label_count() -> int:
	return _labels.size()


func _build_labels() -> void:
	# 1. All named real OSM Darjeeling roads
	var seen_roads: Dictionary = {}
	for r in WorldDatabase.minimap_roads:
		var nm := String(r.get("name", "")).strip_edges()
		if nm.length() < 3 or seen_roads.has(nm):
			continue
		var pts: Array = r.get("pts", [])
		if pts.size() < 2:
			continue
		var mid: Array = pts[pts.size() / 2]
		var wx := float(mid[0])
		var wz := float(mid[1])
		var wy := WorldDatabase.get_ground_height(wx, wz) + 20.0
		seen_roads[nm] = true
		_add_label(nm, Vector3(wx, wy, wz), 2, Color(0.80, 0.94, 1.0, 0.95))

	# 2. All 325 real OSM Darjeeling places (Tier 1 landmarks, Tier 2 civic/cultural, Tier 3 hotels/cafes/shops)
	if not WorldDatabase.places.is_empty():
		for pl in WorldDatabase.places:
			var nm := String(pl.get("name", "")).strip_edges()
			if nm == "":
				continue
			var tier := int(pl.get("tier", 3))
			var wx := float(pl.get("x", 0.0))
			var wz := float(pl.get("z", 0.0))
			var wy := WorldDatabase.get_ground_height(wx, wz) + (29.0 if tier == 1 else (18.0 if tier == 2 else 11.5))
			if tier == 1:
				var elev := float(pl.get("elev_m", WorldDatabase.world_to_elevation_m(wy - 29.0)))
				_add_label("%s\n%.0f m" % [nm, elev], Vector3(wx, wy, wz), 1, Color(1.0, 0.88, 0.36, 1.0))
			elif tier == 2:
				_add_label(nm, Vector3(wx, wy, wz), 2, Color(0.62, 0.98, 0.78, 0.96))
			else:
				_add_label(nm, Vector3(wx, wy, wz), 3, Color(1.0, 0.96, 0.88, 0.86))
	else:
		for lm in WorldDatabase.landmarks:
			var lp: Array = lm.get("local_pos", [0.0, 0.0, 0.0])
			var nm := String(lm.get("name", ""))
			var elev := float(lm.get("elevation_m", 0.0))
			_add_label("%s\n%.0f m" % [nm, elev], Vector3(float(lp[0]), float(lp[1]) + 28.0, float(lp[2])), 1, Color(1.0, 0.88, 0.36, 1.0))


func _add_label(txt: String, pos: Vector3, tier: int, col: Color) -> void:
	var lbl := make_name(txt, pos, tier, col)
	add_child(lbl)
	_labels.append(lbl)


## A floating name that this overlay shows or hides. Any part of the town can make one.
static func make_name(txt: String, pos: Vector3, tier: int, col: Color) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.position = pos
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.fixed_size = true
	lbl.no_depth_test = true
	lbl.font_size = FONT_PX
	lbl.outline_size = 12
	lbl.outline_modulate = Color(0.04, 0.05, 0.08, 0.92)
	lbl.pixel_size = (0.0013 if GameConfig.is_phone else 0.0008) * [1.0, 0.88, 0.78][tier - 1]
	lbl.modulate = col
	lbl.visible = false
	lbl.set_meta("tier", tier)
	lbl.add_to_group(GROUP)
	return lbl


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = UPDATE_SEC
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_choose_names(cam)


func _choose_names(cam: Camera3D) -> void:
	var ranges := BIRD_RANGE_M if _is_bird_eye else RANGE_M
	var view := get_viewport().get_visible_rect().size
	var found: Array = []
	for lbl: Label3D in get_tree().get_nodes_in_group(GROUP):
		var tier := int(lbl.get_meta("tier"))
		var at := lbl.global_position
		var share := cam.global_position.distance_to(at) / float(ranges[tier])
		if share < 1.0 and not cam.is_position_behind(at) and (lbl.get_parent() != self or visible):
			found.append([share + (tier - 1) * 0.15, lbl, cam.unproject_position(at)])
		else:
			lbl.visible = false
	found.sort_custom(func(a, b): return a[0] < b[0])

	var taken: Array[Rect2] = []
	var names: Dictionary = {}
	# How many screen pixels one pixel of the text covers
	var zoom := view.y / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
	var limit := MAX_SHOWN_BIRD if _is_bird_eye else MAX_SHOWN
	for entry in found:
		var lbl: Label3D = entry[1]
		lbl.visible = false
		var first := lbl.text.get_slice("\n", 0)
		if taken.size() >= limit or names.has(first):
			continue
		var box := ThemeDB.fallback_font.get_multiline_string_size(lbl.text, HORIZONTAL_ALIGNMENT_CENTER, -1, lbl.font_size) * lbl.pixel_size * zoom
		var rect := Rect2(entry[2] - box * 0.5, box).grow(6.0)
		if rect.position.x < 0.0 or rect.end.x > view.x or rect.end.y > view.y or rect.position.y < view.y * TOP_CLEAR:
			continue
		if taken.any(func(r: Rect2): return r.intersects(rect)) or _is_hidden(cam, lbl.global_position):
			continue
		lbl.visible = true
		names[first] = true
		taken.append(rect)


## True when a hill or a building stands in front of the name.
func _is_hidden(cam: Camera3D, at: Vector3) -> bool:
	if _is_bird_eye:
		return false
	var ray := PhysicsRayQueryParameters3D.create(cam.global_position, at)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
