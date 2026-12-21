#!/usr/bin/env bash
# Spirits over the network: a headless host spawns a mixed wave, hurts and
# pushes some, a client watches from the start and another joins late. Passes
# when both clients see the same spirits as the host, in about the same place,
# with the same health, and the same impacts of struck balls dropped among
# them afterwards.
#
#   GODOT=/path/to/godot tests/geesten_net.sh
set -u
. "$(dirname "$0")/net.sh"
COMMON=(--ruleset=res://tests/kaasmarkt_kaal.tscn --with=geesten:res://modules/geesten/geesten.tscn --with=test:res://tests/geesten_module.gd)

host client@120,late@480 --level=res://tests/kaasmarkt_baan.tscn "${COMMON[@]}" --geesten=host --quit-after=60
join client "${COMMON[@]}" --geesten=client --quit-after=50
join late "${COMMON[@]}" --geesten=late --quit-after=40
finish "^\[geesten\]|^GEESTEN"
