# Android & Windows Export Guide

## Prerequisites
- Godot Engine **4.8+** (or 4.4+ compatible) with **Export Templates** installed (`Editor → Manage Export Templates`).
- For Android: Android SDK (API 34+), OpenJDK 17, debug/release keystore configured in `Editor Settings → Export → Android`.

## Recommended Export Presets
### Android (`builds/android/darjeeling-3d.apk`)
- Architecture: `arm64-v8a` (plus `armeabi-v7a` for legacy mid-range devices).
- Rendering method: **Mobile** (preconfigured in `game/project.godot`).
- Texture compression: **ETC2/ASTC** (`textures/vram_compression/import_etc2_astc=true` enabled).
- Include JSON filter: `*.json` (CRITICAL so `res://data/chunks/*.json`, `world_manifest.json`, `road_graph.json`, `landmarks.json`, and `minimap_roads.json` are bundled into the APK/PCK!).
- Screen orientation: Landscape.

### Windows PC (`builds/windows/darjeeling-3d.exe`)
- Architecture: `x86_64`.
- Include JSON filter: `*.json`.
- Embed PCK optional; test launch directly from `builds/windows/`.

## Build Commands (Once Export Templates Are Installed)
```bash
godot4 --headless --path game --export-release "Android" ../builds/android/darjeeling-3d.apk
godot4 --headless --path game --export-release "Windows Desktop" ../builds/windows/darjeeling-3d.exe
```

Note: Export templates & Android signing keys are not bundled inside the headless Linux build container, so final APK/EXE binaries must be exported on a machine with Godot export templates and Android SDK configured.
