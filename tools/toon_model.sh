#!/usr/bin/env bash
# Photographs a published model in the game's light, without opening a window
# on your desktop: tools/toon_model.sh NAME [OUT.png] [YAW] [PITCH]
#
#   NAME   modellen/NAME.glb
#   YAW    degrees around the model; 0 looks at its front (default 35)
#   PITCH  degrees above the horizon (default 22)
#
#   LICHT=werk tools/toon_model.sh NAME   in a grey workshop light, to judge
#                                         the shape with nothing hidden
#
# GODOT is the Godot binary (default: godot). It draws on a virtual screen
# (tools/met_scherm.sh).
set -euo pipefail

NAME="${1:-}"
OUT="${2:-/tmp/$NAME.png}"
if [[ -z "$NAME" ]]; then
	echo "usage: tools/toon_model.sh NAME [OUT.png] [YAW] [PITCH]" >&2
	exit 2
fi
cd "$(dirname "$0")/.."
tools/met_scherm.sh 1024x768 "${GODOT:-godot}" --path . --resolution 1024x768 \
	--script res://tools/toon_model.gd -- "--model=res://modellen/$NAME.glb" "--out=$OUT" \
	"--yaw=${3:-35}" "--pitch=${4:-22}" "--licht=${LICHT:-nacht}" 2>&1 | grep -E "^\[toon\]|ERROR" || true
test -f "$OUT"
