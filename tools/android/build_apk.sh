#!/usr/bin/env bash
# Build the Android test app: builds/android/darjeeling-3d.apk
#   GODOT         Godot 4.8 program (default: godot4)
#   ANDROID_HOME  Android SDK with build-tools 36.1.0 (or any version, see below) and platform-tools
#   JAVA_HOME     Java 17 or newer
#   KEYSTORE      Signing key for test builds. Keep it: a phone only updates an app signed with the same key.
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT=${GODOT:-godot4}; : "${ANDROID_HOME:?}" "${JAVA_HOME:?}"
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
KEYSTORE=${KEYSTORE:-$PWD/builds/android/debug.keystore}
OUT=$PWD/builds/android/darjeeling-3d.apk; mkdir -p builds/android
[ -f "$KEYSTORE" ] || keytool -genkeypair -keystore "$KEYSTORE" -storepass android -keypass android -alias androiddebugkey \
  -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"

# Godot checks for these folders by name. This kind of build only uses apksigner from them, and any version works.
mkdir -p "$WORK/sdk/build-tools" "$WORK/sdk/platforms/android-36" "$WORK/sdk/cmdline-tools/latest/bin" "$WORK/home/.config/godot" "$WORK/home/.local/share"
ln -s "$ANDROID_HOME/platform-tools" "$WORK/sdk/platform-tools"
ln -s "$(ls -d "$ANDROID_HOME"/build-tools/* | tail -1)" "$WORK/sdk/build-tools/36.1.0"
ln -s "$HOME/.local/share/godot" "$WORK/home/.local/share/godot"
cat > "$WORK/home/.config/godot/editor_settings-4.8.tres" <<S
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$WORK/sdk"
export/android/debug_keystore = "$KEYSTORE"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
S
rm -f "$OUT"
HOME=$WORK/home "$GODOT" --headless --path game --import
# The faster release engine, signed with the test key
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$KEYSTORE GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
HOME=$WORK/home "$GODOT" --headless --path game --export-release Android "$OUT"
"$(ls -d "$ANDROID_HOME"/build-tools/* | tail -1)/apksigner" verify "$OUT"
ls -l "$OUT"
