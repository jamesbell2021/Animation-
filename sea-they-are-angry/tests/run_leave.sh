#!/bin/bash
# What becomes of a network game as people leave it: three Godot processes on this machine,
# once for Hold the Town and once for the story. Ends "LAN: ALL PASS" if it's all well.
#   GODOT=/path/to/godot tests/run_leave.sh [hold] [story]
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.."
# (Each has its own saves, and nobody's real ones are touched.)
SAVES=${XDG_DATA_HOME:-/tmp}/sea_leave
[ $# -eq 0 ] && set -- hold story
bad=0
for game in "$@"; do
	pids=()
	for who in host second third; do
		mkdir -p "$SAVES/$game/$who"
		XDG_DATA_HOME="$SAVES/$game/$who" timeout 300 "$GODOT" --headless --path . --script res://tests/leave_net.gd \
			-- "$game" "$who" > "$SAVES/$game/$who.log" 2>&1 &
		pids+=($!)
	done
	for p in "${pids[@]}"; do
		wait "$p" || bad=1
	done
	for who in host second third; do
		grep -E "^(PASS|FAIL)|^FAILED|^SCRIPT ERROR: [^C]" "$SAVES/$game/$who.log" | sed "s/^\(PASS\|FAIL\)  /\1  $game, /"
		grep -q "^ALL PASS" "$SAVES/$game/$who.log" || { echo "FAIL  $game, $who: it never got to the end ($SAVES/$game/$who.log)"; bad=1; }
	done
done
[ $bad -eq 0 ] && echo "LAN: ALL PASS" || echo "LAN: FAILED"
