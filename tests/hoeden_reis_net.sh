#!/usr/bin/env bash
# A host and two clients travel from one ruleset to another; everybody must
# wear after the journey the hat and face of before it. See
# tests/hoeden_reis_module.gd.
#
#   GODOT=/path/to/godot tests/hoeden_reis_net.sh
set -u
. "$(dirname "$0")/net.sh"
WITH=(--with=hoeden:res://modules/hoeden/hoeden.tscn --with=hoedenreis:res://tests/hoeden_reis_module.gd)

host a@30,b@60 --ruleset=res://tests/reis_a.tscn "${WITH[@]}" --hoeden-reis=host --quit-after=60
join a "${WITH[@]}" --hoeden-reis=a --quit-after=55
join b "${WITH[@]}" --hoeden-reis=b --quit-after=50
finish "^\[hoedenreis\]|^HOEDEN"
