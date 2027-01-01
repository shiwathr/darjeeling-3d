extends Node
## Global runtime configuration for DARJEELING 3D Geographical & Cultural Exploration Platform.

signal settings_changed
signal controller_changed(connected: bool, controller_name: String)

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

var resume_from_save: bool = false
var is_phone: bool = false
var is_tablet: bool = false
var selected_paint_index: int = 0
var traffic_enabled: bool = true
var traffic_density: int = 6
var graphics_preset: GraphicsPreset = GraphicsPreset.MEDIUM
var time_preset: TimePreset = TimePreset.DAY
var weather_preset: WeatherPreset = WeatherPreset.MISTY_FOG
var show_touch_controls: bool = true
var simple_controls: bool = false
var steering_sensitivity: float = 1.0
var camera_sensitivity: float = 1.0
var camera_invert_y: bool = false
const CAMERA_SPEEDS := {0.6: "Slow", 1.0: "Normal", 1.5: "Fast", 2.2: "Very fast"}
var master_volume: float = 0.75
var voiceover_enabled: bool = true

const TAXI_PAINTS := [
	{"name": "Darjeeling Royal Blue & Cream", "body": Color(0.08, 0.28, 0.62), "roof": Color(0.95, 0.91, 0.78)},
	{"name": "Classic Hill Yellow & Black", "body": Color(0.91, 0.72, 0.10), "roof": Color(0.11, 0.11, 0.13)},
	{"name": "Snow Pearl & Slate", "body": Color(0.90, 0.92, 0.94), "roof": Color(0.18, 0.22, 0.27)},
	{"name": "Tea Garden Green & Cream", "body": Color(0.10, 0.36, 0.24), "roof": Color(0.94, 0.90, 0.78)},
]

## Gamepad / Controller runtime state
var gamepad_connected: bool = false
var gamepad_device_id: int = -1
var gamepad_name: String = ""
var gamepad_vibration: bool = false
var gamepad_deadzone: float = 0.14

## Dynamic environmental factors
var wind_kmh: float = 12.0
var crowd_enabled: bool = true
var crowd_count: int = 24
var place_labels_visible: bool = true
var active_region_id: String = "darjeeling"


func get_temperature_c(elevation_m: float) -> float:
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

	var mobile_touch := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") \
		or (OS.has_feature("web_macos") and DisplayServer.is_touchscreen_available())
	is_tablet = mobile_touch and is_tablet_screen(DisplayServer.window_get_size(), DisplayServer.screen_get_scale())
	is_phone = mobile_touch and not is_tablet
	if is_phone or is_tablet:
		show_touch_controls = true
		graphics_preset = GraphicsPreset.LOW if is_phone else GraphicsPreset.MEDIUM
		traffic_density = 4 if is_phone else 5
		crowd_count = 12 if is_phone else 18
	else:
		graphics_preset = GraphicsPreset.HIGH

	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	refresh_controllers()


## By the real size: phones have as many pixels as tablets, only smaller ones.
static func is_tablet_screen(pixels: Vector2i, pixel_scale: float) -> bool:
	var short_side := mini(pixels.x, pixels.y)
	if pixel_scale <= 1.0 and maxi(pixels.x, pixels.y) > short_side * 1.7:
		return false  # The size is not known, but only phones are this long
	return short_side / maxf(pixel_scale, 1.0) >= 600.0


func get_paint_info() -> Dictionary:
	var idx := clampi(selected_paint_index, 0, TAXI_PAINTS.size() - 1)
	return TAXI_PAINTS[idx]


func is_touch_device() -> bool:
	return is_phone or is_tablet or show_touch_controls


func apply_ui_scale(in_menu: bool) -> void:
	var win_sz := DisplayServer.window_get_size()
	var wanted := 1.0
	var short_side := mini(win_sz.x, win_sz.y)
	if is_phone or short_side < 640:
		# At this size the smallest button is as large as a thumb on any phone
		var tall := maxf(600.0 if in_menu else 430.0, 720.0 * win_sz.y / maxf(win_sz.x, 1.0))
		var fit := minf(win_sz.x / 1920.0, win_sz.y / 1080.0)
		wanted = win_sz.y / maxf(fit * tall, 1.0)
	elif is_tablet or short_side < 920:
		wanted = 1.35 if in_menu else 1.2
	else:
		wanted = 1.35 if in_menu else 1.0
	# Setting it tells every window to lay itself out again, and they call this, so only when it changes
	if absf(get_window().content_scale_factor - wanted) > 0.001:
		get_window().content_scale_factor = wanted


func refresh_controllers() -> void:
	var pads := Input.get_connected_joypads()
	if pads.size() > 0:
		gamepad_device_id = int(pads[0])
		gamepad_connected = true
		gamepad_name = Input.get_joy_name(gamepad_device_id)
		if gamepad_name == "":
			gamepad_name = "Controller"
	else:
		gamepad_device_id = -1
		gamepad_connected = false
		gamepad_name = ""


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	refresh_controllers()
	var nm := Input.get_joy_name(device)
	if nm == "":
		nm = "Controller"
	emit_signal("controller_changed", connected, nm)


func trigger_rumble(_weak_magnitude: float, _strong_magnitude: float, _duration_sec: float = 0.12) -> void:
	pass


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


func cycle_camera_speed() -> void:
	var steps := CAMERA_SPEEDS.keys()
	camera_sensitivity = steps[(steps.find(camera_sensitivity) + 1) % steps.size()]


func get_camera_speed_label() -> String:
	return "Camera speed: %s" % CAMERA_SPEEDS.get(camera_sensitivity, "Normal")


func emit_settings_changed() -> void:
	emit_signal("settings_changed")


var _key_hint := RegEx.create_from_string("\\s*\\[(TAB|[A-Z])\\]")


func without_keys(text: String) -> String:
	return _key_hint.sub(text, "", true) if is_phone else text
