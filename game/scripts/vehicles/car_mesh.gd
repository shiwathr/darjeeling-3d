class_name CarMesh
extends RefCounted
## Low-poly cars built as one mesh each, so a phone draws a whole car in a single call. Front is +Z.

const KINDS := {
	"hatch": {"name": "Hatchback", "roof_y": 1.58, "cab": [-1.70, 0.95], "force": 1.0, "top_kmh": 95.0},
	"sedan": {"name": "Sedan", "roof_y": 1.40, "cab": [-1.15, 0.80], "force": 1.12, "top_kmh": 110.0},
	"jeep": {"name": "Hill Jeep", "roof_y": 1.86, "cab": [-1.74, 0.75], "force": 1.25, "top_kmh": 90.0},
	"police": {"name": "Police Jeep", "roof_y": 1.86, "cab": [-1.74, 0.75], "force": 1.25, "top_kmh": 90.0},
}
const WHEEL_X := 0.74
const WHEEL_Z := 1.18
const WHEEL_R := 0.30

const _GLASS := Color(0.12, 0.18, 0.24)
const _DARK := Color(0.07, 0.07, 0.08)

static var _cache: Dictionary = {}
static var _material: StandardMaterial3D


## The physics car has its own turning wheels, so it asks for a body without any.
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
	var spec: Dictionary = KINDS[kind]
	var roof: float = spec["roof_y"]
	var back: float = spec["cab"][0]
	var front: float = spec["cab"][1]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Lower body, bumpers and bonnet
	_block(st, Vector3(-0.76, 0.32, -1.78), Vector3(0.76, 0.92, 1.78), 0.04, 0.04, 0.10, color)
	_block(st, Vector3(-0.74, 0.30, 1.72), Vector3(0.74, 0.50, 1.86), 0.0, 0.0, 0.0, _DARK)
	_block(st, Vector3(-0.74, 0.30, -1.86), Vector3(0.74, 0.50, -1.72), 0.0, 0.0, 0.0, _DARK)
	# Windows, then the roof above them
	_block(st, Vector3(-0.71, 0.92, back), Vector3(0.71, roof - 0.08, front), 0.10, 0.14, 0.46, _GLASS)
	_block(st, Vector3(-0.62, roof - 0.10, back + 0.13), Vector3(0.62, roof, front - 0.42), 0.03, 0.03, 0.03, color)
	# Pillars between the windows
	for z in [back + 0.20, (back + front) * 0.5 - 0.1]:
		_block(st, Vector3(-0.72, 0.90, z), Vector3(0.72, roof - 0.06, z + 0.09), 0.10, 0.0, 0.0, color)
	# Lights
	for x in [-0.55, 0.55]:
		_block(st, Vector3(x - 0.14, 0.62, 1.70), Vector3(x + 0.14, 0.78, 1.80), 0.0, 0.0, 0.0, Color(1.0, 0.97, 0.85))
		_block(st, Vector3(x - 0.12, 0.66, -1.80), Vector3(x + 0.12, 0.84, -1.70), 0.0, 0.0, 0.0, Color(0.75, 0.08, 0.06))
	if kind == "jeep" or kind == "police":
		_block(st, Vector3(-0.34, 0.50, -2.02), Vector3(0.34, 1.12, -1.80), 0.0, 0.0, 0.0, _DARK)
	if kind == "police":
		_block(st, Vector3(-0.775, 0.60, -1.60), Vector3(0.775, 0.74, 1.60), 0.0, 0.0, 0.0, Color(0.05, 0.16, 0.50))
	if with_wheels:
		for x in [-WHEEL_X, WHEEL_X]:
			for z in [-WHEEL_Z, WHEEL_Z]:
				_wheel(st, Vector3(x, WHEEL_R, z))
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.35
		_material.metallic = 0.15
	st.set_material(_material)
	return st.commit()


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
	const SIDES := 10
	for i in range(SIDES):
		var a := Vector3(0.0, cos(TAU * i / SIDES), sin(TAU * i / SIDES)) * WHEEL_R
		var b := Vector3(0.0, cos(TAU * (i + 1) / SIDES), sin(TAU * (i + 1) / SIDES)) * WHEEL_R
		var w := Vector3(0.10, 0.0, 0.0)
		_quad(st, centre + a - w, centre + b - w, centre + b + w, centre + a + w, centre, _DARK)
		for side in [-1.0, 1.0]:
			_tri(st, centre + w * side, centre + a + w * side, centre + b + w * side, centre, _DARK)
			var rim: Vector3 = w * side * 1.05
			_tri(st, centre + rim, centre + a * 0.55 + rim, centre + b * 0.55 + rim, centre, Color(0.72, 0.74, 0.77))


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
