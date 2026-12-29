extends Node
## Central Unified Physics Manager for DARJEELING 3D.
## Coordinates gravity, Darjeeling atmospheric density, surface friction,
## wind & thermal updrafts, water buoyancy, spatial partitioning, and
## distance-based physics prioritization across Vehicles, Humans, Dogs, Cats, and Eagles.

const GRAVITY: float = 9.81
const DARJEELING_ALTITUDE_M: float = 2042.0
const AIR_DENSITY: float = 1.002  # kg/m^3 at ~2,042m elevation
const WATER_DENSITY: float = 1000.0
const FIXED_TIMESTEP: float = 1.0 / 60.0
const CELL_SIZE_M: float = 50.0
const SNOWLINE_M: float = 2220.0

## Collision layers matching project-wide physics bodies
const LAYER_TERRAIN: int = 1
const LAYER_ROAD: int = 2
const LAYER_BUILDINGS: int = 4
const LAYER_AVATAR: int = 8
const LAYER_VEHICLE: int = 16
const LAYER_PATHS: int = 128

const SURFACE_SPECS := {
	"asphalt": {"label": "Paved road", "friction": 1.00, "rolling_drag": 0.015, "roughness": 0.02},
	"cobblestone": {"label": "Cobblestone", "friction": 0.88, "rolling_drag": 0.028, "roughness": 0.09},
	"gravel": {"label": "Gravel road", "friction": 0.72, "rolling_drag": 0.048, "roughness": 0.18},
	"grass": {"label": "Hillside Soil/Grass", "friction": 0.68, "rolling_drag": 0.065, "roughness": 0.22},
	"mud": {"label": "Wet Mud", "friction": 0.52, "rolling_drag": 0.095, "roughness": 0.28},
	"snow": {"label": "Alpine Snow", "friction": 0.42, "rolling_drag": 0.080, "roughness": 0.14},
	"water": {"label": "Water", "friction": 0.35, "rolling_drag": 0.220, "roughness": 0.05},
}

var is_raining: bool = false
var wind_base_velocity: Vector3 = Vector3(2.8, 0.0, 1.1)
var sim_time: float = 0.0

## Spatial hash grid: Vector2i -> Array[String] (entity IDs)
var _grid: Dictionary = {}
## Registered entities: id -> { id, category, node, pos, vel, radius, cell, sleeping }
var _entities: Dictionary = {}
## Wind & thermal zones: { center: Vector3, radius: float, wind: Vector3, updraft: float }
var _wind_zones: Array[Dictionary] = []
## Water bodies: { center: Vector3, radius: float, water_y: float }
var _water_zones: Array[Dictionary] = []

## Performance & diagnostic telemetry
var active_body_count: int = 0
var sleeping_body_count: int = 0
var last_step_usec: int = 0


func _ready() -> void:
	# Seed default Darjeeling valley thermals (observatory ridge, Batasia valley, Tiger Hill approach)
	register_wind_zone(Vector3(0.0, 60.0, 0.0), 180.0, Vector3(3.2, 0.0, 1.4), 2.4)
	register_wind_zone(Vector3(420.0, 90.0, -340.0), 220.0, Vector3(4.1, 0.0, -1.8), 3.1)
	register_wind_zone(Vector3(-360.0, 80.0, 280.0), 200.0, Vector3(2.5, 0.0, 2.2), 2.8)


func _physics_process(delta: float) -> void:
	sim_time += delta
	is_raining = GameConfig.weather_preset == GameConfig.WeatherPreset.RAIN
	var w_ms := GameConfig.wind_kmh / 3.6
	var yaw := sim_time * 0.035
	wind_base_velocity = Vector3(cos(yaw) * w_ms, 0.0, sin(yaw) * w_ms * 0.55)


func get_surface_spec(surface_key: String) -> Dictionary:
	return SURFACE_SPECS.get(surface_key, SURFACE_SPECS["asphalt"])


func get_effective_friction(surface_key: String, raining: bool = false, elevation_m: float = 0.0) -> float:
	var key := surface_key
	if elevation_m >= SNOWLINE_M and key == "grass":
		key = "snow"
	var base := float(get_surface_spec(key)["friction"])
	if raining:
		match key:
			"asphalt":
				base *= 0.72
			"cobblestone":
				base *= 0.68
			"gravel":
				base *= 0.62
			_:
				base *= 0.75
	return clampf(base, 0.20, 1.15)


func register_wind_zone(center: Vector3, radius: float, wind_vec: Vector3, updraft_ms: float) -> void:
	_wind_zones.append({
		"center": center,
		"radius": maxf(1.0, radius),
		"wind": wind_vec,
		"updraft": updraft_ms,
	})


func register_water_zone(center: Vector3, radius: float, water_y: float) -> void:
	_water_zones.append({
		"center": center,
		"radius": maxf(1.0, radius),
		"water_y": water_y,
	})


func clear_zones() -> void:
	_wind_zones.clear()
	_water_zones.clear()


func get_wind_at(pos: Vector3, t: float = -1.0) -> Vector3:
	var time_val := sim_time if t < 0.0 else t
	var alt_factor := clampf(1.0 + (pos.y - 30.0) * 0.004, 0.6, 1.8)
	var gust := Vector3(
		sin(time_val * 0.85 + pos.x * 0.025) * 1.15,
		sin(time_val * 1.30 + pos.z * 0.03) * 0.35,
		cos(time_val * 0.72 + pos.z * 0.022) * 0.95
	)
	var total := wind_base_velocity * alt_factor + gust
	for wz in _wind_zones:
		var d := Vector2(pos.x - wz["center"].x, pos.z - wz["center"].z).length()
		var r := float(wz["radius"])
		if d < r:
			var w := 1.0 - (d / r)
			total += (wz["wind"] as Vector3) * w
			total.y += float(wz["updraft"]) * w
	return total


func get_thermal_updraft_at(pos: Vector3, t: float = -1.0) -> float:
	var time_val := sim_time if t < 0.0 else t
	var updraft := 0.0
	for wz in _wind_zones:
		var d := Vector2(pos.x - wz["center"].x, pos.z - wz["center"].z).length()
		var r := float(wz["radius"])
		if d < r:
			var falloff := 1.0 - (d / r)
			updraft += float(wz["updraft"]) * falloff * falloff
	# Natural ridge-lift oscillation over Darjeeling hills
	var ridge := maxf(0.0, sin(pos.x * 0.012 + time_val * 0.15) * cos(pos.z * 0.011)) * 1.4
	if is_raining:
		updraft *= 0.45
	return updraft + ridge


func get_water_depth(pos: Vector3) -> float:
	var max_depth := 0.0
	for wz in _water_zones:
		var d := Vector2(pos.x - wz["center"].x, pos.z - wz["center"].z).length()
		if d <= float(wz["radius"]):
			var depth := float(wz["water_y"]) - pos.y
			if depth > max_depth:
				max_depth = depth
	return max_depth


func compute_buoyancy_force(pos: Vector3, volume_m3: float, height_m: float, vel: Vector3) -> Vector3:
	var depth := get_water_depth(pos)
	if depth <= 0.0:
		return Vector3.ZERO
	var sub := clampf(depth / maxf(0.2, height_m), 0.0, 1.0)
	var lift := WATER_DENSITY * GRAVITY * volume_m3 * sub
	var drag := -vel * (18.0 * sub)
	return Vector3(drag.x, lift + drag.y, drag.z)


func _cell_for(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / CELL_SIZE_M)), int(floor(pos.z / CELL_SIZE_M)))


func register_entity(id: String, category: String, node: Node3D, radius: float = 0.8) -> void:
	var pos := Vector3.ZERO
	if is_instance_valid(node):
		pos = node.global_position if node.is_inside_tree() else node.position
	var cell := _cell_for(pos)
	_entities[id] = {
		"id": id,
		"category": category,
		"node": node,
		"pos": pos,
		"vel": Vector3.ZERO,
		"radius": radius,
		"cell": cell,
		"sleeping": false,
	}
	if not _grid.has(cell):
		_grid[cell] = []
	if not (_grid[cell] as Array).has(id):
		(_grid[cell] as Array).append(id)


func unregister_entity(id: String) -> void:
	if not _entities.has(id):
		return
	var cell: Vector2i = _entities[id]["cell"]
	if _grid.has(cell):
		(_grid[cell] as Array).erase(id)
		if (_grid[cell] as Array).is_empty():
			_grid.erase(cell)
	_entities.erase(id)


func update_entity_state(id: String, pos: Vector3, vel: Vector3 = Vector3.ZERO, sleeping: bool = false) -> void:
	if not _entities.has(id):
		return
	var rec: Dictionary = _entities[id]
	var old_cell: Vector2i = rec["cell"]
	var new_cell := _cell_for(pos)
	if new_cell != old_cell:
		if _grid.has(old_cell):
			(_grid[old_cell] as Array).erase(id)
			if (_grid[old_cell] as Array).is_empty():
				_grid.erase(old_cell)
		if not _grid.has(new_cell):
			_grid[new_cell] = []
		(_grid[new_cell] as Array).append(id)
		rec["cell"] = new_cell
	rec["pos"] = pos
	rec["vel"] = vel
	rec["sleeping"] = sleeping


func query_nearby(pos: Vector3, radius: float, category_filter: String = "") -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var span := int(ceil(radius / CELL_SIZE_M))
	var center := _cell_for(pos)
	var r2 := radius * radius
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var c := Vector2i(center.x + dx, center.y + dz)
			if not _grid.has(c):
				continue
			for id in _grid[c]:
				if not _entities.has(id):
					continue
				var rec: Dictionary = _entities[id]
				if not category_filter.is_empty() and String(rec["category"]) != category_filter:
					continue
				var p: Vector3 = rec["pos"]
				if p.distance_squared_to(pos) <= r2:
					results.append(rec)
	return results


func get_update_stride(pos: Vector3, player_pos: Vector3) -> int:
	var d := pos.distance_to(player_pos)
	if d < 80.0:
		return 1
	if d < 160.0:
		return 2
	if d < 260.0:
		return 4
	return 0  # Sleep beyond 260m


func get_stats() -> Dictionary:
	var active := 0
	var sleeping := 0
	for id in _entities:
		if bool(_entities[id]["sleeping"]):
			sleeping += 1
		else:
			active += 1
	active_body_count = active
	sleeping_body_count = sleeping
	return {
		"total_entities": _entities.size(),
		"active": active,
		"sleeping": sleeping,
		"grid_cells": _grid.size(),
		"wind_zones": _wind_zones.size(),
		"water_zones": _water_zones.size(),
	}
