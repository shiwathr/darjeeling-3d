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


## A look has a "jacket" colour and, for the stand-in, optional "hair", "skirt" and "size".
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
		model._build_stand_in(jacket, Color(String(look.get("hair", "241a17"))), String(look.get("skirt", "")))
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


func _build_stand_in(jacket: Color, hair: Color, skirt: String) -> void:
	_box(self, Vector3(0.46, 0.58, 0.26), Vector3(0, 1.04, 0), jacket)
	_box(self, Vector3(0.26, 0.28, 0.26), Vector3(0, 1.50, 0), Color(0.78, 0.58, 0.44))
	_box(self, Vector3(0.28, 0.12, 0.28), Vector3(0, 1.67, 0), hair)
	if skirt != "":
		_box(self, Vector3(0.50, 0.62, 0.36), Vector3(0, 0.46, 0), Color(skirt))
		_box(self, Vector3(0.30, 0.34, 0.08), Vector3(0, 1.46, -0.15), hair)
	for x in [-0.14, 0.14]:
		_limb(Vector3(x, 0.74, 0), Vector3(0.15, 0.74, 0.16), Color(0.18, 0.19, 0.22))
	for x in [-0.30, 0.30]:
		_limb(Vector3(x, 1.28, 0), Vector3(0.12, 0.56, 0.13), jacket)


func _limb(at: Vector3, size: Vector3, color: Color) -> void:
	var joint := Node3D.new()
	joint.position = at
	add_child(joint)
	_box(joint, size, Vector3(0, -size.y * 0.5, 0), color)
	_limbs.append(joint)


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
