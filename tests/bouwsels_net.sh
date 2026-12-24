#!/usr/bin/env bash
# Building over the network: a headless host builds a row of decks, a stack,
# a deck stretched to close a gap and a glijbaan that heads off with its far
# face turned; a client builds a deck and asks for one
# on the road, one low over it and one stretched too far, which the host must refuse; a second
# client joins late. Every client reports the pieces it sees, where, turned
# which way and how stretched; the host compares. See tests/bouwsels_module.gd.
#
#   GODOT=/path/to/godot tests/bouwsels_net.sh
set -u
. "$(dirname "$0")/net.sh"
COMMON=(--ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn
	--with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/bouwsels_module.gd)

host client@120,late@client "${COMMON[@]}" --bouwsels-net=host --bouwsels-reports=2 --quit-after=40
join client "${COMMON[@]}" --bouwsels-net=client --quit-after=25
join late "${COMMON[@]}" --bouwsels-net=late --quit-after=20
finish "^\[bouwsels\]|^BOUWSELS"
