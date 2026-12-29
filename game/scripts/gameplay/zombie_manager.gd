class_name ZombieManager
extends Node3D
## Zombie Defense Mode for DARJEELING 3D:
## Find & eliminate waves of zombies attacking real Darjeeling landmarks using your
## Car (ramming + hood cannon), Gun, Khukuri Sword, or Shockwave Blast, and protect the zone!

signal status_updated(wave: int, alive: int, kills: int, zone_name: String, zone_hp: float, weapon_label: String)
signal wave_cleared(wave: int, kills: int, zone_name: String)
signal defense_failed(wave: int, kills: int, zone_name: String)
signal zombie_killed(total_kills: int, method: String)

enum WeaponType {
	GUN = 0,
	SWORD = 1,
	BLAST = 2,
}

const ZONE_IDS := ["darjeeling_station", "chowrasta", "batasia_loop", "peace_pagoda", "ghoom"]
const ZONE_RADIUS_M := 11.5

var active: bool = false
var wave: int = 1
var kills: int = 0
var zone_health: float = 100.0
var zone_name: String = "Darjeeling Railway Station"
var zone_pos: Vector3 = Vector3.ZERO
var current_weapon: int = WeaponType.GUN

var _zombies: Array[Dictionary] = []
var _bullets: Array[Dictionary] = []
var _fx_nodes: Array[Dictionary] = []
var _to_spawn: int = 0
var _spawn_timer: float = 0.0
var _attack_cd: float = 0.0
var _groan_timer: float = 3.0
var _player_node: Node3D
var _zone_ring: MeshInstance3D
var _zone_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_build_zone_ring()


func start_defense(player_node: Node3D, start_wave: int = 1) -> void:
	_player_node = player_node
	active = true
	wave = max(1, start_wave)
	if start_wave <= 1:
		kills = 0
		zone_health = 100.0
	else:
		zone_health = minf(100.0, zone_health + 25.0)
	_clear_entities()
	_pick_zone_for_wave(wave)
	_to_spawn = 5 + wave * 3
	_spawn_timer = 0.4
	_emit_status()


func stop_defense() -> void:
	active = false
	_clear_entities()
	if _zone_ring != null:
		_zone_ring.visible = false


func set_player_node(node: Node3D) -> void:
	_player_node = node


func cycle_weapon() -> int:
	current_weapon = (current_weapon + 1) % 3
	_emit_status()
	return current_weapon


func get_weapon_label() -> String:
	match current_weapon:
		WeaponType.SWORD:
			return "Sword"
		WeaponType.BLAST:
			return "Blast"
		_:
			return "Gun"


func get_alive_count() -> int:
	return _zombies.size() + _to_spawn


func get_zombie_markers() -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for z in _zombies:
		var node := z["node"] as Node3D
		if is_instance_valid(node):
			pts.append(Vector2(node.global_position.x, node.global_position.z))
	return pts


func get_zone_marker() -> Vector2:
	return Vector2(zone_pos.x, zone_pos.z)


func trigger_attack(attacker: Node3D = null) -> bool:
	if not active:
		return false
	var src_node: Node3D = attacker if attacker != null else _player_node
	if src_node == null or _attack_cd > 0.0:
		return false

	var audio := get_node_or_null("/root/AudioManager")
	var fwd: Vector3 = src_node.global_transform.basis.z.normalized()
	var origin: Vector3 = src_node.global_position + Vector3(0.0, 1.2, 0.0)

	# In Car: always fire high-velocity hood cannon / flare
	if src_node is VehicleBody3D or current_weapon == WeaponType.GUN:
		_attack_cd = 0.24
		var dir: Vector3 = _aim_assist_dir(origin, fwd, 42.0, 0.65)
		_spawn_bullet(origin + dir * 1.1, dir * 48.0, 58.0, Color(1.0, 0.88, 0.26))
		if audio != null:
			audio.call("play_sound", "gunshot", -4.0)
		return true

	if current_weapon == WeaponType.SWORD:
		_attack_cd = 0.36
		_spawn_sword_arc(origin + fwd * 1.3, src_node.global_rotation.y)
		if audio != null:
			audio.call("play_sound", "sword", -3.0)
		var hit_any: bool = false
		for i in range(_zombies.size() - 1, -1, -1):
			var z: Dictionary = _zombies[i]
			var zn := z["node"] as Node3D
			if not is_instance_valid(zn):
				continue
			var delta_v: Vector3 = zn.global_position - src_node.global_position
			var flat_d: float = Vector2(delta_v.x, delta_v.z).length()
			if flat_d <= 5.0:
				var to_z := Vector3(delta_v.x, 0.0, delta_v.z).normalized()
				var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
				if flat_d < 1.8 or flat_fwd.dot(to_z) >= 0.25:
					_damage_zombie(i, 120.0, "Sword", to_z * 9.0)
					hit_any = true
		if hit_any:
			GameConfig.trigger_rumble(0.25, 0.4, 0.10)
		return true

	# WeaponType.BLAST (Area shockwave bomb)
	_attack_cd = 1.4
	_spawn_blast_ring(src_node.global_position + Vector3(0.0, 0.4, 0.0), 10.0)
	if audio != null:
		audio.call("play_sound", "blast", -2.0)
	GameConfig.trigger_rumble(0.35, 0.55, 0.16)
	for i in range(_zombies.size() - 1, -1, -1):
		var z: Dictionary = _zombies[i]
		var zn := z["node"] as Node3D
		if not is_instance_valid(zn):
			continue
		var d: float = zn.global_position.distance_to(src_node.global_position)
		if d <= 10.5:
			var push := (zn.global_position - src_node.global_position).normalized() * 11.0
			_damage_zombie(i, 135.0, "Blast", push)
	return true


func _process(delta: float) -> void:
	if not active:
		return
	if _attack_cd > 0.0:
		_attack_cd = maxf(0.0, _attack_cd - delta)

	# Spawn wave zombies
	if _to_spawn > 0:
		_spawn_timer -= delta
		if _spawn_timer <= 0.0 and _zombies.size() < 16:
			_spawn_zombie()
			_to_spawn -= 1
			_spawn_timer = maxf(0.55, 1.5 - float(wave) * 0.12)

	# Periodic zombie groans
	_groan_timer -= delta
	if _groan_timer <= 0.0 and not _zombies.is_empty():
		_groan_timer = _rng.randf_range(4.0, 8.5)
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.call("play_sound", "zombie_groan", -10.0)

	# Update bullets
	for bi in range(_bullets.size() - 1, -1, -1):
		var b: Dictionary = _bullets[bi]
		var bnode := b["node"] as Node3D
		var life: float = float(b["life"]) - delta
		if life <= 0.0 or not is_instance_valid(bnode):
			if is_instance_valid(bnode):
				bnode.queue_free()
			_bullets.remove_at(bi)
			continue
		var vel: Vector3 = b["vel"]
		bnode.global_position += vel * delta
		b["life"] = life
		var hit_idx: int = -1
		for zi in range(_zombies.size()):
			var zn := _zombies[zi]["node"] as Node3D
			if is_instance_valid(zn) and (zn.global_position + Vector3(0.0, 1.0, 0.0)).distance_to(bnode.global_position) <= 1.45:
				hit_idx = zi
				break
		if hit_idx >= 0:
			var dmg: float = float(b["dmg"])
			var push_dir: Vector3 = vel.normalized() * 5.0
			bnode.queue_free()
			_bullets.remove_at(bi)
			_damage_zombie(hit_idx, dmg, "Gun", push_dir)

	# Update transient VFX
	for fi in range(_fx_nodes.size() - 1, -1, -1):
		var fx: Dictionary = _fx_nodes[fi]
		var fn := fx["node"] as Node3D
		var t: float = float(fx["life"]) - delta
		if t <= 0.0 or not is_instance_valid(fn):
			if is_instance_valid(fn):
				fn.queue_free()
			_fx_nodes.remove_at(fi)
		else:
			fx["life"] = t
			if bool(fx.get("expand", false)):
				var sc: float = 1.0 + (1.0 - t / float(fx["max_life"])) * float(fx.get("max_scale", 8.0))
				fn.scale = Vector3(sc, 1.0, sc)

	# Update zombies (movement, car ramming, zone attack)
	var car_speed_kmh: float = 0.0
	var is_car: bool = _player_node is VehicleBody3D
	if is_car:
		car_speed_kmh = (_player_node as VehicleBody3D).linear_velocity.length() * 3.6

	var breach_count: int = 0
	var db := get_node_or_null("/root/WorldDatabase")
	for zi in range(_zombies.size() - 1, -1, -1):
		var z: Dictionary = _zombies[zi]
		var zn := z["node"] as Node3D
		if not is_instance_valid(zn):
			_zombies.remove_at(zi)
			continue

		# Car ramming kill check
		if is_car and car_speed_kmh >= 10.0 and _player_node != null:
			if zn.global_position.distance_to(_player_node.global_position) <= 3.1:
				var knock := (zn.global_position - _player_node.global_position).normalized() * clampf(car_speed_kmh * 0.4, 8.0, 22.0)
				_damage_zombie(zi, 180.0, "Car", knock)
				GameConfig.trigger_rumble(0.35, 0.55, 0.14)
				continue

		# Target player if close, else march into protected zone
		var target_pos: Vector3 = zone_pos
		if _player_node != null and zn.global_position.distance_to(_player_node.global_position) < 16.0:
			target_pos = _player_node.global_position

		var to_t := Vector3(target_pos.x - zn.global_position.x, 0.0, target_pos.z - zn.global_position.z)
		var dist_t := to_t.length()
		if dist_t > 1.2:
			var step_dir := to_t / dist_t
			zn.global_position += step_dir * float(z["speed"]) * delta
			zn.rotation.y = atan2(step_dir.x, step_dir.z)

		# Snap cleanly onto Darjeeling terrain/road elevation
		var gy: float = zn.global_position.y
		if db != null:
			gy = float(db.call("get_ground_height", zn.global_position.x, zn.global_position.z))
		zn.global_position.y = gy

		# Shamble animation
		z["phase"] = float(z["phase"]) + delta * float(z["speed"]) * 2.2
		var body := z["body"] as Node3D
		if body != null:
			body.rotation.z = sin(float(z["phase"])) * 0.08
			body.position.y = absf(sin(float(z["phase"]))) * 0.08

		var dist_zone := Vector2(zn.global_position.x - zone_pos.x, zn.global_position.z - zone_pos.z).length()
		if dist_zone <= ZONE_RADIUS_M:
			breach_count += 1

	# Damage protected zone if zombies are inside perimeter
	if breach_count > 0:
		zone_health = maxf(0.0, zone_health - float(breach_count) * 3.8 * delta)
		if _zone_mat != null:
			_zone_mat.albedo_color = Color(1.0, 0.28, 0.22, 0.85)
			_zone_mat.emission = Color(1.0, 0.24, 0.18)
		if zone_health <= 0.0:
			active = false
			_emit_status()
			emit_signal("defense_failed", wave, kills, zone_name)
			return
	elif _zone_mat != null:
		_zone_mat.albedo_color = Color(0.18, 0.92, 0.84, 0.72)
		_zone_mat.emission = Color(0.14, 0.82, 0.76)

	# Check wave cleared
	if _to_spawn <= 0 and _zombies.is_empty():
		active = false
		_emit_status()
		emit_signal("wave_cleared", wave, kills, zone_name)
		return

	_emit_status()


func _pick_zone_for_wave(w: int) -> void:
	var target_id: String = ZONE_IDS[(w - 1) % ZONE_IDS.size()]
	var db := get_node_or_null("/root/WorldDatabase")
	zone_name = "Darjeeling Railway Station"
	zone_pos = Vector3(-39.6, 2.4, 62.8)
	if db != null:
		var lms: Array = db.get("landmarks")
		for lm in lms:
			if String(lm.get("id", "")) == target_id:
				var p: Array = lm["local_pos"]
				zone_name = String(lm.get("name", zone_name))
				zone_pos = Vector3(float(p[0]), float(p[1]), float(p[2]))
				break
	if _zone_ring != null:
		_zone_ring.global_position = zone_pos + Vector3(0.0, 0.35, 0.0)
		_zone_ring.visible = true


func _spawn_zombie() -> void:
	var ang: float = _rng.randf_range(0.0, TAU)
	var dist: float = _rng.randf_range(40.0, 74.0)
	var sx: float = zone_pos.x + cos(ang) * dist
	var sz: float = zone_pos.z + sin(ang) * dist
	var sy: float = zone_pos.y
	var db := get_node_or_null("/root/WorldDatabase")
	if db != null:
		sy = float(db.call("get_ground_height", sx, sz))

	var is_brute: bool = wave >= 2 and _rng.randf() < 0.22
	var is_runner: bool = not is_brute and _rng.randf() < 0.32
	var hp: float = 220.0 if is_brute else (70.0 if is_runner else 100.0)
	var spd: float = 2.6 if is_brute else (5.0 if is_runner else 3.3)
	var sc: float = 1.35 if is_brute else 1.0

	var root := Node3D.new()
	root.position = Vector3(sx, sy, sz)
	root.scale = Vector3(sc, sc, sc)
	add_child(root)

	var body := Node3D.new()
	root.add_child(body)

	var skin_col := Color(0.32, 0.56, 0.34) if not is_brute else Color(0.45, 0.26, 0.42)
	var shirt_col := Color(0.24, 0.28, 0.32) if not is_runner else Color(0.58, 0.22, 0.18)

	var skin_m := StandardMaterial3D.new(); skin_m.albedo_color = skin_col
	var shirt_m := StandardMaterial3D.new(); shirt_m.albedo_color = shirt_col
	var eye_m := StandardMaterial3D.new()
	eye_m.albedo_color = Color(1.0, 0.16, 0.12)
	eye_m.emission_enabled = true
	eye_m.emission = Color(1.0, 0.12, 0.10)
	eye_m.emission_energy_multiplier = 2.6

	_add_box(body, Vector3(0.48, 0.72, 0.28), Vector3(0, 1.05, 0), shirt_m)
	_add_box(body, Vector3(0.34, 0.34, 0.34), Vector3(0, 1.62, 0), skin_m)
	_add_box(body, Vector3(0.08, 0.06, 0.05), Vector3(-0.08, 1.65, 0.16), eye_m)
	_add_box(body, Vector3(0.08, 0.06, 0.05), Vector3(0.08, 1.65, 0.16), eye_m)
	# Outstretched zombie arms
	_add_box(body, Vector3(0.14, 0.14, 0.56), Vector3(-0.32, 1.24, 0.26), skin_m)
	_add_box(body, Vector3(0.14, 0.14, 0.56), Vector3(0.32, 1.24, 0.26), skin_m)
	# Legs
	_add_box(body, Vector3(0.18, 0.68, 0.20), Vector3(-0.13, 0.34, 0), shirt_m)
	_add_box(body, Vector3(0.18, 0.68, 0.20), Vector3(0.13, 0.34, 0), shirt_m)

	_zombies.append({
		"node": root,
		"body": body,
		"hp": hp,
		"speed": spd,
		"phase": _rng.randf_range(0.0, TAU),
	})


func _damage_zombie(idx: int, dmg: float, method: String, _knock: Vector3) -> void:
	if idx < 0 or idx >= _zombies.size():
		return
	var z: Dictionary = _zombies[idx]
	z["hp"] = float(z["hp"]) - dmg
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sound", "zombie_hit", -4.0)
	if float(z["hp"]) <= 0.0:
		var zn := z["node"] as Node3D
		if is_instance_valid(zn):
			_spawn_hit_burst(zn.global_position + Vector3(0, 1.0, 0), Color(0.45, 0.92, 0.36))
			zn.queue_free()
		_zombies.remove_at(idx)
		kills += 1
		emit_signal("zombie_killed", kills, method)
		_emit_status()
	else:
		var zn := z["node"] as Node3D
		if is_instance_valid(zn):
			_spawn_hit_burst(zn.global_position + Vector3(0, 1.0, 0), Color(1.0, 0.32, 0.22))


func _aim_assist_dir(origin: Vector3, fwd: Vector3, max_dist: float, min_dot: float) -> Vector3:
	var best_dir: Vector3 = fwd
	var best_d: float = max_dist
	for z in _zombies:
		var zn := z["node"] as Node3D
		if not is_instance_valid(zn):
			continue
		var target_pt := zn.global_position + Vector3(0, 1.1, 0)
		var delta := target_pt - origin
		var d := delta.length()
		if d > 0.5 and d < best_d:
			var n := delta / d
			if fwd.dot(n) >= min_dot:
				best_d = d
				best_dir = n
	return best_dir


func _spawn_bullet(pos: Vector3, vel: Vector3, dmg: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.14; sm.height = 0.28
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col; mat.emission_enabled = true; mat.emission = col; mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat; mi.mesh = sm; mi.position = pos
	add_child(mi)
	_bullets.append({"node": mi, "vel": vel, "dmg": dmg, "life": 1.1})


func _spawn_sword_arc(pos: Vector3, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(3.4, 0.12, 1.1)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.96, 1.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true; mat.emission = Color(0.45, 0.90, 1.0); mat.emission_energy_multiplier = 3.2
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = mat; mi.mesh = bm
	mi.position = pos; mi.rotation = Vector3(0, yaw, 0.14)
	add_child(mi)
	_fx_nodes.append({"node": mi, "life": 0.18, "max_life": 0.18, "expand": false})


func _spawn_blast_ring(pos: Vector3, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = 0.7; tm.outer_radius = 1.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.56, 0.18, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true; mat.emission = Color(1.0, 0.45, 0.12); mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.material = mat; mi.mesh = tm; mi.position = pos
	add_child(mi)
	_fx_nodes.append({"node": mi, "life": 0.35, "max_life": 0.35, "expand": true, "max_scale": radius})


func _spawn_hit_burst(pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.35; sm.height = 0.7
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col; mat.emission_enabled = true; mat.emission = col; mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat; mi.mesh = sm; mi.position = pos
	add_child(mi)
	_fx_nodes.append({"node": mi, "life": 0.22, "max_life": 0.22, "expand": true, "max_scale": 2.2})


func _build_zone_ring() -> void:
	_zone_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = ZONE_RADIUS_M - 0.35
	tm.outer_radius = ZONE_RADIUS_M + 0.35
	_zone_mat = StandardMaterial3D.new()
	_zone_mat.albedo_color = Color(0.18, 0.92, 0.84, 0.72)
	_zone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_zone_mat.emission_enabled = true
	_zone_mat.emission = Color(0.14, 0.82, 0.76)
	_zone_mat.emission_energy_multiplier = 2.4
	_zone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.material = _zone_mat
	_zone_ring.mesh = tm
	_zone_ring.visible = false
	add_child(_zone_ring)


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.position = pos; mi.material_override = mat
	parent.add_child(mi)


func _clear_entities() -> void:
	for z in _zombies:
		if is_instance_valid(z["node"]):
			(z["node"] as Node3D).queue_free()
	_zombies.clear()
	for b in _bullets:
		if is_instance_valid(b["node"]):
			(b["node"] as Node3D).queue_free()
	_bullets.clear()
	for fx in _fx_nodes:
		if is_instance_valid(fx["node"]):
			(fx["node"] as Node3D).queue_free()
	_fx_nodes.clear()


func _emit_status() -> void:
	emit_signal("status_updated", wave, get_alive_count(), kills, zone_name, zone_health, get_weapon_label())
