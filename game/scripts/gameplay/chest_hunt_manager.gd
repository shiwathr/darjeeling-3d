class_name ChestHuntManager
extends Node3D
## Renders shared golden Treasure Chests across Darjeeling and other live Google-signed-in
## players as their chosen 3D Characters (Car / Man / Dog / Cat / Eagle).

signal chest_found(chest_name: String, points: int)

var _chest_nodes: Dictionary = {}
var _peer_nodes: Dictionary = {}
var _active_node: Node3D
var _avatar_label: String = "Car"
var _spin_t: float = 0.0

var _wood_mat: StandardMaterial3D
var _gold_mat: StandardMaterial3D
var _beam_mat: StandardMaterial3D
var _found_mat: StandardMaterial3D


func _ready() -> void:
	_wood_mat = StandardMaterial3D.new()
	_wood_mat.albedo_color = Color(0.46, 0.26, 0.12)
	_wood_mat.roughness = 0.72

	_gold_mat = StandardMaterial3D.new()
	_gold_mat.albedo_color = Color(0.98, 0.80, 0.18)
	_gold_mat.metallic = 0.90
	_gold_mat.roughness = 0.20
	_gold_mat.emission_enabled = true
	_gold_mat.emission = Color(1.0, 0.76, 0.14)
	_gold_mat.emission_energy_multiplier = 0.85

	_beam_mat = StandardMaterial3D.new()
	_beam_mat.albedo_color = Color(1.0, 0.84, 0.28, 0.26)
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.emission_enabled = true
	_beam_mat.emission = Color(1.0, 0.82, 0.20)
	_beam_mat.emission_energy_multiplier = 1.6
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_found_mat = StandardMaterial3D.new()
	_found_mat.albedo_color = Color(0.28, 0.82, 0.44, 0.55)
	_found_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	OnlineManager.world_synced.connect(_sync_visuals)
	OnlineManager.chest_claimed.connect(_on_chest_claimed)
	_sync_visuals()


func setup(player_node: Node3D, avatar_label: String = "Car") -> void:
	_active_node = player_node
	_avatar_label = avatar_label
	_sync_visuals()


func set_active_player(player_node: Node3D, avatar_label: String) -> void:
	_active_node = player_node
	_avatar_label = avatar_label


func get_chest_count() -> int:
	return _chest_nodes.size()


func _process(delta: float) -> void:
	_spin_t += delta
	# Positions arrive every couple of seconds; glide between them
	for peer: Node3D in _peer_nodes.values():
		peer.position = peer.position.lerp(peer.get_meta("goal"), minf(1.0, delta * 1.5))
		peer.rotation.y = lerp_angle(peer.rotation.y, peer.get_meta("yaw"), minf(1.0, delta * 3.0))
	if _active_node == null:
		return

	var pos := _active_node.global_position
	var yaw := rad_to_deg(_active_node.global_rotation.y)
	OnlineManager.sync_local_player(delta, pos, yaw, _avatar_label)

	# Animate unclaimed chests & check proximity pickup (tighter than server rule: ±16m XZ, ±10m Y)
	for chest in OnlineManager.active_chests:
		var cid := String(chest.get("id", ""))
		var node: Node3D = _chest_nodes.get(cid)
		if node != null:
			var beam := node.get_node_or_null("SparkleBeam") as Node3D
			var found := OnlineManager.has_found_chest(cid)
			if beam != null:
				beam.visible = not found
			var lid := node.get_node_or_null("Lid") as Node3D
			if lid != null:
				lid.rotation.x = -1.1 if found else 0.0
			node.rotation.y = sin(_spin_t * 1.1 + float(cid.hash() % 10)) * 0.16

		if not OnlineManager.has_found_chest(cid):
			var dx := absf(pos.x - float(chest.get("x", 0.0)))
			var dy := absf(pos.y - float(chest.get("y", 0.0)))
			var dz := absf(pos.z - float(chest.get("z", 0.0)))
			if dx <= 16.0 and dy <= 10.0 and dz <= 16.0:
				OnlineManager.claim_chest(chest, _avatar_label, pos, yaw)


func _on_chest_claimed(chest_name: String, points: int) -> void:
	GameConfig.trigger_rumble(0.45, 0.72, 0.24)
	emit_signal("chest_found", chest_name, points)


func _sync_visuals() -> void:
	# 1. Sync Treasure Chest meshes
	var keep_chests: Dictionary = {}
	for chest in OnlineManager.active_chests:
		var cid := String(chest.get("id", ""))
		keep_chests[cid] = true
		if not _chest_nodes.has(cid):
			var cn := _build_chest_mesh(chest)
			add_child(cn)
			_chest_nodes[cid] = cn
		var node: Node3D = _chest_nodes[cid]
		node.position = Vector3(float(chest["x"]), float(chest["y"]), float(chest["z"]))
	for old_id in _chest_nodes.keys():
		if not keep_chests.has(old_id):
			(_chest_nodes[old_id] as Node).queue_free()
			_chest_nodes.erase(old_id)

	# 2. Sync Other Online Players as their selected 3D Characters
	var keep_peers: Dictionary = {}
	for p in OnlineManager.online_players:
		var puid := String(p.get("uid", ""))
		if puid == "" or puid == OnlineManager.uid:
			continue
		keep_peers[puid] = true
		var av := String(p.get("avatarType", "car"))
		if not _peer_nodes.has(puid) or String(_peer_nodes[puid].get_meta("av", "")) != av:
			if _peer_nodes.has(puid):
				(_peer_nodes[puid] as Node).queue_free()
			var pn := _build_peer_mesh(String(p.get("displayName", "Explorer")), av)
			pn.set_meta("av", av)
			add_child(pn)
			_peer_nodes[puid] = pn
		var peer: Node3D = _peer_nodes[puid]
		var goal := Vector3(float(p.get("x", 0.0)), float(p.get("y", 0.0)), float(p.get("z", 0.0)))
		if not peer.has_meta("goal") or peer.position.distance_to(goal) > 150.0:
			peer.position = goal
		peer.set_meta("goal", goal)
		peer.set_meta("yaw", deg_to_rad(float(p.get("yaw", 0.0))))
	for old_uid in _peer_nodes.keys():
		if not keep_peers.has(old_uid):
			(_peer_nodes[old_uid] as Node).queue_free()
			_peer_nodes.erase(old_uid)


func _build_chest_mesh(chest: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Chest_%s" % String(chest.get("id", "c"))

	# Wooden base + gold bands
	_box(root, Vector3(1.55, 0.78, 1.05), Vector3(0.0, 0.39, 0.0), _wood_mat)
	for gx in [-0.52, 0.52]:
		_box(root, Vector3(0.14, 0.82, 1.09), Vector3(gx, 0.40, 0.0), _gold_mat)
	_box(root, Vector3(0.28, 0.28, 0.14), Vector3(0.0, 0.62, 0.54), _gold_mat)

	# Hinged lid
	var lid := Node3D.new(); lid.name = "Lid"; lid.position = Vector3(0.0, 0.78, -0.52)
	_box(lid, Vector3(1.58, 0.38, 1.08), Vector3(0.0, 0.19, 0.52), _gold_mat)
	root.add_child(lid)

	# Sky-reaching golden treasure beacon beam
	var beam := MeshInstance3D.new(); beam.name = "SparkleBeam"
	var cm := CylinderMesh.new(); cm.top_radius = 0.25; cm.bottom_radius = 0.72; cm.height = 46.0
	beam.mesh = cm
	beam.position = Vector3(0.0, 23.5, 0.0)
	beam.material_override = _beam_mat
	root.add_child(beam)

	var lbl := Label3D.new()
	lbl.text = "CHEST: %s\n(%d pts)" % [String(chest.get("name", "Chest")), int(chest.get("rewardPoints", 100))]
	lbl.position = Vector3(0.0, 2.5, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 42
	lbl.outline_size = 10
	lbl.pixel_size = 0.04
	lbl.modulate = Color(1.0, 0.90, 0.32)
	root.add_child(lbl)
	return root


func _build_peer_mesh(pname: String, av: String) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	match av:
		"car":
			mat.albedo_color = Color(0.20, 0.56, 0.92)
			_box(root, Vector3(1.5, 0.7, 3.5), Vector3(0, 0.6, 0), mat)
			_box(root, Vector3(1.3, 0.6, 2.0), Vector3(0, 1.2, -0.2), mat)
		"dog":
			mat.albedo_color = Color(0.76, 0.50, 0.24)
			_box(root, Vector3(0.42, 0.38, 0.85), Vector3(0, 0.45, 0), mat)
		"cat":
			mat.albedo_color = Color(0.92, 0.58, 0.22)
			_box(root, Vector3(0.28, 0.26, 0.58), Vector3(0, 0.30, 0), mat)
		"eagle":
			mat.albedo_color = Color(0.32, 0.20, 0.12)
			_box(root, Vector3(2.4, 0.12, 0.55), Vector3(0, 0.3, 0), mat)
		_:
			mat.albedo_color = Color(0.22, 0.72, 0.56)
			_box(root, Vector3(0.46, 1.1, 0.30), Vector3(0, 0.75, 0), mat)
			_box(root, Vector3(0.28, 0.28, 0.28), Vector3(0, 1.48, 0), mat)

	var lbl := Label3D.new()
	lbl.text = "%s (%s)" % [pname, av.capitalize()]
	lbl.position = Vector3(0.0, 2.4, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 38
	lbl.outline_size = 8
	lbl.pixel_size = 0.036
	lbl.modulate = Color(0.56, 0.96, 1.0)
	root.add_child(lbl)
	return root


func _box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.position = pos; mi.material_override = mat
	parent.add_child(mi)
