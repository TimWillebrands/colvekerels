#!/usr/bin/env bash
# The campaign with a host, a client and a late joiner: the client asks for a
# chapter, the third joins while the countdown runs, the chapter is won and
# everyone comes home. Passes when all three see the same campaign, gates and
# classes at four moments. See tests/veldtocht_net_module.gd.
#
#   GODOT=/path/to/godot tests/veldtocht_net.sh
set -u
. "$(dirname "$0")/net.sh"
WITH=(--with=ambachten:res://modules/ambachten/ambachten.tscn --with=test:res://tests/veldtocht_net_module.gd)

host client@30,late@130 --ruleset=res://tests/veldtocht_hub.tscn "${WITH[@]}" --veldtocht-net=host --veldtocht-terug=1 --quit-after=40
join client "${WITH[@]}" --veldtocht-net=client --quit-after=35
join late "${WITH[@]}" --veldtocht-net=late --quit-after=30
finish "^\[vnet\]|^VELDTOCHT"
