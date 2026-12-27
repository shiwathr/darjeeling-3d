class_name CharacterModel
extends Node3D
## One place that decides how a person looks.
## Put a model at assets/characters/<id>.glb and that person uses it; until then a simple figure stands in.
## Models: feet at the origin, facing +Z, about 1.7 m tall. Animations named "idle", "walk", "run" and "punch" play by themselves.

const FOLDER := "res://assets/characters/"

var _limbs: Array[Node3D] = []
var _anim: AnimationPlayer
var _phase: float = 0.0
var _punch_left: float = 0.0

const PUNCH_SEC := 0.32


## A look has a "jacket" colour and, for the stand-in, the other colours in PersonMesh and a "size".
static func create(id: String, jacket: Color = Color(0.80, 0.24, 0.22), look: Dictionary = {}) -> CharacterModel:
	var model := CharacterModel.new()
	model.name = "Character_%s" % id
	var path := "%s%s.glb" % [FOLDER, id]
	if ResourceLoader.exists(path):
		var scene := (load(path) as PackedScene).instantiate()
		model.add_child(scene)
		var players := scene.find_children("*", "AnimationPlayer", true, false)
		if not players.is_empty():
			model._anim = players[0]
	else:
		model._build_stand_in(jacket, look)
		model.scale = Vector3.ONE * float(look.get("size", 1.0))
	return model


static func has_model(id: String) -> bool:
	return ResourceLoader.exists("%s%s.glb" % [FOLDER, id])


## A model with an animation named "punch" plays that.
func punch() -> void:
	_punch_left = PUNCH_SEC
	if _anim != null and _anim.has_animation("punch"):
		_anim.play("punch", 0.05)


func animate(speed_ms: float, delta: float) -> void:
	_punch_left = maxf(0.0, _punch_left - delta)
	if _anim != null:
		if _anim.current_animation == "punch":
			return
		var wanted := "idle" if speed_ms < 0.35 else ("run" if speed_ms > 4.5 else "walk")
		if _anim.has_animation(wanted) and _anim.current_animation != wanted:
			_anim.get_animation(wanted).loop_mode = Animation.LOOP_LINEAR
			_anim.play(wanted, 0.2)
		return
	_phase += delta * (speed_ms * 2.2 + 2.0)
	var swing := sin(_phase) * (0.55 if speed_ms > 0.35 else 0.04)
	for i in range(_limbs.size()):
		_limbs[i].rotation.x = swing * (1.0 if i % 3 == 0 else -1.0)
	if _punch_left > 0.0 and _limbs.size() > 2:
		_limbs[2].rotation.x = -1.6 * sin(PI * _punch_left / PUNCH_SEC)


func _build_stand_in(jacket: Color, look: Dictionary) -> void:
	var clothes := look.duplicate()
	clothes["jacket"] = jacket.to_html(false)
	clothes.erase("size")
	_part("body", clothes, Vector3.ZERO)
	for x in [-1.0, 1.0]:
		_limbs.append(_part("leg", clothes, PersonMesh.HIP * Vector3(x, 1, 1)))
	for x in [-1.0, 1.0]:
		_limbs.append(_part("arm_left" if x < 0.0 else "arm", clothes, PersonMesh.SHOULDER * Vector3(x, 1, 1)))


func _part(part: String, clothes: Dictionary, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = PersonMesh.get_mesh(part, clothes)
	mi.position = at
	add_child(mi)
	return mi
