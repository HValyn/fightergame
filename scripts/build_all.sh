#!/usr/bin/env bash
# Build the game for every platform into build/.  Usage: scripts/build_all.sh [--release] [android|linux|windows ...]
#
# The version lives in ONE place: application/config/version in godot/project.godot ("MAJOR.MINOR.PATCH").
# This script copies it into the export presets (Android versionName/versionCode, Windows file version) first.
# Android versionCode = MAJOR*10000 + MINOR*100 + PATCH, so it always increases (Google Play requires that).
#
# Debug builds (default) are signed with the debug keystore from Godot's editor settings.
# --release needs the release keystore; see docs/RELEASE_PLAN.md, phase 6 (not set up yet).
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
    android) preset="Android"; out="$ROOT/build/android/fightergame-$VERSION.apk" ;;
    linux)   preset="Linux";   out="$ROOT/build/linux/fightergame.x86_64" ;;
    windows) preset="Windows"; out="$ROOT/build/windows/fightergame.exe" ;;
  esac
  mkdir -p "$(dirname "$out")"
  echo "== $preset -> ${out#$ROOT/}"
  "$GODOT" --headless --path "$ROOT/godot" "$MODE" "$preset" "$out"
  [ -s "$out" ] || { echo "export failed: $out is missing" >&2; exit 1; }
done
echo "done: $(cd "$ROOT" && ls -1 build/*/* | tr '\n' ' ')"
