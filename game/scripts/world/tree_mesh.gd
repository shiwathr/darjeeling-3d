class_name TreeMesh
extends RefCounted
## Dhupi (cedar) trees, leafy trees and bushes, each built as one mesh so a phone draws a whole wood in one call.
## Leaves are darker inside and below and lighter at the tips.

## Models in assets/models/nature/. The first name takes the place of the built-in plant, the others are mixed in.
const MODELS := {"cedar": ["cedar", "pine"], "leafy": ["leafy_tree"], "bush": ["bush", "tea_bush", "rock"]}

static var _cache: Dictionary = {}


## What a kind of plant can look like: a list of {near, far, own}. "own" models bring their own material.
## Must be called on the main thread, before the map pieces are built.
static func looks(kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for file: String in MODELS[kind]:
		var id := "nature/" + file
		if ModelLibrary.has(id):
			var far := ModelLibrary.mesh(id + "_far")
			out.append({"near": _solid_leaves(ModelLibrary.mesh(id)), "far": _solid_leaves(far) if far != null else get_mesh(kind, true), "own": true, "own_far": far != null})
		elif file == MODELS[kind][0]:
			out.append({"near": get_mesh(kind, false), "far": get_mesh(kind, true), "own": false, "own_far": false})
	return out


## Half see-through leaves are slow and flicker on phones: each dot of a leaf is either there or not.
static func _solid_leaves(mesh: ArrayMesh) -> ArrayMesh:
	for i in range(mesh.get_surface_count()):
		var mat := mesh.surface_get_material(i) as BaseMaterial3D
		if mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.4
	return mesh


## kind: "cedar", "leafy" or "bush". The far versions keep the shape with far fewer triangles.
static func get_mesh(kind: String, far: bool) -> ArrayMesh:
	var key := "%s_%s" % [kind, far]
	if not _cache.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			"cedar": _cedar(st, far)
			"leafy": _leafy(st, far)
			_: _blob(st, Vector3(0, 0.42, 0), Vector3(0.95, 0.62, 0.95), 5 if far else 7, Color(0.27, 0.35, 0.17), 7)
		_cache[key] = st.commit()
	return _cache[key]


static func _cedar(st: SurfaceTool, far: bool) -> void:
	var tiers := 2 if far else 6
	var sides := 5 if far else 12
	if not far:
		_trunk(st, 0.24, 0.10, 7.0, 5)
	for i in range(tiers):
		var k := float(i) / tiers
		var low := lerpf(1.3, 9.2, k) if not far else lerpf(1.3, 5.2, k)
		var high := low + (3.5 - 1.1 * k if not far else (6.4 - 0.6 * k))
		var wide := lerpf(2.35, 0.75, k) if not far else lerpf(2.1, 1.35, k)
		var dark := Color(0.10, 0.17, 0.11).lerp(Color(0.15, 0.24, 0.14), k)
		var tip := Color(0.21, 0.33, 0.17).lerp(Color(0.30, 0.42, 0.21), k)
		for s in range(sides):
			var rim: Array[Vector3] = []
			for e in [s, s + 1]:
				var n: int = e % sides
				# Branch ends stick out and hang down between the gaps
				var out := 1.0 if n % 2 == 0 or far else 0.66
				out *= 1.0 + 0.16 * sin(n * 2.4 + i * 1.9)
				var a := TAU * n / sides + i * 0.7
				rim.append(Vector3(cos(a) * wide * out, low - (0.34 if out > 0.85 else 0.0) + 0.12 * sin(n * 3.1 + i), sin(a) * wide * out))
			_leaf_tri(st, Vector3(0, high, 0), rim[0], rim[1], [dark.lerp(tip, 0.25), tip, tip], Vector3(0, low - 1.0, 0))


static func _leafy(st: SurfaceTool, far: bool) -> void:
	var green := Color(0.28, 0.37, 0.16)
	if far:
		_blob(st, Vector3(0, 4.3, 0), Vector3(2.3, 2.2, 2.3), 5, green, 3)
		return
	_trunk(st, 0.22, 0.12, 3.6, 5)
	_blob(st, Vector3(0, 4.5, 0.1), Vector3(1.9, 1.7, 1.8), 8, green, 1)
	_blob(st, Vector3(1.25, 3.6, 0.4), Vector3(1.35, 1.1, 1.3), 6, green.darkened(0.08), 2)
	_blob(st, Vector3(-1.1, 3.8, -0.7), Vector3(1.4, 1.2, 1.35), 6, green.lightened(0.04), 4)
	_blob(st, Vector3(-0.2, 3.4, 1.2), Vector3(1.2, 1.0, 1.1), 6, green.darkened(0.04), 5)


static func _trunk(st: SurfaceTool, low_r: float, high_r: float, h: float, sides: int) -> void:
	var bark := Color(0.27, 0.21, 0.16)
	for s in range(sides):
		var a := Vector3(cos(TAU * s / sides), 0, sin(TAU * s / sides))
		var b := Vector3(cos(TAU * (s + 1) / sides), 0, sin(TAU * (s + 1) / sides))
		var top := Vector3(0, h, 0)
		var down := Vector3(0, -1.0, 0)  # Into the ground, so no root floats on a slope
		var cols := [bark.darkened(0.25), bark.darkened(0.25), bark]
		_leaf_tri(st, a * low_r + down, b * low_r + down, a * high_r + top, cols, down)
		_leaf_tri(st, b * low_r + down, b * high_r + top, a * high_r + top, [bark.darkened(0.25), bark, bark], down)


## An uneven ball of leaves
static func _blob(st: SurfaceTool, at: Vector3, size: Vector3, sides: int, color: Color, shape: int) -> void:
	var rings := maxi(3, sides / 2 + 1)
	var pts: Array = []
	for r in range(rings + 1):
		var row: Array[Vector3] = []
		for s in range(sides):
			var lat := PI * r / rings
			var a := TAU * (s + 0.5 * (r % 2)) / sides
			var bump := 1.0 + 0.17 * sin(s * 2.3 + r * 3.7 + shape * 1.7)
			row.append(at + Vector3(sin(lat) * cos(a), cos(lat), sin(lat) * sin(a)) * size * bump)
		pts.append(row)
	for r in range(rings):
		for s in range(sides):
			var n := (s + 1) % sides
			var up := 1.0 - float(r) / rings
			var hi := color.lerp(Color(0.42, 0.50, 0.24), up * 0.55)
			var lo := color.darkened(0.42 - up * 0.42)
			if r > 0:
				_leaf_tri(st, pts[r][s], pts[r][n], pts[r + 1][s], [hi, hi, lo], at)
			if r < rings - 1:
				_leaf_tri(st, pts[r][n], pts[r + 1][n], pts[r + 1][s], [hi, lo, lo], at)


## Light falls on leaves as on a round crown, not as on flat paper: normals point away from the middle.
static func _leaf_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, colors: Array, middle: Vector3) -> void:
	var corners := [[a, colors[0]], [b, colors[1]], [c, colors[2]]]
	if (c - a).cross(b - a).dot((a + b + c) / 3.0 - middle) < 0.0:
		corners = [corners[0], corners[2], corners[1]]
	for v in corners:
		var out: Vector3 = v[0] - middle
		st.set_color(v[1])
		st.set_normal((Vector3(out.x, out.y * 0.6, out.z).normalized() + Vector3.UP * 0.25).normalized())
		st.add_vertex(v[0])
