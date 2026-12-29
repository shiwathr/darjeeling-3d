class_name CharacterModel
extends Node3D
## One place that decides how a person looks and moves.
## Put a model at assets/characters/<id>.glb and that person uses it; until then a simple jointed figure stands in.
## Models: feet at the origin, facing +Z, about 1.7 m tall. assets/characters/README.md lists the animation names.

const FOLDER := "res://assets/characters/"
const FADE_SEC := 0.18

## The clips for each HumanMovement.State, best first. The first one the model has is played.
const CLIPS := {
	HumanMovement.State.IDLE: ["idle"],
	HumanMovement.State.WALK: ["walk"],
	HumanMovement.State.RUN: ["run", "walk"],
	HumanMovement.State.SPRINT: ["sprint", "run", "walk"],
	HumanMovement.State.BACK: ["walk_back", "walk"],
	HumanMovement.State.STRAFE_LEFT: ["strafe_left", "walk"],
	HumanMovement.State.STRAFE_RIGHT: ["strafe_right", "walk"],
	HumanMovement.State.TURN: ["turn", "walk", "idle"],
	HumanMovement.State.JUMP: ["jump", "fall", "idle"],
	HumanMovement.State.FALL: ["fall", "jump", "idle"],
	HumanMovement.State.LAND: ["land", "idle"],
}
const PLAY_ONCE := ["jump", "land", "punch"]
## The speed in m/s at which each clip's feet stand still on the ground. Others play at their own pace.
const CLIP_SPEED := {"walk": 1.8, "walk_back": 1.6, "strafe_left": 2.6, "strafe_right": 2.6, "run": 5.0, "sprint": 8.2}

var _anim: AnimationPlayer
var _poser: HumanAnimator


## A look has a "jacket" colour and, for the stand-in, the other colours in PersonMesh and a "size".
static func create(id: String, jacket: Color = Color(0.80, 0.24, 0.22), look: Dictionary = {}) -> CharacterModel:
	var model := CharacterModel.new()
	model.name = "Character_%s" % id
	var path := "%s%s.glb" % [FOLDER, id]
	if ResourceLoader.exists(path):
		model.use_scene((load(path) as PackedScene).instantiate())
	else:
		model._build_stand_in(jacket, look)
		model.scale = Vector3.ONE * float(look.get("size", 1.0))
	return model


static func has_model(id: String) -> bool:
	return ResourceLoader.exists("%s%s.glb" % [FOLDER, id])


## Shows a model with its own skeleton and clips. Missing clips fall back to the nearest one it has.
func use_scene(scene: Node) -> void:
	add_child(scene)
	var players := scene.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	_anim = players[0]
	for clip in _anim.get_animation_list():
		if clip not in PLAY_ONCE and clip != "RESET":
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR


## The animations this person still needs. Empty for the stand-in, which needs none.
func missing_clips() -> PackedStringArray:
	var missing := PackedStringArray()
	if _anim != null:
		for state in CLIPS:
			if not _anim.has_animation(CLIPS[state][0]):
				missing.append(CLIPS[state][0])
	return missing


## A model with an animation named "punch" plays that.
func punch() -> void:
	if _poser != null:
		_poser.punch()
	elif _anim != null and _anim.has_animation("punch"):
		_anim.play("punch", 0.05)


func land(strength: float) -> void:
	if _poser != null:
		_poser.land(strength)


## For people who only stand or walk forward.
func animate(speed_ms: float, delta: float) -> void:
	var state := HumanMovement.State.IDLE if speed_ms < 0.35 else (HumanMovement.State.RUN if speed_ms > 3.4 else HumanMovement.State.WALK)
	animate_motion(state, Vector3(0.0, 0.0, speed_ms), 0.0, true, HumanAnimator.Seat.NONE, Vector3.UP, delta)


## The player. velocity and ground_normal are in the body's own directions: +z forward, +x to its left.
func animate_motion(state: int, velocity: Vector3, yaw: float, grounded: bool, seated: HumanAnimator.Seat, ground_normal: Vector3, delta: float) -> void:
	if _poser != null:
		_poser.pose(velocity, yaw, grounded, seated, ground_normal, delta)
	elif _anim != null:
		_play(state, Vector2(velocity.x, velocity.z).length(), seated)


func _play(state: int, speed_ms: float, seated: HumanAnimator.Seat) -> void:
	if _anim.current_animation == "punch":
		return
	var wanted := ""
	for clip in (["sit", "idle"] if seated != HumanAnimator.Seat.NONE else CLIPS[state]):
		if _anim.has_animation(clip):
			wanted = clip
			break
	if wanted == "":
		return
	# A model without a clip for walking backwards plays the walk in reverse
	var pace := clampf(speed_ms / float(CLIP_SPEED[wanted]), 0.5, 1.8) if CLIP_SPEED.has(wanted) else 1.0
	if state == HumanMovement.State.BACK and wanted == "walk":
		pace = -pace
	if _anim.assigned_animation != wanted:
		_anim.play(wanted, FADE_SEC)
	_anim.speed_scale = pace


func _build_stand_in(jacket: Color, look: Dictionary) -> void:
	var clothes := look.duplicate()
	clothes["jacket"] = jacket.to_html(false)
	clothes.erase("size")
	var hips := Node3D.new()
	hips.position.y = PersonMesh.HIP.y
	add_child(hips)
	var torso := _part("body", clothes, Vector3.ZERO, hips, Vector3.DOWN * PersonMesh.HIP.y)
	var legs: Array[Node3D] = []
	var arms: Array[Node3D] = []
	for x in [1.0, -1.0]:
		var thigh := _part("thigh", clothes, Vector3(PersonMesh.HIP.x * x, 0, 0), hips)
		legs.append_array([thigh, _part("shin", clothes, Vector3(0, PersonMesh.KNEE_Y, 0), thigh)])
		var side := "" if x > 0.0 else "_left"
		var arm := _part("upper_arm" + side, clothes, Vector3((PersonMesh.SHOULDER.x - 0.015) * x, PersonMesh.SHOULDER.y - PersonMesh.HIP.y, 0), torso)
		arms.append_array([arm, _part("forearm" + side, clothes, Vector3(0.016 * x, PersonMesh.ELBOW_Y, -0.006), arm)])
	_poser = HumanAnimator.new()
	add_child(_poser)
	_poser.setup(hips, torso, legs, arms)


## A joint with its mesh. The mesh can be moved against the joint.
func _part(part: String, clothes: Dictionary, at: Vector3, parent: Node3D, shift := Vector3.ZERO) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.mesh = PersonMesh.get_mesh(part, clothes)
	if shift == Vector3.ZERO:
		mi.position = at
		parent.add_child(mi)
		return mi
	var joint := Node3D.new()
	joint.position = at
	parent.add_child(joint)
	mi.position = shift
	joint.add_child(mi)
	return joint
