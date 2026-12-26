# Android & Windows Export Guide

## Prerequisites
- Godot Engine **4.8+** (or 4.4+ compatible) with **Export Templates** installed (`Editor → Manage Export Templates`).
- For Android: Android SDK (API 34+), OpenJDK 17, debug/release keystore configured in `Editor Settings → Export → Android`.

## Recommended Export Presets
### Android (`builds/android/darjeeling-3d.apk`)
- Architecture: `arm64-v8a` only.
- Rendering method: **Mobile** (preconfigured in `game/project.godot`).
- Texture compression: **ETC2/ASTC** (`textures/vram_compression/import_etc2_astc=true` enabled).
- Include JSON filter: `*.json` (CRITICAL so `res://data/chunks/*.json`, `world_manifest.json`, `road_graph.json`, `landmarks.json`, and `minimap_roads.json` are bundled into the APK/PCK!).
- Screen orientation: Landscape.

### Windows PC (`builds/windows/darjeeling-3d.exe`)
- Architecture: `x86_64`.
- Include JSON filter: `*.json`.
- Embed PCK optional; test launch directly from `builds/windows/`.

## Building
Android, signed with a test key (not for the Play Store):
```bash
python3 tools/android/fetch_template.py ~/.local/share/godot/export_templates/4.8.stable
GODOT=godot4 ANDROID_HOME=/path/to/sdk JAVA_HOME=/path/to/java tools/android/build_apk.sh
```
Keep `builds/android/debug.keystore`. A phone only updates the app when the new one is signed with the same key.

Windows:
```bash
godot4 --headless --path game --export-release "Windows Desktop" ../builds/windows/darjeeling-3d.exe
```

## Testing on a phone
Turn on **Settings → Show speed test numbers**, then play each level for five minutes. Note the frames a second, the slowest frame and the memory.

| Level | Aim | People | Cars | Map loaded around you |
|---|---|---|---|---|
| Low | 30 FPS | 10 | 3 | 500 m |
| Medium | 45 FPS | 20 | 4 | 750 m |
| High | 60 FPS | 30 | 6 | 1 km |

The picture gets less sharp by itself when the phone falls below three quarters of the aim.
