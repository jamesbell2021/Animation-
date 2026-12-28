#!/bin/bash
# The itch.io page's cover: the kraken at sunset with the lighthouse in its arms, built in
# Blender out of the game's own models, with the name lettered over it.
#
#   tools/trailer/cover/make_cover.sh [width] [samples]
#
# The width it's drawn at (default 1260, twice the size it's saved at) and how many samples
# to a pixel (default 36): about four minutes on four cores. For a quick look: 630 14.
# GODOT and BLENDER are the two programs (4.3 and 4.2); WORK a folder for the layers.
# KEEP=1 does only the lettering and the colour again, from what's in WORK.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
WORK=${WORK:-$(mktemp -d /tmp/cover_XXXXXX)}
mkdir -p "$WORK"
WORK=$(cd "$WORK" && pwd)

if [ -z "${KEEP:-}" ]; then
	# The keeper, out of the game: in the skipper's oilskins, frozen at the shoulder of a shotgun.
	run=()
	[ -n "${DISPLAY:-}" ] || run=(xvfb-run -a -s "-screen 0 960x720x24")
	XDG_DATA_HOME="$WORK/data" "${run[@]}" "${GODOT:-godot}" --path "$root" --rendering-method forward_plus \
		--resolution 960x720 --fixed-fps 30 -s res://tools/trailer/cover/export_keeper.gd -- \
		shot=x_keeper stills=0.7 lead=2 "out=$WORK" body=folk_wiseman > "$WORK/keeper.txt" 2>&1 || true
	[ -s "$WORK/keeper.glb" ] || { echo "no keeper: see $WORK/keeper.txt"; exit 1; }
	(cd "$here" && python3 sky.py "$WORK")
	"${BLENDER:-blender}" -b --factory-startup -P "$here/cover_scene.py" -- "$WORK" "${1:-1260}" "${2:-36}" front > "$WORK/blender.txt" 2>&1
	[ -s "$WORK/front.npy" ] || { echo "Blender didn't draw it: see $WORK/blender.txt"; exit 1; }
fi
cd "$here"
python3 compose.py "$WORK" "$root/itch/art/cover_630x500.png" 630x500
echo "the layers are in $WORK"
