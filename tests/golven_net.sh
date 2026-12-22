#!/usr/bin/env bash
# Host + client + late joiner for the match director and the purse: the
# client begins the match, the host plays a short wave with a stand-in mobs
# service and drops coins, a third peer joins afterwards. Passes when all
# three agree on phase, wave, cheeses, coins and the coins on the ground.
#
#   GODOT=/path/to/godot tests/golven_net.sh
set -u
. "$(dirname "$0")/net.sh"
WITH=(--with=schatkist:res://modules/schatkist/schatkist.tscn
	--with=golven:res://modules/golven/golven.tscn
	--with=test:res://tests/golven_module.gd)

host client@120,late@600 --ruleset=res://tests/kaasmarkt_kaal.tscn \
	--level=res://tests/kaasmarkt_baan.tscn "${WITH[@]}" --golven-net=host --quit-after=80
join client "${WITH[@]}" --golven-net=client --quit-after=60
join late "${WITH[@]}" --golven-net=late --quit-after=40
wait_peers

for name in "${NAMES[@]}"; do
	echo "--- $name"
	grep -E "^\[golven\]|^GNET|^GOLVEN|ERROR|WARNING|Parse Error|at: " "$LOGS/$name.log" | grep -v "^\[golven\] ok" | head -30
done
STATES=$(grep -h "^GNET" "$LOGS"/*.log | sed -E 's/^GNET [a-z]+ //' | sort -u | wc -l)
COUNT=$(grep -h "^GNET" "$LOGS"/*.log | wc -l)
echo "--- exit codes: host=${EXIT[host]} client=${EXIT[client]} late=${EXIT[late]}; $COUNT reports, $STATES distinct (logs in $LOGS)"
[ "${EXIT[host]}" -eq 0 ] && [ "${EXIT[client]}" -eq 0 ] && [ "${EXIT[late]}" -eq 0 ] && [ "$COUNT" -eq 3 ] && [ "$STATES" -eq 1 ]
