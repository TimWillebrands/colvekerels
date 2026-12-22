#!/usr/bin/env bash
# Towers over the network: a headless host and a client each build a tower;
# a second client joins late. Every client reports the towers it sees and
# whether it saw them shoot; the host compares. See tests/torens_module.gd.
#
#   GODOT=/path/to/godot tests/torens_net.sh
set -u
. "$(dirname "$0")/net.sh"
COMMON=(--ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn
	--with=torens:res://modules/torens/torens.tscn --with=test:res://tests/torens_module.gd)

host client@120,late@client "${COMMON[@]}" --torens-net=host --torens-reports=2 --quit-after=60
join client "${COMMON[@]}" --torens-net=client --quit-after=40
join late "${COMMON[@]}" --torens-net=late --quit-after=30
finish "^\[torens\]|^TORENS"
