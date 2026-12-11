#!/usr/bin/env bash
# Build the game for every platform into build/.  Usage: scripts/build_all.sh [--release] [android|linux|windows ...]
#
# The version lives in ONE place: application/config/version in godot/project.godot ("MAJOR.MINOR.PATCH").
# This script copies it into the export presets (Android versionName/versionCode, Windows file version) first.
# Android versionCode = MAJOR*10000 + MINOR*100 + PATCH, so it always increases (Google Play requires that).
#
# Debug builds (default) are signed with the debug keystore from Godot's editor settings.
# --release signs Android with the release keystore made by scripts/make_release_keystore.sh
# ($NOKJHOK_KEYSTORE or ~/keys/nokjhok-release.keystore); it asks for the password unless
# $NOKJHOK_KEYSTORE_PASSWORD is set. Godot reads the GODOT_ANDROID_KEYSTORE_RELEASE_* variables set below.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-godot}"
PROJECT="$ROOT/godot/project.godot"
PRESETS="$ROOT/godot/export_presets.cfg"

MODE="--export-debug"
TARGETS=()
for a in "$@"; do
  case "$a" in
    --release) MODE="--export-release" ;;
    android|linux|windows) TARGETS+=("$a") ;;
    *) echo "unknown argument: $a" >&2; exit 2 ;;
  esac
done
[ ${#TARGETS[@]} -gt 0 ] || TARGETS=(android linux windows)

if [ "$MODE" = "--export-release" ] && [[ " ${TARGETS[*]} " == *" android "* ]]; then
  KEYSTORE="${NOKJHOK_KEYSTORE:-$HOME/keys/nokjhok-release.keystore}"
  [ -f "$KEYSTORE" ] || { echo "no release keystore at $KEYSTORE: run scripts/make_release_keystore.sh" >&2; exit 1; }
  if [ -z "${NOKJHOK_KEYSTORE_PASSWORD:-}" ]; then
    read -rsp "Release keystore password: " NOKJHOK_KEYSTORE_PASSWORD; echo
  fi
  keytool -list -keystore "$KEYSTORE" -storepass "$NOKJHOK_KEYSTORE_PASSWORD" -alias nokjhok >/dev/null \
    || { echo "wrong password or no 'nokjhok' key in $KEYSTORE" >&2; exit 1; }
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEYSTORE"
  export GODOT_ANDROID_KEYSTORE_RELEASE_USER="nokjhok"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$NOKJHOK_KEYSTORE_PASSWORD"
fi

VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$PROJECT")"
[[ "$VERSION" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] || { echo "bad config/version in project.godot: '$VERSION'" >&2; exit 1; }
CODE=$(( BASH_REMATCH[1] * 10000 + BASH_REMATCH[2] * 100 + BASH_REMATCH[3] ))
sed -i -e "s/^version\/name=.*/version\/name=\"$VERSION\"/" \
       -e "s/^version\/code=.*/version\/code=$CODE/" \
       -e "s/^application\/file_version=.*/application\/file_version=\"$VERSION.0\"/" \
       -e "s/^application\/product_version=.*/application\/product_version=\"$VERSION.0\"/" "$PRESETS"
echo "version $VERSION (Android versionCode $CODE), ${MODE#--export-}"

# a fresh checkout has no import cache yet
[ -d "$ROOT/godot/.godot" ] || "$GODOT" --headless --path "$ROOT/godot" --import >/dev/null 2>&1 || true

for t in "${TARGETS[@]}"; do
  case "$t" in
    android) preset="Android"; out="$ROOT/build/android/nokjhok-$VERSION.apk" ;;
    linux)   preset="Linux";   out="$ROOT/build/linux/nokjhok.x86_64" ;;
    windows) preset="Windows"; out="$ROOT/build/windows/nokjhok.exe" ;;
  esac
  mkdir -p "$(dirname "$out")"
  echo "== $preset -> ${out#$ROOT/}"
  "$GODOT" --headless --path "$ROOT/godot" "$MODE" "$preset" "$out"
  [ -s "$out" ] || { echo "export failed: $out is missing" >&2; exit 1; }
done
echo "done: $(cd "$ROOT" && ls -1 build/*/* | tr '\n' ' ')"
