class_name RoundMesh
extends RefCounted
## Builds rounded shapes for people, animals and cars out of rings, with their colours in the mesh.

static var _paint: StandardMaterial3D


## One material for everything drawn this way.
static func material() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 0.85
	return _paint


## A tube through the points. Each radius is sideways (x) and towards the front (y). The ends are closed.
static func tube(st: SurfaceTool, points: Array, radii: Array, color: Color, sides: int = 8) -> void:
	var along: Vector3 = (points[-1] - points[0]).normalized()
	var front := Vector3.BACK if absf(along.z) < 0.8 else Vector3.UP
	var side := along.cross(front).normalized()
	front = side.cross(along).normalized()
	var rings: Array = []
	for i in range(points.size()):
		var ring: Array = []
		var r: Vector2 = radii[i]
		var lo := maxi(0, i - 1)
		var hi := mini(points.size() - 1, i + 1)
		var narrows: float = (radii[lo].x - radii[hi].x) / maxf(0.01, points[lo].distance_to(points[hi]))
		for s in range(sides):
			var a := TAU * s / sides
			var out: Vector3 = side * cos(a) * r.x + front * sin(a) * r.y
			var n: Vector3 = (side * cos(a) / maxf(r.x, 0.001) + front * sin(a) / maxf(r.y, 0.001)).normalized() + along * narrows
			ring.append([points[i] + out, n.normalized()])
		rings.append(ring)
	for i in range(rings.size() - 1):
		for s in range(sides):
			var t := (s + 1) % sides
			_quad(st, rings[i][s], rings[i][t], rings[i + 1][t], rings[i + 1][s], color)
	for end in [[rings[0], -along, points[0]], [rings[-1], along, points[-1]]]:
		for s in range(sides):
			var t := (s + 1) % sides
			_face(st, [end[2], end[1]], [end[0][s][0], end[1]], [end[0][t][0], end[1]], color)


## A ball with its own size in each direction.
static func ball(st: SurfaceTool, at: Vector3, size: Vector3, color: Color, sides: int = 8) -> void:
	var rows := maxi(4, sides / 2 + 1)
	var pts: Array = []
	for r in range(rows + 1):
		var row: Array = []
		for s in range(sides):
			var lat := PI * r / rows
			var a := TAU * s / sides
			var d := Vector3(sin(lat) * cos(a), cos(lat), sin(lat) * sin(a))
			row.append([at + d * size, (d / size).normalized()])
		pts.append(row)
	for r in range(rows):
		for s in range(sides):
			var t := (s + 1) % sides
			_quad(st, pts[r][s], pts[r][t], pts[r + 1][t], pts[r + 1][s], color)


static func _quad(st: SurfaceTool, a: Array, b: Array, c: Array, d: Array, color: Color) -> void:
	_face(st, a, b, c, color)
	_face(st, a, c, d, color)


## A corner is its place and its normal. Turns the triangle so its front looks along the normals.
static func _face(st: SurfaceTool, a: Array, b: Array, c: Array, color: Color) -> void:
	var n: Vector3 = (c[0] - a[0]).cross(b[0] - a[0])
	if n.length_squared() < 1e-12:
		return
	if n.dot(a[1] + b[1] + c[1]) < 0.0:
		var swap := b
		b = c
		c = swap
	for v in [a, b, c]:
		st.set_color(color)
		st.set_normal(v[1])
		st.add_vertex(v[0])


static func start() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func finish(st: SurfaceTool) -> ArrayMesh:
	st.set_material(material())
	return st.commit()
