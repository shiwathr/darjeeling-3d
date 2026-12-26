class_name MaterialLibrary
extends RefCounted
## Shared material library for DARJEELING 3D.
## Reuses materials across all streamed chunks to keep Android draw calls low.

var terrain_mat: StandardMaterial3D
var asphalt_main_mat: StandardMaterial3D
var asphalt_minor_mat: StandardMaterial3D
var pedestrian_mat: StandardMaterial3D
var lane_line_mat: StandardMaterial3D
var retaining_wall_mat: StandardMaterial3D
var guardrail_mat: StandardMaterial3D
var street_light_pole_mat: StandardMaterial3D
var street_light_bulb_mat: StandardMaterial3D
var tree_trunk_mat: StandardMaterial3D
var tree_foliage_mat: StandardMaterial3D
var window_mat: StandardMaterial3D
var roof_mats: Array[StandardMaterial3D] = []
var facade_mats: Array[StandardMaterial3D] = []
var landmark_post_mat: StandardMaterial3D
var landmark_accent_mat: StandardMaterial3D


func _init() -> void:
	terrain_mat = StandardMaterial3D.new()
	terrain_mat.vertex_color_use_as_albedo = true
	terrain_mat.roughness = 0.94
	terrain_mat.metallic = 0.0

	asphalt_main_mat = StandardMaterial3D.new()
	asphalt_main_mat.albedo_color = Color(0.16, 0.17, 0.19)
	asphalt_main_mat.roughness = 0.82
	asphalt_main_mat.metallic = 0.05

	asphalt_minor_mat = StandardMaterial3D.new()
	asphalt_minor_mat.albedo_color = Color(0.24, 0.24, 0.25)
	asphalt_minor_mat.roughness = 0.88
	asphalt_minor_mat.metallic = 0.02

	pedestrian_mat = StandardMaterial3D.new()
	pedestrian_mat.albedo_color = Color(0.56, 0.52, 0.46)
	pedestrian_mat.roughness = 0.92

	lane_line_mat = StandardMaterial3D.new()
	lane_line_mat.albedo_color = Color(0.92, 0.86, 0.62)
	lane_line_mat.roughness = 0.65

	retaining_wall_mat = StandardMaterial3D.new()
	retaining_wall_mat.albedo_color = Color(0.36, 0.35, 0.33)
	retaining_wall_mat.roughness = 0.95

	guardrail_mat = StandardMaterial3D.new()
	guardrail_mat.albedo_color = Color(0.68, 0.71, 0.74)
	guardrail_mat.metallic = 0.55
	guardrail_mat.roughness = 0.42

	street_light_pole_mat = StandardMaterial3D.new()
	street_light_pole_mat.albedo_color = Color(0.20, 0.23, 0.26)
	street_light_pole_mat.metallic = 0.6

	street_light_bulb_mat = StandardMaterial3D.new()
	street_light_bulb_mat.albedo_color = Color(1.0, 0.88, 0.62)
	street_light_bulb_mat.emission_enabled = true
	street_light_bulb_mat.emission = Color(1.0, 0.82, 0.48)
	street_light_bulb_mat.emission_energy_multiplier = 0.2

	tree_trunk_mat = StandardMaterial3D.new()
	tree_trunk_mat.albedo_color = Color(0.28, 0.20, 0.14)
	tree_trunk_mat.roughness = 0.95

	tree_foliage_mat = StandardMaterial3D.new()
	tree_foliage_mat.albedo_color = Color(0.14, 0.28, 0.16)
	tree_foliage_mat.roughness = 0.88

	window_mat = StandardMaterial3D.new()
	window_mat.albedo_color = Color(0.16, 0.24, 0.32)
	window_mat.roughness = 0.18
	window_mat.metallic = 0.25

	# Authentic Darjeeling colonial & hillside painted facade palette
	var facades := [
		Color(0.86, 0.82, 0.73),  # Warm Himalayan cream
		Color(0.76, 0.48, 0.38),  # Terracotta plaster
		Color(0.82, 0.70, 0.44),  # Ochre gold
		Color(0.62, 0.72, 0.76),  # Misty hill blue
		Color(0.78, 0.79, 0.76),  # Stone off-white
		Color(0.66, 0.56, 0.50),  # Weathered rose-grey
	]
	for c in facades:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.88
		facade_mats.append(m)

	# Classic corrugated GI tin pitched roof colors of Darjeeling
	var roofs := [
		Color(0.16, 0.33, 0.24),  # Darjeeling green tin
		Color(0.49, 0.21, 0.18),  # Oxide red tin
		Color(0.24, 0.31, 0.38),  # Slate blue tin
		Color(0.40, 0.42, 0.43),  # Galvanized grey
	]
	for c in roofs:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.62
		m.metallic = 0.35
		roof_mats.append(m)

	landmark_post_mat = StandardMaterial3D.new()
	landmark_post_mat.albedo_color = Color(0.55, 0.14, 0.12)
	landmark_post_mat.roughness = 0.6

	landmark_accent_mat = StandardMaterial3D.new()
	landmark_accent_mat.albedo_color = Color(0.95, 0.78, 0.22)
	landmark_accent_mat.emission_enabled = true
	landmark_accent_mat.emission = Color(0.95, 0.72, 0.18)
	landmark_accent_mat.emission_energy_multiplier = 0.35


func apply_weather(is_rain: bool, is_night: bool) -> void:
	if is_rain:
		asphalt_main_mat.roughness = 0.22
		asphalt_main_mat.metallic = 0.22
		asphalt_minor_mat.roughness = 0.32
		asphalt_minor_mat.metallic = 0.15
		terrain_mat.roughness = 0.62
	else:
		asphalt_main_mat.roughness = 0.82
		asphalt_main_mat.metallic = 0.05
		asphalt_minor_mat.roughness = 0.88
		asphalt_minor_mat.metallic = 0.02
		terrain_mat.roughness = 0.94

	street_light_bulb_mat.emission_energy_multiplier = 3.2 if is_night else 0.15
	window_mat.emission_enabled = is_night
	window_mat.emission = Color(0.98, 0.78, 0.45)
	window_mat.emission_energy_multiplier = 0.55 if is_night else 0.0
