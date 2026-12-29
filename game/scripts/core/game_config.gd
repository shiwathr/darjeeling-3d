extends Node
## Global runtime configuration and game session state for DARJEELING 3D.

signal settings_changed
signal controller_changed(connected: bool, controller_name: String)

enum GameMode {
	FREE_DRIVE,
	TAXI,
	CHALLENGE,
	PARKING,
	STORY,
	ZOMBIE_DEFENSE,
}

enum GraphicsPreset {
	LOW,
	MEDIUM,
	HIGH,
	ULTRA,
	CINEMATIC,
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
var taxi_trip_index: int = 0
var play_story_opening: bool = false
var story_mission_index: int = 0
## Phones and tablets, whether in the app or a browser
var is_phone: bool = false
var selected_vehicle_id: String = "taxi_hatchback"
var selected_paint_index: int = 0
var graphics_preset: GraphicsPreset = GraphicsPreset.MEDIUM
var time_preset: TimePreset = TimePreset.DAY
var weather_preset: WeatherPreset = WeatherPreset.MISTY_FOG
var show_touch_controls: bool = true
## Phones: the joystick drives and walks, and one button changes with the situation
var simple_controls: bool = true
var traffic_enabled: bool = true
var traffic_density: int = 6
var steering_sensitivity: float = 1.0
## How fast dragging turns the camera
var camera_sensitivity: float = 1.0
var camera_invert_y: bool = false
const CAMERA_SPEEDS := {0.6: "Slow", 1.0: "Normal", 1.5: "Fast", 2.2: "Very fast"}
var master_volume: float = 0.75
var voiceover_enabled: bool = true
var active_challenge_index: int = 0

## Gamepad / Controller runtime state
var gamepad_connected: bool = false
var gamepad_device_id: int = -1
var gamepad_name: String = ""
var gamepad_vibration: bool = true
var gamepad_deadzone: float = 0.14

## Dynamic living-world environmental factors
var wind_kmh: float = 12.0
var crowd_enabled: bool = true
var crowd_count: int = 30
var place_labels_visible: bool = true


func get_temperature_c(elevation_m: float) -> float:
	# Approximate Himalayan lapse rate (~6.5°C per 1000m) + time/weather offset
	var base := 28.0 - (elevation_m / 1000.0) * 6.5
	if time_preset == TimePreset.NIGHT:
		base -= 5.5
	elif time_preset == TimePreset.SUNRISE:
		base -= 3.2
	elif time_preset == TimePreset.SUNSET:
		base -= 1.8
	if weather_preset == WeatherPreset.RAIN:
		base -= 2.4
	elif weather_preset == WeatherPreset.HEAVY_FOG:
		base -= 1.8
	return snappedf(clampf(base, -2.0, 26.0), 0.1)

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
	{"name": "Darjeeling Royal Blue & Cream", "body": Color(0.08, 0.28, 0.62), "roof": Color(0.95, 0.91, 0.78), "price_inr": 0},
	{"name": "Classic Hill Yellow & Black", "body": Color(0.91, 0.72, 0.10), "roof": Color(0.11, 0.11, 0.13), "price_inr": 300},
	{"name": "Snow Pearl & Slate", "body": Color(0.90, 0.92, 0.94), "roof": Color(0.18, 0.22, 0.27), "price_inr": 700},
	{"name": "Tea Garden Green & Cream", "body": Color(0.10, 0.36, 0.24), "roof": Color(0.94, 0.90, 0.78), "price_inr": 1500},
]


## Glyphs missing from Godot's built-in font (web builds have no system fonts to fall back on).
const FALLBACK_FONT_PATHS: Array[String] = [
	"res://assets/fonts/symbols_dejavu_subset.ttf",
	"res://assets/fonts/noto_sans_devanagari.woff2",
]


func _install_fallback_fonts() -> void:
	var fallbacks: Array[Font] = ThemeDB.fallback_font.fallbacks.duplicate()
	for path in FALLBACK_FONT_PATHS:
		var f := load(path) as Font
		if f != null and not fallbacks.has(f):
			fallbacks.append(f)
	ThemeDB.fallback_font.fallbacks = fallbacks


func _ready() -> void:
	_install_fallback_fonts()

	# In a phone browser "mobile" is not set, only web_android / web_ios.
	is_phone = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") \
		or (OS.has_feature("web_macos") and DisplayServer.is_touchscreen_available())  # An iPad calls itself a Mac
	if is_phone:
		show_touch_controls = true
		graphics_preset = GraphicsPreset.LOW
		traffic_density = 3
		crowd_count = 10
	else:
		graphics_preset = GraphicsPreset.HIGH

	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	refresh_controllers()


func refresh_controllers() -> void:
	var pads := Input.get_connected_joypads()
	if pads.size() > 0:
		gamepad_device_id = int(pads[0])
		gamepad_connected = true
		gamepad_name = Input.get_joy_name(gamepad_device_id)
		if gamepad_name == "":
			gamepad_name = "Game Controller"
	else:
		gamepad_device_id = -1
		gamepad_connected = false
		gamepad_name = ""


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	refresh_controllers()
	var nm := Input.get_joy_name(device)
	if nm == "":
		nm = "Game Controller"
	emit_signal("controller_changed", connected, nm)


func trigger_rumble(weak_magnitude: float, strong_magnitude: float, duration_sec: float = 0.12) -> void:
	if not gamepad_connected or not gamepad_vibration or gamepad_device_id < 0:
		return
	if DisplayServer.get_name() == "headless":
		return
	Input.start_joy_vibration(
		gamepad_device_id,
		clampf(weak_magnitude, 0.0, 1.0),
		clampf(strong_magnitude, 0.0, 1.0),
		clampf(duration_sec, 0.02, 1.5)
	)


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
		GameMode.STORY:
			return "Story"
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


## The next step of the camera speed setting.
func cycle_camera_speed() -> void:
	var steps := CAMERA_SPEEDS.keys()
	camera_sensitivity = steps[(steps.find(camera_sensitivity) + 1) % steps.size()]


func get_camera_speed_label() -> String:
	return "Camera speed: %s" % CAMERA_SPEEDS.get(camera_sensitivity, "Normal")


func emit_settings_changed() -> void:
	emit_signal("settings_changed")


var _key_hint := RegEx.create_from_string("\\s*\\[(TAB|[A-Z])\\]")


## Removes keyboard hints such as "[E]" on a phone, which has no keys.
func without_keys(text: String) -> String:
	return _key_hint.sub(text, "", true) if is_phone else text


## Screens are laid out for 1080p. On a phone that makes buttons far too small to tap, so enlarge them.
func apply_ui_scale(in_menu: bool) -> void:
	get_window().content_scale_factor = 2.0 if is_phone else (1.5 if in_menu else 1.0)
