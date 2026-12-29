class_name PersonMesh
extends RefCounted
## A clothed person about 1.7 m tall, with feet at the origin, facing +Z.
## A look can hold "jacket", "trousers", "hair", "skin", "skirt", "scarf", "hat" and "pack" colours.

const HIP := Vector3(0.095, 0.86, 0.0)
const SHOULDER := Vector3(0.205, 1.36, 0.0)
const KNEE_Y := -0.42  # Below the hip
const ELBOW_Y := -0.26  # Below the shoulder

static var _cache: Dictionary = {}


## "body", or "thigh", "shin", "upper_arm" and "forearm" with the joint at the origin ("_left" for the arm on the -x side),
## or "walker": all in one, whose shader moves the limbs.
static func get_mesh(part: String, look: Dictionary) -> ArrayMesh:
	var key := part + str(look)
	if not _cache.has(key):
		var st := RoundMesh.start()
		match part:
			"body": _body(st, look)
			"thigh": _thigh(st, look)
			"shin": _shin(st, look)
			"upper_arm": _upper_arm(st, look, 1.0)
			"upper_arm_left": _upper_arm(st, look, -1.0)
			"forearm": _forearm(st, look, 1.0)
			"forearm_left": _forearm(st, look, -1.0)
			"walker":
				st.set_uv(Vector2.ZERO)
				_body(st, look)
				for side in [-1.0, 1.0]:
					# The shader reads which way a limb swings and where its joint is
					st.set_uv(Vector2(side, HIP.y))
					_leg(st, look, HIP * Vector3(side, 1, 1))
					st.set_uv(Vector2(-side, SHOULDER.y))
					_arm(st, look, SHOULDER * Vector3(side, 1, 1), side)
		_cache[key] = RoundMesh.finish(st)
	return _cache[key]


static func _color(look: Dictionary, name: String, otherwise: String) -> Color:
	return Color(String(look.get(name, otherwise)))


static func _body(st: SurfaceTool, look: Dictionary) -> void:
	var jacket := _color(look, "jacket", "24487a")
	var skin := _color(look, "skin", "b98a66")
	var hair := _color(look, "hair", "241a17")
	var trousers := _color(look, "trousers", "2e3138")
	RoundMesh.tube(st, [Vector3(0, 0.76, 0), Vector3(0, 0.90, 0)], [Vector2(0.150, 0.110), Vector2(0.158, 0.112)], trousers, 10)
	# Jacket: hem, waist, chest, shoulders, collar
	RoundMesh.tube(st, [Vector3(0, 0.82, 0), Vector3(0, 0.90, 0), Vector3(0, 1.02, 0), Vector3(0, 1.22, 0.01), Vector3(0, 1.34, 0.0), Vector3(0, 1.405, -0.005), Vector3(0, 1.45, -0.005)],
		[Vector2(0.176, 0.130), Vector2(0.172, 0.128), Vector2(0.160, 0.118), Vector2(0.192, 0.134), Vector2(0.196, 0.116), Vector2(0.130, 0.090), Vector2(0.072, 0.072)], jacket, 12)
	RoundMesh.tube(st, [Vector3(0, 0.83, 0.127), Vector3(0, 1.02, 0.116), Vector3(0, 1.22, 0.142), Vector3(0, 1.36, 0.108)], [Vector2(0.007, 0.005), Vector2(0.007, 0.005), Vector2(0.007, 0.005), Vector2(0.007, 0.005)], jacket.darkened(0.45), 4)
	RoundMesh.tube(st, [Vector3(0, 1.40, 0), Vector3(0, 1.53, 0.008)], [Vector2(0.052, 0.054), Vector2(0.050, 0.052)], skin, 8)
	# Head: jaw, cheeks and skull
	RoundMesh.ball(st, Vector3(0, 1.605, 0.008), Vector3(0.078, 0.112, 0.094), skin, 10)
	RoundMesh.ball(st, Vector3(0, 1.545, 0.030), Vector3(0.050, 0.046, 0.056), skin, 8)
	RoundMesh.ball(st, Vector3(0, 1.590, 0.104), Vector3(0.012, 0.022, 0.016), skin.darkened(0.06), 6)
	for x in [-0.030, 0.030]:
		RoundMesh.ball(st, Vector3(x, 1.618, 0.093), Vector3(0.011, 0.008, 0.008), Color(0.10, 0.07, 0.06), 5)
		RoundMesh.ball(st, Vector3(x, 1.640, 0.093), Vector3(0.018, 0.004, 0.007), hair, 4)
		RoundMesh.ball(st, Vector3(signf(x) * 0.078, 1.600, 0.004), Vector3(0.012, 0.026, 0.018), skin.darkened(0.08), 5)
	RoundMesh.ball(st, Vector3(0, 1.555, 0.082), Vector3(0.022, 0.006, 0.008), skin.darkened(0.35), 5)
	RoundMesh.ball(st, Vector3(0, 1.650, -0.014), Vector3(0.087, 0.088, 0.100), hair, 10)
	if look.has("skirt"):
		var skirt := _color(look, "skirt", "")
		RoundMesh.tube(st, [Vector3(0, 0.26, 0), Vector3(0, 0.55, 0), Vector3(0, 0.90, 0)], [Vector2(0.215, 0.185), Vector2(0.200, 0.160), Vector2(0.168, 0.122)], skirt, 12)
		RoundMesh.tube(st, [Vector3(0, 1.30, -0.112), Vector3(0, 1.48, -0.090), Vector3(0, 1.66, -0.060)], [Vector2(0.050, 0.026), Vector2(0.074, 0.040), Vector2(0.080, 0.050)], hair, 8)
	if look.has("scarf"):
		RoundMesh.tube(st, [Vector3(0, 1.385, 0), Vector3(0, 1.425, 0.004), Vector3(0, 1.475, 0.006)], [Vector2(0.096, 0.090), Vector2(0.104, 0.098), Vector2(0.076, 0.078)], _color(look, "scarf", ""), 10)
	if look.has("hat"):
		var hat := _color(look, "hat", "")
		RoundMesh.tube(st, [Vector3(0, 1.665, -0.010), Vector3(0, 1.750, -0.016), Vector3(0, 1.775, -0.018)], [Vector2(0.093, 0.106), Vector2(0.086, 0.098), Vector2(0.050, 0.060)], hat, 10)
	if look.has("pack"):
		var pack := _color(look, "pack", "")
		RoundMesh.tube(st, [Vector3(0, 0.94, -0.19), Vector3(0, 1.00, -0.20), Vector3(0, 1.28, -0.195), Vector3(0, 1.38, -0.17)], [Vector2(0.10, 0.05), Vector2(0.145, 0.085), Vector2(0.135, 0.080), Vector2(0.080, 0.045)], pack, 10)


static func _leg(st: SurfaceTool, look: Dictionary, hip: Vector3) -> void:
	var trousers := _color(look, "trousers", "2e3138")
	RoundMesh.tube(st, [hip, hip + Vector3(0, -0.18, 0.004), hip + Vector3(0, -0.42, 0.006), hip + Vector3(0, -0.60, -0.004), hip + Vector3(0, -0.79, 0)],
		[Vector2(0.080, 0.092), Vector2(0.078, 0.088), Vector2(0.060, 0.066), Vector2(0.057, 0.062), Vector2(0.050, 0.055)], trousers, 8)
	RoundMesh.ball(st, hip + Vector3(0, -0.815, 0.045), Vector3(0.046, 0.045, 0.118), Color(0.13, 0.11, 0.10), 8)


static func _thigh(st: SurfaceTool, look: Dictionary) -> void:
	var trousers := _color(look, "trousers", "2e3138")
	RoundMesh.ball(st, Vector3.ZERO, Vector3(0.080, 0.080, 0.090), trousers, 8)
	RoundMesh.tube(st, [Vector3.ZERO, Vector3(0, -0.18, 0.004), Vector3(0, KNEE_Y, 0.004)],
		[Vector2(0.080, 0.092), Vector2(0.078, 0.088), Vector2(0.060, 0.066)], trousers, 8)


static func _shin(st: SurfaceTool, look: Dictionary) -> void:
	var trousers := _color(look, "trousers", "2e3138")
	RoundMesh.ball(st, Vector3(0, 0, 0.004), Vector3(0.061, 0.064, 0.068), trousers, 8)
	RoundMesh.tube(st, [Vector3(0, 0, 0.004), Vector3(0, -0.18, -0.006), Vector3(0, -0.37, 0)],
		[Vector2(0.060, 0.066), Vector2(0.057, 0.062), Vector2(0.050, 0.055)], trousers, 8)
	RoundMesh.ball(st, Vector3(0, -0.395, 0.045), Vector3(0.046, 0.045, 0.118), Color(0.13, 0.11, 0.10), 8)


static func _upper_arm(st: SurfaceTool, look: Dictionary, side: float) -> void:
	var out := Vector3(side, 0, 0)
	var jacket := _color(look, "jacket", "24487a")
	RoundMesh.ball(st, Vector3(0, -0.038, 0) - out * 0.014, Vector3(0.057, 0.058, 0.062), jacket, 8)
	RoundMesh.tube(st, [Vector3(0, -0.045, 0) - out * 0.010, Vector3(0, ELBOW_Y, -0.006) + out * 0.016], [Vector2(0.056, 0.060), Vector2(0.047, 0.050)], jacket, 8)


## Its elbow is at the origin.
static func _forearm(st: SurfaceTool, look: Dictionary, side: float) -> void:
	var out := Vector3(side, 0, 0)
	var jacket := _color(look, "jacket", "24487a")
	RoundMesh.ball(st, Vector3.ZERO, Vector3(0.047, 0.050, 0.050), jacket, 8)
	RoundMesh.tube(st, [Vector3.ZERO, Vector3(0, -0.22, 0.012) + out * 0.010], [Vector2(0.047, 0.050), Vector2(0.038, 0.040)], jacket, 8)
	RoundMesh.ball(st, Vector3(0, -0.275, 0.018) + out * 0.012, Vector3(0.022, 0.058, 0.034), _color(look, "skin", "b98a66"), 6)


static func _arm(st: SurfaceTool, look: Dictionary, shoulder: Vector3, side: float) -> void:
	var out := Vector3(side, 0, 0)
	var jacket := _color(look, "jacket", "24487a")
	RoundMesh.tube(st, [shoulder + Vector3(0, 0.030, 0) - out * 0.03, shoulder + Vector3(0, -0.01, 0) + out * 0.004, shoulder + Vector3(0, -0.26, -0.006) + out * 0.032, shoulder + Vector3(0, -0.48, 0.022) + out * 0.045],
		[Vector2(0.034, 0.040), Vector2(0.056, 0.060), Vector2(0.047, 0.050), Vector2(0.038, 0.040)], jacket, 8)
	RoundMesh.ball(st, shoulder + Vector3(0, -0.535, 0.030) + out * 0.047, Vector3(0.022, 0.058, 0.034), _color(look, "skin", "b98a66"), 6)
