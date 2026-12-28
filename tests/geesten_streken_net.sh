#!/usr/bin/env bash
# Tricks over the network: a weerwolf leaps at a kolver and an aardman steals
# a ball. Passes when a client that was there from the start and one that
# joined later both saw the leap, the daze and the theft as the host did.
#
#   GODOT=/path/to/godot tests/geesten_streken_net.sh
set -u
. "$(dirname "$0")/net.sh"
COMMON=(--ruleset=res://tests/oefenkaal.tscn --with=geesten:res://modules/geesten/geesten.tscn --with=streken:res://modules/streken/streken.tscn --with=test:res://tests/streken_module.gd)

host client@120,late@300 --level=res://tests/oefenbaan.tscn "${COMMON[@]}" --streken=host --quit-after=60
join client "${COMMON[@]}" --streken=client --quit-after=55
join late "${COMMON[@]}" --streken=late --quit-after=50
finish "^\[streken\]|^STREKEN"
