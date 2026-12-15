#!/usr/bin/env bash
# The YouTube / itch.io trailer (~50 s, 1920x1080) -> store/trailer.mp4, plus the small itch.io GIF.
# Records real CPU-vs-CPU fights with Godot's movie writer (frame-exact, so the same every run) on a virtual
# 1080p display (xvfb), adds text cards (tools/trailer/cards.py) and lays basant.ogg under the game's own sounds.
# Moments were picked with godot/tools/trailer_finder.gd (which seed lands which super when).
# Usage: scripts/make_trailer.sh            Needs xvfb-run, ffmpeg and the pygame conda env.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
ROOT=$PWD
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"; rm -f "$ROOT/godot/override.cfg"' EXIT
# music muted (one track goes under the whole trailer), HARD CPU, no tutorial
echo '{"version":1,"music":0,"effects":8,"announcer":8,"touch_size":1,"cpu":2,"stage":"","endings_seen":[],
"epilogue_seen":true,"tutorial_done":true}' > "$TMP/save.json"
# the movie writer records at the window size, which is the project's 1200x700 unless overridden
printf '[display]\nwindow/size/window_width_override=1920\nwindow/size/window_height_override=1080\n' \
  > godot/override.cfg

rec() {   # rec <name> <frames> <game args...>: record a clip (60 physics frames = 1 s)
  local name=$1 frames=$2; shift 2
  xvfb-run -a -s "-screen 0 1920x1080x24" env -u WAYLAND_DISPLAY "$GODOT" --display-driver x11 \
    --write-movie "$TMP/$name.avi" --fixed-fps 30 --path godot -- --save="$TMP/save.json" "$@" \
    --quit-after="$frames" >/dev/null 2>&1 || true
  [ -f "$TMP/$name.avi" ] && echo "  recorded $name" || { echo "  $name FAILED" >&2; exit 1; }
}
echo "recording clips"
rec title   200 --screen=title
rec select  220 --screen=select
rec hamza   500 --autoplay --seed=5 --p1=hamza --p2=bashir --stage=lahore_rooftop --full-meter
rec sana    440 --autoplay --seed=5 --p1=sana --p2=ali --stage=karachi_street --full-meter
rec palwasha 480 --autoplay --seed=0 --p1=palwasha --p2=mahnaz --stage=peshawar_bazaar --full-meter
rec mahnaz  800 --autoplay --seed=4 --p1=palwasha --p2=mahnaz --stage=gwadar_coast --full-meter
rec ali     340 --autoplay --seed=2 --p1=sana --p2=ali --stage=quetta_hanna_lake --full-meter
rec bashir  420 --autoplay --seed=2 --p1=hamza --p2=bashir --stage=gujranwala_akhara --full-meter
rec story   260 --screen=story --p1=hamza --fight=1
rec boss    260 --screen=story --p1=bashir --fight=7
rec studio  600 --autoplay --seed=1 --all-fighters --p1=mahnaz --p2=jalal --stage=jalal_studio --full-meter

conda run -n pygame python tools/trailer/cards.py "$TMP" >/dev/null

# every piece -> same format; a card is a still with silence
V="scale=1920:1080,fps=30,format=yuv420p"
A="aresample=48000,aformat=channel_layouts=stereo"
n=0
piece() {   # piece <clip> <start s> <length s>
  n=$((n+1))
  ffmpeg -v error -y -ss "$2" -t "$3" -i "$TMP/$1.avi" -vf "$V,fade=in:st=0:d=0.15" -af "$A" \
    -c:v libx264 -crf 18 -preset medium -c:a aac -b:a 192k "$TMP/p$(printf %02d $n).mp4"
}
card() {    # card <png> <length s>
  n=$((n+1))
  ffmpeg -v error -y -loop 1 -t "$2" -i "$TMP/$1.png" -f lavfi -t "$2" -i anullsrc=r=48000:cl=stereo \
    -vf "$V,fade=in:st=0:d=0.3" -c:v libx264 -crf 18 -preset medium -c:a aac -b:a 192k -shortest \
    "$TMP/p$(printf %02d $n).mp4"
}
echo "cutting"
piece title    0.5 3.0
card  card_six 2.0
piece select   0.8 2.5
piece hamza    3.6 4.6     # Basant Kite Storm, then Bashir's Akhara Lion Slam
piece sana     3.0 3.8
piece palwasha 3.6 3.8
piece mahnaz   9.0 4.0
card  card_easy 2.0
piece ali      2.3 3.0
piece bashir   2.6 3.6
card  card_story 2.0
piece story    1.5 2.8
piece boss     1.5 2.8
piece studio   4.0 5.0
card  card_end 5.0

ls "$TMP"/p*.mp4 | sed 's/^/file /' > "$TMP/list.txt"
ffmpeg -v error -y -f concat -safe 0 -i "$TMP/list.txt" -c copy "$TMP/cut.mp4"
LEN=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$TMP/cut.mp4")
FADE=$(python3 -c "print(max(0.0, $LEN - 3))")
# music under the game sounds, faded out over the last 3 s
ffmpeg -v error -y -i "$TMP/cut.mp4" -i godot/assets/audio/music/basant.ogg -filter_complex \
  "[1:a]volume=0.55,atrim=0:$LEN,afade=t=out:st=$FADE:d=3[m];[0:a][m]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.7:level=false[a]" \
  -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 192k -movflags +faststart store/trailer.mp4
echo "store/trailer.mp4 ($(du -h store/trailer.mp4 | cut -f1), ${LEN%.*} s)"

# itch.io GIF (must stay under 3 MB): 4 s of Hamza's super, 480 px, 12 fps, 64 colours
ffmpeg -v error -y -ss 4.6 -t 4 -i "$TMP/hamza.avi" \
  -vf "fps=12,scale=480:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=64:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
  store/itch/fight.gif
echo "store/itch/fight.gif ($(du -h store/itch/fight.gif | cut -f1))"
