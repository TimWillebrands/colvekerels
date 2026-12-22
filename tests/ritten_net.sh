#!/usr/bin/env bash
# Riding over the network: a headless host builds a zipline and a launcher;
# a client joins; host and client each catch the rope, jump off and bounce on
# the launcher once. Each must see the other's structure.grabbed,
# structure.released and structure.launched on its bus. See
# tests/ritten_module.gd.
#
#   GODOT=/path/to/godot tests/ritten_net.sh
set -u
. "$(dirname "$0")/net.sh"
COMMON=(--ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn
	--with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/ritten_module.gd)

host client@120 "${COMMON[@]}" --ritten-net=host --quit-after=40
join client "${COMMON[@]}" --ritten-net=client --quit-after=30
finish "^\[ritten\]|^RITTEN"
