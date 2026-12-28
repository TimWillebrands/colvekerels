#!/usr/bin/env bash
# Host, client and a later joiner agree on the race up the house: the host
# keeps a client's clock, everybody hears of it, a time from a player's file
# comes along, and who joins late sees every time. See
# tests/parcours_net_module.gd.
#
#   GODOT=/path/to/godot tests/parcours_net.sh
set -u
. "$(dirname "$0")/net.sh"
FILE="parcours-net-toets-$PORT.json"
forget() {
	rm -f "$XDG_DATA_HOME"/godot/app_userdata/*/"$FILE"
}
forget
trap forget EXIT
COMMON=(--ruleset=korpshuis --with=parcoursnet:res://tests/parcours_net_module.gd)

host client@60,late@1000 "${COMMON[@]}" --parcours-net=host --quit-after=60
join client "${COMMON[@]}" --parcours-net=client --parcours-bestand="user://$FILE" --quit-after=50
join late "${COMMON[@]}" --parcours-net=late --quit-after=40
finish "^\[parcoursnet\]|^PARCOURS"
