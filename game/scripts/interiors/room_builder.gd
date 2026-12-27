class_name RoomBuilder
extends RefCounted
## Builds the rooms of a hotel, cafe or shop. The front door is at the origin and the rooms go north (-Z),
## so windows in the far wall look out at Kanchenjunga. All furniture is one mesh.

const LAYER := 2  # The sun leaves this layer alone: it would shine through the roof
const HIGH := 3.1

const _WOOD := Color(0.42, 0.27, 0.17)
const _DARK_WOOD := Color(0.27, 0.17, 0.11)
const _CREAM := Color(0.86, 0.80, 0.68)
const _BRASS := Color(0.72, 0.56, 0.26)

var root: Node3D
var spots: Array[Dictionary] = []  # Things to use: "at", "reach", "do"
var bedroom_door: StaticBody3D
var meal: MeshInstance3D
var _st: SurfaceTool
var _glow: SurfaceTool
var _body: StaticBody3D
var _rng := RandomNumberGenerator.new()


static func build(place: Dictionary) -> RoomBuilder:
	var b := RoomBuilder.new()
	b._rng.seed = hash(String(place["id"]))
	b.root = Node3D.new()
	b.root.name = "Rooms"
	b._body = StaticBody3D.new()
	b.root.add_child(b._body)
	b._st = RoundMesh.start()
	b._glow = RoundMesh.start()
	b.spots.append({"at": Vector3(0, 0, -0.5), "reach": 1.3, "do": "leave"})
	match String(place["kind"]):
		"hotel": b._hotel(String(place["name"]))
		"cafe": b._cafe(String(place["name"]))
		_: b._shop(String(place["name"]))
	b._front_door()
	b._add_mesh(b._st, RoundMesh.material())
	var glow := StandardMaterial3D.new()
	glow.vertex_color_use_as_albedo = true
	glow.vertex_color_is_srgb = true
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	b._add_mesh(b._glow, glow)
	put_on_layer(b.root, LAYER)
	return b


static func put_on_layer(node: Node, layer: int) -> void:
	for v in node.find_children("*", "VisualInstance3D", true, false):
		v.layers = layer


func _add_mesh(st: SurfaceTool, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)


# --- Hotel ---

func _hotel(title: String) -> void:
	var paper: Color = [Color(0.80, 0.74, 0.60), Color(0.66, 0.72, 0.66), Color(0.80, 0.68, 0.60)][_rng.randi() % 3]
	_shell(-5.0, 5.0, -7.0, 0.0, paper, [[2.0, 3.0, 0.0, 2.15]], _WOOD)
	_box(Vector3(-1.1, 0.0, -6.0), Vector3(1.1, 0.015, -0.6), Color(0.48, 0.14, 0.14))  # Carpet
	_box(Vector3(-1.0, 0.0, -5.9), Vector3(1.0, 0.018, -0.7), Color(0.58, 0.20, 0.17))
	# Reception, with the keys behind it
	_desk(Vector3(-3.4, 0, -4.9), Vector3(-2.7, 1.08, -1.9))
	RoundMesh.ball(_st, Vector3(-3.0, 1.13, -2.4), Vector3(0.07, 0.05, 0.07), _BRASS, 10)
	_box(Vector3(-3.25, 1.08, -3.9), Vector3(-2.85, 1.12, -3.3), Color(0.90, 0.88, 0.80))
	_box(Vector3(-4.98, 1.2, -4.6), Vector3(-4.90, 2.2, -2.4), _DARK_WOOD)
	for r in range(3):
		for c in range(6):
			var at := Vector3(-4.88, 1.36 + r * 0.30, -4.4 + c * 0.36)
			_box(at - Vector3(0.02, 0.11, 0.13), at + Vector3(0.0, 0.11, 0.13), _WOOD.darkened(0.45))
			if _rng.randf() < 0.7:
				RoundMesh.tube(_st, [at + Vector3(0.02, 0.05, 0), at + Vector3(0.02, -0.07, 0)], [Vector2(0.018, 0.018), Vector2(0.010, 0.010)], _BRASS, 5)
	_person(Vector3(-4.1, 0, -3.4), PI * 0.5, {"jacket": "5a2430", "trousers": "26262c", "scarf": "d8cfae"})
	spots.append({"at": Vector3(-2.0, 0, -3.4), "reach": 1.7, "do": "reception"})
	# A corner to sit in
	_sofa(Vector3(4.35, 0, -2.6), -PI * 0.5, Color(0.36, 0.42, 0.34))
	_table(Vector3(3.0, 0, -2.6), Vector2(0.45, 0.7), 0.42)
	_cup(Vector3(3.0, 0.44, -2.4))
	_plant(Vector3(4.4, 0, -0.7))
	_plant(Vector3(-4.4, 0, -6.4))
	_picture(Vector3(0.0, 1.75, -6.98), Vector2(1.5, 0.9))
	_sign(title, Vector3(-4.86, 2.55, -3.5), PI * 0.5, 0.0032)
	_lamp(Vector3(0, HIGH, -3.4))
	_person(Vector3(3.9, 0, -5.2), PI, {"jacket": "47543f", "trousers": "4a3f35", "hat": "7c2430"})
	# The guest room
	_shell(-1.6, 4.4, -12.4, -7.12, paper.lightened(0.15), [[0.4, 2.8, 0.75, 2.45]], _WOOD, true)
	_window(0.4, 2.8, 0.75, 2.45, -12.4)
	_sign("Room 1", Vector3(2.5, 2.35, -6.97), 0.0, 0.003)
	bedroom_door = _door_leaf(Vector3(2.5, 0, -7.05))
	_bed(Vector3(-0.5, 0, -9.7))
	_box(Vector3(-1.58, 0, -8.35), Vector3(-1.10, 0.55, -7.9), _WOOD)
	RoundMesh.tube(_st, [Vector3(-1.34, 0.55, -8.12), Vector3(-1.34, 0.80, -8.12)], [Vector2(0.05, 0.05), Vector2(0.015, 0.015)], _BRASS, 8)
	RoundMesh.tube(_glow, [Vector3(-1.34, 0.78, -8.12), Vector3(-1.34, 1.0, -8.12)], [Vector2(0.15, 0.15), Vector2(0.09, 0.09)], Color(1.0, 0.86, 0.60), 10)
	_solid_box(Vector3(3.75, 0, -9.6), Vector3(4.38, 2.05, -8.2), _WOOD)  # Wardrobe
	_box(Vector3(3.735, 0.1, -8.91), Vector3(3.75, 1.95, -8.89), _DARK_WOOD)
	for z in [-9.0, -8.8]:
		RoundMesh.ball(_st, Vector3(3.72, 1.0, z), Vector3(0.025, 0.025, 0.025), _BRASS, 6)
	_table(Vector3(3.6, 0, -11.6), Vector2(0.55, 0.4), 0.72)
	_cup(Vector3(3.55, 0.74, -11.6))
	_chair(Vector3(2.75, 0, -11.5), PI * 0.5)
	_box(Vector3(0.7, 0, -11.2), Vector3(2.4, 0.015, -9.0), Color(0.24, 0.32, 0.40))
	_lamp(Vector3(1.4, HIGH, -9.7))
	spots.append({"at": Vector3(2.5, 0, -6.2), "reach": 1.1, "do": "locked"})
	spots.append({"at": Vector3(0.5, 0, -9.7), "reach": 1.5, "do": "bed"})


# --- Cafe ---

func _cafe(title: String) -> void:
	_shell(-4.5, 4.5, -8.0, 0.0, Color(0.78, 0.66, 0.48), [[-3.9, -1.3, 0.9, 2.4], [1.3, 3.9, 0.9, 2.4]], _DARK_WOOD.lightened(0.12))
	_window(-3.9, -1.3, 0.9, 2.4, -8.0)
	_window(1.3, 3.9, 0.9, 2.4, -8.0)
	_desk(Vector3(-1.5, 0, -6.2), Vector3(1.5, 1.05, -5.6))
	_box(Vector3(-1.1, 1.05, -6.1), Vector3(-0.3, 1.40, -5.7), Color(0.66, 0.74, 0.76))  # Glass case with sweets
	for i in range(4):
		RoundMesh.ball(_st, Vector3(-0.98 + i * 0.19, 1.43, -5.9), Vector3(0.07, 0.05, 0.07), Color(0.80, 0.62, 0.36), 7)
	RoundMesh.tube(_st, [Vector3(0.8, 1.05, -5.9), Vector3(0.8, 1.25, -5.9), Vector3(0.8, 1.34, -5.9)], [Vector2(0.13, 0.13), Vector2(0.14, 0.14), Vector2(0.05, 0.05)], Color(0.62, 0.63, 0.65), 12)
	_box(Vector3(-0.95, 1.5, -7.98), Vector3(0.95, 2.6, -7.93), Color(0.13, 0.17, 0.15))
	_sign("%s\n\nDarjeeling tea  ₹30\nMomo  ₹60\nThukpa  ₹80" % title, Vector3(0, 2.05, -7.90), 0.0, 0.0024)
	_person(Vector3(0.1, 0, -6.9), 0.0, {"jacket": "e4dfd2", "trousers": "2e3138", "hat": "e4dfd2"})
	spots.append({"at": Vector3(0, 0, -4.8), "reach": 1.6, "do": "order"})
	for at in [Vector3(-2.9, 0, -2.0), Vector3(2.9, 0, -2.0), Vector3(-2.9, 0, -4.9), Vector3(2.9, 0, -4.9)]:
		_table(at, Vector2(0.5, 0.5), 0.74)
		_chair(at + Vector3(0, 0, -0.85), 0.0)
		_chair(at + Vector3(0, 0, 0.85), PI)
		RoundMesh.tube(_st, [at + Vector3(0.15, 0.76, 0.1), at + Vector3(0.15, 0.88, 0.1)], [Vector2(0.035, 0.035), Vector2(0.025, 0.025)], Color(0.70, 0.20, 0.16), 7)
	var dish := RoundMesh.start()
	RoundMesh.tube(dish, [Vector3(0, 0, 0), Vector3(0, 0.02, 0)], [Vector2(0.10, 0.10), Vector2(0.17, 0.17)], Color(0.92, 0.91, 0.87), 14)
	for i in range(6):
		RoundMesh.ball(dish, Vector3(cos(i * 1.05) * 0.085, 0.045, sin(i * 1.05) * 0.085), Vector3(0.036, 0.028, 0.036), Color(0.93, 0.87, 0.74), 7)
	RoundMesh.tube(dish, [Vector3(0.24, 0, 0.05), Vector3(0.24, 0.08, 0.05)], [Vector2(0.03, 0.03), Vector2(0.042, 0.042)], Color(0.70, 0.36, 0.14), 10)
	meal = MeshInstance3D.new()
	meal.mesh = RoundMesh.finish(dish)
	meal.position = Vector3(-2.9, 0.76, -2.0)
	meal.visible = false
	root.add_child(meal)
	spots.append({"at": Vector3(-1.9, 0, -2.0), "reach": 1.6, "do": "eat"})
	_person(Vector3(3.6, 0, -3.5), 2.6, {"jacket": "35586a", "trousers": "3b3a36", "skirt": "6a5a34"})
	_plant(Vector3(-4.0, 0, -7.4))
	_lamp(Vector3(-2.4, HIGH, -3.4))
	_lamp(Vector3(2.4, HIGH, -3.4))


# --- Shop ---

func _shop(title: String) -> void:
	_shell(-4.5, 4.5, -9.0, 0.0, Color(0.82, 0.83, 0.80), [], Color(0.55, 0.52, 0.47))
	_desk(Vector3(2.4, 0, -4.0), Vector3(3.0, 1.0, -1.6))
	_box(Vector3(2.5, 1.0, -2.2), Vector3(2.9, 1.28, -1.85), Color(0.18, 0.19, 0.21))  # Till
	_person(Vector3(3.7, 0, -2.8), -PI * 0.5, {"jacket": "3f4b57", "trousers": "2e3138"})
	spots.append({"at": Vector3(1.6, 0, -2.8), "reach": 1.6, "do": "counter"})
	_shelf(-4.4, -3.9, -8.4, -4.4)
	_shelf(3.9, 4.4, -8.4, -4.8)
	_shelf(-1.3, -0.5, -7.6, -3.2)
	_shelf(1.1, 1.9, -7.6, -4.6)
	# Jackets on a rail, with a mirror beside them
	for z in [-3.4, -1.2]:
		RoundMesh.tube(_st, [Vector3(-3.9, 0, z), Vector3(-3.9, 1.65, z)], [Vector2(0.025, 0.025), Vector2(0.025, 0.025)], Color(0.6, 0.6, 0.62), 6)
	RoundMesh.tube(_st, [Vector3(-3.9, 1.65, -3.45), Vector3(-3.9, 1.65, -1.15)], [Vector2(0.02, 0.02), Vector2(0.02, 0.02)], Color(0.6, 0.6, 0.62), 6)
	var cloth := ["8c2f2a", "2f5d3a", "b08a3a", "35586a", "5a5650", "6a3550", "24487a"]
	for i in range(11):
		var z := -3.25 + i * 0.19
		RoundMesh.tube(_st, [Vector3(-3.9, 0.92, z), Vector3(-3.9, 1.30, z), Vector3(-3.9, 1.52, z), Vector3(-3.9, 1.62, z)], [Vector2(0.23, 0.045), Vector2(0.23, 0.05), Vector2(0.24, 0.05), Vector2(0.06, 0.03)], Color(cloth[i % 7]), 8)
	_solid(Vector3(-4.2, 0, -3.5), Vector3(-3.6, 1.6, -1.1))
	_box(Vector3(-4.48, 0.4, -0.95), Vector3(-4.42, 2.0, -0.25), _DARK_WOOD)
	_box(Vector3(-4.42, 0.46, -0.89), Vector3(-4.41, 1.94, -0.31), Color(0.72, 0.79, 0.83))
	spots.append({"at": Vector3(-2.8, 0, -2.2), "reach": 1.5, "do": "jackets"})
	_sign(title, Vector3(0, 2.6, -8.94), 0.0, 0.0045)
	_person(Vector3(-2.4, 0, -6.4), -PI * 0.5, {"jacket": "7a2f3a", "trousers": "4a3f35", "skirt": "4a3a5c"})
	_lamp(Vector3(0, HIGH, -2.6))
	_lamp(Vector3(0, HIGH, -6.4))


# --- Parts ---

## Floor, ceiling and four walls. The holes in the far wall are [left, right, bottom, top].
func _shell(x0: float, x1: float, z0: float, z1: float, paper: Color, holes: Array, floor_color: Color, open_front: bool = false) -> void:
	var x := x0
	while x < x1 - 0.01:  # Floor boards
		var w := minf(0.22, x1 - x)
		_box(Vector3(x, -0.1, z0), Vector3(x + w - 0.008, 0.0, z1), floor_color.lightened(_rng.randf() * 0.10).darkened(_rng.randf() * 0.10))
		x += w
	_box(Vector3(x0, -0.12, z0), Vector3(x1, -0.02, z1), _DARK_WOOD.darkened(0.4))
	_solid(Vector3(x0 - 0.1, -0.4, z0 - 0.1), Vector3(x1 + 0.1, 0.0, z1 + 0.1))
	_solid_box(Vector3(x0 - 0.1, HIGH, z0 - 0.1), Vector3(x1 + 0.1, HIGH + 0.2, z1 + 0.1), Color(0.88, 0.85, 0.78))
	var beam := z0 + 0.9
	while beam < z1 - 0.3:
		_box(Vector3(x0, HIGH - 0.14, beam - 0.07), Vector3(x1, HIGH, beam + 0.07), _DARK_WOOD)
		beam += 1.7
	_wall(Vector3(x0 - 0.12, 0, z0), Vector3(x0, HIGH, z1), paper, Vector3.RIGHT)
	_wall(Vector3(x1, 0, z0), Vector3(x1 + 0.12, HIGH, z1), paper, Vector3.LEFT)
	if not open_front:
		_wall(Vector3(x0, 0, z1), Vector3(x1, HIGH, z1 + 0.12), paper, Vector3.FORWARD)
	# The far wall goes around its holes
	var from := x0
	for hole in holes:
		_wall(Vector3(from, 0, z0 - 0.12), Vector3(hole[0], HIGH, z0), paper, Vector3.BACK)
		if hole[2] > 0.01:
			_wall(Vector3(hole[0], 0, z0 - 0.12), Vector3(hole[1], hole[2], z0), paper, Vector3.BACK)
		_solid_box(Vector3(hole[0], hole[3], z0 - 0.12), Vector3(hole[1], HIGH, z0), paper)
		from = hole[1]
	_wall(Vector3(from, 0, z0 - 0.12), Vector3(x1, HIGH, z0), paper, Vector3.BACK)


## A wall with wood panels below and a rail on top of them.
func _wall(lo: Vector3, hi: Vector3, paper: Color, inward: Vector3) -> void:
	_solid_box(lo, hi, paper)
	var push := inward * 0.02
	var panel_top := minf(0.95, hi.y)
	_box(Vector3(lo.x, 0, lo.z) + push, Vector3(hi.x, panel_top, hi.z) + push, _WOOD.darkened(0.10))
	_box(Vector3(lo.x, 0, lo.z) + push * 2.0, Vector3(hi.x, 0.12, hi.z) + push * 2.0, _DARK_WOOD)
	if hi.y > 1.0:
		_box(Vector3(lo.x, 0.93, lo.z) + push * 2.2, Vector3(hi.x, 1.0, hi.z) + push * 2.2, _DARK_WOOD)


func _window(x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	_solid(Vector3(x0, y0, z - 0.1), Vector3(x1, y1, z))  # Glass
	for bar in [[x0, y0, x1, y0 + 0.07], [x0, y1 - 0.07, x1, y1], [x0, y0, x0 + 0.07, y1], [x1 - 0.07, y0, x1, y1], [(x0 + x1) * 0.5 - 0.025, y0, (x0 + x1) * 0.5 + 0.025, y1]]:
		_box(Vector3(bar[0], bar[1], z - 0.09), Vector3(bar[2], bar[3], z + 0.03), Color(0.90, 0.87, 0.80))
	_box(Vector3(x0 - 0.12, y0 - 0.05, z - 0.02), Vector3(x1 + 0.12, y0, z + 0.16), Color(0.90, 0.87, 0.80))
	RoundMesh.tube(_st, [Vector3(x0 - 0.35, y1 + 0.12, z + 0.10), Vector3(x1 + 0.35, y1 + 0.12, z + 0.10)], [Vector2(0.02, 0.02), Vector2(0.02, 0.02)], _BRASS, 6)
	for side in [x0 - 0.30, x1 + 0.02]:  # Curtains, in folds
		for i in range(5):
			RoundMesh.tube(_st, [Vector3(side + 0.028 + i * 0.056, y0 - 0.25, z + 0.10), Vector3(side + 0.028 + i * 0.056, y1 + 0.12, z + 0.10)], [Vector2(0.036, 0.05), Vector2(0.030, 0.035)], Color(0.62, 0.30, 0.24), 6)


func _front_door() -> void:
	_box(Vector3(-0.62, 0, -0.05), Vector3(0.62, 2.25, 0.02), _DARK_WOOD)
	_box(Vector3(-0.52, 0.04, -0.08), Vector3(0.52, 2.15, 0.0), _WOOD)
	_box(Vector3(-0.36, 1.15, -0.09), Vector3(0.36, 1.95, 0.0), Color(0.70, 0.78, 0.82))
	RoundMesh.ball(_st, Vector3(0.42, 1.0, -0.11), Vector3(0.035, 0.035, 0.035), _BRASS, 8)
	_box(Vector3(-0.7, 0.0, -1.0), Vector3(0.7, 0.02, -0.25), Color(0.30, 0.25, 0.20))


func _door_leaf(at: Vector3) -> StaticBody3D:
	var door := StaticBody3D.new()
	door.position = at
	var st := RoundMesh.start()
	_box(Vector3(-0.5, 0, -0.04), Vector3(0.5, 2.15, 0.04), _WOOD, st)
	_box(Vector3(-0.36, 0.2, -0.05), Vector3(0.36, 0.95, 0.05), _WOOD.darkened(0.2), st)
	_box(Vector3(-0.36, 1.15, -0.05), Vector3(0.36, 1.95, 0.05), _WOOD.darkened(0.2), st)
	RoundMesh.ball(st, Vector3(-0.40, 1.0, 0.08), Vector3(0.035, 0.035, 0.035), _BRASS, 8)
	var mi := MeshInstance3D.new()
	mi.mesh = RoundMesh.finish(st)
	door.add_child(mi)
	_solid(Vector3(-0.5, 0, -0.06), Vector3(0.5, 2.15, 0.06), door)
	root.add_child(door)
	return door


func _desk(lo: Vector3, hi: Vector3) -> void:
	_solid_box(lo, hi - Vector3(0, 0.06, 0), _WOOD)
	_box(Vector3(lo.x - 0.06, hi.y - 0.06, lo.z - 0.06), Vector3(hi.x + 0.06, hi.y, hi.z + 0.06), _DARK_WOOD)


func _table(at: Vector3, half: Vector2, high: float) -> void:
	_box(at + Vector3(-half.x, high - 0.04, -half.y), at + Vector3(half.x, high, half.y), _WOOD.lightened(0.06))
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var foot := at + Vector3(x * (half.x - 0.07), 0, z * (half.y - 0.07))
			RoundMesh.tube(_st, [foot, foot + Vector3(0, high - 0.03, 0)], [Vector2(0.02, 0.02), Vector2(0.03, 0.03)], _DARK_WOOD, 6)
	_solid(at + Vector3(-half.x, 0, -half.y), at + Vector3(half.x, high, half.y))


func _chair(at: Vector3, turn: float) -> void:
	var b := Basis(Vector3.UP, turn)
	for x in [-0.17, 0.17]:
		for z in [-0.17, 0.17]:
			var top := 0.92 if z < 0.0 else 0.44
			RoundMesh.tube(_st, [at + b * Vector3(x, 0, z), at + b * Vector3(x, top, z)], [Vector2(0.018, 0.018), Vector2(0.018, 0.018)], _DARK_WOOD, 5)
	RoundMesh.tube(_st, [at + Vector3(0, 0.42, 0), at + Vector3(0, 0.47, 0)], [Vector2(0.23, 0.23), Vector2(0.23, 0.23)], _WOOD, 10)
	for y in [0.65, 0.84]:
		RoundMesh.tube(_st, [at + b * Vector3(-0.18, y, -0.17), at + b * Vector3(0.18, y, -0.17)], [Vector2(0.015, 0.035), Vector2(0.015, 0.035)], _WOOD, 6)


func _sofa(at: Vector3, turn: float, color: Color) -> void:
	var b := Basis(Vector3.UP, turn)
	var line := func(from: Vector3, to: Vector3, r: Vector2, c: Color): RoundMesh.tube(_st, [at + b * from, at + b * from.lerp(to, 0.03), at + b * from.lerp(to, 0.97), at + b * to], [r * 0.8, r, r, r * 0.8], c, 10)
	line.call(Vector3(-0.95, 0.26, 0.05), Vector3(0.95, 0.26, 0.05), Vector2(0.18, 0.42), color.darkened(0.12))
	for x in [-0.47, 0.47]:
		line.call(Vector3(x - 0.44, 0.46, 0.08), Vector3(x + 0.44, 0.46, 0.08), Vector2(0.09, 0.36), color.lightened(0.06))
	line.call(Vector3(-0.95, 0.66, -0.34), Vector3(0.95, 0.66, -0.34), Vector2(0.30, 0.12), color)
	for x in [-1.02, 1.02]:
		RoundMesh.tube(_st, [at + b * Vector3(x, 0.45, -0.40), at + b * Vector3(x, 0.45, 0.42)], [Vector2(0.10, 0.22), Vector2(0.10, 0.20)], color.darkened(0.06), 10)
	_solid(at - Vector3(0.48, 0, 1.15), at + Vector3(0.48, 0.8, 1.15))


func _bed(at: Vector3) -> void:
	_solid_box(at + Vector3(-1.05, 0.0, -0.95), at + Vector3(1.05, 0.30, 0.95), _WOOD)
	_box(at + Vector3(-1.10, 0.0, -0.98), at + Vector3(-1.02, 1.05, 0.98), _DARK_WOOD)
	RoundMesh.tube(_st, [at + Vector3(-1.02, 0.40, 0), at + Vector3(-0.98, 0.40, 0), at + Vector3(1.0, 0.40, 0), at + Vector3(1.04, 0.40, 0)], [Vector2(0.09, 0.86), Vector2(0.13, 0.92), Vector2(0.13, 0.92), Vector2(0.09, 0.86)], Color(0.90, 0.88, 0.83), 14)
	RoundMesh.tube(_st, [at + Vector3(-0.35, 0.43, 0), at + Vector3(-0.30, 0.43, 0), at + Vector3(1.03, 0.43, 0), at + Vector3(1.08, 0.40, 0)], [Vector2(0.10, 0.93), Vector2(0.14, 0.97), Vector2(0.14, 0.97), Vector2(0.10, 0.90)], Color(0.52, 0.20, 0.20), 14)
	for z in [-0.45, 0.45]:
		RoundMesh.ball(_st, at + Vector3(-0.72, 0.58, z), Vector3(0.20, 0.09, 0.34), Color(0.95, 0.94, 0.90), 10)


func _shelf(x0: float, x1: float, z0: float, z1: float) -> void:
	_solid(Vector3(x0, 0, z0), Vector3(x1, 1.9, z1))
	_box(Vector3((x0 + x1) * 0.5 - 0.02, 0, z0), Vector3((x0 + x1) * 0.5 + 0.02, 1.9, z1), Color(0.70, 0.68, 0.62))
	var goods := [Color(0.72, 0.22, 0.16), Color(0.86, 0.66, 0.22), Color(0.24, 0.44, 0.30), Color(0.26, 0.40, 0.58), Color(0.84, 0.80, 0.70), Color(0.52, 0.34, 0.22)]
	for y in [0.12, 0.72, 1.28, 1.86]:
		_box(Vector3(x0, y - 0.03, z0), Vector3(x1, y, z1), Color(0.80, 0.78, 0.72))
		if y > 1.5:
			continue
		for x in [lerpf(x0, x1, 0.24), lerpf(x0, x1, 0.76)]:
			var z := z0 + 0.12
			while z < z1 - 0.15:
				var c: Color = goods[_rng.randi() % goods.size()]
				var h := _rng.randf_range(0.16, 0.36)
				var w := _rng.randf_range(0.07, 0.13)
				if _rng.randf() < 0.5:
					_box(Vector3(x - 0.07, y, z - w * 0.8), Vector3(x + 0.07, y + h, z + w * 0.8), c)
				else:
					RoundMesh.tube(_st, [Vector3(x, y, z), Vector3(x, y + h * 0.75, z), Vector3(x, y + h, z)], [Vector2(w * 0.6, w * 0.6), Vector2(w * 0.6, w * 0.6), Vector2(w * 0.3, w * 0.3)], c, 7)
				z += w * 2.0 + 0.04


func _plant(at: Vector3) -> void:
	RoundMesh.tube(_st, [at, at + Vector3(0, 0.34, 0)], [Vector2(0.13, 0.13), Vector2(0.19, 0.19)], Color(0.56, 0.32, 0.22), 10)
	for i in range(11):
		var a := i * 2.4
		var out := Vector3(cos(a), 0, sin(a))
		var tall := 0.55 + 0.35 * fposmod(i * 0.618, 1.0)
		RoundMesh.tube(_st, [at + Vector3(0, 0.32, 0), at + out * 0.14 + Vector3(0, 0.32 + tall * 0.7, 0), at + out * 0.36 + Vector3(0, 0.30 + tall, 0)], [Vector2(0.012, 0.010), Vector2(0.055, 0.012), Vector2(0.006, 0.004)], Color(0.20, 0.36, 0.17).lightened(0.12 * (i % 3)), 5)
	_solid(at - Vector3(0.18, 0, 0.18), at + Vector3(0.18, 0.9, 0.18))


func _cup(at: Vector3) -> void:
	RoundMesh.tube(_st, [at, at + Vector3(0, 0.012, 0)], [Vector2(0.045, 0.045), Vector2(0.075, 0.075)], Color(0.93, 0.92, 0.88), 10)
	RoundMesh.tube(_st, [at + Vector3(0, 0.012, 0), at + Vector3(0, 0.075, 0)], [Vector2(0.028, 0.028), Vector2(0.042, 0.042)], Color(0.93, 0.92, 0.88), 10)
	RoundMesh.tube(_st, [at + Vector3(0, 0.070, 0), at + Vector3(0, 0.077, 0)], [Vector2(0.036, 0.036), Vector2(0.036, 0.036)], Color(0.62, 0.30, 0.10), 10)


## A framed view of the snow mountains.
func _picture(at: Vector3, size: Vector2) -> void:
	var h := Vector3(size.x * 0.5, size.y * 0.5, 0)
	_box(at - h - Vector3(0.05, 0.05, 0), at + h + Vector3(0.05, 0.05, 0.03), _BRASS.darkened(0.25))
	_box(at - h, at + Vector3(h.x, h.y, 0.035), Color(0.52, 0.66, 0.80))
	for peak in [[-0.45, 0.05, 0.40], [0.02, 0.28, 0.50], [0.42, 0.10, 0.36]]:
		var top := at + Vector3(peak[0] * size.x, peak[1] * size.y, 0.04)
		for part in [[1.0, Color(0.44, 0.50, 0.60)], [0.5, Color(0.95, 0.96, 0.98)]]:
			var down: float = (top.y - at.y + h.y) * part[0]
			var wide: float = peak[2] * size.x * 0.55 * part[0]
			var x0 := maxf(top.x - wide, at.x - h.x)
			var x1 := minf(top.x + wide, at.x + h.x)
			var front := Vector3(0, 0, 0.002 if part[0] < 1.0 else 0.0)
			RoundMesh._face(_st, [top + front, Vector3.BACK], [Vector3(x0, top.y - down, top.z) + front, Vector3.BACK], [Vector3(x1, top.y - down, top.z) + front, Vector3.BACK], part[1])


func _lamp(at: Vector3) -> void:
	RoundMesh.tube(_st, [at, at - Vector3(0, 0.45, 0)], [Vector2(0.01, 0.01), Vector2(0.01, 0.01)], _DARK_WOOD, 5)
	RoundMesh.tube(_glow, [at - Vector3(0, 0.45, 0), at - Vector3(0, 0.68, 0)], [Vector2(0.10, 0.10), Vector2(0.24, 0.24)], Color(1.0, 0.88, 0.66), 14)
	var light := OmniLight3D.new()
	light.position = at - Vector3(0, 0.85, 0)
	light.light_color = Color(1.0, 0.86, 0.66)
	light.light_energy = 1.5
	light.omni_range = 8.5
	light.omni_attenuation = 1.1
	root.add_child(light)


func _sign(text: String, at: Vector3, turn: float, pixel: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = pixel
	l.outline_size = 10
	l.outline_modulate = Color(0.12, 0.08, 0.05)
	l.modulate = Color(0.96, 0.88, 0.66)
	l.position = at
	l.rotation.y = turn
	root.add_child(l)


func _person(at: Vector3, turn: float, look: Dictionary) -> void:
	var p := CharacterModel.create("staff", Color(String(look["jacket"])), look)
	p.position = at
	p.rotation.y = turn
	p.add_to_group("room_people")
	root.add_child(p)
	_solid(at - Vector3(0.24, 0, 0.24), at + Vector3(0.24, 1.7, 0.24))


func _solid_box(lo: Vector3, hi: Vector3, color: Color) -> void:
	_box(lo, hi, color)
	_solid(lo, hi)


func _solid(lo: Vector3, hi: Vector3, body: StaticBody3D = null) -> void:
	var box := BoxShape3D.new()
	box.size = hi - lo
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = (lo + hi) * 0.5
	(body if body != null else _body).add_child(shape)


func _box(lo: Vector3, hi: Vector3, color: Color, into: SurfaceTool = null) -> void:
	var st := into if into != null else _st
	for axis in range(3):
		for end in [lo, hi]:
			var n := Vector3.ZERO
			n[axis] = 1.0 if end == hi else -1.0
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var c: Array = []
			for corner in [[lo, lo], [hi, lo], [hi, hi], [lo, hi]]:
				var p := Vector3.ZERO
				p[axis] = end[axis]
				p[u] = corner[0][u]
				p[v] = corner[1][v]
				c.append([p, n])
			RoundMesh._quad(st, c[0], c[1], c[2], c[3], color)
