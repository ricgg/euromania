#!/usr/bin/env bash
# Builds the version for Google Play, which does not update itself. It uploads nothing: that is done by hand in the Play Console.
#
#   JAVA_HOME=… ANDROID_HOME=… tools/play.sh
#
# It is signed with the key that android/key.properties points to (storeFile, storePassword, keyAlias, keyPassword), neither of which is in Git.
# TRY=1 builds it without that key, only to look at it: Google Play would refuse it.
# Icons are not trimmed (1.6 MB more): Windows may block font-subset.exe, the unsigned program Flutter does it with.
set -euo pipefail
cd "$(dirname "$0")/.."
FLUTTER="${FLUTTER:-flutter}"
[ -f android/key.properties ] || [ -n "${TRY:-}" ] || { echo "android/key.properties is missing: Google Play needs its own key"; exit 1; }
AAB=build/app/outputs/bundle/release/app-release.aab; rm -f "$AAB"
# Without Android's command-line tools Flutter cannot tell whether the debug symbols were taken out of the libraries, and fails with the bundle already made. It is looked at here instead.
"$FLUTTER" build appbundle --release --no-tree-shake-icons --dart-define=STORE=true || [ -f "$AAB" ]
NAMES=$(unzip -l "$AAB"); MANIFEST=$(unzip -p "$AAB" base/manifest/AndroidManifest.xml | tr -d '\0')
has() { case "$1" in *"$2"*) true ;; *) false ;; esac; }
has "$NAMES" debugsymbols/arm64-v8a/libapp.so.sym || { echo "The debug symbols are still inside the libraries"; exit 1; }
# In the bundle the manifest is not plain text, but its names can be read.
has "$MANIFEST" android.permission.INTERNET || { echo "The manifest could not be read"; exit 1; }
if has "$MANIFEST" REQUEST_INSTALL_PACKAGES; then echo "It could still install apps: Google Play would refuse it"; exit 1; fi
echo "Coin pictures in it: $(grep -c 'assets/coins/.*\.webp' <<<"$NAMES" || true)"
echo "Ready: $AAB"
