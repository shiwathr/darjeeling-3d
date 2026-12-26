class_name RouteGuide
extends Node3D
## Shows the way to a target: beacon and ring at the target, arrows on the road, and the route for the minimap.

signal route_changed(points: PackedVector2Array, dest_xz: Vector2, active: bool)

const OFF_ROUTE_M := 45.0
const ARROW_COUNT := 9
const ARROW_SPACING_M := 14.0

var target_pos: Vector3 = Vector3.ZERO
var route: PackedVector3Array = PackedVector3Array()
var route_i: int = 0

var _timer: float = 0.0
var _beacon: MeshInstance3D
var _ring: MeshInstance3D
var _beacon_mat: StandardMaterial3D
var _arrows: MultiMeshInstance3D


func _ready() -> void:
	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.albedo_color = Color(0.18, 0.88, 0.45, 0.72)
	_beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beacon_mat.emission_enabled = true
	_beacon_mat.emission = Color(0.18, 0.92, 0.46)
	_beacon_mat.emission_energy_multiplier = 2.0

	_beacon = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.35; cm.bottom_radius = 0.35; cm.height = 18.0
	_beacon.mesh = cm
	_ring = MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 3.2; rm.outer_radius = 3.8
	_ring.mesh = rm
	for node: MeshInstance3D in [_beacon, _ring]:
		node.material_override = _beacon_mat
		node.visible = false
		add_child(node)
	_build_arrows()


## Marks a target without showing the way to it.
func set_beacon(pos: Vector3, color: Color) -> void:
	target_pos = pos
	_beacon_mat.albedo_color = Color(color.r, color.g, color.b, 0.65)
	_beacon_mat.emission = color
	_beacon.global_position = pos + Vector3(0.0, 9.0, 0.0)
	_ring.global_position = pos + Vector3(0.0, 0.6, 0.0)
	_beacon.visible = true
	_ring.visible = true


func clear() -> void:
	_beacon.visible = false
	_ring.visible = false
	_arrows.visible = false
	route = PackedVector3Array()
	emit_signal("route_changed", PackedVector2Array(), Vector2.ZERO, false)


func plan(from: Vector3) -> void:
	route = RoutePlanner.find_route(from, target_pos)["points"]
	route_i = 0
	var poly := PackedVector2Array()
	for p in route:
		poly.append(Vector2(p.x, p.z))
	emit_signal("route_changed", poly, Vector2(target_pos.x, target_pos.z), true)
	_update_arrows()


## Follow progress along the route and plan a new one after leaving it.
func update(here_3d: Vector3, delta: float) -> void:
	_timer += delta
	if _timer < 0.2:
		return
	_timer = 0.0
	var here := Vector2(here_3d.x, here_3d.z)
	var best := 1e18
	for i in range(route_i, mini(route_i + 12, route.size())):
		var d := here.distance_to(Vector2(route[i].x, route[i].z))
		if d < best:
			best = d
			route_i = i
	if best > OFF_ROUTE_M:
		plan(here_3d)
	else:
		_update_arrows()


func remaining_m() -> float:
	return RoutePlanner.path_length(route.slice(route_i)) if route.size() > 1 else 0.0


func flat_distance(here: Vector3) -> float:
	return Vector2(here.x - target_pos.x, here.z - target_pos.z).length()


static func distance_text(metres: float) -> String:
	return "%.0f m" % metres if metres < 1000.0 else "%.1f km" % (metres / 1000.0)


func _build_arrows() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A flat chevron pointing along -Z
	for tri in [[Vector3(0, 0, -1.1), Vector3(1.0, 0, 0.5), Vector3(0, 0, -0.2)], [Vector3(0, 0, -1.1), Vector3(0, 0, -0.2), Vector3(-1.0, 0, 0.5)]]:
		for v in tri:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 1.0, 0.55, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = ARROW_COUNT
	_arrows = MultiMeshInstance3D.new()
	_arrows.name = "RouteArrows"
	_arrows.multimesh = mm
	_arrows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrows.visible = false
	add_child(_arrows)


func _update_arrows() -> void:
	var shown := 0
	var next_at := ARROW_SPACING_M
	var walked := 0.0
	for i in range(route_i, route.size() - 1):
		var a := route[i]
		var b := route[i + 1]
		var seg := a.distance_to(b)
		while shown < ARROW_COUNT and seg > 0.1 and next_at <= walked + seg:
			var pos := a.lerp(b, (next_at - walked) / seg) + Vector3(0.0, RoadBuilder.ROAD_DECK_OFFSET_M + 0.12, 0.0)
			_arrows.multimesh.set_instance_transform(shown, Transform3D(Basis.looking_at(b - a, Vector3.UP), pos))
			shown += 1
			next_at += ARROW_SPACING_M
		walked += seg
		if shown >= ARROW_COUNT:
			break
	_arrows.multimesh.visible_instance_count = shown
	_arrows.visible = shown > 0
