#!/usr/bin/env python3
"""Headless Blender (.blend) to GLB converter for DARJEELING 3D Super Owner Asset Pipeline.
Usage: blender --background input.blend --python tools/blender/convert_blend_to_glb.py -- output.glb
"""
import sys
import bpy

def main():
    argv = sys.argv
    if "--" not in argv:
        raise SystemExit("Usage: blender -b input.blend -P convert_blend_to_glb.py -- output.glb")
    out_path = argv[argv.index("--") + 1]
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_apply=True,
        export_materials="EXPORT",
        export_yup=True,
    )
    print(f"[DARJEELING 3D] Exported {out_path}")

if __name__ == "__main__":
    main()
