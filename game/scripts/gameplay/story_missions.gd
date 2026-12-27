class_name StoryMissions
extends RefCounted
## The story in data/story_missions.json: who is in it, where things are, and each mission's steps and lines.

const DATA_PATH := "res://data/story_missions.json"
const LEADS := ["aarav", "maya", "karan"]

static var _data: Dictionary = {}


static func _ensure_loaded() -> void:
	if _data.is_empty():
		use_file(DATA_PATH)


## Tests use this to play missions that are not part of the released story.
static func use_file(path: String) -> void:
	_data = JSON.parse_string(FileAccess.get_file_as_string(path))


static func title() -> String:
	_ensure_loaded()
	return String(_data["title"])


static func chapter() -> String:
	_ensure_loaded()
	return String(_data["chapter"])


static func notice() -> String:
	_ensure_loaded()
	return String(_data["notice"])


## The narrated shots before the first mission.
static func opening() -> Array:
	_ensure_loaded()
	return _data.get("opening", [])


static func count() -> int:
	_ensure_loaded()
	return _data["missions"].size()


static func get_mission(index: int) -> Dictionary:
	_ensure_loaded()
	return _data["missions"][clampi(index, 0, count() - 1)]


static func character(id: String) -> Dictionary:
	_ensure_loaded()
	return _data["characters"][id]


static func character_ids() -> Array:
	_ensure_loaded()
	return _data["characters"].keys()


static func place_ids() -> Array:
	_ensure_loaded()
	return _data.get("places", {}).keys() + TaxiTrips.stop_ids()


## A story place, or a taxi stop with that name.
static func place_pos(id: String) -> Vector3:
	_ensure_loaded()
	var places: Dictionary = _data.get("places", {})
	if not places.has(id):
		return TaxiTrips.stop_pos(id)
	var p: Array = places[id]["pos_xz"]
	return Vector3(float(p[0]), WorldDatabase.get_surface_height(float(p[0]), float(p[1])), float(p[1]))


static func is_done(index: int) -> bool:
	return SaveManager.data["story_finished"].has(String(get_mission(index)["id"]))


static func finished() -> int:
	return range(count()).filter(is_done).size()


## A mission opens when every mission it "needs" is finished.
static func is_unlocked(index: int) -> bool:
	for id in get_mission(index).get("needs", []):
		if not SaveManager.data["story_finished"].has(id):
			return false
	return true


## The next unfinished mission, or the last one when the story is over.
static func next_index() -> int:
	for i in range(count()):
		if not is_done(i) and is_unlocked(i):
			return i
	return count() - 1


## The next mission played as this lead, or -1.
static func next_for(lead: String) -> int:
	for i in range(count()):
		if String(get_mission(i)["hero"]) == lead and not is_done(i) and is_unlocked(i):
			return i
	return -1


## Lines are [who, English, Nepali], with an optional condition such as "partner=yes" on a remembered choice.
static func lines_for_now(lines: Array) -> Array:
	return lines.filter(func(line):
		if line.size() < 4:
			return true
		var cond := String(line[3]).split("=")
		return String(SaveManager.data["story_choices"].get(cond[0], "")) == cond[1]
	)
