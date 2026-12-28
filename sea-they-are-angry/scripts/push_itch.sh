#!/usr/bin/env bash
# Pushes the builds to itch.io with butler, as the "windows", "linux" and "windows-demo"
# channels, tagged with the version in project.godot. Not run by anything: you run it, once
# you have a page. (After the demo's first time, tick its demo box under Edit game: butler
# can't. See itch/UPLOAD.md.)
#
#   BUTLER_TARGET=youruser/sea-they-are-angry scripts/push_itch.sh [windows] [linux] [windows-demo]
#
# Install butler from https://itch.io/docs/butler/ (it must be on the PATH), and log in
# once with `butler login`. Run scripts/pack_itch.sh first.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${BUTLER_TARGET:?set BUTLER_TARGET to <itch user>/<game page>, e.g. youruser/sea-they-are-angry}"
VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"
[ $# -gt 0 ] || set -- windows linux windows-demo
for system in "$@"; do
	[ -d "build/itch/$system" ] || { echo "no build/itch/$system: run scripts/pack_itch.sh first" >&2; exit 1; }
done
for system in "$@"; do
	butler push "build/itch/$system" "${BUTLER_TARGET}:$system" --userversion "$VERSION"
done
