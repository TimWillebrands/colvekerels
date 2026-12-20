#!/usr/bin/env bash
# Renders the picture of a model for the interface, with a transparent
# background, into modellen/plaatjes/NAME.png:
#
#   tools/maak_plaatje.sh NAME [PART ...]
#
# Without parts the picture is of modellen/NAME.glb. A PART is
# MODEL[@X,Y,Z[,TURN]]: a model moved to X,Y,Z (and turned TURN degrees around
# Z), for things made of more than one model:
#
#   tools/maak_plaatje.sh windmolen windmolen windmolen_wieken@0,4.2,1.35,20
#
# SIZE, YAW and PITCH change the picture (default 256, 35, 24).
# GODOT is the Godot binary (default: godot). Needs xvfb-run.
set -euo pipefail

NAME="${1:-}"
if [[ ! "$NAME" =~ ^[a-z][a-z0-9_]*$ ]]; then
	echo "usage: tools/maak_plaatje.sh NAME [MODEL[@X,Y,Z[,TURN]] ...]" >&2
	exit 2
fi
shift
cd "$(dirname "$0")/.."
PARTS=()
for part in "${@:-$NAME}"; do
	PARTS+=("--part=$part")
done
mkdir -p modellen/plaatjes
xvfb-run -a -s "-screen 0 640x480x24" "${GODOT:-godot}" --path . --resolution 320x240 \
	--script res://tools/maak_plaatje.gd -- "--out=res://modellen/plaatjes/$NAME.png" \
	"--size=${SIZE:-256}" "--yaw=${YAW:-35}" "--pitch=${PITCH:-24}" "${PARTS[@]}" 2>&1 \
	| grep -E "^\[plaatje\]|ERROR" || true
test -f "modellen/plaatjes/$NAME.png"
