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
# A MODEL that ends in .tscn is that scene. A kolver's doll is told NODES, the
# nodes of the growth web its player took (default none), and FACE (default 1):
#
#   NODES=vaste_hand,losse_pols,volle_zwaai FACE=3 tools/maak_plaatje.sh kolver_mepper res://modules/kolvers/figuren/mepper.tscn
#
# SIZE, YAW and PITCH change the picture (default 256, 35, 24). ZOOM brings
# it nearer (default 1) and LOOK says at which share of the height it looks
# (default 0.5): ZOOM=2 LOOK=0.75 is the top half.
# GODOT is the Godot binary (default: godot). It draws on a virtual screen
# (tools/met_scherm.sh).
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
tools/met_scherm.sh 640x480 "${GODOT:-godot}" --path . --resolution 320x240 \
	--script res://tools/maak_plaatje.gd -- "--out=res://modellen/plaatjes/$NAME.png" \
	"--size=${SIZE:-256}" "--yaw=${YAW:-35}" "--pitch=${PITCH:-24}" \
	"--nodes=${NODES:-}" "--face=${FACE:-1}" "--zoom=${ZOOM:-1}" "--look=${LOOK:-0.5}" "${PARTS[@]}" 2>&1 \
	| grep -E "^\[plaatje\]|ERROR" || true
test -f "modellen/plaatjes/$NAME.png"
