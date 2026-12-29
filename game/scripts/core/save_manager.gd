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
	"graphics_overrides": {},
	"auto_adaptive_graphics": true,
	"paint_index": 0,
	"show_touch_controls": true,
	"controller_pref_v2": false,
	"graphics_chosen": false,
	"show_stats": false,
	"simple_controls": true,
	"camera_sensitivity": 1.0,
	"camera_invert_y": false,
	"spent_inr": 0,
	"taxi_trips": {},
	"story_finished": [],
	"story_choices": {},
	"story_bonds": {},
	"hotel_room": "",  # Where a paid room is waiting
	"jackets": {},  # Bought jacket colour for each person
	"running_shoes": false,
	"bookmarks": [],
}


func _ready() -> void:
	load_game()


func has_saved_drive() -> bool:
	return bool(data.get("has_save", false))


func get_bookmarks() -> Array:
	if not data.has("bookmarks") or typeof(data["bookmarks"]) != TYPE_ARRAY:
		data["bookmarks"] = []
	return data["bookmarks"]


func is_bookmarked(place_id: String) -> bool:
	for b in get_bookmarks():
		if String(b.get("id", "")) == place_id:
			return true
	return false


func toggle_bookmark(place_id: String, info: Dictionary) -> bool:
	var bms := get_bookmarks()
	for i in range(bms.size()):
		if String(bms[i].get("id", "")) == place_id:
			bms.remove_at(i)
			_write()
			return false
	var entry := info.duplicate(true)
	entry["id"] = place_id
	bms.append(entry)
	_write()
	return true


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
		if data.has("graphics_preset") and (bool(data["graphics_chosen"]) or not GameConfig.is_phone):
			GameConfig.graphics_preset = clampi(int(data["graphics_preset"]), 0, 4) as GameConfig.GraphicsPreset
		if typeof(data.get("graphics_overrides", {})) != TYPE_DICTIONARY:
			data["graphics_overrides"] = {}
		GameConfig.simple_controls = bool(data["simple_controls"])
		GameConfig.camera_sensitivity = clampf(float(data["camera_sensitivity"]), 0.3, 3.0)
		GameConfig.camera_invert_y = bool(data["camera_invert_y"])
		if OS.has_feature("mobile"):
			GameConfig.show_touch_controls = true
		elif bool(data.get("controller_pref_v2", false)) and data.has("show_touch_controls"):
			GameConfig.show_touch_controls = bool(data["show_touch_controls"])
		else:
			GameConfig.show_touch_controls = true
		if data.has("voiceover_enabled"):
			GameConfig.voiceover_enabled = bool(data["voiceover_enabled"])
	return data


func save_drive_state(pos: Vector3, yaw_deg: float, road_name: String, camera_mode: int) -> bool:
	data["has_save"] = true
	data["player_pos"] = [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)]
	data["player_yaw_deg"] = snappedf(yaw_deg, 0.1)
	data["last_road"] = road_name
	data["camera_mode"] = camera_mode
	return _write()


func get_wallet_inr() -> int:
	return int(data.get("total_fare_inr", 0)) - int(data.get("spent_inr", 0))


## Pays for something, if there is enough money.
func spend(amount_inr: int) -> bool:
	if get_wallet_inr() < amount_inr:
		return false
	data["spent_inr"] = int(data.get("spent_inr", 0)) + amount_inr
	_write()
	return true


func owns_paint(index: int) -> bool:
	for owned in data.get("owned_paints", [0]):
		if int(owned) == index:
			return true
	return false


func buy_paint(index: int) -> bool:
	var price := int(GameConfig.TAXI_PAINTS[index]["price_inr"])
	if owns_paint(index) or get_wallet_inr() < price:
		return false
	data["spent_inr"] = int(data.get("spent_inr", 0)) + price
	var owned: Array = data.get("owned_paints", [0])
	owned.append(index)
	data["owned_paints"] = owned
	_write()
	return true


func get_trip_record(trip_id: String) -> Dictionary:
	return data["taxi_trips"].get(trip_id, {})


## Keeps the best result per trip; every completed trip adds to earnings.
func record_taxi_trip(trip_id: String, result: Dictionary) -> void:
	var old := get_trip_record(trip_id)
	data["taxi_trips"][trip_id] = {
		"best": maxi(int(old.get("best", 0)), int(result["total"])),
		"stars": maxi(int(old.get("stars", 0)), int(result["stars"])),
	}
	record_trip(int(result["total"]))


## Leaderboard score: the best payout of every trip added up, so it rewards skill rather than hours.
func get_taxi_score() -> Dictionary:
	var out := {"score": 0, "stars": 0, "trips": 0}
	for rec in data["taxi_trips"].values():
		out["score"] += int(rec["best"])
		out["stars"] += int(rec["stars"])
		out["trips"] += 1
	return out


func record_trip(fare_inr: int) -> void:
	data["trips_completed"] = int(data.get("trips_completed", 0)) + 1
	data["total_fare_inr"] = int(data.get("total_fare_inr", 0)) + fare_inr
	_write()


## Replays pay too, but only a first finish opens the next mission.
func record_story_mission(id: String, reward_inr: int) -> void:
	if not data["story_finished"].has(id):
		data["story_finished"].append(id)
	data["total_fare_inr"] = int(data.get("total_fare_inr", 0)) + reward_inr
	_write()


## Remembers a choice, and how it changes the way people feel about the leads.
## Bonds are hidden values from 0 (hostile) to 100 (loyal), starting at 50. A replay replaces the old choice.
func record_story_choice(choice: Dictionary, picked: Dictionary) -> void:
	var id := String(choice["id"])
	var before := String(data["story_choices"].get(id, ""))
	for option in choice["options"]:
		if String(option["id"]) == before:
			_change_bonds(option.get("bonds", {}), -1.0)
	data["story_choices"][id] = String(picked["id"])
	_change_bonds(picked.get("bonds", {}), 1.0)
	_write()


func get_bond(pair: String) -> float:
	return clampf(float(data["story_bonds"].get(pair, 50.0)), 0.0, 100.0)


func _change_bonds(changes: Dictionary, times: float) -> void:
	for pair in changes:
		data["story_bonds"][pair] = float(data["story_bonds"].get(pair, 50.0)) + float(changes[pair]) * times


## Takes what the player can afford and returns the amount.
func pay_fine(amount_inr: int) -> int:
	var paid := clampi(amount_inr, 0, maxi(0, get_wallet_inr()))
	data["spent_inr"] = int(data.get("spent_inr", 0)) + paid
	_write()
	return paid


func record_challenge_time(seconds: float) -> void:
	var best := float(data.get("best_challenge_sec", 0.0))
	if best <= 0.0 or seconds < best:
		data["best_challenge_sec"] = snappedf(seconds, 0.01)
	_write()


func save_settings() -> void:
	_write()


func _write() -> bool:
	data["graphics_preset"] = int(GameConfig.graphics_preset)
	data["simple_controls"] = GameConfig.simple_controls
	data["camera_sensitivity"] = GameConfig.camera_sensitivity
	data["camera_invert_y"] = GameConfig.camera_invert_y
	data["show_touch_controls"] = GameConfig.show_touch_controls
	data["voiceover_enabled"] = GameConfig.voiceover_enabled
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true
