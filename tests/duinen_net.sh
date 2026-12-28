#!/usr/bin/env bash
# The first level between peers: the agenda, the sleepers, nests that sleep,
# feeding a tower, and somebody who comes in halfway. See
# tests/duinen_net_module.gd.
#
#   GODOT=/path/to/godot tests/duinen_net.sh
set -u
. "$(dirname "$0")/net.sh"
COMMON=(--ruleset=duinen --with=test:res://tests/duinen_net_module.gd --quit-after=90)

host client@30,late@1500 "${COMMON[@]}" --duinen-net=host
join client "${COMMON[@]}" --duinen-net=client
join late "${COMMON[@]}" --duinen-net=late
finish "^\[duinennet\]|^DUINEN NET"
