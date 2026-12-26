extends Node
## Handles saving and loading player progress, last position, and settings.

const SAVE_PATH := "user://darjeeling_save.json"

var data: Dictionary = {
	"has_save": false,
	"player_pos": [0.0, 0.0, 0.0],
	"player_yaw_deg": 0.0,
	"last_road": "Hill Cart Road",
	"camera_mode": 1,
	"total_fare_inr": 0,
	"trips_completed": 0,
	"best_challenge_sec": 0.0,
	"parking_completed": 0,
	"graphics_preset": 1,
	"paint_index": 0,
	"show_touch_controls": true,
	"controller_pref_v2": false,
}


func _ready() -> void:
	load_game()


func has_saved_drive() -> bool:
	return bool(data.get("has_save", false))


func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return data
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return data
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		for k in parsed.keys():
			data[k] = parsed[k]
		GameConfig.selected_paint_index = int(data.get("paint_index", 0))
		if data.has("graphics_preset"):
			GameConfig.graphics_preset = clampi(int(data["graphics_preset"]), 0, 2) as GameConfig.GraphicsPreset
		if OS.has_feature("mobile"):
			GameConfig.show_touch_controls = true
		elif bool(data.get("controller_pref_v2", false)) and data.has("show_touch_controls"):
			GameConfig.show_touch_controls = bool(data["show_touch_controls"])
		else:
			GameConfig.show_touch_controls = true
	return data


func save_drive_state(pos: Vector3, yaw_deg: float, road_name: String, camera_mode: int) -> bool:
	data["has_save"] = true
	data["player_pos"] = [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)]
	data["player_yaw_deg"] = snappedf(yaw_deg, 0.1)
	data["last_road"] = road_name
	data["camera_mode"] = camera_mode
	data["graphics_preset"] = int(GameConfig.graphics_preset)
	data["paint_index"] = GameConfig.selected_paint_index
	data["show_touch_controls"] = GameConfig.show_touch_controls
	return _write()


func record_trip(fare_inr: int) -> void:
	data["trips_completed"] = int(data.get("trips_completed", 0)) + 1
	data["total_fare_inr"] = int(data.get("total_fare_inr", 0)) + fare_inr
	_write()


func record_challenge_time(seconds: float) -> void:
	var best := float(data.get("best_challenge_sec", 0.0))
	if best <= 0.0 or seconds < best:
		data["best_challenge_sec"] = snappedf(seconds, 0.01)
	_write()


func _write() -> bool:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true
