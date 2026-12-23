#!/usr/bin/env bash
# Host, client and a later joiner agree on hats and faces, each sees the
# others' dolls wear them, and a player's choice comes back from its file.
# See tests/hoeden_net_module.gd. The client plays with a new file; the late
# joiner comes at the tick the client leaves, with that same file.
#
#   GODOT=/path/to/godot tests/hoeden_net.sh
set -u
. "$(dirname "$0")/net.sh"
FILE="hoeden-net-toets-$PORT.json"
forget() {
	rm -f "$XDG_DATA_HOME"/godot/app_userdata/*/"$FILE"
}
forget
trap forget EXIT
COMMON=(--ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn
	--with=ambachten:res://modules/ambachten/ambachten.tscn
	--with=aanwas:res://modules/aanwas/aanwas.tscn
	--with=hoeden:res://modules/hoeden/hoeden.tscn
	--with=hoedennet:res://tests/hoeden_net_module.gd)

host client@120,late@client "${COMMON[@]}" --hoeden-net=host --quit-after=80
join client "${COMMON[@]}" --hoeden-net=client --hoeden-bestand="user://$FILE" --quit-after=60
join late "${COMMON[@]}" --hoeden-net=late --hoeden-bestand="user://$FILE" --quit-after=40
finish "^\[hoedennet\]|^HOEDEN"
