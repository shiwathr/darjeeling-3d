class_name TaxiTrips
extends RefCounted
## The hand-made taxi trips in data/taxi_trips.json, plus fare and star rules.

const DATA_PATH := "res://data/taxi_trips.json"
## A trip pays its fare plus a tip of up to this share. Firestore rules cap scores using the same share.
const MAX_TIP_SHARE := 0.5
const COMFORT_STAR_PCT := 70.0

static var _stops: Dictionary = {}
static var _trips: Array = []


static func _ensure_loaded() -> void:
	if not _trips.is_empty():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		_stops = parsed.get("stops", {})
		_trips = parsed.get("trips", [])


static func count() -> int:
	_ensure_loaded()
	return _trips.size()


static func get_trip(index: int) -> Dictionary:
	_ensure_loaded()
	return _trips[clampi(index, 0, _trips.size() - 1)]


static func stop_ids() -> Array:
	_ensure_loaded()
	return _stops.keys()


static func stop_name(stop_id: String) -> String:
	_ensure_loaded()
	return String(_stops[stop_id]["name"])


static func stop_pos(stop_id: String) -> Vector3:
	_ensure_loaded()
	var p: Array = _stops[stop_id]["pos_xz"]
	return Vector3(float(p[0]), WorldDatabase.get_surface_height(float(p[0]), float(p[1])), float(p[1]))


## Trips open one at a time: the first is always open, each next one after finishing the one before.
static func is_unlocked(index: int) -> bool:
	return index <= 0 or SaveManager.get_trip_record(String(get_trip(index - 1)["id"])).get("stars", 0) > 0


static func next_index() -> int:
	for i in range(count()):
		if int(SaveManager.get_trip_record(String(get_trip(i)["id"])).get("stars", 0)) == 0:
			return i
	return 0


## Generous target: about 20 km/h on average plus time to pull away and stop.
static func target_seconds(distance_m: float) -> float:
	return 25.0 + distance_m / 5.6


static func rate(trip: Dictionary, comfort_pct: float, seconds: float, target_sec: float) -> Dictionary:
	var on_time := seconds <= target_sec
	var fare := int(trip["fare_inr"])
	var tip := int(floor(fare * MAX_TIP_SHARE * clampf(comfort_pct, 0.0, 100.0) / 100.0 * (1.0 if on_time else 0.5)))
	return {
		"fare": fare,
		"tip": tip,
		"total": fare + tip,
		"on_time": on_time,
		"comfort": comfort_pct,
		"stars": 1 + int(comfort_pct >= COMFORT_STAR_PCT) + int(on_time),
	}
