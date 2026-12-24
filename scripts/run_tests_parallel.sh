#!/usr/bin/env bash
# The Godot tests in three processes at once; the slow files are split into single tests, longest first.
# Prints failures, the slowest parts and the total.  Usage: scripts/run_tests_parallel.sh [filter]
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
JOBS=${JOBS:-3}
SPLIT="test_match test_frame_audit test_soak test_ai_moves"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
parts=()
for n in $SPLIT; do
  [ -f "godot/tests/$n.gd" ] || continue
  for t in $(sed -n 's/^func \(test_[a-z0-9_]*\)(.*/\1/p' "godot/tests/$n.gd"); do parts+=("$n.gd::$t"); done
done
rest=()
for f in godot/tests/test_*.gd; do
  n=$(basename "$f" .gd)
  [ "$n" = test_case ] || [[ " $SPLIT " == *" $n "* ]] || rest+=("$n.gd")
done
parts+=("${rest[@]}")
i=0
for p in "${parts[@]}"; do
  [[ "$p" == *"${1:-}"* ]] || continue
  ( s=$EPOCHREALTIME
    nice -n 10 timeout 600 "$GODOT" --headless --audio-driver Dummy --path godot -s res://tests/run_tests.gd -- "$p" >"$TMP/$i.out" 2>&1
    echo "$?" >"$TMP/$i.rc"
    awk -v a="$s" -v b="$EPOCHREALTIME" -v p="$p" 'BEGIN { printf "%6.1f s  %s\n", b - a, p }' >"$TMP/$i.time" ) &
  i=$((i + 1))
  while (( $(jobs -rp | wc -l) >= JOBS )); do wait -n; done
done
wait
bad=0; total=0
for o in "$TMP"/*.out; do
  n=${o%.out}
  c=$(sed -n 's/^\([0-9]*\) passed, .*/\1/p' "$o")
  total=$((total + ${c:-0}))
  if [ "$(cat "$n.rc")" != 0 ]; then bad=$((bad + 1)); cat "$n.time"; grep -vE '^Godot Engine|^$' "$o" | tail -40; fi
done
[ -n "${TIMES:-}" ] && sort -rn "$TMP"/*.time | head -"$TIMES"
echo "$total passed, $bad parts with failures"
exit $((bad > 0))
