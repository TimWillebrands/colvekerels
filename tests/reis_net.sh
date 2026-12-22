#!/usr/bin/env bash
# Travel: a headless host, a client and a late joiner go from one ruleset to
# another and back, twice, once so fast that the client is still loading the
# match before. Passes when all three end in the same match with the same
# kolvers and nobody ever heard a packet of another match. See
# tests/reis_module.gd.
#
#   GODOT=/path/to/godot tests/reis_net.sh
set -u
. "$(dirname "$0")/net.sh"
WITH="--with=reis:res://tests/reis_module.gd"

host client@60,late@420 --ruleset=res://tests/reis_a.tscn --level=res://tests/kaasmarkt_baan.tscn "$WITH" --reis=host --quit-after=60
join client "$WITH" --reis=client --quit-after=55
join late "$WITH" --reis=late --quit-after=50
finish "^\[reis\]|^REIS"
