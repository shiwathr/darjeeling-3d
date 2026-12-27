class_name AnimalMesh
extends RefCounted
## Rounded dogs, cats and eagles, facing +Z. Parts that move are separate meshes with their joint at the origin.

static var _cache: Dictionary = {}


static func get_mesh(part: String, coat: Color) -> ArrayMesh:
	var key := part + coat.to_html()
	if not _cache.has(key):
		var st := RoundMesh.start()
		match part:
			"dog": _dog(st, coat, false)
			"dog_whole": _dog(st, coat, true)
			"dog_leg": _leg(st, Vector3.ZERO, 0.36, 0.052, coat)
			"dog_tail": RoundMesh.tube(st, [Vector3.ZERO, Vector3(0, 0.12, -0.10), Vector3(0, 0.26, -0.06)], [Vector2(0.045, 0.045), Vector2(0.060, 0.060), Vector2(0.020, 0.020)], coat.lightened(0.15), 7)
			"cat": _cat(st, coat, false)
			"cat_whole": _cat(st, coat, true)
			"cat_leg": _leg(st, Vector3.ZERO, 0.21, 0.030, coat.lightened(0.35))
			"cat_tail": RoundMesh.tube(st, [Vector3.ZERO, Vector3(0, 0.16, -0.10), Vector3(0, 0.36, -0.08)], [Vector2(0.022, 0.022), Vector2(0.024, 0.024), Vector2(0.012, 0.012)], coat, 6)
			"eagle": _eagle(st, coat)
			"wing_left": _wing(st, 1.0, coat)
			"wing_right": _wing(st, -1.0, coat)
		_cache[key] = RoundMesh.finish(st)
	return _cache[key]


static func _leg(st: SurfaceTool, top: Vector3, length: float, r: float, coat: Color) -> void:
	RoundMesh.tube(st, [top + Vector3(0, 0.06, 0), top + Vector3(0, -length * 0.45, -0.01), top + Vector3(0, -length + 0.02, 0)], [Vector2(r * 1.4, r * 1.6), Vector2(r * 0.9, r), Vector2(r * 0.7, r * 0.8)], coat, 7)
	RoundMesh.ball(st, top + Vector3(0, -length + 0.025, r * 0.5), Vector3(r, r * 0.6, r * 1.3), coat.darkened(0.25), 6)


static func _dog(st: SurfaceTool, coat: Color, whole: bool) -> void:
	var pale := coat.lerp(Color(0.94, 0.88, 0.78), 0.65)
	var dark := Color(0.12, 0.09, 0.08)
	RoundMesh.tube(st, [Vector3(0, 0.50, -0.40), Vector3(0, 0.50, -0.30), Vector3(0, 0.50, 0.0), Vector3(0, 0.51, 0.24), Vector3(0, 0.55, 0.36)], [Vector2(0.06, 0.07), Vector2(0.13, 0.14), Vector2(0.135, 0.15), Vector2(0.155, 0.18), Vector2(0.10, 0.12)], coat, 10)
	RoundMesh.ball(st, Vector3(0, 0.46, 0.30), Vector3(0.12, 0.15, 0.12), pale, 8)
	RoundMesh.tube(st, [Vector3(0, 0.54, 0.28), Vector3(0, 0.72, 0.42)], [Vector2(0.12, 0.13), Vector2(0.085, 0.095)], coat, 8)
	RoundMesh.ball(st, Vector3(0, 0.76, 0.45), Vector3(0.105, 0.10, 0.12), coat, 9)
	RoundMesh.tube(st, [Vector3(0, 0.735, 0.50), Vector3(0, 0.725, 0.64)], [Vector2(0.058, 0.055), Vector2(0.036, 0.034)], pale, 7)
	RoundMesh.ball(st, Vector3(0, 0.742, 0.65), Vector3(0.022, 0.018, 0.018), dark, 6)
	for x in [-1.0, 1.0]:
		RoundMesh.ball(st, Vector3(x * 0.046, 0.785, 0.548), Vector3(0.013, 0.013, 0.010), dark, 5)
		RoundMesh.tube(st, [Vector3(x * 0.070, 0.82, 0.42), Vector3(x * 0.092, 0.93, 0.41)], [Vector2(0.036, 0.020), Vector2(0.008, 0.006)], coat.darkened(0.35), 5)
		if whole:
			for z in [-0.28, 0.24]:
				_leg(st, Vector3(x * 0.09, 0.38, z), 0.36, 0.05, coat)
	if whole:
		RoundMesh.tube(st, [Vector3(0, 0.56, -0.38), Vector3(0, 0.70, -0.48), Vector3(0, 0.82, -0.42)], [Vector2(0.045, 0.045), Vector2(0.060, 0.060), Vector2(0.020, 0.020)], coat.lightened(0.15), 7)


static func _cat(st: SurfaceTool, coat: Color, whole: bool) -> void:
	var pale := coat.lightened(0.55)
	RoundMesh.tube(st, [Vector3(0, 0.29, -0.27), Vector3(0, 0.29, -0.20), Vector3(0, 0.30, 0.0), Vector3(0, 0.30, 0.18), Vector3(0, 0.33, 0.24)], [Vector2(0.04, 0.05), Vector2(0.080, 0.090), Vector2(0.078, 0.088), Vector2(0.080, 0.092), Vector2(0.055, 0.065)], coat, 9)
	RoundMesh.ball(st, Vector3(0, 0.42, 0.28), Vector3(0.076, 0.068, 0.072), coat, 9)
	RoundMesh.ball(st, Vector3(0, 0.396, 0.335), Vector3(0.036, 0.026, 0.028), pale, 6)
	for x in [-1.0, 1.0]:
		RoundMesh.ball(st, Vector3(x * 0.030, 0.436, 0.342), Vector3(0.011, 0.012, 0.008), Color(0.36, 0.44, 0.14), 5)
		RoundMesh.tube(st, [Vector3(x * 0.044, 0.465, 0.27), Vector3(x * 0.054, 0.535, 0.27)], [Vector2(0.026, 0.014), Vector2(0.004, 0.004)], coat.darkened(0.15), 5)
		if whole:
			for z in [-0.18, 0.17]:
				_leg(st, Vector3(x * 0.055, 0.22, z), 0.21, 0.028, coat)
	if whole:
		RoundMesh.tube(st, [Vector3(0, 0.33, -0.25), Vector3(0, 0.48, -0.36), Vector3(0, 0.66, -0.34)], [Vector2(0.022, 0.022), Vector2(0.024, 0.024), Vector2(0.012, 0.012)], coat, 6)


static func _eagle(st: SurfaceTool, coat: Color) -> void:
	var gold := Color(0.62, 0.45, 0.22)
	RoundMesh.tube(st, [Vector3(0, 0.30, -0.42), Vector3(0, 0.31, -0.22), Vector3(0, 0.32, 0.06), Vector3(0, 0.34, 0.26), Vector3(0, 0.37, 0.38)], [Vector2(0.05, 0.04), Vector2(0.11, 0.10), Vector2(0.145, 0.13), Vector2(0.11, 0.10), Vector2(0.065, 0.065)], coat, 10)
	RoundMesh.ball(st, Vector3(0, 0.39, 0.43), Vector3(0.068, 0.066, 0.085), gold, 8)
	RoundMesh.tube(st, [Vector3(0, 0.385, 0.49), Vector3(0, 0.375, 0.545), Vector3(0, 0.35, 0.565)], [Vector2(0.026, 0.026), Vector2(0.017, 0.019), Vector2(0.004, 0.004)], Color(0.86, 0.68, 0.20), 6)
	for x in [-1.0, 1.0]:
		RoundMesh.ball(st, Vector3(x * 0.050, 0.405, 0.465), Vector3(0.010, 0.010, 0.010), Color(0.08, 0.06, 0.04), 4)
	for i in range(5):  # Tail feathers
		var a := (i - 2) * 0.17
		RoundMesh.tube(st, [Vector3(sin(a) * 0.05, 0.30, -0.36), Vector3(sin(a) * 0.46, 0.29, -0.36 - cos(a) * 0.40)], [Vector2(0.035, 0.010), Vector2(0.052, 0.005)], coat.lightened(0.08 * (i % 2)), 4)


## Broad near the body, with spread feathers at the tip.
static func _wing(st: SurfaceTool, side: float, coat: Color) -> void:
	RoundMesh.tube(st, [Vector3(0, 0, 0.04), Vector3(side * 0.45, 0.05, 0.07), Vector3(side * 0.85, 0.05, 0.03)], [Vector2(0.035, 0.09), Vector2(0.030, 0.08), Vector2(0.015, 0.05)], coat, 6)
	for i in range(13):
		var k := i / 12.0
		var root := Vector3(side * lerpf(0.06, 0.84, k), 0.03, 0.03)
		var turn := lerpf(0.05, 1.25, pow(k, 2.2))
		var tip := root + Vector3(side * sin(turn), 0.0, -cos(turn)) * lerpf(0.36, 0.50, k) + Vector3(0, 0.05 * k, 0)
		RoundMesh.tube(st, [root, root.lerp(tip, 0.6), tip], [Vector2(0.042, 0.008), Vector2(0.048, 0.006), Vector2(0.018, 0.004)], coat.lightened(0.05 + 0.08 * (i % 2)) if i < 8 else coat.darkened(0.25), 4)
