class_name AvatarManager
extends Node3D
## Manages live switching between Car (Himalayan Taxi), Man, Dog, Cat, and Eagle avatars.

const ROLL_OUT_SEC := 2.0

signal avatar_changed(kind: int, label: String, skill_label: String, active_node: Node3D)

enum AvatarType {
	CAR = 0,
	MAN = 1,
	DOG = 2,
	CAT = 3,
	EAGLE = 4,
}

var current_type: int = AvatarType.CAR
var vehicle: VehicleBase
var avatar: AvatarController
var _rolls_out: float = 0.0  # The empty car comes to a stop on its wheels before it is parked
var entry: VehicleEntry  # Walks to the car and says whether the player is on foot, driving or in between


func setup(taxi_vehicle: VehicleBase) -> void:
	vehicle = taxi_vehicle
	avatar = AvatarController.new()
	avatar.name = "ActiveAvatar"
	avatar.visible = false
	avatar.set_physics_process(false)
	add_child(avatar)
	entry = VehicleEntry.new()
	entry.name = "VehicleEntry"
	add_child(entry)
	entry.setup(self)
	current_type = AvatarType.CAR
	emit_signal("avatar_changed", current_type, get_label(), get_skill_label(), vehicle)


func _physics_process(delta: float) -> void:
	if _rolls_out > 0.0:
		_rolls_out -= delta
		if _rolls_out <= 0.0 and current_type != AvatarType.CAR:
			vehicle.set_parked(true)


func get_active_node() -> Node3D:
	if current_type == AvatarType.CAR:
		return vehicle
	return avatar


func get_label(t: int = -1) -> String:
	var k := t if t >= 0 else current_type
	match k:
		AvatarType.CAR: return "Car"
		AvatarType.MAN: return "Man"
		AvatarType.DOG: return "Dog"
		AvatarType.CAT: return "Cat"
		AvatarType.EAGLE: return "Eagle"
	return "Car"


func get_skill_label() -> String:
	if current_type == AvatarType.CAR:
		return "Turbo Horn"
	return avatar.skill_name if avatar != null else "Skill"


func cycle_avatar() -> int:
	return switch_to((current_type + 1) % 5)


func switch_to(new_type: int) -> int:
	new_type = clampi(new_type, 0, 4)
	if new_type == current_type:
		return current_type

	var cur_node := get_active_node()
	var cur_pos := cur_node.global_position if cur_node != null else Vector3.ZERO
	var cur_yaw := cur_node.global_rotation.y if cur_node != null else 0.0

	current_type = new_type
	if current_type == AvatarType.CAR:
		avatar.visible = false
		avatar.set_physics_process(false)
		vehicle.visible = true
		vehicle.set_parked(false)
		vehicle.collision_layer = 8
		var road_hit := WorldDatabase.get_nearest_road_point(cur_pos, true)
		var target_pos := cur_pos + Vector3(0.0, 1.2, 0.0)
		var target_yaw := rad_to_deg(cur_yaw) - 180.0
		if bool(road_hit.get("found", false)) and float(road_hit["dist"]) < 45.0:
			target_pos = (road_hit["pos"] as Vector3) + Vector3(0.0, 1.4, 0.0)
			target_yaw = float(road_hit["yaw_deg"])
		vehicle.reset_to_pose(target_pos, target_yaw)
		entry.settle(true)
		AudioManager.set_in_vehicle(true)
		emit_signal("avatar_changed", current_type, get_label(), get_skill_label(), vehicle)
	else:
		vehicle.set_physics_process(false)
		vehicle.linear_velocity = Vector3.ZERO
		vehicle.angular_velocity = Vector3.ZERO
		vehicle.engine_force = 0.0
		vehicle.brake = 40.0
		_rolls_out = ROLL_OUT_SEC
		vehicle.collision_layer = 8 if current_type == AvatarType.MAN else 0  # A person walks round the car. Animals and the eagle ignore it
		avatar.configure(current_type)
		var spawn_y := maxf(cur_pos.y + 0.5, WorldDatabase.get_ground_height(cur_pos.x, cur_pos.z) + (18.0 if current_type == AvatarType.EAGLE else 0.9))
		avatar.global_position = Vector3(cur_pos.x + 2.0, spawn_y, cur_pos.z)
		avatar.rotation = Vector3(0.0, cur_yaw, 0.0)
		if cur_node == vehicle and current_type == AvatarType.MAN:
			avatar.global_position = entry.exit_spot(vehicle)
		avatar.velocity = Vector3.ZERO
		avatar.visible = true
		entry.settle(false)
		AudioManager.set_in_vehicle(false)
		emit_signal("avatar_changed", current_type, get_label(), get_skill_label(), avatar)

	return current_type


## Step out beside the car, which stays parked where it is. Missions use it as it is, at once;
## with "show" the person is seen climbing out.
func exit_vehicle(show: bool = false) -> void:
	current_type = AvatarType.MAN
	vehicle.set_parked(true)
	avatar.configure(current_type)
	if GameConfig.current_mode == GameConfig.GameMode.STORY:
		avatar.enter_story_mode()
	var forward := vehicle.global_transform.basis.z
	avatar.global_position = entry.exit_spot(vehicle)
	avatar.rotation = Vector3(0.0, atan2(forward.x, forward.z), 0.0)
	avatar.velocity = Vector3.ZERO
	avatar.visible = true
	entry.settle(false)
	if show:
		entry.slide_out(vehicle)
	AudioManager.set_in_vehicle(false)
	emit_signal("avatar_changed", current_type, get_label(), get_skill_label(), avatar)


## Get into the car without moving it, at once. VehicleEntry.get_in walks to the door first.
func enter_vehicle() -> void:
	current_type = AvatarType.CAR
	avatar.visible = false
	avatar.set_physics_process(false)
	avatar.stop_input()
	avatar.global_position = vehicle.global_position + Vector3(0.0, -50.0, 0.0)
	vehicle.set_parked(false)
	vehicle.collision_layer = 8
	entry.settle(true)
	AudioManager.set_in_vehicle(true)
	emit_signal("avatar_changed", current_type, get_label(), get_skill_label(), vehicle)


func trigger_active_skill() -> bool:
	if current_type == AvatarType.CAR:
		if vehicle != null:
			var fwd := vehicle.global_transform.basis.z.normalized()
			vehicle.apply_central_impulse(fwd * 2400.0)
			GameConfig.trigger_rumble(0.3, 0.5, 0.14)
			AudioManager.set_horn(true)
			get_tree().create_timer(0.18).timeout.connect(func(): AudioManager.set_horn(false))
			return true
		return false
	return avatar != null and avatar.trigger_skill()
