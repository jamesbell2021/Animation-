#!/usr/bin/env bash
# Every test there is: the slices a few at a time, each with a save folder of its own (your
# saves aren't touched), then the two LAN tests, the smoke run and the Windows program, one
# after the other. One line each, then the ones that failed. Ends in failure if any did.
#
#   GODOT=/path/to/godot tests/run_all.sh                 # everything, three at a time
#   GODOT=/path/to/godot tests/run_all.sh -j 2 horde talk # only these slices, two at a time
#
# On Linux: it's XDG_DATA_HOME that moves Godot's user:// folder. Open the project in the
# editor once first (or run ./play.sh), so that Godot knows every script's class.
set -u
cd "$(dirname "$0")/.."
export GODOT="${GODOT:-godot}"
AT_ONCE=3
if [ "${1:-}" = "-j" ]; then AT_ONCE=$2; shift 2; fi
export OUT="${OUT:-$(mktemp -d)}"
mkdir -p "$OUT"

one() {
	local b c o="$OUT/$1.log"
	b=$(date +%s)
	mkdir -p "$OUT/saves_$1"
	XDG_DATA_HOME="$OUT/saves_$1" timeout 900 "$GODOT" --headless --path . --script "res://tests/$1.gd" > "$o" 2>&1
	c=$?
	local good bad errs
	good=$(grep -c '^PASS' "$o")
	bad=$(grep -c '^FAIL ' "$o")
	# (A test that stops half way never gets to quit(), and is timed out. One that trips
	# over an error in a function of its own goes on without the rest of that function's
	# checks, so an error counts as a failure too. The compile errors are only Godot reading
	# the scripts before the autoloads they name are there.)
	errs=$(grep '^SCRIPT ERROR' "$o" | grep -vc 'Compile Error')
	if [ $c -eq 0 ] && [ "$bad" -eq 0 ] && [ "$errs" -eq 0 ] && [ "$good" -gt 0 ]; then
		echo "ok    $1: $good checks, $(($(date +%s) - b)) s"
	else
		echo "FAIL  $1: exit $c, $good passed, $bad failed, $errs errors ($o)"
		grep '^FAIL ' "$o" | head -20 | sed 's/^/        /'
		grep -A1 '^SCRIPT ERROR' "$o" | grep -v 'Compile Error\|GDScript::reload\|^--$' | head -10 | sed 's/^/        /'
	fi
}
export -f one

lan() {
	XDG_DATA_HOME="$OUT/saves_$1" timeout 900 "tests/$1.sh" > "$OUT/$1.log" 2>&1
	if tail -1 "$OUT/$1.log" | grep -q 'LAN: ALL PASS'; then
		echo "ok    $1: $(grep -c 'PASS  ' "$OUT/$1.log") checks"
	else
		echo "FAIL  $1 ($OUT/$1.log)"
		grep 'FAIL' "$OUT/$1.log" | head -20 | sed 's/^/        /'
	fi
}

# Whether Windows would start the program tools/brand_exe.py makes. (Needs Godot's export
# templates, and Python with Pillow.)
windows_exe() {
	local o="$OUT/windows_exe.log"
	if ! python3 tests/windows_exe.py > "$o" 2>&1; then
		echo "FAIL  windows_exe ($o)"
		grep -v '^PASS' "$o" | tail -10 | sed 's/^/        /'
	elif grep -q '^SKIP' "$o"; then
		echo "skip  windows_exe: Godot's export templates aren't here"
	else
		echo "ok    windows_exe: $(grep -c '^PASS' "$o") checks"
	fi
}

all=0
if [ $# -eq 0 ]; then
	all=1
	set -- $(ls tests/slice_*.gd | sed 's/.*slice_//; s/\.gd$//')
fi
printf 'slice_%s\n' "$@" | xargs -P "$AT_ONCE" -I{} bash -c 'one {}' | tee "$OUT/results.txt"
if [ $all -eq 1 ]; then
	# (By themselves: the LAN tests would find each other's games.)
	for t in run_lan run_horde_lan run_leave; do
		mkdir -p "$OUT/saves_$t"
		lan $t | tee -a "$OUT/results.txt"
	done
	one smoke | tee -a "$OUT/results.txt"
	windows_exe | tee -a "$OUT/results.txt"
fi
echo
if grep -q '^FAIL' "$OUT/results.txt"; then
	echo "FAILED: $(grep '^FAIL' "$OUT/results.txt" | awk '{print $2}' | tr -d ':' | tr '\n' ' ')(logs in $OUT)"
	exit 1
fi
echo "ALL PASS: $(grep -c '^ok' "$OUT/results.txt") tests"
