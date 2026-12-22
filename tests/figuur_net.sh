#!/usr/bin/env bash
# A host and a client each run, jump, wind up and strike, and each must see
# the other's figure do it. See tests/figuur_net_module.gd.
#
#   GODOT=/path/to/godot tests/figuur_net.sh
set -u
. "$(dirname "$0")/net.sh"
COMMON=(--level=res://tests/kaasmarkt_baan.tscn --with=figuurnet:res://tests/figuur_net_module.gd)

host client@120 "${COMMON[@]}" --figuur-net=mepper
join client "${COMMON[@]}" --figuur-net=bouwkundige
finish "^\[figuurnet\]|^FIGUUR"
