#!/usr/bin/env bash
# The arts of getting about between two peers: a client vaults, rides a ball
# and is sent flying by the host. See tests/kunsten_net_module.gd.
#
#   GODOT=/path/to/godot tests/kunsten_net.sh
set -u
. "$(dirname "$0")/net.sh"
COMMON=(--ruleset=res://tests/oefenkaal.tscn --level=res://tests/oefenbaan.tscn
	--with=kunsten:res://modules/kunsten/kunsten.tscn
	--with=test:res://tests/kunsten_net_module.gd)

host client@30 "${COMMON[@]}" --kunsten-net=host --quit-after=60
join client "${COMMON[@]}" --kunsten-net=client --quit-after=60
finish "^\[kunstennet\]|^KUNSTEN"
