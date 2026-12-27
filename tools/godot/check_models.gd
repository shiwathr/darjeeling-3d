extends SceneTree
## Checks every model in assets/models/ and assets/characters/ against the rules for phones and lists what to fix.
## Run after importing the project:
##   godot --headless --path game --import
##   godot --headless --path game -s ../tools/godot/check_models.gd

# Folder: [most triangles, largest texture, most materials, smallest height, largest height]
const RULES := {
	"characters": [6000, 1024, 2, 0.9, 2.1],
	"vehicles": [15000, 1024, 8, 1.2, 2.4],
	"landmarks": [20000, 2048, 6, 2.0, 40.0],
	"nature": [1500, 512, 2, 0.2, 30.0],
}
const LEADS := ["aarav", "maya", "karan"]
const LEAD_TRIANGLES := 15000


func _init() -> void:
	var count := 0
	var bad := 0
	for folder in RULES:
		var path: String = "res://assets/characters/" if folder == "characters" else "res://assets/models/%s/" % folder
		for file in DirAccess.get_files_at(path):
			if file.get_extension() == "glb":
				count += 1
				var problems := check(folder, path + file)
				bad += int(not problems.is_empty())
				for p in problems:
					print("    FIX: ", p)
	print("%d models checked, %d need fixing" % [count, bad])
	quit(1 if bad > 0 else 0)


static func check(folder: String, path: String) -> PackedStringArray:
	var rule: Array = RULES[folder]
	var id := path.get_file().get_basename()
	var out := PackedStringArray()
	var packed := load(path) as PackedScene
	if packed == null:
		print(path, ": can't be opened")
		out.append("Export it again as .glb")
		return out
	var root := packed.instantiate() as Node3D
	var triangles := 0
	var materials := {}
	var largest := 0
	var box := AABB()
	var first := true
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var at := part.transform
		var up := part.get_parent()
		while up != root and up is Node3D:
			at = (up as Node3D).transform * at
			up = up.get_parent()
		box = at * part.get_aabb() if first else box.merge(at * part.get_aabb())
		first = false
		for i in range(part.mesh.get_surface_count()):
			var a := part.mesh.surface_get_arrays(i)
			var index: Variant = a[Mesh.ARRAY_INDEX]
			triangles += ((index as PackedInt32Array).size() if index != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
			var mat := part.get_active_material(i) as BaseMaterial3D
			materials[mat] = true
			if mat != null:
				for slot in [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_NORMAL, BaseMaterial3D.TEXTURE_ROUGHNESS, BaseMaterial3D.TEXTURE_METALLIC]:
					var tex := mat.get_texture(slot)
					if tex != null:
						largest = maxi(largest, maxi(tex.get_width(), tex.get_height()))
	var moves := PackedStringArray()
	for player: AnimationPlayer in root.find_children("*", "AnimationPlayer", true, false):
		moves.append_array(player.get_animation_list())

	print("%s: %d triangles, %d materials, largest texture %d px, %.2f m wide, %.2f m high, %.2f m long, movements: %s" % [
		path.trim_prefix("res://assets/"), triangles, materials.size(), largest, box.size.x, box.size.y, box.size.z, ", ".join(moves) if not moves.is_empty() else "none"])
	var most: int = LEAD_TRIANGLES if id in LEADS else rule[0]
	if triangles > most:
		out.append("%d triangles is too many. The most is %d" % [triangles, most])
	if largest > rule[1]:
		out.append("A texture is %d px. The largest is %d px" % [largest, rule[1]])
	if materials.size() > rule[2]:
		out.append("%d materials is too many. The most is %d" % [materials.size(), rule[2]])
	if box.size.y < rule[3] or box.size.y > rule[4]:
		out.append("It is %.2f m high. It should be %.1f to %.1f m" % [box.size.y, rule[3], rule[4]])
	if box.position.y > 0.1 or (folder in ["characters", "vehicles"] and box.position.y < -0.1):
		out.append("Its lowest point is at %.2f m. It should stand on 0" % box.position.y)
	if folder == "characters":
		for need in (["idle", "walk", "run", "punch"] if id in LEADS else ["idle", "walk"]):
			if not need in moves:
				out.append("The movement \"%s\" is missing" % need)
	if folder == "vehicles":
		if box.size.x > box.size.z:
			out.append("It lies sideways. The front has to look along +Z")
		for which in ["fl", "fr", "rl", "rr"]:
			var found := ModelLibrary.wheel_nodes(root).filter(func(w: Node) -> bool: return String(w.name).to_lower().contains(which))
			if found.is_empty():
				out.append("There is no part named wheel_%s, so that wheel can't turn" % which)
	root.free()
	return out
