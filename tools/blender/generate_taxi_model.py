"""Blender 4.x Procedural Generator for the Original Darjeeling Tall-Boy Hatchback Taxi.

Run headlessly:
    blender --background --python tools/blender/generate_taxi_model.py -- --out game/assets/vehicles/taxi_wagon.glb

Design notes:
- Original tall-boy hatchback taxi inspired by locally recognizable Himalayan hill taxis.
- Contains zero manufacturer logos, emblems, or proprietary branding.
- Includes separate wheel objects and glass material ready for Godot 4 VehicleBody3D.
"""
import sys
from pathlib import Path

try:
    import bpy
except ImportError:
    print("This script must be run inside Blender (e.g., blender --background --python ...)")
    sys.exit(0)


def make_material(name: str, color: tuple, metallic: float = 0.2, roughness: float = 0.4):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
    return mat


def build_taxi(out_path: str) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)

    mat_body = make_material("TaxiBlue", (0.09, 0.28, 0.62), metallic=0.35, roughness=0.32)
    mat_roof = make_material("TaxiCream", (0.94, 0.90, 0.78), metallic=0.1, roughness=0.38)
    mat_trim = make_material("BlackTrim", (0.06, 0.06, 0.07), metallic=0.1, roughness=0.72)
    mat_glass = make_material("TintedGlass", (0.12, 0.19, 0.24), metallic=0.0, roughness=0.08)
    mat_tyre = make_material("TyreRubber", (0.05, 0.05, 0.05), metallic=0.0, roughness=0.88)
    mat_rim = make_material("SteelRim", (0.76, 0.78, 0.80), metallic=0.85, roughness=0.25)

    # Lower body chassis (length ~3.65m along -Y/Y in Blender, width ~1.52m)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, 0.62))
    body = bpy.context.active_object
    body.name = "TaxiChassis"
    body.scale = (1.52, 3.60, 0.64)
    bpy.ops.object.transform_apply(scale=True)
    body.data.materials.append(mat_body)

    # Tall-boy greenhouse cabin
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.22, 1.24))
    cabin = bpy.context.active_object
    cabin.name = "TaxiCabin"
    cabin.scale = (1.42, 2.25, 0.72)
    bpy.ops.object.transform_apply(scale=True)
    cabin.data.materials.append(mat_roof)

    # Glass band
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.22, 1.22))
    glass = bpy.context.active_object
    glass.name = "TaxiGlass"
    glass.scale = (1.44, 2.12, 0.44)
    bpy.ops.object.transform_apply(scale=True)
    glass.data.materials.append(mat_glass)

    # Taxi roof sign box
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.25, 1.66))
    sign = bpy.context.active_object
    sign.name = "TaxiSign"
    sign.scale = (0.48, 0.18, 0.14)
    bpy.ops.object.transform_apply(scale=True)
    sign.data.materials.append(mat_roof)

    # Bumpers
    for label, by in (("FrontBumper", 1.82), ("RearBumper", -1.82)):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, by, 0.42))
        bmp = bpy.context.active_object
        bmp.name = label
        bmp.scale = (1.54, 0.16, 0.26)
        bpy.ops.object.transform_apply(scale=True)
        bmp.data.materials.append(mat_trim)

    # 4 Wheels
    wheel_positions = [
        ("Wheel_FL", -0.74, 1.18, 0.30),
        ("Wheel_FR", 0.74, 1.18, 0.30),
        ("Wheel_RL", -0.74, -1.18, 0.30),
        ("Wheel_RR", 0.74, -1.18, 0.30),
    ]
    for wname, wx, wy, wz in wheel_positions:
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.30, depth=0.18, location=(wx, wy, wz), rotation=(0.0, 1.5708, 0.0))
        w = bpy.context.active_object
        w.name = wname
        w.data.materials.append(mat_tyre)
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.18, depth=0.20, location=(wx, wy, wz), rotation=(0.0, 1.5708, 0.0))
        rim = bpy.context.active_object
        rim.name = f"{wname}_Rim"
        rim.data.materials.append(mat_rim)

    out = Path(out_path)
    out.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB")
    print(f"Exported {out}")


if __name__ == "__main__":
    argv = sys.argv
    out_arg = "game/assets/vehicles/taxi_wagon.glb"
    if "--out" in argv:
        out_arg = argv[argv.index("--out") + 1]
    build_taxi(out_arg)
