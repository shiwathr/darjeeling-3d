class_name CarMesh
extends RefCounted
## Low-poly cars built as one mesh each, so a phone draws a whole car in a single call. Front is +Z.

const KINDS := {
	"hatch": {"name": "Hatchback", "roof_y": 1.58, "cab": [-1.70, 0.95], "force": 1.0, "top_kmh": 95.0},
	"sedan": {"name": "Sedan", "roof_y": 1.40, "cab": [-1.15, 0.80], "force": 1.12, "top_kmh": 110.0},
	"jeep": {"name": "Hill Jeep", "roof_y": 1.86, "cab": [-1.74, 0.75], "force": 1.25, "top_kmh": 90.0},
	"police": {"name": "Police Jeep", "roof_y": 1.86, "cab": [-1.74, 0.75], "force": 1.25, "top_kmh": 90.0},
	"motorcycle": {"name": "Himalayan Motorcycle", "roof_y": 1.18, "cab": [-0.5, 0.4], "force": 0.45, "top_kmh": 118.0},
}
## The model file of each kind, in assets/models/. The taxi's own is handled by TaxiVisuals.
const MODELS := {"hatch": "vehicles/hatchback", "sedan": "vehicles/sedan", "jeep": "vehicles/jeep", "police": "vehicles/police_jeep", "taxi": "vehicles/taxi", "motorcycle": "vehicles/motorcycle"}
const WHEEL_X := 0.74
const WHEEL_Z := 1.18
const WHEEL_R := 0.30

const _GLASS := Color(0.12, 0.18, 0.24)
const _DARK := Color(0.07, 0.07, 0.08)

static var _cache: Dictionary = {}
static var _material: StandardMaterial3D


## Shows a car on this node: the real model when there is one, else the built-in shape.
## The physics car has its own turning wheels, so it asks for a body without any.
static func show_on(mi: MeshInstance3D, kind: String, color: Color, with_wheels: bool = true) -> void:
	if ModelLibrary.has(MODELS[kind]):
		mi.mesh = ModelLibrary.mesh(MODELS[kind], with_wheels)
		ModelLibrary.paint(mi, color)
		return
	mi.mesh = get_mesh(kind, color, with_wheels)
	for i in range(mi.mesh.get_surface_count()):
		mi.set_surface_override_material(i, null)


static func get_mesh(kind: String, color: Color, with_wheels: bool = true) -> ArrayMesh:
	var key := "%s|%s|%s" % [kind, color.to_html(), with_wheels]
	if not _cache.has(key):
		_cache[key] = _build(kind, color, with_wheels)
	return _cache[key]


## A solid car: collisions use the traffic layer.
static func add_shape(body: CollisionObject3D) -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(1.54, 1.08, 3.55)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = 0.88
	body.add_child(shape)


static func _build(kind: String, color: Color, with_wheels: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind == "motorcycle":
		_build_motorcycle(st, color, with_wheels)
		st.set_material(_get_material())
		return st.commit()
	var spec: Dictionary = KINDS[kind]
	var roof: float = spec["roof_y"]
	var back: float = spec["cab"][0]
	var front: float = spec["cab"][1]
	add_body(st, color, 0.96 if roof > 1.8 else 0.90)
	_cabin(st, back, front, 0.90 if roof > 1.8 else 0.85, roof, color)
	# Lights
	for x in [-0.56, 0.56]:
		RoundMesh.ball(st, Vector3(x, 0.70, 1.735), Vector3(0.13, 0.085, 0.07), Color(1.0, 0.97, 0.88), 8)
		RoundMesh.ball(st, Vector3(x * 1.10, 0.74, -1.77), Vector3(0.085, 0.12, 0.05), Color(0.70, 0.07, 0.05), 8)
		RoundMesh.tube(st, [Vector3(x * 1.32, 0.98, front - 0.42), Vector3(x * 1.55, 1.01, front - 0.44)], [Vector2(0.05, 0.05), Vector2(0.06, 0.045)], color.darkened(0.2), 6)
	_block(st, Vector3(-0.22, 0.40, 1.84), Vector3(0.22, 0.50, 1.885), 0.0, 0.0, 0.0, Color(0.92, 0.92, 0.88))
	_block(st, Vector3(-0.22, 0.48, -1.875), Vector3(0.22, 0.58, -1.84), 0.0, 0.0, 0.0, Color(0.92, 0.92, 0.88))
	if kind == "jeep" or kind == "police":
		RoundMesh.tube(st, [Vector3(0, 0.88, -1.84), Vector3(0, 0.88, -2.02)], [Vector2(0.30, 0.30), Vector2(0.30, 0.30)], _DARK, 14)
	if kind == "police":
		_block(st, Vector3(-0.795, 0.60, -0.76), Vector3(0.795, 0.74, 0.76), 0.0, 0.0, 0.0, Color(0.05, 0.16, 0.50))
	if with_wheels:
		_add_wheels(st)
	st.set_material(_get_material())
	return st.commit()


static func _build_motorcycle(st: SurfaceTool, color: Color, with_wheels: bool) -> void:
	# Frame, engine block, fuel tank, seat & front fork
	_block(st, Vector3(-0.12, 0.34, -0.45), Vector3(0.12, 0.62, 0.45), 0.0, 0.0, 0.0, _DARK)
	RoundMesh.ball(st, Vector3(0.0, 0.72, 0.24), Vector3(0.16, 0.14, 0.28), color, 10)
	_block(st, Vector3(-0.11, 0.68, -0.52), Vector3(0.11, 0.78, -0.04), 0.0, 0.0, 0.0, Color(0.14, 0.13, 0.12))
	RoundMesh.tube(st, [Vector3(0.0, 0.32, 0.74), Vector3(0.0, 0.96, 0.48)], [Vector2(0.04, 0.04), Vector2(0.04, 0.04)], Color(0.75, 0.76, 0.78), 8)
	RoundMesh.tube(st, [Vector3(-0.34, 0.96, 0.48), Vector3(0.34, 0.96, 0.48)], [Vector2(0.025, 0.025), Vector2(0.025, 0.025)], _DARK, 8)
	RoundMesh.ball(st, Vector3(0.0, 0.86, 0.62), Vector3(0.09, 0.09, 0.08), Color(1.0, 0.97, 0.86), 8)
	if with_wheels:
		for wz in [-0.68, 0.74]:
			RoundMesh.tube(st, [Vector3(-0.07, 0.31, wz), Vector3(0.07, 0.31, wz)], [Vector2(0.31, 0.31), Vector2(0.31, 0.31)], _DARK, 12)
		# Seated rider with jacket & helmet (traffic motorcycles have riders)
		_block(st, Vector3(-0.17, 0.78, -0.34), Vector3(0.17, 1.32, -0.06), 0.0, 0.0, 0.0, Color(0.18, 0.28, 0.46))
		RoundMesh.ball(st, Vector3(0.0, 1.48, -0.14), Vector3(0.14, 0.15, 0.16), Color(0.86, 0.22, 0.16), 10)
		_block(st, Vector3(-0.14, 0.36, -0.28), Vector3(-0.06, 0.78, -0.12), 0.0, 0.0, 0.0, Color(0.15, 0.16, 0.20))
		_block(st, Vector3(0.06, 0.36, -0.28), Vector3(0.14, 0.78, -0.12), 0.0, 0.0, 0.0, Color(0.15, 0.16, 0.20))


## Four wheels standing still, for a parked taxi.
static func get_wheels() -> ArrayMesh:
	if not _cache.has("wheels"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_wheels(st)
		st.set_material(_get_material())
		_cache["wheels"] = st.commit()
	return _cache["wheels"]


static func _add_wheels(st: SurfaceTool) -> void:
	for x in [-WHEEL_X, WHEEL_X]:
		for z in [-WHEEL_Z, WHEEL_Z]:
			_wheel(st, Vector3(x, WHEEL_R, z))


static func _get_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.35
		_material.metallic = 0.15
	return _material


## The painted lower body with its bumpers and wheel arches. Also used for the taxi.
static func add_body(st: SurfaceTool, color: Color, deck_y: float) -> void:
	# Each slice: z, half width, underside, top
	var low := deck_y - 0.02
	_loft(st, [
		[-1.80, 0.64, 0.44, 0.76], [-1.75, 0.72, 0.34, low], [-1.55, 0.765, 0.30, deck_y + 0.01], [-0.6, 0.78, 0.28, deck_y + 0.01],
		[0.6, 0.78, 0.28, deck_y + 0.01], [1.05, 0.775, 0.29, deck_y - 0.01], [1.50, 0.75, 0.31, deck_y - 0.09], [1.72, 0.69, 0.36, deck_y - 0.17], [1.79, 0.58, 0.44, deck_y - 0.26],
	], 0.11, color)
	for end in [[1.60, 1.86], [-1.86, -1.60]]:
		_loft(st, [[end[0], 0.77, 0.29, 0.50], [end[0] + 0.05, 0.775, 0.28, 0.51], [end[1] - 0.06, 0.74, 0.28, 0.51], [end[1], 0.62, 0.31, 0.48]] if end[0] > 0.0
			else [[end[0], 0.62, 0.31, 0.48], [end[0] + 0.06, 0.74, 0.28, 0.51], [end[1] - 0.05, 0.775, 0.28, 0.51], [end[1], 0.77, 0.29, 0.50]], 0.05, _DARK.lightened(0.06))
	_block(st, Vector3(-0.36, 0.56, 1.70), Vector3(0.36, 0.67, 1.80), 0.02, 0.0, 0.02, _DARK)
	for x in [-1.0, 1.0]:
		for z in [-WHEEL_Z, WHEEL_Z]:
			var arch := Vector3(x * 0.72, WHEEL_R + 0.02, z)
			RoundMesh.tube(st, [arch, arch + Vector3(x * 0.066, 0, 0)], [Vector2(0.375, 0.375), Vector2(0.365, 0.365)], _DARK, 16)
		# Gaps around the doors, and the handles
		for z in [-0.78, 0.02, 0.76]:
			_block(st, Vector3(x * 0.779 - 0.004, 0.40, z - 0.006), Vector3(x * 0.779 + 0.004, deck_y - 0.07, z + 0.006), 0.0, 0.0, 0.0, color.darkened(0.55))
		for z in [-0.62, 0.18]:
			RoundMesh.tube(st, [Vector3(x * 0.785, deck_y - 0.13, z), Vector3(x * 0.785, deck_y - 0.13, z + 0.13)], [Vector2(0.012, 0.015), Vector2(0.012, 0.015)], _DARK, 5)


static func _cabin(st: SurfaceTool, back: float, front: float, y0: float, roof: float, color: Color) -> void:
	var wide := 0.71
	var top := 0.60
	var rear_in := 0.14 if roof > 1.45 else 0.46
	var glass := roof - 0.13
	# Glass box, slightly inside the painted frame
	var b := [Vector3(-wide, y0, back), Vector3(wide, y0, back), Vector3(wide, y0, front), Vector3(-wide, y0, front)]
	var t := [Vector3(-top - 0.03, glass, back + rear_in), Vector3(top + 0.03, glass, back + rear_in), Vector3(top + 0.03, glass, front - 0.52), Vector3(-top - 0.03, glass, front - 0.52)]
	var centre := Vector3(0, (y0 + roof) * 0.5, (back + front) * 0.5)
	for i in range(4):
		var j := (i + 1) % 4
		_quad(st, b[i], b[j], t[j], t[i], centre, _GLASS)
		RoundMesh.tube(st, [b[i], t[i]], [Vector2(0.045, 0.045), Vector2(0.04, 0.04)], color, 6)
	for x in [-1.0, 1.0]:
		var z := lerpf(back, front, 0.46)
		RoundMesh.tube(st, [Vector3(x * wide, y0, z), Vector3(x * (top + 0.03), glass, z - 0.02)], [Vector2(0.04, 0.02), Vector2(0.04, 0.02)], _DARK, 6)
	add_roof(st, back + rear_in - 0.05, front - 0.46, glass - 0.02, roof, top + 0.06, color)


static func add_roof(st: SurfaceTool, back: float, front: float, y0: float, y1: float, half_w: float, color: Color) -> void:
	_loft(st, [[back, half_w - 0.05, y0, y0 + 0.05], [back + 0.10, half_w, y0, y1 - 0.02], [(back + front) * 0.5, half_w, y0, y1], [front - 0.14, half_w, y0, y1 - 0.03], [front, half_w - 0.04, y0, y0 + 0.04]], 0.07, color)


## A smooth skin over slices of the car. A slice is z, half width, underside and top, with rounded corners.
static func _loft(st: SurfaceTool, slices: Array, corner: float, color: Color) -> void:
	var rings: Array = []
	for i in range(slices.size()):
		var c: Array = slices[i]
		var before: Array = slices[maxi(0, i - 1)]
		var after: Array = slices[mini(slices.size() - 1, i + 1)]
		var dz: float = after[0] - before[0]
		var r := minf(corner, (c[3] - c[2]) * 0.45)
		var ring: Array = []
		for q in range(4):
			for k in range(4):
				var a := (q + k / 3.0) * PI * 0.5
				var n := Vector3(cos(a), sin(a), 0.0)
				var sx := 1.0 if q == 0 or q == 3 else -1.0
				var up := q < 2
				var at := Vector3(sx * (c[1] - r), (c[3] - r) if up else (c[2] + r), c[0]) + n * r
				var grows: float = (after[1] - before[1]) * absf(n.x) + ((after[3] - before[3]) if up else (before[2] - after[2])) * absf(n.y)
				ring.append([at, (n - Vector3(0, 0, grows / dz)).normalized()])
		rings.append(ring)
	for i in range(rings.size() - 1):
		for s in range(16):
			var t := (s + 1) % 16
			RoundMesh._quad(st, rings[i][s], rings[i][t], rings[i + 1][t], rings[i + 1][s], color)
	for end in [[rings[0], Vector3.FORWARD, slices[0]], [rings[-1], Vector3.BACK, slices[-1]]]:
		var mid := Vector3(0, (end[2][2] + end[2][3]) * 0.5, end[2][0])
		for s in range(16):
			RoundMesh._face(st, [mid, end[1]], [end[0][s][0], end[1]], [end[0][(s + 1) % 16][0], end[1]], color)


## A box whose top can be pulled in at the sides, back and front.
static func _block(st: SurfaceTool, lo: Vector3, hi: Vector3, side_in: float, back_in: float, front_in: float, color: Color) -> void:
	var b := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(lo.x, lo.y, hi.z)]
	var t := [
		Vector3(lo.x + side_in, hi.y, lo.z + back_in), Vector3(hi.x - side_in, hi.y, lo.z + back_in),
		Vector3(hi.x - side_in, hi.y, hi.z - front_in), Vector3(lo.x + side_in, hi.y, hi.z - front_in),
	]
	var centre := (lo + hi) * 0.5
	_quad(st, t[0], t[1], t[2], t[3], centre, color)
	_quad(st, b[0], b[1], b[2], b[3], centre, color)
	for i in range(4):
		var j := (i + 1) % 4
		_quad(st, b[i], b[j], t[j], t[i], centre, color)


static func _wheel(st: SurfaceTool, centre: Vector3) -> void:
	var out := signf(centre.x)
	var w := Vector3(0.095, 0, 0)
	RoundMesh.tube(st, [centre - w, centre - w * 0.7, centre + w * 0.7, centre + w], [Vector2(0.27, 0.27), Vector2(WHEEL_R, WHEEL_R), Vector2(WHEEL_R, WHEEL_R), Vector2(0.27, 0.27)], _DARK, 16)
	RoundMesh.tube(st, [centre, centre + w * 1.06 * out], [Vector2(0.185, 0.185), Vector2(0.18, 0.18)], Color(0.62, 0.64, 0.66), 12)
	RoundMesh.tube(st, [centre, centre + w * 1.16 * out], [Vector2(0.05, 0.05), Vector2(0.045, 0.045)], Color(0.25, 0.26, 0.28), 8)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, centre: Vector3, color: Color) -> void:
	_tri(st, a, b, c, centre, color)
	_tri(st, a, c, d, centre, color)


## Adds a triangle facing away from the centre of its part (front faces are clockwise).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, centre: Vector3, color: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	if n.dot((a + b + c) / 3.0 - centre) < 0.0:
		var swap := b
		b = c
		c = swap
		n = -n
	for v in [a, b, c]:
		st.set_color(color)
		st.set_normal(n.normalized())
		st.add_vertex(v)
