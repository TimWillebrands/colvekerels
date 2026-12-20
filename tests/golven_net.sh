#!/usr/bin/env bash
# Host + client + late joiner for the match director and the purse: the
# client begins the match, the host plays a short wave with a stand-in mobs
# service and drops coins, a third peer joins afterwards. Passes when all
# three agree on phase, wave, cheeses, coins and the coins on the ground.
#
#   GODOT=/path/to/godot tests/golven_net.sh
set -u

GODOT="${GODOT:-godot}"
PORT="${PORT:-24612}"
cd "$(dirname "$0")/.." || exit 1
LOGS="$(mktemp -d)"
WITH=(--with=schatkist:res://modules/schatkist/schatkist.tscn
	--with=golven:res://modules/golven/golven.tscn
	--with=test:res://tests/golven_module.gd)

timeout 90 "$GODOT" --headless --path . -- --host --port="$PORT" --ruleset=res://tests/kaasmarkt_kaal.tscn \
	--level=res://tests/kaasmarkt_baan.tscn "${WITH[@]}" --golven-net=host --quit-after=80 >"$LOGS/host.log" 2>&1 &
HOST_PID=$!
sleep 2
timeout 80 "$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${WITH[@]}" --golven-net=client --quit-after=60 >"$LOGS/client.log" 2>&1 &
CLIENT_PID=$!
sleep 8
timeout 60 "$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${WITH[@]}" --golven-net=late --quit-after=40 >"$LOGS/late.log" 2>&1
LATE=$?
wait "$CLIENT_PID"
CLIENT=$?
wait "$HOST_PID"
HOST=$?

for name in host client late; do
	echo "--- $name"
	grep -E "^\[golven\]|^GNET|^GOLVEN|ERROR|WARNING" "$LOGS/$name.log" | grep -v "^\[golven\] ok" | head -30
done
STATES=$(grep -h "^GNET" "$LOGS"/*.log | sed -E 's/^GNET [a-z]+ //' | sort -u | wc -l)
COUNT=$(grep -h "^GNET" "$LOGS"/*.log | wc -l)
echo "--- exit codes: host=$HOST client=$CLIENT late=$LATE; $COUNT reports, $STATES distinct (logs in $LOGS)"
[ "$HOST" -eq 0 ] && [ "$CLIENT" -eq 0 ] && [ "$LATE" -eq 0 ] && [ "$COUNT" -eq 3 ] && [ "$STATES" -eq 1 ]
