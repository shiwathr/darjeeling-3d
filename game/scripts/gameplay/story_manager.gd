class_name StoryManager
extends Node3D
## Story mode: walk or drive around town, get in and out of cars, and play the missions in data/story_missions.json.

signal objective_changed(title: String, detail: String)
signal dialogue_line(who: String, text_en: String, text_ne: String)
signal prompt_changed(text: String)
signal title_card(big: String, small: String)
signal choice_requested(choice: Dictionary)
signal photo_taken
signal mission_finished(index: int, reward_inr: int)
signal mission_failed(index: int, reason: String)

enum State { FREE, MISSION, WAITING }  # WAITING: a result card is open, or a taxi trip is running

const YELLOW := Color(0.98, 0.78, 0.16)
const GREEN := Color(0.18, 0.88, 0.45)
const START_RADIUS_M := 12.0
const STOP_RADIUS_M := 16.0
const TALK_RADIUS_M := 5.5
const USE_RADIUS_M := 4.5
const PHOTO_NEAR_M := 3.0
const PHOTO_FAR_M := 16.0
const PHOTO_ANGLE_DEG := 40.0
const SHOW_ROUTE_BEYOND_M := 45.0
const GROUND_WITHIN_M := 90.0
const GET_IN_RADIUS_M := 4.2
const GET_OUT_BELOW_KMH := 8.0
const WITNESS_RADIUS_M := 25.0
const RECKLESS_KMH := 30.0
const LINE_SEC := 5.5
const TITLE_SEC := 3.4
const CATCH_M := 16.0
const CATCH_SEC := 12.0
const LOSE_M := 170.0
const FINE_PER_STAR_INR := 50

var state: int = State.WAITING
var mission_index: int = 0
var step_i: int = 0
var guide: RouteGuide
var rival: PathCar

var _world
var _mission: Dictionary = {}
var _step: Dictionary = {}
var _own_car: bool = true
var _car_kind: String = "taxi"
var _car_color: Color = Color.WHITE
var _cast: Dictionary = {}  # id -> {node, pos, grounded}
var _talking: bool = false  # Lines are being spoken; the step goes on when they end
var _choosing: bool = false
var _use_left: float = -1.0
var _photo_i: int = 0
var _hero: String = "aarav"
var _leads: Dictionary = {}  # Where each lead was left when switching
var _on_hold: bool = false
var _lines: Array = []
var _line_timer: float = 0.0
var _catch: float = 0.0
var _prompt: String = ""
var _reckless_cooldown: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	guide = RouteGuide.new()
	guide.name = "StoryGuide"
	add_child(guide)


func setup(world) -> void:
	_world = world
	_world.police.enabled = true
	_world.police.busted.connect(_on_busted)
	_world.police.escaped.connect(_on_escaped)
	_world.vehicle.collision_mask |= PathCar.LAYER
	_world.avatar_mgr.avatar.enter_story_mode()
	start_mission(GameConfig.story_mission_index)
	if GameConfig.play_story_opening:
		GameConfig.play_story_opening = false
		_play_opening()


func _play_opening() -> void:
	_on_hold = true
	_world.hud.visible = false
	guide.visible = false
	_world.avatar_mgr.avatar.set_physics_process(false)
	var opening := StoryOpening.new()
	add_child(opening)
	_world.streamer.set_target(opening.camera)
	opening.play(StoryMissions.opening(), _world.streamer)
	await opening.finished
	opening.queue_free()
	_on_hold = false
	_world.hud.visible = true
	guide.visible = true
	_world.avatar_mgr.avatar.set_physics_process(is_on_foot())
	_world.streamer.set_target(_world.avatar_mgr.get_active_node())
	_world.streamer.force_load_around(_here(), 1)
	_world.camera_rig.camera.current = true
	_show_title()


## Nobody is talking and no mission is running.
func is_free() -> bool:
	return state == State.FREE and not _talking and not _choosing


func is_on_foot() -> bool:
	return _world.avatar_mgr.current_type != AvatarManager.AvatarType.CAR


## Where the player's own taxi stands while they are out of it.
func own_car_position() -> Vector3:
	if _own_car:
		return _world.vehicle.global_position if _world != null and is_on_foot() else Vector3.INF
	var car: Dictionary = _world.parked.find_mine()
	return car["node"].global_position if not car.is_empty() else Vector3.INF


func current_step_type() -> String:
	return String(_step.get("type", "")) if state == State.MISSION else ""


# --- Missions ---

func start_mission(index: int) -> void:
	_clear_mission()
	mission_index = index
	GameConfig.story_mission_index = index
	_mission = StoryMissions.get_mission(index)
	var steps: Array = _mission["steps"]
	var start := StoryMissions.place_pos(String(_mission["start"]))
	var first_goal := StoryMissions.place_pos(String(_mission.get("facing", steps[0].get("to", ""))))
	var on_foot := bool(_mission.get("on_foot", false))
	# Chases and races begin at the stop itself, behind or beside the other car
	var back := 8.0 if String(steps[0]["type"]) in ["chase", "race"] else float(_mission.get("back", 30.0))
	var pose := RoutePlanner.get_approach_pose(start, first_goal, back)
	_world.streamer.force_load_around(start, 1)
	_world.parked.remove_mine()
	_world.avatar_mgr.switch_to(AvatarManager.AvatarType.CAR)
	_hero = String(_mission["hero"])
	_world.avatar_mgr.avatar.set_person(_hero, StoryMissions.character(_hero))
	# Karan drives the taxi; the others have their own car
	var car: Dictionary = _car_of(_hero)
	_set_car(String(car["kind"]), Color(String(car["color"])), true)
	# Close to the road, because a parked car does not drop onto it
	_world.vehicle.reset_to_pose(pose["pos"] + Vector3(0.0, 0.5, 0.0), pose["yaw_deg"])
	_world.set_story_atmosphere(String(_mission["time"]), String(_mission["weather"]))
	_world.parked.clear_around(pose["pos"], 14.0)
	state = State.MISSION
	_say(_mission["intro"])
	for entry in _mission.get("cast", []):
		_place(entry)
	if on_foot:
		_world.avatar_mgr.exit_vehicle()
	_world.camera_rig.set_mode(CameraRig.Mode.CHASE)
	_world.camera_rig.set_target(_world.avatar_mgr.get_active_node(), true)
	_begin_step(0)
	if not GameConfig.play_story_opening:
		_show_title()


func _show_title() -> void:
	_line_timer = TITLE_SEC  # The first line waits for the title to fade
	title_card.emit(String(_mission["title"]), "%s  ·  %s" % [_mission["year"], StoryMissions.character(_hero)["full_name"]] if _mission.has("year") else String(StoryMissions.character(_hero)["name"]))


func _car_of(lead: String) -> Dictionary:
	return StoryMissions.character(lead).get("car", {"kind": "taxi", "color": "ffffff"})


func restart_mission() -> void:
	start_mission(mission_index)


func start_next_mission() -> void:
	start_mission(StoryMissions.next_index())


## Explore the town with this lead's next mission marked on the map.
func enter_free_roam() -> void:
	_clear_mission()
	state = State.FREE
	var next := StoryMissions.next_for(_hero)
	if next >= 0:
		var mission := StoryMissions.get_mission(next)
		guide.set_beacon(StoryMissions.place_pos(String(mission["start"])), YELLOW)
		guide.plan(_here())
		emit_signal("objective_changed", "Free roam", "Next: %s, at the yellow marker" % String(mission["title"]))
	elif StoryMissions.finished() < StoryMissions.count():
		var lead := String(StoryMissions.get_mission(StoryMissions.next_index())["hero"])
		emit_signal("objective_changed", "Free roam", "Switch to %s for the next mission" % String(StoryMissions.character(lead)["name"]))
	else:
		emit_signal("objective_changed", "Free roam", "Story finished for now. The town is yours")


## Free roam only: carry on as the next lead, who is wherever you last left them.
func switch_lead() -> void:
	if state != State.FREE:
		_world.hud.show_toast("You can switch in free roam")
		return
	if _world.police.stars > 0:
		_world.hud.show_toast("Lose the police first")
		return
	var car: Node3D = _world.vehicle
	_leads[_hero] = {
		"on_foot": is_on_foot(), "at": _world.avatar_mgr.get_active_node().global_transform,
		"car": car.global_transform, "kind": _car_kind, "color": _car_color, "mine": _own_car,
	}
	_hero = StoryMissions.LEADS[(StoryMissions.LEADS.find(_hero) + 1) % StoryMissions.LEADS.size()]
	_world.parked.remove_mine()
	_world.avatar_mgr.switch_to(AvatarManager.AvatarType.CAR)
	_world.avatar_mgr.avatar.set_person(_hero, StoryMissions.character(_hero))
	if _leads.has(_hero):
		var was: Dictionary = _leads[_hero]
		_world.streamer.force_load_around(was["at"].origin, 1)
		_set_car(was["kind"], was["color"], was["mine"])
		_world.vehicle.place_at(was["car"])
		if was["on_foot"]:
			_world.avatar_mgr.exit_vehicle()
			_world.avatar_mgr.avatar.global_transform = was["at"]
	else:
		var home := StoryMissions.place_pos(String(StoryMissions.character(_hero)["home"]))
		var pose := RoutePlanner.get_approach_pose(home, StoryMissions.place_pos("municipality"), 6.0)
		_world.streamer.force_load_around(home, 1)
		var own := _car_of(_hero)
		_set_car(String(own["kind"]), Color(String(own["color"])), true)
		_world.vehicle.reset_to_pose(pose["pos"] + Vector3(0.0, 0.5, 0.0), pose["yaw_deg"])
		_world.parked.clear_around(pose["pos"], 14.0)
		_world.avatar_mgr.exit_vehicle()
	_world.camera_rig.set_target(_world.avatar_mgr.get_active_node(), true)
	title_card.emit(String(StoryMissions.character(_hero)["full_name"]), "")
	enter_free_roam()


## Hands the taxi over to a taxi trip.
func pause_for_taxi() -> void:
	_clear_mission()
	state = State.WAITING
	_world.parked.remove_mine()
	_set_car("taxi", Color.WHITE, true)
	_set_prompt("")


func _clear_mission() -> void:
	guide.clear()
	_world.police.reset()
	_step = {}
	_lines.clear()
	_catch = 0.0
	if rival != null:
		rival.queue_free()
		rival = null
	for entry in _cast.values():
		entry["node"].queue_free()
	_cast.clear()
	_talking = false
	_choosing = false
	_use_left = -1.0


func _begin_step(i: int) -> void:
	step_i = i
	var steps: Array = _mission["steps"]
	_talking = false
	_use_left = -1.0
	_photo_i = 0
	if i >= steps.size():
		# The closing lines are part of the mission; the reward comes after them
		_step = {"type": "ending", "text": String(_mission["title"])}
		guide.clear()
		_world.police.set_wanted(0)
		_talk(_mission["outro"])
		return
	_step = steps[i]
	_catch = 0.0
	guide.clear()
	if String(_step["type"]) != "talk":  # A conversation waits until the player walks up
		_say(_step.get("lines", []))
	if _step.has("stars"):
		_world.police.set_wanted(int(_step["stars"]))
	match String(_step["type"]):
		"drive":
			_guide_to(StoryMissions.place_pos(String(_step["to"])))
		"talk":
			var who := String(_step["who"])
			if not _cast.has(who):
				_place({"id": who, "at": String(_step["to"])})
			_guide_on_foot(_cast[who]["pos"])
		"use":
			if _step.has("at"):
				_guide_on_foot(_spot(_step))
		"photo":
			_guide_on_foot(_cast[String(_step["of"][0])]["pos"])
		"choice":
			_choosing = true
			_set_prompt("")
			choice_requested.emit(_step)
		"chase", "race":
			_start_rival()


func _start_rival() -> void:
	var from := StoryMissions.place_pos(String(_step["from"]))
	var route: PackedVector3Array = RoutePlanner.find_route(from, StoryMissions.place_pos(String(_step["to"])))["points"]
	var racing := String(_step["type"]) == "race"
	# Getaway cars start ahead of the player; racers line up on the other side of the road
	var pts := TrafficManager.offset_path(route, -1.4 if racing else 0.0)
	var skip := 0.0 if racing else 32.0
	while pts.size() > 2 and skip > 0.0:
		skip -= pts[0].distance_to(pts[1])
		pts = pts.slice(1)
	rival = PathCar.create(String(_step["kind"]), Color(String(_step["color"])))
	add_child(rival)
	rival.set_path(pts)
	_world.parked.clear_around(from, 30.0)
	if racing:
		_guide_to(StoryMissions.place_pos(String(_step["to"])))


func _guide_to(pos: Vector3) -> void:
	guide.set_beacon(pos, GREEN)
	guide.plan(_here())


## Marks a spot, and shows the way when it is not in sight.
func _guide_on_foot(pos: Vector3) -> void:
	guide.set_beacon(pos, GREEN)
	if guide.flat_distance(_here()) > SHOW_ROUTE_BEYOND_M:
		guide.plan(_here())


func _complete() -> void:
	var index := mission_index
	var reward := int(_mission["reward_inr"])
	guide.clear()
	_world.police.set_wanted(0)
	state = State.WAITING
	_set_prompt("")
	_lines.clear()
	SaveManager.record_story_mission(String(_mission["id"]), reward)
	emit_signal("objective_changed", String(_mission["title"]), "Mission complete")
	emit_signal("mission_finished", index, reward)


func fail(reason: String) -> void:
	if state != State.MISSION:
		return
	_clear_mission()
	state = State.WAITING
	_set_prompt("")
	emit_signal("objective_changed", String(_mission["title"]), "Mission failed")
	emit_signal("mission_failed", mission_index, reason)


func _on_escaped() -> void:
	_world.hud.show_toast("You lost them!")
	if current_step_type() == "lose_police":
		_begin_step(step_i + 1)


func _on_busted(stars: int) -> void:
	var fine := SaveManager.pay_fine(FINE_PER_STAR_INR * stars)
	var text := "Caught by the police. Fine: ₹%d" % fine
	# Only missions about escaping the police end here. Otherwise pay and carry on
	if state == State.MISSION and _mission["steps"].any(func(step): return step.has("stars")):
		fail(text)
	else:
		_world.hud.show_toast(text)


# --- Every frame ---

func _physics_process(delta: float) -> void:
	if _world == null or _on_hold:
		return
	_speak(delta)
	_update_cast(delta)
	if state == State.WAITING:
		return
	_update_prompt()
	_watch_driving(delta)
	if state == State.FREE:
		_process_free(delta)
	else:
		_process_step(delta)


func _process_free(delta: float) -> void:
	var next := StoryMissions.next_for(_hero)
	if next < 0 or _world.interiors.is_inside():
		return
	guide.update(_here(), delta)
	if guide.flat_distance(_here()) < START_RADIUS_M and _speed_kmh() < GET_OUT_BELOW_KMH and _world.police.stars == 0:
		start_mission(next)


func _process_step(delta: float) -> void:
	var title := String(_step.get("text", ""))
	if _talking:
		emit_signal("objective_changed", title, "")
		if _lines.is_empty() and _line_timer <= 0.0:
			if String(_step["type"]) == "ending":
				_complete()
			else:
				_begin_step(step_i + 1)
		return
	match String(_step["type"]):
		"drive":
			guide.update(_here(), delta)
			if is_on_foot():
				emit_signal("objective_changed", title, "Get in a car")
				return
			var near := guide.flat_distance(_here()) < STOP_RADIUS_M
			emit_signal("objective_changed", title, "Stop here" if near else RouteGuide.distance_text(guide.remaining_m()))
			if near and _speed_kmh() < GET_OUT_BELOW_KMH:
				if _world.police.stars > 0:
					emit_signal("objective_changed", title, "Lose the police first")
				else:
					_arrive()
		"talk":
			_process_reach(title, delta)
		"use":
			_process_use(title, delta)
		"photo":
			_process_reach(title + "  ·  %d of %d" % [_photo_i + 1, _step["of"].size()], delta)
		"lose_police":
			emit_signal("objective_changed", title, "Break their line of sight and stay hidden")
		"chase":
			_process_chase(delta, title)
		"race":
			_process_race(delta, title)


func _process_reach(title: String, delta: float) -> void:
	if not guide.route.is_empty():
		guide.update(_here(), delta)
	var left := guide.flat_distance(_here())
	if not is_on_foot():
		emit_signal("objective_changed", title, "Get out of the car" if left < 25.0 else RouteGuide.distance_text(left))
	elif String(_step["type"]) == "photo" and left < PHOTO_FAR_M:
		emit_signal("objective_changed", title, "Take the photo" if _photo_ready() else ("Step back" if left < PHOTO_NEAR_M else "Turn towards it"))
	else:
		emit_signal("objective_changed", title, RouteGuide.distance_text(left))


func _process_use(title: String, delta: float) -> void:
	if _use_left < 0.0:
		if _step.has("at"):
			_process_reach(title, delta)
		else:
			var in_car := bool(_step.get("in_car", false))
			emit_signal("objective_changed", title, "" if in_car != is_on_foot() else ("Get in the car" if in_car else "Get out of the car"))
		return
	_use_left -= delta
	var seconds := float(_step.get("seconds", 0.0))
	emit_signal("objective_changed", title, "%.0f%%" % (100.0 * clampf(1.0 - _use_left / maxf(seconds, 0.01), 0.0, 1.0)))
	if not _can_use():
		_use_left = -1.0
	elif _use_left <= 0.0:
		_use_left = -1.0
		_talk(_step.get("done", []))


## The car stops at a place: passengers get in or out before the story goes on.
func _arrive() -> void:
	if _step.has("board"):
		_remove(String(_step["board"]))
	if _step.has("drop"):
		_place({"id": String(_step["drop"]), "at": String(_step["to"])})
	_talk(_step.get("done", []))


func _process_chase(delta: float, title: String) -> void:
	var gap := rival.global_position.distance_to(_here())
	# Waits a little for a player who falls behind, and hurries when followed closely
	var pace := remap(clampf(gap, 20.0, 110.0), 20.0, 110.0, 1.25, 0.45)
	_drive_rival(float(_step["speed_ms"]) * pace, delta)
	guide.set_beacon(rival.global_position, Color(0.95, 0.28, 0.22))
	_world.hud.minimap.set_route(PackedVector2Array(), Vector2(rival.global_position.x, rival.global_position.z), true)
	if gap < CATCH_M and not is_on_foot():
		_catch += delta
	else:
		_catch = maxf(0.0, _catch - delta * 0.3)
	emit_signal("objective_changed", title, "%.0f m  ·  Caught %.0f%%" % [gap, minf(_catch / CATCH_SEC, 1.0) * 100.0])
	if _catch >= CATCH_SEC:
		_pull_over()
		_begin_step(step_i + 1)
	elif gap > LOSE_M:
		fail("The other driver got away")
	elif rival.at_end():
		fail("The other driver reached safety")


## The caught car stops at the roadside and no longer blocks the lane.
func _pull_over() -> void:
	rival.collision_layer = 0
	var left := rival.global_transform.basis.x
	create_tween().tween_property(rival, "global_position", rival.global_position + left * 2.4, 1.0)


func _process_race(delta: float, title: String) -> void:
	guide.update(_here(), delta)
	var left := guide.remaining_m()
	var rival_left := RoutePlanner.path_length(rival.path.slice(rival.path_i))
	# Keeps the race close without giving it away
	var pace := clampf(1.0 + (rival_left - left) / 300.0, 0.75, 1.3)
	_drive_rival(float(_step["speed_ms"]) * pace, delta)
	emit_signal("objective_changed", title, "%s  ·  You are %s" % [RouteGuide.distance_text(left), "first" if left < rival_left else "second"])
	if guide.flat_distance(_here()) < STOP_RADIUS_M and not is_on_foot():
		_begin_step(step_i + 1)
	elif rival.at_end():
		fail("%s got there first" % String(StoryMissions.character(String(_step["who"]))["name"]))


func _drive_rival(speed_ms: float, delta: float) -> void:
	var to := _here() - rival.global_position
	if to.length() < 5.5 and to.dot(rival.global_transform.basis.z) > 0.0:
		return  # The player is right in front
	rival.drive(speed_ms * rival.bend_factor() * delta, delta)


## Dangerous driving near people earns a star. Nobody gets hurt: they jump out of the way.
func _watch_driving(delta: float) -> void:
	_reckless_cooldown = maxf(0.0, _reckless_cooldown - delta)
	if is_on_foot() or _speed_kmh() < RECKLESS_KMH or _reckless_cooldown > 0.0:
		return
	if _world.life_mgr.count_people_within(_here(), 2.6) > 0:
		_reckless_cooldown = 12.0
		_world.police.add_star("Dangerous driving!")


# --- Getting in and out ---

func press_action() -> void:
	if state == State.WAITING or _choosing or _on_hold:
		return
	if _talking:
		_line_timer = 0.0
		return
	if _step_action() != "":
		_do_step_action()
		return
	if _world.avatar_mgr.entry.is_busy():
		return
	if not is_on_foot():
		if not _world.avatar_mgr.entry.can_get_out():
			return
		if _speed_kmh() < GET_OUT_BELOW_KMH:
			_world.avatar_mgr.exit_vehicle(true)
		else:
			_world.hud.show_toast("Stop the car first")
		return
	var car := _car_in_reach()
	if car.is_empty():
		return
	_world.avatar_mgr.entry.get_in(car.get("node", _world.vehicle), _sit_down_in.bind(car))


## The player sits in this car now, and gets its controls.
func _sit_down_in(car: Dictionary) -> void:
	if not car.has("node"):
		_world.avatar_mgr.enter_vehicle()
		return
	var node: Node3D = car["node"]
	var at := node.global_transform
	var witnessed: bool = _world.life_mgr.count_people_within(at.origin, WITNESS_RADIUS_M) > 0
	_world.parked.leave(_car_kind, _car_color, _world.vehicle.global_transform, _own_car)
	_world.parked.take(car)
	_set_car(car["kind"], car["color"], car["mine"])
	_world.vehicle.place_at(at)
	_world.avatar_mgr.enter_vehicle()
	if not car["mine"]:
		if witnessed:
			_world.police.add_star("Someone saw you take that car!")
		else:
			_world.hud.show_toast("%s. Nobody saw you" % String(CarMesh.KINDS[_car_kind]["name"]))


## The player's current car, or a parked one. The current car has no "node".
func _car_in_reach() -> Dictionary:
	var here := _here()
	var parked: Dictionary = _world.parked.nearest(here, GET_IN_RADIUS_M)
	var own_m: float = _world.vehicle.global_position.distance_to(here)
	if own_m < GET_IN_RADIUS_M and (parked.is_empty() or own_m <= parked["node"].global_position.distance_to(here)):
		return {"kind": _car_kind, "mine": _own_car}
	return parked


func _set_car(kind: String, color: Color, mine: bool) -> void:
	_car_kind = kind
	_car_color = color
	_own_car = mine
	_world.vehicle.set_look(kind, color)


## What the action button does for the current step, or nothing.
func _step_action() -> String:
	if state != State.MISSION or _use_left >= 0.0:
		return ""
	match String(_step["type"]):
		"talk":
			if is_on_foot() and guide.flat_distance(_here()) < TALK_RADIUS_M:
				return "TALK\n%s [E]" % String(StoryMissions.character(String(_step["who"]))["name"])
		"use":
			if _can_use():
				return "%s\n[E]" % String(_step["label"])
		"photo":
			if _photo_ready():
				return "TAKE PHOTO\n[E]"
	return ""


func _do_step_action() -> void:
	match String(_step["type"]):
		"talk":
			_face_player(String(_step["who"]))
			_talk(_step.get("lines", []))
		"use":
			_set_prompt("")
			_use_left = float(_step.get("seconds", 0.0))
		"photo":
			photo_taken.emit()
			AudioManager.play_sound("shutter")
			_photo_i += 1
			if _photo_i >= _step["of"].size():
				_photo_i -= 1
				_talk(_step.get("done", []))
			else:
				_guide_on_foot(_cast[String(_step["of"][_photo_i])]["pos"])


func _can_use() -> bool:
	if bool(_step.get("in_car", false)):
		return not is_on_foot() and _speed_kmh() < GET_OUT_BELOW_KMH
	if not is_on_foot():
		return false
	if _step.has("at"):
		return guide.flat_distance(_here()) < USE_RADIUS_M
	return _here().distance_to(_world.vehicle.global_position) < GET_IN_RADIUS_M


func _photo_ready() -> bool:
	var to := guide.target_pos - _here()
	to.y = 0.0
	if not is_on_foot() or to.length() < PHOTO_NEAR_M or to.length() > PHOTO_FAR_M:
		return false
	return _world.avatar_mgr.avatar.global_transform.basis.z.angle_to(to) < deg_to_rad(PHOTO_ANGLE_DEG)


## The player picked an option of the current choice.
func choose(option_i: int) -> void:
	if not _choosing:
		return
	_choosing = false
	var picked: Dictionary = _step["options"][option_i]
	SaveManager.record_story_choice(_step, picked)
	_talk(picked.get("lines", []))


func _update_prompt() -> void:
	if _choosing or _use_left >= 0.0 or _world.avatar_mgr.entry.is_busy():
		_set_prompt("")
		return
	if _talking:
		_set_prompt("NEXT\n[E]")
		return
	var action := _step_action()
	if action != "":
		_set_prompt(action)
		return
	if not is_on_foot():
		_set_prompt("GET OUT\n[E]" if _speed_kmh() < GET_OUT_BELOW_KMH and _world.avatar_mgr.entry.can_get_out() else "")
		return
	var car := _car_in_reach()
	if car.is_empty():
		_set_prompt("")
	else:
		_set_prompt("GET IN\n%s [E]" % ("Your car" if car["mine"] else ("Taxi" if car["kind"] == "taxi" else String(CarMesh.KINDS[car["kind"]]["name"]))))


func _set_prompt(text: String) -> void:
	if text != _prompt:
		_prompt = text
		emit_signal("prompt_changed", text)


# --- People and lines ---

## Puts a person or thing at the roadside. "along" and "side" are metres along and away from the middle of the road.
func _place(entry: Dictionary) -> void:
	var id := String(entry["id"])
	_remove(id)
	var node: Node3D
	if entry.has("prop"):
		node = StoryProps.create(String(entry["prop"]))
	else:
		var look := StoryMissions.character(id)
		node = CharacterModel.create(id, Color(String(look["jacket"])), look)
	add_child(node)
	var pos := _spot(entry)
	node.global_position = pos + Vector3(0.0, RoadBuilder.ROAD_DECK_OFFSET_M, 0.0)
	var road := _road_at(String(entry["at"]))
	var to_road: Vector3 = road["pos"] - pos
	node.rotation.y = atan2(to_road.x, to_road.z) + deg_to_rad(float(entry.get("turn", 0.0)))
	_cast[id] = {"node": node, "pos": pos, "grounded": false}


func _remove(id: String) -> void:
	if _cast.has(id):
		_cast[id]["node"].queue_free()
		_cast.erase(id)


func _road_at(place: String) -> Dictionary:
	return WorldDatabase.get_nearest_road_point(StoryMissions.place_pos(place), true)


func _spot(entry: Dictionary) -> Vector3:
	var road := _road_at(String(entry["at"]))
	var along := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(float(road["yaw_deg"])))
	var side := along.cross(Vector3.UP)
	return road["pos"] + along * float(entry.get("along", 0.0)) + side * float(entry.get("side", 3.4))


## People stand on the real ground, which is only there once the town around them has loaded.
func _update_cast(delta: float) -> void:
	for entry in _cast.values():
		var node: Node3D = entry["node"]
		if node is CharacterModel:
			node.animate(0.0, delta)
		if not entry["grounded"] and node.global_position.distance_to(_here()) < GROUND_WITHIN_M:
			var hit := _ground_below(entry["pos"])
			if hit != Vector3.INF:
				node.global_position = hit
				entry["grounded"] = true


func _face_player(id: String) -> void:
	var to: Vector3 = _here() - _cast[id]["node"].global_position
	_cast[id]["node"].rotation.y = atan2(to.x, to.z)


## The road or ground at this point, or INF where none has loaded.
func _ground_below(pos: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 4, 0), pos - Vector3(0, 6, 0), 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit["position"] if not hit.is_empty() else Vector3.INF


## Speaks these lines now, then goes on to the next step.
func _talk(lines: Array) -> void:
	_lines.clear()
	_line_timer = 0.0
	_talking = true
	_say(lines)


func _say(lines: Array) -> void:
	if _lines.is_empty():
		_line_timer = 0.0
	_lines.append_array(StoryMissions.lines_for_now(lines))


func _speak(delta: float) -> void:
	_line_timer -= delta
	if _line_timer > 0.0 or _lines.is_empty():
		return
	_line_timer = LINE_SEC
	var line: Array = _lines.pop_front()
	emit_signal("dialogue_line", String(StoryMissions.character(String(line[0]))["name"]), String(line[1]), String(line[2]))


func _here() -> Vector3:
	return _world.avatar_mgr.get_active_node().global_position


func _speed_kmh() -> float:
	return 0.0 if is_on_foot() else _world.vehicle.linear_velocity.length() * 3.6
