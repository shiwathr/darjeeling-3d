class_name StoryManager
extends Node3D
## Story mode: walk or drive around town, get in and out of cars, and play the missions in data/story_missions.json.

signal objective_changed(title: String, detail: String)
signal dialogue_line(who: String, text_en: String, text_ne: String)
signal prompt_changed(text: String)
signal mission_finished(index: int, reward_inr: int)
signal mission_failed(index: int, reason: String)

enum State { FREE, MISSION, WAITING }  # WAITING: a result card is open, or a taxi trip is running

const YELLOW := Color(0.98, 0.78, 0.16)
const GREEN := Color(0.18, 0.88, 0.45)
const START_RADIUS_M := 12.0
const STOP_RADIUS_M := 16.0
const WALK_RADIUS_M := 5.5
const GET_IN_RADIUS_M := 4.2
const GET_OUT_BELOW_KMH := 8.0
const WITNESS_RADIUS_M := 25.0
const RECKLESS_KMH := 30.0
const LINE_SEC := 5.5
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
var _npc: CharacterModel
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
	var start := TaxiTrips.stop_pos(String(_mission["start"]))
	var first_goal := TaxiTrips.stop_pos(String(steps[0]["to"]))
	var on_foot := bool(_mission.get("on_foot", false))
	# Chases and races begin at the stop itself, behind or beside the other car
	var back := 8.0 if String(steps[0]["type"]) in ["chase", "race"] else 30.0
	var pose := RoutePlanner.get_approach_pose(start, first_goal, back)
	_world.streamer.force_load_around(start, 1)
	_world.parked.remove_mine()
	_world.avatar_mgr.switch_to(AvatarManager.AvatarType.CAR)
	var hero := String(_mission["hero"])
	_world.avatar_mgr.avatar.set_person(hero, Color(String(StoryMissions.character(hero)["jacket"])))
	# Karan drives the taxi; the others have their own car
	var car: Dictionary = _mission.get("car", {"kind": "taxi", "color": "ffffff"})
	_set_car(String(car["kind"]), Color(String(car["color"])), true)
	# Close to the road, because a parked car does not drop onto it
	_world.vehicle.reset_to_pose(pose["pos"] + Vector3(0.0, 0.5, 0.0), pose["yaw_deg"])
	_world.set_story_atmosphere(String(_mission["time"]), String(_mission["weather"]))
	_world.parked.clear_around(pose["pos"], 14.0)
	state = State.MISSION
	_say(_mission["intro"])
	if _mission.has("npc"):
		_place_npc(String(_mission["npc"]), start)
	if on_foot:
		_world.avatar_mgr.exit_vehicle()
	_world.camera_rig.set_mode(CameraRig.Mode.CHASE)
	_world.camera_rig.set_target(_world.avatar_mgr.get_active_node(), true)
	_begin_step(0)


func restart_mission() -> void:
	start_mission(mission_index)


func start_next_mission() -> void:
	start_mission(StoryMissions.next_index())


## Explore the town with the next mission marked on the map.
func enter_free_roam() -> void:
	_clear_mission()
	state = State.FREE
	if StoryMissions.finished() < StoryMissions.count():
		var next := StoryMissions.get_mission(StoryMissions.next_index())
		guide.set_beacon(TaxiTrips.stop_pos(String(next["start"])), YELLOW)
		guide.plan(_here())
		emit_signal("objective_changed", "Free roam", "Next: %s, at the yellow marker" % String(next["title"]))
	else:
		emit_signal("objective_changed", "Free roam", "Chapter finished. The town is yours")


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
	if _npc != null:
		_npc.queue_free()
		_npc = null


func _begin_step(i: int) -> void:
	step_i = i
	var steps: Array = _mission["steps"]
	if i >= steps.size():
		_complete()
		return
	_step = steps[i]
	_catch = 0.0
	guide.clear()
	_say(_step.get("lines", []))
	if _step.has("stars"):
		_world.police.set_wanted(int(_step["stars"]))
	match String(_step["type"]):
		"drive":
			_guide_to(TaxiTrips.stop_pos(String(_step["to"])))
		"walk":
			_place_npc(String(_step["npc"]), TaxiTrips.stop_pos(String(_step["to"])))
			guide.set_beacon(_npc.global_position, GREEN)
		"chase", "race":
			_start_rival()


func _start_rival() -> void:
	var from := TaxiTrips.stop_pos(String(_step["from"]))
	var route: PackedVector3Array = RoutePlanner.find_route(from, TaxiTrips.stop_pos(String(_step["to"])))["points"]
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
		_guide_to(TaxiTrips.stop_pos(String(_step["to"])))


func _guide_to(pos: Vector3) -> void:
	guide.set_beacon(pos, GREEN)
	guide.plan(_here())


func _complete() -> void:
	var index := mission_index
	var reward := int(_mission["reward_inr"])
	guide.clear()
	_world.police.set_wanted(0)
	state = State.WAITING
	_set_prompt("")
	_lines.clear()
	_say(_mission["outro"])
	SaveManager.record_story_mission(index, reward)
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
	if state == State.MISSION:
		fail(text)
	else:
		_world.hud.show_toast(text)


# --- Every frame ---

func _physics_process(delta: float) -> void:
	if _world == null:
		return
	_speak(delta)
	if _npc != null:
		_npc.animate(0.0, delta)
	if state == State.WAITING:
		return
	_update_prompt()
	_watch_driving(delta)
	if state == State.FREE:
		_process_free(delta)
	else:
		_process_step(delta)


func _process_free(delta: float) -> void:
	if StoryMissions.finished() >= StoryMissions.count():
		return
	guide.update(_here(), delta)
	if guide.flat_distance(_here()) < START_RADIUS_M and _speed_kmh() < GET_OUT_BELOW_KMH and _world.police.stars == 0:
		start_next_mission()


func _process_step(delta: float) -> void:
	var title := String(_step["text"])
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
					_begin_step(step_i + 1)
		"walk":
			emit_signal("objective_changed", title, "Get out of the car" if not is_on_foot() else RouteGuide.distance_text(guide.flat_distance(_here())))
			if is_on_foot() and guide.flat_distance(_here()) < WALK_RADIUS_M:
				_begin_step(step_i + 1)
		"lose_police":
			emit_signal("objective_changed", title, "Break their line of sight and stay hidden")
		"chase":
			_process_chase(delta, title)
		"race":
			_process_race(delta, title)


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
	if state == State.WAITING:
		return
	if not is_on_foot():
		if _speed_kmh() < GET_OUT_BELOW_KMH:
			_world.avatar_mgr.exit_vehicle()
		else:
			_world.hud.show_toast("Stop the car first")
		return
	var car := _car_in_reach()
	if car.is_empty():
		return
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


func _update_prompt() -> void:
	if not is_on_foot():
		_set_prompt("GET OUT\n[E]" if _speed_kmh() < GET_OUT_BELOW_KMH else "")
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

func _place_npc(id: String, stop: Vector3) -> void:
	if _npc != null:
		_npc.queue_free()
	_npc = CharacterModel.create(id, Color(String(StoryMissions.character(id)["jacket"])))
	add_child(_npc)
	var road := WorldDatabase.get_nearest_road_point(stop, true)
	var side := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(float(road["yaw_deg"])))
	_npc.global_position = _on_ground(stop + side * 3.4)
	_npc.look_at(_npc.global_position + side, Vector3.UP)


## Drops a point onto the road or ground below it.
func _on_ground(pos: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 4, 0), pos - Vector3(0, 6, 0), 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit["position"] if not hit.is_empty() else pos + Vector3(0, RoadBuilder.ROAD_DECK_OFFSET_M, 0)


func _say(lines: Array) -> void:
	if _lines.is_empty():
		_line_timer = 0.0
	_lines.append_array(lines)


func _speak(delta: float) -> void:
	if _lines.is_empty():
		return
	_line_timer -= delta
	if _line_timer > 0.0:
		return
	_line_timer = LINE_SEC
	var line: Array = _lines.pop_front()
	emit_signal("dialogue_line", String(StoryMissions.character(String(line[0]))["name"]), String(line[1]), String(line[2]))


func _here() -> Vector3:
	return _world.avatar_mgr.get_active_node().global_position


func _speed_kmh() -> float:
	return 0.0 if is_on_foot() else _world.vehicle.linear_velocity.length() * 3.6
