#!/bin/bash
# Three real copies of the game play on a network, and we do to them what phones do in a classroom.
# Freezing a program (SIGSTOP) is just what happens to a game when its phone is locked. Checks that:
#   1. the host's phone is locked for 20 seconds, and everyone waits and then carries on
#   2. one player's phone is locked for 25 seconds, and another closes the app and opens it again:
#      both get the same ship back, with their gold
#   3. the host leaves, and everyone's told straight away
# Takes about a minute and a half. Don't run it while the computer's busy with something else.
#   GODOT=path/to/godot tools/dropout_test.sh
set -u
cd "$(dirname "$0")/.."
GODOT=${GODOT:-../godot}
OUT=$(mktemp -d)
# (exec, so that it's the game that gets frozen, and not a shell waiting for it)
copy() { exec "$GODOT" --headless --max-fps 60 --path . -s tools/net_watch.gd -- "$@"; }
last() { grep "SHIPS\|IN #\|WAITING\|MENU" "$OUT/$1" | tail -1 | sed 's/^ *[0-9.]* //'; }
wait_for() {     # wait_for LOG TEXT: until the last thing it said ends with TEXT (20 seconds at most)
  for _ in $(seq 1 200); do case "$(last "$1")" in *"$2") return 0;; esac; sleep 0.1; done
  fail "$1 never said \"$2\", only \"$(last "$1")\""
}
fail() {
  echo "FAILED: $1"; for f in "$OUT"/*; do echo "--- $(basename "$f")"; grep -v "^$" "$f" | tail -15; done
  kill -CONT $HOST $ANN $BEN 2>/dev/null; kill $HOST $ANN $BEN 2>/dev/null; echo FAIL; exit 1
}
HOST=; ANN=; BEN=

copy --host --name=Teacher --bots=0 --autostart=4 --leave-when="$OUT/leave" > "$OUT/host" 2>&1 & HOST=$!
wait_for host SHIPS
copy --join=127.0.0.1 --name=Ann > "$OUT/ann" 2>&1 & ANN=$!
wait_for host "Ann#2=0"; wait_for ann "IN #2"
copy --join=127.0.0.1 --name=Ben > "$OUT/ben" 2>&1 & BEN=$!
wait_for ben "IN #3"
wait_for host "SHIPS Ann#2=1000 Ben#3=1000"
echo "  ok   Ann and Ben joined, with 1000 gold's worth of ship each"

sleep 1; kill -STOP $HOST
wait_for ann WAITING; wait_for ben WAITING
sleep 18; kill -CONT $HOST
wait_for ann "IN #2"; wait_for ben "IN #3"; sleep 4
[ "$(cat "$OUT/ann" "$OUT/ben" | grep -c MENU)" = 2 ] || fail "the host slept, and players were thrown out"
wait_for host "SHIPS Ann#2=1000 Ben#3=1000"
echo "  ok   the host's phone was locked for 20 seconds: everyone waited, then carried on"

kill -STOP $ANN; kill -KILL $BEN; wait $BEN 2>/dev/null
wait_for host SHIPS     # both ships are being minded
sleep 4
copy --join=127.0.0.1 --name=Ben > "$OUT/ben2" 2>&1 & BEN=$!
wait_for host "SHIPS Ben#3=1000"; wait_for ben2 "IN #3"
echo "  ok   Ben closed the app and opened it again: same ship, same gold"
sleep 14; kill -CONT $ANN
wait_for host "SHIPS Ann#2=1000 Ben#3=1000"; sleep 3; wait_for ann "IN #2"
[ "$(grep -c MENU "$OUT/ann")" = 1 ] || fail "Ann was thrown out"
wait_for host "SHIPS Ann#2=1000 Ben#3=1000"
echo "  ok   Ann's phone was locked for 25 seconds: same ship, same gold"

touch "$OUT/leave"
wait_for ann "MENU The host closed the game."; wait_for ben2 "MENU The host closed the game."
echo "  ok   the host left, and everyone was told"
kill $HOST $ANN $BEN 2>/dev/null; wait 2>/dev/null
grep -h "SCRIPT ERROR" -A2 "$OUT"/* && { echo FAIL; exit 1; }
echo PASS
