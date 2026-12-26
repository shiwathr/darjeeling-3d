extends Node
## Global runtime configuration and game session state for DARJEELING 3D.

signal settings_changed

enum GameMode {
	FREE_DRIVE,
	TAXI,
	CHALLENGE,
	PARKING,
}

enum GraphicsPreset {
	LOW,
	MEDIUM,
	HIGH,
}

enum TimePreset {
	DAY,
	SUNRISE,
	SUNSET,
	NIGHT,
}

enum WeatherPreset {
	CLEAR,
	MISTY_FOG,
	HEAVY_FOG,
	RAIN,
}

var current_mode: GameMode = GameMode.FREE_DRIVE
var resume_from_save: bool = false
var selected_vehicle_id: String = "taxi_hatchback"
var selected_paint_index: int = 0
var graphics_preset: GraphicsPreset = GraphicsPreset.MEDIUM
var time_preset: TimePreset = TimePreset.DAY
var weather_preset: WeatherPreset = WeatherPreset.MISTY_FOG
var show_touch_controls: bool = false
var traffic_enabled: bool = true
var traffic_density: int = 6
var steering_sensitivity: float = 1.0
var master_volume: float = 0.75
var active_challenge_index: int = 0

## Extensible vehicle catalogue (Wagon R-inspired hatchback active in V1; future hill vehicles ready).
const VEHICLE_CATALOG := [
	{
		"id": "taxi_hatchback",
		"name": "Himalayan City Taxi (Tall-Boy Hatchback)",
		"description": "Agile front-wheel-drive local taxi tuned for Darjeeling's steep grades and tight hairpins.",
		"available": true,
		"mass_kg": 960.0,
		"max_engine_force": 3100.0,
		"max_steer_deg": 38.0,
		"scene": "res://scenes/vehicles/taxi_wagon.tscn",
	},
	{
		"id": "hill_suv",
		"name": "Darjeeling Hill Utility SUV (Planned)",
		"description": "High-clearance 4x4 passenger SUV inspired by local mountain cabs.",
		"available": false,
		"mass_kg": 1680.0,
		"max_engine_force": 4500.0,
		"max_steer_deg": 34.0,
		"scene": "res://scenes/vehicles/taxi_wagon.tscn",
	},
	{
		"id": "mountain_jeep",
		"name": "Heritage Mountain Jeep (Planned)",
		"description": "Classic short-wheelbase Himalayan ridge cruiser for steep climbs.",
		"available": false,
		"mass_kg": 1450.0,
		"max_engine_force": 4200.0,
		"max_steer_deg": 37.0,
		"scene": "res://scenes/vehicles/taxi_wagon.tscn",
	},
]

const TAXI_PAINTS := [
	{"name": "Darjeeling Royal Blue & Cream", "body": Color(0.08, 0.28, 0.62), "roof": Color(0.95, 0.91, 0.78)},
	{"name": "Classic Hill Yellow & Black", "body": Color(0.91, 0.72, 0.10), "roof": Color(0.11, 0.11, 0.13)},
	{"name": "Snow Pearl & Slate", "body": Color(0.90, 0.92, 0.94), "roof": Color(0.18, 0.22, 0.27)},
	{"name": "Tea Garden Green & Cream", "body": Color(0.10, 0.36, 0.24), "roof": Color(0.94, 0.90, 0.78)},
]


func _ready() -> void:
	# Enable touch controls automatically on Android/iOS devices.
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		show_touch_controls = true
		graphics_preset = GraphicsPreset.MEDIUM
	else:
		graphics_preset = GraphicsPreset.HIGH


func get_vehicle_info(vid: String) -> Dictionary:
	for v in VEHICLE_CATALOG:
		if v["id"] == vid:
			return v
	return VEHICLE_CATALOG[0]


func get_paint_info() -> Dictionary:
	var idx := clampi(selected_paint_index, 0, TAXI_PAINTS.size() - 1)
	return TAXI_PAINTS[idx]


func get_mode_label() -> String:
	match current_mode:
		GameMode.FREE_DRIVE:
			return "Free Drive"
		GameMode.TAXI:
			return "Taxi Mode"
		GameMode.CHALLENGE:
			return "Challenge"
		GameMode.PARKING:
			return "Parking"
	return "Free Drive"


func get_time_label() -> String:
	match time_preset:
		TimePreset.DAY:
			return "Day"
		TimePreset.SUNRISE:
			return "Sunrise"
		TimePreset.SUNSET:
			return "Sunset"
		TimePreset.NIGHT:
			return "Night"
	return "Day"


func get_weather_label() -> String:
	match weather_preset:
		WeatherPreset.CLEAR:
			return "Clear"
		WeatherPreset.MISTY_FOG:
			return "Misty Fog"
		WeatherPreset.HEAVY_FOG:
			return "Heavy Fog"
		WeatherPreset.RAIN:
			return "Rain"
	return "Misty Fog"


func emit_settings_changed() -> void:
	emit_signal("settings_changed")
