class_name StoryMissions
extends RefCounted
## The story in data/story_missions.json: who is in it, and each mission's steps and lines.

const DATA_PATH := "res://data/story_missions.json"

static var _data: Dictionary = {}


static func _ensure_loaded() -> void:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))


static func title() -> String:
	_ensure_loaded()
	return String(_data["title"])


static func chapter() -> String:
	_ensure_loaded()
	return String(_data["chapter"])


static func notice() -> String:
	_ensure_loaded()
	return String(_data["notice"])


static func count() -> int:
	_ensure_loaded()
	return _data["missions"].size()


static func get_mission(index: int) -> Dictionary:
	_ensure_loaded()
	return _data["missions"][clampi(index, 0, count() - 1)]


static func character(id: String) -> Dictionary:
	_ensure_loaded()
	return _data["characters"][id]


static func finished() -> int:
	return clampi(int(SaveManager.data.get("story_done", 0)), 0, count())


static func is_unlocked(index: int) -> bool:
	return index <= finished()


## The next unfinished mission, or the last one when the story is over.
static func next_index() -> int:
	return mini(finished(), count() - 1)
