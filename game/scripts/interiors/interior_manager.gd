class_name InteriorManager
extends Node3D
## Hotels, cafes and shops the player can walk into. Doors and steps stand in the town; the rooms are
## built high above it when someone goes in, so the town stays loaded and the windows show the real sky.
##
## Hotel: pay at reception, the room opens, sleep there and choose when to wake up. Your place is saved.
## Cafe: order at the counter, eat at the table, and run faster for a while.
## Shop: a jacket or running shoes to keep, or a snack to eat on the way.

signal prompt_changed(text: String)
signal choice_requested(choice: Dictionary)
signal said(text: String)
signal entered(place: Dictionary)
signal left(place: Dictionary)
signal slept(time_name: String)

const ROOM_HEIGHT_M := 1500.0
const DOOR_REACH_M := 1.9
const MEAL_SEC := 180.0
const SNACK_SEC := 90.0
const SHOES_PRICE := 600
const JACKET_PRICE := 250
const MENU := [["Darjeeling tea", 30, 90.0], ["Momo", 60, 180.0], ["Thukpa", 80, 240.0]]
const JACKETS := [["Red", "8c2f2a"], ["Green", "2f5d3a"], ["Yellow", "b08a3a"]]
const WAKE := [["Morning", "SUNRISE"], ["Midday", "DAY"], ["Evening", "SUNSET"]]

var inside: Dictionary = {}  # The place the player is in, or empty
var prompt: String = ""
## Says why nobody can go in right now, or "" when they can. "-" means there is no door button at all.
var refusal: Callable = func() -> String: return ""

var _avatar: AvatarController
var _rooms: RoomBuilder
var _spot: Dictionary = {}
var _asked: String = ""
var _meal_sec: float = 0.0
var _busy: bool = false


func setup(avatar: AvatarController) -> void:
	_avatar = avatar
	for place in WorldDatabase.doors:
		add_child(_build_door(place))


func is_inside() -> bool:
	return not inside.is_empty()


static func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


static func _outward(place: Dictionary) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, deg_to_rad(float(place["yaw"])))


## Where someone stands who just came out.
static func outside_of(place: Dictionary) -> Vector3:
	return _vec(place["door"]) + _outward(place) * 1.2 + Vector3.UP * 0.25


func _physics_process(_delta: float) -> void:
	if _avatar == null or _busy or _asked != "":
		return
	_spot = {}
	if not _avatar.visible or _avatar.kind != AvatarController.Kind.MAN:
		_set_prompt("")
		return
	if is_inside():
		var at := _avatar.global_position - _rooms.root.global_position
		var best := 1e9
		for s in _rooms.spots:
			var d := Vector2(at.x - s["at"].x, at.z - s["at"].z).length()
			if d < float(s["reach"]) and d < best and _label(String(s["do"])) != "":
				best = d
				_spot = s
		_set_prompt("" if _spot.is_empty() else _label(String(_spot["do"])) + "\n[E]")
		return
	for place in WorldDatabase.doors:
		var door := _vec(place["door"]) + _outward(place) * 0.8
		if absf(door.x - _avatar.global_position.x) < DOOR_REACH_M and door.distance_to(_avatar.global_position) < DOOR_REACH_M:
			if refusal.call() == "-":
				break
			_spot = {"do": "enter", "place": place}
			_set_prompt("GO IN\n[E]")
			return
	_set_prompt("")


func _process(delta: float) -> void:
	if is_inside():
		for p in get_tree().get_nodes_in_group("room_people"):
			p.animate(0.0, delta)


func _set_prompt(text: String) -> void:
	if text != prompt:
		prompt = text
		prompt_changed.emit(text)


## What the button says here. Empty when there is nothing to do.
func _label(what: String) -> String:
	match what:
		"leave": return "GO OUT"
		"reception": return "" if _has_room() else "TAKE A ROOM"
		"locked": return "" if _has_room() else "OPEN"
		"bed": return "SLEEP"
		"order": return "ORDER" if _meal_sec <= 0.0 else ""
		"eat": return "EAT" if _meal_sec > 0.0 else ""
		"counter": return "BUY"
		"jackets": return "JACKETS"
	return ""


func _has_room() -> bool:
	return String(SaveManager.data.get("hotel_room", "")) == String(inside.get("id", "-"))


func press_action() -> void:
	if _spot.is_empty() or _busy or _asked != "":
		return
	match String(_spot["do"]):
		"enter":
			var why: String = refusal.call()
			if why == "":
				enter(_spot["place"])
			else:
				said.emit(why)
		"leave": leave()
		"reception":
			_ask("reception", "Welcome to %s. A room for one night is ₹%d." % [inside["name"], int(inside["price"])], [["Take it ₹%d" % int(inside["price"]), 0], ["No, thanks", -1]])
		"locked": said.emit("The room is locked. Ask at reception")
		"bed":
			_ask("bed", "When do you want to wake up?", [[WAKE[0][0], 0], [WAKE[1][0], 1], [WAKE[2][0], 2], ["Not now", -1]])
		"order":
			_ask("order", "What would you like?", _priced(MENU))
		"eat": _eat()
		"counter":
			var goods := [["Snack ₹25", 0]]
			if not bool(SaveManager.data.get("running_shoes", false)):
				goods.append(["Running shoes ₹%d" % SHOES_PRICE, 1])
			_ask("counter", "Snacks give you energy. Running shoes make you faster for good.", goods + [["No, thanks", -1]])
		"jackets":
			_ask("jackets", "A new jacket is ₹%d. Which colour?" % JACKET_PRICE, [[JACKETS[0][0], 0], [JACKETS[1][0], 1], [JACKETS[2][0], 2], ["No, thanks", -1]])


func _priced(menu: Array) -> Array:
	var out := []
	for i in range(menu.size()):
		out.append(["%s ₹%d" % [menu[i][0], menu[i][1]], i])
	return out + [["No, thanks", -1]]


func _ask(about: String, question: String, options: Array) -> void:
	_asked = about
	_avatar.stop_input()
	_avatar.set_physics_process(false)
	_set_prompt("")
	choice_requested.emit({
		"title": String(inside["name"]), "ask": [question, "You have ₹%d" % SaveManager.get_wallet_inr()],
		"options": options.map(func(o): return {"label": o[0], "value": o[1]}),
	})
	_options = options


var _options: Array = []


## The player pressed one of the buttons of the last question.
func choose(i: int) -> void:
	if _asked == "":
		return
	var about := _asked
	var pick := int(_options[i][1])
	_asked = ""
	_avatar.set_physics_process(true)
	if pick < 0:
		return
	match about:
		"reception":
			if _pay(int(inside["price"])):
				SaveManager.data["hotel_room"] = String(inside["id"])
				SaveManager.save_settings()
				_open_bedroom()
				said.emit("Room 1 is yours tonight. The door is open")
		"bed": _sleep(String(WAKE[pick][1]))
		"order":
			if _pay(int(MENU[pick][1])):
				_meal_sec = float(MENU[pick][2])
				_rooms.meal.visible = true
				said.emit("%s is on the table by the door" % MENU[pick][0])
		"counter":
			if pick == 0 and _pay(25):
				_avatar.eat(SNACK_SEC)
				said.emit("Tasty! You run faster for a while")
			elif pick == 1 and _pay(SHOES_PRICE):
				SaveManager.data["running_shoes"] = true
				SaveManager.save_settings()
				_avatar.dress()
				said.emit("New running shoes. You are faster now")
		"jackets":
			if _pay(JACKET_PRICE):
				SaveManager.data["jackets"][_avatar.person_id()] = JACKETS[pick][1]
				SaveManager.save_settings()
				_avatar.dress()
				RoomBuilder.put_on_layer(_avatar, RoomBuilder.LAYER)
				said.emit("It suits you!")


func _pay(price: int) -> bool:
	if SaveManager.spend(price):
		AudioManager.play_sound("coin")
		return true
	said.emit("You need ₹%d but have ₹%d. Taxi trips pay well" % [price, SaveManager.get_wallet_inr()])
	return false


func _eat() -> void:
	_avatar.eat(_meal_sec)
	_meal_sec = 0.0
	_rooms.meal.visible = false
	said.emit("Delicious! You run faster for a while")


func _sleep(time_name: String) -> void:
	_busy = true
	_avatar.set_physics_process(false)
	await _fade(1.0, 0.8)
	if is_inside():
		SaveManager.data["hotel_room"] = ""  # Paid for one night
		slept.emit(time_name)
		said.emit("You slept well. Your game is saved")
	await _fade(0.0, 0.9)
	_avatar.set_physics_process(_avatar.visible)
	_busy = false


func _open_bedroom() -> void:
	if _rooms.bedroom_door != null:
		_rooms.bedroom_door.queue_free()
		_rooms.bedroom_door = null


func enter(place: Dictionary) -> void:
	_busy = true
	_set_prompt("")
	_avatar.stop_input()
	_avatar.set_physics_process(false)
	AudioManager.play_sound("door")
	await _fade(1.0, 0.25)
	inside = place
	_meal_sec = 0.0
	_rooms = RoomBuilder.build(place)
	_rooms.root.position = _vec(place["door"]) + Vector3.UP * ROOM_HEIGHT_M
	add_child(_rooms.root)
	if _has_room():
		_open_bedroom()
	_avatar.global_position = _rooms.root.position + Vector3(0, 0.05, -1.3)
	_avatar.rotation = Vector3(0, PI, 0)
	_avatar.velocity = Vector3.ZERO
	RoomBuilder.put_on_layer(_avatar, RoomBuilder.LAYER)
	entered.emit(place)
	await get_tree().physics_frame
	_avatar.set_physics_process(true)
	await _fade(0.0, 0.35)
	_busy = false


## Goes out through the door. Without the fade it happens at once, for when the game needs the player elsewhere.
func leave(at_once: bool = false) -> void:
	if not is_inside():
		return
	if not at_once:
		_busy = true
		_set_prompt("")
		_avatar.set_physics_process(false)
		AudioManager.play_sound("door")
		await _fade(1.0, 0.25)
		if not is_inside():
			return
	var place := inside
	inside = {}
	_asked = ""
	_rooms.root.queue_free()
	_rooms = null
	_avatar.global_position = outside_of(place)
	_avatar.rotation = Vector3(0, deg_to_rad(float(place["yaw"])), 0)
	_avatar.velocity = Vector3.ZERO
	RoomBuilder.put_on_layer(_avatar, 1)
	_set_prompt("")
	left.emit(place)
	_avatar.set_physics_process(_avatar.visible)
	_busy = false
	_fade(0.0, 0.35)


var _cover: ColorRect


func _fade(to: float, sec: float) -> void:
	if _cover == null:
		var layer := CanvasLayer.new()
		layer.layer = 0  # Under the buttons
		add_child(layer)
		_cover = ColorRect.new()
		_cover.color = Color(0, 0, 0, 0)
		_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
		_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_cover)
	var tw := create_tween()
	tw.tween_property(_cover, "color:a", to, sec)
	await tw.finished


# --- Outside ---

static var _stone := Color(0.52, 0.50, 0.46)


## A wooden front with a sign, an awning and steps down to the road.
func _build_door(place: Dictionary) -> Node3D:
	var holder := StaticBody3D.new()
	holder.name = "Door_%s" % place["id"]
	holder.collision_layer = 2
	holder.position = _vec(place["door"])
	holder.rotation.y = deg_to_rad(float(place["yaw"]))
	var b := RoomBuilder.new()
	b._st = RoundMesh.start()
	b.root = holder
	b._body = holder
	var trim: Color = {"hotel": Color(0.36, 0.16, 0.15), "cafe": Color(0.16, 0.30, 0.22), "shop": Color(0.16, 0.24, 0.38)}[String(place["kind"])]
	b._box(Vector3(-1.6, 0, -0.2), Vector3(1.6, 3.15, 0.10), trim)
	for x in [-1.05, 1.05]:
		b._box(Vector3(x - 0.42, 0.75, 0.10), Vector3(x + 0.42, 2.2, 0.13), Color(0.90, 0.86, 0.76))
		b._box(Vector3(x - 0.37, 0.80, 0.13), Vector3(x + 0.37, 2.15, 0.14), Color(0.30, 0.36, 0.40))
		b._box(Vector3(x - 0.02, 0.80, 0.14), Vector3(x + 0.02, 2.15, 0.15), Color(0.90, 0.86, 0.76))
	b._box(Vector3(-0.55, 0, 0.10), Vector3(0.55, 2.25, 0.14), Color(0.90, 0.86, 0.76))
	b._box(Vector3(-0.47, 0.03, 0.14), Vector3(0.47, 2.17, 0.17), Color(0.40, 0.26, 0.16))
	b._box(Vector3(-0.32, 1.1, 0.17), Vector3(0.32, 1.98, 0.18), Color(0.62, 0.56, 0.40))
	RoundMesh.ball(b._st, Vector3(0.38, 1.0, 0.20), Vector3(0.035, 0.035, 0.035), Color(0.72, 0.56, 0.26), 8)
	b._box(Vector3(-1.5, 2.62, 0.10), Vector3(1.5, 3.08, 0.17), trim.darkened(0.45))
	for i in range(8):  # Striped awning
		var x0 := -1.6 + i * 0.4
		var c := trim.lightened(0.15) if i % 2 == 0 else Color(0.88, 0.84, 0.74)
		var top := Vector3(0, 2.60, 0.12)
		var low := Vector3(0, 2.28, 1.0)
		var n := Vector3(0, 0.94, 0.34)
		for face in [n, -n]:
			RoundMesh._quad(b._st, [top + Vector3(x0, 0, 0), face], [top + Vector3(x0 + 0.4, 0, 0), face], [low + Vector3(x0 + 0.4, 0, 0), face], [low + Vector3(x0, 0, 0), face], c)
	_add_steps(b, holder.transform.affine_inverse() * _vec(place["road"]))
	b._solid(Vector3(-1.6, 0, -0.4), Vector3(1.6, 3.1, 0.12), holder)
	var mi := MeshInstance3D.new()
	mi.mesh = RoundMesh.finish(b._st)
	mi.visibility_range_end = 260.0
	holder.add_child(mi)
	var l := Label3D.new()
	l.text = String(place["name"])
	l.font_size = 64
	l.pixel_size = minf(0.0042, 2.8 / (String(place["name"]).length() * 34.0))
	l.outline_size = 0
	l.modulate = Color(0.98, 0.90, 0.68)
	l.position = Vector3(0, 2.85, 0.18)
	l.visibility_range_end = 90.0
	holder.add_child(l)
	return holder


## A landing before the door, then steps or a path to the edge of the road.
func _add_steps(b: RoomBuilder, road: Vector3) -> void:
	# The steps begin at the edge of the landing that is nearest to the road
	var middle := Vector3(0, 0, 0.8)
	var toward := Vector3(road.x, 0, road.z) - middle
	var reach := minf(1.45 / maxf(absf(toward.x), 0.001), 0.75 / maxf(absf(toward.z), 0.001))
	var landing := middle + toward * minf(reach, 1.0)
	b._solid_box(Vector3(-1.5, -1.8, 0.0), Vector3(1.5, 0.04, 1.6), _stone)
	var way := road - landing
	var flat := Vector3(way.x, 0, way.z)
	if flat.length() < 0.6:
		return
	var ahead := flat.normalized()
	var side := ahead.cross(Vector3.UP) * 0.85
	var steps := maxi(1, int(ceil(maxf(absf(way.y) / 0.17, flat.length() / 0.8))))
	for i in range(steps):
		var from := landing + flat * (float(i) / steps)
		var to := landing + flat * (float(i + 1) / steps)
		var y := 0.03 + way.y * ((i + 0.5) / steps)
		var c := _stone.lightened(0.05 * (i % 2))
		var p := [from - side, from + side, to + side, to - side]
		var up := Vector3.UP * y
		RoundMesh._quad(b._st, [p[0] + up, Vector3.UP], [p[1] + up, Vector3.UP], [p[2] + up, Vector3.UP], [p[3] + up, Vector3.UP], c)
		var down := Vector3.UP * (y - 1.8)
		for e in [[p[0], p[1], -ahead], [p[2], p[3], ahead], [p[1], p[2], side.normalized()], [p[3], p[0], -side.normalized()]]:
			RoundMesh._quad(b._st, [e[0] + up, e[2]], [e[1] + up, e[2]], [e[1] + down, e[2]], [e[0] + down, e[2]], c.darkened(0.18))
	# People walk on a smooth slope along the steps, so nobody trips
	_add_slope(b.root, landing - ahead * 0.25, landing + way, side)
	_add_slope(b.root, landing + way, landing + way + ahead * 0.9 + Vector3.DOWN * 0.5, side)  # No kerb at the road


func _add_slope(body: Node3D, from: Vector3, to: Vector3, side: Vector3) -> void:
	var pts := PackedVector3Array()
	for end in [from, to]:
		for s in [-side, side]:
			pts.append(end + s + Vector3.UP * 0.04)
			pts.append(end + s - Vector3.UP * 1.5)
	var ramp := ConvexPolygonShape3D.new()
	ramp.points = pts
	var shape := CollisionShape3D.new()
	shape.shape = ramp
	body.add_child(shape)
