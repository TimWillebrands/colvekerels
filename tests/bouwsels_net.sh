#!/usr/bin/env bash
# Building over the network: a headless host builds a row of decks, a stack
# and a deck stretched to close a gap; a client builds a deck and asks for one
# on the road and one stretched too far, which the host must refuse; a second
# client joins late. Every client reports the pieces it sees, where, turned
# which way and how stretched; the host compares. See tests/bouwsels_module.gd.
#
#   GODOT=/path/to/godot tests/bouwsels_net.sh
set -u

GODOT="${GODOT:-godot}"
PORT="${PORT:-24710}"
cd "$(dirname "$0")/.." || exit 1
LOGS="$(mktemp -d)"
COMMON=(--ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn
	--with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/bouwsels_module.gd)

"$GODOT" --headless --path . -- --host --port="$PORT" "${COMMON[@]}" --bouwsels-net=host --bouwsels-reports=2 --quit-after=40 >"$LOGS/host.log" 2>&1 &
HOST_PID=$!
sleep 2
"$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${COMMON[@]}" --bouwsels-net=client --quit-after=25 >"$LOGS/client.log" 2>&1
CLIENT=$?
"$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${COMMON[@]}" --bouwsels-net=late --quit-after=20 >"$LOGS/late.log" 2>&1
LATE=$?
wait "$HOST_PID"
HOST=$?

for name in host client late; do
	echo "--- $name"
	grep -E "^\[bouwsels\]|^BOUWSELS|SCRIPT ERROR|Parse Error|ERROR: \[" "$LOGS/$name.log" | head -40
done
echo "--- exit codes: host=$HOST client=$CLIENT late=$LATE (logs in $LOGS)"
[ "$HOST" -eq 0 ] && [ "$CLIENT" -eq 0 ] && [ "$LATE" -eq 0 ]
