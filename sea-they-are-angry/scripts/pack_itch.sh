#!/usr/bin/env bash
# Makes both downloads for itch.io, whole, from the game as it stands:
#   build/itch/windows/, build/itch/linux/                       (for butler, scripts/push_itch.sh)
#   build/itch/SeaTheyAreAngry-<version>-windows.zip, -linux.zip (to upload by hand)
# each with the game, its .pck, itch/README.txt and the licences.
# Needs Godot 4.3 with its export templates installed (GODOT=/path/to/godot, default "godot"),
# Python with Pillow, and zip. Run from anywhere:  scripts/pack_itch.sh
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"
[ -n "$VERSION" ] || { echo "no application/config/version in project.godot" >&2; exit 1; }
grep -q "version $VERSION" itch/README.txt || { echo "itch/README.txt isn't for $VERSION" >&2; exit 1; }

# The class list the exporter needs, the characters' pictures stored smaller, and the
# ground, the sounds and the like ready made, so that the game needn't work them out itself.
"$GODOT" --headless --editor --quit --path . >/dev/null 2>&1 || true
python3 tools/pack_textures.py
saves="$(mktemp -d)"   # (it opens the game's places: not among your own saved games)
trap 'rm -rf art/baked "$saves"' EXIT
XDG_DATA_HOME="$saves" "$GODOT" --headless --path . --script res://tools/bake.gd 2>&1 | grep "^baked\|BAKE FAILED"
"$GODOT" --headless --editor --quit --path . >/dev/null 2>&1 || true

mkdir -p build/windows build/linux
"$GODOT" --headless --path . --export-release "Windows" build/windows/SeaTheyAreAngry.exe >/dev/null 2>&1
python3 tools/brand_exe.py build/windows/SeaTheyAreAngry.exe >/dev/null
"$GODOT" --headless --path . --export-release "Linux" build/linux/SeaTheyAreAngry.x86_64 >/dev/null 2>&1
chmod +x build/linux/SeaTheyAreAngry.x86_64
for system in windows linux; do
	for made in ground_rock sounds; do
		grep -aq "art/baked/$made.res" build/$system/SeaTheyAreAngry.pck || { echo "the ready-made $made isn't in the $system game" >&2; exit 1; }
	done
done

for system in windows linux; do
	to="build/itch/$system"
	mkdir -p "$to/licences"
	cp build/$system/SeaTheyAreAngry.* "$to/"
	cp itch/README.txt "$to/"
	cp LICENSE CREDITS.md docs/SOUND_CREDITS.md fonts/IMFellEnglish-OFL.txt fonts/SpecialElite-LICENSE.txt "$to/licences/"
	# No zip of a program that Windows would refuse to start. (2.2.0 to 2.2.2 were.)
	if [ $system = windows ]; then python3 tools/brand_exe.py "$to/SeaTheyAreAngry.exe" --check >/dev/null; fi
	zip="SeaTheyAreAngry-$VERSION-$system.zip"
	rm -f "build/itch/$zip"
	(cd "$to" && zip -q -r "../$zip" .)
	echo "wrote build/itch/$zip ($(du -m "build/itch/$zip" | cut -f1) MB)"
done
