#!/usr/bin/env bash
# Makes the downloads for itch.io, whole, from the game as it stands:
#   build/itch/windows/, linux/, windows-demo/                   (for butler, scripts/push_itch.sh)
#   build/itch/SeaTheyAreAngry-<version>-windows.zip, -linux.zip, -demo-windows.zip
#                                                                (to upload by hand)
# each with the game, its .pck, how to play (itch/README.txt or README-demo.txt) and the
# licences. The demo is the same game with eight minutes of play in it (autoload/demo.gd).
#   scripts/pack_itch.sh [windows] [linux] [demo]     only those; all three if none is named
# Needs Godot 4.3 with its export templates installed (GODOT=/path/to/godot, default "godot"),
# Python with Pillow, and zip. Run from anywhere.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"
[ -n "$VERSION" ] || { echo "no application/config/version in project.godot" >&2; exit 1; }
[ $# -gt 0 ] || set -- windows linux demo

# For each: the export preset, the program, where it goes in build/itch, how to play, the zip.
about() {
	case "$1" in
		windows) preset="Windows"; exe="SeaTheyAreAngry.exe"; to="windows"; readme="README.txt"; zip="windows";;
		linux) preset="Linux"; exe="SeaTheyAreAngry.x86_64"; to="linux"; readme="README.txt"; zip="linux";;
		demo) preset="Windows Demo"; exe="SeaTheyAreAngry-Demo.exe"; to="windows-demo"; readme="README-demo.txt"; zip="demo-windows";;
		*) echo "windows, linux or demo: not \"$1\"" >&2; exit 1;;
	esac
}
for one in "$@"; do
	about "$one"
	grep -q "version $VERSION" "itch/$readme" || { echo "itch/$readme isn't for $VERSION" >&2; exit 1; }
done

# The class list the exporter needs, the characters' pictures stored smaller, and the
# ground, the sounds and the like ready made, so that the game needn't work them out itself.
"$GODOT" --headless --editor --quit --path . >/dev/null 2>&1 || true
python3 tools/pack_textures.py
saves="$(mktemp -d)"   # (it opens the game's places: not among your own saved games)
trap 'rm -rf art/baked "$saves"' EXIT
XDG_DATA_HOME="$saves" "$GODOT" --headless --path . --script res://tools/bake.gd 2>&1 | grep "^baked\|BAKE FAILED"
"$GODOT" --headless --editor --quit --path . >/dev/null 2>&1 || true

for one in "$@"; do
	about "$one"
	made="build/$one"
	mkdir -p "$made"
	"$GODOT" --headless --path . --export-release "$preset" "$made/$exe" >/dev/null 2>&1
	case "$one" in
		windows) python3 tools/brand_exe.py "$made/$exe" >/dev/null;;
		demo) python3 tools/brand_exe.py "$made/$exe" --name "Sea They Are Angry (Demo)" >/dev/null;;
		linux) chmod +x "$made/$exe";;
	esac
	for part in ground_rock sounds shadow_drowned; do
		grep -aq "art/baked/$part.res" "$made/${exe%.*}.pck" || { echo "the ready-made $part isn't in the $one game" >&2; exit 1; }
	done

	to="build/itch/$to"
	mkdir -p "$to/licences"
	cp "$made/$exe" "$made/${exe%.*}.pck" "$to/"
	cp "itch/$readme" "$to/README.txt"
	cp LICENSE CREDITS.md docs/SOUND_CREDITS.md fonts/IMFellEnglish-OFL.txt fonts/SpecialElite-LICENSE.txt "$to/licences/"
	# No zip of a program that Windows would refuse to start. (2.2.0 to 2.2.2 were.)
	if [ "$one" != linux ]; then python3 tools/brand_exe.py "$to/$exe" --check >/dev/null; fi
	zip="SeaTheyAreAngry-$VERSION-$zip.zip"
	rm -f "build/itch/$zip"
	(cd "$to" && zip -q -r "../$zip" .)
	echo "wrote build/itch/$zip ($(du -m "build/itch/$zip" | cut -f1) MB)"
done
