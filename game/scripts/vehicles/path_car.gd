class_name PathCar
extends AnimatableBody3D
## A solid car that drives along a list of road points: police jeeps, rivals and getaway cars.

const LAYER := 16  # Cars other than the player's

var kind: String
var path: PackedVector3Array = PackedVector3Array()
var path_i: int = 0

var _flash_t: float = 0.0
var _lamps: Array[MeshInstance3D] = []


static func create(car_kind: String, color: Color) -> PathCar:
	var car := PathCar.new()
	car.kind = car_kind
	car.sync_to_physics = false
	car.collision_layer = LAYER
	car.collision_mask = 0
	var mi := MeshInstance3D.new()
	mi.mesh = CarMesh.get_mesh(car_kind, color)
	car.add_child(mi)
	CarMesh.add_shape(car)
	if car_kind == "police":
		for spec in [[-0.3, Color(1.0, 0.1, 0.1)], [0.3, Color(0.15, 0.35, 1.0)]]:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = spec[1]
			mat.emission_enabled = true
			mat.emission = spec[1]
			mat.emission_energy_multiplier = 4.0
			var bm := BoxMesh.new()
			bm.size = Vector3(0.44, 0.16, 0.26)
			bm.material = mat
			var lamp := MeshInstance3D.new()
			lamp.mesh = bm
			lamp.position = Vector3(spec[0], 1.95, -0.3)
			car.add_child(lamp)
			car._lamps.append(lamp)
	return car


func set_path(points: PackedVector3Array) -> void:
	path = points
	path_i = 0
	if points.size() > 1:
		global_position = points[0]
		_face(points[1] - points[0], 1.0)
		path_i = 1


func at_end() -> bool:
	return path_i >= path.size()


## Slower into bends, as a real driver would be. 1 on a straight, about 0.45 at a hairpin.
func bend_factor() -> float:
	if path_i + 1 >= path.size():
		return 1.0
	var ahead := path[mini(path_i + 2, path.size() - 1)] - global_position
	ahead.y = 0.0
	var fwd := global_transform.basis.z
	fwd.y = 0.0
	return clampf(1.15 - absf(fwd.angle_to(ahead)) * 0.6, 0.45, 1.0) if ahead.length() > 0.5 else 1.0


func drive(metres: float, delta: float) -> void:
	while metres > 0.0 and path_i < path.size():
		var to := path[path_i] - global_position
		var d := to.length()
		if d <= metres:
			global_position = path[path_i]
			path_i += 1
			metres -= d
		else:
			global_position += to / d * metres
			_face(to, clampf(delta * 7.0, 0.0, 1.0))
			return


func flash(delta: float) -> void:
	_flash_t += delta
	for i in range(_lamps.size()):
		_lamps[i].visible = (int(_flash_t * 5.0) + i) % 2 == 0


func stop_flashing() -> void:
	for lamp in _lamps:
		lamp.visible = false


func _face(dir: Vector3, weight: float) -> void:
	if Vector2(dir.x, dir.z).length() < 0.05:
		return
	var want := Basis.looking_at(-dir.normalized(), Vector3.UP).get_rotation_quaternion()
	global_transform.basis = Basis(global_transform.basis.get_rotation_quaternion().slerp(want, weight))
