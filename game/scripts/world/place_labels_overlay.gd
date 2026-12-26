class_name PlaceLabelsOverlay
extends Node3D
## Toggleable 3D Place Names overlay showing ALL 325 verified real-world OpenStreetMap
## Darjeeling places (landmarks, stations, schools, temples, viewpoints, parks, hotels, cafes)
## plus named OSM roads, tier-culled by distance so labels stay crisp and legible.

var _labels: Array[Label3D] = []
var _label_tiers: Array[int] = []
var _is_bird_eye: bool = false


func _ready() -> void:
	_build_labels()
	set_labels_visible(GameConfig.place_labels_visible)


func set_labels_visible(vis: bool) -> void:
	visible = vis
	GameConfig.place_labels_visible = vis


func set_bird_eye_scale(bird: bool) -> void:
	_is_bird_eye = bird
	for i in range(_labels.size()):
		var lbl := _labels[i]
		var tier := _label_tiers[i]
		if tier == 1:
			lbl.pixel_size = 0.14 if bird else 0.068
			lbl.visibility_range_end = 4200.0 if bird else 2600.0
		elif tier == 2:
			lbl.pixel_size = 0.10 if bird else 0.052
			lbl.visibility_range_end = 1500.0 if bird else 680.0
		else:
			lbl.pixel_size = 0.072 if bird else 0.042
			lbl.visibility_range_end = 520.0 if bird else 260.0
		lbl.no_depth_test = bird and tier <= 2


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
		_add_label(nm, Vector3(wx, wy, wz), 2, Color(0.80, 0.94, 1.0, 0.95), 42, 0.052, 700.0)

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
				_add_label("%s\n%.0f m" % [nm, elev], Vector3(wx, wy, wz), 1, Color(1.0, 0.88, 0.36, 1.0), 58, 0.068, 2600.0)
			elif tier == 2:
				_add_label(nm, Vector3(wx, wy, wz), 2, Color(0.62, 0.98, 0.78, 0.96), 44, 0.052, 680.0)
			else:
				_add_label(nm, Vector3(wx, wy, wz), 3, Color(1.0, 0.96, 0.88, 0.86), 34, 0.042, 260.0)
	else:
		for lm in WorldDatabase.landmarks:
			var lp: Array = lm.get("local_pos", [0.0, 0.0, 0.0])
			var nm := String(lm.get("name", ""))
			var elev := float(lm.get("elevation_m", 0.0))
			_add_label("%s\n%.0f m" % [nm, elev], Vector3(float(lp[0]), float(lp[1]) + 28.0, float(lp[2])), 1, Color(1.0, 0.88, 0.36, 1.0), 56, 0.068, 2600.0)


func _add_label(txt: String, pos: Vector3, tier: int, col: Color, fsize: int, psize: float, vis_end: float) -> void:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.position = pos
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = fsize
	lbl.outline_size = 12 if tier == 1 else (9 if tier == 2 else 7)
	lbl.outline_modulate = Color(0.04, 0.05, 0.08, 0.92)
	lbl.pixel_size = psize
	lbl.modulate = col
	lbl.visibility_range_end = vis_end
	lbl.visibility_range_end_margin = vis_end * 0.15
	add_child(lbl)
	_labels.append(lbl)
	_label_tiers.append(tier)
