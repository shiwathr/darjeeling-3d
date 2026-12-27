extends Node
## Manages real Google Sign-In (Firebase Auth) and Cloud Firestore multiplayer sync
## (Darjeeling Treasure Chest Hunt, live online player Characters, and leaderboard).
## Works seamlessly on WebGL2 via JavaScriptBridge and falls back cleanly on desktop/headless tests.

signal auth_changed(signed_in: bool, display_name: String, is_owner: bool)
signal world_synced
## Emitted once a chest find is final (accepted by the server, or recorded locally when offline).
signal taxi_board_changed
signal chest_claimed(chest_name: String, points: int)
signal error_reported(message: String)

const OWNER_EMAIL := "shiwathr@gmail.com"
const CLAIM_RETRY_MS := 2500
const CLAIM_FAILURES_BEFORE_NOTICE := 3

var bridge_available: bool = false
var is_signed_in: bool = false
var uid: String = ""
var display_name: String = "Local Explorer"
var email: String = ""
var is_owner: bool = false

var online_players: Array = []
var active_chests: Array = []
var chest_finds: Array = []
var local_found_ids: Dictionary = {}
var last_error: String = ""

var _poll_timer: float = 0.0
var _sync_timer: float = 0.0
var _has_seeded_local: bool = false
var _remote_ready: bool = false       # Server chests and finds have both loaded
var _has_remote_chests: bool = false
var _pending_claim: Dictionary = {}   # Chest awaiting the server's answer
var _claim_retry_at_ms: int = 0
var _claim_failures: int = 0
var taxi_board: Array = []
var taxi_board_status: String = ""  # "", "loading", "ok" or "failed"


func _ready() -> void:
	bridge_available = OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge")
	_ensure_local_starter_chests()


func _ensure_local_starter_chests() -> void:
	if _has_seeded_local or not active_chests.is_empty():
		return
	var defaults := build_default_darjeeling_chests()
	active_chests = defaults
	_has_seeded_local = true


func build_default_darjeeling_chests() -> Array:
	var list: Array = []
	var desired := [
		["chest_station", "DHR Station Chest", "Hidden beside Darjeeling Railway Station platform!", "darjeeling_station", 100],
		["chest_chowrasta", "Chowrasta Mall Chest", "Near the Victorian bandstand at Chowrasta!", "chowrasta", 150],
		["chest_observatory", "Mahakal Crest Chest", "Below the prayer flags on Observatory Hill!", "observatory_hill", 200],
		["chest_pagoda", "Peace Pagoda Chest", "Circle the golden dome of Vishwa Shanti Stupa!", "peace_pagoda", 250],
		["chest_batasia", "Batasia Loop Chest", "Beside the Gorkha War Memorial tracks!", "batasia_loop", 200],
		["chest_ghoom", "Ghoom Summit Chest", "High at Ghoom Railway Station (2,258 m)!", "ghoom", 300],
	]
	for spec in desired:
		var target_id := String(spec[3])
		for lm in WorldDatabase.landmarks:
			if String(lm.get("id", "")) == target_id:
				var p: Array = lm["local_pos"]
				list.append({
					"id": String(spec[0]),
					"name": String(spec[1]),
					"hint": String(spec[2]),
					"x": snappedf(float(p[0]) + 4.0, 0.1),
					"y": snappedf(float(p[1]) + 0.6, 0.1),
					"z": snappedf(float(p[2]) + 4.0, 0.1),
					"rewardPoints": int(spec[4]),
					"active": true,
				})
				break
	if list.is_empty():
		list.append({
			"id": "chest_station",
			"name": "DHR Station Chest",
			"hint": "Near Hill Cart Road start!",
			"x": -32.0, "y": 2.4, "z": 66.0, "rewardPoints": 100, "active": true
		})
	return list


func _process(delta: float) -> void:
	if not bridge_available:
		return
	_poll_timer += delta
	if _poll_timer >= 0.45:
		_poll_timer = 0.0
		_poll_bridge()


func _poll_bridge() -> void:
	var raw: Variant = JavaScriptBridge.eval("window.DarjeelingBridge ? window.DarjeelingBridge.getStateJson() : ''")
	if typeof(raw) != TYPE_STRING or String(raw) == "":
		return
	var parsed: Variant = JSON.parse_string(String(raw))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	var was_signed_in := is_signed_in
	var old_uid := uid
	is_signed_in = bool(d.get("signedIn", false))
	uid = String(d.get("uid", ""))
	display_name = String(d.get("displayName", "Explorer")) if is_signed_in else "Local Explorer"
	email = String(d.get("email", ""))
	is_owner = bool(d.get("isOwner", false)) and email.to_lower() == OWNER_EMAIL

	var err_str := String(d.get("lastError", ""))
	if err_str != "" and err_str != last_error:
		last_error = err_str
		emit_signal("error_reported", last_error)

	if was_signed_in != is_signed_in or old_uid != uid:
		_reset_claims()
		taxi_board_status = ""
		emit_signal("taxi_board_changed")
		emit_signal("auth_changed", is_signed_in, display_name, is_owner)
		if is_signed_in:
			submit_taxi_score()

	if is_signed_in:
		online_players = d.get("players", [])
		var remote_chests: Array = d.get("chests", [])
		_remote_ready = bool(d.get("chestsLoaded", false)) and bool(d.get("findsLoaded", false))
		_has_remote_chests = not remote_chests.is_empty()
		if not remote_chests.is_empty():
			active_chests = remote_chests
		chest_finds = d.get("finds", [])
		_apply_claim_results(d.get("claims", {}))
		if String(d.get("taxiBoardStatus", "")) != taxi_board_status:
			taxi_board_status = String(d["taxiBoardStatus"])
			taxi_board = d.get("taxiBoard", [])
			emit_signal("taxi_board_changed")
		emit_signal("world_synced")


func sign_in_google() -> void:
	if bridge_available:
		JavaScriptBridge.eval("window.DarjeelingBridge && window.DarjeelingBridge.signInWithGoogle();")
	else:
		emit_signal("error_reported", "Google Sign-In is active on the hosted Web build (https://darjeeling-3d.vercel.app).")


func sign_out() -> void:
	if bridge_available:
		JavaScriptBridge.eval("window.DarjeelingBridge && window.DarjeelingBridge.signOut();")
	is_signed_in = false
	uid = ""
	email = ""
	is_owner = false
	display_name = "Local Explorer"
	_reset_claims()
	emit_signal("auth_changed", false, display_name, false)


func sync_local_player(delta: float, pos: Vector3, yaw_deg: float, avatar_label: String) -> void:
	if not bridge_available or not is_signed_in:
		return
	_sync_timer += delta
	if _sync_timer < 1.05:
		return
	_sync_timer = 0.0
	var av := avatar_label.to_lower()
	if av not in ["car", "man", "dog", "cat", "eagle"]:
		av = "car"
	var js := "window.DarjeelingBridge && window.DarjeelingBridge.syncPlayer(%f,%f,%f,%f,%s,%s);" % [
		pos.x, pos.y, pos.z, clampf(yaw_deg, -359.0, 359.0),
		JSON.stringify(av), JSON.stringify(display_name)
	]
	JavaScriptBridge.eval(js)


## Sends the local best score; the page only writes it when it beats the saved one.
func submit_taxi_score() -> void:
	var s := SaveManager.get_taxi_score()
	if bridge_available and is_signed_in and int(s["score"]) > 0:
		JavaScriptBridge.eval("window.DarjeelingBridge && window.DarjeelingBridge.submitTaxiScore(%d,%d,%d);" % [s["score"], s["stars"], s["trips"]])


func load_taxi_board() -> void:
	if bridge_available and is_signed_in:
		JavaScriptBridge.eval("window.DarjeelingBridge && window.DarjeelingBridge.loadTaxiBoard();")


func has_found_chest(chest_id: String) -> bool:
	if local_found_ids.has(chest_id):
		return true
	if is_signed_in and uid != "":
		for f in chest_finds:
			if String(f.get("chestId", "")) == chest_id and String(f.get("uid", "")) == uid:
				return true
	return false


func _reset_claims() -> void:
	local_found_ids.clear()
	_pending_claim = {}
	_claim_retry_at_ms = 0
	_claim_failures = 0
	_remote_ready = false
	_has_remote_chests = false


## Claims a chest. Offline the find is final immediately; online it only counts once the server
## accepts it, so a rejected claim can be retried. `chest_claimed` fires when the find is final.
## Returns true if the find was recorded or a claim was sent.
func claim_chest(chest: Dictionary, avatar_label: String, pos: Vector3 = Vector3.ZERO, yaw_deg: float = 0.0) -> bool:
	var cid := String(chest.get("id", ""))
	if cid == "" or has_found_chest(cid):
		return false
	var online := bridge_available and is_signed_in
	if online and (not _remote_ready or not _pending_claim.is_empty() or Time.get_ticks_msec() < _claim_retry_at_ms):
		return false
	var pts := int(chest.get("rewardPoints", 100))
	var av := avatar_label.to_lower()
	if av not in ["car", "man", "dog", "cat", "eagle"]:
		av = "car"

	if online and _has_remote_chests:
		_pending_claim = chest.duplicate()
		var js := "window.DarjeelingBridge && window.DarjeelingBridge.claimChest(%s,%s,%s,%d,%f,%f,%f,%f);" % [
			JSON.stringify(cid), JSON.stringify(display_name), JSON.stringify(av), pts,
			pos.x, pos.y, pos.z, clampf(yaw_deg, -359.0, 359.0)
		]
		JavaScriptBridge.eval(js)
		return true

	local_found_ids[cid] = true
	if not online:
		chest_finds.append({
			"chestId": cid,
			"uid": "local",
			"displayName": display_name,
			"avatarType": av,
			"points": pts,
		})
	emit_signal("chest_claimed", String(chest.get("name", "Chest")), pts)
	emit_signal("world_synced")
	return true


func _apply_claim_results(claims: Dictionary) -> void:
	if _pending_claim.is_empty():
		return
	var chest := _pending_claim
	var cid := String(chest.get("id", ""))
	var result := String(claims.get(cid, ""))
	if result == "ok":
		_pending_claim = {}
		_claim_failures = 0
		local_found_ids[cid] = true
		emit_signal("chest_claimed", String(chest.get("name", "Chest")), int(chest.get("rewardPoints", 100)))
	elif result == "failed":
		_pending_claim = {}
		_claim_failures += 1
		_claim_retry_at_ms = Time.get_ticks_msec() + CLAIM_RETRY_MS
		if _claim_failures == CLAIM_FAILURES_BEFORE_NOTICE:
			emit_signal("error_reported", "Chest not saved yet. Stay close to it and we'll keep trying.")


func owner_spawn_chest(chest_name: String, hint: String, pos: Vector3, reward_points: int = 150) -> Dictionary:
	var cid := "chest_%d_%d" % [Time.get_unix_time_from_system(), randi() % 999]
	var gy := WorldDatabase.get_surface_height(pos.x, pos.z) + 0.6
	var rec := {
		"id": cid,
		"name": chest_name if chest_name.strip_edges() != "" else "Owner Secret Chest",
		"hint": hint if hint.strip_edges() != "" else "Hidden by the Darjeeling owner!",
		"x": snappedf(pos.x, 0.1),
		"y": snappedf(gy, 0.1),
		"z": snappedf(pos.z, 0.1),
		"rewardPoints": clampi(reward_points, 10, 1000),
		"active": true,
	}
	if bridge_available and is_signed_in and is_owner:
		var js := "window.DarjeelingBridge && window.DarjeelingBridge.createChest(%s,%s,%s,%f,%f,%f,%d);" % [
			JSON.stringify(rec["id"]), JSON.stringify(rec["name"]), JSON.stringify(rec["hint"]),
			float(rec["x"]), float(rec["y"]), float(rec["z"]), int(rec["rewardPoints"])
		]
		JavaScriptBridge.eval(js)
	else:
		active_chests.append(rec)
	emit_signal("world_synced")
	return rec


func owner_seed_default_chests() -> bool:
	var defaults := build_default_darjeeling_chests()
	if bridge_available and is_signed_in and is_owner:
		JavaScriptBridge.eval("window.DarjeelingBridge && window.DarjeelingBridge.seedDefaultChests(%s);" % JSON.stringify(JSON.stringify(defaults)))
		return true
	active_chests = defaults
	emit_signal("world_synced")
	return false


func get_leaderboard() -> Array:
	var totals: Dictionary = {}
	for f in chest_finds:
		var puid := String(f.get("uid", "local"))
		if not totals.has(puid):
			totals[puid] = {
				"uid": puid,
				"displayName": String(f.get("displayName", "Explorer")),
				"avatarType": String(f.get("avatarType", "car")),
				"points": 0,
				"foundCount": 0,
			}
		totals[puid]["points"] = int(totals[puid]["points"]) + int(f.get("points", 0))
		totals[puid]["foundCount"] = int(totals[puid]["foundCount"]) + 1
	var arr: Array = totals.values()
	arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["points"]) > int(b["points"])
	)
	return arr
