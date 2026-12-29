#!/usr/bin/env bash
# Store screenshots and a gameplay GIF for the itch.io page (docs/ITCH_PAGE.md) -> store/itch/.
# Needs a display (real rendering) and ffmpeg. Usage: scripts/store_shots.sh
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
OUT=$PWD/store/itch
mkdir -p "$OUT"
shot() {   # shot <name> <frame> <game args...>
  local name=$1 frame=$2; shift 2
  rm -f "$OUT/$name.png"   # so a failed run can't pass with the old picture
  "$GODOT" --disable-vsync --resolution 1920x1080 --path godot -- "$@" \
    --screenshot="$OUT/$name.png" --shot-frame="$frame" >/dev/null 2>&1 || true
  [ -f "$OUT/$name.png" ] && echo "  $name.png" || echo "  $name.png FAILED"
}
echo "screenshots -> store/itch/"
shot 1_story_dialogue 150 --screen=story --p1=hamza --fight=1
shot 2_fight_rooftop  0   --autoplay --seed=4 --p1=hamza --p2=bashir --stage=lahore_rooftop --shot-after-hit=4
shot 3_fight_studio   0   --autoplay --seed=9 --all-fighters --p1=mahnaz --p2=jalal --stage=jalal_studio --shot-after-hit=4
shot 4_fight_bazaar   420 --autoplay --seed=2 --p1=palwasha --p2=sana --stage=peshawar_bazaar
shot 5_select         90  --screen=select
shot 6_vs             90  --screen=vs --p1=ali --p2=mahnaz
shot 7_ladder         60  --screen=ladder --p1=sana --fight=4
shot 8_story_boss     200 --screen=story --p1=bashir --fight=7

# GIF: 4.5 s of CPU vs CPU (seed and start picked 2026-12-29 as the busiest stretch of four recorded fights; 4.5 s and 64 colours keep it under the 3 MB itch.io limit), recorded frame-exactly with Godot's movie writer, then palette-optimised by ffmpeg
echo "gif -> store/itch/fight.gif"
TMP=$(mktemp -d)
"$GODOT" --resolution 960x540 --write-movie "$TMP/fight.avi" --fixed-fps 30 --path godot -- \
  --autoplay --seed=11 --p1=mahnaz --p2=ali --stage=lahore_rooftop --quit-after=1200 >/dev/null 2>&1 || true
ffmpeg -v error -y -ss 13.6 -t 4.5 -i "$TMP/fight.avi" \
  -vf "fps=12,scale=480:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=64:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
  "$OUT/fight.gif"
rm -rf "$TMP"
ls -la "$OUT"
# the cover (store/itch/cover.png) comes from tools/ui/import_icon.py
