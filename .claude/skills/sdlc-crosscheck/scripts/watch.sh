#!/usr/bin/env bash
# Print new progress lines of a cross-check run as they come; exit when both passes have ended.
# Usage: watch.sh <out dir>
out=$1
sleep 5  # let the run clear the old files first
until [ -f "$out/progress.log" ] || [ -f "$out/ended" ]; do sleep 2; done
seen=0
while :; do
  n=$(cat "$out/progress.log" 2>/dev/null | wc -l)
  [ "$n" -gt "$seen" ] && sed -n "$((seen + 1)),${n}p" "$out/progress.log" && seen=$n
  [ -f "$out/ended" ] && { echo "run ended"; exit 0; }
  sleep 5
done
