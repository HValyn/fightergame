#!/usr/bin/env bash
# CPU vs CPU win-rate table using every core: one Godot process per (row fighter, seed chunk), merged.
#   scripts/balance.sh [--chars=hamza,ali,...] [--seeds=12] [--level=HARD] [--chunk=3]
# Same output as `godot -s res://tools/balance.gd`; see the header of godot/tools/balance.gd.
set -euo pipefail
cd "$(dirname "$0")/../godot"
GODOT=${GODOT:-godot}
CHARS="" SEEDS=12 LEVEL=HARD CHUNK=3
for a in "$@"; do
  case $a in
    --chars=*) CHARS=${a#*=} ;;
    --seeds=*) SEEDS=${a#*=} ;;
    --level=*) LEVEL=${a#*=} ;;
    --chunk=*) CHUNK=${a#*=} ;;
    *) echo "unknown arg $a" >&2; exit 2 ;;
  esac
done
if [ -z "$CHARS" ]; then
  CHARS=$("$GODOT" --headless --path . -s res://tools/balance.gd -- --list 2>/dev/null | sed -n 's/^BALANCE_IDS //p')
fi
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
i=0
for row in ${CHARS//,/ }; do
  for ((s = 0; s < SEEDS; s += CHUNK)); do
    n=$(( SEEDS - s < CHUNK ? SEEDS - s : CHUNK ))
    timeout 600 "$GODOT" --headless --path . -s res://tools/balance.gd -- --chars="$CHARS" --rows="$row" \
      --seeds="$n" --first-seed="$s" --level="$LEVEL" --raw >"$TMP/$i.out" 2>&1 &
    i=$((i + 1))
    while (( $(jobs -rp | wc -l) >= $(nproc) )); do wait -n; done
  done
done
wait
grep -h "^BALANCE_RAW " "$TMP"/*.out >"$TMP/all.jsonl"
for f in "$TMP"/*.out; do grep -q "^BALANCE_RAW " "$f" || { echo "a balance process failed:" >&2; grep -iE "error|at:" "$f" | head -20 >&2; }; done
"$GODOT" --headless --path . -s res://tools/balance.gd -- --chars="$CHARS" --merge="$TMP/all.jsonl" 2>/dev/null \
  | grep -v '^Godot Engine'
