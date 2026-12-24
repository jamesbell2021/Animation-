#!/bin/sh
# The fast game's LAN test: a host and a client, two Godot processes on this machine.
#   GODOT=/path/to/godot tests/run_horde_lan.sh
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.."
$GODOT --headless --path . --script res://tests/horde_lan_host.gd > /tmp/sea_hlan_host.log 2>&1 &
HOST=$!
sleep 3
timeout 300 $GODOT --headless --path . --script res://tests/horde_lan_client.gd > /tmp/sea_hlan_client.log 2>&1
CLIENT=$?
wait $HOST
HOSTRC=$?
grep -E "^(PASS|FAIL)|ALL PASS|FAILED|SCRIPT ERROR" /tmp/sea_hlan_host.log /tmp/sea_hlan_client.log
[ $CLIENT -eq 0 ] && [ $HOSTRC -eq 0 ] && echo "LAN: ALL PASS" || echo "LAN: FAILED"
