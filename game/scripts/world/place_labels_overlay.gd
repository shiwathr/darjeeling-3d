class_name PlaceLabelsOverlay
extends Node3D
## Toggleable 3D Place Names overlay showing real OSM landmarks and major Darjeeling road names.
## Scales cleanly when viewed from high-altitude Bird's-Eye view.

var _labels: Array[Label3D] = []
var _is_bird_eye: bool = false


func _ready() -> void:
	_build_labels()
	set_labels_visible(GameConfig.place_labels_visible)


func set_labels_visible(vis: bool) -> void:
	visible = vis
	GameConfig.place_labels_visible = vis


func set_bird_eye_scale(bird: bool) -> void:
	_is_bird_eye = bird
	for lbl in _labels:
		lbl.pixel_size = 0.14 if bird else 0.055
		lbl.no_depth_test = bird


func get_label_count() -> int:
	return _labels.size()


func _build_labels() -> void:
	# 1. Named real OSM roads (deduplicated, major/secondary roads)
	var seen_roads: Dictionary = {}
	for r in WorldDatabase.minimap_roads:
		var nm := String(r.get("name", "")).strip_edges()
		if nm.length() < 4 or seen_roads.has(nm):
			continue
		var cat := String(r.get("cat", ""))
		if cat not in ["main", "secondary", "residential"]:
			continue
		var pts: Array = r.get("pts", [])
		if pts.size() < 2:
			continue
		var mid: Array = pts[pts.size() / 2]
		var wx := float(mid[0])
		var wz := float(mid[1])
		var wy := WorldDatabase.get_ground_height(wx, wz) + 22.0
		seen_roads[nm] = true

		var lbl := Label3D.new()
		lbl.text = nm
		lbl.position = Vector3(wx, wy, wz)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 44
		lbl.outline_size = 10
		lbl.pixel_size = 0.055
		lbl.modulate = Color(0.84, 0.94, 1.0, 0.92)
		lbl.visibility_range_end = 1600.0
		add_child(lbl)
		_labels.append(lbl)
		if seen_roads.size() >= 38:
			break

	# 2. All real OSM Darjeeling landmarks (golden badges)
	for lm in WorldDatabase.landmarks:
		var lp: Array = lm.get("local_pos", [0.0, 0.0, 0.0])
		var lbl := Label3D.new()
		lbl.text = "%s\n%.0f m" % [String(lm.get("name", "")), float(lm.get("elevation_m", 0.0))]
		lbl.position = Vector3(float(lp[0]), float(lp[1]) + 28.0, float(lp[2]))
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 56
		lbl.outline_size = 12
		lbl.pixel_size = 0.068
		lbl.modulate = Color(1.0, 0.88, 0.42, 0.98)
		add_child(lbl)
		_labels.append(lbl)
