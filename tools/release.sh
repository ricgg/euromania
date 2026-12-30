#!/usr/bin/env bash
# Publishes the version in pubspec.yaml on GitHub, where the app finds it and offers to update itself.
# It is built from a clean copy of what is pushed, so the coin pictures, whose rights are not cleared, cannot get in.
#
#   1. Raise `version` in pubspec.yaml (both numbers: 0.2.1+3), commit and push.
#   2. JAVA_HOME=… ANDROID_HOME=… tools/release.sh "What is new"
#
# Android only takes an update signed with the same key as the app installed: today, this computer's ~/.android/debug.keystore. Keep a copy of it.
set -euo pipefail
cd "$(dirname "$0")/.."
FLUTTER="${FLUTTER:-flutter}"; NOTES="${1:?Say what is new}"
VERSION=$(sed -nE 's/^version: ([0-9]+\.[0-9]+\.[0-9]+)\+[0-9]+\s*$/\1/p' pubspec.yaml); TAG="v$VERSION"
[ -n "$VERSION" ] || { echo "No version in pubspec.yaml"; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first"; exit 1; }
git fetch -q; [ "$(git rev-parse HEAD)" = "$(git rev-parse '@{u}')" ] || { echo "Push first"; exit 1; }
if gh release view "$TAG" >/dev/null 2>&1; then echo "$TAG is already published"; exit 1; fi
CLEAN="${CLEAN:-../euromania-release}"
[ -d "$CLEAN/.git" ] || git clone -q "$(git remote get-url origin)" "$CLEAN"
git -C "$CLEAN" fetch -q; git -C "$CLEAN" checkout -q --detach "$(git rev-parse HEAD)"; git -C "$CLEAN" clean -fdxq -e build -e .dart_tool -e .gradle
APK="$CLEAN/build/app/outputs/flutter-apk/app-release.apk"; rm -f "$APK"
# All the icons go in, some 500 KB: Windows may block the tool that trims them (font-subset.exe).
(cd "$CLEAN" && "$FLUTTER" build apk --release --target-platform android-arm64 --no-tree-shake-icons)
PICTURES=$(unzip -l "$APK" | grep -c 'assets/coins/.*\.webp' || true)
[ "$PICTURES" = 0 ] || { echo "It has $PICTURES coin pictures in it: not published"; exit 1; }
cp "$APK" "$CLEAN/build/euromania.apk"
[ -z "${DRY:-}" ] || { echo "Ready, not published: $CLEAN/build/euromania.apk"; exit 0; }
gh release create "$TAG" "$CLEAN/build/euromania.apk" --target "$(git rev-parse HEAD)" --title "Euromania $VERSION" --notes "$NOTES"
